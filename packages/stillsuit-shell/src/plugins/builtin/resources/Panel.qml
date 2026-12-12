pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Stillsuit.Ui as Ui

Item {
    id: root

    required property var context
    required property var service
    required property var screen
    required property string outputId
    readonly property bool hostedPanel: true
    readonly property var theme: context.theme
    readonly property bool reducedMotion: Boolean(context.settings && context.settings.values
                                                  && context.settings.values.reducedMotion)
    property bool opened: false
    property bool remoteLeads: false
    readonly property var hostOrder: !service.remoteAvailable ? ["local"] : remoteLeads ? ["remote",
                                                                                           "local"] :
                                                                                          ["local", "remote"]

    implicitWidth: theme.metrics.panelWidth
    implicitHeight: scroller.implicitHeight
    visible: false

    function open(payloadJson) {
        remoteLeads = service.remoteLeads()
        opened = true
        service.setPanelOpen(outputId, true)
    }

    function close() {
        opened = false
        service.setPanelOpen(outputId, false)
    }

    Component.onDestruction: {
        if (opened && service && typeof service.setPanelOpen === "function")
            service.setPanelOpen(outputId, false)
    }

    MouseArea {
        anchors.fill: parent
        onClicked: function (mouse) {
            mouse.accepted = true
        }
    }

    Ui.ShellScrollArea {
        id: scroller

        width: parent.width
        theme: root.theme
        clip: interactive
        maximumHeight: Math.max(240, (root.screen ? root.screen.height : 900)
                                - root.theme.metrics.barHeight - 26)
        contentHeight: plates.implicitHeight

        Column {
            id: plates

            objectName: "resources-plates"
            width: scroller.width
            spacing: 10

            Repeater {
                model: root.hostOrder

                Ui.ShellPlate {
                    id: plate

                    required property string modelData
                    required property int index
                    readonly property bool remote: modelData === "remote"

                    objectName: "resources-plate-" + modelData
                    width: plates.width
                    height: card.implicitHeight + 11 + (card.disconnected ? 11 : 15)
                    theme: root.theme
                    companion: index > 0

                    HostCard {
                        id: card

                        objectName: "resources-host-" + plate.modelData
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            leftMargin: 20
                            rightMargin: 20
                            topMargin: 11
                        }
                        theme: root.theme
                        service: root.service
                        reducedMotion: root.reducedMotion
                        remote: plate.remote
                        hostName: plate.remote ? root.service.remoteName : root.service.localName
                        snapshot: plate.remote ? root.service.remoteSnapshot :
                                                 root.service.localSnapshot
                        refreshing: plate.remote ? root.service.remoteRefreshing :
                                                   root.service.localRefreshing
                        errorMessage: plate.remote ? root.service.remoteError :
                                                     root.service.localError
                        updatedAt: plate.remote ? root.service.remoteUpdatedAt :
                                                  root.service.localUpdatedAt
                    }
                }
            }
        }
    }
}
