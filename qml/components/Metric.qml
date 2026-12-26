import QtQuick 2.6
import Sailfish.Silica 1.0

// Metric block: tracked uppercase label + big value (+ inline unit) + optional
// sublabel. Matches open_health's stat rows (no card background).
Item {
    id: root

    property string label: ""
    property string value: "\u2014"
    property string unit: ""
    property string sublabel: ""
    property bool labelAbove: true
    property bool valueBold: false
    property color valueColor: Theme.primaryColor
    property color labelColor: Theme.rgba(Theme.primaryColor, 0.62)
    property color sublabelColor: Theme.rgba(Theme.primaryColor, 0.62)
    property real valueSize: Theme.fontSizeExtraLarge
    property real unitSize: Theme.fontSizeSmall
    property real labelSize: Theme.fontSizeTiny
    property real lineSpacing: Theme.paddingSmall / 2

    width: parent ? parent.width : 0
    height: col.height

    Column {
        id: col
        width: parent.width
        spacing: root.lineSpacing

        Label {
            visible: root.labelAbove
            width: parent.width
            text: root.label
            color: root.labelColor
            font.pixelSize: root.labelSize
            font.letterSpacing: 1.2
            font.capitalization: Font.AllUppercase
            elide: Text.ElideRight
        }

        Row {
            width: parent.width
            spacing: Theme.paddingSmall / 2

            Label {
                id: valueLabel
                width: Math.min(implicitWidth, parent.width)
                text: root.value
                color: root.valueColor
                font.pixelSize: root.valueSize
                font.bold: root.valueBold
                elide: Text.ElideRight
            }

            Label {
                visible: root.unit.length > 0
                width: Math.max(0, parent.width - valueLabel.width - parent.spacing)
                text: root.unit
                color: root.labelColor
                font.pixelSize: root.unitSize
                elide: Text.ElideRight
                y: Math.max(0, valueLabel.height - height - Theme.paddingSmall / 2)
            }
        }

        Label {
            visible: !root.labelAbove
            width: parent.width
            text: root.label
            color: root.labelColor
            font.pixelSize: root.labelSize
            font.letterSpacing: 1.2
            font.capitalization: Font.AllUppercase
            elide: Text.ElideRight
        }

        Label {
            visible: root.sublabel.length > 0
            width: parent.width
            text: root.sublabel
            color: root.sublabelColor
            font.pixelSize: Theme.fontSizeTiny
            elide: Text.ElideRight
        }
    }
}
