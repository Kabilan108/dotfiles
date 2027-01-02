# Scripts notes

## agent-op

- Do not treat `agent-op` as a security boundary. Agents run as the token file's owner; the service account's vault grants are what limit them. The script exists to keep the token and secret values out of agent transcripts, and its vault list for `item create` and `item edit` only catches mistakes. A write succeeds only where Tony has given the service account write access.
- Send item field values to op and jq only on stdin, never as arguments (including jq's `--arg`), and pipe them with printf rather than a here-string. Other processes can read a process's arguments, and bash writes a large here-string to a temporary file.
- Build `item edit`'s input from the item's own `op item get` output with only the named values changed. op replaces the whole item with a piped template, so a partial template would delete the other fields. op also drops passkeys on that rewrite, which is why items with passkeys are refused.
- Give the service-account token only to the op process `agent-op` starts for one command; never export it in a shell profile or pass it to the command op runs. While the variable is set, op signs in as the service account, so a profile export would silently switch Tony's own op sessions.
- Clear inherited OP_ variables with the `${!OP_@}` expansion, not compgen. The bash that env finds may lack the completion builtins.
- Review the argument checks after any op upgrade that changes its flag parser or env-file expansion. They mirror op's parsing: op expands dollar variables in env files from its own environment (which holds the token), takes a bare word before the separator as the command, and lets a value-taking flag consume the next argument even when it is the separator.

## tf and agent-ibmcloud

- Keep tf's checks on the checkout's path and both origins. They are what keeps the backend credentials from going to a terraform run in some other project, and `git rev-parse` alone would accept a copy or fork.
- Copy only the four backend keys from `infrastructure.env.op` into tf's temporary env file. The dev-server file can hold references for other tools, and `op run` would resolve and export every line it is given.
- Keep the `env -u AWS_SESSION_TOKEN -u AWS_SECURITY_TOKEN` in front of terraform. The S3 backend sends an inherited session token with the static COS HMAC keys, and the request then fails to authenticate.
- Give agent-ibmcloud's login the key only through `agent-op run` and `IBMCLOUD_API_KEY`. `ibmcloud login --apikey` would put it in the process arguments, which other processes can read.
- Keep the agent key's reference in `config/agent-ibmcloud/api-key.env.op`, not in the dev-server's env file. That item is for agents only and can be rotated or revoked without touching interactive or job credentials.
- Hold `login.lock` across agent-ibmcloud's session check and login. Parallel agents with no session would otherwise each log in and overwrite the shared config file.
- Keep `IBMCLOUD_TRACE=false` exported. Tracing prints API request diagnostics into the agent's transcript, and `agent-ibmcloud config --trace true` can save it in the agent home. The variable is meant to override that saved setting; the precedence has not been tested against a live request.

## burst

- Base local capacity on available memory and pressure stalls. Parallel builds can stall sietch on memory and disk with cores idle, and swap stays full after the pressure passes.
- Keep Modal out of sietch's Nix store. Never copy back VM store outputs or use Modal as a remote builder. Agents hold the Modal login and Nix trusts builder results without checking signatures. A compromised builder could change what sietch deploys.
- Run VM commands as `dev` under `tini` and `setsid` with default signal dispositions. Scout's process tests depend on a non-root user, orphan reaping, a session and normal signal handling, which a plain Modal exec doesn't provide.
- Keep Bash as the VM's `/bin/sh`. Debian's dash dropped signal masks in Scout's process tests.
- Use `wild` from nixpkgs because mbx's own download loses the Nix library paths. Include clang because mbx invokes the linker through it.
- Bump `BASE_VERSION` when changing the base image or its setup script. Otherwise burst can extend a saved project image built on the old base.
- Sync source with `rsync --checksum` and omit `--times`. Preserving timestamps on unchanged files keeps Cargo from recompiling them after each upload.
- Keep Modal calls inside `Cloud` so we can switch providers when the credits run out.

## monitorctl

- Keep model-specific controls and preset restrictions in `monitorctl` and report them to the Stillsuit Picture panel. Two monitors can use different control codes for the same preset name.
- Use the monitor's EDID identity for saved profiles and resolve its current I²C bus before each operation. Ports and bus numbers can change, and two monitors of the same model need separate profiles. If the identity is ambiguous, refuse the write.
- Verify controls on each new model before exposing them in Picture. The AOC CU34G2XP locks brightness in sRGB and remembers brightness separately for each preset. Other models may behave differently. The Dell S2721HN and S2721H take brightness and contrast; their color presets are untested, so they are not offered.
- Talk DDC directly to a monitor behind a DisplayPort MST dock. ddcutil 3.0.2 reports no monitor on those buses, although the monitors answer. Read their EDID as one combined write-and-read transfer; the dock returns nothing usable to a separate write and read.

## Other scripts

- `try-session` reads `TRY_BIN` and `TRY_PATH` from the `try-session.env` file that `home/shell.nix` writes under the XDG config directory, not from the environment. It runs in a tmux popup, and a long-lived tmux server never sees session variables added after it started.
- Rebuild sietch before expecting a change to `flake-update-pr` to run. `home/services/flake-update.nix` starts a Nix store copy of the script, so the weekly job never runs whatever an agent left in sietch's checkout.
- Keep `JOB_BUDGET` in `flake-update-pr` below `TimeoutStartSec` in `home/services/flake-update.nix`. The job makes three builds of up to `BUILD_TIMEOUT` (3 h) each when caches miss; the 9 h budget leaves one hour of the unit's 10 h for reporting and cleanup. Raising the build timeout, the budget or the number of host builds means raising the unit timeout too.
- In `update-app-pins`, exit 75 (EX_TEMPFAIL) only for a failure systemd should retry by itself; today that is a failed fetch. `home/services/update-app-pins.nix` sets `RestartForceExitStatus = [ 75 ]` with a 15 minute delay, and every other exit status waits for Tony.
- End every command that can fail inside `review` and `pin` in `rebuild` with `|| return 1`. `rebuild` calls `review` from an `if`, and Bash turns errexit off inside a function called from a condition, so `set -e` does not stop it there.
- Keep the terminal check at the top of `edit-block-list`. agenix replaces a secret's whole contents from stdin when stdin is not a terminal, and this command exists to edit the current list. To replace the list wholesale, call agenix directly.
- Never rsync into /vault/userdata/tracer-ingest on sietch, and never rewrite session frontmatter there without merging tags. `tracer-digest` keeps its processed state only in the `wiki:compiled` tag, which survives re-pushes because the receiver of a tracer push unions tags; a raw rsync overwrote them and made every session reprocess.
- Call `obsidian-reconcile` after writing a vault file from outside Obsidian, and ignore its exit status. Obsidian's file watcher misses some external writes (a mount and inotify race), which leaves the file out of metadataCache and hides it from task queries and TaskNotes. A fresh Obsidian launch scans the whole vault, so the script exits 0 when obsidian-cli is missing; it exits 1 when the eval call fails. Delete the script and its calls in `tracer-digest` and `meeting-minutes` once Obsidian's watcher is fixed.
- Bump `GENERATION_VERSION` in `meeting-minutes` whenever a prompt or a validation rule changes. Cached results are keyed on it, so a forgotten bump serves stale minutes.
- Before adding a name to `CODEX_EXPECTED_TOOLS` in `meeting-minutes`, check that the tool cannot act on the world. The current set passed for these reasons under Codex 0.166: exec runs JavaScript in an isolate with no file system or network and can call only the nested tools in the set; apply_patch is refused by the read-only sandbox with approvals off; the MCP resource readers have no servers configured; the last one is a clock. Codex 0.166 also keeps unified_exec on whatever the config says, and it is `shell_tool` in `CODEX_DISABLED_FEATURES` that removes the command tool. `docs/meeting-minutes.md` (Isolation) covers the rest.
- Report Siren progress in `meeting-minutes` through `set_phase` when the phase changes, not only through `update_status`. The phase must reach the durable job state as well as the current-status projection, or a shell reload erases the visible stage.
- Give `sync-agent-skills` no external command that Home Manager activation lacks. Activation (`home/shell.nix`) runs it with a PATH of bash, coreutils, diffutils, findutils, gettext, gnugrep, gnused, jq, ncurses and nix: no awk and no hostname. That is why it parses frontmatter with Bash builtins and reads its host name from the fleet.json that `modules/home/fleet.nix` generates. Add anything else to the PATH in `home/shell.nix`.
- Keep `--no-verify` on the commit in `mise-update`. `home/services/mise-update.nix` runs it with a PATH that has neither prek nor direnv, and every hook in `prek.toml` runs through `direnv exec`, so the hooks can only fail there. The script checks the lock itself by installing both tools with `--locked` and running them.
- Change `uses_cpa` and `cpa_command` in `tmux-resurrect-agents` together with the wrappers in `modules/home/cpa-clients.nix`. The wrappers exec the real binary, so tmux-resurrect saves the binary's command line; the script detects a wrapped agent from the environment the wrapper exported (the CPA base URL for claude, `CPA_API_KEY` for codex) and strips the leading model_provider override that codex-cpa adds itself.
- Exit nonzero from `share-pagebin` when any file fails, even if others were shared. Scout copies nothing and shows only stderr after a nonzero exit, so the URLs printed for the files that worked are lost; that is acceptable only because sharing again is safe: a file with a receipt goes through `pagebin update`, which keeps its URL.
- Avoid Bash completion builtins such as compgen in `phone-cam`. `writeShellApplication` in `home/services/agent-phone.nix` runs it with a Bash that lacks them, so the script can pass when run directly and still fail once packaged.
