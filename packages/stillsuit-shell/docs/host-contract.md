# Stillsuit host contract v1

This contract is the boundary between the Stillsuit host and trusted,
dotfiles-owned plugins. The host runs reviewed QML in-process. Manifest and
path validation contain mistakes; they are not a security sandbox.

The production config identity is canonical and stable. The host generates a
new `instanceId` for each process only for logs and diagnostics. Callers must
not select "the newest" instance as a correctness mechanism.

## Manifest and construction

The host accepts only manifests that validate against
`schemas/manifest.v1.json`. It also checks that every entry point resolves
below the plugin's validated package root, exists, and matches a declared kind. The host
rejects unknown kinds, unsupported `apiVersion` values, duplicate IDs, missing
dependencies, dependency cycles, and duplicate IPC targets.

### Core-owned panels

Production panel entry points are `Item` content with `hostedPanel: true`,
`implicitWidth`, `implicitHeight`, and `open(payload)` / `close()` methods.
They do not create a window or implement outside-click dismissal. The core
keeps one `PanelHost` per output and one selected bar panel shell-wide.
The host stays mapped at output size so reopening a panel skips the Wayland
configure round trip and buffer allocation. When closed it is transparent,
with an empty input region and no keyboard focus. Check `shown`, not `visible`,
to tell whether it has a panel. This costs graphics memory on each output.

Cached content switches in the existing host; while new content compiles the
previous panel remains visible. Outside press, outside wheel, and Escape
dismiss through `SurfaceRouter`. The bar remains outside the host input mask.
Bar actions send their `outputId` in the surface payload; moving the same panel
to another output is a single action.

A panel opens horizontally centered under its bar entry. The bar reports each
entry's center x per output through the host-injected `panelAnchors` facade
(`set(pluginId, outputId, resolver)` / `clear(pluginId, outputId)`, same
injection pattern as `widgetRegistrations`); the router queries the resolver at
present time. The position clamps to three spacing units from either output edge so
a panel near an edge is never cut off. Without an anchor — no bar entry, or a
surface opened purely via IPC — the panel falls back to the right edge.

A banner dismisses a non-notification panel on its own output, not another
output. There is no notification center or history. Quiet mode (an indefinite
switch on the bell and `toggleQuiet`) takes banners off screen at once and
holds non-transient rows, which replay as banners when quiet ends; critical
rows still show. Tooltips neither focus nor dismiss panels. Banners go to the notification's
saved output, else the focused output, minus any listed in the
`notifications.avoidOutputs` setting while another output remains.

### Core-owned menus

A menu entry point is `Item` content with `readonly property bool hostedMenu:
true`, `implicitWidth`, `implicitHeight`, and `open(payloadJson)` /
`close()` methods. Like a panel it creates no window. The core keeps one
`MenuHost` per output, and its surface stays mapped. Closed, it parks as a
1x1 surface on the bottom layer with an empty input mask, no keyboard focus, and
nothing drawn, so it neither takes input nor blocks direct scanout. Shown, it
covers the output on the overlay layer with exclusive keyboard focus, a dim
scrim, and the content centered horizontally with its top at 22% of the
output height. The host gives the content focus when it presents it. Content
stays transparent until the surface has grown, but it is never hidden: the
compositor can send keys before the surface grows, and only a visible item can
take them. A menu forwards that focus to its own field, for example by making
its root a `FocusScope` whose field sets `focus: true`. A menu should keep its
field ready to type into from `open()` on and not wait for its first paint. When the menu closes, the surface returns to its parked state and
releases keyboard focus, so the compositor returns it to the previously
focused window.

A compositor sends no frame callbacks to a parked surface it does not show,
such as one that last committed under a window, and Qt Wayland then stops
rendering and committing that window. Until the shown state reaches the
compositor, typed keys go to the previously focused window. If the render loop
has not touched a shown host within 50 ms, the host remaps its surface so the
shown state arrives on a fresh one. A host that rendered but has not grown
within 150 ms is remapped too.

