{ lib, pkgs, ... }:
let
  port = 8302;
  origin = "https://bleed.sole-pierce.ts.net";
  projects = "/vault/userdata/bleed";
  bleedMcp = pkgs.writeShellApplication {
    name = "bleed-mcp";
    text = ''
      cd ${projects}
      export BLEED_RELAY=${origin}
      export BLEED_PROJECTS_DIR=${projects}
      exec ${lib.getExe pkgs.bleed} mcp --renderer browser "$@"
    '';
  };
in
{
  selfhost.tailnetServices.bleed.port = port;

  environment.systemPackages = [
    pkgs.bleed
    bleedMcp
  ];

  systemd.tmpfiles.rules = [ "d ${projects} 0755 kabilan users -" ];

  systemd.services.bleed = {
    description = "Bleed design editor and live-session relay";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];
    environment = {
      BLEED_HOST = "127.0.0.1";
      BLEED_PORT = toString port;
      BLEED_ALLOWED_ORIGINS = origin;
      BLEED_TRUST_PROXY = "1";
    };
    serviceConfig = {
      DynamicUser = true;
      ExecStart = "${lib.getExe pkgs.bleed} serve";
      Restart = "on-failure";
      RestartSec = 5;
      MemoryMax = "2G";
      CapabilityBoundingSet = "";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictAddressFamilies = [
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
      ];
      IPAddressDeny = "any";
      IPAddressAllow = "localhost";
    };
  };
}
