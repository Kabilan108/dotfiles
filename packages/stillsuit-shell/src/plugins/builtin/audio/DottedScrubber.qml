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
    readonly property real dotSize: theme.metrics.spaceUnit - 1
    readonly property real pitch: dotSize + theme.metrics.spaceUnit / 2 + 0.4
    readonly property int dotCount: Math.max(2, Math.floor((width + pitch - dotSize) / pitch))
    readonly property real fraction: previewFraction >= 0 ? previewFraction : length > 0 ? Sound.clampUnit(
                                                                                               position
                                                                                               / length) :
                                                                                           0
    readonly property bool showsPip: enabled && (pointer.containsMouse || pointer.pressed
                                                 || activeFocus)

    signal seekRequested(real seconds)

    implicitWidth: theme.metrics.spaceUnit * 40
    implicitHeight: theme.metrics.spaceUnit * 7 + 2
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Slider
    Accessible.name: "Seek in track"

    Keys.onPressed: function (event) {
        if (root.handleKey(event.key))
            event.accepted = true
    }

    Repeater {
        model: root.dotCount

        Rectangle {
            required property int index
            readonly property real share: root.dotCount > 1 ? index / (root.dotCount - 1) : 0

            x: share * (root.width - width)
            anchors.verticalCenter: parent.verticalCenter
            width: root.dotSize
            height: root.dotSize
            radius: width / 2
            color: share <= root.fraction && root.fraction > 0 ? root.theme.semantic.content.primary :
                                                                 root.theme.semantic.content.disabled
        }
    }

    Rectangle {
        objectName: "audio-seek-pip"
        visible: root.showsPip
        x: Math.round(root.fraction * (root.width - width))
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: root.theme.metrics.spaceUnit * 5 + 2
        color: root.theme.semantic.content.primary
    }

    Rectangle {
        anchors.fill: parent
        visible: root.activeFocus
        color: "transparent"
        radius: root.theme.metrics.radiusSmall
        border.width: 1
        border.color: root.theme.semantic.outline.focus
    }

    MouseArea {
        id: pointer

        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        preventStealing: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: function (mouse) {
            root.forceActiveFocus(Qt.MouseFocusReason)
            root.previewFraction = root.fractionAt(mouse.x)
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

    function fractionAt(x) {
        return Sound.clampUnit(x / Math.max(1, width))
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
        return true
    }
}
