pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Stillsuit.Ui as Ui

Item {
    id: root

    required property var context
    required property var service
    required property string outputId

    readonly property var theme: context.theme
    readonly property var items: service ? service.items : []
    readonly property bool panelOpen: context.panels && context.panels.selectedId
                                      === "stillsuit.tray" && context.panels.selectedOutputId
                                      === outputId
    readonly property bool selected: panelOpen
    readonly property int iconExtent: theme.metrics.iconSmall
    readonly property int slotPadding: Math.round(theme.metrics.spaceUnit)
    readonly property int slotExtent: iconExtent + slotPadding * 2
    readonly property int edgeInset: Math.round(theme.metrics.spaceUnit * 2.5) - slotPadding
    readonly property int dividerHeight: 16
    property string menuItemId: ""
    property string hoveredTooltip: ""
    readonly property string tooltipText: hoveredTooltip
    readonly property string accessibleName: items.length === 0 ? "System tray, empty" :
                                                                  "System tray, " + items.length
                                                                  + " items"

    readonly property bool collapsed: items.length === 0
    implicitWidth: collapsed ? 0 : items.length * slotExtent + edgeInset * 2
    implicitHeight: theme.metrics.barHeight

    function openMenu(item) {
        menuItemId = String(item.id || "")
        context.actions.surfaceOpen("stillsuit.tray", JSON.stringify({
                                                                         outputId: root.outputId,
                                                                         itemId: String(item.id
                                                                                        || "")
                                                                     }))
    }

    function primaryAction(item) {
        if (item.onlyMenu === true || (item.hasMenu && typeof item.activate !== "function")) {
            openMenu(item)
            return
        }
        service.activate(item)
    }

    Row {
        id: iconRow
        height: parent.height
        spacing: 0

        Repeater {
            model: ScriptModel {
                values: root.items
                comparisonMode: ObjectComparison.Identity
            }

            Item {
                id: entry
                required property var modelData
                required property int index
                readonly property real leadingInset: index === 0 ? root.edgeInset : 0
                readonly property real trailingInset: index === root.items.length - 1
                                                      ? root.edgeInset : 0
                readonly property string iconSource: String(modelData.icon || "")
                readonly property bool attention: root.service.statusOf(modelData) === "attention"
                readonly property bool hovered: pointer.containsMouse
                readonly property bool menuOpen: root.panelOpen && root.menuItemId !== ""
                                                 && root.menuItemId === String(modelData.id || "")

                width: leadingInset + root.slotExtent + trailingInset
                height: iconRow.height
                Accessible.role: Accessible.Button
                Accessible.name: root.service.tooltipFor(modelData)

                Item {
                    id: key
                    x: entry.leadingInset
                    width: root.slotExtent
                    height: parent.height

                    Ui.ShellBarKey {
                        theme: root.theme
                        pressed: pointer.pressed
                        hovered: entry.hovered
                        selected: entry.menuOpen
                    }
                }

                Image {
                    id: trayImage
                    anchors.centerIn: key
                    width: root.iconExtent
                    height: root.iconExtent
                    visible: entry.iconSource !== "" && status === Image.Ready
                    source: entry.iconSource
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: Math.round(width * Screen.devicePixelRatio)
                    sourceSize.height: Math.round(height * Screen.devicePixelRatio)
                    smooth: true
                }

                Ui.ShellIcon {
                    anchors.centerIn: key
                    visible: !trayImage.visible
                    theme: root.theme
                    name: String(entry.modelData.iconName || "circle")
                    sizeRole: "small"
                    role: entry.attention ? "warning" : "secondary"
                }

                Rectangle {
                    visible: entry.attention
                    width: root.theme.metrics.spaceUnit + 1
                    height: width
                    radius: width / 2
                    x: Math.round(key.x + key.width / 2 + root.iconExtent / 2 - width / 2)
                    y: Math.round(parent.height / 2 - root.iconExtent / 2 - height / 4)
                    color: root.theme.semantic.status.warning
                }

                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.hoveredTooltip = root.service.tooltipFor(entry.modelData)
                    onExited: if (root.hoveredTooltip === root.service.tooltipFor(entry.modelData))
                                  root.hoveredTooltip = ""
                    onClicked: function (mouse) {
                        if (mouse.button === Qt.RightButton)
                            root.openMenu(entry.modelData)
                        else if (mouse.button === Qt.MiddleButton)
                            root.service.secondaryActivate(entry.modelData)
                        else
                            root.primaryAction(entry.modelData)
                    }
                    onWheel: function (wheel) {
                        var horizontal = wheel.angleDelta.x !== 0 && wheel.angleDelta.y === 0
                        root.service.scroll(entry.modelData, horizontal ? wheel.angleDelta.x :
                                                                          wheel.angleDelta.y,
                                            horizontal)
                    }
                }
            }
        }
    }

    Rectangle {
        objectName: "stillsuit-tray-leading-divider"
        visible: !root.collapsed
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: root.dividerHeight
        color: root.theme.component.bar.separator
    }

    Rectangle {
        objectName: "stillsuit-tray-trailing-divider"
        visible: !root.collapsed
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: root.dividerHeight
        color: root.theme.component.bar.separator
    }
}
