{
  niri,
  python3,
  systemd,
  wl-mirror,
  writeShellApplication,
}:

writeShellApplication {
  name = "stillsuit-display";
  runtimeInputs = [
    niri
    python3
    systemd
    wl-mirror
  ];
  text = ''
    exec python3 -P ${./bin/stillsuit-display} "$@"
  '';
}
