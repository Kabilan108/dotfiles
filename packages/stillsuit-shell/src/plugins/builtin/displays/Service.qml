import QtQuick
import Quickshell.Io
import "Arrange.js" as Arrange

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
    property bool statusStale: false
    property string pendingOutput: ""
    property string pendingAction: ""
    readonly property bool acting: pendingAction !== ""
    readonly property int historyLimit: 30

    property var history: []
    property string lastMoved: ""
    property bool dragging: false
    property var proposed: null
    property var arrangeRequest: null
    property bool reconcileHistory: false
    property string layoutKey: ""
    property string positionsKey: ""
    readonly property bool canUndo: history.length > 0 && !acting && !dragging
    readonly property var enabledOutputs: outputs.filter(o => o.enabled)
    readonly property var displayOutputs: proposed ? outputs.map(function (o) {
        const spot = proposed.find(p => p.name === o.name)
        return spot ? Object.assign({}, o, {
                                        x: spot.x,
                                        y: spot.y
                                    }) : o
    }) : outputs

    readonly property var externals: outputs.filter(function (o) {
        return !o.primary
    })
    readonly property bool hasExternal: externals.length > 0
    readonly property var primaryOutput: outputs.filter(function (o) {
        return o.primary
    })[0] || null
    readonly property bool builtinPrimary: /^(eDP|LVDS|DSI)/.test(primary)
    readonly property int enabledExternalCount: externals.filter(o => o.enabled).length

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
            const stale = root.statusStale
            root.statusStale = false
            if (root.dragging || stale)
                root.refreshQueued = true
            else if (!root.acting && root._apply(statusOut.text, exitCode, "status"))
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
            const request = root.arrangeRequest
            root.pendingAction = ""
            root.pendingOutput = ""
            root.arrangeRequest = null
            root.proposed = null
            if (request && exitCode === 0)
                root.positionsKey = root._positionsKey(request.target)
            const applied = root._apply(actionOut.text, exitCode, "action")
            if (request)
                root._settleArrange(request, applied)
            if (!applied || root.refreshQueued) {
                root.refreshQueued = false
                root.refresh()
            }
        }
    }

    function refresh() {
        if (!available)
            return "unavailable"
        if (refreshing || acting || dragging) {
            refreshQueued = true
            return "queued"
        }
        refreshing = true
        statusProcess.running = true
        return "started"
    }

    function extend(name) {
        return _act(["extend", name], name)
    }
    function arrange(rects, movedName) {
        const target = _positions(rects)
        if (!target)
            return "invalid"
        const before = _positions(enabledOutputs)
        if (Arrange.same(before, target))
            return "unchanged"
        return _arrange(target, String(movedName || ""), "move", before)
    }
    function undo() {
        if (dragging)
            return "busy"
        if (history.length === 0)
            return "empty"
        const target = history[history.length - 1]
        if (!_positions(target))
            return "invalid"
        return _arrange(target, "", "undo", target)
    }
    function beginDrag() {
        if (acting || !loaded || dragging)
            return false
        dragging = true
        return true
    }
    function endDrag() {
        if (!dragging)
            return
        dragging = false
        if (refreshQueued && !acting) {
            refreshQueued = false
            refresh()
        }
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
    function laptopOff() {
        if (!primaryOutput?.enabled || enabledExternalCount === 0)
            return "invalid"
        return _act(["primary-off"], primary)
    }
    function laptopOn() {
        if (!primaryOutput || primaryOutput.enabled)
            return "invalid"
        return _act(["primary-on"], primary)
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
        const untargeted = ["laptop", "primary-off", "primary-on", "arrange"]
        if (untargeted.indexOf(args[0]) === -1 && !externals.some(o => o.name === target))
            return "invalid"
        if (refreshing)
            statusStale = true
        pendingAction = args[0]
        pendingOutput = target
        lastError = ""
        errorSource = ""
        actionProcess.command = [helperPath].concat(args)
        actionProcess.running = true
        return "started"
    }

    function _arrange(target, movedName, kind, entry) {
        if (!available)
            return "unavailable"
        if (acting)
            return "busy"
        const args = ["arrange"]
        target.forEach(p => args.push(p.name, String(p.x), String(p.y)))
        const started = _act(args, movedName)
        if (started !== "started")
            return started
        if (kind === "move")
            history = history.concat([entry]).slice(-historyLimit)
        else
            history = history.slice(0, -1)
        arrangeRequest = {
            kind: kind,
            moved: movedName,
            target: target,
            entry: entry
        }
        proposed = target
        return "started"
    }

    function _settleArrange(request, applied) {
        if (applied) {
            lastMoved = request.kind === "move" ? request.moved : ""
            return
        }
        if (request.kind === "undo")
            history = history.concat([request.entry])
        reconcileHistory = true
    }

    function _positions(rects) {
        if (!rects || typeof rects.length !== "number")
            return null
        const names = enabledOutputs.map(o => o.name)
        const out = []
        for (let i = 0; i < rects.length; i++) {
            const r = rects[i]
            const name = String(r && r.name)
            if (names.indexOf(name) === -1 || out.some(p => p.name === name) || !Number.isInteger(
                        r.x) || !Number.isInteger(r.y))
                return null
            out.push({
                         name: name,
                         x: r.x,
                         y: r.y
                     })
        }
        return out.length === names.length && names.length > 0 ? out : null
    }

    function _positionsKey(rects) {
        return rects.map(r => r.name + "@" + r.x + "," + r.y).sort().join(" ")
    }

    function _layoutKey(rows) {
        return rows.filter(o => o.enabled).map(o => o.name + ":" + o.width + "x" + o.height).sort().join(
                    " ")
    }

    function _trackLayout() {
        const layout = _layoutKey(outputs)
        const positions = _positionsKey(enabledOutputs)
        if (layout !== layoutKey) {
            history = []
            lastMoved = ""
        } else if (reconcileHistory) {
            const top = history[history.length - 1]
            if (top && _positionsKey(top) === positions)
                history = history.slice(0, -1)
        } else if (positions !== positionsKey) {
            history = []
            lastMoved = ""
        }
        reconcileHistory = false
        layoutKey = layout
        positionsKey = positions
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
        _trackLayout()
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
