pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Stillsuit.Ui as Ui
import "Arrange.js" as Arrange

Item {
    id: root

    required property var theme
    property var outputs: []
    property string mirrorTarget: ""
    property bool locked: false
    required property string selectedName
    readonly property real clickSlop: 4
    readonly property real space: theme.metrics.spaceUnit
    signal selected(string name)
    signal arranged(string name, var rects)
    signal dragStarted(string name)
    signal dragFinished

    readonly property var enabledOutputs: outputs.filter(o => o.enabled)
    readonly property var rects: enabledOutputs.map(Arrange.rectOf)
    readonly property var keys: ({
                                     names: enabledOutputs.map(o => o.name),
                                     rows: enabledOutputs.reduce(function (byName, o) {
                                         byName[o.name] = o
                                         return byName
                                     }, {})
                                 })
    readonly property bool draggable: !locked && rects.length > 1
    readonly property var bounds: Arrange.bounds(rects)
    readonly property real fitScale: Math.max(0.001, Math.min((width - space * 8) / bounds.width, (height
                                                                                                   - space * 8)
                                                              / bounds.height))
    readonly property var frame: frozen ?? ({
                                                scale: fitScale,
                                                x: (width - bounds.width * fitScale) / 2 - bounds.x
                                                   * fitScale,
                                                y: (height - bounds.height * fitScale) / 2
                                                   - bounds.y * fitScale
                                            })

    property var frozen: null
    property string pressName: ""
    property var pressPoint: null
    property var pressOrigin: null
    property var pressRects: []
    property bool moved: false
    property var dragRaw: null
    property var landing: null
    readonly property bool dragging: pressName !== "" && moved

    function mapX(x) {
        return frame.x + x * frame.scale
    }
    function mapY(y) {
        return frame.y + y * frame.scale
    }

    function press(name, px, py) {
        if (pressName !== "" || !keys.rows[name])
            return false
        selected(name)
        if (!draggable)
            return false
        const origin = rects.find(r => r.name === name)
        frozen = frame
        pressName = name
        pressPoint = Qt.point(px, py)
        pressOrigin = Qt.point(origin.x, origin.y)
        pressRects = rects
        moved = false
        dragRaw = null
        landing = null
        dragStarted(name)
        return true
    }

    function dragTo(px, py) {
        if (pressName === "")
            return false
        const dx = px - pressPoint.x
        const dy = py - pressPoint.y
        if (!moved && Math.hypot(dx, dy) < clickSlop)
            return false
        dragRaw = Qt.point(pressOrigin.x + dx / frozen.scale, pressOrigin.y + dy / frozen.scale)
        landing = Arrange.landing(pressRects, pressName, dragRaw)
        moved = true
        return true
    }

    function release() {
        if (pressName === "")
            return false
        const name = pressName
        const result = moved && dragRaw ? Arrange.drop(pressRects, name, dragRaw) : null
        const before = pressRects
        _reset()
        if (result && !Arrange.same(before, result))
            arranged(name, result)
        dragFinished()
        return result !== null
    }

    function cancelDrag() {
        if (pressName === "")
            return
        _reset()
        dragFinished()
    }

    function _reset() {
        pressName = ""
        pressPoint = null
        pressOrigin = null
        pressRects = []
        moved = false
        dragRaw = null
        landing = null
        frozen = null
    }

    function step(name, direction) {
        if (!draggable || pressName !== "")
            return false
        const result = Arrange.step(rects, name, direction)
        if (!result)
            return false
        arranged(name, result)
        return true
    }

    function handleKey(name, key) {
        const directions = {
            [Qt.Key_Left]: "left",
            [Qt.Key_Right]: "right",
            [Qt.Key_Up]: "up",
            [Qt.Key_Down]: "down"
        }
        if (directions[key] !== undefined) {
            step(name, directions[key])
            return true
        }
        if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) {
            selected(name)
            return true
        }
        return false
    }

    Rectangle {
        anchors.fill: parent
        radius: root.theme.metrics.radiusMedium
        color: root.theme.semantic.background.canvas
    }

    Shape {
        id: landingShape
        objectName: "displays-landing"
        visible: root.dragging && root.landing !== null
        x: root.landing ? root.mapX(root.landing.x) + 1 : 0
        y: root.landing ? root.mapY(root.landing.y) + 1 : 0
        width: root.landing ? root.landing.width * root.frame.scale - 2 : 0
        height: root.landing ? root.landing.height * root.frame.scale - 2 : 0
        z: 2
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.theme.semantic.accent.primary
            strokeWidth: 2
            strokeStyle: ShapePath.DashLine
            dashPattern: [3, 2]
            fillColor: root.theme.semantic.accent.subtle
            PathRectangle {
                x: 1
                y: 1
                width: Math.max(0, landingShape.width - 2)
                height: Math.max(0, landingShape.height - 2)
                radius: root.theme.metrics.radiusMedium
            }
        }
    }

    Rectangle {
        objectName: "displays-guide"
        readonly property var spot: root.landing
        visible: root.dragging && !!spot && spot.centred
        z: 4
        color: root.theme.semantic.status.warning
        x: spot && spot.vertical ? Math.round(root.mapX(spot.x + spot.width / 2)) : 0
        y: spot && !spot.vertical ? Math.round(root.mapY(spot.y + spot.height / 2)) : 0
        width: spot && spot.vertical ? 1 : root.width
        height: spot && !spot.vertical ? 1 : root.height
    }

    Repeater {
        model: ScriptModel {
            values: root.keys.names
        }

        delegate: Item {
            id: tile
            required property string modelData
            readonly property var row: root.keys.rows[modelData] ?? null
            readonly property bool chosen: root.selectedName === modelData
            readonly property bool laptop: /^(eDP|LVDS|DSI)/.test(modelData)
            readonly property bool lifted: root.dragging && root.pressName === modelData
            readonly property real logicalX: lifted ? root.dragRaw.x : row?.x ?? 0
            readonly property real logicalY: lifted ? root.dragRaw.y : row?.y ?? 0
            objectName: "displays-output-" + modelData
            visible: row !== null
            x: root.mapX(logicalX) + 2
            y: root.mapY(logicalY) + 2
            z: lifted ? 5 : 1
            opacity: lifted ? 0.85 : 1
            width: Math.max(0, (row?.width ?? 0) * root.frame.scale - 4)
            height: Math.max(0, (row?.height ?? 0) * root.frame.scale - 4)
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "Select " + modelData
            Accessible.description: root.draggable ? "Drag or use arrow keys to move it" : ""
            Keys.onPressed: function (event) {
                if (!event.isAutoRepeat && root.handleKey(tile.modelData, event.key))
                    event.accepted = true
            }
            onActiveFocusChanged: if (activeFocus && !pointer.pressed)
                                      root.selected(modelData)

            function trigger() {
                root.selected(modelData)
                return true
            }

            MouseArea {
                id: pointer
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: tile.lifted ? Qt.ClosedHandCursor : root.draggable ? Qt.OpenHandCursor :
                                                                                  Qt.PointingHandCursor
                onPressed: function (mouse) {
                    tile.forceActiveFocus(Qt.MouseFocusReason)
                    const point = mapToItem(root, mouse.x, mouse.y)
                    root.press(tile.modelData, point.x, point.y)
                }
                onPositionChanged: function (mouse) {
                    if (!pressed)
                        return
                    const point = mapToItem(root, mouse.x, mouse.y)
                    root.dragTo(point.x, point.y)
                }
                onReleased: root.release()
                onCanceled: root.cancelDrag()
            }

            Rectangle {
                anchors.fill: parent
                radius: root.theme.metrics.radiusMedium
                color: tile.chosen ? root.theme.semantic.accent.subtle : pointer.containsMouse
                                     ? root.theme.semantic.surface.hover :
                                       root.theme.component.control.background
                border.width: tile.activeFocus && !pointer.pressed ? 2 : 1
                border.color: tile.chosen || tile.activeFocus ? root.theme.semantic.accent.primary :
                                                                root.theme.semantic.outline.strong
                Column {
                    anchors.centerIn: parent
                    width: parent.width - root.space * 2
                    spacing: root.space
                    Ui.ShellIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        theme: root.theme
                        visible: tile.height >= root.theme.metrics.rowHeight * 1.35
                        name: tile.modelData === root.mirrorTarget ? "copy" : tile.laptop ? "laptop" :
                                                                                            "monitor"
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
                        text: tile.laptop ? "Laptop" : tile.modelData
                    }
                }
            }
        }
    }
}
