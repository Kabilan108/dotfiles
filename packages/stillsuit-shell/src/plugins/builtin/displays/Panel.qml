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
    readonly property bool paired: !!selected?.enabled && !!peer?.enabled
    readonly property bool mirrored: service.mirrorState.active && service.mirrorState.target
                                     === external?.name
    readonly property bool extended: paired && !mirrored
    readonly property bool arrangeable: service.enabledOutputs.length > 1
    readonly property bool laptopToggleShown: service.builtinPrimary
                                              && service.enabledExternalCount > 1
    readonly property string arrangeMessage: {
        const moved = service.outputs.find(o => o.name === service.lastMoved)
        return moved ? "Moved " + shortName(moved) : "Drag to arrange"
    }
    implicitWidth: theme.metrics.panelWidth
    implicitHeight: content.implicitHeight + 2 * theme.metrics.panelPadding
    visible: false

    function open(payloadJson) {
        selectedName = ""
        service.refresh()
    }
    function close() {
        map.cancelDrag()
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
                id: map
                objectName: "displays-map"
                Layout.fillWidth: true
                Layout.preferredHeight: root.space * 44
                theme: root.theme
                outputs: root.service.displayOutputs
                mirrorTarget: root.service.mirrorState.target
                locked: root.service.acting || !root.service.loaded
                selectedName: root.selected?.name ?? ""
                onSelected: name => root.selectedName = name
                onArranged: (name, rects) => root.service.arrange(rects, name)
                onDragStarted: if (!root.service.beginDrag())
                                   cancelDrag()
                onDragFinished: root.service.endDrag()
                visible: root.service.hasExternal
            }
            RowLayout {
                Layout.fillWidth: true
                visible: root.service.hasExternal && root.arrangeable
                spacing: root.space * 2
                Ui.ShellText {
                    objectName: "displays-arrange-message"
                    Layout.fillWidth: true
                    theme: root.theme
                    role: "secondary"
                    sizeRole: "caption"
                    elide: Text.ElideRight
                    text: root.arrangeMessage
                }
                Ui.ShellButton {
                    objectName: "displays-laptop-toggle"
                    theme: root.theme
                    compact: true
                    visible: root.laptopToggleShown
                    label: root.service.primaryOutput?.enabled ? "Laptop off" : "Laptop on"
                    interactive: !root.service.acting
                    onClicked: root.service.primaryOutput?.enabled ? root.service.laptopOff() :
                                                                     root.service.laptopOn()
                }
                Ui.ShellButton {
                    objectName: "displays-undo"
                    theme: root.theme
                    compact: true
                    label: "Undo"
                    enabled: root.service.canUndo
                    onClicked: root.service.undo()
                }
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
                        onClicked: root.service.extend(root.external.name)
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
        }
    }
}
