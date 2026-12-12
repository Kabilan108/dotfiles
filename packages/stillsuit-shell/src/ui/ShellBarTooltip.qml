// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

Item {
    id: root
    required property var theme
    required property Item target
    property string text: ""
    property bool hovering: false
    property bool showing: false
    readonly property var popupWindow: popupLoader.item
    onHoveringChanged: {
        showing = false
        if (hovering && text !== "")
            delay.restart()
        else
            delay.stop()
    }
    Timer {
        id: delay
        interval: 500
        onTriggered: root.showing = root.hovering && root.text !== ""
    }
    Loader {
        id: popupLoader
        active: root.showing && root.visible && root.text !== ""
        sourceComponent: Component {
            PopupWindow {
                id: popup
                visible: true
                color: "transparent"
                implicitWidth: Math.min(320, Math.ceil(label.implicitWidth) + 20)
                implicitHeight: label.contentHeight + 12
                mask: Region {}
                anchor.item: root.target
                anchor.edges: Edges.Bottom
                anchor.gravity: Edges.Bottom
                anchor.adjustment: PopupAdjustment.SlideX
                anchor.rect.width: root.target.width
                anchor.rect.y: root.target.height + root.theme.metrics.spaceUnit
                ShellSurface {
                    radius: root.theme.metrics.radiusSmall
                    anchors.fill: parent
                    theme: root.theme
                    ShellText {
                        id: label
                        objectName: "bar-tooltip-label"
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        theme: root.theme
                        text: root.text
                        textFormat: Text.PlainText
                        sizeRole: "caption"
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
