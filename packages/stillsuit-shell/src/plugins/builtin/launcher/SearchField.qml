pragma ComponentBehavior: Bound

import QtQuick
import "../../../ui" as Ui

FocusScope {
    id: root

    required property var theme
    property alias text: input.text
    property string placeholderText: ""
    property string iconName: "search"
    property string accessibleName: placeholderText
    readonly property alias inputItem: input
    readonly property real cursorWidth: 2

    signal keyPressed(var event)

    implicitWidth: 240
    implicitHeight: Math.max(input.implicitHeight, leadingIcon.implicitHeight)

    Ui.ShellIcon {
        id: leadingIcon
        objectName: "launcher-field-icon"
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        theme: root.theme
        name: root.iconName
        role: "secondary"
        pixelSize: root.theme.metrics.iconMedium
    }

    TextInput {
        id: input
        focus: true
        anchors.left: leadingIcon.right
        anchors.leftMargin: root.theme.metrics.spaceUnit * 3
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        color: root.theme.semantic.content.primary
        selectionColor: root.theme.semantic.surface.selected
        selectedTextColor: root.theme.semantic.content.primary
        selectByMouse: true
        font.family: root.theme.typography.bodyFamily
        font.pixelSize: root.theme.typography.headingSize
        font.weight: root.theme.typography.weightRegular
        font.variableAxes: ({
                                "wght": root.theme.typography.weightRegular
                            })
        font.letterSpacing: root.theme.typography.letterSpacing ?? 0
        renderType: Text.NativeRendering
        Accessible.name: root.accessibleName
        cursorDelegate: Rectangle {
            width: root.cursorWidth
            color: root.theme.semantic.accent.primary
            visible: input.cursorVisible
        }
        Keys.onPressed: event => root.keyPressed(event)
    }

    Ui.ShellText {
        anchors.fill: input
        anchors.leftMargin: root.cursorWidth + root.theme.metrics.spaceUnit / 2
        theme: root.theme
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font.pixelSize: root.theme.typography.headingSize
        text: root.placeholderText
        role: "secondary"
        visible: input.text.length === 0 && input.preeditText.length === 0
    }
}
