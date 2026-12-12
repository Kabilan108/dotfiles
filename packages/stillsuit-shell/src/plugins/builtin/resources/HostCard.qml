pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Stillsuit.Ui as Ui

ColumnLayout {
    id: root

    required property var theme
    required property var service
    required property string hostName
    required property bool remote
    required property var snapshot
    required property bool refreshing
    required property string errorMessage
    required property double updatedAt
    property bool reducedMotion: false
    readonly property var sample: snapshot || ({})
    readonly property var history: remote ? service.remoteHistory : service.localHistory
    readonly property var gpus: remote ? sample.gpus || [] : []
    readonly property bool stale: remote && service.remoteStale
    readonly property bool lost: remote && errorMessage !== "" && snapshot !== null
    readonly property bool disconnected: remote && errorMessage !== "" && snapshot === null
    readonly property bool current: !lost && !stale
    readonly property var cpuValue: remote ? sample.cpuPercent : service.latest(history.cpu)
                                             ?? sample.cpuPercent ?? null
    readonly property var memoryValue: remote ? sample.memoryPercent : service.latest(
                                                    history.memory) ?? sample.memoryPercent ?? null
    readonly property var loadValue: Array.isArray(sample.load) ? sample.load[0] : null
    readonly property string status: _status()
    readonly property bool healthy: (status === "live" || status === "fresh") && errorMessage === ""
    readonly property real labelWidth: Math.max(76, Math.ceil(labelMetrics.advanceWidth), Math.ceil(
                                                    detailMetrics.advanceWidth))
    readonly property real percentWidth: Math.max(68, Math.ceil(valueMetrics.advanceWidth
                                                                + unitMetrics.advanceWidth + 4))

    spacing: 5

    TextMetrics {
        id: labelMetrics
        font.family: root.theme.typography.bodyFamily
        font.pixelSize: root.theme.typography.captionSize
        font.weight: root.theme.typography.weightMedium
        text: "Memory"
    }
    TextMetrics {
        id: detailMetrics
        font.family: root.theme.typography.bodyFamily
        font.pixelSize: 11
        text: "000 / 000 GiB"
    }
    TextMetrics {
        id: valueMetrics
        font.family: root.theme.typography.bodyFamily
        font.pixelSize: root.theme.typography.baseSize
        font.weight: root.theme.typography.weightMedium
        text: "100%"
    }
    TextMetrics {
        id: unitMetrics
        font.family: root.theme.typography.bodyFamily
        font.pixelSize: 11
        text: "busy"
    }

    RowLayout {
        objectName: "host-head"
        Layout.fillWidth: true
        Layout.bottomMargin: 2
        spacing: 10

        HostIcon {
            implicitWidth: 20
            implicitHeight: 20
            theme: root.theme
            server: root.remote
            desktop: root.sample.deviceKind === "desktop"
            color: root.theme.semantic.content.secondary
            Accessible.name: root.remote ? "Server" : desktop ? "This PC" : "Laptop"
        }

        Ui.ShellText {
            Layout.fillWidth: true
            theme: root.theme
            text: root.hostName
            sizeRole: "label"
            font.pixelSize: 14
            font.weight: root.theme.typography.weightBold
            elide: Text.ElideRight
        }

        Ui.ShellActivitySweep {
            visible: root.status === "refreshing"
            theme: root.theme
            reducedMotion: root.reducedMotion
        }

        Ui.ShellStatusLight {
            visible: root.status !== "refreshing"
            theme: root.theme
            glowing: root.healthy
            color: root.healthy ? root.theme.semantic.status.success : root.errorMessage !== ""
                                  ? root.theme.semantic.status.danger :
                                    root.theme.semantic.content.muted
        }

        Ui.ShellText {
            objectName: "host-status"
            theme: root.theme
            text: root.statusText()
            sizeRole: "caption"
            role: "secondary"
        }

        Ui.ShellButton {
            Layout.rightMargin: -8
            theme: root.theme
            label: ""
            iconName: "refresh"
            compact: true
            ghost: true
            reducedMotion: root.reducedMotion
            accessibleName: "Refresh " + root.hostName + " performance"
            onClicked: root.remote ? root.service.refreshRemote() : root.service.refreshLocal()
        }
    }

    Ui.ShellText {
        objectName: "host-error"
        Layout.fillWidth: true
        Layout.bottomMargin: 2
        visible: root.errorMessage !== ""
        theme: root.theme
        text: root.errorMessage
        sizeRole: "caption"
        role: "secondary"
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: !root.disconnected
        spacing: 5

        UsageMeter {
            objectName: "host-cpu"
            Layout.fillWidth: true
            theme: root.theme
            service: root.service
            label: "CPU"
            unit: "busy"
            percent: root.cpuValue
            detail: root.temperature(root.sample.cpuTemperature)
            history: root.history.cpu
            current: root.current
            labelWidth: root.labelWidth
            percentWidth: root.percentWidth
        }
        UsageMeter {
            objectName: "host-load"
            Layout.fillWidth: true
            theme: root.theme
            service: root.service
            label: "Load"
            percent: root.service.loadPercent(root.sample)
            valueText: root.loadText(root.loadValue)
            detail: typeof root.sample.cores === "number" && root.sample.cores > 0
                    ? root.sample.cores + (root.sample.cores === 1 ? " core" : " cores") : ""
            history: root.history.load
            current: root.current
            labelWidth: root.labelWidth
            percentWidth: root.percentWidth
        }
        UsageMeter {
            objectName: "host-memory"
            Layout.fillWidth: true
            theme: root.theme
            service: root.service
            label: "Memory"
            unit: "used"
            percent: root.memoryValue
            detail: root.memory(root.sample.memoryUsedBytes, root.sample.memoryTotalBytes)
            history: root.history.memory
            current: root.current
            labelWidth: root.labelWidth
            percentWidth: root.percentWidth
        }
        Repeater {
            model: root.gpus

            ColumnLayout {
                id: gpu

                required property var modelData
                required property int index
                readonly property var trend: root.history.gpus ? root.history.gpus[index] || ({}) : (
                                                                     {})
                readonly property string suffix: root.gpus.length > 1 ? " " + (index + 1) : ""

                Layout.fillWidth: true
                spacing: 5
                Accessible.name: String(modelData.name || "GPU")

                UsageMeter {
                    objectName: "host-gpu-compute"
                    Layout.fillWidth: true
                    theme: root.theme
                    service: root.service
                    label: "GPU" + gpu.suffix
                    unit: "busy"
                    percent: gpu.modelData.percent
                    detail: root.temperature(gpu.modelData.temperature)
                    history: gpu.trend.compute || []
                    current: root.current
                    labelWidth: root.labelWidth
                    percentWidth: root.percentWidth
                }
                UsageMeter {
                    objectName: "host-gpu-vram"
                    Layout.fillWidth: true
                    theme: root.theme
                    service: root.service
                    label: "VRAM" + gpu.suffix
                    unit: "used"
                    percent: root.service.vramPercent(gpu.modelData)
                    detail: root.memory(gpu.modelData.usedBytes, gpu.modelData.totalBytes)
                    history: gpu.trend.vram || []
                    current: root.current
                    labelWidth: root.labelWidth
                    percentWidth: root.percentWidth
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: 4
            implicitHeight: 1
            color: root.theme.semantic.outline.subtle
        }

        RowLayout {
            objectName: "host-pressure"
            Layout.fillWidth: true
            Layout.topMargin: 5
            spacing: 10
            Accessible.name: "Stalled: CPU " + root.pressure("cpu") + ", memory " + root.pressure(
                                 "memory") + ", I/O " + root.pressure("io")
            Accessible.description: "Share of the last ten seconds during which tasks waited"

            ColumnLayout {
                Layout.preferredWidth: root.labelWidth
                spacing: 0

                Ui.ShellText {
                    theme: root.theme
                    text: "Stalled"
                    sizeRole: "caption"
                    role: "secondary"
                }
                Ui.ShellText {
                    theme: root.theme
                    text: "last 10 s"
                    role: "muted"
                    sizeRole: "caption"
                    font.pixelSize: 11
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                StallCell {
                    label: "CPU"
                    key: "cpu"
                }
                Item {
                    Layout.fillWidth: true
                }
                StallCell {
                    label: "Memory"
                    key: "memory"
                }
                Item {
                    Layout.fillWidth: true
                }
                StallCell {
                    label: "I/O"
                    key: "io"
                }
            }
        }
    }

    component StallCell: Row {
        id: cell

        required property string label
        required property string key
        readonly property bool hot: root.current && root.pressureRole(key) === "warning"

        spacing: 5

        Ui.ShellText {
            id: cellLabel

            theme: root.theme
            text: cell.label
            sizeRole: "caption"
            color: cell.hot ? root.theme.semantic.intensity.elevated :
                              root.theme.semantic.content.secondary

        }
        Ui.ShellText {
            anchors.baseline: cellLabel.baseline
            theme: root.theme
            text: root.pressure(cell.key)
            sizeRole: "caption"
            font.weight: root.theme.typography.weightMedium
            color: root.pressureColor(cell.key)
        }
    }

    function _status() {
        if (!remote)
            return service.latest(history.cpu) !== null || snapshot !== null ? "live" : "waiting"
        if (refreshing)
            return "refreshing"
        if (disconnected)
            return "disconnected"
        if (lost)
            return "lost"
        if (!snapshot)
            return "waiting"
        return stale ? "stale" : "fresh"
    }

    function statusText() {
        switch (status) {
        case "live":
            return "Live"
        case "refreshing":
            return "Refreshing"
        case "disconnected":
            return "Unreachable"
        case "lost":
            return "Unreachable · " + span(updatedAt) + " old"
        case "stale":
            return "Updated " + span(updatedAt) + " ago"
        case "fresh":
            return service.now - updatedAt < 10000 ? "Just now" : span(updatedAt) + " ago"
        }
        return remote ? "No sample yet" : "Reading…"
    }

    function span(time) {
        var seconds = Math.max(0, Math.floor((service.now - time) / 1000))
        if (seconds < 60)
            return seconds + "s"
        if (seconds < 3600)
            return Math.floor(seconds / 60) + "m"
        return Math.floor(seconds / 3600) + "h"
    }

    function temperature(value) {
        return typeof value === "number" && isFinite(value) ? Math.round(value) + " °C" : ""
    }

    function gib(bytes) {
        var value = bytes / 1073741824
        return value < 10 ? String(Math.round(value * 10) / 10) : String(Math.round(value))
    }

    function memory(used, total) {
        if (typeof used !== "number" || typeof total !== "number" || total <= 0)
            return ""
        return gib(used) + " / " + gib(total) + " GiB"
    }

    function vramPercent(gpu) {
        return service.vramPercent(gpu)
    }

    function loadText(value) {
        if (typeof value !== "number" || !isFinite(value) || value < 0)
            return "--"
        return value < 10 ? value.toFixed(2) : value.toFixed(1)
    }

    function pressureValue(key) {
        var value = (sample.pressure || ({}))[key]
        return typeof value === "number" && isFinite(value) ? value : null
    }

    function pressure(key) {
        var value = pressureValue(key)
        if (value === null)
            return "--"
        if (value === 0)
            return "0%"
        return value < 10 ? value.toFixed(1) + "%" : Math.round(value) + "%"
    }

    function pressureRole(key) {
        var value = pressureValue(key)
        if (value === null || value < 1)
            return "muted"
        return value >= 10 ? "warning" : "secondary"
    }

    function pressureColor(key) {
        var role = pressureRole(key)
        if (role === "warning" && current)
            return theme.semantic.intensity.elevated
        return role === "muted" || !current ? theme.semantic.content.muted :
                                              theme.semantic.content.primary

    }
}
