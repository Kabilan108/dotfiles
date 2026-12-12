pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Stillsuit.Ui as Ui

Item {
    id: root

    required property var context
    required property var service
    required property var screen
    required property string outputId

    readonly property bool hostedPanel: true
    readonly property var theme: context.theme
    readonly property int unit: theme.metrics.spaceUnit
    readonly property bool reducedMotion: Boolean(context.settings.values.reducedMotion)
    readonly property int inset: Math.round(unit * 2.5)
    readonly property int rowHeight: theme.metrics.rowHeight + unit
    readonly property bool populated: service.loaded && service.checkouts.length > 0
    readonly property bool failed: !service.available || service.lastError !== ""
    property bool opened: false
    property string expandedName: ""

    implicitWidth: theme.metrics.panelWidth
    implicitHeight: content.implicitHeight + unit * 3
    visible: false

    function open(payloadJson) {
        opened = true
        service.refresh()
    }

    function close() {
        opened = false
        expandedName = ""
        scroll.contentY = 0
    }

    Ui.ShellPlate {
        anchors.fill: parent
        theme: root.theme

        MouseArea {
            anchors.fill: parent
        }
    }

    Column {
        id: content

        anchors.centerIn: parent
        width: parent.width - root.inset * 2

        Ui.ShellStateView {
            width: parent.width
            visible: !root.populated
            theme: root.theme
            reducedMotion: root.reducedMotion
            mode: root.failed ? "error" : root.service.loaded ? "empty" : "loading"
            iconName: root.failed ? "warning" : "branch"
            title: root.failed ? "Couldn't read checkouts" : root.service.loaded ? "No checkouts" :
                                                                                   "Reading checkouts"
            message: root.service.available ? root.service.lastError : "Status helper unavailable"
            actionLabel: root.service.available && !root.service.refreshing ? "Refresh" : ""
            onActionRequested: root.service.refresh()
        }

        RowLayout {
            width: parent.width
            visible: root.populated && (root.failed || root.service.actionError !== "")
            spacing: root.unit
            Ui.ShellStatus {
                Layout.fillWidth: true
                theme: root.theme
                status: "danger"
                iconName: "warning"
                label: [root.service.actionError, root.service.lastError].filter(Boolean).join("\n")
                wrap: true
                maximumLines: 3
            }
            RefreshButton {}
        }

        Ui.ShellScrollArea {
            id: scroll

            width: parent.width
            visible: root.populated
            theme: root.theme
            maximumHeight: root.rowHeight * 10
            contentHeight: rows.implicitHeight

            Column {
                id: rows

                width: scroll.width
                Repeater {
                    model: root.opened ? root.service.checkouts : []
                    delegate: CheckoutRow {}
                }
            }
        }
    }

    component IconButton: Ui.ShellButton {
        theme: root.theme
        reducedMotion: root.reducedMotion
        compact: true
        ghost: true
        label: ""
        foregroundColor: theme.semantic.content.secondary
    }

    component RefreshButton: IconButton {
        iconName: "refresh"
        accessibleName: "Refresh dev checkouts"
        busy: root.service.refreshing
        onClicked: root.service.refresh()
    }

    component CheckoutRow: Column {
        id: row
        required property var modelData
        required property int index
        readonly property bool running: modelData.running === true
        readonly property string title: root.service.title(modelData)
        readonly property bool expanded: root.expandedName === modelData.name
        readonly property var live: running ? root.service.liveLinks(modelData) : []
        readonly property var primary: live.filter(link => root.service.isPrimary(link) && (
                                                               link.name === "dashboard"
                                                               || link.name === "dask"))
        readonly property var others: live.filter(link => !primary.includes(link))

        width: rows.width
        objectName: "checkout-" + modelData.name

        Rectangle {
            width: parent.width - root.unit * 2
            anchors.horizontalCenter: parent.horizontalCenter
            height: row.index ? 1 : 0
            color: root.theme.semantic.outline.subtle
        }

        RowLayout {
            width: parent.width - root.unit
            height: root.rowHeight
            spacing: root.unit

            Ui.ShellAction {
                id: nameButton

                Layout.fillWidth: true
                Layout.fillHeight: true
                accessibleName: row.title + (row.running ? ", running" : ", stopped") + (row.expanded
                                                                                         ? ", hide details" :
                                                                                           ", show details")
                Accessible.role: Accessible.Button
                Accessible.name: effectiveAccessibleName
                Accessible.expanded: row.expanded
                onActivated: root.expandedName = row.expanded ? "" : row.modelData.name

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: root.unit
                    anchors.bottomMargin: root.unit
                    radius: root.theme.metrics.radiusSmall
                    color: nameButton.pressed ? root.theme.semantic.surface.pressed :
                                                nameButton.hovered
                                                ? root.theme.component.panel.rowHover :
                                                  "transparent"
                    border.width: nameButton.focusVisible ? 1 : 0
                    border.color: root.theme.semantic.outline.focus
                }
                Rectangle {
                    id: lamp

                    anchors.left: parent.left
                    anchors.leftMargin: root.inset
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.unit * 2
                    height: width
                    radius: width / 2
                    color: row.modelData.issue ? root.theme.semantic.status.warning : row.running
                                                 ? root.theme.semantic.status.success :
                                                   root.theme.semantic.outline.strong
                }
                Ui.ShellText {
                    anchors.left: lamp.right
                    anchors.leftMargin: root.inset
                    anchors.right: parent.right
                    anchors.rightMargin: root.unit
                    anchors.verticalCenter: parent.verticalCenter
                    theme: root.theme
                    text: row.title
                    textFormat: Text.PlainText
                    font.weight: root.theme.typography.weightMedium
                    role: row.running ? "primary" : "secondary"
                    elide: Text.ElideRight
                }
            }

            Repeater {
                model: row.primary
                delegate: IconButton {
                    required property var modelData
                    iconName: modelData.name === "dashboard" ? "window" : "cpu"
                    accessibleName: "Open " + root.service.linkLabel(modelData) + " for "
                                    + row.title
                    onClicked: root.service.openLink(modelData)
                }
            }

            IconButton {
                id: control
                objectName: "action-" + row.modelData.name
                readonly property bool actionable: row.running || root.service.canResume(
                                                       row.modelData)
                iconName: row.running ? "pause" : actionable ? "play" : "warning"
                foregroundColor: !actionable ? root.theme.semantic.status.warning :
                                               root.service.acting && !busy
                                               ? root.theme.semantic.content.disabled :
                                                 root.theme.semantic.accent.primary
                busy: root.service.pending(row.modelData)
                interactive: actionable && !root.service.acting
                accessibleName: (row.running ? "Pause " : actionable ? "Resume " : "Unavailable ")
                                + row.title
                onClicked: row.running ? root.service.pause(row.modelData) : root.service.resume(
                                             row.modelData)
            }

            MouseArea {
                id: disclosure

                Layout.preferredWidth: root.unit * 7
                Layout.fillHeight: true
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: nameButton.focusFromPointer()
                onClicked: nameButton.trigger()

                Ui.ShellIcon {
                    anchors.centerIn: parent
                    theme: root.theme
                    objectName: "checkout-chevron"
                    role: disclosure.containsMouse || nameButton.hovered || nameButton.focusVisible
                          ? "primary" : "muted"
                    sizeRole: "small"
                    name: row.expanded ? "chevron-up" : "chevron-down"
                }
            }
        }

        RowLayout {
            width: parent.width - root.unit
            visible: row.expanded || Boolean(row.modelData.issue)
            spacing: root.unit
            Ui.ShellText {
                Layout.fillWidth: true
                Layout.leftMargin: root.inset
                Layout.bottomMargin: root.unit * 2
                theme: root.theme
                sizeRole: "caption"
                text: row.modelData.issue || root.service.subtitle(row.modelData)
                      || row.modelData.name
                textFormat: Text.PlainText
                role: row.modelData.issue ? "warning" : "secondary"
                wrapMode: Text.Wrap
            }
            RefreshButton {
                Layout.bottomMargin: root.unit * 2
                visible: row.expanded
            }
        }

        Flow {
            width: parent.width
            visible: row.expanded && row.others.length > 0
            spacing: root.unit
            bottomPadding: root.unit
            Repeater {
                model: row.expanded ? row.others : []
                delegate: Ui.ShellButton {
                    required property var modelData
                    theme: root.theme
                    reducedMotion: root.reducedMotion
                    label: root.service.linkLabel(modelData)
                    compact: true
                    ghost: true
                    accessibleName: "Open " + label + " for " + row.title
                    onClicked: root.service.openLink(modelData)
                }
            }
        }
    }
}
