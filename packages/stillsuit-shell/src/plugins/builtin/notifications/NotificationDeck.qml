pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "Motion.js" as Motion

Item {
    id: root

    required property var context
    required property var service
    required property var deck
    property bool exiting: false
    property real targetY: 0
    property bool positioned: false
    property bool surfaceReady: true

    readonly property string deckKey: String((deck || {}).key || "")
    readonly property bool reducedMotion: context.settings && context.settings.values
                                          && context.settings.values.reducedMotion === true
    readonly property bool expanded: !exiting && service && service.activeDeckKey === deckKey
    readonly property var rows: !exiting && deck && Array.isArray(deck.rows) ? deck.rows : []
    readonly property real gap: context.theme.metrics.spaceUnit * 2.25
    readonly property real peek: 7
    readonly property int maxPeeks: 2
    readonly property var ghostInsets: [0, 10, 22]
    readonly property var ghostOpacities: [1, 0.9, 0.75]

    property var rendered: []
    property var rowCache: ({})
    property var naturalHeights: ({})
    readonly property var liveKeys: rendered.filter(function (entry) {
        return !entry.exiting
    }).map(function (entry) {
        return entry.key
    })
    readonly property real frontHeight: liveKeys.length > 0 ? heightOf(liveKeys[0]) : 0
    readonly property real layoutHeight: {
        if (liveKeys.length === 0)
            return 0
        if (!expanded)
            return frontHeight + Math.min(maxPeeks, liveKeys.length - 1) * peek
        var total = 0
        for (let index = 0; index < liveKeys.length; index++)
            total += heightOf(liveKeys[index])
        return total + (liveKeys.length - 1) * gap
    }

    readonly property alias slotInstances: slots

    signal drained

    width: context.theme.metrics.panelWidth
    height: deckHeightSpring.value
    y: positioned ? deckYSpring.value : targetY

    function heightOf(key) {
        var height = Number(naturalHeights[key] || 0)
        return height > 0 ? height : 72
    }

    function reportHeight(key, height) {
        if (Number(naturalHeights[key] || 0) === height)
            return
        var next = Object.assign({}, naturalHeights)
        next[key] = height
        naturalHeights = next
    }

    function syncRows() {
        var cache = Object.assign({}, rowCache)
        for (let index = 0; index < rows.length; index++)
            cache[rows[index].key] = rows[index]
        rowCache = cache
        var next = Motion.merge(rendered, rows.map(function (row) {
            return row.key
        }))
        if (!Motion.sameEntries(next, rendered))
            rendered = next
        if (exiting && rendered.length === 0)
            Qt.callLater(root.drained)
    }

    function dropRow(key) {
        var next = Motion.drop(rendered, key)
        if (next.length === rendered.length)
            return
        rendered = next
        var cache = Object.assign({}, rowCache)
        var heights = Object.assign({}, naturalHeights)
        if (rendered.every(function (entry) {
            return entry.key !== key
        })) {
            delete cache[key]
            delete heights[key]
        }
        rowCache = cache
        naturalHeights = heights
        if (exiting && rendered.length === 0)
            Qt.callLater(root.drained)
    }

    function isExiting(key) {
        for (let index = 0; index < rendered.length; index++)
            if (rendered[index].key === key)
                return rendered[index].exiting
        return true
    }

    function placement(key) {
        var index = liveKeys.indexOf(key)
        if (index < 0)
            return null
        if (expanded) {
            let y = 0
            for (let before = 0; before < index; before++)
                y += heightOf(liveKeys[before]) + gap
            return {
                index: index,
                y: y,
                scale: 1,
                opacity: 1,
                content: 1,
                height: heightOf(key)
            }
        }
        var depth = Math.min(index, maxPeeks)
        return {
            index: index,
            y: depth * peek,
            scale: 1 - 2 * ghostInsets[depth] / Math.max(width, 1),
            opacity: index <= maxPeeks ? ghostOpacities[index] : 0,
            content: index === 0 ? 1 : 0,
            height: index === 0 ? heightOf(key) : frontHeight
        }
    }

    function syncHovered() {
        function isHovered(slot) {
            return slot && !slot.exiting && slot.card.hovered
        }
        let hovered = false
        for (let index = 0; index < slots.count && !hovered; index++)
            hovered = isHovered(slots.itemAt(index))
        service.setDeckHovered(deckKey, hovered)
    }

    onRowsChanged: syncRows()
    onExitingChanged: syncRows()
    Component.onCompleted: syncRows()

    SpringValue {
        id: deckYSpring
        spring: Motion.LAYOUT
        target: root.targetY
        instant: root.reducedMotion || !root.positioned
    }

    SpringValue {
        id: deckHeightSpring
        spring: Motion.LAYOUT
        target: root.layoutHeight
        instant: root.reducedMotion
    }

    ScriptModel {
        id: renderedKeys
        values: root.rendered.map(function (entry) {
            return entry.key
        })
    }

    Repeater {
        id: slots
        model: renderedKeys

        Item {
            id: slot

            required property string modelData
            readonly property string rowKey: modelData
            readonly property var snapshot: root.rowCache[rowKey] || ({
                                                                          key: rowKey
                                                                      })
            readonly property bool exiting: root.isExiting(rowKey)
            readonly property var place: root.placement(rowKey)
            property var lastPlace: ({
                                         index: 0,
                                         y: 0,
                                         scale: 1,
                                         opacity: 1,
                                         content: 1,
                                         height: 72
                                     })
            readonly property var layout: place || lastPlace
            property real exitDirection: 1
            property var xMotion: Motion.ENTER
            readonly property real offsetX: toast.dragging ? toast.dragOffset : xSpring.value
            readonly property bool fresh: !exiting && appear.value < 0.3
            readonly property real presence: appear.value
            readonly property bool settled: !appear.moving && !xSpring.moving && !ySpring.moving &&
                                            !scaleSpring.moving && !opacitySpring.moving &&
                                            !contentSpring.moving && !heightSpring.moving
            property alias card: toast

            width: root.width
            height: heightSpring.value
            y: ySpring.value
            z: exiting ? 200 : 100 - layout.index
            opacity: opacitySpring.value * appear.value * (1 - Math.min(Math.abs(offsetX) / Math.max(
                                                                            width, 1), 0.48))
            transformOrigin: Item.Bottom
            scale: scaleSpring.value * (exiting ? 1 : Motion.ENTER_SCALE + (1 - Motion.ENTER_SCALE)
                                                  * appear.value)
            enabled: !exiting && (layout.index === 0 || root.expanded)

            onPlaceChanged: if (place)
                                lastPlace = place

            transform: Translate {
                x: slot.offsetX
            }

            onExitingChanged: Qt.callLater(root.syncHovered)

            SpringValue {
                id: appear
                spring: slot.exiting ? Motion.EXIT : Motion.ENTER
                from: 0
                target: slot.exiting ? 0 : 1
                epsilon: 0.002
                instant: root.reducedMotion
                hold: !root.surfaceReady
                onSettled: if (slot.exiting && value === 0)
                               root.dropRow(slot.rowKey)
            }

            SpringValue {
                id: xSpring
                spring: slot.exiting ? Motion.EXIT : slot.xMotion
                from: Motion.ENTER_OFFSET
                target: slot.exiting ? slot.exitDirection * (slot.width + 56) : 0
                instant: root.reducedMotion
                hold: !root.surfaceReady
            }

            SpringValue {
                id: ySpring
                spring: Motion.LAYOUT
                target: slot.layout.y
                instant: root.reducedMotion
            }

            SpringValue {
                id: scaleSpring
                spring: Motion.LAYOUT
                target: slot.layout.scale
                epsilon: 0.001
                instant: root.reducedMotion
            }

            SpringValue {
                id: opacitySpring
                spring: Motion.LAYOUT
                target: slot.layout.opacity
                epsilon: 0.002
                instant: root.reducedMotion
            }

            SpringValue {
                id: contentSpring
                spring: Motion.LAYOUT
                target: slot.layout.content
                epsilon: 0.002
                instant: root.reducedMotion
            }

            SpringValue {
                id: heightSpring
                spring: Motion.LAYOUT
                target: slot.layout.height
                instant: root.reducedMotion || slot.fresh
            }

            NotificationCard {
                id: toast
                width: slot.width
                height: slot.height
                context: root.context
                service: root.service
                snapshot: slot.snapshot
                interactive: !slot.exiting
                contentOpacity: contentSpring.value
                onImplicitHeightChanged: root.reportHeight(slot.rowKey, implicitHeight)
                onHoveredChanged: Qt.callLater(root.syncHovered)
                onSwipeEnded: (dismissed, direction, velocity) => {
                    xSpring.jump(toast.dragOffset)
                    xSpring.velocity = velocity
                    toast.dragOffset = 0
                    if (dismissed) {
                        slot.exitDirection = direction
                        root.service.dismiss(slot.rowKey)
                    } else {
                        slot.xMotion = Motion.SNAP
                        xSpring.retarget()
                    }
                }
                Component.onCompleted: root.reportHeight(slot.rowKey, implicitHeight)
            }

            Binding {
                target: toast
                property: "expanded"
                value: root.expanded
                when: !slot.exiting
                restoreMode: Binding.RestoreNone
            }
        }
    }
}
