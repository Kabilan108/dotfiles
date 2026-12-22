import QtQuick
import Quickshell.Io

QtObject {
    id: root
    required property var context
    readonly property string apiVersion: "1"
    readonly property string helperPath: String(context.settings.values.helperPath || "")
    readonly property var names: ["day", "evening", "night"]
    property var monitors: []
    property var failures: []
    property string focus: ""
    property var chosen: ({})
    property bool loaded: false
    property string lastError: ""
    property string operation: ""
    property string argument: ""
    property var targets: ({})
    property var groups: ({})
    property var unsent: []
    readonly property var active: {
        const one = monitors.find(monitor => monitor.id === focus)
        return one ? [one] : monitors
    }
    readonly property var modes: {
        const first = JSON.stringify(active[0]?.modes ?? [])
        return active.every(monitor => JSON.stringify(monitor.modes) === first) ? JSON.parse(first) :
                                                                                  []
    }
    readonly property string temperature: common(monitor => monitor.temperature ?? "")
    readonly property string selected: common(monitor => chosen[monitor.id] ?? "")
    readonly property bool busy: operation !== ""
    readonly property bool adjusting: Object.keys(targets).length > 0
    readonly property bool brightnessLocked: active.some(monitor => monitor.brightness_locked || (
                                                                        operation === "temp"
                                                                        && argument === "srgb") || (
                                                                        operation === "apply"
                                                                        && monitor.profiles[argument]
                                                                        ?.temperature === "srgb"))
    readonly property bool ready: loaded && !busy && !adjusting
    readonly property bool dirty: selected !== "" && active.some(monitor => !matches(monitor,
                                                                                     selected))

    function common(read) {
        const first = active.length ? read(active[0]) : ""
        return active.every(monitor => read(monitor) === first) ? first : ""
    }

    function matches(monitor, name) {
        const profile = monitor.profiles[name]
        return (profile.temperature ?? null) === monitor.temperature && profile.contrast
                === monitor.contrast && (monitor.brightness_locked || profile.brightness
                                         === monitor.brightness)
    }

    function reading(monitor, level) {
        return targets[level]?.[monitor.id] ?? monitor[level]
    }

    function levelValue(level) {
        if (groups[level])
            return groups[level].value
        if (!active.length)
            return 0
        return Math.round(active.reduce((sum, monitor) => sum + reading(monitor, level), 0)
                          / active.length)
    }

    function pending(level) {
        return level in targets
    }

    function focusOn(id) {
        focus = id
        groups = {}
    }

    function request(action, value) {
        if (busy || (adjusting && !(action in targets)))
            return
        if (!helperPath.startsWith("/")) {
            lastError = "Picture controls are unavailable in this session."
            return
        }
        const command = [helperPath, "--json"]
        const writing = action in targets
        if (action !== "read" && !writing)
            active.forEach(monitor => command.push("--monitor", monitor.id))
        command.push("picture")
        if (writing) {
            const levels = targets[action]
            command.push(action)
            Object.keys(levels).forEach(id => command.push(id + "=" + levels[id]))
        } else {
            groups = {}
            if (action !== "read")
                command.push(action, value)
        }
        lastError = ""
        operation = action
        argument = value
        helper.command = command
        helper.running = true
    }

    function refresh() {
        loaded = false
        if (!busy && !adjusting)
            request("read", "")
    }

    function adjust(level, value) {
        if (!loaded || (level === "brightness" && brightnessLocked))
            return
        const group = groups[level] ?? {
            mean: levelValue(level),
            base: active.map(monitor => ({
                id: monitor.id,
                level: reading(monitor, level)
            }))
    }
    const wanted = Math.round(value)
    const levels = Object.assign({}, targets[level])
    group.base.forEach(row => levels[row.id] = Math.max(0, Math.min(100, row.level + wanted
    - group.mean)))
    groups = Object.assign({}, groups, {
        [level]: Object.assign({}, group, {
                                   value: wanted
                               })
    })
    targets = Object.assign({}, targets, {
        [level]: levels
    })
    if (!unsent.includes(level))
    unsent = unsent.concat([level])
    settle.restart()
}

    function flush() {
        if (busy || settle.running || !unsent.length)
        return
        const level = unsent[0]
        unsent = unsent.slice(1)
        request(level, "")
    }

        property Timer settle: Timer {
            interval: 250
            onTriggered: root.flush()
        }

        function settleLevel(level) {
            if (!(level in targets) || unsent.includes(level))
                return
            const next = Object.assign({}, targets)
            delete next[level]
            targets = next
        }

        function accept(data) {
            const rows = data.monitors
            if (!rows || !data.failures || rows.some(row => !row.id || !row.modes || !row.profiles
                                                            || names.some(name =>
                                                            !row.profiles[name])))
                throw new Error("Incomplete monitor response")
            const lost = data.failures.map(failure => failure.id)
            if (operation === "read") {
                monitors = rows
                failures = data.failures
            } else {
                monitors = monitors.filter(monitor => !lost.includes(monitor.id)).map(monitor => rows.find(
                                                                                                     row => row.id
                                                                                                            === monitor.id)
                                                                                                 ?? monitor)
                failures = failures.concat(data.failures)
            }
            if (!monitors.length)
                throw new Error(failures.map(failureText).join("\n") || "Monitor unavailable")
            if (data.failures.length)
                groups = {}
            const picks = Object.assign({}, chosen)
            rows.forEach(row => {
                if (operation === "apply" || operation === "save")
                    picks[row.id] = argument
                else if (operation === "read" && (!picks[row.id] || !matches(row, picks[row.id])))
                    picks[row.id] = names.find(name => matches(row, name)) || ""
            })
            chosen = picks
            loaded = true
            settleLevel(operation)
        }

        function failureText(failure) {
            return failure.monitor + " (" + failure.connector + "): " + failure.error
        }

        function fail(message) {
            monitors = []
            failures = []
            loaded = false
            chosen = {}
            targets = {}
            groups = {}
            unsent = []
            settle.stop()
            lastError = message
        }

        property Process helper: Process {
            stdout: StdioCollector {
                id: result
                waitForEnd: true
            }
            stderr: StdioCollector {
                id: errors
                waitForEnd: true
            }
            onExited: function (code) {
                try {
                    if (code !== 0 && !result.text.trim())
                        throw new Error(errors.text.trim().split("\n").pop()
                                        || "Monitor unavailable")
                    root.accept(JSON.parse(result.text))
                } catch (error) {
                    root.fail(error.message)
                }
                root.operation = ""
                root.flush()
            }
        }
    }
