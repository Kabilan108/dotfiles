import QtQuick
import "../../../ui" as Ui

Item {
    id: root

    required property var context
    required property var service
    required property string outputId

    readonly property string dateText: Qt.formatDateTime(service.now, "ddd, MMM d")
    readonly property string timeText: Qt.formatDateTime(service.now, "h:mm:ss AP")
    readonly property string displayText: dateText + " " + timeText
    readonly property string accessibleName: "Clock on " + outputId + ": " + displayText

    implicitWidth: content.implicitWidth + context.theme.metrics.spaceUnit * 4
    implicitHeight: context.theme.metrics.barHeight

    Row {
        id: content

        anchors.centerIn: parent
        spacing: Math.round(root.context.theme.metrics.spaceUnit * 2.5)

        Ui.ShellText {
            theme: root.context.theme
            text: root.dateText
            role: "secondary"
            sizeRole: "caption"
            font.weight: root.context.theme.typography.weightMedium
            font.features: ({
                                "tnum": 1
                            })
        }

        Ui.ShellText {
            theme: root.context.theme
            text: root.timeText
            role: "primary"
            sizeRole: "caption"
            font.weight: root.context.theme.typography.weightMedium
            font.features: ({
                                "tnum": 1
                            })
        }
    }
}
