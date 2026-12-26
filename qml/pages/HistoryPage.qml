import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Format.js" as Format
import "../components/Chart.js" as Chart

// Sleep/activity history with open_health-style detail: hypnogram, signal
// lanes, stage breakdown, movement ridge and hourly HR. Plain Flickable +
// Column; no scroll decorator (dynamic models).
Page {
    id: page
    backgroundColor: Chart.colors.bg
    showNavigationIndicator: false

    // --- data ---------------------------------------------------------------

    property var summary: Format.parseJson(oura.summaryJson)
    property var nights: Format.arr(summary.nights)

    property var hourly: Format.parseJson(oura.hourlyHrJson)
    property var hours: Format.arr(hourly.hours)
    // Show the most recent 24 entries only.
    property var recentHours: hours.length > 24 ? hours.slice(hours.length - 24) : hours
    property var hourScaleData: Format.hourScale(recentHours)

    property int selectedIndex: 0
    property int clampedIndex: Format.clampIndex(selectedIndex, Math.max(nights.length - 1, 0))
    property var selectedNight: (nights.length > 0) ? nights[clampedIndex] : null

    property int viewMode: 0 // 0 = Sleep, 1 = Activity

    property var dayTicks: [
        { label: "00", frac: 0 },
        { label: "06", frac: 0.25 },
        { label: "12", frac: 0.5 },
        { label: "18", frac: 0.75 },
        { label: "24", frac: 1 }
    ]

    property var activityKeys: Format.activityKeys(summary.activity_daily)
    property int activityIndex: -1
    property int clampedActivityIndex: activityKeys.length > 0
        ? (activityIndex < 0 ? activityKeys.length - 1
                             : Format.clampIndex(activityIndex, activityKeys.length - 1))
        : 0
    property string selectedActivityKey: activityKeys.length > 0
        ? activityKeys[clampedActivityIndex] : ""
    property var selectedActivity: page.activityFor(summary, selectedActivityKey)
    property var selectedProfileRaw: Format.profileFor(summary, selectedActivityKey)
    property var selectedActivityNight: Format.nightForWake(nights, selectedActivityKey)
    property var selectedActivityWindow: page.chartWindow(selectedProfileRaw, selectedActivityNight)
    property var selectedProfile: (Format.isObj(selectedActivityWindow)
                                    && Format.arr(selectedActivityWindow.profile).length > 0)
                                   ? Format.arr(selectedActivityWindow.profile) : []
    property var profileStats: Format.profileStats(selectedProfile)
    property var activityTicks: (Format.isObj(selectedActivityWindow)
                                  && Format.arr(selectedActivityWindow.ticks).length > 0)
                                 ? Format.arr(selectedActivityWindow.ticks) : page.dayTicks

    property real contentWidth: page.width - 2 * Theme.horizontalPageMargin
    property real gutterWidth: Math.round(contentWidth * 0.27)

    property var sleepStages: Chart.pickStages(selectedNight, "steps")
    property var sleepHourTicks: page.buildSleepTicks(selectedNight)
    property var hourAxisTicks: page.buildHourTicks(recentHours)

    onNightsChanged: {
        if (nights.length === 0) {
            page.selectedIndex = 0;
        } else if (page.selectedIndex >= nights.length) {
            page.selectedIndex = nights.length - 1;
        }
    }

    // --- helpers ------------------------------------------------------------

    function activityFor(sum, key) {
        if (!Format.isObj(sum) || !Format.isObj(sum.activity_daily) || !key) {
            return null;
        }
        var day = sum.activity_daily[key];
        return Format.isObj(day) ? day : null;
    }

    function stepNight(direction) {
        if (page.nights.length === 0) {
            return;
        }
        page.selectedIndex = Format.clampIndex(page.clampedIndex + direction,
                                               page.nights.length - 1);
    }

    function stepActivity(direction) {
        if (page.activityKeys.length === 0) {
            return;
        }
        page.activityIndex = Format.clampIndex(page.clampedActivityIndex + direction,
                                               page.activityKeys.length - 1);
    }

    function seriesOf(night, key) {
        if (!night || !Format.isObj(night.series)) {
            return [];
        }
        return Format.arr(night.series[key]);
    }

    function seriesSpan(night, key) {
        if (key === "temp" && night && Format.isObj(night.series)) {
            return Chart.validSpan(night.series.temp_span);
        }
        return [0, 1];
    }

    function seriesX(night, key) {
        if (key === "motion" && night && Format.isObj(night.series)) {
            return Format.arr(night.series.motion_time);
        }
        return [];
    }

    function parseHm(s) {
        if (!s) {
            return null;
        }
        var parts = String(s).split(":");
        var h = parseInt(parts[0], 10);
        var m = parts.length > 1 ? parseInt(parts[1], 10) : 0;
        if (!Format.isNum(h) || !Format.isNum(m)) {
            return null;
        }
        return h * 60 + m;
    }

    // Restrict the 24h activity profile to the wake-to-bed wake window when
    // the matching night is known, so the chart's wake/bed labels and axis line
    // up with the plotted buckets (as open_health's activity screen does).
    function chartWindow(profile, night) {
        var full = Format.arr(profile);
        if (!night || full.length < 2) {
            return { profile: full, ticks: page.dayTicks };
        }
        var wake = page.parseHm(night.end);
        var bed = page.parseHm(night.start);
        if (wake === null || bed === null || bed <= wake) {
            return { profile: full, ticks: page.dayTicks };
        }
        var startBucket = Math.max(0, Math.floor(wake / 15));
        var endBucket = Math.min(full.length, Math.ceil(bed / 15));
        if (endBucket - startBucket < 2) {
            return { profile: full, ticks: page.dayTicks };
        }
        return {
            profile: full.slice(startBucket, endBucket),
            ticks: Format.clockTicks(wake, bed, 5)
        };
    }

    function metricOf(night, key) {
        if (!night || !Format.isObj(night.metrics) || !Format.isNum(night.metrics[key])) {
            return null;
        }
        return night.metrics[key];
    }

    function metricText(night, key, decimals) {
        var v = page.metricOf(night, key);
        if (!Format.isNum(v)) {
            return "\u2014";
        }
        return Format.fmt(v, decimals);
    }

    function stepsValueFor(day) {
        return day ? Format.stepsValue(day.steps) : "\u2014";
    }

    function stepsUnitFor(day) {
        return day ? Format.stepsUnit(day.steps) : "";
    }

    function buildSleepTicks(night) {
        if (!night) {
            return [];
        }
        return Chart.hourTicks(night.start, night.end);
    }

    function buildHourTicks(list) {
        var out = [];
        if (!list || list.length === 0) {
            return out;
        }
        var count = list.length >= 5 ? 5 : list.length;
        for (var i = 0; i < count; i++) {
            var idx = count > 1 ? Math.round(i * (list.length - 1) / (count - 1)) : 0;
            if (!Format.isObj(list[idx])) {
                continue;
            }
            out.push({
                label: Format.hourLabel(list[idx]),
                frac: (idx + 0.5) / list.length
            });
        }
        return out;
    }

    function navDateText() {
        if (page.viewMode === 0) {
            var n = page.selectedNight;
            return n ? (n.date || n.ymd || "") : qsTr("No nights");
        }
        return page.selectedActivityKey.length > 0 ? page.selectedActivityKey : qsTr("No activity");
    }

    function navSubText() {
        if (page.viewMode === 0) {
            if (page.nights.length === 0) {
                return "";
            }
            return qsTr("Night %1 of %2").arg(page.clampedIndex + 1).arg(page.nights.length);
        }
        if (page.activityKeys.length === 0) {
            return "";
        }
        return qsTr("Day %1 of %2").arg(page.clampedActivityIndex + 1).arg(page.activityKeys.length);
    }

    // --- UI -----------------------------------------------------------------

    PageHeader {
        id: header
        title: qsTr("History")
        titleColor: Chart.colors.ink
    }

    Flickable {
        id: flickable

        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        clip: true
        contentHeight: content.y + content.height + Theme.paddingLarge * 2
        contentWidth: width

        Column {
            id: content
            x: Theme.horizontalPageMargin
            y: Theme.paddingMedium
            width: page.contentWidth
            spacing: Theme.paddingLarge

            // Status rows ----------------------------------------------------

            Label {
                width: parent.width
                visible: oura.busy
                text: (oura.busyText.length > 0) ? oura.busyText : qsTr("Working\u2026")
                color: Theme.primaryColor
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }

            Label {
                width: parent.width
                visible: oura.errorText.length > 0
                text: oura.errorText
                color: Chart.colors.bad
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }

            Label {
                width: parent.width
                visible: !oura.busy && oura.errorText.length === 0 && oura.infoText.length > 0
                text: oura.infoText
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                wrapMode: Text.Wrap
            }

            // Empty state ----------------------------------------------------

            Label {
                width: parent.width
                visible: page.nights.length === 0 && page.activityKeys.length === 0 && !oura.busy
                text: qsTr("No sleep nights yet.\nSync your ring or enable demo mode in Settings.")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }

            // Sleep / Activity switch ----------------------------------------

            SegmentedControl {
                visible: page.nights.length > 0 || page.activityKeys.length > 0
                width: Math.round(parent.width * 0.62)
                x: Math.round((parent.width - width) / 2)
                model: [qsTr("Sleep"), qsTr("Activity")]
                currentIndex: page.viewMode
                onSelected: page.viewMode = index
            }

            // Date navigation ------------------------------------------------

            Item {
                width: parent.width
                height: Math.max(prevButton.height, navCol.height, nextButton.height)
                visible: (page.viewMode === 0 && page.nights.length > 0)
                         || (page.viewMode === 1 && page.activityKeys.length > 0)

                NavButton {
                    id: prevButton
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "\u2039"
                    enabled: page.viewMode === 0
                             ? page.clampedIndex < page.nights.length - 1
                             : page.clampedActivityIndex > 0
                    onClicked: {
                        if (page.viewMode === 0) {
                            page.stepNight(1);
                        } else {
                            page.stepActivity(-1);
                        }
                    }
                }

                NavButton {
                    id: nextButton
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "\u203a"
                    enabled: page.viewMode === 0
                             ? page.clampedIndex > 0
                             : page.clampedActivityIndex < page.activityKeys.length - 1
                    onClicked: {
                        if (page.viewMode === 0) {
                            page.stepNight(-1);
                        } else {
                            page.stepActivity(1);
                        }
                    }
                }

                Column {
                    id: navCol
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - 2 * (prevButton.width + Theme.paddingSmall))
                    spacing: 0

                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: page.navDateText()
                        color: Theme.primaryColor
                        font.pixelSize: Theme.fontSizeMedium
                        elide: Text.ElideRight
                    }

                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: page.navSubText()
                        color: Theme.rgba(Theme.primaryColor, 0.56)
                        font.pixelSize: Theme.fontSizeTiny
                        elide: Text.ElideRight
                    }
                }
            }

            // Sleep detail ---------------------------------------------------

            Label {
                width: parent.width
                visible: page.viewMode === 0 && page.nights.length === 0
                         && page.activityKeys.length > 0 && !oura.busy
                text: qsTr("No sleep nights yet. Sync your ring to read a night.")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }

            Column {
                width: parent.width
                visible: page.viewMode === 0 && page.selectedNight !== null
                spacing: Theme.paddingLarge

                // Top stats: in bed / asleep / efficiency / bedtime.
                Row {
                    width: parent.width
                    spacing: Theme.paddingSmall

                    Metric {
                        width: (parent.width - parent.spacing * 3) / 4
                        labelAbove: false
                        label: qsTr("In bed")
                        value: {
                            var n = page.selectedNight;
                            return (n && Format.isNum(n.in_bed_h)) ? Format.fmt(n.in_bed_h, 1) : "\u2014";
                        }
                        unit: qsTr("h")
                        valueSize: Theme.fontSizeExtraLarge
                        unitSize: Theme.fontSizeMedium
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }

                    Metric {
                        width: (parent.width - parent.spacing * 3) / 4
                        labelAbove: false
                        label: qsTr("Asleep")
                        value: Format.fmt(Format.minutesToHours(page.metricOf(page.selectedNight, "asleep_min")), 1)
                        unit: qsTr("h")
                        valueSize: Theme.fontSizeExtraLarge
                        unitSize: Theme.fontSizeMedium
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }

                    Metric {
                        width: (parent.width - parent.spacing * 3) / 4
                        labelAbove: false
                        label: qsTr("Efficiency")
                        value: {
                            var n = page.selectedNight;
                            return (n && Format.isNum(n.efficiency)) ? Format.fmt(n.efficiency, 0) : "\u2014";
                        }
                        unit: qsTr("%")
                        valueSize: Theme.fontSizeExtraLarge
                        unitSize: Theme.fontSizeMedium
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }

                    Metric {
                        width: (parent.width - parent.spacing * 3) / 4
                        labelAbove: false
                        label: qsTr("Bedtime")
                        value: (page.selectedNight && page.selectedNight.start) ? page.selectedNight.start : "\u2014"
                        sublabel: (page.selectedNight && page.selectedNight.end)
                                  ? qsTr("\u2192 %1").arg(page.selectedNight.end) : ""
                        valueSize: Theme.fontSizeExtraLarge
                        unitSize: Theme.fontSizeMedium
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }
                }

                // Stages & signals -------------------------------------------

                Column {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    SectionTitle {
                        text: qsTr("Sleep stages & signals")
                    }

                    Row {
                        spacing: Theme.paddingMedium

                        Repeater {
                            model: [
                                { label: qsTr("Deep"), color: Chart.colors.deep },
                                { label: qsTr("Light"), color: Chart.colors.light },
                                { label: qsTr("REM"), color: Chart.colors.rem },
                                { label: qsTr("Awake"), color: Chart.colors.wake }
                            ]

                            Row {
                                spacing: Theme.paddingSmall / 2

                                Rectangle {
                                    width: Theme.fontSizeTiny * 0.8
                                    height: width
                                    radius: width / 4
                                    color: modelData.color
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Label {
                                    text: modelData.label
                                    color: Theme.rgba(Theme.primaryColor, 0.62)
                                    font.pixelSize: Theme.fontSizeTiny
                                }
                            }
                        }
                    }

                    // Stepped hypnogram in the same plot lane as the signals.
                    Item {
                        width: parent.width
                        height: Theme.fontSizeLarge * 1.9

                        Label {
                            width: Math.max(0, page.gutterWidth - Theme.paddingSmall)
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("Hypnogram")
                            color: Theme.rgba(Theme.primaryColor, 0.58)
                            font.pixelSize: Theme.fontSizeTiny
                            elide: Text.ElideRight
                        }

                        Hypnogram {
                            x: page.gutterWidth
                            width: parent.width - page.gutterWidth
                            height: parent.height
                            mode: "steps"
                            stages: page.sleepStages
                        }
                    }

                    SignalLane {
                        width: parent.width
                        height: Theme.fontSizeLarge * 1.55
                        gutterWidth: page.gutterWidth
                        label: qsTr("Heart rate")
                        valueText: Chart.meanText(page.seriesOf(page.selectedNight, "hr"), 0, qsTr("bpm"))
                        series: page.seriesOf(page.selectedNight, "hr")
                    }

                    SignalLane {
                        width: parent.width
                        height: Theme.fontSizeLarge * 1.55
                        gutterWidth: page.gutterWidth
                        label: qsTr("HRV")
                        valueText: Chart.meanText(page.seriesOf(page.selectedNight, "hrv"), 0, qsTr("ms"))
                        series: page.seriesOf(page.selectedNight, "hrv")
                    }

                    SignalLane {
                        width: parent.width
                        height: Theme.fontSizeLarge * 1.55
                        gutterWidth: page.gutterWidth
                        label: qsTr("Blood O\u2082")
                        valueText: Chart.meanText(page.seriesOf(page.selectedNight, "spo2"), 0, qsTr("%"))
                        series: page.seriesOf(page.selectedNight, "spo2")
                    }

                    SignalLane {
                        width: parent.width
                        height: Theme.fontSizeLarge * 1.55
                        gutterWidth: page.gutterWidth
                        label: qsTr("Skin temp")
                        valueText: Chart.meanText(page.seriesOf(page.selectedNight, "temp"), 1, qsTr("\u00b0C"))
                        series: page.seriesOf(page.selectedNight, "temp")
                        span: page.seriesSpan(page.selectedNight, "temp")
                    }

                    SignalLane {
                        width: parent.width
                        height: Theme.fontSizeLarge * 1.55
                        gutterWidth: page.gutterWidth
                        label: qsTr("Motion")
                        valueText: Chart.sumText(page.seriesOf(page.selectedNight, "motion"), 0, qsTr("s"))
                        series: page.seriesOf(page.selectedNight, "motion")
                        xPositions: page.seriesX(page.selectedNight, "motion")
                    }

                    TimeAxis {
                        width: parent.width
                        leftInset: page.gutterWidth
                        ticks: page.sleepHourTicks
                    }
                }

                // Stage distribution & metrics --------------------------------

                Column {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    SectionTitle {
                        text: qsTr("Sleep stages")
                    }

                    StageBar {
                        width: parent.width
                        barHeight: Theme.fontSizeSmall * 0.45
                        deep: page.selectedNight && Format.isNum(page.selectedNight.deep_pct) ? page.selectedNight.deep_pct : 0
                        light: page.selectedNight && Format.isNum(page.selectedNight.light_pct) ? page.selectedNight.light_pct : 0
                        rem: page.selectedNight && Format.isNum(page.selectedNight.rem_pct) ? page.selectedNight.rem_pct : 0
                        wake: page.selectedNight && Format.isNum(page.selectedNight.wake_pct) ? page.selectedNight.wake_pct : 0
                    }

                    Row {
                        width: parent.width
                        spacing: Theme.paddingSmall

                        Label {
                            width: (parent.width - parent.spacing * 3) / 4
                            text: {
                                var n = page.selectedNight;
                                return (n && Format.isNum(n.deep_pct))
                                       ? qsTr("Deep %1%").arg(Format.fmt(n.deep_pct, 0)) : "\u2014";
                            }
                            color: Theme.rgba(Theme.primaryColor, 0.72)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            elide: Text.ElideRight
                        }

                        Label {
                            width: (parent.width - parent.spacing * 3) / 4
                            text: {
                                var n = page.selectedNight;
                                return (n && Format.isNum(n.light_pct))
                                       ? qsTr("Light %1%").arg(Format.fmt(n.light_pct, 0)) : "\u2014";
                            }
                            color: Theme.rgba(Theme.primaryColor, 0.72)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            elide: Text.ElideRight
                        }

                        Label {
                            width: (parent.width - parent.spacing * 3) / 4
                            text: {
                                var n = page.selectedNight;
                                return (n && Format.isNum(n.rem_pct))
                                       ? qsTr("REM %1%").arg(Format.fmt(n.rem_pct, 0)) : "\u2014";
                            }
                            color: Theme.rgba(Theme.primaryColor, 0.72)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            elide: Text.ElideRight
                        }

                        Label {
                            width: (parent.width - parent.spacing * 3) / 4
                            text: {
                                var n = page.selectedNight;
                                return (n && Format.isNum(n.wake_pct))
                                       ? qsTr("Awake %1%").arg(Format.fmt(n.wake_pct, 0)) : "\u2014";
                            }
                            color: Theme.rgba(Theme.primaryColor, 0.72)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            elide: Text.ElideRight
                        }
                    }

                    Item {
                        width: parent.width
                        height: Theme.paddingSmall
                    }

                    Row {
                        width: parent.width
                        spacing: Theme.paddingMedium

                        Metric {
                            width: (parent.width - parent.spacing * 2) / 3
                            labelAbove: false
                            label: qsTr("Sleep onset")
                            value: page.metricText(page.selectedNight, "sol_min", 0)
                            unit: qsTr("min")
                            valueSize: Theme.fontSizeLarge
                            unitSize: Theme.fontSizeSmall
                            labelSize: Theme.fontSizeTiny
                            lineSpacing: Theme.paddingSmall / 2
                        }

                        Metric {
                            width: (parent.width - parent.spacing * 2) / 3
                            labelAbove: false
                            label: qsTr("REM latency")
                            value: page.metricText(page.selectedNight, "rem_latency_min", 0)
                            unit: qsTr("min")
                            valueSize: Theme.fontSizeLarge
                            unitSize: Theme.fontSizeSmall
                            labelSize: Theme.fontSizeTiny
                            lineSpacing: Theme.paddingSmall / 2
                        }

                        Metric {
                            width: (parent.width - parent.spacing * 2) / 3
                            labelAbove: false
                            label: qsTr("Awake \u00b7 WASO")
                            value: page.metricText(page.selectedNight, "waso_min", 0)
                            unit: qsTr("min")
                            valueSize: Theme.fontSizeLarge
                            unitSize: Theme.fontSizeSmall
                            labelSize: Theme.fontSizeTiny
                            lineSpacing: Theme.paddingSmall / 2
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: Theme.paddingMedium

                        Metric {
                            width: (parent.width - parent.spacing * 2) / 3
                            labelAbove: false
                            label: qsTr("Awakenings")
                            value: page.metricText(page.selectedNight, "awakenings", 0)
                            valueSize: Theme.fontSizeLarge
                            unitSize: Theme.fontSizeSmall
                            labelSize: Theme.fontSizeTiny
                            lineSpacing: Theme.paddingSmall / 2
                        }

                        Metric {
                            width: (parent.width - parent.spacing * 2) / 3
                            labelAbove: false
                            label: qsTr("Sleep cycles")
                            value: page.metricText(page.selectedNight, "cycles", 0)
                            valueSize: Theme.fontSizeLarge
                            unitSize: Theme.fontSizeSmall
                            labelSize: Theme.fontSizeTiny
                            lineSpacing: Theme.paddingSmall / 2
                        }

                        Metric {
                            width: (parent.width - parent.spacing * 2) / 3
                            labelAbove: false
                            label: qsTr("Fragmentation")
                            value: page.metricText(page.selectedNight, "frag_index", 1)
                            unit: qsTr("/h")
                            valueSize: Theme.fontSizeLarge
                            unitSize: Theme.fontSizeSmall
                            labelSize: Theme.fontSizeTiny
                            lineSpacing: Theme.paddingSmall / 2
                        }
                    }

                    Label {
                        width: parent.width
                        visible: page.selectedNight !== null
                                 && page.selectedNight.staging_source !== undefined
                                 && page.selectedNight.staging_source !== ""
                        text: {
                            var n = page.selectedNight;
                            if (!n || !n.staging_source) {
                                return "";
                            }
                            return qsTr("Staging: %1").arg(n.staging_source);
                        }
                        color: Theme.rgba(Theme.primaryColor, 0.52)
                        font.pixelSize: Theme.fontSizeTiny
                        elide: Text.ElideRight
                    }
                }
            }

            // Activity detail ------------------------------------------------

            Label {
                width: parent.width
                visible: page.viewMode === 1 && page.selectedActivity === null
                text: qsTr("No activity recorded for this day.")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }

            Column {
                width: parent.width
                visible: page.viewMode === 1 && page.selectedActivity !== null
                spacing: Theme.paddingLarge

                Row {
                    width: parent.width
                    spacing: Theme.paddingSmall

                    Metric {
                        width: (parent.width - parent.spacing * 3) / 4
                        labelAbove: false
                        label: qsTr("Steps")
                        value: page.stepsValueFor(page.selectedActivity)
                        unit: page.stepsUnitFor(page.selectedActivity)
                        valueSize: Theme.fontSizeExtraLarge
                        unitSize: Theme.fontSizeMedium
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }

                    Metric {
                        width: (parent.width - parent.spacing * 3) / 4
                        labelAbove: false
                        label: qsTr("Active kcal")
                        value: page.selectedActivity ? Format.fmtInt(page.selectedActivity.active_kcal) : "\u2014"
                        valueSize: Theme.fontSizeExtraLarge
                        unitSize: Theme.fontSizeMedium
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }

                    Metric {
                        width: (parent.width - parent.spacing * 3) / 4
                        labelAbove: false
                        label: qsTr("Total kcal")
                        value: page.selectedActivity ? Format.fmtInt(page.selectedActivity.total_kcal) : "\u2014"
                        valueSize: Theme.fontSizeExtraLarge
                        unitSize: Theme.fontSizeMedium
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }

                    Metric {
                        width: (parent.width - parent.spacing * 3) / 4
                        labelAbove: false
                        label: qsTr("Distance")
                        value: Format.fmt(Format.kmOf(page.selectedActivity ? page.selectedActivity.distance_m : null), 1)
                        unit: qsTr("km")
                        valueSize: Theme.fontSizeExtraLarge
                        unitSize: Theme.fontSizeMedium
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }
                }

                Column {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    SectionTitle {
                        text: qsTr("Movement across the day")
                    }

                    Item {
                        width: parent.width
                        height: Math.max(moveLeft.height, moveRight.height)

                        Label {
                            id: moveLeft
                            anchors.left: parent.left
                            width: parent.width * 0.48
                            elide: Text.ElideRight
                            text: {
                                var n = page.selectedActivityNight;
                                if (n && n.end) {
                                    return qsTr("wake %1").arg(n.end);
                                }
                                return page.selectedActivityKey;
                            }
                            color: Theme.rgba(Theme.primaryColor, 0.62)
                            font.pixelSize: Theme.fontSizeTiny
                        }

                        Label {
                            id: moveRight
                            anchors.right: parent.right
                            width: parent.width * 0.48
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                            visible: page.selectedActivityNight !== null
                            text: {
                                var n = page.selectedActivityNight;
                                return (n && n.start) ? qsTr("bed %1").arg(n.start) : "";
                            }
                            color: Theme.rgba(Theme.primaryColor, 0.62)
                            font.pixelSize: Theme.fontSizeTiny
                        }
                    }

                    MovementRidge {
                        width: parent.width
                        height: Theme.fontSizeLarge * 4.4
                        profile: page.selectedProfile
                    }

                    TimeAxis {
                        width: parent.width
                        ticks: page.activityTicks
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    Metric {
                        width: (parent.width - parent.spacing * 2) / 3
                        labelAbove: false
                        label: qsTr("Active")
                        value: Format.fmtDurationMinutes(page.profileStats.activeMin)
                        valueSize: Theme.fontSizeLarge
                        unitSize: Theme.fontSizeSmall
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }

                    Metric {
                        width: (parent.width - parent.spacing * 2) / 3
                        labelAbove: false
                        label: qsTr("Lightly active")
                        value: Format.fmtDurationMinutes(page.profileStats.lightMin)
                        valueSize: Theme.fontSizeLarge
                        unitSize: Theme.fontSizeSmall
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }

                    Metric {
                        width: (parent.width - parent.spacing * 2) / 3
                        labelAbove: false
                        label: qsTr("Peak intensity")
                        value: Format.fmt(page.profileStats.peak, 1)
                        unit: qsTr("MET")
                        valueSize: Theme.fontSizeLarge
                        unitSize: Theme.fontSizeSmall
                        labelSize: Theme.fontSizeTiny
                        lineSpacing: Theme.paddingSmall / 2
                    }
                }
            }

            // Hourly heart rate ----------------------------------------------

            Column {
                width: parent.width
                visible: page.hours.length > 0
                spacing: Theme.paddingMedium

                SectionTitle {
                    text: qsTr("Hourly heart rate")
                }

                Label {
                    width: parent.width
                    text: {
                        var parts = [];
                        if (Format.isObj(page.hourly.latest) && Format.isNum(page.hourly.latest.bpm)) {
                            parts.push(qsTr("Now %1 bpm").arg(Format.fmtInt(page.hourly.latest.bpm)));
                        }
                        parts.push(qsTr("last %1 hours").arg(page.recentHours.length));
                        return parts.join("  \u00b7  ");
                    }
                    color: Theme.rgba(Theme.primaryColor, 0.62)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Card {
                    width: parent.width
                    padding: Theme.paddingMedium
                    spacing: Theme.paddingSmall

                    HourlyHrChart {
                        width: parent.width
                        height: Theme.fontSizeLarge * 3.4
                        hours: page.recentHours
                        scaleMin: page.hourScaleData.min
                        scaleMax: page.hourScaleData.max
                    }

                    TimeAxis {
                        width: parent.width
                        leftInset: 6
                        rightInset: 6
                        showTickMarks: false
                        ticks: page.hourAxisTicks
                    }
                }
            }

            // Bottom padding
            Item {
                width: parent.width
                height: Theme.paddingSmall
            }
        }
    }
}
