import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart
import "Format.js" as Format

Card {
    id: card
    objectName: "trainingCard"
    property var report: ({})
    property bool expanded: false
    readonly property var weeks: Format.arr(report.weeks)
    readonly property var week: weeks[0] || ({})
    readonly property bool measured: Format.isNum(report.points)
    visible: !!report.date && (measured || week.days > 0 || report.history_days > 0)

    SectionTitle { text: qsTr("Training load") }
    Label {
        width: parent.width
        text: card.measured ? qsTr("%1 · %2 points recorded").arg(card.report.date).arg(card.report.points)
                            : qsTr("%1 · No recorded activity data").arg(card.report.date || "")
        color: Chart.colors.ink
        font.pixelSize: Theme.fontSizeMedium
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        visible: card.measured
        text: qsTr("%1 min moderate · %2 min vigorous · %3 observed")
              .arg(card.report.moderate || 0).arg(card.report.vigorous || 0)
              .arg(Format.fmtDurationMinutes(card.report.minutes || 0))
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        text: Format.isNum(card.week.points)
              ? qsTr("Previous 7 days · %1 points").arg(card.week.points)
              : qsTr("Previous 7 days · %1 of 7 days covered").arg(card.week.days || 0)
        color: Chart.colors.ink
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        text: Format.isNum(card.report.usual)
              ? qsTr("Your usual week · %1 points").arg(card.report.usual)
              : qsTr("Personal baseline · %1 of 14 earlier days").arg(card.report.history_days || 0)
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Repeater {
        model: card.expanded ? card.weeks : []
        Label {
            width: parent.width
            text: (modelData.from + " – " + modelData.to + " · ") +
                  (Format.isNum(modelData.points) ? qsTr("%1 points").arg(modelData.points)
                                                  : qsTr("%1 of 7 days covered").arg(modelData.days))
            color: Format.isNum(modelData.points) ? Chart.colors.ink : Chart.colors.ink2
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
    }
    Label {
        width: parent.width
        visible: card.expanded
        text: qsTr("Local movement estimate. Each moderate minute earns one point and each vigorous minute earns two. Includes daily movement outside workouts. Gaps can lower totals.")
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Label {
        width: parent.width
        visible: card.expanded
        text: qsTr("Weeks exclude the latest date. Each day needs 10 hours of readings. Your usual week uses the daily average from the three weeks before the previous seven days.")
        color: Chart.colors.ink2
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
    Button {
        width: parent.width
        text: card.expanded ? qsTr("Hide weeks") : qsTr("Compare weeks")
        onClicked: card.expanded = !card.expanded
    }
}
