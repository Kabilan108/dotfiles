pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "plugins/builtin/bar" as Bar
import Quickshell
import Quickshell.Io
import "plugins/builtin/recording" as Recording
import "tests/FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: fixture

    readonly property string outputId: Quickshell.screens.length > 0 ? String(
                                                                           Quickshell.screens[0].name) :
                                                                       "fixture-output"
    property var theme: FixtureTheme.create()

    QtObject {
        id: recordingModel
        property string phase: "idle"
        readonly property bool connected: true
        readonly property bool configured: true
        readonly property bool canStartService: false
        readonly property bool processing: phase === "processing"
        readonly property bool paused: phase === "paused"
        readonly property bool active: phase === "recording" || paused || processing
        readonly property bool completed: phase === "done"
        property bool dismissWhenIdle: false
        property string elapsedText: "01:02"
        property string title: "fixture recording"
        property string label: "eDP-1"
        property string output: "eDP-1"
        property bool microphone: false
        property bool desktopAudio: false
        property bool drawing: false
        property var progress: null
        property var job: null
        property var result: ({
                                  recording: "/tmp/fixture recording.mp4",
                                  size_bytes: 2048
                              })
        property var snapshot: ({
                                    preset: "record"
                                })
        property var defaults: ({
                                    keys: "shortcuts"
                                })
        property string errorMessage: ""
        property string pendingKind: ""
        property int togglePauseCount: 0
        property int dismissCount: 0
        function presetDefaults(preset) {
            return ({})
        }
        function can(action) {
            return true
        }
        function togglePause() {
            togglePauseCount += 1
            phase = paused ? "recording" : "paused"
            return "started"
        }
        function dismiss() {
            dismissCount += 1
            phase = "idle"
            return "started"
        }
    }

    QtObject {
        id: meetingModel
        property bool visible: true
        property bool active: false
        property bool failed: false
        property bool completionVisible: false
        property bool failureVisible: false
        property string phase: "idle"
        property string label: ""
        property int progress: 0
        property int total: 0
        property string notePath: "/tmp/meeting note.md"
        property string errorMessage: ""
        property var snapshot: ({
                                    job_id: ""
                                })
        property string copiedNotePath: ""
        property string jobsStateStatus: "ready"
        property bool retryConfigured: true
        property bool actionRunning: false
        property string retryingJobId: ""
        property string discardingJobId: ""
        property var jobs: [
            {
                jobId: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
                phase: "error",
                title: "Failed meeting",
                label: "Meeting failed",
                progress: 0,
                total: 0,
                attempt: 2,
                error: "Fixture failure\nFull details",
                notePath: "",
                updatedAt: 20,
                createdAt: 10,
                completedAt: 0
            },
            {
                jobId: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
                phase: "completed",
                title: "Completed meeting",
                label: "Meeting note ready",
                progress: 1,
                total: 1,
                attempt: 1,
                error: "",
                notePath: "/tmp/meeting.md",
                updatedAt: 10,
                createdAt: 5,
                completedAt: 10
            }
        ]
        function refresh() {
        }
        function retry(jobId) {
            retryingJobId = jobId
            return "started"
        }
        function discard(jobId) {
            discardingJobId = jobId
            jobs = jobs.filter(function (job) {
                return job.jobId !== jobId
            })
            return "started"
        }
        function openResult(jobId) {
            return "started"
        }
        function copyNotePath() {
            copiedNotePath = notePath
            completionVisible = false
            return "copied"
        }
    }

    QtObject {
        id: microphoneService
        property bool microphoneMuted: false
        property bool microphoneCaptured: false
        property bool microphoneLive: false
        property real level: 0
    }

    QtObject {
        id: workflows
        property var recording: recordingModel
        property var meeting: meetingModel
    }

    QtObject {
        id: services
        function get(pluginId) {
            return pluginId === "stillsuit.workflows" ? workflows : null
        }
    }

    QtObject {
        id: actions
        property string lastOpenPlugin: ""
        property string lastOpenPayload: ""
        property int surfaceToggleCount: 0
        function surfaceClose(pluginId) {
            if (pluginId === "stillsuit.recording")
                recordingPanel.close()
            return "ok"
        }
        function surfaceToggle(pluginId, payloadJson) {
            surfaceToggleCount += 1
            lastOpenPlugin = String(pluginId)
            lastOpenPayload = String(payloadJson)
            return "ok"
        }
        function surfaceOpen(pluginId, payloadJson) {
            lastOpenPlugin = String(pluginId)
            lastOpenPayload = String(payloadJson)
            if (pluginId === "stillsuit.recording")
                recordingPanel.open(payloadJson)
            return "ok"
        }
    }

    QtObject {
        id: settings
        property var values: ({
                                  reducedMotion: false
                              })
    }

    QtObject {
        id: context
        property var theme: fixture.theme
        property var services: services
        property var actions: actions
        property var settings: settings
        property var compositor: ({
                                      focusedOutputId: fixture.outputId,
                                      outputs: [
                                          {
                                              id: fixture.outputId,
                                              name: fixture.outputId,
                                              make: "Fixture",
                                              model: "Display",
                                              logical: {
                                                  width: 1280,
                                                  height: 720
                                              }
                                          },
                                          {
                                              id: "FIXTURE-2",
                                              name: "FIXTURE-2",
                                              make: "Fixture",
                                              model: "Side",
                                              logical: {
                                                  width: 1920,
                                                  height: 1080
                                              }
                                          }
                                      ]
                                  })
    }

    Recording.RecordingPanel {
        id: recordingPanel
        context: context
        service: microphoneService
        screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
        outputId: fixture.outputId
    }
    readonly property var recordingWidget: recordingSlot.createdWidget
    property var resolveAnchor: null

    Component {
        id: widgetComponent
        Recording.RecordingWidget {}
    }

    Window {
        visible: true
        width: 900
        height: 28
        RowLayout {
            id: bar
            spacing: 0
            Item {
                implicitWidth: 244
                implicitHeight: 28
            }
            Bar.WidgetSlot {
                id: recordingSlot
                outputId: fixture.outputId
                registration: ({
                                   component: widgetComponent,
                                   context: context,
                                   service: microphoneService,
                                   manifest: {
                                       id: "stillsuit.recording"
                                   }
                               })
                panelAnchors: QtObject {
                    function set(pluginId, output, resolver) {
                        fixture.resolveAnchor = resolver
                    }
                    function clear() {
                        fixture.resolveAnchor = null
                    }
                }
            }
            Item {
                id: nextKey
                implicitWidth: 35
                implicitHeight: 28
            }
        }
    }
    Window {
        id: shortDisplay
        width: recordingPanel.implicitWidth
        height: 660
    }

    function findAction(item, name) {
        if (item.accessibleName === name)
            return item
        for (const child of item.children) {
            const found = findAction(child, name)
            if (found)
                return found
        }
        return null
    }

    IpcHandler {
        target: "stillsuit-recording-meetings-fixture"
        function ready(): string {
            return Quickshell.screens.length > 0 && fixture.resolveAnchor ? "ready" : "loading"
        }
        function outputId(): string {
            return fixture.outputId
        }
        function openRecording(phase: string): string {
            recordingModel.phase = phase
            recordingPanel.open("")
            return recordingPanel.opened ? "open" : "closed"
        }
        function setMicrophone(captured: bool, live: bool, level: real): string {
            microphoneService.microphoneCaptured = captured
            microphoneService.microphoneLive = live
            microphoneService.level = level
            return "ok"
        }
        function setMonitorRecording(): string {
            recordingModel.phase = "recording"
            return "ok"
        }
        function setMeetingSnapshot(jobId: string, errorMessage: string): string {
            meetingModel.snapshot = {
                job_id: jobId
            }
            meetingModel.errorMessage = errorMessage
            return "ok"
        }
        function clearMeetingStatus(): string {
            meetingModel.active = false
            meetingModel.phase = "idle"
            meetingModel.completionVisible = false
            meetingModel.failureVisible = false
            meetingModel.snapshot = {
                job_id: ""
            }
            return "ok"
        }
        function completeExternally(monitor: string): string {
            var previousOutput = recordingModel.output
            recordingPanel.close()
            recordingModel.output = monitor
            recordingModel.phase = "recording"
            recordingModel.phase = "done"
            var opened = recordingPanel.opened
            recordingPanel.close()
            recordingModel.phase = "idle"
            recordingModel.output = previousOutput
            return opened ? "opened" : "closed"
        }
        function setReducedMotion(value: bool): string {
            settings.values = {
                reducedMotion: value
            }
            recordingModel.phase = "recording"
            return "ok"
        }
        function fillFailedQueue(): string {
            meetingModel.jobs = [1, 2, 3, 4, 5].map(i => ({
                jobId: String(i),
                title: "Job " + i,
                phase: "error",
                attempt: 1,
                error: "Failed"
            }))
            recordingPanel.parent = shortDisplay.contentItem
            recordingPanel.height = 660
            recordingPanel.visible = true
            shortDisplay.show()
            return "ok"
        }
        function checkQueue(): string {
            const retry = fixture.findAction(recordingPanel, "Retry Job 5")
            const discard = fixture.findAction(recordingPanel, "Discard Job 5")
            if (!retry || !discard || !recordingPanel.meetingProgressVisible)
                return "pending"
            let list = retry.parent
            while (list && list.contentY === undefined)
                list = list.parent
            if (!list || list.height <= 0 || list.contentHeight <= list.height)
                return "pending"
            list.contentY = list.contentHeight - list.height
            for (const action of [retry, discard]) {
                const y = action.mapToItem(recordingPanel, 0, 0).y
                if (action.height <= 0 || y < list.mapToItem(recordingPanel, 0, 0).y || y
                        + action.height > recordingPanel.height)
                    return "clipped at " + y
            }
            return "ok"
        }
        function setMeetingProcessing(phase: string, label: string): string {
            recordingModel.phase = "idle"
            meetingModel.phase = phase
            meetingModel.label = label
            meetingModel.active = true
            return "ok"
        }
        function setMeetingCompleted(): string {
            recordingModel.phase = "idle"
            meetingModel.active = false
            meetingModel.phase = "completed"
            meetingModel.label = "Meeting note ready"
            meetingModel.completionVisible = true
            return "ok"
        }
        function setMeetingFailed(): string {
            recordingModel.phase = "idle"
            meetingModel.active = false
            meetingModel.phase = "error"
            meetingModel.failureVisible = true
            return "ok"
        }
        function clickRecordingWidget(): string {
            recordingWidget.toggleRecording()
            return meetingModel.copiedNotePath
        }
        function singleClickRecordingWidget(): string {
            recordingWidget.queueSingleClick()
            return "queued"
        }
        function doubleClickRecordingWidget(): string {
            recordingWidget.queueSingleClick()
            recordingWidget.handleDoubleClick()
            return "opened"
        }
        function resetInteractionCounts(): string {
            recordingModel.phase = "recording"
            meetingModel.active = false
            meetingModel.phase = "idle"
            recordingModel.togglePauseCount = 0
            actions.surfaceToggleCount = 0
            actions.lastOpenPlugin = ""
            return "ok"
        }
        function discardJob(jobId: string): string {
            meetingModel.discard(jobId)
            return "ok"
        }
        function refreshMeeting(): string {
            meetingModel.refresh()
            return "ok"
        }
        function state(): string {
            bar.ensurePolished()
            return JSON.stringify({
                                      anchorX: fixture.resolveAnchor(),
                                      nextKeyX: nextKey.x,
                                      recordingOpen: recordingPanel.opened,
                                      panelMode: recordingPanel.mode,
                                      meetingProgressVisible: recordingPanel.meetingProgressVisible,
                                      meetingStage: recordingPanel.meetingStage,
                                      meetingTitle: recordingPanel.meetingTitle,
                                      meetingDetail: recordingPanel.meetingDetail,
                                      recordingPhase: recordingModel.phase,
                                      completionCountdownRunning:
                                      recordingPanel.completionCountdownRunning,
                                      recordingPanelWidth: recordingPanel.implicitWidth,
                                      standardPanelWidth: fixture.theme.metrics.panelWidth,
                                      recordingMeetingRows: recordingPanel.meetingQueueRowCount,
                                      meetingRows: meetingModel.jobs.length,
                                      recordingWidgetIcon: recordingWidget.indicatorIconName,
                                      recordingWidgetMeetingActive: recordingWidget.activeMeeting,
                                      recordingWidgetMeetingCompleted:
                                      recordingWidget.completedMeeting,
                                      recordingWidgetMeetingFailed: recordingWidget.failedMeeting,
                                      recordingWidgetMeetingLabel: recordingWidget.meetingLabel,
                                      recordingWidgetOutputLabel: recordingWidget.outputLabel,
                                      recordingWidgetWidth: recordingWidget.implicitWidth,
                                      recordingWidgetCollapsed: recordingWidget.collapsed,
                                      recordingKeyVisible: recordingWidget.recordingKeyVisible,
                                      meetingKeyVisible: recordingWidget.meetingKeyVisible,
                                      recordingWidgetAccessibleName: recordingWidget.accessibleName,
                                      recordingDotVisible: recordingWidget.showsRecordingDot,
                                      recordingDotHalo: recordingWidget.indicatorDot.halo,
                                      recordingDotHaloMax: recordingWidget.indicatorDot.haloMax,
                                      togglePauseCount: recordingModel.togglePauseCount,
                                      surfaceToggleCount: actions.surfaceToggleCount,
                                      lastOpenPlugin: actions.lastOpenPlugin
                                  })
        }
    }
}
