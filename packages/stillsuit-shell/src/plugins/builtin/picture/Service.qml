import QtQuick
import Quickshell.Io

QtObject {
    id: root
    required property var context
    readonly property string apiVersion: "1"
    readonly property string helperPath: String(context.settings.values.helperPath || "")
    readonly property var names: ["day", "evening", "night"]
    property var state: null
    property bool loaded: false
    property string selected: ""
    property string lastError: ""
    property string operation: ""
    property string argument: ""
    property var targets: ({})
    property var unsent: []
    readonly property bool busy: operation !== ""
    readonly property bool adjusting: Object.keys(targets).length > 0
    readonly property bool brightnessLocked: state?.brightness_locked === true || (operation
                                                                                   === "temp"
                                                                                   && argument
                                                                                   === "srgb") || (
                                                 operation === "apply" && state?.profiles[argument]
                                                 ?.temperature === "srgb")
    readonly property bool ready: loaded && !busy && !adjusting
    readonly property bool dirty: !!state && selected !== "" && !matches(selected)

    function matches(name) {
        const profile = state.profiles[name]
        return profile.temperature === state.temperature && profile.contrast === state.contrast && (
                    state.brightness_locked || profile.brightness === state.brightness)
    }

    function levelValue(level) {
        return level in targets ? targets[level] : state?.[level] ?? 0
    }

    function pending(level) {
        return level in targets
    }

    function request(action, value) {
        if (busy || (adjusting && !(action in targets)))
            return
        if (!helperPath.startsWith("/")) {
            lastError = "Picture controls are unavailable in this session."
            return
        }
        lastError = ""
        operation = action
        argument = value || ""
        const command = [helperPath, "--json", "picture"]
        if (action !== "read")
            command.push(action, argument)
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
        const next = Object.assign({}, targets)
        next[level] = Math.round(value)
        targets = next
        if (!unsent.includes(level))
            unsent = unsent.concat([level])
        settle.restart()
    }

    function flush() {
        if (busy || settle.running || !unsent.length)
            return
        const level = unsent[0]
        unsent = unsent.slice(1)
        request(level, String(targets[level]))
    }

    property Timer settle: Timer {
        interval: 250
        onTriggered: root.flush()
    }

    function settleLevel(level, written) {
        if (!(level in targets) || unsent.includes(level) || String(targets[level]) !== written)
            return
        const next = Object.assign({}, targets)
        delete next[level]
        targets = next
    }

    function accept(data) {
        if (!data.monitor || !data.modes || !data.profiles || names.some(name =>
        !data.profiles[name]))
            throw new Error("Incomplete monitor response")
        state = data
        loaded = true
        if (operation === "apply" || operation === "save")
            selected = argument
        else if (operation === "read" && (!selected || !matches(selected)))
            selected = names.find(name => matches(name)) || ""
        settleLevel(operation, argument)
    }

    function fail(message) {
        state = null
        loaded = false
        selected = ""
        targets = {}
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
                if (code !== 0)
                    throw new Error(errors.text.trim().split("\n").pop() || "Monitor unavailable")
                root.accept(JSON.parse(result.text))
            } catch (error) {
                root.fail(error.message)
            }
            root.operation = ""
            root.flush()
        }
    }
}
