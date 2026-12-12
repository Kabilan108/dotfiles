#!/usr/bin/env bash
set -euo pipefail

fixture_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ ${STILLSUIT_NOTIFICATION_VIEW_TEST_BUS:-} != 1 ]]; then
  exec env -u DISPLAY -u WAYLAND_DISPLAY -u NIRI_SOCKET -u SWAYSOCK \
    dbus-run-session --config-file="$fixture_dir/session-bus.conf" -- \
    env STILLSUIT_NOTIFICATION_VIEW_TEST_BUS=1 "$0" "$@"
fi

if [[ -z ${DBUS_SESSION_BUS_ADDRESS:-} ]]; then
  echo "view fixture bug: no private D-Bus session" >&2
  exit 1
fi

tmp_dir=$(mktemp -d -t stillsuit-notification-views.XXXXXXXX)
fixture_home_dir="$tmp_dir/home"
config_home_dir="$tmp_dir/xdg-config"
data_home_dir="$tmp_dir/xdg-data"
cache_home_dir="$tmp_dir/xdg-cache"
state_dir="$tmp_dir/xdg-state"
runtime_dir="$tmp_dir/xdg-runtime"
config_dir="$tmp_dir/fixture-config"
shots_dir=${STILLSUIT_NOTIFICATION_VIEW_SHOTS:-}
export HOME="$fixture_home_dir"
export XDG_CONFIG_HOME="$config_home_dir"
export XDG_DATA_HOME="$data_home_dir"
export XDG_CACHE_HOME="$cache_home_dir"
export XDG_STATE_HOME="$state_dir"
export XDG_RUNTIME_DIR="$runtime_dir"
export QT_QPA_PLATFORM=wayland
unset DISPLAY NIRI_SOCKET SWAYSOCK WAYLAND_DISPLAY
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" \
  "$XDG_STATE_HOME" "$XDG_RUNTIME_DIR" "$config_dir/src/services" "$config_dir/src/plugins/builtin"
chmod 700 "$runtime_dir"
cp "$fixture_dir/view-fixture-shell.qml" "$config_dir/shell.qml"
for name in NotificationModel.js NotificationPolicy.js NotificationSource.js NotificationLinks.js \
  NotificationLayout.js NotificationService.qml; do
  cp "$fixture_dir/../../services/$name" "$config_dir/src/services/$name"
done
cp -R "$fixture_dir/../../ui" "$config_dir/src/ui"
cp -R "$fixture_dir/../../plugins/builtin/notifications" "$config_dir/src/plugins/builtin/notifications"
theme_file=${STILLSUIT_NOTIFICATION_VIEW_THEME_FILE:-$fixture_dir/../../../design-lab/themes/catppuccin-mocha.json}
cp "$theme_file" "$config_dir/theme.json"
export STILLSUIT_NOTIFICATION_VIEW_THEME="$config_dir/theme.json"
shell_pid=""
sway_pid=""

