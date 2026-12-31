{
  config,
  lib,
  pkgs,
  ...
}:
let
  stopSessionKeyring = pkgs.writeShellApplication {
    name = "stop-session-keyring";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.procps
    ];
    text = ''
      if [[ -z "''${PAM_USER:-}" || -z "''${XDG_SESSION_ID:-}" ]]; then
        exit 0
      fi

      uid="$(id -u "$PAM_USER")"
      pkill --uid "$uid" \
        --cgroup "/user.slice/user-$uid.slice/session-$XDG_SESSION_ID.scope" \
        --full gnome-keyring-daemon || [[ $? -eq 1 ]]
    '';
  };
in
{
  security.pam.services.login.rules.session.stop_session_keyring = {
    order = config.security.pam.services.login.rules.session.gnome_keyring.order + 10;
    control = "optional";
    modulePath = "${config.security.pam.package}/lib/security/pam_exec.so";
    args = [
      "type=close_session"
      (lib.getExe stopSessionKeyring)
    ];
  };
}
