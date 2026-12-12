import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "Sound.js" as Sound

Item {
    id: root

    required property var theme
    property string iconName: "volume-up"
    property real iconSize: theme.metrics.iconMedium
    property string muteName: ""
    property string sliderName: ""
    property real value: 0
    property bool muted: false
    property real sidePadding: theme.metrics.panelPadding
    readonly property string reading: muted ? "Muted" : Sound.percent(value)
    readonly property alias slider: slider
    readonly property alias muteButton: muteButton
    readonly property alias readingText: readingText

    signal muteToggled
    signal moved(real value)

    implicitHeight: theme.metrics.spaceUnit * 8 - 1

    RowLayout {
        anchors {
            fill: parent
            leftMargin: root.sidePadding
            rightMargin: root.sidePadding
        }
        spacing: 0

        SoundIconButton {
            id: muteButton

            Layout.leftMargin: -7
            theme: root.theme
            iconName: root.iconName
            iconSize: root.iconSize
            silent: root.muted
            enabled: root.enabled
            accessibleName: root.muteName
            onClicked: root.muteToggled()
        }

        SoundSlider {
            id: slider

            Layout.fillWidth: true
            Layout.leftMargin: root.theme.metrics.spaceUnit * 2
            theme: root.theme
            value: root.value
            dimmed: root.muted
            enabled: root.enabled
            accessibleName: root.sliderName
            Accessible.description: root.reading
            onMoved: function (value) {
                root.moved(value)
            }
        }

        Ui.ShellText {
            id: readingText

            Layout.leftMargin: root.theme.metrics.spaceUnit * 3
            Layout.minimumWidth: root.theme.metrics.spaceUnit * 10
            horizontalAlignment: Text.AlignRight
            theme: root.theme
            text: root.reading
            sizeRole: "caption"
            font.weight: root.theme.typography.weightMedium
            font.features: {
                "tnum": 1
            }
            color: !root.enabled ? root.theme.semantic.content.disabled : root.muted
                                   ? root.theme.semantic.status.danger :
                                     root.theme.semantic.content.primary
        }
    }
}
