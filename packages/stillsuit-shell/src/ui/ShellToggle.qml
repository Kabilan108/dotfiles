// SPDX-License-Identifier: MIT

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

ShellAction {
    id: root

    required property var theme
    property string label: "Toggle"
    property string description: ""
    property string iconName: ""
    property bool checked: false
    property bool reducedMotion: false

    readonly property int fastMotionDuration: reducedMotion ? 0 : theme.motion.fast
    readonly property int normalMotionDuration: reducedMotion ? 0 : theme.motion.normal

    signal toggled(bool requestedChecked)

    accessibleFallback: label
    Accessible.role: Accessible.CheckBox
    Accessible.name: effectiveAccessibleName
    Accessible.checked: checked
    implicitWidth: 260
    implicitHeight: Math.max(textColumn.implicitHeight, track.height)
    onActivated: toggled(!checked)

    ColumnLayout {
        id: textColumn
        visible: root.iconName === ""

        anchors {
            left: parent.left
            right: track.left
            rightMargin: 12
            verticalCenter: parent.verticalCenter
        }
        spacing: 2

        ShellText {
            theme: root.theme
            text: root.label
            sizeRole: "label"
            role: root.enabled ? "primary" : "disabled"
        }

        ShellText {
            visible: root.description !== ""
            theme: root.theme
            text: root.description
            role: root.enabled ? "muted" : "disabled"
            sizeRole: "caption"
        }
    }

    ShellIcon {
        visible: root.iconName !== ""
        anchors.right: track.left
        anchors.rightMargin: root.theme.metrics.spaceUnit * 2
        anchors.verticalCenter: parent.verticalCenter
        theme: root.theme
        name: root.iconName || "circle"
        sizeRole: "small"
        role: root.checked ? "accent" : "secondary"
    }

    Rectangle {
        id: track

        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        width: 38
        height: 22
        radius: height / 2
        color: !root.enabled ? root.theme.component.control.disabled : root.checked
                               ? root.theme.component.control.active :
                                 root.theme.component.control.background
        border.width: 1
        border.color: root.checked ? root.theme.component.control.active :
                                     root.theme.component.control.outline

        Behavior on color {
            ColorAnimation {
                duration: root.fastMotionDuration
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            id: thumb

            width: root.busy ? 25 : 16
            height: 16
            radius: height / 2
            anchors.verticalCenter: parent.verticalCenter
            property real position: root.checked ? 1 : 0
            x: 3 + position * (track.width - width - 6)
            color: root.checked ? root.theme.component.control.onActive :
                                  root.theme.semantic.content.secondary

            Behavior on position {
                NumberAnimation {
                    duration: root.normalMotionDuration
                    easing.type: Easing.OutCubic
                }
            }

            Row {
                anchors.centerIn: parent
                spacing: 3
                visible: root.busy

                Repeater {
                    model: root.busy ? 3 : 0

                    Rectangle {
                        id: dot

                        required property int index
                        width: 3
                        height: width
                        radius: width / 2
                        color: track.color
                        opacity: root.reducedMotion ? 0.85 : 0.45

                        SequentialAnimation on opacity {
                            running: root.visible && root.busy && root.normalMotionDuration > 0
                            loops: Animation.Infinite
                            PauseAnimation {
                                duration: dot.index * root.normalMotionDuration
                            }
                            NumberAnimation {
                                to: 1
                                duration: root.normalMotionDuration * 2
                            }
                            NumberAnimation {
                                to: 0.45
                                duration: root.normalMotionDuration * 2
                            }
                            PauseAnimation {
                                duration: (3 - dot.index) * root.normalMotionDuration
                            }
                        }
                    }
                }
            }
        }
    }
}
