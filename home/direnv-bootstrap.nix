{
  writeShellApplication,
  writeText,
  python3,
  git,
  direnv,
}:
let
  projects = writeText "trusted-projects.json" (
    builtins.toJSON {
      dotfiles = "refs/remotes/origin/nixos";
    }
  );
in
writeShellApplication {
  name = "direnv-bootstrap";
  runtimeInputs = [
    git
    direnv
  ];
  text = ''
    exec ${python3}/bin/python3 -I ${./direnv-bootstrap.py} ${projects}
  '';
}
