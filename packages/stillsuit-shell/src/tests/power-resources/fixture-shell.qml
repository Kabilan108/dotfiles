import QtQuick
import Quickshell
import "plugins/builtin/battery" as BatteryPlugin
import "plugins/builtin/battery/Power.js" as Power
import "plugins/builtin/resources" as Resources
import "services" as Services
import "tests/FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: root

    property int checks: 0
    property var fakeContext: QtObject {
        property var theme: FixtureTheme.create()
        property var panels: QtObject {
            function isOpen(pluginId) {
                return false
            }
        }
        property var actions: QtObject {
            function surfaceToggle(pluginId, payloadJson) {
                return "ok"
            }
        }
    }

    FloatingWindow {
        id: batteryPanelWindow

        visible: true
        implicitWidth: 420
        implicitHeight: 640
        color: "transparent"
    }

    property var batteryPanelContext: QtObject {
        property var theme: root.fakeContext.theme
        property var settings: QtObject {
            property var values: ({})
        }
        property var services: QtObject {
            function get(pluginId) {
                return pluginId === "stillsuit.power" ? power : null
            }
        }
    }

    property var unavailablePowerContext: QtObject {
        property var theme: root.fakeContext.theme
        property var services: QtObject {
            function get(pluginId) {
                return pluginId === "stillsuit.power" ? livePower : null
            }
        }
    }

    property var fakeBatteryDevice: QtObject {
        property bool isPresent: true
        property real percentage: 0.56
        property real timeToEmpty: 7200
        property real timeToFull: 0
    }

    property var fakeDetailDevice: QtObject {
        property real changeRate: NaN
    }

    property var fakeBatteryModel: QtObject {
        property int revision: 1
        property var device: root.fakeBatteryDevice
        property var detailDevice: root.fakeDetailDevice
        property string state: "discharging"
        property var details: ({
                                   healthPercent: "83.9026%",
                                   capacityWh: "46.1538 Wh",
                                   designCapacityWh: "55.0088 Wh",
                                   cycleCount: "181",
                                   powerDrawWatts: "12.47 W",
                                   chargeStartThreshold: "75%",
                                   chargeEndThreshold: "80%",
                                   chargeThresholdSupported: "yes"
                               })
    }

    property var missingBatteryDevice: QtObject {
        property bool isPresent: true
        property real percentage: NaN
        property real timeToEmpty: NaN
        property real timeToFull: NaN
    }

    property var missingBatteryModel: QtObject {
        property int revision: 1
        property var device: root.missingBatteryDevice
        property string state: "unknown"
        property var details: ({})
    }

    property var fakePowerModel: QtObject {
        property int revision: 1
        property var profiles: ["power-saver", "balanced", "performance"]
        property string activeProfile: "balanced"
        property string actionResult: "ok"

        function setProfile(profile) {
            if (actionResult === "ok")
                activeProfile = profile
            return actionResult
        }
    }

    Services.BatteryService {
        id: battery
        context: root.fakeContext
        model: root.fakeBatteryModel
    }

    Services.BatteryService {
        id: missingBattery
        context: root.fakeContext
        model: root.missingBatteryModel
    }

    Services.PowerService {
        id: power
        context: root.fakeContext
        model: root.fakePowerModel
    }

    Services.PowerService {
        id: livePower
        context: root.fakeContext
    }

    Services.BatteryService {
        id: liveBattery
        context: root.fakeContext
    }

    property var fakeLiveBatteryDevice: QtObject {
        property bool healthSupported: true
        property real healthPercentage: 91.24
        property real energyCapacity: 50.04
    }

    Resources.ResourceService {
        id: resources
        context: root.fakeContext
        refreshTimer.running: false
    }

    Component.onCompleted: Qt.callLater(run)

    property int lifecyclePhase: 0
    Timer {
        id: lifecycleCheck
        interval: 200
        onTriggered: root.checkLifecycle()
    }

    function checkLifecycle() {
        try {
            if (lifecyclePhase === 0) {
                verify(!resources.localRefreshing && !resources.remoteRefreshing,
                       "commands that fail to start release both refresh flags")
                verify(!resources.localTimeout.running && !resources.remoteTimeout.running,
                       "failed command starts cancel request deadlines")
                verify(resources.localError !== "" && resources.remoteError !== "",
                       "failed command starts report an error")
                resources.localRefreshing = true
                resources.localError = ""
                resources.localCollector.command = ["sleep", "10"]
                resources.localTimeout.interval = 50
                resources.localTimeout.restart()
                resources.localCollector.running = true
                lifecyclePhase = 1
                lifecycleCheck.restart()
            } else {
                verify(!resources.localRefreshing && !resources.localCollector.running,
                       "timed-out request releases refresh state and process")
                verify(resources.localError.indexOf("timed out") !== -1,
                       "timeout preserves its reason after process exit")
                console.log("POWER_RESOURCES_FIXTURE_OK checks=" + checks)
                Qt.quit()
            }
        } catch (error) {
            console.error("POWER_RESOURCES_FIXTURE_FAIL " + error)
            Qt.quit()
        }
    }

    function verify(condition, message) {
        checks++
        if (!condition)
            throw new Error(message)
    }

    function findItem(item, name) {
        if (item.objectName === name)
            return item
        var children = item.children || []
        for (var index = 0; index < children.length; index++) {
            var result = findItem(children[index], name)
            if (result)
                return result
        }
        return null
    }

    function runBatteryPanel() {
        fakeBatteryModel.state = "discharging"
        fakeBatteryDevice.percentage = 0.56
        fakeBatteryDevice.timeToEmpty = 7200
        fakeBatteryDevice.timeToFull = 0
        fakePowerModel.actionResult = "ok"
        fakePowerModel.activeProfile = "balanced"
        fakePowerModel.revision++
        verify(power.activeProfile === "balanced" && !power.busy, "power fixture reset")

        var panelComponent = Qt.createComponent("plugins/builtin/battery/Panel.qml",
                                                Component.PreferSynchronous)
        var panel = panelComponent.createObject(batteryPanelWindow.contentItem, {
                                                    context: batteryPanelContext,
                                                    screen: null,
                                                    service: battery,
                                                    outputId: "fixture"
                                                })
        verify(panel !== null, "battery panel construction: " + panelComponent.errorString())
        panel.visible = true
        panel.open("{}")
        var energyPlate = findItem(panel, "battery-energy-plate")
        var modesPlate = findItem(panel, "battery-modes-plate")
        verify(energyPlate && modesPlate && modesPlate.companion,
               "battery panel has an energy plate and a companion modes plate")
        verify(panel.implicitWidth === batteryPanelContext.theme.metrics.panelWidth
               && energyPlate.width === panel.implicitWidth,
               "battery plates span the theme panel width")
        verify(modesPlate.y - energyPlate.height === panel.plateGap && panel.plateGap === 10,
               "battery plates keep the Duet 10 px gap")
        verify(panel.implicitHeight === energyPlate.height + panel.plateGap + modesPlate.height,
               "battery panel height follows its plates")

        verify(findItem(panel, "battery-percentage").text === "56" && panel.statusText
               === "On battery" && findItem(panel, "battery-estimate").text === "2h 00m left",
               "discharging readout shows charge, state and time left from UPower")
        verify(panel.tone === "calm" && Qt.colorEqual(panel.ink,
                                                      batteryPanelContext.theme.semantic.content.primary)
               && Qt.colorEqual(panel.meter.litColor,
                                batteryPanelContext.theme.semantic.status.warning),
               "calm discharge uses primary ink with warm lit cells")
        verify(panel.meter.litCount === 56 && panel.meter.Accessible.name
               === "56 lit cells out of 100", "one lit cell per percent")
        verify(panel.sky.percentage === 56 && panel.sky.Accessible.name === "Battery sun at 56%",
               "sun follows the reported charge")

        verify(!panel.sky.animated && !panel.sky.shimmer.running,
               "reflection is still while discharging")
        verify(panel.sky.x + panel.sky.width === energyPlate.width - 4 && panel.sky.width
               === Math.min(energyPlate.width * 0.54, 195),
               "sun sits at the plate's right edge at the Duet width")
        verify(panel.meter.y > panel.sky.y + panel.sky.height - 1 - 12,
               "cell meter sits below the sky")

        var dots = Power.sunDots(56)
        verify(dots.length > 0 && dots.every(function (dot) {
            return dot.y <= 68.5 && dot.y >= 0
        }), "sun dots stay above the horizon")
        verify(Power.sunCenterY(100) < Power.sunCenterY(56) && Power.sunCenterY(56)
               < Power.sunCenterY(8), "sun sets as the charge falls")
        verify(Power.sunDots(100).length > Power.sunDots(8).length && Power.sunDots(0).length > 0,
               "a draining sun sinks below the horizon but never vanishes")
        verify(Power.stars(56).every(function (star) {
            var dx = star.x - 81
            var dy = star.y - Power.sunCenterY(56)
            return Math.sqrt(dx * dx + dy * dy) >= 34
        }), "stars keep clear of the sun")
        verify(Power.ripples().length === 25 && Power.ripples().every(function (ripple) {
            return ripple.y > Power.horizonY && ripple.opacity > 0
        }), "reflection lies under the horizon")
        var cells = Power.cells()
        verify(cells.length === 100 && cells[0].y === 34 && cells[4].y === 2 && cells[5].x
               > cells[4].x && cells[10].x - cells[9].x > cells[5].x - cells[4].x,
               "cells fill bottom-up in columns of five with a gap every ten")
        verify(Power.clampPercent(140) === 100 && Power.clampPercent(-3) === 0 && Power.clampPercent(
                   NaN) === 0, "meter clamps unusable charge values")

        fakeBatteryDevice.timeToEmpty = 0
        verify(findItem(panel, "battery-estimate").text === "Estimating time left…",
               "missing time-to-empty reads as an estimate in progress, not a number")
        fakeBatteryDevice.timeToEmpty = 7200

        fakeBatteryModel.state = "charging"
        verify(panel.statusText === "Charging" && panel.tone === "charging" && Qt.colorEqual(panel.ink,
                                                                                             batteryPanelContext.theme.semantic.signal.charging)
               && Qt.colorEqual(panel.meter.litColor,
                                batteryPanelContext.theme.semantic.signal.charging),
               "charging uses the charging signal role")
        verify(findItem(panel, "battery-estimate").text === "Estimating time to full…",
               "charging without time-to-full shows no invented number")
        fakeBatteryDevice.timeToFull = 3120
        verify(findItem(panel, "battery-estimate").text === "52m until full",
               "charging shows time until full")
        verify(panel.sky.animated, "reflection shimmers while charging and open")
        batteryPanelContext.settings.values = ({
                                                   reducedMotion: true
                                               })
        verify(!panel.sky.animated, "reduced motion stills the reflection")
        batteryPanelContext.settings.values = ({})
        panel.close()
        verify(!panel.sky.animated, "closed panel stops the shimmer")
        panel.open("{}")
        fakeBatteryDevice.timeToFull = 0

        fakeBatteryModel.state = "discharging"
        fakeBatteryDevice.percentage = 0.05
        verify(panel.statusText === "Low battery" && panel.tone === "low" && Qt.colorEqual(panel.ink,
                                                                                           batteryPanelContext.theme.semantic.status.danger)
               && panel.meter.litCount === 5 && panel.sky.percentage === 5,
               "low battery turns the panel to danger and drops the sun")

        fakeBatteryDevice.percentage = 1
        fakeBatteryModel.state = "fully-charged"
        verify(panel.statusText === "Fully charged" && panel.estimateText === "Plugged in"
               && Qt.colorEqual(panel.ink, batteryPanelContext.theme.semantic.status.success)
               && panel.meter.litCount === 100, "full battery reads plugged in")

        fakeBatteryDevice.percentage = 0.8
        fakeBatteryModel.state = "pending-charge"
        verify(panel.statusText === "Waiting to charge" && panel.estimateText
               === "Plugged in, not charging" && panel.tone === "calm",
               "pending charge keeps its UPower label")
        fakeBatteryModel.state = "unknown"
        verify(panel.statusText === "State unavailable" && panel.estimateText === "",
               "unknown state shows no estimate")
        fakeBatteryModel.state = "discharging"
        fakeBatteryDevice.percentage = 0.56

        verify(Power.profileIcon("power-saver") === "leaf" && Power.profileIcon("performance")
               === "bolt" && Power.profileIcon("balanced") === "cpu",
               "distinct power profile glyphs")
        verify(panel.modes.count === 3 && panel.modes.itemAt(0).profile === "power-saver"
               && panel.modes.itemAt(1).profile === "balanced" && panel.modes.itemAt(2).profile
               === "performance", "power modes sit in one row in daemon order")
        var modeRow = findItem(panel, "battery-modes")
        verify(panel.modes.itemAt(0).y === panel.modes.itemAt(2).y && Math.abs(panel.modes.itemAt(
                                                                                   2).x + panel.modes.itemAt(
                                                                                   2).width
                                                                               - modeRow.width)
               < 0.5, "modes share one row across the plate")
        verify(panel.modes.itemAt(1).active && !panel.modes.itemAt(0).active && panel.modes.itemAt(
                   1).Accessible.checked, "active profile is marked for sight and assistive tech")
        verify(panel.modes.itemAt(0).activeFocusOnTab && panel.modes.itemAt(0).canActivate,
               "modes take keyboard focus")

        verify(panel.modes.itemAt(0).handleKey(Qt.Key_Space, 0, false) && power.activeProfile
               === "power-saver" && panel.modes.itemAt(0).active,
               "space on a mode changes the profile")
        panel.focusProfile(1)
        panel.modes.itemAt(1).moveRequested(1)
        verify(panel.modes.itemAt(2).activeFocus && panel.modes.itemAt(2).focusVisible,
               "right arrow moves keyboard focus to the next mode with a visible ring")

        panel.modes.itemAt(2).moveRequested(1)
        verify(panel.modes.itemAt(2).activeFocus, "right arrow stops at the last mode")
        verify(Power.neighbourProfile(power.profiles, "balanced", 1) === 2 && Power.neighbourProfile(
                   power.profiles, "power-saver", -1) === 0 && Power.neighbourProfile(power.profiles,
                                                                                      "performance",
                                                                                      1) === 2, "arrow keys move between modes and stop at the ends")

        fakePowerModel.actionResult = "pending"
        panel.modes.itemAt(2).trigger()
        verify(power.busy && panel.modes.itemAt(2).busy && panel.modes.itemAt(2).active &&
               !panel.modes.itemAt(1).busy, "pending profile shows busy on its own mode")
        verify(!panel.modes.itemAt(0).canActivate && !panel.modes.itemAt(1).canActivate,
               "modes wait while a profile change is pending")

        fakePowerModel.activeProfile = "performance"
        fakePowerModel.revision++
        verify(!power.busy && panel.modes.itemAt(2).active && panel.modes.itemAt(0).canActivate,
               "confirmed profile releases the modes")

        fakePowerModel.actionResult = "error"
        panel.modes.itemAt(1).trigger()
        verify(findItem(panel, "battery-profile-error").visible && panel.modes.itemAt(2).active,
               "rejected profile shows the error and rolls back")
        fakePowerModel.actionResult = "ok"
        panel.modes.itemAt(1).trigger()
        verify(!findItem(panel, "battery-profile-error").visible,
               "successful change clears the error")

        battery.forceUnavailable = true
        verify(findItem(panel, "battery-empty").visible && energyPlate.height === findItem(panel,
                                                                                           "battery-empty").implicitHeight
               && panel.statusText === "No battery" && panel.percentage === 0 && !panel.sky.animated,
               "missing battery shows the empty state")
        verify(Power.profileIcon("power-saver") === "leaf" && Power.profileIcon("performance")
               === "bolt" && Power.profileIcon("balanced") === "cpu",
               "distinct power profile glyphs")
        verify(panel.modes.count === 3, "power modes stay usable without a battery")
        battery.forceUnavailable = false
        verify(!findItem(panel, "battery-empty").visible, "battery return restores the readout")
        panel.destroy()

        var bare = panelComponent.createObject(batteryPanelWindow.contentItem, {
                                                   context: unavailablePowerContext,
                                                   screen: null,
                                                   service: battery,
                                                   outputId: "fixture"
                                               })
        verify(bare !== null, "panel without settings or power daemon constructs")
        bare.visible = true
        bare.open("{}")
        verify(!bare.powerReady && bare.modes.count === 0 && findItem(bare,
                                                                      "battery-modes-unavailable").visible
               && !findItem(bare, "battery-modes").visible,
               "missing power-profiles-daemon says so instead of showing dead modes")
        bare.destroy()
    }

    function run() {
        try {
            var components = ["plugins/builtin/battery/Widget.qml",
                              "plugins/builtin/battery/Panel.qml",
                              "plugins/builtin/resources/ResourceWidget.qml"]
            for (var componentIndex = 0; componentIndex < components.length; componentIndex++) {
                var component = Qt.createComponent(components[componentIndex],
                                                   Component.PreferSynchronous)
                verify(component.status === Component.Ready, components[componentIndex] + ": "
                       + component.errorString())
            }

            verify(battery.percentage === 56, "normalized percentage")
            verify(battery.state === "discharging", "discharging state")
            verify(battery.stateLabel === "On battery", "state label")
            verify(battery.timeText === "2h 00m", "time remaining")
            verify(battery.healthPercent === 83.9, "health normalization")
            verify(battery.capacityWh === 46.2, "capacity normalization")
            verify(battery.designCapacityWh === 55, "design capacity normalization")
            verify(battery.cycleCount === 181, "cycle normalization")
            verify(battery.powerDrawWatts === 12.5, "power draw normalization")
            verify(battery.chargeStartThreshold === 75, "start threshold")
            verify(battery.chargeEndThreshold === 80, "end threshold")
            verify(battery.chargeThresholdSupported, "threshold support")

            var batteryWidgetComponent = Qt.createComponent("plugins/builtin/battery/Widget.qml",
                                                            Component.PreferSynchronous)
            var batteryWidget = batteryWidgetComponent.createObject(root, {
                                                                        context: fakeContext,
                                                                        service: battery,
                                                                        outputId: "fixture-output"
                                                                    })
            verify(batteryWidget !== null, "battery widget construction")
            verify(batteryWidget.displayIconName === "battery-level-4", "mid-level discharge icon")
            verify(Math.abs(batteryWidget.glyph.level - 0.56) < 0.001 &&
                   !batteryWidget.glyph.charging && batteryWidget.label === "56%",
                   "battery glyph fills to the charge level beside the percentage")
            verify(Qt.colorEqual(batteryWidget.glyph.fillColor, batteryWidget.contentColor),
                   "discharging fill follows the bar text colour")
            fakeBatteryModel.state = "charging"
            verify(batteryWidget.displayIconName === "battery-charging", "charging icon")
            verify(batteryWidget.glyph.charging && Math.abs(batteryWidget.glyph.level - 0.56)
                   < 0.001 && Qt.colorEqual(batteryWidget.glyph.fillColor,
                                            root.fakeContext.theme.semantic.signal.charging),
                   "charging glyph keeps the level and adds the bolt")
            fakeBatteryModel.state = "discharging"
            fakeBatteryDevice.percentage = 0.05
            verify(batteryWidget.displayIconName === "battery-alert", "critical battery icon")
            verify(batteryWidget.glyph.fillWidth > 0 && Qt.colorEqual(batteryWidget.glyph.fillColor,
                                                                      root.fakeContext.theme.semantic.status.danger),
                   "low glyph keeps a visible danger fill")
            fakeBatteryDevice.percentage = 0.98
            fakeBatteryModel.state = "fully-charged"
            verify(batteryWidget.displayIconName === "battery-level-full", "full battery icon")
            fakeBatteryDevice.percentage = 0.56
            fakeBatteryModel.state = "discharging"
            batteryWidget.destroy()

            var parsed = battery._normalizeDetails(battery._parseDetails(
                                                       "Device: /org/freedesktop/UPower/devices/line_power_AC\n"
                                                       + "  online: yes\n\n"
                                                       + "Device: /org/freedesktop/UPower/devices/battery_BAT1\n"
                                                       + "  battery\n"
                                                       + "    energy-full: 44.04 Wh\n"
                                                       + "    energy-full-design: 55.05 Wh\n"
                                                       + "    energy-rate: 9.96 W\n"
                                                       + "    charge-cycles: N/A\n"
                                                       + "    capacity: 80.01%\n"
                                                       + "    charge-start-threshold: 0.75\n"
                                                       + "    charge-end-threshold: 82%\n"
                                                       + "    charge-threshold-supported: yes\n"))
            verify(parsed.healthPercent === 80, "dump health parsing")
            verify(parsed.capacityWh === 44, "dump capacity parsing")
            verify(parsed.designCapacityWh === 55.1, "dump design parsing")
            verify(parsed.powerDrawWatts === 10, "dump draw parsing")
            verify(parsed.cycleCount === null, "N/A cycle parsing")
            verify(parsed.chargeStartThreshold === 75, "ratio threshold parsing")
            verify(parsed.chargeEndThreshold === 82, "percent threshold parsing")

            fakeBatteryModel.state = "pending-charge"
            verify(battery.pending, "pending charge state")
            verify(battery.stateLabel === "Waiting to charge", "pending charge label")
            verify(battery.timeText === "", "pending charge time suppressed")
            fakeBatteryModel.state = "pending-discharge"
            verify(battery.pending, "pending discharge state")
            verify(battery.stateLabel === "Waiting to discharge", "pending discharge label")

            verify(missingBattery.percentage === 0, "missing percentage")
            verify(missingBattery.timeText === "", "missing time")
            verify(missingBattery.healthPercent === null, "missing health")
            verify(missingBattery.cycleCount === null, "missing cycles")
            verify(missingBattery.powerDrawWatts === null, "missing draw")
            verify(!missingBattery.chargeThresholdSupported, "missing thresholds")

            verify(power.activeProfile === "balanced", "initial daemon profile")
            fakePowerModel.activeProfile = "performance"
            fakePowerModel.revision++
            verify(power.activeProfile === "performance", "external profile change")

            fakePowerModel.actionResult = "ok"
            verify(power.setProfile("power-saver") === "ok", "profile action accepted")
            verify(power.activeProfile === "power-saver", "profile success reconciled")
            verify(!power.busy && power.pendingProfile === "", "success clears busy")

            fakePowerModel.actionResult = "error"
            verify(power.setProfile("balanced") === "error", "profile failure returned")
            verify(power.activeProfile === "power-saver", "profile failure rollback")
            verify(power.displayProfile === "power-saver", "rollback is visible")
            verify(!power.busy && power.errorMessage !== "", "failure status")

            fakePowerModel.actionResult = "pending"
            verify(power.setProfile("performance") === "pending", "pending action")
            verify(power.busy && power.displayProfile === "performance", "pending profile visible")
            fakePowerModel.activeProfile = "performance"
            fakePowerModel.revision++
            verify(!power.busy && power.activeProfile === "performance",
                   "pending action reconciled")

            var merged = battery._normalizeDetails(battery._mergeLiveDetails(fakeLiveBatteryDevice,
                                                                             {
                                                                                 healthPercent:
                                                                                 "80%",
                                                                                 capacityWh: "44 Wh",
                                                                                 designCapacityWh:
                                                                                 "55 Wh",
                                                                                 cycleCount: "12"
                                                                             }))
            verify(merged.healthPercent === 91.2, "live health overrides dump")
            verify(merged.capacityWh === 50, "live capacity overrides dump")
            verify(merged.designCapacityWh === 55 && merged.cycleCount === 12,
                   "dump-only fields retained")
            fakeLiveBatteryDevice.healthSupported = false
            fakeLiveBatteryDevice.energyCapacity = 0
            merged = battery._normalizeDetails(battery._mergeLiveDetails(fakeLiveBatteryDevice, {
                                                                             healthPercent: "80%",
                                                                             capacityWh: "44 Wh"
                                                                         }))
            verify(merged.healthPercent === 80 && merged.capacityWh === 44,
                   "unsupported live values fall back to dump")
            verify(!liveBattery.detailRefreshDelay.repeat, "battery details are not polled")
            if (liveBattery.laptopBattery === null) {
                liveBattery.refreshDetails()
                verify(!liveBattery.detailProcess.running, "no battery runs no detail helper")
            }

            livePower._finishProbe(1, "Failed to communicate with power-profiles-daemon")
            verify(!livePower.available && livePower.profiles.length === 0
                   && livePower.displayProfile === "",
                   "absent daemon reports unavailable without a profile")
            verify(livePower.setProfile("balanced") === "unavailable",
                   "absent daemon rejects profile changes")
            livePower._finishProbe(0, "  balanced:\n" + "    CpuDriver:\tamd_pstate\n"
                                   + "    PlatformDriver:\tplaceholder\n\n" + "* power-saver:\n"
                                   + "    CpuDriver:\tamd_pstate\n"
                                   + "    PlatformDriver:\tplaceholder\n")
            verify(livePower.available && livePower.activeProfile === "power-saver"
                   && JSON.stringify(livePower.profiles) === '["power-saver","balanced"]',
                   "daemon probe without performance profile")
            var withPerformance = livePower._parseProbe("* performance:\n"
                                                        + "    CpuDriver:\tintel_pstate\n"
                                                        + "    Degraded:   no\n\n"
                                                        + "  balanced:\n    CpuDriver:\tintel_pstate\n\n"
                                                        + "  power-saver:\n    CpuDriver:\tintel_pstate\n")
            verify(withPerformance.activeProfile === "performance" && JSON.stringify(
                       withPerformance.profiles) === '["power-saver","balanced","performance"]',
                   "daemon probe orders profiles")
            verify(livePower._parseProbe("garbage") === null,
                   "malformed probe output is unavailable")
            livePower._finishProbe(1, "")
            verify(!livePower.available, "daemon loss reports unavailable")
            runBatteryPanel()

            resources.updateCpu("cpu 100 0 100 800 0 0 0 0\n")
            resources.updateCpu("cpu 150 0 150 900 0 0 0 0\n")
            verify(resources.cpuPercent === 50, "CPU delta")
            resources.updateMemory("MemTotal: 1000 kB\nMemAvailable: 250 kB\n")
            verify(resources.memoryPercent === 75, "memory change")
            resources.updateCpu("cpu invalid data\n")
            resources.updateMemory("MemTotal: 1000 kB\n")
            verify(resources.cpuPercent === 50, "malformed CPU preserves last good")
            verify(resources.memoryPercent === 75, "missing memory preserves last good")
            resources.previousTotal = 0
            resources.updateCpu("cpu 100 0 100 800 0 0 0 0 50 0\n")
            resources.updateCpu("cpu 150 0 150 900 0 0 0 0 100 0\n")
            verify(resources.cpuPercent === 50, "guest CPU time is not counted twice")
            verify(resources.refreshTimer.interval === 3000, "resource cadence")
            verify(resources.usageBand(59) === "normal", "normal usage band")
            verify(resources.usageBand(60) === "elevated", "elevated usage band")
            verify(resources.usageBand(75) === "high", "high usage band")
            verify(resources.usageBand(90) === "critical", "critical usage band")
            verify(resources.usageBand("invalid") === "", "invalid usage band")

            var sample = {
                schemaVersion: 1,
                cpuPercent: 82,
                memoryPercent: 45,
                load: [2, 1, 0.5],
                pressure: {
                    cpu: 1.2,
                    memory: 0,
                    io: 0
                },
                gpus: []
            }
            resources.remoteError = "Previous request failed"
            verify(resources.applySnapshot(JSON.stringify(sample), true), "PC snapshot accepted")
            var goodSnapshot = resources.remoteSnapshot
            var goodTime = resources.remoteUpdatedAt
            verify(resources.remoteError === "", "successful snapshot clears old failure")
            verify(!resources.applySnapshot('{"schemaVersion":1}', true),
                   "partial PC snapshot rejected")
            sample.cpuPercent = null
            verify(!resources.applySnapshot(JSON.stringify(sample), true),
                   "missing CPU is not zero")
            sample.cpuPercent = 101
            verify(!resources.applySnapshot(JSON.stringify(sample), true),
                   "invalid percentage rejected")
            verify(resources.remoteSnapshot === goodSnapshot && resources.remoteUpdatedAt
                   === goodTime, "failed samples preserve last good data and its age")
            resources.remoteUpdatedAt = resources.now - 61000
            verify(resources.remoteStale, "cached PC sample becomes stale")
            verify(resources.headline(true) === "CPU 82% · MEM 45%", "PC tooltip omits sample age")
            resources.remoteError = "Connection failed"
            verify(resources.headline(true).indexOf("unavailable") !== -1,
                   "failed connection does not imply a current sample")
            resources.fleet = {
                self: "fixture",
                machines: {
                    fixture: {
                        canAccess: ["desktop"]
                    },
                    desktop: {
                        role: "agent-worker"
                    }
                }
            }
            verify(resources.remoteName === "desktop", "PC target comes from allowed fleet worker")
            resources.fleet = {
                self: "desktop",
                machines: {
                    desktop: {
                        canAccess: []
                    }
                }
            }
            verify(!resources.remoteAvailable, "desktop never SSHes back to laptop")
            resources.localRefreshing = true
            resources.setPanelOpen("first", true)
            resources.setPanelOpen("second", true)
            verify(resources.detailTimer.running, "open panel enables detailed local sampling")
            resources.setPanelOpen("first", false)
            verify(resources.detailTimer.running && resources.panelOutputs.length === 1,
                   "closing one output preserves the other panel's sampling")
            resources.setPanelOpen("second", false)
            verify(!resources.detailTimer.running, "closing final panel stops detailed sampling")
            resources.localRefreshing = false
            resources.setHovered("first", true)
            resources.setHovered("second", true)
            resources.setHovered("first", false)
            verify(resources.hoveredOutputId === "second" && resources.hoverDelay.running,
                   "leaving one output does not dismiss another output's pending tooltip")
            resources.setHovered("second", false)
            verify(!resources.hoverDelay.running && resources.tooltipOutputId === "",
                   "hover exit cancels tooltip delay and visibility")
            resources.cpuPercent = 50
            resources.memoryPercent = 75

            var resourceWidgetComponent = Qt.createComponent(
                        "plugins/builtin/resources/ResourceWidget.qml", Component.PreferSynchronous)
            var resourceWidget = resourceWidgetComponent.createObject(root, {
                                                                          context: fakeContext,
                                                                          service: resources,
                                                                          outputId: "fixture-output"
                                                                      })
            verify(resourceWidget !== null, "resource widget construction")
            verify(resourceWidget.iconName === "cpu" && resourceWidget.label === "50%",
                   "CPU indicator shows current usage")
            verify(resourceWidget.accessibleName === "CPU 50%, memory 75%",
                   "resource widget accessible name includes memory")
            verify(resourceWidget.pressureBand === "normal", "CPU indicator reflects CPU only")
            resources.cpuPercent = 75
            verify(String(resourceWidget.contentColor).toLowerCase() === "#fab387",
                   "high CPU color")
            resourceWidget.destroy()

            var cardComponent = Qt.createComponent("plugins/builtin/resources/HostCard.qml",
                                                   Component.PreferSynchronous)
            verify(cardComponent.status === Component.Ready, "host view compiles: "
                   + cardComponent.errorString())
            var cardProperties = {
                theme: fakeContext.theme,
                service: resources,
                hostName: "fixture",
                remote: false,
                refreshing: false,
                errorMessage: "",
                updatedAt: 0,
                snapshot: {
                    cpuPercent: 25,
                    memoryPercent: 50,
                    memoryUsedBytes: 16 * 1073741824,
                    memoryTotalBytes: 32 * 1073741824,
                    cpuTemperature: 50,
                    pressure: {
                        cpu: 0,
                        memory: 1.2,
                        io: 0
                    },
                    gpus: [
                        {
                            name: "NVIDIA GeForce RTX 3090",
                            percent: 70,
                            usedBytes: 6 * 1073741824,
                            totalBytes: 24 * 1073741824,
                            temperature: 60
                        }
                    ]
                }
            }
            var laptopCard = cardComponent.createObject(root, cardProperties)
            verify(laptopCard !== null && laptopCard.gpus.length === 0,
                   "laptop hides GPU telemetry even when the collector supplies it")
            verify(findItem(laptopCard, "host-gpu-compute") === null,
                   "laptop does not construct GPU meters")
            laptopCard.destroy()
            cardProperties.remote = true
            var pcCard = cardComponent.createObject(root, cardProperties)
            verify(pcCard !== null, "PC host view construction")
            var cpuMeter = findItem(pcCard, "host-cpu")
            var memoryMeter = findItem(pcCard, "host-memory")
            var computeMeter = findItem(pcCard, "host-gpu-compute")
            var vramMeter = findItem(pcCard, "host-gpu-vram")
            verify(cpuMeter && memoryMeter && computeMeter && vramMeter,
                   "PC constructs CPU, memory, compute and VRAM meters")
            verify(computeMeter.percent === 70 && vramMeter.percent === 25,
                   "compute uses utilization and VRAM uses occupied capacity")
            verify(cpuMeter.detail === "50 °C" && memoryMeter.detail === "16 / 32 GiB",
                   "temperature and memory details are attached to their meters")
            verify(pcCard.vramPercent({
                                          usedBytes: null,
                                          totalBytes: 24
                                      }) === null && pcCard.vramPercent({
                                                                            usedBytes: 6,
                                                                            totalBytes: 0
                                                                        }) === null,
                   "missing VRAM counters are unavailable rather than zero")
            verify(pcCard.pressure("memory") === "1.2%", "pressure keeps useful precision")
            verify(pcCard.pressureRole("cpu") === "muted" && pcCard.pressureRole("memory")
                   === "secondary",
                   "pressure below one percent recedes and nonzero pressure is legible")
            pcCard.snapshot = Object.assign({}, cardProperties.snapshot, {
                                                pressure: {
                                                    cpu: 10,
                                                    memory: null,
                                                    io: 0
                                                }
                                            })
            verify(pcCard.pressureRole("cpu") === "warning" && pcCard.pressureRole("memory")
                   === "muted", "high pressure warns and missing pressure stays muted")
            var meters = [cpuMeter, memoryMeter, computeMeter, vramMeter]
            verify(pcCard.labelWidth > 0 && pcCard.percentWidth > 0, "meter columns are measured")
            verify(meters.every(function (meter) {
                return meter.labelWidth === pcCard.labelWidth && meter.percentWidth
                        === pcCard.percentWidth
            }), "every meter row shares the host's column widths so the bars align")
            pcCard.destroy()

            resources.localRefreshing = true
            resources.remoteRefreshing = true
            resources.localError = ""
            resources.remoteError = ""
            resources.localCollector.command = ["/nonexistent-stillsuit-resource-test"]
            resources.remoteCollector.command = ["/nonexistent-stillsuit-resource-test"]
            resources.localTimeout.restart()
            resources.remoteTimeout.restart()
            resources.localCollector.running = true
            resources.remoteCollector.running = true
            lifecycleCheck.restart()
        } catch (error) {
            console.error("POWER_RESOURCES_FIXTURE_FAIL " + error)
            Qt.quit()
        }
    }
}
