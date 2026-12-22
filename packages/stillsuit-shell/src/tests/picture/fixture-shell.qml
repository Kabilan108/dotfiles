import QtQuick
import Quickshell
import "picture" as Picture
import "FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: root
    property int step: 0
    property real loadedHeight: 0
    property var ctx: ({
                           theme: FixtureTheme.create(),
                           compositor: {
                               outputs: [
                                   {
                                       name: "DP-1",
                                       current_mode: 0,
                                       modes: [
                                           {
                                               width: 3440,
                                               height: 1440,
                                               refresh_rate: 100000
                                           }
                                       ]
                                   },
                                   {
                                       name: "DP-11",
                                       logical: {
                                           x: 1128,
                                           y: -1080,
                                           width: 1920,
                                           height: 1080
                                       },
                                       current_mode: 0,
                                       modes: [
                                           {
                                               width: 1920,
                                               height: 1080,
                                               refresh_rate: 60000
                                           }
                                       ]
                                   },
                                   {
                                       name: "DP-13",
                                       logical: {
                                           x: -792,
                                           y: -1080,
                                           width: 1920,
                                           height: 1080
                                       }
                                   }
                               ]
                           },
                           settings: {
                               values: {
                                   helperPath: Quickshell.env("PICTURE_HELPER")
                               }
                           }
                       })
    Picture.Service {
        id: backend
        context: root.ctx
    }
    FloatingWindow {
        implicitWidth: panel.implicitWidth
        implicitHeight: 600
        visible: true
        color: "black"
        Picture.Panel {
            id: panel
            context: root.ctx
            service: backend
            screen: null
            outputId: "fixture"
            visible: true
            width: implicitWidth
            height: implicitHeight
        }
    }

    function find(item, name) {
        if (item.objectName === name)
            return item
        for (let index = 0; index < item.children.length; index++) {
            const found = find(item.children[index], name)
            if (found)
                return found
        }
        return null
    }
    function control(name) {
        return find(panel, name)
    }
    function slider() {
        return control("picture-slider-brightness")
    }
    function settled() {
        return !backend.busy && !backend.adjusting
    }
    function stable() {
        return Math.abs(panel.implicitHeight - loadedHeight) < 0.5
    }
    function loading() {
        return panel.showPlaceholder && control("picture-placeholder").visible && control(
                    "picture-controls").opacity === 0
    }

    readonly property string renderDir: Quickshell.env("PICTURE_RENDER_DIR")
    property bool rendering: false
    readonly property var steps: Quickshell.env("PICTURE_SCENARIO") === "dells" ? dellSteps :
                                                                                  aocSteps
    readonly property var aocSteps: [() => {
        if (!loading() || !backend.busy || panel.monitorLabel !== "")
            return false
        loadedHeight = panel.implicitHeight
        return loadedHeight > 200
    }, () => {
        if (!settled())
            return "pending"
        return !panel.showPlaceholder && stable() && panel.monitorLabel.endsWith(
                    "3440 × 1440 · 100 Hz") && panel.centered && panel.hostedPanel
                && backend.selected === "evening" && control("picture-card-day").interactive
    }, () => {
        backend.request("apply", "night")
        return true
    }, () => {
        if (!settled())
            return "pending"
        if (backend.active[0].brightness !== 12 || backend.dirty)
            return false
        panel.open("{}")
        return loading() && stable() && slider().value === 12
    }, () => {
        if (!settled())
            return "pending"
        if (panel.showPlaceholder || slider().value !== 12)
            return false
        backend.request("temp", "user")
        const warm = control("picture-mode-warm")
        return backend.busy && warm.active && warm.enabled && !warm.interactive && control(
                    "picture-mode-user").busy && slider().canAdjust && !panel.showPlaceholder
    }, () => {
        if (!settled())
            return "pending"
        if (backend.active[0].temperature !== "user" || !control("picture-mode-user").active)
            return false
        slider().moveTo(22)
        slider().moveTo(18)
        return slider().value === 18 && backend.pending("brightness") && !backend.busy
    }, () => {
        if (!backend.busy)
            return backend.adjusting ? "pending" : false
        if (slider().value !== 18 || !slider().canAdjust || backend.active[0].brightness === 18)
            return false
        slider().moveTo(25)
        return slider().value === 25 && backend.pending("brightness")
    }, () => {
        if (backend.busy || backend.adjusting)
            return slider().value === 25 ? "pending" : false
        return backend.active[0].brightness === 25 && slider().value === 25 && backend.dirty && stable(
                    )
    }, () => {
        backend.request("save", backend.selected)
        return true
    }, () => {
        if (!settled())
            return "pending"
        if (backend.dirty || backend.active[0].profiles.night.brightness !== 25 || !stable())
            return false
        backend.request("temp", "srgb")
        slider().moveTo(99)
        return !slider().enabled && !backend.adjusting
    }, () => {
        if (!settled())
            return "pending"
        slider().moveTo(99)
        if (backend.adjusting || !backend.active[0].brightness_locked || slider().enabled)
            return false
        backend.request("apply", backend.selected)
        return true
    }, () => {
        if (!settled())
            return "pending"
        if (backend.dirty || backend.active[0].temperature !== "user" || slider().value !== 25)
            return false
        backend.request("fail", "fixture")
        return true
    }, () => {
        if (!settled())
            return "pending"
        return !backend.active.length && backend.lastError === "Monitor disconnected"
                && panel.showPlaceholder && control("picture-retry").visible && stable()
    }, () => {
        control("picture-retry").trigger()
        return loading() && !control("picture-retry").visible
    }, () => {
        if (!settled())
            return "pending"
        return backend.ready && backend.selected === "night" && !backend.lastError &&
                !panel.showPlaceholder && stable()
    }]

    function levels(name) {
        return ["LEFT", "RIGHT"].map(id => backend.monitors.find(monitor => monitor.id === id)
                                           ?.[name] ?? -1).join(" ")
    }
    function render(name) {
        if (!renderDir)
            return true
        rendering = true
        return panel.grabToImage(result => {
            result.saveToFile(renderDir + "/" + name + ".png")
            rendering = false
        }, Qt.size(panel.width * 2, panel.height * 2))
    }

    readonly property var dellSteps: [() => {
        if (!settled() || panel.showPlaceholder)
            return "pending"
        loadedHeight = panel.implicitHeight
        return panel.monitorLabel === "2 Dell displays" && panel.displays.map(row => row.label).join(
                    " ") === "Left Right" && control("picture-monitor-Both").active && slider(
                    ).value === 20 && slider().valueText === "Left 25% · Right 15%"
                && backend.selected === "day" && panel.profileLabel === "Day profile"
                && backend.modes.length === 0 && !control("picture-mode-warm")
    }, () => render("picture-both"), () => {
        if (rendering)
            return "pending"
        slider().moveTo(30)
        if (slider().value !== 30 || slider().valueText !== "Left 35% · Right 25%")
            return false
        slider().moveTo(0)
        return slider().valueText === "Left 5% · Right 0%"
    }, () => {
        if (!settled())
            return "pending"
        if (levels("brightness") !== "5 0" || slider().value !== 0)
            return false
        slider().moveTo(40)
        return slider().valueText === "Left 45% · Right 35%"
    }, () => {
        if (!settled())
            return "pending"
        if (levels("brightness") !== "45 35" || !backend.dirty || panel.profileLabel
                !== "Day · Edited")
            return false
        backend.request("save", "day")
        return true
    }, () => {
        if (!settled())
            return "pending"
        if (backend.dirty || backend.monitors.map(monitor => monitor.profiles.day.brightness).join(
                    " ") !== "35 45")
            return false
        control("picture-monitor-Left").forceActiveFocus()
        control("picture-monitor-Left").trigger()
        return backend.active.length === 1 && slider().value === 45 && slider().valueText === ""
                && panel.monitorLabel === "Dell S2721HN"
    }, () => {
        slider().moveTo(50)
        control("picture-monitor-Right").trigger()
        slider().moveTo(20)
        return slider().value === 20
    }, () => {
        if (!settled())
            return "pending"
        if (levels("brightness") !== "50 20" || panel.monitorLabel
                !== "Dell S2721H · 1920 × 1080 · 60 Hz")
            return false
        backend.request("apply", "evening")
        return true
    }, () => {
        if (!settled())
            return "pending"
        if (levels("brightness") !== "50 8")
            return false
        control("picture-monitor-Both").trigger()
        return backend.selected === "" && panel.profileLabel === "Left Day · Right Evening"
                && slider().value === 29
    }, () => render("picture-mixed"), () => {
        if (rendering)
            return "pending"
        backend.request("apply", "day")
        return true
    }, () => {
        if (!settled())
            return "pending"
        if (levels("brightness") !== "45 35" || backend.selected !== "day" || !stable())
            return false
        control("picture-slider-contrast").moveTo(80)
        return true
    }, () => {
        if (!settled())
            return "pending"
        return levels("contrast") === "-1 80" && backend.failures.length === 1 && control(
                    "picture-failure").text === "Dell S2721HN (DP-13): no reply" &&
                !panel.showPlaceholder && panel.monitorLabel.startsWith("Dell S2721H ·")
    }, () => render("picture-failure"), () => {
        if (rendering)
            return "pending"
        backend.refresh()
        return true
    }, () => {
        if (!settled())
            return "pending"
        if (backend.monitors.length !== 2 || backend.failures.length !== 0 || !stable())
            return false
        control("picture-monitor-Left").trigger()
        control("picture-slider-contrast").moveTo(60)
        return true
    }, () => {
        if (!settled())
            return "pending"
        return levels("contrast") === "-1 80" && backend.failures.length === 1 &&
                !panel.showPlaceholder && !backend.lastError
    }]

    Component.onCompleted: Qt.callLater(() => panel.open("{}"))
    Timer {
        interval: 20
        running: true
        repeat: true
        onTriggered: {
            if (root.step >= root.steps.length) {
                console.log("PICTURE_OK")
                Qt.quit()
                return
            }
            const result = root.steps[root.step]()
            if (result === "pending")
                return
            if (!result) {
                console.error("Picture failed", root.step, backend.lastError, panel.implicitHeight,
                              root.loadedHeight)
                Qt.exit(1)
                return
            }
            root.step++
        }
    }
}
