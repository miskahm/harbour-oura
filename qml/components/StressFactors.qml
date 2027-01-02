import QtQuick 2.6
import Sailfish.Silica 1.0
import "Format.js" as Format
import "Chart.js" as Chart

Column {
    id: factors
    property var rows: []
    width: parent ? parent.width : 0
    spacing: Theme.paddingMedium

    Repeater {
        model: factors.rows
        Column {
            width: parent.width
            spacing: Theme.paddingSmall
            Label {
                width: parent.width
                text: modelData.name + " · " + Format.fmtInt(modelData.value) + " / 100"
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
                color: Chart.colors.ink2
            }
            Rectangle {
                width: parent.width
                height: Theme.paddingSmall
                radius: height / 2
                color: Chart.colors.rule
                Rectangle {
                    width: parent.width * Format.num(modelData.value, 0) / 100
                    height: parent.height
                    radius: parent.radius
                    color: modelData.recovery ? Chart.colors.good : Chart.colors.wake
                }
            }
        }
    }
}
