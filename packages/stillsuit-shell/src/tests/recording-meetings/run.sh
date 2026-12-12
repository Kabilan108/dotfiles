#!/usr/bin/env bash
set -euo pipefail

fixture_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_root=$(cd -- "$fixture_dir/../.." && pwd)
tmp_dir=$(mktemp -d -t stillsuit-recording-meetings.XXXXXXXX)
shell_pid=""
sway_pid=""

cleanup() {
  local status=$?
  if [[ -n $shell_pid ]] && kill -0 "$shell_pid" 2>/dev/null; then kill -TERM "$shell_pid"; wait "$shell_pid" 2>/dev/null || true; fi
  if [[ -n $sway_pid ]] && kill -0 "$sway_pid" 2>/dev/null; then kill -TERM "$sway_pid"; wait "$sway_pid" 2>/dev/null || true; fi
  if [[ -z ${STILLSUIT_FIXTURE_KEEP:-} ]]; then rm -rf -- "$tmp_dir"; else printf 'fixture retained: %s\n' "$tmp_dir" >&2; fi
  exit "$status"
}
trap cleanup EXIT

export HOME="$tmp_dir/home"
export XDG_CONFIG_HOME="$tmp_dir/config"
export XDG_DATA_HOME="$tmp_dir/data"
export XDG_STATE_HOME="$tmp_dir/state"
export XDG_CACHE_HOME="$tmp_dir/cache"
export XDG_RUNTIME_DIR="$tmp_dir/runtime"
export QT_QPA_PLATFORM=wayland
unset DISPLAY
unset DBUS_SESSION_BUS_ADDRESS
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

sway_bin=$(command -v sway || true)
if [[ -z $sway_bin ]]; then sway_bin="$(nix build --no-link --print-out-paths nixpkgs#sway)/bin/sway"; fi
printf '%s\n' 'output * resolution 1280x720' > "$tmp_dir/sway.conf"
DBUS_SESSION_BUS_ADDRESS="unix:path=$tmp_dir/no-session-bus" \
  WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman \
  "$sway_bin" -c "$tmp_dir/sway.conf" > "$tmp_dir/sway.log" 2>&1 &
sway_pid=$!
wayland_socket=""
for _ in {1..100}; do
  for candidate in "$XDG_RUNTIME_DIR"/wayland-*; do
    if [[ -S $candidate ]]; then wayland_socket=$candidate; break; fi
  done
  [[ -n $wayland_socket ]] && break
  sleep 0.02
done
[[ -n $wayland_socket ]] || { cat "$tmp_dir/sway.log" >&2; exit 1; }
export WAYLAND_DISPLAY=${wayland_socket##*/}

config_dir="$tmp_dir/quickshell"
mkdir -p "$config_dir/plugins/builtin"
cp "$fixture_dir/fixture-shell.qml" "$config_dir/shell.qml"
cp -R "$source_root/ui" "$config_dir/ui"
mkdir -p "$config_dir/tests"
cp "$source_root/tests/FixtureTheme.js" "$config_dir/tests/FixtureTheme.js"
cp -R "$source_root/plugins/builtin/bar" "$config_dir/plugins/builtin/bar"
cp -R "$source_root/plugins/builtin/recording" "$config_dir/plugins/builtin/recording"

qs --no-color -p "$config_dir" > "$tmp_dir/quickshell.log" 2>&1 &
shell_pid=$!
ipc() { qs ipc --pid "$shell_pid" call stillsuit-recording-meetings-fixture "$@"; }
for _ in {1..120}; do [[ $(ipc ready 2>/dev/null || true) == ready ]] && break; sleep 0.05; done
[[ $(ipc ready) == ready ]]

anchor_x=$(jq -e '.anchorX | select(. > 244 and . < 270)' <<< "$(ipc state)")
jq -e '.nextKeyX == 244 and .recordingWidgetCollapsed and .recordingWidgetWidth == 0
  and (.recordingKeyVisible | not) and (.meetingKeyVisible | not)' <<< "$(ipc state)" >/dev/null
[[ $(ipc startFromPanel) == started ]]
jq -e '.recordingPhase == "recording" and .recordingOpen == false
  and (.recordingWidgetCollapsed | not)
  and .recordingKeyVisible and (.meetingKeyVisible | not)' \
  <<< "$(ipc state)" >/dev/null
jq -e --argjson x "$anchor_x" '.anchorX == $x and .nextKeyX > 244' <<< "$(ipc state)" >/dev/null
[[ $(ipc togglePauseFromPanel recording) == started ]]
jq -e '.recordingPhase == "paused" and .recordingOpen and .activeStatus == "Paused"
  and .recordingKeyVisible' \
  <<< "$(ipc state)" >/dev/null
jq -e --argjson x "$anchor_x" '.anchorX == $x' <<< "$(ipc state)" >/dev/null
[[ $(ipc togglePauseFromPanel paused) == started ]]
jq -e '.recordingPhase == "recording" and .recordingOpen and .activeStatus == "Recording"' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc cancelFromPanel) == started ]]
jq -e '.recordingPhase == "idle" and .recordingOpen == false
  and .recordingWidgetCollapsed and .recordingWidgetWidth == 0' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc finishMeetingFromPanel) == started ]]
