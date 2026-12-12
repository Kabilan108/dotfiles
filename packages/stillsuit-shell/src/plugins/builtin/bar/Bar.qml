// Adapted from Omarchy Quattro v4.0.0's slot-based bar structure.
// Copyright (c) David Heinemeier Hansson. Licensed under MIT.
// Stillsuit changes: narrow host injection, grouped theme roles, and no
// widget-owned services, timers, sockets, or IPC handlers.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../../ui" as Ui

Scope {
    id: root

    required property var context

    property var widgetRegistrations: []

    property var outputScreens: []

    property var panelAnchors: null

    readonly property bool shadowMode: context && context.settings && context.settings.values
                                       && context.settings.values.shadowMode === true
    readonly property real barHeight: context.theme.metrics.barHeight
    readonly property real outerGap: context.theme.metrics.barOuterGap
    readonly property real exclusionZone: barHeight + outerGap

    function recordsFor(section) {
        var records = []
        var seenSingle = ({})
        var source = Array.isArray(widgetRegistrations) ? widgetRegistrations : []
        for (var index = 0; index < source.length; index++) {
            var record = source[index]
            if (!record || !record.component || !record.manifest || !record.manifest.id)
                continue
            var targetSection = record.defaultSection || "center"
            if (targetSection !== section)
                continue
            var pluginId = String(record.manifest.id)
            if (record.allowMultiple !== true && seenSingle[pluginId] === true)
                continue
            seenSingle[pluginId] = true
            records.push({
                             registration: record,
                             sequence: index,
                             pluginId: pluginId,
                             order: Number(record.order || 0)
                         })
        }
        records.sort(function (left, right) {
            if (left.order !== right.order)
                return left.order - right.order
            return left.sequence - right.sequence
        })
        return records
    }

    function registrationsFor(section) {
        var records = recordsFor(section)
        var registrations = []
        for (var index = 0; index < records.length; index++) {
            if (registrations.indexOf(records[index].registration) === -1)
                registrations.push(records[index].registration)
        }
        return registrations
    }

    readonly property var leftRegistrations: registrationsFor("left")
    readonly property var centerRegistrations: registrationsFor("center")
    readonly property var rightRegistrations: registrationsFor("right")

    Variants {
        model: root.outputScreens

        PanelWindow {
            id: barWindow
            required property var modelData
            readonly property string outputId: modelData && modelData.name ? String(modelData.name) :
                                                                             ""

            screen: modelData
            visible: true
            anchors {
                top: true
                left: true
                right: true
            }
            margins {
                top: root.outerGap
                left: root.outerGap
                right: root.outerGap
            }
            implicitHeight: root.barHeight
            exclusiveZone: root.shadowMode ? 0 : root.exclusionZone
            color: "transparent"
            WlrLayershell.namespace: "stillsuit.bar"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Loader {
                anchors.fill: parent
                z: 2
                active: root.panelAnchors?.tracing === true
                sourceComponent: Item {
                    id: observer
                    PointHandler {
                        acceptedButtons: Qt.LeftButton
                        grabPermissions: PointerHandler.TakeOverForbidden
                        property int pressSerial: 0
                        onActiveChanged: {
                            if (!root.panelAnchors?.tracing)
                                return
                            if (active) {
                                var pos = point.position
                                pressSerial = root.panelAnchors.observePress(observer,
                                                                             dismissArea.targetAt(
                                                                                 pos.x, pos.y),
                                                                             pos.y < 3 || pos.y
                                                                             >= observer.height - 3)
                            } else {
                                root.panelAnchors.observeRelease(pressSerial)
                            }
                        }
                    }
                }
            }

            Ui.ShellSurface {
                anchors.fill: parent
                theme: root.context.theme
                kind: "bar"
                radius: 0
                bordered: false
                gradient: Gradient {
                    GradientStop {
                        position: 0
                        color: root.context.theme.component.bar.background
                    }
                    GradientStop {
                        position: 1
                        color: root.context.theme.semantic.background.canvas
                    }
                }

                MouseArea {
                    id: dismissArea
                    objectName: "stillsuit-bar-dismiss"
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    function targetAt(x, y) {
                        var slots = [leftSlot, centerSlot, rightSlot]
                        for (var i = 0; i < slots.length; i++) {
                            var children = slots[i].children
                            for (var j = 0; j < children.length; j++) {
                                var child = children[j]
                                if (!child.visible || !child.registration)
                                    continue
                                var point = mapToItem(child, x, y)
                                if (point.x >= 0 && point.y >= 0 && point.x < child.width && point.y
                                        < child.height)
                                    return child.pluginId
                            }
                        }
                        return ""
                    }
                    function handlePress(x, y) {
                        if (!targetAt(x, y))
                            root.context.actions.surfaceDismissPanels()
                    }
                    onPressed: mouse => handlePress(mouse.x, mouse.y)
                    Component.onCompleted: {
                        if (root.context.registerBarPressProbe)
                            root.context.registerBarPressProbe(this, barWindow.outputId)
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: root.context.theme.metrics.barInnerGap
                    anchors.rightMargin: root.context.theme.metrics.barInnerGap
                    spacing: root.context.theme.metrics.barInnerGap

                    RowLayout {
                        id: leftSlot
                        objectName: "stillsuit-bar-left"
                        spacing: 0
                        Layout.alignment: Qt.AlignVCenter
                        Repeater {
                            model: ScriptModel {
                                values: root.leftRegistrations
                                comparisonMode: ObjectComparison.Identity
                            }
                            WidgetSlot {
                                required property var modelData
                                registration: modelData
                                outputId: barWindow.outputId
                                panelAnchors: root.panelAnchors
                                anchorOffset: root.outerGap
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        id: rightSlot
                        objectName: "stillsuit-bar-right"
                        spacing: 0
                        Layout.alignment: Qt.AlignVCenter
                        Repeater {
                            model: ScriptModel {
                                values: root.rightRegistrations
                                comparisonMode: ObjectComparison.Identity
                            }
                            WidgetSlot {
                                required property var modelData
                                registration: modelData
                                outputId: barWindow.outputId
                                panelAnchors: root.panelAnchors
                                anchorOffset: root.outerGap
                            }
                        }
                    }
                }

                RowLayout {
                    id: centerSlot
                    objectName: "stillsuit-bar-center"
                    anchors.centerIn: parent
                    visible: width + 2 * (Math.max(leftSlot.width, rightSlot.width)
                                          + root.context.theme.metrics.barInnerGap) <= parent.width
                    spacing: 0
                    z: 1

                    Repeater {
                        model: ScriptModel {
                            values: root.centerRegistrations
                            comparisonMode: ObjectComparison.Identity
                        }
                        WidgetSlot {
                            required property var modelData
                            registration: modelData
                            outputId: barWindow.outputId
                            panelAnchors: root.panelAnchors
                            anchorOffset: root.outerGap
                        }
                    }
                }

                Ui.ShellText {
                    anchors.centerIn: parent
                    visible: root.centerRegistrations.length === 0
                    theme: root.context.theme
                    text: "Stillsuit"
                    role: "muted"
                    sizeRole: "caption"
                }

                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    z: -1
                    height: 1
                    color: root.context.theme.component.bar.border
                }
            }
        }
    }
}
