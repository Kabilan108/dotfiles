// SPDX-License-Identifier: MIT
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root
    required property var router
    required property var theme
    required property string outputId
    property Item panelContent: null
    property real anchorCenterX: -1
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    readonly property bool shown: panelContent !== null
    readonly property bool centered: wantsCenter(panelContent)
    function wantsCenter(item) {
        return item?.centered === true
    }
    readonly property real barBottom: theme.metrics ? theme.metrics.barHeight
                                                      + theme.metrics.barOuterGap : 0
    readonly property real edge: theme.metrics ? 3 * theme.metrics.spaceUnit : 0
    readonly property Region emptyRegion: Region {}
    readonly property Region panelRegion: Region {
        item: dismissArea
    }
    visible: true
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    WlrLayershell.namespace: "stillsuit.panel"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: centered ? WlrKeyboardFocus.Exclusive : shown
                                            ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: shown ? panelRegion : emptyRegion
    MouseArea {
        id: dismissArea
        anchors.fill: parent
        anchors.topMargin: root.barBottom
        enabled: root.shown
        acceptedButtons: Qt.AllButtons
        function outside(x, y) {
            var point = mapToItem(contentArea, x, y)
            return point.x < 0 || point.y < 0 || point.x >= contentArea.width || point.y
                    >= contentArea.height
        }
        onPressed: mouse => {
            if (outside(mouse.x, mouse.y))
                root.router.dismissPanels()
        }
        onWheel: wheel => {
            if (outside(wheel.x, wheel.y))
                root.router.dismissPanels()
        }
    }
    Item {
        anchors.fill: parent
        anchors.topMargin: root.barBottom
        clip: true
        Item {
            id: contentArea
            objectName: "panel-host-content"
            x: {
                if (root.centered)
                    return Math.round((parent.width - width) / 2)
                var right = Math.max(0, root.width - width - root.edge)
                if (root.anchorCenterX < 0)
                    return right
                return Math.min(right, Math.max(root.edge, Math.round(root.anchorCenterX - width
                                                                      / 2)))

            }
            y: root.centered ? Math.max(root.edge, Math.round((root.height - height) / 2)
                                        - root.barBottom) : root.edge
            width: Math.min(root.panelContent?.implicitWidth ?? 0, Math.max(0, parent.width - 2
                                                                            * root.edge))
            height: Math.min(root.panelContent?.implicitHeight ?? 0, Math.max(0, parent.height - 2
                                                                              * root.edge))
            clip: root.shown && (root.panelContent.implicitHeight > height
                                 || root.panelContent.implicitWidth > width)
            Keys.onEscapePressed: root.router.dismissPanels()
        }
    }
    function present(item, anchorX) {
        anchorCenterX = typeof anchorX === "number" && isFinite(anchorX) ? anchorX : -1
        if (panelContent && panelContent !== item)
            panelContent.visible = false
        panelContent = item
        item.parent = contentArea
        if (panelContent !== item)
            return
        item.anchors.fill = contentArea
        item.visible = true
        contentArea.forceActiveFocus()
    }
    function dismiss(item) {
        if (item) {
            item.visible = false
            item.parent = null
        }
        if (panelContent === item)
            panelContent = null
    }
    Component.onCompleted: router.registerPanelHost(outputId, root)
    Component.onDestruction: {
        if (panelContent)
            panelContent.parent = null
        router.unregisterPanelHost(outputId, root)
    }
}
