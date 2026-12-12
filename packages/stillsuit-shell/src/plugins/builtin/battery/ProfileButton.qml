import QtQuick
import "../../../ui" as Ui
import "Power.js" as Power

Ui.ShellAction {
    id: control

    required property var theme
    required property string profile
    property bool active: false
    property real cornerRadius: theme.metrics.radiusMedium
    readonly property color ink: !enabled ? theme.semantic.content.disabled : active || (hovered
                                                                                         && canActivate)
                                            ? theme.semantic.content.primary :
                                              theme.semantic.content.secondary

    signal moveRequested(int step)

    implicitHeight: theme.metrics.spaceUnit * 9 + 2
    activeFocusOnTab: enabled
    accessibleName: "Use " + Power.profileLabel(profile) + " power profile"
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName
    Accessible.checkable: true
    Accessible.checked: active
    Accessible.focusable: true
    Accessible.onPressAction: trigger()
    Keys.onLeftPressed: moveRequested(-1)
    Keys.onRightPressed: moveRequested(1)

    Rectangle {
        anchors.fill: parent
        radius: control.cornerRadius
        color: control.active ? Power.alpha(control.theme.semantic.content.primary, 0.08) :
                                control.pressed && control.canActivate ? Power.alpha(
                                                                             control.theme.semantic.content.primary,
                                                                             0.1) : control.hovered
                                                                         && control.canActivate
                                                                         ? Power.alpha(
                                                                               control.theme.semantic.content.primary,
                                                                               0.055) : "transparent"
        border.width: control.focusVisible || control.active ? 1 : 0
        border.color: control.focusVisible ? control.theme.semantic.outline.focus : Power.alpha(
                                                 control.theme.semantic.content.primary, 0.07)
    }

    Row {
        anchors.centerIn: parent
        spacing: 6

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 15
            height: 15

            Ui.ShellIcon {
                anchors.fill: parent
                visible: !control.busy
                theme: control.theme
                name: Power.profileIcon(control.profile)
                pixelSize: 15
                color: control.ink
            }

            Ui.ShellBusyIndicator {
                objectName: "battery-profile-busy"
                anchors.fill: parent
                visible: control.busy
                theme: control.theme
                pixelSize: 15
                color: control.ink
            }
        }

        Ui.ShellText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(0, control.width - 10 - 21))
            theme: control.theme
            text: Power.profileLabel(control.profile)
            elide: Text.ElideRight
            color: control.ink
            font.pixelSize: control.theme.typography.captionSize
            font.weight: control.theme.typography.weightMedium
        }
    }
}
