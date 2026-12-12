import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "plugins/builtin/dictation" as Dictation
import "tests/FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: root

    readonly property string renderDir: Quickshell.env("DICTATION_FIXTURE_RENDER_DIR") || ""
    readonly property string themePath: Quickshell.env("DICTATION_FIXTURE_THEME") || ""
    readonly property string interPath: Quickshell.env("STILLSUIT_FIXTURE_INTER_FONT") || ""
    readonly property double fixedNow: new Date(2030, 0, 7, 15, 0, 0).getTime()
    property int checks: 0
    property int pendingRenders: 0
    property var closed: []
    property var copied: []
    property int refreshes: 0
    property int launches: 0

    property var stage: Window {
        width: 420
        height: 640
        visible: true
        color: "#0b0b10"
    }

    property FileView themeFile: FileView {
        path: root.themePath
        blockLoading: true
        printErrors: true
    }

    FontLoader {
        id: interFont

        source: root.interPath !== "" ? "file://" + root.interPath : ""
    }

    property var fakeContext: QtObject {
        property var theme: FixtureTheme.create()
        property var panels: ({
                                  selectedId: ""
                              })
        property var settings: QtObject {
            property var values: ({
                                      reducedMotion: true
                                  })
        }
        property var actions: QtObject {
            function surfaceClose(pluginId) {
                root.closed.push(pluginId)
                return "ok"
            }
        }
    }

    property var fakeService: QtObject {
        property bool configured: true
        property bool connected: true
        property string state: "idle"
        property string guiPath: "/fixture/bin/dictator-gui"
        property var dictator: QtObject {
            property string durationText: "0:04"
        }
        property var recent: []
        property string recentStatus: "ready"
        property string errorMessage: ""

        function refreshRecent() {
            root.refreshes++
            return "started"
        }
        function openWindow() {
            if (guiPath.charAt(0) !== "/")
                return "unconfigured"
            root.launches++
            return "started"
        }
        function copyText(text) {
            var value = String(text || "")
            if (value === "")
                return "empty"
            root.copied.push(value)
            return "copied"
        }
    }

    function verify(condition, message) {
        checks++
        if (!condition)
            throw new Error(message)
    }

    function collect(item, name, out) {
        var result = out || []
        if (!item)
            return result
        if (item.objectName === name)
            result.push(item)
        var children = item.children || []
        for (var index = 0; index < children.length; index++)
            collect(children[index], name, result)
        return result
    }

    function shown(item, name) {
        return collect(item, name).filter(function (entry) {
            return entry.visible && visibleChain(entry)
        })
    }

    function visibleChain(item) {
        for (var node = item; node; node = node.parent) {
            if (!node.visible)
                return false
            if (node === panelHost)
                return true
        }
        return true
    }

    function texts(item, out) {
        var result = out || []
        if (!item || !item.visible)
            return result
        if (item.text !== undefined && typeof item.text === "string" && item.text !== "")
            result.push(item.text)
        var children = item.children || []
        for (var index = 0; index < children.length; index++)
            texts(children[index], result)
        return result
    }

    function at(hours, minutes) {
        return new Date(2030, 0, 7, hours, minutes, 0).toISOString()
    }

    function sampleRows() {
        return [
                    {
                        id: 42,
                        timestamp: at(14, 32),
                        durationMs: 21227,
                        text: "Ship the panel\n\nafter the review lands."
                    },
                    {
                        id: 41,
                        timestamp: new Date(2030, 0, 6, 9, 5, 0).toISOString(),
                        durationMs: 75400,
                        text: "Long dictation that keeps going so the row has to stop after two lines rather than growing without bound and pushing the rest of the history out of the panel, which would hide the newer rows."
                    },
                    {
                        id: 40,
                        timestamp: new Date(2029, 11, 28, 18, 40, 0).toISOString(),
                        durationMs: 900,
                        text: "   "
                    }
                ]
    }

    Dictation.Widget {
        id: barWidget
        parent: root.stage.contentItem
        context: root.fakeContext
        service: root.fakeService
        outputId: "fixture-output"
    }

    Item {
        id: panelHost

        parent: root.stage.contentItem
        x: 24
        y: 24
        width: root.fakeContext.theme.metrics.panelWidth
        height: 600
    }

    Component.onCompleted: Qt.callLater(run)

    function makePanel(context) {
        var component = Qt.createComponent("plugins/builtin/dictation/Panel.qml",
                                           Component.PreferSynchronous)
        verify(component.status === Component.Ready, "panel: " + component.errorString())
        var panel = component.createObject(panelHost, {
                                               context: context,
                                               service: fakeService,
                                               screen: null,
                                               outputId: "fixture-output"
                                           })
        verify(panel !== null, "panel construction")
        panel.visible = true
        panel.nowMs = fixedNow
        return panel
    }

    function run() {
        try {
            fakeService.recent = sampleRows()
            var panel = makePanel(fakeContext)
            panel.open("")
            panel.nowMs = fixedNow
            verify(refreshes === 1, "opening refreshes history")
            verify(collect(panel, "dictation-plate").length === 1, "the panel sits on a Duet plate")

            var visible = texts(panel)
            verify(visible.indexOf("Dictation") >= 0, "title: " + visible.join("|"))
            verify(["Ready", "Recent", "RECENT"].every(function (word) {
                return visible.indexOf(word) < 0
            }), "no idle chrome: " + visible.join("|"))
            verify(shown(panel, "dictation-status").length === 0, "idle has no status")

            var rows = shown(panel, "dictation-row")
            verify(rows.length === 3, "every recent transcript is a row: " + rows.length)
            verify(rows[0].transcript === "Ship the panel after the review lands.",
                   "transcripts collapse to one paragraph")
            verify(shown(rows[0], "dictation-meta")[0].text === "14:32 · 21s",
                   "today's row shows clock time and duration")
            verify(shown(rows[1], "dictation-meta")[0].text === "Yesterday 09:05 · 1m 15s",
                   "yesterday's row says so")
            verify(shown(rows[2], "dictation-meta")[0].text === "28 Dec · 1s",
                   "older rows show a date")
            var longText = shown(rows[1], "dictation-transcript")[0]
            verify(longText.maximumLineCount === 2 && longText.elide === Text.ElideRight,
                   "long transcripts stop at two lines")

            var copyAction = shown(rows[0], "dictation-copy")[0]
            verify(copyAction.canActivate && shown(rows[0], "dictation-copy-glyph")[0].name === "copy",
                   "rows offer copy")
            verify(copyAction.Accessible.name === "Copy transcript from 14:32",
                   "copy accessible name")
            verify(copyAction.trigger() && copied.length === 1 && copied[0]
                   === "Ship the panel\n\nafter the review lands.", "copy keeps the original text")
            verify(shown(rows[0], "dictation-copy-glyph")[0].name === "check" && shown(rows[0],
                                                                                       "dictation-meta")[0].text
                   === "Copied" && copyAction.Accessible.name === "Copied transcript from 14:32",
                   "copy shows visible feedback")
            verify(shown(rows[1], "dictation-copy-glyph")[0].name === "copy",
                   "feedback stays on the copied row")

            var keyboardRow = shown(rows[1], "dictation-copy")[0]
            keyboardRow.keyboardFocused = true
            verify(keyboardRow.focusVisible, "keyboard focus is visible on a row")
            verify(keyboardRow.handleKey(Qt.Key_Return, 0, false) && copied.length === 2,
                   "Return copies the focused row")
            verify(shown(rows[1], "dictation-copy-glyph")[0].name === "check" && shown(rows[0],
                                                                                       "dictation-copy-glyph")[0].name
                   === "copy", "feedback moves to the latest copy")
            keyboardRow.keyboardFocused = false
            var silent = shown(rows[2], "dictation-copy")[0]
            verify(!silent.canActivate && shown(rows[2], "dictation-copy-glyph").length === 0 && shown(rows[2],
                                                                                                       "dictation-transcript")[0].text
                   === "No speech was transcribed", "an empty transcript has nothing to copy")

            var open = shown(panel, "dictation-open")[0]
            verify(open && open.Accessible.name === "Open the Dictator app" && texts(open).indexOf(
                       "Open") >= 0, "open button names the app")
            verify(String(shown(open, "dictation-open-glyph")[0].source).indexOf("data:image/svg")
                   === 0, "open button draws the launch glyph")
            verify(open.trigger() && launches === 1 && closed.length === 1 && closed[0]
                   === "stillsuit.dictation", "open launches the app and closes the panel")
            fakeService.guiPath = "dictator-gui"
            verify(shown(panel, "dictation-open").length === 0, "a relative app path hides open")
            fakeService.guiPath = "/fixture/bin/dictator-gui"

            var statuses = [["recording", "Recording · 0:04"], ["transcribing", "Transcribing"],
                            ["typing", "Pasting"], ["error", "Last recording failed"]]
            statuses.forEach(function (entry) {
                fakeService.state = entry[0]
                var status = shown(panel, "dictation-status")
                verify(status.length === 1 && status[0].text === entry[1], entry[0] + " status")
                if (entry[0] === "transcribing" || entry[0] === "typing")
                    verify(Qt.colorEqual(barWidget.contentColor,
                                         fakeContext.theme.semantic.status.info)
                           && barWidget.tooltipText === entry[1], entry[0] + " bar activity")
            })
            fakeService.state = "idle"
            fakeService.connected = false
            verify(shown(panel, "dictation-status")[0].text === "Daemon not running",
                   "offline daemon status")
            verify(shown(panel, "dictation-row").length === 3, "history stays readable offline")
            fakeService.connected = true

            fakeService.errorMessage = "error: daemon refused toggle"
            verify(texts(shown(panel, "dictation-error")[0]).indexOf(
                       "error: daemon refused toggle") >= 0, "action errors are shown")
            fakeService.errorMessage = ""

            fakeService.recentStatus = "error"
            verify(shown(panel, "dictation-history-stale").length === 1,
                   "a failed refresh over existing rows is noted")
            fakeService.recent = []
            var empty = shown(panel, "dictation-empty")[0]
            verify(empty && empty.mode === "error" && empty.title === "Couldn't read history"
                   && empty.actionLabel === "Retry", "history error with retry")
            var before = refreshes
            empty.actionRequested()
            verify(refreshes === before + 1, "retry refreshes history")
            fakeService.recentStatus = "loading"
            verify(empty.mode === "loading" && empty.title === "Reading history", "loading state")
            fakeService.recentStatus = "ready"
            verify(empty.mode === "empty" && empty.title === "No dictations yet", "empty history")
            fakeService.configured = false
            verify(empty.title === "Dictator is not configured" && shown(panel,
                                                                         "dictation-status").length
                   === 0, "unconfigured state")
            fakeService.configured = true

            panel.close()
            verify(panel.copiedKey === "", "closing clears copy feedback")
            panel.destroy()

            if (themeFile.text() !== "")
                renderDuet()
            else
                finish()
        } catch (error) {
            console.error("DICTATION_PANEL_FIXTURE_FAIL", error)
            Qt.exit(1)
        }
    }

    property var duetPanel: null

    function renderDuet() {
        var theme = JSON.parse(themeFile.text())
        verify(theme.metrics.panelWidth === 354, "render uses the Duet theme")
        if (interFont.status === FontLoader.Ready)
            theme.typography.bodyFamily = interFont.name
        panelHost.width = theme.metrics.panelWidth
        fakeService.state = "idle"
        fakeService.connected = true
        fakeService.recentStatus = "ready"
        fakeService.recent = sampleRows()
        duetPanel = makePanel({
                                  theme: theme,
                                  settings: fakeContext.settings,
                                  actions: fakeContext.actions
                              })
        duetPanel.height = Qt.binding(function () {
            return duetPanel.implicitHeight
        })
        shown(shown(duetPanel, "dictation-row")[0], "dictation-copy")[0].trigger()
        renderTimer.start()
    }

    Timer {
        id: renderTimer

        interval: 400
        onTriggered: {
            root.render(root.duetPanel, "duet-dictation", function () {
                root.fakeService.state = "transcribing"
                busyTimer.start()
            })
        }
    }

    Timer {
        id: busyTimer

        interval: 300
        onTriggered: {
            root.render(root.duetPanel, "duet-dictation-busy")
            root.finish()
        }
    }

    function render(item, name, after) {
        if (renderDir === "") {
            if (after)
                after()
            return
        }
        pendingRenders++
        item.grabToImage(function (result) {
            result.saveToFile(root.renderDir + "/" + name + ".png")
            root.pendingRenders--
            if (after)
                after()
        }, Qt.size(item.width * 2, item.height * 2))
    }

    function finish() {
        if (pendingRenders > 0) {
            Qt.callLater(finish)
            return
        }
        console.log("DICTATION_PANEL_FIXTURE_OK checks=" + checks)
        Qt.quit()
    }
}
