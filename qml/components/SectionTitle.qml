import QtQuick 2.6
import Sailfish.Silica 1.0

// Tracked uppercase section heading with a hairline rule to the right,
// matching open_health's quiet dividers between dashboard sections.
Item {
    id: root

    property string text: ""

    width: parent ? parent.width : 0
    height: label.height

    Label {
        id: label
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        color: Theme.rgba(Theme.primaryColor, 0.58)
        font.pixelSize: Theme.fontSizeExtraSmall
        font.bold: true
        font.letterSpacing: 1.4
        font.capitalization: Font.AllUppercase
    }

    Rectangle {
        anchors.left: label.right
        anchors.leftMargin: Theme.paddingMedium
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 1
        color: Theme.rgba(Theme.primaryColor, 0.12)
        visible: root.width > label.width + Theme.paddingMedium * 2
    }
}