A global menu is presented in the `MenuHost` of the output it was placed on
and moves between hosts like a hosted panel. At most one menu is shown.
Opening a menu dismisses the open panel; opening a panel or another menu
closes the open menu. Escape and a press outside the content close it
through `SurfaceRouter.dismissMenus()`. A change of the focused output closes
every menu placed on another output, including one whose content is still
loading, so a menu never appears on the output the user left. A banner does
not close a menu, so a notification arriving while the user types never
closes the launcher. `surfaceDismissPanels()` and bar background presses
dismiss panels and leave menus alone.

A shown menu may define `keepOpenOnToggle(payloadJson): bool`. A toggle on
the open menu with a payload calls it, and when it returns true the router
delivers the payload through `open(payloadJson)` instead of closing, so a
launcher toggled into another mode switches mode. Without the function a
toggle closes the menu.

A hosted panel's or menu's `open()`, `close()`, `keepOpenOnToggle()`, or a
handler that runs while its host presents it, such as `onParentChanged`, may
close or reopen its own surface through `context.actions`. The router treats
that as a cancellation of the request in progress: the request returns `ok`,
the newer open or close decides what is shown, and the contribution does not
enter `error`. Content destroyed by anything other than the router ends its
route and unloads its contribution, `keepLoaded` or not; the next open
constructs a fresh instance.

See `runtime-plugins.md` for mutable plugin discovery and `../src/ui/README.md`
for the shared component API. Theme compilation remains Nix-owned.

Each manifest declares construction scope per kind:

- `service` is always `global`.
- `bar` and `barWidget` are always `per-output`.
- `panel`, `overlay`, and `menu` declare `global` or `per-output`.

The host constructs every global service once and injects that instance into
consumers. A `Variants` owner may create per-output views, but it must not
create another service, timer, socket, watcher, recorder, or IPC handler for
each output.

Dynamic construction must handle `QQmlComponent.Loading`. The registry keeps
the `QQmlComponent` alive for as long as a registered widget can create visual
instances. A component is not registered until it reaches `Ready`.

The catalog hands the bar one registration object per plugin. It keeps that
same object for as long as the plugin's component, context, service, and
manifest signature stay the same. The bar compares registrations by identity,
and `WidgetSlot` ignores being handed its current registration again, so a
service state change or a catalog re-sync leaves existing widget instances in
place. Removals and replacements reach the bar immediately. Additions are
coalesced into the next event-loop turn.

Every `barWidget` entry point declares `required property string outputId` in
addition to its required `context` property and any required service. The bar
passes the owning window's output identity to `WidgetSlot`, and `WidgetSlot`
includes it in the initial-property map passed to `createObject`. Widgets must
not infer their output later from global focus state.

A widget with nothing to show declares `readonly property bool collapsed` and
sets it to true. `WidgetSlot` then hides the slot and gives it zero size, so
the bar reclaims the widget's width and the spacing around it. The widget stays
constructed and returns when `collapsed` goes false. Widgets must not hide
themselves with `visible`: the slot cannot tell an item hidden by its own
binding from one hidden because its parent is.

## Injected `HostContext`

Every entry point may declare `required property var context`. The host injects
one object with exactly these top-level properties:

```qml
QtObject {
  readonly property var theme
  readonly property QtObject compositor
  readonly property QtObject services
  readonly property QtObject panels
  readonly property QtObject logger
  readonly property QtObject settings
  readonly property QtObject profiles
  readonly property QtObject actions
  readonly property string instanceId
}
```

Plugins do not receive the composition root, registries, loaders, raw process
objects, or an unrestricted command runner.

### `theme`

`theme` is the read-only public view of the effective `theme.v2.json` record.
Its groups are `semantic`, `component`, `typography`, `metrics`, `motion`, and
`effects`, plus `schemaVersion` and `identity`. The raw `palette` is resolver
input and is deliberately absent from plugin contexts and the public theme
query. Plugins use component assignments or documented semantic roles. Theme
selection remains rebuild-time.

