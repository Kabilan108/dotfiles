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
    readonly property string mode: !recording || !recording.connected ? "unavailable" :
                                                                        recording.active ? "active" :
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
    property string kind: "record"
    property bool annotate: true
    readonly property string preset: kind === "meeting" ? "meeting" : annotate ? "annotate" :
                                                                                 "record"
    property string captureTarget: "region"
    property string recordTarget: "region"
    property string keyDisplay: "shortcuts"
    property bool desktopAudio: false
    property bool microphone: true
    readonly property var kinds: [
        {
            id: "record",
            label: "Record"
        },
        {
            id: "meeting",
            label: "Meeting"
        }
    ]
    readonly property var captureTargets: [
        {
            id: "monitor",
            label: "Monitor",
            icon: "monitor"
        },
        {
            id: "region",
            label: "Region",
            icon: "region"
        },
        {
            id: "window",
            label: "Window",
            icon: "window"
        }
    ]
    readonly property var keyDisplays: [
        {
            id: "off",
            label: "Off"
        },
        {
            id: "shortcuts",
            label: "Shortcuts"
        },
        {
            id: "all",
            label: "All typing"
        }
    ]
    readonly property bool monitorTarget: captureTarget === "monitor"
    readonly property var selectedMonitorRow: _monitorRow(selectedMonitor)
    readonly property string startLabel: captureTarget === "region" ? "Select region" :
                                                                      captureTarget === "window"
                                                                      ? "Choose window" :
                                                                        "Start recording"
    readonly property bool selecting: Boolean(recording && recording.phase === "selecting")
    readonly property bool canStart: can("start") && selectedMonitor !== ""
    readonly property var job: recording ? recording.job : null
    readonly property var result: recording ? recording.result : null
    readonly property bool jobRunning: Boolean(job && job.phase === "running")
    readonly property bool exportDone: Boolean(job && job.kind === "export" && job.phase === "done")
    readonly property bool jobFailed: Boolean(job && job.phase === "error")
    readonly property string jobName: !job ? "" : job.kind === "export" ? (job.format === "webm"
                                                                           ? "WebM" : "GIF")
                                                                          + " export" : job.kind
                                                                          === "meeting"
                                                                          ? "Meeting hand-off" :
                                                                            "Publishing"
    readonly property bool annotated: Boolean(result && result.bundle)
    readonly property bool published: Boolean(result && result.url)
    readonly property bool copied: Boolean(result && result.copied)
    readonly property bool publishing: running("publish") || jobRunning && job.kind === "publish"
    readonly property bool resultNeeded: jobRunning || jobFailed || published && !copied
    readonly property bool processing: Boolean(recording && recording.processing)
    readonly property bool meetingPreset: Boolean(recording && recording.snapshot.preset
                                                  === "meeting")
    readonly property bool paused: Boolean(recording && recording.paused)
    readonly property bool microphoneCaptured: Boolean(recording && recording.microphone)
    readonly property bool desktopAudioCaptured: Boolean(recording && recording.desktopAudio)
    readonly property bool microphoneMuted: Boolean(service && service.microphoneMuted)
    readonly property string microphoneState: !microphoneCaptured ? "off" : paused ? "paused" :
                                                                                     microphoneMuted
                                                                                     ? "muted" :
                                                                                       "live"
    readonly property bool microphoneLevelLive: microphoneState === "live" && Boolean(service
                                                                                      && service.microphoneLive)
    readonly property real microphoneLevel: service ? Number(service.level) || 0 : 0
    readonly property bool canFinishAsMeeting: can("stop") && !meetingPreset && (microphoneCaptured
                                                                                 || desktopAudioCaptured)
    readonly property string activeStatus: processing ? Recording.progressText(recording.progress) :
                                                        paused ? "Paused" : "Recording"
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
    onProcessingChanged: drawer = ""

    function open(payloadJson) {
        opened = true
        drawer = ""
        if (recording)
            recording.dismissWhenIdle = false
        if (meeting)
            meeting.refresh()
        if (mode === "setup")
            resetSetup()
        if (mode === "completed") {
            renameTitle = recording.title
            completionCountdown.start()
        }
    }

    function close() {
        opened = false
        drawer = ""
        completionCountdown.stop()
        if (recording)
            recording.dismissWhenIdle = mode === "completed"
        dismissIfWaiting()
    }

    function can(action) {
        return Boolean(recording && recording.can(action))
    }

    function running(command) {
        return Boolean(recording && recording.pendingKind === command)
    }

    function resetSetup() {
        var focused = context.compositor ? String(context.compositor.focusedOutputId || "") : ""
        selectedMonitor = monitorRows.some(function (row) {
            return monitorName(row) === focused
        }) ? focused : monitorRows.length > 0 ? monitorName(monitorRows[0]) : ""
        draftTitle = ""
        keyDisplay = recording ? Recording.rememberedKeys(recording.defaults.keys) : "shortcuts"
        selectKind("record")
    }

    function _choose(rows, value) {
        return rows.some(function (row) {
            return row.id === value
        })
    }

    function selectKind(value) {
        if (!_choose(kinds, value))
            return "invalid"
        kind = value
        annotate = true
        microphone = true
        desktopAudio = value === "meeting"
        captureTarget = value === "meeting" ? "monitor" : recordTarget
        return "selected"
    }

    function selectTarget(value) {
        if (!_choose(captureTargets, value))
            return "invalid"
        captureTarget = value
        if (kind === "record")
            recordTarget = value
        drawer = ""
        return "selected"
    }

    function selectKeys(value) {
        if (!_choose(keyDisplays, value))
            return "invalid"
        keyDisplay = value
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

    function startCapture() {
        if (!canStart)
            return "unavailable"
        var request = {
            preset: preset,
            target: captureTarget,
            output: selectedMonitor,
            microphone: microphone,
            desktop_audio: desktopAudio,
            keys: preset === "meeting" ? "off" : keyDisplay
        }
        if (draftTitle.trim() !== "")
            request.title = draftTitle.trim()
        var outcome = recording.start(request)
        if (outcome === "started")
            closeSurface()
        return outcome
    }

    function togglePause() {
        return recording ? recording.togglePause() : "unavailable"
    }

    function toggleDrawing() {
        if (!recording)
            return "unavailable"
        var outcome = recording.toggleDrawing()
        if (outcome === "started")
            closeSurface()
        return outcome
    }

    function finishRecording() {
        drawer = ""
        return recording ? recording.stop(false) : "unavailable"
    }

    function requestDiscard() {
        drawer = "discard"
        return drawer
    }

    function keepRecording() {
        drawer = ""
        return "kept"
    }

    function _runAndClose(outcome) {
        if (outcome === "started")
            closeSurface()
        return outcome
    }

    function cancelAndClose() {
        return recording ? _runAndClose(recording.cancel()) : "unavailable"
    }

    function finishAsMeetingAndClose() {
        return recording ? _runAndClose(recording.stop(true)) : "unavailable"
    }

    function openResultAndClose() {
        return recording ? _runAndClose(recording.openResult()) : "unavailable"
    }

    function openFolderAndClose() {
        return recording ? _runAndClose(recording.openFolder()) : "unavailable"
    }

    function copyAndClose() {
        return recording ? _runAndClose(recording.copy()) : "unavailable"
    }

    function exportRecording(format) {
        return recording ? recording.exportAs(format) : "unavailable"
    }

    function publishRecording() {
        if (!recording)
            return "unavailable"
        return published ? recording.copy() : recording.publish()
    }

    readonly property string jobAction: job ? String(job.kind || "") : ""

    function retryJob() {
        if (!jobFailed)
            return "unavailable"
        if (jobAction === "export")
            return exportRecording(job.format)
        return jobAction === "publish" ? publishRecording() : jobAction === "meeting"
                                         ? recording.handToMeeting() : "unavailable"
    }

    function startRename() {
        if (!can("rename"))
            return "unavailable"
        renameTitle = recording.title
        drawer = "rename"
        Qt.callLater(renameInput.focusAndSelect)
        return "editing"
    }

    function cancelRename() {
        drawer = ""
        return "cancelled"
    }

    function submitRename() {
        var outcome = recording ? recording.rename(renameTitle) : "unavailable"
        if (outcome === "started")
            drawer = ""
        return outcome
    }

    function newRecording() {
        completionCountdown.stop()
        return recording ? recording.dismiss() : "unavailable"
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
        interactionActive: completionHover.hovered || panelFocus.activeFocus || root.jobRunning
        onExpired: root.closeSurface()
    }

    Timer {
        interval: 100
        repeat: true
        running: completionCountdown.running
        onTriggered: completionCountdown.tick(interval)
    }

    property bool wasActive: false
    readonly property bool ownsRecording: Boolean(recording && recording.output === root.outputId)

    function presentCompletion() {
        if (opened || !ownsRecording)
            return
        context.actions.surfaceOpen("stillsuit.recording", JSON.stringify({
                                                                              outputId: root.outputId
                                                                          }))
    }

    function dismissIfWaiting() {
        if (!recording || !recording.dismissWhenIdle || opened)
            return
        if (mode !== "completed")
            recording.dismissWhenIdle = false
        else if (!resultNeeded && can("dismiss") && recording.dismiss() === "started")
            recording.dismissWhenIdle = false
    }

    onJobRunningChanged: {
        if (!opened || mode !== "completed")
            return
        if (jobRunning)
            completionCountdown.stop()
        else
            completionCountdown.start()
    }

    Connections {
        target: root.recording
        function onPhaseChanged() {
            var finished = root.wasActive && root.recording.completed
            root.wasActive = root.recording.active
            if (root.opened && root.recording.completed)
                completionCountdown.start()
            else if (finished)
                root.presentCompletion()
            else if (!root.recording.completed)
                completionCountdown.stop()
        }
        function onSnapshotChanged() {
            Qt.callLater(root.dismissIfWaiting)
        }
        function onPendingKindChanged() {
            Qt.callLater(root.dismissIfWaiting)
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

    component Choices: Rectangle {
        id: choices

        required property var theme
        property var model: []
        property string current: ""
        property string prefix: ""

        signal chosen(string value)

        Layout.fillWidth: true
        implicitHeight: theme.metrics.spaceUnit * 9
        radius: theme.metrics.radiusMedium + 1
        color: Recording.tint(theme.component.panel.shadow, 0.44)
        border.width: 1
        border.color: Recording.tint(theme.semantic.content.primary, 0.04)

        RowLayout {
            anchors {
                fill: parent
                margins: 3
            }
            spacing: 2

            Repeater {
                model: choices.model

                Segment {
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    theme: choices.theme
                    label: modelData.label
                    picked: choices.current === modelData.id
                    accessibleName: choices.prefix + modelData.label.toLowerCase()
                    onActivated: choices.chosen(modelData.id)
                }
            }
        }
    }

    component TargetButton: Ui.ShellAction {
        id: targetButton

        required property var theme
        property string iconName: "circle"
        property string label: ""
        property bool picked: false
        readonly property color ink: picked || hovered ? theme.semantic.content.primary :
                                                         theme.semantic.content.secondary

        implicitHeight: theme.metrics.spaceUnit * 9
        accessibleFallback: label
        Accessible.role: Accessible.RadioButton
        Accessible.name: effectiveAccessibleName
        Accessible.checked: picked

        Rectangle {
            anchors.fill: parent
            radius: targetButton.theme.metrics.radiusMedium
            color: Recording.tint(targetButton.theme.semantic.content.primary, targetButton.picked
                                  ? 0.1 : Recording.surfaceAlpha("ghost", targetButton.hovered,
                                                                 targetButton.pressed))
            border.width: 1
            border.color: targetButton.focusVisible ? targetButton.theme.semantic.outline.focus :
                                                      Recording.tint(
                                                          targetButton.theme.semantic.content.primary,
                                                          targetButton.picked ? 0.28 : 0.08)
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: targetButton.theme.metrics.spaceUnit * 2 - 1

            Ui.ShellIcon {
                theme: targetButton.theme
                name: targetButton.iconName
                pixelSize: targetButton.theme.metrics.iconSmall
                color: targetButton.ink
            }

            Ui.ShellText {
                theme: targetButton.theme
                text: targetButton.label
                sizeRole: "caption"
                font.weight: targetButton.theme.typography.weightMedium
                color: targetButton.ink
            }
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

                        Choices {
                            theme: root.theme
                            model: root.kinds
                            current: root.kind
                            prefix: "Mode "
                            onChosen: function (value) {
                                root.selectKind(value)
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3
                            spacing: root.theme.metrics.spaceUnit * 2

                            Repeater {
                                model: root.captureTargets

                                TargetButton {
                                    required property var modelData

                                    objectName: "recording-target-" + modelData.id
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    theme: root.theme
                                    iconName: modelData.icon
                                    label: modelData.label
                                    picked: root.captureTarget === modelData.id
                                    accessibleName: "Capture " + modelData.label.toLowerCase()
                                    onActivated: root.selectTarget(modelData.id)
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

                        Ui.ShellText {
                            objectName: "recording-notice"
                            visible: text !== ""
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 2
                            theme: root.theme
                            text: root.recording ? root.recording.errorMessage : ""
                            sizeRole: "caption"
                            color: root.theme.semantic.status.warning
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }

                        TitleField {
                            id: titleInput

                            objectName: "recording-title"
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 2 + 2
                            theme: root.theme
                            text: root.draftTitle
                            placeholderText: "Title (optional)"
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
                                    visible: !root.paused && !root.processing
                                    anchors.centerIn: parent
                                    width: 7 * 2.4
                                    height: width
                                    radius: width / 2
                                    color: root.theme.semantic.signal.recording
                                    opacity: 0.18
                                }

                                Rectangle {
                                    visible: !root.paused && !root.processing
                                    anchors.centerIn: parent
                                    width: 7
                                    height: width
                                    radius: width / 2
                                    color: root.theme.semantic.signal.recording
                                }

                                Ui.ShellIcon {
                                    visible: root.paused && !root.processing
                                    anchors.centerIn: parent
                                    theme: root.theme
                                    name: "pause"
                                    pixelSize: root.theme.metrics.iconSmall - 4
                                    color: root.theme.semantic.status.warning
                                }

                                Ui.ShellBusyIndicator {
                                    visible: root.processing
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
                                visible: root.recording && root.recording.label !== ""
                                implicitWidth: 2.5
                                implicitHeight: 2.5
                                radius: 1.25
                                color: root.theme.semantic.content.muted
                            }

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.recording ? root.recording.label : ""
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
                                visible: !root.processing
                                busy: root.running("pause") || root.running("resume")
                                enabled: busy || root.can(root.paused ? "resume" : "pause")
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
                            visible: !root.processing
                            Layout.fillWidth: true
                            Layout.rightMargin: root.theme.metrics.spaceUnit
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3
                            Layout.bottomMargin: root.theme.metrics.spaceUnit * 3
                            Layout.preferredHeight: 1
                            color: root.theme.semantic.outline.subtle
                        }

                        RowLayout {
                            visible: !root.processing
                            Layout.fillWidth: true
                            Layout.rightMargin: root.theme.metrics.spaceUnit

                            AudioState {
                                objectName: "recording-desktop-state"
                                theme: root.theme
                                iconName: root.desktopAudioCaptured ? "volume-up" : "volume-mute"
                                text: root.desktopAudioCaptured ? "Desktop on" : "Desktop off"
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            AudioState {
                                objectName: "recording-microphone-state"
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
                                text: root.annotated ? "Annotation ready" : "Recording saved"
                            }

                            Ui.ShellText {
                                theme: root.theme
                                text: root.recording ? root.recording.elapsedText + " · "
                                                       + Recording.sizeText(root.result) : ""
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
                                target: root.captureTarget
                            }

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: Recording.resultName(root.result)
                                font.weight: root.theme.typography.weightMedium
                                elide: Text.ElideMiddle
                            }

                            IconAction {
                                id: renameButton

                                objectName: "recording-rename"
                                visible: root.can("rename")
                                Layout.rightMargin: -root.theme.metrics.spaceUnit * 2
                                theme: root.theme
                                iconName: "edit"
                                iconColor: root.theme.semantic.content.secondary
                                accessibleName: "Rename recording"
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
                                interactive: root.renameTitle.trim() !== "" && root.can("rename")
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
                                enabled: root.can("open")
                                onClicked: root.openResultAndClose()
                            }

                            Ui.ShellChoiceButton {
                                id: publishButton

                                objectName: "recording-publish"
                                Layout.fillWidth: true
                                theme: root.theme
                                visible: !root.annotated || root.published
                                label: busy ? "Publishing…" : !root.published ? "Publish link" :
                                                                                root.copied
                                                                                ? "Link copied" :
                                                                                  "Copy link"
                                iconName: !root.published ? "upload" : root.copied ? "check" :
                                                                                     "copy"
                                busy: root.publishing
                                interactive: root.can(root.published ? "copy" : "publish")
                                accessibleName: root.published ? "Copy published link" :
                                                                 "Publish recording and copy link"
                                onActivated: root.publishRecording()
                            }

                            Ui.ShellChoiceButton {
                                objectName: "recording-copy-annotation"
                                visible: root.annotated && !root.published
                                Layout.fillWidth: true
                                theme: root.theme
                                primary: true
                                label: root.copied ? "Copied for an agent" : "Copy for an agent"
                                iconName: root.copied ? "check" : "copy"
                                interactive: root.can("copy")
                                accessibleName: "Copy the annotation text for an agent"
                                onActivated: root.copyAndClose()
                            }

                            IconAction {
                                objectName: "recording-publish-annotation"
                                visible: root.annotated && !root.published && (root.can("publish")
                                                                               || root.publishing)
                                theme: root.theme
                                surface: "filled"
                                iconName: "upload"
                                accessibleName: "Publish recording and copy link"
                                busy: root.publishing
                                enabled: busy || root.can("publish")
                                onClicked: root.publishRecording()
                            }

                            IconAction {
                                objectName: "recording-copy-path"
                                visible: !root.annotated && !root.published
                                theme: root.theme
                                surface: "filled"
                                iconName: "copy"
                                accessibleName: "Copy path"
                                enabled: root.can("copy")
                                onClicked: root.copyAndClose()
                            }

                            IconAction {
                                objectName: "recording-open-folder"
                                theme: root.theme
                                surface: "filled"
                                iconName: "folder"
                                accessibleName: "Open folder"
                                enabled: root.can("open_folder")
                                onClicked: root.openFolderAndClose()
                            }
                        }

                        Ui.ShellText {
                            objectName: "recording-warning"
                            visible: text !== ""
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 2
                            theme: root.theme
                            text: root.recording && root.recording.errorMessage !== ""
                                  ? root.recording.errorMessage : String(root.result
                                                                         && root.result.warning
                                                                         || "")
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
                                text: root.mode === "error" ? "Recording failed" :
                                                              "Recording unavailable"
                            }

                            Ui.ShellText {
                                visible: text !== ""
                                theme: root.theme
                                text: root.recording ? root.recording.output : ""
                                sizeRole: "caption"
                                role: "secondary"
                            }
                        }

                        Ui.ShellText {
                            visible: text !== ""
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 2
                            theme: root.theme
                            text: root.mode === "error" ? root.recording.errorMessage :
                                                          root.recording
                                                          && root.recording.configured
                                                          ? "Dictator's capture service isn't running." :
                                                            "Screen capture isn't set up on this machine."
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
                            busy: root.running("dismiss")
                            interactive: root.can("dismiss")
                            onActivated: root.dismissError()
                        }

                        Ui.ShellChoiceButton {
                            objectName: "recording-start-service"
                            visible: root.mode === "unavailable" && Boolean(root.recording
                                                                            && root.recording.canStartService)
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit * 3 + 1
                            theme: root.theme
                            primary: true
                            label: "Start capture service"
                            onActivated: root.recording.startService()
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
                            Accessible.description: "Record what the computer plays"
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
                            Accessible.description: "Record your microphone"
                            onToggled: function (requestedChecked) {
                                root.microphone = requestedChecked
                            }
                        }

                        ToggleItem {
                            objectName: "recording-annotate-toggle"
                            visible: root.kind === "record"
                            Layout.fillWidth: true
                            theme: root.theme
                            iconName: "edit"
                            label: "Annotate"
                            checked: root.annotate
                            reducedMotion: root.reducedMotion
                            Accessible.description:
                                "Turn what you say, click and draw into notes for an agent"
                            onToggled: function (requestedChecked) {
                                root.annotate = requestedChecked
                            }
                        }

                        ListHead {
                            visible: root.preset !== "meeting"
                            Layout.fillWidth: true
                            theme: root.theme
                            text: "Show keys"
                        }

                        Choices {
                            objectName: "recording-key-display"
                            visible: root.preset !== "meeting"
                            Layout.leftMargin: root.theme.metrics.spaceUnit * 2 + 2
                            Layout.rightMargin: root.theme.metrics.spaceUnit * 2 + 2
                            theme: root.theme
                            model: root.keyDisplays
                            current: root.keyDisplay
                            prefix: "Show keys "
                            onChosen: function (value) {
                                root.selectKeys(value)
                            }
                        }

                        Ui.ShellText {
                            objectName: "recording-key-warning"
                            visible: root.preset !== "meeting" && root.keyDisplay === "all"
                            Layout.fillWidth: true
                            Layout.leftMargin: root.theme.metrics.spaceUnit * 3 - 1
                            Layout.rightMargin: root.theme.metrics.spaceUnit * 3 - 1
                            Layout.topMargin: root.theme.metrics.spaceUnit * 2
                            theme: root.theme
                            text: "Passwords you type will be visible in the video."
                            sizeRole: "caption"
                            color: root.theme.semantic.status.warning
                            wrapMode: Text.Wrap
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
                            busy: root.selecting || root.running("start")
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

                    Ui.ShellChoiceButton {
                        objectName: "recording-cancel-selection"
                        visible: root.selecting && (root.can("cancel") || root.running("cancel"))
                        Layout.fillWidth: true
                        Layout.leftMargin: root.listInset + root.theme.metrics.spaceUnit * 2 + 2
                        Layout.rightMargin: root.listInset + root.theme.metrics.spaceUnit * 2 + 2
                        Layout.bottomMargin: root.listInset + root.theme.metrics.spaceUnit * 2
                        implicitHeight: root.theme.metrics.spaceUnit * 9
                        theme: root.theme
                        label: "Cancel"
                        busy: root.running("cancel")
                        interactive: root.can("cancel")
                        accessibleName: "Cancel this recording"
                        onActivated: root.recording.cancel()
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
                            label: root.processing ? Recording.progressText(
                                                         root.recording.progress) : root.recording
                                                     && root.recording.snapshot.preset
                                                     === "annotate" ? "Finish annotation" :
                                                                      root.meetingPreset
                                                                      ? "Finish meeting" :
                                                                        "Save video"
                            busy: root.running("stop") || root.processing
                            enabled: root.can("stop")
                            accessibleName: root.meetingPreset ? "Finish meeting and make notes" :
                                                                 "Finish recording and save the video"
                            onClicked: root.finishRecording()
                        }

                        ListItem {
                            objectName: "recording-draw"
                            visible: root.can("draw")
                            Layout.fillWidth: true
                            theme: root.theme
                            iconName: "edit"
                            label: root.recording && root.recording.drawing ? "Stop drawing" :
                                                                              "Draw on screen"
                            onClicked: root.toggleDrawing()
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
                            onClicked: root.finishAsMeetingAndClose()
                        }

                        Rule {
                            visible: cancelControl.visible
                            theme: root.theme
                        }

                        Ui.ShellPlainAction {
                            id: cancelControl

                            objectName: "recording-discard"
                            visible: !root.processing || root.can("cancel")
                            Layout.leftMargin: 2
                            Layout.bottomMargin: 1
                            theme: root.theme
                            label: root.processing ? "Cancel annotation…" : "Discard recording…"
                            role: "warning"
                            interactive: root.can("cancel")
                            accessibleName: root.processing
                                            ? "Cancel annotation and keep the video" :
                                              "Cancel and discard recording"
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
                            text: root.processing ? "Cancel this annotation?" :
                                                    "Discard this recording?"
                        }

                        Ui.ShellText {
                            objectName: "recording-discard-detail"
                            Layout.fillWidth: true
                            Layout.topMargin: root.theme.metrics.spaceUnit
                            theme: root.theme
                            text: root.processing ? "The video stays." :
                                                    "You won’t have a video or meeting notes."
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
                                label: root.processing ? "Keep going" : "Keep recording"
                                onActivated: root.keepRecording()
                            }

                            Ui.ShellChoiceButton {
                                objectName: "recording-discard-now"
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                theme: root.theme
                                destructive: true
                                label: root.processing ? "Cancel annotation" : "Discard"
                                busy: root.running("cancel")
                                interactive: root.can("cancel")
                                accessibleName: root.processing ? "Cancel annotation" :
                                                                  "Discard recording"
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

                            visible: root.can("export") || (root.job && root.job.kind === "export")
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
                                    busy: root.jobRunning && root.job.format === "gif"
                                    interactive: root.can("export")
                                    accessibleName: "Export as GIF"
                                    onActivated: root.exportRecording("gif")
                                }

                                Ui.ShellChoiceButton {
                                    id: webmButton

                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    theme: root.theme
                                    label: "WebM"
                                    busy: root.jobRunning && root.job.format === "webm"
                                    interactive: root.can("export")
                                    accessibleName: "Export as WebM"
                                    onActivated: root.exportRecording("webm")
                                }
                            }

                            RowLayout {
                                id: exportResult

                                visible: root.exportDone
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
                                    text: root.job ? Recording.fileName(root.job.output) : ""
                                    sizeRole: "caption"
                                    elide: Text.ElideMiddle
                                }
                            }

                            Rule {
                                theme: root.theme
                            }
                        }

                        RowLayout {
                            objectName: "recording-job-failure"

                            visible: root.jobFailed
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
                                    text: root.jobName + " failed"
                                }

                                Ui.ShellText {
                                    Layout.fillWidth: true
                                    theme: root.theme
                                    text: root.job ? String(root.job.error || "") : ""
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
                                    interactive: root.jobAction !== "" && root.can(root.jobAction)
                                    accessibleName: "Retry " + root.jobName
                                    onActivated: root.retryJob()
                                }
                            }
                        }

                        ListItem {
                            objectName: "recording-new"
                            Layout.fillWidth: true
                            theme: root.theme
                            iconName: "record"
                            label: "New recording"
                            trailingIconName: "chevron-right"
                            busy: root.running("dismiss")
                            enabled: root.can("dismiss")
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
