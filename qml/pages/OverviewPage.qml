import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Format.js" as Format
import "../components/Chart.js" as Chart
import "../components/Workout.js" as Workout

// Main dashboard: latest night, vitals, activity, symptoms.
// Horizontal paging with independent vertical scrolling on each tab.
Page {
    id: page
    backgroundColor: Chart.colors.bg
    showNavigationIndicator: false

    // --- data ---------------------------------------------------------------

    readonly property bool paired: oura.hasKey && oura.ringAddress.length > 0
    readonly property int tab: pager.currentIndex
    readonly property int battery: oura.ringBattery
    onHasDataChanged: if (!hasData) pager.currentIndex = 0

    property var summary: Format.parseJson(oura.summaryJson)
    property var nights: Format.arr(summary.nights)
    property var latestNight: (nights.length > 0) ? nights[0] : null
    property int vitalIndex: 0
    onNightsChanged: vitalIndex = 0
    property var vitalNight: nights.length > vitalIndex ? nights[vitalIndex] : null
    property var vitalHistory: nights.slice(vitalIndex)
    property var asleepMinutes: latestNight && latestNight.metrics ? latestNight.metrics.asleep_min : null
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

    property bool hasData: Format.isObj(activity) || nights.length > 0 || summary.digest !== undefined
    property string digestText: (summary && typeof summary.digest === "string") ? summary.digest : ""
    property string dateText: {
        var n = page.latestNight;
        if (!n) {
            return "";
        }
        return n.wake_ymd || n.ymd || n.date || "";
    }
    property string dayText: {
        var n = page.latestNight;
        if (!n) {
            return "";
        }
        return Format.isNum(page.asleepMinutes) && Format.isNum(n.in_bed_h)
                ? qsTr("%1 in bed").arg(Format.fmtDurationHours(n.in_bed_h)) : qsTr("Sleep");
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
            leftMargin: Theme.horizontalPageMargin + menuButton.width + Theme.paddingSmall
            rightMargin: Theme.horizontalPageMargin
        }
        title: qsTr("Oura")
        detail: oura.demoMode ? qsTr("Demo data")
                : page.battery >= 0 && page.paired
                  ? qsTr("Ring %1%").arg(Format.fmtInt(page.battery)) : ""
    }

    IconButton {
        id: menuButton
        objectName: "dashboardMenu"
        anchors.left: parent.left
        anchors.leftMargin: Theme.horizontalPageMargin
        anchors.verticalCenter: header.bottom
        anchors.verticalCenterOffset: -(header.height - header.topPadding) / 2
        width: Theme.itemSizeExtraSmall
        height: header.height - header.topPadding
        icon.source: "image://theme/icon-m-menu"
        onClicked: pageStack.push(Qt.resolvedUrl("MenuPage.qml"))
    }

    SegmentedControl {
        id: tabs
        objectName: "dashboardTabs"
        anchors.top: header.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 2 * Theme.horizontalPageMargin
        visible: page.hasData
        height: visible ? Theme.itemSizeExtraSmall : 0
        model: [qsTr("Today"), qsTr("Vitals"), qsTr("My Health")]
        currentIndex: page.tab
        onSelected: {
            if (index === page.tab && pager.currentItem)
                pager.currentItem.scrollToTop();
            else
                pager.currentIndex = index;
        }
    }

    ListView {
        id: pager
        objectName: "dashboardPager"
        anchors {
            top: tabs.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        clip: true
        orientation: ListView.Horizontal
        boundsBehavior: Flickable.StopAtBounds
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: width
        highlightMoveDuration: 220
        highlightMoveVelocity: -1
        model: page.hasData ? 3 : 1
        interactive: count > 1
        cacheBuffer: width * 2

        delegate: Flickable {
            width: pager.width
            height: pager.height
            flickableDirection: Flickable.VerticalFlick
            contentHeight: content.y + content.height + Theme.paddingLarge * 2
            contentWidth: width
            function scrollToTop() {
                cancelFlick();
                contentY = 0;
            }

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
                        text: page.paired ? qsTr("Ring paired") : qsTr("No data yet")
                        color: Theme.primaryColor
                        font.pixelSize: Theme.fontSizeExtraLarge
                    }

                    Label {
                        width: parent.width
                        text: page.paired ? qsTr("Use Sync now below to load your ring data. Sleep and activity will appear here as they become available.")
                                          : qsTr("Pair your ring and sync to see sleep, HRV and activity here. \u201cEnable demo mode\u201d in Settings shows sample data instead.")
                        color: Theme.secondaryColor
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }

                    Row {
                        width: parent.width
                        spacing: Theme.paddingLarge

                        Button {
                            width: (parent.width - parent.spacing) / 2
                            text: page.paired ? qsTr("My ring") : qsTr("Pair your ring")
                            onClicked: pageStack.push(Qt.resolvedUrl("RingPage.qml"))
                        }

                        Button {
                            width: (parent.width - parent.spacing) / 2
                            text: qsTr("Open Settings")
                            onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
                        }
                    }
                }

                Loader {
                    width: parent.width
                    sourceComponent: index === 0 ? todayContent
                                     : index === 1 ? vitalsContent : trendsContent
                }

                Loader {
                    width: parent.width
                    active: (index === 0 || (index === 1 && page.vitalIndex === 0)) && page.hasData && page.symptoms !== null
                    visible: active
                    sourceComponent: radarContent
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
                        enabled: !oura.demoMode && !oura.liveActive && !oura.workoutActive && !oura.busy && oura.ringAddress.length > 0 && oura.hasKey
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

    Component {
        id: trendsContent
        Column {
            spacing: Theme.paddingMedium
            CardioCard {
                width: parent.width
                visible: !oura.demoMode && page.paired
                report: Format.obj(page.summary.cardio)
            }
            HealthTrends {
                width: parent.width
                summary: page.summary
                goal: oura.stepGoal
            }
        }
    }

    Component {
        id: todayContent
        Column {
            spacing: Theme.paddingLarge
            Button {
                visible: oura.restMode
                width: parent.width
                text: qsTr("Rest Mode · Resume goals")
                onClicked: oura.setRestMode(false)
            }

            ReadinessCard {
                width: parent.width
                nights: page.nights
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

            BackgroundItem {
                width: parent.width
                height: Math.max(Theme.itemSizeSmall, tagSummary.implicitHeight + Theme.paddingSmall)
                property string day: oura.demoMode ? (page.activityKey || page.dateText) : Qt.formatDate(new Date(), "yyyy-MM-dd")
                Label {
                    id: tagSummary
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    textFormat: Text.PlainText
                    text: qsTr("+ Add tag") + "    " + (oura.tags[parent.day] || []).join(" · ")
                    color: Theme.highlightColor
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                }
                onClicked: pageStack.push(Qt.resolvedUrl("TagsPage.qml"), { dateKey: day })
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
                        text: Format.isNum(page.asleepMinutes) ? qsTr("Time asleep") : qsTr("In bed")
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
                        text: Format.isNum(page.asleepMinutes) ? Format.fmtDurationMinutes(page.asleepMinutes)
                              : (page.latestNight && Format.isNum(page.latestNight.in_bed_h))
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

            }

            Card {
                visible: Format.isObj(page.activity)
                width: parent.width
                spacing: Theme.paddingMedium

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
                        text: page.activityKey
                        color: Theme.primaryColor
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                }

                ActivitySummary {
                    day: page.activity
                    goal: oura.stepGoal
                }

                Label {
                    width: parent.width
                    objectName: "movementCoverage"
                    visible: !!page.activity && Format.isNum(page.activity.movement_minutes)
                    text: {
                        if (!visible) return ""
                        var day = page.activity
                        var message = day.step_source === "gait" ? qsTr("Experimental gait model.")
                                : day.step_source === "mixed" ? qsTr("Experimental gait model with intensity fallback.")
                                : qsTr("Steps estimated from movement intensity. Light walks may be missed.")
                        if (day.gait_minutes > 0)
                            message += " " + qsTr("Gait data in %1 minutes through %2.").arg(day.gait_minutes).arg(day.gait_through)
                        if (day.movement_through)
                            message += " " + qsTr("Intensity data through %1.").arg(day.movement_through)
                        message += " " + qsTr("Data for %1 updates after sync.").arg(page.activityKey)
                        if (day.excluded_steps) message += qsTr(" Cycling or swimming excluded.")
                        return message
                    }
                    color: Chart.colors.ink2
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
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

            TrainingCard {
                width: parent.width
                report: Format.obj(page.summary.training)
            }

            StressCard {
                width: parent.width
                report: Format.obj(page.summary.stress)
            }

            WorkoutCard {
                width: parent.width
                recordings: Format.arr(page.hourly.workouts)
                energy: Format.obj(page.summary.workout_energy)
            }

            MovementReview {
                width: parent.width
                sessions: Format.arr(page.summary.activity_suggestions)
                enabled: !oura.workoutActive && !oura.liveActive
            }

            Card {
                visible: page.hasData && (page.hrLatest !== null || page.recentHours.length || oura.ringAddress.length)
                property var scaleData: Format.hourScale(page.recentHours)
                id: heartCard
                SectionTitle { text: qsTr("Heart rate") }
                Label {
                    width: parent.width
                    color: Chart.colors.ink
                    font.pixelSize: Theme.fontSizeMedium
                    text: oura.liveActive
                          ? (oura.liveBpm > 0 ? qsTr("%1 bpm · Live").arg(oura.liveBpm) : qsTr("Measuring…"))
                          : page.hrLatest ? qsTr("%1 bpm · %2").arg(Format.fmtInt(page.hrLatest.latest))
                            .arg([page.hrLatest.date, page.hrLatest.hm].join(" ")) : qsTr("No recent reading")
                    wrapMode: Text.Wrap
                }
                Label {
                    visible: oura.liveActive && oura.liveBpm > 0 && oura.maxHeartRate > 0
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: qsTr("%1% of maximum · Zone %2")
                          .arg(Math.floor(100 * oura.liveBpm / Math.max(1, oura.maxHeartRate)))
                          .arg(Workout.zone(oura.liveBpm, oura.maxHeartRate))
                    color: Chart.colors.ink2
                    font.pixelSize: Theme.fontSizeSmall
                }
                HourlyHrChart {
                    visible: page.recentHours.length > 0
                    width: parent.width
                    height: Theme.fontSizeLarge * 3.4
                    hours: page.recentHours
                    scaleMin: heartCard.scaleData.min
                    scaleMax: heartCard.scaleData.max
                }
                TimeAxis {
                    visible: page.recentHours.length > 0
                    width: parent.width
                    leftInset: 6
                    rightInset: 6
                    showTickMarks: false
                    ticks: Format.hourTicks(page.recentHours, 5)
                }
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !oura.demoMode && oura.ringAddress.length > 0
                    enabled: oura.liveActive || oura.workoutActive || (!oura.busy && oura.hasKey)
                    text: oura.workoutActive ? qsTr("Stop workout HR") : oura.liveActive ? qsTr("Stop measuring") : qsTr("Measure for 30 s")
                    onClicked: (oura.liveActive || oura.workoutActive) ? oura.stopLiveHr() : oura.startLiveHr(30)
                }
                QuietPulse {
                    width: parent.width
                    days: Format.arr(Format.obj(page.summary.stress).days)
                }
            }
        }
    }

    Component {
        id: vitalsContent
        Column {
            spacing: Theme.paddingLarge
            // Vitals ------------------------------------------------------------

            Row {
                width: parent.width
                visible: page.vitalNight !== null
                NavButton {
                    objectName: "olderNight"
                    enabled: page.vitalIndex + 1 < page.nights.length
                    onClicked: page.vitalIndex++
                }
                Label {
                    width: parent.width - Theme.itemSizeExtraSmall * 2
                    height: Theme.itemSizeExtraSmall
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: page.vitalNight ? (page.vitalNight.wake_ymd || page.vitalNight.ymd || page.vitalNight.date || "") : ""
                    font.pixelSize: Theme.fontSizeMedium
                    color: Chart.colors.ink
                    elide: Text.ElideRight
                }
                NavButton {
                    objectName: "newerNight"
                    glyph: "›"
                    enabled: page.vitalIndex > 0
                    onClicked: page.vitalIndex--
                }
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
                        value: Format.fmtInt(page.vitalIndex && page.vitalNight ? page.vitalNight.hrv_ms : page.hrVitals.latest)
                        unit: qsTr("ms")
                        sublabel: {
                            var d = page.vitalIndex ? null : page.hrVitals.delta_pct;
                            if (Format.isNum(d)) {
                                return Format.fmtSigned(d, 0, "%") + qsTr(" vs base");
                            }
                            return page.vitalIndex ? qsTr("selected night") : qsTr("last night");
                        }
                        sublabelColor: Chart.tone(page.vitalIndex ? null : page.hrVitals.delta_pct, true, 5)
                        series: page.vitalIndex ? Format.nightSeries(page.vitalHistory, "hrv_ms") : page.hrvSpark
                        baselineValue: page.vitalIndex ? null : page.hrVitals.baseline
                        accent: Chart.tone(page.vitalIndex ? null : page.hrVitals.delta_pct, true, 5)
                    }

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Resting HR")
                        value: Format.fmtInt(page.vitalIndex && page.vitalNight ? page.vitalNight.rhr : page.rhrVitals.latest)
                        unit: qsTr("bpm")
                        sublabel: {
                            var d = page.vitalIndex ? null : page.rhrVitals.delta_pct;
                            if (Format.isNum(d)) {
                                return Format.fmtSigned(d, 0, "%") + qsTr(" vs base");
                            }
                            return page.vitalIndex ? qsTr("selected night") : qsTr("last night");
                        }
                        sublabelColor: Chart.tone(page.vitalIndex ? null : page.rhrVitals.delta_pct, false, 5)
                        series: page.vitalIndex ? Format.nightSeries(page.vitalHistory, "rhr") : page.rhrSpark
                        baselineValue: page.vitalIndex ? null : page.rhrVitals.baseline
                        accent: Chart.tone(page.vitalIndex ? null : page.rhrVitals.delta_pct, false, 5)
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Skin temp")
                        value: {
                            var n = page.vitalNight;
                            return (n && Format.isNum(n.skin_temp)) ? Format.fmt(n.skin_temp, 1) : "\u2014";
                        }
                        unit: qsTr("\u00b0C")
                        sublabel: page.vitalNight && page.vitalNight.skin_temp_source === "mean"
                                  ? qsTr("sparse mean") : page.vitalIndex ? qsTr("selected night") : qsTr("last night")
                        series: page.vitalIndex ? Format.nightSeries(page.vitalHistory, "skin_temp") : page.skinTempSpark
                        accent: Chart.colors.chart
                    }

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Blood O\u2082")
                        value: {
                            var n = page.vitalNight;
                            return (n && Format.isNum(n.spo2_mean)) ? Format.fmt(n.spo2_mean, 0) : "\u2014";
                        }
                        unit: qsTr("%")
                        sublabel: page.vitalNight && page.vitalNight.spo2_source === "estimated"
                                  ? qsTr("estimated") : page.vitalNight && page.vitalNight.spo2_source === "firmware"
                                  ? qsTr("ring reading") : ""
                        series: page.vitalIndex ? Format.nightSeries(page.vitalHistory, "spo2_mean") : page.spo2Spark
                        accent: Chart.colors.chart
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Breathing rate")
                        value: Format.fmt(page.vitalNight ? page.vitalNight.breath_rate : null, 1)
                        unit: qsTr("/min")
                        series: Format.nightSeries(page.vitalHistory, "breath_rate")
                    }

                    VitalTile {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Sleep efficiency")
                        value: Format.fmtInt(page.vitalNight ? page.vitalNight.efficiency : null)
                        unit: "%"
                        series: Format.nightSeries(page.vitalHistory, "efficiency")
                    }
                }

                Label {
                    width: parent.width
                    readonly property var minutes: page.vitalNight ? page.vitalNight.hr_low_before_wake_min : null
                    visible: Format.isNum(minutes)
                    text: visible ? qsTr("Smoothed heart rate reached its low %1 before waking.").arg(Format.fmtDurationMinutes(minutes)) : ""
                    color: Chart.colors.ink2
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                }

                Row {
                    visible: page.vitalIndex === 0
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
                    visible: page.vitalIndex === 0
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
        }
    }

    Component {
        id: radarContent
        Column {
            spacing: Theme.paddingLarge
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

            Card {
                visible: page.hasData && page.symptoms !== null
                         && page.symptoms.available === false
                SectionTitle { text: qsTr("Symptom radar") }
                Label {
                    width: parent.width
                    text: page.symptomStatus === "MISSING_SLEEP_DATA"
                          ? qsTr("Building your baseline · %1 of 7 prior nights. Wear your ring to sleep and sync after waking.")
                            .arg(Format.fmtInt(page.symptoms.daysWithData))
                          : qsTr("More matching overnight measurements are needed to compare with your baseline.")
                    color: Chart.colors.ink2
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