jq -e '.recordingOpen == false' <<< "$(ipc state)" >/dev/null

[[ $(ipc completeExternally other-output) == closed ]]
[[ $(ipc completeExternally "$(ipc outputId)") == opened ]]
jq -e --argjson x "$anchor_x" '.anchorX == $x and .nextKeyX == 244' <<< "$(ipc state)" >/dev/null

[[ $(ipc startFromPanel) == started ]]
jq -e '.lastStartArgs[0:3] == ["--directory","/tmp/recordings","--monitor"]
  and .lastStartArgs[4:] == ["--title","fixture title","--target","monitor","--no-annotate","--desktop-audio","--no-microphone"]' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc selectTargetFromPanel region) == selected ]]
jq -e '.captureTarget == "region" and (.desktopAudio | not) and (.microphone | not)
  and (.annotateVisible | not)' <<< "$(ipc state)" >/dev/null
[[ $(ipc selectTargetFromPanel monitor) == selected ]]
jq -e '.captureTarget == "monitor" and .desktopAudio and .annotateVisible' <<< "$(ipc state)" >/dev/null
[[ $(ipc selectTargetFromPanel window) == selected ]]
jq -e '.captureTarget == "window" and (.desktopAudio | not) and (.annotateVisible | not)' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc startTargetFromPanel region false) == started ]]
jq -e '.recordingPhase == "recording" and .recordingOpen == false
  and .lastStartArgs[4:] == ["--title","fixture title","--target","region","--annotate","--no-desktop-audio","--no-microphone"]' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc startTargetFromPanel window true) == started ]]
jq -e '.recordingPhase == "idle" and .recordingOpen == false' <<< "$(ipc state)" >/dev/null
[[ $(ipc openRecording idle) == open ]]
jq -e '.captureTarget == "monitor" and (.annotate | not)' <<< "$(ipc state)" >/dev/null
[[ $(ipc setAnnotateFromPanel true) == ok ]]
[[ $(ipc startOpenPanel) == started ]]
jq -e '.recordingOpen == false and .lastStartArgs[7:9] == ["monitor","--annotate"]' <<< "$(ipc state)" >/dev/null

[[ $(ipc openRecording idle) == open ]]
jq -e '.panelMode == "setup" and .startLabel == "Start recording" and .monitorRows == 2
  and .drawer == ""' <<< "$(ipc state)" >/dev/null
[[ $(ipc selectTargetFromPanel region) == selected ]]
jq -e '.startLabel == "Select region"' <<< "$(ipc state)" >/dev/null
[[ $(ipc selectTargetFromPanel window) == selected ]]
jq -e '.startLabel == "Choose window"' <<< "$(ipc state)" >/dev/null
[[ $(ipc toggleDrawerFromPanel displays) == displays ]]
[[ $(ipc chooseMonitorFromPanel missing-output) == invalid ]]
jq -e '.drawer == "displays"' <<< "$(ipc state)" >/dev/null
[[ $(ipc chooseMonitorFromPanel FIXTURE-2) == selected ]]
jq -e '.drawer == "" and .selectedMonitor == "FIXTURE-2"' <<< "$(ipc state)" >/dev/null
[[ $(ipc toggleDrawerFromPanel displays) == displays ]]
[[ $(ipc selectTargetFromPanel monitor) == selected ]]
jq -e '.drawer == "" and .startLabel == "Start recording" and .selectedMonitor == "FIXTURE-2"' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc startOpenPanel) == started ]]
jq -e '.recordingOpen == false and .lastStartArgs[3] == "FIXTURE-2"' <<< "$(ipc state)" >/dev/null

