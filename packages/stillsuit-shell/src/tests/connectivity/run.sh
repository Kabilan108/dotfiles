#!/usr/bin/env bash

set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_root=$(cd -- "$script_dir/../.." && pwd)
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
export STILLSUIT_CONFIG_ID=stillsuit-connectivity-fixture
unset DBUS_SESSION_BUS_ADDRESS

mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" \
    "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

fixture_config="$XDG_CONFIG_HOME/quickshell/$STILLSUIT_CONFIG_ID"
mkdir -p "$(dirname -- "$fixture_config")"
cp -R -- "$source_root" "$fixture_config"
cp -- "$script_dir/fixture-shell.qml" "$fixture_config/shell.qml"

python3 "$script_dir/helper_test.py"

owned_sources=(
    "$source_root/services/NetworkService.qml"
    "$source_root/services/BluetoothService.qml"
    "$source_root/plugins/builtin/network"
    "$source_root/plugins/builtin/bluetooth"
)

if rg -n '#[0-9a-fA-F]{6}|\.palette\.|theme\.(colors|controls|geometry)\.' "${owned_sources[@]}"; then
    printf 'connectivity source contains a raw or legacy palette reference\n' >&2
    exit 1
fi
if rg -n 'bash -lc|sh -c|password.*command|command:.*password|last.*password' "${owned_sources[@]}"; then
    printf 'connectivity source exposes a shell or password command path\n' >&2
    exit 1
fi

rg -F 'stdinEnabled: true' "$source_root/services/NetworkService.qml" >/dev/null
rg -F 'helper.write(JSON.stringify(request) + "\n")' "$source_root/services/NetworkService.qml" >/dev/null
rg -F 'name === "MobergAnalytics"' "$source_root/plugins/builtin/network/Panel.qml" >/dev/null
rg -F 'read-only' "$source_root/plugins/builtin/network/Panel.qml" >/dev/null
rg -F 'running: root.helperReady && (!root.networkingActive || root.panelOpen)' \
    "$source_root/services/NetworkService.qml" >/dev/null
if rg -x '\s*running: root\.helperReady' "$source_root/services/NetworkService.qml"; then
    printf 'network helper snapshot polling is unconditional\n' >&2
    exit 1
fi
if [ "$(rg -c -F 'root.opened && root.service ? root.service.' "$source_root/plugins/builtin/network/Panel.qml")" != 3 ]; then
    printf 'network panel derives rows while closed\n' >&2
    exit 1
fi
rg -F 'preferredDefaultAudioSink = node' "$source_root/services/BluetoothService.qml" >/dev/null
bluetooth_panel="$source_root/plugins/builtin/bluetooth/Panel.qml"
rg -F 'service.forgetDevice(device)' "$bluetooth_panel" >/dev/null
rg -F 'onClicked: root.openManager()' "$bluetooth_panel" >/dev/null
rg -F 'command: root.managerPath !== "" ? [root.managerPath] : []' "$source_root/services/BluetoothService.qml" >/dev/null
rg -F 'onActivated: root.service.stopScan()' "$bluetooth_panel" >/dev/null
rg -U -F $'if (service && service.scanning)\n            service.stopScan()' "$bluetooth_panel" >/dev/null
rg -F 'Ui.ShellPlate {' "$bluetooth_panel" >/dev/null
rg -F 'Ui.DeviceIcons.bluetooth(' "$bluetooth_panel" >/dev/null
if [ "$(rg -c -F 'root.opened && root.ready ? root.' "$bluetooth_panel")" != 3 ]; then
    printf 'bluetooth panel derives rows while closed\n' >&2
    exit 1
fi
if rg -n 'Timer \{|Process \{|Socket \{|setInterval|setTimeout' "$source_root/plugins/builtin/bluetooth"/*.qml; then
    printf 'bluetooth views must not own timers, processes or sockets\n' >&2
    exit 1
fi
if rg -n 'cancelPair|passkey|pinCode|"[0-9]{3} [0-9]{3}"' "$source_root/plugins/builtin/bluetooth"; then
    printf 'bluetooth panel offers a pairing action the service does not provide\n' >&2
    exit 1
fi
rg -U -F $'anchors.topMargin: 1\n        anchors.bottomMargin: 1' \
    "$source_root/plugins/builtin/bluetooth/DeviceRow.qml" >/dev/null
if rg -F 'active: root.service.scanning' "$bluetooth_panel" \
        || rg -F 'destructive: root.service.scanning' "$bluetooth_panel"; then
    printf 'bluetooth stop action diverges from scan button styling\n' >&2
    exit 1
fi
if rg -F 'BlueZ adapter is enabled' "$source_root/plugins/builtin/bluetooth/Panel.qml"; then
    printf 'bluetooth toggle contains redundant adapter status text\n' >&2
    exit 1
fi
if rg -F 'No connected devices' "$source_root/plugins/builtin/bluetooth/Panel.qml" \
        || rg -F 'No disconnected paired devices' "$source_root/plugins/builtin/bluetooth/Panel.qml"; then
    printf 'bluetooth panel contains a redundant empty section\n' >&2
    exit 1
fi

for panel in network bluetooth; do
    panel_path="$source_root/plugins/builtin/$panel/Panel.qml"
    rg -F 'required property var screen' "$panel_path" >/dev/null
    rg -F 'readonly property bool hostedPanel: true' "$panel_path" >/dev/null
done

if ! timeout 20s quickshell --config "$STILLSUIT_CONFIG_ID" --no-color \
        >"$fixture_root/quickshell.log" 2>&1; then
    sed -n '1,260p' "$fixture_root/quickshell.log" >&2
    exit 1
fi
if rg -n 'ERROR qml| ERROR:|CONNECTIVITY_FIXTURE_FAIL' "$fixture_root/quickshell.log"; then
    sed -n '1,260p' "$fixture_root/quickshell.log" >&2
    exit 1
fi
grep -F 'CONNECTIVITY_FIXTURE_OK' "$fixture_root/quickshell.log" >/dev/null
printf 'connectivity QML fixture ok\n'