### `compositor`

`compositor` is a read-only Niri adapter with this shape:

```text
apiVersion: "1"
name: "niri"
revision: integer
outputs: OutputSnapshot[]
focusedOutputId: string
workspaces: WorkspaceSnapshot[]
windows: WindowSnapshot[]
lastFocusedWindowId: number | null
```

`lastFocusedWindowId` is the id of the window niri most recently flagged
focused. It is kept while keyboard focus is on a layer surface (a Stillsuit
menu or panel) or on no window, when no `windows[]` row has `is_focused`, and
becomes null once that window closes. The adapter derives it from the event
stream and reconciliation snapshots; nothing polls for it.

Snapshots contain plain data and no process handles. Plugin-specific view code
may filter or bind these records. Compositor mutations, when added, go through
named methods on `actions`; plugins cannot send raw `niri msg` arguments. The
mutations today are `actions.windowFocus(id)`, which focuses a window from a
`windows[]` snapshot (and so activates its workspace), and
`actions.workspaceFocus(id)`, which activates a workspace from a `workspaces[]`
snapshot on the output that owns it, focusing that output first when it is not
the focused one. Focusing the workspace that is already active and focused is
a no-op.

### `services`

`services` is a read-only registry facade:

```text
revision: integer
has(id: string): bool
get(id: string): QtObject | null
state(id: string): "unloaded" | "loading" | "loaded" | "error"
```

`get` returns only a declared dependency. It never creates a second service.
Each service publishes its own versioned, narrow contract.

### `panels`

`panels` is a read-only view of routing state:

```text
activeId: string
selectedId: string
selectedOutputId: string
focusedOutputId: string
isOpen(id: string): bool
state(id: string): "unloaded" | "loading" | "loaded" | "error"
```

`activeId` identifies the requested route. `selectedId` and `selectedOutputId`
identify the hosted panel actually displayed. Bar highlighting uses the latter
pair, so asynchronous replacement cannot highlight both entries or both outputs.
The facade does not mutate surfaces. Plugins use the typed `actions` methods.

### `logger`

The host binds every log record to the plugin ID and `instanceId`:

```text
debug(message: string): void
info(message: string): void
warn(message: string): void
error(message: string): void
```

Messages are text, not format strings or shell fragments.

### `settings`

`settings` is a read-only effective view:

```text
pluginId: string
values: object
paths: {
  configRoot: absolute string,
  dataRoot: absolute string,
  stateRoot: absolute string,
  packageRoot: absolute string
}
```

The host resolves the first three roots once from the isolated or real XDG
environment. `packageRoot` is the plugin's store path. Plugins must not rebuild
paths from `HOME`, mix XDG and project conventions, or write Home Manager-owned
defaults. Writable state uses a service-owned, versioned file below the
injected root.

The agent panel's command (an argv array) and working directory are the one
v1 runtime configuration exception. Its helper reads
`configRoot/agent-panel.json`; IPC still cannot change those values.

### `profiles`

`profiles` is a read-only view of plugin profile state:

```text
active: string
available: [{ id: string, name: string, description: string }]
revision: non-negative integer
state: "ready" | "switching" | "degraded" | "error"
error: string
```

`default` is the implicit base configuration. A plugin may read this facade to
show profile state, but it changes the selection only through the typed action
below. Profile definitions never enter a plugin context.

### `actions`

`actions` exposes the same literal operations as the IPC facade:

```text
surfaceOpen(id: string, payloadJson: string): string
surfaceClose(id: string): string
surfaceDismissPanels(): string
surfaceToggle(id: string, payloadJson: string): string
pluginUnload(id: string): string
pluginReload(id: string): string
pluginRescan(): string
profileActivate(id: string): string
windowFocus(id: number): string
workspaceFocus(id: number): string
shellPing(): string
shellStatus(): string
themeQuery(): string
agentPanelOpen(): string
agentPanelHide(): string
agentPanelToggle(): string
agentPanelStatus(): string
agentPanelTerminate(): string
appLaunch(desktopId: string, actionId: string): string
openUrl(url: string): string
openPath(path: string, mode: string): string
copyText(text: string): string
sessionAction(name: string): string
```

