---
name: fleet
description: Use when a task involves a machine in the fleet (jacurutu, sietch, tleilax), and before building, compiling or testing a Nix package or system config, to pick the host that should do it.
---

## Fleet

Fleet configuration lives in `~/dotfiles`, a NixOS flake whose main branch is
`nixos`. All three machines build from the root `flake.nix` and its one lock:
sietch and jacurutu through `makeSystem`, tleilax (aarch64) from
`machines/tleilax`.

Read `~/.config/fleet/computers.md` first. It is generated from
`lib/fleet.nix` and lists every machine's role, tailnet address, repo roots,
and which machines it may SSH into. Scripts read the same data from
`~/.config/fleet/fleet.json` (`self`, `machines`, `devices`); use it instead
of hardcoding host names or IPs.

For work involving `dar-es-balat`, NAS services, or the boundary between LAN
and tailnet access, also read `~/dotfiles/docs/nas-network-policy.md` before
inspecting or changing policy.

## Access

- Access is directional. Only SSH toward machines listed under "can ssh
  into" for the machine you are on. Never SSH toward jacurutu.
- **Agents always use the `<host>-agent` aliases** (e.g. `ssh sietch-agent
  '<command>'`). They authenticate with this machine's restricted agent key
  in BatchMode: no YubiKey touch, no prompts, no hangs. Plain `ssh <host>` is
  the human path (hardware key, lands in the host's `main` tmux session); keep
  it out of scripts.
- One-off commands (`ssh <host>-agent '<cmd>'`) bypass tmux. For interactive
  or long-running work, run it inside that host's tmux
  (`ssh <host>-agent 'tmux new-session -d -s <name> "<command>"'`) and report
  the session name so the user can attach.
- From a remote tmux view, `M-s` returns to the local machine's session
  picker, and a plain detach (prefix+d) returns to the session you came from.

## Changing and rebuilding machines

- Fleet machines are NixOS. Configuration changes go through `~/dotfiles`,
  never ad-hoc edits to system files. The registry (`lib/fleet.nix`) drives SSH
  config, authorized keys, host colors, `computers.md`, and who deploys to
  whom; change it there and rebuild.
- When a change needs a rebuild, the default is to tell Tony with
  `notify-send` and leave the rebuild to him.
- Make a fleet-wide change once, in one checkout. A branch or a separate
  worktree is fine, and is often what Tony asks for.
- On any branch other than `nixos`, commit and push freely, so Tony can review
  and merge on GitHub instead of hunting for worktree paths.
- You may push to `nixos`. Nothing builds an unsigned commit: hosts deploy
  only tags Tony signed, and `rebuild` lists unsigned commits and asks first.
- Anything new that acts on a push to `nixos` (a CI build, a cache publish, an
  ACL apply) must first check for a signed tag against an allowed-signers list
  kept outside the branch, so a push can't approve itself. The check has to
  run outside the pushed code: the receiver on a host, or GitHub settings for
  CI. A workflow can't check its own trigger, because the push can edit the
  workflow. The binary cache publishes only from deploy tags, which only
  Tony's YubiKeys can create (`docs/security-hardening.md`, "Binary cache").
- Never copy or patch uncommitted edits into another machine's checkout.

## Deploying

Tony approves a commit for a set of hosts by signing one git tag,
`deploy/fleet/<UTC time>`, with his YubiKey. The `Hosts:` line in its message
names the hosts it approves, and a host builds only signed tags that name it.
Older `deploy/<host>/<UTC time>` tags still count when listing what changed,
and approve nothing.

- `deploy [HOST...]` runs on jacurutu; with no host it deploys jacurutu,
  sietch and tleilax. It fetches `origin/nixos`, lists the commits since the
  oldest of those hosts' last tags, asks once, signs one fleet tag (the
  YubiKey PIN and a touch) and pushes it with the same key (the PIN and a
  touch again, since only the repo's deploy keys may create deploy tags).
  Then it starts the sietch and tleilax receivers in parallel over SSH, their
  log lines prefixed by host, rebuilds jacurutu from the tagged commit, and
  ends with one result line per host. The tag also starts CI's binary cache
  publish. With nothing new for any host it skips the signing and only starts
  the deploys.
- Each YubiKey holds its own signer key: `yk-nfc-deploy` or `yk-nano-deploy`
  (`lib/fleet.nix` `deploy.signerYubiKeys` maps their serials). Without
  `--key`, `deploy` and `rebuild` run `deploy-key`, which reads the serials
  with `ykman list` and signs with the key that's plugged in. With both
  plugged in, or if ykman can't tell, they use `yk-nfc-deploy`. With neither
  plugged in they stop before asking; tell Tony which key to plug in.
  `--key` overrides the choice. A fleet deploy picks once, for its one tag,
  and the question names the key.
- Before jacurutu builds, `deploy-wait` checks for packages marked `# wait`
  in `ci/cache-packages` (niri, ghostty, dictator) that jacurutu would compile
  because neither its store nor the cache has them. It prints the Actions run
  and waits for those packages' `build <pkg>` jobs only. A failed job, a
  timeout or Ctrl-C asks whether to build locally. `--no-wait` skips the
  check.
- You may run `deploy` on jacurutu, but only Tony can touch the key, and the
  new keys also need their PIN typed in a terminal. Start it in a tmux pane he
  can attach to and tell him with `notify-send`. `--yes` skips the question,
  never the touch; pass it only after he approved the commit list in chat.
- The receiver (`deploy-receiver.service`) fetches GitHub into its own
  root-owned clone, checks the signature, and builds that exact commit. It
  never reads `~/dotfiles`, so an edit there deploys nothing.
- A host only moves forward: the signed commit must descend from the one it
  runs, including Tony's manual rebuilds, and its `flake.lock` must be
  complete. `deploy` holds jacurutu to the same rule, checked again under the
  switch lock; a refusal fails jacurutu alone. `deploy` always signs the tip of `origin/nixos`, so undo a bad
  change with a revert, which moves forward. Only when `nixos` itself was
  moved back or force-pushed does it take `deploy --allow-rollback`, which
  asks on the terminal even with `--yes`; that's Tony's call.
- sietch and tleilax take deploys. tleilax builds its own aarch64 closure, so
  its deploys are slow. Nothing else changes tleilax: no `nixos-rebuild
  --target-host`, no copied closures.
- `tleilax-agent` runs only two commands, `deploy-trigger` (what `deploy` uses)
  and sessionizer's inventory listing; it refuses everything else, including a
  shell. Don't try other commands there.
- `rebuild` is Tony's manual rebuild of the host he's on, from `~/dotfiles`.
  It lists the commits since the last tag naming that host and asks. On
  jacurutu, approving signs and pushes a fleet tag for jacurutu alone; the
  `[f]leet` answer signs it for every host, so a later `deploy` skips signing,
  but still rebuilds only jacurutu. A
  clean signed build waits for CI like `deploy` does and builds the commit
  the tag pointed at when it was checked, not the checkout, refusing a tag
  that was moved since; it doesn't check moving forward. Leave it to him.
- sietch's `~/dotfiles` still feeds `~/bin`, the agent configs and niri's
  `config.kdl` directly, so those change on `git pull` there, with or without
  a deploy. Pull it after a deploy so the two match.

## Placement

- sietch takes heavy or parallel agent work and anything needing `/vault`
  data; jacurutu takes interactive and desktop tasks only.
- tleilax is a locked-down Pi for credential services: Executor v2 and atlas
  run there. No agent work runs on it. sietch's
  only way in is the `svc:executor-v2` tailnet service: no SSH key, no other
  tailnet grant, no secret it can decrypt. Its secrets
  are encrypted to its host key and Tony's YubiKeys only.
- After a reboot tleilax waits at boot for its disk passphrase, which Tony
  types over SSH with a YubiKey (`ssh tleilax-unlock` at home,
  `ssh tleilax-unlock-away` through sietch). If tleilax is unreachable after a
  power cut, tell Tony; agents can't unlock it. Its failed units alert Tony in
  Hark under the "Fleet" project.
- Long jobs on sietch end with an artifact the user can find: a pagebin URL,
  a file path, or a Hark notification (see the notify skill).
- Builds synced to sietch go under `/vault/tmp/agent-builds/<project>/`, never `/home`
  (the root disk is small). Keep build output outside the source copy
  (`CARGO_TARGET_DIR` beside it, not inside): `nix develop path:<dir>` and
  `nix build path:<dir>` copy the whole directory into `/nix/store` each time it
  changes, so a `target/` inside it adds gigabytes per run.
- Check `df -h / /vault` before and after heavy work on sietch, and delete your build
  directories and store copies when the task ends.

## SSH from agent harness shells

Plain `ssh <host>-agent` works from agent sandboxes. If `Bad owner or permissions on ~/.ssh/config` comes up, look for regressions in `modules/home/fleet.nix` in `~/dotfiles` rather than reaching for `-F none` workarounds.
