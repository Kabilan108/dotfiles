import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "ui" as Ui
import "plugins/builtin/battery" as Battery
import "plugins/builtin/bar" as Bar
import "design_lab" as Lab
import "tests/FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: root
    property int checks: 0
    property var testScreens: Quickshell.screens
    property var publicPanels: null
    property string pointerPhase: "loading"
    HostContext {
        id: contexts
        surfaceRouter: testRouter
        actionsSource: testActions
    }
    IpcFacade {
        id: testActions
        surfaceRouter: testRouter
    }
    property var barPressAreas: []
    property var barContext: ({
                                  theme: root.theme,
                                  actions: contexts.actionsComponent.createObject(root),
                                  settings: {
                                      values: {
                                          shadowMode: false
                                      }
                                  },
                                  registerBarPressProbe: function (area, outputId) {
                                      root.barPressAreas.push(area)
                                  }
                              })
    Component {
        id: barWidget
        Ui.ShellBarCluster {
            objectName: "fixture-switch"
            required property var context
            required property string outputId
            theme: context.theme
            label: "Switch"
            onClicked: context.actions.surfaceToggle("b", JSON.stringify({
                                                                             outputId: outputId
                                                                         }))
        }
    }
    Bar.Bar {
        id: fixtureBar
        context: root.barContext
        outputScreens: root.testScreens
        panelAnchors: testRouter.barAnchorFacade
        widgetRegistrations: [
            {
                component: barWidget,
                context: root.barContext,
                manifest: {
                    id: "fixture.switch"
                },
                defaultSection: "left"
            },
            {
                component: barWidget,
                context: root.barContext,
                manifest: {
                    id: "fixture.next"
                },
                defaultSection: "left"
            }
        ]
    }
    property var theme: FixtureTheme.create()
    property var batteryContext: ({
                                      theme: root.theme,
                                      services: {
                                          get: function (id) {
                                              return null
                                          }
                                      },
                                      actions: {
                                          surfaceClose: function (id) {}
                                      }
                                  })
    Battery.Panel {
        id: batteryPanel
        context: root.batteryContext
        screen: Quickshell.screens[0]
        outputId: screen.name
        service: ({
                      available: true,
                      present: true,
                      percentage: 58,
                      charging: true,
                      low: false,
                      pending: false,
                      discharging: false,
                      stateLabel: "Charging",
                      timeText: "17h 20m"
                  })
    }
    PanelWindow {
        id: testBar
        screen: Quickshell.screens[0]
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: 28
        exclusiveZone: 0
        visible: tooltip.hovering
        Item {
            id: tooltipTarget
            width: 30
            height: 28
        }
        Ui.ShellBarTooltip {
            id: tooltip
            theme: root.theme
            target: tooltipTarget
            text: "windrunner · 79%"
        }
    }
    function named(item, name) {
        if (item.objectName === name)
            return item
        var children = item.children || []
        for (var i = 0; i < children.length; i++) {
            var result = named(children[i], name)
            if (result)
                return result
        }
        return null
    }
    function pressBar(x) {
        var area = root.barPressAreas.length > 0 ? root.barPressAreas[0] : null
        verify(area !== null, "bar dismiss area registered through the fixture context")
        area.handlePress(x, 14)
        var cluster = named(area.parent, "fixture-switch")
        if (cluster === null)
            return
        var point = area.mapToItem(cluster, x, 14)
        if (point.x >= 0 && point.y >= 0 && point.x < cluster.width && point.y < cluster.height)
            cluster.clicked()
    }
    Timer {
        id: layoutCheck
        interval: 700
        onTriggered: {
            try {
                var track = root.named(batteryPanel, "battery-charge-bar")
                var summary = root.named(batteryPanel, "battery-estimate")
                root.verify(track && track.width >= 180 && track.fillWidth === track.width * 58
                            / 100, "long battery summary preserves charge graphic")
                root.verify(summary && !summary.truncated && summary.text === "17h 20m until full"
                            && summary.width <= track.width * 0.58, "estimate fits beside the sun")
                var percentage = root.named(batteryPanel, "battery-percentage")
                root.verify(Qt.colorEqual(percentage.color, root.theme.semantic.signal.charging),
                            "charging colors percentage as well as icon")
                batteryPanel.service = {
                    available: true,
                    low: true,
                    charging: false,
                    percentage: 10
                }
                root.verify(Qt.colorEqual(percentage.color, root.theme.semantic.status.danger),
                            "low battery keeps danger precedence")
                root.verify(tooltip.popupWindow && tooltip.popupWindow.visible,
                            "tooltip renders in separate popup")
                const anchor = tooltip.popupWindow.anchor
                root.verify(anchor.rect.width === tooltipTarget.width && anchor.edges
                            === Edges.Bottom && anchor.gravity === Edges.Bottom,
                            "tooltip centers on the hovered key")
                const tip = root.named(tooltip.popupWindow.contentItem, "bar-tooltip-label")
                root.verify(tip && tip.width >= tip.implicitWidth && !tip.truncated && tip.lineCount
                            === 1, "short tooltip keeps its entire label on one line")
                tooltip.hovering = false
                root.verify(!tooltip.showing, "hover exit dismisses tooltip")
                testBar.visible = false
                var host = testRouter.panelHosts[testCompositor.focusedOutputId]
                root.verify(host.height === host.screen.height,
                            "host uses the full output despite the production bar's exclusive zone")
                root.verify(batteryPanel.mapToItem(null, 0, 0).y === root.theme.metrics.barHeight
                            + root.theme.metrics.barOuterGap + 3 * root.theme.metrics.spaceUnit,
                            "panel sits three theme spaces below the bar")
                var content = batteryPanel.parent
                var edge = 3 * root.theme.metrics.spaceUnit
                root.verify(content.x === host.width - content.width - edge,
                            "anchorless panel keeps the right-edge fallback")
                host.present(batteryPanel, host.width / 2)
                root.verify(Math.abs(content.x - (host.width / 2 - content.width / 2)) < 1,
                            "panel centers under its bar anchor")
                host.present(batteryPanel, 10)
                root.verify(content.x === edge, "left-edge anchor clamps inside the output")
                host.present(batteryPanel, host.width - 10)
                root.verify(content.x === host.width - content.width - edge,
                            "right-edge anchor clamps inside the output")
                host.dismiss(batteryPanel)
                root.verify(host.visible && !host.shown && host.mask === host.emptyRegion,
                            "empty host has no input region")
                var area = root.barPressAreas.find(function (item) {
                    return item && item.visible
                })
                var first = root.named(area.parent, "fixture-switch")
                var nextAnchor = testRouter.panelAnchorX("fixture.next",
                                                         testCompositor.focusedOutputId)
                var start = first.mapToItem(area, 0, 0)
                var end = first.mapToItem(area, first.width, first.height)
                root.verify(start.y === 0 && end.y === area.height, "widget reaches both bar edges")
                root.verify(Math.abs(end.x + first.width / 2 + root.theme.metrics.barOuterGap - nextAnchor)
                            < 0.01, "adjacent widget targets meet without a gap")
                testRouter.open("a", "")
                root.pointerPhase = "ready"
            } catch (error) {
                console.error("PANEL_HOST_FAIL", error, error.stack)
                Qt.exit(1)
            }
        }
    }
    QtObject {
        id: testCompositor
        property string focusedOutputId: Quickshell.screens[0].name
    }
    QtObject {
        id: testCatalog
        property bool loaded: true
        property var entries: ({
                                   a: entry("a"),
                                   b: entry("b"),
                                   transient: entry("transient")
                               })
        function entry(id) {
            return {
                manifest: {
                    id: id,
                    keepLoaded: id !== "transient",
                    kinds: ["panel"],
                    scope: {
                        panel: "per-output"
                    },
                    dependencies: []
                }
            }
        }
        function has(id) {
            return entries[id] !== undefined
        }
        function get(id) {
            return entries[id]
        }
        function isEnabled(id) {
            return has(id)
        }
        function hasKind(id, kind) {
            return has(id) && kind === "panel"
        }
        function primarySurfaceKind(id) {
            return has(id) ? "panel" : ""
        }
        function entryPointUrl(entry, kind) {
            return entry.manifest.id
        }
    }
    QtObject {
        id: delayedComponent
        property int status: Component.Loading
        function createObject(parent, properties) {
            return panelComponent.createObject(parent, properties)
        }
        function errorString() {
            return "test error"
        }
        function destroy() {
        }
    }
    Component {
        id: panelComponent
        Rectangle {
            color: "#ff9995"
            required property var context
            required property var screen
            required property string outputId
            readonly property bool hostedPanel: true
            property bool centered: false
            property bool keepOnOutputFocusChange: false
            property bool opened: false
            implicitWidth: 380
            implicitHeight: 200
            visible: false
            function open(payload) {
                opened = true
            }
            function close() {
                opened = false
            }
        }
    }
    SurfaceRouter {
        id: testRouter
        catalog: testCatalog
        compositor: testCompositor
        screens: root.testScreens
        componentFactory: function (url, mode) {
            if (url === "b" && delayedComponent && delayedComponent.status === Component.Loading)
                return delayedComponent
            return {
                status: Component.Ready,
                createObject: function (parent, properties) {
                    return panelComponent.createObject(parent, properties)
                }
            }
        }
    }
    Variants {
        model: root.testScreens
        PanelHost {
            required property var modelData
            screen: modelData
            outputId: modelData.name
            theme: root.theme
            router: testRouter
        }
    }
    function verify(value, message) {
        checks++
        if (!value)
            throw new Error(message)
    }
    IpcHandler {
        target: "panel-host-test"
        function phase(): string {
            return root.pointerPhase
        }
        function press(x: string): string {
            try {
                root.pressBar(Number(x))
                return "ok"
            } catch (error) {
                console.error("PANEL_HOST_FAIL", error, error.stack)
                Qt.exit(1)
                return "error"
            }
        }
        function checkPointer(step: string): string {
            try {
                var host = testRouter.panelHosts[testCompositor.focusedOutputId]
                if (step === "widget") {
                    root.verify(testRouter.isOpen("b") && testRouter.presentedId === "b"
                                && host.shown && host.mask === host.panelRegion,
                                "real widget click switches panels without background dismissal")
                } else {
                    root.verify(!host.shown && root.publicPanels.selectedId === ""
                                && testRouter.activeId === "" && testRouter.pendingCount("b") === 0,
                                "real bar background press clears the panel and pending routing")
                    console.log("PANEL_HOST_OK", root.checks)
                    Qt.callLater(Qt.quit)
                }
                return "ok"
            } catch (error) {
                console.error("PANEL_HOST_FAIL", error, error.stack)
                Qt.exit(1)
                return "error"
            }
        }
    }
    Timer {
        id: removalCheck
        interval: 100
        onTriggered: {
            try {
                var host = testRouter.panelHosts[testCompositor.focusedOutputId]
                root.verify(Object.keys(testRouter.panelHosts).length === 1,
                            "removed output releases host")
                root.verify(host.shown && testRouter.placementOutputId("a")
                            === testCompositor.focusedOutputId,
                            "open panel moves to surviving output")
                testRouter.dismissPanels()
                host.present(batteryPanel)
                tooltip.hovering = true
                layoutCheck.start()
            } catch (error) {
                console.error("PANEL_HOST_FAIL", error, error.stack)
                Qt.exit(1)
            }
        }
    }
    Timer {
        interval: 100
        running: true
        onTriggered: {
            try {
                verify(Object.keys(testRouter.panelHosts).length === 2, "one host per output")
                root.publicPanels = contexts.panelsFacadeComponent.createObject(root)
                var host = testRouter.panelHosts[testCompositor.focusedOutputId]
                verify(testRouter.open("a", "") === "ok", "open first panel")
                verify(host.exclusionMode === ExclusionMode.Ignore,
                       "panel geometry is in output coordinates")
                var first = host.panelContent
                verify(first && first.opened && host.shown, "first panel displayed")
                first.centered = true
                var point = first.mapToItem(host.contentItem, 0, 0)
                verify(Math.abs(point.x * 2 + first.width - host.width) <= 1 && Math.abs(point.y
                                                                                         * 2 + first.height
                                                                                         - host.height)
                       <= 1, "centered on output")
                first.centered = false
                verify(first.parent.y === host.edge && first.parent.x === host.width - first.width
                       - host.edge, "default remains top right")
                verify(testRouter.open("b", "") === "ok", "request delayed replacement")
                verify(host.panelContent === first && first.opened,
                       "outgoing stays during compilation")
                verify(root.publicPanels.selectedId === "a",
                       "selection follows displayed panel during replacement")
                testRouter.toggle("b", "")
                verify(testRouter.activeId === "a" && first.opened,
                       "canceling replacement retains active outgoing panel")
                var trace = testRouter.trace
                verify(!trace.enabled && trace.count === 0, "tracing starts disabled")
                trace.start()
                testRouter.open("b", "")
                trace.start()
                delayedComponent.status = Component.Ready
                verify(trace.count === 0, "a delayed open cannot leak across tracing sessions")
                var second = host.panelContent
                verify(second !== first && second.opened && !first.opened, "atomic replacement")
                verify(root.publicPanels.selectedId === "b",
                       "selection transfers when replacement is displayed")
                verify(!testRouter.isOpen("a") && testRouter.isOpen("b"), "single active panel")
                testRouter.toggle("a", "")
                verify(host.panelContent === first && first.opened, "one-click cached switch")
                testRouter.interruptForBanner(Quickshell.screens[1].name)
                verify(first.opened, "other-output toast does not dismiss")
                testRouter.interruptForBanner(testCompositor.focusedOutputId)
                verify(!host.shown && !first.opened, "same-output toast dismisses")
                testRouter.open("a", "")
                var otherId = Quickshell.screens[1].name
                var otherHost = testRouter.panelHosts[otherId]
                first.keepOnOutputFocusChange = true
                testCompositor.focusedOutputId = otherId
                verify(host.shown && testRouter.isOpen("a"), "layout survives a focus change")
                testCompositor.focusedOutputId = host.outputId
                first.keepOnOutputFocusChange = false
                testCompositor.focusedOutputId = otherId
                verify(!host.shown, "ordinary panel closes on a focus change")
                testCompositor.focusedOutputId = host.outputId
                testRouter.open("a", "")
                testRouter.toggle("a", JSON.stringify({
                                                          outputId: otherId
                                                      }))
                verify(!host.shown && otherHost.shown, "same plugin transfers outputs on one click")
                verify(testRouter.placementOutputId("a") === otherId,
                       "clicked output owns placement")
                testRouter.toggle("a", JSON.stringify({
                                                          outputId: testCompositor.focusedOutputId
                                                      }))
                verify(host.shown && !otherHost.shown, "cross-output return closes previous host")
                testRouter.open("a", "")
                testRouter.dismissPanels()
                verify(!host.shown && testRouter.pendingCount("a") === 0,
                       "outside dismissal clears routing")
                testRouter.barAnchorFacade.set("a", testCompositor.focusedOutputId, function () {
                    return 640
                })
                testRouter.open("a", "")
                verify(host.anchorCenterX === 640,
                       "router delivers the bar anchor to the presenting host")
                testRouter.dismissPanels()
                var oldResolver = function () {
                    return 320
                }
                var replacementResolver = function () {
                    return 960
                }
                testRouter.barAnchorFacade.set("a", testCompositor.focusedOutputId, oldResolver)
                testRouter.barAnchorFacade.set("a", testCompositor.focusedOutputId,
                                               replacementResolver)
                testRouter.barAnchorFacade.clear("a", testCompositor.focusedOutputId, oldResolver)
                verify(testRouter.panelAnchorX("a", testCompositor.focusedOutputId) === 960,
                       "retired slot cannot clear its replacement anchor")
                testRouter.barAnchorFacade.set("a", testCompositor.focusedOutputId, function () {
                    throw new Error("broken resolver")
                })
                testRouter.open("a", "")
                verify(host.anchorCenterX === -1, "broken anchor resolver falls back")
                testRouter.dismissPanels()
                testRouter.barAnchorFacade.clear("a", testCompositor.focusedOutputId)
                testRouter.open("a", "")
                verify(host.anchorCenterX === -1, "cleared anchor falls back")
                testRouter.dismissPanels()
                testRouter.open("b", "")
                verify(trace.presented > 0, "trace follows the presented route")
                trace.service = testRouter
                testRouter.unload("b")
                verify(!host.shown, "unload removes host content")
                verify(!trace.presented && !trace.service && !trace.panel.subject,
                       "unload drops the frame and service observers")
                var countAfterUnload = trace.count
                trace.updated("snapshot")
                verify(trace.count === countAfterUnload, "unloaded panels cannot receive updates")
                testRouter.open("transient", "")
                testRouter.close("transient")
                verify(testRouter.contributionState("transient", "panel") === "unloaded",
                       "hosted panel with keepLoaded false unloads on close")
                testRouter.open("a", JSON.stringify({
                                                        outputId: otherId
                                                    }))
                root.testScreens = [Quickshell.screens[0]]
                removalCheck.start()
            } catch (error) {
                console.error("PANEL_HOST_FAIL", error, error.stack)
                Qt.exit(1)
            }
        }
    }
}
