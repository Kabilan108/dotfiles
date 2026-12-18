{ pkgs }:
let
  inherit (pkgs) lib;
  pin = builtins.fromJSON (builtins.readFile ./darkline-version.json);
  inherit (pin) version;
  name = "darkline-${version}-linux-x64.tar.gz";
  releaseFile =
    sha256: file:
    pkgs.fetchurl {
      url = "https://anoma.ly/release/darkline/files/${sha256}/${file}";
      inherit sha256;
    };
  tarball = releaseFile pin.sha256 name;
  sums = releaseFile pin.sumsSha256 "SHA256SUMS";
  signature = releaseFile pin.signatureSha256 "SHA256SUMS.sig";
in
pkgs.stdenv.mkDerivation {
  pname = "darkline";
  inherit version;
  src = tarball;
  sourceRoot = ".";

  nativeBuildInputs = with pkgs; [
    autoPatchelfHook
    makeWrapper
    openssl
  ];
  buildInputs = [ pkgs.stdenv.cc.cc.lib ];
  runtimeDependencies = map lib.getLib (
    with pkgs;
    [
      alsa-lib
      fontconfig
      libGL
      libpulseaudio
      libx11
      libxcursor
      libxi
      libxkbcommon
      libxrandr
      sane-backends
      vulkan-loader
      wayland
    ]
  );

  postUnpack = ''
    openssl pkeyutl -verify -rawin -pubin -inkey ${./darkline-signing-key.pub} -in ${sums} -sigfile ${signature}
    grep -qxF '${pin.sha256}  ${name}' ${sums}
  '';

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 darkline $out/bin/darkline
    install -Dm755 darkline-desktop $out/libexec/darkline-desktop
    makeWrapper $out/libexec/darkline-desktop $out/bin/darkline-desktop \
      --set READER_DISABLE_UPDATES 1

    install -Dm644 anomaly.darkline.desktop $out/share/applications/anomaly.darkline.desktop
    substituteInPlace $out/share/applications/anomaly.darkline.desktop \
      --replace-fail 'GenericName=@GENERIC@' 'GenericName=PDF Reader' \
      --replace-fail 'Comment=@COMMENT@' 'Comment=A free, native PDF reader and editor' \
      --replace-fail 'Exec=darkline-desktop' "Exec=$out/bin/darkline-desktop"
    cp -r icons $out/share/icons

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    $out/bin/darkline --version | grep -qF ${lib.escapeShellArg version}
  '';

  passthru = { inherit tarball sums signature; };

  meta = {
    description = "Darkline PDF reader and editor, from Anomaly's signed Linux release";
    homepage = "https://github.com/anomalyco/darkline";
    license = with lib.licenses; [
      mit
      asl20
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "darkline-desktop";
    platforms = [ "x86_64-linux" ];
  };
}
