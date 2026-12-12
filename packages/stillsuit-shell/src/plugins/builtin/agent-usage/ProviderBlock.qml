pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui
import "Usage.js" as Usage

ColumnLayout {
    id: root

    objectName: "agent-usage-account"

    required property var theme
    required property var account
    property bool first: false
    property bool last: false
    property double nowMs: Date.now()
    property bool refreshing: false
    property bool reducedMotion: false
    property bool retryBusy: false
    property int nameWidth: 48
    property int resetWidth: 112

    signal retryRequested

    readonly property string provider: String(account && account.provider || "codex")
    readonly property string mode: Usage.accountMode(account)
    readonly property var groups: mode === "ready" || mode === "stale" ? Usage.groupWindows(
                                                                             account.windows) : []
    readonly property bool familyInDetail: Usage.familyShownInDetail(account, groups)
    readonly property string detail: Usage.accountDetail(account, groups)
    readonly property bool showNote: mode === "stale" || (mode === "failed" && Usage.canRetry(
                                                              account))
    readonly property string description: mode === "away" ? Usage.awayText(account) : mode === "empty"
                                                            ? String(account.statusText
                                                                     || "No limit windows returned") :
                                                              mode === "failed" && !showNote
                                                              ? String(account.statusText
                                                                       || "Usage unavailable") : ""
    readonly property color hue: provider === "claude" ? theme.semantic.intensity.high : provider
                                                         === "antigravity"
                                                         ? theme.semantic.intensity.normal :
                                                           theme.semantic.accent.primary
    readonly property color warn: theme.semantic.intensity.high
    readonly property real minorSize: theme.typography.captionSize - 0.5

    spacing: 0
    Accessible.role: Accessible.Grouping
    Accessible.name: Usage.providerLabel(provider) + (detail !== "" ? ", " + detail : "") + (String(account
                                                                                                    && account.identity
                                                                                                    || "")
                                                                                             !== "" ? ", "
                                                                                                      + account.identity :
                                                                                                      "")

    Rectangle {
        visible: !root.first
        Layout.fillWidth: true
        implicitHeight: 1
        color: root.theme.semantic.outline.subtle
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: 12
        Layout.bottomMargin: root.last ? 4 : 14
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 20
            spacing: 9

            Image {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
                source: Qt.resolvedUrl("assets/" + (root.provider === "claude" || root.provider
                                                    === "antigravity" ? root.provider : "codex")
                                       + ".svg")
                sourceSize.width: 40
                sourceSize.height: 40
                fillMode: Image.PreserveAspectFit
                mipmap: true
                Accessible.ignored: true
            }

            Ui.ShellText {
                theme: root.theme
                text: Usage.providerLabel(root.provider)
                font.pixelSize: root.theme.typography.baseSize + 1
                font.weight: Usage.strongWeight(root.theme.typography)
                font.letterSpacing: -0.26
            }

            Ui.ShellText {
                Layout.fillWidth: true
                visible: root.detail !== ""
                theme: root.theme
                text: root.detail
                sizeRole: "caption"
                role: "muted"
                font.pixelSize: root.minorSize
                elide: Text.ElideRight
            }

            Item {
                Layout.fillWidth: true
                visible: root.detail === ""
            }

            Ui.ShellText {
                objectName: "agent-usage-away"
                visible: root.mode === "away"
                theme: root.theme
                text: Usage.awayLabel(root.account)
                sizeRole: "caption"
                role: "warning"
                font.pixelSize: root.minorSize
            }
        }

        Ui.ShellText {
            objectName: "agent-usage-description"
            Layout.fillWidth: true
            Layout.topMargin: 4
            visible: root.description !== ""
            theme: root.theme
            text: root.description
            sizeRole: "caption"
            role: "secondary"
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Repeater {
            model: root.groups

            ColumnLayout {
                id: group

                required property var modelData
                required property int index
                readonly property bool labelled: modelData.family !== "" && !root.familyInDetail

                Layout.fillWidth: true
                spacing: 0

                Ui.ShellText {
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    visible: group.labelled
                    theme: root.theme
                    text: group.modelData.family
                    sizeRole: "caption"
                    role: "secondary"
                    font.pixelSize: root.minorSize
                    font.weight: root.theme.typography.weightMedium
                    elide: Text.ElideRight
                }

                Repeater {
                    model: group.modelData.meters

                    UsageMeter {
                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        Layout.topMargin: index === 0 && group.labelled ? 7 : 10
                        theme: root.theme
                        provider: root.provider
                        name: modelData.name
                        remaining: modelData.remaining
                        resetText: Usage.resetText(modelData.resetsAt, root.nowMs)
                        nameWidth: root.nameWidth
                        resetWidth: root.resetWidth
                        hue: root.hue
                        stale: root.mode === "stale"
                        refreshing: root.refreshing
                        reducedMotion: root.reducedMotion
                    }
                }
            }
        }

        RowLayout {
            objectName: "agent-usage-note"
            Layout.fillWidth: true
            Layout.topMargin: root.mode === "stale" ? 11 : 6
            visible: root.showNote
            spacing: 7
            Accessible.role: Accessible.StaticText
            Accessible.name: noteText.text

            Ui.ShellIcon {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 1
                theme: root.theme
                name: root.account && root.account.retryAt ? "timer" : "warning"
                pixelSize: 14
                color: root.warn
            }

            Ui.ShellText {
                id: noteText

                Layout.fillWidth: true
                theme: root.theme
                text: root.showNote ? Usage.noteText(root.account, root.nowMs).join(" · ") : ""
                sizeRole: "caption"
                font.pixelSize: root.minorSize
                color: root.warn
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Item {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: retry.implicitWidth - 8
                Layout.preferredHeight: 17

                UsageIconButton {
                    id: retry

                    objectName: "agent-usage-retry"
                    anchors {
                        verticalCenter: parent.verticalCenter
                        right: parent.right
                        rightMargin: -8
                    }
                    theme: root.theme
                    iconName: "refresh"
                    iconSize: 14
                    tone: root.warn
                    busy: root.retryBusy
                    accessibleName: "Retry " + Usage.providerLabel(root.provider) + " now"
                    onActivated: root.retryRequested()
                }
            }
        }
    }
}
