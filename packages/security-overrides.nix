_final: prev: {
  teamviewer =
    if prev.lib.versionAtLeast prev.teamviewer.version "15.84.7" then
      throw "Remove the obsolete security override for teamviewer"
    else
      prev.teamviewer.overrideAttrs (old: {
        version = "15.84.7";
        src = prev.fetchurl {
          url = "https://dl.teamviewer.com/download/linux/version_15x/teamviewer_15.84.7_amd64.deb";
          hash = "sha256-k9y6KcCTCxzlsLM14OCBUPsuDaI/T5nCHENGwOzIF8o=";
        };
        buildInputs = old.buildInputs ++ [
          prev.libxkbfile
          prev.libxshmfence
        ];
        autoPatchelfIgnoreMissingDeps = [ "libQt6WlShellIntegration.so.6" ];
      });
}
