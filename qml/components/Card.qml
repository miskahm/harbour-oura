import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Rounded ink card matching the open_health dashboard: paper fill, hairline
// border and generous internal padding. Children are placed in the inner
// Column automatically, so callers just add items and set width.
Rectangle {
    id: root

    property real padding: Theme.paddingLarge
    property real spacing: Theme.paddingSmall * 1.5
    property color fillColor: Chart.colors.card
    property color borderColor: Chart.colors.rule

    default property alias contentData: col.data

    width: parent ? parent.width : 0
    height: col.height + 2 * root.padding
    radius: Theme.paddingMedium
    color: root.fillColor
    border.width: 1
    border.color: root.borderColor

    Column {
        id: col
        x: root.padding
        y: root.padding
        width: parent.width - 2 * root.padding
        spacing: root.spacing
    }
}
