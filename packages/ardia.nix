{ pkgs }:
let
  inherit (pkgs) lib;
  pin = builtins.fromJSON (builtins.readFile ./ardia-version.json);
  inherit (pin) version;
  release = "https://github.com/ardia-browser/ardia/releases/download/v${version}";
  name = "Ardia-${version}-linux-x64.tar.xz";
  manifestUrl = "${release}/Ardia-${version}-linux-update.txt";
  manifest = pkgs.fetchurl {
    url = manifestUrl;
    hash = pin.manifestHash;
  };
  signature = pkgs.fetchurl {
    url = "${manifestUrl}.sig";
    hash = pin.signatureHash;
  };
  rpath = import ./chromium-library-path.nix { inherit pkgs; };
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "ardia";
  inherit version;
  src = pkgs.fetchurl {
    url = "${release}/${name}";
    inherit (pin) hash;
  };

  nativeBuildInputs = with pkgs; [
    makeWrapper
    openssl
    patchelf
  ];
  buildInputs = with pkgs; [
    adwaita-icon-theme
    glib
    gtk3
    gtk4
    gsettings-desktop-schemas
  ];

  preUnpack = ''
    openssl pkeyutl -verify -pubin -inkey ${./ardia-signing-key.pem} -rawin \
      -in ${manifest} -sigfile ${signature}
    digest=$(sha256sum "$src" | cut -d' ' -f1)
    grep -Fx "tarball ${name} $digest $(stat -c %s "$src")" ${manifest}
  '';

  installPhase = ''
    runHook preInstall

    app=$out/lib/ardia
    mkdir -p $out/bin $out/share
    cp -a lib $out/
    cp -a share/{applications,icons} $out/share/
    rm "$app"/ardia-update{,-verify} "$app/libvulkan.so.1"
    echo nix > "$app/package-manager"
    ln -s ${lib.getLib pkgs.vulkan-loader}/lib/libvulkan.so.1 "$app/libvulkan.so.1"

    for elf in "$app"/{ardia,chrome_crashpad_handler,chrome-sandbox}; do
      patchelf --set-interpreter ${pkgs.bintools.dynamicLinker} --set-rpath "$app:${rpath}" "$elf"
    done

    makeWrapper "$app/ardia-launch" "$out/bin/ardia" \
      --prefix LD_LIBRARY_PATH : "$app:${rpath}" \
      --suffix PATH : "${lib.makeBinPath [ pkgs.xdg-utils ]}" \
      --prefix XDG_DATA_DIRS : "$XDG_ICON_DIRS:$GSETTINGS_SCHEMAS_PATH:${pkgs.addDriverRunpath.driverLink}/share"
    substituteInPlace $out/share/applications/*.desktop \
      --replace-fail 'Exec=ardia' "Exec=$out/bin/ardia"

    runHook postInstall
  '';

  dontPatchELF = true;
  dontStrip = true;

  meta = {
    description = "Chromium browser with a tab sidebar and built-in uBlock Origin";
    homepage = "https://github.com/ardia-browser/ardia";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "ardia";
    platforms = [ "x86_64-linux" ];
  };
}
