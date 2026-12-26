#!/usr/bin/env bash
set -euo pipefail

fixture_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
package_dir=$(cd -- "$fixture_dir/../../.." && pwd)
tmp_dir=$(mktemp -d -t stillsuit-d5.XXXXXXXX)
shell_pid=""
socket_pid=""

cleanup() {
  local status=$?
  if [[ -n $shell_pid ]] && kill -0 "$shell_pid" 2>/dev/null; then kill "$shell_pid"; wait "$shell_pid" 2>/dev/null || true; fi
  if [[ -n $socket_pid ]] && kill -0 "$socket_pid" 2>/dev/null; then kill "$socket_pid"; wait "$socket_pid" 2>/dev/null || true; fi
  if [[ -z ${STILLSUIT_FIXTURE_KEEP:-} ]]; then rm -rf -- "$tmp_dir"; else printf 'fixture retained: %s\n' "$tmp_dir" >&2; fi
  exit "$status"
}
trap cleanup EXIT

export HOME="$tmp_dir/home"
export XDG_CONFIG_HOME="$tmp_dir/config"
export XDG_DATA_HOME="$tmp_dir/data"
export XDG_CACHE_HOME="$tmp_dir/cache"
export XDG_STATE_HOME="$tmp_dir/state"
export XDG_RUNTIME_DIR="$tmp_dir/runtime"
export STILLSUIT_FIXTURE_MEETING_STATE="$tmp_dir/meeting.json"
export STILLSUIT_FIXTURE_MEETING_JOBS="$tmp_dir/jobs.json"
export STILLSUIT_FIXTURE_MEETING_HELPER="$fixture_dir/fake-meeting-control"
export STILLSUIT_FIXTURE_MEETING_CONTROL_LOG="$tmp_dir/meeting-control.log"
export STILLSUIT_FIXTURE_OPEN_HELPER="$fixture_dir/fake-open"
export STILLSUIT_FIXTURE_OPEN_LOG="$tmp_dir/open.log"
export STILLSUIT_FIXTURE_SOCKET="$tmp_dir/dictator.sock"
export QT_QPA_PLATFORM=offscreen
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

