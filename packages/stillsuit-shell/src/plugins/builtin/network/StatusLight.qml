import QtQuick

Item {
    id: root

    required property var theme
    property color color: theme.semantic.status.success
    property bool glowing: true

    implicitWidth: 6
    implicitHeight: 6
    Accessible.ignored: true

    Rectangle {
        anchors.centerIn: parent
        visible: root.glowing
        width: parent.width * 2.4
        height: width
        radius: width / 2
        color: root.color
        opacity: 0.18
    }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.color
    }
}
