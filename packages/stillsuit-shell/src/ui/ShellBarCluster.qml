// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts

ShellAction {
    id: root
    required property var theme
    property string iconName: "settings"
    property url iconSource: ""
    property string secondaryIconName: ""
    property url secondaryIconSource: ""
    property string badgeIconName: ""
    property string label: ""
    property string secondaryLabel: ""
    property bool selected: false
    property bool reducedMotion: false
    property string tooltipText: effectiveAccessibleName
    property color contentColor: selected || hovered || pressed
                                 ? theme.component.bar.clusterActiveText :
                                   theme.component.bar.clusterText
    signal clicked
    accessibleFallback: label !== "" ? label : iconName.replace(/-/g, " ")
    implicitWidth: clusterRow.implicitWidth + 20
    implicitHeight: theme.metrics.barHeight
    onActivated: clicked()

    property alias dividerAfter: key.dividerAfter
    ShellBarKey {
        id: key
        theme: root.theme
        selected: root.selected
        pressed: root.pressed
        hovered: root.hovered
    }
    RowLayout {
        id: clusterRow
        anchors.centerIn: parent
        spacing: 6
        opacity: root.enabled ? 1 : 0.6
        ShellBusyIndicator {
            visible: root.busy
            theme: root.theme
            reducedMotion: root.reducedMotion
            sizeRole: "small"
            color: root.contentColor
        }
        ShellIcon {
            visible: !root.busy
            theme: root.theme
            source: root.iconSource
            name: root.iconName
            sizeRole: "small"
            color: root.contentColor
            Layout.preferredWidth: root.theme.metrics.iconSmall
            Layout.preferredHeight: root.theme.metrics.iconSmall
            ShellIcon {
                visible: root.badgeIconName !== ""
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: -4
                anchors.bottomMargin: -3
                theme: root.theme
                name: root.badgeIconName
                sizeRole: "small"
                scale: 0.56
                color: root.contentColor
            }
        }
        ShellText {
            visible: root.label !== ""
            theme: root.theme
            text: root.label
            sizeRole: "caption"
            font.weight: root.theme.typography.weightMedium
            font.features: ({
                                "tnum": 1
                            })
            color: root.contentColor
        }
        ShellIcon {
            visible: root.secondaryIconName !== "" || String(root.secondaryIconSource) !== ""
            Layout.leftMargin: 3
            Layout.preferredWidth: root.theme.metrics.iconSmall
            Layout.preferredHeight: root.theme.metrics.iconSmall
            theme: root.theme
            name: root.secondaryIconName !== "" ? root.secondaryIconName : "circle"
            source: root.secondaryIconSource
            sizeRole: "small"
            color: root.contentColor
        }
        ShellText {
            visible: root.secondaryLabel !== ""
            theme: root.theme
            text: root.secondaryLabel
            sizeRole: "caption"
            font.weight: root.theme.typography.weightMedium
            font.features: ({
                                "tnum": 1
                            })
            color: root.contentColor
        }
    }
}
