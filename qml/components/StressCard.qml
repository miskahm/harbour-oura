import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart
import "Format.js" as Format

Card {
    id: card
    objectName: "stressCard"
    property var report: ({})
    property bool expanded: false
    property int position: 0
    property int selected: -1
    readonly property var days: Format.arr(report.days)
    readonly property var day: days[position] || ({})
    readonly property var resilience: day.resilience || ({})
    readonly property var timeline: day.timeline || []
    readonly property var periods: Format.stressPeriods(timeline)
    readonly property bool ready: day.baseline_days >= 5 && day.windows > 0
    readonly property bool mature: Format.isNum(resilience.level)
    readonly property var palette: [Chart.colors.good, Chart.colors.light, Chart.colors.wake, Chart.colors.bad]
    readonly property var states: [qsTr("Restored"), qsTr("Relaxed"), qsTr("Engaged"), qsTr("Stressed")]
    readonly property var levels: [qsTr("Limited"), qsTr("Adequate"), qsTr("Solid"), qsTr("Strong"), qsTr("Exceptional")]
    onDaysChanged: position = 0
    onDayChanged: selected = -1
    visible: !!report.status

    function timeLabel(index) {
        return ("0" + Math.floor(index / 4)).slice(-2) + ":" + ["00", "15", "30", "45"][index % 4]
    }

    SectionTitle { text: qsTr("Daytime stress") }
    Label {
        width: parent.width
        text: card.report.status === "history" ? qsTr("A single ring history and readable workout data are required.")
              : card.report.status === "clock" ? qsTr("Waiting for dated ring data.")
              : (card.day.date || "") + qsTr(" · Experimental")
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        visible: card.days.length > 0
        text: !card.day.wake ? qsTr("Waiting for a dated main sleep and quiet waking readings.")
              : card.day.baseline_days < 5 ? qsTr("Calibrating · %1 of 5 prior days").arg(card.day.baseline_days || 0)
              : !card.ready ? qsTr("No qualifying quiet readings for this date.")
              : qsTr("%1 stressed · %2 restored").arg(Format.fmtDurationMinutes(card.day.states[3] * 15))
                    .arg(Format.fmtDurationMinutes(card.day.states[0] * 15))
        color: Chart.colors.ink
        font.pixelSize: Theme.fontSizeMedium
        wrapMode: Text.Wrap
    }
    Item {
        width: parent.width
        height: Theme.itemSizeMedium
        visible: card.ready
        // Each quarter-hour is independent. A missing window stays empty.
        Repeater {
            model: card.ready ? card.timeline : []
            Rectangle {
                x: index * parent.width / 96
                width: Math.max(1, parent.width / 96 - 1)
                height: Format.isNum(modelData) ? parent.height * (1 + modelData) / 4 : 2
                anchors.bottom: parent.bottom
                color: Format.isNum(modelData) ? card.palette[modelData] : Chart.colors.rule
            }
        }
        Rectangle {
            visible: card.selected >= 0
            x: Math.max(0, card.selected) * parent.width / 96
            width: parent.width / 96
            height: parent.height
            color: "transparent"
            border.color: Chart.colors.ink
        }
        MouseArea {
            anchors.fill: parent
            onClicked: card.selected = Math.min(95, Math.floor(mouse.x * 96 / width))
        }
    }
    TimeAxis {
        visible: card.ready
        ticks: [{label:"00",frac:0},{label:"06",frac:0.25},{label:"12",frac:0.5},
                {label:"18",frac:0.75},{label:"24",frac:1}]
    }
    Label {
        visible: card.ready
        width: parent.width
        text: card.selected < 0 ? qsTr("%1 estimated · Tap the chart for a time").arg(Format.fmtDurationMinutes(card.day.windows * 15))
              : card.timeLabel(card.selected) + " · " + (Format.isNum(card.timeline[card.selected])
                ? card.states[card.timeline[card.selected]] : qsTr("No estimate"))
        font.pixelSize: Theme.fontSizeSmall
        color: Chart.colors.ink2
        wrapMode: Text.Wrap
    }
    Repeater {
        model: card.ready && card.expanded ? card.states : []
        Label {
            width: parent.width
            text: modelData + " · " + Format.fmtDurationMinutes(card.day.states[index] * 15)
            color: card.palette[index]
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
    }
    SectionTitle {
        visible: card.ready && card.expanded
        text: qsTr("Quiet periods")
    }
    Label {
        width: parent.width
        visible: card.ready && card.expanded && card.periods.length === 0
        text: qsTr("No stressed or restored intervals on this date.")
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Repeater {
        model: card.ready && card.expanded ? card.periods : []
        Label {
            width: parent.width
            text: card.timeLabel(modelData.start) + "–" + card.timeLabel(modelData.end)
                  + " · " + card.states[modelData.state] + " · "
                  + Format.fmtDurationMinutes((modelData.end - modelData.start) * 15)
            color: card.palette[modelData.state]
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
    }
    Label {
        width: parent.width
        visible: card.days.length > 0 && (card.expanded || !card.ready)
        text: qsTr("%1 quiet intervals. A baseline day needs four 15-minute intervals spanning at least three hours. Wear the ring day and night, then sync.").arg(card.day.windows || 0)
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    SectionTitle {
        visible: card.days.length > 0
        text: qsTr("Resilience")
    }
    Label {
        width: parent.width
        visible: card.days.length > 0
        text: card.mature ? card.levels[card.resilience.level] + " · " + qsTr("%1 paired days in 14").arg(card.resilience.recent)
              : card.resilience.complete >= 10 ? qsTr("%1 of 5 scored pairs in 14 days").arg(card.resilience.recent || 0)
              : qsTr("Calibrating · %1 of 10 day and night pairs").arg(card.resilience.complete || 0)
        color: Chart.colors.ink
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSizeMedium
    }
    StressFactors {
        rows: card.expanded && card.mature ? [
            {name:qsTr("Stress load"), value:card.resilience.load},
            {name:qsTr("Daytime recovery"), value:card.resilience.rest, recovery:true},
            {name:qsTr("Night recovery"), value:card.resilience.night, recovery:true}
        ] : []
    }
    Label {
        width: parent.width
        visible: card.expanded
        text: card.mature ? qsTr("Lower load and higher recovery raise Resilience. Night recovery counts twice as much as daytime recovery.")
              : qsTr("Each pair needs a qualifying day followed by sleep. Resilience needs ten pairs in 35 days and five with stress and recovery scores in 14 days.")
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }

    readonly property var week: day.cumulative || ({})
    readonly property bool rated: Format.isNum(week.level)
    SectionTitle {
        visible: !!card.week.through
        text: qsTr("Cumulative stress")
    }
    Label {
        width: parent.width
        visible: !!card.week.through
        text: (card.rated ? [qsTr("Low"), qsTr("Moderate"), qsTr("High")][card.week.level]
                          : qsTr("Calibrating")) + " · " + qsTr("Through %1").arg(card.week.through || "")
        color: Chart.colors.ink
        font.pixelSize: Theme.fontSizeMedium
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        visible: !!card.week.through
        text: card.rated ? qsTr("%1 paired days in 31").arg(card.week.pairs)
              : qsTr("%1 of 21 scored pairs needed in 31 days").arg(card.week.pairs || 0)
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    StressFactors {
        rows: !card.expanded || !card.rated ? [] : [
            {name:qsTr("Daytime load"), value:card.week.load},
            {name:qsTr("Heart strain"), value:card.week.heart},
            {name:qsTr("Sleep disruption"), value:card.week.sleep}
        ].concat(Format.isNum(card.week.temperature)
                 ? [{name:qsTr("Temperature change"), value:card.week.temperature}] : [])
    }
    Label {
        width: parent.width
        visible: card.expanded && !!card.week.through
        text: qsTr("Weekly on Sunday. Each day needs a stress baseline followed by sleep with resting pulse, HRV and sleep continuity scores.")
              + " " + (card.rated ? qsTr("Longer bars mean greater strain.")
                                    : qsTr("Allow at least 35 nights for the baselines and 21 pairs."))
              + (card.rated && !Format.isNum(card.week.temperature)
                 ? " " + qsTr("Temperature excluded · %1 of 21 paired readings.").arg(card.week.temperature_pairs || 0) : "")
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        visible: card.expanded
        text: qsTr("Local estimates based on quiet pulse patterns. Gaps are unmeasured. These estimates cannot identify emotional stress or its cause.")
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Button {
        visible: card.days.length > 0
        width: parent.width
        text: card.expanded ? qsTr("Hide details") : qsTr("Details and history")
        onClicked: card.expanded = !card.expanded
    }
    Row {
        width: parent.width
        visible: card.expanded && card.days.length > 1
        spacing: Theme.paddingMedium
        Button {
            width: (parent.width - parent.spacing) / 2
            text: qsTr("Earlier")
            enabled: card.position + 1 < card.days.length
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
