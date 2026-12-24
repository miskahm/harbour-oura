import QtQuick 2.6
import Sailfish.Silica 1.0

// Uppercase section heading used above cards/lists.
Label {
    id: root

    color: Theme.secondaryHighlightColor
    font.pixelSize: Theme.fontSizeExtraSmall
    font.bold: true
    font.capitalization: Font.AllUppercase
}
