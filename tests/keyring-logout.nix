{ pkgs }:
let
  base = {
    users.users.alice = {
      isNormalUser = true;
      uid = 1000;
      password = "foobar";
      linger = true;
    };
    services.gnome.gnome-keyring.enable = true;
    security.pam.services.login.enableGnomeKeyring = true;
  };
in
pkgs.testers.runNixOSTest {
  name = "keyring-logout";
  globalTimeout = 300;
  nodes = {
    fixed.imports = [
      base
      ../machines/jacurutu/keyring-logout.nix
    ];
    unfixed = base;
  };
  testScript = ''
    def login(machine, count):
        machine.wait_until_tty_matches("1", "login: ")
        machine.send_chars("alice\n")
        machine.wait_until_succeeds("pgrep -x login")
        machine.sleep(2)
        machine.send_chars("foobar\n")
        machine.wait_until_succeeds(
            f"test $(journalctl -b -t login | grep -c 'session opened for user alice') -eq {count}"
        )
        machine.wait_until_succeeds("pgrep -u alice -t tty1 bash")
        machine.sleep(3)

    def logout(machine):
        machine.send_chars("exit\n")
        machine.wait_until_succeeds("journalctl -b -t login | grep 'session closed for user alice'")
        machine.sleep(3)

    def daemons(machine):
        return machine.execute("pgrep -u alice -f gnome-keyring-daemon")[1].split()

    start_all()
    for machine in (unfixed, fixed):
        machine.wait_for_unit("multi-user.target")
        login(machine, 1)
        assert len(daemons(machine)) == 1

    first = daemons(fixed)
    logout(unfixed)
    logout(fixed)

    with subtest("without the hook the old daemon outlives its session"):
        assert len(daemons(unfixed)) == 1

    with subtest("the hook stops the daemon at logout"):
        assert daemons(fixed) == []

    login(unfixed, 2)
    login(fixed, 2)

    with subtest("the next login starts a fresh daemon and unlocks"):
        second = daemons(fixed)
        assert len(second) == 1 and second != first
        fixed.succeed("test $(journalctl -b -t login | grep -c 'started properly and unlocked keyring') -eq 2")
  '';
}
