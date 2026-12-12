import QtQuick
import "../../../ui" as Ui

Ui.ShellBarCluster {
    id: root

    required property var context
    required property var service
    required property string outputId

    readonly property string dictatorState: service ? service.state : "idle"
    readonly property bool live: service && service.connected

    theme: context.theme
    iconName: "microphone"
    contentColor: dictatorState === "recording" ? context.theme.semantic.signal.microphone :
                                                  dictatorState === "transcribing" || dictatorState
                                                  === "typing" ? context.theme.semantic.status.info :
                                                                 dictatorState === "error"
                                                                 ? context.theme.semantic.status.danger :
                                                                   !live ? context.theme.semantic.content.muted :
                                                                           selected
                                                                           ? context.theme.component.bar.clusterActiveText :
                                                                             context.theme.component.bar.clusterText
    tooltipText: !live ? "Dictation unavailable" : dictatorState === "recording" ? "Recording" :
                                                                                   dictatorState
                                                                                   === "transcribing"
                                                                                   ? "Transcribing" :
                                                                                     dictatorState
                                                                                     === "typing"
                                                                                     ? "Pasting" :
                                                                                       dictatorState
                                                                                       === "error"
                                                                                       ? "Dictation failed" :
                                                                                         "Dictation"
    accessibleName: tooltipText + ", open dictation panel"
    selected: context.panels && context.panels.selectedId === "stillsuit.dictation"
              && context.panels.selectedOutputId === outputId
    onClicked: context.actions.surfaceToggle("stillsuit.dictation", JSON.stringify({
                                                                                       outputId: root.outputId
                                                                                   }))
}
