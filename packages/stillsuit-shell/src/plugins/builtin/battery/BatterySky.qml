pragma ComponentBehavior: Bound

import QtQuick
import "Power.js" as Power

Item {
    id: root

    required property var theme
    property int percentage: 0
    property string tone: "calm"
    property bool animated: false
    readonly property real unit: width / Power.skyWidth
    readonly property color glow: Power.deepen(Power.toneColor(theme, tone))
    readonly property color light: Power.brighten(Power.toneColor(theme, tone),
                                                  theme.semantic.content.primary)
    readonly property var dots: Power.sunDots(percentage)
    readonly property var stars: Power.stars(percentage)
    readonly property real sunY: Power.sunCenterY(percentage)
    readonly property alias painter: sky
    readonly property alias shimmer: waterMotion

    implicitHeight: width * Power.skyHeight / Power.skyWidth
    Accessible.role: Accessible.Graphic
    Accessible.name: "Battery sun at " + percentage + "%"

    onDotsChanged: sky.requestPaint()
    onGlowChanged: sky.requestPaint()
    onLightChanged: sky.requestPaint()
    onUnitChanged: sky.requestPaint()

    Canvas {
        id: sky

        anchors.fill: parent

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (root.unit <= 0)
                return
            ctx.scale(root.unit, root.unit)

            ctx.save()
            ctx.translate(81, root.sunY + 3)
            ctx.scale(1, 56 / 80)
            const shine = ctx.createRadialGradient(0, 0, 0, 0, 0, 80)
            shine.addColorStop(0, Power.alpha(root.glow, 0.26))
            shine.addColorStop(1, Power.alpha(root.glow, 0))
            ctx.fillStyle = shine
            ctx.beginPath()
            ctx.arc(0, 0, 80, 0, Math.PI * 2)
            ctx.fill()
            ctx.restore()

            for (let star = 0; star < root.stars.length; star++) {
                const point = root.stars[star]
                ctx.fillStyle = Power.alpha(root.light, point.opacity)
                ctx.beginPath()
                ctx.arc(point.x, point.y, point.r, 0, Math.PI * 2)
                ctx.fill()
            }

            if (root.dots.length > 0) {
                const top = root.dots[0].y - root.dots[0].r
                const bottom = root.dots[root.dots.length - 1].y + root.dots[root.dots.length - 1].r
                const ink = ctx.createLinearGradient(0, top, 0, Math.max(top + 1, bottom))
                ink.addColorStop(0, root.light)
                ink.addColorStop(1, root.glow)
                ctx.fillStyle = ink
                ctx.beginPath()
                for (let index = 0; index < root.dots.length; index++) {
                    const dot = root.dots[index]
                    ctx.moveTo(dot.x + dot.r, dot.y)
                    ctx.arc(dot.x, dot.y, dot.r, 0, Math.PI * 2)
                }
                ctx.fill()
            }

            const horizon = ctx.createLinearGradient(1, 0, 161, 0)
            horizon.addColorStop(0, Power.alpha(root.glow, 0))
            horizon.addColorStop(0.5, root.light)
            horizon.addColorStop(1, Power.alpha(root.glow, 0))
            ctx.fillStyle = horizon
            ctx.fillRect(1, Power.horizonY, 160, 1)
        }
    }

    Item {
        id: water

        objectName: "battery-sky-water"
        width: parent.width
        height: parent.height

        Repeater {
            model: Power.ripples()

            Rectangle {
                required property var modelData

                x: modelData.x * root.unit
                y: modelData.y * root.unit
                width: modelData.width * root.unit
                height: modelData.height * root.unit
                radius: height / 2
                color: modelData.deep ? root.glow : root.light
                opacity: modelData.opacity
            }
        }

        SequentialAnimation {
            id: waterMotion

            running: root.animated && root.visible
            loops: Animation.Infinite
            onRunningChanged: {
                if (running)
                    return
                water.x = 0
                water.opacity = 1
            }

            ParallelAnimation {
                NumberAnimation {
                    target: water
                    property: "x"
                    to: 4 * root.unit
                    duration: 2500
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: water
                    property: "opacity"
                    to: 0.4
                    duration: 2500
                    easing.type: Easing.InOutSine
                }
            }
            ParallelAnimation {
                NumberAnimation {
                    target: water
                    property: "x"
                    to: 0
                    duration: 2500
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: water
                    property: "opacity"
                    to: 1
                    duration: 2500
                    easing.type: Easing.InOutSine
                }
            }
        }
    }
}
