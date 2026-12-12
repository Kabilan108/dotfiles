import QtQuick
import "../../../ui" as Ui

Ui.ShellBarCluster {
    id: root

    required property var context
    required property var service
    required property string outputId

    theme: context.theme
    iconName: "bluetooth"
    tooltipText: service && service.enabled ? service.connectedDevices.map(device
                                                                           => service.deviceName(
                                                                                  device)).join(
                                                  ", ") : ""
    label: service && service.connectedDevices.length > 1 ? String(service.connectedDevices.length) :
                                                            ""

    selected: context.panels && context.panels.selectedId === "stillsuit.bluetooth"
              && context.panels.selectedOutputId === outputId
    busy: Boolean(service && service.operation !== "idle")
    contentColor: !service || !service.available || !service.enabled ? theme.semantic.content.muted :
                                                                       selected || hovered
                                                                       || pressed
                                                                       ? theme.component.bar.clusterActiveText :
                                                                         theme.component.bar.clusterText
    accessibleName: !service || !service.available ? "Bluetooth unavailable" : !service.enabled
                                                     ? "Bluetooth disabled" :
                                                       service.connectedDevices.length === 1
                                                       ? "Bluetooth connected to "
                                                         + service.deviceName(
                                                             service.connectedDevices[0]) :
                                                         service.connectedDevices.length > 1
                                                         ? service.connectedDevices.length
                                                           + " Bluetooth devices connected" :
                                                           "Bluetooth enabled, no device connected"
    onClicked: context.actions.surfaceToggle("stillsuit.bluetooth", JSON.stringify({
                                                                                       outputId: root.outputId
                                                                                   }))
}
