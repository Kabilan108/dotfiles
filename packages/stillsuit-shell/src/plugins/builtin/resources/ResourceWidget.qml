import QtQuick
import Stillsuit.Ui as Ui

Ui.ShellBarCluster {
    id: root

    required property var context
    required property var service
    required property string outputId

    readonly property string panelId: "stillsuit.resources"
    readonly property string pressureBand: service && typeof service.usageBand === "function"
                                           ? String(service.usageBand(service.cpuPercent) || "") :
                                             ""

    theme: context.theme
    dividerAfter: true
    iconName: "cpu"
    label: _percent(service ? service.cpuPercent : null)
    contentColor: pressureBand !== "" && pressureBand !== "normal"
                  && context.theme.semantic.intensity[pressureBand] !== undefined
                  ? context.theme.semantic.intensity[pressureBand] : selected || hovered || pressed
                    ? context.theme.component.bar.clusterActiveText :
                      context.theme.component.bar.clusterText
    tooltipText: ""
    accessibleName: "CPU " + _percent(service ? service.cpuPercent : null) + ", memory " + _percent(service
                                                                                                    ? service.memoryPercent :
                                                                                                      null)
    selected: context.panels && context.panels.selectedId === panelId
              && context.panels.selectedOutputId === outputId
    onClicked: context.actions.surfaceToggle(panelId, JSON.stringify({
                                                                         outputId: root.outputId
                                                                     }))

    HoverHandler {
        onHoveredChanged: {
            if (root.service && typeof root.service.setHovered === "function")
                root.service.setHovered(root.outputId, hovered)
        }
    }

    Component.onDestruction: {
        if (service && typeof service.setHovered === "function")
            service.setHovered(outputId, false)
    }

    ResourceTooltip {
        theme: root.context.theme
        service: root.service
        target: root
        showing: root.service && root.service.tooltipOutputId === root.outputId && !root.selected
    }

    function _percent(value) {
        if (value === undefined || value === null || value === "")
            return "--"
        return Math.round(Number(value)) + "%"
    }
}
