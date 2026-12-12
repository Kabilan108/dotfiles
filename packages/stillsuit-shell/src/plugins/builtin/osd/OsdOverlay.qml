import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    required property var context
    required property var screen
    required property QtObject service
    required property string outputId

    readonly property bool visible: service.volumeVisible || service.microphoneVisible
                                    || service.brightnessVisible
    readonly property PanelWindow window: osdWindow
    readonly property int shadowReach: 36
    readonly property int screenGap: Math.round(root.screen.height * 0.02)

    function percent(level) {
        return Math.round(Math.max(0, level) * 100) + "%"
    }

    PanelWindow {
        id: osdWindow

        screen: root.screen
        visible: root.visible
        anchors.bottom: true
        margins.bottom: 0
        exclusiveZone: 0
        aboveWindows: true
        focusable: false
        color: "transparent"
        implicitWidth: column.implicitWidth + root.shadowReach * 2
        implicitHeight: column.implicitHeight + root.shadowReach + root.screenGap
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "stillsuit-osd"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        ColumnLayout {
            id: column
            x: root.shadowReach
            y: root.shadowReach
            spacing: root.context.theme.metrics.spaceUnit * 2
            OsdBar {
                objectName: "osd-volume"
                Layout.alignment: Qt.AlignHCenter
                visible: root.service.volumeVisible
                context: root.context
                iconName: root.service.muted ? "volume-mute" : root.service.volume > 0.4
                                               ? "volume-up" : "volume-down"
                value: root.service.volume
                muted: root.service.muted
                signalRole: "audio"
                label: root.service.muted ? "Mute" : root.percent(root.service.volume)
                accessibleName: root.service.muted ? "Audio muted" : "Audio volume " + label
            }
            OsdBar {
                objectName: "osd-microphone"
                Layout.alignment: Qt.AlignHCenter
                visible: root.service.microphoneVisible && !root.service.microphoneMuted
                context: root.context
                iconName: "microphone"
                value: root.service.microphoneLevel
                signalRole: "microphone"
                label: root.percent(root.service.microphoneLevel)
                accessibleName: "Microphone level " + label
            }
            OsdBeacon {
                objectName: "osd-microphone-muted"
                Layout.alignment: Qt.AlignHCenter
                visible: root.service.microphoneVisible && root.service.microphoneMuted
                context: root.context
                iconName: "microphone-off"
                text: "Microphone muted"
            }
            OsdBar {
                objectName: "osd-brightness"
                Layout.alignment: Qt.AlignHCenter
                visible: root.service.brightnessVisible
                context: root.context
                iconName: "brightness"
                value: root.service.brightness
                signalRole: "brightness"
                tintIcon: true
                label: root.percent(root.service.brightness)
                accessibleName: "Display brightness " + label
            }
        }
    }
}
