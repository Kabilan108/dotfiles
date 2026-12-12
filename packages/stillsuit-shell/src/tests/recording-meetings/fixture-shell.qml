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
        property bool active: phase === "recording" || phase === "paused"
        property bool paused: phase === "paused"
        property bool completed: phase === "completed" || phase === "meeting_queued"
        property var snapshot: ({})
        property string actionKind: ""
        property int finishCount: 0
        property string elapsedText: "01:02"
        property string outputPath: "/tmp/fixture recording.mp4"
        property string outputFilename: "fixture recording.mp4"
        property string outputSizeText: "2.0 KB"
        property string title: "fixture recording"
        property string monitor: "eDP-1"
        property string target: "monitor"
        property var rect: null
        property bool annotate: false
        property string exportPhase: ""
        property string exportFormat: ""
        property string exportOutput: ""
        property string exportError: ""
        property int exportCount: 0
        property var lastStartArgs: []
        property string recordingDirectory: "/tmp/recordings"
        property bool defaultDesktopAudio: true
        property bool defaultMicrophone: false
        property bool actionRunning: false
        property int togglePauseCount: 0
        property int dismissCount: 0
        property int openRecordingCount: 0
        property int openFolderCount: 0
        property int copyPathCount: 0
        property string copiedPath: ""
        property string errorMessage: ""
        property bool publishConfigured: true
        property bool publishing: false
        property string publishedPath: ""
        property string publishedUrl: ""
        property string publishError: ""
        property int publishCount: 0
        function defaultTitle() {
            return "fixture title"
        }
        function publish() {
            publishCount += 1
            publishing = true
            return "started"
        }
        function finishPublish(url) {
            publishing = false
            publishedPath = outputPath
            publishedUrl = url
        }
        function start(directory, monitor, title, desktopAudio, microphone, target, annotate) {
            lastStartArgs = ["--directory", directory, "--monitor", monitor, "--title", title,
                             "--target", target, annotate ? "--annotate" : "--no-annotate",
                             desktopAudio ? "--desktop-audio" : "--no-desktop-audio", microphone
                             ? "--microphone" : "--no-microphone"]
            phase = target === "monitor" || !cancelSelector ? "recording" : "idle"
            return "started"
        }
        property bool cancelSelector: false
        function exportAs(format) {
            if (phase !== "completed" || exportPhase === "running")
                return "busy"
            exportCount += 1
            exportFormat = format
            exportPhase = "running"
            exportOutput = outputPath.replace(/\.mp4$/, "." + format)
            exportError = ""
            return "started"
        }
        function finishExport(result) {
            exportPhase = result
            exportError = result === "error" ? "ffmpeg exited 1" : ""
        }
        function copyExportPath() {
            copyPathCount += 1
            copiedPath = exportOutput
            return "copied"
        }
        function togglePause() {
            togglePauseCount += 1
            phase = paused ? "recording" : "paused"
            return "started"
        }
        function stopAsMeeting() {
            return "started"
        }
        function finish() {
            finishCount += 1
            return "started"
        }
        function cancel() {
            phase = "idle"
            return "started"
        }
        function rename(requestedTitle) {
            outputPath = "/tmp/recordings/" + requestedTitle + ".mp4"
            title = requestedTitle
            return "started"
        }
        function copyOutputPath() {
            copyPathCount += 1
            copiedPath = outputPath
            return "copied"
        }
        function openRecording() {
            openRecordingCount += 1
            actionRunning = true
            return "started"
        }
        function openFolder() {
            openFolderCount += 1
            actionRunning = true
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
        function startFromPanel(): string {
            recordingModel.phase = "idle"
            recordingPanel.open("")
            return recordingPanel.startCapture()
        }
        function selectTargetFromPanel(target: string): string {
            recordingModel.phase = "idle"
            if (!recordingPanel.opened)
                recordingPanel.open("")
            return recordingPanel.selectTarget(target)
        }
        function setAnnotateFromPanel(value: bool): string {
            recordingModel.phase = "idle"
            if (!recordingPanel.opened)
                recordingPanel.open("")
            recordingPanel.annotate = value
            return "ok"
        }
        function startOpenPanel(): string {
            return recordingPanel.startCapture()
        }
        function startTargetFromPanel(target: string, cancelSelector: bool): string {
            recordingModel.phase = "idle"
            recordingModel.cancelSelector = cancelSelector
            recordingPanel.open("")
            recordingPanel.selectTarget(target)
            return recordingPanel.startCapture()
        }
        function setRegionRecording(output: string, width: int, height: int): string {
            recordingModel.phase = "recording"
            recordingModel.target = "region"
            recordingModel.rect = {
                output: output,
                x: 10,
                y: 20,
                w: width,
                h: height
            }
            return "ok"
        }
        function setMicrophone(captured: bool, live: bool, level: real): string {
            microphoneService.microphoneCaptured = captured
            microphoneService.microphoneLive = live
            microphoneService.level = level
            return "ok"
        }
        function setMonitorRecording(): string {
            recordingModel.phase = "recording"
            recordingModel.target = "monitor"
            recordingModel.rect = null
            return "ok"
        }
        function exportFromPanel(format: string): string {
            recordingModel.phase = "completed"
            recordingPanel.open("")
            return recordingPanel.exportRecording(format)
        }
        function finishExport(result: string): string {
            recordingModel.finishExport(result)
            return "finished"
        }
        function copyExportPathFromPanel(): string {
            return recordingPanel.copyExportPathAndClose()
        }
        function togglePauseFromPanel(phase: string): string {
            recordingModel.phase = phase
            recordingPanel.open("")
            return recordingPanel.togglePause()
        }
        function setRecordingPhase(phase: string): string {
            recordingModel.phase = phase
            return "ok"
        }
        function setRecordingSnapshot(desktopAudio: string, microphone: string): string {
            var snapshot = {}
            if (desktopAudio !== "unknown")
                snapshot.desktop_audio = desktopAudio === "true"
            if (microphone !== "unknown")
                snapshot.microphone = microphone === "true"
            recordingModel.snapshot = snapshot
            return "ok"
        }
        function setMicrophoneMuted(value: bool): string {
            microphoneService.microphoneMuted = value
            return "ok"
        }
        function toggleDrawerFromPanel(name: string): string {
            return recordingPanel.toggleDrawer(name)
        }
        function chooseMonitorFromPanel(name: string): string {
            return recordingPanel.chooseMonitor(name)
        }
        function requestDiscardFromPanel(): string {
            return recordingPanel.requestDiscard()
        }
        function keepRecordingFromPanel(): string {
            return recordingPanel.keepRecording()
        }
        function finishFromPanel(): string {
            return recordingPanel.finishRecording()
        }
        function startRenameFromPanel(): string {
            return recordingPanel.startRename()
        }
        function cancelRenameFromPanel(): string {
            return recordingPanel.cancelRename()
        }
        function submitRenameFromPanel(requestedTitle: string): string {
            recordingPanel.renameTitle = requestedTitle
            return recordingPanel.submitRename()
        }
        function newRecordingFromPanel(): string {
            return recordingPanel.newRecording()
        }
        function dismissErrorFromPanel(): string {
            return recordingPanel.dismissError()
        }
        function setMeetingSnapshot(jobId: string, errorMessage: string): string {
            meetingModel.snapshot = {
                job_id: jobId
            }
            meetingModel.errorMessage = errorMessage
            return "ok"
        }
        function closePanel(): string {
            recordingPanel.close()
            return recordingPanel.opened ? "open" : "closed"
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
        function cancelFromPanel(): string {
            recordingModel.phase = "recording"
            recordingPanel.open("")
            return recordingPanel.cancelAndClose()
        }
        function finishMeetingFromPanel(): string {
            recordingModel.phase = "recording"
            recordingPanel.open("")
            return recordingPanel.finishAsMeetingAndClose()
        }
        function renameFromPanel(requestedTitle: string): string {
            recordingModel.phase = "completed"
            recordingPanel.open("")
            recordingPanel.renameTitle = requestedTitle
            return recordingModel.rename(requestedTitle)
        }
        function completeExternally(monitor: string): string {
            var previousMonitor = recordingModel.monitor
            recordingPanel.close()
            recordingModel.monitor = monitor
            recordingModel.phase = "recording"
            recordingModel.phase = "completed"
            var opened = recordingPanel.opened
            recordingPanel.close()
            recordingModel.monitor = previousMonitor
            recordingModel.dismissCount = 0
            return opened ? "opened" : "closed"
        }
        function closeCompletedPanel(): string {
            recordingModel.phase = "completed"
            recordingPanel.open("")
            recordingPanel.close()
            return "closed"
        }
        function openFileFromPanel(): string {
            recordingModel.phase = "completed"
            recordingPanel.open("")
            return recordingPanel.openRecordingAndClose()
        }
        function publishFromPanel(): string {
            recordingModel.phase = "completed"
            recordingPanel.open("")
            return recordingPanel.publishRecording()
        }
        function finishPublish(url: string): string {
            recordingModel.finishPublish(url)
            return "finished"
        }
        function openFolderFromPanel(): string {
            recordingModel.phase = "completed"
            recordingPanel.open("")
            return recordingPanel.openFolderAndClose()
        }
        function copyPathFromPanel(): string {
            recordingModel.phase = "completed"
            recordingPanel.open("")
            return recordingPanel.copyOutputPathAndClose()
        }
        function finishOpenAction(): string {
            recordingModel.actionRunning = false
            return "finished"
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
                                      drawer: recordingPanel.drawer,
                                      startLabel: recordingPanel.startLabel,
                                      selectedMonitor: recordingPanel.selectedMonitor,
                                      monitorRows: recordingPanel.monitorRows.length,
                                      canFinishAsMeeting: recordingPanel.canFinishAsMeeting,
                                      microphoneState: recordingPanel.microphoneState,
                                      microphoneLevelLive: recordingPanel.microphoneLevelLive,
                                      activeTarget: recordingPanel.activeTarget,
                                      activeStatus: recordingPanel.activeStatus,
                                      renameAvailable: recordingPanel.renameAvailable,
                                      finishCount: recordingModel.finishCount,
                                      meetingProgressVisible: recordingPanel.meetingProgressVisible,
                                      meetingStage: recordingPanel.meetingStage,
                                      meetingTitle: recordingPanel.meetingTitle,
                                      meetingDetail: recordingPanel.meetingDetail,
                                      recordingPhase: recordingModel.phase,
                                      captureTarget: recordingPanel.captureTarget,
                                      annotateVisible: recordingPanel.annotateToggleVisible,
                                      annotate: recordingPanel.annotate,
                                      desktopAudio: recordingPanel.desktopAudio,
                                      microphone: recordingPanel.microphone,
                                      lastStartArgs: recordingModel.lastStartArgs,
                                      exportCount: recordingModel.exportCount,
                                      exportPhase: recordingModel.exportPhase,
                                      exportButtonsEnabled: recordingPanel.exportButtonsEnabled,
                                      gifBusy: recordingPanel.gifExportBusy,
                                      webmBusy: recordingPanel.webmExportBusy,
                                      exportResultVisible: recordingPanel.exportResultVisible,
                                      exportErrorVisible: recordingPanel.exportErrorVisible,
                                      exportErrorText: recordingPanel.exportErrorText,
                                      renameTitle: recordingPanel.renameTitle,
                                      dismissCount: recordingModel.dismissCount,
                                      openRecordingCount: recordingModel.openRecordingCount,
                                      openFolderCount: recordingModel.openFolderCount,
                                      copyPathCount: recordingModel.copyPathCount,
                                      copiedPath: recordingModel.copiedPath,
                                      actionRunning: recordingModel.actionRunning,
                                      publishCount: recordingModel.publishCount,
                                      publishing: recordingModel.publishing,
                                      publishedUrl: recordingModel.publishedUrl,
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
