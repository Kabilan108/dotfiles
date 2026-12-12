import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "OsdPlateTone.js" as OsdPlateTone

Item {
    id: root

    required property var context
    required property string iconName
    required property real value
    required property string signalRole
    property string label: ""
    property bool muted: false
    property bool tintIcon: false
    property string accessibleName: label === "" ? signalRole + " level" : signalRole + " level "
                                                   + label

    readonly property var theme: context.theme
    readonly property bool reducedMotion: context.settings && context.settings.values
                                          && context.settings.values.reducedMotion === true
    readonly property int motionDuration: reducedMotion ? 0 : context.theme.motion.normal
    readonly property alias meter: levelMeter
    readonly property color backgroundColor: plate.bottomColor
    readonly property color plateTopColor: plate.topColor
    readonly property color trackColor: levelMeter.trackColor
    readonly property color configuredFillColor: theme.component.osd.fill
    readonly property real surfaceRadius: plate.radius
    readonly property color textColor: theme.component.osd.text
    readonly property color signalColor: theme.semantic.signal[signalRole] !== undefined
                                         ? theme.semantic.signal[signalRole] : configuredFillColor
    readonly property color iconColor: muted ? theme.semantic.status.danger : tintIcon
                                               ? signalColor : theme.component.osd.text
    readonly property real sidePadding: theme.metrics.spaceUnit * 4.5
    readonly property real gap: theme.metrics.spaceUnit * 3.25
    readonly property real labelSlot: Math.ceil(Math.max(digitsMetrics.advanceWidth,
                                                         muteMetrics.advanceWidth))

    implicitWidth: sidePadding * 2 + icon.implicitWidth + gap + levelMeter.implicitWidth + gap
                   + labelSlot

    implicitHeight: 44
    Accessible.role: Accessible.ProgressBar
    Accessible.name: accessibleName

    TextMetrics {
        id: digitsMetrics

        font: labelText.font
        text: "000%"
    }

    TextMetrics {
        id: muteMetrics

        font: labelText.font
        text: "Mute"
    }

    Ui.ShellPlate {
        id: plate

        anchors.fill: parent
        theme: root.theme
        radius: height / 2
        topColor: OsdPlateTone.lift(root.theme)
    }

    RowLayout {
        anchors {
            fill: parent
            leftMargin: root.sidePadding
            rightMargin: root.sidePadding
        }
        spacing: root.gap

        Ui.ShellIcon {
            id: icon

            theme: root.theme
            name: root.iconName
            color: root.iconColor
            accessibleName: root.accessibleName
        }

        OsdMeter {
            id: levelMeter

            Layout.alignment: Qt.AlignVCenter
            theme: root.theme
            value: root.value
            tint: root.signalColor
            muted: root.muted
            motionDuration: root.motionDuration
        }

        Ui.ShellText {
            id: labelText

            Layout.preferredWidth: root.labelSlot
            visible: root.label !== ""
            theme: root.theme
            text: root.label
            color: root.textColor
            horizontalAlignment: Text.AlignRight
            font.weight: root.theme.typography.weightMedium
            font.letterSpacing: -0.15
            font.features: ({
                                "tnum": 1
                            })
        }
    }
}
