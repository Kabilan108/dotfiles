pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "Motion.js" as Motion

Scope {
    id: root

    required property var context
    required property var screen
    required property var service

    property string outputId: String(screen.name || "")
    readonly property var decks: service ? service.toastDecksForOutput(outputId) : []
    readonly property alias deckInstances: deckRepeater
    readonly property real cardWidth: context.theme.metrics.panelWidth
    readonly property real edgeGap: context.theme.metrics.spaceUnit * 2
    readonly property real spacing: context.theme.metrics.spaceUnit * 2
    readonly property real swipeAndShadowRoom: 64

    property var rendered: []
    property var deckCache: ({})
    property real extent: 0
    property bool surfaceReady: false
    readonly property bool reducedMotion: context.settings && context.settings.values
                                          && context.settings.values.reducedMotion === true
    readonly property bool noticeActive: outputId !== "" && service && String(
                                             service.quietNoticeOutputId || "") === outputId
    readonly property bool noticeMapped: noticeActive || noticePresence.value > 0
    readonly property real decksTop: noticeActive ? quietNotice.implicitHeight + spacing : 0
    readonly property alias quietNotice: quietNotice
    readonly property alias inputArea: inputArea
    readonly property bool overlayVisible: rendered.length > 0 || noticeMapped

    onOverlayVisibleChanged: if (!overlayVisible)
                                 surfaceReady = false

    function syncDecks() {
        var cache = Object.assign({}, deckCache)
        for (var index = 0; index < decks.length; index++)
            cache[decks[index].key] = decks[index]
        deckCache = cache
        var next = Motion.merge(rendered, decks.map(function (deck) {
            return deck.key
        }))
        if (!Motion.sameEntries(next, rendered))
            rendered = next
        Qt.callLater(root.relayout)
    }

    function dropDeck(key) {
        rendered = Motion.drop(rendered, key)
        if (rendered.every(function (entry) {
            return entry.key !== key
        })) {
            var cache = Object.assign({}, deckCache)
            delete cache[key]
            deckCache = cache
        }
        Qt.callLater(root.relayout)
    }

    function isExiting(key) {
        for (var index = 0; index < rendered.length; index++)
            if (rendered[index].key === key)
                return rendered[index].exiting
        return true
    }

    function deckItem(key) {
        for (var index = 0; index < deckRepeater.count; index++) {
            var item = deckRepeater.itemAt(index)
            if (item && item.deckKey === key)
                return item
        }
        return null
    }

    function relayout() {
        var y = decksTop
        for (var index = 0; index < rendered.length; index++) {
            var entry = rendered[index]
            var item = deckItem(entry.key)
            if (!item || entry.exiting)
                continue
            item.targetY = y
            item.positioned = true
            y += item.layoutHeight + spacing
        }
        updateExtent()
    }

    function updateExtent() {
        var bottom = 0
        for (var index = 0; index < deckRepeater.count; index++) {
            var item = deckRepeater.itemAt(index)
            if (item)
                bottom = Math.max(bottom, item.y + item.height)
        }
        extent = bottom
    }

    onDecksChanged: syncDecks()
    onDecksTopChanged: Qt.callLater(root.relayout)
    Component.onCompleted: syncDecks()

    ScriptModel {
        id: deckKeys
        values: root.rendered.map(function (entry) {
            return entry.key
        })
    }

    PanelWindow {
        screen: root.screen
        visible: root.overlayVisible
        anchors {
            top: true
            right: true
        }
        margins {
            top: root.context.theme.metrics.barHeight + root.context.theme.metrics.spaceUnit * 2
            right: 0
        }
        exclusiveZone: 0
        aboveWindows: true
        focusable: false
        color: "transparent"
        implicitWidth: root.swipeAndShadowRoom + root.cardWidth + root.edgeGap
        implicitHeight: Math.max(1, root.screen.height - root.context.theme.metrics.barHeight
                                 - root.context.theme.metrics.spaceUnit * 4)
        mask: Region {
            item: inputArea
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "stillsuit.notifications"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Item {
            id: inputArea
            x: root.swipeAndShadowRoom
            y: root.decksTop
            width: root.cardWidth
            height: Math.max(1, root.extent - root.decksTop)
        }

        Connections {
            target: root.overlayVisible && !root.surfaceReady ? stack.Window.window : null
            function onFrameSwapped() {
                root.surfaceReady = true
            }
        }

        Item {
            id: stack
            x: root.swipeAndShadowRoom
            width: root.cardWidth
            height: parent.height

            SpringValue {
                id: noticePresence
                spring: root.noticeActive ? Motion.ENTER : Motion.EXIT
                from: 0
                target: root.noticeActive ? 1 : 0
                epsilon: 0.002
                instant: root.reducedMotion
                hold: !root.surfaceReady
            }

            QuietNotice {
                id: quietNotice

                x: parent.width - width
                visible: root.noticeMapped
                theme: root.context.theme
                quiet: root.service ? root.service.quietNoticeQuiet === true : false
                opacity: noticePresence.value
                scale: Motion.ENTER_SCALE + (1 - Motion.ENTER_SCALE) * noticePresence.value
                transformOrigin: Item.TopRight

                transform: Translate {
                    y: (noticePresence.value - 1) * root.context.theme.metrics.spaceUnit * 2
                }
            }

            Repeater {
                id: deckRepeater
                model: deckKeys

                NotificationDeck {
                    required property string modelData
                    surfaceReady: root.surfaceReady
                    context: root.context
                    service: root.service
                    deck: root.deckCache[modelData] || ({
                                                            key: modelData,
                                                            label: "",
                                                            rows: []
                                                        })
                    exiting: root.isExiting(modelData)
                    onLayoutHeightChanged: Qt.callLater(root.relayout)
                    onYChanged: root.updateExtent()
                    onHeightChanged: root.updateExtent()
                    onDrained: root.dropDeck(modelData)
                }
            }
        }
    }
}
