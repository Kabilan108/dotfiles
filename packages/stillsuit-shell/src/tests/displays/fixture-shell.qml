import QtQuick
import Quickshell
import Quickshell.Io
import "plugins/displays" as Displays
import "FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: root

    property int checks: 0
    property int stepIndex: 0
    property int pendingRenders: 0
    property var panel: null
    property var map: null
    property var before: null
    readonly property string fixtureRoot: Quickshell.env("DISPLAYS_FIXTURE_ROOT")
    readonly property string renderDir: Quickshell.env("DISPLAYS_FIXTURE_RENDER_DIR")
    property var fakeContext: QtObject {
        property var theme: FixtureTheme.create()
        property var compositor: QtObject {
            property var outputs: []
        }
        property var settings: QtObject {
            property var values: ({
                                      helperPath: root.fixtureRoot + "/helper.sh"
                                  })
        }
        property var panels: QtObject {
            property string selectedId: ""
            property string selectedOutputId: ""
        }
        property var actions: QtObject {
            function surfaceToggle(pluginId, payloadJson) {
                return "ok"
            }
            function surfaceClose(pluginId) {
                return "ok"
            }
        }
    }

    Displays.Service {
        id: service
        context: root.fakeContext
        onLoadedChanged: if (loaded)
                             Qt.callLater(root.start)
    }

    FloatingWindow {
        visible: true
        implicitWidth: root.fakeContext.theme.metrics.panelWidth + 48
        implicitHeight: 760
        color: root.fakeContext.theme.semantic.background.desktop

        Rectangle {
            id: stage
            width: root.fakeContext.theme.metrics.panelWidth + 48
            height: (root.panel ? root.panel.implicitHeight : 0) + 48
            color: root.fakeContext.theme.semantic.background.desktop
        }
    }

    Timer {
        interval: 20000
        running: true
        onTriggered: root.fail("timed out at step " + root.stepIndex + ": " + service.lastError)
    }

    function verify(condition, message) {
        checks++
        if (!condition)
            throw new Error(message)
    }

    function fail(message) {
        console.error("DISPLAYS_FIXTURE_FAIL " + message)
        Qt.exit(1)
    }

    function create(path, parent, properties) {
        var component = Qt.createComponent(path, Component.PreferSynchronous)
        verify(component.status === Component.Ready, path + ": " + component.errorString())
        var item = component.createObject(parent, properties)
        verify(item !== null, path + " construction")
        return item
    }

    function external() {
        return service.externals[0]
    }

    function output(name) {
        return service.outputs.find(o => o.name === name)
    }

    function relative(anchor) {
        const base = output(anchor)
        const out = {}
        service.outputs.filter(o => o.enabled).forEach(o => out[o.name] = [o.x - base.x, o.y
                                                                           - base.y].join(","))
        return JSON.stringify(out)
    }

    function findChild(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        var children = item.children || []
        for (var i = 0; i < children.length; i++) {
            var found = findChild(children[i], name)
            if (found)
                return found
        }
        return null
    }

    function tile(name) {
        return findChild(panel, "displays-output-" + name)
    }

    function grab(name) {
        const t = tile(name)
        const x = t.x + t.width / 2
        const y = t.y + t.height / 2
        return map.press(name, x, y) ? Qt.point(x, y) : null
    }

    function dragTo(name, start, raw) {
        const row = map.rects.find(r => r.name === name)
        verify(map.dragTo(start.x + (raw.x - row.x) * map.frozen.scale, start.y + (raw.y - row.y)
                          * map.frozen.scale), "drag " + name + " past the click slop")
    }

    function dropAt(name, raw) {
        const start = grab(name)
        verify(start !== null && service.dragging, "drag " + name + " starts")
        dragTo(name, start, raw)
        verify(findChild(panel, "displays-landing").visible, "landing outline shown for " + name)
        verify(map.release(), "drop " + name)
    }

    function render(name) {
        if (renderDir === "")
            return
        pendingRenders++
        stage.grabToImage(function (result) {
            result.saveToFile(root.renderDir + "/" + name + ".png")
            root.pendingRenders--
        }, Qt.size(stage.width * 2, stage.height * 2))
    }

    function fixtureRequest(args, next) {
        fixtureProcess.next = next
        fixtureProcess.command = [fixtureRoot + "/helper.sh"].concat(args)
        fixtureProcess.running = true
    }

    Process {
        id: fixtureProcess
        property var next: null
        onExited: function (exitCode) {
            const next = fixtureProcess.next
            fixtureProcess.next = null
            if (exitCode !== 0)
                root.fail("fixture request exited " + exitCode)
            else if (next)
                next()
        }
    }

    function start() {
        try {
            verify(service.primary === "eDP-1" && service.externals.length === 1, "outputs parsed")
            verify(external().y === -1080 && external().mode === "extend", "initial arrangement")
            verify(service.summary() === "Extended across 2 displays", "summary: " + service.summary(
                       ))
            panel = create("plugins/displays/Panel.qml", stage, {
                               context: fakeContext,
                               service: service,
                               screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null,
                               outputId: "eDP-1",
                               x: 24,
                               y: 24
                           })
            panel.width = Qt.binding(() => panel.implicitWidth)
            panel.height = Qt.binding(() => panel.implicitHeight)
            panel.visible = true
            panel.open("{}")
            map = findChild(panel, "displays-map")
            verify(panel.hostedPanel && panel.centered === true && panel.implicitHeight > 0,
                   "centered hosted panel lays out")
            verify(panel.keepOnOutputFocusChange && panel.extended && map.width > 0,
                   "default external selection")
            verify(findChild(panel, "displays-move-left") === null, "direction buttons are gone")
            verify(findChild(panel, "displays-arrange-message").text === "Drag to arrange",
                   "arrange hint")
            verify(!findChild(panel, "displays-undo").enabled && service.undo() === "empty",
                   "nothing to undo")
            const only = findChild(panel, "displays-only")
            verify(only.label === "Use only DP-3", "single-output action names its target")
            tile("eDP-1").trigger()
            verify(only.label === "Laptop only" && !service.acting,
                   "selecting the laptop does not change the layout")
            verify(service.extend("eDP-1") === "invalid", "primary cannot be extended")
            verify(service.mirror("eDP-1") === "invalid", "primary cannot be a target")
            verify(service.only("../x") === "invalid", "unknown output refused")
            verify(service.arrange([
                                       {
                                           name: "eDP-1",
                                           x: 0,
                                           y: 0
                                       }
                                   ], "eDP-1") === "invalid", "incomplete arrangement refused")

            const start = grab("eDP-1")
            verify(start !== null && map.dragTo(start.x + 2, start.y + 1) === false,
                   "movement under the slop is a click")
            verify(!map.release() && !service.dragging && !service.acting,
                   "a click applies nothing")
            verify(service.refreshing, "the panel's status read is still in flight")
            dropAt("eDP-1", Qt.point(2100, -1000))
            verify(service.statusStale, "the in-flight status read cannot overwrite the move")
            verify(service.pending("eDP-1", "arrange") && service.mirror("DP-3") === "busy",
                   "one change at a time")
            verify(map.locked && grab("DP-3") === null && !service.dragging,
                   "no drag while an action runs")
            verify(tile("eDP-1").x > tile("DP-3").x, "map shows the drop while it applies")
            poll.start()
        } catch (error) {
            fail(error.message)
        }
    }

    readonly property var steps: [function () {
        verify(external().x === 168 && output("eDP-1").x === 2088 && output("eDP-1").y === -1080,
               "laptop snapped to the right of DP-3: " + relative("DP-3"))
        verify(findChild(panel, "displays-arrange-message").text === "Moved Laptop",
               "moved message names the laptop")
        verify(service.canUndo && findChild(panel, "displays-undo").trigger(), "undo started")
    }, function () {
        verify(output("eDP-1").x === 0 && output("eDP-1").y === 0 && !service.canUndo,
               "undo restored the laptop")
        verify(findChild(panel, "displays-arrange-message").text === "Drag to arrange",
               "hint after undo")
        tile("DP-3").trigger()
        verify(panel.selected.name === "DP-3", "external selected")
        verify(service.mirror("DP-3") === "started", "mirror started")
    }, function () {
        verify(service.mirrorState.active && service.mirrorState.target === "DP-3", "mirroring")
        verify(external().mode === "mirror", "mirror shown")
        verify(service.summary() === "Mirroring to DP-3", "mirror summary")
        verify(service.extend("DP-3") === "started", "extend from mirror")
    }, function () {
        verify(!service.mirrorState.active && external().y === -1080 && external().x === 168,
               "mirror stopped, external left where it was")

        verify(findChild(panel, "displays-only").trigger(), "external only started")
    }, function () {
        verify(external().mode === "only" && !service.primaryOutput.enabled, "external only")
        verify(service.summary() === "DP-3 only", "only summary")
        verify(panel.inactive[0].name === "eDP-1", "disabled laptop stays selectable")
        verify(!map.draggable && !panel.arrangeable, "a single display cannot be dragged")
        panel.selectedName = "eDP-1"
        verify(findChild(panel, "displays-only").trigger(), "laptop only started")
    }, function () {
        verify(external().mode === "off" && service.primaryOutput.enabled, "laptop only")
        verify(service.summary() === "Laptop only", "laptop summary")
        panel.selectedName = ""
        verify(panel.selected.primary && panel.inactive[0].name === "DP-3",
               "prefer the active laptop")
        fixtureRequest(["fixture-fail-next", "systemd-run"], function () {
            verify(service.mirror("DP-3") === "started", "failing mirror started")
        })
    }, function () {
        verify(service.lastError === "fixture systemd-run failure", "mirror error shown")
        verify(external().enabled && external().mode === "extend",
               "arrangement re-read after the failed mirror")
        verify(service.only("DP-3") === "started", "only started again")
    }, function () {
        verify(!service.primaryOutput.enabled, "laptop off before unplug")
        fixtureRequest(["fixture-unplug", "DP-3"], function () {
            service.refresh()
        })
    }, function () {
        verify(service.primaryOutput.enabled && !service.hasExternal,
               "laptop turned back on after its only external was unplugged")
        verify(!panel.extended && service.summary() === "Laptop only" && tile("DP-3") === null,
               "panel shows laptop only")
        fixtureRequest(["fixture-plug", "DP-11", "1920", "1080", "168", "-1080"], function () {
            fixtureRequest(["fixture-plug", "DP-13", "1920", "1080", "2256", "212"], function () {
                service.refresh()
            })
        })
    }, function () {
        verify(service.enabledOutputs.length === 3 && !service.canUndo, "three displays read")
        verify(relative("eDP-1") === '{"eDP-1":"0,0","DP-11":"168,-1080","DP-13":"2256,212"}',
               "starting layout: " + relative("eDP-1"))
        render("displays-start")
    }, function () {
        dropAt("DP-13", Qt.point(-1730, -1060))
    }, function () {
        verify(relative("DP-11") === '{"eDP-1":"-168,1080","DP-11":"0,0","DP-13":"-1920,0"}',
               "DP-13 beside DP-11: " + relative("DP-11"))
        verify(findChild(panel, "displays-arrange-message").text === "Moved DP-13",
               "moved message names the output")
        const start = grab("eDP-1")
        dragTo("eDP-1", start, Qt.point(-940, 30))
        verify(findChild(panel, "displays-guide").visible, "centre guide shown")
        verify(tile("eDP-1").x < tile("DP-11").x, "the lifted tile follows the pointer")
        render("displays-dragging")
    }, function () {
        verify(map.release(), "laptop dropped")
    }, function () {
        verify(relative("eDP-1") === '{"eDP-1":"0,0","DP-11":"1128,-1080","DP-13":"-792,-1080"}',
               "laptop centred beneath the Dells: " + relative("eDP-1"))
        verify(service.history.length === 2, "two moves to undo")
        render("displays-arranged")
    }, function () {
        before = output("DP-11").x
        tile("DP-11").forceActiveFocus()
        verify(map.handleKey("DP-11", Qt.Key_Right) && service.pending("DP-11", "arrange"),
               "arrow key applies a move")
    }, function () {
        verify(output("DP-11").x > before && service.history.length === 3,
               "arrow moved DP-11 right: " + relative("eDP-1"))
        verify(service.undo() === "started", "undo the arrow move")
    }, function () {
        verify(output("DP-11").x === before && service.history.length === 2, "arrow move undone")
        fixtureRequest(["fixture-ignore-position", "DP-13"], function () {
            dropAt("DP-13", Qt.point(output("DP-11").x + 1920, output("DP-11").y))
        })
    }, function () {
        verify(service.lastError.indexOf("niri placed DP-13") === 0, "failed apply shown: "
               + service.lastError)
        verify(relative("eDP-1") === '{"eDP-1":"0,0","DP-11":"1128,-1080","DP-13":"-792,-1080"}',
               "map back on the real positions: " + relative("eDP-1"))
        verify(service.proposed === null && service.history.length === 2,
               "a failed move leaves nothing new to undo")
        verify(findChild(panel, "displays-arrange-message").text === "Drag to arrange",
               "a failed move does not claim to have moved")
        before = {
            tileX: tile("DP-11").x,
            x: output("DP-11").x,
            y: output("DP-11").y
        }
        fixtureRequest(["fixture-move", "DP-11", String(before.x + 300), String(before.y)], function (
            ) {

            verify(service.refresh() === "started", "status read in flight")
            const start = grab("DP-13")
            verify(start !== null && service.dragging, "drag during a refresh")
            dragTo("DP-13", start, Qt.point(-700, -1300))
        })
    }, function () {
        verify(output("DP-11").x === before.x && tile("DP-11").x === before.tileX && map.frozen
               !== null, "status read held back while dragging")
        verify(service.refreshQueued, "status read queued for after the drag")
        map.cancelDrag()
        verify(!service.dragging && map.frozen === null, "drag cancelled")
    }, function () {
        verify(output("DP-11").x === before.x + 300 && !service.canUndo,
               "outside change applied after the drag and cleared undo")
        verify(findChild(panel, "displays-arrange-message").text === "Drag to arrange",
               "hint after outside change")
        const toggle = findChild(panel, "displays-laptop-toggle")
        verify(toggle.visible && toggle.label === "Laptop off",
               "laptop toggle offered with two Dells")
        verify(map.handleKey("DP-11", Qt.Key_Left), "a move to undo")
    }, function () {
        verify(service.canUndo, "undo available before the laptop turns off")
        render("displays-laptop-on")
    }, function () {
        before = JSON.stringify(["DP-11", "DP-13"].map(name => [output(name).x, output(name).y]))
        verify(findChild(panel, "displays-laptop-toggle").trigger() && service.pending("eDP-1",
                                                                                       "primary-off"),
               "laptop off started")
    }, function () {
        const toggle = findChild(panel, "displays-laptop-toggle")
        verify(!service.primaryOutput.enabled && service.enabledExternalCount === 2,
               "laptop off, both Dells on")
        verify(JSON.stringify(["DP-11", "DP-13"].map(name => [output(name).x, output(name).y])) === before,
               "the Dells kept their positions")
        verify(!service.canUndo, "undo cleared when the enabled set changed")
        verify(toggle.visible && toggle.label === "Laptop on" && tile("eDP-1") === null,
               "toggle offers to turn the laptop back on")
        verify(service.summary() === "Extended across 2 displays", "summary without the laptop")
        render("displays-laptop-off")
    }, function () {
        verify(service.laptopOff() === "invalid", "laptop already off")
        verify(findChild(panel, "displays-laptop-toggle").trigger(), "laptop on started")
    }, function () {
        verify(service.primaryOutput.enabled && JSON.stringify(["DP-11", "DP-13"].map(name
                                                                                      => [output(
                                                                                             name).x, output(
                                                                                          name).y]))
               === before, "laptop back on, Dells untouched")
        verify(findChild(panel, "displays-laptop-toggle").label === "Laptop off", "toggle label")
        verify(service.laptopOn() === "invalid", "laptop already on")
        verify(service.laptopOff() === "started", "laptop off again")
    }, function () {
        verify(!service.primaryOutput.enabled, "laptop off before the Dells go")
        fixtureRequest(["fixture-unplug", "DP-11"], function () {
            fixtureRequest(["fixture-unplug", "DP-13"], function () {
                service.refresh()
            })
        })
    }, function () {
        verify(service.primaryOutput.enabled && !service.hasExternal,
               "laptop turned back on after both Dells were unplugged")
        verify(!panel.laptopToggleShown && service.laptopOff() === "invalid",
               "no laptop toggle without two externals")
        service._apply('{"schema_version": 1, "primary": "DP-1", "outputs": ['
                       + '{"name": "DP-1", "primary": true, "enabled": true, "x": 0, "y": 0, "width": 1920, "height": 1080},'
                       + '{"name": "DP-2", "primary": false, "enabled": true, "x": 1920, "y": 0, "width": 1920, "height": 1080},'
                       + '{"name": "HDMI-A-1", "primary": false, "enabled": true, "x": -1920, "y": 0, "width": 1920, "height": 1080}]}',
                       0, "status")
        verify(service.enabledExternalCount === 2 && !panel.laptopToggleShown && !findChild(panel,
                                                                                            "displays-laptop-toggle").visible,
               "no laptop toggle when the primary is an ordinary monitor")
        service._apply('{"error": "status failed"}', 1, "status")
        verify(service.lastError === "status failed" && service.outputs.length === 3,
               "helper error kept with last good arrangement")
        service._apply('{"schema_version": 1, "primary": "eDP-1", "outputs": ['
                       + '{"name": "eDP-1", "primary": true, "enabled": true}]}', 0, "status")
        verify(service.lastError === "", "a good status read clears a status error")
    }]
    readonly property var errorSteps: [6, 17, 18, 19]

    Timer {
        id: poll
        interval: 50
        repeat: true
        onTriggered: {
            if (service.acting || service.refreshing || fixtureProcess.running
                    || root.pendingRenders > 0)
                return
            try {
                if (root.errorSteps.indexOf(root.stepIndex) === -1)
                    root.verify(service.lastError === "", "step " + root.stepIndex + ": "
                                + service.lastError)

                root.steps[root.stepIndex]()
                root.stepIndex++
                if (root.stepIndex === root.steps.length) {
                    stop()
                    console.log("DISPLAYS_FIXTURE_OK " + root.checks + " checks")
                    Qt.exit(0)
                }
            } catch (error) {
                stop()
                root.fail(error.message)
            }
        }
    }
}
