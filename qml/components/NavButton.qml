import QtQuick 2.6
import Sailfish.Silica 1.0

// Circular chevron button for date navigation.
Item {
    id: root

    property string glyph: "\u2039"
    signal clicked()

    width: Theme.itemSizeExtraSmall
    height: Theme.itemSizeExtraSmall
    opacity: enabled ? 1.0 : 0.32

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        border.width: 1
        border.color: Theme.rgba(Theme.primaryColor, mouse.pressed ? 0.35 : 0.14)
    }

    Label {
        anchors.centerIn: parent
        text: root.glyph
        color: Theme.primaryColor
        font.pixelSize: Theme.fontSizeLarge
        y: (parent.height - height) / 2 - Theme.paddingSmall / 4
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.enabled
        onClicked: root.clicked()
    }
}
