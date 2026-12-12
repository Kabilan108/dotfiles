import QtQuick
import Stillsuit.Ui as Ui

Ui.ShellAction {
    id: root

    required property var context
    required property var service
    required property string outputId

    readonly property var theme: context.theme
    readonly property string panelId: "stillsuit.dev-checkouts"
    readonly property bool failing: service.lastError !== "" || !service.available
    readonly property url brandSource: Ui.IconCache.mobergLogo ?? ""
    readonly property string iconName: "branch"
    readonly property string label: service.loaded && !failing && service.runningCount > 0 ? String(
                                                                                                 service.runningCount) :
                                                                                             ""
    readonly property bool selected: !!context.panels && context.panels.selectedId === panelId
                                     && context.panels.selectedOutputId === outputId
    readonly property color contentColor: failing ? theme.semantic.status.danger :
                                                    service.runningCount === 0 && !selected
                                                    ? theme.semantic.content.muted : selected
                                                      || hovered || pressed
                                                      ? theme.component.bar.clusterActiveText :
                                                        theme.component.bar.clusterText
    readonly property int horizontalPadding: Math.round(theme.metrics.spaceUnit * 2.5)
    property string tooltipText: !service.available ? "Dev checkouts: status helper not configured" :
                                                      service.lastError !== "" ? "Dev checkouts: "
                                                                                 + service.lastError :
                                                                                 service.runningCount
                                                                                 + " of "
                                                                                 + service.checkouts.length
                                                                                 + " checkouts running"

    accessibleName: "Dev checkouts, " + service.runningCount + " running"
    implicitWidth: content.implicitWidth + horizontalPadding * 2
    implicitHeight: theme.metrics.barHeight
    onActivated: context.actions.surfaceToggle(panelId, JSON.stringify({
                                                                           outputId: root.outputId
                                                                       }))

    Ui.ShellBarKey {
        theme: root.theme
        selected: root.selected
        pressed: root.pressed
        hovered: root.hovered
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: Math.round(root.theme.metrics.spaceUnit * 1.25)

        Ui.ShellIcon {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            source: root.brandSource
            visible: String(root.brandSource) !== ""
            name: "circle"
            pixelSize: root.theme.metrics.iconSmall
            accessibleName: "Moberg"
        }

        Ui.ShellIcon {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            name: root.iconName
            pixelSize: root.theme.metrics.iconSmall
            color: root.contentColor
        }

        Ui.ShellText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.label !== ""
            theme: root.theme
            text: root.label
            sizeRole: "caption"
            color: root.contentColor
            font.weight: root.theme.typography.weightMedium
            font.features: ({
                                "tnum": 1
                            })
        }

        Ui.ShellIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.failing
            theme: root.theme
            name: "warning"
            pixelSize: root.theme.metrics.iconSmall
            color: root.contentColor
        }
    }
}
