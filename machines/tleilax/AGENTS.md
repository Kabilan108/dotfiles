# tleilax notes

## System and network

- tleilax builds from a bare `nixosSystem` in `flake.nix`, without the desktop modules or the shared overlays. Build atlas with `callPackage` from the atlas input and the Pi's own package set, as `atlas.nix` does, not from an overlay.
- Use only root's Nix here: do not make kabilan a trusted user or add a binary cache beyond cache.nixos.org. Nothing that sietch signs or serves may be trusted on this host.
- Bind every service to loopback. A tailnet-reachable one also sets `selfhost.tailnetServices.<name>.port`, and the tailnet policy (`docs/tailscale-policy.jsonc`) must let `tag:credentials` advertise it.
- Give atlas no tailnet service and no state. Only Executor on this box calls it, so the Jira and Bitbucket tokens never leave the Pi; each request carries its credentials in X-Atlas headers, and its MCP server mode skips the update check and the disk cache.
- Keep IPv6 off in `network.nix`, so the egress filter has no LAN IPv6 prefix to chase.
- `gateway` in `network.nix` is 10.0.0.1, the Xfinity router's default address, allowed for DNS and DHCP. Update it if the home LAN subnet changes.
- Install sessionizer in the home bin directory as well as the system packages; the laptop's picker attaches there. Its config offers only the home directory with `max_depth = 0`: of what deploy-gate lets the agent key run, only the inventory carries the picker's previews, and opening a session uses Tony's login connection.

## Boot (hardware.nix, disko.nix)

- After changing `configTxt`, the firmware or u-boot, copy `system.build.raspberryPiFirmware` to the boot partition by hand. It is copied once at install; rebuilds update only extlinux and the kernels.
- Keep `enable_uart=1` and `avoid_warnings=1` in `configTxt`. u-boot needs the UART whether or not anything uses it, and without the second the firmware draws over the kernel's framebuffer.
- Keep the HDMI console (tty0) last in `boot.kernelParams`, so the disk passphrase prompt shows on screen.
- Keep adiantum, nhpoly1305, nhpoly1305_neon and chacha20 in `boot.initrd.luks.cryptoModules`. Kernel 6.18 has no poly1305 module to list; adiantum and nhpoly1305 pull in libpoly1305 themselves.
- Keep the initrd modules: pcie_brcmstb, reset_raspberrypi, xhci_pci, usb_storage and uas because the SSD sits behind the PCIe USB 3 controller, genet and broadcom for Ethernet and its PHY.
- The `device` in `disko.nix` matters only when formatting. The installed system finds its partitions by GPT label.

## Executor v2 (executor.nix, moberg-vpn.nix)

- To update Executor, bump the image tag, then re-pin the digest. Each beta release is a new tag.
- Keep `--stop-timeout=30` above Executor's shutdown grace. On SIGTERM the Executor host gives workerd 15 seconds before killing it, and Podman's default of 10 would kill the container first. Raise it if that grace period grows.
- `SuccessExitStatus=1` is on podman-executor-v2 because Executor exits 1 whenever that grace runs out, which happens on any stop while a client holds a stream open (the nightly backup and deploys hit it about half the time). Without it each such stop alerts. A crash that exits 1 no longer alerts, so the unit forces `Restart=always`: with oci-containers' `on-failure` that crash would also leave Executor down.
- Keep `EXECUTOR_APPS_PLATFORM = "false"` until Tony decides otherwise. Since beta.88 new-format apps run unless it is exactly `false`. Those apps get raw access tokens and arbitrary npm dependencies, and the platform's registry proxy opens a loopback TCP port, which breaks the one-listener rule for host networking.
- Reject IPv6 in the `executor` nftables chain; do not drop it. workerd tries a name's next address only after a connection fails, so a drop hangs until timeout. The mounted gai config prefers IPv4 for the same reason.
- Keep `jellyfinServiceAddress` in `executor.nix` pinned to the virtual IPv4 of `svc:jellyfin`. Recreating the service can change that address. Check it before deploying or if calls time out.
- Keep Jellyfin out of `EXECUTOR_URL_ALLOW_HTTP_ORIGINS`. That list grants host-side MCP imports and OAuth access. App requests use `EXECUTOR_APPS_ALLOW_PRIVATE_FETCH`, so nftables limits private destinations for all apps sharing Executor's UID.
- Route only the office subnet (10.1.10.0/24) through the Moberg VPN. Pushed routes and DNS are ignored on purpose; the office names resolve on public DNS. The profile is tleilax's own "tony2" credential, encrypted on jacurutu to this host and the YubiKeys.

## Crash forensics (crash-forensics.nix)

- ramoops reserves 2 MiB at 0x0b000000, clear of the CMA pool at 0x37200000 and of u-boot's kernel and initrd load area, which ends near 0x4400000 with the 27 MB initrd of November 2026. Move it if the initrd grows past about 130 MB or the u-boot environment changes.
- `RuntimeWatchdogSec` is 15s, the BCM2835 watchdog's limit. Without it a hang lasts until someone pulls the power.
- previous-boot-check fails on purpose when the previous boot logged nothing from `systemd-shutdown`, so fleet-alert reports the unclean end. Don't test for journald's "Journal stopped" instead: journald also logs it when the initrd hands over to the real root.
- `health-report` is what jacurutu's agent key may read here (ADR 0011). Add readings and unit names to it, never another unit's log lines: Executor's logs can carry request details.
- The vitals service runs as root because `vcgencmd` needs `/dev/vchiq`, which only root can open.

## Alerts (alerts.nix)

- Send only the unit name and its result to Hark, never log lines. The webhook belongs to a service integration that only tleilax can decrypt.
- fleet-alert skips Podman's transient healthcheck units (`<64-hex container id>-<hex>.service`). They fail when a check fires while the container stops, and their names change with every container, so `exclude` can't list them.
- Keep `fleet-alert@` free of default dependencies, and only order it after `sysinit.target` and `network-online.target`, never want or require them. Every service's `OnFailure=` starts it, and a job that pulls in `sysinit.target` during boot queues every unit that target wants again, so a unit failing there (systemd-coredump-register since the December 2026 nixpkgs update) fails and alerts in a loop and the boot never finishes. `tests/fleet-alert.nix` reproduces it.
- `alerts.nix` excludes systemd-coredump-register, which fails on every boot: systemd 262's socket-based systemd-coredumpd skips itself on kernels without `PIDFD_INFO_COREDUMP_SIGNAL` (6.18 lacks it), and the register unit is bound to it. Crash dumps still go through the older pipe `core_pattern`. Remove the exclusion once tleilax's kernel has the flag and `systemd-coredump --check-requirements` exits 0 there.
- Skip self-alerting units through `dotfiles.alerts.exclude`, not a per-unit drop-in. A systemd drop-in cannot clear `OnFailure=`, because it is a dependency.
