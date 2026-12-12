import QtQuick

Item {
    id: root

    required property var theme
    required property bool hovered
    required property bool pressed
    required property bool selected
    property bool dividerAfter: false

    anchors.fill: parent
    Rectangle {
        anchors.fill: parent
        color: root.theme.semantic.content.primary
        opacity: root.pressed ? 0.13 : root.hovered ? 0.065 : 0
    }
    Rectangle {
        anchors.fill: parent
        visible: root.selected || root.pressed
        gradient: Gradient {
            GradientStop {
                position: 0
                color: "transparent"
            }
            GradientStop {
                position: 1
                color: root.theme.semantic.accent.primary
            }
        }
        opacity: 0.09
    }
    Rectangle {
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: 7
            rightMargin: 7
        }
        visible: root.selected || root.pressed
        height: 2
        radius: 1
        color: root.theme.semantic.accent.primary
    }
    Rectangle {
        visible: root.dividerAfter
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: 16
        color: root.theme.component.bar.separator
    }
}
