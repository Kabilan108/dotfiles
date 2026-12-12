#!/usr/bin/env bash
set -euo pipefail
test_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_dir=$(cd -- "$test_dir/../.." && pwd)
package_dir=$(cd -- "$source_dir/.." && pwd)
sandbox=$(mktemp -d /tmp/stillsuit-workbench-test.XXXXXXXX)
launcher_pid=""
cleanup() {
    local status=$?
    if [[ $status -ne 0 && -f $sandbox/shell.log ]]; then grep -v "WARN scene" "$sandbox/shell.log" | tail -40; fi
    if [[ -n $launcher_pid ]]; then kill -TERM "$launcher_pid" 2>/dev/null || true; wait "$launcher_pid" 2>/dev/null || true; fi
    pkill -f "sway -c $sandbox/sway.conf" 2>/dev/null || true
    rm -rf -- "$sandbox"
    exit "$status"
}
trap cleanup EXIT

models_config_id=stillsuit-workbench-models
models_root="$sandbox/models"
mkdir -p "$models_root/config/quickshell" "$models_root/runtime"
chmod 700 "$models_root/runtime"
cp -R -- "$source_dir" "$models_root/config/quickshell/$models_config_id"
cp -- "$test_dir/models-shell.qml" "$models_root/config/quickshell/$models_config_id/shell.qml"
if ! env -u DISPLAY -u WAYLAND_DISPLAY -u NIRI_SOCKET -u DBUS_SESSION_BUS_ADDRESS \
        HOME="$models_root" XDG_CONFIG_HOME="$models_root/config" XDG_RUNTIME_DIR="$models_root/runtime" \
        XDG_STATE_HOME="$models_root/state" XDG_CACHE_HOME="$models_root/cache" \
        QT_QPA_PLATFORM=offscreen STILLSUIT_WORKBENCH_FIXTURES="$package_dir/design-lab/fixtures" \
        timeout 30s quickshell --config "$models_config_id" --no-color > "$models_root/models.log" 2>&1 \
        || grep -q "ERROR qml\| ERROR:\|WORKBENCH_MODELS_FAIL" "$models_root/models.log" \
        || ! grep -q "WORKBENCH_MODELS_OK" "$models_root/models.log"; then
    cat "$models_root/models.log"
    echo "workbench fixture models failed"
    exit 1
fi
grep -o "WORKBENCH_MODELS_OK.*" "$models_root/models.log"

export STILLSUIT_WORKBENCH_PACKAGED_SOURCE="$source_dir"
workbench=("$package_dir/bin/stillsuit-workbench" --source "$source_dir" --sandbox "$sandbox" --plugins "$sandbox/plugins" --theme "$package_dir/design-lab/themes/catppuccin-mocha.json")
"${workbench[@]}" --headless > "$sandbox/launcher.log" 2>&1 &
launcher_pid=$!

status() { "${workbench[@]}" status --json 2>/dev/null; }
call() { "${workbench[@]}" call "$@" 2>/dev/null; }
wait_for() {
    local description=$1 expression=$2 attempt
    for ((attempt = 0; attempt < 200; attempt++)); do
        if status | jq -e "$expression" > /dev/null 2>&1; then return 0; fi
        if ! kill -0 "$launcher_pid" 2>/dev/null; then cat "$sandbox/launcher.log"; echo "launcher exited while waiting for $description"; exit 1; fi
        sleep 0.1
    done
    echo "timed out waiting for $description"; status | jq . ; exit 1
}

wait_for "workbench readiness" '.ready == true and .fixture == "default" and .profile.active == "default" and .profile.state == "ready"'
status | jq -e '(.plugins | to_entries | map(select(.value.state == "error")) | length) == 0' > /dev/null
status | jq -e '.modelsApplied | index("stillsuit.battery") != null and index("stillsuit.audio") != null' > /dev/null

profile_config="$sandbox/config/stillsuit/runtime-discovery.json"
"$package_dir/bin/stillsuit-plugins" --config "$profile_config" \
    profile create work --name Work --description "Workbench profile"