[[ $(ipc setRecordingSnapshot unknown unknown) == ok ]]
[[ $(ipc openRecording recording) == open ]]
jq -e '.panelMode == "active" and .canFinishAsMeeting and .microphoneState == "off"
  and .activeStatus == "Recording" and .activeTarget == "eDP-1"' <<< "$(ipc state)" >/dev/null
[[ $(ipc setRecordingSnapshot false false) == ok ]]
jq -e '(.canFinishAsMeeting | not) and .microphoneState == "off"' <<< "$(ipc state)" >/dev/null
[[ $(ipc setRecordingSnapshot true false) == ok ]]
jq -e '.canFinishAsMeeting' <<< "$(ipc state)" >/dev/null
[[ $(ipc setRecordingSnapshot false true) == ok ]]
[[ $(ipc setMicrophone true true 0.5) == ok ]]
jq -e '.canFinishAsMeeting and .microphoneState == "live" and .microphoneLevelLive' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc setMicrophoneMuted true) == ok ]]
jq -e '.microphoneState == "muted" and (.microphoneLevelLive | not)' <<< "$(ipc state)" >/dev/null
[[ $(ipc setMicrophoneMuted false) == ok ]]
[[ $(ipc togglePauseFromPanel recording) == started ]]
jq -e '.recordingOpen and .activeStatus == "Paused" and .microphoneState == "paused"
  and (.microphoneLevelLive | not)' <<< "$(ipc state)" >/dev/null
[[ $(ipc togglePauseFromPanel paused) == started ]]
[[ $(ipc requestDiscardFromPanel) == discard ]]
[[ $(ipc keepRecordingFromPanel) == kept ]]
jq -e '.drawer == "" and .recordingPhase == "recording" and .recordingOpen' <<< "$(ipc state)" >/dev/null
[[ $(ipc requestDiscardFromPanel) == discard ]]
[[ $(ipc setRecordingPhase completed) == ok ]]
jq -e '.panelMode == "completed" and .drawer == ""' <<< "$(ipc state)" >/dev/null
[[ $(ipc setRecordingPhase recording) == ok ]]
[[ $(ipc finishFromPanel) == started ]]
jq -e '.finishCount == 1 and .recordingOpen and .panelMode == "active"' <<< "$(ipc state)" >/dev/null
[[ $(ipc requestDiscardFromPanel) == discard ]]
[[ $(ipc cancelFromPanel) == started ]]
jq -e '.recordingOpen == false and .recordingPhase == "idle" and .drawer == ""' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc setMicrophone false false 0) == ok ]]
[[ $(ipc setRecordingSnapshot unknown unknown) == ok ]]

[[ $(ipc openRecording idle) == open ]]
[[ $(ipc openRecording recording) == open ]]
state=$(ipc state)
jq -e '.recordingPanelWidth == .standardPanelWidth' <<< "$state" >/dev/null
[[ $(ipc openRecording completed) == open ]]
jq -e '.recordingOpen and .recordingMeetingRows == 1 and .meetingRows == 2' \
  <<< "$(ipc state)" >/dev/null
