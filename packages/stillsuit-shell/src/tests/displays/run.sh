#!/usr/bin/env bash

set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_root=$(cd -- "$script_dir/../.." && pwd)
plugin_root="$source_root/plugins/builtin/displays"
fixture_root=$(mktemp -d)

cleanup() {
    rm -rf -- "$fixture_root"
}
trap cleanup EXIT

export HOME="$fixture_root/home"
export XDG_CONFIG_HOME="$fixture_root/config"
export XDG_DATA_HOME="$fixture_root/data"
export XDG_STATE_HOME="$fixture_root/state"
export XDG_CACHE_HOME="$fixture_root/cache"
export XDG_RUNTIME_DIR="$fixture_root/runtime"
export QT_QPA_PLATFORM=offscreen
export STILLSUIT_CONFIG_ID=stillsuit-displays-fixture
export DISPLAYS_FIXTURE_ROOT="$fixture_root"
unset DBUS_SESSION_BUS_ADDRESS

mkdir -p "$HOME" "$XDG_CONFIG_HOME/quickshell" "$XDG_DATA_HOME" "$XDG_STATE_HOME" \
    "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

if rg -n --glob '*.qml' '#[0-9a-fA-F]{6}|\.palette\.|theme\.(colors|controls|geometry)\.' \
        "$plugin_root"; then
    printf 'displays source contains a raw or legacy palette reference\n' >&2
    exit 1
fi
if rg -n '\b(Timer|Process|Socket)\b' "$plugin_root/Panel.qml" "$plugin_root/ArrangementPreview.qml"; then
    printf 'displays views own state they should leave to the service\n' >&2
    exit 1
fi
if [[ -e "$plugin_root/Widget.qml" ]] || rg -q 'bar-widget|barWidget' "$plugin_root/manifest.json"; then
    printf 'displays is panel-only and must not declare a bar widget\n' >&2
    exit 1
fi
rg -F 'readonly property bool hostedPanel: true' "$plugin_root/Panel.qml" >/dev/null
rg -F 'readonly property bool centered: true' "$plugin_root/Panel.qml" >/dev/null
rg -F 'title: "Display layout"' "$plugin_root/Panel.qml" >/dev/null
rg -F 'required property var screen' "$plugin_root/Panel.qml" >/dev/null

python3 -P "$script_dir/helper_test.py"
node "$script_dir/arrange.test.js"

export DISPLAYS_FIXTURE_STATE="$fixture_root/niri-state.json"
export DISPLAYS_FIXTURE_RENDER_DIR=${DISPLAYS_FIXTURE_RENDER_DIR:-}
printf '#!%s\nexec python3 %q "$@"\n' "$(command -v bash)" "$script_dir/fake-helper.py" \
    >"$fixture_root/helper.sh"
chmod +x "$fixture_root/helper.sh"

fixture_config="$XDG_CONFIG_HOME/quickshell/$STILLSUIT_CONFIG_ID"
mkdir -p "$fixture_config/plugins" "$fixture_config/qml/Stillsuit"
cp -- "$script_dir/fixture-shell.qml" "$fixture_config/shell.qml"
cp -- "$script_dir/../FixtureTheme.js" "$fixture_config/FixtureTheme.js"
cp -R -- "$plugin_root" "$fixture_config/plugins/displays"
ln -s "$source_root/ui" "$fixture_config/qml/Stillsuit/Ui"
export QML_IMPORT_PATH="$fixture_config/qml"

if ! timeout 20s quickshell --config "$STILLSUIT_CONFIG_ID" --no-color \
        >"$fixture_root/quickshell.log" 2>&1; then
    sed -n '1,200p' "$fixture_root/quickshell.log" >&2
    exit 1
fi
if rg -n 'ERROR qml| ERROR:|DISPLAYS_FIXTURE_FAIL|TypeError|ReferenceError' \
        "$fixture_root/quickshell.log"; then
    sed -n '1,200p' "$fixture_root/quickshell.log" >&2
    exit 1
fi
grep -F 'DISPLAYS_FIXTURE_OK' "$fixture_root/quickshell.log"
printf 'displays QML fixture ok\n'
