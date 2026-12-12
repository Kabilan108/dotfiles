pragma ComponentBehavior: Bound

import QtQuick
import "Recording.js" as Recording

Row {
    id: root

    required property var theme
    property real level: 0
    property bool live: false
    property int dots: 20
    readonly property int lit: live ? Math.round(Math.max(0, Math.min(1, Number(level) || 0))
                                                 * dots) : 0

    spacing: theme.metrics.spaceUnit / 2 + 0.5
    Accessible.role: Accessible.Indicator
    Accessible.name: "Microphone level"
    Accessible.description: live ? Math.round(Math.max(0, Math.min(1, Number(level) || 0)) * 100)
                                   + "%" : "Silent"

    Repeater {
        model: root.dots

        Rectangle {
            required property int index

            anchors.verticalCenter: parent.verticalCenter
            width: root.theme.metrics.spaceUnit - 0.5
            height: width
            radius: width / 2
            color: index < root.lit ? root.theme.semantic.signal.recording : Recording.tint(
                                          root.theme.semantic.content.muted, 0.42)
        }
    }
}
