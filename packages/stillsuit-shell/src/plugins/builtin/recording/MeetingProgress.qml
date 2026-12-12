pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "Recording.js" as Recording

Item {
    id: root

    required property var theme
    property string phase: ""
    property string title: ""
    property string detail: ""
    property bool reducedMotion: false
    readonly property int stage: Recording.meetingStage(phase)
    readonly property bool ready: stage === 4
    readonly property bool failed: stage === 5
    readonly property bool processing: !ready && !failed
    readonly property string stageName: Recording.meetingStageNames[stage]
    readonly property int segmentDots: 13
    readonly property real dotSize: 3.5
    readonly property int pulseDuration: theme.motion.slow * 4
    readonly property bool pulsing: processing && !reducedMotion && pulseDuration > 0 && visible

    implicitHeight: content.implicitHeight + theme.metrics.spaceUnit * 8
    Accessible.role: Accessible.StaticText
    Accessible.name: stageName + ", " + title

    ColumnLayout {
        id: content

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: root.theme.metrics.spaceUnit * 5
            rightMargin: root.theme.metrics.spaceUnit * 5
            topMargin: root.theme.metrics.spaceUnit * 4
        }
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.metrics.spaceUnit * 2

            Ui.ShellActivitySweep {
                visible: root.processing
                theme: root.theme
                reducedMotion: root.reducedMotion
            }

            Ui.ShellIcon {
                visible: !root.processing
                theme: root.theme
                name: root.failed ? "warning" : "check"
                pixelSize: root.theme.metrics.iconSmall
                color: root.failed ? root.theme.semantic.status.danger :
                                     root.theme.semantic.status.success

            }

            Ui.ShellText {
                Layout.fillWidth: true
                theme: root.theme
                text: root.stageName
                sizeRole: "caption"
                role: root.failed ? "danger" : "secondary"
                font.weight: root.theme.typography.weightMedium
                elide: Text.ElideRight
            }
        }

        Ui.ShellText {
            Layout.fillWidth: true
            Layout.topMargin: root.theme.metrics.spaceUnit * 3 - 1
            theme: root.theme
            text: root.title
            font.pixelSize: root.theme.typography.headingSize + 2
            font.weight: Recording.strongWeight(root.theme.typography)
            font.letterSpacing: root.theme.typography.headingLetterSpacing ?? 0
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        RowLayout {
            objectName: "meeting-progression"
            visible: root.processing
            Layout.fillWidth: true
            Layout.topMargin: root.theme.metrics.spaceUnit * 4
            Layout.bottomMargin: 1
            spacing: root.theme.metrics.spaceUnit + 2

            Repeater {
                model: 4

                Item {
                    id: segment

                    required property int index
                    readonly property bool done: index < root.stage
                    readonly property bool current: index === root.stage

                    Layout.fillWidth: true
                    implicitHeight: root.dotSize

                    Row {
                        anchors.fill: parent
                        spacing: Math.max(1, (segment.width - root.segmentDots * root.dotSize) / (
                                              root.segmentDots - 1))

                        Repeater {
                            model: root.segmentDots

                            Rectangle {
                                id: dot

                                required property int index
                                property real pulse: 1

                                width: root.dotSize
                                height: width
                                radius: width / 2
                                color: segment.done ? root.theme.semantic.status.success :
                                                      segment.current
                                                      ? root.theme.semantic.accent.primary :
                                                        Recording.tint(
                                                            root.theme.semantic.content.muted, 0.5)
                                opacity: segment.current && root.pulsing ? pulse : 1

                                SequentialAnimation on pulse {
                                    running: root.pulsing && segment.current
                                    loops: 1

                                    PauseAnimation {
                                        duration: Math.floor(dot.index / 3) * Math.round(
                                                      root.pulseDuration * 0.27)
                                    }
                                    SequentialAnimation {
                                        loops: Animation.Infinite

                                        NumberAnimation {
                                            to: 0.36
                                            duration: root.pulseDuration
                                            easing.type: Easing.InOutSine
                                        }
                                        NumberAnimation {
                                            to: 1
                                            duration: root.pulseDuration
                                            easing.type: Easing.InOutSine
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Ui.ShellText {
            visible: !root.processing && root.detail !== ""
            Layout.fillWidth: true
            Layout.topMargin: root.theme.metrics.spaceUnit
            theme: root.theme
            text: root.detail
            sizeRole: "caption"
            role: "secondary"
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
    }
}
