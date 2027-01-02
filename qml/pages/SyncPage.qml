import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components/RouteMotion.js" as RouteMotion
import "../components/Format.js" as Format

Page {
    id: page
    property bool ring: false
    property var snapshot: exchange.read()
    property string result
    property var rows: snapshot.rows || []
    property var motion: ring && !oura.demoMode ? Format.parseJson(oura.summaryJson).route_motion : null
    function matchWorkout(workout) { return RouteMotion.compare(workout, motion) }
    function refresh() { snapshot = exchange.read() }
    onStatusChanged: if (status === PageStatus.Active) refresh()
    Connections {
        target: Qt.application
        onStateChanged: if (Qt.application.state === Qt.ApplicationActive) page.refresh()
    }
    SilicaListView {
        anchors.fill: parent
        model: page.rows
        header: Column {
            width: page.width
            spacing: Theme.paddingMedium
            PageHeader { title: page.ring ? "Routes" : "Oura" }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                text: (page.ring ? (oura.hideCalories ? "Share steps and sleep scores." : "Share steps, active calories and sleep scores.")
                                 : "Share sport, date, time, duration and distance. GPS stays private.")
                    + " Each share replaces your file in Documents/Routes. Other apps with Documents access can read it. Share again after changes."
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.ring ? "Share ring data" : "Share workouts"
                onClicked: {
                    page.result = page.ring ? exchange.publishRing(oura.summaryJson, oura.demoMode, oura.hideCalories)
                                            : exchange.publishWorkouts(tracker.history)
                    page.refresh()
                }
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Remove my file"
                onClicked: page.result = exchange.withdraw()
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                visible: text.length > 0
                text: page.result
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
                wrapMode: Text.Wrap
            }
            ValueButton {
                label: "Refresh"
                description: page.snapshot.status
                onClicked: page.refresh()
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                visible: page.ring && page.rows.length > 0
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: oura.demoMode ? qsTr("Ring matching is off in demo mode.")
                     : qsTr("Distance and pace use Routes GPS. Ring movement uses recent synced minutes. Start times are rounded down and pauses are unknown, so matches and cadence are approximate.")
            }
            SectionHeader { text: page.ring ? "Recorded workouts" : "Daily ring summaries" }
        }
        delegate: Column {
            id: workoutRow
            readonly property var match: page.ring ? page.matchWorkout(modelData) : null
            readonly property string pace: page.ring ? RouteMotion.pace(modelData) : ""
            x: Theme.horizontalPageMargin
            width: page.width - 2*x
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                text: modelData.date + (page.ring ? "   " + modelData.time + "   " + modelData.sport : "")
                color: Theme.highlightColor
            }
            Label {
                width: parent.width
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
                text: page.ring ? (modelData.meters / 1000).toFixed(2) + " km   ·   " + (modelData.ms / 60000).toFixed(1) + " min"
                        + (workoutRow.pace ? "   ·   " + workoutRow.pace : "")
                     : rounded(modelData.steps) + " steps   ·   " + rounded(modelData.active_kcal) + " kcal   ·   Sleep " + rounded(modelData.sleep)
                function rounded(n) { return typeof n === "number" ? Math.round(n) : "—" }
            }
            Label {
                width: parent.width
                visible: page.ring && !oura.demoMode
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                wrapMode: Text.Wrap
                text: !workoutRow.match ? qsTr("No matching ring minutes")
                     : qsTr("Ring coverage %1/%2 min · %3 active")
                       .arg(workoutRow.match.seen).arg(workoutRow.match.minutes).arg(workoutRow.match.moving)
                       + (workoutRow.match.cadence === null ? ""
                          : qsTr(" · Est. %1 steps/min").arg(workoutRow.match.cadence))
            }
            Item { width: 1; height: Theme.paddingLarge }
        }
        VerticalScrollDecorator {}
    }
}
