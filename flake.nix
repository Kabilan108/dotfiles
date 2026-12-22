{
  description = "kabilan's dotfiles";

  outputs =
    {
      self,
      nixpkgs,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      overlays = [
        (final: _prev: {
          ghostty = inputs.ghostty.packages.${final.stdenv.hostPlatform.system}.default;
          ardia = import ./packages/ardia.nix { pkgs = final; };
          chatgpt-desktop = import ./packages/chatgpt-desktop.nix { pkgs = final; };
          darkline = final.callPackage "${inputs.darkline}/packaging/nix/package.nix" { };
          grok-bot = import ./packages/grok-bot.nix { pkgs = final; };
          helium = import ./packages/helium.nix { pkgs = final; };
          modretro-chromatic-plugin = import ./packages/modretro-chromatic-plugin.nix { pkgs = final; };
          opencode-browse = import ./packages/opencode-browse.nix { pkgs = final; };
        })
        (import ./packages/security-overrides.nix)
        inputs.pagebin.overlays.default
        inputs.atlas.overlays.default
        inputs.hark.overlays.default
        inputs.scout.overlays.default
        inputs.tracer.overlays.default
        inputs.atuin.overlays.default
      ];

      configurationRevision = {
        system.configurationRevision = self.rev or self.dirtyRev or null;
      };

      makeSystem =
        {
          name,
          modules ? [ ],
        }:
        nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [
            {
              nixpkgs = {
                hostPlatform = system;
                config = {
                  allowUnfree = true;
                };
                inherit overlays;
              };
            }
            configurationRevision
            (./. + "/machines/${name}")
            ./configuration.nix
            ./user.nix
            ./modules/nixos/docker.nix
            ./modules/nixos/fleet.nix
            ./modules/nixos/repos-mount.nix
            ./modules/nixos/backup
            ./modules/nixos/deploy
            ./modules/nixos/moberg-vpn.nix
            ./modules/nixos/moberg-tailscale.nix
            inputs.stylix.nixosModules.stylix
            ./modules/nixos/theme.nix
            ./modules/nixos/virt-manager.nix
            ./modules/nixos/teamviewer.nix
            ./modules/nixos/syncthing.nix
            ./modules/nixos/helium.nix
            ./modules/nixos/modretro-chromatic.nix
            ./modules/nixos/desktop-wayland.nix
            inputs."niri-flake".nixosModules.niri
            ./modules/nixos/wayland/niri.nix
          ]
          ++ modules;
        };
    in
    {
      nixosConfigurations = {
        sietch = makeSystem {
          name = "sietch";
          modules = [
            ./modules/nixos/nvidia.nix
            ./modules/nixos/xbox-controller.nix
          ];
        };
        jacurutu = makeSystem { name = "jacurutu"; };
        tleilax = nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [
            {
              nixpkgs = {
                hostPlatform = "aarch64-linux";
                overlays = [ (import ./packages/security-overrides.nix) ];
              };
            }
            configurationRevision
            ./machines/tleilax
          ];
        };
      };

      templates.devshell = {
        path = ./templates/devshell;
        description = "Flake with a dev shell for x86_64 and aarch64 Linux, loaded by direnv";
      };

      devShells.${system}.default =
        let
          pkgs = import nixpkgs {
            inherit system overlays;
            config.allowUnfree = true;
          };
        in
        pkgs.mkShell {
          DOTFILES_QML_IMPORT_PATH = "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml:${pkgs.quickshell}/lib/qt-6/qml";
          COMMENT_LINT_GRAMMARS = pkgs.linkFarm "comment-lint-grammars" (
            map
              (name: {
                name = "${name}.so";
                path = "${pkgs.tree-sitter-grammars."tree-sitter-${name}"}/parser";
              })
              [
                "nix"
                "bash"
                "python"
                "qmljs"
                "javascript"
                "typescript"
                "go"
                "lua"
                "kdl"
                "toml"
                "yaml"
                "json"
              ]
          );
          packages = [
            (pkgs.python3.withPackages (ps: [
              ps.jsonschema
              ps.tree-sitter
            ]))
            pkgs.quickshell
            pkgs.sway
            pkgs.jq
            pkgs.ripgrep
            pkgs.libnotify
            pkgs.nixfmt
            pkgs.statix
            pkgs.deadnix
            pkgs.shellcheck
            pkgs.prek
            pkgs.nodejs
            pkgs.qt6.qtdeclarative
          ];
        };
    };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    darkline = {
      url = "github:anomalyco/darkline/production";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ghostty = {
      url = "github:ghostty-org/ghostty/v1.4.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    "niri-flake" = {
      url = "github:sodiboo/niri-flake";
      inputs.niri-unstable.url = "github:niri-wm/niri";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    try = {
      url = "github:tobi/try";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    atlas = {
      url = "github:kabilan108/atlas";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    dictator = {
      url = "github:kabilan108/dictator";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disktree = {
      url = "github:Kabilan108/disktree";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hark = {
      url = "github:Kabilan108/hark";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    omasnap = {
      url = "github:Kabilan108/omasnap/niri-native";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    omarecord = {
      url = "github:Kabilan108/omarecord";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pagebin = {
      url = "github:Kabilan108/pagebin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    scout = {
      url = "github:Kabilan108/scout";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    siren = {
      url = "github:kabilan108/siren";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    baliset = {
      url = "github:kabilan108/baliset";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tracer = {
      url = "github:kabilan108/tracer";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    atuin.url = "github:atuinsh/atuin/v18.27.0";
    mr-boxington = {
      url = "github:jdx/mr-boxington";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
}
