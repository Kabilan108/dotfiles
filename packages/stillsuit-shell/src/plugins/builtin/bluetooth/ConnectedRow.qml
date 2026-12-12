import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

Ui.ShellAction {
    id: root

    required property var theme
    property string iconName: "bluetooth"
    property string label: ""
    property string detail: ""
    property string detailRole: "secondary"
    property int batteryPercent: -1
    property bool open: false
    property bool working: false
    property bool reducedMotion: false

    readonly property string batteryIcon: batteryPercent >= 95 ? "battery-level-full" :
                                                                 "battery-level-" + Math.max(0,
                                                                                             Math.min(6,
                                                                                                      Math.floor(
                                                                                                          batteryPercent
                                                                                                          * 7 / 100)))

    accessibleFallback: label + (detail !== "" ? ", " + detail : "") + (batteryPercent >= 0 ? ", "
                                                                                              + batteryPercent
                                                                                              + "% battery" :
                                                                                              "")
    Accessible.role: Accessible.Button
    Accessible.name: effectiveAccessibleName
    implicitHeight: 51

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: root.theme.metrics.radiusMedium + 3
        color: root.theme.semantic.surface.hover
        opacity: root.pressed ? 0.8 : root.hovered || root.focusVisible ? 0.45 : root.open ? 0.3 : 0
    }

    RowLayout {
        anchors {
            fill: parent
            leftMargin: 6
            rightMargin: 9
        }
        spacing: 12

        Item {
            implicitWidth: 36
            implicitHeight: 36

            Ui.ShellIcon {
                anchors.centerIn: parent
                theme: root.theme
                name: root.iconName
                role: "primary"
                pixelSize: 23
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Ui.ShellText {
                Layout.fillWidth: true
                theme: root.theme
                text: root.label
                sizeRole: "label"
                font.weight: root.theme.typography.weightMedium
                elide: Text.ElideRight
            }

            Ui.ShellText {
                Layout.fillWidth: true
                visible: root.detail !== ""
                theme: root.theme
                text: root.detail
                sizeRole: "caption"
                role: root.detailRole
                elide: Text.ElideRight
            }
        }

        Ui.ShellActivitySweep {
            visible: root.working
            theme: root.theme
            reducedMotion: root.reducedMotion
        }

        Row {
            visible: !root.working && root.batteryPercent >= 0
            spacing: 5

            Ui.ShellIcon {
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                name: root.batteryIcon
                role: root.batteryPercent <= 15 ? "warning" : "secondary"
                pixelSize: 15
            }

            Ui.ShellText {
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                text: root.batteryPercent + "%"
                sizeRole: "caption"
                role: "secondary"
                font.features: ({
                                    "tnum": 1
                                })
            }
        }

        Ui.ShellIcon {
            theme: root.theme
            name: root.open ? "chevron-down" : "chevron-right"
            role: "secondary"
            pixelSize: 14
        }
    }
}
