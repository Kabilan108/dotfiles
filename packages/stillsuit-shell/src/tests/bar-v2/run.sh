#!/usr/bin/env bash
set -euo pipefail

fixture_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_root=$(cd -- "$fixture_dir/../.." && pwd)
tmp_dir=$(mktemp -d -t stillsuit-bar-v2.XXXXXXXX)
shell_pid=""
sway_pid=""

cleanup() {
    if [[ -n $shell_pid ]] && kill -0 "$shell_pid" 2>/dev/null; then
        kill -TERM "$shell_pid"
        wait "$shell_pid" || true
    fi
    if [[ -n $sway_pid ]] && kill -0 "$sway_pid" 2>/dev/null; then
        kill -TERM "$sway_pid"
        wait "$sway_pid" || true
    fi
    rm -rf -- "$tmp_dir"
}
trap cleanup EXIT

node "$fixture_dir/run-contracts.mjs"

export HOME="$tmp_dir/home"
export XDG_CONFIG_HOME="$tmp_dir/config"
export XDG_DATA_HOME="$tmp_dir/data"
export XDG_STATE_HOME="$tmp_dir/state"
export XDG_CACHE_HOME="$tmp_dir/cache"
export XDG_RUNTIME_DIR="$tmp_dir/runtime"
export QT_QPA_PLATFORM=wayland
export DBUS_SESSION_BUS_ADDRESS="unix:path=$tmp_dir/no-session-bus"
mkdir -p "$HOME" "$XDG_CONFIG_HOME/stillsuit-fixtures/bar-v2" \
    "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

