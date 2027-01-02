# bin

useful bash tools. some of these are used as part of my desktop env others are just clis.

- [agent-op](./agent-op) runs `op` as the host's 1Password agent service account
  without putting the token or secret values in an agent's transcript. It allows
  `run`, `whoami`, `vault list`, `item list`, `item create` and `item edit`.

  `item create` and `item edit` write only to the Agent Tools and Moberg Dev
  vaults. That list only guards against mistakes: the service account's grants in
  1Password decide which writes succeed. Field values come from stdin as a JSON
  object of field label to string, never from arguments:

  ```sh
  printf '%s' "$payload" | agent-op item create --vault "Agent Tools" \
    --title "CI deploy key" --category "API Credential" [--tags a,b] [--url URL]
  printf '%s' "$payload" | agent-op item edit --vault "Agent Tools" "CI deploy key"
  ```

  Categories are API Credential, Password, Login and Secure Note. On create, the
  built-in fields `username`, `password`, `credential`, `hostname` and
  `notesPlain` keep their types and every other field is concealed. Create refuses
  a title already in the vault, ignoring ASCII case. Edit changes the values of
  existing fields only: the item (by id, or by title ignoring ASCII case) and each field
  (by id or label) must match exactly one entry, and items with passkeys or files
  are refused. Both print the item id, title, vault and field labels, and suppress
  provider diagnostics to keep secret values out of logs. They cannot delete items, add or
  rename fields, or manage 1Password Environments. The duplicate check and the
  edit's read and write are separate op calls, so a concurrent writer can slip
  between them.

- [tf](./tf) runs terraform for Moberg's `moberg-mcp-terraform` with the state
  backend's credentials. Run it from anywhere inside that checkout, in the
  dev-server shell, where `terraform` comes from:

  ```sh
  cd dev-server/moberg-mcp-terraform/environments/penn/ks
  tf init
  tf plan
  ```

  The checkout must be the `moberg-mcp-terraform` directory at the top of a
  dev-server checkout (the main one or an attached one), and both origins must
  be the Moberg Bitbucket repositories. tf takes `TF_VAR_VAULT_ADDRESS`,
  `TF_VAR_VAULT_TOKEN`, `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` from that
  dev-server's `config/infrastructure.env.op` and ignores its other lines. It
  passes them to `agent-op run`, so the values exist only in that terraform
  process and its children (providers, `local-exec`). Anywhere else tf refuses
  and reads nothing. `terraform` itself and an interactive
  `direnv`/`.envrc` setup are unaffected. `tf --tf-help` prints the usage.

- [agent-ibmcloud](./agent-ibmcloud) runs `ibmcloud` for agents in their own
  session:

  ```sh
  agent-ibmcloud resource groups
  agent-ibmcloud plugin install container-registry
  ```

  It sets `IBMCLOUD_HOME` to `$XDG_STATE_HOME/agent-ibmcloud` (default
  `~/.local/state/agent-ibmcloud`, mode 700), clears every inherited
  `IBMCLOUD_*` and `BLUEMIX_*` variable, and turns off tracing and the version
  check. Before a command that needs a session, it checks the stored session
  with `ibmcloud iam oauth-tokens` (which refreshes it when it can) and, only if
  that fails, logs in to `https://cloud.ibm.com` with `--no-region`. The login
  gets the API key from `agent-op run` with
  [config/agent-ibmcloud/api-key.env.op](../config/agent-ibmcloud/api-key.env.op)
  (`op://Moberg Infra/IBM Cloud Agents/credential`) in `IBMCLOUD_API_KEY`, in the
  login process's environment only. The command you asked for then runs on the
  stored session. Help, version, `plugin`, `config` and `logout` skip the
  check. It refuses `login` and `iam oauth-tokens`, which would print tokens.
  `agent-ibmcloud --agent-help` prints the usage.

  The separation covers state, not security. Interactive `ibmcloud` keeps
  `~/.bluemix`, and dev-server jobs keep whatever home they set; neither sees the
  agent session, and the agent session never sees theirs. Any process running
  as kabilan can still read the agent home's tokens, so the IAM access of the
  IBM Cloud Agents key is the real limit. All agents share one session, so
  `agent-ibmcloud target -r ...` or `-g ...` changes the default for every
  agent: pass region, resource group and IDs on each command instead. The
  login targets no region and whatever account the key belongs to.

  Plugins live in the agent home too, so the ones installed for interactive use
  or by the dev-server's `install-ibm-plugins` are not there. Install each one
  the agents need with `agent-ibmcloud plugin install <name>` (the dev-server
  uses container-registry, kubernetes-service, code-engine and
  cloud-object-storage).

- [battery-watcher](./battery-watcher):
  monitors battery level and sends desktop notifications when low, critical, or fully charged.

- [brightctl](./brightctl):
  controls brightness using acpilight's `xbacklight` utility.

- [burst](./burst) runs a project command locally or in a disposable Modal VM.
  See the [burst skill](../agents/skills/burst/SKILL.md) for what can go to Modal, how to run a job and how to set up a project.

