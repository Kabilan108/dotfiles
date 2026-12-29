{ ... }:
{
  selfhost.tailnetServices.jellyfin.port = 8096;

  fileSystems."/media" = {
    device = "/library";
    fsType = "none";
    options = [
      "bind"
      "_netdev"
    ];
    depends = [ "/library" ];
  };

  services.jellyfin = {
    enable = true;
    forceEncodingConfig = true;
    hardwareAcceleration = {
      enable = true;
      type = "nvenc";
      device = "/dev/nvidia0";
    };
    transcoding = {
      enableHardwareEncoding = true;
      enableToneMapping = true;
      hardwareDecodingCodecs = {
        h264 = true;
        hevc = true;
        hevc10bit = true;
        mpeg2 = true;
        vc1 = true;
        vp8 = true;
        vp9 = true;
        av1 = true;
      };
      hardwareEncodingCodecs.hevc = true;
    };
  };

  users.users.jellyfin.extraGroups = [
    "video"
    "render"
  ];

  systemd.services.jellyfin = {
    unitConfig.RequiresMountsFor = "/media";
    serviceConfig.DeviceAllow = [
      "/dev/nvidiactl rw"
      "/dev/nvidia-uvm rw"
      "/dev/nvidia-uvm-tools rw"
    ];
    environment.JELLYFIN_PublishedServerUrl = "https://jellyfin.sole-pierce.ts.net";
  };
}
