pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    required property var theme
    property var values: []
    property int slots: 38
    property color color: theme.semantic.accent.primary
    readonly property real pitch: width / slots
    readonly property real minimumBar: 2

    implicitHeight: 23
    Accessible.ignored: true

    Repeater {
        model: root.slots

        Rectangle {
            id: bar

            required property int index
            readonly property int sampleIndex: root.values.length - root.slots + index
            readonly property var value: sampleIndex >= 0 ? root.values[sampleIndex] : null
            readonly property real level: Math.max(0, Math.min(100, Number(value))) / 100

            visible: typeof value === "number" && isFinite(value)
            x: index * root.pitch
            width: Math.max(1, root.pitch * 0.68)
            height: Math.round(root.minimumBar + level * (root.height - root.minimumBar - 2))
            y: root.height - height
            radius: width / 2
            color: root.color
            opacity: 0.2 + 0.8 * index / Math.max(1, root.slots - 1)
        }
    }
}
