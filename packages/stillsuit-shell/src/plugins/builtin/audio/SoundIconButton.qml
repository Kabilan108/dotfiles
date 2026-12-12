import QtQuick
import "../../../ui" as Ui
import "Sound.js" as Sound

Ui.ShellAction {
    id: control

    required property var theme
    property string iconName: ""
    property real iconSize: theme.metrics.iconMedium
    property color iconColor: theme.semantic.content.primary
    property bool silent: false
    property bool lit: false
    property string badge: ""

    signal clicked

    implicitWidth: theme.metrics.spaceUnit * 8
    implicitHeight: theme.metrics.spaceUnit * 8
    accessibleFallback: iconName.replace(/-/g, " ")
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName
    Accessible.checked: lit
    onActivated: clicked()

    Rectangle {
        anchors.fill: parent
        radius: control.theme.metrics.radiusMedium
        color: control.pressed ? Sound.tint(control.theme.semantic.content.primary,
                                            Sound.pressedAlpha) : control.hovered ? Sound.tint(
                                                                                        control.theme.semantic.content.primary,
                                                                                        Sound.hoverAlpha) :
                                                                                    "transparent"
        border.width: control.focusVisible ? 1 : 0
        border.color: control.theme.semantic.outline.focus
    }

    Ui.ShellIcon {
        id: glyph

        anchors.centerIn: parent
        theme: control.theme
        name: control.iconName
        pixelSize: control.iconSize
        color: !control.enabled ? control.theme.semantic.content.disabled : control.silent
                                  ? control.theme.semantic.status.danger : control.lit
                                    ? control.theme.semantic.accent.primary : control.iconColor
    }

    Ui.ShellText {
        visible: control.badge !== ""
        anchors {
            left: glyph.right
            bottom: glyph.bottom
            leftMargin: -control.theme.metrics.spaceUnit
            bottomMargin: -control.theme.metrics.spaceUnit
        }
        theme: control.theme
        text: control.badge
        sizeRole: "caption"
        color: glyph.color
        font.weight: control.theme.typography.weightBold
    }
}
