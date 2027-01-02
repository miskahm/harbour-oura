import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart
import "Format.js" as Format

Card {
    id: card
    objectName: "movementReview"
    property var sessions: []
    property bool reviewed: false
    readonly property var entries: sessions.filter(function(s) {
        return !!oura.activityReviews[s.id] === card.reviewed
    })
    property int position: 0
    onEntriesChanged: position = Math.min(position, Math.max(0, entries.length - 1))
    readonly property var current: entries[position] || ({})
    readonly property string decision: oura.activityReviews[current.id] || ""
    readonly property var labels: ["confirmed", "confirmed:walk", "confirmed:run", "confirmed:cycle", "confirmed:strength", "confirmed:other", "confirmed:swim"]
    readonly property var names: [qsTr("Unspecified"), qsTr("Walking"), qsTr("Running"), qsTr("Cycling"), qsTr("Strength training"), qsTr("Other"), qsTr("Swimming")]
    readonly property int savedLabel: Math.max(0, labels.indexOf(decision))
    onCurrentChanged: if (sport) sport.currentIndex = savedLabel
    onSavedLabelChanged: if (sport) sport.currentIndex = savedLabel
    visible: sessions.length > 0
    SectionTitle { text: qsTr("Detected movement") }
    Label {
        width: parent.width
        text: card.reviewed ? qsTr("Reviewed · %1").arg(card.entries.length)
                            : qsTr("Suggestions · %1").arg(card.entries.length)
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
    }
    Column {
        visible: card.entries.length > 0
        width: parent.width
        spacing: Theme.paddingMedium
        Label {
            width: parent.width
            text: (card.current.day || "") + "   " + (card.current.start || "") + "   ·   "
                  + Format.fmtDurationMinutes(card.current.duration_min)
            color: Chart.colors.ink
            font.pixelSize: Theme.fontSizeMedium
            wrapMode: Text.Wrap
        }
        Label {
            width: parent.width
            text: (card.current.vigorous ? qsTr("Vigorous movement") : qsTr("Moderate movement"))
                  + (card.decision.indexOf("confirmed") === 0 ? qsTr(" · confirmed") : card.decision === "dismissed" ? qsTr(" · dismissed") : "")
            color: Chart.colors.ink
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        Label {
            width: parent.width
            visible: Format.isNum(card.current.active_min)
            text: !visible ? "" : qsTr("%1 min at moderate intensity or higher").arg(card.current.active_min)
                  + (!oura.hideCalories && Format.isNum(card.current.active_kcal) ? qsTr(" · ≈%1 active kcal").arg(card.current.active_kcal) : "")
            color: Chart.colors.ink2
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        Label {
            width: parent.width
            text: qsTr("Confirm cycling or swimming to exclude these estimated steps. Reviewing does not add calories or change Readiness.")
            color: Chart.colors.ink2
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        ComboBox {
            id: sport
            objectName: "movementSport"
            width: parent.width
            visible: card.decision !== "dismissed"
            label: qsTr("Activity")
            menu: ContextMenu {
                Repeater {
                    model: card.names
                    MenuItem { text: modelData }
                }
            }
        }
        Button {
            width: parent.width
            visible: card.reviewed && card.decision !== "dismissed" && sport.currentIndex !== card.savedLabel
            text: qsTr("Save activity")
            onClicked: oura.reviewActivity(card.current.id, card.labels[sport.currentIndex])
        }
        Row {
            visible: !card.reviewed
            width: parent.width
            spacing: Theme.paddingMedium
            Button {
                width: (parent.width - parent.spacing) / 2
                text: qsTr("Confirm")
                onClicked: oura.reviewActivity(card.current.id, card.labels[sport.currentIndex] || "confirmed")
            }
            Button {
                width: (parent.width - parent.spacing) / 2
                text: qsTr("Dismiss")
                onClicked: oura.reviewActivity(card.current.id, "dismissed")
            }
        }
        Button {
            width: parent.width
            visible: card.reviewed
            text: qsTr("Undo review")
            onClicked: oura.reviewActivity(card.current.id, "")
        }
        Button {
            width: parent.width
            visible: card.entries.length > 1
            text: qsTr("Next · %1 of %2").arg(card.position + 1).arg(card.entries.length)
            onClicked: card.position = (card.position + 1) % card.entries.length
        }
    }
    Button {
        width: parent.width
        visible: card.reviewed || card.sessions.length > card.entries.length
        text: card.reviewed ? qsTr("Show suggestions") : qsTr("Show reviewed")
        onClicked: { card.position = 0; card.reviewed = !card.reviewed }
    }
}
