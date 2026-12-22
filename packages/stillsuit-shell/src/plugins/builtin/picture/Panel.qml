pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Stillsuit.Ui as Ui

Item {
    id: root
    required property var context
    required property var service
    required property var screen
    required property string outputId
    readonly property bool hostedPanel: true
    readonly property bool centered: true
    readonly property var theme: context.theme
    readonly property real space: theme.metrics.spaceUnit
    readonly property bool showPlaceholder: !service.loaded
    readonly property real compactHeight: compactMetric.implicitHeight
    readonly property var displays: {
        const rows = service.monitors.map(monitor => {
            const output = context.compositor?.outputs?.find(row => row.name === monitor.connector)
            return {
                monitor: monitor,
                output: output,
                area: output?.logical ?? null,
                label: monitor.connector
            }
        })
        if (rows.length !== 2 || rows.some(row => !row.area))
            return rows
        const across = rows.slice().sort((a, b) => a.area.x - b.area.x)
        if (across[0].area.x + across[0].area.width <= across[1].area.x)
            return named(across, ["Left", "Right"])
        const down = rows.slice().sort((a, b) => a.area.y - b.area.y)
        if (down[0].area.y + down[0].area.height <= down[1].area.y)
            return named(down, ["Top", "Bottom"])
        return rows
    }
    readonly property var active: displays.filter(row => service.active.some(monitor => monitor.id
                                                                                        === row.monitor.id))
    readonly property string monitorLabel: {
        if (showPlaceholder || !active.length)
            return ""
        if (active.length > 1) {
            const maker = active[0].monitor.monitor.split(" ")[0]
            const shared = active.every(row => row.monitor.monitor.split(" ")[0] === maker)
            return active.length + (shared ? " " + maker : "") + " displays"
        }
        const row = active[0]
        const mode = row.output?.modes?.[row.output.current_mode]
        if (!mode)
            return row.monitor.monitor
        const rate = mode.refresh_rate ? " · " + Math.round(mode.refresh_rate / 1000) + " Hz" : ""
        return row.monitor.monitor + " · " + mode.width + " × " + mode.height + rate
    }
    readonly property string profileLabel: {
        if (service.selected)
            return title(service.selected) + (service.dirty ? " · Edited" : " profile")
        if (active.length > 1 && active.some(row => service.chosen[row.monitor.id]))
            return active.map(row => row.label + " " + title(service.chosen[row.monitor.id]
                                                             || "custom")).join(" · ")
        return "Custom"
    }
    property bool saving: false
    implicitWidth: theme.metrics.panelWidth
    implicitHeight: content.implicitHeight + 2 * theme.metrics.panelPadding
    visible: false

    function open(payloadJson) {
        saving = false
        service.refresh()
    }
    function close() {
    }
    function named(rows, labels) {
        return rows.map((row, index) => Object.assign({}, row, {
                                                          label: labels[index]
                                                      }))
    }
    function levelText(level) {
        const values = active.map(row => service.reading(row.monitor, level))
        if (values.every(value => value === values[0]))
            return ""
        return active.map((row, index) => row.label + " " + values[index] + "%").join(" · ")
    }
    function failureText(failure) {
        return failure.monitor + " (" + failure.connector + "): " + failure.error
    }
    function title(value) {
        return value === "srgb" ? "sRGB" : value.charAt(0).toUpperCase() + value.slice(1)
    }
    function running(action, value) {
        return service.operation === action && service.argument === value
    }

    Ui.ShellButton {
        id: compactMetric
        visible: false
        theme: root.theme
        compact: true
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
                title: "Picture"
                subtitle: !root.showPlaceholder ? root.monitorLabel : root.service.lastError
                                                  ? "Monitor unavailable" : "Reading monitor…"
                Ui.ShellBusyIndicator {
                    theme: root.theme
                    visible: root.service.busy
                }
            }
            Item {
                id: body
                Layout.fillWidth: true
                implicitHeight: controls.implicitHeight
                ColumnLayout {
                    id: controls
                    objectName: "picture-controls"
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                    }
                    spacing: root.space * 3
                    opacity: root.showPlaceholder ? 0 : 1
                    RowLayout {
                        Layout.fillWidth: true
                        visible: root.displays.length > 1
                        spacing: root.space * 1.5
                        uniformCellSizes: true
                        Repeater {
                            model: ScriptModel {
                                values: root.displays.length > 1 ? [""].concat(root.displays.map(
                                                                                   row => row.monitor.id)) :
                                                                   []
                            }
                            delegate: Ui.ShellButton {
                                required property string modelData
                                readonly property var row: root.displays.find(display
                                                                              => display.monitor.id
                                                                                 === modelData)
                                objectName: "picture-monitor-" + label
                                Layout.fillWidth: true
                                theme: root.theme
                                label: modelData ? row?.label ?? "" : root.displays.length > 2 ? "All" :
                                                                                                 "Both"
                                active: modelData ? root.service.active.length === 1
                                                    && root.service.active[0].id === modelData :
                                                    root.service.active.length > 1
                                interactive: !root.saving
                                onClicked: root.service.focusOn(modelData)
                            }
                        }
                    }
                    RowLayout {
                        id: cards
                        Layout.fillWidth: true
                        spacing: root.space * 2
                        Repeater {
                            model: root.service.names
                            delegate: Ui.ShellAction {
                                id: choice
                                required property string modelData
                                readonly property bool selected: root.service.selected === modelData
                                readonly property bool lit: selected || hovered || focusVisible
                                objectName: "picture-card-" + modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: width * 0.58 + root.theme.metrics.rowHeight
                                interactive: root.service.ready && !root.saving
                                accessibleName: root.title(modelData)
                                Accessible.role: Accessible.Button
                                Accessible.name: accessibleName
                                onActivated: root.service.request("apply", modelData)
                                Rectangle {
                                    anchors.fill: parent
                                    radius: root.theme.metrics.radiusMedium
                                    scale: choice.pressed ? 0.97 : 1
                                    color: choice.selected ? root.theme.semantic.accent.subtle :
                                                             choice.hovered
                                                             ? root.theme.component.control.hover :
                                                               root.theme.component.control.background
                                    border.color: choice.selected || choice.focusVisible
                                                  ? root.theme.semantic.accent.primary :
                                                    choice.hovered
                                                    ? root.theme.semantic.outline.strong :
                                                      root.theme.semantic.outline.default
                                    border.width: choice.focusVisible ? 2 : 1
                                    Behavior on color {
                                        ColorAnimation {
                                            duration: root.theme.motion.fast
                                        }
                                    }
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: root.theme.motion.fast
                                        }
                                    }
                                    Item {
                                        id: art
                                        anchors {
                                            top: parent.top
                                            left: parent.left
                                            right: parent.right
                                            margins: root.space * 1.5
                                        }
                                        height: width * 0.58
                                        Image {
                                            id: artImage
                                            anchors.fill: parent
                                            visible: false
                                            source: choice.modelData + ".svg"
                                            sourceSize.width: Math.max(1, Math.round(width * 2))
                                            layer.enabled: true
                                        }
                                        Rectangle {
                                            id: artMask
                                            anchors.fill: parent
                                            visible: false
                                            radius: root.theme.metrics.radiusSmall
                                            layer.enabled: true
                                        }
                                        MultiEffect {
                                            anchors.fill: parent
                                            source: artImage
                                            maskEnabled: true
                                            maskSource: artMask
                                            opacity: choice.lit ? 1 : 0.72
                                            Behavior on opacity {
                                                NumberAnimation {
                                                    duration: root.theme.motion.fast
                                                }
                                            }
                                        }
                                        Rectangle {
                                            anchors {
                                                top: parent.top
                                                right: parent.right
                                                margins: root.space
                                            }
                                            width: root.theme.metrics.iconSmall + root.space
                                            height: width
                                            radius: width / 2
                                            visible: choice.selected || root.running("apply",
                                                                                     choice.modelData)
                                            color: root.theme.semantic.accent.primary
                                            Ui.ShellIcon {
                                                anchors.centerIn: parent
                                                theme: root.theme
                                                name: "check"
                                                sizeRole: "small"
                                                color: root.theme.semantic.accent.onAccent
                                                visible: !parent.applying
                                            }
                                            readonly property bool applying: root.running("apply",
                                                                                          choice.modelData)
                                            Ui.ShellBusyIndicator {
                                                anchors.centerIn: parent
                                                theme: root.theme
                                                sizeRole: "small"
                                                color: root.theme.semantic.accent.onAccent
                                                visible: parent.applying
                                            }
                                        }
                                    }
                                    Ui.ShellText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.top: art.bottom
                                        anchors.bottom: parent.bottom
                                        verticalAlignment: Text.AlignVCenter
                                        theme: root.theme
                                        text: root.title(choice.modelData)
                                        role: choice.lit ? "primary" : "secondary"
                                        sizeRole: "label"
                                    }
                                }
                            }
                        }
                    }
                    Repeater {
                        id: levels
                        model: ["brightness", "contrast"]
                        delegate: Ui.ShellSlider {
                            id: slider
                            required property string modelData
                            readonly property bool locked: modelData === "brightness"
                                                           && root.service.brightnessLocked
                            readonly property bool applying: root.service.pending(modelData)
                            objectName: "picture-slider-" + modelData
                            Layout.fillWidth: true
                            theme: root.theme
                            label: root.title(modelData)
                            enabled: !locked && !root.saving
                            from: 0
                            to: 100
                            stepSize: 1
                            suffix: "%"
                            valueText: locked ? "Locked by sRGB" : root.levelText(modelData)
                            value: root.service.levelValue(modelData)
                            onMoved: value => root.service.adjust(modelData, value)
                            Ui.ShellText {
                                id: labelMetric
                                visible: false
                                theme: root.theme
                                text: slider.label
                                sizeRole: "caption"
                            }
                            Ui.ShellBusyIndicator {
                                x: labelMetric.implicitWidth + root.space * 1.5
                                y: (labelMetric.implicitHeight - height) / 2
                                theme: root.theme
                                sizeRole: "small"
                                visible: slider.applying
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumHeight: root.compactHeight
                        visible: root.service.modes.length > 0 || !root.service.monitors.length
                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: "Color mode"
                        }
                        Repeater {
                            model: root.service.modes
                            delegate: Ui.ShellButton {
                                required property string modelData
                                objectName: "picture-mode-" + modelData
                                theme: root.theme
                                compact: true
                                label: root.title(modelData)
                                active: root.service.temperature === modelData
                                busy: root.running("temp", modelData)
                                interactive: root.service.ready && !root.saving
                                onClicked: if (!active)
                                               root.service.request("temp", modelData)
                            }
                        }
                    }
                    Repeater {
                        model: root.service.failures
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Ui.ShellText {
                                objectName: "picture-failure"
                                Layout.fillWidth: true
                                theme: root.theme
                                role: "danger"
                                sizeRole: "caption"
                                wrapMode: Text.Wrap
                                text: root.failureText(parent.modelData)
                            }
                            Ui.ShellButton {
                                theme: root.theme
                                compact: true
                                label: "Retry"
                                interactive: root.service.ready
                                onClicked: root.service.refresh()
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: root.theme.semantic.outline.subtle
                    }
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: root.compactHeight
                        RowLayout {
                            anchors.fill: parent
                            visible: !root.saving
                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                role: "secondary"
                                sizeRole: "caption"
                                elide: Text.ElideRight
                                text: root.profileLabel
                            }
                            Ui.ShellButton {
                                theme: root.theme
                                compact: true
                                ghost: true
                                visible: root.service.dirty
                                interactive: root.service.ready
                                label: "Revert"
                                onClicked: root.service.request("apply", root.service.selected)
                            }
                            Ui.ShellButton {
                                theme: root.theme
                                compact: true
                                visible: !root.service.selected || root.service.dirty
                                interactive: root.service.ready
                                busy: root.service.operation === "save"
                                label: root.service.selected ? "Save to " + root.title(
                                                                   root.service.selected) :
                                                               "Save as…"
                                onClicked: {
                                    if (root.service.selected)
                                        root.service.request("save", root.service.selected)
                                    else
                                        root.saving = true
                                }
                            }
                        }
                        RowLayout {
                            anchors.fill: parent
                            visible: root.saving
                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                role: "secondary"
                                sizeRole: "caption"
                                text: "Save to"
                            }
                            Repeater {
                                model: root.service.names
                                delegate: Ui.ShellButton {
                                    required property string modelData
                                    theme: root.theme
                                    compact: true
                                    label: root.title(modelData)
                                    onClicked: {
                                        root.saving = false
                                        root.service.request("save", modelData)
                                    }
                                }
                            }
                            Ui.ShellButton {
                                theme: root.theme
                                compact: true
                                ghost: true
                                label: "Cancel"
                                onClicked: root.saving = false
                            }
                        }
                    }
                }
                Item {
                    id: placeholder
                    objectName: "picture-placeholder"
                    anchors.fill: parent
                    visible: root.showPlaceholder
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.AllButtons
                    }
                    Item {
                        id: skeleton
                        anchors.fill: parent
                        visible: !root.service.lastError
                        SequentialAnimation on opacity {
                            running: skeleton.visible && placeholder.visible
                                     && root.theme.motion.slow > 0
                            loops: Animation.Infinite
                            alwaysRunToEnd: true
                            NumberAnimation {
                                from: 1
                                to: 0.55
                                duration: root.theme.motion.slow * 5
                                easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                from: 0.55
                                to: 1
                                duration: root.theme.motion.slow * 5
                                easing.type: Easing.InOutSine
                            }
                        }
                        Repeater {
                            model: root.service.names.length
                            delegate: Rectangle {
                                required property int index
                                readonly property real gap: cards.spacing
                                x: index * (width + gap)
                                y: cards.y
                                width: (cards.width - gap * (root.service.names.length - 1))
                                       / root.service.names.length
                                height: cards.height
                                radius: root.theme.metrics.radiusMedium
                                color: root.theme.component.control.background
                            }
                        }
                        Repeater {
                            model: levels.count
                            delegate: Item {
                                id: bone
                                required property int index
                                readonly property var slider: levels.itemAt(index)
                                visible: !!slider
                                x: slider?.x ?? 0
                                y: slider?.y ?? 0
                                width: slider?.width ?? 0
                                height: slider?.height ?? 0
                                Rectangle {
                                    width: parent.width * 0.28
                                    height: root.space * 2.5
                                    radius: height / 2
                                    color: root.theme.component.control.background
                                }
                                Rectangle {
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        bottom: parent.bottom
                                        bottomMargin: bone.slider?.trackBottomMargin ?? 0
                                    }
                                    height: bone.slider?.trackHeight ?? 0
                                    radius: height / 2
                                    color: root.theme.component.control.background
                                }
                            }
                        }
                    }
                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width
                        spacing: root.space * 3
                        visible: !!root.service.lastError
                        Ui.ShellIcon {
                            Layout.alignment: Qt.AlignHCenter
                            theme: root.theme
                            name: "danger"
                            role: "muted"
                            sizeRole: "large"
                        }
                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: root.service.lastError
                        }
                        Ui.ShellButton {
                            objectName: "picture-retry"
                            Layout.alignment: Qt.AlignHCenter
                            theme: root.theme
                            label: "Retry"
                            interactive: !root.service.busy
                            busy: root.service.busy
                            onClicked: root.service.refresh()
                        }
                    }
                }
            }
        }
    }
}