- [cmp-branches](./cmp-branches):
  compares all local git branches with a reference branch, showing ahead and behind commits.

- [git-extract](./git-extract):
  extracts a subdirectory from a remote git repo using sparse checkout, without cloning the whole thing.

- [tkncount](./tkncount):
  counts tokens in stdin using anthropic’s token-counting API.

- [monitorctl](./monitorctl) controls the AOC CU34G2XP and the Dell S2721HN and
  S2721H over the display cable. `monitorctl` shows each connected monitor's
  brightness and contrast, and the AOC's color temperature. Commands act on
  every connected monitor; `--monitor DP-13` (a connector or a monitor id)
  limits them to one and can be repeated.

  `monitorctl temp user`, `monitorctl temp srgb` and `monitorctl temp warm` select
  the AOC's saved settings. `monitorctl temp cycle` steps through them in
  that order. The monitor remembers each preset's brightness. The CLI refuses
  brightness changes in sRGB.

  Set a level with `monitorctl brightness 20` or `monitorctl contrast 50`.
  Signed steps such as `monitorctl brightness -5` stop at 0 and 100 and keep
  the difference between two monitors. `monitorctl brightness ID=25 ID=15` sets
  each monitor to its own level. Add `--json` to any command for `monitors`,
  each with `id`, `monitor`, `connector`, `temperature`, `brightness`,
  `contrast` and `brightness_locked`, and `failures`. One monitor failing does
  not stop the others: with `--json` it is listed in `failures`, otherwise the
  command prints the error and exits nonzero. If every monitor fails, the
  command exits nonzero either way.

  `monitorctl picture` shows the current settings alongside three saved
  profiles: day (user, brightness 72, contrast 50), evening (warm, 36, 50)
  and night (warm, 12, 45) on the AOC. The Dells have their own levels and no
  color preset. Reading changes nothing. `monitorctl picture apply
  night` selects the profile's preset first, then sets brightness and
  contrast, and checks each write. `monitorctl picture save evening` stores
  the monitor's current settings as that profile and writes nothing to the
  monitor. `monitorctl picture brightness 40`, `picture contrast +5` and
  `picture temp warm` behave like the plain commands. With `--json`, every
  picture command adds `modes` (user, warm and srgb, or empty) and `profiles`
  to each monitor. An sRGB profile's brightness is never written and never
  compared.

  Saved profiles live in `$XDG_CONFIG_HOME/monitorctl/<id>.json`. The id comes
  from the EDID vendor, product code and serials, so each monitor keeps its
  own profiles across ports. Saves replace the file atomically. A malformed
  file is an error, reported before the monitor is touched.

  Jacurutu supplies `ddcutil` and loads `i2c-dev`. Enable DDC/CI under Extra
  on the AOC. Two monitors that report the same id are refused.

- [pathurl](./pathurl):
  converts a file path to a file:// url, useful for easy copy-paste.

- [phone-cam](./phone-cam):
  takes photos and records silent video on sietch using the spare Galaxy S10+. For live viewing, see the [agent-phone skill](../agents/skills/agent-phone/SKILL.md).

- [pickers](./pickers):
  uses fzf to select directories or ssh hosts, and opens them in a new or split tmux window.

- [sessionizer](./sessionizer):
  fleet-aware tmux session manager and project directory jumper; the Go source is in [packages/sessionizer](../packages/sessionizer). It lists sessions and unused project directories from reachable machines: the current session first, then favorites, then sessions by when you last visited them, then directories with this machine's first. Rows stay put while the picker is open, and the cursor starts on the previous session. Tab and Shift-Tab cycle the machine filter, Ctrl-S cycles all/sessions/directories, and Ctrl-F (or `f` in normal mode) pins a favorite to the top; favorites live in `~/.local/state/sessionizer/favorites.json`. A remote session shows through a local proxy session (`sessionizer-<host>`) whose pane is a tmux client of that host; M-s inside it opens the local picker, every other key goes to the remote tmux, and the remote prefix + d closes it.

- [share-pagebin](./share-pagebin):
  Scout's "Share on PageBin" action (`modules/home/scout.nix`). Publishes each file given as an argument with link visibility and prints one viewer URL per line on stdout. A file that already has a PageBin receipt gets an update, so its URL stays the same; if that artifact expired or was deleted on the server, the file is published again under a new URL. Files whose link is owner-only, archived or past its share expiry are refused instead of reopened.

- [volctl](./volctl):
  adjusts audio volume and mute/unmute status with notifications; handles mic as well.

- [flake-update-pr](./flake-update-pr):
  sietch's weekly job. Updates the flake locks in a fresh worktree, builds the hosts, and opens a PR. See `docs/flake-update.md`.

- [flake-lock-verify](./flake-lock-verify):
  run on jacurutu before merging a flake update PR. Checks that each changed input moves forward along the ref it tracks and that its narHash matches the source GitHub or GitLab serves.
