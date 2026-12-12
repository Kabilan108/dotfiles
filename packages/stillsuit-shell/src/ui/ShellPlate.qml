import QtQuick
import QtQuick.Effects

Item {
    id: root

    required property var theme
    property bool companion: false
    property real radius: theme.metrics.radiusLarge
    property color topColor: companion ? theme.component.panel.section :
                                         theme.semantic.surface.raised

    property color bottomColor: companion ? theme.semantic.surface.overlay :
                                            theme.semantic.surface.panel

    readonly property color shadow: theme.component.panel.shadow
    readonly property color highlight: theme.semantic.content.primary

    function alpha(value: color, amount: real): color {
        return Qt.rgba(value.r, value.g, value.b, amount)
    }

    RectangularShadow {
        anchors.fill: parent
        radius: root.radius
        offset: Qt.vector2d(0, 9)
        blur: 32
        spread: -2
        color: root.alpha(root.shadow, root.theme.effects.shadowOpacity * 0.75)
    }
    RectangularShadow {
        anchors.fill: parent
        radius: root.radius
        offset: Qt.vector2d(0, 2)
        blur: 6
        color: root.alpha(root.shadow, root.theme.effects.shadowOpacity * 0.6)
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: -1
        radius: root.radius + 1
        color: root.alpha(root.shadow, root.theme.effects.shadowOpacity)
    }
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.tint(root.topColor, root.alpha(root.highlight, 0.27))
            }
            GradientStop {
                position: 0.48
                color: Qt.tint(root.bottomColor, root.alpha(root.highlight, 0.13))
            }
            GradientStop {
                position: 1
                color: Qt.tint(root.bottomColor, root.alpha(root.highlight, 0.08))
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, root.radius - 1)
        gradient: Gradient {
            GradientStop {
                position: 0
                color: root.topColor
            }
            GradientStop {
                position: 1
                color: root.bottomColor
            }
        }
    }
}
