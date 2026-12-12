import QtQuick
import "../../../ui" as Ui

Ui.ShellAction {
    id: root

    required property var theme
    property string label: ""
    property string iconName: ""
    property string role: "accent"

    accessibleFallback: label
    implicitWidth: content.implicitWidth + theme.metrics.spaceUnit * 4
    implicitHeight: 29

    Rectangle {
        anchors.fill: parent
        radius: root.theme.metrics.radiusSmall
        color: root.theme.semantic.surface.hover
        opacity: root.pressed ? 0.9 : root.hovered || root.focusVisible ? 0.55 : 0
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: 7

        Ui.ShellIcon {
            visible: root.iconName !== ""
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            name: root.iconName
            role: root.enabled ? root.role : "disabled"
            pixelSize: 14
        }

        Ui.ShellText {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            text: root.label
            sizeRole: "caption"
            role: root.enabled ? root.role : "disabled"
            font.weight: root.theme.typography.weightMedium
        }
    }
}
