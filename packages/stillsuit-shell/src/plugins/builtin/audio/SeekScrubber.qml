pragma ComponentBehavior: Bound

import QtQuick
import "Sound.js" as Sound

Item {
    id: root

    required property var theme
    property real position: 0
    property real length: 0
    property real keyStep: 10
    property real previewFraction: -1
    property bool pointerFocus: false
    readonly property real tickWidth: Math.max(2, Math.round(theme.metrics.spaceUnit / 2))
    readonly property real tickHeight: Math.round(theme.metrics.spaceUnit * 3)
    readonly property real pitch: tickWidth + Math.max(2, Math.round(theme.metrics.spaceUnit
                                                                     * 0.75))
    readonly property int tickCount: Math.max(2, Math.floor((width - tickWidth) / pitch) + 1)
    readonly property real trackStart: Math.round((width - (tickCount - 1) * pitch - tickWidth)
                                                  / 2) + tickWidth / 2
    readonly property real trackSpan: (tickCount - 1) * pitch
    readonly property real fraction: previewFraction >= 0 ? previewFraction : length > 0 ? Sound.clampUnit(
                                                                                               position
                                                                                               / length) :
                                                                                           0
    readonly property real playheadCenter: trackStart + fraction * trackSpan
    readonly property bool focusVisible: activeFocus && !pointerFocus
    readonly property alias playhead: playhead

    signal seekRequested(real seconds)

    implicitWidth: theme.metrics.spaceUnit * 40
    implicitHeight: theme.metrics.spaceUnit * 7 + 2
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Slider
    Accessible.name: "Seek in track"

    onActiveFocusChanged: {
        if (!activeFocus)
            pointerFocus = false
    }

    Keys.onPressed: function (event) {
        if (root.handleKey(event.key))
            event.accepted = true
    }

    Rectangle {
        anchors.fill: parent
        visible: root.focusVisible
        color: "transparent"
        radius: root.theme.metrics.radiusSmall
        border.width: 1
        border.color: root.theme.semantic.outline.focus
    }

    Item {
        id: ticks

        objectName: "audio-seek-ticks"
        anchors.fill: parent

        Repeater {
            model: root.tickCount

            Rectangle {
                required property int index
                readonly property real center: root.trackStart + index * root.pitch
                readonly property bool played: root.fraction > 0 && center <= root.playheadCenter

                x: center - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: root.tickWidth
                height: root.tickHeight
                radius: width / 2
                visible: Math.abs(center - root.playheadCenter) > (playhead.width + width) / 2 + 1
                color: played ? root.theme.semantic.content.primary :
                                root.theme.semantic.outline.strong
                opacity: root.enabled || played ? 1 : 0.6
            }
        }
    }

    Rectangle {
        id: playhead

        objectName: "audio-seek-playhead"
        x: Math.round(root.playheadCenter - width / 2)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(3, Math.round(root.theme.metrics.spaceUnit * 0.75))
        height: Math.round(root.theme.metrics.spaceUnit * 5)
        radius: width / 2
        color: root.theme.semantic.content.primary
    }

    MouseArea {
        id: pointer

        anchors.fill: parent
        enabled: root.enabled
        preventStealing: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: function (mouse) {
            root.pointerPress(mouse.x)
        }
        onPositionChanged: function (mouse) {
            if (pressed)
                root.previewFraction = root.fractionAt(mouse.x)
        }
        onReleased: function (mouse) {
            root.seekToFraction(root.fractionAt(mouse.x))
        }
        onCanceled: root.previewFraction = -1
    }

    function pointerPress(x) {
        pointerFocus = true
        forceActiveFocus(Qt.MouseFocusReason)
        previewFraction = fractionAt(x)
    }

    function fractionAt(x) {
        return Sound.clampUnit((x - trackStart) / Math.max(1, trackSpan))
    }

    function seekToFraction(share) {
        previewFraction = -1
        if (!enabled || length <= 0)
            return false
        seekRequested(Sound.clampUnit(share) * length)
        return true
    }

    function handleKey(key) {
        if (!enabled || length <= 0)
            return false
        if (key === Qt.Key_Left || key === Qt.Key_Down)
            seekRequested(Math.max(0, position - keyStep))
        else if (key === Qt.Key_Right || key === Qt.Key_Up)
            seekRequested(Math.min(length, position + keyStep))
        else if (key === Qt.Key_Home)
            seekRequested(0)
        else
            return false
        pointerFocus = false
        return true
    }
}
