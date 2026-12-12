# Agent usage plugin

This plugin shows Codex, Claude Code, and Antigravity (`agy`) subscription
limits across local CLI profiles. Its helper never modifies the monitored profiles. OAuth tokens stay
inside the collector and never enter QML, process arguments, logs, or the
returned snapshot.

## Account discovery

The configured `homeDir` contributes the ambient profiles:

| Provider | Config directory |
|---|---|
| Codex | `<homeDir>/.codex` |
| Claude Code | `<homeDir>/.claude` |
| Antigravity | `<homeDir>/.gemini/antigravity-cli`, listed only when `agy` is installed |

agy keeps its Google sign-in in the system keyring rather than in its config
directory, so Antigravity has only the default account: no shadow or explicit
accounts.

The collector also scans `shadowRoot`. A directory named `codex--rani` is a
direct `CODEX_HOME`. For `claude--work`, the collector accepts both supported
layouts:

- A direct Claude config directory containing `.credentials.json`.
- A T3Code-style whole home containing `.claude/.credentials.json`.

The second form matches T3Code's `HOME` isolation without treating `HOME` as
Claude's general profile selector. Explicit accounts should use `configDir`
for a direct `CODEX_HOME` or `CLAUDE_CONFIG_DIR`. Use `homeDir` only when the
directory is deliberately a whole CLI home; the collector derives `.codex` or
`.claude` beneath it.

```nix
settings.accounts = [
  {
    id = "claude-work";
    provider = "claude";
    label = "Work";
    configDir = "/home/kabilan/.claude-work";
  }
  {
    id = "codex-lab";
    provider = "codex";
    label = "Lab";
    homeDir = "/home/kabilan/.shadow-homes/codex-lab";
  }
];
```

Profiles that resolve to the same provider and config directory are
deduplicated. Explicit IDs use lowercase letters, numbers, dots, and hyphens.

## Provider probes

- Codex makes a private, short-lived `CODEX_HOME` containing an `auth.json`
  clone with its refresh token removed, blocks token-refresh network requests,
  runs the installed `codex app-server`, and reads `account/read` plus
  `account/rateLimits/read`. App-server state is discarded with the private
  directory, so polling cannot write into, lock, or rotate credentials for the
  monitored profile. If its access token needs renewal, normal CLI use must
  refresh it before usage polling can resume.
- Claude reads `<configDir>/.credentials.json` and calls Anthropic's OAuth
  usage endpoint without following redirects. An expired or absent access
  token is not refreshed by the plugin. Opening Claude Code refreshes the
  CLI-owned sign-in.
- Antigravity runs the installed `agy -p /usage --output-format json`, the
  non-interactive usage report, following CodexBar's print-mode source. agy
  1.2.2 and later require a CSRF token on their local quota server, and agy
  does not expose it. The run uses a private working directory, sends agy's
  log there with `--log-file`, sets `AGY_CLI_DISABLE_AUTO_UPDATE=true`, and puts
  failing `open`/`xdg-open` launchers first on `PATH`, so a probe can neither
  update agy nor open a sign-in page. The collector requires agy 1.1.11 or
  later, because older builds can send an unknown slash command to a model as a
  prompt. When signed out, agy prints a sign-in URL and waits a minute. The
  collector watches stderr for that request, stops the process group at once,
  and reports `Run agy to sign in`; stderr is never returned. When agy cannot
  reach the keyring it writes `cache/antigravity-keyring-unavailable` in its
  config directory and then ignores a valid keyring sign-in, so the collector
  skips agy and reports `Waiting for the keyring` while the session bus shows
  the Secret Service absent or holding only locked items (as at login,
  before gnome-keyring starts). A sign-out with that marker present reports
  `agy is skipping the keyring`; deleting the marker restores the sign-in. The
  collector never deletes it. Each report shows
  the Gemini and Claude + GPT families with their 5-hour and weekly windows,
  plus any model-specific family such as Gemini 4 Argon. As in CodexBar, a
  family whose every window is still unused stays hidden until it is used,
  unless every family is unused.

The service requests a snapshot when it starts and about every five minutes
after that. Each interval is randomized by up to 10% in either direction, so
machines polling the same account drift apart. Opening the panel requests
another snapshot; the helper reuses provider results younger than 180 seconds.
The panel refresh button forces a provider request and bypasses that cache.
The bar reads the shared service snapshot and does not poll on its own.

When a provider request fails (rate limiting, another HTTP error, a timeout, or
no network) after an earlier successful read, the helper keeps returning the
last good windows with `status: "ready"`, `stale: true`, a `staleReason`, and
the `fetchedAt` time of that last success. The bar keeps its percentages and
the panel shows the reason and the age of the data. An HTTP 429 from Claude
also starts a per-account backoff: the helper honours `Retry-After` (seconds or
an HTTP date), and otherwise waits 300 seconds, doubling on each further 429 up
to an hour. Polls during the backoff reuse the last result without a network
request, and `retryAt` reports when the next request may go out. The panel
refresh button skips the doubling backoff but never a `Retry-After` window. A
successful read clears the backoff.

## Presentation

The bar shows the overall Weekly quota remaining for each reporting default
Codex and Claude account. Antigravity appears in the panel only. Shorter windows and model-specific limits remain in
the panel. Signed-out providers, shadow accounts, and accounts without an
overall Weekly window do not add marks or affect the bar value. Refreshing
keeps the last snapshot visible until its replacement arrives.

The panel is one `ShellPlate` at the theme panel width. Its header shows the
refresh state (refreshing, partial update, update failed, or the snapshot age)
beside the refresh button. Each account block has its provider mark, name and a
detail line (shadow label, plan, or a lone quota family such as Gemini), then
one meter per reported window: name, a segmented bar that fills to the
percentage remaining, "N% left", and the reset time. The name and reset columns
are sized panel-wide from the longest current text, so bars stay aligned and
nothing is cut off. Windows from several quota families get a family label
above their meters. A rate limit or failed request shows inline on the affected
account with its age, retry countdown and a retry button; stale meters dim.
Signed-out, expired, empty and unavailable accounts show a short description
instead of meters. Remaining at or below 12% is drawn in the warning color.
The provider marks use
the supplied `codex.svg`, `claude.svg`, and `antigravity.svg` assets. The
Antigravity mark is the arch from CodexBar's logo (MIT) with a plain gradient,
because Qt's SVG renderer does not support the original's masks and filters.
