{ pkgs }:
pkgs.testers.runNixOSTest {
  name = "fleet-alert";
  nodes.machine =
    { lib, pkgs, ... }:
    let
      receiver = pkgs.writers.writePython3 "alert-receiver" { } ''
        from http.server import BaseHTTPRequestHandler, HTTPServer


        class Handler(BaseHTTPRequestHandler):
            def do_POST(self):
                body = self.rfile.read(int(self.headers["Content-Length"]))
                with open("/var/lib/alerts.log", "ab") as log:
                    log.write(body + b"\n")
                self.send_response(200)
                self.end_headers()


        HTTPServer(("127.0.0.1", 8080), Handler).serve_forever()
      '';
    in
    {
      imports = [ ../machines/tleilax/alerts.nix ];

      options.age.secrets = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            freeformType = lib.types.attrs;
            options.path = lib.mkOption {
              type = lib.types.str;
              default = "/etc/fleet-alert-webhook";
            };
          }
        );
      };

      config = {
        networking.hostName = "testhost";
        dotfiles.alerts.webhookFile = pkgs.writeText "webhook.age" "";
        environment.etc."fleet-alert-webhook".text = ''url = "http://127.0.0.1:8080/"'';

        systemd.services.alert-receiver = {
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            ExecStart = receiver;
          };
        };

        systemd.services.early-skipped = {
          wantedBy = [ "sysinit.target" ];
          before = [ "sysinit.target" ];
          unitConfig.DefaultDependencies = false;
          serviceConfig = {
            ExecCondition = "${pkgs.coreutils}/bin/false";
            ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
          };
        };

        systemd.services.early-bound = {
          wantedBy = [ "sysinit.target" ];
          before = [ "sysinit.target" ];
          after = [ "early-skipped.service" ];
          bindsTo = [ "early-skipped.service" ];
          unitConfig.DefaultDependencies = false;
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.coreutils}/bin/true";
            RemainAfterExit = true;
          };
        };
      };
    };

  testScript = ''
    import json

    def alert_titles():
        out = machine.succeed("cat /var/lib/alerts.log 2>/dev/null || true")
        return [json.loads(line)["title"] for line in out.splitlines() if line.strip()]

    with subtest("a unit sysinit.target wants fails during boot, and boot still finishes"):
        machine.wait_for_unit("multi-user.target", timeout=180)
        triggers = int(machine.succeed(
            "journalctl -b -o cat | grep -c 'early-bound.service: Triggering OnFailure' || true"
        ).strip())
        assert 1 <= triggers <= 5, f"expected 1 to 5 OnFailure triggers, saw {triggers}"

    with subtest("the early failure still reaches the webhook"):
        machine.wait_until_succeeds(
            "grep -q 'testhost: early-bound.service failed' /var/lib/alerts.log", timeout=120
        )

    with subtest("a failure after boot alerts"):
        machine.succeed("systemctl start fleet-alert@after-boot.service")
        assert "testhost: after-boot failed" in alert_titles(), alert_titles()
  '';
}
