import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

ListItem {
    id: control

    property bool checked: false
    property bool reducedMotion: false

    signal toggled(bool requestedChecked)

    Accessible.role: Accessible.CheckBox
    Accessible.checked: checked
    onClicked: toggled(!checked)

    Ui.ShellToggle {
        Layout.preferredWidth: 38
        theme: control.theme
        label: ""
        interactive: false
        checked: control.checked
        reducedMotion: control.reducedMotion
    }
}
