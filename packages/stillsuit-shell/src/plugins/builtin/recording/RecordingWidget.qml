pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

Ui.ShellAction {
    id: root

    required property var context
    required property string outputId
    property var service: null
    readonly property alias indicatorDot: recordingDot
    readonly property bool recordingKeyVisible: activeRecording || processing
    readonly property bool meetingKeyVisible: showsMeeting
    readonly property bool collapsed: !recordingKeyVisible && !meetingKeyVisible
    readonly property bool showsRecordingDot: activeRecording && !paused
    readonly property var workflows: context.services.get("stillsuit.workflows")
    readonly property var recording: workflows ? workflows.recording : null
    readonly property var meeting: workflows ? workflows.meeting : null
    readonly property bool processing: recording && recording.processing === true
    readonly property bool activeRecording: recording && recording.active === true && !processing
    readonly property bool activeMeeting: meeting && meeting.active === true
    readonly property bool completedMeeting: meeting && meeting.completionVisible === true
    readonly property bool failedMeeting: meeting && meeting.failureVisible === true
    readonly property bool paused: recording && recording.paused === true
    readonly property bool microphoneCaptured: !!service && service.microphoneCaptured === true
    readonly property bool microphoneLive: !!service && service.microphoneLive === true
    readonly property real microphoneLevel: service ? Number(service.level) || 0 : 0
    readonly property bool reducedMotion: context.settings && context.settings.values
                                          && context.settings.values.reducedMotion === true
    readonly property string microphoneDescription: !microphoneCaptured ? "microphone off" :
                                                                          microphoneLive
                                                                          ? "microphone live" :
                                                                            "microphone muted"
    readonly property string indicatorIconName: processing ? "refresh" : activeRecording ? paused
                                                                                           ? "pause" :
                                                                                             "record" :
                                                                                             "agent"
    readonly property string outputLabel: recording ? recording.label : ""
    readonly property string meetingLabel: {
        if (!activeMeeting)
            return ""
        var suppliedLabel = String(meeting.label || "").trim()
        if (suppliedLabel !== "")
            return suppliedLabel
        var labels = {
            staging: "Preparing meeting",
            queued: "Meeting queued",
            preparing: "Preparing audio",
            chunking: "Splitting audio",
            transcribing: "Transcribing meeting",
            diarizing: "Identifying speakers",
            aligning: "Aligning transcript",
            generating: "Writing minutes",
            enriching: "Adding meeting context",
            writing: "Saving meeting notes"
        }
        return labels[String(meeting.phase || "")] || "Preparing meeting minutes"
    }
    readonly property var theme: context.theme
    readonly property bool showsMeeting: activeMeeting || completedMeeting || failedMeeting
    readonly property bool selected: !!context.panels && context.panels.selectedId
                                     === "stillsuit.recording" && context.panels.selectedOutputId
                                     === outputId
    readonly property int horizontalPadding: Math.round(theme.metrics.spaceUnit * 2.5)
    readonly property real panelAnchorX: horizontalPadding + recordingDot.box / 2
    property string panelSource: "recording"
    property string pendingClick: ""
    property string tooltipText: showsMeeting ? meetingDescription : processing
                                                ? processingDescription : microphoneDescription
    readonly property string processingDescription: "Processing recording. Click for details."
    readonly property color recordingColor: paused ? theme.semantic.status.warning :
                                                     theme.semantic.signal.recording
    readonly property color meetingColor: failedMeeting ? theme.semantic.status.danger :
                                                          completedMeeting
                                                          ? theme.semantic.status.success :
                                                            theme.semantic.accent.primary

    readonly property string recordingDescription: processing ? processingDescription :
                                                                !activeRecording ? "" : (paused
                                                                                         ? "Recording paused, " :
                                                                                           "Recording active, ")
                                                                                   + recording.elapsedText
                                                                                   + ", " + microphoneDescription
                                                                                   + (outputLabel
                                                                                      ? ", " + outputLabel :
                                                                                        "")
    accessibleName: recordingKeyVisible ? recordingDescription + (showsMeeting ? "; "
                                                                                 + meetingDescription :
                                                                                 "") : showsMeeting
                                          ? meetingDescription : "Start a recording"
    readonly property string meetingDescription: failedMeeting
                                                 ? "Meeting processing failed. Click for details." :
                                                   completedMeeting
                                                   ? "Meeting note ready. Click to copy its path." :
                                                     meetingLabel
    accessibleFallback: "Recording status"
    visible: !collapsed
    implicitWidth: collapsed ? 0 : segments.implicitWidth
    implicitHeight: theme.metrics.barHeight
    onActivated: root.toggleRecording()

    function toggleRecording() {
        if (processing)
            openPanel("recording")
        else if (activeRecording && recording)
            recording.togglePause()
        else if (completedMeeting && meeting)
            meeting.copyNotePath()
        else
            openPanel(showsMeeting ? "meeting" : "recording")
    }

    function recordingClicked() {
        if (activeRecording && recording)
            recording.togglePause()
        else
            openPanel("recording")
    }

    function meetingClicked() {
        if (completedMeeting && meeting)
            meeting.copyNotePath()
        else
            openPanel("meeting")
    }

    function openPanel(source) {
        panelSource = source === "meeting" ? "meeting" : "recording"
        context.actions.surfaceToggle("stillsuit.recording", JSON.stringify({
                                                                                outputId: root.outputId
                                                                            }))
    }

    function queueSingleClick(segment) {
        pendingClick = segment === "recording" || segment === "meeting" ? segment : ""
        singleClickTimer.restart()
    }

    function handleDoubleClick(segment) {
        if (segment && pendingClick !== segment)
            return
        singleClickTimer.stop()
        pendingClick = ""
        openPanel(segment === "meeting" ? "meeting" : "recording")
    }

    function pressSegment(segment) {
        root.forceActiveFocus(Qt.MouseFocusReason)
        if (segment === "recording" && !activeRecording)
            openPanel("recording")
        else if (segment === "meeting" && !completedMeeting)
            openPanel("meeting")
        else
            queueSingleClick(segment)
    }

    Timer {
        id: singleClickTimer
        interval: 300
        onTriggered: {
            var segment = root.pendingClick
            root.pendingClick = ""
            if (segment === "recording")
                root.recordingClicked()
            else if (segment === "meeting")
                root.meetingClicked()
            else
                root.toggleRecording()
        }
    }

    Row {
        id: segments

        height: parent.height

        Item {
            id: recordingSegment

            visible: root.recordingKeyVisible
            width: root.recordingKeyVisible ? recordingRow.implicitWidth + root.horizontalPadding
                                              * 2 : 0
            height: parent.height

            Ui.ShellBarKey {
                theme: root.theme
                pressed: recordingPointer.pressed
                hovered: recordingPointer.containsMouse
                selected: root.selected && root.panelSource === "recording"
            }

            MouseArea {
                id: recordingPointer
                anchors.fill: parent
                enabled: root.canActivate
                hoverEnabled: true
                cursorShape: root.canActivate ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.pressSegment("recording")
                onDoubleClicked: function (mouse) {
                    mouse.accepted = true
                    root.handleDoubleClick("recording")
                }
            }

            RowLayout {
                id: recordingRow
                anchors.centerIn: parent
                spacing: Math.round(root.theme.metrics.spaceUnit * 1.75)

                Item {
                    id: recordingDot
                    visible: root.showsRecordingDot
                    readonly property real disc: Math.max(4, Math.round(root.theme.metrics.iconSmall
                                                                        * 0.42))
                    readonly property real haloMin: 1
                    readonly property real haloMax: Math.round(root.theme.metrics.spaceUnit * 1.25)
                    readonly property real halo: root.microphoneLive ? haloMin
                                                                       + root.microphoneLevel * (
                                                                           haloMax - haloMin) : 0
                    readonly property real box: disc + haloMax * 2
                    Layout.preferredWidth: box
                    Layout.preferredHeight: box

                    Rectangle {
                        width: recordingDot.box
                        height: width
                        radius: width / 2
                        scale: (recordingDot.disc + recordingDot.halo * 2) / recordingDot.box
                        color: root.recordingColor
                        opacity: root.microphoneLive ? 0.32 : 0
                        antialiasing: true

                        Behavior on opacity {
                            NumberAnimation {
                                duration: root.reducedMotion ? 0 : root.theme.motion.fast
                            }
                        }
                    }

                    Rectangle {
                        x: (recordingDot.box - width) / 2
                        y: x
                        width: recordingDot.disc
                        height: width
                        radius: width / 2
                        color: root.recordingColor
                        antialiasing: true
                    }
                }

                Ui.ShellBusyIndicator {
                    visible: root.processing
                    theme: root.theme
                    pixelSize: Math.round(root.theme.metrics.iconSmall * 0.76)
                    reducedMotion: root.reducedMotion
                }

                Ui.ShellIcon {
                    visible: root.activeRecording && root.paused
                    theme: root.theme
                    name: "pause"
                    pixelSize: Math.round(root.theme.metrics.iconSmall * 0.76)
                    color: root.recordingColor
                }

                Ui.ShellText {
                    visible: root.recordingKeyVisible
                    theme: root.theme
                    text: root.processing ? "Processing" : root.activeRecording
                                            ? root.recording.elapsedText : ""
                    sizeRole: "caption"
                    color: root.processing ? root.theme.component.bar.clusterText :
                                             root.recordingColor
                    font.weight: root.theme.typography.weightMedium
                    font.features: ({
                                        "tnum": 1
                                    })
                }

                Ui.ShellText {
                    id: outputName
                    visible: root.activeRecording && root.outputLabel !== ""
                    Layout.preferredWidth: Math.min(implicitWidth, root.theme.metrics.spaceUnit
                                                    * 40)
                    theme: root.theme
                    text: root.outputLabel
                    sizeRole: "caption"
                    role: "muted"
                    elide: Text.ElideRight
                }
            }
        }

        Item {
            id: meetingSegment

            visible: root.meetingKeyVisible
            width: root.meetingKeyVisible ? meetingRow.implicitWidth + root.horizontalPadding * 2 :
                                            0
            height: parent.height

            Ui.ShellBarKey {
                theme: root.theme
                pressed: meetingPointer.pressed
                hovered: meetingPointer.containsMouse
                selected: root.selected && root.panelSource === "meeting"
            }

            MouseArea {
                id: meetingPointer
                anchors.fill: parent
                enabled: root.canActivate
                hoverEnabled: true
                cursorShape: root.canActivate ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.pressSegment("meeting")
                onDoubleClicked: function (mouse) {
                    mouse.accepted = true
                    root.handleDoubleClick("meeting")
                }
            }

            RowLayout {
                id: meetingRow
                anchors.centerIn: parent
                spacing: Math.round(root.theme.metrics.spaceUnit * 1.75)

                MeetingSweep {
                    visible: root.activeMeeting && !root.completedMeeting && !root.failedMeeting
                    theme: root.theme
                    color: root.meetingColor
                    reducedMotion: root.reducedMotion
                }

                Ui.ShellIcon {
                    visible: root.completedMeeting || root.failedMeeting
                    theme: root.theme
                    name: root.failedMeeting ? "warning" : "check"
                    pixelSize: Math.round(root.theme.metrics.iconSmall * 0.88)
                    color: root.meetingColor
                }

                Ui.ShellText {
                    theme: root.theme
                    text: root.failedMeeting ? "Meeting failed" : root.completedMeeting
                                               ? "Meeting note ready" : root.meetingLabel
                    sizeRole: "caption"
                    color: root.failedMeeting ? root.theme.semantic.status.danger :
                                                root.completedMeeting
                                                ? root.theme.semantic.status.success :
                                                  root.selected || meetingPointer.containsMouse
                                                  || meetingPointer.pressed
                                                  ? root.theme.component.bar.clusterActiveText :
                                                    root.theme.component.bar.clusterText
                    font.weight: root.theme.typography.weightMedium
                }
            }
        }
    }

    component MeetingSweep: Row {
        id: sweep

        required property var theme
        property color color: theme.semantic.accent.primary
        property bool reducedMotion: false
        readonly property int barWidth: Math.max(2, Math.round(theme.metrics.spaceUnit * 0.75))
        readonly property int barHeight: theme.metrics.spaceUnit
        readonly property int period: theme.motion.slow * 7

        spacing: barWidth
        height: Math.round(theme.metrics.spaceUnit * 3.75)

        Repeater {
            model: 5

            Rectangle {
                id: bar

                required property int index

                anchors.verticalCenter: parent.verticalCenter
                width: sweep.barWidth
                height: sweep.barHeight
                radius: width / 2
                color: sweep.color
                opacity: sweep.reducedMotion ? 0.7 : 0.42
                transform: Scale {
                    id: stretch

                    origin.y: bar.height / 2
                    yScale: sweep.reducedMotion ? 1 : 0.8
                }

                SequentialAnimation {
                    running: !sweep.reducedMotion && sweep.visible
                    loops: Animation.Infinite

                    PauseAnimation {
                        duration: Math.round(sweep.period * 0.16 * bar.index)
                    }
                    SequentialAnimation {
                        loops: Animation.Infinite

                        PauseAnimation {
                            duration: Math.round(sweep.period * 0.18)
                        }
                        ParallelAnimation {
                            NumberAnimation {
                                target: stretch
                                property: "yScale"
                                to: 2.4
                                duration: Math.round(sweep.period * 0.36)
                                easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                target: bar
                                property: "opacity"
                                to: 1
                                duration: Math.round(sweep.period * 0.36)
                                easing.type: Easing.InOutSine
                            }
                        }
                        ParallelAnimation {
                            NumberAnimation {
                                target: stretch
                                property: "yScale"
                                to: 0.8
                                duration: Math.round(sweep.period * 0.46)
                                easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                target: bar
                                property: "opacity"
                                to: 0.42
                                duration: Math.round(sweep.period * 0.46)
                                easing.type: Easing.InOutSine
                            }
                        }
                    }
                }
            }
        }
    }
}
