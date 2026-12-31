{ pkgs }:
let
  inherit (pkgs) lib;
  pin = builtins.fromJSON (builtins.readFile ./bleed-version.json);
  inherit (pin) version;
  appRedirect = pkgs.writeText "bleed-index.html" ''
    <!doctype html>
    <meta charset="utf-8">
    <meta http-equiv="refresh" content="0; url=/app">
    <title>Bleed</title>
    <a href="/app">Open Bleed</a>
  '';
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "bleed";
  inherit version;
  src = pkgs.fetchurl {
    url = "https://github.com/anomalyco/bleed/releases/download/v${version}/Bleed-linux-x86_64.tar.gz";
    inherit (pin) hash;
  };
  nativeBuildInputs = [
    pkgs.autoPatchelfHook
    pkgs.makeWrapper
  ];
  buildInputs = [ pkgs.stdenv.cc.libc ];
  dontConfigure = true;
  dontBuild = true;
  installPhase = ''
    runHook preInstall

    dist=$out/share/bleed/dist
    mkdir -p "$dist"
    cp -r usr/share/bleed/public/. "$dist"
    chmod -R u+w "$dist"
    cp -r usr/share/bleed/dist/. "$dist"
    cp ${appRedirect} "$dist/index.html"
    install -Dm644 usr/share/bleed/LICENSE "$out/share/licenses/bleed/LICENSE"

    install -Dm755 usr/bin/bleed "$out/libexec/bleed"
    makeWrapper "$out/libexec/bleed" "$out/bin/bleed" \
      --set-default BLEED_DIST "$dist" \
      --set-default BLEED_CHROME ${lib.getExe pkgs.chromium}

    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    "$out/bin/bleed" --version
    test -s "$out/share/bleed/dist/app.html"
    test -s "$out/share/bleed/dist/index.html"
    test -s "$out/share/bleed/dist/editor.wasm"
    test -s "$out/share/bleed/dist/data/fonts-catalog.json"
  '';
  meta = {
    description = "Headless CLI, MCP server and web editor for the Bleed design tool";
    homepage = "https://github.com/anomalyco/bleed";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "bleed";
    platforms = [ "x86_64-linux" ];
  };
}
