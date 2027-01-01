{ pkgs, ... }:
let
  fleet = import ../../lib/fleet.nix;
  carry = pkgs.writeShellApplication {
    name = "carry";
    text = ''
      export CARRYALL_URL="''${CARRYALL_URL:-https://carryall.${fleet.tailnet}}"
      exec ${pkgs.carry}/bin/carry "$@"
    '';
  };
in
{
  home.packages = [ carry ];
}
