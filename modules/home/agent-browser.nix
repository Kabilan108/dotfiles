{
  config,
  lib,
  pkgs,
  ...
}:
let
  miseConfigDir = "${config.home.homeDirectory}/dotfiles/config/mise";
  launcher = pkgs.writeShellScriptBin "agent-browser" ''
    if [ -n "''${AGENT_BROWSER_MISE_LAUNCHED:-}" ]; then
      echo "agent-browser: mise has no agent-browser binary for the locked version; check config/mise/registry.yaml" >&2
      exit 127
    fi
    export AGENT_BROWSER_MISE_LAUNCHED=1
    export MISE_GLOBAL_CONFIG_FILE=${lib.escapeShellArg "${miseConfigDir}/config.toml"}
    export MISE_CEILING_PATHS="$PWD"
    export AGENT_BROWSER_EXECUTABLE_PATH=${lib.getExe pkgs.helium}
    export PATH=${lib.makeBinPath [ pkgs.ffmpeg-full ]}:"$PATH"
    exec ${lib.getExe pkgs.mise} exec --locked -- agent-browser "$@"
  '';
in
{
  home.packages = [
    pkgs.mise
    launcher
  ];

  home.activation.removeLegacyPnpmAgentBrowser = lib.hm.dag.entryAfter [ "installPackages" ] ''
    legacy=${lib.escapeShellArg "${config.home.homeDirectory}/.local/share/pnpm/bin/agent-browser"}
    if [ -e "$legacy" ] || [ -L "$legacy" ]; then
      $DRY_RUN_CMD ${pkgs.coreutils}/bin/env \
        PNPM_HOME=${lib.escapeShellArg "${config.home.homeDirectory}/.local/share/pnpm"} \
        PATH=${
          lib.makeBinPath [
            pkgs.nodejs_24
            pkgs.coreutils
          ]
        }:${config.home.homeDirectory}/.local/share/pnpm/bin:"$PATH" \
        ${lib.getExe pkgs.pnpm} remove -g agent-browser
    fi
  '';

  xdg.configFile."mise".source = config.lib.file.mkOutOfStoreSymlink miseConfigDir;
}
