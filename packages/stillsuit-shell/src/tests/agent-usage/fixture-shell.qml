import QtQuick
import QtQuick.Window
import Quickshell
import "plugins/builtin/agent-usage" as AgentUsage
import "plugins/builtin/agent-usage/Usage.js" as Usage
import "tests/FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: root

    readonly property bool visualMode: Quickshell.env("STILLSUIT_AGENT_USAGE_VISUAL") === "1"
    property int checks: 0
    property int refreshes: 0
    property var lastForce: null
    property var stage: Window {
        width: 420
        height: 1000
        visible: false
    }
    property var fakeContext: QtObject {
        property var theme: FixtureTheme.create()
        property var settings: QtObject {
            property var values: ({
                                      helperPath: ""
                                  })
        }
        property var panels: QtObject {
            function isOpen(pluginId) {
                return false
            }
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
    property var fakeModel: QtObject {
        property int revision: 1
        property string updatedAt: "2030-01-01T00:00:00+00:00"
        property var accounts: [
            {
                id: "codex-default",
                provider: "codex",
                source: "default",
                label: "Default",
                plan: "Pro",
                identity: "fixture@example.com",
                status: "ready",
                statusText: "",
                windows: [
                    {
                        id: "primary",
                        label: "5 hour",
                        used: 0.96,
                        resetsAt: "2030-01-01T05:00:00+00:00"
                    },
                    {
                        id: "secondary",
                        label: "Weekly",
                        used: 0.91,
                        resetsAt: "2030-01-08T00:00:00+00:00"
                    }
                ]
            },
            {
                id: "codex-rani",
                provider: "codex",
                source: "shadow",
                label: "rani",
                plan: "Free",
                identity: "shadow@example.com",
                status: "ready",
                statusText: "",
                windows: [
                    {
                        id: "primary",
                        label: "720 hour",
                        used: 0.99,
                        resetsAt: "2030-02-01T00:00:00+00:00"
                    }
                ]
            },
            {
                id: "claude-work",
                provider: "claude",
                source: "default",
                label: "work",
                plan: "Max 20x",
                identity: "",
                status: "refresh-required",
                statusText: "Open Claude Code to refresh sign-in",
                windows: []
            },
            {
                id: "antigravity-default",
                provider: "antigravity",
                source: "default",
                label: "Default",
                plan: "",
                identity: "",
                status: "ready",
                statusText: "",
                windows: [
                    {
                        id: "antigravity-gemini-5h",
                        label: "Gemini 5 hour",
                        used: 0.25,
                        resetsAt: "2030-01-01T05:00:00+00:00"
                    },
                    {
                        id: "antigravity-gemini-weekly",
                        label: "Gemini Weekly",
                        used: 0.98,
                        resetsAt: "2030-01-08T00:00:00+00:00"
                    }
                ]
            }
        ]
        property var summary: ({
                                   accountCount: 4,
                                   readyCount: 3,
                                   maxUsed: 0.99
                               })

        function refresh(force) {
            root.lastForce = force
            root.refreshes++
        }
    }

    AgentUsage.Service {
        id: usage
        context: root.fakeContext
        model: root.fakeModel
    }

    function verify(condition, message) {
        checks++
        if (!condition)
            throw new Error(message)
    }

    FontLoader {
        id: interFont

        readonly property string path: Quickshell.env("STILLSUIT_FIXTURE_INTER_FONT") || ""

        source: path !== "" ? "file://" + path : ""
    }

    Loader {
        id: visualPanel
    }

    Loader {
        id: visualBar
    }

    Component.onCompleted: {
        if (visualMode) {
            visualBar.setSource("tests/agent-usage/visual-bar.qml", {
                                    context: fakeContext,
                                    service: usage,
                                    screen: Quickshell.screens[0]
                                })
            visualPanel.setSource("plugins/builtin/agent-usage/Panel.qml", {
                                      context: fakeContext,
                                      service: usage,
                                      screen: Quickshell.screens[0],
                                      outputId: "fixture-output"
                                  })
            Qt.callLater(function () {
                if (visualPanel.item)
                    visualPanel.item.open("")
            })
        } else {
            Qt.callLater(run)
        }
    }

    function run() {
        try {
            var widgetComponent = Qt.createComponent("plugins/builtin/agent-usage/Widget.qml",
                                                     Component.PreferSynchronous)
            verify(widgetComponent.status === Component.Ready, "widget: "
                   + widgetComponent.errorString())
            var widget = widgetComponent.createObject(root, {
                                                          context: fakeContext,
                                                          service: usage,
                                                          outputId: "fixture-output"
                                                      })
            verify(widget !== null, "widget construction")
            verify(widget.usedPercent === 91, "bar summary")
            verify(widget.remainingPercent === 9, "bar remaining summary")
            verify(String(widget.iconSource).endsWith("/assets/codex.svg"), "bar Codex mark")
            verify(String(widget.secondaryIconSource) === "",
                   "signed-out default Claude hidden from bar")
            verify(widget.hasCodex && !widget.hasClaude, "only reporting default providers shown")
            verify(widget.label === "9%" && widget.secondaryLabel === "",
                   "Antigravity stays out of the bar")
            usage.refreshing = true
            verify(!widget.busy, "refresh keeps bar value visible")
            usage.refreshing = false
            verify(usage.accountCount === 4 && usage.readyCount === 3, "multi-account summary")
            verify(usage.statusRole(fakeModel.accounts[0]) === "success", "ready status role")
            verify(usage.statusRole(fakeModel.accounts[2]) === "warning", "expired status role")
            verify(usage.refresh(true) === "ok" && refreshes === 1, "refresh delegation")
            var accounts = fakeModel.accounts.slice()
            accounts[2] = {
                provider: "claude",
                source: "default",
                status: "ready",
                windows: [
                    {
                        id: "session",
                        label: "Session",
                        used: 0.02
                    },
                    {
                        id: "weekly",
                        label: "Weekly",
                        used: 0.51
                    },
                    {
                        id: "scoped-fable-weekly",
                        label: "Fable Weekly",
                        used: 0.75
                    }
                ]
            }
            fakeModel.accounts = accounts
            verify(widget.label === "9%" && widget.secondaryLabel === "49%",
                   "default providers show overall weekly percentages")
            verify(String(widget.secondaryIconSource).endsWith("/assets/claude.svg"),
                   "Claude percentage has its own mark")
            fakeModel.accounts = [accounts[2]]
            verify(widget.label === "49%" && widget.secondaryLabel === "",
                   "Claude alone occupies the primary slot")
            verify(!widget.stale && widget.accessibleName.indexOf("stale") < 0,
                   "fresh data is not marked stale")

            var staleClaude = {
                provider: "claude",
                source: "default",
                status: "ready",
                statusText: "",
                stale: true,
                staleReason: "Rate limited",
                fetchedAt: "2030-01-01T00:00:00+00:00",
                retryAt: "2030-01-01T01:30:00+00:00",
                windows: [
                    {
                        id: "weekly",
                        label: "Weekly",
                        used: 0.25
                    }
                ]
            }
            fakeModel.accounts = [accounts[0], staleClaude]
            verify(widget.hasClaude && widget.secondaryLabel === "~75%" && !widget.label.startsWith(
                       "~"), "stale Claude data keeps its bar percentage")
            verify(widget.stale && widget.accessibleName.indexOf("(stale)") > 0,
                   "stale bar data is announced")
            verify(usage.statusRole(staleClaude) === "warning", "stale status role")

            runUsageLibrary()
            runPanel()
            console.log("AGENT_USAGE_FIXTURE_OK", checks)
            Qt.quit()
        } catch (error) {
            console.error("AGENT_USAGE_FIXTURE_FAIL", error)
            Qt.exit(1)
        }
    }

    readonly property double fixedNow: Date.parse("2030-01-01T01:12:00Z")

    function at(minutes) {
        return new Date(fixedNow + minutes * 60000).toISOString()
    }

    function duetAccounts() {
        return [
                    {
                        id: "codex-default",
                        provider: "codex",
                        source: "default",
                        label: "Default",
                        plan: "Pro",
                        identity: "fixture@example.com",
                        status: "ready",
                        statusText: "",
                        stale: false,
                        windows: [
                            {
                                id: "secondary",
                                label: "Weekly",
                                used: 0.36,
                                resetsAt: "2030-01-07T09:00:00Z"
                            }
                        ]
                    },
                    {
                        id: "claude-default",
                        provider: "claude",
                        source: "default",
                        label: "Default",
                        plan: "Max",
                        identity: "",
                        status: "ready",
                        statusText: "",
                        stale: false,
                        windows: [
                            {
                                id: "session",
                                label: "Session",
                                used: 0.88,
                                resetsAt: at(38)
                            },
                            {
                                id: "weekly",
                                label: "Weekly",
                                used: 0.19,
                                resetsAt: "2030-01-03T20:00:00Z"
                            }
                        ]
                    },
                    {
                        id: "antigravity-default",
                        provider: "antigravity",
                        source: "default",
                        label: "Default",
                        plan: "",
                        identity: "",
                        status: "ready",
                        statusText: "",
                        stale: false,
                        windows: [
                            {
                                id: "antigravity-gemini-5h",
                                label: "Gemini 5 hour",
                                used: 0.33,
                                resetsAt: at(136)
                            },
                            {
                                id: "antigravity-gemini-weekly",
                                label: "Gemini Weekly",
                                used: 0.51,
                                resetsAt: "2030-01-05T19:30:00Z"
                            }
                        ]
                    }
                ]
    }

    function withClaude(fields) {
        var accounts = duetAccounts()
        var claude = accounts[1]
        for (var key in fields)
            claude[key] = fields[key]
        return accounts
    }

    function collect(item, name, out) {
        var found = out || []
        if (!item)
            return found
        if (item.objectName === name)
            found.push(item)
        var children = item.children || []
        for (var index = 0; index < children.length; index++)
            collect(children[index], name, found)
        if (item.contentItem && item.contentItem !== item && children.indexOf(item.contentItem) < 0)
            collect(item.contentItem, name, found)
        return found
    }

    function shown(item, name) {
        return collect(item, name).filter(function (entry) {
            return entry.visible
        })
    }

    function texts(item, out) {
        var found = out || []
        if (!item)
            return found
        if (item.visible && typeof item.text === "string" && item.text !== "" && item.font
                !== undefined)
            found.push(item.text)
        var children = item.children || []
        for (var index = 0; index < children.length; index++)
            texts(children[index], found)
        if (item.contentItem && item.contentItem !== item && children.indexOf(item.contentItem) < 0)
            texts(item.contentItem, found)
        return found
    }

    function accountBlock(panel, provider) {
        var blocks = collect(panel, "agent-usage-account")
        for (var index = 0; index < blocks.length; index++) {
            if (blocks[index].provider === provider)
                return blocks[index]
        }
        return null
    }

    function runUsageLibrary() {
        var now = fixedNow
        var split = Usage.splitLabel("Gemini 4 Argon 5 hour")
        verify(split.family === "Gemini 4 Argon" && split.name === "5 hours",
               "family and cadence split: " + JSON.stringify(split))
        split = Usage.splitLabel("Claude + GPT Weekly")
        verify(split.family === "Claude + GPT" && split.name === "Weekly", "Antigravity family")
        verify(Usage.splitLabel("Session").family === "" && Usage.splitLabel("Session").name === "Session",
               "plain window label")
        verify(Usage.splitLabel("1 hour").name === "1 hour", "singular hour")
        verify(Usage.splitLabel("720 hour").name === "30 days", "Codex long window in days")
        verify(Usage.splitLabel("36 hour").name === "36 hours", "short multi-hour window")
        verify(Usage.splitLabel("Gemini Pro").name === "Gemini Pro" && Usage.splitLabel(
                   "Gemini Pro").family === "", "unrecognized cadence stays whole")
        verify(Usage.splitLabel("").name === "Limit", "unnamed window")

        var groups = Usage.groupWindows([
                                            {
                                                id: "a",
                                                label: "Session",
                                                used: 0.2
                                            },
                                            {
                                                id: "b",
                                                label: "Weekly",
                                                used: 0.4
                                            },
                                            {
                                                id: "c",
                                                label: "Fable Weekly",
                                                used: 1.4
                                            },
                                            {
                                                id: "d",
                                                label: "Opus Weekly",
                                                used: "x"
                                            }
                                        ])
        verify(groups.length === 3 && groups[0].family === "" && groups[0].meters.length === 2
               && groups[1].family === "Fable" && groups[2].family === "Opus",
               "windows grouped by family in helper order")
        verify(groups[0].meters[0].remaining === 80 && groups[1].meters[0].remaining === 0
               && groups[2].meters[0].remaining === -1, "remaining is clamped and unknown is -1")

        verify(Usage.resetText(at(38), now) === "Resets in 38 min", "minutes reset")
        verify(Usage.resetText(at(136), now) === "Resets in 2h 16m", "hours reset")
        verify(Usage.resetText(at(120), now) === "Resets in 2h", "whole hours reset")
        verify(Usage.resetText("2030-01-03T20:00:00Z", now) === "Resets Thu 8 PM", "weekday reset")
        verify(Usage.resetText("2030-01-05T19:30:00Z", now) === "Resets Sat 7:30 PM",
               "weekday reset with minutes")
        verify(Usage.resetText("2030-01-07T09:00:00Z", now) === "Resets Mon 9 AM",
               "next-week weekday reset")
        verify(Usage.resetText("2030-02-01T00:00:00Z", now) === "Resets Feb 1", "month reset")
        verify(Usage.resetText(at(-1), now) === "Resets now", "elapsed reset")
        verify(Usage.resetText("", now) === "", "missing reset")

        verify(Usage.ageText(at(-0.5), now) === "just now", "fresh age")
        verify(Usage.ageText(at(-12), now) === "12 min ago", "minute age")
        verify(Usage.ageText(at(-72), now) === "1h 12m ago", "hour age")
        verify(Usage.staleAgeText(at(-12), now) === "12 min old", "stale age")
        verify(Usage.retryText(at(3), now) === "Retrying in 3 min", "retry countdown")
        verify(Usage.retryText(at(-3), now) === "", "elapsed retry is hidden")
        verify(Usage.retryText(at(2 * 1440), now) === "Retrying in 2d 0h", "multi-day retry")

        var modes = {
            "ready": "ready",
            "empty": "empty",
            "signed-out": "away",
            "refresh-required": "away",
            "error": "failed",
            "offline": "failed",
            "unavailable": "failed"
        }
        for (var status in modes) {
            var probe = {
                status: status,
                windows: status === "ready" ? [
                                                  {
                                                      label: "Weekly",
                                                      used: 0
                                                  }
                                              ] : []
            }
            verify(Usage.accountMode(probe) === modes[status], "mode for " + status)
        }
        verify(Usage.accountMode({
                                     status: "ready",
                                     stale: true,
                                     windows: [
                                         {
                                             used: 0
                                         }
                                     ]
                                 }) === "stale", "stale mode")
        verify(Usage.accountMode({
                                     status: "ready",
                                     windows: []
                                 }) === "empty", "ready without windows is empty")
        verify(Usage.canRetry({
                                  status: "offline"
                              }) && Usage.canRetry({
                                                       status: "error"
                                                   }) && !Usage.canRetry({
                                                                             status: "unavailable"
                                                                         }) && !Usage.canRetry({
                                                                                                   status: "signed-out"
                                                                                               }), "retry only for transient failures")

        verify(Usage.awayLabel({
                                   status: "refresh-required"
                               }) === "Sign-in expired" && Usage.awayLabel({
                                                                               status: "signed-out"
                                                                           }) === "Signed out",
               "away labels")
        verify(Usage.awayText({
                                  provider: "antigravity",
                                  statusText: "Not signed in"
                              }) === "Sign in with agy to show usage.", "signed-out hint")
        verify(Usage.awayText({
                                  provider: "claude",
                                  statusText: "Open Claude Code to refresh sign-in"
                              }) === "Open Claude Code to refresh sign-in.",
               "helper away text kept")

        verify(Usage.accountDetail({
                                       source: "shadow",
                                       label: "rani",
                                       plan: "Free"
                                   }, []) === "rani · Free", "shadow account detail")
        verify(Usage.accountDetail({
                                       source: "default",
                                       label: "Default",
                                       plan: ""
                                   }, Usage.groupWindows([
                                                             {
                                                                 label: "Gemini Weekly"
                                                             }
                                                         ])) === "Gemini",
               "single family shown as detail")

        var accounts = duetAccounts()
        verify(Usage.headerState(accounts, true, "", at(-2), now).text === "Refreshing",
               "refreshing header")
        verify(Usage.headerState(accounts, false, "broken", at(-2), now).kind === "error",
               "error header")
        verify(Usage.headerState(accounts, false, "", at(-2), now).text === "Updated 2 min ago",
               "fresh header")
        verify(Usage.headerState(accounts, false, "", at(0), now).text === "Updated just now",
               "just-updated header")
        accounts[1].stale = true
        verify(Usage.headerState(accounts, false, "", at(-2), now).text === "Partial update",
               "stale account makes a partial update")
        accounts = withClaude({
                                  status: "signed-out",
                                  windows: []
                              })
        verify(Usage.headerState(accounts, false, "", at(-2), now).kind === "fresh",
               "signed-out account is not a partial update")
        accounts = withClaude({
                                  status: "offline",
                                  windows: []
                              })
        verify(Usage.headerState(accounts, false, "", at(-2), now).text === "Partial update",
               "offline account makes a partial update")
    }

    function runPanel() {
        var panelStart = refreshes
        fakeModel.updatedAt = at(-2)
        fakeModel.accounts = duetAccounts()
        usage.lastError = ""
        usage.refreshing = false

        var panelComponent = Qt.createComponent("plugins/builtin/agent-usage/Panel.qml",
                                                Component.PreferSynchronous)
        verify(panelComponent.status === Component.Ready, "panel: " + panelComponent.errorString())
        var panel = panelComponent.createObject(stage.contentItem, {
                                                    context: fakeContext,
                                                    service: usage,
                                                    screen: null,
                                                    outputId: "fixture-output"
                                                })
        verify(panel !== null, "panel construction")
        panel.visible = true
        verify(panel.implicitWidth === fakeContext.theme.metrics.panelWidth,
               "panel takes the theme panel width")
        var plate = collect(panel, "agent-usage-plate")[0]
        verify(plate && plate.width === panel.width, "single plate spans the panel")

        var before = refreshes
        panel.open("")
        verify(refreshes === before + 1 && lastForce === false,
               "opening requests a cached snapshot")
        panel.nowMs = fixedNow

        var meters = shown(panel, "agent-usage-meter")
        verify(meters.length === 5, "all five Duet meters render: " + meters.length)
        var scroll = shown(panel, "agent-usage-accounts")[0]
        verify(scroll.width - meters[0].width >= 7,
               "the scrollbar has room beside the remaining percentage")
        verify(meters.map(function (meter) {
            return meter.name
        }).join("|") === "Weekly|Session|Weekly|5 hours|Weekly", "meter names")
        verify(meters.map(function (meter) {
            return meter.remaining
        }).join("|") === "64|12|81|67|49", "meters show remaining percent")
        verify(meters.map(function (meter) {
            return meter.resetText
        }).join("|")
               === "Resets Mon 9 AM|Resets in 38 min|Resets Thu 8 PM|Resets in 2h 16m|Resets Sat 7:30 PM",
               "meters show reset times")
        verify(meters[1].low && !meters[1].spent && !meters[0].low, "low meter at 12%")
        verify(meters.every(function (meter) {
            var track = shown(meter, "remaining-track")[0]
            var label = shown(meter, "window-name")[0]
            var reset = shown(meter, "window-reset")[0]
            return meter.nameWidth === meters[0].nameWidth && label.implicitWidth <= label.width
                    && track.width > meter.width * 0.6 && reset.x === track.x && reset.y >= track.y
                    + track.height && reset.implicitWidth <= reset.width && reset.y + reset.height
                    <= meter.height
        }), "wide, aligned bars have room for the reset time below each bar")
        verify(Qt.colorEqual(meters[0].hue, fakeContext.theme.semantic.accent.primary) && Qt.colorEqual(
                   meters[1].hue, fakeContext.theme.semantic.intensity.high) && Qt.colorEqual(
                   meters[3].hue, fakeContext.theme.semantic.intensity.normal),
               "provider hues come from theme roles")
        verify(meters[0].Accessible.name === "Codex Weekly remaining"
               && meters[0].Accessible.description === "64% left, resets Mon 9 AM",
               "meter accessible text: " + meters[0].Accessible.description)
        verify(accountBlock(panel, "antigravity").detail === "Gemini" && accountBlock(panel,
                                                                                      "codex").detail
               === "Pro", "account details")
        var visibleTexts = texts(panel)
        verify(visibleTexts.indexOf("Agent usage") >= 0 && visibleTexts.indexOf(
                   "Updated 2 min ago") >= 0, "header title and freshness: " + visibleTexts.join(
                   ","))
        verify(["Limit", "Remaining", "Left", "Reset", "Resets", "Window"].every(function (word) {
            return visibleTexts.indexOf(word) < 0
        }), "no column headers")
        verify(shown(panel, "agent-usage-note").length === 0 && shown(panel,
                                                                      "agent-usage-compact-state").length
               === 0, "fresh panel has no notes")

        var refreshButton = collect(panel, "agent-usage-refresh")[0]
        var height = plate.height
        refreshButton.keyboardFocused = true
        verify(refreshButton.focusVisible && plate.height === height,
               "keyboard focus is visible without moving layout")
        refreshButton.keyboardFocused = false
        before = refreshes
        verify(refreshButton.trigger() && refreshes === before + 1 && lastForce === true,
               "refresh button forces a provider request")

        usage.refreshing = true
        verify(texts(panel).indexOf("Refreshing") >= 0, "refreshing header")
        verify(!refreshButton.canActivate, "refresh is busy while a request runs")
        verify(meters[0].refreshing, "meters pulse while refreshing")
        verify(plate.height === height, "refreshing keeps the layout")
        usage.refreshing = false
        verify(meters[0].pulse === 1, "pulse settles when refresh ends")

        fakeModel.accounts = withClaude({
                                            stale: true,
                                            staleReason: "Rate limited",
                                            fetchedAt: at(-12),
                                            retryAt: at(3)
                                        })
        var claude = accountBlock(panel, "claude")
        var notes = shown(panel, "agent-usage-note")
        verify(notes.length === 1 && notes[0].Accessible.name
               === "Rate limited · 12\u00a0min\u00a0old · Retrying\u00a0in\u00a03\u00a0min",
               "rate limit is inline on the affected provider: " + (notes[0]
                                                                    ? notes[0].Accessible.name :
                                                                      ""))
        verify(claude && collect(claude, "agent-usage-note")[0] === notes[0],
               "note belongs to Claude")
        verify(texts(panel).indexOf("Partial update") >= 0, "partial header")
        meters = shown(panel, "agent-usage-meter")
        verify(meters.length === 5 && meters[1].stale && meters[2].stale && !meters[0].stale,
               "stale meters dim only the affected provider")
        var retry = shown(panel, "agent-usage-retry")
        verify(retry.length === 1, "one retry action")
        before = refreshes
        verify(retry[0].trigger() && refreshes === before + 1 && lastForce === true,
               "retry forces a provider request")

        var spentAccounts = duetAccounts()
        spentAccounts[0].windows[0].used = 1
        fakeModel.accounts = spentAccounts
        meters = shown(panel, "agent-usage-meter")
        verify(meters[0].spent && meters[0].remaining === 0 && meters[0].low,
               "exhausted meter is spent")
        verify(meters[0].Accessible.description === "0% left, resets Mon 9 AM",
               "exhausted meter keeps its reset")

        fakeModel.accounts = withClaude({
                                            status: "signed-out",
                                            statusText: "Not signed in",
                                            windows: []
                                        })
        claude = accountBlock(panel, "claude")
        verify(shown(claude, "agent-usage-meter").length === 0, "away provider has no meters")
        verify(shown(claude, "agent-usage-away")[0].text === "Signed out", "away label")
        verify(shown(claude, "agent-usage-description")[0].text
               === "Sign in with Claude Code to show usage.", "away hint")
        verify(shown(panel, "agent-usage-meter").length === 3, "other providers keep meters")

        fakeModel.accounts = withClaude({
                                            status: "refresh-required",
                                            statusText: "Open Claude Code to refresh sign-in",
                                            windows: []
                                        })
        claude = accountBlock(panel, "claude")
        verify(shown(claude, "agent-usage-away")[0].text === "Sign-in expired" && shown(claude,
                                                                                        "agent-usage-description")[0].text
               === "Open Claude Code to refresh sign-in.", "expired sign-in")

        fakeModel.accounts = withClaude({
                                            status: "offline",
                                            statusText: "Claude usage is unreachable",
                                            retryAt: at(3),
                                            windows: []
                                        })
        claude = accountBlock(panel, "claude")
        verify(shown(claude, "agent-usage-note")[0].Accessible.name
               === "Claude usage is unreachable · Retrying\u00a0in\u00a03\u00a0min",
               "offline without cached data keeps the countdown together")
        verify(shown(claude, "agent-usage-retry").length === 1, "offline provider can retry")

        fakeModel.accounts = withClaude({
                                            status: "unavailable",
                                            statusText: "Codex is not installed",
                                            windows: []
                                        })
        claude = accountBlock(panel, "claude")
        verify(shown(claude, "agent-usage-note").length === 0 && shown(claude,
                                                                       "agent-usage-description")[0].text
               === "Codex is not installed", "permanent failure is a plain description")

        fakeModel.accounts = withClaude({
                                            status: "empty",
                                            statusText: "No limit windows returned",
                                            windows: []
                                        })
        verify(shown(accountBlock(panel, "claude"), "agent-usage-description")[0].text
               === "No limit windows returned", "empty provider")

        var families = duetAccounts()
        families[2].windows = families[2].windows.concat([
                                                             {
                                                                 id: "cg-5h",
                                                                 label: "Claude + GPT 5 hour",
                                                                 used: 0.1,
                                                                 resetsAt: at(60)
                                                             }
                                                         ])
        families.push({
                          id: "codex-rani",
                          provider: "codex",
                          source: "shadow",
                          label: "rani",
                          plan: "Free",
                          status: "ready",
                          windows: [
                              {
                                  id: "primary",
                                  label: "720 hour",
                                  used: 0.99,
                                  resetsAt: "2030-02-01T00:00:00Z"
                              }
                          ]
                      })
        fakeModel.accounts = families
        var agy = accountBlock(panel, "antigravity")
        verify(agy.detail === "" && texts(agy).indexOf("Gemini") >= 0 && texts(agy).indexOf(
                   "Claude + GPT") >= 0, "several families get group labels")
        visibleTexts = texts(panel)
        verify(visibleTexts.indexOf("rani · Free") >= 0 && visibleTexts.indexOf("30 days") >= 0,
               "shadow account shows label and plan")

        verify(shown(panel, "agent-usage-meter").length === 7, "every reported window renders")

        checkValueColumn(panel, "fixture font")
        var interAvailable = interFont.status === FontLoader.Ready
        if (interAvailable) {
            var interTheme = FixtureTheme.create()
            interTheme.typography.bodyFamily = interFont.name
            interTheme.typography.captionSize = 12
            interTheme.typography.letterSpacing = -0.15
            interTheme.typography.weightRegular = 445
            interTheme.typography.weightMedium = 500
            interTheme.typography.weightBold = 570
            var interPanel = panelComponent.createObject(stage.contentItem, {
                                                             context: {
                                                                 theme: interTheme,
                                                                 settings: fakeContext.settings,
                                                                 panels: fakeContext.panels,
                                                                 actions: fakeContext.actions
                                                             },
                                                             service: usage,
                                                             screen: null,
                                                             outputId: "fixture-output"
                                                         })
            interPanel.visible = true
            checkValueColumn(interPanel, "Inter")
            interPanel.destroy()
        }
        console.log("AGENT_USAGE_INTER_COLUMN", interAvailable ? "checked" : "skipped")

        usage.lastError = "Agent usage helper exited with status 1"
        visibleTexts = texts(panel)
        verify(visibleTexts.indexOf("Update failed") >= 0 && visibleTexts.indexOf(
                   "Agent usage helper exited with status 1") >= 0, "helper error")
        usage.lastError = ""

        fakeModel.accounts = []
        verify(shown(panel, "agent-usage-compact-state").length === 1 && texts(panel).indexOf(
                   "No accounts found") >= 0, "no accounts state")
        usage.refreshing = true
        verify(texts(panel).indexOf("Checking accounts") >= 0, "first load state")
        usage.refreshing = false
        panel.destroy()

        var offline = offlineServiceComponent.createObject(root)
        var unavailable = panelComponent.createObject(stage.contentItem, {
                                                          context: fakeContext,
                                                          service: offline,
                                                          screen: null,
                                                          outputId: "fixture-output"
                                                      })
        unavailable.visible = true
        verify(texts(unavailable).indexOf("Usage helper unavailable") >= 0, "helper unavailable")
        verify(!collect(unavailable, "agent-usage-refresh")[0].canActivate,
               "refresh disabled without helper")
        unavailable.destroy()
        offline.destroy()

        verify(refreshes === panelStart + 3, "panel requests only on open, refresh and retry: " + (
                   refreshes - panelStart))
    }

    function checkValueColumn(panel, label) {
        var full = duetAccounts()
        full[0].windows[0].used = 0
        full[1].windows[1].used = 0.05
        var crowded = full.slice()
        for (var copy = 0; copy < 10; copy++) {
            crowded.push(Object.assign({}, full[0], {
                                           id: "codex-copy-" + copy,
                                           source: "shadow",
                                           label: "copy " + copy
                                       }))
        }
        [full, crowded].forEach(function (accounts, pass) {
            fakeModel.accounts = accounts
            var meters = shown(panel, "agent-usage-meter")
            var scroll = shown(panel, "agent-usage-accounts")[0]
            verify(meters[0].remaining === 100, label + ": a full meter shows 100%")
            var list = scroll.contentItem.children[0]
            verify(scroll.width - list.width >= 7, label + ": scrollbar gutter beside the values")
            var trackEnd = -1
            var columnStart = -1
            meters.forEach(function (meter) {
                var track = shown(meter, "remaining-track")[0]
                var column = shown(meter, "remaining-column")[0]
                var value = shown(meter, "remaining-value")[0]
                column.forceLayout()
                var valueLeft = value.mapToItem(meter, 0, 0).x
                var right = track.x + track.width
                verify(column.implicitWidth <= column.width + 0.5 && column.x + column.width
                       <= meter.width + 0.5, label + ": " + value.text + " left fits its column: "
                       + column.implicitWidth + " > " + column.width)
                verify(valueLeft - right >= meter.columnGap - 0.5, label + ": " + value.text
                       + " keeps the gap after the bar: " + (valueLeft - right))
                if (trackEnd < 0) {
                    trackEnd = meter.width - right
                    columnStart = meter.width - column.x
                }
                verify(meter.nameWidth === meters[0].nameWidth && Math.abs(meter.width - right
                                                                           - trackEnd) < 0.5
                       && Math.abs(meter.width - column.x - columnStart) < 0.5, label
                       + ": every row shares the bar and value columns")
            })
        })
    }

    Component {
        id: offlineServiceComponent

        AgentUsage.Service {
            context: root.fakeContext
        }
    }
}
