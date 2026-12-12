import QtQuick

ShellAction {
    id: root

    required property var theme
    property string label: ""
    property string iconName: ""
    property bool primary: false
    property bool destructive: false

    readonly property string contentRole: root.primary ? "on-accent" : root.destructive ? "danger" :
                                                                                          "primary"

    accessibleFallback: label
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName
    implicitWidth: content.implicitWidth + theme.metrics.spaceUnit * 7
    implicitHeight: theme.metrics.spaceUnit * 8 + 2

    Rectangle {
        anchors.fill: parent
        radius: root.theme.metrics.radiusMedium
        color: root.primary ? root.pressed ? root.theme.semantic.accent.pressed : root.hovered
                                             ? root.theme.semantic.accent.hover :
                                               root.theme.semantic.accent.primary :
                                               root.destructive
                                               ? root.theme.semantic.surface.danger : root.pressed
                                                 ? root.theme.semantic.surface.pressed :
                                                   root.hovered ? root.theme.semantic.surface.hover :
                                                                  root.theme.component.control.background
        opacity: root.enabled && root.interactive ? 1 : 0.6
        border.width: root.focusVisible ? 1 : 0
        border.color: root.theme.semantic.outline.focus
    }

    Rectangle {
        anchors.fill: parent
        visible: root.destructive
        radius: root.theme.metrics.radiusMedium
        color: root.theme.semantic.surface.hover
        opacity: root.pressed ? 0.6 : root.hovered ? 0.35 : 0
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: 8

        ShellBusyIndicator {
            visible: root.busy
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            role: root.contentRole
            pixelSize: 15
        }

        ShellIcon {
            visible: !root.busy && root.iconName !== ""
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            name: root.iconName !== "" ? root.iconName : "circle"
            role: root.contentRole
            pixelSize: 15
        }

        ShellText {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            text: root.label
            role: root.contentRole
            font.weight: root.theme.typography.weightMedium
        }
    }
}
