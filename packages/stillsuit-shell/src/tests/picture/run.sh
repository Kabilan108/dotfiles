#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state"
export QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH="$tmp/qml" PICTURE_HELPER="$here/fake-helper.py"
export PICTURE_RENDER_DIR=${PICTURE_RENDER_DIR:-}
unset DBUS_SESSION_BUS_ADDRESS WAYLAND_DISPLAY
mkdir -p "$tmp/qml/Stillsuit" "$tmp/state"
ln -s "$src/ui" "$tmp/qml/Stillsuit/Ui"
cp -R "$src/plugins/builtin/picture" "$tmp/picture"
cp "$here/../FixtureTheme.js" "$tmp/"
cp "$here/fixture-shell.qml" "$tmp/shell.qml"
for scenario in aoc dells; do
    export PICTURE_SCENARIO=$scenario
    rm -f "$tmp/state/picture.json"
    if ! timeout 20s qs --no-color -p "$tmp/shell.qml" >"$tmp/log" 2>&1; then
        cat "$tmp/log"
        exit 1
    fi
    cat "$tmp/log"
    grep -q PICTURE_OK "$tmp/log"
    if grep -E 'ERROR|TypeError|ReferenceError|Unable to assign' "$tmp/log"; then
        exit 1
    fi
done
