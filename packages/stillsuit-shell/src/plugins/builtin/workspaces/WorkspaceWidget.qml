import QtQuick
import QtQuick.Layouts
import Quickshell

Item {
    id: root

    required property var context
    required property string outputId

    readonly property var workspaces: workspacesForOutput(context.compositor.workspaces || [],
                                                          outputId)
    readonly property var workspaceKeys: workspaceKeysFor(workspaces)
    readonly property var activeWorkspace: activeWorkspaceForOutput(workspaces)
    property var requestedWorkspaceIds: []
    readonly property var displayedWorkspace: displayedWorkspaceFor(workspaces, activeWorkspace,
                                                                    requestedWorkspaceIds)
    readonly property var columnState: columnStateForWorkspace(context.compositor.windows || [],
                                                               displayedWorkspace)
    readonly property int columns: columnState.count
    readonly property int focusedColumn: columnState.focused
    readonly property string accessibleName: "Workspaces and Niri columns on " + outputId
    readonly property bool inlineLayout: workspaceStrip.parent === contentRow && separator.parent
                                         === contentRow && columnStrip.parent === contentRow
    readonly property int wheelStepDelta: 120
    property int wheelRemainder: 0

    onActiveWorkspaceChanged: settleRequests()

    implicitWidth: contentRow.implicitWidth
    implicitHeight: context.theme.metrics.barHeight

    RowLayout {
        id: contentRow

        anchors.centerIn: parent
        spacing: 8

        Row {
            id: workspaceStrip

            spacing: 2

            Repeater {
                model: ScriptModel {
                    values: root.workspaceKeys.keys
                }

                Item {
                    required property var modelData
                    readonly property var workspace: root.workspaceKeys.rows[modelData] || null
                    readonly property bool active: !!workspace && !!root.displayedWorkspace
                                                   && String(workspace.id) === String(
                                                       root.displayedWorkspace.id)
                    readonly property bool urgent: !!workspace && workspace.is_urgent === true
                    readonly property int workspaceNumber: Number(workspace && workspace.idx || 0)

                    width: 16
                    height: 18

                    function activate() {
                        if (!active)
                            root.requestWorkspace(workspace)
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: parent.active ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onClicked: parent.activate()
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: root.context.theme.metrics.radiusSmall
                        color: root.context.theme.component.bar.workspaceActive
                        opacity: parent.active ? 0.30 : 0
                    }

                    Text {
                        anchors.centerIn: parent
                        text: parent.workspaceNumber > 0 ? String(parent.workspaceNumber) : "?"
                        color: parent.active ? root.context.theme.component.bar.workspaceActive :
                                               parent.urgent
                                               ? root.context.theme.semantic.status.danger :
                                                 root.context.theme.component.bar.workspaceIdle
                        font.family: root.context.theme.typography.monoFamily
                        font.pixelSize: root.context.theme.typography.captionSize
                        font.weight: parent.active || parent.urgent
                                     ? root.context.theme.typography.weightBold :
                                       root.context.theme.typography.weightMedium
                        renderType: Text.NativeRendering
                    }
                }
            }
        }

        Rectangle {
            id: separator

            visible: root.workspaces.length > 0
            Layout.preferredWidth: 1
            Layout.preferredHeight: 18
            color: root.context.theme.component.bar.separator
        }

        Row {
            id: columnStrip

            spacing: 4

            Repeater {
                model: root.columns

                Rectangle {
                    required property int index
                    readonly property bool focused: index + 1 === root.focusedColumn

                    width: focused ? 15 : 6
                    height: 10
                    radius: 2
                    color: focused ? root.context.theme.component.bar.workspaceActive :
                                     root.context.theme.component.bar.workspaceIdle
                    opacity: focused ? 1 : 0.6
                }
            }
        }
    }

    MouseArea {
        objectName: "workspace-scroll"
        x: contentRow.x + workspaceStrip.x
        y: contentRow.y + workspaceStrip.y
        width: workspaceStrip.width
        height: workspaceStrip.height
        acceptedButtons: Qt.NoButton
        onWheel: function (wheel) {
            if (wheel.angleDelta.y === 0) {
                wheel.accepted = false
                return
            }
            root.scrollWorkspaces(wheel.angleDelta.y)
            wheel.accepted = true
        }
    }

    function focusWorkspace(workspace) {
        if (!workspace || workspace.id === undefined || !context.actions || typeof context.actions.workspaceFocus
                !== "function")
            return "unavailable"
        return context.actions.workspaceFocus(workspace.id)
    }

    function requestWorkspace(workspace) {
        var result = focusWorkspace(workspace)
        if (result === "ok")
            requestedWorkspaceIds = requestedWorkspaceIds.concat([workspace.id])
        return result
    }

    function settleRequests() {
        if (requestedWorkspaceIds.length === 0)
            return
        var position = -1
        for (var index = 0; activeWorkspace && index < requestedWorkspaceIds.length; index++) {
            if (String(requestedWorkspaceIds[index]) === String(activeWorkspace.id))
                position = index
        }
        requestedWorkspaceIds = position < 0 ? [] : requestedWorkspaceIds.slice(position + 1)
    }

    function displayedWorkspaceFor(rows, active, requested) {
        for (var index = requested.length - 1; index >= 0; index--) {
            for (var row = 0; row < rows.length; row++) {
                if (String(rows[row].id) === String(requested[index]))
                    return rows[row]
            }
        }
        return active
    }

    function workspaceIndexById(workspaceId) {
        if (workspaceId === null || workspaceId === undefined)
            return -1
        for (var index = 0; index < workspaces.length; index++) {
            if (String(workspaces[index].id) === String(workspaceId))
                return index
        }
        return -1
    }

    function scrollWorkspaces(angleDeltaY) {
        var total = wheelRemainder + Number(angleDeltaY || 0)
        var steps = total > 0 ? Math.floor(total / wheelStepDelta) : Math.ceil(total
                                                                               / wheelStepDelta)
        wheelRemainder = total - steps * wheelStepDelta
        if (steps === 0)
            return "pending"
        var origin = workspaceIndexById(displayedWorkspace ? displayedWorkspace.id : null)
        if (origin < 0)
            return "unavailable"
        var target = Math.max(0, Math.min(workspaces.length - 1, origin - steps))
        if (target === origin) {
            wheelRemainder = 0
            return "edge"
        }
        return requestWorkspace(workspaces[target])
    }

    function workspacesForOutput(rows, requestedOutputId) {
        var result = []
        for (var index = 0; index < rows.length; index++) {
            var workspace = rows[index]
            if (workspace && String(workspace.output || workspace.output_id || "") === String(
                        requestedOutputId))
                result.push(workspace)
        }
        result.sort(function (left, right) {
            var leftIndex = Number(left.idx || 0)
            var rightIndex = Number(right.idx || 0)
            return leftIndex === rightIndex ? Number(left.id || 0) - Number(right.id || 0) :
                                              leftIndex - rightIndex
        })
        return result
    }

    function workspaceKeysFor(rows) {
        var keys = []
        var byKey = {}
        for (var index = 0; index < rows.length; index++) {
            var workspace = rows[index]
            var key = workspace.id !== undefined ? "id:" + String(workspace.id) : "index:" + index
            keys.push(key)
            byKey[key] = workspace
        }
        return {
            keys: keys,
            rows: byKey
        }
    }

    function activeWorkspaceForOutput(rows) {
        for (var index = 0; index < rows.length; index++) {
            if (rows[index] && rows[index].is_active)
                return rows[index]
        }
        return rows.length > 0 ? rows[0] : null
    }

    function columnIndex(window) {
        var position = window && window.layout ? window.layout.pos_in_scrolling_layout : null
        return Array.isArray(position) && position.length > 0 ? Math.max(1, Number(position[0] || 1)) :
                                                                1
    }

    function columnStateForWorkspace(rows, workspace) {
        if (!workspace)
            return {
                count: 0,
                focused: 1
            }
        var workspaceId = String(workspace.id)
        var activeWindowId = String(workspace.active_window_id)
        var count = 1
        var firstColumn = 0
        var focused = 0
        for (var index = 0; index < rows.length; index++) {
            var window = rows[index]
            if (!window || String(window.workspace_id) !== workspaceId || window.is_floating)
                continue
            var column = columnIndex(window)
            count = Math.max(count, column)
            if (firstColumn === 0)
                firstColumn = column
            if (focused === 0 && (window.is_focused || String(window.id) === activeWindowId))
                focused = column
        }
        return {
            count: count,
            focused: focused || firstColumn || 1
        }
    }
}
