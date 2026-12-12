.pragma library

function tint(color, alpha) {
    var parsed = Qt.color(color)
    return Qt.rgba(parsed.r, parsed.g, parsed.b, Math.max(0, Math.min(1, alpha)))
}

function strongWeight(typography) {
    return Math.round(typography.weightMedium + (typography.weightBold - typography.weightMedium) * 0.35)
}

function clampUnit(value) {
    var number = Number(value)
    if (!isFinite(number))
        return 0
    return Math.max(0, Math.min(1, number))
}

function percent(value) {
    return Math.round(clampUnit(value) * 100) + "%"
}

var hoverAlpha = 0.055
var openAlpha = 0.04
var pickedAlpha = 0.075
var pressedAlpha = 0.1
var adjustStep = 0.05
