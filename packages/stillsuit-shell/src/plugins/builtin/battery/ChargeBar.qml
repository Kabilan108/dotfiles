import QtQuick
import "Power.js" as Power

Canvas {
    id: root

    required property var theme
    required property int percentage
    required property color fillColor
    readonly property color trackColor: Power.alpha(theme.semantic.content.primary, 0.13)
    readonly property color dotColor: Power.alpha(theme.component.panel.shadow, 0.35)
    readonly property real fillWidth: width * percentage / 100

    implicitHeight: 10
    Accessible.role: Accessible.ProgressBar
    Accessible.name: "Battery charge " + percentage + "%"

    onFillWidthChanged: requestPaint()
    onFillColorChanged: requestPaint()
    onTrackColorChanged: requestPaint()
    onDotColorChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        if (width <= 0 || height <= 0)
            return
        ctx.beginPath()
        ctx.roundedRect(0, 0, width, height, height / 2, height / 2)
        ctx.clip()
        ctx.fillStyle = trackColor
        ctx.fillRect(0, 0, width, height)
        ctx.fillStyle = fillColor
        ctx.fillRect(0, 0, fillWidth, height)
        ctx.fillStyle = dotColor
        ctx.beginPath()
        for (let x = 3; x + 1 < fillWidth; x += 2) {
            const y = x % 4 === 3 ? 3 : 7
            ctx.moveTo(x + 0.85, y)
            ctx.arc(x, y, 0.85, 0, Math.PI * 2)
        }
        ctx.fill()
    }
}
