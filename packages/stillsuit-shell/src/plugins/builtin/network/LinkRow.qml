import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

Item {
    id: root

    required property var theme
    property string iconName: ""
    property string iconRole: "primary"
    property string caption: ""
    property string value: ""
    property string accessibleName: caption + ", " + value
    default property alias trailing: trailingRow.data

    implicitHeight: 60
    Accessible.role: Accessible.StaticText
    Accessible.name: accessibleName

    Rectangle {
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
        }
        height: 1
        color: root.theme.semantic.outline.subtle
    }

    RowLayout {
        anchors.fill: parent
        spacing: 13

        Ui.ShellIcon {
            Layout.alignment: Qt.AlignVCenter
            theme: root.theme
            name: root.iconName
            role: root.iconRole
            pixelSize: 17
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 3

            Ui.ShellText {
                Layout.fillWidth: true
                theme: root.theme
                text: root.caption
                sizeRole: "caption"
                role: "secondary"
                elide: Text.ElideRight
            }

            Ui.ShellText {
                Layout.fillWidth: true
                theme: root.theme
                text: root.value
                role: "primary"
                elide: Text.ElideMiddle
            }
        }

        RowLayout {
            id: trailingRow

            Layout.alignment: Qt.AlignVCenter
            spacing: 6
        }
    }
}
