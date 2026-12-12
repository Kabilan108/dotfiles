import QtQuick
import Quickshell
import "services" as Services
import "plugins/builtin/resources" as Resources
import "workbench" as Workbench

ShellRoot {
    id: root

    property int checks: 0
    property bool started: false
    property var audio: null
    property var network: null
    property var fakeContext: QtObject {
        property var actions: QtObject {
            function surfaceClose(id) {
            }
        }
        property var settings: QtObject {
            property var values: ({})
        }
    }

    Workbench.FixtureLibrary {
        id: library

        directory: Quickshell.env("STILLSUIT_WORKBENCH_FIXTURES") || ""
        onIdsChanged: if (ids.length > 0 && !root.started) {
                          root.started = true
                          Qt.callLater(root.run)
                      }
    }

    Workbench.FixtureModels {
        id: models
    }

    Component.onCompleted: library.reload()

    Component {
        id: powerComponent
        Services.PowerService {}
    }

    Component {
        id: resourcesComponent
        Resources.ResourceService {}
    }

    Component {
        id: audioComponent

        Services.AudioService {}
    }

    Component {
        id: networkComponent

        Services.NetworkService {}
    }

    Image {
        id: cover
    }

    Timer {
        id: coverWait

        property int attempts: 0

        interval: 50
        repeat: true
        onTriggered: {
            attempts++
            if (cover.status === Image.Loading && attempts < 100)
                return
            stop()
            try {
                root.expect(cover.status === Image.Ready && cover.implicitWidth > 0,
                            "media-artwork: cover art does not decode")
                console.log("WORKBENCH_MODELS_OK checks=" + root.checks + " fixtures="
                            + library.ids.length)
            } catch (error) {
                console.error("WORKBENCH_MODELS_FAIL " + error)
            }
            Qt.quit()
        }
    }

    function use(id) {
        var document = library.get(id)
        expect(document !== null, "fixture " + id + " is missing")
        models.fixture = document
        models.rebuild()
        var audioModel = models.modelFor("stillsuit.audio")
        var networkModel = models.modelFor("stillsuit.network")
        if (audio)
            audio.destroy()
        if (network)
            network.destroy()
        audio = audioModel ? audioComponent.createObject(root, {
                                                             context: fakeContext,
                                                             model: audioModel,
                                                             mediaModel: audioModel.media
                                                         }) : null
        network = networkModel ? networkComponent.createObject(root, {
                                                                   context: fakeContext,
                                                                   model: networkModel
                                                               }) : null
    }

    function expect(condition, message) {
        checks++
        if (!condition)
            throw new Error(message)
    }

    function names(rows) {
        return rows.map(function (row) {
            return row.name
        }).join(",")
    }

    function activeOutputs() {
        return audio.outputs.filter(function (output) {
            return output.active
        })
    }

    function networkNamed(name) {
        return network.networks.filter(function (row) {
            return row.name === name
        })[0]
    }

    function checkShape(id) {
        if (audio) {
            expect(audio.available && audio.microphoneAvailable, id + ": audio unavailable")
            var active = activeOutputs()
            expect(active.length === 1 && active[0].description === audio.outputName, id
                   + ": sink does not match the active output")
            audio.outputs.forEach(function (output) {
                expect(output.detail !== undefined && output.iconKey !== undefined, id + ": output "
                       + output.name + " lacks the pactl-derived fields")
            })
        }
        if (network) {
            expect(network.available, id + ": network unavailable")
            network.networks.forEach(function (row) {
                expect(row.security !== undefined && row.signalStrength !== undefined, id
                       + ": network " + row.name + " lacks the helper fields")
            })
        }
    }

    function run() {
        try {
            for (var index = 0; index < library.ids.length; index++) {
                var id = library.ids[index]
                use(id)
                checkShape(id)
            }
            checkDefault()
            checkResources()
            checkNetworkStates()
            checkAudioDevices()
            checkMedia()
            coverWait.start()
        } catch (error) {
            console.error("WORKBENCH_MODELS_FAIL " + error)
            Qt.quit()
        }
    }

    function checkResources() {
        use("resources-hot")
        var resources = resourcesComponent.createObject(root, {
                                                            context: fakeContext,
                                                            model: models.modelFor(
                                                                       "stillsuit.resources")
                                                        })
        resources.setPanelOpen("fixture", true)
        resources.hoverRefresh()
        expect(resources.localSnapshot.cpuPercent === 93
               && resources.remoteSnapshot.gpus[0].percent === 72
               && resources.localHistory.cpu.length === 29 && !resources.remoteLeads(),
               "resources-hot: missing host samples")
        expect(!resources.refreshTimer.running && !resources.detailTimer.running &&
               !resources.localCollector.running && !resources.remoteCollector.running,
               "resources-hot: fixtures must not sample the host")
        resources.setPanelOpen("fixture", false)
        resources.destroy()
    }

    function checkDefault() {
        use("default")
        var power = powerComponent.createObject(root, {
                                                    context: fakeContext,
                                                    model: models.modelFor("stillsuit.power")
                                                })
        expect(power.available && power.profiles.join(",") === "power-saver,balanced,performance"
               && power.displayProfile === "balanced", "default: missing power profiles")
        expect(power.setProfile("power-saver") === "ok" && power.displayProfile === "power-saver",
               "default: profile selection failed")
        power.destroy()
        var bluetooth = models.modelFor("stillsuit.bluetooth")
        var speaker = bluetooth.devices[2]
        expect(bluetooth.devices[1].icon === "input-mouse" && !speaker.paired
               && bluetooth.connectDevice(speaker) === "ok" && speaker.connected && speaker.paired,
               "default: missing device kind or pairing did not move the speaker to connected")
        expect(bluetooth.disconnectDevice(speaker) === "ok" && speaker.paired && !speaker.connected,
               "default: disconnect forgot the newly paired speaker")
        var accounts = models.modelFor("stillsuit.agent-usage").accounts
        expect(accounts.length === 3 && accounts[0].windows.length === 1
               && accounts[1].windows.length === 2 && accounts[2].windows.length === 2,
               "default: expected five usage windows across three accounts")
        expect(network.tailscaleState === "connected" && network.tailnetName
               === "sole-pierce.ts.net",
               "default: Tailscale is not connected on sole-pierce.ts.net")
        expect(network.connectedNetwork && network.connectedNetwork.name === "windrunner",
               "default: windrunner is not connected")
        expect(audio.outputName === "Built-in Audio Analog Stereo", "default: unexpected sink "
               + audio.outputName)

        expect(audio.selectOutput("bluez_output.AC_80_0A_00_00_01.1") === "ok",
               "default: output selection failed")
        expect(audio.outputName === "WH-1000XM5" && activeOutputs().length === 1 && activeOutputs(
                   )[0].description === "WH-1000XM5",
               "default: output selection did not move the sink and active row")

        expect(network.activate(networkNamed("Cafe Guest"), "") === "ok"
               && network.connectedNetwork.name === "Cafe Guest" && network.lastResult === "join",
               "default: joining Cafe Guest did not update the connected network")
        expect(network.toggleVpn(network.vpns[0]) === "ok" && network.vpns[0].active,
               "default: VPN toggle did not update the row")
        expect(network.setWifiEnabled(false) === "ok" && !network.wifiEnabled
               && network.networks.length === 0 && network.connectedNetwork === null,
               "default: disabling Wi-Fi left networks listed")
        expect(network.setWifiEnabled(true) === "ok" && network.networks.length === 3,
               "default: enabling Wi-Fi did not bring the networks back")
    }

    function checkNetworkStates() {
        use("network-disconnected")
        expect(network.tailscaleState === "signed-out" && network.tailnetName === "",
               "network-disconnected: Tailscale is not signed out")
        expect(network.connectedNetwork === null && !network.wiredConnected
               && network.networks.length === 6, "network-disconnected: unexpected rows " + names(
                   network.networks))
        expect(network.activate(networkNamed("windrunner"), "") === "error" && network.lastResult
               === "failed" && network.lastError.indexOf("Secrets") !== -1
               && network.connectedNetwork === null,
               "network-disconnected: join failure was not reported")

        use("network-empty")
        expect(network.tailscaleState === "connecting" && network.networks.length === 0
               && network.wifiEnabled,
               "network-empty: not an empty Wi-Fi scan with Tailscale starting")
        expect(network.scan() === "error" && network.lastError
               === "Scanning not allowed while unavailable",
               "network-empty: scan failure was not reported")

        use("network-off")
        expect(network.tailscaleState === "off" && !network.wifiEnabled,
               "network-off: Tailscale is not off")

        use("network-airplane")
        expect(network.tailscaleState === "offline" && network.airplaneEnabled,
               "network-airplane: Tailscale is not offline")
        expect(network.setAirplaneEnabled(false) === "ok" && network.wifiEnabled &&
               !network.airplaneEnabled, "network-airplane: leaving airplane mode kept Wi-Fi off")

        use("network-wired-vpn")
        expect(network.wiredConnected && network.wiredConnections[0].carrier === "on"
               && network.tailscaleState === "connected", "network-wired-vpn: wired state is wrong")
        expect(network.vpns.filter(function (vpn) {
            return vpn.readOnly && vpn.active
        }).length === 1, "network-wired-vpn: no active read-only VPN")
    }

    function checkAudioDevices() {
        use("audio-devices")
        expect(audio.outputs.length === 5 && audio.outputName === "WH-1000XM5" && audio.inputMuted
               && audio.inputName === "Built-in Audio Digital Microphone",
               "audio-devices: unexpected device state")
        expect(audio.media.state === "empty", "audio-devices: media is not empty")
        expect(audio.toggleInputMuted() === "ok" && !audio.inputMuted,
               "audio-devices: unmuting the microphone failed")

        use("audio-muted-no-media")
        expect(audio.muted && audio.media.state === "empty",
               "audio-muted-no-media: not muted with no media")
    }

    function checkMedia() {
        use("media-artwork")
        var media = audio.media
        expect(media.state === "ready" && media.playerSummaries.length === 1 && media.isPlaying,
               "media-artwork: one playing player expected")
        expect(String(media.artUrl).indexOf("data:image/svg+xml;base64,") === 0,
               "media-artwork: no cover art")
        cover.source = media.artUrl
        expect(media.canSeek && media.shuffle && media.repeatMode === "track",
               "media-artwork: seek, shuffle or repeat-one missing")
        expect(media.seekTo(10) === "ok" && media.position === 10,
               "media-artwork: seeking did not move the position")
        expect(media.seekBy(1000) === "ok" && media.position === media.length,
               "media-artwork: seeking past the end was not clamped")
        expect(media.togglePlaying() === "ok" && !media.isPlaying, "media-artwork: pausing failed")

        use("media-playing")
        expect(audio.media.playerSummaries.length === 2 && audio.media.playerName === "Spotify",
               "media-playing: Spotify is not the selected player")

        use("media-error")
        expect(audio.media.state === "error" && audio.media.errorMessage === "MPRIS bus unavailable",
               "media-error: media error state missing")
    }
}
