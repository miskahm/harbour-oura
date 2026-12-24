import QtQuick 2.6
import Sailfish.Silica 1.0

// Small metric tile: label, big value, optional unit + sublabel.
// Width is normally set by the caller (e.g. half a Row).
Item {
    id: root

    property string label: ""
    property string value: "\u2014"
    property string unit: ""
    property string sublabel: ""
    property color valueColor: Theme.primaryColor

    implicitHeight: Theme.itemSizeMedium

    Rectangle {
        anchors.fill: parent
        radius: Theme.paddingSmall
        color: Theme.rgba(Theme.highlightBackgroundColor, 0.12)

        Column {
            anchors.centerIn: parent
            width: parent.width - Theme.paddingLarge
            spacing: 2

            Label {
                width: parent.width
                text: root.label
                color: Theme.rgba(Theme.highlightColor, 0.75)
                font.pixelSize: Theme.fontSizeExtraSmall
                elide: Text.ElideRight
            }

            Row {
                spacing: Theme.paddingSmall / 2

                Label {
                    text: root.value
                    color: root.valueColor
                    font.pixelSize: Theme.fontSizeLarge
                    font.bold: true
                }

                Label {
                    visible: root.unit.length > 0
                    // keep baseline-ish alignment simple
                    y: (parent.height - height) / 2 + Theme.fontSizeSmall / 3
                    text: root.unit
                    color: Theme.rgba(Theme.highlightColor, 0.75)
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            Label {
                width: parent.width
                visible: root.sublabel.length > 0
                text: root.sublabel
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeTiny
                elide: Text.ElideRight
            }
        }
    }
}
