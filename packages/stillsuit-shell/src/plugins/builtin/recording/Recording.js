.pragma library

var hoverAlpha = 0.055
var pickedAlpha = 0.075
var pressedAlpha = 0.1
var meetingStageNames = ["Queued", "Transcribing", "Identifying speakers", "Writing notes",
                         "Notes ready", "Notes failed"]

function tint(color, alpha) {
    var parsed = Qt.color(color)
    return Qt.rgba(parsed.r, parsed.g, parsed.b, Math.max(0, Math.min(1, alpha)))
}

function strongWeight(typography) {
    return Math.round(typography.weightMedium + (typography.weightBold - typography.weightMedium) * 0.35)
}

function surfaceAlpha(surface, hovered, pressed) {
    if (surface === "filled")
        return pressed ? 0.16 : hovered ? 0.11 : 0.055
    if (surface === "round")
        return pressed ? 0.16 : hovered ? 0.12 : 0.075
    return pressed ? pressedAlpha : hovered ? hoverAlpha : 0
}

function meetingStage(phase) {
    switch (String(phase || "")) {
    case "preparing":
    case "chunking":
    case "transcribing":
        return 1
    case "diarizing":
    case "aligning":
        return 2
    case "generating":
    case "enriching":
    case "writing":
        return 3
    case "completed":
        return 4
    case "error":
        return 5
    default:
        return 0
    }
}

function rectText(rect) {
    var width = rect ? Number(rect.w) : 0
    var height = rect ? Number(rect.h) : 0
    return width > 0 && height > 0 ? width + " × " + height : ""
}

function fileName(path) {
    var parts = String(path || "").split("/")
    return parts.length > 0 ? parts[parts.length - 1] : ""
}
