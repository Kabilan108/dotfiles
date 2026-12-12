import QtQuick
import "../../../ui" as Ui

Ui.ShellBarCluster {
    id: root

    required property var context
    required property var service
    required property string outputId

    readonly property bool quiet: service ? service.quietActive : false
    readonly property int heldCount: service ? service.heldCount : 0

    theme: context.theme
    iconName: quiet ? "moon" : "notifications"
    label: service ? service.heldBadgeText : ""
    contentColor: quiet ? theme.semantic.status.warning : hovered || pressed ? theme.component.bar.clusterActiveText :
                                                                               theme.component.bar.clusterText
    accessibleName: !quiet ? "Notifications on. Activate to turn on quiet mode" : heldCount === 0
                             ? "Quiet mode on. Activate to turn it off" : "Quiet mode on, " + String(
                                   heldCount) + " held. Activate to turn it off and show them"
    tooltipText: !quiet ? "Silence notifications" : heldCount === 0 ? "Allow notifications" :
                                                                      "Allow notifications · "
                                                                      + String(heldCount) + " held"
    onClicked: if (service)
                   service.toggleQuietFrom(root.outputId)
}