An ID must name a validated catalog entry. Payload JSON is surface data only;
the host and helpers never turn it into argv, QML source, a file path, or a
shell command.

The bar calls `surfaceDismissPanels()` for empty-background presses. It uses
the same router dismissal as PanelHost's outside-click handler.

### Launch actions

The last five actions start programs or write the clipboard. Callers name a
desktop entry, URL, path, text, or session action; the argv comes from the
desktop entry index or from the Nix-generated launch configuration
(`programs.stillsuitShell.launch`, read once from `STILLSUIT_LAUNCH_CONFIG`),
never from the caller. Each returns a literal status. `ok` means submitted:
Quickshell starts the process detached and reports nothing back, so a
program that fails later is not an error here.

| Action | Result | Behavior |
|---|---|---|
| `appLaunch` | `ok`, `unknown`, `unavailable`, `error` | Re-resolves the desktop ID with `DesktopEntries.byId`. An empty `actionId` is the main entry; otherwise it names one of the entry's desktop actions. Runs the entry's parsed command (field codes stripped by Quickshell), wrapped in `launch.terminal` when the entry sets `Terminal=true`, with the entry's `Path` as working directory. |
| `openUrl` | `ok`, `invalid`, `unavailable`, `error` | Accepts only `http:` and `https:` URLs with a host, no whitespace or control characters, at most 8 KiB. Runs `launch.browser` with the URL appended. |
| `openPath` | `ok`, `invalid`, `unavailable`, `error` | Accepts an absolute path without NUL, at most 4 KiB, that need not exist. `mode` `open` opens the path; `reveal` opens its parent directory. Runs `launch.opener` with the path appended. |
| `copyText` | `ok`, `error` | Writes at most 1 MiB of UTF-8 text to `wl-copy --type text/plain;charset=utf-8` on stdin, never argv. One copy runs at a time; while it runs, only the newest requested text is queued. |
| `sessionAction` | `ok`, `unknown`, `error` | `lock`, `suspend`, `logout`, `reboot`, or `poweroff`, running the configured `launch.session` argv. An action configured as an empty list is `error`. |

`unknown` names a missing entry, desktop action, or session action; `invalid`
is a rejected argument; `unavailable` means the launch helper has not passed
its check (below); `error` means the launch could not be submitted, including
a missing argv prefix or configuration. Callers treat every status other than
`ok` as a failure. Desktop entries resolve only after Quickshell's first scan
has been applied, one event-loop turn after the first use of `DesktopEntries`.

App, URL, and path launches run the fixed helper from
`STILLSUIT_APP_LAUNCH_HELPER`:

```text
stillsuit-app-launch --name <label> [--cwd <dir>] -- <argv...>
stillsuit-app-launch --check
```

At startup `AppLaunch` runs `--check`, which exits 0 without output. Until
that succeeds, helper launches return `unavailable`. A launch that finds the
helper unavailable starts one new check when none is running; nothing polls.

It replaces its environment with the systemd user manager's environment, so
programs see the session `PATH` and `XDG_DATA_DIRS` instead of the shell's
exact runtime `PATH`, changes to `--cwd` when it is an existing absolute
directory and to `HOME` otherwise, and execs `systemd-run --user --scope
--collect --quiet --slice=app.slice --unit=app-stillsuit-<label>-<random>.scope`.
The label keeps `[a-zA-Z0-9_.-]`, replaces other characters with `_`, is cut
to 64 characters, and becomes `app` when nothing alphanumeric remains. A
launched program therefore lives in its own scope under `app.slice`, never in
`stillsuit-shell.service`, and survives a shell restart.

