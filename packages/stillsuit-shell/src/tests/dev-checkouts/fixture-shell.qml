import QtQuick
import Quickshell
import Quickshell.Io
import "plugins/dev-checkouts" as DevCheckouts
import "FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: root

    property int checks: 0
    property Window stage: Window {
        width: 420
        height: 600
    }
    property string openStatus: "ok"
    property string openedUrl: ""
    readonly property string fixtureRoot: Quickshell.env("DEV_CHECKOUTS_FIXTURE_ROOT")
    property var fakeContext: QtObject {
        property var theme: FixtureTheme.create()
        property var settings: QtObject {
            property var values: ({
                                      helperPath: root.fixtureRoot + "/helper.sh",
                                      refreshIntervalSec: 3600
                                  })
        }
        property var panels: QtObject {
            property string selectedId: ""
            property string selectedOutputId: ""
        }
        property var actions: QtObject {
            function openUrl(url) {
                root.openedUrl = url
                return root.openStatus
            }
            function surfaceToggle(pluginId, payloadJson) {
                return "ok"
            }
            function surfaceClose(pluginId) {
                return "ok"
            }
        }
    }

    DevCheckouts.Service {
        id: service
        context: root.fakeContext
        onLoadedChanged: if (loaded)
                             Qt.callLater(root.run)
    }

    Timer {
        interval: 10000
        running: true
        onTriggered: root.fail("helper output never loaded: " + service.lastError)
    }

    function verify(condition, message) {
        checks++
        if (!condition)
            throw new Error(message)
    }

    function fail(message) {
        console.error("DEV_CHECKOUTS_FIXTURE_FAIL " + message)
        Qt.exit(1)
    }

    function create(path, properties) {
        var component = Qt.createComponent(path, Component.PreferSynchronous)
        verify(component.status === Component.Ready, path + ": " + component.errorString())
        var item = component.createObject(root, properties)
        verify(item !== null, path + " construction")
        return item
    }

    function find(item, name) {
        if (item.objectName === name || item.accessibleName === name)
            return item
        for (var child of item.children) {
            var found = find(child, name)
            if (found)
                return found
        }
        return null
    }

    function run() {
        try {
            verify(service.checkouts.length === 3, "all checkouts parsed")
            verify(service.runningCount === 1 && service.running[0].name === "dev-server-1",
                   "running split")
            verify(service.idle.length === 2, "idle split")
            verify(service.checkouts[0].name === "t3code-e52c4300", "most recently used first")
            var coin = service.running[0]
            var unlabeled = service.idle.filter(function (c) {
                return c.name === "t3code-e52c4300"
            })[0]
            verify(service.title(coin) === "MCP-7160 COIN", "project is the title")
            verify(service.subtitle(coin) === "Instance 1 · Branch dev/flake",
                   "branch beside project")
            verify(service.title(unlabeled) === "t3code/sd-channels", "branch fallback title")
            verify(service.subtitle(unlabeled) === "Instance 8 · t3code-e52c4300 · db 7304-work",
                   "name and non-default checkpoint in subtitle")
            verify(service.title(service.idle.filter(function (c) {
                return c.name === "broken"
            })[0]) === "broken", "name fallback title")
            var live = service.liveLinks(coin)
            verify(live.length === 2 && live[0].name === "dashboard" && live[1].name === "dask",
                   "only running services get buttons, in devcli order")
            verify(service.isPrimary(live[0]) && !service.isPrimary(coin.links[2]),
                   "default primary links")
            verify(service.linkLabel(live[1]) === "Dask" && service.linkLabel({
                                                                                  name: "grafana"
                                                                              }) === "grafana",
                   "known and unknown link labels")

            root.openStatus = "invalid"
            verify(service.openLink({
                                        url: "file:///etc/passwd"
                                    }) === "invalid" && root.openedUrl === "file:///etc/passwd",
                   "host URL validation result is returned")
            root.openStatus = "unavailable"
            verify(service.openLink(live[1]) === "unavailable" && service.lastError
                   === "Couldn't open link: unavailable", "host launch failure is visible")
            root.openStatus = "ok"
            verify(service.openLink(live[1]) === "ok" && service.lastError === "",
                   "host accepted the link and cleared the error")
            verify(root.openedUrl === "http://100.64.0.2:8887", "host received the exact URL")

            var widget = create("plugins/dev-checkouts/Widget.qml", {
                                    context: fakeContext,
                                    service: service,
                                    outputId: "fixture-output"
                                })
            verify(widget.label === "1", "chip shows running count")
            verify(widget.iconName === "branch", "checkout branch icon")
            verify(String(widget.brandSource).endsWith("/assets/moberg.svg"), "chip brand mark")
            var panel = create("plugins/dev-checkouts/Panel.qml", {
                                   context: fakeContext,
                                   service: service,
                                   screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] :
                                                                           null,
                                   outputId: "fixture-output"
                               })
            panel.open("{}")
            verify(panel.hostedPanel && panel.implicitHeight > 0, "panel lays out")

            var stopped = find(panel, "checkout-" + unlabeled.name)
            var active = find(panel, "checkout-" + coin.name)
            verify(stopped && active && stopped.index < active.index && stopped.primary.length === 0,
                   "running and stopped rows are shown together in service order")
            verify(active.primary.length === 2 && active.others.length === 0,
                   "Dashboard and Dask are primary actions")
            panel.parent = stage.contentItem
            panel.visible = true
            var chevron = find(active, "checkout-chevron")
            verify(chevron.visible && chevron.name === "chevron-down",
                   "details are discoverable before hover without extra links")
            var caretX = -1
            for (const row of [stopped, active, find(panel, "checkout-broken")]) {
                const caret = find(row, "checkout-chevron")
                const control = find(row, "action-" + row.modelData.name)
                control.parent.ensurePolished()
                const x = caret.mapToItem(row, 0, 0).x
                verify(x > control.mapToItem(row, control.width, 0).x && (caretX < 0 || x
                                                                          === caretX),
                       "carets align to the right of all actions")
                caretX = x
            }
            verify(find(active, "MCP-7160 COIN, running, show details").trigger()
                   && active.expanded && chevron.name === "chevron-up" && chevron.mapToItem(active,
                                                                                            0, 0).x
                   === caretX, "opening by name turns the caret up in place")
            chevron.parent.clicked(null)
            verify(!active.expanded && chevron.visible && chevron.name === "chevron-down",
                   "clicking the caret closes the details")
            verify(find(panel, "action-broken").canActivate === false,
                   "broken checkout exposed a start action")
            var second = Object.assign({}, coin, {
                                           name: "another",
                                           project: "Another project",
                                           links: [
                                               {
                                                   name: "dashboard",
                                                   url: "https://example.test/",
                                                   state: "running"
                                               },
                                               {
                                                   name: "hub",
                                                   url: "https://example.test/hub",
                                                   state: "running"
                                               }
                                           ]
                                       })
            var original = service.checkouts
            service.checkouts = [coin, second, unlabeled]
            verify(widget.label === "2" && find(panel, "checkout-another").others.length === 1,
                   "each active checkout has its own links")
            verify(find(panel, "Open Dashboard for Another project").trigger() && root.openedUrl
                   === "https://example.test/", "dashboard targeted the wrong checkout")
            panel.expandedName = "another"
            verify(find(panel, "Open Hub for Another project").trigger() && root.openedUrl
                   === "https://example.test/hub", "secondary service link is unreachable")
            panel.close()
            verify(panel.expandedName === "" && !find(panel, "checkout-another"),
                   "hidden panel retained checkout delegates")
            service.checkouts = []
            verify(!panel.populated, "empty checkout list treated as populated")
            service.checkouts = original
            panel.open("{}")
            service._apply('{"schema_version": 2, "checkouts": []}')
            verify(service.lastError === "Unsupported dev co list schema"
                   && service.checkouts.length === 3, "unknown schema keeps last good list")
            service._apply('not json')
            verify(service.lastError === "Status helper returned invalid JSON", "invalid JSON")
            verify(widget.failing && widget.label === "", "chip shows failure without a count")

            verify(service.canResume(unlabeled) && !service.canResume(coin) && !service.canResume(
                       service.idle.filter(function (c) {
                           return c.name === "broken"
                       })[0]), "resume offered only for healthy stopped checkouts")
            service.actionError = "stale"
            verify(find(panel, "action-" + unlabeled.name).trigger(),
                   "resume started from its own row")
            verify(find(panel, "action-" + unlabeled.name).busy && !find(panel, "action-"
                                                                         + coin.name).canActivate,
                   "pending action was not confined to the selected checkout")
            verify(service.actionError === "", "starting an action clears the old action error")
            verify(service.acting && service.pending(unlabeled, "resume") && !service.pending(
                       unlabeled, "pause") && !service.pending(coin),
                   "pending state names one checkout and verb")
            verify(service.pause(coin) === "busy", "one action at a time")
            step = "resume"
            actionPoll.start()
        } catch (error) {
            fail(error.message)
        }
    }

    property string step: ""

    Timer {
        id: actionPoll
        interval: 100
        repeat: true
        onTriggered: {
            if (service.acting || service.refreshing)
                return
            try {
                if (root.step === "resume") {
                    root.verify(service.actionError === "", "resume succeeded: "
                                + service.actionError)
                    root.verify(service.pause({
                                                  name: "../x"
                                              }) === "invalid", "unsafe checkout names refused")
                    root.verify(service.pause(service.running[0]) === "started", "pause started")
                    root.step = "pause"
                    return
                }
                stop()
                root.verify(service.actionError
                            === "Pause dev-server-1: checkout dev-server-1 is not registered",
                            "action error survives the follow-up poll: " + service.actionError)
                root.verify(service.lastError === "" && !service.refreshQueued,
                            "follow-up poll succeeded")
                actionLog.reload()
                root.verify(actionLog.text().trim() === "resume t3code-e52c4300\npause dev-server-1",
                            "helper received verb and name: " + actionLog.text())
                console.log("DEV_CHECKOUTS_FIXTURE_OK " + root.checks + " checks")
                Qt.exit(0)
            } catch (error) {
                root.fail(error.message)
            }
        }
    }

    FileView {
        id: actionLog
        path: root.fixtureRoot + "/actions.txt"
        blockLoading: true
    }
}
