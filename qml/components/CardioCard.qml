import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart
import "Format.js" as Format

Card {
    id: card
    property var report: ({})
    property int today: localDay()
    function localDay() {
        var now = new Date()
        return Math.floor((now.getTime() - now.getTimezoneOffset() * 60000) / 86400000)
    }
    Timer {
        interval: 60000
        repeat: true
        running: card.visible
        onTriggered: card.today = card.localDay()
    }
    onVisibleChanged: if (visible) today = localDay()
    readonly property bool stale: Format.isNum(report.as_of_day) && report.as_of_day !== today
    readonly property int count: stale ? 0 : (report.accepted !== undefined ? report.accepted : (report.nights || 0))
    readonly property bool configured: !!oura.cvaProfile.sex
    readonly property bool ready: configured && !stale && report.status === "ready"
                                  && report.accepted >= 14 && report.nights >= 14
                                  && Format.isNum(report.age) && Format.isNum(report.pwv)
                                  && Format.isNum(report.delta)
    SectionTitle { text: qsTr("Cardiovascular age") }
    Label {
        width: parent.width
        text: card.ready ? qsTr("%1 years").arg(Format.fmt(card.report.age, 1))
              : card.stale ? qsTr("Refresh needed")
              : qsTr("%1 of 14 nights").arg(card.count)
        font.pixelSize: Theme.fontSizeLarge
        font.bold: true
        color: Chart.colors.ink
        wrapMode: Text.Wrap
    }
    Row {
        visible: !card.ready && !card.stale
        width: parent.width
        spacing: Theme.paddingSmall / 2
        Repeater {
            model: 14
            Rectangle {
                width: (parent.width - 13 * parent.spacing) / 14
                height: Theme.paddingSmall
                radius: height / 2
                color: index < card.count ? Chart.colors.good : Chart.colors.rule
            }
        }
    }
    Label {
        width: parent.width
        text: {
            var r = card.report
            if (card.stale) return qsTr("Sync to update the 30-day window.")
            if (card.ready) {
                var comparison = r.delta <= -6 ? qsTr("Below") : r.delta >= 6 ? qsTr("Above") : qsTr("Aligned")
                return qsTr("%1 · Actual age %2\nEstimated pulse wave velocity %3 m/s")
                        .arg(comparison).arg(oura.cvaProfile.age).arg(Format.fmt(r.pwv, 1))
            }
            if (r.status === "mixed_devices") return qsTr("Multiple rings in history. Unable to verify which nights belong to this ring.")
            if (r.status === "unavailable" || r.status === "model_error")
                return qsTr("Analysis unavailable. Sync again to retry.")
            if (r.status === "quality")
                return qsTr("Some recordings could not be scored. Keep wearing the ring at night.")
            if (r.status === "profile") return qsTr("Complete your heart profile to calculate an estimate.")
            if (r.status === "runtime") return qsTr("The optional local model is required for analysis.")
            return qsTr("Wear your ring overnight with PPG sampler enabled. Sync in the morning. Each wake date counts once.")
        }
        wrapMode: Text.Wrap
        color: Chart.colors.ink
        font.pixelSize: Theme.fontSizeSmall
    }
    Label {
        width: parent.width
        text: qsTr("Experimental · Requires 14 qualifying nights in the last 30 days. For wellness use only.")
              + (card.report.runtime === false && card.report.status !== "runtime"
                 ? qsTr(" Optional local model unavailable.") : "")
        wrapMode: Text.Wrap
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeExtraSmall
    }
    Button {
        anchors.horizontalCenter: parent.horizontalCenter
        text: card.configured ? qsTr("Edit heart profile") : qsTr("Set up heart profile")
        onClicked: pageStack.push(Qt.resolvedUrl("../pages/HeartProfilePage.qml"))
    }
}