Before the exec the helper checks that the manager environment is readable,
that the program resolves to an executable through the session `PATH`, and
that `systemd-run` is executable. When a check or the exec itself fails it
posts `notify-send --app-name=Stillsuit "Couldn't start <label>" "<reason>"`
and exits 1. The notification carries the label and a fixed reason, never
the program's arguments. Failures after the exec, such as systemd refusing
the scope or the program exiting, belong to `systemd-run` and the program and
produce no notification. Usage errors exit 2 without one. Session actions run
detached from the shell without a scope; their programs must be absolute
paths because they resolve against the shell's exact `PATH`.

These actions are context-only. `IpcFacade` carries them as plain functions
for `HostContext`, but no `IpcHandler` forwards to them. Otherwise anything
that can reach the Quickshell IPC socket could run programs, open URLs, or
overwrite the clipboard. Key bindings open the launcher surface
through `stillsuit-surface`, and the launcher calls these actions itself.

## Profile lifecycle

The runtime helper resolves the implicit `default` profile or one named
profile into a complete catalog. A named profile is a delta over the Nix seed
and global runtime preferences. It may change plugin enablement, settings, and
bar placement, but never source-root order.

The host treats the selected bar, notification owner, and configured required
plugins as protected. Global runtime preferences and profiles cannot disable
them. Profile definitions and the active selection live in separate mutable
files. Activation validates the profile name, writes the active state
atomically, and increments its revision. Invalid activation leaves the old
state intact.

Catalog profile metadata has this shape:

```text
profile: {
  active: string,
  revision: non-negative integer,
  available: [{ id: string, name: string, description: string }]
}
```

Older catalogs may omit `profile`; the host then uses `default` at revision
zero. A new profile identity or revision clears session-only plugin disables.

Profile-driven catalog changes reconcile as one batch. The host marks the
catalog as reconciling, removes changed and deleted services and surfaces from
its registries, installs the complete catalog, then loads eligible
replacements. Dependency consumers do not construct between individual entry
changes. A changed plugin gets a new context and settings snapshot. An open
surface owned by a changed or disabled plugin closes rather than carrying its
old configuration forward.

The activation action returns `started` after the helper begins, `ok` when the
requested profile is already active, `unknown` for an unavailable profile,
`busy` while another switch runs, or `error`. Shell profile state remains
`switching` until the catalog reports the requested profile at a newer revision
and shell readiness returns. A helper failure or ten-second timeout changes the
state to `error`; it does not report a successful switch. A profile that
settles with a contained catalog, visual, service, or routed surface
contribution becomes `degraded`. Its other contributions stay active, and the
first available diagnostic appears in `error`.

Ready means the shell registries have reconciled and pending QML component
loads have settled. It does not guarantee completion of detached processes,
process descendants, user services, or remote effects started by a plugin.
Profile-owned services keep long-running work in direct, killable child
processes and clean up on termination.

## Surface lifecycle

Every surface has one of four states:

```text
unloaded -> loading -> loaded
    ^          |          |
    |          v          v
    +-------- error <-----+
```

Valid transitions are:

- `unloaded -> loading` when an enabled surface is opened or preloaded.
- `loading -> loaded` when its component and object are ready.
- `loading -> error` for compilation or construction failure.
- `loaded -> error` for a fatal host-observed plugin failure.
- `loaded -> unloaded` on close when `keepLoaded` is false.
- `error -> loading` only after an explicit reload or a catalog rescan that
  changed the entry.
- Any state may become `unloaded` on disable or unload.

Hosted Item panels follow the same `keepLoaded` rule. Current production panels
explicitly opt into caching in their manifests; new plugins default to unload
on close unless they opt in themselves.

Open payloads are FIFO while a surface is `loading`. The router clears every
queued payload for that surface on hide, disable, error, unload, or reload.
After `loaded`, it delivers the queue once and clears it. A later component
completion must never replay a payload cleared by a summon-hide race.

For a global surface, the router selects the focused output when open begins
and keeps that placement for the open session. For a per-output surface, the
host owns the `Variants` instances. The plugin still has one logical route and
does not create IPC handlers per output.

