import QtQuick 2.6
import Sailfish.Silica 1.0
import "pages"
import "components/Chart.js" as Chart

ApplicationWindow {
    id: window
    initialPage: Component { Page {} }
    // grabToImage excludes the compositor background behind a Silica Page.
    Component {
        id: backdrop
        Rectangle { anchors.fill: parent; z: -100; color: Chart.colors.bg }
    }
    property int index: 0
    property int stage: 0
    property var current
    property var targets: [
        ["overview-dark", "Overview"], ["overview-details", "Overview", 1],
        ["my-health", "Overview", 2], ["history-sleep", "History"],
        ["history-sleep-details", "History", 2], ["history-activity", "History", 1],
        ["trends", "Trends"], ["tags", "Tags"], ["menu", "Menu"],
        ["settings", "Settings"], ["ring", "Ring"], ["routes", "Sync"]
    ]

    function find(item, name) {
        if (item.objectName === name) return item
        var children = item.children || []
        for (var i = 0; i < children.length; i++) {
            var match = find(children[i], name)
            if (match) return match
        }
        return null
    }
    function advance() {
        if (!oura.demoMode || oura.hasKey || oura.ringAddress || !oura.summaryJson)
            throw new Error("requires isolated demo data")
        var target = targets[index]
        if (stage === 0) {
            if (index === 0) {
                oura.changeTag("2026-12-24", "Morning walk", true)
                oura.changeTag("2026-12-22", "Travel", true)
                oura.changeTag("2026-12-20", "Exercise", true)
            } else pageStack.pop(undefined, PageStackAction.Immediate)
            current = pageStack.push(Qt.resolvedUrl("pages/" + target[1] + "Page.qml"),
                                     target[1] === "Sync" ? {ring:true} : {}, PageStackAction.Immediate)
            backdrop.createObject(current)
            stage++
        } else if (stage === 1) {
            if (current.status !== PageStatus.Active) return
            if (target[1] === "Overview") {
                var pager = find(current, "dashboardPager")
                pager.currentIndex = target[2] || 0
                pager.positionViewAtIndex(pager.currentIndex, ListView.Beginning)
            }
            if (target[1] === "Trends") {
                current.selector.currentIndex = 3
                current.chart.selectedDay = 6
            }
            if (target[1] === "History") {
                if (target[2] === 1) current.viewMode = 1
                if (target[2] === 2) {
                    var children = current.children
                    for (var j = 0; j < children.length; j++)
                        if (children[j].contentY !== undefined)
                            children[j].contentY = Math.max(0, children[j].contentHeight - children[j].height)
                }
            }
            if (target[1] === "Sync" && (current.rows.length !== 3 || current.rows[0].meters !== 5400))
                throw new Error("missing synthetic Routes fixture")
            stage++
        } else if (stage === 2) {
            if (target[1] === "Overview" && current.tab !== (target[2] || 0)) return
            stage++
            if (!current.grabToImage(function(image) {
                if (!image.saveToFile("state/" + target[0] + ".png")) {
                    console.log("SHOT_ERROR write")
                    return
                }
                console.log("SHOT_OK " + target[0])
                index++
                if (index === targets.length) {
                    console.log("SHOTS_DONE")
                    timer.stop()
                } else stage = 0
            })) throw new Error("capture failed")
        }
    }
    Timer {
        id: timer
        interval: 600
        repeat: true
        running: true
        onTriggered: {
            try { window.advance() }
            catch (e) { stop(); console.log("SHOT_ERROR " + e) }
        }
    }
}
