{ inputs, lib, ... }:
let
  fleet = import ../../../lib/fleet.nix;
  port = 8347;
in
{
  imports = [ inputs.carryall.nixosModules.default ];

  selfhost.tailnetServices.carryall.port = port;

  services.carryall = {
    enable = true;
    inherit port;
    dataDir = "/vault/userdata/carryall";
    hosts = [ "carryall.${fleet.tailnet}" ];
    deviceNames = lib.mapAttrs (_: device: device.label) (
      lib.filterAttrs (_: device: device ? label) fleet.devices
    );
    deviceKinds = lib.mapAttrs (_: device: device.kind) (
      lib.filterAttrs (_: device: device ? kind) (fleet.hosts // fleet.devices)
    );
  };
}
