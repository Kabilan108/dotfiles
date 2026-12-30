pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "plugins/builtin/recording" as Recording
import "services" as Services
import "tests/FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: fixture

    readonly property string outputId: Quickshell.screens.length > 0 ? String(
                                                                           Quickshell.screens[0].name) :
                                                                       ""
    property var theme: FixtureTheme.create()

    QtObject {
        id: settings
        property var values: ({
                                  dictatorCaptureSocketPath: Quickshell.env("CAPTURE_SOCKET"),
                                  dictatorCaptureStartCommand: ["touch", Quickshell.env(
                                          "CAPTURE_STARTED")],
                                  reducedMotion: true
                              })
    }
    QtObject {
        id: serviceContext
        property var settings: settings
    }
    Services.CaptureService {
        id: capture
        context: serviceContext
    }
    QtObject {
        id: meeting
        property bool active: false
        property bool completionVisible: false
        property bool failureVisible: false
        property string phase: "idle"
        property string label: ""
        property string notePath: ""
        property string errorMessage: ""
        property string jobsStateStatus: "ready"
        property bool retryConfigured: false
        property bool actionRunning: false
        property string retryingJobId: ""
        property string discardingJobId: ""
        property var snapshot: ({})
        property var jobs: []
        function refresh() {
        }
    }
    QtObject {
        id: workflows
        property var recording: capture
        property var meeting: meeting
    }
    QtObject {
        id: services
        function get(pluginId) {
            return pluginId === "stillsuit.workflows" ? workflows : null
        }
    }
    QtObject {
        id: actions
        function surfaceClose(pluginId) {
            panel.close()
            otherPanel.close()
            return "ok"
        }
        function surfaceOpen(pluginId, payloadJson) {
            panel.open(payloadJson)
            return "ok"
        }
        function surfaceToggle(pluginId, payloadJson) {
            return panel.opened ? surfaceClose(pluginId) : surfaceOpen(pluginId, payloadJson)
        }
    }
    QtObject {
        id: context
        property var theme: fixture.theme
        property var services: services
        property var actions: actions
        property var settings: settings
        property var compositor: ({
                                      focusedOutputId: fixture.outputId,
                                      outputs: [
                                          {
                                              id: fixture.outputId,
                                              name: fixture.outputId,
                                              logical: {
                                                  width: 1280,
                                                  height: 720
                                              }
                                          },
                                          {
                                              id: "SIDE-1",
                                              name: "SIDE-1",
                                              logical: {
                                                  width: 1920,
                                                  height: 1080
                                              }
                                          }
                                      ]
                                  })
    }

    Window {
        id: stage
        visible: true
        width: panel.implicitWidth + 40
        height: 700
        color: "#1b1d22"

        Recording.RecordingPanel {
            id: panel
            x: 20
            y: 20
            visible: true
            width: implicitWidth
            height: 660
            context: context
            screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
            outputId: fixture.outputId
            service: microphone
        }
    }
    Recording.RecordingPanel {
        id: otherPanel
        context: context
        outputId: "SIDE-1"
        service: microphone
    }
    Recording.RecordingWidget {
        id: widget
        visible: false
        context: context
        outputId: fixture.outputId
        service: microphone
    }
    Recording.Service {
        id: microphone
        context: context
    }

    function find(item, name) {
        if (item.objectName === name)
            return item
        for (const child of item.children) {
            const found = find(child, name)
            if (found)
                return found
        }
        return null
    }

    IpcHandler {
        target: "stillsuit-capture-panel-fixture"

        function ready(): string {
            return Quickshell.screens.length > 0 ? "ready" : "loading"
        }
        function open(): string {
            panel.open("")
            return "open"
        }
        function close(): string {
            panel.close()
            otherPanel.close()
            return "closed"
        }
        function call(name: string, argument: string): string {
            return String(argument === "" ? panel[name]() : panel[name](argument))
        }
        function set(name: string, value: string): string {
            panel[name] = JSON.parse(value)
            return "ok"
        }
        function press(name: string): string {
            const item = fixture.find(panel, name)
            if (!item)
                return "missing"
            if (!item.visible)
                return "hidden"
            return item.trigger() ? "pressed" : "disabled"
        }
        function toggleFromBar(): string {
            widget.toggleRecording()
            return "ok"
        }
        function shows(name: string): string {
            const item = fixture.find(panel, name)
            return item && item.visible ? "yes" : "no"
        }
        function label(name: string): string {
            const item = fixture.find(panel, name)
            return item ? String(item.label || item.text || item.accessibleName) : "missing"
        }
        function state(): string {
            return JSON.stringify({
                                      connection: capture.connectionState,
                                      phase: capture.phase,
                                      mode: panel.mode,
                                      opened: panel.opened,
                                      drawer: panel.drawer,
                                      kind: panel.kind,
                                      annotate: panel.annotate,
                                      preset: panel.preset,
                                      target: panel.captureTarget,
                                      keys: panel.keyDisplay,
                                      microphone: panel.microphone,
                                      desktopAudio: panel.desktopAudio,
                                      monitor: panel.selectedMonitor,
                                      canStart: panel.canStart,
                                      status: panel.activeStatus,
                                      elapsed: capture.elapsedText,
                                      error: capture.errorMessage,
                                      pending: capture.pendingKind,
                                      countdown: panel.completionCountdownRunning,
                                      micState: panel.microphoneState,
                                      widgetVisible: !widget.collapsed,
                                      widgetLabel: widget.outputLabel,
                                      widgetIcon: widget.indicatorIconName,
                                      widgetName: widget.accessibleName,
                                      micCaptured: microphone.microphoneCaptured
                                  })
        }
    }
}
