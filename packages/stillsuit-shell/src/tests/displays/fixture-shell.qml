import QtQuick
import Quickshell
import Quickshell.Io
import "plugins/displays" as Displays
import "FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: root

    property int checks: 0
    property int stepIndex: 0
    property var panel: null
    readonly property string fixtureRoot: Quickshell.env("DISPLAYS_FIXTURE_ROOT")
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

    Timer {
        interval: 15000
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

    function create(path, properties) {
        var component = Qt.createComponent(path, Component.PreferSynchronous)
        verify(component.status === Component.Ready, path + ": " + component.errorString())
        var item = component.createObject(root, properties)
        verify(item !== null, path + " construction")
        return item
    }

    function external() {
        return service.externals[0]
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

    function fixtureRequest(args, next) {
        fixtureProcess.next = next
        fixtureProcess.command = [fixtureRoot + "/helper.sh"].concat(args)
        fixtureProcess.running = true
    }

    Process {
        id: fixtureProcess
        property var next: null
        onExited: function (exitCode) {
            if (exitCode !== 0)
                root.fail("fixture request exited " + exitCode)
            else if (next)
                next()
        }
    }

    function start() {
        try {
            verify(service.primary === "eDP-1" && service.externals.length === 1, "outputs parsed")
            verify(external().side === "above" && external().mode === "extend",
                   "initial arrangement")
            verify(service.summary() === "Extended across 2 displays", "summary: " + service.summary(
                       ))
            panel = create("plugins/displays/Panel.qml", {
                               context: fakeContext,
                               service: service,
                               screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null,
                               outputId: "eDP-1"
                           })
            panel.open("{}")
            verify(panel.hostedPanel && panel.centered === true && panel.implicitHeight > 0,
                   "centered hosted panel lays out")
            verify(panel.keepOnOutputFocusChange && panel.side === "above",
                   "default external selection")
            const only = findChild(panel, "displays-only")
            verify(only.label === "Use only DP-3", "single-output action names its target")
            findChild(panel, "displays-output-eDP-1").trigger()
            verify(only.label === "Laptop only" && panel.side === "below" && !service.acting,
                   "selecting the laptop reverses the reference without changing the layout")
            verify(service.move("DP-3", "DP-3", "left") === "invalid", "self reference refused")
            verify(service.extend("DP-3", "sideways") === "invalid", "unknown side refused")
            verify(service.mirror("eDP-1") === "invalid", "primary cannot be a target")
            verify(service.only("../x") === "invalid", "unknown output refused")
            verify(findChild(panel, "displays-move-left").trigger(), "move selected laptop")
            verify(service.pending("eDP-1", "move") && service.mirror("DP-3") === "busy",
                   "one change at a time")
            poll.start()
        } catch (error) {
            fail(error.message)
        }
    }

    readonly property var steps: [function () {
        verify(external().side === "right" && external().x === 168 && panel.side === "left",
               "only laptop moved")
        findChild(panel, "displays-output-DP-3").trigger()
        verify(panel.side === "right", "external relative to laptop")
        verify(service.mirror("DP-3") === "started", "mirror started")
    }, function () {
        verify(service.mirrorState.active && service.mirrorState.target === "DP-3", "mirroring")
        verify(external().mode === "mirror", "mirror shown")
        verify(service.summary() === "Mirroring to DP-3", "mirror summary")
        verify(service.extend("DP-3", "below") === "started", "extend from mirror")
    }, function () {
        verify(!service.mirrorState.active && external().side === "below", "mirror stopped, below")
        verify(findChild(panel, "displays-only").trigger(), "external only started")
    }, function () {
        verify(external().mode === "only" && !service.primaryOutput.enabled, "external only")
        verify(service.summary() === "DP-3 only", "only summary")
        verify(panel.inactive[0].name === "eDP-1", "disabled laptop stays selectable")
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
        verify(!panel.extended && service.summary() === "Laptop only" && findChild(panel,
                                                                                   "displays-output-DP-3")
               === null, "panel shows laptop only")
        service._apply('{"error": "status failed"}', 1, "status")
        verify(service.lastError === "status failed" && service.outputs.length === 1,
               "helper error kept with last good arrangement")
        service._apply('{"schema_version": 1, "primary": "eDP-1", "outputs": ['
                       + '{"name": "eDP-1", "primary": true, "enabled": true}]}', 0, "status")
        verify(service.lastError === "", "a good status read clears a status error")
    }]
    readonly property var errorSteps: [5]

    Timer {
        id: poll
        interval: 50
        repeat: true
        onTriggered: {
            if (service.acting || service.refreshing || fixtureProcess.running)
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
