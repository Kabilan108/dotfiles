import QtQuick
import QtQuick.Controls as Controls

Controls.ScrollBar {
    id: root

    required property var theme

    policy: size < 1 ? Controls.ScrollBar.AlwaysOn : Controls.ScrollBar.AlwaysOff
    width: 7
    padding: 2
    minimumSize: Math.min(1, 16 / Math.max(1, height))
    background: null
    contentItem: Rectangle {
        implicitWidth: 3
        radius: width / 2
        color: root.theme.semantic.content.secondary
        opacity: root.active || root.hovered ? 0.85 : 0.38
    }
}
