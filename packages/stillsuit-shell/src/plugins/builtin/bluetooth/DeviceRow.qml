import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

Ui.ShellAction {
    id: root

    required property var theme
    property string iconName: "bluetooth"
    property string label: ""
    property string tip: ""
    property string tipRole: "secondary"
    property bool working: false
    property bool reducedMotion: false
    property string moreName: ""
    property bool moreOpen: false

    signal moreActivated

    accessibleFallback: label + (tip !== "" ? ", " + tip : "")
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName
    implicitHeight: theme.metrics.rowHeight

    Rectangle {
        id: highlight

        anchors.fill: parent
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: root.theme.metrics.radiusMedium
        color: root.theme.semantic.surface.hover
        opacity: root.pressed ? 0.9 : root.hovered || root.focusVisible ? 0.5 : root.moreOpen
                                                                          ? 0.35 : 0
    }

    RowLayout {
        anchors {
            fill: parent
            leftMargin: 11
            rightMargin: root.moreName !== "" ? 4 : 11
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
            role: root.tipRole
        }

        Ui.ShellAction {
            id: more

            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            visible: root.moreName !== ""
            interactive: root.moreName !== "" && root.interactive
            accessibleName: root.moreName
            Accessible.role: Accessible.Button
            Accessible.name: effectiveAccessibleName
            onActivated: root.moreActivated()

            Rectangle {
                anchors.fill: parent
                radius: root.theme.metrics.radiusSmall
                color: root.theme.semantic.surface.hover
                opacity: more.pressed ? 0.9 : more.hovered || more.focusVisible ? 0.6 : 0
            }

            Ui.ShellIcon {
                anchors.centerIn: parent
                theme: root.theme
                name: "more"
                role: more.canActivate ? "secondary" : "disabled"
                pixelSize: 15
            }
        }
    }
}
