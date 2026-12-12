.pragma library

var skyWidth = 162
var skyHeight = 94
var horizonY = 68
var meterWidth = 312
var meterHeight = 42
var meterSkew = -12
var cellCount = 100

function clampPercent(value) {
    var number = Math.round(Number(value))
    if (!isFinite(number))
        return 0
    return Math.max(0, Math.min(100, number))
}

function tone(service) {
    if (!service || !service.available)
        return "none"
    if (service.low)
        return "low"
    if (service.charging)
        return "charging"
    if (service.state === "fully-charged")
        return "full"
    return "calm"
}

function toneColor(theme, name) {
    if (name === "low")
        return theme.semantic.status.danger
    if (name === "charging")
        return theme.semantic.signal.charging
    if (name === "full")
        return theme.semantic.status.success
    return theme.semantic.status.warning
}

function inkColor(theme, name) {
    if (name === "calm")
        return theme.semantic.content.primary
    if (name === "none")
        return theme.semantic.content.muted
    return toneColor(theme, name)
}

function deepen(value) {
    var color = Qt.color(value)
    return Qt.hsla(color.hslHue, Math.min(1, color.hslSaturation * 1.06),
                   Math.max(0, color.hslLightness - 0.1), 1)
}

function brighten(value, light) {
    var color = Qt.color(value)
    var white = Qt.color(light)
    return Qt.rgba(color.r + (white.r - color.r) * 0.55, color.g + (white.g - color.g) * 0.55,
                   color.b + (white.b - color.b) * 0.55, 1)
}

function alpha(value, amount) {
    var color = Qt.color(value)
    return Qt.rgba(color.r, color.g, color.b, Math.max(0, Math.min(1, amount)))
}

function statusText(service) {
    if (!service || !service.available)
        return "No battery"
    if (service.low)
        return "Low battery"
    return String(service.stateLabel || "")
}

function estimateText(service) {
    if (!service || !service.available)
        return ""
    if (service.pending)
        return "Plugged in, not charging"
    if (service.state === "fully-charged")
        return "Plugged in"
    var time = String(service.timeText || "")
    if (service.discharging)
        return time !== "" ? time + " left" : "Estimating time left…"
    if (service.charging)
        return time !== "" ? time + " until full" : "Estimating time to full…"
    return ""
}

function statusIcon(service) {
    if (!service || !service.available)
        return "battery-question"
    if (service.low)
        return "warning"
    if (service.charging)
        return "bolt"
    if (service.state === "fully-charged" || service.pending)
        return "plug"
    return service.discharging ? "leaf" : "battery"
}

function profileLabel(profile) {
    if (profile === "power-saver")
        return "Power saver"
    if (profile === "performance")
        return "Performance"
    return "Balanced"
}

function profileIcon(profile) {
    if (profile === "power-saver")
        return "leaf"
    if (profile === "performance")
        return "bolt"
    return "cpu"
}

function sunCenterY(percent) {
    return 106 - clampPercent(percent) * 0.61 - 12
}

function sunDots(percent) {
    var centerY = sunCenterY(percent)
    var dots = []
    for (var row = -7; row <= 7; row++) {
        for (var column = -8; column <= 8; column++) {
            var dx = column * 3.85 + (row % 2) * 1.92
            var dy = row * 3.85
            var distance = Math.sqrt(dx * dx + dy * dy)
            if (distance > 29.15)
                continue
            var y = centerY + dy
            if (y > 68.5 || y < 0)
                continue
            dots.push({
                          x: 81 + dx,
                          y: y,
                          r: distance > 28 ? 1.1 : 1.34
                      })
        }
    }
    return dots
}

function stars(percent) {
    var centerY = sunCenterY(percent)
    var result = []
    for (var index = 0; index < 45; index++) {
        var x = 7 + (index * 57.37) % 149
        var y = 7 + ((index * index + 7) * 12.43 + index * 1.567) % 55
        var dx = x - 81
        var dy = y - centerY
        if (Math.sqrt(dx * dx + dy * dy) < 34)
            continue
        result.push({
                        x: x,
                        y: y,
                        r: index % 6 ? 0.65 : 1,
                        opacity: 0.14 + (index % 4) * 0.075
                    })
    }
    return result
}

function ripples() {
    var result = []
    for (var row = 0; row < 5; row++) {
        for (var column = 0; column < 5; column++) {
            var offset = (((column * 7 + row * 11) % 5) - 2) * 8.5 + (row % 2 ? 1 : -1) * Math.cos(
                        row * column) * 6
            var length = (1 + Math.abs(Math.cos(row + column * 5)) * 8) * (1 - 0.11 * row)
            result.push({
                            x: 81 + offset - length / 2,
                            y: 72 + row * 3.7,
                            width: length,
                            height: 1.45,
                            deep: column % 2 === 1,
                            opacity: (0.56 - 0.095 * row) * (1 - Math.abs(offset) / 40)
                        })
        }
    }
    return result
}

function cells() {
    var result = []
    for (var index = 0; index < cellCount; index++) {
        result.push({
                        x: 10 + Math.floor(index / 5) * 14.8 + Math.floor(index / 10) * 1.25,
                        y: 34 - (index % 5) * 8,
                        opacity: 1 - (index % 5) * 0.055
                    })
    }
    return result
}

function neighbourProfile(profiles, current, step) {
    var list = profiles || []
    if (list.length === 0)
        return -1
    var index = list.indexOf(current)
    if (index === -1)
        return 0
    return Math.max(0, Math.min(list.length - 1, index + step))
}
