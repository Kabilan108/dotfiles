{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  heliumIcon = ''
    <svg width="256" height="256" viewBox="0 0 256 256" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="256" height="256" rx="67" fill="#3450D1"/><path d="M145.966 207.813L128 221L110.034 207.813L118.198 144.891L67.4689 183.379L47 174.5L49.4993 152.438L108.391 128L49.4993 103.562L47 81.5L67.4689 72.6214L118.198 111.109L110.034 48.1871L128 35L145.966 48.1871L137.802 111.109L188.531 72.6214L209 81.5L206.501 103.562L147.609 128L206.501 152.438L209 174.5L188.531 183.379L137.802 144.891L145.966 207.813Z" fill="#FBFCFF"/></svg>
  '';
  mkHeliumIconVariant =
    background: foreground:
    lib.replaceStrings
      [
        "#3450D1"
        "#FBFCFF"
      ]
      [
        background
        foreground
      ]
      heliumIcon;
  profileLauncher =
    name: background: foreground:
    let
      icon = "helium-${lib.toLower name}";
    in
    {
      "applications/${icon}.desktop".text = ''
        [Desktop Entry]
        Type=Application
        Name=Helium ${name}
        GenericName=Web Browser
        Exec=${config.home.homeDirectory}/bin/helium-profile ${name} %U
        Icon=${icon}
        Categories=Network;WebBrowser;
        Terminal=false
      '';
      "icons/hicolor/scalable/apps/${icon}.svg".text = mkHeliumIconVariant background foreground;
    };
in
{
  home.sessionVariables.BROWSER = "helium";
  home.packages = [ pkgs.helium ];

  xdg.dataFile = {
    "icons/hicolor/scalable/apps/helium.svg".text = heliumIcon;
  }
  // lib.optionalAttrs (osConfig.networking.hostName == "jacurutu") (
    {
      "applications/helium.desktop".source = pkgs.runCommand "helium.desktop" { } ''
        sed '/^\[Desktop Entry\]$/a NoDisplay=true' ${pkgs.helium}/share/applications/helium.desktop > "$out"
      '';
    }
    // profileLauncher "Personal" "#131315" "#d4d4de"
    // profileLauncher "Work" "#11213a" "#90bbff"
  );
}
