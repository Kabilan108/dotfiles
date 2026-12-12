pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "Recording.js" as Recording

Item {
    id: root

    readonly property bool hostedPanel: true
    required property var context
    required property var screen
    required property string outputId
    property var service: null
    readonly property var theme: context.theme
    readonly property var workflows: context.services.get("stillsuit.workflows")
    readonly property var recording: workflows ? workflows.recording : null
    readonly property var meeting: workflows ? workflows.meeting : null
    readonly property bool reducedMotion: Boolean(context.settings && context.settings.values
                                                  && context.settings.values.reducedMotion)
    readonly property real plateGap: theme.metrics.spaceUnit * 2 + 2
    readonly property real padX: theme.metrics.spaceUnit * 5
    readonly property real padY: theme.metrics.spaceUnit * 4
    readonly property real listInset: theme.metrics.spaceUnit * 2 + 1
    readonly property string mode: !recording ? "unavailable" : recording.active ? "active" :
                                                                                   recording.completed
                                                                                   ? "completed" :
                                                                                     recording.phase
                                                                                     === "error"
                                                                                     ? "error" :
                                                                                       "setup"
    readonly property int meetingQueueRowCount: meetingQueue.rowCount
    readonly property bool completionCountdownRunning: completionCountdown.running
    readonly property var monitorRows: {
        var rows = context.compositor && Array.isArray(context.compositor.outputs)
                ? context.compositor.outputs : []
        if (rows.length > 0)
            return rows
        var focused = context.compositor ? String(context.compositor.focusedOutputId || "") : ""
        return focused ? [
                             {
                                 id: focused,
                                 name: focused
                             }
                         ] : []
    }
    property bool opened: false
    property string drawer: ""
    property string selectedMonitor: ""
    property string draftTitle: ""
    property string renameTitle: ""
    property bool desktopAudio: true
    property bool microphone: false
    property string captureTarget: "monitor"
    property bool annotate: false
    property bool dismissWhenActionCompletes: false
    readonly property var captureTargets: [
        {
            id: "monitor",
            label: "Monitor"
        },
        {
            id: "region",
            label: "Region"
        },
        {
            id: "window",
            label: "Window"
        }
    ]
    readonly property bool monitorTarget: captureTarget === "monitor"
    readonly property var selectedMonitorRow: _monitorRow(selectedMonitor)
    readonly property string startLabel: captureTarget === "region" ? "Select region" :
                                                                      captureTarget === "window"
                                                                      ? "Choose window" :
                                                                        "Start recording"
    readonly property bool actionRunning: Boolean(recording && recording.actionRunning)
    readonly property bool canStart: Boolean(recording && selectedMonitor !== "" && draftTitle.trim(
                                                 ) !== "" && !actionRunning)
    readonly property bool exporting: Boolean(recording && recording.exportPhase === "running")
    readonly property bool renameAvailable: Boolean(recording && recording.phase === "completed")
    readonly property bool annotateToggleVisible: monitorTarget
    readonly property bool exportButtonsEnabled: gifButton.enabled && webmButton.enabled
    readonly property bool gifExportBusy: gifButton.busy
    readonly property bool webmExportBusy: webmButton.busy
    readonly property bool exportResultVisible: Boolean(recording && recording.phase
                                                        === "completed" && recording.exportPhase
                                                        === "completed")
    readonly property bool exportErrorVisible: Boolean(recording && recording.phase === "completed"
                                                       && recording.exportPhase === "error")
    readonly property string exportErrorText: exportErrorVisible ? recording.exportError : ""
    readonly property var recordingSnapshot: recording && recording.snapshot ? recording.snapshot : (
                                                                                   {})
    readonly property bool stopping: Boolean(recording && recording.phase === "stopping")
    readonly property bool paused: Boolean(recording && recording.paused)
    readonly property bool desktopAudioKnown: typeof recordingSnapshot.desktop_audio === "boolean"
    readonly property bool desktopAudioCaptured: recordingSnapshot.desktop_audio === true
    readonly property bool microphoneKnown: typeof recordingSnapshot.microphone === "boolean"
    readonly property bool microphoneCaptured: recordingSnapshot.microphone === true
    readonly property bool microphoneMuted: Boolean(service && service.microphoneMuted)
    readonly property string microphoneState: !microphoneCaptured ? "off" : paused ? "paused" :
                                                                                     microphoneMuted
                                                                                     ? "muted" :
                                                                                       "live"
    readonly property bool microphoneLevelLive: microphoneState === "live" && Boolean(service
                                                                                      && service.microphoneLive)
    readonly property real microphoneLevel: service ? Number(service.level) || 0 : 0
    readonly property bool canFinishAsMeeting: !(desktopAudioKnown && microphoneKnown &&
                                                 !desktopAudioCaptured && !microphoneCaptured)
    readonly property string activeStatus: stopping ? "Saving" : paused ? "Paused" : "Recording"
    readonly property string activeTarget: !recording ? "" : String(recording.target || "monitor")
                                                        === "monitor" ? String(recording.monitor
                                                                               || "") : Recording.rectText(
                                                                            recording.rect)
                                                                        || String(recording.monitor
                                                                                  || "")
    readonly property bool published: Boolean(recording && recording.publishedUrl !== ""
                                              && recording.publishedPath === recording.outputPath)
    readonly property bool outputCopied: Boolean(recording && recording.outputPath !== ""
                                                 && recording.copiedPath === recording.outputPath)
    readonly property bool exportCopied: Boolean(recording && recording.exportOutput !== ""
                                                 && recording.copiedPath === recording.exportOutput)
    readonly property string meetingCurrentJobId: meeting && meeting.snapshot ? String(
                                                                                    meeting.snapshot.job_id
                                                                                    || "") : ""
    readonly property var meetingCurrentJob: _meetingJob(meetingCurrentJobId)
    readonly property int meetingStage: Recording.meetingStage(meeting ? meeting.phase : "")
    readonly property bool meetingProgressVisible: Boolean(meeting && (meeting.active === true
                                                                       || meeting.completionVisible
                                                                       === true || (
                                                                           meeting.failureVisible
                                                                           === true &&
                                                                           !meetingQueue.hasJob(
                                                                               meetingCurrentJobId))))
    readonly property string meetingTitle: meetingCurrentJob ? meetingQueue.displayTitle(
                                                                   meetingCurrentJob) : "Meeting"
    readonly property string meetingDetail: !meeting ? "" : meetingStage === 5
                                                       ? meetingQueue.conciseError(
                                                             meeting.errorMessage) : meetingStage
                                                         === 4 && Recording.fileName(
                                                             meeting.notePath) !== "" ? "Saved as "
                                                                                        + Recording.fileName(
                                                                                            meeting.notePath) :
                                                                                        "Meeting notes saved"

    implicitWidth: theme.metrics.panelWidth
    implicitHeight: panelFocus.implicitHeight
    visible: false

    onModeChanged: {
        drawer = ""
        if (opened && mode === "setup")
            resetSetup()
    }

    function open(payloadJson) {
        opened = true
        drawer = ""
        if (meeting)
            meeting.refresh()
        if (!recording || recording.phase === "idle" || recording.phase === "error")
            resetSetup()
        if (recording && recording.completed) {
            renameTitle = recording.title || recording.outputFilename.replace(/\.mp4$/, "")
            completionCountdown.start()
        }
    }

    function close() {
        opened = false
        drawer = ""
        completionCountdown.stop()
        if (recording && recording.completed) {
            if (recording.actionRunning)
                dismissWhenActionCompletes = true
            else
                recording.dismiss()
        }
    }

    function resetSetup() {
        var focused = context.compositor ? String(context.compositor.focusedOutputId || "") : ""
        selectedMonitor = monitorRows.some(function (row) {
            return monitorName(row) === focused
        }) ? focused : monitorRows.length > 0 ? monitorName(monitorRows[0]) : ""
        draftTitle = recording && typeof recording.defaultTitle === "function"
                ? recording.defaultTitle() : "Recording"
        captureTarget = "monitor"
        annotate = false
        applyAudioDefaults()
    }

    function applyAudioDefaults() {
        if (monitorTarget) {
            desktopAudio = recording ? recording.defaultDesktopAudio : true
            microphone = recording ? recording.defaultMicrophone : false
        } else {
            desktopAudio = false
            microphone = false
        }
    }

    function selectTarget(target) {
        var value = String(target || "")
        if (!captureTargets.some(function (row) {
            return row.id === value
        }))
            return "invalid"
        if (value === captureTarget)
            return "unchanged"
        captureTarget = value
        drawer = ""
        applyAudioDefaults()
        return "selected"
    }

    function toggleDrawer(name) {
        drawer = drawer === name ? "" : String(name || "")
        return drawer
    }

    function chooseMonitor(name) {
        var value = String(name || "")
        if (!_monitorRow(value))
            return "invalid"
        selectedMonitor = value
        drawer = ""
        return "selected"
    }

    function monitorName(row) {
        return String(row && (row.name || row.id) || "")
    }

    function monitorGeometry(row) {
        if (!row)
            return ""
        var logical = row.logical || {}
        var modes = Array.isArray(row.modes) ? row.modes : []
        var mode = modes[Math.max(0, Number(row.current_mode || 0))] || {}
        var width = Number(mode.width || logical.width || 0)
        var height = Number(mode.height || logical.height || 0)
        return width > 0 && height > 0 ? width + " × " + height : ""
    }

    function monitorDescription(row) {
        if (!row)
            return "Display output"
        var makeModel = [String(row.make || ""), String(row.model || "")].filter(function (value) {
            return value !== ""
        }).join(" ")
        return [makeModel, monitorGeometry(row)].filter(function (value) {
            return value !== ""
        }).join(" · ") || "Display output"
    }

    function _monitorRow(name) {
        for (var index = 0; index < monitorRows.length; index++)
            if (monitorName(monitorRows[index]) === name)
                return monitorRows[index]
        return null
    }

    function _meetingJob(jobId) {
        var jobs = meeting && Array.isArray(meeting.jobs) ? meeting.jobs : []
        for (var index = 0; index < jobs.length; index++)
            if (jobs[index] && jobs[index].jobId === jobId)
                return jobs[index]
        return null
    }

    function runningAction(kind) {
        return Boolean(recording && recording.actionRunning && String(recording.actionKind || "")
                       === kind)
    }

    function startCapture() {
        if (!recording)
            return "unavailable"
        var result = recording.start(recording.recordingDirectory, selectedMonitor, draftTitle.trim(
                                         ), desktopAudio, microphone, captureTarget, monitorTarget
                                     ? annotate : true)
        if (result === "started")
            closeSurface()
        return result
    }

    function togglePause() {
        if (!recording)
            return "unavailable"
        return recording.togglePause()
    }

    function finishRecording() {
        if (!recording)
            return "unavailable"
        drawer = ""
        return recording.finish()
    }

    function requestDiscard() {
        drawer = "discard"
        return drawer
    }

    function keepRecording() {
        drawer = ""
        return "kept"
    }

    function cancelAndClose() {
        if (!recording)
            return "unavailable"
        var result = recording.cancel()
        if (result === "started")
            closeSurface()
        return result
    }

    function finishAsMeetingAndClose() {
        if (!recording)
            return "unavailable"
        var result = recording.stopAsMeeting()
        if (result === "started")
            closeSurface()
        return result
    }

    function exportRecording(format) {
        if (!recording)
            return "unavailable"
        var result = recording.exportAs(format)
        if (result === "started")
            completionCountdown.stop()
        return result
    }

    function copyExportPathAndClose() {
        return runCompletedAction(function () {
            return recording.copyExportPath()
        })
    }

    function runCompletedAction(action) {
        if (!recording)
            return "unavailable"
        var result = action()
        closeSurface()
        return result
    }

    function openRecordingAndClose() {
        return runCompletedAction(function () {
            return recording.openRecording()
        })
    }

    function openFolderAndClose() {
        return runCompletedAction(function () {
            return recording.openFolder()
        })
    }

    function copyOutputPathAndClose() {
        return runCompletedAction(function () {
            return recording.copyOutputPath()
        })
    }

    function publishRecording() {
        if (!recording)
            return "unavailable"
        var result = recording.publish()
        if (result === "started")
            completionCountdown.stop()
        return result
    }

    function startRename() {
        if (!renameAvailable)
            return "unavailable"
        renameTitle = recording.title || recording.outputFilename.replace(/\.mp4$/, "")
        drawer = "rename"
        Qt.callLater(renameInput.focusAndSelect)
        return "editing"
    }

    function cancelRename() {
        drawer = ""
        if (recording)
            renameTitle = recording.title || recording.outputFilename.replace(/\.mp4$/, "")
        return "cancelled"
    }

    function submitRename() {
        if (!recording || renameTitle.trim() === "")
            return "invalid"
        var result = recording.rename(renameTitle)
        if (result === "started")
            drawer = ""
        return result
    }

    function newRecording() {
        if (!recording)
            return "unavailable"
        var result = recording.dismiss()
        if (result === "started") {
            completionCountdown.stop()
            drawer = ""
            resetSetup()
        }
        return result
    }

    function dismissError() {
        return recording ? recording.dismiss() : "unavailable"
    }

    function closeSurface() {
        context.actions.surfaceClose("stillsuit.recording")
    }

    CompletionCountdown {
        id: completionCountdown
        timeoutMs: 30000
        interactionActive: completionHover.hovered || panelFocus.activeFocus || Boolean(
                               root.recording && root.recording.publishing) || root.exporting
        onExpired: root.closeSurface()
    }

    Timer {
        interval: 100
        repeat: true
        running: completionCountdown.running
        onTriggered: completionCountdown.tick(interval)
    }

    property bool wasActive: recording ? recording.active : false
    readonly property bool ownsRecording: Boolean(recording && String(recording.monitor || "")
                                                  === root.outputId)

    function presentCompletion() {
        if (opened || !ownsRecording)
            return
        context.actions.surfaceOpen("stillsuit.recording", JSON.stringify({
                                                                              outputId: root.outputId
                                                                          }))
    }

    Connections {
        target: root.recording
        function onPhaseChanged() {
            if (!root.recording)
                return
            var finishedNow = root.wasActive && root.recording.completed
            root.wasActive = root.recording.active
            if (root.opened && root.recording.completed) {
                root.renameTitle = root.recording.title
                completionCountdown.start()
            } else if (finishedNow) {
                root.presentCompletion()
            } else if (!root.recording.completed) {
                completionCountdown.stop()
                root.dismissWhenActionCompletes = false
            }
        }
        function onPublishingChanged() {
            if (root.recording && !root.recording.publishing && root.opened
                    && root.recording.completed)
                completionCountdown.start()
        }
        function onExportPhaseChanged() {
            if (root.recording && root.recording.exportPhase !== "running" && root.opened
                    && root.recording.completed)
                completionCountdown.start()
        }
        function onActionRunningChanged() {
            if (!root.recording || root.recording.actionRunning || !root.dismissWhenActionCompletes)
                return
            root.dismissWhenActionCompletes = false
            if (root.recording.completed)
                root.recording.dismiss()
        }
        function onOutputPathChanged() {
            if (root.recording && root.recording.completed && root.drawer !== "rename")
                root.renameTitle = root.recording.outputFilename.replace(/\.mp4$/, "")
        }
        function onTitleChanged() {
            if (root.recording && root.recording.completed && root.drawer !== "rename")
                root.renameTitle = root.recording.title
        }
    }

    component Rule: Rectangle {
        required property var theme

        Layout.fillWidth: true
        Layout.preferredHeight: 1
        Layout.topMargin: theme.metrics.spaceUnit
        Layout.bottomMargin: theme.metrics.spaceUnit
        Layout.leftMargin: theme.metrics.spaceUnit * 3 - 1
        Layout.rightMargin: theme.metrics.spaceUnit * 3 - 1
        color: theme.semantic.outline.subtle
    }

    component Strong: Ui.ShellText {
        font.pixelSize: theme.typography.baseSize + 1
        font.weight: Recording.strongWeight(theme.typography)
        elide: Text.ElideRight
    }

    component Segment: Ui.ShellAction {
        id: segment

        required property var theme
        property string label: ""
        property bool picked: false

        accessibleFallback: label
        Accessible.role: Accessible.RadioButton
        Accessible.name: effectiveAccessibleName
        Accessible.checked: picked

        Rectangle {
            anchors.fill: parent
            radius: segment.theme.metrics.radiusMedium - 1
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: Recording.tint(segment.theme.semantic.content.primary, segment.picked
                                          ? 0.14 : Recording.surfaceAlpha("ghost", segment.hovered,
                                                                          segment.pressed))
                }
                GradientStop {
                    position: 1
                    color: Recording.tint(segment.theme.semantic.content.primary, segment.picked
                                          ? 0.09 : Recording.surfaceAlpha("ghost", segment.hovered,
                                                                          segment.pressed))
                }
            }
            border.width: segment.focusVisible ? 1 : 0
            border.color: segment.theme.semantic.outline.focus
        }

        Ui.ShellText {
            anchors.centerIn: parent
            theme: segment.theme
            text: segment.label
            sizeRole: "caption"
            font.weight: segment.theme.typography.weightMedium
            color: segment.picked || segment.hovered ? segment.theme.semantic.content.primary :
                                                       segment.theme.semantic.content.secondary
        }
    }

    component AudioState: RowLayout {
        id: audioState

        required property var theme
        property string iconName: ""
        property string text: ""
        property bool warning: false

        spacing: theme.metrics.spaceUnit * 2

        Ui.ShellIcon {
            theme: audioState.theme
            name: audioState.iconName !== "" ? audioState.iconName : "circle"
            pixelSize: audioState.theme.metrics.iconSmall - 1
            color: audioState.warning ? audioState.theme.semantic.status.warning :
                                        audioState.theme.semantic.content.primary
        }

        Ui.ShellText {
            theme: audioState.theme
            text: audioState.text
            sizeRole: "caption"
            color: audioState.warning ? audioState.theme.semantic.status.warning :
                                        audioState.theme.semantic.content.secondary
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: function (mouse) {
            mouse.accepted = true
        }
    }

    HoverHandler {
        id: completionHover
    }

    FocusScope {
        id: panelFocus

        width: parent.width
        implicitHeight: meetingQueue.rowCount > 0 ? queuePlate.y + queuePlate.implicitHeight :
                                                    plates.implicitHeight

        Column {
            id: plates

            width: parent.width
            spacing: root.plateGap

            Ui.ShellPlate {
                id: mainPlate

                objectName: "recording-main-plate"
                theme: root.theme
                width: plates.width
                height: mainColumn.implicitHeight

                ColumnLayout {
                    id: mainColumn

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                    }
                    spacing: 0

                    ColumnLayout {
                        id: setupMain

                        visible: root.mode === "setup"
                        Layout.fillWidth: true
                        Layout.leftMargin: root.padX
                        Layout.rightMargin: root.padX
                        Layout.topMargin: root.padY
                        Layout.bottomMargin: root.padY
                        spacing: 0

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: root.theme.metrics.spaceUnit * 9
                            radius: root.theme.metrics.radiusMedium + 1
                            color: Recording.tint(root.theme.component.panel.shadow, 0.44)
                            border.width: 1
                            border.color: Recording.tint(root.theme.semantic.content.primary, 0.04)

                            RowLayout {
                                anchors {
                                    fill: parent
                                    margins: 3
                                }
                                spacing: 2

                                Repeater {
                                    model: root.captureTargets

                                    Segment {
                                        required property var modelData

                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.preferredWidth: 1
                                        theme: root.theme
                                        label: modelData.label
                                        picked: root.captureTarget === modelData.id
                                        accessibleName: "Capture " + modelData.label.toLowerCase()
                                        onActivated: root.selectTarget(modelData.id)
                                    }
                                }
                            }
                        }

                        Ui.ShellAction {
                            id: monitorChoice

                            objectName: "recording-monitor-choice"
                            readonly property bool open: root.drawer === "displays"

                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3
                            Layout.preferredHeight: root.theme.metrics.spaceUnit * 15 - 1
                            interactive: root.monitorRows.length > 0
                            accessibleName: (root.monitorTarget ? "Choose display, " :
                                                                  "Choose where to select, ")
                                            + monitorLabel.text
                            Accessible.role: Accessible.Button
                            Accessible.name: effectiveAccessibleName
                            Accessible.description: monitorDetail.text
                            onActivated: root.toggleDrawer("displays")

                            Rectangle {
                                anchors.fill: parent
                                radius: root.theme.metrics.radiusMedium
                                color: Recording.tint(root.theme.semantic.content.primary,
                                                      monitorChoice.canActivate && (
                                                          monitorChoice.hovered
                                                          || monitorChoice.pressed)
                                                      ? Recording.surfaceAlpha("ghost",
                                                                               monitorChoice.hovered,
                                                                               monitorChoice.pressed) :
                                                        monitorChoice.open ? 0.04 : 0)
                                border.width: monitorChoice.focusVisible ? 1 : 0
                                border.color: root.theme.semantic.outline.focus
                            }

                            RowLayout {
                                anchors {
                                    fill: parent
                                    leftMargin: 3
                                    rightMargin: root.theme.metrics.spaceUnit * 2
                                }
                                spacing: root.theme.metrics.spaceUnit * 4

                                MonitorArt {
                                    theme: root.theme
                                    target: root.captureTarget
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3

                                    Strong {
                                        id: monitorLabel

                                        Layout.fillWidth: true
                                        theme: root.theme
                                        text: root.selectedMonitor !== "" ? root.selectedMonitor :
                                                                            "No display found"
                                    }

                                    Ui.ShellText {
                                        id: monitorDetail

                                        Layout.fillWidth: true
                                        theme: root.theme
                                        text: root.selectedMonitor === ""
                                              ? "No display outputs detected" : root.captureTarget
                                                === "region" ? "Select an area" :
                                                               root.captureTarget === "window"
                                                               ? "Select a window" :
                                                                 root.monitorDescription(
                                                                     root.selectedMonitorRow)
                                        sizeRole: "caption"
                                        role: "secondary"
                                        elide: Text.ElideRight
                                    }
                                }

                                Ui.ShellIcon {
                                    visible: monitorChoice.interactive
                                    theme: root.theme
                                    name: monitorChoice.open ? "chevron-up" : "chevron-down"
                                    pixelSize: root.theme.metrics.spaceUnit * 4
                                    color: root.theme.semantic.content.secondary
                                }
                            }
                        }

                        TitleField {
                            id: titleInput

                            objectName: "recording-title"
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 2 + 2
                            theme: root.theme
                            text: root.draftTitle
                            placeholderText: "Recording title"
                            onTextChanged: root.draftTitle = text
                        }
                    }

                    ColumnLayout {
                        id: activeMain

                        visible: root.mode === "active"
                        Layout.fillWidth: true
                        Layout.leftMargin: root.padX
                        Layout.rightMargin: root.padX - root.theme.metrics.spaceUnit
                        Layout.topMargin: root.padY - root.theme.metrics.spaceUnit
                        Layout.bottomMargin: root.padY
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.theme.metrics.spaceUnit * 2

                            Item {
                                implicitWidth: root.theme.metrics.iconSmall - 2
                                implicitHeight: implicitWidth

                                Rectangle {
                                    visible: !root.paused && !root.stopping
                                    anchors.centerIn: parent
                                    width: 7 * 2.4
                                    height: width
                                    radius: width / 2
                                    color: root.theme.semantic.signal.recording
                                    opacity: 0.18
                                }

                                Rectangle {
                                    visible: !root.paused && !root.stopping
                                    anchors.centerIn: parent
                                    width: 7
                                    height: width
                                    radius: width / 2
                                    color: root.theme.semantic.signal.recording
                                }

                                Ui.ShellIcon {
                                    visible: root.paused && !root.stopping
                                    anchors.centerIn: parent
                                    theme: root.theme
                                    name: "pause"
                                    pixelSize: root.theme.metrics.iconSmall - 4
                                    color: root.theme.semantic.status.warning
                                }

                                Ui.ShellBusyIndicator {
                                    visible: root.stopping
                                    anchors.centerIn: parent
                                    theme: root.theme
                                    pixelSize: root.theme.metrics.iconSmall - 4
                                    reducedMotion: root.reducedMotion
                                }
                            }

                            Ui.ShellText {
                                theme: root.theme
                                text: root.activeStatus
                                sizeRole: "caption"
                                role: "secondary"
                                font.weight: root.theme.typography.weightMedium
                            }

                            Rectangle {
                                visible: root.activeTarget !== ""
                                implicitWidth: 2.5
                                implicitHeight: 2.5
                                radius: 1.25
                                color: root.theme.semantic.content.muted
                            }

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.activeTarget
                                sizeRole: "caption"
                                role: "secondary"
                                elide: Text.ElideRight
                            }

                            IconAction {
                                id: pauseControl

                                objectName: "recording-pause"
                                theme: root.theme
                                surface: "round"
                                iconName: root.paused ? "play" : "pause"
                                iconSize: root.theme.metrics.iconSmall + 2
                                accessibleName: root.paused ? "Resume recording" : "Pause recording"
                                busy: root.runningAction("pause")
                                enabled: !root.stopping && (!root.actionRunning || busy)
                                onClicked: root.togglePause()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit + 3
                            Layout.bottomMargin: root.theme.metrics.spaceUnit + 2
                            Layout.rightMargin: root.theme.metrics.spaceUnit
                            spacing: root.theme.metrics.spaceUnit * 3

                            Ui.ShellText {
                                objectName: "recording-elapsed"
                                theme: root.theme
                                text: root.recording ? root.recording.elapsedText : "00:00"
                                font.pixelSize: root.theme.typography.headingSize * 2 - 2
                                font.weight: root.theme.typography.weightRegular
                                font.letterSpacing: -1.2
                                font.features: {
                                    "tnum": 1
                                }
                                color: root.paused ? root.theme.semantic.content.secondary :
                                                     root.theme.semantic.content.primary
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            LevelMeter {
                                objectName: "recording-level"
                                theme: root.theme
                                level: root.microphoneLevel
                                live: root.microphoneLevelLive
                            }
                        }

                        Ui.ShellText {
                            Layout.fillWidth: true
                            Layout.rightMargin: root.theme.metrics.spaceUnit
                            theme: root.theme
                            text: root.recording ? root.recording.title : ""
                            sizeRole: "caption"
                            role: "secondary"
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            visible: root.desktopAudioKnown || root.microphoneKnown
                            Layout.fillWidth: true
                            Layout.rightMargin: root.theme.metrics.spaceUnit
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3
                            Layout.bottomMargin: root.theme.metrics.spaceUnit * 3
                            Layout.preferredHeight: 1
                            color: root.theme.semantic.outline.subtle
                        }

                        RowLayout {
                            visible: root.desktopAudioKnown || root.microphoneKnown
                            Layout.fillWidth: true
                            Layout.rightMargin: root.theme.metrics.spaceUnit

                            AudioState {
                                objectName: "recording-desktop-state"
                                visible: root.desktopAudioKnown
                                theme: root.theme
                                iconName: root.desktopAudioCaptured ? "volume-up" : "volume-mute"
                                text: root.desktopAudioCaptured ? "Desktop on" : "Desktop off"
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            AudioState {
                                objectName: "recording-microphone-state"
                                visible: root.microphoneKnown
                                theme: root.theme
                                iconName: root.microphoneState === "live" ? "microphone" :
                                                                            "microphone-off"
                                text: root.microphoneState === "off" ? "Mic off" :
                                                                       root.microphoneState
                                                                       === "muted" ? "Mic muted" :
                                                                                     root.microphoneState
                                                                                     === "paused"
                                                                                     ? "Mic paused" :
                                                                                       "Mic live"
                                warning: root.microphoneState === "muted"
                            }
                        }
                    }

                    ColumnLayout {
                        id: completedMain

                        visible: root.mode === "completed"
                        Layout.fillWidth: true
                        Layout.leftMargin: root.padX
                        Layout.rightMargin: root.padX
                        Layout.topMargin: root.padY
                        Layout.bottomMargin: root.padY
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.theme.metrics.spaceUnit * 2 + 2

                            Ui.ShellIcon {
                                theme: root.theme
                                name: "check"
                                pixelSize: root.theme.metrics.iconSmall + 2
                                color: root.theme.semantic.status.success
                            }

                            Strong {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: "Recording saved"
                            }

                            Ui.ShellText {
                                theme: root.theme
                                text: root.recording ? root.recording.elapsedText + " · "
                                                       + root.recording.outputSizeText : ""
                                sizeRole: "caption"
                                role: "secondary"
                                font.features: {
                                    "tnum": 1
                                }
                            }
                        }

                        RowLayout {
                            visible: root.drawer !== "rename"
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3
                            spacing: root.theme.metrics.spaceUnit * 3

                            MonitorArt {
                                Layout.leftMargin: 3
                                theme: root.theme
                                target: root.recording ? String(root.recording.target || "monitor") :
                                                         "monitor"
                            }

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.recording ? root.recording.outputFilename : ""
                                font.weight: root.theme.typography.weightMedium
                                elide: Text.ElideMiddle
                            }

                            IconAction {
                                id: renameButton

                                objectName: "recording-rename"
                                visible: root.renameAvailable
                                Layout.rightMargin: -root.theme.metrics.spaceUnit * 2
                                theme: root.theme
                                iconName: "edit"
                                iconColor: root.theme.semantic.content.secondary
                                accessibleName: "Rename recording"
                                enabled: !root.actionRunning
                                onClicked: root.startRename()
                            }
                        }

                        TitleField {
                            id: renameInput

                            objectName: "recording-rename-field"
                            visible: root.drawer === "rename"
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3
                            theme: root.theme
                            iconName: "edit"
                            text: root.renameTitle
                            placeholderText: "Recording name"
                            onTextChanged: root.renameTitle = text
                            onAccepted: root.submitRename()
                        }

                        RowLayout {
                            visible: root.drawer === "rename"
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3 + 1
                            spacing: root.theme.metrics.spaceUnit * 2

                            Ui.ShellChoiceButton {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                theme: root.theme
                                label: "Cancel"
                                onActivated: root.cancelRename()
                            }

                            Ui.ShellChoiceButton {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                theme: root.theme
                                primary: true
                                label: "Rename"
                                iconName: "check"
                                busy: root.runningAction("rename")
                                interactive: root.renameTitle.trim() !== "" && !root.actionRunning
                                onActivated: root.submitRename()
                            }
                        }

                        RowLayout {
                            id: footerActions

                            visible: root.drawer !== "rename"
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3 + 1
                            spacing: root.theme.metrics.spaceUnit + 2

                            IconAction {
                                objectName: "recording-open-file"
                                theme: root.theme
                                surface: "filled"
                                iconName: "play"
                                accessibleName: "Open recording"
                                busy: root.runningAction("open")
                                enabled: !root.actionRunning || busy
                                onClicked: root.openRecordingAndClose()
                            }

                            Ui.ShellChoiceButton {
                                id: publishButton

                                Layout.fillWidth: true
                                theme: root.theme
                                label: root.recording && root.recording.publishing ? "Publishing…" :
                                                                                     root.published
                                                                                     ? "Link copied" :
                                                                                       "Publish link"
                                iconName: root.published ? "check" : "upload"
                                busy: Boolean(root.recording && root.recording.publishing)
                                interactive: Boolean(root.recording
                                                     && root.recording.publishConfigured)
                                accessibleName: root.published ? "Copy published link again" :
                                                                 "Publish recording and copy link"
                                onActivated: root.publishRecording()
                            }

                            IconAction {
                                id: copyPath

                                objectName: "recording-copy-path"
                                theme: root.theme
                                surface: "filled"
                                iconName: root.outputCopied ? "check" : "copy"
                                accessibleName: root.outputCopied ? "Path copied" : "Copy path"
                                onClicked: root.copyOutputPathAndClose()
                            }

                            IconAction {
                                objectName: "recording-open-folder"
                                theme: root.theme
                                surface: "filled"
                                iconName: "folder"
                                accessibleName: "Open folder"
                                enabled: !root.actionRunning
                                onClicked: root.openFolderAndClose()
                            }
                        }

                        Ui.ShellText {
                            visible: Boolean(root.recording && root.recording.publishError !== "")
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 2
                            theme: root.theme
                            text: root.recording ? root.recording.publishError : ""
                            role: "danger"
                            sizeRole: "caption"
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }
                    }

                    ColumnLayout {
                        id: failureMain

                        visible: root.mode === "error" || root.mode === "unavailable"
                        Layout.fillWidth: true
                        Layout.leftMargin: root.padX
                        Layout.rightMargin: root.padX
                        Layout.topMargin: root.padY
                        Layout.bottomMargin: root.padY
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.theme.metrics.spaceUnit * 2 + 2

                            Ui.ShellIcon {
                                theme: root.theme
                                name: "warning"
                                pixelSize: root.theme.metrics.iconSmall + 2
                                color: root.theme.semantic.status.danger
                            }

                            Strong {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.recording ? "Recording failed" : "Recording unavailable"
                            }

                            Ui.ShellText {
                                visible: text !== ""
                                theme: root.theme
                                text: root.recording ? String(root.recording.monitor || "") : ""
                                sizeRole: "caption"
                                role: "secondary"
                            }
                        }

                        Ui.ShellText {
                            visible: text !== ""
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 2
                            theme: root.theme
                            text: root.recording ? root.recording.errorMessage :
                                                   "Recording workflow is unavailable."
                            sizeRole: "caption"
                            role: "secondary"
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                        }

                        Ui.ShellChoiceButton {
                            objectName: "recording-dismiss-error"
                            visible: root.mode === "error"
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3 + 1
                            theme: root.theme
                            primary: true
                            label: "Dismiss"
                            busy: root.runningAction("dismiss")
                            interactive: !root.actionRunning
                            onActivated: root.dismissError()
                        }
                    }
                }
            }

            Ui.ShellPlate {
                id: companionPlate

                objectName: "recording-companion-plate"
                visible: root.mode === "setup" || root.mode === "active" || root.mode
                         === "completed"
                companion: true
                theme: root.theme
                width: plates.width
                height: companionColumn.implicitHeight

                ColumnLayout {
                    id: companionColumn

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                    }
                    spacing: 0

                    ColumnLayout {
                        id: setupOptions

                        visible: root.mode === "setup" && root.drawer !== "displays"
                        Layout.fillWidth: true
                        Layout.margins: root.listInset
                        spacing: 0

                        ToggleItem {
                            objectName: "recording-desktop-toggle"
                            Layout.fillWidth: true
                            theme: root.theme
                            iconName: root.desktopAudio ? "volume-up" : "volume-mute"
                            label: "Desktop audio"
                            checked: root.desktopAudio
                            reducedMotion: root.reducedMotion
                            Accessible.description: "Capture the selected output stream"
                            onToggled: function (requestedChecked) {
                                root.desktopAudio = requestedChecked
                            }
                        }

                        ToggleItem {
                            objectName: "recording-microphone-toggle"
                            Layout.fillWidth: true
                            theme: root.theme
                            iconName: root.microphone ? "microphone" : "microphone-off"
                            label: "Microphone"
                            checked: root.microphone
                            reducedMotion: root.reducedMotion
                            Accessible.description: "Mix the default microphone into the recording"
                            onToggled: function (requestedChecked) {
                                root.microphone = requestedChecked
                            }
                        }

                        ToggleItem {
                            id: annotateToggle

                            objectName: "recording-annotate-toggle"
                            visible: root.annotateToggleVisible
                            Layout.fillWidth: true
                            theme: root.theme
                            iconName: "edit"
                            label: "Annotate"
                            checked: root.annotate
                            reducedMotion: root.reducedMotion
                            Accessible.description: "Select an area and draw on it while recording"
                            onToggled: function (requestedChecked) {
                                root.annotate = requestedChecked
                            }
                        }

                        Ui.ShellChoiceButton {
                            id: startButton

                            objectName: "recording-start"
                            Layout.fillWidth: true
                            Layout.leftMargin: root.theme.metrics.spaceUnit * 2 + 2
                            Layout.rightMargin: root.theme.metrics.spaceUnit * 2 + 2
                            Layout.topMargin: root.theme.metrics.spaceUnit * 2 + 2
                            Layout.bottomMargin: root.theme.metrics.spaceUnit * 2
                            implicitHeight: root.theme.metrics.spaceUnit * 9
                            theme: root.theme
                            primary: true
                            label: root.startLabel
                            iconName: "record"
                            busy: root.runningAction("start")
                            interactive: root.canStart
                            onActivated: root.startCapture()
                        }
                    }

                    ColumnLayout {
                        id: displayChoices

                        objectName: "recording-display-choices"
                        visible: root.mode === "setup" && root.drawer === "displays"
                        Layout.fillWidth: true
                        Layout.margins: root.listInset
                        spacing: 0

                        ListHead {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: root.monitorTarget ? "Record" : "Select on"
                        }

                        Ui.ShellScrollArea {
                            id: displayScroll

                            Layout.fillWidth: true
                            theme: root.theme
                            maximumHeight: root.theme.metrics.rowHeight * 5
                            contentHeight: displayColumn.implicitHeight

                            Column {
                                id: displayColumn

                                width: displayScroll.width

                                Repeater {
                                    model: root.monitorRows

                                    ListItem {
                                        required property var modelData
                                        readonly property string outputName: root.monitorName(
                                                                                 modelData)

                                        width: displayColumn.width
                                        theme: root.theme
                                        iconName: "monitor"
                                        label: outputName
                                        tip: root.monitorGeometry(modelData)
                                        picked: root.selectedMonitor === outputName
                                        trailingIconName: picked ? "check" : ""
                                        accessibleName: (root.monitorTarget ? "Record " :
                                                                              "Select on ")
                                                        + outputName
                                        Accessible.checked: picked
                                        onClicked: root.chooseMonitor(outputName)
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        id: activeActions

                        visible: root.mode === "active" && root.drawer !== "discard"
                        Layout.fillWidth: true
                        Layout.margins: root.listInset
                        spacing: 0

                        ListItem {
                            id: finishControl

                            objectName: "recording-save"
                            Layout.fillWidth: true
                            theme: root.theme
                            iconName: "check"
                            label: "Save video"
                            tip: "MP4"
                            busy: root.runningAction("finish") || root.stopping
                            enabled: !root.stopping && !root.actionRunning
                            accessibleName: "Finish recording and save the video"
                            onClicked: root.finishRecording()
                        }

                        ListItem {
                            id: meetingControl

                            objectName: "recording-finish-meeting"
                            visible: root.canFinishAsMeeting
                            Layout.fillWidth: true
                            theme: root.theme
                            iconName: "agent"
                            label: "Finish as meeting"
                            tip: "Make notes"
                            busy: root.runningAction("meeting")
                            enabled: !root.stopping && !root.actionRunning
                            onClicked: root.finishAsMeetingAndClose()
                        }

                        Rule {
                            theme: root.theme
                        }

                        Ui.ShellPlainAction {
                            id: cancelControl

                            objectName: "recording-discard"
                            Layout.leftMargin: 2
                            Layout.bottomMargin: 1
                            theme: root.theme
                            label: "Discard recording…"
                            role: "warning"
                            interactive: !root.stopping && !root.actionRunning
                            accessibleName: "Cancel and discard recording"
                            onActivated: root.requestDiscard()
                        }
                    }

                    ColumnLayout {
                        id: discardConfirm

                        objectName: "recording-discard-confirm"
                        visible: root.mode === "active" && root.drawer === "discard"
                        Layout.fillWidth: true
                        Layout.leftMargin: root.padX
                        Layout.rightMargin: root.padX
                        Layout.topMargin: root.padY
                        Layout.bottomMargin: root.padY
                        spacing: 0

                        Strong {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: "Discard this recording?"
                        }

                        Ui.ShellText {
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit
                            theme: root.theme
                            text: "You won’t have a video or meeting notes."
                            sizeRole: "caption"
                            role: "secondary"
                            wrapMode: Text.Wrap
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3 + 1
                            spacing: root.theme.metrics.spaceUnit * 2

                            Ui.ShellChoiceButton {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                theme: root.theme
                                label: "Keep recording"
                                onActivated: root.keepRecording()
                            }

                            Ui.ShellChoiceButton {
                                objectName: "recording-discard-now"
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                theme: root.theme
                                destructive: true
                                label: "Discard"
                                busy: root.runningAction("cancel")
                                interactive: !root.stopping && !root.actionRunning
                                accessibleName: "Discard recording"
                                onActivated: root.cancelAndClose()
                            }
                        }
                    }

                    ColumnLayout {
                        id: completedActions

                        visible: root.mode === "completed"
                        Layout.fillWidth: true
                        Layout.margins: root.listInset
                        spacing: 0

                        ColumnLayout {
                            id: exportActions

                            visible: root.renameAvailable
                            Layout.fillWidth: true
                            spacing: 0

                            ListHead {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: "Export"
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: root.theme.metrics.spaceUnit * 2 + 2
                                Layout.rightMargin: root.theme.metrics.spaceUnit * 2 + 2
                                Layout.topMargin: 1
                                Layout.bottomMargin: root.theme.metrics.spaceUnit * 2
                                spacing: root.theme.metrics.spaceUnit * 2

                                Ui.ShellChoiceButton {
                                    id: gifButton

                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    theme: root.theme
                                    label: "GIF"
                                    busy: root.exporting && root.recording.exportFormat === "gif"
                                    enabled: Boolean(root.recording && !root.exporting)
                                    accessibleName: "Export as GIF"
                                    onActivated: root.exportRecording("gif")
                                }

                                Ui.ShellChoiceButton {
                                    id: webmButton

                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    theme: root.theme
                                    label: "WebM"
                                    busy: root.exporting && root.recording.exportFormat === "webm"
                                    enabled: Boolean(root.recording && !root.exporting)
                                    accessibleName: "Export as WebM"
                                    onActivated: root.exportRecording("webm")
                                }
                            }

                            RowLayout {
                                id: exportResult

                                visible: root.exportResultVisible
                                Layout.fillWidth: true
                                Layout.leftMargin: root.theme.metrics.spaceUnit * 3 - 1
                                Layout.rightMargin: root.theme.metrics.spaceUnit
                                Layout.bottomMargin: root.theme.metrics.spaceUnit
                                spacing: root.theme.metrics.spaceUnit * 2 + 2

                                Ui.ShellIcon {
                                    theme: root.theme
                                    name: "check"
                                    pixelSize: root.theme.metrics.iconSmall - 1
                                    color: root.theme.semantic.status.success
                                }

                                Ui.ShellText {
                                    Layout.fillWidth: true
                                    theme: root.theme
                                    text: root.recording ? Recording.fileName(
                                                               root.recording.exportOutput) : ""
                                    sizeRole: "caption"
                                    elide: Text.ElideMiddle
                                }

                                IconAction {
                                    id: copyExportPath

                                    theme: root.theme
                                    iconName: root.exportCopied ? "check" : "copy"
                                    iconColor: root.theme.semantic.content.secondary
                                    accessibleName: root.exportCopied ? "Export path copied" :
                                                                        "Copy export path"
                                    onClicked: root.copyExportPathAndClose()
                                }
                            }

                            RowLayout {
                                id: exportFailure

                                visible: root.exportErrorVisible
                                Layout.fillWidth: true
                                Layout.leftMargin: root.theme.metrics.spaceUnit * 3 - 1
                                Layout.rightMargin: root.theme.metrics.spaceUnit * 3 - 1
                                Layout.topMargin: root.theme.metrics.spaceUnit
                                Layout.bottomMargin: root.theme.metrics.spaceUnit * 2
                                spacing: root.theme.metrics.spaceUnit * 3

                                Ui.ShellIcon {
                                    Layout.alignment: Qt.AlignTop
                                    Layout.topMargin: 1
                                    theme: root.theme
                                    name: "warning"
                                    pixelSize: root.theme.metrics.iconMedium
                                    color: root.theme.semantic.status.danger
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3

                                    Strong {
                                        Layout.fillWidth: true
                                        theme: root.theme
                                        text: (root.recording && root.recording.exportFormat
                                               === "webm" ? "WebM" : "GIF") + " export failed"
                                    }

                                    Ui.ShellText {
                                        Layout.fillWidth: true
                                        theme: root.theme
                                        text: root.exportErrorText
                                        sizeRole: "caption"
                                        role: "secondary"
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 3
                                        elide: Text.ElideRight
                                    }

                                    Ui.ShellPlainAction {
                                        Layout.leftMargin: -root.theme.metrics.spaceUnit * 2
                                        theme: root.theme
                                        label: "Retry"
                                        iconName: "refresh"
                                        interactive: !root.exporting
                                        accessibleName: "Retry export"
                                        onActivated: root.exportRecording(
                                                         root.recording.exportFormat)
                                    }
                                }
                            }

                            Rule {
                                theme: root.theme
                            }
                        }

                        ListItem {
                            objectName: "recording-new"
                            Layout.fillWidth: true
                            theme: root.theme
                            iconName: "record"
                            label: "New recording"
                            trailingIconName: "chevron-right"
                            busy: root.runningAction("dismiss")
                            enabled: !root.actionRunning
                            onClicked: root.newRecording()
                        }
                    }
                }
            }

            Ui.ShellPlate {
                id: meetingPlate

                objectName: "recording-meeting-plate"
                visible: root.meetingProgressVisible
                theme: root.theme
                width: plates.width
                height: meetingProgress.implicitHeight

                MeetingProgress {
                    id: meetingProgress

                    width: parent.width
                    theme: root.theme
                    phase: root.meeting ? String(root.meeting.phase || "") : ""
                    title: root.meetingTitle
                    detail: root.meetingDetail
                    reducedMotion: root.reducedMotion
                }
            }

            Ui.ShellPlate {
                id: queuePlate

                objectName: "recording-failed-jobs-plate"
                visible: meetingQueue.rowCount > 0
                companion: true
                theme: root.theme
                width: plates.width
                implicitHeight: meetingQueue.implicitHeight + root.listInset * 2
                height: Math.min(implicitHeight, Math.max(root.theme.metrics.rowHeight, root.height
                                                          - y))

                FailedMeetingJobsView {
                    id: meetingQueue

                    anchors {
                        fill: parent
                        margins: root.listInset
                    }
                    context: root.context
                    meeting: root.meeting
                }
            }
        }
    }
}
