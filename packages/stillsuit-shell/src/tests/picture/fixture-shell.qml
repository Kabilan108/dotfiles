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
                                       model: "CU34G2XP",
                                       current_mode: 0,
                                       modes: [
                                           {
                                               width: 3440,
                                               height: 1440,
                                               refresh_rate: 100000
                                           }
                                       ]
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

    readonly property var steps: [() => {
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
        if (backend.state.brightness !== 12 || backend.dirty)
            return false
        panel.open("{}")
        return loading() && stable() && !panel.picture && slider().value === 12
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
        if (backend.state.temperature !== "user" || !control("picture-mode-user").active)
            return false
        slider().moveTo(22)
        slider().moveTo(18)
        return slider().value === 18 && backend.pending("brightness") && !backend.busy
    }, () => {
        if (!backend.busy)
            return backend.adjusting ? "pending" : false
        if (slider().value !== 18 || !slider().canAdjust || backend.state.brightness === 18)
            return false
        slider().moveTo(25)
        return slider().value === 25 && backend.pending("brightness")
    }, () => {
        if (backend.busy || backend.adjusting)
            return slider().value === 25 ? "pending" : false
        return backend.state.brightness === 25 && slider().value === 25 && backend.dirty && stable()
    }, () => {
        backend.request("save", backend.selected)
        return true
    }, () => {
        if (!settled())
            return "pending"
        if (backend.dirty || backend.state.profiles.night.brightness !== 25 || !stable())
            return false
        backend.request("temp", "srgb")
        slider().moveTo(99)
        return !slider().enabled && !backend.adjusting
    }, () => {
        if (!settled())
            return "pending"
        slider().moveTo(99)
        if (backend.adjusting || !backend.state.brightness_locked || slider().enabled)
            return false
        backend.request("apply", backend.selected)
        return true
    }, () => {
        if (!settled())
            return "pending"
        if (backend.dirty || backend.state.temperature !== "user" || slider().value !== 25)
            return false
        backend.request("fail", "fixture")
        return true
    }, () => {
        if (!settled())
            return "pending"
        return !backend.state && backend.lastError === "Monitor disconnected"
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
