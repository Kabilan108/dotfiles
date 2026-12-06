{ pkgs, ... }:
let
  plugin = pkgs.modretro-chromatic-plugin;
in
{
  services.udev.extraRules = ''
    SUBSYSTEM=="usb", ATTR{idVendor}=="374e", ATTR{idProduct}=="010[1-8f]", MODE="0660", GROUP="users"
    SUBSYSTEM=="hidraw", ATTRS{idVendor}=="374e", ATTRS{idProduct}=="010f", MODE="0660", GROUP="users"
    SUBSYSTEM=="tty", ATTRS{idVendor}=="374e", ATTRS{idProduct}=="0101", MODE="0660", GROUP="users"
    SUBSYSTEM=="usb", ATTR{idVendor}=="33aa", ATTR{idProduct}=="0120", MODE="0660", GROUP="users"
  '';

  home-manager.users.kabilan =
    { config, lib, ... }:
    {
      home.activation.modretroChromaticPlugin = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        dest=${lib.escapeShellArg "${config.xdg.dataHome}/modretro-chromatic-plugin/${plugin.pluginVersion}"}
        if [[ ! -e $dest ]]; then
          run rm -rf "$dest.partial"
          run mkdir -p "$dest.partial"
          run ${lib.getExe pkgs.gnutar} --extract --file=${plugin} \
            --use-compress-program=${lib.getExe pkgs.gzip} \
            --no-same-owner --no-same-permissions --directory="$dest.partial"
          run mv "$dest.partial" "$dest"
        fi
      '';
    };
}
