import QtQuick 2.6
import "../qml/cover"
import "../qml/components"

// Load with the Sailfish QML runner. The local controller never uses BLE.
Item {
    id: fake
    width: 446
    height: 713
    property string summaryJson: "{}"
    property string hourlyHrJson: "{}"
    property bool workoutActive: false
    property bool liveActive: false
    property int liveBpm: 0
    property bool syncing: false
    property int syncCalls: 0
    signal syncFinished(bool success)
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
    function startLiveHr(seconds) { liveBpm = 0; liveActive = seconds === 30 }
    function syncNow() { syncCalls++; syncing = true; busy = true }
    function finishSync(ok) { syncing = false; syncFinished(ok); busy = false }
    function tapSync() {
        if (card.syncButton) card.syncButton.triggered()
        else if (card.canSync) syncNow()
    }
    property int failures: 0

    CoverPage { id: card; controller: fake; anchors.fill: parent }

    // The phone harness exposes the CoverAction in its temporary QML tree.
    // Plain QML runners can exercise the same handler directly.
    function tapHeart() {
        if (card.pulse) card.pulse.triggered()
        else card.measure()
    }

    Image {
        source: card.pulse ? card.pulse.iconSource : Qt.resolvedUrl("../qml/cover/heart.svg")
        onStatusChanged: if (status === Image.Ready) console.log("CoverStates icon ready")
    }

    Image {
        source: card.syncButton ? card.syncButton.iconSource : Qt.resolvedUrl("../qml/cover/sync.svg")
        onStatusChanged: if (status === Image.Ready) console.log("CoverStates sync icon ready")
    }
    Timer {
        id: checkExpiry
        interval: 5500
        onTriggered: {
            check(card.statusText === "" && card.canSync, "sync feedback expires")
            console.log("CoverStates failures=" + failures)
        }
    }

    StepGoalRing { id: ring; width: 300; paused: fake.restMode; goal: fake.stepGoal }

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
        tapSync()
        check(card.paired && !card.canSync && card.statusText === "Syncing…", "paired while syncing")
        if (card.pulse && card.syncButton) {
            check(String(card.pulse.iconSource).indexOf("heart-dim.svg") >= 0, "dim heart")
            check(String(card.syncButton.iconSource).indexOf("sync-dim.svg") >= 0, "dim sync")
        }
        tapSync()
        tapHeart()
        check(syncCalls === 1 && !liveActive, "ignore duplicate commands")
        card.advanceManually(1)
        check(card.slide === 3 && !rotateCover, "navigate while syncing without enabling rotation")
        finishSync(false)
        check(card.canSync && card.statusText === "Sync failed", "failure feedback")
        tapHeart()
        check(card.statusText === "Measuring…" && card.paired, "measuring replaces failure")
        tapSync()
        check(syncCalls === 1, "reject sync while measuring")
        check(liveActive && card.slide === 3 && !card.canSync, "cover measurement")
        liveActive = false
        check(card.heartValue() === "—" && card.lastPulse === 0, "no cached result on failure")
        tapHeart()
        liveBpm = 77
        check(card.heartValue() === "77", "live sample")
        liveBpm = 0
        liveActive = false
        check(card.heartValue() === "77", "show final sample despite stale timer")
        workoutActive = true
        tapHeart()
        check(!liveActive && card.lastPulse === 0, "protect workout")
        workoutActive = false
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
        tapHeart()
        check(!liveActive, "ignore busy tap")
        busy = false
        tapSync()
        finishSync(true)
        check(card.statusText === "Sync complete" && card.canSync, "success feedback")
        checkExpiry.start()
    }
}
