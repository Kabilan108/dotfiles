// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls as Controls

Flickable {
    id: root
    required property var theme
    property real maximumHeight: 244
    implicitHeight: Math.min(contentHeight, maximumHeight)
    contentWidth: width
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    Controls.ScrollBar.vertical: ShellScrollBar {
        theme: root.theme
    }
}
