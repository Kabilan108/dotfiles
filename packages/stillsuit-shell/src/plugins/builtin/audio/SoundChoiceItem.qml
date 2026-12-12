import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "Sound.js" as Sound

Ui.ShellAction {
    id: control

    required property var theme
    property string iconName: "speaker"
    property string label: ""
    property string tip: ""
    property bool picked: false

    signal clicked

    implicitHeight: theme.metrics.spaceUnit * 10 - 1
    accessibleFallback: label
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName
    Accessible.checked: picked
    onActivated: clicked()

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: control.theme.metrics.radiusMedium
        color: control.picked ? Sound.tint(control.theme.semantic.content.primary,
                                           Sound.pickedAlpha) : control.hovered
                                && control.canActivate ? Sound.tint(
                                                             control.theme.semantic.content.primary,
                                                             Sound.hoverAlpha) : "transparent"
        border.width: control.focusVisible ? 1 : 0
        border.color: control.theme.semantic.outline.focus
    }

    RowLayout {
        anchors {
            fill: parent
            leftMargin: control.theme.metrics.spaceUnit * 3 - 1
            rightMargin: control.theme.metrics.spaceUnit * 3 - 1
        }
        spacing: control.theme.metrics.spaceUnit * 3
        opacity: control.enabled ? 1 : 0.65

        Ui.ShellIcon {
            theme: control.theme
            name: control.iconName
            pixelSize: control.theme.metrics.iconMedium
            color: control.theme.semantic.content.primary
        }

        Ui.ShellText {
            Layout.fillWidth: true
            theme: control.theme
            text: control.label
            elide: Text.ElideRight
            color: control.theme.semantic.content.primary
        }

        Ui.ShellText {
            visible: control.tip !== ""
            theme: control.theme
            text: control.tip
            sizeRole: "caption"
            role: "secondary"
        }

        Ui.ShellIcon {
            visible: control.picked
            theme: control.theme
            name: "check"
            pixelSize: control.theme.metrics.iconSmall + 1
            color: control.theme.semantic.accent.primary
        }
    }
}
