.pragma library

function lift(theme) {
    var panel = Qt.color(theme.semantic.surface.panel)
    var raised = Qt.color(theme.semantic.surface.raised)
    return Qt.tint(panel, Qt.rgba(raised.r, raised.g, raised.b, 0.5))
}
