import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Scope {
    id: root

    required property var context

    readonly property string apiVersion: "1"
    readonly property var settings: context.settings ? context.settings.values : ({})
    readonly property string brightnessMaxPath: String(settings.brightnessMaxPath || "")
    readonly property string brightnessPath: String(settings.brightnessPath || "")
    readonly property real volume: Pipewire.defaultAudioSink?.audio.volume ?? 0
    readonly property bool muted: Pipewire.defaultAudioSink?.audio.muted ?? false
    readonly property real microphoneLevel: Pipewire.defaultAudioSource?.audio.volume ?? 0
    readonly property bool microphoneMuted: Pipewire.defaultAudioSource?.audio.muted ?? false
    readonly property bool audioSettling: audioReady.running
    readonly property bool microphoneSettling: audioReady.running || sourceSettle.running

    property real brightness: -1
    property int maxBrightness: 255
    property bool volumeVisible: false
    property bool microphoneVisible: false
    property bool brightnessVisible: false

    function revealVolume() {
        if (audioSettling)
            return
        volumeVisible = true
        volumeHide.restart()
    }

    function revealMicrophone() {
        if (microphoneSettling)
            return
        microphoneVisible = true
        microphoneHide.restart()
    }

    function settleMicrophone() {
        microphoneVisible = false
        microphoneHide.stop()
        sourceSettle.restart()
    }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }
    Timer {
        id: audioReady
        interval: 500
        running: true
        onTriggered: running = false
    }
    Timer {
        id: sourceSettle
        interval: 500
    }
    Connections {
        target: Pipewire
        function onDefaultAudioSourceChanged() {
            root.settleMicrophone()
        }
    }
    Connections {
        target: Pipewire.defaultAudioSink?.audio ?? null
        function onVolumeChanged() {
            root.revealVolume()
        }
        function onMutedChanged() {
            root.revealVolume()
        }
    }
    Connections {
        target: Pipewire.defaultAudioSource?.audio ?? null
        function onVolumeChanged() {
            root.revealMicrophone()
        }
        function onMutedChanged() {
            root.revealMicrophone()
        }
    }
    Timer {
        id: volumeHide
        interval: root.context.theme.motion.slow * 12
        onTriggered: root.volumeVisible = false
    }
    Timer {
        id: microphoneHide
        interval: root.context.theme.motion.slow * 12
        onTriggered: root.microphoneVisible = false
    }
    Timer {
        id: brightnessHide
        interval: root.context.theme.motion.slow * 12
        onTriggered: root.brightnessVisible = false
    }
    FileView {
        path: root.brightnessMaxPath
        onLoaded: {
            var value = Number(text())
            if (isFinite(value) && value > 0)
                root.maxBrightness = value
        }
    }
    FileView {
        path: root.brightnessPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var value = Number(text()) / root.maxBrightness
            if (!isFinite(value))
                return
            if (root.brightness >= 0 && Math.abs(value - root.brightness) > 0.005) {
                root.brightnessVisible = true
                brightnessHide.restart()
            }
            root.brightness = value
        }
    }
}
