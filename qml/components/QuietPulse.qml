import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart
import "Format.js" as Format

Column {
    id: root
    objectName: "quietPulse"
    property var days: []
    property bool expanded: false
    readonly property var observations: days.filter(function(day) { return !!day.quiet_pulse })
    readonly property var latest: observations.length ? observations[0] : null
    visible: days.length > 0
    spacing: Theme.paddingSmall

    function range(day) {
        var pulse = day.quiet_pulse;
        return qsTr("%1 · %2–%3 bpm").arg(day.date).arg(pulse.low.bpm).arg(pulse.high.bpm)
    }

    SectionTitle { text: qsTr("Quiet waking pulse") }
    Label {
        width: parent.width
        text: root.latest ? root.range(root.latest)
              : qsTr("Waiting for two well-sampled quiet quarters on the same day after sleep.")
        color: Chart.colors.ink
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        visible: root.latest !== null
        text: {
            if (!root.latest) return "";
            var p = root.latest.quiet_pulse;
            return qsTr("Low at %1 · High at %2 · %3 quarters").arg(p.low.start).arg(p.high.start).arg(p.count)
                   + (Format.isNum(p.baseline) ? qsTr(" · Prior quiet baseline %1 bpm").arg(p.baseline) : "");
        }
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeExtraSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        text: qsTr("Experimental range of sampled 15-minute averages. Times mark the start of each quarter. Gaps are excluded.")
        color: Chart.colors.muted
        font.pixelSize: Theme.fontSizeExtraSmall
        wrapMode: Text.Wrap
    }
    Button {
        visible: root.observations.length > 1
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.expanded ? qsTr("Hide history") : qsTr("Quiet pulse history")
        onClicked: root.expanded = !root.expanded
    }
    Repeater {
        model: root.expanded ? root.observations.slice(1) : []
        Label {
            width: root.width
            text: root.range(modelData)
            color: Chart.colors.ink2
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
    }
}
