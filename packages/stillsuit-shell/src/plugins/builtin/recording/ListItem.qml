import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "Recording.js" as Recording

Ui.ShellAction {
    id: control

    required property var theme
    property string iconName: ""
    property string label: ""
    property string tip: ""
    property string trailingIconName: ""
    property bool picked: false
    default property alias trailing: trailingRow.data

    signal clicked

    implicitHeight: theme.metrics.rowHeight
    accessibleFallback: label
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName
    onActivated: clicked()

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: control.theme.metrics.radiusMedium
        color: Recording.tint(control.theme.semantic.content.primary, control.picked
                              ? Recording.pickedAlpha : Recording.surfaceAlpha("ghost",
                                                                               control.hovered
                                                                               && control.canActivate,
                                                                               control.pressed
                                                                               && control.canActivate))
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
            visible: control.iconName !== ""
            theme: control.theme
            name: control.iconName !== "" ? control.iconName : "circle"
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

        Ui.ShellBusyIndicator {
            visible: control.busy
            theme: control.theme
            pixelSize: control.theme.metrics.iconSmall - 1
        }

        Ui.ShellText {
            visible: control.tip !== ""
            theme: control.theme
            text: control.tip
            sizeRole: "caption"
            role: "secondary"
            font.features: {
                "tnum": 1
            }
        }

        RowLayout {
            id: trailingRow

            visible: children.length > 0
            spacing: control.theme.metrics.spaceUnit * 2
        }

        Ui.ShellIcon {
            visible: control.trailingIconName !== ""
            theme: control.theme
            name: control.trailingIconName !== "" ? control.trailingIconName : "circle"
            pixelSize: control.theme.metrics.iconSmall - 1
            color: control.trailingIconName === "check" ? control.theme.semantic.accent.primary :
                                                          control.theme.semantic.content.secondary
        }
    }
}
