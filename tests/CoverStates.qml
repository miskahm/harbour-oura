import QtQuick 2.6
import "../qml/cover"

// Load with the Sailfish QML runner. The local controller never uses BLE.
Item {
    id: oura
    width: 446
    height: 713
    property string summaryJson: "{}"
    property string hourlyHrJson: "{}"
    property bool liveActive: false
    property int liveBpm: 0
    property bool busy: false
    property string busyText: ""
    property bool rotateCover: true
    property bool demoMode: false
    property string ringAddress: ""
    property bool hasKey: false
    property int failures: 0

    CoverPage { id: card; anchors.fill: parent }

    function check(ok, description) {
        if (!ok) {
            failures++
            console.error("FAIL " + description)
        }
    }

    Component.onCompleted: {
        check(card.summaryEmpty && !card.canSync, "empty")
        summaryJson = '{"digest":"Waiting"}'
        check(card.summaryEmpty && card.digestText === "Waiting", "digest")
        liveActive = true
        liveBpm = 73
        check(!card.summaryEmpty && card.slide === 3 && card.heartValue() === "73", "live only")
        liveBpm = 0
        hourlyHrJson = '{"latest":{"bpm":58},"hours":[null]}'
        check(!card.summaryEmpty && card.heartValue() === "58" && card.heartMeta() !== "live", "latest only")
        liveActive = false
        hourlyHrJson = "{}"
        summaryJson = '{"activity_daily":{"2026-01-01":{"steps":20}}}'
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
        check(card.canSync, "paired")
        busy = true
        check(!card.canSync, "busy")
        console.log("CoverStates failures=" + failures)
    }
}
