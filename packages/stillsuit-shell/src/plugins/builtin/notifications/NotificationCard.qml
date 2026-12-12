pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "../../../ui" as Ui
import "Motion.js" as Motion

Item {
    id: root

    required property var context
    required property var service
    required property var snapshot
    property bool interactive: true
    property bool expanded: false
    property real contentOpacity: 1
    property real dragOffset: 0
    property real dragVelocity: 0
    readonly property bool dragging: gestureMouse.dragging
    readonly property var theme: context.theme

    signal swipeEnded(bool dismissed, real direction, real velocity)

    readonly property var actions: Array.isArray(snapshot.actions) ? snapshot.actions : []
    readonly property var buttonActions: actions.filter(function (action) {
        return String(action.identifier || "") !== "default" && !root.isSettingsAction(action)
    })
    readonly property var defaultAction: actions.find(function (action) {
        return String(action.identifier || "") === "default"
    })
    readonly property string actionState: service ? service.actionState(snapshot.key) : "expired"
    readonly property bool canActivate: actionState === "available" && defaultAction !== undefined
    readonly property string stateRole: service ? service.viewState(snapshot) : "info"
    readonly property color stateColor: stateRole === "info" && service && snapshot.sourceKey
                                        ? service.sourceTint(snapshot.sourceKey) :
                                          theme.component.notification[stateRole]
    readonly property string imageSource: service ? service.imageForSnapshot(snapshot) : ""
    readonly property real progress: service ? service.progressFor(snapshot) : -1
    readonly property bool reducedMotion: context.settings && context.settings.values
                                          && context.settings.values.reducedMotion === true
    readonly property real dismissThreshold: Math.min(width * 0.25, 80)
    readonly property real flickVelocity: 420
    readonly property bool hovered: hoverMouse.containsMouse
    readonly property bool critical: Number(snapshot.urgency) === 2
    readonly property bool detailed: expanded || critical
    readonly property bool showsButtons: buttonActions.length > 0 && actionState === "available"
    readonly property bool showsLink: snapshot.link !== null && snapshot.link !== undefined
    readonly property bool showsActionRow: detailed && (showsButtons || showsLink)
    readonly property bool showsExpired: detailed && actions.length > 0 && actionState === "expired"
    readonly property bool showsImage: picture.status === Image.Ready
    readonly property int bodyLines: detailed ? 6 : 2
    readonly property real sideInset: theme.metrics.spaceUnit * 4.5
    readonly property real topInset: theme.metrics.spaceUnit * 3.25
    readonly property real bottomInset: showsActionRow ? theme.metrics.spaceUnit * 2.25 :
                                                         theme.metrics.spaceUnit * 3.5
    readonly property real thumbSize: theme.metrics.spaceUnit * 11
    readonly property int strongWeight: Math.round(theme.typography.weightMedium + (
                                                       theme.typography.weightBold
                                                       - theme.typography.weightMedium) * 0.35)
    readonly property string sourceText: (snapshot.sourceLabel || snapshot.appName
                                          || "Notification") + (snapshot.context ? " · "
                                                                                   + snapshot.context :
                                                                                   "")
    readonly property string bodyText: cleanBody(snapshot.body)
    readonly property alias bodyItem: bodyLabel
    readonly property alias actionRow: buttonFlow

    implicitWidth: theme.metrics.panelWidth
    implicitHeight: contentColumn.implicitHeight + topInset + bottomInset

    function cleanBody(value) {
        return String(value || "").replace(/<img[^>]*>/gi, "").trim()
    }

    function isSettingsAction(action) {
        var identifier = String((action || {}).identifier || "").trim().toLowerCase()
        var label = String((action || {}).text || "").trim().toLowerCase()
        return identifier === "settings" || label === "settings"
    }

    function iconForState(state) {
        if (state === "success")
            return "success"
        if (state === "warning")
            return "warning"
        if (state === "danger")
            return "danger"
        if (state === "info")
            return "info"
        return "notifications"
    }

    function withAlpha(value, alpha) {
        var parsed = Qt.color(value)
        return Qt.rgba(parsed.r, parsed.g, parsed.b, Math.max(0, Math.min(1, alpha)))
    }

    function activate() {
        if (!root.service)
            return
        if (root.canActivate)
            root.service.invokeAction(root.snapshot.key, "default")
        else
            root.service.dismiss(root.snapshot.key)
    }

    Ui.ShellPlate {
        id: plate

        anchors.fill: parent
        theme: root.theme
    }

    MouseArea {
        id: gestureMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.interactive
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        preventStealing: dragging
        property real pressX: 0
        property real pressY: 0
        property bool dragging: false
        property bool gestureConsumed: false
        property real lastX: 0
        property real lastT: 0

        onPressed: mouse => {
            pressX = mouse.x
            pressY = mouse.y
            lastX = mouse.x
            lastT = Date.now()
            root.dragVelocity = 0
            dragging = false
            gestureConsumed = false
        }

        onPositionChanged: mouse => {
            if (!pressed)
                return
            var dx = mouse.x - pressX
            var dy = mouse.y - pressY
            if (!dragging && Math.abs(dx) > 6 && Math.abs(dx) > Math.abs(dy) * 1.2) {
                dragging = true
                gestureConsumed = true
                lastX = mouse.x
                lastT = Date.now()
            }
            if (dragging) {
                const now = Date.now()
                const dt = now - lastT
                if (dt > 0) {
                    const instant = (mouse.x - lastX) / dt * 1000
                    root.dragVelocity = root.dragVelocity * 0.6 + instant * 0.4
                    lastX = mouse.x
                    lastT = now
                }
                root.dragOffset = dx
            }
        }

        onReleased: {
            if (!dragging)
                return
            var offset = root.dragOffset
            var direction = offset < 0 ? -1 : 1
            var flicked = Math.abs(root.dragVelocity) >= root.flickVelocity && ((root.dragVelocity
                                                                                 < 0) === (offset
                                                                                           < 0))
            dragging = false
            root.swipeEnded(flicked || Math.abs(offset) >= root.dismissThreshold, direction,
                            root.dragVelocity)

        }

        onCanceled: {
            if (dragging) {
                dragging = false
                root.swipeEnded(false, root.dragOffset < 0 ? -1 : 1, 0)
            }
        }

        onClicked: if (!gestureConsumed)
                       root.activate()
    }

    Item {
        id: viewport

        anchors.fill: parent
        clip: true
        opacity: root.contentOpacity

        ColumnLayout {
            id: contentColumn

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                leftMargin: root.sideInset
                rightMargin: root.sideInset
                topMargin: root.topInset
            }
            spacing: 0
            enabled: root.interactive

            RowLayout {

                Layout.fillWidth: true
                spacing: root.theme.metrics.spaceUnit * 2.5

                Ui.ShellIcon {
                    id: leadingIcon

                    Layout.alignment: Qt.AlignVCenter
                    theme: root.theme
                    name: root.iconForState(root.stateRole)
                    color: root.stateColor
                    sizeRole: "small"
                    accessibleName: root.stateRole + " notification"
                    source: root.service ? root.service.iconForSnapshot(root.snapshot) : ""
                }

                Ui.ShellText {
                    id: summaryLabel

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    theme: root.theme
                    text: root.snapshot.summary || "Notification"
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.weight: root.strongWeight
                }

                Ui.ShellText {
                    id: sourceLabel

                    Layout.alignment: Qt.AlignVCenter
                    Layout.maximumWidth: Math.round(Math.max(0, root.width - root.sideInset * 2)
                                                    * 0.42)
                    theme: root.theme
                    text: root.sourceText
                    textFormat: Text.PlainText
                    sizeRole: "caption"
                    color: root.stateColor
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Ui.ShellAction {
                    id: closeButton

                    readonly property real hitSize: 26

                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: hitSize
                    Layout.preferredHeight: hitSize
                    Layout.topMargin: -6
                    Layout.bottomMargin: -6
                    Layout.rightMargin: -7
                    Layout.leftMargin: -4
                    implicitWidth: hitSize
                    implicitHeight: hitSize
                    accessibleName: "Dismiss notification"
                    onActivated: root.service.dismiss(root.snapshot.key)

                    Rectangle {
                        anchors.fill: parent
                        radius: root.theme.metrics.radiusSmall
                        color: root.theme.semantic.surface.hover
                        opacity: closeButton.pressed ? 0.9 : closeButton.hovered
                                                       || closeButton.focusVisible ? 0.55 : 0
                    }

                    Ui.ShellIcon {
                        anchors.centerIn: parent
                        theme: root.theme
                        name: "close"
                        role: closeButton.hovered ? "primary" : "secondary"
                        pixelSize: 15
                    }
                }
            }

            RowLayout {
                id: bodyRow

                Layout.fillWidth: true
                Layout.topMargin: root.theme.metrics.spaceUnit * 1.75
                visible: root.bodyText !== "" || root.showsImage
                spacing: root.theme.metrics.spaceUnit * 3

                Ui.ShellText {
                    id: bodyLabel

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    theme: root.theme
                    text: root.bodyText
                    visible: text !== ""
                    role: "secondary"
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: root.bodyLines
                    elide: Text.ElideRight
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Math.round(font.pixelSize * 1.38)
                }

                Item {
                    id: thumb

                    Layout.preferredWidth: root.thumbSize
                    Layout.preferredHeight: root.thumbSize
                    Layout.alignment: Qt.AlignTop | Qt.AlignRight
                    Layout.topMargin: 2
                    visible: picture.status === Image.Ready

                    Image {
                        id: picture
                        anchors.fill: parent
                        visible: false
                        source: root.imageSource
                        sourceSize.width: Math.ceil(root.thumbSize * 2)
                        sourceSize.height: Math.ceil(root.thumbSize * 2)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        layer.enabled: status === Image.Ready
                    }

                    Rectangle {
                        id: pictureMask
                        anchors.fill: parent
                        visible: false
                        radius: root.theme.metrics.radiusMedium
                        layer.enabled: true
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: picture
                        maskEnabled: true
                        maskSource: pictureMask
                    }
                }
            }

            Rectangle {
                id: progressTrack
                visible: root.progress >= 0
                Layout.fillWidth: true
                Layout.topMargin: root.theme.metrics.spaceUnit * 2.25
                Layout.preferredHeight: 3
                radius: height / 2
                color: root.withAlpha(root.stateColor, 0.18)

                Rectangle {
                    height: parent.height
                    radius: parent.radius
                    width: parent.width * Math.max(0, Math.min(1, progressSpring.value))
                    color: root.stateColor
                }

                SpringValue {
                    id: progressSpring
                    spring: Motion.LAYOUT
                    target: Math.max(0, root.progress)
                    epsilon: 0.001
                    instant: root.reducedMotion
                }
            }

            Flow {
                id: buttonFlow
                Layout.fillWidth: true
                Layout.topMargin: root.theme.metrics.spaceUnit * 1.5
                Layout.leftMargin: -root.theme.metrics.spaceUnit * 2.25
                Layout.rightMargin: -root.theme.metrics.spaceUnit * 2.25
                spacing: 2
                visible: root.showsActionRow

                Repeater {
                    model: root.actionState === "available" ? root.buttonActions : []

                    Ui.ShellPlainAction {
                        required property var modelData

                        theme: root.theme
                        label: modelData.text || modelData.identifier
                        accessibleName: label
                        onActivated: root.service.invokeAction(root.snapshot.key,
                                                               modelData.identifier)
                    }
                }

                Ui.ShellPlainAction {
                    visible: root.showsLink
                    theme: root.theme
                    label: root.snapshot.link ? root.snapshot.link.label : "Open link"
                    iconName: "chevron-right"
                    trailingIcon: true
                    accessibleName: label
                    onActivated: {
                        if (!root.snapshot.link)
                            return
                        var result = root.context.actions.openUrl(root.snapshot.link.url)
                        if (result !== "ok")
                            root.context.logger.warn("Open notification link returned " + result)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: root.theme.metrics.spaceUnit * 2
                spacing: 6
                visible: root.showsExpired

                Ui.ShellIcon {
                    theme: root.theme
                    name: "info"
                    pixelSize: 13
                    role: "muted"
                }

                Ui.ShellText {
                    theme: root.theme
                    text: "Actions expired"
                    sizeRole: "caption"
                    role: "muted"
                }
            }
        }
    }

    MouseArea {
        id: hoverMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
