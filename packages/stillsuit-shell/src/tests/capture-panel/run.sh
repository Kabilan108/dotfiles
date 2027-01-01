#!/usr/bin/env bash
set -euo pipefail

fixture_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_root=$(cd -- "$fixture_dir/../.." && pwd)
tmp_dir=$(mktemp -d -t stillsuit-capture-panel.XXXXXXXX)
pids=()

cleanup() {
  local status=$?
  for pid in "${pids[@]}"; do kill -TERM "$pid" 2>/dev/null || true; done
  wait 2>/dev/null || true
  if [[ -z ${STILLSUIT_FIXTURE_KEEP:-} ]]; then rm -rf -- "$tmp_dir"; else printf 'fixture retained: %s\n' "$tmp_dir" >&2; fi
  exit "$status"
}
trap cleanup EXIT

export HOME="$tmp_dir/home" XDG_CONFIG_HOME="$tmp_dir/config" XDG_DATA_HOME="$tmp_dir/data"
export XDG_STATE_HOME="$tmp_dir/state" XDG_CACHE_HOME="$tmp_dir/cache" XDG_RUNTIME_DIR="$tmp_dir/runtime"
export QT_QPA_PLATFORM=wayland
export CAPTURE_SOCKET="$tmp_dir/capture.sock" CAPTURE_STARTED="$tmp_dir/started"
control="$tmp_dir/control.sock"
log="$tmp_dir/commands.log"
unset DISPLAY DBUS_SESSION_BUS_ADDRESS
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
: > "$log"

sway_bin=$(command -v sway || true)
if [[ -z $sway_bin ]]; then sway_bin="$(nix build --no-link --print-out-paths nixpkgs#sway)/bin/sway"; fi
printf '%s\n' 'output * resolution 1280x720' 'default_border none' > "$tmp_dir/sway.conf"
DBUS_SESSION_BUS_ADDRESS="unix:path=$tmp_dir/no-session-bus" \
  WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman \
  "$sway_bin" -c "$tmp_dir/sway.conf" > "$tmp_dir/sway.log" 2>&1 &
pids+=($!)
wayland_socket=""
for _ in {1..150}; do
  for candidate in "$XDG_RUNTIME_DIR"/wayland-*; do
    if [[ -S $candidate ]]; then wayland_socket=$candidate; break; fi
  done
  [[ -n $wayland_socket ]] && break
  sleep 0.02
