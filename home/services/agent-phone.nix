{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.services.agent-phone;
  fleet = import ../../lib/fleet.nix;
  serial = "${fleet.devices.galaxy-s10.tailscaleIp}:5555";

  phoneCam = pkgs.writeShellApplication {
    name = "phone-cam";
    runtimeInputs = [
      pkgs.android-tools
      pkgs.coreutils
      pkgs.ffmpeg-headless
      pkgs.jq
      pkgs.scrcpy
      pkgs.util-linux
    ];
    text = builtins.readFile ../../bin/phone-cam;
  };

  connect = pkgs.writeShellApplication {
    name = "agent-phone-connect";
    runtimeInputs = [
      pkgs.android-tools
      pkgs.coreutils
    ];
    text = ''
      serial=${lib.escapeShellArg serial}
      previous=""
      read_state() {
        case "$(timeout 10 adb -s "$serial" get-state 2>&1 || true)" in
          device) echo connected ;;
          *unauthorized*) echo "waiting for approval on the phone" ;;
          *) echo disconnected ;;
        esac
      }
      while true; do
        state=$(read_state)
        if [[ "$state" == disconnected ]]; then
          timeout 10 adb disconnect "$serial" >/dev/null 2>&1 || true
          timeout 20 adb connect "$serial" >/dev/null 2>&1 || true
          sleep 2
          state=$(read_state)
        fi
        if [[ "$state" != "$previous" ]]; then
          echo "$serial: $state"
          previous="$state"
        fi
        sleep 30
      done
    '';
  };
in
{
  options.dotfiles.services.agent-phone.enable =
    lib.mkEnableOption "the agents' Galaxy S10+ over network ADB";

  config = lib.mkIf cfg.enable {
    home.packages = [ phoneCam ];

    systemd.user.services.agent-phone-connect = {
      Unit.Description = "Keep the agents' phone connected over ADB";
      Service = {
        ExecStart = lib.getExe connect;
        Restart = "always";
        RestartSec = 30;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
