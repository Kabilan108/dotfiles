pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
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
    readonly property int trailingWidth: unit * 7
    readonly property int detailIconSize: Math.round(theme.metrics.iconSmall * 0.8)
    readonly property int titleX: inset * 2 + unit * 2
    readonly property int detailsX: inset + unit - Math.round(detailIconSize / 2)
    readonly property bool populated: service.loaded && shown.length > 0
    readonly property bool failed: !service.available || service.lastError !== ""
    property bool opened: false
    property string expandedName: ""
    property var shown: []
    readonly property var keyed: {
        var keys = []
        var rows = {}
        for (let index = 0; index < shown.length; index++) {
            const name = String(shown[index].name)
            keys.push(name)
            rows[name] = shown[index]
        }
        return {
            keys: keys,
            rows: rows
        }
    }
    readonly property int activeCount: shown.filter(checkout => checkout.running === true).length
    readonly property string countsLabel: shown.length + (shown.length === 1 ? " checkout" :
                                                                               " checkouts")
                                          + " · " + activeCount + " active"

    implicitWidth: theme.metrics.panelWidth
    implicitHeight: content.implicitHeight + unit * 3
    visible: false

    function open(payloadJson) {
        show()
        opened = true
        service.refresh()
    }

    function close() {
        opened = false
        expandedName = ""
        scroll.contentY = 0
    }

    function show() {
        if (shown !== service.checkouts)
            shown = service.checkouts
    }

    Connections {
        target: root.service
        enabled: root.opened
        function onCheckoutsChanged() {
            root.show()
        }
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
            objectName: "checkout-counts"
            width: parent.width - root.unit
            height: root.unit * 8
            visible: root.populated
            spacing: root.unit

            Ui.ShellText {
                Layout.fillWidth: true
                Layout.leftMargin: root.inset
                theme: root.theme
                sizeRole: "caption"
                role: "muted"
                text: root.countsLabel
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.features: ({
                                    "tnum": 1
                                })
            }

            Item {
                Layout.preferredWidth: root.trailingWidth
                Layout.fillHeight: true

                IconButton {
                    objectName: "checkout-refresh"
                    anchors.centerIn: parent
                    iconName: "refresh"
                    accessibleName: "Refresh dev checkouts"
                    busy: root.service.refreshing
                    onClicked: root.service.refresh()
                }
            }
        }

        Ui.ShellStatus {
            width: parent.width - root.unit
            visible: root.populated && (root.failed || root.service.actionError !== "")
            theme: root.theme
            status: "danger"
            iconName: "warning"
            label: [root.service.actionError, root.service.lastError].filter(Boolean).join("\n")
            wrap: true
            maximumLines: 3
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
                    model: ScriptModel {
                        values: root.keyed.keys
                    }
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

    component LinkButton: IconButton {
        required property var link
        required property string title
        visible: link !== null
        iconName: link && link.name === "dashboard" ? "window" : "cpu"
        accessibleName: link ? "Open " + root.service.linkLabel(link) + " for " + title : ""
        onClicked: root.service.openLink(link)
    }

    component Detail: RowLayout {
        id: detail

        required property string label
        required property string value
        property string iconName: ""
        property url iconSource: ""

        objectName: "detail-" + label.toLowerCase()
        visible: value !== ""
        spacing: root.titleX - root.detailsX - root.detailIconSize
        Accessible.role: Accessible.StaticText
        Accessible.name: label + " " + value

        Item {
            implicitWidth: root.detailIconSize
            implicitHeight: root.detailIconSize

            Ui.ShellIcon {
                anchors.fill: parent
                visible: detail.iconName !== ""
                theme: root.theme
                name: detail.iconName || "circle"
                role: "muted"
                pixelSize: root.detailIconSize
            }
            Image {
                anchors.fill: parent
                visible: detail.iconName === ""
                source: detail.iconName === "" ? Ui.IconCache.tinted(detail.iconSource, String(
                                                                         root.theme.semantic.content.muted)) :
                                                 ""
                sourceSize.width: width
                sourceSize.height: height
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
        }
        Ui.ShellText {
            Layout.fillWidth: true
            theme: root.theme
            sizeRole: "caption"
            role: "secondary"
            text: detail.value
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            font.features: ({
                                "tnum": 1
                            })
        }
    }

    component CheckoutRow: Column {
        id: row
        required property string modelData
        required property int index
        readonly property var checkout: root.keyed.rows[modelData] || ({})
        readonly property bool running: checkout.running === true
        readonly property string issue: String(checkout.issue || "")
        readonly property string title: root.service.title(checkout)
        readonly property bool expanded: root.expandedName === modelData
        readonly property var primary: running ? root.service.liveLinks(checkout).filter(link
                                                                                         => root.service.isPrimary(
                                                                                                link)) : []

        function primaryLink(name) {
            return primary.find(link => link.name === name) || null
        }

        width: rows.width
        objectName: "checkout-" + modelData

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
                onActivated: root.expandedName = row.expanded ? "" : row.modelData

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
                    color: row.issue !== "" ? root.theme.semantic.status.warning : row.running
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

            LinkButton {
                link: row.primaryLink("dashboard")
                title: row.title
            }

            LinkButton {
                link: row.primaryLink("dask")
                title: row.title
            }

            IconButton {
                id: control
                objectName: "action-" + row.modelData
                readonly property bool actionable: row.running || root.service.canResume(
                                                       row.checkout)
                iconName: row.running ? "pause" : actionable ? "play" : "warning"
                foregroundColor: !actionable ? root.theme.semantic.status.warning :
                                               root.service.acting && !busy
                                               ? root.theme.semantic.content.disabled :
                                                 root.theme.semantic.accent.primary
                busy: root.service.pending(row.checkout)
                interactive: actionable && !root.service.acting
                accessibleName: (row.running ? "Pause " : actionable ? "Resume " : "Unavailable ")
                                + row.title
                onClicked: row.running ? root.service.pause(row.checkout) : root.service.resume(
                                             row.checkout)
            }

            MouseArea {
                id: disclosure

                Layout.preferredWidth: root.trailingWidth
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

        Loader {
            objectName: "checkout-details"
            x: root.detailsX
            width: parent.width - x - root.unit - (root.trailingWidth
                                                   - root.theme.metrics.iconSmall) / 2
            active: row.expanded || row.issue !== ""
            visible: active

            sourceComponent: Column {
                id: details

                readonly property var info: root.service.details(row.checkout)

                spacing: root.unit * 1.5
                bottomPadding: root.unit * 2.5

                Ui.ShellText {
                    objectName: "checkout-issue"
                    width: parent.width
                    leftPadding: root.titleX - root.detailsX
                    visible: row.issue !== ""
                    theme: root.theme
                    sizeRole: "caption"
                    role: "warning"
                    text: row.issue
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }

                RowLayout {
                    width: parent.width
                    visible: row.expanded
                    spacing: root.unit * 4

                    Detail {
                        Layout.fillWidth: false
                        label: "Instance"
                        value: details.info.instance
                        iconSource: Qt.resolvedUrl("assets/instance.svg")
                    }
                    Detail {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        label: "Checkout"
                        value: details.info.checkout
                        iconName: "folder"
                    }
                    Detail {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        label: "Database"
                        value: details.info.database
                        iconSource: Qt.resolvedUrl("assets/database.svg")
                    }
                }

                Detail {
                    width: parent.width
                    visible: row.expanded && value !== ""
                    label: "Branch"
                    value: details.info.branch
                    iconName: "branch"
                }
            }
        }
    }
}
