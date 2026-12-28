{ pkgs }:
let
  jellyfinAddress = "100.117.115.115";
  officeOrigin = "https://pipelines.office.bedsideinfo.org";
  atlasPort = 8303;

  listener = pkgs.writers.writePython3 "egress-listener" { } ''
    import selectors
    import socket
    import sys

    selector = selectors.DefaultSelector()
    for port in map(int, sys.argv[1:]):
        server = socket.create_server(
            ("::", port), family=socket.AF_INET6, dualstack_ipv6=True
        )
        selector.register(server, selectors.EVENT_READ)
    while True:
        for key, _ in selector.select():
            key.fileobj.accept()[0].close()
  '';

  links = {
    tailscale0 = {
      source4 = "198.51.100.1";
      source6 = "fd00:1::1";
      peers = [
        "${jellyfinAddress}/32"
        "100.71.183.33/32"
        "100.100.100.100/32"
        "fd7a:115c:a1e0::1/128"
      ];
    };
    lan0 = {
      source4 = "198.51.100.2";
      source6 = "fd00:2::1";
      peers = [
        "10.0.0.1/32"
        "192.168.7.7/32"
        "203.0.113.7/32"
        "2001:db8::7/128"
      ];
    };
    tun-moberg = {
      source4 = "198.51.100.3";
      source6 = "fd00:3::1";
      peers = [ "10.1.10.20/32" ];
    };
  };
in
pkgs.testers.runNixOSTest {
  name = "executor-egress";
  nodes.machine =
    { config, lib, ... }:
    {
      imports = [
        ../machines/tleilax/executor.nix
        ../machines/tleilax/moberg-vpn.nix
        ../machines/tleilax/network.nix
        ../modules/nixos/tailnet-services.nix
      ];

      options.age.secrets = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            freeformType = lib.types.attrs;
            options.path = lib.mkOption {
              type = lib.types.str;
              default = "/dev/null";
            };
          }
        );
      };

      config = {
        tleilax.executor.localServices.atlas = atlasPort;

        networking.enableIPv6 = lib.mkForce true;
        services.tailscale.enable = lib.mkForce false;
        services.openvpn.servers.moberg.autoStart = lib.mkForce false;
        virtualisation.oci-containers.containers.executor-v2.autoStart = false;
        systemd.services.tailscale-serve-config.wantedBy = lib.mkForce [ ];

        environment.systemPackages = [
          pkgs.netcat-openbsd
          pkgs.util-linux
        ];

        environment.etc."executor-environment.json".text =
          builtins.toJSON config.virtualisation.oci-containers.containers.executor-v2.environment;

        systemd.services.egress-peers = {
          wantedBy = [ "multi-user.target" ];
          after = [ "nftables.service" ];
          path = [ pkgs.iproute2 ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = ''
            ip netns add peers
            ip -n peers link set lo up
            ${lib.concatStrings (
              lib.mapAttrsToList (name: link: ''
                ip link add ${name} type veth peer name ${name} netns peers
                ip link set ${name} up
                ip -n peers link set ${name} up
                ip addr add ${link.source4}/32 dev ${name}
                ip addr add ${link.source6}/128 dev ${name} nodad
                ip -n peers route add ${link.source4}/32 dev ${name}
                ip -n peers -6 route add ${link.source6}/128 dev ${name}
                ${lib.concatMapStrings (address: ''
                  ip -n peers addr add ${address} dev ${name} ${lib.optionalString (lib.hasInfix ":" address) "nodad"}
                  ip route replace ${address} dev ${name} src ${
                    if lib.hasInfix ":" address then link.source6 else link.source4
                  }
                '') link.peers}
              '') links
            )}
          '';
        };

        systemd.services.egress-remote = {
          wantedBy = [ "multi-user.target" ];
          after = [ "egress-peers.service" ];
          requires = [ "egress-peers.service" ];
          serviceConfig = {
            NetworkNamespacePath = "/run/netns/peers";
            ExecStart = "${listener} 80 443 8096";
          };
        };

        systemd.services.egress-local = {
          wantedBy = [ "multi-user.target" ];
          serviceConfig.ExecStart = "${listener} 443 ${toString atlasPort} 8304 9999";
        };
      };
    };

  testScript = ''
    import json

    def reaches(user, address, port):
        status, _ = machine.execute(
            f"setpriv --reuid={user} --regid={user} --clear-groups nc -z -w 2 {address} {port}"
        )
        return status == 0

    allowed = [
        ("${jellyfinAddress}", 443),
        ("127.0.0.1", ${toString atlasPort}),
        ("127.0.0.1", 8304),
        ("10.1.10.20", 443),
        ("203.0.113.7", 443),
    ]
    refused = [
        ("${jellyfinAddress}", 80),
        ("${jellyfinAddress}", 8096),
        ("100.71.183.33", 443),
        ("100.71.183.33", 8096),
        ("100.100.100.100", 443),
        ("fd7a:115c:a1e0::1", 443),
        ("2001:db8::7", 443),
        ("::1", ${toString atlasPort}),
        ("10.0.0.1", 443),
        ("192.168.7.7", 443),
        ("10.1.10.20", 80),
        ("127.0.0.1", 443),
        ("127.0.0.1", 9999),
    ]

    machine.wait_for_unit("multi-user.target")
    machine.wait_until_succeeds("nc -z -w 2 ${jellyfinAddress} 443", timeout=30)
    machine.wait_until_succeeds("nc -z -w 2 127.0.0.1 9999", timeout=30)

    with subtest("Executor reaches exactly its allowed destinations"):
        for address, port in allowed:
            assert reaches(940, address, port), f"Executor cannot reach {address}:{port}"
        for address, port in refused:
            assert not reaches(940, address, port), f"Executor reached {address}:{port}"

    with subtest("another user reaches the refused listeners, so the refusals come from the rules"):
        machine.succeed("nft delete table ip egress")
        for address, port in refused:
            assert reaches(1234, address, port), f"no listener answers on {address}:{port}"

    with subtest("Executor's own table refuses them without the host egress table"):
        for address, port in refused:
            assert not reaches(940, address, port), f"Executor reached {address}:{port}"

    with subtest("the Jellyfin address is refused off the tailscale interface"):
        machine.succeed(
            "ip netns exec peers ip addr add ${jellyfinAddress}/32 dev lan0",
            "ip route replace ${jellyfinAddress}/32 dev lan0 src ${links.lan0.source4}",
        )
        assert reaches(1234, "${jellyfinAddress}", 443)
        assert not reaches(940, "${jellyfinAddress}", 443)

    with subtest("private app fetch is enabled and host-side origins exclude Jellyfin"):
        environment = json.loads(machine.succeed("cat /etc/executor-environment.json"))
        assert environment["EXECUTOR_APPS_ALLOW_PRIVATE_FETCH"] == "true"
        origins = json.loads(environment["EXECUTOR_URL_ALLOW_HTTP_ORIGINS"])
        assert sorted(origins) == sorted([
            "http://127.0.0.1:${toString atlasPort}",
            "${officeOrigin}",
        ]), origins
  '';
}
