import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Format.js" as Format
import "../components/Chart.js" as Chart

// Main dashboard: latest night, vitals, activity, symptoms.
// Plain Flickable + Column (scroll-decorator-free per Silica traps).
Page {
    id: page
    backgroundColor: Chart.colors.bg
    showNavigationIndicator: false

    // --- data ---------------------------------------------------------------

    property var summary: Format.parseJson(oura.summaryJson)
    property var nights: Format.arr(summary.nights)
    property var latestNight: (nights.length > 0) ? nights[0] : null
    property var vitals: Format.obj(summary.vitals)
    property var hrVitals: Format.obj(vitals.hrv)
    property var rhrVitals: Format.obj(vitals.rhr)
    property var hrLatest: Format.isObj(vitals.hr) ? vitals.hr : null
    property var sleepDebt: Format.isObj(summary.sleep_debt) ? summary.sleep_debt : null
    property var symptoms: Format.isObj(summary.symptoms) ? summary.symptoms : null
    property var fitness: Format.obj(summary.fitness)
    property var device: Format.obj(summary.device)

    property var activityKey: Format.latestActivityKey(summary.activity_daily)
    property var activity: Format.isObj(summary.activity_daily) ? summary.activity_daily[activityKey] : null
    property var activityProfile: Format.profileFor(summary, activityKey)

    property var hourly: Format.parseJson(oura.hourlyHrJson)
    property var hours: Format.arr(hourly.hours)
    property var recentHours: hours.length > 24 ? hours.slice(hours.length - 24) : hours

    property bool hasData: nights.length > 0 || summary.digest !== undefined
    property string digestText: (summary && typeof summary.digest === "string") ? summary.digest : ""
    property string dateText: {
        var n = page.latestNight;
        if (!n) {
            return "";
        }
        return n.ymd || n.wake_ymd || n.date || "";
    }
    property string dayText: {
        var n = page.latestNight;
        if (!n) {
            return "";
        }
        return n.date || n.wake_ymd || n.ymd || "";
    }

    property var latestStages: Chart.pickStages(page.latestNight, "compact")
    property var hrvSpark: Format.arr(hrVitals.series)
    property var rhrSpark: Format.arr(rhrVitals.series)
    property var skinTempSpark: Format.nightSeries(nights, "skin_temp")
    property var spo2Spark: Format.nightSeries(nights, "spo2_mean")
    property var debtSpark: Format.debtSeries(sleepDebt)
    property var stepSpark: Format.dailySeries(summary.activity_daily, "steps")
    property var hourlySpark: Format.hourlyMedianSeries(recentHours)

    property string symptomStatus: (page.symptoms && page.symptoms.status)
                                   ? String(page.symptoms.status) : ""
    property color symptomColor: symptomStatus === "NO_SIGNS" ? Chart.colors.good
                                 : symptomStatus === "MINOR_SIGNS" ? Chart.colors.bad
                                 : symptomStatus.length > 0 ? Chart.colors.alert
                                 : Theme.secondaryColor
    property var scoreNumber: {
        var n = page.latestNight;
        if (n && Format.isObj(n.sleep_score) && Format.isNum(n.sleep_score.score)) {
            return n.sleep_score.score;
        }
        return NaN;
    }
    property color scoreColor: !Format.isNum(scoreNumber) ? Theme.rgba(Theme.primaryColor, 0.62)
                              : scoreNumber >= 85 ? Chart.colors.good
                              : scoreNumber >= 70 ? Chart.colors.wake
                              : Chart.colors.bad

    function scoreValue() {
        var n = page.latestNight;
        if (n && Format.isObj(n.sleep_score) && Format.isNum(n.sleep_score.score)) {
            return String(Math.round(n.sleep_score.score));
        }
        return "\u2014";
    }

    function sleepLine() {
        var n = page.latestNight;
        if (!n || !Format.isNum(n.efficiency)) {
            return "";
        }
        return qsTr("%1% efficiency").arg(Format.fmt(n.efficiency, 0));
    }

    function activityLine() {
        var a = page.activity;
        if (!a) {
            return qsTr("No activity yet");
        }
        return Format.fmtCount(a.steps) + qsTr(" steps  \u00b7  ")
             + Format.fmtInt(a.active_kcal) + qsTr(" kcal");
    }

    function stageSummary() {
        var n = page.latestNight;
        if (!n) {
            return "";
        }
        var parts = [];
        if (Format.isNum(n.deep_pct)) {
            parts.push(qsTr("Deep %1%").arg(Format.fmt(n.deep_pct, 0)));
        }
        if (Format.isNum(n.light_pct)) {
            parts.push(qsTr("Light %1%").arg(Format.fmt(n.light_pct, 0)));
        }
        if (Format.isNum(n.rem_pct)) {
            parts.push(qsTr("REM %1%").arg(Format.fmt(n.rem_pct, 0)));
        }
        if (Format.isNum(n.wake_pct)) {
            parts.push(qsTr("Awake %1%").arg(Format.fmt(n.wake_pct, 0)));
        }
        return parts.join("  \u00b7  ");
    }

    // --- UI -----------------------------------------------------------------

    PageTitleBar {
        id: header
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            leftMargin: Theme.horizontalPageMargin
            rightMargin: Theme.horizontalPageMargin
        }
        title: qsTr("Oura")
        detail: oura.demoMode ? qsTr("Demo data") : ""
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
            y: Theme.paddingSmall
            width: page.width - 2 * Theme.horizontalPageMargin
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

            // Empty state ------------------------------------------------------

            Column {
                width: parent.width
                visible: !page.hasData && !oura.busy
                spacing: Theme.paddingMedium

                Label {
                    width: parent.width
                    text: qsTr("No data yet")
                    color: Theme.primaryColor
                    font.pixelSize: Theme.fontSizeExtraLarge
                }

                Label {
                    width: parent.width
                    text: qsTr("Pair your ring and sync to see sleep, HRV and activity here. \u201cEnable demo mode\u201d in Settings shows sample data instead.")
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingLarge

                    Button {
                        width: (parent.width - parent.spacing) / 2
                        text: qsTr("Pair your ring")
                        onClicked: pageStack.push(Qt.resolvedUrl("RingPage.qml"))
                    }

                    Button {
                        width: (parent.width - parent.spacing) / 2
                        text: qsTr("Open Settings")
                        onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
                    }
                }
            }

            // Digest ------------------------------------------------------------

            Label {
                width: parent.width
                visible: page.hasData && page.digestText.length > 0
                text: page.digestText
                color: Theme.primaryColor
                font.pixelSize: Theme.fontSizeMedium
                wrapMode: Text.Wrap
                lineHeight: 1.15
            }

            // Date row above the daily card, matching open_health's layout.
            Label {
                width: parent.width
                visible: page.hasData && page.dateText.length > 0
                text: page.dateText
                color: Theme.rgba(Theme.primaryColor, 0.62)
                font.pixelSize: Theme.fontSizeTiny
                font.letterSpacing: 1.2
                elide: Text.ElideRight
            }

            // Sleep + activity card ---------------------------------------------

            Card {
                visible: page.hasData && page.latestNight !== null
                width: parent.width
                spacing: Theme.paddingMedium

                // Card header: day + sleep score.
                Item {
                    width: parent.width
                    height: Math.max(dayLabel.height, scoreLabel.height)

                    Label {
                        id: dayLabel
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.55
                        text: page.dayText
                        color: Theme.primaryColor
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Label {
                        id: scoreLabel
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.4
                        horizontalAlignment: Text.AlignRight
                        text: qsTr("Sleep score %1").arg(page.scoreValue())
                        color: page.scoreColor
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        elide: Text.ElideRight
                    }
                }

                // Sleep section.
                Item {
                    width: parent.width
                    height: Math.max(sleepTag.height, sleepDur.height)

                    Label {
                        id: sleepTag
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.45
                        text: qsTr("Sleep")
                        color: Theme.rgba(Theme.primaryColor, 0.62)
                        font.pixelSize: Theme.fontSizeExtraSmall
                        font.letterSpacing: 1.4
                        font.capitalization: Font.AllUppercase
                        elide: Text.ElideRight
                    }

                    Label {
                        id: sleepDur
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.5
                        horizontalAlignment: Text.AlignRight
                        text: (page.latestNight && Format.isNum(page.latestNight.in_bed_h))
                              ? Format.fmtDurationHours(page.latestNight.in_bed_h) : "\u2014"
                        color: Theme.primaryColor
                        font.pixelSize: Theme.fontSizeMedium
                        elide: Text.ElideRight
                    }
                }

                Item {
                    width: parent.width
                    height: sleepLineLabel.height

                    Label {
                        id: sleepLineLabel
                        anchors.left: parent.left
                        width: parent.width * 0.52
                        elide: Text.ElideRight
                        text: {
                            var n = page.latestNight;
                            if (!n) {
                                return "\u2014";
                            }
                            return (n.start || "\u2014") + " \u2192 " + (n.end || "\u2014");
                        }
                        color: Theme.rgba(Theme.primaryColor, 0.62)
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    Label {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.42
                        horizontalAlignment: Text.AlignRight
                        text: page.sleepLine()
                        color: Theme.rgba(Theme.primaryColor, 0.52)
                        font.pixelSize: Theme.fontSizeTiny
                        elide: Text.ElideRight
                    }
                }

                Hypnogram {
                    width: parent.width
                    height: Theme.fontSizeLarge * 1.65
                    mode: "blocks"
                    stages: page.latestStages
                    visible: page.latestStages.length > 1
                }

                Label {
                    width: parent.width
                    visible: page.latestStages.length > 1
                    text: page.stageSummary()
                    color: Theme.rgba(Theme.primaryColor, 0.56)
                    font.pixelSize: Theme.fontSizeTiny
                    elide: Text.ElideRight
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.rgba(Theme.primaryColor, 0.10)
                }

                // Activity section.
                Item {
                    width: parent.width
                    height: Math.max(actTag.height, actValue.height)

                    Label {
                        id: actTag
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.3
                        text: qsTr("Activity")
                        color: Theme.rgba(Theme.primaryColor, 0.62)
                        font.pixelSize: Theme.fontSizeExtraSmall
                        font.letterSpacing: 1.4
                        font.capitalization: Font.AllUppercase
                        elide: Text.ElideRight
                    }

                    Label {
                        id: actValue
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.66
                        horizontalAlignment: Text.AlignRight
                        text: page.activityLine()
                        color: Theme.primaryColor
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                }

                MovementRidge {
                    width: parent.width
                    height: Theme.fontSizeLarge * 1.65
                    visible: page.activityProfile.length > 1
                    profile: page.activityProfile
                }

                TimeAxis {
                    width: parent.width
                    visible: page.activityProfile.length > 1
                    ticks: [
                        { label: "00", frac: 0 },
                        { label: "06", frac: 0.25 },
                        { label: "12", frac: 0.5 },
                        { label: "18", frac: 0.75 },
                        { label: "24", frac: 1 }
                    ]
                }
            }

            // Vitals ------------------------------------------------------------

            SectionTitle {
                visible: page.hasData
                text: qsTr("Vitals")
            }

            Column {
                width: parent.width
                visible: page.hasData
                spacing: Theme.paddingLarge

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Nightly HRV")
                        value: Format.fmtInt(page.hrVitals.latest)
                        unit: qsTr("ms")
                        sublabel: {
                            var d = page.hrVitals.delta_pct;
                            if (Format.isNum(d)) {
                                return Format.fmtSigned(d, 0, "%") + qsTr(" vs base");
                            }
                            return qsTr("last night");
                        }
                        sublabelColor: Chart.tone(page.hrVitals.delta_pct, true, 5)
                        series: page.hrvSpark
                        baselineValue: page.hrVitals.baseline
                        accent: Chart.tone(page.hrVitals.delta_pct, true, 5)
                    }

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Resting HR")
                        value: Format.fmtInt(page.rhrVitals.latest)
                        unit: qsTr("bpm")
                        sublabel: {
                            var d = page.rhrVitals.delta_pct;
                            if (Format.isNum(d)) {
                                return Format.fmtSigned(d, 0, "%") + qsTr(" vs base");
                            }
                            return qsTr("last night");
                        }
                        sublabelColor: Chart.tone(page.rhrVitals.delta_pct, false, 5)
                        series: page.rhrSpark
                        baselineValue: page.rhrVitals.baseline
                        accent: Chart.tone(page.rhrVitals.delta_pct, false, 5)
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Skin temp")
                        value: {
                            var n = page.latestNight;
                            return (n && Format.isNum(n.skin_temp)) ? Format.fmt(n.skin_temp, 1) : "\u2014";
                        }
                        unit: qsTr("\u00b0C")
                        sublabel: qsTr("last night")
                        series: page.skinTempSpark
                        accent: Chart.colors.chart
                    }

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Blood O\u2082")
                        value: {
                            var n = page.latestNight;
                            return (n && Format.isNum(n.spo2_mean)) ? Format.fmt(n.spo2_mean, 0) : "\u2014";
                        }
                        unit: qsTr("%")
                        sublabel: qsTr("last night")
                        series: page.spo2Spark
                        accent: Chart.colors.chart
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Heart rate")
                        value: page.hrLatest ? Format.fmtInt(page.hrLatest.latest) : "\u2014"
                        unit: qsTr("bpm")
                        sublabel: (page.hrLatest && page.hrLatest.hm)
                                  ? qsTr("latest \u00b7 %1").arg(page.hrLatest.hm)
                                  : qsTr("latest")
                        series: page.hourlySpark
                        accent: Chart.colors.chart
                    }

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Steps")
                        value: page.activity ? Format.fmtCount(page.activity.steps) : "\u2014"
                        sublabel: page.activityKey.length > 0 ? page.activityKey : qsTr("no activity")
                        series: page.stepSpark
                        accent: Chart.colors.chart
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Sleep debt")
                        value: {
                            var sd = page.sleepDebt;
                            if (sd && Format.isNum(sd.debt_min)) {
                                return sd.debt_min > 0 ? Format.fmtDurationMinutes(sd.debt_min) : qsTr("None");
                            }
                            return "\u2014";
                        }
                        sublabel: {
                            var sd = page.sleepDebt;
                            return sd ? Format.debtStateText(sd.state, sd.debt_min) : "";
                        }
                        sublabelColor: Chart.debtColor(page.sleepDebt ? page.sleepDebt.state : null)
                        series: page.debtSpark
                        accent: Chart.debtColor(page.sleepDebt ? page.sleepDebt.state : null)
                    }

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("VO\u2082max")
                        value: Format.fmt(page.fitness.vo2max, 1)
                        unit: qsTr("ml/kg/min")
                        sublabel: qsTr("fitness")
                    }
                }
            }

            // Symptom radar ------------------------------------------------------

            Card {
                visible: page.symptoms !== null && page.symptoms.available === true
                width: parent.width
                spacing: Theme.paddingSmall

                Item {
                    width: parent.width
                    height: Math.max(symptomTitleRow.height, symptomStatusLabel.height)

                    Row {
                        id: symptomTitleRow
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.paddingSmall

                        Rectangle {
                            width: Theme.fontSizeTiny * 0.8
                            height: width
                            radius: width / 2
                            color: page.symptomColor
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Label {
                            text: qsTr("Symptom radar")
                            color: Theme.rgba(Theme.primaryColor, 0.62)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            font.letterSpacing: 1.4
                            font.capitalization: Font.AllUppercase
                        }
                    }

                    Label {
                        id: symptomStatusLabel
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.44
                        horizontalAlignment: Text.AlignRight
                        text: Format.symptomStatusText(page.symptomStatus)
                        color: page.symptomColor
                        font.pixelSize: Theme.fontSizeTiny
                        font.bold: true
                        elide: Text.ElideRight
                    }
                }

                Label {
                    width: parent.width
                    text: Format.symptomCopy(page.symptomStatus)
                    color: Theme.primaryColor
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                }

                Repeater {
                    model: page.symptoms ? Format.arr(page.symptoms.biomarkers) : []

                    Column {
                        width: parent.width
                        spacing: Theme.paddingSmall / 4

                        Item {
                            width: parent.width
                            height: Math.max(bioLabel.height, bioValue.height)

                            Label {
                                id: bioLabel
                                width: parent.width * 0.5
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: (modelData && modelData.label) ? String(modelData.label) : ""
                                color: Theme.rgba(Theme.primaryColor, 0.62)
                                font.pixelSize: Theme.fontSizeTiny
                                elide: Text.ElideRight
                            }

                            Label {
                                id: bioValue
                                width: parent.width * 0.46
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignRight
                                text: {
                                    var b = modelData;
                                    if (!b) {
                                        return "";
                                    }
                                    var value = Format.biomarkerValue(b);
                                    var reason = Format.biomarkerReason(b);
                                    return reason.length > 0 ? value + " \u00b7 " + reason : value;
                                }
                                color: (modelData && modelData.indicatesSymptoms === true)
                                       ? Chart.colors.bad
                                       : Theme.rgba(Theme.primaryColor, 0.62)
                                font.pixelSize: Theme.fontSizeTiny
                                elide: Text.ElideRight
                            }
                        }

                        RangeTrack {
                            width: parent.width
                            height: Theme.paddingSmall * 2
                            value: (modelData && Format.isNum(modelData.value)) ? modelData.value : 0
                            lower: (modelData && Format.isNum(modelData.lower)) ? modelData.lower : 0
                            upper: (modelData && Format.isNum(modelData.upper)) ? modelData.upper : 1
                            outOfRange: modelData && modelData.indicatesSymptoms === true
                        }
                    }
                }
            }

            // Device line ---------------------------------------------------------

            Label {
                width: parent.width
                visible: page.hasData && page.device.serial !== undefined
                text: {
                    var parts = [];
                    if (page.device.serial) {
                        parts.push(page.device.serial);
                    }
                    if (page.device.firmware) {
                        parts.push("fw " + page.device.firmware);
                    }
                    if (page.device.nights !== undefined) {
                        parts.push(page.device.nights + " nights");
                    }
                    return parts.join("  \u00b7  ");
                }
                color: Theme.rgba(Theme.primaryColor, 0.52)
                font.pixelSize: Theme.fontSizeTiny
                elide: Text.ElideRight
            }

            // Navigation ------------------------------------------------------------

            Separator {
                width: parent.width
                visible: page.hasData
                color: Theme.rgba(Theme.primaryColor, 0.18)
            }

            Row {
                width: parent.width
                spacing: Theme.paddingLarge

                Button {
                    text: qsTr("Sync now")
                    enabled: !oura.busy && oura.ringAddress.length > 0 && oura.hasKey
                    onClicked: oura.syncNow()
                }

                Button {
                    text: qsTr("History")
                    enabled: !oura.busy
                    onClicked: pageStack.push(Qt.resolvedUrl("HistoryPage.qml"))
                }
            }

            Row {
                width: parent.width
                spacing: Theme.paddingLarge

                Button {
                    text: qsTr("Ring")
                    onClicked: pageStack.push(Qt.resolvedUrl("RingPage.qml"))
                }

                Button {
                    text: qsTr("Settings")
                    onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Routes")
                onClicked: pageStack.push(Qt.resolvedUrl("SyncPage.qml"), { ring: true })
            }

            // Bottom padding
            Item {
                width: parent.width
                height: Theme.paddingSmall
            }
        }
    }
}
