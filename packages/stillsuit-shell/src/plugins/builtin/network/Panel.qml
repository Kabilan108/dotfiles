pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

Item {
    id: root
    readonly property bool hostedPanel: true
    implicitWidth: root.context.theme.metrics.panelWidth
    implicitHeight: plates.implicitHeight
    visible: false
    property bool opened: false

    required property var context
    required property var service
    required property var screen
    required property string outputId

    property var credentialNetwork: null
    property var joinNetwork: null
    property bool joinFailed: false
    property string joinError: ""
    property bool detailsOpen: false

    readonly property var theme: root.context.theme
    readonly property bool reducedMotion: Boolean(root.context.settings
                                                  && root.context.settings.values
                                                  && root.context.settings.values.reducedMotion)
    readonly property bool ready: Boolean(root.service && root.service.available)
    readonly property bool wired: root.ready && root.service.wiredConnected
    readonly property bool wifiOn: root.ready && root.service.wifiEnabled
    readonly property bool airplane: root.ready && root.service.airplaneEnabled
    readonly property bool idle: root.ready && root.service.operation === "idle"
    readonly property var currentWifi: root.ready ? root.service.connectedNetwork : null

    readonly property var nearbyRows: root.opened && root.service ? root.service.networks.filter(
                                                                        root.isNearby) : []
    readonly property var wiredRows: root.opened && root.service ? root.service.wiredConnections.filter(
                                                                       Boolean) : []
    readonly property var allowlistedVpns: root.opened && root.service ? root.service.vpns.filter(
                                                                             root.isAllowlistedVpn) :
                                                                         []
    readonly property var activeReadOnlyVpns: root.opened && root.service ? root.service.vpns.filter(
                                                                                root.isActiveReadOnlyVpn) :
                                                                            []

    readonly property string heroState: !root.ready ? "unavailable" : root.wired ? "wired" :
                                                                                   root.currentWifi
                                                                                   ? "wifi" :
                                                                                     root.airplane
                                                                                     ? "airplane" :
                                                                                       root.wifiOn
                                                                                       ? "searching" :
                                                                                         "off"
    readonly property string companionState: !root.wifiOn || root.airplane ? "hidden" :
                                                                             root.credentialNetwork
                                                                             ? "credential" :
                                                                               root.joinNetwork
                                                                               && root.joinFailed
                                                                               ? "failed" :
                                                                                 root.joinNetwork
                                                                                 && root.service.joining
                                                                                 ? "connecting" :
                                                                                   "list"
    readonly property bool hasDetails: root.heroState === "wired" || root.heroState === "wifi"
    readonly property string tailscaleState: root.ready ? root.service.tailscaleState :
                                                          "unavailable"
    readonly property string panelError: root.ready && root.service.lastError !== ""
                                         && root.companionState !== "failed"
                                         ? root.service.lastError : ""
    readonly property var stageNetwork: root.credentialNetwork || root.joinNetwork

    Connections {
        target: root.service
        function onOperationChanged() {
            if (root.service.operation === "idle")
                root.settleJoin()
        }
    }

    ColumnLayout {
        id: plates

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
        }
        spacing: 10

        Ui.ShellPlate {
            id: mainPlate

            Layout.fillWidth: true
            Layout.preferredHeight: mainColumn.implicitHeight
            theme: root.theme

            MouseArea {
                anchors.fill: parent
                onClicked: function (mouse) {
                    mouse.accepted = true
                }
            }

            ColumnLayout {
                id: mainColumn

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                }
                spacing: 0

                Item {
                    id: hero

                    Layout.fillWidth: true
                    implicitHeight: 76

                    Ui.ShellAction {
                        id: heroAction

                        anchors {
                            left: parent.left
                            right: heroControl.left
                            top: parent.top
                            bottom: parent.bottom
                            margins: 6
                            rightMargin: 8
                        }
                        interactive: root.hasDetails
                        accessibleName: root.detailsOpen ? "Hide connection details" :
                                                           "Show connection details"
                        onActivated: root.detailsOpen = !root.detailsOpen

                        Rectangle {
                            anchors.fill: parent
                            radius: root.theme.metrics.radiusMedium + 3
                            color: root.theme.semantic.surface.hover
                            opacity: !heroAction.canActivate ? 0 : heroAction.pressed ? 0.7 :
                                                                                        heroAction.hovered
                                                                                        || heroAction.focusVisible
                                                                                        ? 0.4 : root.detailsOpen
                                                                                          ? 0.25 : 0
                        }
                    }

                    RowLayout {
                        anchors {
                            left: parent.left
                            right: heroControl.left
                            verticalCenter: parent.verticalCenter
                            leftMargin: 16
                            rightMargin: 12
                        }
                        spacing: 14

                        Item {
                            implicitWidth: 44
                            implicitHeight: 44

                            Ui.ShellIcon {
                                anchors.centerIn: parent
                                theme: root.theme
                                name: root.heroIcon()
                                role: root.heroState === "unavailable" ? "danger" : root.heroState
                                                                         === "off"
                                                                         || root.heroState
                                                                         === "airplane"
                                                                         ? "secondary" : "primary"
                                pixelSize: 30
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Ui.ShellText {
                                    Layout.maximumWidth: Math.max(0, hero.width - heroControl.width
                                                                  - 132)
                                    theme: root.theme
                                    text: root.heroTitle()
                                    sizeRole: "heading"
                                    elide: Text.ElideRight
                                }

                                Ui.ShellIcon {
                                    visible: root.hasDetails
                                    theme: root.theme
                                    name: root.detailsOpen ? "chevron-up" : "chevron-down"
                                    role: "secondary"
                                    pixelSize: 14
                                }

                                Item {
                                    Layout.fillWidth: true
                                }
                            }

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.heroDetail()
                                sizeRole: "caption"
                                role: "secondary"
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Ui.ShellToggle {
                        id: heroControl

                        anchors {
                            right: parent.right
                            rightMargin: 18
                            verticalCenter: parent.verticalCenter
                        }
                        visible: root.ready
                        width: root.wired ? wifiMetrics.advanceWidth + 50 : 38
                        theme: root.theme
                        label: root.wired ? "Wi-Fi" : ""
                        accessibleName: root.wifiOn ? "Turn Wi-Fi off" : "Turn Wi-Fi on"
                        reducedMotion: root.reducedMotion
                        checked: root.wifiOn
                        busy: Boolean(root.ready && root.service.wifiChanging)
                        interactive: root.idle && !root.airplane
                        onToggled: function (requested) {
                            root.service.setWifiEnabled(requested)
                        }
                    }

                    TextMetrics {
                        id: wifiMetrics
                        font.family: root.theme.typography.bodyFamily
                        font.pixelSize: root.theme.typography.baseSize
                        font.weight: root.theme.typography.weightMedium
                        text: "Wi-Fi"
                    }
                }

                ColumnLayout {
                    id: details

                    Layout.fillWidth: true
                    Layout.leftMargin: 18
                    Layout.rightMargin: 18
                    Layout.bottomMargin: 10
                    visible: root.detailsOpen && root.hasDetails
                    spacing: 6

                    Repeater {
                        model: root.detailsOpen ? root.detailRows() : []

                        RowLayout {
                            id: detailRow

                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 12

                            Ui.ShellText {
                                theme: root.theme
                                text: detailRow.modelData.label
                                sizeRole: "caption"
                                role: "secondary"
                            }

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: detailRow.modelData.value
                                sizeRole: "caption"
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideMiddle
                            }
                        }
                    }

                    PlainAction {
                        Layout.leftMargin: -9
                        visible: root.heroState === "wifi"
                        theme: root.theme
                        label: root.service && root.currentWifi && root.service.statusFor(
                                   root.currentWifi) === "disconnecting" ? "Disconnecting…" :
                                                                           "Disconnect"
                        iconName: "close"
                        interactive: root.idle
                        accessibleName: root.currentWifi ? "Disconnect from "
                                                           + root.currentWifi.name : "Disconnect"
                        onActivated: root.service.activate(root.currentWifi, "")
                    }
                }

                LinkRow {
                    id: tailscaleRow

                    Layout.fillWidth: true
                    Layout.leftMargin: 18
                    Layout.rightMargin: 18
                    visible: root.tailscaleState !== "unavailable"
                    theme: root.theme
                    iconName: "tailscale"
                    iconRole: root.tailscaleState === "connected" ? "primary" : "muted"
                    caption: "Tailscale"
                    value: root.ready && root.service.tailnetName !== "" ? root.service.tailnetName :
                                                                           "Tailnet unavailable"
                    accessibleName: "Tailscale, " + value + ", " + root.tailscaleLabel()

                    ActivitySweep {
                        visible: root.tailscaleState === "connecting"
                        theme: root.theme
                        reducedMotion: root.reducedMotion
                    }

                    StatusLight {
                        visible: root.tailscaleState !== "connecting"
                        theme: root.theme
                        glowing: root.tailscaleState === "connected"
                        color: root.tailscaleState === "connected"
                               ? root.theme.semantic.status.success : root.tailscaleState
                                 === "signed-out" ? root.theme.semantic.status.warning :
                                                    root.theme.semantic.content.muted
                    }

                    Ui.ShellText {
                        theme: root.theme
                        text: root.tailscaleLabel()
                        sizeRole: "caption"
                        role: "secondary"
                    }
                }

                Repeater {
                    model: root.allowlistedVpns

                    LinkRow {
                        id: vpnRow

                        required property var modelData
                        readonly property bool working: root.service.operation === "vpn-toggle"
                                                        && root.service.operationTarget === String(
                                                            modelData.uuid || modelData.name)

                        Layout.fillWidth: true
                        Layout.leftMargin: 18
                        Layout.rightMargin: 18
                        theme: root.theme
                        iconName: "vpn"
                        iconRole: modelData.active ? "primary" : "muted"
                        caption: "VPN"
                        value: String(modelData.name)
                        accessibleName: "VPN " + value + (modelData.active ? ", connected" :
                                                                             ", disconnected")

                        Ui.ShellText {
                            theme: root.theme
                            text: vpnRow.modelData.active ? "Connected" : "Off"
                            sizeRole: "caption"
                            role: "secondary"
                        }

                        Ui.ShellToggle {
                            Layout.preferredWidth: 38
                            theme: root.theme
                            label: ""
                            accessibleName: (vpnRow.modelData.active ? "Disconnect " : "Connect ")
                                            + vpnRow.value
                            reducedMotion: root.reducedMotion
                            checked: Boolean(vpnRow.modelData.active)
                            busy: vpnRow.working
                            interactive: root.idle
                            onToggled: root.service.toggleVpn(vpnRow.modelData)
                        }
                    }
                }

                Repeater {
                    model: root.activeReadOnlyVpns

                    LinkRow {
                        required property var modelData

                        Layout.fillWidth: true
                        Layout.leftMargin: 18
                        Layout.rightMargin: 18
                        theme: root.theme
                        iconName: "vpn"
                        caption: String(modelData.type || "VPN")
                        value: String(modelData.name)
                        accessibleName: caption + " " + value + ", connected, read-only"

                        StatusLight {
                            theme: root.theme
                        }

                        Ui.ShellText {
                            theme: root.theme
                            text: "Managed elsewhere"
                            sizeRole: "caption"
                            role: "secondary"
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 18
                    Layout.rightMargin: 18
                    Layout.topMargin: 2
                    Layout.bottomMargin: 12
                    visible: root.panelError !== ""
                    spacing: 9

                    Ui.ShellIcon {
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 1
                        theme: root.theme
                        name: "danger"
                        role: "danger"
                        pixelSize: 15
                    }

                    Ui.ShellText {
                        Layout.fillWidth: true
                        theme: root.theme
                        text: root.panelError
                        sizeRole: "caption"
                        role: "danger"
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.leftMargin: 18
                    Layout.rightMargin: 18
                    implicitHeight: 46
                    visible: root.ready

                    Rectangle {
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                        }
                        height: 1
                        color: root.theme.semantic.outline.subtle
                    }

                    PlainAction {
                        anchors {
                            left: parent.left
                            leftMargin: -9
                            verticalCenter: parent.verticalCenter
                        }
                        theme: root.theme
                        label: "Settings"
                        iconName: "settings"
                        role: "secondary"
                        interactive: root.idle
                        accessibleName: "Open network settings"
                        onActivated: root.service.openManager()
                    }

                    Ui.ShellToggle {
                        id: airplaneToggle

                        anchors {
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        visible: root.ready && root.service.airplaneAvailable
                        width: airplaneMetrics.advanceWidth + 50
                        theme: root.theme
                        label: "Airplane mode"
                        reducedMotion: root.reducedMotion
                        checked: root.airplane
                        busy: Boolean(root.ready && root.service.airplaneChanging)
                        interactive: root.idle
                        onToggled: function (requested) {
                            root.service.setAirplaneEnabled(requested)
                        }
                    }

                    TextMetrics {
                        id: airplaneMetrics
                        font: wifiMetrics.font
                        text: "Airplane mode"
                    }
                }
            }
        }

        Ui.ShellPlate {
            id: companionPlate

            Layout.fillWidth: true
            Layout.preferredHeight: companionColumn.implicitHeight
            visible: root.ready && root.companionState !== "hidden"
            theme: root.theme
            companion: true

            MouseArea {
                anchors.fill: parent
                onClicked: function (mouse) {
                    mouse.accepted = true
                }
            }

            ColumnLayout {
                id: companionColumn

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                }
                spacing: 0

                ColumnLayout {
                    id: nearbyList

                    Layout.fillWidth: true
                    Layout.margins: 8
                    visible: root.companionState === "list"
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 11
                        Layout.rightMargin: 2
                        Layout.preferredHeight: 30
                        spacing: 9

                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: "Nearby networks"
                            sizeRole: "caption"
                            role: "secondary"
                            font.weight: root.theme.typography.weightMedium
                        }

                        ActivitySweep {
                            visible: root.ready && root.service.scanning
                            theme: root.theme
                            reducedMotion: root.reducedMotion
                        }

                        Ui.ShellText {
                            Layout.rightMargin: 9
                            visible: root.ready && root.service.scanning
                            theme: root.theme
                            text: "Scanning"
                            sizeRole: "caption"
                            role: "secondary"
                        }

                        PlainAction {
                            visible: !root.ready || !root.service.scanning
                            theme: root.theme
                            label: "Scan"
                            iconName: "refresh"
                            interactive: root.idle
                            accessibleName: "Scan for Wi-Fi networks"
                            onActivated: root.service.scan()
                        }
                    }

                    Ui.ShellScrollArea {
                        id: nearbyScroll

                        Layout.fillWidth: true
                        visible: root.nearbyRows.length > 0
                        theme: root.theme
                        maximumHeight: root.theme.metrics.rowHeight * 5
                        contentHeight: nearbyContent.implicitHeight

                        ColumnLayout {
                            id: nearbyContent

                            width: nearbyScroll.width
                            spacing: 0

                            Repeater {
                                model: root.nearbyRows

                                NearbyRow {
                                    id: nearbyRow

                                    required property var modelData
                                    readonly property string status: root.service.statusFor(
                                                                         modelData)
                                    readonly property string kind: root.service.networkKind(
                                                                       modelData)

                                    Layout.fillWidth: true
                                    theme: root.theme
                                    reducedMotion: root.reducedMotion
                                    iconName: root.signalIcon(modelData)
                                    label: String(modelData.name || "Unnamed network")
                                    picked: Boolean(modelData.connected)
                                    working: status === "joining" || status === "disconnecting"
                                    tip: modelData.connected ? "Connected" : modelData.known
                                                               ? "Saved" : kind === "open" ? "Open" :
                                                                                             ""
                                    tipIconName: modelData.connected ? "check" : !modelData.known
                                                                       && kind !== "open" ? "lock" :
                                                                                            ""
                                    interactive: root.idle
                                    accessibleName: (modelData.connected ? "Disconnect from " :
                                                                           "Connect to ") + label + (
                                                        kind === "enterprise"
                                                        ? ", opens the network editor" : tip !== ""
                                                          ? ", " + tip.toLowerCase() : ", secured")
                                    onActivated: root.chooseNetwork(modelData)
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 11
                        Layout.rightMargin: 11
                        Layout.topMargin: 10
                        Layout.bottomMargin: 11
                        visible: root.nearbyRows.length === 0
                        spacing: 12

                        Ui.ShellIcon {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 2
                            theme: root.theme
                            name: "wifi"
                            role: "secondary"
                            pixelSize: 18
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.ready && root.service.scanning ? "Looking for networks" :
                                                                            "No networks found"
                                sizeRole: "label"
                            }

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.ready && root.service.scanning ? (root.currentWifi
                                                                             ? "You can keep using "
                                                                               + root.currentWifi.name
                                                                               + "." : "This can take a few seconds.") :
                                                                            "Move closer to the access point, then scan again."
                                sizeRole: "caption"
                                role: "secondary"
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                ColumnLayout {
                    id: stage

                    Layout.fillWidth: true
                    Layout.margins: 18
                    Layout.topMargin: 16
                    visible: root.companionState === "credential" || root.companionState
                             === "connecting" || root.companionState === "failed"
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Ui.ShellIcon {
                            theme: root.theme
                            name: root.stageNetwork ? root.signalIcon(root.stageNetwork) : "wifi"
                            role: "primary"
                            pixelSize: 19
                        }

                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: root.stageNetwork ? String(root.stageNetwork.name || "Network") :
                                                      ""
                            sizeRole: "label"
                            font.pixelSize: root.theme.typography.baseSize + 1
                            elide: Text.ElideRight
                        }

                        ActivitySweep {
                            visible: root.companionState === "connecting"
                            theme: root.theme
                            reducedMotion: root.reducedMotion
                        }

                        Ui.ShellText {
                            visible: root.companionState !== "connecting"
                            theme: root.theme
                            text: root.stageNetwork && root.service.networkKind(root.stageNetwork)
                                  === "open" ? "Open" : "Secured"
                            sizeRole: "caption"
                            role: "secondary"
                        }
                    }

                    Ui.ShellText {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        theme: root.theme
                        text: root.stageMessage()
                        sizeRole: "caption"
                        role: "secondary"
                        wrapMode: Text.Wrap
                    }

                    Ui.ShellText {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        visible: root.companionState === "failed" && root.joinError !== ""
                        theme: root.theme
                        text: root.joinError
                        sizeRole: "caption"
                        role: "muted"
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        id: passwordField

                        Layout.fillWidth: true
                        Layout.topMargin: 10
                        visible: root.companionState === "credential"
                        implicitHeight: 36
                        radius: root.theme.metrics.radiusMedium
                        color: root.theme.component.control.background
                        border.width: 1
                        border.color: passwordInput.activeFocus ? root.theme.semantic.outline.focus :
                                                                  root.theme.component.control.outline

                        TextInput {
                            id: passwordInput

                            anchors {
                                left: parent.left
                                right: passwordLock.left
                                verticalCenter: parent.verticalCenter
                                leftMargin: 10
                                rightMargin: 8
                            }
                            color: root.theme.semantic.content.primary
                            selectionColor: root.theme.semantic.accent.primary
                            selectedTextColor: root.theme.semantic.accent.onAccent
                            font.family: root.theme.typography.bodyFamily
                            font.pixelSize: root.theme.typography.baseSize
                            echoMode: TextInput.Password
                            passwordCharacter: "•"
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                                              | Qt.ImhNoAutoUppercase
                            clip: true
                            Accessible.name: root.credentialNetwork ? "Password for "
                                                                      + root.credentialNetwork.name :
                                                                      "Password"
                            Keys.onReturnPressed: root.submitPassword()
                            Keys.onEnterPressed: root.submitPassword()
                            Keys.onEscapePressed: function (event) {
                                event.accepted = true
                                root.cancelStage()
                            }
                        }

                        Ui.ShellText {
                            anchors.fill: passwordInput
                            visible: passwordInput.text.length === 0
                            theme: root.theme
                            text: "Password"
                            role: "muted"
                            verticalAlignment: Text.AlignVCenter
                        }

                        Ui.ShellIcon {
                            id: passwordLock

                            anchors {
                                right: parent.right
                                rightMargin: 11
                                verticalCenter: parent.verticalCenter
                            }
                            theme: root.theme
                            name: "lock"
                            role: "secondary"
                            pixelSize: 15
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 13
                        visible: root.companionState !== "connecting"
                        spacing: 8

                        ChoiceButton {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            theme: root.theme
                            label: root.companionState === "failed" ? "Back" : "Cancel"
                            onActivated: root.cancelStage()
                        }

                        ChoiceButton {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            theme: root.theme
                            primary: true
                            label: root.companionState === "failed" ? "Try again" : "Connect"
                            iconName: root.companionState === "failed" ? "refresh" : ""
                            interactive: root.idle && (root.companionState === "failed"
                                                       || passwordInput.text.length > 0)
                            onActivated: root.companionState === "failed" ? root.retryJoin() :
                                                                            root.submitPassword()
                        }
                    }
                }
            }
        }
    }

    function isNearby(network) {
        return Boolean(network) && (!network.connected || root.wired)
    }

    function isAllowlistedVpn(vpn) {
        return Boolean(vpn) && vpn.name === "MobergAnalytics" && vpn.toggleAllowed !== false
                && vpn.readOnly !== true
    }

    function isActiveReadOnlyVpn(vpn) {
        return Boolean(vpn) && vpn.active && (vpn.name !== "MobergAnalytics" || vpn.readOnly
                                              === true)
    }

    function signalIcon(network) {
        const percent = root.service ? root.service.signalPercentage(network) : 0
        return percent >= 67 ? "wifi" : percent >= 34 ? "wifi-medium" : "wifi-low"
    }

    function signalWord(network) {
        const percent = root.service ? root.service.signalPercentage(network) : 0
        return percent >= 67 ? "Strong signal" : percent >= 34 ? "Fair signal" : "Weak signal"
    }

    function heroIcon() {
        switch (heroState) {
        case "wired":
            return "ethernet"
        case "wifi":
            return signalIcon(currentWifi)
        case "searching":
            return "wifi"
        default:
            return "wifi-off"
        }
    }

    function heroTitle() {
        switch (heroState) {
        case "unavailable":
            return "Network unavailable"
        case "wired":
            return "Ethernet"
        case "wifi":
            return String(currentWifi.name || "Wi-Fi")
        case "airplane":
            return "Airplane mode"
        case "searching":
            return "Not connected"
        default:
            return "Wi-Fi off"
        }
    }

    function heroDetail() {
        switch (heroState) {
        case "unavailable":
            return "The network helper isn’t running"
        case "wired":
            return "Connected"
        case "wifi":
            return "Connected · " + signalWord(currentWifi)
        case "airplane":
            return "Wireless radios are off"
        case "searching":
            return "Wi-Fi on"
        default:
            return "No network connection"
        }
    }

    function detailRows() {
        const rows = []
        if (heroState === "wired") {
            for (let index = 0; index < wiredRows.length; index++) {
                const connection = wiredRows[index]
                rows.push({
                              label: "Connection",
                              value: String(connection.name || connection.device || "Ethernet")
                          })
                rows.push({
                              label: "Interface",
                              value: String(connection.device || "")
                          })
                const addresses = connection.addresses || []
                for (let addressIndex = 0; addressIndex < addresses.length; addressIndex++)
                    rows.push({
                                  label: addressIndex === 0 ? "Address" : "",
                                  value: String(addresses[addressIndex])
                              })
            }
        } else if (heroState === "wifi" && currentWifi) {
            rows.push({
                          label: "Signal",
                          value: service.signalPercentage(currentWifi) + "%"
                      })
            const security = String(currentWifi.security || "")
            if (security !== "" && security !== "--")
                rows.push({
                              label: "Security",
                              value: security
                          })
        }
        return rows.filter(function (row) {
            return row.value !== ""
        })
    }

    function tailscaleLabel() {
        switch (tailscaleState) {
        case "connected":
            return "Connected"
        case "connecting":
            return "Connecting"
        case "offline":
            return "Offline"
        case "off":
            return "Off"
        case "signed-out":
            return "Signed out"
        default:
            return "Unknown"
        }
    }

    function stageMessage() {
        if (!stageNetwork)
            return ""
        if (companionState === "credential")
            return "Enter the password to join this network."
        if (companionState === "connecting")
            return "Connecting…"
        const name = String(stageNetwork.name || "the network")
        const fallback = currentWifi ? "Still connected to " + currentWifi.name + "." : wired
                                       ? "Ethernet is still connected." : service.networkKind(
                                             stageNetwork) === "personal"
                                         ? "Check the password and try again." :
                                           "Check the network and try again."
        return "Couldn’t join " + name + ". " + fallback
    }

    function chooseNetwork(network) {
        if (!network || !service)
            return
        if (network.connected) {
            service.activate(network, "")
            return
        }
        if (service.networkKind(network) === "personal" && !network.known) {
            openCredential(network)
            return
        }
        startJoin(network, "")
    }

    function openCredential(network) {
        passwordInput.text = ""
        joinNetwork = null
        joinFailed = false
        joinError = ""
        credentialNetwork = network
        passwordInput.forceActiveFocus()
    }

    function startJoin(network, password) {
        const kind = service.networkKind(network)
        credentialNetwork = null
        if (kind === "enterprise" || kind === "hidden") {
            joinNetwork = null
            service.activate(network, "")
            return
        }
        joinFailed = false
        joinError = ""
        joinNetwork = network
        const result = service.activate(network, password)
        if (result === "busy" || result === "unavailable")
            joinNetwork = null
        else
            settleJoin()
    }

    function settleJoin() {
        if (!joinNetwork || joinFailed || !service || service.operation !== "idle")
            return
        if (service.lastResult === "failed") {
            joinFailed = true
            joinError = service.lastError
        } else {
            joinNetwork = null
        }
    }

    function retryJoin() {
        const network = joinNetwork
        if (!network)
            return
        if (service.networkKind(network) === "personal" && !network.known)
            openCredential(network)
        else
            startJoin(network, "")
    }

    function cancelStage() {
        passwordInput.text = ""
        credentialNetwork = null
        if (!service || !service.joining) {
            joinNetwork = null
            joinFailed = false
            joinError = ""
        }
    }

    function submitPassword() {
        if (!credentialNetwork || passwordInput.text.length === 0)
            return
        let password = passwordInput.text
        passwordInput.text = ""
        const network = credentialNetwork
        startJoin(network, password)
        password = ""
    }

    function open(payloadJson) {
        root.opened = true
        if (service)
            service.refresh()
    }

    function close() {
        passwordInput.text = ""
        credentialNetwork = null
        joinNetwork = null
        joinFailed = false
        joinError = ""
        detailsOpen = false
        root.opened = false
    }
}
