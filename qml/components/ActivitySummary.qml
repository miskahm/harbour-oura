import QtQuick 2.6
import Sailfish.Silica 1.0
import "Format.js" as Format

Row {
    id: summary
    property var day
    property int goal
    width: parent.width
    spacing: Theme.paddingLarge

    StepGoalRing {
        id: ring
        width: Math.min(parent.width * 0.54, Theme.fontSizeLarge * 8)
        anchors.verticalCenter: parent.verticalCenter
        steps: summary.day ? summary.day.steps : null
        goal: summary.goal
        paused: oura.restMode
    }

    Column {
        width: parent.width - ring.width - parent.spacing
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.paddingMedium

        Metric {
            visible: !oura.hideCalories
            label: qsTr("Active kcal")
            value: Format.fmtInt(summary.day ? summary.day.active_kcal : null)
            valueSize: Theme.fontSizeLarge
        }
        Metric {
            visible: !oura.hideCalories
            label: qsTr("Total kcal")
            value: Format.fmtInt(summary.day ? summary.day.total_kcal : null)
            valueSize: Theme.fontSizeLarge
        }
        Metric {
            label: qsTr("Distance")
            value: Format.fmt(Format.kmOf(summary.day ? summary.day.distance_m : null), 1)
            unit: qsTr("km")
            valueSize: Theme.fontSizeLarge
        }
    }
}