assert_private_environment() {
  local variable_name variable_value
  for variable_name in HOME XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME XDG_RUNTIME_DIR; do
    variable_value=${!variable_name}
    if [[ $variable_value != "$tmp_dir"/* ]]; then
      printf 'view fixture bug: %s is outside temporary root: %s\n' "$variable_name" "$variable_value" >&2
      return 1
    fi
  done
  if [[ -n ${DISPLAY:-} || -n ${NIRI_SOCKET:-} || -n ${SWAYSOCK:-} ]]; then
    echo "view fixture bug: a desktop session variable leaked into the fixture" >&2
    return 1
  fi
}

assert_private_environment

# shellcheck disable=SC2329 # Invoked by the EXIT trap.
cleanup() {
  if [[ -n $shell_pid ]] && kill -0 "$shell_pid" 2>/dev/null; then
    kill "$shell_pid"
    wait "$shell_pid" 2>/dev/null || true
  fi
  if [[ -n $sway_pid ]] && kill -0 "$sway_pid" 2>/dev/null; then
    kill -TERM "$sway_pid"
    wait "$sway_pid" 2>/dev/null || true
  fi
  rm -rf -- "$tmp_dir"
}
trap cleanup EXIT

sway_bin=$(command -v sway || printf '%s/bin/sway' "$(nix build --no-link --print-out-paths nixpkgs#sway)")
printf '%s\n' 'output * resolution 1600x900' >"$tmp_dir/sway.conf"
DBUS_SESSION_BUS_ADDRESS="unix:path=$tmp_dir/no-session-bus" \
  WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=2 WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman \
  "$sway_bin" -c "$tmp_dir/sway.conf" >"$tmp_dir/sway.log" 2>&1 &
sway_pid=$!

wayland_socket=""
for _ in {1..150}; do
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
  cat "$tmp_dir/sway.log" >&2
  echo "view fixture compositor did not start" >&2
  exit 1
fi
export WAYLAND_DISPLAY=${wayland_socket##*/}
[[ $wayland_socket == "$tmp_dir"/* ]]

qs --no-color -p "$config_dir" >"$tmp_dir/quickshell.log" 2>&1 &
shell_pid=$!

view_ipc() { qs ipc --pid "$shell_pid" call stillsuit-notification-view-fixture "$@"; }

wait_view() {
  local expression=$1 _ state
  for _ in {1..80}; do
    state=$(view_ipc state 2>/dev/null || true)
    if [[ -n $state ]] && jq -e "$expression" >/dev/null 2>&1 <<<"$state"; then
      printf '%s\n' "$state"
      return 0
    fi
    sleep 0.05
  done
  echo "view condition timed out: $expression" >&2
  view_ipc state >&2 || true
  return 1
}

check_idle() {
  local result
  [[ $(view_ipc frameProbeStart) == ok ]]
  sleep "$1"
  result=$(view_ipc frameProbeRead)
  if ! jq -e '.frames == 0' >/dev/null <<<"$result"; then
    echo "unexpected notification frames during ${1}s of idle: $result" >&2
    view_ipc state >&2
    exit 1
  fi
}

shot() {
  [[ -n $shots_dir ]] || return 0
  mkdir -p "$shots_dir"
  sleep 0.15
  grim -o "$(view_ipc firstOutput)" "$shots_dir/$1.png"
}

ready=""
for _ in {1..160}; do
  if [[ $(view_ipc ready 2>/dev/null || true) == ready ]]; then ready=1; break; fi
  sleep 0.05
done
if [[ -z $ready ]]; then
  cat "$tmp_dir/quickshell.log" >&2
  echo "notification view fixture did not become ready" >&2
  exit 1
fi

jq -e '.outputs == 2 and .toastViews == .outputs and .widgetViews == .outputs' \
  >/dev/null <<<"$(view_ipc topology)"
[[ $(view_ipc linkProof) == ok ]]
slot() { printf '.decks[] | select(.key == "%s") | .slots[] | select(.key == "%s")' "$1" "$2"; }
deck() { printf '.decks[] | select(.key == "%s")' "$1"; }

entering=$(view_ipc add a app:one)
jq -e "$(slot app:one a) | .presence < 0.5 and .offsetX > 24" >/dev/null <<<"$entering"
wait_view "$(slot app:one a) | .presence == 1 and .offsetX == 0" >/dev/null

view_ipc capture >/dev/null
jq -e "$(slot app:one a) | .alive" >/dev/null <<<"$(view_ipc touch a)"
view_ipc add b app:one >/dev/null
stacked=$(wait_view "$(slot app:one b) | .presence == 1 and .scale == 1")
jq -e "[$(deck app:one) | .slots[].key] == [\"b\", \"a\"] and ($(slot app:one a) | .alive and .y == 7)" \
  >/dev/null <<<"$stacked"

view_ipc add c app:two >/dev/null
view_ipc add d app:three >/dev/null
layout=$(wait_view "($(deck app:two) | .y == .targetY) and ($(deck app:one) | .y == .targetY)
  and ($(slot app:three d) | .presence == 1)")
jq -e "[.decks[].key] | contains([\"app:three\", \"app:two\", \"app:one\"])" >/dev/null <<<"$layout"
jq -e "($(deck app:two) | .targetY) - ($(deck app:three) | .layoutHeight) | . > 0 and . <= 24" >/dev/null <<<"$layout"
jq -e "($(deck app:one) | .targetY) - ($(deck app:two) | .targetY) == ($(deck app:two) | .targetY)" \
  >/dev/null <<<"$layout"
before_y=$(jq "$(deck app:one) | .targetY" <<<"$layout")

view_ipc capture >/dev/null
leaving=$(view_ipc dismiss c)
jq -e "($(deck app:two) | .exiting) and ($(slot app:two c) | .exiting)" >/dev/null <<<"$leaving"
moving=$(view_ipc state)
jq -e --argjson before "$before_y" "($(deck app:one) | .targetY) < \$before
  and ($(deck app:one) | .y) > ($(deck app:one) | .targetY)" >/dev/null <<<"$moving"
wait_view '[.decks[].key] | index("app:two") == null' >/dev/null
jq -e 'all(.alive)' >/dev/null <<<"$(view_ipc decksAlive)"
wait_view "($(deck app:one) | .y == .targetY)" >/dev/null

swiped=$(view_ipc swipe b)
jq -e "$(slot app:one b) | .exiting and .offsetX >= 120" >/dev/null <<<"$swiped"
sleep 0.05
jq -e "$(slot app:one b) | .offsetX > 140" >/dev/null <<<"$(view_ipc state)"
wait_view "[$(deck app:one) | .slots[].key] == [\"a\"] and ($(slot app:one a) | .y == 0)" >/dev/null
jq -e '.popups | index("b") == null' >/dev/null <<<"$(view_ipc state)"

jq -e "$(slot app:one a) | .exiting | not" >/dev/null <<<"$(view_ipc snapBack a)"
wait_view "$(slot app:one a) | .offsetX == 0 and (.exiting | not)" >/dev/null

view_ipc add e app:one >/dev/null
wait_view "$(slot app:one e) | .presence == 1" >/dev/null
view_ipc expand app:one >/dev/null
spread=$(wait_view "($(deck app:one) | .expanded) and ($(slot app:one a) | .y > 40)")
jq -e "($(deck app:one) | .layoutHeight) > ($(slot app:one a) | .y)" >/dev/null <<<"$spread"
view_ipc collapse >/dev/null
wait_view "$(slot app:one a) | .y == 7" >/dev/null

quiet=$(view_ipc clickWidget)
jq -e '.quiet and .icon == "moon" and .label == "3" and .tooltip == "Allow notifications · 3 held"' \
  >/dev/null <<<"$quiet"
jq -e '(.rendered | length) > 0 and all(.decks[]; .exiting)' >/dev/null <<<"$(view_ipc state)"
wait_view '(.rendered | length) == 0 and .extent == 0 and (.held | length) == 3' >/dev/null
jq -e '(.quiet | not) and .icon == "notifications" and .label == ""
  and .tooltip == "Silence notifications"' >/dev/null <<<"$(view_ipc clickWidget)"
wait_view '(.popups | length) == 3 and all(.decks[].slots[]; .presence == 1)' >/dev/null
jq -e '.notice.active | not' >/dev/null <<<"$(view_ipc state)"
view_ipc clearAll >/dev/null
wait_view '(.rendered | length) == 0 and (.notice.mapped | not) and (.overlayVisible | not)' >/dev/null

view_ipc addRich rich app:rich >/dev/null
compact=$(wait_view "$(slot app:rich rich) | .presence == 1 and .settled")
jq -e "$(slot app:rich rich) | (.detailed | not) and (.actionsShown | not) and .bodyLines == 2
  and .height == .cardHeight" >/dev/null <<<"$compact"
compact_height=$(jq "$(slot app:rich rich) | .cardHeight" <<<"$compact")
shot compact-card
view_ipc hover app:rich on >/dev/null
detailed=$(wait_view "($(deck app:rich) | .expanded) and ($(slot app:rich rich) | .settled and .detailed)")
jq -e --argjson compact "$compact_height" "$(slot app:rich rich) | .actionsShown and .bodyLines > 2
  and .cardHeight > \$compact and .height == .cardHeight" >/dev/null <<<"$detailed"
shot hover-expanded-card
view_ipc hover app:rich off >/dev/null
wait_view "($(deck app:rich) | .expanded | not) and ($(slot app:rich rich) | .settled
  and (.detailed | not) and .height == $compact_height)" >/dev/null

view_ipc addRich rich-2 app:rich >/dev/null
view_ipc addRich rich-3 app:rich >/dev/null
ghosts=$(wait_view "$(deck app:rich) | .settled and (.slots | length == 3)
  and all(.slots[]; .presence == 1 and .settled)")
jq -e "($(slot app:rich rich-3) | .height) as \$front
  | ($(slot app:rich rich-2) | .y == 7 and (.width - .width * .scale | round) == 20)
  and ($(slot app:rich rich) | .y == 14 and (.width - .width * .scale | round) == 44)
  and ($(deck app:rich) | .layoutHeight == \$front + 14)" >/dev/null <<<"$ghosts"
shot hover-stack
check_idle 0.6
view_ipc hover app:rich on >/dev/null
wait_view "($(deck app:rich) | .expanded) and all($(deck app:rich) | .slots[]; .settled and .detailed)" \
  >/dev/null
shot hover-stack-expanded
pressed=$(view_ipc pressAction rich-3 Reply)
jq -e '(.invoked | index("rich-3:reply")) != null and (.popups | index("rich-3")) == null' \
  >/dev/null <<<"$pressed"
view_ipc hover app:rich off >/dev/null
view_ipc clearAll >/dev/null
wait_view '(.rendered | length) == 0' >/dev/null

view_ipc addCritical alarm app:alarm >/dev/null
critical=$(wait_view "$(slot app:alarm alarm) | .presence == 1 and .settled and .imageShown")
jq -e "($(deck app:alarm) | .expanded | not) and ($(slot app:alarm alarm) | .detailed and .actionsShown)" \
  >/dev/null <<<"$critical"
jq -e "$(slot app:rich rich) | .imageShown | not" >/dev/null <<<"$compact"
on_notice=$(view_ipc clickWidget)
jq -e '.quiet and .label == ""' >/dev/null <<<"$on_notice"
noticed=$(wait_view ".decksTop as \$top | .notice.active and .notice.presence == 1 and .notice.quiet
  and .notice.text == \"Quiet mode on\" and .notice.icon == \"moon\" and \$top > .notice.height
  and ($(deck app:alarm) | .settled and .targetY == \$top)
  and ($(slot app:alarm alarm) | .settled and (.exiting | not))")
jq -e '.inputHeight < .extent' >/dev/null <<<"$noticed"
jq -e '.notice.active | not' >/dev/null <<<"$(view_ipc secondOutputState)"
shot quiet-notice-with-critical
check_idle 0.3
wait_view "(.notice.active | not) and .notice.presence == 0 and ($(deck app:alarm) | .y == 0)" >/dev/null
view_ipc clearAll >/dev/null
wait_view '(.rendered | length) == 0 and (.overlayVisible | not)' >/dev/null

off_notice=$(view_ipc toggleFromIpc)
jq -e '.quiet | not' >/dev/null <<<"$off_notice"
wait_view '.notice.active and .notice.presence == 1 and (.notice.quiet | not)
  and .notice.text == "Notifications on" and .notice.icon == "notifications"
  and .overlayVisible and .inputHeight == 1' >/dev/null
shot notifications-on-notice
wait_view '(.notice.mapped | not) and (.overlayVisible | not)' >/dev/null

view_ipc setReducedMotion on >/dev/null
view_ipc add calm app:calm >/dev/null
wait_view "$(slot app:calm calm) | .presence == 1" >/dev/null
reduced=$(view_ipc add calm-2 app:calm)
jq -e "$(slot app:calm calm-2) | .presence == 1 and .offsetX == 0 and .y == 0" >/dev/null <<<"$reduced"
jq -e '.quiet' >/dev/null <<<"$(view_ipc clickWidget)"
jq -e '.notice.active and .notice.presence == 1' >/dev/null <<<"$(view_ipc state)"
wait_view '(.rendered | length) == 0 and (.held | length) == 2' >/dev/null
jq -e '.quiet | not' >/dev/null <<<"$(view_ipc clickWidget)"
wait_view '(.notice.active | not) and (.popups | length) == 2' >/dev/null
view_ipc setReducedMotion off >/dev/null
view_ipc clearAll >/dev/null

if grep -E ' ERROR| FATAL|Cannot create delegate|Required property|TypeError|ReferenceError|is not defined|Binding loop' \
    "$tmp_dir/quickshell.log"; then
  echo "view fixture logged a QML error" >&2
  exit 1
fi
echo "notification view fixture: ok"
