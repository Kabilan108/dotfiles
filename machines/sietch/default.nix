{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/pagebin-r2
    ../../modules/nixos/selfhost
  ];

  networking.hostName = "sietch";
  nixpkgs.config.android_sdk.accept_license = true;

  boot.initrd.kernelModules = [
    "nvidia"
    "nvidia_modeset"
    "nvidia_uvm"
    "nvidia_drm"
  ];
  boot.loader.systemd-boot.configurationLimit = lib.mkForce 8;

  dotfiles.docker.rootlessDevelopment.enable = true;
  dotfiles.mobergTailscale.enable = true;
  services.teamviewer.enable = true;

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 22 ];

  services.tailscale.extraSetFlags = lib.mkForce [ "--operator=" ];
  services.tailscale.openFirewall = true;
  systemd.services.tailscaled.environment.TS_DEBUG_PRETENDPOINT = "68.80.119.91:41641";

  hardware.bluetooth.powerOnBoot = lib.mkForce false;

  nix.settings = {
    substituters = [ "https://cache.nixos-cuda.org" ];
    trusted-public-keys = [
      "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
    ];
  };

  systemd.slices = {
    nix = {
      unitConfig.X-StopOnRemoval = false;
      sliceConfig = {
        CPUWeight = 20;
        MemoryMax = "48G";
        MemorySwapMax = "8G";
      };
    };
    system.sliceConfig.MemoryLow = "2G";
    user.sliceConfig.MemoryLow = "3G";
    "user-1000" = {
      overrideStrategy = "asDropin";
      sliceConfig.MemoryLow = "3G";
    };
  };
  systemd.services.nix-daemon.serviceConfig.Slice = "nix.slice";
  systemd.services."user@".serviceConfig.MemoryLow = "3G";
  systemd.user.slices = {
    session.sliceConfig.MemoryLow = "512M";
    app.sliceConfig.MemoryLow = "2560M";
  };
  systemd.user.units = {
    "t3-code.service" = {
      overrideStrategy = "asDropin";
      text = ''
        [Service]
        MemoryLow=2G
      '';
    };
    "stillsuit-shell.service" = {
      overrideStrategy = "asDropin";
      text = ''
        [Service]
        MemoryLow=512M
      '';
    };
  };

  systemd.services.disable-wifi = {
    description = "Disable the Wi-Fi radio on sietch";
    wantedBy = [ "multi-user.target" ];
    after = [ "NetworkManager.service" ];
    requires = [ "NetworkManager.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.networkmanager}/bin/nmcli radio wifi off";
      RemainAfterExit = true;
    };
  };

  boot.zswap.enable = true;

  services.below.enable = true;
  systemd.services.below.serviceConfig = {
    ExecStart = lib.mkForce [
      ""
      (lib.concatStringsSep " " [
        "${lib.getExe pkgs.below} record"
        "--collect-io-stat"
        "--compress"
        "--dict-compress-chunk-size 16"
        "--retain-for-s ${toString (14 * 24 * 60 * 60)}"
        "--store-size-limit ${toString (10 * 1024 * 1024 * 1024)}"
      ])
    ];
    Group = "wheel";
    LogsDirectoryMode = "0750";
    UMask = "0027";
  };

  services.earlyoom = {
    enable = true;
    freeMemThreshold = 10;
    freeSwapThreshold = 10;
    extraArgs = [
      "--prefer"
      "^[.]?(rustc|clippy-driver|cc1|cc1plus|clang([+][+]|-[0-9]+)?|lto1|ld|ld[.]bfd|mold|ld[.]mold|wild|ld[.]wild|lld|ld[.]lld|rust-lld)(-wrapped)?$"
      "--avoid"
      "^(niri|Xwayland|t3|claude|codex|agy|[0-9]+[.][0-9]+[.][0-9]+|sshd.*|[.]?tailscaled.*|[.]?quickshell.*|nix-daemon|dockerd|cli-proxy-api)$"
    ];
  };

  programs.steam.enable = true;
  programs._1password.enable = true;
  environment = {
    systemPackages = with pkgs; [
      openrgb-with-all-plugins
      prismlauncher
      jdk25
      pkgsCuda.blender
    ];
  };

  systemd.tmpfiles.rules = [
    "d /vault/userdata/tracer-ingest 0755 kabilan users -"
    "d /vault/userdata/tracer-ingest/jacurutu 0755 kabilan users -"
    "z /var/lib/vaultwarden 0700 root root -"
    "d /vault/userdata/vms 0755 kabilan users -"
    "d /vault/cache 0755 kabilan users -"
    "d /vault/cache/mbx 0755 kabilan users -"
  ];

  home-manager.users.kabilan = {
    home.packages = [
      inputs.mr-boxington.packages.${pkgs.stdenv.hostPlatform.system}.mbx
      (pkgs.writeShellScriptBin "ld.wild4" ''
        exec ${pkgs.wild}/bin/ld.wild "$@" --threads=4
      '')
    ];

    xdg.configFile."mbx/config.toml".text = ''
      cache_dir = "/vault/cache/mbx"

      [gc]
      max_total_size = "250GiB"

      [scheduler]
      cpus = 24
      memory = "36GiB"
    '';

    dotfiles.opencodeBrowse.relay = "forwarded";

    systemd.user.slices.vms = {
      Unit.Description = "VMs started by agents";
      Slice = {
        CPUQuota = "1600%";
        MemoryMax = "28G";
        MemorySwapMax = "0";
      };
    };

    dotfiles.services = {
      agent-phone.enable = true;
      dictator.capture.enable = true;
      flake-update.enable = true;
      jetkvm-update-check.enable = true;
      moberg.devMaintenance.enable = true;
      moberg.devCheckouts.enable = true;
      moberg.eboostReviewerReport.enable = true;
      t3-code = {
        enable = true;
        android.enable = true;
      };
      wayvnc.enable = true;
    };

    programs.tracer.settings.archive.annotatable_roots = [ "/vault/userdata/tracer-ingest" ];

    dotfiles.wallpaper.lockscreen = "$HOME/dotfiles/wallpapers/uwide/lucy.png";
  };

  age.secrets = lib.mkIf config.dotfiles.backup.enable {
    backup-smb.file = ../../secrets/backup/sietch-smb.age;
    backup-restic.file = ../../secrets/backup/sietch-restic.age;
  };
  dotfiles.backup = {
    enable = true;
    nas = {
      address = "10.0.0.240";
      share = "backup-sietch";
      credentialsFile = config.age.secrets.backup-smb.path;
    };
    passwordFile = config.age.secrets.backup-restic.path;
    timer = {
      OnCalendar = "*-*-* 09:00:00 UTC";
      RandomizedDelaySec = "30m";
      Persistent = "true";
    };
    statusReceive = [ "jacurutu" ];
    jobs = {
      files.paths = [
        "/vault/notes/coppermind"
        "/vault/userdata/media"
      ];
      services = {
        paths = [ "/vault/userdata/hark-server" ];
        exclude = [ "/vault/userdata/hark-server/hark.sqlite*" ];
        sqlite.hark = {
          database = "/vault/userdata/hark-server/hark.sqlite";
          user = "hark";
        };
      };
    };
  };

  services = {
    hardware.openrgb.enable = true;
    resolved.enable = true;
    openssh = {
      enable = true;
      openFirewall = false;
      settings.PasswordAuthentication = false;
      settings.KbdInteractiveAuthentication = false;
    };
  };
}
