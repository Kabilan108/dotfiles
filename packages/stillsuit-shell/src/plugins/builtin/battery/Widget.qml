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
    readonly property color sunColor: low ? theme.semantic.status.danger : charging
                                            ? theme.semantic.signal.charging : full
                                              ? theme.semantic.status.success :
                                                theme.semantic.signal.brightness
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

        MiniSun {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.available
            glyphHeight: root.theme.metrics.iconSmall
            percentage: root.available ? root.service.percentage : 0
            charging: root.charging
            color: root.sunColor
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

    component MiniSun: Canvas {
        id: sun

        property real percentage: 0
        property color color: "transparent"
        property bool charging: false
        property real glyphHeight: 17
        readonly property real unit: glyphHeight / 17

        implicitWidth: Math.ceil(22 * unit)
        implicitHeight: Math.ceil(17 * unit)

        onPercentageChanged: requestPaint()
        onColorChanged: requestPaint()
        onChargingChanged: requestPaint()
        onUnitChanged: requestPaint()

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.scale(unit, unit)
            ctx.fillStyle = color
            var dots = sunDots(percentage)
            ctx.globalAlpha = 1
            for (var index = 0; index < dots.length; index++) {
                ctx.beginPath()
                ctx.arc(dots[index].x, dots[index].y, 1.04, 0, Math.PI * 2)
                ctx.fill()
            }
            ctx.globalAlpha = 0.86
            ctx.beginPath()
            ctx.roundedRect(1.3, 13.25, 19.4, 1.18, 0.55, 0.55)
            ctx.fill()
            ctx.globalAlpha = 0.55
            ctx.beginPath()
            ctx.roundedRect(7.4, 15.45, 7.2, 1.1, 0.5, 0.5)
            ctx.fill()
            if (charging) {
                ctx.globalAlpha = 1
                ctx.beginPath()
                ctx.moveTo(19, 0)
                ctx.lineTo(15, 6)
                ctx.lineTo(17.6, 6)
                ctx.lineTo(17, 10)
                ctx.lineTo(21, 4)
                ctx.lineTo(18.4, 4)
                ctx.closePath()
                ctx.fill()
            }
        }

        function sunDots(level) {
            var clamped = Math.max(0, Math.min(100, Number(level) || 0))
            var centreY = 16.4 - clamped * 0.103
            var result = []
            for (var row = -2; row <= 2; row++) {
                for (var column = -2; column <= 2; column++) {
                    var dx = column * 2.5
                    var dy = row * 2.5
                    if (dx * dx + dy * dy > 34 || dy + centreY > 11.5)
                        continue
                    result.push({
                                    x: 11 + dx,
                                    y: centreY + dy
                                })
                }
            }
            if (result.length === 0)
                result.push({
                                x: 11,
                                y: 11.25
                            })
            return result
        }
    }
}
