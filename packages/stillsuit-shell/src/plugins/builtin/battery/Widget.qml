import QtQuick
import "../../../ui" as Ui

Ui.ShellAction {
    id: root

    required property var context
    required property var service
    required property string outputId

    readonly property var theme: context.theme
    readonly property string displayIconName: _iconName()
    readonly property bool available: !!service && service.available
    readonly property bool low: available && service.low
    readonly property bool charging: available && service.charging
    readonly property bool full: available && service.state === "fully-charged"
    readonly property bool selected: !!context.panels && context.panels.selectedId
                                     === "stillsuit.battery" && context.panels.selectedOutputId
                                     === outputId
    readonly property bool collapsed: !service || !service.present
    readonly property string label: available ? service.percentage + "%" : "--"
    readonly property color contentColor: low ? theme.semantic.status.danger : charging
                                                ? theme.semantic.signal.charging : selected
                                                  || hovered || pressed
                                                  ? theme.component.bar.clusterActiveText :
                                                    theme.component.bar.clusterText
    readonly property color levelColor: low ? theme.semantic.status.danger : charging
                                              ? theme.semantic.signal.charging : full
                                                ? theme.semantic.status.success : contentColor
    readonly property alias glyph: batteryGlyph
    readonly property int horizontalPadding: Math.round(theme.metrics.spaceUnit * 2.5)
    property string tooltipText: effectiveAccessibleName

    accessibleName: available ? "Battery " + service.percentage + " percent, " + service.stateLabel :
                                "Battery unavailable"
    enabled: available
    implicitWidth: content.implicitWidth + horizontalPadding * 2
    implicitHeight: theme.metrics.barHeight
    onActivated: context.actions.surfaceToggle("stillsuit.battery", JSON.stringify({
                                                                                       outputId: root.outputId
                                                                                   }))

    Ui.ShellBarKey {
        theme: root.theme
        selected: root.selected
        pressed: root.pressed
        hovered: root.hovered
    }
    Row {
        id: content

        anchors.centerIn: parent
        spacing: Math.round(root.theme.metrics.spaceUnit * 1.25)

        BatteryGlyph {
            id: batteryGlyph
            anchors.verticalCenter: parent.verticalCenter
            visible: root.available
            glyphSize: root.theme.metrics.iconSmall
            percentage: root.available ? root.service.percentage : 0
            charging: root.charging
            outlineColor: root.contentColor
            fillColor: root.levelColor
        }

        Ui.ShellIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.available
            theme: root.theme
            name: root.displayIconName
            pixelSize: root.theme.metrics.iconSmall
            color: root.contentColor
        }

        Ui.ShellText {
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            text: root.label
            sizeRole: "caption"
            color: root.contentColor
            font.weight: root.theme.typography.weightMedium
            font.features: ({
                                "tnum": 1
                            })
        }
    }

    function _iconName() {
        if (!service || !service.available)
            return "battery-question"
        if (service.charging)
            return "battery-charging"
        if (service.low && service.percentage <= 8)
            return "battery-alert"
        if (service.percentage >= 95)
            return "battery-level-full"
        if (service.percentage >= 80)
            return "battery-level-6"
        if (service.percentage >= 62)
            return "battery-level-5"
        if (service.percentage >= 45)
            return "battery-level-4"
        if (service.percentage >= 30)
            return "battery-level-3"
        if (service.percentage >= 18)
            return "battery-level-2"
        if (service.percentage >= 8)
            return "battery-level-1"
        return "battery-level-0"
    }

    component BatteryGlyph: Canvas {
        id: glyph

        property real percentage: 0
        property bool charging: false
        property color outlineColor: "transparent"
        property color fillColor: "transparent"
        property real glyphSize: 16
        readonly property real unit: glyphSize / 24
        readonly property real level: Math.max(0, Math.min(100, Number(percentage) || 0)) / 100
        readonly property real fillWidth: level > 0 ? Math.max(1.2, 12.8 * level) : 0

        implicitWidth: Math.ceil(glyphSize)
        implicitHeight: Math.ceil(glyphSize)

        onLevelChanged: requestPaint()
        onChargingChanged: requestPaint()
        onOutlineColorChanged: requestPaint()
        onFillColorChanged: requestPaint()
        onUnitChanged: requestPaint()

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.scale(unit, unit)
            ctx.lineJoin = "round"
            ctx.strokeStyle = outlineColor
            ctx.lineWidth = 1.8
            ctx.beginPath()
            ctx.roundedRect(3, 6, 17, 12, 2.2, 2.2)
            ctx.stroke()
            ctx.fillStyle = outlineColor
            ctx.beginPath()
            ctx.roundedRect(20.6, 10, 1.6, 4, 0.7, 0.7)
            ctx.fill()
            if (fillWidth > 0) {
                ctx.fillStyle = fillColor
                ctx.beginPath()
                ctx.roundedRect(5.1, 8.1, fillWidth, 7.8, 0.8, 0.8)
                ctx.fill()
            }
            if (!charging)
                return
            ctx.globalCompositeOperation = "destination-out"
            ctx.lineWidth = 2.4
            boltPath(ctx)
            ctx.stroke()
            ctx.fill()
            ctx.globalCompositeOperation = "source-over"
            ctx.fillStyle = fillColor
            boltPath(ctx)
            ctx.fill()
        }

        function boltPath(ctx) {
            ctx.beginPath()
            ctx.moveTo(12.9, 4.6)
            ctx.lineTo(8.2, 12.6)
            ctx.lineTo(11.3, 12.6)
            ctx.lineTo(10.3, 19.4)
            ctx.lineTo(15.1, 11.2)
            ctx.lineTo(12, 11.2)
            ctx.closePath()
        }
    }
}
