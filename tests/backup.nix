{ pkgs }:
pkgs.testers.runNixOSTest {
  name = "backup";
  nodes.machine =
    { pkgs, ... }:
    {
      imports = [ ../modules/nixos/backup ];
      networking.hostName = "testhost";
      users.users.kabilan.isNormalUser = true;
      services.openssh.enable = true;
      users.users.svc = {
        isSystemUser = true;
        group = "svc";
      };
      users.groups.svc = { };
      systemd.services.svc-daemon = {
        wantedBy = [ "multi-user.target" ];
        serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
      };
      environment.systemPackages = [ pkgs.sqlite ];
      systemd.tmpfiles.rules = [
        "d /srv/svc 0700 svc svc -"
        "d /srv/num 0700 65532 65532 -"
        "d /data/files 0755 root root -"
        "d /data/drexel 0755 root root -"
        "f /var/lib/alerts.log 0666 root root -"
      ];
      dotfiles.backup = {
        enable = true;
        repository = "/srv/restic";
        passwordFile = "/var/lib/backup-password";
        retry = {
          attempts = 2;
          delaySec = 2;
        };
        alert = {
          outputFile = "/var/lib/alerts.log";
          nasFreePercent = 100;
        };
        statusReceive = [ "sietch" ];
        timer = {
          OnCalendar = "2099-01-01";
        };
        check.timer = {
          OnCalendar = "2099-01-01";
        };
        jobs = {
          files.paths = [ "/data/files" ];
          partial.paths = [
            "/data/files"
            "/sys/bus/pci/rescan"
          ];
          missing.paths = [
            "/data/files"
            "/data/does-not-exist"
          ];
          prepared = {
            paths = [ "/data/prepared" ];
            prepare = toString (
              pkgs.writeShellScript "prepare-mirror" ''
                if [ -e /var/lib/prepare-fails ]; then
                  echo "prepare-mirror: remote unreachable" >&2
                  exit 1
                fi
                mkdir -p /data/prepared
                date +%s%N > /data/prepared/stamp
              ''
            );
          };
          services = {
            paths = [
              "/srv/svc"
              "/srv/num"
            ];
            exclude = [
              "/srv/svc/live.sqlite*"
              "/srv/num/data.db*"
            ];
            stopUnits = [ "svc-daemon.service" ];
            sqlite = {
              svc = {
                database = "/srv/svc/live.sqlite";
                user = "svc";
              };
              num = {
                database = "/srv/num/data.db";
                user = "65532";
              };
            };
          };
        };
      };
    };
  testScript = ''
    import json

    def alerts():
        lines = machine.succeed("cat /var/lib/alerts.log").splitlines()
        return [json.loads(line) for line in lines if line.strip()]

    def alert_count(text):
        return sum(1 for a in alerts() if text in a["body"])

    def status(job):
        return json.loads(machine.succeed(f"cat /var/lib/backup-status/testhost-{job}.json"))

    def snapshots(tag):
        out = machine.succeed(f"restic-files snapshots --json --tag {tag}")
        return json.loads(out) or []

    def run_to_failure(job):
        """Start a job that fails every attempt; wait for its retries and alert."""
        before = alert_count(f"The {job} backup job failed")
        machine.fail(f"systemctl start restic-backups-{job}.service")
        machine.wait_until_succeeds(
            f"test $(grep -c 'The {job} backup job failed' /var/lib/alerts.log) -gt {before}", timeout=60
        )
        machine.wait_until_succeeds(f"! systemctl is-active -q backup-retry-{job}.timer", timeout=10)
        machine.succeed(f"test ! -e /run/backup-retry/{job}")
        machine.sleep(4)
        assert alert_count(f"The {job} backup job failed") == before + 1, alerts()

    machine.wait_for_unit("multi-user.target")
    machine.succeed("echo REPLACE_ME > /var/lib/backup-password && chmod 0400 /var/lib/backup-password")
    machine.succeed("echo hello > /data/files/note.md && echo secret > /data/files/.hidden")
    machine.succeed("test \"$(stat -c '%U %a' /var/lib/backup)\" = 'root 700'")

    with subtest("the placeholder password blocks the run; retries end in one alert"):
        run_to_failure("files")
        def attempts():
            return int(machine.succeed(
                "journalctl -u restic-backups-files.service | grep -c 'still the placeholder'"
            ).strip())
        assert attempts() == 3, f"expected 3 attempts, saw {attempts()}"
        assert alert_count("The files backup job failed") == 1, alerts()
        run_to_failure("files")
        assert attempts() == 6, f"expected 6 attempts, saw {attempts()}"
        assert alert_count("The files backup job failed") == 2, alerts()
        assert machine.succeed("systemctl show -P User backup-alert@restic-backups-files.service").strip() == "kabilan"
        assert status("files")["last_result"] != "success"
        assert status("files")["last_success"] is None
        machine.succeed("systemctl reset-failed")

    machine.succeed("echo correct-horse > /var/lib/backup-password")
    machine.succeed("restic-files init")

    with subtest("a backup succeeds and records its status"):
        machine.succeed("systemctl start restic-backups-files.service")
        machine.succeed("test ! -e /run/backup-retry/files")
        s = status("files")
        assert s["last_result"] == "success", s
        assert s["last_success"] is not None, s
        assert s["repository_bytes"] > 0 and s["nas_free_bytes"] > 0, s
        assert machine.succeed("stat -c %a /var/lib/backup-status/testhost-files.json").strip() == "644"
        machine.succeed("restic-files ls latest | grep -x /data/files/.hidden > /dev/null")

    with subtest("a threshold alerts when crossed, not on every run"):
        machine.wait_until_succeeds("grep -q 'NAS free space is below' /var/lib/alerts.log", timeout=30)
        machine.succeed("systemctl start restic-backups-files.service")
        machine.sleep(3)
        assert alert_count("NAS free space is below") == 1, alerts()

    machine.succeed("su -s /bin/sh svc -c \"sqlite3 /srv/svc/live.sqlite 'PRAGMA journal_mode=WAL; CREATE TABLE t(v); INSERT INTO t VALUES (42);'\"")
    machine.succeed("setpriv --reuid=65532 --regid=65532 --clear-groups sqlite3 /srv/num/data.db 'CREATE TABLE n(v); INSERT INTO n VALUES (7);'")
    machine.succeed("echo keep > /srv/svc/attachment.bin")

    with subtest("databases are copied by their owners and restore cleanly"):
        machine.succeed("systemctl start restic-backups-services.service")
        listing = machine.succeed("restic-files ls latest --tag services")
        assert "/var/lib/backup-staging/services/svc/live.sqlite" in listing, listing
        assert "/var/lib/backup-staging/services/num/data.db" in listing, listing
        assert "/srv/svc/attachment.bin" in listing, listing
        assert "-wal" not in listing and "-shm" not in listing, listing
        assert "/srv/svc/live.sqlite\n" not in listing and "/srv/num/data.db\n" not in listing, listing
        machine.succeed("test ! -e /var/lib/backup-staging/services")
        machine.succeed("systemctl is-active -q svc-daemon.service")
        machine.succeed("restic-files restore latest --tag services --target /restore")
        machine.succeed("test \"$(sqlite3 /restore/var/lib/backup-staging/services/svc/live.sqlite 'PRAGMA integrity_check; SELECT v FROM t;' | tr '\\n' ' ')\" = 'ok 42 '")
        machine.succeed("test \"$(sqlite3 /restore/var/lib/backup-staging/services/num/data.db 'SELECT v FROM n;')\" = 7")

    with subtest("a failed export fails the run and a stale copy is never used"):
        before = len(snapshots("services"))
        machine.succeed("mv /srv/svc/live.sqlite /srv/svc/moved.sqlite")
        machine.succeed("install -d -m 0711 /var/lib/backup-staging/services/svc && echo stale > /var/lib/backup-staging/services/svc/live.sqlite")
        run_to_failure("services")
        assert len(snapshots("services")) == before
        machine.succeed("test ! -e /var/lib/backup-staging/services/svc/live.sqlite")
        machine.succeed("systemctl is-active -q svc-daemon.service")
        assert alert_count("The services backup job failed") == 1, alerts()
        machine.succeed("mv /srv/svc/moved.sqlite /srv/svc/live.sqlite")
        machine.succeed("systemctl reset-failed")

    with subtest("an incomplete backup (restic exit 3) is a failure"):
        run_to_failure("partial")
        assert status("partial")["last_exit_status"] == "3", status("partial")
        assert status("partial")["last_success"] is None
        assert alert_count("The partial backup job failed") == 1, alerts()
        machine.succeed("systemctl reset-failed")

    with subtest("a missing source fails the run instead of being skipped"):
        run_to_failure("missing")
        machine.succeed("journalctl -u restic-backups-missing.service | grep > /dev/null 'source /data/does-not-exist does not exist'")
        assert alert_count("The missing backup job failed") == 1, alerts()
        assert len(snapshots("missing")) == 0
        machine.succeed("systemctl reset-failed")

    def prepared_stamp():
        return machine.succeed("restic-files dump latest --tag prepared /data/prepared/stamp").strip()

    with subtest("a prepare command refreshes the source before each snapshot"):
        machine.succeed("systemctl start restic-backups-prepared.service")
        first = prepared_stamp()
        machine.succeed("systemctl start restic-backups-prepared.service")
        assert prepared_stamp() != first

    with subtest("a failed prepare fails the run instead of snapshotting the old copy"):
        before = len(snapshots("prepared"))
        machine.succeed("touch /var/lib/prepare-fails")
        run_to_failure("prepared")
        machine.succeed("journalctl -u restic-backups-prepared.service | grep > /dev/null 'backup: preparing prepared failed'")
        assert len(snapshots("prepared")) == before
        assert alert_count("The prepared backup job failed") == 1, alerts()
        machine.succeed("rm /var/lib/prepare-fails")
        machine.succeed("systemctl reset-failed")

    with subtest("an unreachable repository fails fast"):
        machine.succeed("mv /srv/restic /srv/restic.away")
        run_to_failure("files")
        machine.succeed("journalctl -u restic-backups-files.service | grep > /dev/null 'repository /srv/restic is not reachable'")
        machine.fail("journalctl -u restic-backups-files.service | grep 'returned error, retrying'")
        machine.succeed("mv /srv/restic.away /srv/restic")
        machine.succeed("systemctl reset-failed")
        machine.succeed("systemctl start restic-backups-files.service")

    with subtest("the monthly check records a readable success status"):
        machine.succeed("systemctl start restic-backups-check.service")
        check_success = status("check")
        assert check_success["host"] == "testhost", check_success
        assert check_success["job"] == "check", check_success
        assert check_success["last_result"] == "success", check_success
        assert check_success["last_exit_status"] == "0", check_success
        assert check_success["last_success"] == check_success["last_attempt"], check_success
        assert check_success["repository_bytes"] > 0 and check_success["nas_free_bytes"] > 0, check_success
        assert machine.succeed("stat -c %a /var/lib/backup-status/testhost-check.json").strip() == "644"

    with subtest("a failed check records failure and preserves its last success"):
        machine.succeed("echo incorrect-horse > /var/lib/backup-password")
        run_to_failure("check")
        check_failure = status("check")
        assert check_failure["last_result"] == "exit-code", check_failure
        assert check_failure["last_exit_status"] != "0", check_failure
        assert check_failure["last_success"] == check_success["last_success"], check_failure
        assert check_failure["repository_bytes"] == check_success["repository_bytes"], check_failure
        machine.succeed("echo correct-horse > /var/lib/backup-password")
        machine.succeed("systemctl reset-failed")
        machine.succeed("systemctl start restic-backups-check.service")
        assert status("check")["last_result"] == "success", status("check")

    with subtest("a one-off archive is tagged for keeps"):
        machine.succeed("echo thesis > /data/drexel/paper.tex")
        machine.succeed("restic-files backup --tag archive /data/drexel")
        assert len(snapshots("archive")) == 1

    with subtest("the status receiver accepts only its host's status"):
        line = machine.succeed("cat /etc/ssh/authorized_keys.d/kabilan | grep backup-status-receive")
        assert 'restrict,from="100.71.183.33"' in line, line
        receiver = line.split('command="')[1].split('"')[0]
        good = json.dumps({"host": "sietch", "job": "files", "last_result": "success"})
        machine.succeed(f"echo '{good}' | su - kabilan -c '{receiver}'")
        machine.succeed("test -s /home/kabilan/.local/state/backup-status/sietch-files.json")
        wrong = json.dumps({"host": "jacurutu", "job": "files"})
        machine.fail(f"echo '{wrong}' | su - kabilan -c '{receiver}'")
        machine.fail(f"head -c 70000 /dev/zero | su - kabilan -c '{receiver}'")
        bad_job = json.dumps({"host": "sietch", "job": "../x"})
        machine.fail(f"echo '{bad_job}' | su - kabilan -c '{receiver}'")

    def receive(**fields):
        body = json.dumps({"host": "sietch", "job": "files", **fields})
        machine.succeed(f"echo '{body}' | su - kabilan -c '{receiver}'")

    def stale_check():
        machine.succeed("systemctl reset-failed backup-stale-check.service")
        machine.succeed("systemctl start backup-stale-check.service")

    stale_files = "The files backup job on sietch last succeeded"

    with subtest("a received status that never succeeded alerts once"):
        assert machine.succeed("systemctl show -P User backup-stale-check.service").strip() == "kabilan"
        machine.succeed("systemctl list-timers backup-stale-check.timer | grep -q backup-stale-check")
        receive(last_result="exit-code", last_success=None)
        stale_check()
        assert alert_count(stale_files + " never") == 1, alerts()
        stale_check()
        assert alert_count(stale_files) == 1, alerts()

    with subtest("a fresh success clears the mark; a stale one alerts again"):
        now = machine.succeed("date -Is").strip()
        receive(last_result="success", last_success=now)
        stale_check()
        assert alert_count(stale_files) == 1, alerts()
        machine.succeed("test ! -e /home/kabilan/.local/state/backup-status/.stale-alerted/sietch-files")
        receive(last_result="exit-code", last_success="2000-01-01T00:00:00+00:00")
        stale_check()
        stale_check()
        assert alert_count(stale_files + " 2000-01-01T00:00:00+00:00") == 1, alerts()

    with subtest("a host that sent no status alerts once"):
        machine.succeed("rm /home/kabilan/.local/state/backup-status/sietch-*.json")
        stale_check()
        stale_check()
        assert alert_count("testhost has received no backup status from sietch") == 1, alerts()
  '';
}
