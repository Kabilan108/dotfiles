---
paths:
  - machines/tleilax
  - lib/fleet.nix
  - docs/tailscale-policy.jsonc
  - modules/nixos/deploy/gate.sh
---

# Credential services run on tleilax, which sietch and agents reach only through three fixed commands

Replaces 0003, which let jacurutu's agent key only start a deploy or list sessions; an unattended daily health check could not log in, because Tony's YubiKey logins need a touch.

sietch runs coding agents as Tony's user, so anything sietch can log in to, decrypt or build for is within an agent's reach. Executor v2 and atlas, which hold third-party credentials, therefore run on a separate Raspberry Pi instead of beside the agents on sietch, where Executor v1 ran. Only jacurutu reaches tleilax: Tony's YubiKeys log in, and the laptop's agent key can run, through deploy-gate, exactly `deploy-trigger`, the sessionizer inventory, or `health-report`. The report is read-only and prints only uptime, the boot list, previous-boot-check's output, vitals lines, failed unit names and pstore file names; giving the agent key a shell or a general read-only journal lost because Executor's own logs could carry request details.

## Consequences

- sietch has no SSH key tleilax accepts, no tailnet grant to it except `svc:executor-v2`, no secret recipient on its files, and no binary cache or build that tleilax trusts. A change that adds any of these reverses the decision.
- Anything added to `health-report` reaches every agent on jacurutu. Keep it to readings and unit names, never another unit's log lines.
- tleilax builds its own aarch64 closures, so deploys are slow.
- No coding agent work runs on tleilax, and agents cannot unlock it after a reboot.
