let
  port = 8340;
  root = "/vault/userdata/fleet-files";
in
{
  selfhost.tailnetServices.fleet-files.port = port;

  systemd.tmpfiles.rules = [ "d ${root} 0755 kabilan users -" ];

  services.nginx = {
    enable = true;
    virtualHosts.fleet-files = {
      listen = [
        {
          addr = "127.0.0.1";
          inherit port;
        }
      ];
      serverName = "_";
      inherit root;
      extraConfig = ''
        access_log off;
        autoindex off;
        location ~ /\. {
          return 404;
        }
      '';
    };
  };
}
