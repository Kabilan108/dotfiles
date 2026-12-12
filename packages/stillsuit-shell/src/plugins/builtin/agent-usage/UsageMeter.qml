pragma ComponentBehavior: Bound

import QtQuick
import "../../../ui" as Ui
import "Usage.js" as Usage

Item {
    id: root

    required property var theme
    required property string provider
    required property string name
    required property int remaining
    required property string resetText
    property color hue: theme.semantic.accent.primary
    property bool stale: false
    property bool refreshing: false
    property bool reducedMotion: false

    readonly property bool known: remaining >= 0
    readonly property bool spent: known && remaining === 0
    readonly property bool low: known && remaining <= Usage.lowRemaining
    readonly property real fraction: known ? remaining / 100 : 0
    readonly property real textSize: theme.typography.captionSize - 0.5
    readonly property int columnGap: 6
    property int nameWidth: 48
    readonly property int valueSpacing: 3
    readonly property int leftWidth: Math.ceil(widestValue.implicitWidth + valueSpacing
                                               + leftWord.implicitWidth)
    readonly property int segments: 25
    property real pulse: 1

    objectName: "agent-usage-meter"
    implicitHeight: nameText.implicitHeight + (resetText === "" ? 0 : resetLabel.anchors.topMargin
                                                                  + resetLabel.implicitHeight)
    Accessible.role: Accessible.ProgressBar
    Accessible.name: Usage.providerLabel(provider) + " " + name + " remaining"
    Accessible.description: (known ? remaining + "% left" : "Unknown") + (resetText !== "" ? ", "
                                                                                             + resetText.charAt(
                                                                                                 0).toLowerCase(
                                                                                                 ) + resetText.slice(
                                                                                                 1) : "")

    SequentialAnimation {
        running: root.refreshing && !root.reducedMotion && root.visible
        loops: Animation.Infinite
        onRunningChanged: {
            if (!running)
                root.pulse = 1
        }
        NumberAnimation {
            target: root
            property: "pulse"
            to: 0.45
            duration: 1100
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: root
            property: "pulse"
            to: 1
            duration: 1100
            easing.type: Easing.InOutSine
        }
    }

    Ui.ShellText {
        id: nameText

        objectName: "window-name"
        anchors.left: parent.left
        width: root.nameWidth
        theme: root.theme
        text: root.name
        sizeRole: "caption"
        font.pixelSize: root.textSize
        elide: Text.ElideRight
    }

    Item {
        id: track
        objectName: "remaining-track"

        anchors {
            left: nameText.right
            leftMargin: root.columnGap
            right: leftText.left
            rightMargin: root.columnGap
            verticalCenter: nameText.verticalCenter
        }
        height: 7

        readonly property real pitch: width / root.segments
        readonly property int segmentGap: Math.max(1, Math.round(pitch * 0.2))
        readonly property real filled: width * root.fraction

        Repeater {
            model: root.segments

            Item {
                id: segment

                required property int index
                readonly property real start: Math.round(index * track.pitch)

                x: start
                width: Math.max(1, Math.round((index + 1) * track.pitch) - start - track.segmentGap)
                height: track.height

                Rectangle {
                    anchors.fill: parent
                    radius: 1
                    color: Usage.tint(root.theme.semantic.content.primary, 0.14)
                }

                Rectangle {
                    width: Math.max(0, Math.min(segment.width, track.filled - segment.start))
                    height: parent.height
                    radius: 1
                    color: root.hue
                    opacity: (root.stale ? 0.5 : 1) * root.pulse
                }
            }
        }
    }

    Ui.ShellText {
        id: widestValue

        visible: false
        theme: root.theme
        text: "100%"
        sizeRole: "caption"
        font.pixelSize: root.textSize + 1
        font.weight: Usage.strongWeight(root.theme.typography)
        font.features: {
            "tnum": 1
        }
    }

    Row {
        id: leftText

        objectName: "remaining-column"
        anchors {
            right: parent.right
            verticalCenter: nameText.verticalCenter
        }
        width: root.leftWidth
        layoutDirection: Qt.RightToLeft
        spacing: root.valueSpacing

        Ui.ShellText {
            id: leftWord

            anchors.baseline: valueText.baseline
            theme: root.theme
            text: "left"
            sizeRole: "caption"
            role: "secondary"
            font.pixelSize: root.textSize
        }

        Ui.ShellText {
            id: valueText

            objectName: "remaining-value"
            theme: root.theme
            text: root.known ? root.remaining + "%" : "–"
            sizeRole: "caption"
            font.pixelSize: root.textSize + 1
            font.weight: root.low && !root.stale ? root.theme.typography.weightBold :
                                                   Usage.strongWeight(root.theme.typography)
            font.features: {
                "tnum": 1
            }
            color: root.low ? root.theme.semantic.status.warning : root.stale
                              ? root.theme.semantic.content.secondary :
                                root.theme.semantic.content.primary
            opacity: root.low && root.stale ? 0.82 : 1
        }
    }

    Ui.ShellText {
        id: resetLabel

        objectName: "window-reset"
        visible: text !== ""
        anchors {
            left: track.left
            right: parent.right
            top: nameText.bottom
            topMargin: 2
        }
        theme: root.theme
        text: root.resetText
        sizeRole: "caption"
        role: root.spent ? "primary" : "secondary"
        font.pixelSize: root.textSize
        font.letterSpacing: Usage.resetLetterSpacing
        font.features: {
            "tnum": 1
        }
        elide: Text.ElideRight
    }
}
