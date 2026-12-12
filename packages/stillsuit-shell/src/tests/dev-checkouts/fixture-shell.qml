import QtQuick
import Quickshell
import Quickshell.Io
import "plugins/dev-checkouts" as DevCheckouts
import "FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: root

    property int checks: 0
    property var panel: null
    property var activeRow: null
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

    function findAll(item, name, found) {
        found = found || []
        if (item.objectName === name || item.accessibleName === name)
            found.push(item)
        for (var child of item.children)
            findAll(child, name, found)
        return found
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
            verify(JSON.stringify(service.details(coin)) === JSON.stringify({
                                                                                instance: "1",
                                                                                checkout: "dev-server-1",
                                                                                branch: "dev/flake",
                                                                                database: "default"
                                                                            }), "project checkouts list their real instance, name, branch and database")
            verify(service.title(unlabeled) === "t3code/sd-channels", "branch fallback title")
            verify(service.details(unlabeled).branch === "" && service.details(unlabeled).database
                   === "7304-work", "branch-titled checkouts do not repeat the branch")
            verify(service.details(service.idle.filter(function (c) {
                return c.name === "broken"
            })[0]).instance === "", "missing instance stays empty")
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
            verify(String(widget.brandSource).endsWith("/brands/moberg.svg"), "chip brand mark")
            var panel = root.panel = create("plugins/dev-checkouts/Panel.qml", {
                                                context: fakeContext,
                                                service: service,
                                                screen: Quickshell.screens.length > 0
                                                        ? Quickshell.screens[0] : null,
                                                outputId: "fixture-output"
                                            })
            panel.open("{}")
            verify(panel.hostedPanel && panel.implicitHeight > 0, "panel lays out")

            var stopped = find(panel, "checkout-" + unlabeled.name)
            var active = find(panel, "checkout-" + coin.name)
            var broken = find(panel, "checkout-broken")
            root.activeRow = active
            verify(stopped && active && stopped.index < active.index && stopped.primary.length === 0,
                   "running and stopped rows are shown together in service order")
            verify(active.primary.length === 2 && find(active, "Open Dashboard for MCP-7160 COIN")
                   && find(active, "Open Dask for MCP-7160 COIN"),
                   "Dashboard and Dask are primary actions")
            verify(panel.countsLabel === "3 checkouts · 1 active" && find(panel, "checkout-counts")
                   && panel.populated, "counts header: " + panel.countsLabel)
            verify(findAll(panel, "Refresh dev checkouts").length === 1 && findAll(panel,
                                                                                   "checkout-refresh").length
                   === 1, "one refresh, in the header")
            verify(find(active, "checkout-details").item === null && find(stopped,
                                                                          "checkout-details").item
                   === null, "collapsed rows build no details")
            verify(find(broken, "checkout-details").item !== null && find(broken,
                                                                          "checkout-issue").text
                   === "checkout path or metadata is missing", "issue rows keep their warning line")
            panel.parent = stage.contentItem
            panel.visible = true
            var chevron = find(active, "checkout-chevron")
            verify(chevron.visible && chevron.name === "chevron-down",
                   "details are discoverable before hover without extra links")
            var caretX = -1
            for (const row of [stopped, active, find(panel, "checkout-broken")]) {
                const caret = find(row, "checkout-chevron")
                const control = find(row, "action-" + row.modelData)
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
            var details = find(active, "checkout-details")
            verify(details.item !== null && details.visible, "expanded row shows details")
            for (const [name, label, value] of [["detail-instance", "Instance", "1"],
                                                ["detail-checkout", "Checkout", "dev-server-1"],
                                                ["detail-database", "Database", "default"],
                                                ["detail-branch", "Branch", "dev/flake"]]) {
                const detail = find(details, name)
                verify(detail && detail.visible && detail.label === label && detail.value === value,
                       name + " shows its real value")
            }
            find(details, "detail-database").parent.ensurePolished()
            verify(details.width > active.width * 0.8 && find(details, "detail-database").mapToItem(
                       active, find(details, "detail-database").width, 0).x > caretX,
                   "details span the row")
            verify(findAll(panel, "Refresh dev checkouts").length === 1,
                   "expanded details add no refresh")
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
            var another = find(panel, "checkout-another")
            verify(widget.label === "2" && another && another.primary.length === 1 && find(panel,
                                                                                           "checkout-dev-server-1")
                   === active,
                   "each active checkout has its own links and kept rows survive a list change")
            verify(panel.countsLabel === "3 checkouts · 2 active", "counts follow the list")
            verify(find(panel, "Open Dashboard for Another project").trigger() && root.openedUrl
                   === "https://example.test/", "dashboard targeted the wrong checkout")
            panel.expandedName = "another"
            verify(find(another, "checkout-details").item !== null && find(panel,
                                                                           "Open Hub for Another project")
                   === null && find(panel, "Open Query for Another project") === null,
                   "secondary service links are not offered")
            panel.close()
            verify(panel.expandedName === "" && find(panel, "checkout-another") === another && find(
                       another, "checkout-details").item === null,
                   "closing keeps rows but drops their details")
            service.checkouts = original
            verify(panel.shown.length === 3 && find(panel, "checkout-another") === another
                   && panel.countsLabel === "3 checkouts · 2 active",
                   "a closed panel ignores list changes")
            panel.open("{}")
            verify(find(panel, "checkout-another") === null && find(panel, "checkout-dev-server-1")
                   === active && panel.countsLabel === "3 checkouts · 1 active",
                   "reopening applies the list without rebuilding kept rows")
            var before = service.checkouts
            service._apply(service._appliedText)
            verify(service.checkouts === before && service.lastError === "",
                   "an unchanged payload keeps the list")
            service.checkouts = []
            verify(!panel.populated, "empty checkout list treated as populated")
            service.checkouts = original
            root.activeRow = find(panel, "checkout-dev-server-1")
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
                root.verify(root.find(root.panel, "checkout-dev-server-1") === root.activeRow,
                            "refreshes with the same payload rebuilt checkout rows")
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
