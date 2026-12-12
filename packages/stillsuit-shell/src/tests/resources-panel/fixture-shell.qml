import QtQuick
import Quickshell
import Quickshell.Io
import "plugins/builtin/resources" as Resources

ShellRoot {
    id: root

    property int checks: 0
    property int step: 0
    property bool ticking: false
    property var panel: null
    property var steps: []
    property int pendingRenders: 0
    readonly property string fixtureDir: Quickshell.env("RESOURCES_FIXTURE_DIR")
    readonly property string renderDir: Quickshell.env("RESOURCES_FIXTURE_RENDER_DIR")
    readonly property var theme: JSON.parse(themeFile.text())
    readonly property var remoteFleet: ({
                                            self: "laptop",
                                            machines: {
                                                laptop: {
                                                    role: "laptop",
                                                    canAccess: ["fixture-pc"]
                                                },
                                                "fixture-pc": {
                                                    role: "agent-worker",
                                                    canAccess: []
                                                }
                                            }
                                        })
    readonly property var localFleet: ({
                                           self: "fixture-pc",
                                           machines: {
                                               "fixture-pc": {
                                                   role: "agent-worker",
                                                   canAccess: []
                                               }
                                           }
                                       })

    property FileView themeFile: FileView {
        path: Quickshell.env("RESOURCES_FIXTURE_THEME")
        blockLoading: true
        printErrors: true
    }

    property var context: QtObject {
        property var theme: root.theme
        property var settings: QtObject {
            property var values: ({
                                      reducedMotion: true
                                  })
        }
    }

    Resources.ResourceService {
        id: resources

        property int localRequests: 0
        property int remoteRequests: 0

        context: root.context
        statPath: root.fixtureDir + "/stat-a"
        memoryPath: root.fixtureDir + "/meminfo"
        collectorFile.path: root.fixtureDir + "/missing-collector.py"

        function refreshLocal() {
            localRequests++
            return "started"
        }

        function refreshRemote() {
            remoteRequests++
            return "started"
        }
    }

    FloatingWindow {
        id: window

        visible: true
        implicitWidth: 420
        implicitHeight: 1400
        color: root.theme.semantic.background.canvas

        Rectangle {
            id: stage

            width: root.theme.metrics.panelWidth + 48
            height: (root.panel ? root.panel.implicitHeight : 0) + 56
            color: root.theme.semantic.background.desktop

            Item {
                id: holder

                x: 24
                y: 20
                width: root.theme.metrics.panelWidth
                height: root.panel ? root.panel.implicitHeight : 0
            }
        }
    }

    Timer {
        id: ticker

        interval: 120
        repeat: true
        running: false
        onTriggered: root.tick()
    }

    Component.onCompleted: Qt.callLater(root.start)

    function verify(condition, message) {
        checks++
        if (!condition)
            throw new Error(message)
    }

    function findItem(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        var children = item.children || []
        for (var index = 0; index < children.length; index++) {
            var result = findItem(children[index], name)
            if (result)
                return result
        }
        return null
    }

    function visibleBars(meter) {
        var graph = findItem(meter, "gauge-graph")
        var count = 0
        for (var index = 0; index < graph.children.length; index++) {
            var child = graph.children[index]
            if (child.visible && child.width > 0 && child.objectName === "")
                count++
        }
        return count
    }

    function plateOrder() {
        var column = findItem(panel, "resources-plates")
        var plates = []
        for (var index = 0; index < column.children.length; index++) {
            var child = column.children[index]
            if (String(child.objectName).indexOf("resources-plate-") === 0 && child.visible)
                plates.push(child)
        }
        plates.sort(function (left, right) {
            return left.y - right.y
        })
        return plates.map(function (plate) {
            return plate.objectName.replace("resources-plate-", "")
        })
    }

    function host(key) {
        return findItem(panel, "resources-host-" + key)
    }

    function snapshot(cpu, gpu, extra) {
        return JSON.stringify(Object.assign({
                                                schemaVersion: 1,
                                                cpuPercent: cpu,
                                                memoryPercent: 41,
                                                memoryUsedBytes: 52 * 1073741824,
                                                memoryTotalBytes: 128 * 1073741824,
                                                cpuTemperature: 54,
                                                load: [3.2, 2.8, 2.1],
                                                cores: 32,
                                                pressure: {
                                                    cpu: 0.2,
                                                    memory: 0,
                                                    io: 0
                                                },
                                                gpus: [
                                                    {
                                                        name: "NVIDIA GeForce RTX 5090",
                                                        percent: gpu,
                                                        usedBytes: 5.4 * 1073741824,
                                                        totalBytes: 32 * 1073741824,
                                                        temperature: 41
                                                    }
                                                ]
                                            }, extra || {}))
    }

    function localSnapshot(extra) {
        return JSON.stringify(Object.assign({
                                                schemaVersion: 1,
                                                cpuPercent: 30,
                                                memoryPercent: 48,
                                                memoryUsedBytes: 15.2 * 1073741824,
                                                memoryTotalBytes: 32 * 1073741824,
                                                cpuTemperature: 47,
                                                load: [1.24, 1.1, 0.9],
                                                cores: 16,
                                                pressure: {
                                                    cpu: 0.4,
                                                    memory: 0,
                                                    io: 1.6
                                                },
                                                gpus: []
                                            }, extra || {}))
    }

    function fixtureSeries(base, swing, length) {
        var values = []
        for (var index = 0; index < length; index++)
            values.push(Math.max(0, Math.min(100, base + swing * (((index * 7) % 11) - 5) / 5)))
        return values
    }

    function resetService(fleet) {
        resources.fleet = fleet
        resources.localSnapshot = null
        resources.remoteSnapshot = null
        resources.localError = ""
        resources.remoteError = ""
        resources.localRefreshing = false
        resources.remoteRefreshing = false
        resources.localUpdatedAt = 0
        resources.remoteUpdatedAt = 0
        resources.localHistory = {
            cpu: [],
            memory: [],
            load: []
        }
        resources.remoteHistory = {
            cpu: [],
            memory: [],
            load: [],
            gpus: []
        }
    }

    function openPanel() {
        if (panel) {
            panel.close()
            panel.destroy()
        }
        var component = Qt.createComponent("plugins/builtin/resources/Panel.qml",
                                           Component.PreferSynchronous)
        verify(component.status === Component.Ready, "panel compiles: " + component.errorString())
        panel = component.createObject(holder, {
                                           context: root.context,
                                           service: resources,
                                           screen: {
                                               height: 1400
                                           },
                                           outputId: "fixture-output"
                                       })
        verify(panel !== null, "panel construction")
        panel.visible = true
        panel.open("{}")
    }

    function render(name) {
        if (renderDir === "")
            return
        pendingRenders++
        var target = renderDir + "/" + name + ".png"
        stage.grabToImage(function (result) {
            result.saveToFile(target)
            pendingRenders--
        }, Qt.size(stage.width * 2, stage.height * 2))
    }

    function start() {
        try {
            verify(theme.metrics.panelWidth === 354, "fixture renders the Duet theme")
            resources.refreshTimer.running = false
            resetService(remoteFleet)

            resources.statPath = fixtureDir + "/stat-a"
            resources.previousTotal = 0
            resources.sampleLocal()
            verify(resources.localHistory.cpu.length === 0,
                   "the first CPU tick has no delta and records no reading")
            verify(resources.localHistory.memory.length === 1 && resources.localHistory.memory[0]
                   === 75, "memory reading is recorded")
            resources.statPath = fixtureDir + "/stat-b"
            resources.sampleLocal()
            verify(resources.localHistory.cpu.length === 1 && resources.localHistory.cpu[0] === 50,
                   "a measured CPU delta is recorded")
            resources.statPath = fixtureDir + "/stat-bad"
            resources.sampleLocal()
            verify(resources.localHistory.cpu.length === 1, "a malformed CPU read adds no reading")
            resources.refreshDetails()
            verify(resources.localHistory.cpu.length === 1 && resources.localHistory.memory.length
                   === 3, "an out-of-cadence refresh does not add readings")
            verify(resources.localRequests === 1 && resources.remoteRequests === 1,
                   "fixture collectors are stubbed")
            verify(!resources.localCollector.running && !resources.remoteCollector.running,
                   "fixture never starts a collector or ssh")

            var list = []
            for (var index = 0; index < 60; index++)
                list = resources.appendReading(list, index)
            verify(list.length === resources.historyLength && list[0] === 60
                   - resources.historyLength && list[list.length - 1] === 59,
                   "history keeps only the newest readings")
            verify(resources.appendReading(list, null) === list && resources.appendReading(list,
                                                                                           NaN) === list,
                   "missing values are not recorded")

            verify(resources.applySnapshot(snapshot(23, null), true), "PC snapshot accepted")
            verify(resources.remoteHistory.cpu.length === 1 && resources.remoteHistory.gpus.length
                   === 1 && resources.remoteHistory.gpus[0].compute.length === 0
                   && resources.remoteHistory.gpus[0].vram.length === 1,
                   "missing GPU utilization is not recorded")
            verify(Math.abs(resources.remoteHistory.load[0] - 10) < 0.001,
                   "load history is one-minute load per core")
            verify(resources.applySnapshot(localSnapshot(), false), "local snapshot accepted")
            verify(resources.localHistory.cpu.length === 1 && resources.localHistory.load.length
                   === 1, "local snapshots add load but not CPU readings")
            verify(!resources.applySnapshot('{"schemaVersion":1}', true)
                   && resources.remoteHistory.cpu.length === 1, "rejected samples add no history")
        } catch (error) {
            fail(error)
            return
        }
        steps = [stepLocalLeads, stepNoShuffle, stepRefreshPc, stepNoShuffleCheck, stepReopenPcLeads,
                 stepHotCheck, stepLost, stepLostCheck, stepDisconnected, stepDisconnectedCheck,
                 stepStaleRefreshing, stepStaleCheck, stepLocalOnly, stepLocalOnlyCheck, stepFinish]
        ticker.start()
    }

    function stepLocalLeads() {
        resetService(remoteFleet)
        resources.localHistory = {
            cpu: fixtureSeries(30, 9, 38),
            memory: fixtureSeries(48, 2, 38),
            load: fixtureSeries(8, 2, 12)
        }
        resources.applySnapshot(localSnapshot(), false)
        resources.remoteHistory = {
            cpu: fixtureSeries(20, 6, 9),
            memory: fixtureSeries(41, 1, 9),
            load: fixtureSeries(9, 2, 9),
            gpus: [
                {
                    compute: fixtureSeries(5, 3, 9),
                    vram: fixtureSeries(17, 0, 9)
                }
            ]
        }
        resources.remoteSnapshot = JSON.parse(snapshot(23, 4))
        resources.remoteUpdatedAt = Date.now() - 2000
        openPanel()
    }

    function stepNoShuffle() {
        verify(JSON.stringify(plateOrder()) === '["local","remote"]',
               "the busier laptop leads on open: " + JSON.stringify(plateOrder()))
        verify(host("local").status === "live" && host("remote").status === "fresh",
               "fresh hosts report live and fresh")

        var cpu = findItem(host("local"), "host-cpu")
        verify(visibleBars(cpu) === 38, "laptop CPU graph draws one bar per reading")
        var gpu = findItem(host("remote"), "host-gpu-compute")
        verify(visibleBars(gpu) === 9, "PC GPU graph draws only the readings it has")
        verify(!cpu.hot && !gpu.hot, "calm readings are not highlighted")
        var calm = Qt.tint(theme.semantic.content.muted, Qt.rgba(Qt.color(
                                                                     theme.semantic.accent.primary).r,
                                                                 Qt.color(theme.semantic.accent.primary).g,
                                                                 Qt.color(theme.semantic.accent.primary).b,
                                                                 0.65))
        verify(Qt.colorEqual(cpu.graphColor, calm), "calm graphs tint toward the accent: "
               + cpu.graphColor)
        var graphs = ["host-cpu", "host-load", "host-memory"].map(function (name) {
            return findItem(findItem(host("local"), name), "gauge-graph")
        }).concat(["host-cpu", "host-gpu-compute", "host-gpu-vram"].map(function (name) {
            return findItem(findItem(host("remote"), name), "gauge-graph")
        }))
        verify(graphs[0].width > 120, "graphs take the free row width: " + graphs[0].width)
        verify(graphs.every(function (graph) {
            return Math.abs(graph.width - graphs[0].width) < 0.5 && Math.abs(graph.mapToItem(panel, 0,
                                                                                             0).x - graphs[0].mapToItem(
                                                                                 panel, 0, 0).x)
                    < 0.5
        }), "every graph in the panel starts and ends at the same x")
        verify(findItem(host("local"), "host-gpu-compute") === null,
               "laptop GPU telemetry stays hidden")
        verify(findItem(host("remote"), "host-load").valueText === "3.20" && findItem(host("remote"),
                                                                                      "host-load").detail
               === "32 cores", "load is shown as the one-minute average with core count")
        verify(findItem(host("remote"), "host-memory").detail === "52 / 128 GiB" && findItem(host(
                                                                                                 "remote"),
                                                                                             "host-gpu-vram").detail
               === "5.4 / 32 GiB", "memory details use readable precision")
        render("01-laptop-leads")
    }

    function stepRefreshPc() {
        resources.applySnapshot(snapshot(97, 96), true)
        resources.remoteRefreshing = true
    }

    function stepNoShuffleCheck() {
        verify(JSON.stringify(plateOrder()) === '["local","remote"]',
               "a refresh that makes the PC busier does not reorder an open panel")
        verify(host("remote").status === "refreshing", "refreshing PC shows its sweep")
        resources.remoteRefreshing = false
    }

    function stepReopenPcLeads() {
        verify(resources.remoteLeads(), "the busy PC would lead the next opening")
        panel.close()
        openPanel()
    }

    function stepHotCheck() {
        verify(JSON.stringify(plateOrder()) === '["remote","local"]',
               "the busiest host leads on the next opening")
        var remote = host("remote")
        var gpu = findItem(remote, "host-gpu-compute")
        var cpu = findItem(remote, "host-cpu")
        var memory = findItem(remote, "host-memory")
        verify(gpu.hot && cpu.hot && !memory.hot, "only readings above 85% turn warm")
        verify(String(gpu.graphColor) === String(theme.semantic.intensity.elevated),
               "hot graphs use the warm intensity role")
        verify(String(memory.graphColor) !== String(theme.semantic.intensity.elevated),
               "calm graphs keep the calm color")
        render("02-pc-busy-leads")
    }

    function stepLost() {
        resources.remoteError = "fixture-pc didn't respond. Try refreshing."
        resources.remoteUpdatedAt = Date.now() - 12.5 * 60000
        panel.close()
        openPanel()
    }

    function stepLostCheck() {
        verify(JSON.stringify(plateOrder()) === '["local","remote"]',
               "an unreachable PC never leads")
        var remote = host("remote")
        verify(remote.status === "lost" && remote.statusText() === "Unreachable · 12m old",
               "a failed refresh keeps the last sample and says how old it is: " + remote.statusText(
                   ))
        verify(!findItem(remote, "host-gpu-compute").hot && !remote.current,
               "an old sample is dimmed rather than highlighted")
        verify(findItem(remote, "host-error").visible, "the failure reason is shown")
        verify(String(findItem(remote, "host-status").color) !== String(
                   theme.semantic.intensity.elevated),
               "failure states leave the warm color to high load")
        render("03-pc-unreachable-last-sample")
    }

    function stepDisconnected() {
        resetService(remoteFleet)
        resources.localHistory = {
            cpu: fixtureSeries(18, 6, 38),
            memory: fixtureSeries(52, 2, 38),
            load: fixtureSeries(6, 2, 20)
        }
        resources.applySnapshot(localSnapshot(), false)
        resources.remoteError = "Couldn't read fixture-pc. Try refreshing."
        panel.close()
        openPanel()
    }

    function stepDisconnectedCheck() {
        var remote = host("remote")
        verify(remote.status === "disconnected" && remote.statusText() === "Unreachable",
               "an unreachable PC without a sample says so")
        verify(!findItem(remote, "host-cpu").visible, "no gauges are drawn without a reading")
        render("04-pc-disconnected")
    }

    function stepStaleRefreshing() {
        resources.remoteError = ""
        resources.remoteSnapshot = JSON.parse(snapshot(40, 12))
        resources.remoteHistory = {
            cpu: [40],
            memory: [41],
            load: [10],
            gpus: [
                {
                    compute: [12],
                    vram: [17]
                }
            ]
        }
        resources.remoteUpdatedAt = Date.now() - 95000
    }

    function stepStaleCheck() {
        var remote = host("remote")
        verify(remote.status === "stale" && remote.statusText() === "Updated 1m ago",
               "an old sample is marked stale: " + remote.statusText())
        verify(visibleBars(findItem(remote, "host-cpu")) === 1,
               "a single reading draws a single bar")
        render("05-pc-stale-single-reading")
    }

    function stepLocalOnly() {
        resetService(localFleet)
        resources.localHistory = {
            cpu: fixtureSeries(62, 25, 38),
            memory: fixtureSeries(71, 3, 38),
            load: fixtureSeries(40, 10, 30)
        }
        resources.applySnapshot(localSnapshot({
                                                  deviceKind: "desktop",
                                                  load: [14.2, 12.0, 9.3],
                                                  cores: 32,
                                                  pressure: {
                                                      cpu: 12.4,
                                                      memory: 0,
                                                      io: 0.3
                                                  }
                                              }), false)
        resources.localHistory = Object.assign({}, resources.localHistory, {
                                                   cpu: resources.localHistory.cpu.concat(
                                                            [91]).slice(1)
                                               })
        panel.close()
        openPanel()
    }

    function stepLocalOnlyCheck() {
        verify(JSON.stringify(plateOrder()) === '["local"]', "local-only shows one plate")
        var local = host("local")
        verify(findItem(local, "host-cpu").hot && findItem(local, "host-cpu").percent === 91,
               "local CPU uses the newest bar reading")
        verify(local.pressureRole("cpu") === "warning" && local.pressure("cpu") === "12%"
               && local.pressure("io") === "0.3%" && local.pressure("memory") === "0%",
               "stall values keep useful precision")
        render("06-local-only-hot")
    }

    function stepFinish() {
        if (pendingRenders > 0)
            return "pending"
        panel.close()
        verify(resources.panelOutputs.length === 0, "closing the panel stops detailed sampling")
        console.log("RESOURCES_PANEL_FIXTURE_OK checks=" + checks)
        Qt.quit()
        return "done"
    }

    function tick() {
        if (ticking)
            return
        ticking = true
        try {
            if (pendingRenders > 0) {
                ticking = false
                return
            }
            if (step >= steps.length) {
                ticker.stop()
            } else if (steps[step]() !== "pending") {
                step++
            }
        } catch (error) {
            fail(error)
        }
        ticking = false
    }

    function fail(error) {
        ticker.stop()
        console.error("RESOURCES_PANEL_FIXTURE_FAIL " + error)
        Qt.quit()
    }
}
