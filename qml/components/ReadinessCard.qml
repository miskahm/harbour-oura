import QtQuick 2.6
import Sailfish.Silica 1.0
import "Format.js" as Format
import "Chart.js" as Chart

Card {
    id: card
    objectName: "readinessCard"
    property var nights: []
    readonly property var reports: nights.filter(function(n) {
        return n.readiness && Format.isNum(n.readiness.score)
    })
    property int position: 0
    property bool expanded: false
    onReportsChanged: position = 0
    readonly property var night: reports[position] || ({})
    readonly property var report: night.readiness || ({})
    readonly property var groups: report.groups || ({})
    readonly property var parts: report.parts || ({})
    visible: reports.length > 0
    SectionTitle { text: qsTr("Readiness · experimental") }
    Label {
        width: parent.width
        text: Format.fmtInt(card.report.score) + " / 100" + (card.report.preliminary ? qsTr(" · preliminary") : "")
        font.pixelSize: Theme.fontSizeLarge
        font.bold: true
        color: Chart.colors.ink
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        text: (card.night.wake_ymd || "") + "   ·   " + qsTr("%1 of 9 contributors").arg(card.report.count || 0)
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Repeater {
        model: [
            {name:qsTr("Recovery"), value:card.groups.recovery, rows:[
                [qsTr("Resting heart rate"),card.parts.rhr],
                [qsTr("HRV balance"),card.parts.hrv],
                [qsTr("Sleep after HR low"),card.parts.after_low]]},
            {name:qsTr("Sleep"), value:card.groups.sleep, rows:[
                [qsTr("Total sleep"),card.parts.duration],
                [qsTr("Deep and REM sleep"),card.parts.stages],
                [qsTr("Time awake"),card.parts.awake],
                [qsTr("Fragmentation"),card.parts.fragmentation]]},
            {name:qsTr("Body balance"), value:card.groups.body, rows:[
                [qsTr("Skin temperature"),card.parts.temperature],
                [qsTr("Breathing rate"),card.parts.breath]]}
        ]
        Column {
            width: parent.width
            spacing: Theme.paddingSmall
            Label {
                width: parent.width
                text: modelData.name + "   " + Format.fmtInt(modelData.value)
                color: Chart.colors.ink
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
            Rectangle {
                width: parent.width
                height: Theme.paddingSmall
                radius: height / 2
                color: Chart.colors.rule
                Rectangle {
                    height: parent.height
                    radius: parent.radius
                    width: parent.width * Format.num(modelData.value, 0) / 100
                    color: Theme.highlightColor
                }
            }
            Repeater {
                model: card.expanded ? modelData.rows : []
                Label {
                    width: parent.width
                    color: Chart.colors.ink2
                    font.pixelSize: Theme.fontSizeSmall
                    text: modelData[0] + "   " + Format.fmtInt(modelData[1])
                    wrapMode: Text.Wrap
                }
            }
        }
    }
    Label {
        visible: card.expanded
        width: parent.width
        text: qsTr("Local estimates out of 100. A dash means missing data or an unfinished baseline. Some comparisons need 14 earlier nights in 90 days. Missing contributors carry no weight.")
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Button {
        width: parent.width
        text: card.expanded ? qsTr("Hide contributors") : qsTr("Show contributors")
        onClicked: card.expanded = !card.expanded
    }
    Row {
        visible: card.expanded && card.reports.length > 1
        width: parent.width
        spacing: Theme.paddingMedium
        Button {
            width: (parent.width - parent.spacing) / 2
            text: qsTr("Earlier")
            enabled: card.position + 1 < card.reports.length
            onClicked: card.position++
        }
        Button {
            width: (parent.width - parent.spacing) / 2
            text: qsTr("Later")
            enabled: card.position > 0
            onClicked: card.position--
        }
    }
}