wait_for "work profile discovery" '.profile.available | map(.id) | index("work") != null'
"${workbench[@]}" profiles | jq -e 'map(.id) == ["default", "work"]' > /dev/null
[[ $("${workbench[@]}" profile work 2>/dev/null) == started ]]
wait_for "work profile activation" '.profile.active == "work" and .profile.requested == "" and .profile.state == "ready"'
jq -e '.active == "work" and .revision == 1' "$sandbox/state/stillsuit/active-profile.json" > /dev/null
jq -e --arg sandbox "$sandbox" \
    '.profiles == ($sandbox + "/config/stillsuit/profiles.json")
        and .activeProfile == ($sandbox + "/state/stillsuit/active-profile.json")' \
    "$profile_config" > /dev/null
[[ $("${workbench[@]}" profile default 2>/dev/null) == started ]]
wait_for "default profile restored" '.profile.active == "default" and .profile.state == "ready"'

for example in stillsuit.example-widget stillsuit.example-panel stillsuit.example-counter; do
    wait_for "$example loaded" ".plugins[\"$example\"].enabled == true and (.plugins[\"$example\"].state // \"\") != \"error\""
done
[[ $("${workbench[@]}" open example-counter 2>/dev/null) == ok ]]
wait_for "example counter panel" '.selectedPanel == "stillsuit.example-counter"'
"${workbench[@]}" close 2>/dev/null
wait_for "example counter closed" '.selectedPanel == ""'

for fixture in $("${workbench[@]}" fixtures 2>/dev/null); do
    [[ $("${workbench[@]}" fixture "$fixture" 2>/dev/null) == ok ]]
    wait_for "fixture $fixture" ".fixture == \"$fixture\" and .ready == true"
    status | jq -e '(.services | to_entries | map(select(.value.state != "loaded")) | length) == 0' > /dev/null
done
[[ $("${workbench[@]}" fixture battery-low 2>/dev/null) == ok ]]
[[ $("${workbench[@]}" open battery 2>/dev/null) == ok ]]
wait_for "battery panel" '.selectedPanel == "stillsuit.battery"'
"${workbench[@]}" close 2>/dev/null
wait_for "battery panel closed" '.selectedPanel == ""'

plugin="$sandbox/plugins/probe"
mkdir -p "$plugin"
manifest='{"schemaVersion":1,"id":"stillsuit.probe","name":"Probe","version":"0.1.0","apiVersion":"1","kinds":["bar-widget"],"entryPoints":{"barWidget":"Widget.qml"},"scope":{"barWidget":"per-output"},"barWidget":{"defaultSection":"right","allowMultiple":false,"order":1}}'
write_widget() {
    printf 'import QtQuick\nimport Stillsuit.Ui\nShellBarCluster {\n    required property var context\n    required property string outputId\n    theme: context.theme\n    iconName: "agent"\n    label: "%s"\n}\n' "$1" > "$plugin/Widget.qml"
}
write_widget first
printf '%s\n' "$manifest" > "$plugin/manifest.json"
wait_for "probe discovery" '.plugins["stillsuit.probe"].visual["bar-widget"] == "loaded"'
first_revision=$(status | jq '.catalogRevision')
write_widget second
wait_for "probe edit" ".catalogRevision > $first_revision and .plugins[\"stillsuit.probe\"].visual[\"bar-widget\"] == \"loaded\""
printf '{ broken' > "$plugin/manifest.json"
wait_for "probe containment" '.plugins["stillsuit.probe"] == null and .ready == true and .plugins["stillsuit.bar"].visual.bar == "loaded"'
printf '%s\n' "$manifest" > "$plugin/manifest.json"
wait_for "probe recovery" '.plugins["stillsuit.probe"].visual["bar-widget"] == "loaded"'

[[ $("${workbench[@]}" notify "Workbench" "toast" 2>/dev/null) == ok ]]
[[ $("${workbench[@]}" fixture default 2>/dev/null) == ok ]]
wait_for "final state" '.ready == true and .fixture == "default"'
if grep -q "ERROR qml\| ERROR:" "$sandbox/shell.log"; then grep "ERROR" "$sandbox/shell.log"; exit 1; fi
echo "workbench: fixtures, real core, plugin create/edit/break/restore without restart: ok"
