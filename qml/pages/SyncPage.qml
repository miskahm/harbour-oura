import QtQuick 2.6
import Sailfish.Silica 1.0

Page {
    id: page
    property bool ring: false
    property var snapshot: exchange.read()
    property string result
    property var rows: snapshot.rows || []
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
            SectionHeader { text: page.ring ? "Recorded workouts" : "Daily ring summaries" }
        }
        delegate: Column {
            x: Theme.horizontalPageMargin
            width: page.width - 2*x
            Label {
                width: parent.width
                text: modelData.date + (page.ring ? "   " + modelData.time + "   " + modelData.sport : "")
                color: Theme.highlightColor
            }
            Label {
                width: parent.width
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
                text: page.ring ? (modelData.meters / 1000).toFixed(2) + " km   ·   " + (modelData.ms / 60000).toFixed(1) + " min"
                     : rounded(modelData.steps) + " steps   ·   " + rounded(modelData.active_kcal) + " kcal   ·   Sleep " + rounded(modelData.sleep)
                function rounded(n) { return typeof n === "number" ? Math.round(n) : "—" }
            }
            Item { width: 1; height: Theme.paddingLarge }
        }
        VerticalScrollDecorator {}
    }
}
