pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "Usage.js" as Usage

Item {
    id: root

    readonly property bool hostedPanel: true
    required property var context
    required property var service
    required property var screen
    required property string outputId

    readonly property var theme: context.theme
    readonly property bool reducedMotion: Boolean(context.settings && context.settings.values
                                                  && context.settings.values.reducedMotion)
    readonly property bool available: Boolean(service && service.available)
    readonly property var accounts: service && service.accounts ? service.accounts : []
    readonly property bool refreshing: Boolean(service && service.refreshing)
    readonly property string lastError: service ? String(service.lastError || "") : ""
    readonly property var header: Usage.headerState(accounts, refreshing, lastError, service
                                                    ? String(service.updatedAt || "") : "", nowMs)
    readonly property real sideInset: theme.metrics.spaceUnit * 4 + 2
    readonly property string compactState: !available ? "unavailable" : accounts.length === 0 &&
                                                        !refreshing && lastError === "" ? "empty" :
                                                                                          accounts.length
                                                                                          === 0 && refreshing
                                                                                          ? "loading" :
                                                                                            ""
    readonly property real meterTextSize: theme.typography.captionSize - 0.5
    readonly property var meterColumns: Usage.meterColumns(accounts, nowMs, function (text) {
        return nameMetrics.advanceWidth(text)
    }, function (text) {
        return resetMetrics.advanceWidth(text)
    })
    property bool opened: false
    property double nowMs: Date.now()

    implicitWidth: theme.metrics.panelWidth
    implicitHeight: plates.implicitHeight
    visible: false

    function open(payloadJson) {
        root.opened = true
        root.nowMs = Date.now()
        service.refresh(false)
    }

    function close() {
        root.opened = false
    }

    FontMetrics {
        id: nameMetrics

        font.family: root.theme.typography.bodyFamily
        font.pixelSize: root.meterTextSize
        font.weight: root.theme.typography.weightRegular
        font.letterSpacing: root.theme.typography.letterSpacing ?? 0
    }

    FontMetrics {
        id: resetMetrics

        font.family: root.theme.typography.bodyFamily
        font.pixelSize: root.meterTextSize
        font.weight: root.theme.typography.weightRegular
        font.letterSpacing: Usage.resetLetterSpacing
    }

    Timer {
        interval: 30000
        repeat: true
        running: root.opened
        onTriggered: root.nowMs = Date.now()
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
        spacing: 10

        Ui.ShellPlate {
            id: mainPlate

            objectName: "agent-usage-plate"
            width: plates.width
            height: mainColumn.implicitHeight
            theme: root.theme

            ColumnLayout {
                id: mainColumn

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    leftMargin: root.sideInset
                    rightMargin: root.sideInset
                }
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 9
                    Layout.preferredHeight: refreshButton.implicitHeight
                    spacing: 8

                    Ui.ShellText {
                        Layout.fillWidth: true
                        theme: root.theme
                        text: "Agent usage"
                        font.pixelSize: root.theme.typography.baseSize + 1
                        font.weight: Usage.strongWeight(root.theme.typography)
                        font.letterSpacing: -0.26
                        elide: Text.ElideRight
                    }

                    Ui.ShellActivitySweep {
                        visible: root.header.kind === "refreshing"
                        theme: root.theme
                        reducedMotion: root.reducedMotion
                    }

                    Ui.ShellText {
                        objectName: "agent-usage-header-status"
                        visible: text !== ""
                        theme: root.theme
                        text: root.header.text
                        sizeRole: "caption"
                        role: root.header.kind === "error" ? "danger" : "secondary"
                    }

                    UsageIconButton {
                        id: refreshButton

                        objectName: "agent-usage-refresh"
                        Layout.rightMargin: -8
                        theme: root.theme
                        iconName: "refresh"
                        iconSize: 15
                        interactive: root.available
                        busy: root.refreshing
                        accessibleName: "Refresh agent usage"
                        onActivated: root.service.refresh(true)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    visible: root.lastError !== ""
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
                        text: root.lastError
                        sizeRole: "caption"
                        role: "danger"
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                    }
                }

                RowLayout {
                    objectName: "agent-usage-compact-state"
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    Layout.bottomMargin: 2
                    visible: root.compactState !== ""
                    spacing: 12

                    Ui.ShellIcon {
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 2
                        theme: root.theme
                        name: "agent"
                        role: root.compactState === "unavailable" ? "danger" : "secondary"
                        pixelSize: 18
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: root.compactState === "unavailable" ? "Usage helper unavailable" :
                                                                        root.compactState
                                                                        === "loading"
                                                                        ? "Checking accounts" :
                                                                          "No accounts found"
                            sizeRole: "label"
                        }

                        Ui.ShellText {
                            Layout.fillWidth: true
                            theme: root.theme
                            text: root.compactState === "unavailable"
                                  ? "The fixed Stillsuit usage collector is not configured." :
                                    root.compactState === "loading"
                                    ? "Reading Codex, Claude Code and agy limits." :
                                      "Sign in with Codex, Claude Code or agy, or add a configured account."
                            sizeRole: "caption"
                            role: "secondary"
                            wrapMode: Text.Wrap
                        }
                    }
                }

                Ui.ShellScrollArea {
                    id: accountScroll

                    objectName: "agent-usage-accounts"
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    visible: root.available && root.accounts.length > 0
                    theme: root.theme
                    maximumHeight: Math.max(240, (root.screen && root.screen.height ? root.screen.height :
                                                                                      900) - 220)
                    contentHeight: accountList.implicitHeight

                    ColumnLayout {
                        id: accountList

                        width: accountScroll.width
                        spacing: 0

                        Repeater {
                            model: root.accounts

                            ProviderBlock {
                                required property var modelData
                                required property int index

                                Layout.fillWidth: true
                                theme: root.theme
                                account: modelData || ({})
                                first: index === 0
                                last: index === root.accounts.length - 1
                                nowMs: root.nowMs
                                refreshing: root.refreshing
                                reducedMotion: root.reducedMotion
                                retryBusy: root.refreshing
                                nameWidth: root.meterColumns.name
                                resetWidth: root.meterColumns.reset
                                onRetryRequested: root.service.refresh(true)
                            }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    implicitHeight: 14
                }
            }
        }
    }
}
