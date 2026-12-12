import QtQuick
import QtQuick.Shapes
import "Recording.js" as Recording

Item {
    id: root

    required property var theme
    property string target: "monitor"
    readonly property real standGap: 5

    implicitWidth: theme.metrics.spaceUnit * 16 + 2
    implicitHeight: screenFrame.height + standGap + stand.height
    Accessible.ignored: true

    Rectangle {
        id: screenFrame

        width: parent.width
        height: root.theme.metrics.spaceUnit * 10 + 2
        radius: 4
        border.width: 1
        border.color: Recording.tint(root.theme.semantic.content.primary, 0.16)
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.tint(root.theme.semantic.surface.raised, Recording.tint(
                                   root.theme.semantic.accent.primary, 0.2))
            }
            GradientStop {
                position: 1
                color: root.theme.semantic.surface.overlay
            }
        }

        Shape {
            visible: root.target === "region"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.theme.semantic.content.primary
                strokeWidth: 1
                strokeStyle: ShapePath.DashLine
                dashPattern: [3, 2]
                fillColor: Recording.tint(root.theme.semantic.content.primary, 0.07)
                startX: 14.5
                startY: 6.5
                PathLine {
                    x: screenFrame.width - 7.5
                    y: 6.5
                }
                PathLine {
                    x: screenFrame.width - 7.5
                    y: screenFrame.height - 10.5
                }
                PathLine {
                    x: 14.5
                    y: screenFrame.height - 10.5
                }
                PathLine {
                    x: 14.5
                    y: 6.5
                }
            }
        }

        Rectangle {
            visible: root.target === "window"
            x: 14
            y: 6
            width: parent.width - 21
            height: parent.height - 16
            radius: 2
            color: root.theme.semantic.surface.raised
            border.width: 1
            border.color: root.theme.semantic.content.muted

            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                }
                height: 5
                radius: 2
                color: root.theme.semantic.content.secondary
            }
        }
    }

    Rectangle {
        id: stand

        anchors.horizontalCenter: parent.horizontalCenter
        y: screenFrame.height + root.standGap
        width: 26
        height: 2.5
        radius: height / 2
        color: root.theme.semantic.content.muted
    }
}
