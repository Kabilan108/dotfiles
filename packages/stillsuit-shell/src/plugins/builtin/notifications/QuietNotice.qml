import QtQuick
import "../../../ui" as Ui

Item {
    id: root

    required property var theme
    property bool quiet: false
    readonly property string iconName: quiet ? "moon" : "notifications"
    readonly property string text: quiet ? "Quiet mode on" : "Notifications on"
    readonly property real sideInset: theme.metrics.spaceUnit * 4.25

    implicitWidth: content.implicitWidth + sideInset * 2
    implicitHeight: 42
    Accessible.role: Accessible.AlertMessage
    Accessible.name: text

    Ui.ShellPlate {
        anchors.fill: parent
        theme: root.theme
        radius: Math.min(root.theme.metrics.radiusLarge, height / 2)
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: root.theme.metrics.spaceUnit * 2.5

        Ui.ShellIcon {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            name: root.iconName
            role: "accent"
            sizeRole: "small"
        }

        Ui.ShellText {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            text: root.text
            textFormat: Text.PlainText
            font.weight: root.theme.typography.weightMedium
        }
    }
}