done
[[ -n $wayland_socket ]] || { cat "$tmp_dir/sway.log" >&2; exit 1; }
export WAYLAND_DISPLAY=${wayland_socket##*/}

config_dir="$tmp_dir/quickshell"
mkdir -p "$config_dir/plugins/builtin" "$config_dir/tests"
cp "$fixture_dir/fixture-shell.qml" "$config_dir/shell.qml"
cp "$source_root/tests/FixtureTheme.js" "$config_dir/tests/FixtureTheme.js"
cp -R "$source_root/ui" "$config_dir/ui"
cp -R "$source_root/services" "$config_dir/services"
cp -R "$source_root/plugins/builtin/recording" "$config_dir/plugins/builtin/recording"

qs --no-color -p "$config_dir" > "$tmp_dir/quickshell.log" 2>&1 &
shell_pid=$!
pids+=("$shell_pid")
ipc() { qs ipc --pid "$shell_pid" call stillsuit-capture-panel-fixture "$@"; }
for _ in {1..200}; do [[ $(ipc ready 2>/dev/null || true) == ready ]] && break; sleep 0.05; done
[[ $(ipc ready) == ready ]] || { cat "$tmp_dir/quickshell.log" >&2; exit 1; }

expect() {
  local state=""
  for _ in {1..100}; do
    state=$(ipc state)
    if jq -e "$1" <<< "$state" >/dev/null; then return 0; fi
    sleep 0.05
  done
  printf 'line %s: expected %s\n%s\n' "${BASH_LINENO[0]}" "$1" "$state" >&2
  return 1
}
is() { [[ $1 == "$2" ]] || { printf 'line %s: got %s, expected %s\n' "${BASH_LINENO[0]}" "$1" "$2" >&2; return 1; }; }
control() { python3 "$fixture_dir/control.py" "$control" "$1"; }
sent() {
  for _ in {1..60}; do
    if tail -n 2 "$log" | jq -es "any(del(.id) == $1)" >/dev/null 2>&1; then return 0; fi
    sleep 0.05
  done
  printf 'line %s: last commands %s, expected %s\n' "${BASH_LINENO[0]}" "$(tail -n 2 "$log")" "$1" >&2
  return 1
}
quiet() {
  sleep 0.3
  is "$(wc -l < "$log")" "$1"
}
shot() { if [[ -n ${STILLSUIT_FIXTURE_SHOTS:-} ]]; then sleep 0.4; grim "$STILLSUIT_FIXTURE_SHOTS/$1.png"; fi; }

defaults='"defaults":{"annotate":{"microphone":true,"desktop_audio":false},"record":{"microphone":false,"desktop_audio":false},"meeting":{"microphone":true,"desktop_audio":true},"keys":"shortcuts"}'
finished='"actions":["start","dismiss","rename","publish","meeting","copy","open","open_folder"]'
after='"actions":["start","copy","open","open_folder"]'
file='"recording":"/tmp/c/recording.mp4","bundle":"/tmp/c","size_bytes":2097152,"duration_ms":62400'

ipc open >/dev/null
expect '.mode == "unavailable" and (.canStart | not)'
is "$(ipc shows recording-start-service)" yes
shot unavailable
is "$(ipc press recording-start-service)" pressed
for _ in {1..60}; do [[ -e $CAPTURE_STARTED ]] && break; sleep 0.05; done
[[ -e $CAPTURE_STARTED ]]
python3 "$fixture_dir/capture-server.py" "$CAPTURE_SOCKET" "$control" "$log" > "$tmp_dir/server.log" 2>&1 &
server_pid=$!
pids+=("$server_pid")
expect '.connection == "connected" and .mode == "setup"'

control "{\"state\":{\"phase\":\"idle\",\"actions\":[\"start\"],$defaults}}"
ipc close >/dev/null
ipc open >/dev/null
expect '.kind == "record" and .annotate and .preset == "annotate" and .target == "region" and .microphone and (.desktopAudio | not) and .keys == "shortcuts" and .canStart'
is "$(ipc shows recording-key-warning)" no
is "$(ipc shows recording-copy-last)" no
is "$(ipc shows recording-copy-error)" no
shot setup
is "$(ipc press recording-desktop-toggle)" pressed
is "$(ipc press recording-annotate-toggle)" pressed
expect '(.annotate | not) and .preset == "record" and .microphone and .desktopAudio'
shot setup-video-only
is "$(ipc press recording-start)" pressed
sent '{"cmd":"start","preset":"record","target":"region","output":"HEADLESS-1","microphone":true,"desktop_audio":true,"keys":"shortcuts"}'
ipc open >/dev/null
expect '.annotate and .microphone and (.desktopAudio | not)'
is "$(ipc press recording-microphone-toggle)" pressed
expect '(.microphone | not)'
is "$(ipc call selectKind meeting)" selected
expect '.preset == "meeting" and .target == "monitor" and .microphone and .desktopAudio'
is "$(ipc shows recording-annotate-toggle)" no
is "$(ipc shows recording-key-display)" no
is "$(ipc call selectKeys all)" selected
is "$(ipc shows recording-key-warning)" no
shot setup-meeting
is "$(ipc press recording-start)" pressed
sent '{"cmd":"start","preset":"meeting","target":"monitor","output":"HEADLESS-1","microphone":true,"desktop_audio":true,"keys":"off"}'
ipc open >/dev/null
expect '.kind == "record" and .annotate and .target == "region" and .microphone and (.desktopAudio | not)'
is "$(ipc call selectKind nonsense)" invalid
is "$(ipc shows recording-key-display)" yes
is "$(ipc press recording-target-window)" pressed
expect '.target == "window"'
is "$(ipc call selectKind meeting)" selected
is "$(ipc press recording-target-region)" pressed
is "$(ipc call selectKind record)" selected
expect '.target == "window"'
is "$(ipc call toggleDrawer displays)" displays
is "$(ipc call chooseMonitor missing)" invalid
is "$(ipc call chooseMonitor SIDE-1)" selected
is "$(ipc call selectKeys all)" selected
is "$(ipc shows recording-key-warning)" yes
shot setup-all-keys
is "$(ipc press recording-start)" pressed
sent '{"cmd":"start","preset":"annotate","target":"window","output":"SIDE-1","microphone":true,"desktop_audio":false,"keys":"all"}'
expect '(.opened | not)'
ipc open >/dev/null
expect '.keys == "shortcuts"'
ipc set draftTitle '"  My title "' >/dev/null
is "$(ipc call startCapture '')" started
sent '{"cmd":"start","preset":"annotate","target":"window","title":"My title","output":"HEADLESS-1","microphone":true,"desktop_audio":false,"keys":"shortcuts"}'

control "{\"state\":{\"phase\":\"selecting\",\"preset\":\"annotate\",\"output\":\"HEADLESS-1\",\"actions\":[\"cancel\"],$defaults}}"
ipc open >/dev/null
expect '.phase == "selecting" and .mode == "setup" and (.canStart | not)'
expect '(.widgetVisible | not)'
is "$(ipc shows recording-cancel-selection)" yes
shot selecting
is "$(ipc call toggleDrawer displays)" displays
is "$(ipc shows recording-cancel-selection)" yes
is "$(ipc press recording-cancel-selection)" pressed
sent '{"cmd":"cancel"}'

control "{\"state\":{\"phase\":\"recording\",\"preset\":\"meeting\",\"title\":\"Standup\",\"output\":\"HEADLESS-1\",\"elapsed_ms\":62400,\"microphone\":true,\"desktop_audio\":true,\"keys\":\"off\",\"actions\":[\"pause\",\"stop\",\"cancel\"],$defaults}}"
expect '.mode == "active"'
is "$(ipc shows recording-cancel-selection)" no
is "$(ipc shows recording-finish-meeting)" no
is "$(ipc label recording-save)" "Finish meeting"
shot recording-meeting
is "$(ipc press recording-save)" pressed
sent '{"cmd":"stop"}'

control "{\"state\":{\"phase\":\"recording\",\"preset\":\"annotate\",\"title\":\"My title\",\"label\":\"HEADLESS-1 800×400\",\"output\":\"HEADLESS-1\",\"elapsed_ms\":62400,\"microphone\":true,\"desktop_audio\":false,\"actions\":[\"pause\",\"stop\",\"cancel\",\"draw\"],$defaults}}"
ipc open >/dev/null
expect '.mode == "active" and .elapsed == "01:02" and .status == "Recording" and .widgetVisible and .widgetLabel == "HEADLESS-1 800×400" and .widgetIcon == "record" and .micCaptured'
shot recording
is "$(ipc press recording-pause)" pressed
sent '{"cmd":"pause"}'
is "$(ipc press recording-draw)" pressed
sent '{"cmd":"draw"}'
ipc open >/dev/null
is "$(ipc press recording-finish-meeting)" pressed
sent '{"cmd":"stop","meeting":true}'
ipc open >/dev/null
is "$(ipc label recording-discard)" "Discard recording…"
is "$(ipc press recording-discard)" pressed
expect '.drawer == "discard"'
is "$(ipc label recording-discard-detail)" "You won’t have a video or meeting notes."
shot discard
is "$(ipc press recording-discard-now)" pressed
sent '{"cmd":"cancel"}'

control "{\"state\":{\"phase\":\"paused\",\"label\":\"HEADLESS-1\",\"output\":\"HEADLESS-1\",\"elapsed_ms\":3723000,\"microphone\":true,\"actions\":[\"resume\",\"stop\",\"cancel\"],$defaults}}"
ipc open >/dev/null
expect '.status == "Paused" and .elapsed == "01:02:03" and .micState == "paused" and .widgetIcon == "pause"'
is "$(ipc shows recording-draw)" no
ipc toggleFromBar >/dev/null
sent '{"cmd":"resume"}'
is "$(ipc press recording-save)" pressed
sent '{"cmd":"stop"}'

control "{\"state\":{\"phase\":\"processing\",\"preset\":\"annotate\",\"output\":\"HEADLESS-1\",\"microphone\":true,\"progress\":{\"step\":\"Transcribing\",\"fraction\":0.4},\"actions\":[\"cancel\"],$defaults}}"
expect '.mode == "active" and .status == "Transcribing 40%" and (.micCaptured | not)'
expect '.widgetVisible and .widgetIcon == "refresh" and (.widgetName | startswith("Processing recording"))'
is "$(ipc press recording-save)" disabled
is "$(ipc label recording-discard)" "Cancel annotation…"
shot processing
is "$(ipc press recording-discard)" pressed
is "$(ipc label recording-discard-detail)" "The video stays."
is "$(ipc label recording-discard-now)" "Cancel annotation"
shot cancel-annotation
is "$(ipc press recording-discard-now)" pressed
sent '{"cmd":"cancel"}'
expect '(.opened | not) and .pending == ""'
before=$(wc -l < "$log")
ipc toggleFromBar >/dev/null
expect '.opened'
quiet "$before"
control "{\"state\":{\"phase\":\"processing\",\"preset\":\"annotate\",\"output\":\"HEADLESS-1\",\"progress\":{\"step\":\"Transcribing\"},\"actions\":[],$defaults}}"
expect '.status == "Transcribing"'
is "$(ipc shows recording-discard)" no
ipc close >/dev/null
control "{\"state\":{\"phase\":\"done\",\"preset\":\"annotate\",\"title\":\"My title\",\"output\":\"HEADLESS-1\",\"elapsed_ms\":62400,\"result\":{$file,\"copied\":true},$finished,$defaults}}"
expect '.phase == "done" and .mode == "setup"'
before=$(wc -l < "$log")
quiet "$before"
expect '(.opened | not) and (.widgetVisible | not) and .widgetName == "Start a recording"'
ipc toggleFromBar >/dev/null
expect '.opened and .mode == "setup" and .canStart and .annotate and .microphone'
is "$(ipc shows recording-start)" yes
is "$(ipc shows recording-notice)" no
is "$(ipc shows recording-copy-last)" yes
is "$(ipc label recording-copy-last)" "Last recording: copy again"
is "$(ipc shows recording-copy-error)" no
shot last-recording-done
ipc close >/dev/null
quiet "$before"
ipc open >/dev/null
is "$(ipc press recording-copy-last)" pressed
sent '{"cmd":"copy"}'
expect '.opened and .pending == ""'
is "$(ipc label recording-copy-last)" Copied
control "{\"state\":{\"phase\":\"done\",\"preset\":\"annotate\",\"output\":\"HEADLESS-1\",\"result\":{$file,\"copied\":true},\"job\":{\"kind\":\"publish\",\"phase\":\"running\"},$finished,$defaults}}"
sleep 0.2
is "$(ipc label recording-copy-last)" Copied
shot copied
quiet "$((before + 1))"
ipc close >/dev/null
ipc open >/dev/null
is "$(ipc label recording-copy-last)" "Last recording: copy again"
is "$(ipc press recording-start)" pressed
sent '{"cmd":"start","preset":"annotate","target":"window","output":"HEADLESS-1","microphone":true,"desktop_audio":false,"keys":"shortcuts"}'
expect '(.opened | not) and .pending == ""'

ipc open >/dev/null
is "$(ipc call selectKind meeting)" selected
control "{\"state\":{\"phase\":\"idle\",\"last\":{$file,\"copied\":true},$after,$defaults}}"
expect '.phase == "idle" and .kind == "meeting"'
is "$(ipc shows recording-copy-last)" yes
is "$(ipc call selectKind record)" selected
shot last-recording
control '{"refuse":"The recording file is gone"}'
is "$(ipc press recording-copy-last)" pressed
expect '.error == "The recording file is gone" and .pending == ""'
is "$(ipc label recording-copy-last)" "Last recording: copy again"
is "$(ipc shows recording-copy-error)" yes
is "$(ipc label recording-copy-error)" "The recording file is gone"
is "$(ipc shows recording-notice)" no
shot copy-refused
is "$(ipc call startCapture '')" started
expect '.error == "The recording file is gone" and .pending == ""'
ipc open >/dev/null
is "$(ipc shows recording-copy-error)" no
is "$(ipc shows recording-notice)" yes
control '{"refuse":""}'
is "$(ipc press recording-copy-last)" pressed
expect '.error == "" and .pending == ""'
is "$(ipc label recording-copy-last)" Copied
is "$(ipc shows recording-copy-error)" no
control '{"silent":true}'
is "$(ipc press recording-copy-last)" pressed
expect '.pending == "copy"'
is "$(ipc shows recording-copy-last)" yes
is "$(ipc label recording-copy-last)" "Last recording: copy again"
is "$(ipc press recording-copy-last)" disabled
control "{\"state\":{\"phase\":\"idle\",\"last\":{\"recording\":\"/tmp/newer.mp4\"},$after,$defaults}}"
sleep 0.2
control "$(tail -n 1 "$log" | jq -c '{raw: ({type: "reply", id: .id, ok: true} | tojson)}')"
expect '.pending == ""'
is "$(ipc label recording-copy-last)" "Last recording: copy again"
is "$(ipc press recording-copy-last)" pressed
expect '.pending == "copy"'
control '{"drop":true,"silent":false}'
expect '.connection == "connected" and .phase == "idle" and .pending == ""'
is "$(ipc label recording-copy-last)" "Last recording: copy again"

control "{\"state\":{\"phase\":\"idle\",\"last\":{$file},\"actions\":[\"start\"],$defaults}}"
for _ in {1..60}; do [[ $(ipc shows recording-copy-last) == no ]] && break; sleep 0.05; done
is "$(ipc shows recording-copy-last)" no
control "{\"state\":{\"phase\":\"idle\",$after,$defaults}}"
expect '.actions == ["start","copy","open","open_folder"]'
is "$(ipc shows recording-copy-last)" no
control "{\"state\":{\"phase\":\"done\",\"output\":\"HEADLESS-1\",\"result\":{$file},\"actions\":[\"copy\"],$defaults}}"
expect '.phase == "done" and (.canStart | not)'
is "$(ipc press recording-start)" disabled
is "$(ipc shows recording-copy-last)" yes

control '{"raw":"{broken"}'
control '{"raw":"[]"}'
control '{"raw":"{\"type\":\"state\"}"}'
control '{"raw":"{\"type\":\"state\",\"phase\":\"unheard-of\",\"actions\":[\"start\"]}"}'
sleep 0.2
expect '.phase == "done" and .mode == "setup" and .connection == "connected"'

ipc close >/dev/null
before=$(wc -l < "$log")
control "{\"state\":{\"phase\":\"error\",\"output\":\"HEADLESS-1\",\"error\":\"No encoder could be opened\",\"actions\":[\"dismiss\",\"start\"],$defaults}}"
expect '.phase == "error"'
quiet "$before"
expect '(.opened | not) and (.widgetVisible | not) and .widgetName == "Start a recording"'
ipc toggleFromBar >/dev/null
expect '.opened and .mode == "setup" and .canStart and .error == "No encoder could be opened"'
is "$(ipc label recording-notice)" "No encoder could be opened"
is "$(ipc shows recording-copy-last)" no
shot error
is "$(ipc press recording-start)" pressed
sent '{"cmd":"start","preset":"annotate","target":"window","output":"HEADLESS-1","microphone":true,"desktop_audio":false,"keys":"shortcuts"}'
expect '(.opened | not) and .pending == ""'
ipc open >/dev/null

control "{\"state\":{\"phase\":\"idle\",\"error\":\"Nothing was kept\",\"actions\":[\"start\"],$defaults}}"
expect '.mode == "setup" and .canStart'
is "$(ipc shows recording-notice)" yes
control "{\"state\":{\"phase\":\"idle\",\"actions\":[\"start\"],$defaults}}"
expect '.error == ""'
is "$(ipc shows recording-notice)" no

control '{"drop":true}'
control "{\"state\":{\"phase\":\"recording\",\"preset\":\"record\",\"output\":\"HEADLESS-1\",\"elapsed_ms\":7000,\"actions\":[\"pause\",\"stop\",\"cancel\",\"draw\"],$defaults}}"
expect '.connection == "connected" and .phase == "recording" and .elapsed == "00:07"'
kill "$server_pid"
expect '.mode == "unavailable" and (.widgetVisible | not) and .pending == ""'

if rg -n '"cmd": "dismiss"' "$log"; then
  echo "the panel dismissed a recording" >&2
  exit 1
fi
if rg -n 'ERROR:|Failed to load configuration|Type .* unavailable|Cannot assign|TypeError|ReferenceError|Binding loop' "$tmp_dir/quickshell.log"; then
  echo "capture-panel fixture logged a QML error" >&2
  exit 1
fi
echo "capture panel: ok"
