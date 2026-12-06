{ pkgs }:
let
  pin = builtins.fromJSON (builtins.readFile ./modretro-chromatic-plugin-version.json);
in
pkgs.fetchurl {
  name = pin.file;
  url = "https://fleet-files.sole-pierce.ts.net/modretro-chromatic/${pin.file}";
  inherit (pin) hash;
  passthru.pluginVersion = pin.version;
}