## IPC v1

The Quickshell IPC facade has no generic `call`, command-string, config-write,
or whole-shell kill endpoint.

| Target | Method | Arguments | Result |
|---|---|---|---|
| `stillsuit` | `ping` | none | literal `ok` when the registry is ready |
| `stillsuit` | `status` | none | JSON with config ID, `instanceId`, readiness, catalog and profile state, and plugin states |
| `stillsuit` | `theme` | none | public effective theme JSON without the raw palette |
| `stillsuit-trace` | `start` | none | `ok`, starts a new trace and discards the previous one |
| `stillsuit-trace` | `stop` | none | `ok`, stops collection without discarding events |
| `stillsuit-trace` | `dump` | none | JSON with `enabled`, `dropped` and `events` |
| `stillsuit-trace` | `clear` | none | `ok`, stops collection and clears the buffer |
| `stillsuit-surface` | `open` | plugin ID, payload JSON | `ok`, `unknown`, `disabled`, or `error` |
| `stillsuit-surface` | `close` | plugin ID | `ok`, `unknown`, or `error` |
| `stillsuit-surface` | `toggle` | plugin ID, payload JSON | `ok`, `unknown`, `disabled`, or `error` |
| `stillsuit-plugin` | `unload` | plugin ID | `ok`, `unknown`, or `error` |
| `stillsuit-plugin` | `reload` | plugin ID | `ok`, `unknown`, or `error` |
| `stillsuit-plugin` | `rescan` | none | `ok` |
| `stillsuit-profile` | `list` | none | available profile JSON array |
| `stillsuit-profile` | `current` | none | active, requested, revision, state, and error JSON |
| `stillsuit-profile` | `activate` | profile ID | `started`, `ok`, `unknown`, `busy`, or `error` |
| `stillsuit-agent-panel` | `open` | none | helper status |
| `stillsuit-agent-panel` | `hide` | none | helper status |
| `stillsuit-agent-panel` | `toggle` | none | helper status |
| `stillsuit-agent-panel` | `status` | none | structured helper status JSON |
| `stillsuit-agent-panel` | `terminate` | none | helper status |
| `stillsuit-notifications` | `status` | none | versioned, redacted notification presentation status JSON |
| `stillsuit-notifications` | `toggleQuiet` | none | `on` or `off`, the new quiet state |
| `stillsuit-notifications` | `setQuiet` | `on` or `off` | the quiet state, or `invalid` |

The agent-panel methods pass one literal action to the fixed helper. They do
not accept a command, working directory, prompt, or extra argument.

The notification status method is read-only. It reports counts, whether quiet
mode is on and since when, source grouping keys,
output placement, and interaction state. It does not expose notification text,
URLs, images, raw hints, sender PIDs, action labels, or persistence paths. The
only mutation is the quiet switch; nothing over IPC dismisses, invokes, or
reads a notification.

### Measuring panel openings

Tracing is off by default. Start it, interact with the bar, then stop it and
save the buffer before restarting the shell:

```sh
qs ipc -c stillsuit-next call stillsuit-trace start
```

```sh
qs ipc -c stillsuit-next call stillsuit-trace stop
trace=$(mktemp -t stillsuit-trace.XXXXXXXX)
qs ipc -c stillsuit-next call stillsuit-trace dump > "$trace" && printf '%s\n' "$trace"
```

The shell keeps the last 4096 events in memory. `dropped` counts overwritten
events. Each event has a monotonic timestamp in microseconds since `start`
(`us`), a `kind`, a `name` (plugin ID or fixed label) and a `serial`. There
are no payloads, network names, window titles or typed text.

- A left `press` or `press-edge` names the bar slot under the pointer, or an
  empty string for the background. The outer three pixels at the top and
  bottom count as edges. `release` and the bar frame use the press serial.
  The passive observer can receive the release after the action ran.
