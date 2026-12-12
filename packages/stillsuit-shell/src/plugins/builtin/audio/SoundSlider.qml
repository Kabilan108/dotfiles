import QtQuick
import "Sound.js" as Sound

Item {
    id: root

    required property var theme
    property real value: 0
    property bool dimmed: false
    property string accessibleName: ""
    property bool pointerFocus: false
    readonly property real position: Sound.clampUnit(value)
    readonly property real thumbSize: theme.metrics.spaceUnit * 4
    readonly property bool dragging: pointer.pressed
    readonly property bool focusVisible: activeFocus && !pointerFocus

    signal moved(real value)

    implicitWidth: theme.metrics.spaceUnit * 40
    implicitHeight: theme.metrics.spaceUnit * 7 + 2
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Slider
    Accessible.name: accessibleName
    Accessible.description: Sound.percent(position)

    onActiveFocusChanged: {
        if (!activeFocus)
            pointerFocus = false
    }

    Keys.onPressed: function (event) {
        if (root.handleKey(event.key)) {
            root.pointerFocus = false
            event.accepted = true
        }
    }

    Rectangle {
        id: track

        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        height: root.theme.metrics.spaceUnit + 1
        radius: height / 2
        color: root.theme.semantic.outline.default
        opacity: root.enabled ? 1 : 0.6

        Rectangle {
            width: thumb.x + thumb.width / 2
            height: parent.height
            radius: parent.radius
            color: root.dimmed ? root.theme.semantic.content.disabled :
                                 root.theme.semantic.content.primary

        }
    }

    Rectangle {
        id: thumb

        objectName: "sound-slider-thumb"
        x: root.position * Math.max(0, root.width - width)
        anchors.verticalCenter: parent.verticalCenter
        width: root.thumbSize
        height: root.thumbSize
        radius: width / 2
        visible: root.enabled
        color: root.theme.semantic.content.primary
        border.width: root.focusVisible ? 2 : 0
        border.color: root.theme.semantic.outline.focus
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
                root.moveTo(root.fractionAt(mouse.x))
        }
        onWheel: function (wheel) {
            wheel.accepted = root.wheelBy(wheel.angleDelta.y)
        }
    }

    function pointerPress(x) {
        pointerFocus = true
        forceActiveFocus(Qt.MouseFocusReason)
        return moveTo(fractionAt(x))
    }

    function fractionAt(x) {
        var travel = Math.max(1, width - thumbSize)
        return Sound.clampUnit((x - thumbSize / 2) / travel)
    }

    function wheelBy(angle) {
        if (!enabled || !angle)
            return false
        return moveTo(position + angle / 120 * Sound.adjustStep)
    }

    function adjustBy(steps) {
        return moveTo(position + steps * Sound.adjustStep)
    }

    function moveTo(next) {
        if (!enabled)
            return false
        var target = Sound.clampUnit(next)
        if (Math.abs(target - position) > 0.0000001)
            moved(target)
        return true
    }

    function handleKey(key) {
        if (key === Qt.Key_Left || key === Qt.Key_Down)
            return adjustBy(-1)
        if (key === Qt.Key_Right || key === Qt.Key_Up)
            return adjustBy(1)
        if (key === Qt.Key_PageDown)
            return adjustBy(-2)
        if (key === Qt.Key_PageUp)
            return adjustBy(2)
        if (key === Qt.Key_Home)
            return moveTo(0)
        if (key === Qt.Key_End)
            return moveTo(1)
        return false
    }
}
