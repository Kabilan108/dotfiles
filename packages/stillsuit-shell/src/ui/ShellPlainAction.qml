import QtQuick

ShellAction {
    id: root

    required property var theme
    property string label: ""
    property string iconName: ""
    property string role: "accent"
    property bool trailingIcon: false

    accessibleFallback: label
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName
    implicitWidth: content.implicitWidth + theme.metrics.spaceUnit * 4
    implicitHeight: 29

    Rectangle {
        anchors.fill: parent
        radius: root.theme.metrics.radiusSmall
        color: root.theme.semantic.surface.hover
        opacity: root.focusVisible ? 1 : root.pressed ? 0.9 : root.hovered ? 0.55 : 0
        border.width: root.focusVisible ? 1 : 0
        border.color: root.theme.semantic.outline.focus
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: 7
        layoutDirection: root.trailingIcon ? Qt.RightToLeft : Qt.LeftToRight

        ShellIcon {
            visible: root.iconName !== ""
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            name: root.iconName !== "" ? root.iconName : "circle"
            role: root.enabled ? root.role : "disabled"
            pixelSize: 14
        }

        ShellText {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            text: root.label
            textFormat: Text.PlainText
            sizeRole: "caption"
            role: root.enabled ? root.role : "disabled"
            font.weight: root.theme.typography.weightMedium
        }
    }
}
