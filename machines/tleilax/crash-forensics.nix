{
  config,
  lib,
  pkgs,
  ...
}:
let
  vitals = pkgs.writeShellApplication {
    name = "tleilax-vitals";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.libraspberrypi
    ];
    text = builtins.readFile ./vitals.sh;
  };

  previousBootCheck = pkgs.writeShellApplication {
    name = "previous-boot-check";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.gnused
      config.systemd.package
    ];
    text = builtins.readFile ./previous-boot-check.sh;
  };

  healthReport = pkgs.writeShellApplication {
    name = "health-report";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.gawk
      pkgs.procps
      config.systemd.package
    ];
    text = builtins.readFile ./health-report.sh;
  };

  hardening = {
    NoNewPrivileges = true;
    PrivateNetwork = true;
    PrivateTmp = true;
    ProtectHome = true;
    ProtectSystem = "strict";
    ProtectKernelModules = true;
    RestrictAddressFamilies = [ "AF_UNIX" ];
  };
in
{
  hardware.deviceTree.overlays = [
    {
      name = "ramoops";
      dtsText = ''
        /dts-v1/;
        /plugin/;

        / {
          compatible = "brcm,bcm2711";

          fragment@0 {
            target-path = "/reserved-memory";
            __overlay__ {
              ramoops@b000000 {
                compatible = "ramoops";
                reg = <0x0 0x0b000000 0x200000>;
                record-size = <0x40000>;
                ecc-size = <16>;
              };
            };
          };
        };
      '';
    }
  ];

  boot.kernel.sysctl = {
    "kernel.panic" = 10;
    "kernel.softlockup_panic" = 1;
    "kernel.hardlockup_panic" = 1;
  };

  systemd.settings.Manager.RuntimeWatchdogSec = "15s";

  services.journald.settings.Journal.SyncIntervalSec = "10s";

  environment.systemPackages = [ healthReport ];

  systemd.services.tleilax-vitals = {
    description = "Log power, thermal, pressure and SSD readings each minute";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = hardening // {
      ExecStart = lib.getExe vitals;
      Restart = "always";
      RestartSec = "10s";
      SyslogIdentifier = "vitals";
    };
  };

  systemd.services.previous-boot-check = {
    description = "Fail when the previous boot ended without a clean shutdown";
    wantedBy = [ "multi-user.target" ];
    after = [
      "systemd-journal-flush.service"
      "systemd-pstore.service"
    ];
    serviceConfig = hardening // {
      Type = "oneshot";
      ExecStart = lib.getExe previousBootCheck;
      StateDirectory = "previous-boot-check";
      TimeoutStartSec = "6min";
    };
  };
}
