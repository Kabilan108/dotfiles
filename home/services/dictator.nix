{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.services.dictator;
  systemName = pkgs.stdenv.hostPlatform.system;
in
{
  imports = [ inputs.dictator.homeManagerModules.dictator ];

  options.dotfiles.services.dictator = {
    enable = lib.mkEnableOption "Dictator voice typing daemon and desktop app";

    activeProvider = lib.mkOption {
      type = lib.types.enum [
        "openai"
        "siren"
      ];
      default = "siren";
      description = "Transcription provider selected in Dictator's generated configuration.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.dictator = {
      enable = true;
      package = inputs.dictator.packages.${systemName}.default;
      gui.enable = true;
      osd.enable = true;
      displayServer = "wayland";
      logLevel = "INFO";
      environmentFile = "/run/agenix/secrets/dictator-env";
      settings = {
        api = {
          active_provider = cfg.activeProvider;
          timeout = 60;
          providers = {
            openai = {
              endpoint = "https://api.openai.com/v1/audio/transcriptions";
              key = "\${env:OPENAI_API_KEY}";
              model = "gpt-4o-transcribe";
            };
            siren = {
              endpoint = "https://siren.sole-pierce.ts.net/v1/audio/transcriptions";
              key = "\${env:SIREN_API_KEY}";
              model = "CohereLabs/cohere-transcribe-2.0";
              send_vocabulary = false;
              live_preview = true;
            };
          };
        };
        enable_osd = true;
        notifications = "errors_only";
        audio.max_duration_min = 15;
        typing = {
          shortcut = "ctrl_shift_v";
          niri_app_shortcuts."com.t3tools.T3Code" = "ctrl_v";
        };
      };
    };

    systemd.user.services.dictator.Unit.X-Restart-Triggers = [
      config.home.file."${config.xdg.configHome}/dictator/config.json".source
    ];
  };
}
