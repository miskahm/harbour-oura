import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

Column {
    id: slideColumn
    property string title
    property string detail

    width: parent.width
    spacing: Theme.paddingSmall / 2
    // Allow taller fonts without drawing over the cover actions.
    transformOrigin: Item.Top
    scale: height > 0 ? Math.max(0, Math.min(1, parent.height / height)) : 1

    Item {
        width: parent.width
        height: Math.max(slideTitle.implicitHeight, slideMeta.implicitHeight)

        Label {
            id: slideTitle
            width: Math.min(implicitWidth, parent.width)
            text: slideColumn.title
            color: Chart.colors.muted
            font.pixelSize: Theme.fontSizeExtraSmall
            font.letterSpacing: 1.4
            font.capitalization: Font.AllUppercase
            elide: Text.ElideRight
        }

        Label {
            id: slideMeta
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, Math.min(implicitWidth,
                parent.width - slideTitle.width - Theme.paddingSmall))
            horizontalAlignment: Text.AlignRight
            text: slideColumn.detail
            color: Chart.colors.muted
            font.pixelSize: Theme.fontSizeTiny
            elide: Text.ElideRight
        }
    }
}