jq -e '.panelMode == "completed" and .renameAvailable and .recordingPanelWidth == .standardPanelWidth' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc startRenameFromPanel) == editing ]]
jq -e '.drawer == "rename" and .renameTitle == "fixture recording"' <<< "$(ipc state)" >/dev/null
[[ $(ipc cancelRenameFromPanel) == cancelled ]]
jq -e '.drawer == ""' <<< "$(ipc state)" >/dev/null
[[ $(ipc startRenameFromPanel) == editing ]]
[[ $(ipc submitRenameFromPanel '  ') == invalid ]]
jq -e '.drawer == "rename"' <<< "$(ipc state)" >/dev/null
[[ $(ipc submitRenameFromPanel 'renamed fixture') == started ]]
jq -e '.drawer == "" and .renameTitle == "renamed fixture"' <<< "$(ipc state)" >/dev/null
[[ $(ipc renameFromPanel 'renamed fixture') == started ]]
jq -e '.renameTitle == "renamed fixture"' <<< "$(ipc state)" >/dev/null
[[ $(ipc closeCompletedPanel) == closed ]]
jq -e '.recordingPhase == "idle" and .recordingOpen == false
  and .dismissCount == 1' <<< "$(ipc state)" >/dev/null

[[ $(ipc openFileFromPanel) == started ]]
jq -e '.recordingPhase == "completed" and .recordingOpen == false
  and .actionRunning and .openRecordingCount == 1' <<< "$(ipc state)" >/dev/null
[[ $(ipc finishOpenAction) == finished ]]
jq -e '.recordingPhase == "idle" and .dismissCount == 2' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc openFolderFromPanel) == started ]]
jq -e '.recordingPhase == "completed" and .recordingOpen == false
  and .actionRunning and .openFolderCount == 1' <<< "$(ipc state)" >/dev/null
[[ $(ipc finishOpenAction) == finished ]]
jq -e '.recordingPhase == "idle" and .dismissCount == 3' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc copyPathFromPanel) == copied ]]
jq -e '.recordingPhase == "idle" and .recordingOpen == false
  and .copyPathCount == 1 and .copiedPath == "/tmp/recordings/renamed fixture.mp4"
  and .dismissCount == 4' <<< "$(ipc state)" >/dev/null

[[ $(ipc publishFromPanel) == started ]]
jq -e '.recordingPhase == "completed" and .recordingOpen and .publishCount == 1
  and .publishing and (.completionCountdownRunning | not)' <<< "$(ipc state)" >/dev/null
[[ $(ipc finishPublish 'https://pagebin.example/v/fixture') == finished ]]
jq -e '.recordingOpen and (.publishing | not) and .completionCountdownRunning
  and .publishedUrl == "https://pagebin.example/v/fixture" and .dismissCount == 4' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc closeCompletedPanel) == closed ]]

[[ $(ipc exportFromPanel gif) == started ]]
jq -e '.recordingOpen and .exportCount == 1 and .exportPhase == "running"
  and .gifBusy and (.webmBusy | not) and (.exportButtonsEnabled | not)
  and (.completionCountdownRunning | not) and (.exportResultVisible | not)' <<< "$(ipc state)" >/dev/null
[[ $(ipc exportFromPanel webm) == busy ]]
jq -e '.exportCount == 1' <<< "$(ipc state)" >/dev/null
[[ $(ipc finishExport completed) == finished ]]
jq -e '.recordingOpen and .exportButtonsEnabled and (.gifBusy | not)
  and .exportResultVisible and (.exportErrorVisible | not) and .completionCountdownRunning' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc copyExportPathFromPanel) == copied ]]
jq -e '.recordingOpen == false and .copiedPath == "/tmp/recordings/renamed fixture.gif"' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc exportFromPanel webm) == started ]]
jq -e '.webmBusy and (.gifBusy | not)' <<< "$(ipc state)" >/dev/null
[[ $(ipc finishExport error) == finished ]]
jq -e '.exportButtonsEnabled and (.exportResultVisible | not) and .exportErrorVisible
  and .exportErrorText == "ffmpeg exited 1"' <<< "$(ipc state)" >/dev/null
[[ $(ipc closeCompletedPanel) == closed ]]

[[ $(ipc openRecording meeting_queued) == open ]]
jq -e '.panelMode == "completed" and (.renameAvailable | not) and .recordingOpen
  and .completionCountdownRunning' <<< "$(ipc state)" >/dev/null
[[ $(ipc startRenameFromPanel) == unavailable ]]
[[ $(ipc newRecordingFromPanel) == started ]]
jq -e '.panelMode == "setup" and .recordingOpen and (.completionCountdownRunning | not)
  and .drawer == "" and .captureTarget == "monitor"' <<< "$(ipc state)" >/dev/null
