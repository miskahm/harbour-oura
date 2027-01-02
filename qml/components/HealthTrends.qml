import QtQuick 2.6
import Sailfish.Silica 1.0
import "Trends.js" as Trends
import "Format.js" as Format
import "Chart.js" as Chart

Column {
    id: root
    property var summary
    property int goal
    property int days: 7
    property bool detailed: false
    property string metricKey: "sleep"
    property int offset: 0
    property int selectedDay: -1
    property var endDay: dataSet.last === null ? null : dataSet.last - offset * days
    property string selectedDate: selectedDay < 0 || endDay === null ? ""
                                  : Trends.dateLabel(endDay - days + 1 + selectedDay)
    onDaysChanged: { offset = 0; selectedDay = -1; }
    onEndDayChanged: selectedDay = -1
    onMetricKeyChanged: { offset = 0; selectedDay = -1; }
    onDataSetChanged: offset = 0
    property var dataSet: Trends.calendar(Format.arr(summary.nights), summary.activity_daily)
    property var overview: [
        { key: "sleep", title: qsTr("Time asleep"), color: Chart.colors.deep },
        { key: "score", title: qsTr("Sleep score") },
        { key: "efficiency", title: qsTr("Sleep efficiency"), unit: "%" },
        { key: "steps", title: qsTr("Steps"), color: Chart.colors.good },
        { key: "energy", title: qsTr("Active calories"), unit: "kcal" },
        { key: "hrv", title: qsTr("Nightly HRV"), unit: "ms" },
        { key: "rhr", title: qsTr("Resting heart rate"), unit: "bpm" },
        { key: "breath", title: qsTr("Respiratory rate"), unit: qsTr("/min"), decimals: 1 },
        { key: "temp", title: qsTr("Skin temperature"), unit: "°C", decimals: 2 },
        { key: "oxygen", title: qsTr("Blood oxygen"), unit: "%", decimals: 1 }
    ]
    property var catalog: overview.concat([
        { key: "start", title: qsTr("Bedtime") },
        { key: "end", title: qsTr("Wake-up time") },
        { key: "inBed", title: qsTr("Time in bed") },
        { key: "latency", title: qsTr("Sleep latency"), unit: "min" },
        { key: "awake", title: qsTr("Awake after sleep onset"), unit: "min" },
        { key: "awakenings", title: qsTr("Awakenings"), decimals: 1 },
        { key: "fragmentation", title: qsTr("Fragmentation index"), decimals: 1 },
        { key: "deep", title: qsTr("Deep sleep"), unit: "%" },
        { key: "rem", title: qsTr("REM sleep"), unit: "%" },
        { key: "light", title: qsTr("Light sleep"), unit: "%" },
        { key: "distance", title: qsTr("Distance"), unit: "km", decimals: 2 },
        { key: "total", title: qsTr("Total calories"), unit: "kcal" }
    ]).filter(function(m) { return !oura.hideCalories || m.unit !== "kcal"; })
    property var metrics: catalog.filter(function(m) {
        return root.detailed ? m.key === root.metricKey : root.overview.indexOf(m) >= 0;
    })
    spacing: Theme.paddingMedium

    function display(metric, value) {
        if (!Format.isNum(value)) return "—";
        if (metric.key === "start" || metric.key === "end") return Trends.clockLabel(value);
        if (metric.key === "sleep" || metric.key === "inBed") return Format.fmtDurationMinutes(value);
        return Format.fmt(value, metric.decimals || 0) + (metric.unit ? " " + metric.unit : "");
    }

    Card {
        id: regularity
        property var timing: Trends.sleepTiming(root.dataSet)
        visible: !root.detailed && timing.nights > 0
        SectionTitle { text: qsTr("Sleep timing · 14 days") }
        Label {
            width: parent.width
            text: regularity.timing.pairs
                  ? qsTr("Bedtime shifted by %1 min and wake time by %2 min on average.")
                    .arg(regularity.timing.bedtime).arg(regularity.timing.wake)
                  : qsTr("Record two consecutive nights to compare sleep times.")
            font.pixelSize: Theme.fontSizeSmall
            color: Chart.colors.ink
            wrapMode: Text.Wrap
        }
        Label {
            width: parent.width
            text: qsTr("%1 of 14 nights · %2 consecutive pairs")
                  .arg(regularity.timing.nights).arg(regularity.timing.pairs)
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Chart.colors.muted
            wrapMode: Text.Wrap
        }
    }

    Button {
        visible: !root.detailed
        anchors.horizontalCenter: parent.horizontalCenter
        text: qsTr("Browse trends")
        onClicked: pageStack.push(Qt.resolvedUrl("../pages/TrendsPage.qml"))
    }

    SegmentedControl {
        model: root.detailed ? [qsTr("7 d"), qsTr("30 d"), qsTr("90 d"), qsTr("365 d")]
                             : [qsTr("7 days"), qsTr("30 days")]
        currentIndex: [7, 30, 90, 365].indexOf(root.days)
        onSelected: root.days = [7, 30, 90, 365][index]
    }

    Row {
        width: parent.width
        NavButton {
            objectName: "earlierPeriod"
            visible: root.detailed
            enabled: root.dataSet.first !== null && root.endDay - root.days >= root.dataSet.first
            onClicked: root.offset++
        }
        Label {
            width: parent.width - (root.detailed ? 2 * Theme.itemSizeExtraSmall : 0)
            height: root.detailed ? Theme.itemSizeExtraSmall : implicitHeight
            horizontalAlignment: root.detailed ? Text.AlignHCenter : Text.AlignLeft
            verticalAlignment: Text.AlignVCenter
            text: root.endDay === null ? qsTr("Sync to see dated sleep and activity trends.")
                  : qsTr("%1 – %2").arg(Trends.dateLabel(root.endDay - root.days + 1))
                                    .arg(Trends.dateLabel(root.endDay))
            font.pixelSize: Theme.fontSizeSmall
            color: Chart.colors.ink
            wrapMode: Text.Wrap
        }
        NavButton {
            visible: root.detailed
            enabled: root.offset > 0
            glyph: "›"
            onClicked: root.offset--
        }
    }

    Label {
        width: parent.width
        visible: root.dataSet.last !== null
        text: qsTr("Daily averages use recorded days only. Sleep counts on the wake date. Touch a chart to inspect a day.")
        color: Chart.colors.muted
        font.pixelSize: Theme.fontSizeExtraSmall
        wrapMode: Text.Wrap
    }

    Repeater {
        model: root.metrics
        Card {
            id: tile
            property var metric: modelData
            property var current: Trends.period(root.dataSet, root.endDay, root.days, metric.key, root.goal)
            property var previous: Trends.period(root.dataSet, root.endDay - root.days, root.days, metric.key, root.goal)
            property var heights: current.values.map(function(v) { return Trends.barValue(tile.metric.key, v); })
            property real peak: Math.max.apply(null, [1].concat(heights))
            property int selected: -1
            onCurrentChanged: selected = -1
            visible: current.count > 0 || (root.detailed && root.endDay !== null)
            width: root.width

            Label {
                width: parent.width
                text: tile.metric.title
                color: Chart.colors.ink2
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
            Label {
                width: parent.width
                text: tile.selected < 0 ? root.display(tile.metric, tile.current.mean)
                      : Trends.dateLabel(root.endDay - root.days + 1 + tile.selected)
                        + "   " + root.display(tile.metric, tile.current.values[tile.selected])
                font.pixelSize: tile.selected < 0 ? Theme.fontSizeLarge : Theme.fontSizeMedium
                color: Chart.colors.ink
                wrapMode: Text.Wrap
            }
            Item {
                id: bars
                width: parent.width
                height: Theme.itemSizeSmall
                Repeater {
                    model: tile.heights
                    Rectangle {
                        property real slotWidth: bars.width / root.days
                        x: (index + 0.15) * slotWidth
                        width: slotWidth * 0.7
                        anchors.bottom: parent.bottom
                        height: Format.isNum(modelData) ? Math.max(2, bars.height * modelData / tile.peak) : 1
                        radius: Math.min(width / 3, Theme.paddingSmall)
                        Rectangle {
                            visible: root.detailed && root.endDay !== null
                                     && !!oura.tags[Trends.dateLabel(root.endDay - root.days + 1 + index)]
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: parent.height + 2
                            width: Math.min(8, parent.slotWidth)
                            height: 6
                            radius: 3
                            color: Chart.colors.wake
                        }
                        color: index === tile.selected || index === root.selectedDay ? Chart.colors.ink
                               : !Format.isNum(modelData) ? Chart.colors.rule
                               : tile.metric.color || Chart.colors.light
                    }
                }
                MouseArea {
                    objectName: "trendScrubber"
                    property real startX
                    property real startY
                    anchors.fill: parent
                    function selectDay(x) {
                        tile.selected = Math.max(0, Math.min(root.days - 1, Math.floor(x * root.days / width)));
                    }
                    onPressed: {
                        startX = mouse.x;
                        startY = mouse.y;
                        preventStealing = false;
                        selectDay(mouse.x);
                    }
                    onPositionChanged: {
                        if (!pressed) return;
                        var dx = Math.abs(mouse.x - startX);
                        if (dx > 2 && dx > Math.abs(mouse.y - startY))
                            preventStealing = true;
                        selectDay(mouse.x);
                    }
                    onReleased: {
                        if (root.detailed) root.selectedDay = tile.selected;
                        preventStealing = false;
                        tile.selected = -1;
                    }
                    onCanceled: { preventStealing = false; tile.selected = -1; }
                }
            }
            Label {
                width: parent.width
                text: qsTr("%1 of %2 days recorded").arg(tile.current.count).arg(root.days)
                      + (tile.previous.count ? qsTr(" · Previous %1 days averaged %2 (%3 recorded)")
                          .arg(root.days).arg(root.display(tile.metric, tile.previous.mean)).arg(tile.previous.count) : "")
                color: Chart.colors.muted
                font.pixelSize: Theme.fontSizeExtraSmall
                wrapMode: Text.Wrap
            }
            Label {
                width: parent.width
                readonly property var rate: root.detailed ? Trends.weeklyChange(tile.current.values, tile.metric.key) : null
                visible: Format.isNum(rate)
                text: {
                    if (!visible) return "";
                    var m = tile.metric;
                    var unit = m.key === "sleep" || m.key === "inBed" ? qsTr("min")
                             : m.unit === "%" ? qsTr("percentage points")
                             : m.key === "steps" ? qsTr("steps") : (m.unit || "");
                    var change = Format.fmt(Math.abs(rate), Math.max(1, m.decimals || 0));
                    var sign = Number(change) === 0 ? "" : rate > 0 ? "+" : "−";
                    return qsTr("Fitted weekly change · %1").arg(sign + change + (unit ? " " + unit : ""));
                }
                color: Chart.colors.ink2
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
            Label {
                width: parent.width
                visible: tile.metric.key === "steps" && !oura.restMode
                text: qsTr("%1 days at or above %2 steps").arg(tile.current.hits).arg(root.goal)
                color: Chart.colors.good
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
        }
    }

    Label {
        width: parent.width
        visible: root.detailed && root.endDay !== null
        wrapMode: Text.Wrap
        color: Chart.colors.ink2
        textFormat: Text.PlainText
        font.pixelSize: Theme.fontSizeSmall
        text: root.selectedDate && root.metrics.length
              ? root.selectedDate + " · " + root.display(root.metrics[0],
                    (root.dataSet.rows[root.endDay - root.days + 1 + root.selectedDay] || {})[root.metricKey])
                + "\n" + (oura.tags[root.selectedDate] || []).join(" · ")
              : qsTr("Gold dots mark tagged days. Tap a bar to see its date and tags.")
    }
    Button {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.detailed && root.selectedDate.length > 0
        text: qsTr("Edit tags")
        onClicked: pageStack.push(Qt.resolvedUrl("../pages/TagsPage.qml"), { dateKey: root.selectedDate })
    }
}
