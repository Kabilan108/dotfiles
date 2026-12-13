import QtQuick
import Quickshell.Io

QtObject {
    id: root

    required property var context
    readonly property string apiVersion: "1"

    readonly property var values: context && context.settings && context.settings.values
                                  ? context.settings.values : ({})
    readonly property string helperPath: String(values.helperPath || "")
    readonly property bool available: helperPath.charAt(0) === "/"

    property var outputs: []
    property string primary: ""
    property var mirrorState: ({
                                   active: false,
                                   source: "",
                                   target: ""
                               })
    property bool loaded: false
    property string lastError: ""
    property string errorSource: ""
    property bool recoveryAttempted: false
    property bool refreshing: false
    property bool refreshQueued: false
    property string pendingOutput: ""
    property string pendingAction: ""
    readonly property bool acting: pendingAction !== ""

    readonly property var externals: outputs.filter(function (o) {
        return !o.primary
    })
    readonly property bool hasExternal: externals.length > 0
    readonly property var primaryOutput: outputs.filter(function (o) {
        return o.primary
    })[0] || null

    readonly property var compositorOutputs: context && context.compositor
                                             ? context.compositor.outputs : []
    onCompositorOutputsChanged: refresh()

    property Process statusProcess: Process {
        command: root.available ? [root.helperPath, "status"] : []
        stdout: StdioCollector {
            id: statusOut
            waitForEnd: true
        }
        onExited: function (exitCode) {
            root.refreshing = false
            if (!root.acting && root._apply(statusOut.text, exitCode, "status"))
                root._recoverIfDark()
            if (root.refreshQueued) {
                root.refreshQueued = false
                Qt.callLater(root.refresh)
            }
        }
    }

    property Process actionProcess: Process {
        stdout: StdioCollector {
            id: actionOut
            waitForEnd: true
        }
        onExited: function (exitCode) {
            root.pendingAction = ""
            root.pendingOutput = ""
            if (!root._apply(actionOut.text, exitCode, "action") || root.refreshQueued) {
                root.refreshQueued = false
                root.refresh()
            }
        }
    }

    function refresh() {
        if (!available)
            return "unavailable"
        if (refreshing || acting) {
            refreshQueued = true
            return "queued"
        }
        refreshing = true
        statusProcess.running = true
        return "started"
    }

    function extend(name, side) {
        if (["left", "right", "above", "below"].indexOf(side) === -1)
            return "invalid"
        return _act(["extend", name, side], name)
    }
    function move(name, reference, side) {
        if (!["left", "right", "above", "below"].includes(side) || name === reference ||
                !outputs.some(o => o.enabled && o.name === reference))
            return "invalid"
        return _act(["move", name, reference, side], name)
    }
    function mirror(name) {
        return _act(["mirror", name], name)
    }
    function only(name) {
        return _act(["only", name], name)
    }
    function laptopOnly() {
        return _act(["laptop"], primary)
    }

    function pending(name, action) {
        return pendingOutput === name && (action === undefined || pendingAction === action)
    }

    function summary() {
        if (!hasExternal)
            return "Laptop only"
        var enabled = externals.filter(function (o) {
            return o.enabled
        })
        if (enabled.length === 0)
            return "Laptop only"
        if (mirrorState.active)
            return "Mirroring to " + mirrorState.target
        if (primaryOutput && !primaryOutput.enabled)
            return enabled.length === 1 ? enabled[0].name + " only" : "Extended across "
                                          + enabled.length + " displays"
        return "Extended across " + (enabled.length + 1) + " displays"
    }

    function _act(args, name) {
        if (!available)
            return "unavailable"
        if (acting)
            return "busy"
        var target = String(name || "")
        const candidates = args[0] === "move" ? outputs.filter(o => o.enabled) : externals
        if (args[0] !== "laptop" && !candidates.some(o => o.name === target))
            return "invalid"
        pendingAction = args[0]
        pendingOutput = target
        lastError = ""
        errorSource = ""
        actionProcess.command = [helperPath].concat(args)
        actionProcess.running = true
        return "started"
    }

    function _recoverIfDark() {
        if (outputs.some(function (o) {
            return o.enabled
        })) {
            recoveryAttempted = false
            return
        }
        if (outputs.length === 0 || recoveryAttempted || acting)
            return
        recoveryAttempted = true
        laptopOnly()
    }

    function _apply(text, exitCode, source) {
        var payload
        try {
            payload = JSON.parse(String(text || ""))
        } catch (error) {
            _fail("Display helper exited " + exitCode, source)
            return false
        }
        if (exitCode !== 0 || !payload || payload.schema_version !== 1 || !Array.isArray(
                    payload.outputs)) {
            _fail(payload && payload.error ? String(payload.error) :
                                             "Unsupported display helper response", source)
            return false
        }
        outputs = payload.outputs
        primary = String(payload.primary || "")
        mirrorState = payload.mirror || {
            active: false,
            source: "",
            target: ""
        }
        loaded = true
        if (source === "action" || errorSource !== "action") {
            lastError = ""
            errorSource = ""
        }
        return true
    }

    function _fail(message, source) {
        lastError = message
        errorSource = source
    }

    Component.onCompleted: refresh()
}
