// SPDX-License-Identifier: MIT

import QtQuick

Item {
    id: root

    required property var theme
    property string name: "circle"
    property url source: ""
    property string role: "primary"
    property string sizeRole: "medium"
    property string accessibleName: ""
    property color color: _roleColor(role)
    property real pixelSize: _iconSize(sizeRole)
    readonly property url symbolicSource: _symbolicSource(name)
    readonly property bool ready: symbolic.status === Image.Ready
    readonly property string _fill: String(color)

    implicitWidth: pixelSize
    implicitHeight: pixelSize
    Accessible.name: accessibleName !== "" ? accessibleName : name.replace(/-/g, " ")

    Image {
        id: brand
        anchors.fill: parent
        source: root.source
        sourceSize.width: Math.ceil(width)
        sourceSize.height: Math.ceil(height)
        fillMode: Image.PreserveAspectFit
    }

    Image {
        id: symbolic
        anchors.fill: parent
        visible: brand.status !== Image.Ready
        source: IconCache.tinted(root.symbolicSource, root._fill)
        sourceSize.width: Math.ceil(width)
        sourceSize.height: Math.ceil(height)
        fillMode: Image.PreserveAspectFit
        smooth: true
    }

    function _symbolicSource(iconName) {
        return IconCache.symbolicSource(iconName, _catalog)
    }

    function _catalog() {
        return ["add", "agent", "airplane", "apps", "audio", "battery", "battery-alert",
                "battery-charging", "battery-level-0", "battery-level-1", "battery-level-2",
                "battery-level-3", "battery-level-4", "battery-level-5", "battery-level-6",
                "battery-level-full", "battery-question", "bluetooth", "bolt", "branch",
                "brightness", "calculator", "check", "chevron-down", "chevron-left", "chevron-right",
                "chevron-up", "circle", "clipboard", "close", "copy", "cpu", "danger", "delete",
                "earbuds", "edit", "ethernet", "expand-less", "expand-more", "file", "folder",
                "forward-10", "gamepad", "globe", "headphones", "image", "info", "keyboard",
                "laptop", "layers", "leaf", "lock", "logout", "memory", "microphone",
                "microphone-off", "monitor", "moon", "more", "mouse", "network", "notifications",
                "notifications-off", "pause", "phone", "play", "plug", "power", "record", "refresh",
                "region", "repeat", "repeat-one", "replay-10", "search", "settings", "shuffle",
                "skip-next", "skip-previous", "sleep", "speaker", "success", "tailscale", "timer",
                "unlock", "upload", "volume-down", "volume-mute", "volume-up", "vpn", "warning",
                "wifi", "wifi-low", "wifi-medium", "wifi-off", "window"]
    }

    function _roleColor(name) {
        if (theme.semantic.content[name] !== undefined)
            return theme.semantic.content[name]
        if (theme.semantic.status[name] !== undefined)
            return theme.semantic.status[name]
        if (theme.semantic.signal[name] !== undefined)
            return theme.semantic.signal[name]
        if (name === "accent")
            return theme.semantic.accent.primary
        if (name === "on-accent")
            return theme.semantic.accent.onAccent
        return theme.semantic.content.primary
    }

    function _iconSize(name) {
        if (name === "small")
            return theme.metrics.iconSmall
        if (name === "large")
            return theme.metrics.iconLarge
        return theme.metrics.iconMedium
    }
}
