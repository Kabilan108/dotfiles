import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

Item {
    id: root

    required property var theme
    property string text: ""
    property string role: "secondary"
    default property alias trailing: trailingRow.data

    implicitHeight: theme.metrics.spaceUnit * 8 - 2

    RowLayout {
        anchors {
            fill: parent
            leftMargin: root.theme.metrics.spaceUnit * 3 - 1
            rightMargin: root.theme.metrics.spaceUnit
        }
        spacing: root.theme.metrics.spaceUnit * 2

        Ui.ShellText {
            Layout.fillWidth: true
            theme: root.theme
            text: root.text
            sizeRole: "caption"
            role: root.role
            font.weight: root.theme.typography.weightMedium
            elide: Text.ElideRight
        }

        RowLayout {
            id: trailingRow

            spacing: root.theme.metrics.spaceUnit
        }
    }
}
