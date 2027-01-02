import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Format.js" as Format
import "../components/Chart.js" as Chart

// Interactive active cover: rotates through sleep, vitals, activity and heart
// rate cards while the app is in the background. The next/sync cover actions
// are interactive; everything stays safe with empty or partial summary data.
CoverBackground {
    id: root
    property var controller: oura

    // --- data ---------------------------------------------------------------

    property int battery: !controller.demoMode && controller.hasKey && controller.ringAddress.length > 0
                          ? controller.ringBattery : -1
    readonly property bool showBattery: battery >= 0 && battery <= 100
    property double nowMs: Date.now()
    readonly property bool staleBattery: !controller.batteryTime || nowMs - controller.batteryTime >= 86400000
    readonly property color batteryColor: battery <= 10 ? Chart.colors.bad
                                          : battery <= 20 ? Chart.colors.wake
                                          : staleBattery ? Chart.colors.ink2 : Chart.colors.good
    onStatusChanged: if (status === Cover.Active) nowMs = Date.now()
    Timer {
        interval: 60000
        repeat: true
        running: root.showBattery && root.status === Cover.Active
        onTriggered: root.nowMs = Date.now()
    }

    property var summary: Format.parseJson(controller.summaryJson)
    property var nights: Format.arr(summary.nights).filter(Format.isObj)
    property var latestNight: nights.length > 0 ? nights[0] : null
    property var vitals: Format.obj(summary.vitals)
    property var hrvVitals: Format.obj(vitals.hrv)
    property var rhrVitals: Format.obj(vitals.rhr)
    property var hrLatest: Format.isObj(vitals.hr) ? vitals.hr : null
    property var sleepDebt: Format.isObj(summary.sleep_debt) ? summary.sleep_debt : null

    property string activityKey: Format.latestActivityKey(summary.activity_daily)
    property var activity: (activityKey.length > 0 && Format.isObj(summary.activity_daily[activityKey]))
                           ? summary.activity_daily[activityKey] : null
    property var activityProfile: Format.profileFor(summary, activityKey)

    property var hourly: Format.parseJson(controller.hourlyHrJson)
    property var hours: Format.arr(hourly.hours).filter(Format.isObj)
    property var recentHours: hours.length > 24 ? hours.slice(hours.length - 24) : hours
    property var hourScaleData: Format.hourScale(recentHours)

    property var latestStages: Chart.pickStages(latestNight, "compact")
    property var hrvSpark: Format.arr(hrvVitals.series)
    property var rhrSpark: Format.arr(rhrVitals.series)
    property var skinTempSpark: Format.nightSeries(nights, "skin_temp")
    property var spo2Spark: Format.nightSeries(nights, "spo2_mean")

    property int preferredSlide: 0
    property int slide: availableSlides.indexOf(preferredSlide) >= 0
                        ? preferredSlide : (availableSlides.length ? availableSlides[0] : 0)
    property int slideCount: availableSlides.length

    // Reserve the home-screen action bar when the cover is hosted by the
    // Home screen; fall back to a fixed band in the QA harness/plain window.
    property real actionAreaHeight: {
        if (root.coverActionArea && root.coverActionArea.height > 0) {
            return root.coverActionArea.height
        }
        return Math.max(Math.round(root.height * 0.13), Theme.paddingLarge * 1.5)
    }

    property var activityTicks: [
        { label: "00", frac: 0 },
        { label: "06", frac: 0.25 },
        { label: "12", frac: 0.5 },
        { label: "18", frac: 0.75 },
        { label: "24", frac: 1 }
    ]
    property var heartTicks: Format.hourTicks(recentHours, 2)
    property bool hasLive: controller.liveActive && Format.isNum(controller.liveBpm) && controller.liveBpm > 0
    property bool hasHeart: hasLive || (hrLatest !== null && Format.isNum(hrLatest.latest))
                            || (Format.isObj(hourly.latest) && Format.isNum(hourly.latest.bpm))
                            || recentHours.length > 0

    property var scoreNumber: {
        var n = root.latestNight
        if (n && Format.isObj(n.sleep_score) && Format.isNum(n.sleep_score.score)) {
            return n.sleep_score.score
        }
        return null
    }

    property color scoreColor: !Format.isNum(root.scoreNumber) ? Chart.colors.muted
                              : root.scoreNumber >= 85 ? Chart.colors.good
                              : root.scoreNumber >= 70 ? Chart.colors.wake
                              : Chart.colors.bad

    property string digestText: (Format.isObj(summary) && typeof summary.digest === "string")
                                ? summary.digest : ""

    // Keep the slide IDs stable when only some sources have readings.
    property var availableSlides: {
        var ids = []
        if (latestNight) ids.push(0)
        if (Format.isNum(hrvVitals.latest) || Format.isNum(rhrVitals.latest)
                || hrvSpark.length > 1 || rhrSpark.length > 1
                || (latestNight && (Format.isNum(latestNight.skin_temp)
                                    || Format.isNum(latestNight.spo2_mean)))) ids.push(1)
        if (activity) ids.push(2)
        if (hasHeart || controller.liveActive || feedback.running) ids.push(3)
        return ids
    }
    property bool summaryEmpty: availableSlides.length === 0

    readonly property bool paired: !controller.demoMode && controller.hasKey && controller.ringAddress.length > 0
    readonly property bool canSync: paired && !controller.busy && !controller.syncing
                                    && !controller.liveActive && !controller.workoutActive
    property string syncResult: ""
    Timer { id: syncNotice; interval: 5000; onTriggered: root.syncResult = "" }

    function clearSyncNotice() {
        syncNotice.stop()
        syncResult = ""
    }
    onPairedChanged: if (!paired) clearSyncNotice()

    readonly property string statusText: {
        if (controller.demoMode) return qsTr("Demo")
        if (controller.syncing) return qsTr("Syncing…")
        if (controller.workoutActive) return qsTr("Workout HR")
        if (controller.liveActive) return hasLive ? qsTr("Live HR") : qsTr("Measuring…")
        if (syncResult.length) return syncResult
        if (controller.busy) return controller.busyText || qsTr("Working…")
        return ""
    }
    readonly property color statusColor: syncResult.length && !controller.busy
                                         ? (syncSuccess ? Chart.colors.good : Chart.colors.bad)
                                         : Theme.highlightColor
    property bool syncSuccess: false

    // --- helpers ------------------------------------------------------------

    function changeSlide(step) {
        if (slideCount > 0)
            preferredSlide = availableSlides[(availableSlides.indexOf(slide) + slideCount + step) % slideCount]
    }

    function advanceManually(step) {
        changeSlide(step)
        if (rotateTimer.running) rotateTimer.restart()
    }

    function efficiencyLine() {
        var n = root.latestNight
        if (!n || !Format.isNum(n.efficiency)) {
            return ""
        }
        return qsTr("%1% efficiency").arg(Format.fmt(n.efficiency, 0))
    }

    function sleepLine() {
        var n = root.latestNight
        if (!n) {
            return ""
        }
        var parts = []
        if (n.metrics && Format.isNum(n.metrics.asleep_min)) {
            parts.push(qsTr("%1 asleep").arg(Format.fmtDurationMinutes(n.metrics.asleep_min)))
        } else if (Format.isNum(n.in_bed_h)) {
            parts.push(qsTr("%1 in bed").arg(Format.fmtDurationHours(n.in_bed_h)))
        }
        if (n.start && n.end) {
            parts.push(n.start + " \u2192 " + n.end)
        }
        return parts.join("  \u00b7  ")
    }

    function stageSummary() {
        var n = root.latestNight
        if (!n) {
            return ""
        }
        var parts = []
        if (Format.isNum(n.deep_pct)) {
            parts.push("Deep " + Format.fmt(n.deep_pct, 0) + "%")
        }
        if (Format.isNum(n.light_pct)) {
            parts.push("Light " + Format.fmt(n.light_pct, 0) + "%")
        }
        if (Format.isNum(n.rem_pct)) {
            parts.push("REM " + Format.fmt(n.rem_pct, 0) + "%")
        }
        if (Format.isNum(n.wake_pct)) {
            parts.push("Awake " + Format.fmt(n.wake_pct, 0) + "%")
        }
        return parts.join("  \u00b7  ")
    }

    function deltaLabel(delta) {
        if (Format.isNum(delta)) {
            return Format.fmtSigned(delta, 0, "%") + qsTr(" vs base")
        }
        return qsTr("last night")
    }

    function activityFooter() {
        var a = root.activity
        if (!a) {
            return ""
        }
        var parts = []
        if (!controller.hideCalories && Format.isNum(a.active_kcal)) {
            parts.push(qsTr("%1 active kcal").arg(Format.fmtInt(a.active_kcal)))
        }
        var km = Format.kmOf(a.distance_m)
        if (Format.isNum(km)) {
            parts.push(Format.fmt(km, 1) + " km")
        }
        if (!controller.hideCalories && Format.isNum(a.total_kcal)) {
            parts.push(Format.fmtInt(a.total_kcal) + " total kcal")
        }
        if (Format.isObj(root.sleepDebt) && Format.isNum(root.sleepDebt.debt_min)) {
            parts.push(root.sleepDebt.debt_min > 0
                       ? qsTr("Sleep debt ") + Format.fmtDurationMinutes(root.sleepDebt.debt_min)
                       : qsTr("No sleep debt"))
        }
        return parts.join("  \u00b7  ")
    }

    function heartValue() {
        if (feedback.running) return lastPulse > 0 ? Format.fmtInt(lastPulse) : "—"
        if (controller.liveActive && !root.hasLive) return "—"
        if (root.hasLive) {
            return Format.fmtInt(controller.liveBpm)
        }
        if (root.hrLatest && Format.isNum(root.hrLatest.latest)) {
            return Format.fmtInt(root.hrLatest.latest)
        }
        if (Format.isObj(root.hourly.latest) && Format.isNum(root.hourly.latest.bpm)) {
            return Format.fmtInt(root.hourly.latest.bpm)
        }
        if (root.recentHours.length > 0 && Format.isNum(root.recentHours[root.recentHours.length - 1].median)) {
            return Format.fmtInt(root.recentHours[root.recentHours.length - 1].median)
        }
        return "\u2014"
    }

    function heartMeta() {
        if (feedback.running || controller.liveActive && !root.hasLive) return ""
        if (root.hasLive) {
            return qsTr("live")
        }
        if (root.hrLatest && Format.isNum(root.hrLatest.latest) && root.hrLatest.hm) {
            return qsTr("latest \u00b7 %1").arg(root.hrLatest.hm)
        }
        if (Format.isObj(root.hourly.latest) && Format.isNum(root.hourly.latest.bpm))
            return qsTr("latest")
        if (root.recentHours.length > 0)
            return Format.hourLabel(root.recentHours[root.recentHours.length - 1])
        return ""
    }

    // Rotate only while the cover is actually shown on the home screen.
    Timer {
        id: rotateTimer
        interval: 15000
        repeat: true
        running: !controller.liveActive && !feedback.running && controller.rotateCover && root.status === Cover.Active && root.slideCount > 1
        onTriggered: root.changeSlide(1)
    }

    // Dark dashboard background to match the app in any ambience.
    Rectangle {
        anchors.fill: parent
        color: Chart.colors.bg
    }

    // Scale down on small home-screen cards, keeping the native action area
    // outside the transform. Reserve space for the header and both metric rows.
    Item {
        id: panel
        transformOrigin: Item.TopLeft
        property real usableHeight: Math.max(1, root.height - root.actionAreaHeight)
        scale: Math.max(0.01, Math.min(1, root.width / (Theme.fontSizeTiny * 15),
                                      usableHeight / (Theme.fontSizeTiny * 18)))
        width: root.width / scale
        height: usableHeight / scale

        // Keep the last reading visible even during sync and between slides.
        Item {
            id: topBar
            anchors {
                top: parent.top
                topMargin: Theme.paddingMedium
                left: parent.left
                leftMargin: Theme.paddingLarge
                right: parent.right
                rightMargin: Theme.paddingLarge
            }
            height: brandLabel.implicitHeight

            Label {
                id: brandLabel
                visible: !statusLabel.visible
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Oura")
                color: Chart.colors.ink
                font.pixelSize: Theme.fontSizeMedium
                font.bold: true
            }

            Row {
                id: slideDots
                anchors {
                    left: brandLabel.right
                    leftMargin: Theme.paddingSmall
                    verticalCenter: parent.verticalCenter
                }
                spacing: Theme.paddingSmall / 2
                visible: !root.summaryEmpty && !statusLabel.visible

                Repeater {
                    model: root.availableSlides
                    Rectangle {
                        width: Math.max(4, Math.round(Theme.paddingSmall / 2))
                        height: width
                        radius: width / 2
                        color: modelData === root.slide ? Chart.colors.ink : Chart.colors.rule
                    }
                }
            }

            Row {
                id: charge
                objectName: "coverBattery"
                visible: root.showBattery
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.paddingSmall / 2

                Item {
                    width: Math.round(Theme.fontSizeTiny * 1.55)
                    height: Math.round(Theme.fontSizeTiny * 0.78)
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle {
                        width: parent.width - 4
                        height: parent.height
                        color: "transparent"
                        radius: 4
                        border.width: 2
                        border.color: root.batteryColor
                        Rectangle {
                            x: 4
                            y: 4
                            width: Math.max(0, (parent.width - 8) * root.battery / 100)
                            height: parent.height - 8
                            radius: 1
                            color: root.batteryColor
                        }
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: parent.height / 2
                        radius: 1
                        color: root.batteryColor
                    }
                }
                Label {
                    objectName: "coverPercent"
                    text: root.showBattery ? (root.staleBattery ? "~" : "") + root.battery + "%" : ""
                    color: root.battery <= 20 ? root.batteryColor : Chart.colors.ink
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold: true
                }
            }

            Label {
                id: statusLabel
                anchors.right: charge.visible ? charge.left : parent.right
                anchors.rightMargin: charge.visible ? Theme.paddingSmall : 0
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                visible: root.statusText.length > 0
                text: root.statusText
                color: root.statusColor
                font.pixelSize: Theme.fontSizeSmall
                minimumPixelSize: Math.round(Theme.fontSizeTiny * 0.8)
                fontSizeMode: Text.HorizontalFit
                font.bold: true
                elide: Text.ElideRight
            }
        }

        // Slide area, leaving room for the cover action icons below.
        Item {
            id: body
            anchors {
                top: topBar.bottom
                topMargin: Theme.paddingSmall
                left: parent.left
                leftMargin: Theme.paddingLarge
                right: parent.right
                rightMargin: Theme.paddingLarge
                bottom: parent.bottom
                bottomMargin: Theme.paddingSmall
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                width: parent.width
                visible: root.summaryEmpty && !controller.demoMode && controller.lastSync > 0
                text: qsTr("Synced %1").arg(Qt.formatDateTime(new Date(controller.lastSync), "d MMM hh:mm"))
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeTiny
                color: Chart.colors.ink2
            }

            Label {
                anchors.centerIn: parent
                width: parent.width
                visible: root.summaryEmpty && !controller.busy
                horizontalAlignment: Text.AlignHCenter
                text: root.digestText.length > 0 ? root.digestText
                      : root.canSync ? qsTr("Ring paired\nTap sync to update") : qsTr("No data\nOpen app to sync")
                color: controller.busy ? Chart.colors.ink : Chart.colors.muted
                font.pixelSize: Theme.fontSizeSmall
                maximumLineCount: 6
                elide: Text.ElideRight
                wrapMode: Text.Wrap
            }

            // --- Slide 1: Sleep ------------------------------------------------

            CoverSlide {
                visible: root.slide === 0 && !root.summaryEmpty
                title: qsTr("Sleep")
                detail: (root.latestNight && (root.latestNight.date || root.latestNight.ymd))
                            ? (root.latestNight.date || root.latestNight.ymd) : ""

                Label {
                    width: parent.width
                    visible: root.latestNight === null
                    text: qsTr("No sleep data yet")
                    color: Chart.colors.muted
                    font.pixelSize: Theme.fontSizeSmall
                }

                Item {
                    width: parent.width
                    height: Math.max(scoreLabel.height, scoreMeta.height)
                    visible: root.latestNight !== null

                    Label {
                        id: scoreLabel
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: Format.fmtInt(root.scoreNumber)
                        color: root.scoreColor
                        font.pixelSize: Theme.fontSizeExtraLarge
                        font.bold: true
                    }

                    Column {
                        id: scoreMeta
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.58
                        spacing: 0

                        Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignRight
                            text: qsTr("Sleep score")
                            color: Chart.colors.muted
                            font.pixelSize: Theme.fontSizeTiny
                            font.letterSpacing: 1.2
                            font.capitalization: Font.AllUppercase
                        }

                        Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignRight
                            visible: root.latestNight !== null && root.efficiencyLine().length > 0
                            text: root.efficiencyLine()
                            color: Chart.colors.ink2
                            font.pixelSize: Theme.fontSizeTiny
                            elide: Text.ElideRight
                        }
                    }
                }

                Label {
                    width: parent.width
                    visible: root.latestNight !== null && root.sleepLine().length > 0
                    text: root.sleepLine()
                    color: Chart.colors.ink2
                    font.pixelSize: Theme.fontSizeExtraSmall
                    elide: Text.ElideRight
                }

                Hypnogram {
                    width: parent.width
                    height: Math.round(panel.height * 0.12)
                    visible: root.latestNight !== null && root.latestStages.length > 1
                    mode: "blocks"
                    stages: root.latestStages
                }

                StageBar {
                    width: parent.width
                    visible: root.latestNight !== null
                    deep: (root.latestNight && Format.isNum(root.latestNight.deep_pct)) ? root.latestNight.deep_pct : 0
                    light: (root.latestNight && Format.isNum(root.latestNight.light_pct)) ? root.latestNight.light_pct : 0
                    rem: (root.latestNight && Format.isNum(root.latestNight.rem_pct)) ? root.latestNight.rem_pct : 0
                    wake: (root.latestNight && Format.isNum(root.latestNight.wake_pct)) ? root.latestNight.wake_pct : 0
                }

                Label {
                    width: parent.width
                    visible: root.latestNight !== null && root.stageSummary().length > 0
                    text: root.stageSummary()
                    color: Chart.colors.muted
                    font.pixelSize: Theme.fontSizeTiny
                    elide: Text.ElideRight
                }
            }

            // --- Slide 2: Vitals -----------------------------------------------

            CoverSlide {
                visible: root.slide === 1 && !root.summaryEmpty
                title: qsTr("Vitals")
                detail: (root.latestNight && (root.latestNight.date || root.latestNight.ymd))
                            ? (root.latestNight.date || root.latestNight.ymd) : ""

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    CoverMetric {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Nightly HRV")
                        value: Format.fmtInt(root.hrvVitals.latest)
                        unit: qsTr("ms")
                        sublabel: root.deltaLabel(root.hrvVitals.delta_pct)
                        sublabelColor: Chart.tone(root.hrvVitals.delta_pct, true, 5)
                        series: root.hrvSpark
                        baselineValue: root.hrvVitals.baseline
                        accent: Chart.tone(root.hrvVitals.delta_pct, true, 5)
                    }

                    CoverMetric {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Resting HR")
                        value: Format.fmtInt(root.rhrVitals.latest)
                        unit: qsTr("bpm")
                        sublabel: root.deltaLabel(root.rhrVitals.delta_pct)
                        sublabelColor: Chart.tone(root.rhrVitals.delta_pct, false, 5)
                        series: root.rhrSpark
                        baselineValue: root.rhrVitals.baseline
                        accent: Chart.tone(root.rhrVitals.delta_pct, false, 5)
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    CoverMetric {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Skin temp")
                        value: (root.latestNight && Format.isNum(root.latestNight.skin_temp))
                               ? Format.fmt(root.latestNight.skin_temp, 1) : "\u2014"
                        unit: qsTr("\u00b0C")
                        sublabel: root.latestNight ? qsTr("last night") : ""
                        series: root.skinTempSpark
                        accent: Chart.colors.chart
                    }

                    CoverMetric {
                        width: (parent.width - parent.spacing) / 2
                        label: qsTr("Blood O\u2082")
                        value: (root.latestNight && Format.isNum(root.latestNight.spo2_mean))
                               ? Format.fmt(root.latestNight.spo2_mean, 0) : "\u2014"
                        unit: qsTr("%")
                        sublabel: root.latestNight ? qsTr("last night") : ""
                        series: root.spo2Spark
                        accent: Chart.colors.chart
                    }
                }
            }

            // --- Slide 3: Activity ---------------------------------------------

            CoverSlide {
                visible: root.slide === 2 && !root.summaryEmpty
                title: qsTr("Activity")
                detail: {
                    var day = root.activity
                    if (!day) return root.activityKey
                    var latest = day.movement_through || ""
                    if (day.gait_through && day.gait_through > latest) latest = day.gait_through
                    return latest ? root.activityKey.slice(5) + " " + latest : root.activityKey
                }

                Label {
                    width: parent.width
                    visible: root.activity === null
                    text: qsTr("No activity recorded yet")
                    color: Chart.colors.muted
                    font.pixelSize: Theme.fontSizeSmall
                }

                StepGoalRing {
                    width: Math.min(parent.width, Theme.fontSizeTiny * 10)
                    anchors.horizontalCenter: parent.horizontalCenter
                    steps: root.activity ? root.activity.steps : null
                    goal: controller.stepGoal
                    paused: controller.restMode
                }

                MovementRidge {
                    width: parent.width
                    height: Math.round(panel.height * 0.10)
                    visible: root.activity !== null && root.activityProfile.length > 1
                    profile: root.activityProfile
                }

                TimeAxis {
                    width: parent.width
                    height: Theme.fontSizeTiny * 1.7
                    visible: root.activity !== null && root.activityProfile.length > 1
                    ticks: root.activityTicks
                }

                Label {
                    width: parent.width
                    visible: root.activityFooter().length > 0
                    text: root.activityFooter()
                    color: Chart.colors.muted
                    font.pixelSize: Theme.fontSizeTiny
                    elide: Text.ElideRight
                }
            }

            // --- Slide 4: Heart rate -------------------------------------------

            CoverSlide {
                visible: root.slide === 3 && !root.summaryEmpty
                title: qsTr("Heart rate")
                detail: root.heartMeta()

                Label {
                    width: parent.width
                    visible: feedback.running || (controller.liveActive && !root.hasLive && !controller.workoutActive)
                    text: !feedback.running ? qsTr("Hold still")
                          : root.lastPulse > 0 ? qsTr("Just now") : qsTr("No reading")
                    color: Chart.colors.muted
                    font.pixelSize: Theme.fontSizeSmall
                }

                Row {
                    visible: feedback.running ? root.lastPulse > 0 : root.hasHeart && (!controller.liveActive || root.hasLive)
                    spacing: Theme.paddingSmall / 2

                    Label {
                        id: heartValueLabel
                        text: root.heartValue()
                        color: Chart.colors.ink
                        font.pixelSize: Theme.fontSizeExtraLarge
                        font.bold: true
                    }

                    Label {
                        text: qsTr("bpm")
                        color: Chart.colors.muted
                        font.pixelSize: Theme.fontSizeExtraSmall
                        y: Math.max(0, heartValueLabel.height - height - Theme.paddingSmall / 2)
                    }
                }

                Label {
                    objectName: "coverMaxHeartRate"
                    width: parent.width
                    visible: root.hasLive && controller.maxHeartRate > 0
                    text: visible ? qsTr("%1% of max heart rate").arg(
                              Math.round(100 * controller.liveBpm / Math.max(1, controller.maxHeartRate))) : ""
                    color: Chart.colors.ink2
                    font.pixelSize: Theme.fontSizeTiny
                    elide: Text.ElideRight
                }

                HourlyHrChart {
                    width: parent.width
                    height: Math.round(panel.height * 0.26)
                    visible: root.recentHours.length > 0
                    hours: root.recentHours
                    scaleMin: root.hourScaleData.min
                    scaleMax: root.hourScaleData.max
                }

                TimeAxis {
                    width: parent.width
                    height: Theme.fontSizeTiny * 1.7
                    visible: root.recentHours.length > 0
                    leftInset: 6
                    rightInset: 6
                    showTickMarks: false
                    ticks: root.heartTicks
                }
            }
        }
    }

    property bool coverCheck: false
    property int lastPulse: 0
    Timer { id: feedback; interval: 15000; onTriggered: root.lastPulse = 0 }

    function clearCheck() {
        feedback.stop()
        coverCheck = false
        lastPulse = 0
    }

    Connections {
        target: root.controller
        onSyncingChanged: if (root.controller.syncing) root.clearSyncNotice()
        onSyncFinished: {
            if (!root.paired) return
            root.syncSuccess = success
            root.syncResult = success ? qsTr("Sync complete") : qsTr("Sync failed")
            if (!root.controller.busy) syncNotice.restart()
        }
        onBusyChanged: {
            // Summary and chart refreshes can keep the helper busy after a sync.
            if (!root.controller.busy && root.syncResult.length) syncNotice.restart()
        }
        onDemoModeChanged: root.clearCheck()
        onRingAddressChanged: root.clearCheck()
        onHasKeyChanged: root.clearCheck()
        onWorkoutActiveChanged: if (root.controller.workoutActive) root.clearCheck()
        onLiveBpmChanged: {
            if (root.coverCheck && root.controller.liveActive && root.controller.liveBpm > 0) root.lastPulse = root.controller.liveBpm
        }
        onLiveActiveChanged: {
            if (root.controller.liveActive) {
                root.clearSyncNotice()
                feedback.stop()
            } else if (root.coverCheck) {
                root.coverCheck = false
                feedback.restart()
            }
        }
    }

    function measure() {
        if (!canSync) return
        clearCheck()
        preferredSlide = 3
        coverCheck = true
        controller.startLiveHr(30)
        if (!controller.liveActive) {
            coverCheck = false
            feedback.restart()
        }
    }

    CoverActionList {
        enabled: root.status === Cover.Active && !root.paired
        iconBackground: true

        CoverAction {
            iconSource: "image://theme/icon-cover-previous"
            onTriggered: root.advanceManually(-1)
        }

        CoverAction {
            iconSource: "image://theme/icon-cover-next"
            onTriggered: root.advanceManually(1)
        }
    }

    CoverActionList {
        enabled: root.status === Cover.Active && root.paired
        iconBackground: true

        CoverAction {
            iconSource: "image://theme/icon-cover-previous"
            onTriggered: root.advanceManually(-1)
        }

        CoverAction {
            iconSource: "image://theme/icon-cover-next"
            onTriggered: root.advanceManually(1)
        }

        CoverAction {
            id: pulseAction
            iconSource: Qt.resolvedUrl(root.canSync ? "heart.svg" : "heart-dim.svg")
            onTriggered: root.measure()
        }

        CoverAction {
            id: syncAction
            iconSource: Qt.resolvedUrl(root.canSync ? "sync.svg" : "sync-dim.svg")
            onTriggered: if (root.canSync) root.controller.syncNow()
        }
    }
}
