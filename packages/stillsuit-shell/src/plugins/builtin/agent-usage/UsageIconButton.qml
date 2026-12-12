import QtQuick
import "../../../ui" as Ui
import "Usage.js" as Usage

Ui.ShellAction {
    id: control

    required property var theme
    property string iconName: "refresh"
    property real iconSize: theme.metrics.spaceUnit * 4 - 1
    property color tone: theme.semantic.content.secondary

    implicitWidth: theme.metrics.spaceUnit * 7 + 1
    implicitHeight: theme.metrics.spaceUnit * 7 + 1
    accessibleFallback: iconName.replace(/-/g, " ")
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName

    Rectangle {
        anchors.fill: parent
        radius: control.theme.metrics.radiusSmall + 2
        color: Usage.tint(control.theme.semantic.content.primary, control.pressed ? 0.12 :
                                                                                    control.hovered
                                                                                    && control.canActivate
                                                                                    ? 0.08 : 0)
        border.width: control.focusVisible ? 1 : 0
        border.color: control.theme.semantic.outline.focus
    }

    Ui.ShellIcon {
        anchors.centerIn: parent
        theme: control.theme
        name: control.iconName
        pixelSize: control.iconSize
        color: !control.canActivate ? control.theme.semantic.content.disabled : control.hovered
                                      && control.tone === control.theme.semantic.content.secondary
                                      ? control.theme.semantic.content.primary : control.tone
    }
}
