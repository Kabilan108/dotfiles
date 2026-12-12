pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

Item {
    id: root

    readonly property bool hostedPanel: true
    required property var context
    required property var service
    required property var screen
    required property string outputId

    readonly property var theme: context.theme
    readonly property int unit: theme.metrics.spaceUnit
    readonly property real sideInset: unit * 4 + 2
    readonly property bool reducedMotion: Boolean(context.settings && context.settings.values
                                                  && context.settings.values.reducedMotion)
    readonly property var dictator: service ? service.dictator : null
    readonly property bool configured: Boolean(service && service.configured)
    readonly property bool live: Boolean(service && service.connected)
    readonly property string dictatorState: service ? service.state : "idle"
    readonly property bool canOpenApp: Boolean(service && String(service.guiPath).charAt(0) === "/")
    readonly property var rows: service && service.recent ? service.recent : []
    readonly property string historyStatus: service ? String(service.recentStatus || "idle") :
                                                      "idle"
    readonly property string errorText: service ? String(service.errorMessage || "") : ""
    readonly property string statusKind: statusKindFor(configured, live, dictatorState)
    readonly property string statusText: statusTextFor(statusKind, dictator ? String(
                                                                                  dictator.durationText
                                                                                  || "") : "")
    readonly property string emptyMode: emptyModeFor(configured, rows.length, historyStatus)
    readonly property int copyFeedbackMs: 1600
    property bool opened: false
    property string copiedKey: ""
    property double nowMs: Date.now()

    implicitWidth: theme.metrics.panelWidth
    implicitHeight: content.implicitHeight
    visible: false

    function statusKindFor(isConfigured, isLive, dictatorState) {
        if (!isConfigured)
            return ""
        if (!isLive)
            return "offline"
        return ["recording", "transcribing", "typing", "error"].indexOf(dictatorState) >= 0
                ? dictatorState : ""
    }

    function statusTextFor(kind, durationText) {
        if (kind === "recording")
            return durationText !== "" ? "Recording · " + durationText : "Recording"
        return ({
                    offline: "Daemon not running",
                    transcribing: "Transcribing",
                    typing: "Pasting",
                    error: "Last recording failed"
                })[kind] || ""
    }

    function emptyModeFor(isConfigured, rowCount, status) {
        if (!isConfigured)
            return "unconfigured"
        if (rowCount > 0)
            return ""
        return status === "error" ? "error" : status === "ready" ? "empty" : "loading"
    }

    function open(payloadJson) {
        opened = true
        nowMs = Date.now()
        if (service)
            service.refreshRecent()
    }

    function close() {
        opened = false
        copiedKey = ""
        copyFeedback.stop()
        scroll.contentY = 0
    }

    function closeSurface() {
        context.actions.surfaceClose("stillsuit.dictation")
    }

    function openWindowAndClose() {
        var result = service ? service.openWindow() : "unavailable"
        if (result === "started")
            closeSurface()
        return result
    }

    function rowKey(row) {
        return row ? String(row.id) + "|" + String(row.timestamp) : ""
    }

    function copyRow(row) {
        var result = service ? service.copyText(row ? row.text : "") : "unavailable"
        if (result === "copied") {
            copiedKey = rowKey(row)
            copyFeedback.restart()
        }
        return result
    }

    function timeLabel(timestamp) {
        var date = new Date(String(timestamp || ""))
        if (isNaN(date.getTime()))
            return ""
        var now = new Date(nowMs)
        var startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
        var day = 86400000
        if (date.getTime() >= startOfToday)
            return Qt.formatTime(date, "HH:mm")
        if (date.getTime() >= startOfToday - day)
            return "Yesterday " + Qt.formatTime(date, "HH:mm")
        if (date.getTime() >= startOfToday - day * 6)
            return Qt.formatDateTime(date, "ddd HH:mm")
        return Qt.formatDateTime(date, "d MMM")
    }

    function durationLabel(milliseconds) {
        var seconds = Math.round(Math.max(0, Number(milliseconds || 0)) / 1000)
        if (seconds < 60)
            return seconds + "s"
        var rest = seconds % 60
        return Math.floor(seconds / 60) + "m " + (rest < 10 ? "0" : "") + rest + "s"
    }

    function metaLabel(row) {
        return [timeLabel(row.timestamp), Number(row.durationMs || 0) > 0 ? durationLabel(
                                                                                row.durationMs) :
                                                                            ""].filter(Boolean).join(
                    " · ")
    }

    function singleLine(text) {
        return String(text || "").split(/\s+/).filter(function (part) {
            return part !== ""
        }).join(" ")
    }

    Timer {
        id: copyFeedback

        interval: root.copyFeedbackMs
        onTriggered: root.copiedKey = ""
    }

    MouseArea {
        anchors.fill: parent
        onClicked: function (mouse) {
            mouse.accepted = true
        }
    }

    Ui.ShellPlate {
        objectName: "dictation-plate"
        anchors.fill: parent
        theme: root.theme
    }

    ColumnLayout {
        id: content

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
            Layout.preferredHeight: Math.max(openButton.implicitHeight, 30)
            spacing: 8

            Ui.ShellText {
                Layout.fillWidth: true
                theme: root.theme
                text: "Dictation"
                font.pixelSize: root.theme.typography.baseSize + 1
                font.weight: Math.round(root.theme.typography.weightMedium + (
                                            root.theme.typography.weightBold
                                            - root.theme.typography.weightMedium) * 0.7)
                font.letterSpacing: -0.26
                elide: Text.ElideRight
            }

            Ui.ShellActivitySweep {
                visible: root.statusKind === "transcribing" || root.statusKind === "typing"
                theme: root.theme
                reducedMotion: root.reducedMotion
                color: root.theme.semantic.status.info
            }

            Rectangle {
                visible: root.statusKind === "recording"
                implicitWidth: root.unit * 2
                implicitHeight: implicitWidth
                radius: implicitWidth / 2
                color: root.theme.semantic.signal.microphone
            }

            Ui.ShellText {
                objectName: "dictation-status"
                visible: text !== ""
                theme: root.theme
                text: root.statusText
                sizeRole: "caption"
                font.features: {
                    "tnum": 1
                }
                color: root.statusKind === "recording" ? root.theme.semantic.signal.microphone :
                                                         root.statusKind === "error"
                                                         ? root.theme.semantic.status.danger :
                                                           root.statusKind === "offline"
                                                           ? root.theme.semantic.status.warning :
                                                             root.theme.semantic.content.secondary
            }

            LaunchButton {
                id: openButton

                objectName: "dictation-open"
                Layout.rightMargin: -6
                visible: root.canOpenApp
                onActivated: root.openWindowAndClose()
            }
        }

        RowLayout {
            objectName: "dictation-error"
            Layout.fillWidth: true
            Layout.topMargin: 8
            visible: root.errorText !== ""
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
                text: root.errorText
                textFormat: Text.PlainText
                sizeRole: "caption"
                role: "danger"
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }
        }

        Ui.ShellText {
            objectName: "dictation-history-stale"
            Layout.fillWidth: true
            Layout.topMargin: 8
            visible: root.rows.length > 0 && root.historyStatus === "error"
            theme: root.theme
            text: "Couldn't refresh history"
            sizeRole: "caption"
            role: "warning"
        }

        Ui.ShellStateView {
            objectName: "dictation-empty"
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 6
            visible: root.emptyMode !== ""
            theme: root.theme
            reducedMotion: root.reducedMotion
            mode: root.emptyMode === "unconfigured" || root.emptyMode === "error" ? "error" :
                                                                                    root.emptyMode
                                                                                    === "loading"
                                                                                    ? "loading" :
                                                                                      "empty"
            iconName: root.emptyMode === "unconfigured" ? "microphone-off" : root.emptyMode
                                                          === "error" ? "warning" : "microphone"
            title: root.emptyMode === "unconfigured" ? "Dictator is not configured" :
                                                       root.emptyMode === "error"
                                                       ? "Couldn't read history" : root.emptyMode
                                                         === "loading" ? "Reading history" :
                                                                         "No dictations yet"
            actionLabel: root.emptyMode === "error" ? "Retry" : ""
            onActionRequested: root.service.refreshRecent()
        }

        Ui.ShellScrollArea {
            id: scroll

            readonly property real gutter: root.sideInset - root.unit

            objectName: "dictation-history"
            Layout.fillWidth: true
            Layout.topMargin: 6
            Layout.leftMargin: -root.unit * 2
            Layout.rightMargin: -gutter
            Layout.preferredHeight: implicitHeight
            visible: root.rows.length > 0
            theme: root.theme
            maximumHeight: Math.max(240, (root.screen && root.screen.height ? root.screen.height : 900)
                                    - 260)
            contentHeight: list.implicitHeight

            Column {
                id: list

                width: Math.max(0, scroll.width - scroll.gutter)

                Repeater {
                    model: root.rows

                    delegate: TranscriptRow {}
                }
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: 12
        }
    }

    component LaunchButton: Ui.ShellAction {
        id: launch

        readonly property color tone: !canActivate ? root.theme.semantic.content.disabled : hovered
                                                     || focusVisible
                                                     ? root.theme.semantic.content.primary :
                                                       root.theme.semantic.content.secondary

        implicitWidth: launchRow.implicitWidth + root.unit * 4
        implicitHeight: root.unit * 7 + 2
        accessibleName: "Open the Dictator app"
        Accessible.role: Accessible.Button
        Accessible.name: effectiveAccessibleName

        Rectangle {
            anchors.fill: parent
            radius: root.theme.metrics.radiusSmall + 2
            color: launch.pressed ? root.theme.semantic.surface.pressed : launch.hovered
                                    ? root.theme.component.panel.rowHover : "transparent"
            border.width: launch.focusVisible ? 1 : 0
            border.color: root.theme.semantic.outline.focus
        }

        Row {
            id: launchRow

            anchors.centerIn: parent
            spacing: root.unit + 1

            Ui.ShellText {
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                text: "Open"
                sizeRole: "caption"
                color: launch.tone
                font.weight: root.theme.typography.weightMedium
            }

            Image {
                objectName: "dictation-open-glyph"
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: Ui.IconCache.tinted(Qt.resolvedUrl("assets/launch.svg"), String(
                                                launch.tone))
                sourceSize.width: 28
                sourceSize.height: 28
                fillMode: Image.PreserveAspectFit
                smooth: true
                Accessible.ignored: true
            }
        }
    }

    component TranscriptRow: Item {
        id: row

        required property var modelData
        required property int index
        readonly property string transcript: root.singleLine(modelData.text)
        readonly property string meta: root.metaLabel(modelData)
        readonly property bool copied: root.copiedKey !== "" && root.copiedKey === root.rowKey(
                                           modelData)

        objectName: "dictation-row"
        width: list.width
        implicitHeight: body.implicitHeight + root.unit * 5

        Rectangle {
            visible: row.index > 0
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: root.unit * 2
            anchors.rightMargin: root.unit * 2
            height: 1
            color: root.theme.semantic.outline.subtle
        }

        Ui.ShellAction {
            id: action

            objectName: "dictation-copy"
            anchors.fill: parent
            anchors.topMargin: 2
            anchors.bottomMargin: 2
            interactive: row.transcript !== ""
            accessibleName: (row.copied ? "Copied transcript from " : "Copy transcript from ") + (
                                root.timeLabel(row.modelData.timestamp) || "an unknown time")
            Accessible.role: Accessible.Button
            Accessible.name: effectiveAccessibleName
            Accessible.description: row.transcript
            onActivated: root.copyRow(row.modelData)

            Rectangle {
                anchors.fill: parent
                radius: root.theme.metrics.radiusSmall + 2
                color: action.pressed ? root.theme.semantic.surface.pressed : action.hovered
                                        && action.canActivate ? root.theme.component.panel.rowHover :
                                                                "transparent"
                border.width: action.focusVisible ? 1 : 0
                border.color: root.theme.semantic.outline.focus
            }
        }

        RowLayout {
            id: body

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: root.unit * 2
            anchors.rightMargin: root.unit * 2
            spacing: root.unit * 3

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                Ui.ShellText {
                    objectName: "dictation-transcript"
                    Layout.fillWidth: true
                    theme: root.theme
                    text: row.transcript !== "" ? row.transcript : "No speech was transcribed"
                    textFormat: Text.PlainText
                    role: row.transcript !== "" ? "primary" : "muted"
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                Ui.ShellText {
                    objectName: "dictation-meta"
                    Layout.fillWidth: true
                    visible: text !== ""
                    theme: root.theme
                    text: row.copied ? "Copied" : row.meta
                    sizeRole: "caption"
                    role: row.copied ? "success" : "secondary"
                    font.features: {
                        "tnum": 1
                    }
                    elide: Text.ElideRight
                }
            }

            Ui.ShellIcon {
                objectName: "dictation-copy-glyph"
                Layout.alignment: Qt.AlignVCenter
                visible: action.canActivate
                theme: root.theme
                name: row.copied ? "check" : "copy"
                pixelSize: 15
                role: row.copied ? "success" : action.hovered || action.focusVisible ? "primary" :
                                                                                       "muted"

            }
        }
    }
}
