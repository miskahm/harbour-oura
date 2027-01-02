import QtQuick 2.6
import "../qml/cover"
import "../qml/components"

// Load with the Sailfish QML runner. The local controller never uses BLE.
Item {
    id: oura
    width: 446
    height: 713
    property string summaryJson: "{}"
    property string hourlyHrJson: "{}"
    property bool workoutActive: false
    property bool liveActive: false
    property int liveBpm: 0
    property bool busy: false
    property string busyText: ""
    property int stepGoal: 10000
    property bool rotateCover: true
    property bool hideCalories: false
    property bool restMode: false
    property bool demoMode: false
    property string ringAddress: ""
    property bool hasKey: false
    property int ringBattery: -1
    property double batteryTime: 0
    property double lastSync: 0
    property int maxHeartRate: 0
    function startLiveHr(seconds) { liveActive = seconds === 30 }
    property int failures: 0

    CoverPage { id: card; anchors.fill: parent }

    StepGoalRing { id: ring; width: 300; paused: oura.restMode; goal: oura.stepGoal }

    function check(ok, description) {
        if (!ok) {
            failures++
            console.error("FAIL " + description)
        }
    }

    Component.onCompleted: {
        check(!ring.recorded && ring.progress === 0, "missing steps")
        ring.steps = 0
        check(ring.recorded && ring.remaining === 10000, "zero steps")
        ring.steps = 7500
        check(ring.progress === 0.75 && ring.remaining === 2500, "partial progress")
        restMode = true
        check(ring.progress === 0 && ring.remaining === 0 && ring.recorded, "paused feedback")
        restMode = false
        stepGoal = 7500
        check(ring.progress === 1 && ring.remaining === 0, "goal reached")
        ring.steps = 12900
        check(ring.progress === 1 && ring.remaining === 0, "above goal")
        stepGoal = 15000
        check(ring.remaining === 2100 && ring.progress < 1, "changed goal")
        check(card.summaryEmpty && !card.canSync, "empty")
        summaryJson = '{"digest":"Waiting"}'
        check(card.summaryEmpty && card.digestText === "Waiting", "digest")
        liveActive = true
        liveBpm = 73
        check(!card.summaryEmpty && card.slide === 3 && card.heartValue() === "73", "live only")
        liveBpm = 0
        hourlyHrJson = '{"latest":{"bpm":58},"hours":[null]}'
        check(!card.summaryEmpty && card.heartValue() === "—", "hide old BPM while acquiring")
        liveActive = false
        hourlyHrJson = "{}"
        summaryJson = '{"activity_daily":{"2026-01-01":{"steps":20,"active_kcal":10,"total_kcal":90}}}'
        check(card.activityFooter().indexOf("kcal") >= 0, "calories shown")
        hideCalories = true
        check(card.activityFooter().indexOf("kcal") < 0, "calories hidden")
        hideCalories = false
        check(card.slide === 2 && card.slideCount === 1, "activity only")
        summaryJson = '{"nights":[{"skin_temp":33}],"vitals":{"hr":{"latest":62}}}'
        check(card.slide === 0 && card.slideCount === 3, "missing activity")
        card.advanceManually(1)
        check(card.slide === 1, "vitals")
        card.advanceManually(1)
        check(card.slide === 3, "skip activity")
        card.advanceManually(1)
        check(card.slide === 0, "wrap")
        rotateCover = false
        card.advanceManually(-1)
        check(card.slide === 3, "manual reverse wrap")
        card.advanceManually(-1)
        check(card.slide === 1, "manual reverse skips missing activity")
        ringAddress = "demo"
        hasKey = true
        check(card.canSync && !card.showBattery, "paired without reading")
        card.measure()
        check(liveActive && card.slide === 3 && !card.canSync, "cover measurement")
        liveActive = false
        ringBattery = 0
        check(card.showBattery && card.staleBattery, "zero charge, unknown age")
        ringBattery = 101
        check(!card.showBattery, "invalid charge hidden")
        ringBattery = 100
        batteryTime = Date.now()
        check(card.showBattery && !card.staleBattery, "fresh full charge")
        demoMode = true
        check(!card.showBattery && !card.canSync, "demo privacy")
        demoMode = false
        busy = true
        check(!card.canSync, "busy")
        console.log("CoverStates failures=" + failures)
    }
}
