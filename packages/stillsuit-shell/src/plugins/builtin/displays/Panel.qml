pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Stillsuit.Ui as Ui

Item {
    id: root
    readonly property bool hostedPanel: true
    readonly property bool centered: true
    readonly property bool keepOnOutputFocusChange: true
    required property var context
    required property var service
    required property var screen
    required property string outputId
    readonly property var theme: context.theme
    readonly property real space: theme.metrics.spaceUnit
    property string selectedName: ""
    readonly property var selected: {
        const explicit = service.outputs.find(o => o.name === selectedName)
        const activeExternal = service.externals.find(o => o.enabled)
        return explicit ?? activeExternal ?? service.primaryOutput
    }
    readonly property var inactive: service.outputs.filter(o => !o.enabled)
    readonly property var peer: service.outputs.find(o => o.enabled && o.name !== selected?.name)
                                ?? service.outputs.find(o => o.name !== selected?.name)
    readonly property var external: selected?.primary ? peer : selected
    readonly property string sideForExtend: ["left", "right", "above", "below"].includes(external
                                                                                         ?.side) ? external.side :
                                                                                                   "above"
    readonly property bool paired: !!selected?.enabled && !!peer?.enabled
    readonly property bool mirrored: service.mirrorState.active && service.mirrorState.target
                                     === external?.name
    readonly property bool extended: paired && !mirrored
    readonly property string side: {
        if (!extended)
            return ""
        if (selected.x >= peer.x + peer.width)
            return "right"
        if (selected.x + selected.width <= peer.x)
            return "left"
        if (selected.y >= peer.y + peer.height)
            return "below"
        if (selected.y + selected.height <= peer.y)
            return "above"
        return ""
    }
    implicitWidth: theme.metrics.panelWidth
    implicitHeight: content.implicitHeight + 2 * theme.metrics.panelPadding
    visible: false

    function open(payloadJson) {
        selectedName = ""
        service.refresh()
    }
    function close() {
    }
    function shortName(output) {
        if (!output)
            return ""
        return /^(eDP|LVDS|DSI)/.test(output.name) ? "Laptop" : output.name
    }
    function useOnly() {
        if (selected.primary)
            service.laptopOnly()
        else
            service.only(selected.name)
    }

    Ui.ShellPlate {
        anchors.fill: parent
        theme: root.theme
        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: root.theme.metrics.panelPadding
            spacing: root.space * 3
            Ui.ShellPanelHeader {
                Layout.fillWidth: true
                theme: root.theme
                title: "Display layout"
                subtitle: root.service.loaded ? root.service.summary() : ""
                Ui.ShellBusyIndicator {
                    theme: root.theme
                    visible: root.service.acting || root.service.refreshing
                }
            }
            ArrangementPreview {
                objectName: "displays-map"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(root.space * 36, width * bounds.height
                                                 / bounds.width + root.space * 4)
                theme: root.theme
                outputs: root.service.outputs
                mirrorTarget: root.service.mirrorState.target
                selectedName: root.selected?.name ?? ""
                onSelected: name => root.selectedName = name
                visible: root.service.hasExternal
            }
            RowLayout {
                visible: root.service.hasExternal && root.inactive.length > 0
                spacing: root.space * 2
                Ui.ShellText {
                    theme: root.theme
                    role: "secondary"
                    text: "Off"
                }
                Repeater {
                    model: root.inactive
                    delegate: Ui.ShellButton {
                        required property var modelData
                        theme: root.theme
                        compact: true
                        label: root.shortName(modelData)
                        active: modelData.name === root.selected?.name
                        onClicked: root.selectedName = modelData.name
                    }
                }
            }
            Ui.ShellText {
                Layout.fillWidth: true
                theme: root.theme
                wrapMode: Text.Wrap
                visible: !!root.service.lastError || !root.service.hasExternal
                role: root.service.lastError ? "danger" : "secondary"
                text: root.service.lastError || (!root.service.available
                                                 ? "Display helper is not configured" :
                                                   root.service.loaded
                                                   ? "No external display connected" :
                                                     "Reading displays…")
            }
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.service.hasExternal
                spacing: root.space * 2
                RowLayout {
                    Layout.fillWidth: true
                    Ui.ShellText {
                        Layout.fillWidth: true
                        theme: root.theme
                        sizeRole: "label"
                        elide: Text.ElideRight
                        text: root.shortName(root.selected) === "Laptop" ? "Laptop" : (root.selected
                                                                                       ?.label
                                                                                       ?? "").replace(
                                                                               /^PNP\(([^)]+)\)/,
                                                                               "$1")
                    }
                    Ui.ShellText {
                        theme: root.theme
                        role: "secondary"
                        sizeRole: "caption"
                        text: root.selected?.resolution?.replace("x", " × ") || "Off"
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.space * 1.5
                    Ui.ShellButton {
                        Layout.fillWidth: true
                        theme: root.theme
                        label: "Extend"
                        active: root.extended
                        interactive: !root.service.acting && !active
                        onClicked: root.service.extend(root.external.name, root.sideForExtend)
                    }
                    Ui.ShellButton {
                        Layout.fillWidth: true
                        theme: root.theme
                        label: root.service.primaryOutput?.enabled ? "Mirror" : "Mirror "
                                                                     + root.shortName(
                                                                         root.service.primaryOutput)
                        active: root.mirrored
                        interactive: !root.service.acting && !active
                        onClicked: root.service.mirror(root.external.name)
                    }
                    Ui.ShellButton {
                        objectName: "displays-only"
                        Layout.fillWidth: true
                        theme: root.theme
                        label: root.shortName(root.selected) === "Laptop" ? "Laptop only" :
                                                                            "Use only "
                                                                            + root.shortName(
                                                                                root.selected)
                        active: !!root.selected?.enabled && !root.peer?.enabled
                        interactive: !root.service.acting && !active
                        onClicked: root.useOnly()
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.extended
                spacing: root.space * 2
                Ui.ShellText {
                    theme: root.theme
                    role: "secondary"
                    sizeRole: "caption"
                    text: "Position " + root.shortName(root.selected) + " relative to "
                          + root.shortName(root.peer)
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.space * 1.5
                    uniformCellSizes: true
                    Repeater {
                        model: ["left", "above", "below", "right"]
                        delegate: Ui.ShellButton {
                            required property string modelData
                            objectName: "displays-move-" + modelData
                            Layout.fillWidth: true
                            theme: root.theme
                            compact: true
                            label: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                            active: root.side === modelData
                            interactive: !root.service.acting && !active
                            onClicked: root.service.move(root.selected.name, root.peer.name,
                                                         modelData)
                        }
                    }
                }
            }
        }
    }
}
