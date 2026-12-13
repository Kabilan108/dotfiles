pragma ComponentBehavior: Bound

import QtQuick
import Stillsuit.Ui as Ui

Item {
    id: root

    required property var theme
    property var outputs: []
    property string mirrorTarget: ""
    required property string selectedName
    signal selected(string name)

    readonly property var enabledOutputs: outputs.filter(function (o) {
        return o.enabled
    })
    readonly property var bounds: {
        var rows = enabledOutputs
        if (rows.length === 0)
            return {
                x: 0,
                y: 0,
                width: 1,
                height: 1
            }
        var left = Math.min.apply(null, rows.map(function (o) {
            return o.x
        }))
        var top = Math.min.apply(null, rows.map(function (o) {
            return o.y
        }))
        var right = Math.max.apply(null, rows.map(function (o) {
            return o.x + o.width
        }))
        var bottom = Math.max.apply(null, rows.map(function (o) {
            return o.y + o.height
        }))
        return {
            x: left,
            y: top,
            width: Math.max(1, right - left),
            height: Math.max(1, bottom - top)
        }
    }
    readonly property real mapScale: Math.min(width / bounds.width, height / bounds.height)
    readonly property real offsetX: (width - bounds.width * mapScale) / 2
    readonly property real offsetY: (height - bounds.height * mapScale) / 2

    Repeater {
        model: root.enabledOutputs

        delegate: Ui.ShellAction {
            id: tile
            required property var modelData
            readonly property bool chosen: root.selectedName === modelData.name
            readonly property bool laptop: /^(eDP|LVDS|DSI)/.test(modelData.name)
            objectName: "displays-output-" + modelData.name
            x: root.offsetX + (modelData.x - root.bounds.x) * root.mapScale + 2
            y: root.offsetY + (modelData.y - root.bounds.y) * root.mapScale + 2
            width: Math.max(0, modelData.width * root.mapScale - 4)
            height: Math.max(0, modelData.height * root.mapScale - 4)
            accessibleName: "Select " + modelData.name
            Accessible.role: Accessible.Button
            Accessible.name: accessibleName
            onActivated: root.selected(modelData.name)

            Rectangle {
                anchors.fill: parent
                radius: root.theme.metrics.radiusMedium
                color: tile.chosen ? root.theme.semantic.accent.subtle : tile.hovered
                                     ? root.theme.semantic.surface.hover :
                                       root.theme.component.control.background
                border.width: tile.focusVisible ? 2 : 1
                border.color: tile.chosen || tile.focusVisible ? root.theme.semantic.accent.primary :
                                                                 root.theme.semantic.outline.strong
                Column {
                    anchors.centerIn: parent
                    width: parent.width - root.theme.metrics.spaceUnit * 2
                    spacing: root.theme.metrics.spaceUnit
                    Ui.ShellIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        theme: root.theme
                        visible: tile.height >= root.theme.metrics.rowHeight * 1.35
                        name: tile.modelData.name === root.mirrorTarget ? "copy" : tile.laptop
                                                                          ? "laptop" : "monitor"
                        sizeRole: "small"
                        color: tile.chosen ? root.theme.semantic.accent.primary :
                                             root.theme.semantic.content.secondary
                    }
                    Ui.ShellText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        theme: root.theme
                        sizeRole: "caption"
                        role: tile.chosen ? "accent" : "primary"
                        elide: Text.ElideRight
                        text: tile.laptop ? "Laptop" : tile.modelData.name
                    }
                }
            }
        }
    }
}