- The router assigns a separate serial to each `open`, `switch` or `repeat`.
  Match `deliver`, `present`, and the panel's `sync` and `swap` by that serial.
  Measure from the route request to `swap`, not from the press, to exclude
  button dwell. `sync` is Qt's pre-sync callback. `swap` means Qt submitted a
  frame, not that the compositor displayed it. Exclude incomplete, superseded
  or ambiguous samples and report how many you excluded.
- `update` marks the first output-list or network-snapshot change observed
  after presentation. It does not prove the data is fresh. `dismiss` ends the
  displayed route without promising a frame for the closed state.

## Failure containment and fallback

- A malformed manifest, unknown kind, unsupported host API, unsafe path,
  missing dependency, or component error omits only that plugin and records an
  actionable error in `status`. The catalog emits `pluginContained(id, kind,
  message)` and the registry `serviceContained(id, message)`; the shell root
  turns each into a critical desktop notification from "Stillsuit" so a
  hot-reloaded plugin never vanishes silently.
- A selected bar plugin that fails validation, compilation, or construction
  releases its load claim and activates the built-in Stillsuit bar. Exactly one
  bar owns an exclusion zone at a time.
- A bar widget that fails releases its component and slot claim. Other widgets
  and the bar continue. A later explicit reload may retry it.
- A failed optional service is `error`; dependants that declared it do not
  load. Unrelated services and surfaces continue.
- A surface failure closes its route, clears payloads, and enters `error`.
- The built-in fallback bar is part of the host package, not a replaceable
  catalog entry. If it cannot load, readiness fails and systemd applies its
  normal process restart policy.

## Process replacement

Since Quickshell 0.3.1, `quickshell kill` waits for the selected process to
exit. In 0.3.0 it returned immediately. Never use a fixed sleep as a barrier,
and never treat an exited process as a ready replacement.

Production process replacement belongs to the systemd user unit. Its ordered
stop and start must finish the old process before launching the replacement.
Any standalone recovery helper must instead:

1. Resolve the exact old PID.
2. Request termination with `quickshell kill --pid`, or a signal.
3. Wait with a bounded timeout for that PID to disappear. This also covers
   termination by signal and any 0.3.0 hosts that remain.
4. If notifications are in scope, wait for
   `org.freedesktop.Notifications` to have no owner.
5. Start the canonical config.
6. Wait for the new PID, then call `stillsuit ping` until the registry reports
   ready or a bounded timeout expires.

A live PID is not readiness proof. Plugins may unload, reload, or rescan their
objects. They never receive a whole-shell kill or restart action.

## Capture service

Dictator's `dictator-capture` process owns screen recording and annotation. The
one global `CaptureService` connects to `settings.values.dictatorCaptureSocketPath`,
keeps the last state message it was sent, and sends a command only in direct
response to a typed user action. The protocol is the capture contract in the Dictator repository.

The service computes nothing the socket can say: `elapsed_ms`, `label`,
`progress`, `result` and `last` arrive ready to show, and `actions` lists what
would be accepted. Per-output views consume the service and enable controls with
`can(action)`. The recording panel starts and controls recordings and can copy
the last one again. Dictator shows the result itself, so the panel never opens
because a recording ended and never sends `dismiss`. When the socket is missing
the phase is `unavailable`, and `dictatorCaptureStartCommand` starts the process
on request. The workbench has no socket and feeds fixture states to `applyLine`
directly.

## Workbench boundary

`ServiceRegistry.constructionProvider` is the one host seam for synthetic
inputs. When set, it returns extra construction properties for a service
(the workbench supplies `model`). Production leaves it null. Services that
accept `model` treat it as their only input; they do not read hardware or run
helpers while it is set.

## Shadow-mode boundary

Tests use a separate Quickshell config ID and temporary `HOME`,
`XDG_CONFIG_HOME`, `XDG_DATA_HOME`, and `XDG_STATE_HOME`. Shadow manifests omit
or fixture the production bar, notification daemon, recorder, meeting worker,
lock, and polkit contributions. Notification tests always run under
`dbus-run-session`.
