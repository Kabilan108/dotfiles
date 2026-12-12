import QtQuick
import "../../../ui" as Ui
import "Recording.js" as Recording

FocusScope {
    id: root

    required property var theme
    property alias text: input.text
    property string placeholderText: ""
    property string iconName: ""
    property string accessibleName: placeholderText
    readonly property alias inputItem: input
    readonly property real inset: theme.metrics.spaceUnit * 2 + 2

    signal accepted

    implicitWidth: 240
    implicitHeight: theme.metrics.spaceUnit * 9

    function focusAndSelect() {
        input.forceActiveFocus()
        input.selectAll()
    }

    Rectangle {
        anchors.fill: parent
        radius: root.theme.metrics.radiusMedium
        color: Recording.tint(root.theme.component.panel.shadow, 0.45)
        border.width: 1
        border.color: input.activeFocus ? root.theme.semantic.outline.focus : Recording.tint(
                                              root.theme.semantic.content.primary, 0.13)
    }

    Ui.ShellIcon {
        id: leadingIcon

        visible: root.iconName !== ""
        anchors {
            left: parent.left
            leftMargin: root.inset
            verticalCenter: parent.verticalCenter
        }
        theme: root.theme
        name: root.iconName !== "" ? root.iconName : "circle"
        pixelSize: root.theme.metrics.iconSmall - 2
        role: "muted"
    }

    TextInput {
        id: input

        focus: true
        anchors {
            left: leadingIcon.visible ? leadingIcon.right : parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: leadingIcon.visible ? root.theme.metrics.spaceUnit * 2 : root.inset
            rightMargin: root.inset
        }
        clip: true
        color: root.theme.semantic.content.primary
        selectionColor: root.theme.semantic.accent.primary
        selectedTextColor: root.theme.semantic.accent.onAccent
        selectByMouse: true
        font.family: root.theme.typography.bodyFamily
        font.pixelSize: root.theme.typography.baseSize
        font.weight: root.theme.typography.weightRegular
        font.variableAxes: ({
                                "wght": root.theme.typography.weightRegular
                            })
        font.letterSpacing: root.theme.typography.letterSpacing ?? 0
        renderType: Text.NativeRendering
        Accessible.role: Accessible.EditableText
        Accessible.name: root.accessibleName
        onAccepted: root.accepted()
    }

    Ui.ShellText {
        anchors.fill: input
        visible: input.text.length === 0 && input.preeditText.length === 0
        verticalAlignment: Text.AlignVCenter
        theme: root.theme
        text: root.placeholderText
        role: "muted"
        elide: Text.ElideRight
    }
}
