import QtQuick
import "../../../ui" as Ui

Ui.ShellAction {
    id: root

    required property var theme
    property string label: ""
    property string iconName: ""
    property bool primary: false

    accessibleFallback: label
    implicitWidth: content.implicitWidth + theme.metrics.spaceUnit * 7
    implicitHeight: 34

    Rectangle {
        anchors.fill: parent
        radius: root.theme.metrics.radiusMedium
        color: root.primary ? root.pressed ? root.theme.semantic.accent.pressed : root.hovered
                                             ? root.theme.semantic.accent.hover :
                                               root.theme.semantic.accent.primary : root.pressed
                                               ? root.theme.semantic.surface.pressed : root.hovered
                                                 ? root.theme.semantic.surface.hover :
                                                   root.theme.component.control.background
        opacity: root.enabled ? 1 : 0.6
        border.width: root.focusVisible ? 1 : 0
        border.color: root.theme.semantic.outline.focus
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: 8

        Ui.ShellIcon {
            visible: root.iconName !== ""
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            name: root.iconName
            role: root.primary ? "on-accent" : "primary"
            pixelSize: 15
        }

        Ui.ShellText {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            text: root.label
            role: root.primary ? "on-accent" : "primary"
            font.weight: root.theme.typography.weightMedium
        }
    }
}
