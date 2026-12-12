import QtQuick
import "Power.js" as Power

Canvas {
    id: root

    required property var theme
    property int percentage: 0
    property color litColor: theme.semantic.status.warning
    readonly property color darkColor: Power.alpha(theme.semantic.content.primary, 0.13)
    readonly property real unit: width / Power.meterWidth
    readonly property var layout: Power.cells()
    readonly property int litCount: Power.clampPercent(percentage)

    implicitHeight: width * Power.meterHeight / Power.meterWidth
    Accessible.role: Accessible.Graphic
    Accessible.name: litCount + " lit cells out of " + Power.cellCount

    onLitCountChanged: requestPaint()
    onLitColorChanged: requestPaint()
    onDarkColorChanged: requestPaint()
    onUnitChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        if (unit <= 0)
            return
        ctx.scale(unit, unit)
        ctx.transform(1, 0, Math.tan(Power.meterSkew * Math.PI / 180), 1, 0, 0)
        for (let index = 0; index < layout.length; index++) {
            const cell = layout[index]
            const lit = index < litCount
            ctx.fillStyle = lit ? Power.alpha(litColor, cell.opacity) : darkColor
            ctx.beginPath()
            ctx.roundedRect(cell.x, cell.y, 11, 5.3, 1.6, 1.6)
            ctx.fill()
        }
    }
}
