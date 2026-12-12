pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

Item {
    id: root

    required property var theme
    required property real value
    required property color tint
    property bool muted: false
    property int segments: 10
    property int motionDuration: 0

    readonly property real clampedValue: Math.min(Math.max(isFinite(value) ? value : 0, 0), 1)
    readonly property real targetValue: muted ? 0 : clampedValue
    readonly property real fillWidth: fill.width
    readonly property color trackColor: theme.component.osd.track
    readonly property color edgeColor: theme.semantic.content.primary
    readonly property color seamColor: theme.semantic.surface.panel
    readonly property color tailColor: mix(tint, trackColor, 0.25)
    readonly property real cornerRadius: height / 2

    property real shownValue: targetValue

    implicitWidth: 188
    implicitHeight: 6
    Accessible.ignored: true

    Behavior on shownValue {
        NumberAnimation {
            duration: root.motionDuration
            easing.type: Easing.OutCubic
        }
    }

    function mix(from, to, amount) {
        var a = Qt.color(from)
        var b = Qt.color(to)
        return Qt.rgba(a.r + (b.r - a.r) * amount, a.g + (b.g - a.g) * amount, a.b + (b.b - a.b)
                       * amount, 1)
    }

    function alpha(value, amount) {
        var c = Qt.color(value)
        return Qt.rgba(c.r, c.g, c.b, amount)
    }

    Rectangle {
        y: 1
        width: parent.width
        height: parent.height
        radius: root.cornerRadius
        color: root.alpha(root.edgeColor, 0.035)
    }

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        gradient: Gradient {
            GradientStop {
                position: 0
                color: root.mix(root.trackColor, root.seamColor, 0.22)
            }
            GradientStop {
                position: 0.4
                color: root.trackColor
            }
        }
    }

    RectangularShadow {
        anchors.fill: fill
        visible: fill.visible
        radius: root.cornerRadius
        blur: 9
        color: root.alpha(root.tint, 0.28)
    }

    Rectangle {
        id: fill

        width: root.width * root.shownValue
        height: parent.height
        radius: root.cornerRadius
        visible: width > 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: root.tailColor
            }
            GradientStop {
                position: 1
                color: root.tint
            }
        }

        Rectangle {
            anchors {
                right: parent.right
                top: parent.top
                bottom: parent.bottom
            }
            width: Math.min(3, parent.width)
            radius: 1.5
            color: root.alpha(root.edgeColor, 0.6)
        }
    }

    Repeater {
        model: Math.max(0, root.segments - 1)

        Rectangle {
            required property int index

            x: Math.round(root.width * (index + 1) / root.segments) - 1
            width: 1
            height: root.height
            color: root.alpha(root.seamColor, 0.47)
        }
    }
}
