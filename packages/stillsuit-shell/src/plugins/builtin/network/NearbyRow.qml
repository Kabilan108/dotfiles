import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

Ui.ShellAction {
    id: root

    required property var theme
    property string iconName: "wifi"
    property string label: ""
    property string tip: ""
    property string tipIconName: ""
    property bool working: false
    property bool picked: false
    property bool reducedMotion: false

    accessibleFallback: label + (tip !== "" ? ", " + tip : "")
    implicitHeight: theme.metrics.rowHeight

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: root.theme.metrics.radiusMedium
        color: root.picked ? root.theme.semantic.surface.selected :
                             root.theme.semantic.surface.hover

        opacity: root.picked ? 0.7 : root.pressed ? 0.9 : root.hovered || root.focusVisible ? 0.5 :
                                                                                              0

    }

    RowLayout {
        anchors {
            fill: parent
            leftMargin: 11
            rightMargin: 11
        }
        spacing: 13

        Ui.ShellIcon {
            theme: root.theme
            name: root.iconName
            role: root.enabled ? "secondary" : "disabled"
            sizeRole: "small"
        }

        Ui.ShellText {
            Layout.fillWidth: true
            theme: root.theme
            text: root.label
            sizeRole: "label"
            role: root.enabled ? "primary" : "disabled"
            elide: Text.ElideRight
        }

        Ui.ShellActivitySweep {
            visible: root.working
            theme: root.theme
            reducedMotion: root.reducedMotion
        }

        Ui.ShellText {
            visible: !root.working && root.tip !== ""
            theme: root.theme
            text: root.tip
            sizeRole: "caption"
            role: "secondary"
        }

        Ui.ShellIcon {
            visible: !root.working && root.tipIconName !== ""
            theme: root.theme
            name: root.tipIconName
            role: root.picked ? "accent" : "secondary"
            pixelSize: 14
        }
    }
}
