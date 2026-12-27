import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Compact metric block for the home-screen cover: tracked label, value+unit,
// optional delta line and a small sparkline.
Item {
    id: root

    property string label: ""
    property string value: "\u2014"
    property string unit: ""
    property string sublabel: ""
    property color sublabelColor: Theme.rgba(Theme.primaryColor, 0.62)
    property var series: []
    property var baselineValue: null
    property string accent: Chart.colors.chart

    width: parent ? parent.width : 0
    height: col.height

    Column {
        id: col
        width: parent.width
        spacing: Theme.paddingSmall / 3

        Label {
            width: parent.width
            text: root.label
            color: Chart.colors.muted
            font.pixelSize: Theme.fontSizeTiny
            font.letterSpacing: 1.0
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
                color: Chart.colors.ink
                font.pixelSize: Theme.fontSizeLarge
                font.bold: true
                elide: Text.ElideRight
            }

            Label {
                visible: root.unit.length > 0
                width: Math.max(0, parent.width - valueLabel.width - parent.spacing)
                text: root.unit
                color: Chart.colors.muted
                font.pixelSize: Theme.fontSizeTiny
                elide: Text.ElideRight
                y: Math.max(0, valueLabel.height - height - Theme.paddingSmall / 2)
            }
        }

        Label {
            width: parent.width
            visible: root.sublabel.length > 0
            text: root.sublabel
            color: root.sublabelColor
            font.pixelSize: Theme.fontSizeTiny
            elide: Text.ElideRight
        }

        Sparkline {
            width: parent.width
            height: Theme.fontSizeSmall * 1.15
            visible: root.series && root.series.length > 1
            series: root.series
            baselineValue: root.baselineValue
            accent: root.accent
            showDots: false
        }
    }
}
