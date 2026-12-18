{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.services.update-app-pins;
in
{
  options.dotfiles.services.update-app-pins.enable =
    lib.mkEnableOption "daily Ardia, Helium, ChatGPT desktop, grok-bot, browse and Darkline pin updates";

  config = lib.mkIf cfg.enable {
    systemd.user.services.update-app-pins = {
      Unit.Description = "Update, build, commit and push the prebuilt app pins";
      Service = {
        Type = "oneshot";
        RestartForceExitStatus = [ 75 ];
        RestartSec = "15m";
        TimeoutStartSec = "45m";
        Nice = 10;
        IOSchedulingClass = "idle";
        Environment = [
          "PATH=${
            lib.makeBinPath [
              pkgs.bash
              pkgs.coreutils
              pkgs.curl
              pkgs.dpkg
              config.dotfiles.gh.package
              pkgs.git
              pkgs.gnupg
              pkgs.jq
              pkgs.openssl
              pkgs.openssh
              pkgs.util-linux
            ]
          }:${config.home.profileDirectory}/bin:/run/current-system/sw/bin"
        ];
        ExecStart = "${pkgs.bash}/bin/bash ${../../bin/update-app-pins} ${lib.escapeShellArg "${config.home.homeDirectory}/dotfiles"}";
      };
    };

    systemd.user.timers.update-app-pins = {
      Unit.Description = "Daily prebuilt app pin update";
      Timer = {
        OnCalendar = "*-*-* 05:00:00";
        RandomizedDelaySec = "1h";
        Persistent = true;
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };
}
