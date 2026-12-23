pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import "../../../ui" as Ui

FocusScope {
    id: root

    readonly property bool hostedMenu: true
    required property var context
    required property var service

    readonly property var theme: context.theme
    readonly property bool reducedMotion: Boolean(context.settings && context.settings.values
                                                  && context.settings.values.reducedMotion)
    readonly property real unit: theme.metrics.spaceUnit
    readonly property real rowHeight: theme.metrics.rowHeight
    readonly property real rowInset: unit * 3 - 1
    readonly property real plateInset: unit * 2
    readonly property real searchInset: unit * 4 + 2
    readonly property real searchHeight: rowHeight + unit * 2
    readonly property real hintHeight: unit * 7 + 1
    readonly property real plateGap: unit * 2 + 2
    readonly property real ruleHeight: 1 + unit * 2
    readonly property real maxVisibleRows: 8.5
    readonly property real availableHeight: Window.height - (parent ? parent.y : 0) - y - unit
    readonly property real previewInset: unit * 2
    readonly property real clipboardChromeHeight: searchHeight + plateGap + plateInset * 2 + (
                                                      bannerText !== "" ? rowHeight + unit : 0)
                                                  + ruleHeight + hintHeight
    readonly property int clipboardVisibleRows: {
        const room = availableHeight - clipboardChromeHeight
        return Math.max(2, Math.floor(Math.min(maxVisibleRows, room / rowHeight)))
    }
    readonly property bool clipboardView: service.clipboardActive
    readonly property bool compactView: viewName === "power" || viewName === "profiles"
    readonly property real standardWidth: unit * 140
    readonly property real connectionsWidth: unit * 120
    readonly property real compactWidth: unit * 64
    readonly property real clipboardWidth: unit * 232
    readonly property bool clipboardProblem: clipboardView && (service.clipboardStatus === "error"
                                                               || (service.clipboardStatus
                                                                   === "degraded"
                                                                   && service.clipboardError
                                                                   !== ""))
    readonly property var selectedRow: service.selectedRow
    readonly property string selectedKey: selectedRow ? String(selectedRow.key) : ""
    readonly property var keyedRows: {
        var rows = service.rows
        var keys = []
        var byKey = {}
        for (let index = 0; index < rows.length; index++) {
            keys.push(String(rows[index].key))
            byKey[rows[index].key] = rows[index]
        }
        return {
            keys: keys,
            rows: byKey
        }
    }
    readonly property string bannerText: service.actionError !== "" ? service.actionError :
                                                                      !clipboardProblem ? "" :
                                                                                          service.clipboardError
                                                                                          !== "" ? service.clipboardError :
                                                                                                   "Clipboard history is unavailable"
    readonly property bool bannerDanger: service.actionError !== "" || service.clipboardStatus
                                         === "error"
    readonly property var previewData: clipboardView && selectedRow && selectedRow.preview
                                       ? selectedRow.preview : null
    readonly property bool imagesOnly: clipboardView && service.clipboardImagesOnly
    readonly property bool previewShown: clipboardView && service.rows.length > 0
    readonly property real listHeight: previewShown ? rowHeight * clipboardVisibleRows :
                                                      service.rows.length === 0 ? rowHeight * 2 :
                                                                                  Math.min(service.rows.length,
                                                                                           maxVisibleRows)
                                                                                  * rowHeight
    readonly property var emptyState: emptyStateFor()
    readonly property var modeIcons: ({
                                          combi: "apps",
                                          windows: "window",
                                          power: "power",
                                          profiles: "layers",
                                          clipboard: "clipboard",
                                          remmina: "monitor",
                                          files: "folder"
                                      })
    readonly property var placeholders: ({
                                             combi: "Search applications",
                                             windows: "Switch to a window",
                                             power: "Power",
                                             profiles: "Switch profile",
                                             clipboard: "Search clipboard history",
                                             remmina: "Search connections, groups, or servers",
                                             files: "Search files"
                                         })
    readonly property string viewName: service.prefixProvider !== "" ? service.prefixProvider :
                                                                       service.mode

    implicitWidth: clipboardView ? clipboardWidth : viewName === "remmina" ? connectionsWidth :
                                                                             compactView
                                                                             ? compactWidth :
                                                                               standardWidth
    implicitHeight: plates.implicitHeight
    visible: false

    function open(payloadJson) {
        service.open(payloadJson)
        field.text = service.query
        field.forceActiveFocus()
        pointerGate.reset()
        list.positionViewAtBeginning()
    }

    function close() {
        service.close()
    }

    function keepOpenOnToggle(payloadJson) {
        return service.opened && service.requestedMode(payloadJson) !== service.mode
    }

    function dismiss() {
        context.actions.surfaceClose(service.pluginId)
    }

    function activateSelected() {
        service.activate(service.selectedIndex, service.selectedAction ? service.selectedAction.id :
                                                                         "")
    }

    function handleKey(event) {
        var control = (event.modifiers & Qt.ControlModifier) !== 0
        var shift = (event.modifiers & Qt.ShiftModifier) !== 0
        if (event.key === Qt.Key_Up || (control && event.key === Qt.Key_K))
            service.move(-1)
        else if (event.key === Qt.Key_Down || (control && event.key === Qt.Key_J))
            service.move(1)
        else if (event.key === Qt.Key_PageUp)
            service.move(-service.pageSize)
        else if (event.key === Qt.Key_PageDown)
            service.move(service.pageSize)
        else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && shift))
            service.cycleAction(-1)
        else if (event.key === Qt.Key_Tab)
            service.cycleAction(1)
        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && control)
            service.cycleAction(1)
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            activateSelected()
        else if (control && event.key === Qt.Key_D) {
            if (selectedRow && selectedRow.provider === "clipboard")
                service.activate(service.selectedIndex, shift ? "clear" : "remove")
        } else if (control && event.key === Qt.Key_I) {
            service.toggleClipboardImages()
            list.positionViewAtBeginning()
        } else if (event.key === Qt.Key_Escape)
            dismiss()
        else
            return
        event.accepted = true
    }

    function escaped(text) {
        return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    }

    function highlighted(text, positions) {
        var value = String(text || "")
        if (!positions || positions.length === 0)
            return escaped(value)
        var marked = {}
        for (let p = 0; p < positions.length; p++)
            marked[positions[p]] = true
        var open = "<font color=\"" + String(theme.semantic.accent.primary) + "\"><b>"
        var result = ""
        var run = ""
        var inRun = false
        for (let index = 0; index < value.length; index++) {
            const hit = marked[index] === true
            if (hit !== inRun) {
                result += inRun ? open + escaped(run) + "</b></font>" : escaped(run)
                run = ""
                inRun = hit
            }
            run += value.charAt(index)
        }
        return result + (inRun ? open + escaped(run) + "</b></font>" : escaped(run))
    }

    function fileUrl(path) {
        var value = String(path || "")
        return value.charAt(0) === "/" ? "file://" + value.split("/").map(encodeURIComponent).join(
                                             "/") : ""
    }

    function rowIcon(row) {
        if (!row)
            return ""
        return row.provider === "windows" ? service.iconForAppId(row.icon || row.appId) : String(
                                                row.icon || "")
    }

    function shellIconName(row) {
        var icon = row ? String(row.icon || "") : ""
        return icon.indexOf("shell:") === 0 ? icon.slice(6) : ""
    }

    function rowDetail(row) {
        if (!row)
            return ""
        var detail = String(row.subtext || "")
        if (row.current !== true || detail.indexOf("Current") === 0)
            return detail
        return detail !== "" ? "Current · " + detail : "Current"
    }

    function emptyStateFor() {
        if (service.busy)
            return service.connectionsBusy ? emptyEntry("window", "Loading connections…", "") :
                                             service.filesBusy ? emptyEntry("folder",
                                                                            "Searching files…", "") :
                                                                 emptyEntry("calculator",
                                                                            "Calculating…", "")
        if (service.prefixProvider === "files" && service.query.slice(1).trim() === "")
            return emptyEntry("folder", "Search files", "File names under " + service.searchRoot
                              + ", or a folder: downloads/*.pdf")
        if (clipboardView && service.query.replace(/^:/, "").trim() === "")
            return imagesOnly ? emptyEntry("image", "No images in clipboard history",
                                           "Ctrl+I shows every entry.") : emptyEntry("clipboard",
                                                                                     "Clipboard history is empty",
                                                                                     "")
        if (viewName === "remmina" && service.query.replace(/^>/, "").trim() === "")
            return emptyEntry("window", "No saved Remmina connections", "")
        return emptyEntry("search", "No matches", "Try a shorter search.")
    }

    function emptyEntry(icon, title, detail) {
        return {
            icon: icon,
            title: title,
            detail: detail
        }
    }

    ListModel {
        id: resultKeys
        readonly property var keys: root.keyedRows.keys

        onKeysChanged: {
            const positions = Object.create(null)
            for (let i = 0; i < keys.length; i++)
                positions[keys[i]] = i
            let next = keys.length
            for (let i = count - 1; i >= 0; i--) {
                const position = positions[get(i).rowKey]
                if (position !== undefined && position < next)
                    next = position
                else
                    remove(i)
            }
            for (let i = 0; i < keys.length; i++) {
                if (i >= count || get(i).rowKey !== keys[i])
                    insert(i, {
                               rowKey: keys[i]
                           })
            }
        }
    }

    Connections {
        target: root.service
        function onSelectedIndexChanged() {
            Qt.callLater(root.revealSelection)
        }
        function onRowsChanged() {
            Qt.callLater(root.revealSelection)
        }
    }

    function revealSelection() {
        if (service.opened && service.selectedIndex >= 0 && service.selectedIndex < list.count)
            list.positionViewAtIndex(service.selectedIndex, ListView.Contain)
    }

    Ui.PointerMoveGate {
        id: pointerGate
        referenceItem: root
    }

    ColumnLayout {
        id: plates
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: root.plateGap

        Ui.ShellPlate {
            id: searchPlate
            objectName: "launcher-search-plate"
            Layout.fillWidth: true
            Layout.preferredHeight: root.searchHeight
            theme: root.theme

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: root.searchInset
                anchors.rightMargin: root.searchInset
                spacing: root.unit * 3

                SearchField {
                    id: field
                    objectName: "launcher-field"
                    Layout.fillWidth: true
                    focus: true
                    theme: root.theme
                    iconName: root.imagesOnly ? "image" : root.modeIcons[root.viewName] || "search"
                    placeholderText: root.imagesOnly ? "Search clipboard images" :
                                                       root.placeholders[root.viewName] || "Search"
                    accessibleName: "Launcher search"
                    onTextChanged: root.service.setQuery(text)
                    onKeyPressed: event => root.handleKey(event)
                }

                Ui.ShellText {
                    objectName: "launcher-filter"
                    visible: root.imagesOnly
                    theme: root.theme
                    text: "Images"
                    sizeRole: "caption"
                    role: "accent"
                    font.weight: root.theme.typography.weightMedium
                }

                Ui.ShellBusyIndicator {
                    visible: root.service.busy
                    theme: root.theme
                    reducedMotion: root.reducedMotion
                    sizeRole: "small"
                }
            }
        }

        Ui.ShellPlate {
            id: resultsPlate
            objectName: "launcher-results-plate"
            Layout.fillWidth: true
            Layout.preferredHeight: results.implicitHeight + root.plateInset * 2
            theme: root.theme
            companion: true

            ColumnLayout {
                id: results
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: root.plateInset
                spacing: 0

                Item {
                    id: statusRow
                    objectName: "launcher-status-row"
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.rowHeight
                    Layout.bottomMargin: root.unit
                    visible: root.bannerText !== ""

                    Rectangle {
                        anchors.fill: parent
                        radius: root.theme.metrics.radiusMedium
                        color: root.bannerDanger ? root.theme.semantic.surface.danger :
                                                   "transparent"
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: root.rowInset
                        anchors.rightMargin: root.rowInset
                        spacing: root.unit * 3

                        Ui.ShellIcon {
                            theme: root.theme
                            name: root.bannerDanger ? "danger" : "warning"
                            role: root.bannerDanger ? "danger" : "warning"
                            sizeRole: "small"
                        }

                        Ui.ShellText {
                            objectName: "launcher-status-text"
                            Layout.fillWidth: true
                            theme: root.theme
                            elide: Text.ElideMiddle
                            textFormat: Text.PlainText
                            text: root.bannerText
                            sizeRole: "caption"
                            role: root.bannerDanger ? "danger" : "warning"
                        }
                    }
                }

                Item {
                    id: listArea
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.listHeight

                    ListView {
                        id: list
                        objectName: "launcher-results"
                        anchors.left: parent.left
                        anchors.right: root.previewShown ? splitRule.left : parent.right
                        anchors.rightMargin: root.previewShown ? root.previewInset : 0
                        anchors.top: parent.top
                        height: root.listHeight
                        clip: true
                        reuseItems: true
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: contentHeight > height
                        model: resultKeys
                        delegate: resultRow

                        Controls.ScrollBar.vertical: Ui.ShellScrollBar {
                            objectName: "launcher-scrollbar"
                            theme: root.theme
                        }
                    }

                    RowLayout {
                        objectName: "launcher-empty-state"
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: root.rowInset
                        anchors.rightMargin: root.rowInset
                        anchors.topMargin: root.unit * 3
                        visible: root.service.rows.length === 0
                        spacing: root.unit * 3

                        Ui.ShellIcon {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 1
                            theme: root.theme
                            name: root.emptyState.icon
                            role: "secondary"
                            sizeRole: "small"
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            Ui.ShellText {
                                objectName: "launcher-empty"
                                Layout.fillWidth: true
                                theme: root.theme
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: root.emptyState.title
                                sizeRole: "label"
                            }

                            Ui.ShellText {
                                Layout.fillWidth: true
                                visible: text !== ""
                                theme: root.theme
                                elide: Text.ElideMiddle
                                textFormat: Text.PlainText
                                text: root.emptyState.detail
                                sizeRole: "caption"
                                role: "secondary"
                            }
                        }
                    }

                    Rectangle {
                        id: splitRule
                        visible: root.previewShown
                        x: Math.round(parent.width * 0.43)
                        y: root.previewInset
                        width: 1
                        height: parent.height - root.previewInset * 2
                        color: root.theme.semantic.outline.default
                    }

                    Item {
                        id: preview
                        objectName: "launcher-preview"
                        anchors.left: splitRule.right
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: root.previewInset
                        visible: root.previewShown
                        clip: true

                        Ui.ShellScrollArea {
                            id: textPreview
                            objectName: "launcher-text-scroll"
                            anchors.fill: parent
                            anchors.leftMargin: root.rowInset
                            anchors.rightMargin: root.unit
                            anchors.topMargin: root.previewInset
                            anchors.bottomMargin: root.previewInset
                            theme: root.theme
                            maximumHeight: height
                            visible: !!root.previewData && root.previewData.kind === "text"
                            contentHeight: previewText.implicitHeight

                            Ui.ShellText {
                                id: previewText
                                objectName: "launcher-text-preview"
                                width: textPreview.width - root.unit * 3
                                theme: root.theme
                                role: "secondary"
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                                text: textPreview.visible ? String(root.previewData.text || "") : ""
                                onTextChanged: textPreview.contentY = 0
                            }
                        }

                        Image {
                            id: imagePreview
                            objectName: "launcher-image-preview"
                            anchors.fill: parent
                            anchors.leftMargin: root.rowInset
                            anchors.rightMargin: root.rowInset
                            anchors.topMargin: root.previewInset
                            anchors.bottomMargin: root.previewInset
                            visible: !!root.previewData && root.previewData.kind === "image"
                            source: visible ? root.fileUrl(root.previewData.path) : ""
                            asynchronous: true
                            fillMode: Image.Pad
                            horizontalAlignment: Image.AlignHCenter
                            verticalAlignment: Image.AlignVCenter
                            sourceSize.width: Math.ceil(width)
                            sourceSize.height: Math.ceil(height)
                        }

                        Ui.ShellText {
                            anchors.left: parent.left
                            anchors.leftMargin: root.rowInset
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !root.previewData || (imagePreview.visible
                                                           && imagePreview.status === Image.Error)
                            theme: root.theme
                            text: root.previewData ? "Image unavailable" : "Nothing selected"
                            role: "muted"
                            sizeRole: "caption"
                        }
                    }
                }

                Rule {}

                RowLayout {
                    id: hints
                    objectName: "launcher-hints"
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.hintHeight
                    Layout.leftMargin: root.rowInset
                    Layout.rightMargin: root.rowInset
                    spacing: root.unit * 4
                    readonly property var actions: root.selectedRow && root.selectedRow.actions
                                                   ? root.selectedRow.actions : []
                    readonly property int armed: root.service.actionIndex
                    readonly property var nextAction: actions.length > 1 ? actions[(armed + 1)
                                                                                   % actions.length] :
                                                                           null
                    readonly property bool removable: !!root.selectedRow
                                                      && root.selectedRow.provider === "clipboard"

                    Hint {
                        visible: hints.actions.length > 0
                        keys: "↵"
                        label: root.service.selectedAction ? root.service.selectedAction.label : ""
                    }
                    Hint {
                        visible: hints.nextAction !== null && !(hints.removable && (
                                                                    hints.nextAction.id
                                                                    === "remove"
                                                                    || hints.nextAction.id
                                                                    === "clear"))
                        keys: "Tab"
                        label: hints.nextAction ? hints.nextAction.label : ""
                    }
                    Hint {
                        visible: hints.removable
                        keys: "Ctrl+D"
                        label: "Delete"
                    }
                    Hint {
                        visible: hints.removable
                        keys: "Ctrl+Shift+D"
                        label: "Clear history"
                    }
                    Hint {
                        visible: root.clipboardView
                        keys: "Ctrl+I"
                        label: root.imagesOnly ? "All items" : "Images only"
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    Hint {
                        keys: "Esc"
                        label: "Close"
                    }
                }
            }
        }
    }

    component Rule: Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: root.rowInset
        Layout.rightMargin: root.rowInset
        Layout.topMargin: root.unit
        Layout.bottomMargin: root.unit
        implicitHeight: 1
        color: root.theme.semantic.outline.subtle
    }

    component Hint: Row {
        id: hint
        property string keys: ""
        property string label: ""
        spacing: root.unit + 2

        Ui.ShellText {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            text: hint.keys
            sizeRole: "caption"
            font.weight: root.theme.typography.weightMedium
        }

        Ui.ShellText {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            text: hint.label
            sizeRole: "caption"
            role: "secondary"
        }
    }

    Component {
        id: resultRow

        Item {
            id: rowItem
            objectName: "launcher-row"
            required property int index
            required property string rowKey
            readonly property var row: root.keyedRows.rows[rowKey] || null
            readonly property bool selected: rowKey === root.selectedKey
            readonly property string shellIcon: root.shellIconName(row)
            readonly property string detail: root.rowDetail(row)
            readonly property real textStart: icon.x + icon.width + root.unit * 3
            readonly property real detailRoom: Math.max(width * 0.42, width - textStart - root.rowInset
                                                        - label.implicitWidth - root.unit * 4)
            width: ListView.view ? ListView.view.width : 0
            height: root.rowHeight

            Rectangle {
                objectName: "launcher-row-highlight"
                anchors.fill: parent
                anchors.topMargin: 1
                anchors.bottomMargin: 1
                radius: root.theme.metrics.radiusMedium
                color: root.theme.component.panel.rowSelected
                visible: rowItem.selected
            }

            Item {
                id: icon
                x: root.rowInset
                anchors.verticalCenter: parent.verticalCenter
                width: root.theme.metrics.iconLarge
                height: root.theme.metrics.iconLarge

                Ui.ShellAppIcon {
                    id: appIcon
                    objectName: "launcher-row-app-icon"
                    anchors.centerIn: parent
                    visible: rowItem.shellIcon === ""
                    theme: root.theme
                    icon: visible ? root.rowIcon(rowItem.row) : ""
                    fallbackLabel: rowItem.row ? String(rowItem.row.text || "") : ""
                    sizeRole: "large"
                    themeCheckAllowed: Window.active
                }

                Ui.ShellIcon {
                    objectName: "launcher-row-shell-icon"
                    anchors.centerIn: parent
                    visible: rowItem.shellIcon !== ""
                    theme: root.theme
                    source: visible && rowItem.row?.provider === "profiles"
                            && rowItem.row.profileId === "moberg" ? (Ui.IconCache.mobergLogo ?? "") :
                                                                    ""
                    name: visible ? rowItem.shellIcon : "circle"
                    role: "secondary"
                    sizeRole: "small"
                }
            }

            Ui.ShellText {
                id: label
                objectName: "launcher-row-label"
                x: rowItem.textStart
                width: Math.max(0, (detailText.visible ? detailText.x - root.unit * 4 :
                                                         rowItem.width - root.rowInset) - x)
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                textFormat: Text.StyledText
                elide: Text.ElideRight
                maximumLineCount: 1
                text: rowItem.row ? root.highlighted(rowItem.row.text, rowItem.row.positions) : ""
                sizeRole: "label"
            }

            Ui.ShellText {
                id: detailText
                objectName: "launcher-row-detail"
                anchors.right: parent.right
                anchors.rightMargin: root.rowInset
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, rowItem.detailRoom)
                visible: rowItem.detail !== ""
                theme: root.theme
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                maximumLineCount: 1
                textFormat: Text.PlainText
                text: rowItem.detail
                sizeRole: "caption"
                role: "secondary"
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: mouse => {
                    if (pointerGate.moved(rowItem, mouse))
                        root.service.select(rowItem.index)
                }
                onClicked: root.service.activate(rowItem.index, "")
            }
        }
    }
}
