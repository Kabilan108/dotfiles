pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

QtObject {
    id: root

    property bool enabled: false
    readonly property int capacity: 4096
    property var events: []
    property int count: 0
    property int sequence: 0
    property int firstSerial: 1
    property int presented: 0
    property QtObject service: null
    property Connections updates: Connections {
        target: root.service
        ignoreUnknownSignals: true
        function onSystemOutputsChanged() {
            root.updated("outputs")
        }
        function onSnapshotChanged() {
            root.updated("snapshot")
        }
    }
    property ElapsedTimer clock: ElapsedTimer {}
    property FrameSample bar: FrameSample {
        surface: "bar"
    }
    property FrameSample panel: FrameSample {
        surface: "panel"
    }

    component FrameSample: QtObject {
        id: frame
        property Item subject: null
        property int pending: 0
        property int rendering: 0
        required property string surface

        function reset() {
            subject = null
            pending = 0
            rendering = 0
        }

        function expect(item, serial) {
            if (pending || rendering)
                root.note("superseded", surface, pending || rendering)
            if (!subject || item.Window.window !== subject.Window.window)
                reset()
            subject = item
            pending = serial
        }

        property Connections renderingSignals: Connections {
            target: frame.subject ? frame.subject.Window.window : null
            function onAfterAnimating() {
                if (!frame.pending || !frame.subject || !frame.subject.visible || frame.subject.width
                        <= 0 || frame.subject.height <= 0)
                    return
                if (frame.rendering) {
                    root.note("ambiguous", frame.surface, frame.pending)
                    frame.reset()
                    return
                }
                frame.rendering = frame.pending
                frame.pending = 0
                root.note("sync", frame.surface, frame.rendering)
            }
            function onFrameSwapped() {
                if (!frame.rendering)
                    return
                if (!frame.pending && frame.subject && frame.subject.visible)
                    root.note("swap", frame.surface, frame.rendering)
                frame.rendering = 0
                if (!frame.pending)
                    frame.reset()
            }
        }
    }

    function start() {
        clear()
        clock.restart()
        enabled = true
        return "ok"
    }

    function clear() {
        stop()
        events = []
        count = 0
        firstSerial = sequence + 1
        return "ok"
    }

    function stop() {
        enabled = false
        service = null
        presented = 0
        bar.reset()
        panel.reset()
        return "ok"
    }

    function dump() {
        var start = Math.max(0, count - capacity)
        var result = []
        for (var i = start; i < count; i++)
            result.push(events[i % capacity])
        return JSON.stringify({
                                  enabled: enabled,
                                  dropped: start,
                                  events: result
                              })
    }

    function note(kind, name, serial) {
        if (!enabled)
            return
        events[count % capacity] = {
            us: Math.round(clock.elapsedNs() / 1000),
            kind: kind,
            name: name,
            serial: serial
        }
        count++
    }

    function press(item, target, edge) {
        var serial = ++sequence
        note(edge ? "press-edge" : "press", target, serial)
        bar.expect(item, serial)
        return serial
    }

    function request(pluginId, previous) {
        var serial = ++sequence
        note(!previous ? "open" : previous === pluginId ? "repeat" : "switch", pluginId, serial)
        return serial
    }

    function present(instance, pluginId, serial) {
        presented = serial
        note("present", pluginId, serial)
        panel.expect(instance, serial)
        service = (pluginId === "stillsuit.audio" || pluginId === "stillsuit.network")
                && Qt.isQtObject(instance.service) ? instance.service : null
    }

    function updated(source) {
        if (!service)
            return
        note("update", source, presented)
        service = null
    }

    function dismiss(pluginId) {
        note("dismiss", pluginId, presented)
        presented = 0
        service = null
        panel.reset()
    }
}
