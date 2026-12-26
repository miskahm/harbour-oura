import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// One vitals tile from the overview: tracked uppercase label, big value + unit,
// delta/latest line and a sparkline. No card background (open_health layout).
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
        spacing: Theme.paddingSmall

        Label {
            width: parent.width
            text: root.label
            color: Theme.rgba(Theme.primaryColor, 0.62)
            font.pixelSize: Theme.fontSizeExtraSmall
            font.letterSpacing: 1.2
            font.capitalization: Font.AllUppercase
            elide: Text.ElideRight
        }

        Row {
            width: parent.width
            spacing: Theme.paddingSmall

            Label {
                id: valueLabel
                width: Math.min(implicitWidth, parent.width)
                text: root.value
                color: Theme.primaryColor
                font.pixelSize: Theme.fontSizeExtraLarge
                elide: Text.ElideRight
            }

            Label {
                visible: root.unit.length > 0
                width: Math.max(0, parent.width - valueLabel.width - parent.spacing)
                text: root.unit
                color: Theme.rgba(Theme.primaryColor, 0.62)
                font.pixelSize: Theme.fontSizeExtraSmall
                elide: Text.ElideRight
                y: Math.max(0, valueLabel.height - height - Theme.paddingSmall / 2)
            }
        }

        Label {
            width: parent.width
            text: root.sublabel
            visible: root.sublabel.length > 0
            color: root.sublabelColor
            font.pixelSize: Theme.fontSizeTiny
            elide: Text.ElideRight
        }

        Sparkline {
            width: parent.width
            height: Theme.fontSizeLarge * 1.25
            visible: root.series && root.series.length > 1
            series: root.series
            baselineValue: root.baselineValue
            accent: root.accent
        }
    }
}