sway_bin=$(command -v sway || true)
if [[ -z $sway_bin ]]; then
    sway_store=$(nix build --no-link --print-out-paths nixpkgs#sway)
    sway_bin="$sway_store/bin/sway"
fi
printf '%s\n' 'output * resolution 1280x720' > "$tmp_dir/sway.conf"
DBUS_SESSION_BUS_ADDRESS="unix:path=$tmp_dir/no-session-bus" \
    WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=2 WLR_LIBINPUT_NO_DEVICES=1 \
    WLR_RENDERER=pixman "$sway_bin" -c "$tmp_dir/sway.conf" \
    >"$tmp_dir/sway.log" 2>&1 &
sway_pid=$!

wayland_socket=""
for _ in {1..100}; do
    for candidate in "$XDG_RUNTIME_DIR"/wayland-*; do
        if [[ -S $candidate ]]; then
            wayland_socket=$candidate
            break
        fi
    done
    [[ -n $wayland_socket ]] && break
    sleep 0.02
done
if [[ -z ${wayland_socket:-} ]]; then
    sed -n '1,240p' "$tmp_dir/sway.log" >&2
    printf 'headless sway fixture compositor did not start\n' >&2
    exit 1
fi
export WAYLAND_DISPLAY=${wayland_socket##*/}

config_dir="$XDG_CONFIG_HOME/stillsuit-fixtures/bar-v2"
cp "$fixture_dir/fixture-shell.qml" "$config_dir/shell.qml"
mkdir -p "$config_dir/plugins/builtin"
for plugin in bar clock workspaces osd; do
    cp -r "$source_root/plugins/builtin/$plugin" "$config_dir/plugins/builtin/$plugin"
done
cp -r "$source_root/ui" "$config_dir/ui"

qs --no-color -p "$config_dir" >"$tmp_dir/quickshell.log" 2>&1 &
shell_pid=$!

ipc() {
    qs ipc --pid "$shell_pid" call stillsuit-bar-v2-fixture "$@"
}

for _ in {1..120}; do
    if [[ $(ipc ready 2>/dev/null || true) == ready ]]; then
        break
    fi
    sleep 0.05
done
if [[ $(ipc ready) != ready ]]; then
    sed -n '1,260p' "$tmp_dir/quickshell.log" >&2
    printf 'bar v2 fixture did not become ready\n' >&2
    exit 1
fi

contracts=$(ipc contracts)
jq -e '
    .barHeight == 28 and .outerGap == 0 and .exclusionZone == 28
    and .constructionCount == 2
    and (.outputIds | length) == 2 and .outputIds[0] != .outputIds[1]
    and .primaryProductionWorkspaces == 1 and .secondaryProductionWorkspaces == 2
    and .primaryWorkspaces == 1 and .secondaryWorkspaces == 2
    and .secondaryColumns == 4 and .secondaryFocusedColumn == 2
    and .inline and .clockServiceInstances == 1 and .clockSeconds
    and .osdViews == 2 and .osdOutputIds[0] != .osdOutputIds[1]
    and .sharedOsdService and .stableOsdBar
    and .osdPanelBackground and .osdPlateLift and .osdPillRadius
    and .osdTrack and .osdFillAssignment and .osdText
    and .osdMutedMeter and .osdZeroMeter and .osdPreciseMeter and .osdClampedMeter
    and .osdBeaconIcon and .audioIconPlain and .brightnessIconTint
    and .audioSignal and .brightnessSignal and .microphoneSignal
    and .osdIdleHidden and .osdBrightnessShown and .osdVolumeShown and .osdMicrophoneShown
    and .osdPassive and .accessible
' >/dev/null <<<"$contracts"

osd_layout() {
    [[ $(ipc osdScene "$1") == ok ]]
    sleep 0.2
    ipc osdLayout
}
single=$(osd_layout level)
jq -e '
    .shown == ["osd-volume"] and .volumeIcon == "volume-up" and .volumeLabel == "42%"
    and (.volumeMuted | not) and .volumeTarget == 0.42
' >/dev/null <<<"$single"
jq -e '.shown == ["osd-volume"] and .volumeIcon == "volume-down" and .volumeLabel == "0%"
    and (.volumeMuted | not) and .volumeTarget == 0' >/dev/null <<<"$(osd_layout zero)"
jq -e '.shown == ["osd-volume"] and .volumeIcon == "volume-mute" and .volumeLabel == "Mute"
    and .volumeMuted and .volumeTarget == 0' >/dev/null <<<"$(osd_layout muted)"
jq -e '.shown == ["osd-volume"] and .volumeLabel == "54%" and .volumeTarget == 0.537' \
    >/dev/null <<<"$(osd_layout precise)"
jq -e '.shown == ["osd-microphone"] and .microphoneLabel == "41%" and .microphoneTarget == 0.41' \
    >/dev/null <<<"$(osd_layout micLevel)"
jq -e '.shown == ["osd-microphone-muted"]' >/dev/null <<<"$(osd_layout micMuted)"
stacked=$(osd_layout stacked)
jq -e --argjson single "$(jq .windowHeight <<<"$single")" '
    .shown == ["osd-volume", "osd-microphone", "osd-brightness"]
    and .windowHeight > $single
    and .volumeWidth == .microphoneWidth and .volumeWidth == .brightnessWidth
    and .brightnessTinted
' >/dev/null <<<"$stacked"
jq -e '.shown == ["osd-volume", "osd-microphone-muted", "osd-brightness"]
    and .beaconCentered and .beaconNarrower' >/dev/null <<<"$(osd_layout stackedMuted)"
[[ $(ipc osdScene idle) == ok ]]

osd_service() {
    ipc osdServiceState
}
for _ in {1..40}; do
    jq -e '.settling | not' >/dev/null <<<"$(osd_service)" && break
    sleep 0.05
done
jq -e '(.startupRevealed | not) and (.settling | not) and (.volumeVisible | not)
    and (.microphoneVisible | not)' >/dev/null <<<"$(osd_service)"
[[ $(ipc osdReveal volume) == ok ]]
[[ $(ipc osdReveal microphone) == ok ]]
jq -e '.volumeVisible and .microphoneVisible and (.brightnessVisible | not)' \
    >/dev/null <<<"$(osd_service)"
[[ $(ipc osdReveal sourceChange) == ok ]]
[[ $(ipc osdReveal microphone) == ok ]]
jq -e '.volumeVisible and (.microphoneVisible | not) and .microphoneSettling' \
    >/dev/null <<<"$(osd_service)"
sleep 0.6
[[ $(ipc osdReveal microphone) == ok ]]
jq -e '.microphoneVisible and (.microphoneSettling | not)' >/dev/null <<<"$(osd_service)"
sleep 2
jq -e '(.volumeVisible | not) and (.microphoneVisible | not)' >/dev/null <<<"$(osd_service)"

wheel=$(ipc wheel)
jq -e '
    .results == ["pending", "ok", "edge", "ok", "edge", "edge"]
    and .focused == [3, 2, 3]
    and .displayedAfterScroll == 2 and .requestedAfterScroll == [3, 2]
    and .displayedAtIntermediate == 2 and .requestedAtIntermediate == [2]
    and .displayedAtTarget == 2 and .requestedAtTarget == []
    and .displayedOnRequest == 3
    and .displayedOnRepeat == 3
    and .displayedAfterOtherSwitch == 4 and .requestedAfterOtherSwitch == []
' >/dev/null <<<"$wheel"

wait_for_constructions() {
    local expression=$1
    for _ in {1..40}; do
        jq -e "$expression" >/dev/null <<<"$(ipc constructions)" && break
        sleep 0.05
    done
    sleep 0.2
    jq -e "$expression" >/dev/null <<<"$(ipc constructions)"
}
[[ $(ipc resync) == ok ]]
wait_for_constructions '.workspaces == 2 and .clocks == 2'
[[ $(ipc addMarkers) == ok ]]
wait_for_constructions '.workspaces == 2 and .clocks == 2
    and .markersBuilt == {"a": 2, "b": 2, "c": 2}
    and .markersLive == {"a": 2, "b": 2, "c": 2}'
[[ $(ipc removeMiddleMarker) == ok ]]
wait_for_constructions '.workspaces == 2 and .clocks == 2
    and .markersBuilt == {"a": 2, "b": 2, "c": 2}
    and .markersLive == {"a": 2, "b": 0, "c": 2}'
[[ $(ipc replaceClock) == ok ]]
wait_for_constructions '.workspaces == 2 and .clocks == 4
    and .markersLive == {"a": 0, "b": 0, "c": 0}'

reduced=$(ipc reducedMotion)
jq -e '.osdDuration == 0' \
    >/dev/null <<<"$reduced"

if rg -n 'ERROR qml| ERROR:|Type .* unavailable|is not a type' "$tmp_dir/quickshell.log"; then
    printf 'bar v2 fixture logged a QML error\n' >&2
    exit 1
fi

printf 'bar v2 headless fixture: ok\n'
