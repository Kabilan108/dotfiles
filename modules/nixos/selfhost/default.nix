{
  config,
  lib,
  ...
}:
{
  imports = [
    ../tailnet-services.nix
    ./blocky.nix
    ./carryall.nix
    ./sera.nix
    ./cliproxyapi.nix
    ./cpa-usage-front.nix
    ./fleet-files.nix
    ./hark.nix
    ./jellyfin.nix
    ./library.nix
    ./media-arr.nix
    ./siren.nix
  ];

  config = lib.mkIf (config.selfhost.tailnetServices != { }) {
    virtualisation.oci-containers.backend = "docker";
  };
}
