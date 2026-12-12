import QtQuick
import "../../../ui" as Ui
import "Recording.js" as Recording

Ui.ShellAction {
    id: control

    required property var theme
    property string iconName: ""
    property real iconSize: theme.metrics.iconSmall
    property string surface: "ghost"
    property color iconColor: theme.semantic.content.primary

    signal clicked

    implicitWidth: surface === "filled" ? theme.metrics.spaceUnit * 8 + 2 : theme.metrics.spaceUnit
                                          * 8
    implicitHeight: implicitWidth
    accessibleFallback: iconName.replace(/-/g, " ")
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName
    onActivated: clicked()

    Rectangle {
        anchors.fill: parent
        radius: control.surface === "round" ? width / 2 : control.theme.metrics.radiusMedium
        color: Recording.tint(control.theme.semantic.content.primary, Recording.surfaceAlpha(
                                  control.surface, control.hovered && control.canActivate,
                                  control.pressed && control.canActivate))
        opacity: control.enabled ? 1 : 0.6
        border.width: control.focusVisible ? 1 : 0
        border.color: control.theme.semantic.outline.focus
    }

    Ui.ShellBusyIndicator {
        visible: control.busy
        anchors.centerIn: parent
        theme: control.theme
        pixelSize: Math.min(control.iconSize, control.theme.metrics.iconSmall)
        color: control.iconColor
    }

    Ui.ShellIcon {
        visible: !control.busy
        anchors.centerIn: parent
        theme: control.theme
        name: control.iconName !== "" ? control.iconName : "circle"
        pixelSize: control.iconSize
        color: control.enabled ? control.iconColor : control.theme.semantic.content.disabled
    }
}
