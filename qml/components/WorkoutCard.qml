import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart
import "Workout.js" as Workout

Card {
    id: card
    objectName: "workoutCard"
    property var recordings: []
    property var energy: ({})
    readonly property var estimate: energy[recording.start_unix] || ({})
    property int position: 0
    property bool expanded: false
    onRecordingsChanged: position = 0
    readonly property var recording: recordings[position] || ({})
    readonly property int maximum: oura.maxHeartRate
    readonly property var zones: Workout.distribution(recording.seconds_by_bpm, maximum)
    visible: recordings.length > 0
    SectionTitle { text: qsTr("Workout heart rate") }
    Label {
        width: parent.width
        text: (card.recording.day || "") + "   " + (card.recording.start || "") +
              "   ·   " + Workout.duration(card.recording.elapsed_s)
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        text: qsTr("Average %1 · Peak %2 bpm").arg(card.recording.avg || 0).arg(card.recording.peak || 0)
        color: Chart.colors.ink
        font.pixelSize: Theme.fontSizeMedium
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        text: qsTr("%1 readings · %2 covered").arg(card.recording.samples || 0)
              .arg(Workout.duration(card.recording.covered_s))
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        visible: !oura.hideCalories && card.estimate.elapsed_s === card.recording.elapsed_s && !!card.estimate.elapsed_s
        text: !visible ? "" : (typeof card.estimate.active_kcal === "number"
              ? qsTr("≈%1 active kcal").arg(card.estimate.active_kcal)
              : qsTr("Too little movement data for energy"))
              + qsTr(" · %1% movement coverage").arg(Math.round(100 * card.estimate.covered_s / card.estimate.elapsed_s))
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        visible: !card.maximum || !card.recording.covered_s || card.expanded
        text: !card.recording.covered_s ? qsTr("Too few consecutive readings for time in zones.")
              : !card.maximum ? qsTr("Set your maximum heart rate in Settings to see time in zones.")
              : qsTr("Based on %1 bpm maximum. Gaps over 10 seconds are excluded. Pauses and reconnects can split recordings.").arg(card.maximum)
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Repeater {
        model: card.expanded && card.maximum && card.recording.covered_s ? card.zones : []
        Column {
            width: parent.width
            spacing: Theme.paddingSmall
            Label {
                width: parent.width
                text: qsTr("Zone %1 · %2 · %3").arg(index)
                      .arg(["<50%", "50–59%", "60–69%", "70–79%", "80–89%", "≥90%"][index])
                      .arg(Workout.duration(modelData))
                color: Chart.colors.ink
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
            Rectangle {
                width: parent.width
                height: Theme.paddingSmall
                radius: height / 2
                color: Chart.colors.rule
                Rectangle {
                    height: parent.height
                    radius: parent.radius
                    width: parent.width * modelData / Math.max(1, card.recording.covered_s)
                    color: Theme.highlightColor
                }
            }
        }
    }
    Button {
        visible: card.maximum > 0 && card.recording.covered_s > 0
        width: parent.width
        text: card.expanded ? qsTr("Hide zones") : qsTr("Time in zones")
        onClicked: card.expanded = !card.expanded
    }
    Button {
        visible: card.recordings.length > 1
        width: parent.width
        text: qsTr("Recording %1 of %2 · Next").arg(card.position + 1).arg(card.recordings.length)
        onClicked: card.position = (card.position + 1) % card.recordings.length
    }
}
