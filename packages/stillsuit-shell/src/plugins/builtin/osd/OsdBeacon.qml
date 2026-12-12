import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "OsdPlateTone.js" as OsdPlateTone

Item {
    id: root

    required property var context
    required property string iconName
    required property string text

    readonly property var theme: context.theme
    readonly property color iconColor: theme.semantic.status.danger
    readonly property color textColor: theme.component.osd.text
    readonly property real surfaceRadius: plate.radius
    readonly property real sidePadding: theme.metrics.spaceUnit * 4.75
    readonly property real gap: theme.metrics.spaceUnit * 3

    implicitWidth: sidePadding * 2 + row.implicitWidth
    implicitHeight: 42
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    Ui.ShellPlate {
        id: plate

        anchors.fill: parent
        theme: root.theme
        radius: height / 2
        topColor: OsdPlateTone.lift(root.theme)
    }

    RowLayout {
        id: row

        anchors.centerIn: parent
        spacing: root.gap

        Ui.ShellIcon {
            theme: root.theme
            name: root.iconName
            color: root.iconColor
            pixelSize: root.theme.metrics.iconMedium - 1
            accessibleName: root.text
        }

        Ui.ShellText {
            theme: root.theme
            text: root.text
            color: root.textColor
            font.weight: root.theme.typography.weightMedium
            font.letterSpacing: -0.15
        }
    }
}
