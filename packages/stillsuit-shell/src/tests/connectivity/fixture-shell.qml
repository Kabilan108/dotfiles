import QtQuick
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Networking
import "services" as Services
import "tests/FixtureTheme.js" as FixtureTheme
import "ui" as Ui

ShellRoot {
    id: root

    property int checks: 0
    property string secret: "fixture-personal-secret"
    property var events: []
    property int panelCloses: 0
    property var fakeContext: QtObject {
        property var actions: QtObject {
            function surfaceClose(id) {
                if (id === "stillsuit.network")
                    root.panelCloses++
            }
        }
        property var settings: QtObject {
            property var values: ({
                                      networkHelperPath: ""
                                  })
        }
    }

    property var openNetwork: ({
                                   id: "open",
                                   name: "Cafe",
                                   kind: "open",
                                   known: false,
                                   connected: false,
                                   signal: 72
                               })
    property var savedNetwork: ({
                                    id: "saved",
                                    uuid: "saved-uuid",
                                    name: "Home",
                                    kind: "personal",
                                    known: true,
                                    connected: false,
                                    signal: 88
                                })
    property var personalNetwork: ({
                                       id: "personal",
                                       name: "Personal",
                                       kind: "personal",
                                       known: false,
                                       connected: false,
                                       signal: 61
                                   })
    property var enterpriseNetwork: ({
                                         id: "enterprise",
                                         uuid: "enterprise-uuid",
                                         name: "Enterprise",
                                         kind: "enterprise",
                                         known: true,
                                         connected: false,
                                         signal: 90
                                     })
    property var mobergVpn: ({
                                 uuid: "moberg-uuid",
                                 name: "MobergAnalytics",
                                 active: false,
                                 toggleAllowed: true,
                                 readOnly: false
                             })
    property var otherVpn: ({
                                uuid: "other-uuid",
                                name: "Other VPN",
                                active: true,
                                toggleAllowed: false,
                                readOnly: true
                            })

    property var fakeNetwork: QtObject {
        property int revision: 1
        property bool wifiEnabled: true
        property bool wiredConnected: true
        property string wiredName: "Fixture Ethernet"
        property var wiredConnections: [
            {
                device: "enp4s0",
                name: "Fixture Ethernet",
                addresses: ["192.0.2.10/24"],
                carrier: "on"
            }
        ]
        property var networks: [root.openNetwork, root.savedNetwork, root.personalNetwork,
            root.enterpriseNetwork]
        property var vpns: [root.mobergVpn, root.otherVpn]
        property var tailscale: ({
                                     available: true,
                                     status: "running",
                                     ip: "100.64.0.8",
                                     hostName: "fixture-host",
                                     dnsName: "fixture-host.fixture.ts.net",
                                     services: ["siren.fixture.ts.net", "vault.fixture.ts.net"]
                                 })
        property int scans: 0
        property int editorHandoffs: 0
        property int vpnToggles: 0
        property string copiedTailscaleField: ""
        property string copiedTailscaleService: ""
        property bool failNext: false

        function scan() {
            scans++
            return "ok"
        }

        property bool airplaneAvailable: true
        property bool airplaneEnabled: false
        function setAirplaneEnabled(value) {
            airplaneEnabled = value
            wifiEnabled = !value
            return "ok"
        }
        function setWifiEnabled(value) {
            wifiEnabled = value
            return "ok"
        }

        function copyTailscale(field, serviceName) {
            copiedTailscaleField = field
            copiedTailscaleService = serviceName || ""
            return "ok"
        }

        function join(network, password) {
            if (failNext) {
                failNext = false
                return ({
                            status: "error",
                            error: "wrong password"
                        })
            }
            if (network.kind === "personal" && !network.known && password !== root.secret)
                return ({
                            status: "error",
                            error: "wrong password"
                        })
            network.connected = true
            return "ok"
        }

        function disconnect(network) {
            network.connected = false
            return "ok"
        }

        function openEditor(mode, network) {
            editorHandoffs++
            root.events = root.events.concat(["editor:" + mode])
            return "ok"
        }

        function toggleVpn(vpn) {
            vpn.active = !vpn.active
            vpnToggles++
            return "ok"
        }
    }

    Services.NetworkService {
        id: network
        context: root.fakeContext
        model: root.fakeNetwork
    }

    property var viewContext: QtObject {
        property var theme: FixtureTheme.create()
        property var panels: QtObject {
            property string selectedId: ""
            property string selectedOutputId: ""
        }
        property var actions: QtObject {
            function surfaceToggle(id, payload) {
                return "ok"
            }
            function surfaceClose(id) {
                return "ok"
            }
        }
    }
    property Component networkWidget: Qt.createComponent("plugins/builtin/network/Widget.qml")
    property Component networkPanel: Qt.createComponent("file://" + Quickshell.shellDir
                                                        + "/plugins/builtin/network/Panel.qml")

    property var liveWired: QtObject {
        property int type: DeviceType.Wired
        property string name: "enp4s0"
        property bool connected: true
        property bool hasLink: true
        property int state: ConnectionState.Connected
    }
    property var liveWiredDown: QtObject {
        property int type: DeviceType.Wired
        property string name: "enp5s0"
        property bool connected: false
        property bool hasLink: false
        property int state: ConnectionState.Disconnected
    }
    Services.NetworkService {
        id: staleProbe
        context: root.fakeContext
        model: root.fakeNetwork
    }

    property var liveWifiKnownOnly: QtObject {
        property int type: DeviceType.Wifi
        property string name: "wlan0"
        property bool connected: true
        property bool scannerEnabled: false
        property int state: ConnectionState.Connected
        property var networks: QtObject {
            property var values: [
                {
                    name: "Home",
                    known: true,
                    connected: true,
                    signalStrength: 0.81,
                    security: WifiSecurityType.Wpa2Psk
                }
            ]
        }
    }
    Services.NetworkService {
        id: radioProbe
        context: root.fakeContext
        model: root.fakeNetwork
    }
    property var crowdedRadio: QtObject {
        property int type: DeviceType.Wifi
        property bool scannerEnabled: false
        onScannerEnabledChanged: {
            const rows = radioProbe.snapshot.networks.slice()
            for (let i = 0; i < 32; ++i) {
                if (scannerEnabled)
                    rows.push({
                                  name: "Fixture " + i
                              })
                else
                    rows.pop()
                radioProbe.snapshot = {
                    networks: rows.slice()
                }
            }
        }
    }
    property Component networkServiceComponent: Component {
        Services.NetworkService {
            context: root.fakeContext
            model: root.fakeNetwork
        }
    }
    property var destroyedOwnerScanner: QtObject {
        property int type: DeviceType.Wifi
        property bool scannerEnabled: false
    }
    property var externalScanner: QtObject {
        property int type: DeviceType.Wifi
        property bool scannerEnabled: true
    }
    function connectedWifi(deviceName, ssid) {
        return {
            type: DeviceType.Wifi,
            name: deviceName,
            connected: true,
            state: ConnectionState.Connected,
            networks: {
                values: ssid === "" ? [] : [
                                          {
                                              name: ssid,
                                              known: true,
                                              connected: true,
                                              signalStrength: 0.5,
                                              security: WifiSecurityType.Wpa2Psk
                                          }
                                      ]
            }
        }
    }
    property var liveWifiOld: QtObject {
        property int type: DeviceType.Wifi
        property string name: "wlan0"
        property bool connected: true
        property int state: ConnectionState.Connected
        property var networks: QtObject {
            property var values: [
                {
                    name: "Old",
                    known: true,
                    connected: true,
                    signalStrength: 0.7,
                    security: WifiSecurityType.Wpa2Psk
                }
            ]
        }
    }
    property var scanSnapshot: ({
                                    networks: [
                                        {
                                            id: "home-uuid",
                                            name: "Home",
                                            uuid: "home-uuid",
                                            known: true,
                                            connected: false,
                                            kind: "personal",
                                            signal: 20,
                                            signalStrength: 0.2
                                        },
                                        {
                                            id: "Library",
                                            name: "Library",
                                            uuid: "",
                                            known: false,
                                            connected: true,
                                            kind: "open",
                                            security: "--",
                                            signal: 55,
                                            signalStrength: 0.55
                                        }
                                    ]
                                })
    property var liveWifi: QtObject {
        property int type: DeviceType.Wifi
        property string name: "wlan0"
        property bool connected: true
        property bool scannerEnabled: false
        property int state: ConnectionState.Connected
        property var networks: QtObject {
            property var values: [
                {
                    name: "Home",
                    known: true,
                    connected: true,
                    signalStrength: 0.81,
                    security: WifiSecurityType.Wpa2Psk
                },
                {
                    name: "Cafe",
                    known: false,
                    connected: false,
                    signalStrength: 0.4,
                    security: WifiSecurityType.Open
                },
                {
                    name: "Corp",
                    known: false,
                    connected: false,
                    signalStrength: 0.9,
                    security: WifiSecurityType.Wpa2Eap
                },
                {
                    name: "Cafe",
                    known: false,
                    connected: false,
                    signalStrength: 0.6,
                    security: WifiSecurityType.Open
                },
                {
                    name: "",
                    known: false,
                    connected: false,
                    signalStrength: 0.99,
                    security: WifiSecurityType.Sae
                }
            ]
        }
    }
    property var helperSnapshot: ({
                                      wiredConnections: [
                                          {
                                              device: "enp4s0",
                                              name: "Wired connection 1",
                                              addresses: ["192.0.2.10/24"],
                                              carrier: "on"
                                          }
                                      ],
                                      networks: [
                                          {
                                              name: "Home",
                                              uuid: "home-uuid",
                                              profileName: "Home profile"
                                          }
                                      ],
                                      vpns: [root.mobergVpn],
                                      tailscale: ({
                                                      available: true,
                                                      status: "running",
                                                      ip: "100.64.0.8",
                                                      hostName: "fixture-host",
                                                      dnsName: "fixture-host.fixture.ts.net",
                                                      services: []
                                                  })
                                  })

    property var connectedDevice: QtObject {
        property string address: "AA:00:00:00:00:01"
        property string name: "Connected headset"
        property bool connected: true
        property bool paired: true
        property bool bonded: true
        property bool trusted: true
        property bool batteryAvailable: true
        property real battery: 0.63
        property string state: "connected"
    }
    property var pairedDevice: QtObject {
        property string address: "AA:00:00:00:00:02"
        property string name: "Paired headset"
        property bool connected: false
        property bool paired: true
        property bool bonded: true
        property bool trusted: true
        property bool batteryAvailable: false
        property real battery: 0
        property string state: "disconnected"
    }
    property var availableDevice: QtObject {
        property string address: "AA:00:00:00:00:03"
        property string name: "Available headset"
        property bool connected: false
        property bool paired: false
        property bool bonded: false
        property bool trusted: false
        property bool batteryAvailable: false
        property real battery: 0
        property string state: "disconnected"
    }
    property var failedDevice: QtObject {
        property string address: "AA:00:00:00:00:04"
        property string name: "Failed headset"
        property bool connected: false
        property bool paired: true
        property bool bonded: true
        property bool trusted: true
        property bool batteryAvailable: false
        property real battery: 0
        property string state: "disconnected"
    }

    property var fakeBluetooth: QtObject {
        property int revision: 1
        property bool enabled: true
        property bool scanning: false
        property bool failNext: false
        property var devices: [root.connectedDevice, root.pairedDevice, root.availableDevice,
            root.failedDevice]

        function setEnabled(value) {
            enabled = value
            return "ok"
        }

        function scan() {
            scanning = true
            return "ok"
        }

        function stopScan() {
            scanning = false
            return "ok"
        }

        function connectDevice(device) {
            if (failNext) {
                failNext = false
                return ({
                            status: "error",
                            error: "BlueZ rejected connection"
                        })
            }
            root.events = root.events.concat(["connect:" + device.address])
            device.paired = true
            device.bonded = true
            device.trusted = true
            device.connected = true
            device.state = "connected"
            return "ok"
        }

        function disconnectDevice(device) {
            root.events = root.events.concat(["disconnect:" + device.address])
            device.connected = false
            device.state = "disconnected"
            return "ok"
        }

        function forgetDevice(device) {
            root.events = root.events.concat(["forget:" + device.address])
            device.connected = false
            device.paired = false
            device.bonded = false
            device.state = "disconnected"
            return "ok"
        }

        function makeDefaultAudio(device) {
            root.events = root.events.concat(["audio:" + device.address])
            return "ok"
        }
    }

    Services.BluetoothService {
        id: bluetooth
        context: root.fakeContext
        model: root.fakeBluetooth
    }

    property Component bluetoothPanel: Qt.createComponent("file://" + Quickshell.shellDir
                                                          + "/plugins/builtin/bluetooth/Panel.qml")
    property Component fakeDeviceComponent: Component {
        QtObject {
            property string address: ""
            property string name: ""
            property string deviceName: ""
            property string icon: ""
            property bool connected: false
            property bool paired: false
            property bool bonded: false
            property bool trusted: false
            property bool batteryAvailable: false
            property real battery: 0
            property string state: "disconnected"
        }
    }
    property var panelBluetoothModel: QtObject {
        property int revision: 1
        property bool enabled: true
        property bool scanning: false
        property bool failNext: false
        property bool failAudio: false
        property int scans: 0
        property var devices: []

        function setEnabled(value) {
            enabled = value
            return "ok"
        }

        function scan() {
            scans++
            scanning = true
            return "ok"
        }

        function stopScan() {
            scanning = false
            return "ok"
        }

        function connectDevice(device) {
            if (failNext) {
                failNext = false
                return ({
                            status: "error",
                            error: "BlueZ rejected connection"
                        })
            }
            root.events = root.events.concat(["panel-connect:" + device.address])
            device.paired = true
            device.bonded = true
            device.trusted = true
            device.connected = true
            device.state = "connected"
            return "ok"
        }

        function disconnectDevice(device) {
            root.events = root.events.concat(["panel-disconnect:" + device.address])
            device.connected = false
            device.state = "disconnected"
            return "ok"
        }

        function forgetDevice(device) {
            root.events = root.events.concat(["panel-forget:" + device.address])
            device.connected = false
            device.paired = false
            device.bonded = false
            device.state = "disconnected"
            return "ok"
        }

        function makeDefaultAudio(device) {
            if (failAudio) {
                failAudio = false
                return ({
                            status: "error",
                            error: "no sink"
                        })
            }
            root.events = root.events.concat(["panel-audio:" + device.address])
            return "ok"
        }
    }

    Services.BluetoothService {
        id: panelBluetooth
        context: root.fakeContext
        model: root.panelBluetoothModel
    }

    property Component bluetoothServiceComponent: Component {
        Services.BluetoothService {
            context: root.fakeContext
        }
    }

    property var viewComponents: []

    FloatingWindow {
        id: panelWindow

        implicitWidth: 400
        implicitHeight: 900
        color: "transparent"
        visible: true

        Item {
            id: panelHost

            anchors.fill: parent
        }
    }

    Component.onCompleted: {
        var urls = ["plugins/builtin/network/Widget.qml", "plugins/builtin/bluetooth/Widget.qml",
                    "plugins/builtin/bluetooth/Service.qml"]
        for (var index = 0; index < urls.length; index++)
            viewComponents.push(Qt.createComponent(urls[index], Component.Asynchronous))
    }

    function descendants(item) {
        var result = [item]
        for (var i = 0; i < item.children.length; i++)
            result = result.concat(descendants(item.children[i]))
        return result
    }

    function visibleTexts(item) {
        return descendants(item).filter(function (child) {
            return child.visible && typeof child.text === "string" && child.text !== ""
        }).map(function (child) {
            return child.text
        })
    }

    function refreshNetworks() {
        fakeNetwork.networks = fakeNetwork.networks.slice()
    }

    function runPanelChecks(panel) {
        var items = descendants(panel)
        var scrollAreas = items.filter(function (item) {
            return item.contentY !== undefined && item.contentHeight !== undefined
        })
        expect(scrollAreas.length === 1, "network panel must have one list scroll area")
        var nearbyScroll = scrollAreas[0]
        var scrollingItems = descendants(nearbyScroll)
        var fixedItems = items.filter(function (item) {
            return item.caption === "Tailscale" || item.caption === "VPN" || item.accessibleName
                    === "Airplane mode" || item.text === "Nearby networks"
        })
        expect(fixedItems.length >= 4, "fixed network sections were not instantiated")
        var fixedPositions = fixedItems.map(function (item) {
            return item.mapToItem(panel, 0, 0).y
        })
        nearbyScroll.contentY = 30
        for (var fixedIndex = 0; fixedIndex < fixedItems.length; fixedIndex++) {
            expect(scrollingItems.indexOf(fixedItems[fixedIndex]) === -1
                   && fixedItems[fixedIndex].mapToItem(panel, 0, 0).y === fixedPositions[fixedIndex],
                   "scrolling nearby networks moved a fixed section")
        }
        nearbyScroll.contentY = 0
        const initialRows = fakeNetwork.networks
        const denseRows = []
        for (let i = 0; i < 64; ++i)
            denseRows.push(Object.assign({}, openNetwork, {
                                             id: "guest-" + i,
                                             name: "Guest " + i
                                         }))
        fakeNetwork.networks = denseRows
        nearbyScroll.forceLayout()
        expect(nearbyScroll.count === 64 && nearbyScroll.itemAtIndex(63) === null,
               "nearby networks constructed rows beyond the viewport")
        nearbyScroll.positionViewAtEnd()
        nearbyScroll.forceLayout()
        expect(nearbyScroll.itemAtIndex(63) && nearbyScroll.itemAtIndex(63).label === "Guest 63",
               "the end of the nearby list was not reachable")
        fakeNetwork.networks = initialRows
        nearbyScroll.positionViewAtBeginning()
        nearbyScroll.forceLayout()

        expect(network.tailnetName === "fixture.ts.net" && network.tailnetFromDnsName(
                   "host.tail-net.ts.net.") === "tail-net.ts.net" && network.tailnetFromDnsName(
                   "host") === "", "the tailnet name was not derived from the device DNS name")
        expect(network.tailscaleStateFor({
                                             available: true,
                                             status: "running"
                                         }, true) === "connected" && network.tailscaleStateFor({
                                                                                                   available:
                                                                                                   true,
                                                                                                   status: "running"
                                                                                               }, false)
               === "offline" && network.tailscaleStateFor({
                                                              available: true,
                                                              status: "starting"
                                                          }, true) === "connecting"
               && network.tailscaleStateFor({
                                                available: true,
                                                status: "needslogin"
                                            }, true) === "signed-out" && network.tailscaleStateFor({
                                                                                                       available:
                                                                                                       true,
                                                                                                       status: "stopped"
                                                                                                   }, true)
               === "off" && network.tailscaleStateFor({
                                                          available: false
                                                      }, true) === "unavailable",
               "Tailscale backend states were not mapped")
        var tailscaleRows = items.filter(function (item) {
            return item.caption === "Tailscale"
        })
        expect(tailscaleRows.length === 1 && tailscaleRows[0].visible && tailscaleRows[0].value
               === "fixture.ts.net" && panel.tailscaleState === "connected",
               "the Tailscale row did not show the tailnet and its status")
        expect(descendants(tailscaleRows[0]).filter(function (item) {
            return item.activated !== undefined || item.toggled !== undefined
        }).length === 0, "the Tailscale row must be informational, never a control")
        expect(items.filter(function (item) {
            return item.toggled !== undefined && String(item.accessibleName || item.label
                                                        || "").toLowerCase().indexOf("tailscale")
                    !== -1
        }).length === 0, "a Tailscale toggle appeared in the network panel")
        expect(visibleTexts(panel).filter(function (text) {
            return text.indexOf("siren.") !== -1 || text.indexOf("vault.") !== -1 || text.indexOf("100.64.")
                    !== -1
        }).length === 0, "Tailscale service URLs or addresses are visible")

        expect(!panel.hasDetails && panel.detailRows().length === 0 && !items.some(function (item) {
            return item.visible && item.accessibleName === "Show connection details"
        }), "Ethernet should not offer a technical details drawer")
        expect(items.some(function (item) {
            return item.iconName === "airplane" && item.label === "" && item.accessibleName
                    === "Airplane mode"
        }) && items.some(function (item) {
            return item.iconName === "settings" && item.label === "" && item.accessibleName
                    === "Open network settings"
        }), "network footer actions need named, icon-only controls")

        panel.chooseNetwork(personalNetwork)
        var passwordInputs = descendants(panel).filter(function (item) {
            return item.echoMode === TextInput.Password
        })
        expect(panel.companionState === "credential" && passwordInputs.length === 1
               && passwordInputs[0].visible,
               "an unsaved secured network did not ask for its password")
        passwordInputs[0].text = secret
        panel.submitPassword()
        expect(personalNetwork.connected && passwordInputs[0].text === "" && panel.companionState
               === "list" && panel.joinNetwork === null,
               "a successful password join did not return to the nearby list")
        expect(visibleTexts(panel).join("\n").indexOf(secret) === -1,
               "the Wi-Fi password is visible after joining")
        personalNetwork.connected = false

        panel.chooseNetwork(personalNetwork)
        passwordInputs[0].text = "wrong-" + secret
        panel.submitPassword()
        expect(panel.companionState === "failed" && panel.joinError === "wrong password"
               && passwordInputs[0].text === "" && panel.stageMessage().indexOf(
                   "Couldn’t join Personal") === 0 && !personalNetwork.connected,
               "a rejected password did not show the failed state")
        panel.retryJoin()
        expect(panel.companionState === "credential" && passwordInputs[0].text === "",
               "retrying an unsaved secured network did not ask for the password again")
        panel.cancelStage()
        expect(panel.companionState === "list" && panel.credentialNetwork === null,
               "cancelling the password prompt did not return to the list")

        fakeNetwork.failNext = true
        panel.chooseNetwork(openNetwork)
        expect(panel.companionState === "failed" && !openNetwork.connected,
               "a failed open-network join did not show the failed state")
        panel.retryJoin()
        expect(openNetwork.connected && panel.companionState === "list",
               "retrying an open network did not join it")
        network.activate(openNetwork, "")

        panel.joinNetwork = savedNetwork
        expect(network._begin("join", "saved-uuid") && panel.companionState === "connecting",
               "an in-flight join did not show the connecting state")
        network._finishModel({
                                 status: "error",
                                 error: "timed out"
                             }, "join")
        expect(panel.companionState === "failed" && panel.joinError === "timed out"
               && panel.panelError === "", "a join failure did not settle into the failed state")
        panel.cancelStage()
        expect(panel.companionState === "list" && panel.joinNetwork === null,
               "backing out of a failed join did not return to the list")

        var savedNetworks = fakeNetwork.networks
        fakeNetwork.networks = []
        expect(panel.nearbyRows.length === 0 && visibleTexts(panel).indexOf("No networks found")
               !== -1, "an empty scan did not show the empty state")
        expect(network._begin("scan", "wifi") && visibleTexts(panel).indexOf(
                   "Looking for networks") !== -1 && visibleTexts(panel).indexOf("Scanning") !== -1,
               "an empty in-flight scan did not show the scanning state")
        network._finishModel("ok", "scan")
        fakeNetwork.networks = savedNetworks

        fakeNetwork.wiredConnected = false
        savedNetwork.connected = true
        refreshNetworks()
        expect(panel.heroState === "wifi" && panel.heroTitle() === "Home" && panel.nearbyRows.every(
                   function (row) {
                       return row.name !== "Home"
                   }) && panel.tailscaleState === "connected",
               "a connected Wi-Fi network did not lead the network panel")
        expect(panel.hasDetails && panel.detailRows().length > 0,
               "Wi-Fi lost its connection details")
        panel.detailsOpen = true
        savedNetwork.connected = false
        refreshNetworks()
        expect(!panel.detailsOpen, "stale Wi-Fi details stayed open after disconnect")
        expect(panel.heroState === "searching" && panel.heroTitle() === "Not connected"
               && panel.tailscaleState === "offline",
               "Wi-Fi on without a connection did not show the searching state")
        fakeNetwork.wifiEnabled = false
        expect(panel.heroState === "off" && panel.companionState === "hidden",
               "Wi-Fi off did not hide nearby networks")
        fakeNetwork.airplaneEnabled = true
        expect(panel.heroState === "airplane", "airplane mode did not lead the network panel")
        fakeNetwork.airplaneEnabled = false
        fakeNetwork.wifiEnabled = true
        fakeNetwork.wiredConnected = true

        network.lastError = "scan failed"
        expect(panel.panelError === "scan failed" && visibleTexts(panel).indexOf("scan failed") !==
               -1, "a network error was not shown in the panel")
        network.lastError = ""
    }

    function makeDevice(properties) {
        return fakeDeviceComponent.createObject(root, properties)
    }

    function named(panel, objectName) {
        return descendants(panel).filter(function (item) {
            return item.objectName === objectName
        })[0]
    }

    function settle(item) {
        for (var pass = 0; pass < 3; pass++) {
            var items = descendants(item)
            for (var i = items.length - 1; i >= 0; i--) {
                if (typeof items[i].ensurePolished === "function")
                    items[i].ensurePolished()
            }
            for (var j = 0; j < items.length; j++) {
                if (typeof items[j].ensurePolished === "function")
                    items[j].ensurePolished()
                if (typeof items[j].forceLayout === "function")
                    items[j].forceLayout()
            }
        }
    }

    function textShown(panel, text) {
        return visibleTexts(panel).indexOf(text) !== -1
    }

    function runBluetoothPanelChecks() {
        expect(bluetoothPanel.status === Component.Ready, "bluetooth panel failed: "
               + bluetoothPanel.errorString())
        var headset = makeDevice({
                                     address: "BB:00:00:00:00:01",
                                     name: "WH-1000XM5",
                                     icon: "audio-headphones",
                                     connected: true,
                                     paired: true,
                                     bonded: true,
                                     batteryAvailable: true,
                                     battery: 0.63,
                                     state: "connected"
                                 })
        var mouse = makeDevice({
                                   address: "BB:00:00:00:00:02",
                                   name: "MX Master 3S",
                                   icon: "input-mouse",
                                   connected: true,
                                   paired: true,
                                   bonded: true,
                                   batteryAvailable: true,
                                   battery: 0.87,
                                   state: "connected"
                               })
        var speaker = makeDevice({
                                     address: "BB:00:00:00:00:03",
                                     name: "Desk speakers",
                                     icon: "audio-card",
                                     paired: true,
                                     bonded: true
                                 })
        var buds = makeDevice({
                                  address: "BB:00:00:00:00:04",
                                  name: "Pixel Buds",
                                  icon: "audio-headset",
                                  paired: true,
                                  bonded: true
                              })
        var keyboard = makeDevice({
                                      address: "BB:00:00:00:00:05",
                                      name: "Keychron K3",
                                      icon: "input-keyboard"
                                  })
        var anonymous = makeDevice({
                                       address: "BB:00:00:00:00:06",
                                       name: "BB-00-00-00-00-06"
                                   })
        var initialDevices = [headset, mouse, speaker, buds, anonymous, keyboard]
        panelBluetoothModel.devices = initialDevices

        var panel = bluetoothPanel.createObject(panelHost, {
                                                    context: viewContext,
                                                    service: panelBluetooth,
                                                    screen: null,
                                                    outputId: "fixture-output"
                                                })
        panel.visible = true
        expect(panel.connectedRows.length === 0 && panel.pairedRows.length === 0
               && panel.nearbyRows.length === 0 && Object.keys(panel.nearbyByKey).length === 0,
               "a closed bluetooth panel must not derive device rows")
        expect(panel.implicitWidth === viewContext.theme.metrics.panelWidth,
               "the bluetooth panel must follow the theme panel width")
        panel.open("{}")
        expect(panel.connectedRows.length === 2 && panel.pairedRows.length === 2
               && panel.nearbyRows.length === 2 && panel.nearbyRows[0] === keyboard
               && panel.nearbyRows[1] === anonymous,
               "an opened bluetooth panel did not derive its rows with named devices first")
        expect(panel.heroTitle() === "Bluetooth" && panel.heroDetail() === "2 connected"
               && panel.companionState === "list", "a powered adapter did not lead the panel")

        var mainPlate = named(panel, "bluetooth-main-plate")
        var companionPlate = named(panel, "bluetooth-companion-plate")
        expect(mainPlate && companionPlate && mainPlate.topColor !== undefined
               && companionPlate.companion && companionPlate.visible && Math.round(companionPlate.y
                                                                                   - mainPlate.y
                                                                                   - mainPlate.height)
               === 10 && mainPlate.width === panel.width,
               "bluetooth plates must be ShellPlates with a 10 px companion gap")

        var items = descendants(panel)
        var shelfRows = items.filter(function (item) {
            return item.visible && typeof item.batteryPercent === "number" && typeof item.open
                    === "boolean"
        })
        expect(shelfRows.length === 2 && shelfRows[0].label === "WH-1000XM5"
               && shelfRows[0].iconName === "headphones" && shelfRows[0].batteryPercent === 63
               && shelfRows[0].detail === "Headphones" && shelfRows[1].iconName === "mouse"
               && shelfRows[1].detail === "Mouse" && shelfRows[1].batteryPercent === 87,
               "connected devices did not show their BlueZ kind, icon and battery")
        expect(panel.deviceIcon(buds) === "earbuds" && panel.deviceIcon(speaker) === "speaker"
               && panel.deviceIcon(anonymous) === "bluetooth" && panel.batteryPercent(speaker) ===
               -1, "device icons must come from BlueZ classes and the shared DeviceIcons")
        expect(items.some(function (item) {
            return item.visible && item.iconName === "settings" && item.label === ""
                    && item.accessibleName === "Open Bluetooth settings"
        }), "bluetooth settings must be a named, icon-only control")

        var toggle = named(panel, "bluetooth-power-toggle")
        expect(toggle && toggle.visible && toggle.width === 38 && toggle.checked
               && toggle.accessibleName === "Turn Bluetooth off" && !toggle.busy,
               "the adapter toggle did not reflect BlueZ power")
        panelBluetooth.operation = "adapter"
        expect(toggle.busy && !toggle.canActivate && panel.heroDetail() === "Turning on…",
               "an adapter change did not mark the toggle busy")
        panelBluetooth.operation = "idle"

        var pairedList = named(panel, "bluetooth-paired-list")
        var nearbyList = named(panel, "bluetooth-nearby-list")
        settle(panel)
        var firstPaired = pairedList.itemAtIndex(0)
        expect(pairedList.count === 2 && firstPaired && firstPaired.label === "Desk speakers"
               && firstPaired.tip === "Connect" && firstPaired.moreName
               === "Options for Desk speakers",
               "paired rows lost their connect and options controls")
        expect(descendants(firstPaired).some(function (item) {
            return item.radius !== undefined && item.anchors && item.anchors.topMargin === 1
                    && item.anchors.bottomMargin === 1 && item.anchors.fill === firstPaired
        }), "list highlights need 1 px vertical insets")
        firstPaired.focusFromPointer()
        expect(!firstPaired.focusVisible, "pointer focus drew a keyboard outline")
        firstPaired.handleKey(Qt.Key_Tab, Qt.NoModifier, false)
        firstPaired.forceActiveFocus(Qt.TabFocusReason)
        expect(!firstPaired.pointerFocus && firstPaired.focusVisible === firstPaired.activeFocus,
               "keyboard focus did not show its highlight")
        expect(nearbyList.count === 2 && nearbyList.itemAtIndex(0).tip === "Pair"
               && nearbyList.itemAtIndex(1).label === "BB-00-00-00-00-06",
               "nearby rows lost their pair action")

        var crowd = []
        for (var crowdIndex = 0; crowdIndex < 12; ++crowdIndex)
            crowd.push(makeDevice({
                                      address: "CC:00:00:00:00:" + (crowdIndex < 10 ? "0" : "")
                                               + crowdIndex,
                                      name: "Nearby " + crowdIndex
                                  }))
        panelBluetoothModel.devices = initialDevices.concat(crowd)
        settle(panel)
        var scrollBars = descendants(nearbyList).filter(function (item) {
            return item.policy !== undefined && item.size !== undefined
        })
        expect(nearbyList.count === 14 && nearbyList.height === 5
               * viewContext.theme.metrics.rowHeight && nearbyList.interactive && scrollBars.length
               === 1 && scrollBars[0].size < 1 && scrollBars[0].policy
               === Controls.ScrollBar.AlwaysOn,
               "overflowing nearby devices did not cap the list and show a scroll thumb")
        expect(nearbyList.itemAtIndex(13) === null, "nearby devices built rows beyond the viewport")
        panelBluetoothModel.devices = initialDevices
        settle(panel)
        scrollBars = descendants(pairedList).filter(function (item) {
            return item.policy !== undefined && item.size !== undefined
        })
        expect(scrollBars.length === 1 && scrollBars[0].policy === Controls.ScrollBar.AlwaysOff,
               "a short paired list showed a scroll thumb")

        var eventStart = events.length
        expect(panel.runAction(keyboard, "pair") === "ok" && keyboard.connected && keyboard.paired
               && events[eventStart] === "panel-connect:" + keyboard.address
               && panel.companionState === "list" && panel.stageDevice === null
               && panel.connectedRows.length === 3, "pairing a nearby device did not connect it")
        expect(events.length === eventStart + 1 && panelBluetooth.lastResult === "connected",
               "pairing a keyboard must not try to switch the audio output")
        settle(panel)
        pairedList.itemAtIndex(0).trigger()
        expect(events[events.length - 1] === "panel-audio:" + speaker.address,
               "connecting a speaker must still select its audio output")
        expect(speaker.connected && panel.pairedRows.length === 1 && panel.companionState === "list",
               "activating a paired row did not connect it")

        panel.stageDevice = buds
        panel.stageAction = "connect"
        expect(panelBluetooth._begin("connect", buds) && panel.companionState === "working"
               && textShown(panel, "Connecting…") && !textShown(panel, "Try again"),
               "an in-flight connect did not show the busy stage")
        expect(!panel.idle && !toggle.canActivate, "controls stayed active during an operation")
        panelBluetooth._complete("connected")
        expect(panel.companionState === "list" && panel.stageDevice === null,
               "a finished operation did not return to the device list")
        buds.connected = false

        panelBluetoothModel.failNext = true
        expect(panel.runAction(buds, "connect") === "error" && panel.companionState === "failed"
               && panel.stageTitle() === "Couldn’t connect Pixel Buds" && textShown(panel,
                                                                                    "BlueZ rejected connection")
               && textShown(panel, "Try again") && panel.panelError === "",
               "a rejected connect did not show the failed stage")
        panel.primaryChoice()
        expect(buds.connected && panel.companionState === "list",
               "trying a failed connect again did not connect")

        panelBluetoothModel.failAudio = true
        buds.connected = false
        expect(panel.runAction(buds, "connect") === "error" && buds.connected
               && panel.failedWhileConnected && panel.stageTitle() === "Pixel Buds" && textShown(
                   panel, "Done") && !textShown(panel, "Try again"),
               "an audio-output failure after connecting must not offer a retry")
        panel.secondaryChoice()
        expect(panel.companionState === "list" && shelfRowFor(panel, "Pixel Buds").detailRole
               === "danger", "the connected row did not keep the audio-output failure")

        panel.toggleDrawer(headset)
        expect(panel.companionState === "device" && textShown(panel, "Forget…") && textShown(panel,
                                                                                             "Disconnect")
               && panel.stageMessage() === "Headphones · 63% battery" && shelfRowFor(panel,
                                                                                     "WH-1000XM5").open,
               "a connected device did not open its context controls")
        panel.secondaryChoice()
        expect(panel.companionState === "forget" && textShown(panel,
                                                              "You’ll need to pair this device again to use it.")
               && textShown(panel, "Forget device"), "Forget did not ask for confirmation")
        panel.secondaryChoice()
        expect(panel.companionState === "device", "cancelling Forget did not return to the device")
        panel.secondaryChoice()
        eventStart = events.length
        panel.primaryChoice()
        expect(events[eventStart] === "panel-forget:" + headset.address && !headset.paired
               && panel.companionState === "list" && panel.nearbyRows.indexOf(headset) !== -1,
               "confirming Forget did not remove the bond")

        panel.toggleDrawer(mouse)
        expect(textShown(panel, "Disconnect"), "a connected device did not offer Disconnect")
        panel.primaryChoice()
        expect(!mouse.connected && panel.pairedRows.indexOf(mouse) !== -1 && panel.companionState === "list",
               "Disconnect did not move the device to Paired")
        settle(panel)
        pairedList.itemAtIndex(0).moreActivated()
        expect(panel.companionState === "device" && panel.drawerDevice === mouse && textShown(panel,
                                                                                              "Connect"),
               "the paired row options did not open its context controls")
        panel.toggleDrawer(mouse)
        expect(panel.companionState === "list", "toggling options again did not close them")

        eventStart = events.length
        expect(panel.runAction(mouse, "connect") === "ok" && mouse.connected && events.length
               === eventStart + 1 && events[eventStart] === "panel-connect:" + mouse.address
               && panelBluetooth.operation === "idle" && panelBluetooth.lastError === "",
               "connecting a mouse requested an audio output")
        expect(panel.runAction(mouse, "disconnect") === "ok" && !mouse.connected,
               "a connected mouse did not return to the paired list")
        panelBluetoothModel.devices = [speaker, buds]
        expect(panel.nearbyRows.length === 0 && !textShown(panel, "Nothing nearby") && !textShown(panel,
                                                                                                  "Looking for devices"),
               "an unscanned empty list must not claim nothing is nearby")
        expect(panelBluetooth.scan() === "ok" && panel.scanning && textShown(panel, "Scanning") && textShown(
                   panel, "Looking for devices") && textShown(panel, "Stop"),
               "an empty scan did not show the scanning state")
        panelBluetooth.stopScan()
        expect(textShown(panel, "Nothing nearby") && textShown(panel, "Scan"),
               "a finished empty scan did not show the empty state")

        panelBluetooth.lastError = "Could not open Bluetooth settings"
        expect(panel.panelError !== "" && textShown(panel, "Could not open Bluetooth settings"),
               "a service error was not shown")
        panelBluetooth.lastError = ""

        panelBluetoothModel.devices = initialDevices
        panelBluetoothModel.enabled = false
        expect(panel.companionState === "hidden" && !companionPlate.visible && panel.heroDetail()
               === "Off" && toggle.accessibleName === "Turn Bluetooth on" && textShown(panel,
                                                                                       "Turn on Bluetooth to reconnect paired devices."),
               "a powered-off adapter did not show the off state")
        panelBluetoothModel.enabled = true

        panelBluetoothModel.devices = initialDevices
        panelBluetooth.scan()
        panel.toggleDrawer(speaker)
        panel.close()
        expect(!panelBluetooth.scanning && panel.drawerDevice === null
               && panel.connectedRows.length === 0 && panel.nearbyRows.length === 0,
               "closing the bluetooth panel kept its scan or rows")
        panelBluetoothModel.devices = initialDevices.concat(crowd)
        expect(panel.nearbyRows.length === 0 && Object.keys(panel.nearbyByKey).length === 0,
               "a closed bluetooth panel re-derived rows after a device change")
        panel.destroy()

        var offline = bluetoothServiceComponent.createObject(root, {
                                                                 model: panelBluetoothModel,
                                                                 forceUnavailable: true
                                                             })
        var offlinePanel = bluetoothPanel.createObject(panelHost, {
                                                           context: viewContext,
                                                           service: offline,
                                                           screen: null,
                                                           outputId: "fixture-output"
                                                       })
        offlinePanel.visible = true
        offlinePanel.open("{}")
        expect(offlinePanel.heroState === "unavailable" && offlinePanel.companionState
               === "unavailable" && !named(offlinePanel, "bluetooth-power-toggle").visible
               && textShown(offlinePanel, "No adapter detected") && textShown(offlinePanel,
                                                                              "Check the adapter")
               && offlinePanel.connectedRows.length === 0,
               "an unavailable adapter did not show the unavailable state")
        offlinePanel.destroy()
        offline.destroy()
        panelBluetoothModel.devices = []
        for (var deviceIndex = 0; deviceIndex < initialDevices.length; ++deviceIndex)
            initialDevices[deviceIndex].destroy()
        for (var crowdDevice = 0; crowdDevice < crowd.length; ++crowdDevice)
            crowd[crowdDevice].destroy()
    }

    function shelfRowFor(panel, label) {
        return descendants(panel).filter(function (item) {
            return item.visible && typeof item.batteryPercent === "number" && typeof item.open
                    === "boolean" && item.label === label
        })[0]
    }

    function expect(condition, message) {
        checks++
        if (!condition)
            throw new Error(message)
    }

    Timer {
        id: finishTimer
        interval: 50
        onTriggered: {
            try {
                expect(!destroyedOwnerScanner.scannerEnabled,
                       "a destroyed network service left the Wi-Fi scanner running")
                console.log("CONNECTIVITY_FIXTURE_OK checks=" + checks)
            } catch (error) {
                console.error("CONNECTIVITY_FIXTURE_FAIL " + error)
            }
            Qt.quit()
        }
    }

    Timer {
        interval: 50
        running: true
        repeat: false

        onTriggered: {
            try {
                for (var componentIndex = 0; componentIndex
                     < viewComponents.length; componentIndex++) {
                    expect(viewComponents[componentIndex].status === Component.Ready,
                           "connectivity view failed: " + viewComponents[componentIndex].errorString(
                               ))
                }
                expect(network.available && network.wifiEnabled && network.wiredConnected,
                       "network owner state was not exposed")
                expect(!network.networkingBackend && !network.networkingActive &&
                       !network.scannerWanted && !network.refreshTimer.running &&
                       !network.sanityTimer.running,
                       "an injected model must not reach Quickshell.Networking or poll")

                var live = network.liveSnapshot([liveWired, liveWiredDown, liveWifi], true,
                                                helperSnapshot)
                expect(live.wifiEnabled && live.wifiConnected && live.wiredConnected
                       && live.wiredName === "Wired connection 1" && live.wiredConnections.length
                       === 1 && live.wiredConnections[0].device === "enp4s0"
                       && live.wiredConnections[0].addresses[0] === "192.0.2.10/24",
                       "live wired devices did not map onto the snapshot shape")
                expect(live.networks.map(function (row) {
                    return row.name
                }).join(",") === "Home,Corp,Cafe",
                       "live Wi-Fi networks were not deduplicated and ordered")
                expect(live.networks[0].connected && live.networks[0].known
                       && live.networks[0].uuid === "home-uuid" && live.networks[0].id
                       === "home-uuid" && live.networks[0].kind === "personal"
                       && live.networks[0].signal === 81 && network.signalPercentage(
                           live.networks[0]) === 81,
                       "saved live network lost its helper profile or signal")
                expect(live.networks[1].kind === "enterprise" && live.networks[2].kind === "open"
                       && live.networks[2].signal === 60 && live.networks[2].uuid === ""
                       && live.networks[2].id === "Cafe",
                       "live network security kinds are incorrect")
                expect(live.vpns.length === 1 && live.tailscale.ip === "100.64.0.8",
                       "helper VPN and Tailscale data were not merged into live state")
                var scanned = network.liveSnapshot([liveWifiKnownOnly], true, scanSnapshot)
                expect(scanned.networks.map(function (row) {
                    return row.name
                }).join(",") === "Home,Library",
                       "an unsaved SSID from the helper scan is missing from the live list")
                expect(scanned.networks[0].signal === 81 && scanned.networks[0].connected
                       && scanned.networks[1].kind === "open" && !scanned.networks[1].known &&
                       !scanned.networks[1].connected,
                       "live rows must win over helper rows, and helper-only rows are never connected")
                expect(network.liveSnapshot([liveWifiKnownOnly], false,
                                            scanSnapshot).networks.length === 0,
                       "helper rows leaked into the list with the Wi-Fi radio off")

                let published = 0
                const countSnapshot = function () {
                    ++published
                }
                radioProbe.effectiveSnapshotChanged.connect(countSnapshot)
                radioProbe.applyScanner([root.crowdedRadio], true)
                root.expect(published === 1 && radioProbe.effectiveSnapshot.networks.length === 32,
                            "enabling a scanner must publish one complete snapshot")
                radioProbe.applyScanner([root.crowdedRadio], false)
                root.expect(published === 2 && radioProbe.effectiveSnapshot.networks.length === 0,
                            "disabling a scanner must publish one complete snapshot")
                radioProbe.effectiveSnapshotChanged.disconnect(countSnapshot)
                network.applyScanner([liveWired, liveWifiKnownOnly], true)
                expect(liveWifiKnownOnly.scannerEnabled,
                       "the Wi-Fi scanner was not enabled for the open panel")
                network.applyScanner([liveWired, liveWifiKnownOnly], false)
                expect(!liveWifiKnownOnly.scannerEnabled, "the Wi-Fi scanner was left running")
                network.applyScanner([externalScanner], true)
                network.applyScanner([externalScanner], false)
                expect(externalScanner.scannerEnabled && network.scannerDevices.length === 0,
                       "a scanner enabled elsewhere was switched off")
                expect(network._begin("scan", "wifi") && network.scannerRequested,
                       "a scan operation did not request the scanner")
                network._finishModel("ok", "scan")
                expect(!network.scannerRequested, "a finished scan kept the scanner requested")
                expect(network._begin("scan", "wifi") && network.scannerRequested,
                       "a second scan operation did not request the scanner")
                network._handleResponse(JSON.stringify({
                                                           operation: "scan",
                                                           ok: false,
                                                           error: "scan failed"
                                                       }))
                expect(!network.scannerRequested && network.operation === "idle",
                       "a failed scan kept the scanner requested")

                var oldSsid = network.liveSnapshot([liveWired, liveWifiOld], true, null)
                expect(oldSsid.wifiSsid === "Old" && oldSsid.wiredDevices.join(",") === "enp4s0",
                       "live connected SSID or wired devices were not exposed")
                function summaryFor(ssids, radio, wiredDevices) {
                    return {
                        wifiEnabled: radio,
                        wiredActive: wiredDevices.length > 0,
                        wiredDevices: wiredDevices,
                        wifiActive: ssids.length > 0,
                        wifiSsids: ssids,
                        wifiSsid: ssids.length > 0 ? ssids[0] : ""
                    }
                }
                var newSummary = summaryFor(["New"], true, ["enp4s0"])
                expect(!network.summaryMatches(newSummary, oldSsid) && network.summaryMatches(
                           summaryFor(["Old"], true, ["enp4s0"]), oldSsid) &&
                       !network.summaryMatches(summaryFor(["Old"], true, ["enp5s0"]), oldSsid),
                       "summary comparison ignored the SSID or wired device")
                staleProbe.applyScanner([liveWifiKnownOnly], true)
                expect(!staleProbe.checkBackend(newSummary, oldSsid) && staleProbe.staleStrikes
                       === 1 && !staleProbe.networkingStale,
                       "one SSID disagreement must only record a strike")
                expect(staleProbe.checkBackend(newSummary, oldSsid) && staleProbe.networkingStale
                       && staleProbe.staleStrikes === 0,
                       "a second SSID disagreement must fall back to helper polling")
                expect(!liveWifiKnownOnly.scannerEnabled && staleProbe.scannerDevices.length === 0,
                       "fallback to helper polling left the Wi-Fi scanner running")

                var radioOff = summaryFor(["Old"], false, ["enp4s0"])
                expect(!network.summaryMatches(radioOff, oldSsid),
                       "summary comparison ignored the Wi-Fi radio state")
                expect(!radioProbe.checkBackend(radioOff, oldSsid) && radioProbe.staleStrikes === 1,
                       "one radio disagreement must only record a strike")
                expect(radioProbe.checkBackend(radioOff, oldSsid) && radioProbe.networkingStale,
                       "a second radio disagreement must fall back to helper polling")

                var twoAdapters = network.liveSnapshot([connectedWifi("wlan1", "Beta"),
                                                        connectedWifi("wlan0", "Alpha")], true,
                                                       null)
                expect(network.summaryMatches(summaryFor(["Alpha", "Beta"], true, []), twoAdapters)
                       && network.summaryMatches(summaryFor(["Beta", "Alpha"], true, []),
                                                 twoAdapters) && !network.summaryMatches(summaryFor(
                                                                                             ["Alpha"],
                                                                                             true, []),
                                                                                         twoAdapters)
                       && !network.summaryMatches(summaryFor(["Alpha", "Gamma"], true, []),
                                                  twoAdapters),
                       "two connected adapters were not compared as a set")
                var hidden = network.liveSnapshot([connectedWifi("wlan0", "")], true, null)
                expect(network.summaryMatches(summaryFor(["Hidden"], true, []), hidden),
                       "a hidden network without a live SSID caused a mismatch")

                var doomed = networkServiceComponent.createObject(root)
                doomed.applyScanner([destroyedOwnerScanner], true)
                expect(doomed._begin("scan", "wifi") && destroyedOwnerScanner.scannerEnabled,
                       "the destruction probe did not enable its scanner")
                doomed.destroy()

                var bare = network.liveSnapshot([liveWired, liveWifi], false, null)
                expect(bare.wiredName === "enp4s0" && bare.wiredConnections[0].carrier === "on"
                       && bare.wiredConnections[0].addresses.length === 0 && bare.networks.length
                       === 0 && bare.wifiConnected && !bare.tailscale.available && bare.vpns.length
                       === 0, "live state without a helper snapshot is incorrect")
                expect(network.summaryMatches({
                                                  wiredActive: true,
                                                  wifiActive: true
                                              }, live) && !network.summaryMatches({
                                                                                      wiredActive:
                                                                                      true,
                                                                                      wifiActive:
                                                                                      false
                                                                                  }, live) &&
                       !network.summaryMatches({
                                                   wiredActive: false,
                                                   wifiActive: true
                                               }, live), "stale-backend summary comparison is incorrect")

                var widget = networkWidget.createObject(root, {
                                                            context: viewContext,
                                                            service: network,
                                                            outputId: "fixture-output"
                                                        })
                expect(widget && !widget.busy, "network widget failed to load idle")
                expect(network._begin("scan", "wifi") && !widget.busy,
                       "a Wi-Fi scan must not mark the bar chip busy")
                network._finishModel("ok", "scan")
                expect(network._begin("join", "saved-uuid") && widget.busy,
                       "a join must mark the bar chip busy")
                network._finishModel("ok", "join")
                expect(network._begin("wifi-enabled", "wifi") && widget.busy,
                       "a Wi-Fi toggle must mark the bar chip busy")
                network._finishModel("ok", "wifi-enabled")
                expect(!widget.busy, "network widget stayed busy after the operation")
                widget.destroy()

                expect(networkPanel.status === Component.Ready, "network panel failed: "
                       + networkPanel.errorString())
                var panel = networkPanel.createObject(panelHost, {
                                                          context: viewContext,
                                                          service: network,
                                                          screen: null,
                                                          outputId: "fixture-output"
                                                      })
                panel.visible = true
                expect(panel && panel.nearbyRows.length === 0 && panel.allowlistedVpns.length === 0
                       && panel.activeReadOnlyVpns.length === 0,
                       "a closed network panel must not derive network rows")
                panel.open("{}")
                expect(panel.nearbyRows.length === 4 && panel.allowlistedVpns.length === 1
                       && panel.activeReadOnlyVpns.length === 1,
                       "an opened network panel did not derive its rows")
                expect(panel.heroState === "wired" && panel.heroTitle() === "Ethernet"
                       && panel.companionState === "list",
                       "wired connection did not lead the network panel")
                runPanelChecks(panel)
                panel.close()
                expect(panel.nearbyRows.length === 0 && panel.allowlistedVpns.length === 0
                       && panel.credentialNetwork === null && panel.joinNetwork === null,
                       "a closed network panel kept deriving rows or join state")
                panel.destroy()
                var offline = networkServiceComponent.createObject(root, {
                                                                       forceUnavailable: true
                                                                   })
                var offlinePanel = networkPanel.createObject(panelHost, {
                                                                 context: viewContext,
                                                                 service: offline,
                                                                 screen: null,
                                                                 outputId: "fixture-output"
                                                             })
                offlinePanel.visible = true
                offlinePanel.open("{}")
                expect(offlinePanel.heroState === "unavailable" && offlinePanel.companionState
                       === "hidden" && offlinePanel.tailscaleState === "unavailable",
                       "an unavailable network service did not show the unavailable state")
                offlinePanel.destroy()
                offline.destroy()
                expect(network.airplaneAvailable && !network.airplaneEnabled,
                       "airplane mode initial state is wrong")
                expect(network.setAirplaneEnabled(true) === "ok" && network.airplaneEnabled &&
                       !network.wifiEnabled, "airplane mode did not block radios")
                expect(network.setAirplaneEnabled(false) === "ok" && !network.airplaneEnabled
                       && network.wifiEnabled, "airplane mode did not unblock radios")
                expect(network._begin("airplane-enabled", "radios") && network.airplaneChanging,
                       "airplane mode busy state missing")
                expect(network.setAirplaneEnabled(true) === "busy",
                       "overlapping airplane operation was accepted")
                network._finishModel("error", "airplane-enabled")
                expect(!network.airplaneChanging && !network.airplaneEnabled && network.lastError
                       !== "", "failed airplane operation changed radio truth")
                expect(network.scan() === "ok" && fakeNetwork.scans === 1,
                       "scan did not reach the fake NetworkManager owner")
                expect(network._begin("scan", "wifi") && network.scanning,
                       "network scanning state was not exposed")
                network._finishModel("ok", "scan")

                expect(network.activate(openNetwork, "") === "ok" && openNetwork.connected,
                       "open network join failed")
                expect(network.activate(openNetwork, "") === "ok" && !openNetwork.connected,
                       "open network disconnect failed")
                expect(network.activate(savedNetwork, "") === "ok" && savedNetwork.connected,
                       "saved network join failed")
                savedNetwork.connected = false
                expect(network.activate(personalNetwork, secret) === "ok"
                       && personalNetwork.connected, "personal secured network join failed")
                expect(network.lastCommandJson.indexOf(secret) === -1
                       && network.lastRequestSummary.indexOf(secret) === -1,
                       "credential leaked into observable service state")
                personalNetwork.connected = false

                fakeNetwork.failNext = true
                expect(network.activate(personalNetwork, secret) === "error" && network.lastError
                       === "wrong password" && !personalNetwork.connected,
                       "join failure did not preserve owner truth")
                expect(network.openEditor(enterpriseNetwork) === "ok" && events.indexOf(
                           "editor:enterprise") !== -1, "enterprise handoff failed")
                expect(network.openHiddenEditor() === "ok" && events.indexOf("editor:hidden") !== -1,
                       "hidden-network handoff failed")
                expect(network.openManager() === "ok" && events.indexOf("editor:manage") !== -1,
                       "network-manager handoff failed")
                expect(panelCloses === 3, "successful editor handoffs must close the network panel")
                network._handleResponse(JSON.stringify({
                                                           operation: "open-editor",
                                                           ok: false,
                                                           error: "launch failed"
                                                       }))
                expect(panelCloses === 3, "failed editor launch must retain the panel")
                network._handleResponse(JSON.stringify({
                                                           operation: "open-editor",
                                                           ok: true,
                                                           handoff: true
                                                       }))
                expect(panelCloses === 4, "helper handoff closes only after success")

                expect(network.toggleVpn(otherVpn) === "read-only" && fakeNetwork.vpnToggles === 0,
                       "non-allowlisted VPN became writable")
                expect(network.toggleVpn(mobergVpn) === "ok" && fakeNetwork.vpnToggles === 1,
                       "MobergAnalytics quick toggle failed")
                expect(network.tailscale.status === "running" && network.tailscale.ip
                       === "100.64.0.8" && network.tailscale.hostName === "fixture-host"
                       && network.tailscale.dnsName === "fixture-host.fixture.ts.net"
                       && network.tailscale.services.length === 2,
                       "Tailscale metadata was not exposed")
                expect(network.copyTailscale("dns") === "ok" && fakeNetwork.copiedTailscaleField
                       === "dns", "Tailscale copy did not reach the network owner")
                expect(network.copyTailscale("service", "siren.fixture.ts.net") === "ok"
                       && fakeNetwork.copiedTailscaleField === "service"
                       && fakeNetwork.copiedTailscaleService === "siren.fixture.ts.net",
                       "Tailscale service copy did not reach the network owner")

                expect(bluetooth.connectedDevices.length === 1 && bluetooth.pairedDevices.length
                       === 2 && bluetooth.availableDevices.length === 1,
                       "Bluetooth groups are incorrect")
                expect(bluetooth.batteryText(connectedDevice) === "63% battery",
                       "Bluetooth battery state is incorrect")
                expect(bluetooth.scan() === "ok" && bluetooth.scanning,
                       "Bluetooth scan did not reach BlueZ owner")
                expect(bluetooth.operation === "idle",
                       "Bluetooth discovery must not mark the bar chip busy")
                expect(bluetooth.stopScan() === "ok" && !bluetooth.scanning,
                       "Bluetooth scan stop did not reconcile")

                var eventStart = events.length
                expect(bluetooth.connectDevice(availableDevice) === "ok"
                       && availableDevice.connected && availableDevice.paired
                       && availableDevice.trusted,
                       "Bluetooth connect did not pair, trust, and connect")
                expect(events[eventStart] === "connect:" + availableDevice.address
                       && events[eventStart + 1] === "audio:" + availableDevice.address,
                       "audio default did not follow successful Bluetooth connect")
                expect(bluetooth.disconnectDevice(availableDevice) === "ok" &&
                       !availableDevice.connected, "Bluetooth disconnect failed")
                expect(bluetooth._begin("forget", pairedDevice) && bluetooth.statusFor(
                           pairedDevice) === "forgetting",
                       "Bluetooth Forget transition was not exposed")
                bluetooth._complete("fixture reset")
                expect(bluetooth.forgetDevice(pairedDevice) === "ok" && !pairedDevice.paired &&
                       !pairedDevice.bonded, "Bluetooth Forget did not remove the bond")

                fakeBluetooth.failNext = true
                expect(bluetooth.connectDevice(failedDevice) === "error" && bluetooth.failureFor(
                           failedDevice) === "BlueZ rejected connection" && !failedDevice.connected,
                       "Bluetooth failure state did not preserve BlueZ truth")
                failedDevice.state = "connecting"
                expect(bluetooth.statusFor(failedDevice) === "connecting",
                       "Bluetooth transition state was not exposed")

                runBluetoothPanelChecks()
                finishTimer.start()
            } catch (error) {
                console.error("CONNECTIVITY_FIXTURE_FAIL " + error)
                Qt.quit()
            }
        }
    }
}
