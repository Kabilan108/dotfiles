pragma ComponentBehavior: Bound

import QtQuick

Row {
    id: root

    required property var theme
    property bool reducedMotion: false
    property color color: theme.semantic.accent.primary
    readonly property int barWidth: 3
    readonly property int restHeight: 4
    readonly property int peakHeight: 11
    readonly property int stepDuration: reducedMotion ? 0 : Math.max(1, theme.motion.slow * 3)

    spacing: 3
    height: 15
    Accessible.ignored: true

    Repeater {
        model: 5

        Rectangle {
            id: bar

            required property int index

            y: Math.round((root.height - height) / 2)
            width: root.barWidth
            height: root.reducedMotion ? root.restHeight + (root.peakHeight - root.restHeight) * (bar.index
                                                                                                  % 3) / 2 :
                                         root.restHeight
            radius: width / 2
            color: root.color

            SequentialAnimation on height {
                running: root.visible && !root.reducedMotion
                PauseAnimation {
                    duration: bar.index * Math.round(root.stepDuration / 6)
                }
                SequentialAnimation {
                    loops: Animation.Infinite
                    NumberAnimation {
                        to: root.peakHeight
                        duration: root.stepDuration
                        easing.type: Easing.InOutSine
                    }
                    NumberAnimation {
                        to: root.restHeight
                        duration: root.stepDuration
                        easing.type: Easing.InOutSine
                    }
                }
            }
        }
    }
}
