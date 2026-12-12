#!/usr/bin/env bash

set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_root=$(cd -- "$script_dir/../.." && pwd)
fixture_root=$(mktemp -d)

cleanup() {
    rm -rf -- "$fixture_root"
}
trap cleanup EXIT

inter_font=""
if [[ -n ${DICTATION_FIXTURE_THEME:-} ]]; then
    inter_font=$(fc-match -f '%{file}' 'Inter Variable:style=Regular' 2>/dev/null || true)
    [[ $inter_font == *InterVariable*.ttf ]] || inter_font=""
fi
export STILLSUIT_FIXTURE_INTER_FONT=$inter_font
export DICTATION_FIXTURE_THEME=${DICTATION_FIXTURE_THEME:-}
export DICTATION_FIXTURE_RENDER_DIR=${DICTATION_FIXTURE_RENDER_DIR:-}

unset DISPLAY WAYLAND_DISPLAY NIRI_SOCKET SWAYSOCK DBUS_SESSION_BUS_ADDRESS
export HOME="$fixture_root/home"
export XDG_CONFIG_HOME="$fixture_root/config"
export XDG_DATA_HOME="$fixture_root/data"
export XDG_STATE_HOME="$fixture_root/state"
export XDG_CACHE_HOME="$fixture_root/cache"
export XDG_RUNTIME_DIR="$fixture_root/runtime"
export QT_QPA_PLATFORM=offscreen
export STILLSUIT_CONFIG_ID=stillsuit-dictation-panel-fixture

mkdir -p "$HOME" "$XDG_CONFIG_HOME/quickshell" "$XDG_DATA_HOME" "$XDG_STATE_HOME" \
    "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

dictation_plugin="$source_root/plugins/builtin/dictation"
if rg -n '#[0-9a-fA-F]{6}|\.palette\.|context\.theme\.(colors|controls)' "$dictation_plugin" \
        --glob '*.qml' --glob '*.js'; then
    printf 'Dictation plugin bypasses theme-v2 roles\n' >&2
    exit 1
fi
if rg -n 'Ui\.(ShellSurface|ShellPanelHeader|ShellSectionLabel)\b' "$dictation_plugin/Panel.qml"; then
    printf 'Dictation panel uses pre-Duet surfaces\n' >&2
    exit 1
fi
if rg -n --glob '*.qml' --glob '*.js' '^\s*//|/\*' "$dictation_plugin"; then
    printf 'Dictation plugin carries comments\n' >&2
    exit 1
fi
rg -F 'Ui.ShellPlate' "$dictation_plugin/Panel.qml" >/dev/null
rg -F 'fill="none" stroke="currentColor"' "$dictation_plugin/assets/launch.svg" >/dev/null

fixture_config="$XDG_CONFIG_HOME/quickshell/$STILLSUIT_CONFIG_ID"
cp -R -- "$source_root" "$fixture_config"
cp -- "$script_dir/fixture-shell.qml" "$fixture_config/shell.qml"

if ! timeout 30s quickshell --config "$STILLSUIT_CONFIG_ID" --no-color \
        >"$fixture_root/quickshell.log" 2>&1; then
    sed -n '1,260p' "$fixture_root/quickshell.log" >&2
    exit 1
fi
if rg -n 'DICTATION_PANEL_FIXTURE_FAIL|ERROR qml| ERROR:|WARN qml|TypeError|ReferenceError|Binding loop|Cannot assign|Unable to assign' \
        "$fixture_root/quickshell.log"; then
    sed -n '1,260p' "$fixture_root/quickshell.log" >&2
    exit 1
fi
result=$(rg -o 'DICTATION_PANEL_FIXTURE_OK checks=[0-9]+' "$fixture_root/quickshell.log" || true)
if [[ -z $result ]]; then
    sed -n '1,260p' "$fixture_root/quickshell.log" >&2
    exit 1
fi
printf '%s\n' "$result"
