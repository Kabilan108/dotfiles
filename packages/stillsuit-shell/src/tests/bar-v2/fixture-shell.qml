import QtQuick
import Quickshell
import Quickshell.Io
import "plugins/builtin/bar" as Bar
import "plugins/builtin/clock" as Clock
import "plugins/builtin/osd" as Osd
import "plugins/builtin/workspaces" as Workspaces

ShellRoot {
    id: fixture

    property int clockServiceInstances: 0
    property int workspaceConstructionCount: 0
    property int clockConstructionCount: 0
    property var focusedWorkspaceIds: []
    property var markersBuilt: ({
                                    a: 0,
                                    b: 0,
                                    c: 0
                                })
    property var markersLive: ({
                                   a: 0,
                                   b: 0,
                                   c: 0
                               })
    readonly property var markerRegistrations: ["a", "b", "c"].map(function (label, index) {
        return {
            component: markerComponent,
            context: context,
            service: {
                label: label
            },
            manifest: {
                id: "stillsuit.marker-" + label
            },
            defaultSection: "right",
            order: index + 1,
            allowMultiple: false
        }
    })

    function recordMarker(label, built) {
        var nextBuilt = Object.assign({}, markersBuilt)
        var nextLive = Object.assign({}, markersLive)
        if (built)
            nextBuilt[label]++
        nextLive[label] += built ? 1 : -1
        markersBuilt = nextBuilt
        markersLive = nextLive
    }
    readonly property var workspaceRegistration: ({
                                                      component: workspaceComponent,
                                                      context: context,
                                                      manifest: {
                                                          id: "stillsuit.workspaces"
                                                      },
                                                      defaultSection: "left",
                                                      allowMultiple: false
                                                  })
    readonly property var clockRegistration: ({
                                                  component: clockComponent,
                                                  context: context,
                                                  service: clockService,
                                                  manifest: {
                                                      id: "stillsuit.clock"
                                                  },
                                                  defaultSection: "center",
                                                  allowMultiple: false
                                              })
    property var productionWorkspaceCounts: ({})
    readonly property string primaryOutputId: Quickshell.screens.length > 0 ? String(
                                                                                  Quickshell.screens[0].name) :
                                                                              ""
    readonly property string secondaryOutputId: Quickshell.screens.length > 1 ? String(
                                                                                    Quickshell.screens[1].name) :
                                                                                ""

    function activateSecondary(workspaceId) {
        var next = Object.assign({}, context.compositor)
        next.workspaces = context.compositor.workspaces.map(function (workspace) {
            return workspace.output === fixture.secondaryOutputId ? Object.assign({}, workspace, {
                                                                                      is_active:
                                                                                      workspace.id
                                                                                      === workspaceId
                                                                                  }) : workspace
        })
        context.compositor = next
    }

    property bool osdStartupRevealed: true
    readonly property real osdMeterWidth: 188

    function findOsdItem(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        for (var i = 0; i < item.children.length; i++) {
            var found = fixture.findOsdItem(item.children[i], name)
            if (found)
                return found
        }
        return null
    }

    function osdItem(name) {
        return fixture.findOsdItem(primaryOsd.window.contentItem, name)
    }

    function channelsNear(left, right) {
        var a = Qt.color(left)
        var b = Qt.color(right)
        return Math.abs(a.r - b.r) < 0.004 && Math.abs(a.g - b.g) < 0.004 && Math.abs(a.b - b.b)
                < 0.004
    }

    function halfway(left, right) {
        var a = Qt.color(left)
        var b = Qt.color(right)
        return Qt.rgba((a.r + b.r) / 2, (a.g + b.g) / 2, (a.b + b.b) / 2, 1)
    }

    function recordWorkspace(outputId, count) {
        var next = Object.assign({}, productionWorkspaceCounts)
        next[String(outputId)] = count
        productionWorkspaceCounts = next
        workspaceConstructionCount++
    }

    QtObject {
        id: osdService

        property real volume: 0.42
        property bool muted: false
        property bool volumeVisible: false
        property real microphoneLevel: 0.41
        property bool microphoneMuted: false
        property bool microphoneVisible: false
        property real brightness: 0.68
        property bool brightnessVisible: false
    }

    QtObject {
        id: settings

        property var values: ({
                                  shadowMode: true,
                                  reducedMotion: false
                              })
    }

    QtObject {
        id: context

        property var settings: settings
        property var actions: ({
                                   workspaceFocus: function (workspaceId) {
                                       fixture.focusedWorkspaceIds
                                               = fixture.focusedWorkspaceIds.concat([workspaceId])
                                       return "ok"
                                   }
                               })
        property var logger: ({
                                  debug: function (message) {},
                                  info: function (message) {},
                                  warn: function (message) {
                                      console.warn(message)
                                  },
                                  error: function (message) {
                                      console.error(message)
                                  }
                              })
        property var compositor: ({
                                      focusedOutputId: fixture.secondaryOutputId,
                                      workspaces: [
                                          {
                                              id: 1,
                                              idx: 1,
                                              output: fixture.primaryOutputId,
                                              is_active: true,
                                              active_window_id: 11
                                          },
                                          {
                                              id: 2,
                                              idx: 1,
                                              output: fixture.secondaryOutputId,
                                              is_active: true,
                                              active_window_id: 22
                                          },
                                          {
                                              id: 3,
                                              idx: 2,
                                              output: fixture.secondaryOutputId,
                                              is_urgent: true
                                          }
                                      ],
                                      windows: [
                                          {
                                              id: 11,
                                              workspace_id: 1,
                                              is_focused: true,
                                              layout: {
                                                  pos_in_scrolling_layout: [1]
                                              }
                                          },
                                          {
                                              id: 22,
                                              workspace_id: 2,
                                              is_focused: true,
                                              layout: {
                                                  pos_in_scrolling_layout: [2]
                                              }
                                          },
                                          {
                                              id: 23,
                                              workspace_id: 2,
                                              layout: {
                                                  pos_in_scrolling_layout: [4]
                                              }
                                          }
                                      ]
                                  })
        property var theme: ({
                                 schemaVersion: 2,
                                 semantic: {
                                     background: {
                                         canvas: "#11111b"
                                     },
                                     surface: {
                                         bar: "#181825",
                                         panel: "#181825",
                                         raised: "#313244",
                                         overlay: "#1e1e2e",
                                         hover: "#45475a",
                                         pressed: "#585b70",
                                         selected: "#2b3a57"
                                     },
                                     content: {
                                         primary: "#cdd6f4",
                                         secondary: "#bac2de",
                                         muted: "#7f849c",
                                         disabled: "#6c7086",
                                         inverse: "#11111b"
                                     },
                                     outline: {
                                         subtle: "#313244",
                                         default: "#45475a",
                                         strong: "#6c7086",
                                         focus: "#89b4fa"
                                     },
                                     accent: {
                                         primary: "#89b4fa",
                                         hover: "#a9c9fb",
                                         pressed: "#6d9ee8",
                                         subtle: "#2b3a57",
                                         onAccent: "#11111b"
                                     },
                                     status: {
                                         info: "#89dceb",
                                         success: "#a6e3a1",
                                         warning: "#f9e2af",
                                         danger: "#f38ba8"
                                     },
                                     signal: {
                                         audio: "#a6e3a1",
                                         microphone: "#f38ba8",
                                         brightness: "#f9e2af",
                                         charging: "#fab387",
                                         recording: "#f38ba8"
                                     }
                                 },
                                 component: {
                                     bar: {
                                         background: "#181825",
                                         border: "#313244",
                                         separator: "#45475a",
                                         workspaceIdle: "#6c7086",
                                         workspaceActive: "#89b4fa",
                                         clusterHover: "#45475a",
                                         clusterActive: "#2b3a57",
                                         clusterText: "#bac2de",
                                         clusterActiveText: "#cdd6f4"
                                     },
                                     panel: {
                                         background: "#181825",
                                         border: "#45475a",
                                         section: "#313244",
                                         rowHover: "#45475a",
                                         rowSelected: "#2b3a57",
                                         rowDanger: "#3b222b",
                                         shadow: "#11111b"
                                     },
                                     control: {
                                         background: "#313244",
                                         hover: "#45475a",
                                         pressed: "#585b70",
                                         active: "#89b4fa",
                                         disabled: "#181825",
                                         outline: "#45475a",
                                         focus: "#89b4fa",
                                         text: "#cdd6f4",
                                         textDisabled: "#6c7086",
                                         onActive: "#11111b"
                                     },
                                     notification: {
                                         background: "#181825",
                                         border: "#45475a",
                                         info: "#89b4fa",
                                         success: "#a6e3a1",
                                         warning: "#f9e2af",
                                         danger: "#f38ba8",
                                         muted: "#6c7086"
                                     },
                                     osd: {
                                         border: "#45475a",
                                         track: "#45475a",
                                         fill: "#89b4fa",
                                         text: "#cdd6f4"
                                     }
                                 },
                                 typography: {
                                     bodyFamily: "sans-serif",
                                     monoFamily: "monospace",
                                     iconFamily: "Material Symbols Rounded",
                                     baseSize: 13,
                                     captionSize: 11,
                                     headingSize: 17,
                                     weightRegular: 400,
                                     weightMedium: 500,
                                     weightBold: 700
                                 },
                                 metrics: {
                                     spaceUnit: 4,
                                     radiusSmall: 5,
                                     radiusMedium: 7,
                                     radiusLarge: 11,
                                     barHeight: 28,
                                     barOuterGap: 0,
                                     barInnerGap: 7,
                                     iconSmall: 15,
                                     iconMedium: 18,
                                     iconLarge: 24,
                                     panelWidth: 380,
                                     panelPadding: 16,
                                     rowHeight: 38
                                 },
                                 motion: {
                                     fast: 66,
                                     normal: 99,
                                     slow: 143,
                                     distanceSmall: 4,
                                     distanceMedium: 10,
                                     easing: "out-cubic"
                                 },
                                 effects: {
                                     surfaceOpacity: 0.8,
                                     blurEnabled: true,
                                     blurRadius: 24,
                                     shadowOpacity: 0.5
                                 }
                             })
    }

    Clock.ClockService {
        id: clockService

        context: context
        Component.onCompleted: fixture.clockServiceInstances++
        Component.onDestruction: fixture.clockServiceInstances--
    }

    Component {
        id: workspaceComponent

        Workspaces.WorkspaceWidget {
            Component.onCompleted: fixture.recordWorkspace(outputId, workspaces.length)
        }
    }

    Component {
        id: markerComponent

        Item {
            required property var context
            required property var service
            required property string outputId
            implicitWidth: 4
            implicitHeight: 4
            Component.onCompleted: fixture.recordMarker(service.label, true)
            Component.onDestruction: fixture.recordMarker(service.label, false)
        }
    }

    Component {
        id: clockComponent

        Clock.ClockWidget {
            Component.onCompleted: fixture.clockConstructionCount++
        }
    }

    Bar.Bar {
        id: productionBar

        context: context
        outputScreens: Quickshell.screens
        widgetRegistrations: [fixture.workspaceRegistration, fixture.clockRegistration]
    }

    Item {
        Workspaces.WorkspaceWidget {
            id: primaryWorkspaces
            context: context
            outputId: fixture.primaryOutputId
        }
        Workspaces.WorkspaceWidget {
            id: secondaryWorkspaces
            context: context
            outputId: fixture.secondaryOutputId
        }
        Clock.ClockWidget {
            id: clockView
            context: context
            service: clockService
            outputId: fixture.primaryOutputId
        }
        Osd.OsdBar {
            id: audioBar
            context: context
            iconName: "volume-up"
            signalRole: "audio"
            value: osdService.volume
            label: "42%"
        }
        Osd.OsdBar {
            id: brightnessBar
            context: context
            iconName: "brightness"
            signalRole: "brightness"
            tintIcon: true
            value: osdService.brightness
            label: "68%"
        }
        Osd.OsdBar {
            id: mutedBar
            context: context
            iconName: "volume-mute"
            signalRole: "audio"
            value: osdService.volume
            muted: true
            label: "Mute"
        }
        Osd.OsdBar {
            id: zeroBar
            context: context
            iconName: "volume-down"
            signalRole: "audio"
            value: 0
            label: "0%"
        }
        Osd.OsdBar {
            id: preciseBar
            context: context
            iconName: "volume-up"
            signalRole: "audio"
            value: 0.537
            label: "54%"
        }
        Osd.OsdBar {
            id: loudBar
            context: context
            iconName: "volume-up"
            signalRole: "audio"
            value: 1.12
            label: "112%"
        }
        Osd.OsdBar {
            id: microphoneBar
            context: context
            iconName: "microphone"
            signalRole: "microphone"
            value: osdService.microphoneLevel
            label: "41%"
        }
        Osd.OsdBeacon {
            id: microphoneBeacon
            context: context
            iconName: "microphone-off"
            text: "Microphone muted"
        }
    }

    Osd.Service {
        id: realOsd

        context: context
        Component.onCompleted: Qt.callLater(function () {
            realOsd.revealVolume()
            realOsd.revealMicrophone()
            fixture.osdStartupRevealed = realOsd.volumeVisible || realOsd.microphoneVisible
        })
    }

    Osd.OsdOverlay {
        id: primaryOsd
        context: context
        screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
        service: osdService
        outputId: fixture.primaryOutputId
    }

    Osd.OsdOverlay {
        id: secondaryOsd
        context: context
        screen: Quickshell.screens.length > 1 ? Quickshell.screens[1] : null
        service: osdService
        outputId: fixture.secondaryOutputId
    }

    IpcHandler {
        target: "stillsuit-bar-v2-fixture"

        function ready(): string {
            return fixture.clockServiceInstances === 1 && fixture.workspaceConstructionCount === 2
                    ? "ready" : "loading"
        }

        function contracts(): string {
            var osdIdleHidden = !primaryOsd.visible && !secondaryOsd.visible
            osdService.brightnessVisible = true
            var osdBrightnessShown = primaryOsd.visible && secondaryOsd.visible
            osdService.brightnessVisible = false
            osdService.volumeVisible = true
            var osdVolumeShown = primaryOsd.visible && secondaryOsd.visible
            osdService.volumeVisible = false
            osdService.microphoneVisible = true
            var osdMicrophoneShown = primaryOsd.visible && secondaryOsd.visible
            osdService.microphoneVisible = false
            return JSON.stringify({
                                      barHeight: productionBar.barHeight,
                                      outerGap: productionBar.outerGap,
                                      exclusionZone: productionBar.exclusionZone,
                                      constructionCount: fixture.workspaceConstructionCount,
                                      outputIds: [fixture.primaryOutputId,
                                          fixture.secondaryOutputId],
                                      primaryProductionWorkspaces:
                                      fixture.productionWorkspaceCounts[fixture.primaryOutputId],
                                      secondaryProductionWorkspaces:
                                      fixture.productionWorkspaceCounts[fixture.secondaryOutputId],
                                      primaryWorkspaces: primaryWorkspaces.workspaces.length,
                                      secondaryWorkspaces: secondaryWorkspaces.workspaces.length,
                                      secondaryColumns: secondaryWorkspaces.columns,
                                      secondaryFocusedColumn: secondaryWorkspaces.focusedColumn,
                                      inline: primaryWorkspaces.inlineLayout
                                              && secondaryWorkspaces.inlineLayout,
                                      clockServiceInstances: fixture.clockServiceInstances,
                                      clockSeconds: clockService.systemClock.precision
                                                    === SystemClock.Seconds && clockView.timeText
                                                    === Qt.formatDateTime(clockService.now,
                                                                          "h:mm:ss AP"),
                                      osdViews: 2,
                                      osdOutputIds: [primaryOsd.outputId, secondaryOsd.outputId],
                                      sharedOsdService: primaryOsd.service === secondaryOsd.service,
                                      stableOsdBar: [brightnessBar, mutedBar, zeroBar, preciseBar,
                                          loudBar, microphoneBar].every(function (bar) {
                                              return bar.implicitWidth === audioBar.implicitWidth
                                                      && bar.implicitHeight === 44
                                                      && bar.meter.width === fixture.osdMeterWidth
                                          }) && audioBar.implicitHeight === 44,
                                      osdPanelBackground: String(audioBar.backgroundColor)
                                                          === String(
                                                              context.theme.semantic.surface.panel),
                                      osdPlateLift: fixture.channelsNear(audioBar.plateTopColor,
                                                                         fixture.halfway(
                                                                             context.theme.semantic.surface.raised,
                                                                             context.theme.semantic.surface.panel)),
                                      osdPillRadius: audioBar.surfaceRadius === audioBar.height / 2
                                                     && microphoneBeacon.surfaceRadius
                                                     === microphoneBeacon.height / 2,
                                      osdMutedMeter: mutedBar.meter.targetValue === 0
                                                     && mutedBar.meter.fillWidth === 0 && String(
                                                         mutedBar.iconColor) === String(
                                                         microphoneBeacon.iconColor),
                                      osdZeroMeter: zeroBar.meter.targetValue === 0
                                                    && zeroBar.meter.fillWidth === 0,
                                      osdPreciseMeter: preciseBar.meter.targetValue === 0.537
                                                       && Math.abs(preciseBar.meter.fillWidth
                                                                   - fixture.osdMeterWidth * 0.537)
                                                       < 0.000001,
                                      osdClampedMeter: loudBar.meter.targetValue === 1
                                                       && loudBar.meter.fillWidth
                                                       === fixture.osdMeterWidth,
                                      osdBeaconIcon: String(microphoneBeacon.iconColor) === String(
                                                         context.theme.semantic.status.danger),
                                      microphoneSignal: String(microphoneBar.signalColor) === String(
                                                            context.theme.semantic.signal.microphone),
                                      brightnessIconTint: String(brightnessBar.iconColor) === String(
                                                              context.theme.semantic.signal.brightness),
                                      audioIconPlain: String(audioBar.iconColor) === String(
                                                          context.theme.component.osd.text),
                                      osdPassive: primaryOsd.window.focusable === false
                                                  && secondaryOsd.window.focusable === false
                                                  && primaryOsd.window.mask !== null,
                                      osdTrack: String(audioBar.trackColor) === String(
                                                    context.theme.component.osd.track),
                                      osdFillAssignment: String(audioBar.configuredFillColor)
                                                         === String(
                                                             context.theme.component.osd.fill),
                                      osdText: String(audioBar.textColor) === String(
                                                   context.theme.component.osd.text),
                                      audioSignal: String(audioBar.signalColor) === String(
                                                       context.theme.semantic.signal.audio),
                                      brightnessSignal: String(brightnessBar.signalColor) === String(
                                                            context.theme.semantic.signal.brightness),
                                      osdIdleHidden: osdIdleHidden,
                                      osdBrightnessShown: osdBrightnessShown,
                                      osdVolumeShown: osdVolumeShown,
                                      osdMicrophoneShown: osdMicrophoneShown,
                                      accessible: audioBar.accessibleName !== ""
                                                  && brightnessBar.accessibleName !== ""
                                                  && microphoneBar.accessibleName !== ""
                                                  && microphoneBeacon.Accessible.name
                                                  === "Microphone muted"
                                                  && primaryWorkspaces.accessibleName !== ""
                                                  && clockView.accessibleName !== ""
                                  })
        }

        function osdScene(scene: string): string {
            osdService.volume = scene === "zero" ? 0 : scene === "precise" ? 0.537 : 0.42
            osdService.muted = scene === "muted"
            var stacked = scene === "stacked" || scene === "stackedMuted"
            osdService.microphoneMuted = scene === "micMuted" || scene === "stackedMuted"
            osdService.volumeVisible = scene !== "idle" && scene !== "micMuted" && scene
                    !== "micLevel"

            osdService.microphoneVisible = stacked || scene === "micMuted" || scene === "micLevel"
            osdService.brightnessVisible = stacked
            return "ok"
        }

        function osdLayout(): string {
            var volume = fixture.osdItem("osd-volume")
            var microphone = fixture.osdItem("osd-microphone")
            var beacon = fixture.osdItem("osd-microphone-muted")
            var brightness = fixture.osdItem("osd-brightness")
            var shown = [volume, microphone, beacon, brightness].filter(function (item) {
                return item && item.visible
            }).map(function (item) {
                return item.objectName
            })
            return JSON.stringify({
                                      shown: shown,
                                      windowHeight: primaryOsd.window.implicitHeight,
                                      volumeIcon: volume.iconName,
                                      volumeLabel: volume.label,
                                      volumeMuted: volume.muted,
                                      volumeTarget: volume.meter.targetValue,
                                      volumeWidth: volume.implicitWidth,
                                      volumeX: volume.x,
                                      microphoneLabel: microphone.label,
                                      microphoneTarget: microphone.meter.targetValue,
                                      microphoneWidth: microphone.implicitWidth,
                                      beaconCentered: Math.abs(beacon.x + beacon.width / 2
                                                               - beacon.parent.width / 2) < 1,
                                      beaconNarrower: beacon.width < volume.width,
                                      brightnessWidth: brightness.implicitWidth,
                                      brightnessTinted: String(brightness.iconColor) === String(
                                                            context.theme.semantic.signal.brightness)
                                                        && String(volume.iconColor) === String(
                                                            context.theme.component.osd.text)
                                  })
        }

        function osdServiceState(): string {
            return JSON.stringify({
                                      startupRevealed: fixture.osdStartupRevealed,
                                      settling: realOsd.audioSettling,
                                      microphoneSettling: realOsd.microphoneSettling,
                                      volumeVisible: realOsd.volumeVisible,
                                      microphoneVisible: realOsd.microphoneVisible,
                                      brightnessVisible: realOsd.brightnessVisible
                                  })
        }

        function osdReveal(kind: string): string {
            if (kind === "volume")
                realOsd.revealVolume()
            else if (kind === "microphone")
                realOsd.revealMicrophone()
            else if (kind === "sourceChange")
                realOsd.settleMicrophone()
            return "ok"
        }

        function wheel(): string {
            var original = context.compositor
            fixture.focusedWorkspaceIds = []
            var results = [secondaryWorkspaces.scrollWorkspaces(-60),
                           secondaryWorkspaces.scrollWorkspaces(-60),
                           secondaryWorkspaces.scrollWorkspaces(-120),
                           secondaryWorkspaces.scrollWorkspaces(120),
                           secondaryWorkspaces.scrollWorkspaces(120),
                           primaryWorkspaces.scrollWorkspaces(-120)]
            var report = {
                results: results,
                displayedAfterScroll: secondaryWorkspaces.displayedWorkspace.id,
                requestedAfterScroll: secondaryWorkspaces.requestedWorkspaceIds
            }
            fixture.activateSecondary(3)
            report.displayedAtIntermediate = secondaryWorkspaces.displayedWorkspace.id
            report.requestedAtIntermediate = secondaryWorkspaces.requestedWorkspaceIds
            fixture.activateSecondary(2)
            report.displayedAtTarget = secondaryWorkspaces.displayedWorkspace.id
            report.requestedAtTarget = secondaryWorkspaces.requestedWorkspaceIds
            secondaryWorkspaces.requestWorkspace(secondaryWorkspaces.workspaces[1])
            report.displayedOnRequest = secondaryWorkspaces.displayedWorkspace.id
            fixture.activateSecondary(2)
            report.displayedOnRepeat = secondaryWorkspaces.displayedWorkspace.id
            context.compositor = Object.assign({}, context.compositor, {
                                                   workspaces: context.compositor.workspaces.concat(
                                                                   [
                                                                       {
                                                                           id: 4,
                                                                           idx: 3,
                                                                           output: fixture.secondaryOutputId
                                                                       }
                                                                   ])
                                               })
            fixture.activateSecondary(4)
            report.displayedAfterOtherSwitch = secondaryWorkspaces.displayedWorkspace.id
            report.requestedAfterOtherSwitch = secondaryWorkspaces.requestedWorkspaceIds
            report.focused = fixture.focusedWorkspaceIds
            context.compositor = original
            return JSON.stringify(report)
        }

        function resync(): string {
            productionBar.widgetRegistrations = [fixture.workspaceRegistration,
                                                 fixture.clockRegistration]
            return "ok"
        }

        function addMarkers(): string {
            productionBar.widgetRegistrations = [fixture.workspaceRegistration,
                                                 fixture.clockRegistration,
                                                 fixture.markerRegistrations[0],
                                                 fixture.markerRegistrations[1],
                                                 fixture.markerRegistrations[2]]
            return "ok"
        }

        function removeMiddleMarker(): string {
            productionBar.widgetRegistrations = [fixture.workspaceRegistration,
                                                 fixture.clockRegistration,
                                                 fixture.markerRegistrations[0],
                                                 fixture.markerRegistrations[2]]
            return "ok"
        }

        function replaceClock(): string {
            productionBar.widgetRegistrations = [fixture.workspaceRegistration,
                                                 {
                                                     component: clockComponent,
                                                     context: context,
                                                     service: clockService,
                                                     manifest: {
                                                         id: "stillsuit.clock"
                                                     },
                                                     defaultSection: "center",
                                                     allowMultiple: false
                                                 }
                    ]
            return "ok"
        }

        function constructions(): string {
            return JSON.stringify({
                                      workspaces: fixture.workspaceConstructionCount,
                                      clocks: fixture.clockConstructionCount,
                                      markersBuilt: fixture.markersBuilt,
                                      markersLive: fixture.markersLive
                                  })
        }

        function reducedMotion(): string {
            settings.values = ({
                                   shadowMode: true,
                                   reducedMotion: true
                               })
            return JSON.stringify({
                                      osdDuration: audioBar.motionDuration
                                  })
        }
    }
}