[[ $(ipc openRecording error) == open ]]
jq -e '.panelMode == "error" and .recordingOpen' <<< "$(ipc state)" >/dev/null
[[ $(ipc dismissErrorFromPanel) == started ]]
jq -e '.panelMode == "setup" and .recordingOpen' <<< "$(ipc state)" >/dev/null
[[ $(ipc closePanel) == closed ]]

[[ $(ipc setReducedMotion true) == ok ]]
state=$(ipc state)
jq -e '.recordingWidgetIcon == "record"
  and .recordingWidgetOutputLabel == "eDP-1"
  and .recordingWidgetWidth < .standardPanelWidth' <<< "$state" >/dev/null
[[ $(ipc setReducedMotion false) == ok ]]
jq -e '.recordingWidgetIcon == "record"' <<< "$(ipc state)" >/dev/null

[[ $(ipc setRegionRecording DP-4 800 400) == ok ]]
jq -e '.recordingWidgetOutputLabel == "REC DP-4 800×400"' <<< "$(ipc state)" >/dev/null
[[ $(ipc setMonitorRecording) == ok ]]
jq -e '.recordingWidgetOutputLabel == "eDP-1"' <<< "$(ipc state)" >/dev/null

[[ $(ipc setMeetingProcessing transcribing '') == ok ]]
state=$(ipc state)
jq -e '.recordingWidgetMeetingActive and .recordingWidgetIcon == "agent"
  and .recordingWidgetMeetingLabel == "Transcribing meeting"
  and (.recordingWidgetCollapsed | not)
  and (.recordingKeyVisible | not) and .meetingKeyVisible' <<< "$state" >/dev/null
[[ $(ipc setMeetingProcessing generating 'Drafting meeting minutes') == ok ]]
jq -e '.recordingWidgetMeetingLabel == "Drafting meeting minutes"' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc setMeetingCompleted) == ok ]]
jq -e '.recordingWidgetMeetingCompleted and .recordingWidgetIcon == "agent"' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc clickRecordingWidget) == '/tmp/meeting note.md' ]]
jq -e '.recordingWidgetMeetingCompleted == false' <<< "$(ipc state)" >/dev/null
[[ $(ipc setMeetingFailed) == ok ]]
jq -e '.recordingWidgetMeetingFailed and .recordingWidgetIcon == "agent"
  and .meetingKeyVisible and (.recordingKeyVisible | not)' \
  <<< "$(ipc state)" >/dev/null

[[ $(ipc clearMeetingStatus) == ok ]]
jq -e '(.meetingProgressVisible | not)' <<< "$(ipc state)" >/dev/null
[[ $(ipc setMeetingProcessing queued '') == ok ]]
jq -e '.meetingProgressVisible and .meetingStage == 0 and .meetingTitle == "Meeting"' \
  <<< "$(ipc state)" >/dev/null
[[ $(ipc setMeetingProcessing transcribing 'Transcribing meeting') == ok ]]
jq -e '.meetingStage == 1' <<< "$(ipc state)" >/dev/null
[[ $(ipc setMeetingProcessing diarizing '') == ok ]]
jq -e '.meetingStage == 2' <<< "$(ipc state)" >/dev/null
[[ $(ipc setMeetingProcessing writing '') == ok ]]
jq -e '.meetingStage == 3' <<< "$(ipc state)" >/dev/null
[[ $(ipc setMeetingSnapshot bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb '') == ok ]]
jq -e '.meetingTitle == "Completed meeting"' <<< "$(ipc state)" >/dev/null
[[ $(ipc setMeetingCompleted) == ok ]]
jq -e '.meetingProgressVisible and .meetingStage == 4
  and .meetingDetail == "Saved as meeting note.md"' <<< "$(ipc state)" >/dev/null
[[ $(ipc clearMeetingStatus) == ok ]]
[[ $(ipc setMeetingFailed) == ok ]]
[[ $(ipc setMeetingSnapshot '' $'Transcriber timed out\ntrace') == ok ]]
jq -e '.meetingProgressVisible and .meetingStage == 5
  and .meetingDetail == "Transcriber timed out"' <<< "$(ipc state)" >/dev/null
