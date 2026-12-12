pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Stillsuit.Ui as Ui

RowLayout {
    id: root

    required property var theme
    required property var service
    required property string label
    property var percent: null
    property string valueText: service.percent(percent)
    property string unit: ""
    property string detail: ""
    property var history: []
    property bool current: true
    property real labelWidth: nameColumn.implicitWidth
    property real percentWidth: valueRow.implicitWidth
    readonly property bool available: valueText !== "--"
    readonly property bool hot: current && service.hot(percent)
    readonly property color warm: theme.semantic.intensity.elevated
    readonly property color graphColor: hot ? warm : current ? Qt.tint(theme.semantic.content.muted,
                                                                       alpha(theme.semantic.accent.primary,
                                                                             0.65)) : theme.semantic.content.disabled

    spacing: 10
    implicitHeight: Math.max(36, nameColumn.implicitHeight)
    Accessible.role: Accessible.ProgressBar
    Accessible.name: label + ", " + (available ? valueText + (unit ? " " + unit : "") :
                                                 "unavailable") + (detail ? ", " + detail : "")

    ColumnLayout {
        id: nameColumn

        Layout.fillWidth: false
        Layout.preferredWidth: root.labelWidth
        Layout.maximumWidth: root.labelWidth
        Layout.alignment: Qt.AlignVCenter
        spacing: 0

        Ui.ShellText {
            objectName: "gauge-label"
            Layout.fillWidth: true
            theme: root.theme
            text: root.label
            sizeRole: "caption"
            color: root.hot ? root.warm : root.current ? root.theme.semantic.content.primary :
                                                         root.theme.semantic.content.secondary
            font.weight: root.theme.typography.weightMedium
            elide: Text.ElideRight
        }

        Ui.ShellText {
            Layout.fillWidth: true
            visible: root.detail !== ""
            theme: root.theme
            text: root.detail
            role: "muted"
            sizeRole: "caption"
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    MiniGraph {
        objectName: "gauge-graph"
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        theme: root.theme
        slots: root.service.historyLength
        values: root.history
        color: root.graphColor
    }

    Row {
        id: valueRow

        Layout.preferredWidth: root.percentWidth
        Layout.alignment: Qt.AlignVCenter
        layoutDirection: Qt.RightToLeft
        spacing: 4

        Ui.ShellText {
            anchors.baseline: valueLabel.baseline
            visible: root.unit !== "" && root.available
            theme: root.theme
            text: root.unit
            sizeRole: "caption"
            font.pixelSize: 11
            color: root.hot ? Qt.tint(root.theme.semantic.content.secondary, root.alpha(root.warm,
                                                                                        0.5)) : root.theme.semantic.content.secondary
        }

        Ui.ShellText {
            id: valueLabel

            objectName: "gauge-value"
            theme: root.theme
            text: root.valueText
            color: root.hot ? root.warm : root.current && root.available
                              ? root.theme.semantic.content.primary :
                                root.theme.semantic.content.secondary
            font.weight: root.theme.typography.weightMedium
        }
    }

    function alpha(value: color, amount: real): color {
        return Qt.rgba(value.r, value.g, value.b, amount)
    }
}
