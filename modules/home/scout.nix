{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  sharePagebin = pkgs.writeShellApplication {
    name = "share-pagebin";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.git
      pkgs.gnugrep
      pkgs.jq
      pkgs.pagebin
    ];
    text = builtins.readFile ../../bin/share-pagebin;
  };
in
{
  imports = [ inputs.scout.homeManagerModules.default ];

  programs.scout = {
    enable = true;
    settings.theme = "layered";
    actions.share = {
      label = "Share on PageBin";
      command = lib.getExe sharePagebin;
      icon = ./share.svg;
      filesOnly = true;
      confirm = true;
      copyOutput = true;
    };
    bookmarks = {
      w = "~/work";
      m = "~/media";
      e = "~/experiments";
    };
  };

  xdg.mimeApps.defaultApplications."inode/directory" = "scout.desktop";

  xdg.configFile."xdg-desktop-portal/niri-portals.conf".text = ''
    [preferred]
    default=gnome;gtk;
    org.freedesktop.impl.portal.Access=gtk;
    org.freedesktop.impl.portal.Notification=gtk;
    org.freedesktop.impl.portal.Secret=gnome-keyring;
    org.freedesktop.impl.portal.FileChooser=scout;gnome;gtk;
  '';
}
