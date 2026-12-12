pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "Sound.js" as Sound

Item {
    id: root

    readonly property bool hostedPanel: true
    required property var context
    required property var service
    required property var screen
    required property string outputId
    readonly property var theme: context.theme
    readonly property var media: service ? service.media : null
    readonly property real artSize: theme.metrics.spaceUnit * 12
    readonly property real artPixelRatio: root.screen && root.screen.devicePixelRatio > 0
                                          ? root.screen.devicePixelRatio : 1
    readonly property real plateGap: theme.metrics.spaceUnit * 2 + 2
    readonly property real rowInset: theme.metrics.panelPadding + theme.metrics.spaceUnit
    readonly property real listInset: theme.metrics.spaceUnit * 2 + 1
    readonly property bool audioReady: Boolean(service && service.available)
    readonly property bool micReady: Boolean(service && service.microphoneAvailable)
    readonly property var activeOutput: _activeOutput()
    readonly property string companionMode: _companionMode()
    readonly property bool tracksPosition: opened && companionMode === "media"
    property bool opened: false
    property string drawer: ""
    property var positionTrackedMedia: null

    implicitWidth: theme.metrics.panelWidth
    implicitHeight: plates.implicitHeight
    visible: false

    onTracksPositionChanged: _syncPositionTracking()
    onMediaChanged: _syncPositionTracking()
    Component.onDestruction: {
        if (positionTrackedMedia)
            positionTrackedMedia.releasePositionTracking()
    }

    MouseArea {
        anchors.fill: parent
        onClicked: function (mouse) {
            mouse.accepted = true
        }
    }

    Column {
        id: plates

        width: parent.width
        spacing: root.plateGap

        Ui.ShellPlate {
            id: mainPlate

            objectName: "audio-main-plate"
            theme: root.theme
            width: plates.width
            height: mainColumn.implicitHeight

            ColumnLayout {
                id: mainColumn

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                }
                spacing: 0

                Ui.ShellAction {
                    id: route

                    objectName: "audio-output-route"
                    readonly property bool open: root.drawer === "outputs"

                    Layout.fillWidth: true
                    Layout.leftMargin: 7
                    Layout.rightMargin: 7
                    Layout.topMargin: 7
                    Layout.bottomMargin: root.theme.metrics.spaceUnit
                    Layout.preferredHeight: root.theme.metrics.spaceUnit * 15
                    interactive: root.audioReady
                    accessibleName: root.audioReady ? "Choose sound output, " + routeTitle.text :
                                                      routeTitle.text
                    Accessible.role: Accessible.Button
                    Accessible.name: effectiveAccessibleName
                    Accessible.description: routeDetail.text
                    onActivated: root.toggleDrawer("outputs")

                    Rectangle {
                        anchors.fill: parent
                        radius: root.theme.metrics.radiusLarge
                        color: root._actionFill(route, route.open)
                        border.width: route.focusVisible ? 1 : 0
                        border.color: root.theme.semantic.outline.focus
                    }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: root.theme.metrics.spaceUnit * 2 + 1
                            rightMargin: root.theme.metrics.spaceUnit * 3 + 1
                        }
                        spacing: root.theme.metrics.spaceUnit * 3

                        Item {
                            Layout.preferredWidth: root.theme.metrics.spaceUnit * 12
                            Layout.preferredHeight: root.theme.metrics.spaceUnit * 12

                            Ui.ShellIcon {
                                objectName: "audio-output-art"
                                anchors.centerIn: parent
                                theme: root.theme
                                name: root.audioReady ? Ui.DeviceIcons.audio(root._outputKey(
                                                                                 root.activeOutput),
                                                                             false) : "volume-mute"
                                pixelSize: root.theme.metrics.spaceUnit * 9
                                color: root.audioReady ? root.theme.semantic.content.primary :
                                                         root.theme.semantic.content.disabled
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            Ui.ShellText {
                                id: routeTitle

                                Layout.fillWidth: true
                                theme: root.theme
                                text: !root.audioReady ? "PipeWire unavailable" : root.activeOutput
                                                         ? String(root.activeOutput.description) :
                                                           root.service.outputName
                                sizeRole: "heading"
                                elide: Text.ElideRight
                            }

                            Ui.ShellText {
                                id: routeDetail

                                Layout.fillWidth: true
                                theme: root.theme
                                text: !root.audioReady ? "Sound controls are disabled" :
                                                         root.activeOutput
                                                         && root.activeOutput.detail ? String(
                                                                                           root.activeOutput.detail) :
                                                                                       "Default output"
                                sizeRole: "caption"
                                role: "secondary"
                                elide: Text.ElideRight
                            }
                        }

                        SoundIconButton {
                            objectName: "audio-unavailable-settings"
                            visible: !root.audioReady && Boolean(root.service)
                            theme: root.theme
                            iconName: "settings"
                            accessibleName: "Open audio settings"
                            onClicked: root.openManager()
                        }

                        Ui.ShellIcon {
                            visible: route.interactive
                            theme: root.theme
                            name: route.open ? "chevron-up" : "chevron-down"
                            pixelSize: root.theme.metrics.spaceUnit * 4
                            color: root.theme.semantic.content.secondary
                        }
                    }
                }

                SoundLevel {
                    id: outputLevel

                    objectName: "audio-output-level"
                    visible: root.audioReady
                    Layout.fillWidth: true
                    Layout.bottomMargin: root.theme.metrics.spaceUnit * 2
                    theme: root.theme
                    sidePadding: root.rowInset
                    iconName: root.service && root.service.muted ? "volume-mute" : root.service
                                                                   && root.service.volume < 0.5
                                                                   ? "volume-down" : "volume-up"
                    iconSize: root.theme.metrics.iconMedium + 1
                    value: root.service ? root.service.volume : 0
                    muted: Boolean(root.service && root.service.muted)
                    muteName: muted ? "Unmute output" : "Mute output"
                    sliderName: "Output volume"
                    onMuteToggled: root.service.toggleMuted()
                    onMoved: function (value) {
                        root.setOutputVolume(value)
                    }
                }

                Item {
                    id: micRow

                    objectName: "audio-microphone-row"
                    visible: root.audioReady
                    Layout.fillWidth: true
                    Layout.leftMargin: root.rowInset
                    Layout.rightMargin: root.rowInset
                    Layout.preferredHeight: root.theme.metrics.spaceUnit * 11 + 2

                    Rectangle {
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                        }
                        height: 1
                        color: root.theme.semantic.outline.subtle
                    }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        SoundIconButton {
                            id: micMute

                            objectName: "audio-microphone-mute"
                            Layout.leftMargin: -7
                            theme: root.theme
                            iconName: root.service && root.service.inputMuted ? "microphone-off" :
                                                                                "microphone"
                            silent: Boolean(root.micReady && root.service.inputMuted)
                            enabled: root.micReady
                            accessibleName: root.service && root.service.inputMuted
                                            ? "Unmute microphone" : "Mute microphone"
                            onClicked: root.service.toggleInputMuted()
                        }

                        Ui.ShellAction {
                            id: micChoice

                            objectName: "audio-microphone-choice"
                            readonly property bool open: root.drawer === "input"

                            Layout.fillWidth: true
                            Layout.rightMargin: -root.theme.metrics.spaceUnit
                            Layout.preferredHeight: root.theme.metrics.spaceUnit * 7 + 2
                            interactive: root.micReady
                            accessibleName: root.micReady ? "Microphone level, " + micLabel.text :
                                                            micLabel.text
                            Accessible.role: Accessible.Button
                            Accessible.name: effectiveAccessibleName
                            Accessible.description: !root.micReady ? "" : root.service.inputMuted
                                                                     ? "Muted" : Sound.percent(
                                                                           root.service.inputVolume)
                            onActivated: root.toggleDrawer("input")

                            Rectangle {
                                anchors.fill: parent
                                radius: root.theme.metrics.radiusMedium
                                color: root._actionFill(micChoice, micChoice.open)
                                border.width: micChoice.focusVisible ? 1 : 0
                                border.color: root.theme.semantic.outline.focus
                            }

                            RowLayout {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                    leftMargin: root.theme.metrics.spaceUnit
                                    rightMargin: root.theme.metrics.spaceUnit
                                }
                                spacing: root.theme.metrics.spaceUnit * 2

                                Ui.ShellText {
                                    id: micLabel

                                    Layout.fillWidth: true
                                    theme: root.theme
                                    text: root.micReady ? root.service.inputName : "No microphone"
                                    elide: Text.ElideRight
                                    color: root.micReady ? root.theme.semantic.content.primary :
                                                           root.theme.semantic.content.disabled
                                }

                                Row {
                                    id: micMeter

                                    objectName: "audio-microphone-meter"
                                    readonly property int lit: Math.round(Sound.clampUnit(
                                                                              root.service
                                                                              ? root.service.inputVolume :
                                                                                0) * 15)

                                    visible: root.micReady && !root.service.inputMuted
                                    spacing: root.theme.metrics.spaceUnit / 2 + 0.5

                                    Repeater {
                                        model: 15

                                        Rectangle {
                                            required property int index

                                            anchors.verticalCenter: parent.verticalCenter
                                            width: root.theme.metrics.spaceUnit - 0.5
                                            height: width
                                            radius: width / 2
                                            color: index < micMeter.lit
                                                   ? root.theme.semantic.content.primary :
                                                     root.theme.semantic.outline.default
                                        }
                                    }
                                }

                                Ui.ShellText {
                                    objectName: "audio-microphone-reading"
                                    visible: root.micReady && root.service.inputMuted
                                    theme: root.theme
                                    text: "Muted"
                                    sizeRole: "caption"
                                    font.weight: root.theme.typography.weightMedium
                                    color: root.theme.semantic.status.danger
                                }

                                Ui.ShellIcon {
                                    objectName: "audio-microphone-caret"
                                    visible: micChoice.interactive
                                    theme: root.theme
                                    name: micChoice.open ? "chevron-up" : "chevron-down"
                                    pixelSize: root.theme.metrics.iconSmall - 1
                                    color: root.theme.semantic.content.muted
                                }
                            }
                        }
                    }
                }

                Ui.ShellText {
                    objectName: "audio-error"
                    visible: Boolean(root.service && root.service.errorMessage !== "")
                    Layout.fillWidth: true
                    Layout.leftMargin: root.rowInset
                    Layout.rightMargin: root.rowInset
                    Layout.topMargin: root.audioReady ? 0 : root.theme.metrics.spaceUnit
                    Layout.bottomMargin: root.theme.metrics.spaceUnit * 3
                    theme: root.theme
                    text: root.service ? root.service.errorMessage : ""
                    sizeRole: "caption"
                    color: root.theme.semantic.status.danger
                    wrapMode: Text.Wrap
                }
            }
        }

        Ui.ShellPlate {
            id: companionPlate

            objectName: "audio-companion-plate"
            visible: root.companionMode !== ""
            companion: true
            theme: root.theme
            width: plates.width
            height: companionColumn.implicitHeight

            Column {
                id: companionColumn

                width: parent.width

                ColumnLayout {
                    id: outputChoices

                    objectName: "audio-output-choices"
                    visible: root.companionMode === "outputs"
                    width: parent.width
                    spacing: 0

                    SoundListHead {
                        Layout.fillWidth: true
                        Layout.topMargin: root.listInset
                        Layout.leftMargin: root.listInset
                        Layout.rightMargin: root.listInset
                        theme: root.theme
                        text: "Play sound through"
                        showSettings: true
                        onSettingsRequested: root.openManager()
                    }

                    Ui.ShellScrollArea {
                        id: outputList

                        Layout.fillWidth: true
                        Layout.leftMargin: root.listInset
                        Layout.rightMargin: root.listInset
                        Layout.bottomMargin: root.listInset
                        theme: root.theme
                        maximumHeight: (root.theme.metrics.spaceUnit * 10 - 1) * 6
                        contentHeight: outputColumn.implicitHeight

                        Column {
                            id: outputColumn

                            width: outputList.width

                            Repeater {
                                model: root.service ? root.service.outputs : []

                                SoundChoiceItem {
                                    required property var modelData

                                    width: outputColumn.width
                                    theme: root.theme
                                    iconName: Ui.DeviceIcons.audio(root._outputKey(modelData),
                                                                   false)
                                    label: String(modelData.description)
                                    tip: modelData.detail ? String(modelData.detail) : ""
                                    picked: Boolean(modelData.active)
                                    enabled: Boolean(root.service && !root.service.outputActionBusy)
                                    accessibleName: "Use " + modelData.description
                                                    + " for audio output"
                                    onClicked: root.chooseOutput(modelData.name)
                                }
                            }

                            Ui.ShellText {
                                visible: Boolean(root.service && root.service.outputs.length === 0)
                                width: outputColumn.width
                                height: root.theme.metrics.spaceUnit * 10 - 1
                                leftPadding: root.theme.metrics.spaceUnit * 3 - 1
                                verticalAlignment: Text.AlignVCenter
                                theme: root.theme
                                text: root.service && root.service.outputRefreshBusy
                                      ? "Looking for outputs" : "No outputs found"
                                role: "secondary"
                            }
                        }
                    }
                }

                ColumnLayout {
                    id: inputChoices

                    objectName: "audio-input-choices"
                    visible: root.companionMode === "input"
                    width: parent.width
                    spacing: 0

                    SoundListHead {
                        Layout.fillWidth: true
                        Layout.topMargin: root.listInset
                        Layout.leftMargin: root.listInset
                        Layout.rightMargin: root.listInset
                        theme: root.theme
                        text: "Microphone"
                        showSettings: true
                        onSettingsRequested: root.openManager()
                    }

                    SoundChoiceItem {
                        Layout.fillWidth: true
                        Layout.leftMargin: root.listInset
                        Layout.rightMargin: root.listInset
                        theme: root.theme
                        interactive: false
                        iconName: Ui.DeviceIcons.audio(root.service ? root.service.inputName : "",
                                                       true)

                        label: root.service ? root.service.inputName : ""
                        picked: true
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        Layout.topMargin: root.theme.metrics.spaceUnit
                        Layout.bottomMargin: root.theme.metrics.spaceUnit
                        Layout.leftMargin: root.listInset + root.theme.metrics.spaceUnit * 3 - 1
                        Layout.rightMargin: root.listInset + root.theme.metrics.spaceUnit * 3 - 1
                        color: root.theme.semantic.outline.subtle
                    }

                    SoundListHead {
                        Layout.fillWidth: true
                        Layout.leftMargin: root.listInset
                        Layout.rightMargin: root.listInset
                        theme: root.theme
                        text: "Input level"
                    }

                    SoundLevel {
                        id: inputLevel

                        objectName: "audio-input-level"
                        Layout.fillWidth: true
                        Layout.leftMargin: root.listInset
                        Layout.rightMargin: root.listInset
                        Layout.bottomMargin: root.listInset
                        theme: root.theme
                        sidePadding: root.theme.metrics.spaceUnit * 3 - 1
                        iconName: muted ? "microphone-off" : "microphone"
                        value: root.service ? root.service.inputVolume : 0
                        muted: Boolean(root.service && root.service.inputMuted)
                        enabled: root.micReady
                        muteName: muted ? "Unmute microphone" : "Mute microphone"
                        sliderName: "Microphone level"
                        onMuteToggled: root.service.toggleInputMuted()
                        onMoved: function (value) {
                            root.service.setInputVolume(value)
                        }
                    }
                }

                ColumnLayout {
                    id: playerChoices

                    objectName: "audio-player-choices"
                    visible: root.companionMode === "players"
                    width: parent.width
                    spacing: 0

                    SoundListHead {
                        Layout.fillWidth: true
                        Layout.topMargin: root.listInset
                        Layout.leftMargin: root.listInset
                        Layout.rightMargin: root.listInset
                        theme: root.theme
                        text: "Media player"
                    }

                    Repeater {
                        model: root.media ? root.media.playerSummaries : []

                        SoundChoiceItem {
                            required property var modelData
                            required property int index

                            Layout.fillWidth: true
                            Layout.leftMargin: root.listInset
                            Layout.rightMargin: root.listInset
                            Layout.bottomMargin: index === root.media.playerSummaries.length - 1
                                                 ? root.listInset : 0
                            theme: root.theme
                            iconName: modelData.playing ? "play" : "audio"
                            label: String(modelData.name)
                            tip: modelData.playing ? "Playing" : ""
                            picked: Boolean(modelData.selected)
                            accessibleName: "Show " + modelData.name
                            onClicked: root.choosePlayer(modelData.id)
                        }
                    }
                }

                MediaPlate {
                    id: mediaPlate

                    objectName: "audio-media-plate"
                    visible: root.companionMode === "media"
                    width: parent.width
                    theme: root.theme
                    media: root.media
                    loadArt: root.opened
                    coverSize: root.artSize
                    pixelRatio: root.artPixelRatio
                    onPlayersRequested: root.toggleDrawer("players")
                }

                RowLayout {
                    objectName: "audio-media-error"
                    visible: root.companionMode === "media-error"
                    width: parent.width
                    height: implicitHeight + root.theme.metrics.panelPadding * 2
                    spacing: root.theme.metrics.spaceUnit * 3

                    Ui.ShellIcon {
                        Layout.leftMargin: root.theme.metrics.panelPadding + 1
                        theme: root.theme
                        name: "warning"
                        pixelSize: root.theme.metrics.iconMedium
                        color: root.theme.semantic.status.danger
                    }

                    Ui.ShellText {
                        Layout.fillWidth: true
                        Layout.rightMargin: root.theme.metrics.panelPadding + 1
                        theme: root.theme
                        text: "Media controls unavailable"
                        role: "secondary"
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    function open(payloadJson) {
        opened = true
        if (service)
            service.refreshOutputs()
    }

    function close() {
        opened = false
        drawer = ""
    }

    function openManager() {
        return service ? service.openManager() : "unavailable"
    }

    function toggleDrawer(name) {
        drawer = drawer === name ? "" : name
    }

    function chooseOutput(name) {
        drawer = ""
        return service ? service.selectOutput(name) : "unavailable"
    }

    function choosePlayer(id) {
        drawer = ""
        return media ? media.selectPlayer(id) : "unavailable"
    }

    function setOutputVolume(value) {
        if (!service)
            return "unavailable"
        if (service.muted && value > 0)
            service.toggleMuted()
        return service.setVolume(value)
    }

    function _companionMode() {
        if (drawer === "outputs" && audioReady)
            return "outputs"
        if (drawer === "input" && micReady)
            return "input"
        if (drawer === "players" && mediaPlate.choosesPlayer)
            return "players"
        if (media && media.state === "ready")
            return "media"
        if (media && media.state === "error")
            return "media-error"
        return ""
    }

    function _actionFill(action, open) {
        var ink = theme.semantic.content.primary
        if (action.pressed && action.canActivate)
            return Sound.tint(ink, Sound.pressedAlpha)
        if (action.hovered && action.canActivate)
            return Sound.tint(ink, Sound.hoverAlpha)
        return open ? Sound.tint(ink, Sound.openAlpha) : "transparent"
    }

    function _activeOutput() {
        var list = service ? service.outputs : []
        for (var index = 0; index < list.length; index++)
            if (list[index] && list[index].active)
                return list[index]
        return null
    }

    function _outputKey(output) {
        if (!output)
            return service ? service.outputName : ""
        return String(output.iconKey || [output.name, output.description].join(" "))
    }

    function _syncPositionTracking() {
        var next = tracksPosition ? media : null
        if (next === positionTrackedMedia)
            return
        if (positionTrackedMedia)
            positionTrackedMedia.releasePositionTracking()
        positionTrackedMedia = next
        if (next)
            next.acquirePositionTracking()
    }
}