for variable_name in HOME XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME XDG_RUNTIME_DIR; do
  [[ ${!variable_name} == "$tmp_dir"/* ]] || { echo "fixture escaped temporary roots: $variable_name" >&2; exit 1; }
done

printf '%s\n' '{"schemaVersion":1,"phase":"completed","label":"fixture","note_path":"/tmp/fixture-note.md","visible_until":4102444800}' > "$STILLSUIT_FIXTURE_MEETING_STATE"
jq -n '{schemaVersion:1, jobs:[
  {job_id:("a"*32),phase:"queued",title:"Queued newest",label:"Minutes queued",attempt:1,updated_at:700,created_at:700},
  {job_id:("b"*32),phase:"transcribing",title:"Processing",label:"Transcribing meeting",progress:62,total:100,attempt:1,updated_at:600,created_at:600},
  {job_id:("c"*32),phase:"error",title:"Failed C",label:"Meeting failed",error:"Siren failed\nfull diagnostic C",attempt:1,updated_at:500,created_at:500},
  {job_id:("d"*32),phase:"error",title:"Failed D",label:"Meeting failed",error:"failure D",attempt:2,updated_at:400,created_at:400},
  {job_id:("e"*32),phase:"error",title:"Failed E",label:"Meeting failed",error:"failure E",attempt:1,updated_at:300,created_at:300},
  {job_id:("f"*32),phase:"error",title:"Failed F",label:"Meeting failed",error:"failure F",attempt:1,updated_at:200,created_at:200},
  {job_id:("0"*32),phase:"error",title:"Failed G",label:"Meeting failed",error:"failure G",attempt:1,updated_at:100,created_at:100},
  {job_id:("1"*32),phase:"completed",title:"Completed newest",label:"Meeting note ready",note_path:"/tmp/completed-1.md",attempt:1,updated_at:900,completed_at:900,created_at:50},
  {job_id:("2"*32),phase:"completed",title:"Completed older",label:"Meeting note ready",note_path:"/tmp/completed-2.md",attempt:1,updated_at:800,completed_at:800,created_at:40},
  {job_id:("3"*32),phase:"completed",title:"Completed oldest",label:"Meeting note ready",note_path:"/tmp/completed-3.md",attempt:1,updated_at:700,completed_at:700,created_at:30}
]}' > "$STILLSUIT_FIXTURE_MEETING_JOBS"
start_socket_server() {
  python3 "$fixture_dir/socket-server.py" "$STILLSUIT_FIXTURE_SOCKET" >"$tmp_dir/socket.log" 2>&1 &
  socket_pid=$!
  for _ in {1..100}; do [[ -S $STILLSUIT_FIXTURE_SOCKET ]] && break; sleep 0.02; done
  [[ -S $STILLSUIT_FIXTURE_SOCKET ]]
}
stop_socket_server() {
  kill "$socket_pid"
  wait "$socket_pid" 2>/dev/null || true
  socket_pid=""
}

config_dir="$tmp_dir/quickshell"
mkdir -p "$config_dir/plugins/builtin" "$config_dir/services"
cp "$fixture_dir/WorkflowFixture.qml" "$config_dir/shell.qml"
cp -R "$package_dir/src/services/." "$config_dir/services/"
cp -R "$package_dir/src/plugins/builtin/workflows" "$config_dir/plugins/builtin/workflows"
cp -R "$package_dir/src/plugins/builtin/osd" "$config_dir/plugins/builtin/osd"
cp -R "$package_dir/src/plugins/builtin/recording" "$config_dir/plugins/builtin/recording"
mkdir -p "$config_dir/tests"
cp "$package_dir/src/tests/FixtureTheme.js" "$config_dir/tests/FixtureTheme.js"
cp -R "$package_dir/src/ui" "$config_dir/ui"

ipc() { qs ipc --pid "$shell_pid" call stillsuit-d5-fixture "$@"; }
wait_json() {
  local expression=$1 state
  for _ in {1..160}; do
    state=$(ipc state 2>/dev/null || true)
    if [[ -n $state ]] && jq -e "$expression" >/dev/null 2>&1 <<<"$state"; then printf '%s\n' "$state"; return 0; fi
    sleep 0.05
  done
  echo "fixture condition timed out: $expression" >&2
  ipc state >&2 || true
  return 1
}
start_shell() {
  qs --no-color -p "$config_dir" >"$tmp_dir/quickshell.log" 2>&1 &
  shell_pid=$!
  wait_json '.aggregateApiVersion == "1"' >/dev/null
}
stop_shell() {
  local pid=$shell_pid
  kill "$pid"
  wait "$pid" 2>/dev/null || true
  shell_pid=""
}

start_shell
wait_json '.dictator.reconnectAttempts >= 2 and .dictator.connectionState == "error"' >/dev/null
start_socket_server
wait_json '.dictator.socketConnections == 1 and .dictator.state == "recording" and .dictator.reconnectAttempts == 0' >/dev/null

stop_socket_server
wait_json '.dictator.connectionState == "error" and .dictator.reconnectAttempts >= 2 and (.dictator.visible | not) and .dictator.duration == ""' >/dev/null
rm -- "$STILLSUIT_FIXTURE_SOCKET"
start_socket_server
wait_json '.dictator.socketConnections == 2 and .dictator.state == "recording" and .dictator.reconnectAttempts == 0' >/dev/null

stop_socket_server
rm -- "$STILLSUIT_FIXTURE_SOCKET"
wait_json '.dictator.connectionState == "error" and .dictator.reconnectAttempts >= 2 and (.dictator.visible | not)' >/dev/null
start_socket_server
wait_json '.dictator.socketConnections == 3 and .dictator.state == "recording" and .dictator.reconnectAttempts == 0' >/dev/null
wait_json '.recording.phase == "unavailable" and .meeting.jobsStatus == "ready"' >/dev/null
state=$(ipc state)
jq -e '.serviceObjects == 1 and .osdServiceObjects == 1 and .overlays == 2 and .overlaySharesOsdService and .dictator.levels == 23 and .dictator.state == "recording" and .meeting.visible and .meeting.completed and .meeting.label == "fixture"' >/dev/null <<<"$state"

jq -e '.queue.failedCount == 5 and .queue.rowLimit == 5
  and (.queue.jobs | length) == 5
  and [.queue.jobs[].title] == ["Failed C","Failed D","Failed E","Failed F","Failed G"]
  and ([.queue.jobs[].phase] | all(. == "error"))' >/dev/null <<<"$state"

[[ $(ipc completionStart) == ok ]]
[[ $(ipc completionTick 2000) == waiting ]]
[[ $(ipc completionInteract true) == ok ]]
[[ $(ipc completionTick 5000) == waiting ]]
jq -e '.completion.remainingMs == 3000 and .completion.interactionActive and .completion.expirationCount == 0' >/dev/null <<<"$(ipc state)"
[[ $(ipc completionInteract false) == ok ]]
[[ $(ipc completionTick 2999) == waiting ]]
[[ $(ipc completionTick 1) == expired ]]
jq -e '.completion.remainingMs == 0 and (.completion.running | not) and .completion.expirationCount == 1' >/dev/null <<<"$(ipc state)"

[[ $(ipc openResult) == started ]]
for _ in {1..100}; do [[ -s $STILLSUIT_FIXTURE_OPEN_LOG ]] && break; sleep 0.02; done
[[ $(sed -n '1p' "$STILLSUIT_FIXTURE_OPEN_LOG") == '/tmp/fixture-note.md' ]]
[[ $(ipc copyMeetingPath) == copied ]]
jq -e '.meeting.copiedNotePath == "/tmp/fixture-note.md"
  and (.meeting.completionVisible | not)' >/dev/null <<<"$(ipc state)"
[[ $(ipc copyMeetingPath) == unavailable ]]

retry_id=$(printf 'c%.0s' {1..32})
[[ $(ipc doubleRetry "$retry_id") == '["started","unavailable"]' ]]
wait_json ".meeting.jobs[] | select(.jobId == \"$retry_id\" and .phase == \"queued\" and .attempt == 2)" >/dev/null
[[ $(grep -c "^retry $retry_id$" "$STILLSUIT_FIXTURE_MEETING_CONTROL_LOG") -eq 1 ]]

temporary_jobs="$STILLSUIT_FIXTURE_MEETING_JOBS.tmp"
jq '(.jobs[] | select(.job_id == ("d"*32) or .job_id == ("e"*32) or .job_id == ("f"*32))).phase = "completed"
  | (.jobs[] | select(.phase == "completed" and .note_path == null)).note_path = "/tmp/resolved.md"' \
  "$STILLSUIT_FIXTURE_MEETING_JOBS" > "$temporary_jobs"
mv -- "$temporary_jobs" "$STILLSUIT_FIXTURE_MEETING_JOBS"
wait_json '.queue.failedCount == 1 and (.queue.jobs | length) == 1
  and .queue.jobs[0].title == "Failed G" and .queue.jobs[0].phase == "error"' >/dev/null
[[ $(grep -c "^retry " "$STILLSUIT_FIXTURE_MEETING_CONTROL_LOG") -eq 1 ]]

printf '%s\n' '{"schemaVersion":1,"phase":"error","label":"fixture failed","error":"fixture error","visible_until":4102444800}' > "$STILLSUIT_FIXTURE_MEETING_STATE"
[[ $(ipc refresh) == ok ]]
wait_json '.meeting.failed and .meeting.visible and .meeting.failureVisible
  and .meeting.label == "fixture failed" and .meeting.errorMessage == "fixture error"' >/dev/null

printf '%s\n' '{"job_id":"legacy-job","phase":"completed","label":"legacy fixture","progress":1,"total":1,"note_path":"/tmp/legacy-note.md","error":"","updated_at":1788134400,"visible_until":4102444800}' > "$STILLSUIT_FIXTURE_MEETING_STATE"
[[ $(ipc refresh) == ok ]]
wait_json '.meeting.status == "unsupported" and .meeting.phase == "idle" and (.meeting.completed | not) and .meeting.label == "" and .meeting.errorMessage == "meeting status schemaVersion must be 1"' >/dev/null

printf '%s\n' '{"schemaVersion":2,"phase":"recording"}' > "$STILLSUIT_FIXTURE_MEETING_STATE"
[[ $(ipc refresh) == ok ]]
wait_json '.meeting.status == "unsupported" and .meeting.phase == "idle"' >/dev/null

stop_shell
retry_count_before_reload=$(grep -c '^retry ' "$STILLSUIT_FIXTURE_MEETING_CONTROL_LOG")
start_shell
[[ $(grep -c '^retry ' "$STILLSUIT_FIXTURE_MEETING_CONTROL_LOG") -eq "$retry_count_before_reload" ]]

if rg -n '(^|[^[:alnum:]_])(Timer|FileView|PwObjectTracker|Socket|Process|IpcHandler)[[:space:]]*\{' "$package_dir/src/plugins/builtin/osd/OsdOverlay.qml"; then
  echo "presentational OSD overlay owns workflow authority" >&2
  exit 1
fi
rg -n 'running: root\.visible && \(root\.completed \|\| root\.failed\)' "$package_dir/src/services/MeetingService.qml" >/dev/null
if rg -n 'ERROR:|Failed to load configuration|Type .* unavailable' "$tmp_dir/quickshell.log"; then
  echo "fixture log contains a QML load error" >&2
  exit 1
fi

echo "d5-workflows: ok"
