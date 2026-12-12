#!/usr/bin/env bash

set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_root=$(cd -- "$script_dir/../.." && pwd)
package_root=$(cd -- "$source_root/.." && pwd)
fixture_root=$(mktemp -d)
sway_pid=""

cleanup() {
    if [[ -n $sway_pid ]] && kill -0 "$sway_pid" 2>/dev/null; then
        kill -TERM "$sway_pid"
        wait "$sway_pid" || true
    fi
    rm -rf -- "$fixture_root"
}
trap cleanup EXIT

unset DISPLAY WAYLAND_DISPLAY NIRI_SOCKET
export HOME="$fixture_root/home"
export XDG_CONFIG_HOME="$fixture_root/config"
export XDG_DATA_HOME="$fixture_root/data"
export XDG_STATE_HOME="$fixture_root/state"
export XDG_CACHE_HOME="$fixture_root/cache"
export XDG_RUNTIME_DIR="$fixture_root/runtime"
export QT_QPA_PLATFORM=wayland
export STILLSUIT_CONFIG_ID=stillsuit-resources-panel-fixture
export DBUS_SESSION_BUS_ADDRESS="unix:path=$fixture_root/no-session-bus"

mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" \
    "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

resources_plugin="$source_root/plugins/builtin/resources"
if rg -n '#[0-9a-fA-F]{6}|\.palette\.|context\.theme\.(colors|controls)' "$resources_plugin"; then
    printf 'Resources plugin bypasses theme-v2 roles\n' >&2
    exit 1
fi
if rg -n 'Math\.random|Math\.sin|Math\.cos' "$resources_plugin"; then
    printf 'Resources panel draws invented telemetry\n' >&2
    exit 1
fi
if rg -n 'Ui\.(ShellSurface|ShellPanelHeader)\b' "$resources_plugin/Panel.qml" \
        "$resources_plugin/HostCard.qml"; then
    printf 'Resources panel uses pre-Duet surfaces\n' >&2
    exit 1
fi
rg -F 'onTriggered: root.sampleLocal()' "$resources_plugin/ResourceService.qml" >/dev/null
rg -F 'running: root.panelOutputs.length > 0' "$resources_plugin/ResourceService.qml" >/dev/null

fixture_data="$fixture_root/data/resources"
mkdir -p "$fixture_data"
printf 'cpu 100 0 100 800 0 0 0 0\n' > "$fixture_data/stat-a"
printf 'cpu 150 0 150 900 0 0 0 0\n' > "$fixture_data/stat-b"
printf 'cpu invalid data\n' > "$fixture_data/stat-bad"
printf 'MemTotal: 1000 kB\nMemAvailable: 250 kB\n' > "$fixture_data/meminfo"
nix eval --json --file "$package_root/themes/duet.nix" > "$fixture_data/theme.json"
export RESOURCES_FIXTURE_DIR="$fixture_data"
export RESOURCES_FIXTURE_THEME="$fixture_data/theme.json"
export RESOURCES_FIXTURE_RENDER_DIR=${RESOURCES_FIXTURE_RENDER_DIR:-}

sway_bin=$(command -v sway || true)
if [[ -z $sway_bin ]]; then
    sway_store=$(nix build --no-link --print-out-paths nixpkgs#sway)
    sway_bin="$sway_store/bin/sway"
fi
printf '%s\n' 'output * resolution 1280x1600' > "$fixture_root/sway.conf"
WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 \
    WLR_RENDERER=pixman "$sway_bin" -c "$fixture_root/sway.conf" \
    >"$fixture_root/sway.log" 2>&1 &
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
if [[ -z $wayland_socket ]]; then
    sed -n '1,260p' "$fixture_root/sway.log" >&2
    printf 'Headless fixture compositor did not start\n' >&2
    exit 1
fi
export WAYLAND_DISPLAY=${wayland_socket##*/}

fixture_config="$XDG_CONFIG_HOME/quickshell/$STILLSUIT_CONFIG_ID"
mkdir -p "$(dirname -- "$fixture_config")"
cp -R -- "$source_root" "$fixture_config"
cp -- "$script_dir/fixture-shell.qml" "$fixture_config/shell.qml"
mkdir -p "$fixture_config/imports/Stillsuit"
ln -s "$fixture_config/ui" "$fixture_config/imports/Stillsuit/Ui"
export QML_IMPORT_PATH="$fixture_config/imports${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"

timeout 60 quickshell --config "$STILLSUIT_CONFIG_ID" --no-color \
    >"$fixture_root/quickshell.log" 2>&1 || true

if rg -n 'RESOURCES_PANEL_FIXTURE_FAIL|ERROR qml| ERROR:|WARN qml|TypeError|ReferenceError|Binding loop' \
        "$fixture_root/quickshell.log"; then
    sed -n '1,260p' "$fixture_root/quickshell.log" >&2
    exit 1
fi
result=$(rg -o 'RESOURCES_PANEL_FIXTURE_OK checks=[0-9]+' "$fixture_root/quickshell.log" || true)
if [[ -z $result ]]; then
    sed -n '1,260p' "$fixture_root/quickshell.log" >&2
    exit 1
fi

printf '%s\n' "$result"
