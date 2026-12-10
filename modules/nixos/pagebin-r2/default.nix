{
  config,
  lib,
  pkgs,
  ...
}:
let
  mirror = "/vault/userdata/pagebin-r2";
  sync = pkgs.writeShellApplication {
    name = "pagebin-r2-sync";
    runtimeInputs = [ pkgs.rclone ];
    runtimeEnv = {
      PAGEBIN_R2_CREDENTIALS = config.age.secrets.pagebin-r2.path;
      PAGEBIN_R2_BUCKET = "pagebin-artifacts";
      PAGEBIN_R2_MIRROR = mirror;
    };
    text = builtins.readFile ./pagebin-r2-sync.sh;
  };
in
{
  age.secrets.pagebin-r2.file = ../../../secrets/backup/sietch-pagebin-r2.age;

  systemd.tmpfiles.rules = [ "d ${mirror} 0700 root root -" ];

  dotfiles.backup.jobs.pagebin = {
    paths = [ mirror ];
    prepare = lib.getExe sync;
  };
}
