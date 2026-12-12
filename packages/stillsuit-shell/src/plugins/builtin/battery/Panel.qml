pragma ComponentBehavior: Bound

import QtQuick
import "../../../ui" as Ui
import "Power.js" as Power

Item {
    id: root

    readonly property bool hostedPanel: true
    required property var context
    required property var screen
    required property var service
    required property string outputId
    readonly property var theme: context.theme
    readonly property var power: context.services.get("stillsuit.power")
    readonly property bool batteryReady: Boolean(service && service.available)
    readonly property bool powerReady: Boolean(power && power.available)
    readonly property var profiles: power && power.profiles ? power.profiles : []
    readonly property int percentage: batteryReady ? Power.clampPercent(service.percentage) : 0
    readonly property string tone: Power.tone(service)
    readonly property color ink: Power.inkColor(theme, tone)
    readonly property string displayIconName: Power.statusIcon(service)
    readonly property string statusText: Power.statusText(service)
    readonly property string estimateText: Power.estimateText(service)
    readonly property real plateGap: theme.metrics.spaceUnit * 2 + 2
    readonly property real energyInset: theme.metrics.spaceUnit * 5
    readonly property real modesInset: theme.metrics.spaceUnit + 1
    readonly property bool reducedMotion: Boolean(context.settings && context.settings.values
                                                  && context.settings.values.reducedMotion === true)
    readonly property alias sky: sky
    readonly property alias meter: meter
    readonly property alias modes: modeRepeater
    property bool opened: false

    implicitWidth: theme.metrics.panelWidth
    implicitHeight: plates.implicitHeight
    visible: false

    function open(payloadJson) {
        opened = true
        if (power)
            power.refresh()
    }

    function close() {
        opened = false
    }

    function focusProfile(index) {
        var item = modeRepeater.itemAt(index) as ProfileButton
        if (item && item.canActivate)
            item.forceActiveFocus(Qt.TabFocusReason)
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
            id: energyPlate

            objectName: "battery-energy-plate"
            theme: root.theme
            width: plates.width
            height: root.batteryReady ? energy.height : emptyState.implicitHeight

            Item {
                id: energy

                visible: root.batteryReady
                width: parent.width
                height: root.energyInset * 2 + topArea.height + meter.anchors.topMargin
                        + meter.height

                Item {
                    id: topArea

                    x: root.energyInset + 1
                    y: root.energyInset
                    width: parent.width - x * 2
                    height: Math.max(95, readout.implicitHeight)
                }

                BatterySky {
                    id: sky

                    objectName: "battery-sky"
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: topArea.verticalCenter
                    width: Math.min(parent.width * 0.54, 195)
                    height: implicitHeight
                    theme: root.theme
                    percentage: root.percentage
                    tone: root.tone
                    animated: root.opened && root.tone === "charging" && !root.reducedMotion
                }

                Column {
                    id: readout

                    anchors.left: topArea.left
                    anchors.verticalCenter: topArea.verticalCenter
                    width: topArea.width

                    Row {
                        spacing: root.theme.metrics.spaceUnit * 2

                        Ui.ShellIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            theme: root.theme
                            name: root.displayIconName
                            pixelSize: 15
                            color: root.ink
                        }

                        Ui.ShellText {
                            objectName: "battery-status"
                            anchors.verticalCenter: parent.verticalCenter
                            theme: root.theme
                            text: root.statusText
                            color: root.ink
                            font.pixelSize: root.theme.typography.captionSize
                            font.weight: root.theme.typography.weightMedium
                        }
                    }

                    Item {
                        width: 1
                        height: 9
                    }

                    Row {
                        Accessible.role: Accessible.StaticText
                        Accessible.name: root.percentage + " percent"

                        Ui.ShellText {
                            id: figure

                            objectName: "battery-percentage"
                            theme: root.theme
                            text: String(root.percentage)
                            color: root.ink
                            font.pixelSize: 41
                            font.letterSpacing: -2.25
                            font.weight: Math.round((root.theme.typography.weightRegular
                                                     + root.theme.typography.weightMedium) / 2)
                            font.features: ({
                                                "tnum": 1
                                            })
                            lineHeight: 1.05
                        }

                        Ui.ShellText {
                            anchors.baseline: figure.baseline
                            leftPadding: 2
                            theme: root.theme
                            text: "%"
                            color: root.ink
                            font.pixelSize: 25
                            font.letterSpacing: -1.2
                            font.weight: root.theme.typography.weightRegular - 10
                        }
                    }

                    Item {
                        width: 1
                        height: 5
                    }

                    Ui.ShellText {
                        objectName: "battery-estimate"
                        visible: text !== ""
                        width: Math.min(implicitWidth, topArea.width * 0.58)
                        theme: root.theme
                        text: root.estimateText
                        elide: Text.ElideRight
                        role: "secondary"
                        font.pixelSize: root.theme.typography.captionSize
                        font.features: ({
                                            "tnum": 1
                                        })
                    }
                }

                ChargeBar {
                    id: meter

                    objectName: "battery-charge-bar"
                    anchors.top: topArea.bottom
                    anchors.topMargin: 12
                    anchors.left: topArea.left
                    width: topArea.width
                    height: implicitHeight
                    theme: root.theme
                    percentage: root.percentage
                    fillColor: root.tone === "calm" ? root.theme.semantic.status.warning : root.ink
                }
            }

            Ui.ShellStateView {
                id: emptyState

                objectName: "battery-empty"
                visible: !root.batteryReady
                width: parent.width
                height: implicitHeight
                theme: root.theme
                mode: "empty"
                iconName: "battery"
                title: "No battery found"
                message: "UPower did not report a present battery."
            }
        }

        Ui.ShellPlate {
            id: modesPlate

            objectName: "battery-modes-plate"
            theme: root.theme
            companion: true
            width: plates.width
            height: modesColumn.implicitHeight + root.modesInset * 2

            Column {
                id: modesColumn

                x: root.modesInset
                y: root.modesInset
                width: parent.width - root.modesInset * 2
                spacing: root.modesInset

                Row {
                    id: modeRow

                    objectName: "battery-modes"
                    visible: root.profiles.length > 0
                    width: parent.width
                    spacing: 3
                    Accessible.role: Accessible.Grouping
                    Accessible.name: "Power profile"

                    Repeater {
                        id: modeRepeater

                        model: root.profiles

                        ProfileButton {
                            required property string modelData
                            required property int index

                            width: (modeRow.width - modeRow.spacing * (root.profiles.length - 1))
                                   / Math.max(1, root.profiles.length)
                            theme: root.theme
                            profile: modelData
                            cornerRadius: Math.max(root.theme.metrics.radiusSmall,
                                                   root.theme.metrics.radiusLarge - root.modesInset)
                            active: root.power && root.power.displayProfile === modelData
                            busy: Boolean(root.power && root.power.busy
                                          && root.power.pendingProfile === modelData)
                            enabled: root.powerReady
                            interactive: root.powerReady && !root.power.busy
                            onActivated: root.power.setProfile(modelData)
                            onMoveRequested: function (step) {
                                root.focusProfile(Power.neighbourProfile(root.profiles, modelData,
                                                                         step))
                            }
                        }
                    }
                }

                Ui.ShellText {
                    objectName: "battery-modes-unavailable"
                    visible: root.profiles.length === 0
                    width: parent.width
                    leftPadding: root.theme.metrics.spaceUnit * 3
                    rightPadding: leftPadding
                    topPadding: root.theme.metrics.spaceUnit * 2
                    bottomPadding: topPadding
                    theme: root.theme
                    text: "Power profiles unavailable"
                    sizeRole: "caption"
                    role: "muted"
                    elide: Text.ElideRight
                }

                Ui.ShellStatus {
                    objectName: "battery-profile-error"
                    visible: root.power && root.power.errorMessage !== ""
                    width: parent.width
                    theme: root.theme
                    status: "danger"
                    label: root.power ? root.power.errorMessage : ""
                    accessibleName: label
                }
            }
        }
    }
}
