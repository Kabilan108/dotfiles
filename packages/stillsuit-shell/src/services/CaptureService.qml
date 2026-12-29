import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property var context

    readonly property string apiVersion: "2"
    readonly property var phases: ["idle", "selecting", "recording", "paused", "processing", "done",
        "error"]
    readonly property var settings: context.settings ? context.settings.values : ({})
    readonly property string socketPath: String(settings.dictatorCaptureSocketPath || "")
    readonly property var startCommand: Array.isArray(settings.dictatorCaptureStartCommand)
                                        ? settings.dictatorCaptureStartCommand : []
    readonly property bool configured: socketPath.charAt(0) === "/"
    readonly property bool connected: connectionState === "connected" && received
    readonly property bool canStartService: configured && !connected && startCommand.length > 0

    readonly property string phase: connected ? String(snapshot.phase || "idle") : "unavailable"
    readonly property bool paused: phase === "paused"
    readonly property bool processing: phase === "processing"
    readonly property bool active: phase === "recording" || paused || processing
    readonly property bool completed: phase === "done"
    readonly property string title: String(snapshot.title || "")
    readonly property string label: String(snapshot.label || "")
    readonly property string output: String(snapshot.output || "")
    readonly property bool microphone: snapshot.microphone === true
    readonly property bool desktopAudio: snapshot.desktop_audio === true
    readonly property string keys: String(snapshot.keys || "shortcuts")
    readonly property bool drawing: snapshot.drawing === true
    readonly property string elapsedText: _duration(snapshot.elapsed_ms)
    readonly property var actions: Array.isArray(snapshot.actions) ? snapshot.actions : []
    readonly property var defaults: _object(snapshot.defaults)
    readonly property var progress: snapshot.progress || null
    readonly property var result: snapshot.result || null
    readonly property var job: snapshot.job || null
    readonly property string errorMessage: replyError !== "" ? replyError : String(snapshot.error
                                                                                   || "")
    readonly property bool commandPending: pendingKind !== ""

    property var snapshot: ({})
    property bool received: false
    property bool dismissWhenIdle: false
    property string connectionState: configured ? "connecting" : "unconfigured"
    property int reconnectAttempts: 0
    property string pendingId: ""
    property string pendingKind: ""
    property string replyError: ""
    property int _nextId: 0

    function _object(value) {
        return value && typeof value === "object" && !Array.isArray(value) ? value : ({})
    }

    function _duration(milliseconds) {
        var total = Math.max(0, Math.floor((Number(milliseconds) || 0) / 1000))
        function pad(value) {
            return String(value).padStart(2, "0")
        }
        var hours = Math.floor(total / 3600)
        var rest = pad(Math.floor(total % 3600 / 60)) + ":" + pad(total % 60)
        return hours > 0 ? pad(hours) + ":" + rest : rest
    }

    function can(action) {
        return connected && !commandPending && actions.indexOf(action) !== -1
    }

    function presetDefaults(preset) {
        return _object(defaults[preset])
    }

    function send(command, fields) {
        var socket = socketLoader.item
        if (!connected || !socket)
            return "unavailable"
        if (commandPending)
            return "busy"
        var request = Object.assign({}, fields || {}, {
                                        id: String(++_nextId),
                                        cmd: command
                                    })
        pendingId = request.id
        pendingKind = command
        replyError = ""
        replyTimer.restart()
        socket.write(JSON.stringify(request) + "\n")
        socket.flush()
        return "started"
    }

    function _perform(action, command, fields) {
        return can(action) ? send(command, fields) : commandPending ? "busy" : "unavailable"
    }

    function start(request) {
        return _perform("start", "start", request)
    }
    function togglePause() {
        return paused ? _perform("resume", "resume") : _perform("pause", "pause")
    }
    function stop(meeting) {
        return _perform("stop", "stop", meeting === true ? {
                                                               meeting: true
                                                           } : {})
    }
    function cancel() {
        return _perform("cancel", "cancel")
    }
    function dismiss() {
        return _perform("dismiss", "dismiss")
    }
    function toggleDrawing() {
        return _perform("draw", "draw")
    }
    function rename(requestedTitle) {
        var value = String(requestedTitle || "").trim()
        return value === "" ? "invalid" : _perform("rename", "rename", {
                                                       title: value
                                                   })
    }
    function exportAs(format) {
        return ["gif", "webm"].indexOf(format) === -1 ? "invalid" : _perform("export", "export", {
                                                                                 format: format
                                                                             })
    }
    function handToMeeting() {
        return _perform("meeting", "meeting")
    }
    function publish() {
        return _perform("publish", "publish")
    }
    function copy() {
        return _perform("copy", "copy")
    }
    function openResult() {
        return _perform("open", "open")
    }
    function openFolder() {
        return _perform("open_folder", "open_folder")
    }

    function startService() {
        if (!canStartService)
            return "unavailable"
        Quickshell.execDetached(startCommand)
        reconnectAttempts = 0
        reconnectTimer.interval = 500
        reconnectTimer.restart()
        return "started"
    }

    function _finishCommand(error) {
        replyTimer.stop()
        pendingId = ""
        pendingKind = ""
        replyError = String(error || "")
    }

    function applyLine(line) {
        var message
        try {
            message = JSON.parse(String(line || "").trim())
        } catch (error) {
            return
        }
        if (!message || typeof message !== "object")
            return
        if (message.type === "state") {
            if (phases.indexOf(message.phase) === -1)
                return
            snapshot = message
            received = true
        } else if (message.type === "reply" && String(message.id || "") === pendingId && pendingId
                   !== "") {
            _finishCommand(message.ok === true ? "" : String(message.error
                                                             || "The capture service refused this"))
        }
    }

    function _reconnect() {
        received = false
        snapshot = {}
        _finishCommand("")
        if (!configured || reconnectTimer.running)
            return
        reconnectTimer.interval = Math.min(8000, Math.round(1000 * Math.pow(1.35,
                                                                            reconnectAttempts)))
        reconnectAttempts++
        reconnectTimer.restart()
    }

    onPhaseChanged: replyError = ""

    Timer {
        id: replyTimer
        interval: 10000
        onTriggered: root._finishCommand("The capture service did not answer")
    }
    Timer {
        id: reconnectTimer
        onTriggered: {
            socketLoader.active = false
            root.connectionState = root.configured ? "connecting" : "unconfigured"
            socketLoader.active = root.configured
        }
    }
    Loader {
        id: socketLoader
        active: root.configured
        sourceComponent: Component {
            Socket {
                path: root.socketPath
                connected: true
                onConnectedChanged: {
                    if (connected) {
                        reconnectTimer.stop()
                        root.connectionState = "connected"
                        root.reconnectAttempts = 0
                    } else if (root.configured) {
                        root.connectionState = "disconnected"
                        root._reconnect()
                    }
                }
                onError: function (error) {
                    root.connectionState = "error"
                    root._reconnect()
                }
                parser: SplitParser {
                    splitMarker: "\n"
                    onRead: function (data) {
                        root.applyLine(data)
                    }
                }
            }
        }
    }
}
