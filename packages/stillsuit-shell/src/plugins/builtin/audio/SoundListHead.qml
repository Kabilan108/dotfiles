import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

Item {
    id: root

    required property var theme
    property string text: ""
    property bool showSettings: false

    signal settingsRequested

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
            role: "secondary"
            font.weight: root.theme.typography.weightMedium
            elide: Text.ElideRight
        }

        SoundIconButton {
            visible: root.showSettings
            implicitWidth: root.theme.metrics.spaceUnit * 6
            implicitHeight: root.theme.metrics.spaceUnit * 6
            theme: root.theme
            iconName: "settings"
            iconSize: root.theme.metrics.iconSmall
            iconColor: root.theme.semantic.content.secondary
            accessibleName: "Open audio settings"
            onClicked: root.settingsRequested()
        }
    }
}
