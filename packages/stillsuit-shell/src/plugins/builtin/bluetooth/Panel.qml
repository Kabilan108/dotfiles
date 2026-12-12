pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Bluetooth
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

    property var drawerDevice: null
    property bool confirmForget: false
    property var stageDevice: null
    property string stageAction: ""
    property bool scanFinished: false

    readonly property var theme: root.context.theme
    readonly property bool reducedMotion: Boolean(root.context.settings
                                                  && root.context.settings.values
                                                  && root.context.settings.values.reducedMotion)
    readonly property bool ready: Boolean(root.service && root.service.available)
    readonly property bool idle: root.ready && root.service.operation === "idle"
    readonly property int adapterState: root.ready && root.service.adapter
                                        ? root.service.adapter.state : -1
    readonly property bool blocked: root.adapterState === BluetoothAdapterState.Blocked
    readonly property bool adapterChanging: root.ready && (root.service.operation === "adapter"
                                                           || root.adapterState
                                                           === BluetoothAdapterState.Enabling
                                                           || root.adapterState
                                                           === BluetoothAdapterState.Disabling)
    readonly property bool powered: root.ready && root.service.enabled
    readonly property bool scanning: root.powered && root.service.scanning

    readonly property var connectedRows: root.opened && root.ready ? root.service.connectedDevices :
                                                                     []
    readonly property var pairedRows: root.opened && root.ready ? root.service.pairedDevices : []
    readonly property var nearbyRows: root.opened && root.ready ? root.namedFirst(
                                                                      root.service.availableDevices) :
                                                                  []
    readonly property var connectedByKey: root.indexDevices(root.connectedRows)
    readonly property var pairedByKey: root.indexDevices(root.pairedRows)
    readonly property var nearbyByKey: root.indexDevices(root.nearbyRows)

    readonly property string heroState: !root.ready ? "unavailable" : root.adapterChanging
                                                      ? "changing" : root.blocked ? "blocked" :
                                                                                    root.powered
                                                                                    ? "on" : "off"
    readonly property bool stageWorking: root.stageDevice !== null && root.ready
                                         && root.service.operation !== "idle"
                                         && root.service.operationTarget === root.service.deviceId(
                                             root.stageDevice)
    readonly property string stageFailure: root.stageDevice && root.ready ? root.service.failureFor(
                                                                                root.stageDevice) :
                                                                            ""
    readonly property string companionState: !root.ready ? "unavailable" : !root.powered ? "hidden" :
                                                                                           root.stageWorking
                                                                                           ? "working" :
                                                                                             root.stageDevice
                                                                                             && root.stageFailure
                                                                                             !== "" ? "failed" :
                                                                                                      root.drawerDevice
                                                                                                      && root.confirmForget
                                                                                                      ? "forget" :
                                                                                                        root.drawerDevice
                                                                                                        ? "device" :
                                                                                                          "list"
    readonly property var stageTarget: root.companionState === "working" || root.companionState
                                       === "failed" ? root.stageDevice : root.drawerDevice
    readonly property bool failedWhileConnected: root.companionState === "failed" && Boolean(
                                                     root.stageDevice && root.stageDevice.connected)
    readonly property string panelError: root.ready && root.service.lastError !== ""
                                         && root.companionState !== "failed"
                                         ? root.service.lastError : ""

    onPoweredChanged: {
        if (!powered)
            resetStage()
    }

    Connections {
        target: root.service
        function onOperationChanged() {
            if (root.service.operation === "idle")
                root.settleStage()
        }
        function onScanningChanged() {
            if (root.opened && !root.service.scanning)
                root.scanFinished = true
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
            objectName: "bluetooth-main-plate"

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

                    RowLayout {
                        anchors {
                            left: parent.left
                            right: heroControl.visible ? heroControl.left : parent.right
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
                                name: "bluetooth"
                                role: root.heroState === "unavailable" ? "danger" : root.heroState
                                                                         === "on" ? "primary" :
                                                                                    "secondary"
                                pixelSize: 30
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.heroTitle()
                                sizeRole: "heading"
                                elide: Text.ElideRight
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
                        objectName: "bluetooth-power-toggle"

                        anchors {
                            right: parent.right
                            rightMargin: 18
                            verticalCenter: parent.verticalCenter
                        }
                        visible: root.ready
                        width: 38
                        theme: root.theme
                        label: ""
                        accessibleName: root.powered ? "Turn Bluetooth off" : "Turn Bluetooth on"
                        reducedMotion: root.reducedMotion
                        checked: root.powered
                        busy: root.adapterChanging
                        interactive: root.idle && !root.blocked
                        onToggled: function (requested) {
                            root.service.setEnabled(requested)
                        }
                    }
                }

                ColumnLayout {
                    id: shelf

                    Layout.fillWidth: true
                    Layout.leftMargin: 14
                    Layout.rightMargin: 14
                    Layout.bottomMargin: 10
                    visible: root.powered && root.connectedRows.length > 0
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 6
                        implicitHeight: 1
                        color: root.theme.semantic.outline.subtle
                    }

                    Repeater {
                        model: Object.keys(root.connectedByKey)

                        ConnectedRow {
                            id: connectedRow

                            required property string modelData
                            readonly property var device: root.connectedByKey[modelData] || null
                            readonly property string status: device ? root.service.statusFor(
                                                                          device) : ""
                            readonly property string failure: device ? root.service.failureFor(
                                                                           device) : ""

                            Layout.fillWidth: true
                            theme: root.theme
                            reducedMotion: root.reducedMotion
                            iconName: root.deviceIcon(device)
                            label: root.service.deviceName(device)
                            working: root.transitional(status)
                            detail: working ? root.statusText(status) : failure !== "" ? failure : root.deviceKind(
                                                                                             device)
                                                                                         || "Connected"
                            detailRole: !working && failure !== "" ? "danger" : "secondary"
                            batteryPercent: root.batteryPercent(device)
                            open: root.drawerDevice !== null && root.drawerDevice === device
                            interactive: root.idle && device !== null
                            accessibleName: (open ? "Close options for " : "Manage ") + label
                            onActivated: root.toggleDrawer(device)
                        }
                    }
                }

                Ui.ShellText {
                    Layout.fillWidth: true
                    Layout.leftMargin: 20
                    Layout.rightMargin: 20
                    Layout.bottomMargin: 17
                    visible: root.heroState === "off" || root.heroState === "blocked"
                    theme: root.theme
                    text: root.offMessage()
                    sizeRole: "caption"
                    role: "secondary"
                    wrapMode: Text.Wrap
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

                    Rectangle {
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                        }
                        height: 1
                        color: root.theme.semantic.outline.subtle
                    }

                    Ui.ShellButton {
                        anchors {
                            left: parent.left
                            leftMargin: -9
                            verticalCenter: parent.verticalCenter
                        }
                        theme: root.theme
                        label: ""
                        compact: true
                        ghost: true
                        iconName: "settings"
                        reducedMotion: root.reducedMotion
                        interactive: Boolean(root.service)
                        accessibleName: "Open Bluetooth settings"
                        onClicked: root.openManager()
                    }
                }
            }
        }

        Ui.ShellPlate {
            id: companionPlate
            objectName: "bluetooth-companion-plate"

            Layout.fillWidth: true
            Layout.preferredHeight: companionColumn.implicitHeight
            visible: root.companionState !== "hidden"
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
                    id: deviceLists

                    Layout.fillWidth: true
                    Layout.margins: 8
                    visible: root.companionState === "list"
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 11
                        Layout.rightMargin: 2
                        Layout.preferredHeight: 30
                        visible: root.pairedRows.length > 0

                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: "Paired"
                            sizeRole: "caption"
                            role: "secondary"
                            font.weight: root.theme.typography.weightMedium
                        }
                    }

                    ListView {
                        id: pairedList
                        objectName: "bluetooth-paired-list"

                        Layout.fillWidth: true
                        implicitHeight: Math.min(4, count) * root.theme.metrics.rowHeight
                        visible: root.pairedRows.length > 0
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: contentHeight > height
                        currentIndex: -1
                        reuseItems: true
                        cacheBuffer: 0
                        model: ScriptModel {
                            values: Object.keys(root.pairedByKey)
                        }

                        Controls.ScrollBar.vertical: Ui.ShellScrollBar {
                            theme: root.theme
                        }

                        delegate: DeviceRow {
                            required property string modelData
                            readonly property var device: root.pairedByKey[modelData] || null
                            readonly property string status: device ? root.service.statusFor(
                                                                          device) : ""
                            readonly property string failure: device ? root.service.failureFor(
                                                                           device) : ""

                            width: pairedList.width
                            height: root.theme.metrics.rowHeight
                            theme: root.theme
                            reducedMotion: root.reducedMotion
                            iconName: root.deviceIcon(device)
                            label: device ? root.service.deviceName(device) : ""
                            working: root.transitional(status)
                            tip: failure !== "" ? "Failed" : "Connect"
                            tipRole: failure !== "" ? "danger" : "secondary"
                            interactive: root.idle && device !== null
                            accessibleName: "Connect " + label + (failure !== ""
                                                                  ? ", last attempt failed" : "")
                            moreName: "Options for " + label
                            moreOpen: root.drawerDevice !== null && root.drawerDevice === device
                            onActivated: root.runAction(device, "connect")
                            onMoreActivated: root.toggleDrawer(device)
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 11
                        Layout.rightMargin: 11
                        Layout.topMargin: 6
                        Layout.bottomMargin: 6
                        visible: root.pairedRows.length > 0
                        implicitHeight: 1
                        color: root.theme.semantic.outline.subtle
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 11
                        Layout.rightMargin: 2
                        Layout.preferredHeight: 30
                        spacing: 9

                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: "Nearby devices"
                            sizeRole: "caption"
                            role: "secondary"
                            font.weight: root.theme.typography.weightMedium
                        }

                        Ui.ShellActivitySweep {
                            visible: root.scanning
                            theme: root.theme
                            reducedMotion: root.reducedMotion
                        }

                        Ui.ShellText {
                            visible: root.scanning
                            theme: root.theme
                            text: "Scanning"
                            sizeRole: "caption"
                            role: "secondary"
                        }

                        Ui.ShellPlainAction {
                            visible: root.scanning
                            theme: root.theme
                            label: "Stop"
                            accessibleName: "Stop scanning for Bluetooth devices"
                            onActivated: root.service.stopScan()
                        }

                        Ui.ShellPlainAction {
                            visible: !root.scanning
                            theme: root.theme
                            label: "Scan"
                            iconName: "refresh"
                            interactive: root.powered
                            accessibleName: "Scan for Bluetooth devices"
                            onActivated: root.service.scan()
                        }
                    }

                    ListView {
                        id: nearbyList
                        objectName: "bluetooth-nearby-list"

                        Layout.fillWidth: true
                        implicitHeight: Math.min(5, count) * root.theme.metrics.rowHeight
                        visible: root.nearbyRows.length > 0
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: contentHeight > height
                        currentIndex: -1
                        reuseItems: true
                        cacheBuffer: 0
                        model: ScriptModel {
                            values: Object.keys(root.nearbyByKey)
                        }

                        Controls.ScrollBar.vertical: Ui.ShellScrollBar {
                            theme: root.theme
                        }

                        delegate: DeviceRow {
                            required property string modelData
                            readonly property var device: root.nearbyByKey[modelData] || null
                            readonly property string status: device ? root.service.statusFor(
                                                                          device) : ""
                            readonly property string failure: device ? root.service.failureFor(
                                                                           device) : ""

                            width: nearbyList.width
                            height: root.theme.metrics.rowHeight
                            theme: root.theme
                            reducedMotion: root.reducedMotion
                            iconName: root.deviceIcon(device)
                            label: device ? root.service.deviceName(device) : ""
                            working: root.transitional(status)
                            tip: failure !== "" ? "Failed" : "Pair"
                            tipRole: failure !== "" ? "danger" : "secondary"
                            interactive: root.idle && device !== null
                            accessibleName: "Pair " + label + (failure !== ""
                                                               ? ", last attempt failed" : "")
                            onActivated: root.runAction(device, "pair")
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 11
                        Layout.rightMargin: 11
                        Layout.topMargin: 10
                        Layout.bottomMargin: 11
                        visible: root.nearbyRows.length === 0 && (root.scanning
                                                                  || root.scanFinished)
                        spacing: 12

                        Ui.ShellIcon {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 2
                            theme: root.theme
                            name: "bluetooth"
                            role: "secondary"
                            pixelSize: 18
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.scanning ? "Looking for devices" : "Nothing nearby"
                                sizeRole: "label"
                            }

                            Ui.ShellText {
                                Layout.fillWidth: true
                                theme: root.theme
                                text: root.scanning ? "Make sure the device is in pairing mode." :
                                                      "Put the device in pairing mode and scan again."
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
                    visible: ["device", "forget", "working", "failed"].indexOf(root.companionState)
                    !== -1
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Ui.ShellIcon {
                            theme: root.theme
                            name: root.companionState === "failed" ? "warning" : root.deviceIcon(
                                                                         root.stageTarget)
                            role: root.companionState === "failed" ? "warning" : "primary"
                            pixelSize: 19
                        }

                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: root.stageTitle()
                            sizeRole: "label"
                            font.pixelSize: root.theme.typography.baseSize + 1
                            elide: Text.ElideRight
                        }

                        Ui.ShellActivitySweep {
                            visible: root.companionState === "working"
                            theme: root.theme
                            reducedMotion: root.reducedMotion
                        }

                        Ui.ShellText {
                            visible: root.companionState === "device"
                            theme: root.theme
                            text: root.stageTarget && root.stageTarget.connected ? "Connected" :
                                                                                   "Paired"
                            sizeRole: "caption"
                            role: "secondary"
                        }
                    }

                    Ui.ShellText {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        visible: text !== ""
                        theme: root.theme
                        text: root.stageMessage()
                        sizeRole: "caption"
                        role: "secondary"
                        wrapMode: Text.Wrap
                    }

                    Ui.ShellText {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        visible: root.companionState === "failed" && !root.failedWhileConnected
                        theme: root.theme
                        text: root.stageFailure
                        sizeRole: "caption"
                        role: "muted"
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 13
                        visible: root.companionState !== "working"
                        spacing: 8

                        Ui.ShellChoiceButton {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            theme: root.theme
                            label: root.companionState === "device" ? "Forget…" :
                                                                      root.companionState
                                                                      === "forget" ? "Cancel" :
                                                                                     root.failedWhileConnected
                                                                                     ? "Done" :
                                                                                       "Back"
                            interactive: root.companionState !== "device" || root.idle
                            accessibleName: root.companionState === "device" && root.stageTarget
                                            ? "Forget " + root.service.deviceName(root.stageTarget) :
                                              label
                            onActivated: root.secondaryChoice()
                        }

                        Ui.ShellChoiceButton {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            visible: !root.failedWhileConnected
                            theme: root.theme
                            primary: root.companionState !== "forget"
                            destructive: root.companionState === "forget"
                            label: root.primaryLabel()
                            iconName: root.companionState === "failed" ? "refresh" : ""
                            interactive: root.idle
                            accessibleName: root.stageTarget ? root.primaryLabel() + ", "
                                                               + root.service.deviceName(
                                                                   root.stageTarget) : label
                            onActivated: root.primaryChoice()
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 19
                    visible: root.companionState === "unavailable"
                    spacing: 12

                    Ui.ShellIcon {
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 2
                        theme: root.theme
                        name: "warning"
                        role: "warning"
                        pixelSize: 18
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: "Check the adapter"
                            sizeRole: "label"
                        }

                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: "Reconnect the adapter or turn it on in your system settings."
                            sizeRole: "caption"
                            role: "secondary"
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }
    }

    function indexDevices(rows) {
        const byKey = {}
        if (!service)
            return byKey
        for (const device of rows) {
            const key = service.deviceId(device)
            if (key !== "" && byKey[key] === undefined)
                byKey[key] = device
        }
        return byKey
    }

    function hasName(device) {
        if (!device)
            return false
        if (String(device.deviceName || "") !== "")
            return true
        const name = String(device.name || "").replace(/[-:]/g, "").toLowerCase()
        return name !== "" && name !== String(device.address || "").replace(/[-:]/g, "").toLowerCase(
                    )
    }

    function namedFirst(rows) {
        return rows.filter(hasName).concat(rows.filter(function (device) {
            return !hasName(device)
        }))
    }

    function deviceIcon(device) {
        if (!device || !service)
            return "bluetooth"
        return Ui.DeviceIcons.bluetooth(service.deviceName(device), String(device.icon || ""))
    }

    function deviceKind(device) {
        const kinds = {
            "audio-headset": "Headset",
            "audio-headphones": "Headphones",
            "audio-card": "Speaker",
            "input-mouse": "Mouse",
            "input-keyboard": "Keyboard",
            "input-gaming": "Game controller",
            "input-tablet": "Tablet",
            "phone": "Phone",
            "computer": "Computer",
            "video-display": "Display"
        }
        return device ? kinds[String(device.icon || "")] || "" : ""
    }

    function batteryPercent(device) {
        if (!device || !device.batteryAvailable)
            return -1
        return Math.max(0, Math.min(100, Math.round(Number(device.battery || 0) * 100)))
    }

    function transitional(status) {
        return ["pairing", "connecting", "disconnecting", "forgetting", "selecting audio"].indexOf(
                    status) !== -1
    }

    function statusText(status) {
        switch (status) {
        case "pairing":
            return "Pairing…"
        case "connecting":
            return "Connecting…"
        case "disconnecting":
            return "Disconnecting…"
        case "forgetting":
            return "Forgetting…"
        case "selecting audio":
            return "Switching sound output…"
        default:
            return ""
        }
    }

    function heroTitle() {
        return heroState === "unavailable" ? "Bluetooth unavailable" : "Bluetooth"
    }

    function heroDetail() {
        switch (heroState) {
        case "unavailable":
            return "No adapter detected"
        case "changing":
            return adapterState === BluetoothAdapterState.Disabling ? "Turning off…" : "Turning on…"
        case "blocked":
            return "Radio blocked"
        case "off":
            return "Off"
        default:
            return connectedRows.length > 0 ? connectedRows.length + " connected" :
                                              "No devices connected"
        }
    }

    function offMessage() {
        if (heroState === "blocked")
            return "Unblock the Bluetooth radio to turn it on."
        return pairedRows.length > 0 ? "Turn on Bluetooth to reconnect paired devices." :
                                       "Turn on Bluetooth to pair a device."
    }

    function stageTitle() {
        const device = stageTarget
        if (!device || !service)
            return ""
        const name = service.deviceName(device)
        if (companionState !== "failed" || failedWhileConnected)
            return name
        return "Couldn’t " + (stageAction === "" ? "connect" : stageAction) + " " + name
    }

    function stageMessage() {
        const device = stageTarget
        if (!device || !service)
            return ""
        switch (companionState) {
        case "device":
            return deviceSummary(device)
        case "forget":
            return "You’ll need to pair this device again to use it."
        case "working":
            return service.statusFor(device) === "pairing"
                    ? "Pairing… Keep the device in pairing mode." : statusText(service.statusFor(
                                                                                   device))
        case "failed":
            if (failedWhileConnected)
                return stageFailure
            return stageAction === "pair" ? "Make sure it’s still in pairing mode." : stageAction
                                            === "connect" ? "Make sure it’s on and in range." :
                                                            "Try again, or use Bluetooth settings."
        default:
            return ""
        }
    }

    function deviceSummary(device) {
        const percent = batteryPercent(device)
        return [deviceKind(device), percent >= 0 ? percent + "% battery" : ""].filter(function (
            part) {
            return part !== ""
        }).join(" · ")
    }

    function primaryLabel() {
        switch (companionState) {
        case "device":
            return stageTarget && stageTarget.connected ? "Disconnect" : "Connect"
        case "forget":
            return "Forget device"
        case "failed":
            return "Try again"
        default:
            return ""
        }
    }

    function primaryChoice() {
        const device = stageTarget
        switch (companionState) {
        case "device":
            return runAction(device, device.connected ? "disconnect" : "connect")
        case "forget":
            return runAction(device, "forget")
        case "failed":
            return runAction(device, stageAction)
        default:
            return "ignored"
        }
    }

    function secondaryChoice() {
        switch (companionState) {
        case "device":
            confirmForget = true
            break
        case "forget":
            confirmForget = false
            break
        default:
            stageDevice = null
            stageAction = ""
        }
    }

    function toggleDrawer(device) {
        stageDevice = null
        stageAction = ""
        confirmForget = false
        drawerDevice = device && drawerDevice !== device ? device : null
    }

    function runAction(device, action) {
        if (!device || !idle)
            return "busy"
        drawerDevice = null
        confirmForget = false
        stageDevice = device
        stageAction = action
        const result = action === "disconnect" ? service.disconnectDevice(device) : action
                                                 === "forget" ? service.forgetDevice(device) :
                                                                service.connectDevice(device)
        if (result === "busy" || result === "unavailable") {
            stageDevice = null
            stageAction = ""
        } else {
            settleStage()
        }
        return result
    }

    function settleStage() {
        if (!stageDevice || !service || service.operation !== "idle")
            return
        if (service.failureFor(stageDevice) === "") {
            stageDevice = null
            stageAction = ""
        }
    }

    function resetStage() {
        drawerDevice = null
        confirmForget = false
        stageDevice = null
        stageAction = ""
    }

    function openManager() {
        return service ? service.openManager() : "unavailable"
    }

    function open(payloadJson) {
        root.scanFinished = false
        root.opened = true
    }

    function close() {
        if (service && service.scanning)
            service.stopScan()
        resetStage()
        root.scanFinished = false
        root.opened = false
    }
}
