import QtQuick 2.6
import Sailfish.Silica 1.0

// Two-or-more option segmented pill control (Sleep / Activity).
Item {
    id: root

    property var model: []
    property int currentIndex: 0
    signal selected(int index)

    width: parent ? parent.width : 0
    height: Theme.itemSizeExtraSmall

    Row {
        id: row
        width: parent.width
        height: parent.height
        spacing: Theme.paddingSmall

        Repeater {
            model: root.model

            Rectangle {
                width: Math.max(1, (row.width - row.spacing * Math.max(0, root.model.length - 1))
                                / Math.max(1, root.model.length))
                height: row.height
                radius: height / 2
                color: index === root.currentIndex
                       ? Theme.rgba(Theme.primaryColor, 0.14)
                       : "transparent"
                border.width: index === root.currentIndex ? 0 : 1
                border.color: Theme.rgba(Theme.primaryColor, 0.14)

                Label {
                    anchors.centerIn: parent
                    width: parent.width - Theme.paddingSmall
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: modelData
                    color: index === root.currentIndex
                           ? Theme.primaryColor
                           : Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: index === root.currentIndex
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.selected(index)
                }
            }
        }
    }
}
