pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Stillsuit.Ui as Ui

Item {
    id: root
    readonly property bool hostedPanel: true
    implicitWidth: Math.max(minimumWidth, Math.min(maximumWidth, contentWidth + padding * 2))
    implicitHeight: menuColumn.implicitHeight + padding * 2
    visible: false

    required property var context
    required property var service
    required property var screen
    required property string outputId

    readonly property var theme: context.theme
    readonly property int unit: theme.metrics.spaceUnit
    readonly property int padding: Math.round(unit * 1.5)
    readonly property int rowHeight: unit * 8
    readonly property int rowInset: Math.round(unit * 2.5)
    readonly property int minimumWidth: unit * 51
    readonly property int maximumWidth: unit * 80
    readonly property int maximumRows: 14
    property real contentWidth: 0
    property bool windowPage: false
    readonly property bool showingWindows: windowPage || (!hasMenu && activeWindows.length > 0)
    property var activeItem: null
    readonly property string activeTitle: service ? service.tooltipFor(activeItem) : ""
    readonly property var activeWindows: submenuDepth === 0 && service && activeItem ? service.windowsFor(
                                                                                           activeItem) :
                                                                                       []
    readonly property bool hasMenu: activeItem !== null && Boolean(activeItem.hasMenu)
                                    && activeItem.menu !== null && activeItem.menu !== undefined

    property var submenuStack: []
    readonly property int submenuDepth: submenuStack.length
    readonly property string currentTitle: submenuDepth > 0 ? submenuStack[submenuDepth - 1].title :
                                                              ""
    readonly property var currentChildren: submenuDepth > 0 ? submenuStack[submenuDepth
                                                                           - 1].opener.children :
                                                              rootOpener.children
    readonly property int settleMs: 250
    property real settleUntil: 0

    function open(payloadJson) {
        var payload = {}
        try {
            payload = JSON.parse(payloadJson || "{}") || {}
        } catch (error) {
            payload = {}
        }
        resetMenu()
        activeItem = service ? service.itemById(payload.itemId) : null
        Qt.callLater(measure)
    }

    function close() {
        resetMenu()
        activeItem = null
    }

    function resetMenu() {
        settleUntil = 0
        windowPage = false
        menuScroll.contentY = 0
        var openers = submenuStack
        submenuStack = []
        for (var index = openers.length - 1; index >= 0; index--)
            openers[index].opener.destroy()
    }

    function settle() {
        settleUntil = Date.now() + settleMs
    }

    function clickAllowed() {
        return Date.now() >= settleUntil
    }

    function enterSubmenu(entry, title) {
        var opener = submenuOpenerComponent.createObject(root, {
                                                             menu: entry
                                                         })
        if (!opener)
            return
        menuScroll.contentY = 0
        var stack = submenuStack.slice()
        stack.push({
                       opener: opener,
                       title: title
                   })
        submenuStack = stack
        settle()
    }

    function leaveSubmenu() {
        if (submenuStack.length === 0)
            return
        menuScroll.contentY = 0
        var stack = submenuStack.slice()
        var top = stack.pop()
        submenuStack = stack
        top.opener.destroy()
        settle()
    }

    function trigger(entry) {
        entry.triggered()
        context.actions.surfaceClose("stillsuit.tray")
    }

    function measure() {
        var widest = 0
        var repeater = showingWindows ? windowRepeater : rowRepeater
        for (var index = 0; index < repeater.count; index++) {
            var row = repeater.itemAt(index)
            if (row && row.height > 0)
                widest = Math.max(widest, row.naturalWidth)
        }
        contentWidth = widest
    }

    function showWindows(value) {
        windowPage = value
        menuScroll.contentY = 0
        settle()
    }

    onShowingWindowsChanged: Qt.callLater(measure)

    function windowLabel(window) {
        var title = String(window && window.title || "").trim()
        return title !== "" ? title : String(window && window.app_id || "window")
    }

    function workspaceLabel(window) {
        var rows = context && context.compositor ? (context.compositor.workspaces || []) : []
        for (var index = 0; index < rows.length; index++) {
            var workspace = rows[index]
            if (workspace && String(workspace.id) === String(window.workspace_id))
                return String(workspace.name || workspace.idx || "")
        }
        return ""
    }

    function raise(window) {
        service.focusWindow(window)
        context.actions.surfaceClose("stillsuit.tray")
    }

    function rowHidden(entry, index) {
        if (!entry)
            return true
        if (submenuDepth > 0)
            return false
        var text = String(entry.text || "").toLowerCase()
        if (index === 0 && !entry.enabled && !entry.hasChildren && text === activeTitle.toLowerCase(
                    ))
            return true
        if (!entry.isSeparator || index > 1)
            return false
        if (index === 0)
            return true
        var first = currentChildren && currentChildren.values ? currentChildren.values[0] : null
        return !!first && rowHidden(first, 0)
    }

    Component {
        id: submenuOpenerComponent
        QsMenuOpener {}
    }

    QsMenuOpener {
        id: rootOpener
        menu: root.hasMenu ? root.activeItem.menu : null
    }

    Ui.ShellPlate {
        anchors.fill: parent
        theme: root.theme
        radius: root.theme.metrics.radiusMedium

        MouseArea {
            anchors.fill: parent
        }
    }

    Column {
        id: menuColumn
        anchors.centerIn: parent
        width: parent.width - root.padding * 2

        MenuRow {
            id: back
            visible: root.windowPage || root.submenuDepth > 0
            label: root.windowPage ? "Windows" : root.currentTitle
            symbol: "chevron-left"
            accessibleName: "Back from " + label
            onActivated: {
                if (root.clickAllowed()) {
                    if (root.windowPage)
                        root.showWindows(false)
                    else
                        root.leaveSubmenu()
                }
            }
        }

        Divider {
            visible: back.visible
        }

        Ui.ShellScrollArea {
            id: menuScroll
            width: parent.width
            theme: root.theme
            maximumHeight: root.rowHeight * root.maximumRows
            contentHeight: rows.implicitHeight

            Column {
                id: rows
                width: menuScroll.width

                MenuRow {
                    id: windows
                    objectName: "tray-windows"
                    visible: root.hasMenu && root.activeWindows.length > 0 && !root.windowPage
                    symbol: "window"
                    label: "Windows"
                    trailing: "chevron-right"
                    onActivated: if (root.clickAllowed())
                                     root.showWindows(true)
                }

                Repeater {
                    id: windowRepeater
                    model: root.showingWindows ? root.activeWindows : []
                    onCountChanged: Qt.callLater(root.measure)

                    MenuRow {
                        required property var modelData
                        readonly property string workspace: root.workspaceLabel(modelData)
                        label: root.windowLabel(modelData)
                        hint: workspace === "" ? "" : "WS " + workspace
                        symbol: "window"
                        selected: Boolean(modelData.is_focused)
                        onActivated: if (root.clickAllowed())
                                         root.raise(modelData)
                    }
                }

                Repeater {
                    id: rowRepeater
                    model: root.showingWindows ? null : root.currentChildren
                    onCountChanged: Qt.callLater(root.measure)

                    MenuRow {
                        id: entry
                        required property var modelData
                        required property int index
                        readonly property bool checked: modelData.checkState === Qt.Checked
                        readonly property bool nested: Boolean(modelData.hasChildren)
                        visible: !root.rowHidden(modelData, index)
                        separator: Boolean(modelData.isSeparator)
                        label: String(modelData.text || "")
                        imageSource: String(modelData.icon || "")
                        trailing: nested ? "chevron-right" : checked ? "check" : ""
                        enabled: Boolean(modelData.enabled)
                        Accessible.checkable: modelData.buttonType !== undefined
                                              && modelData.buttonType !== QsMenuButtonType.None
                        Accessible.checked: checked
                        onActivated: {
                            if (!root.clickAllowed())
                                return
                            if (nested)
                                root.enterSubmenu(modelData, label)
                            else
                                root.trigger(modelData)
                        }
                    }
                }

                Ui.ShellEmptyRow {
                    visible: !windows.visible && !windowRepeater.count && !rowRepeater.count
                    width: parent.width
                    theme: root.theme
                    text: !root.activeItem ? "Tray item is gone" : root.windowPage
                                             ? "No open windows" : "No menu"
                }
            }
        }
    }

    component Divider: Item {
        width: parent.width
        height: root.insetHeight
        Rectangle {
            anchors.centerIn: parent
            width: parent.width - root.unit * 4
            height: 1
            color: root.theme.semantic.outline.subtle
        }
    }

    readonly property int insetHeight: root.rowInset + 1

    component MenuRow: Ui.ShellAction {
        id: item
        required property string label
        property string hint: ""
        property string symbol: ""
        property string imageSource: ""
        property string trailing: ""
        property bool separator: false
        property bool selected: false
        readonly property int naturalWidth: separator ? 0 : Math.ceil(title.implicitWidth
                                                                      + root.rowInset * 2
                                                                      + leadingSpace
                                                                      + trailingSpace)
        readonly property int leadingSpace: symbol !== "" || imageSource !== ""
                                            ? root.theme.metrics.iconSmall + root.rowInset : 0
        readonly property int trailingSpace: trailing !== "" ? root.theme.metrics.iconSmall
                                                               + root.rowInset : hint !== ""
                                                               ? Math.min(note.implicitWidth,
                                                                          root.unit * 20)
                                                                 + root.rowInset : 0

        width: parent.width
        height: separator ? root.insetHeight : root.rowHeight
        interactive: !separator
        accessibleName: label + (hint !== "" ? ", " + hint : "")
        Accessible.role: Accessible.MenuItem
        Accessible.name: accessibleName
        Accessible.ignored: separator
        onNaturalWidthChanged: Qt.callLater(root.measure)

        Divider {
            visible: item.separator
        }
        Rectangle {
            visible: !item.separator
            anchors.fill: parent
            anchors.topMargin: 1
            anchors.bottomMargin: 1
            radius: root.theme.metrics.radiusSmall
            color: item.pressed ? root.theme.semantic.surface.pressed : item.enabled && item.hovered
                                  ? root.theme.component.panel.rowHover : item.selected
                                    ? root.theme.component.panel.rowSelected : "transparent"
            border.width: item.focusVisible ? 1 : 0
            border.color: root.theme.semantic.outline.focus
        }
        Ui.ShellIcon {
            visible: item.leadingSpace > 0 && !item.separator
            anchors.left: parent.left
            anchors.leftMargin: root.rowInset
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            source: item.imageSource
            name: item.symbol || "circle"
            sizeRole: "small"
            role: item.enabled ? "secondary" : "disabled"
        }
        Ui.ShellText {
            id: title
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: root.rowInset + item.leadingSpace
            anchors.rightMargin: root.rowInset + item.trailingSpace
            anchors.verticalCenter: parent.verticalCenter
            visible: !item.separator
            theme: root.theme
            text: item.label
            textFormat: Text.PlainText
            role: item.enabled ? "primary" : "disabled"
            elide: Text.ElideRight
        }
        Ui.ShellText {
            id: note
            anchors.right: parent.right
            anchors.rightMargin: root.rowInset
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.unit * 20)
            theme: root.theme
            text: item.hint
            textFormat: Text.PlainText
            role: "secondary"
            sizeRole: "caption"
            elide: Text.ElideRight
        }
        Ui.ShellIcon {
            visible: item.trailing !== "" && !item.separator
            anchors.right: parent.right
            anchors.rightMargin: root.rowInset
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            name: item.trailing || "circle"
            sizeRole: "small"
            role: !item.enabled ? "disabled" : item.trailing === "check" ? "accent" : "secondary"
        }
    }
}