[[ $(ipc setMeetingSnapshot aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa 'Fixture failure') == ok ]]
jq -e '(.meetingProgressVisible | not) and .recordingMeetingRows == 1' <<< "$(ipc state)" >/dev/null
[[ $(ipc clearMeetingStatus) == ok ]]
[[ $(ipc setMeetingFailed) == ok ]]

[[ $(ipc resetInteractionCounts) == ok ]]
[[ $(ipc singleClickRecordingWidget) == queued ]]
sleep 0.4
state=$(ipc state)
jq -e '.togglePauseCount == 1 and .surfaceToggleCount == 0
  and .recordingWidgetIcon == "pause"' <<< "$state" >/dev/null
[[ $(ipc doubleClickRecordingWidget) == opened ]]
sleep 0.4
state=$(ipc state)
jq -e '.togglePauseCount == 1 and .surfaceToggleCount == 1
  and .lastOpenPlugin == "stillsuit.recording"' <<< "$state" >/dev/null

[[ $(ipc discardJob aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa) == ok ]]
state=$(ipc state)
jq -e '.recordingMeetingRows == 0 and .meetingRows == 1' <<< "$state" >/dev/null

[[ $(ipc refreshMeeting) == ok ]]
state=$(ipc state)
jq -e '.recordingMeetingRows == 0 and .meetingRows == 1' <<< "$state" >/dev/null

[[ $(ipc setMonitorRecording) == ok ]]
[[ $(ipc setMicrophone false false 0) == ok ]]
state=$(ipc state)
jq -e '.recordingDotVisible and .recordingDotHalo == 0
  and (.recordingWidgetAccessibleName | contains("microphone off"))' <<< "$state" >/dev/null
[[ $(ipc setMicrophone true false 0.8) == ok ]]
state=$(ipc state)
jq -e '.recordingDotHalo == 0
  and (.recordingWidgetAccessibleName | contains("microphone muted"))' <<< "$state" >/dev/null
[[ $(ipc setMicrophone true true 0) == ok ]]
state=$(ipc state)
jq -e '.recordingDotHalo == 1
  and (.recordingWidgetAccessibleName | contains("microphone live"))' <<< "$state" >/dev/null
[[ $(ipc setMicrophone true true 1) == ok ]]
jq -e '.recordingDotHalo == .recordingDotHaloMax' <<< "$(ipc state)" >/dev/null
[[ $(ipc openRecording paused) == open ]]
jq -e '.recordingDotVisible | not' <<< "$(ipc state)" >/dev/null

[[ $(ipc setMeetingProcessing transcribing '') == ok ]]
[[ $(ipc openRecording recording) == open ]]
[[ $(ipc fillFailedQueue) == ok ]]
for _ in {1..30}; do
  queue=$(ipc checkQueue)
  [[ $queue == ok ]] && break
  sleep 0.03
done
[[ $queue == ok ]] || { echo "Last meeting recovery actions: $queue" >&2; exit 1; }

if rg -n 'ERROR:|Failed to load configuration|Type .* unavailable|Cannot assign to non-existent property' "$tmp_dir/quickshell.log"; then
  echo "recording-meetings fixture logged a QML error" >&2
  exit 1
fi

rg -n 'FailedMeetingJobsView|Finish as meeting|Pause|Resume|Finish|Cancel|Copy path' "$source_root/plugins/builtin/recording/RecordingPanel.qml" >/dev/null
rg -n 'Export as GIF|Export as WebM|Copy export path' "$source_root/plugins/builtin/recording/RecordingPanel.qml" >/dev/null
if rg -n 'Recent meetings|Open in Obsidian|Previous|Next' \
  "$source_root/plugins/builtin/recording/RecordingPanel.qml" \
  "$source_root/plugins/builtin/recording/FailedMeetingJobsView.qml"; then
  echo "recording panel exposes meeting history instead of failed-job recovery" >&2
  exit 1
fi
rg -n 'Failed meeting jobs|Details|Retry|Discard' "$source_root/plugins/builtin/recording/FailedMeetingJobsView.qml" >/dev/null
echo "recording-meetings panels: ok"
