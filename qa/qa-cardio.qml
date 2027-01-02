import QtQuick 2.6
import Sailfish.Silica 1.0
import "components"

// Use only with a private mount and synthetic settings from tests/cva_baseline.py.
ApplicationWindow {
    id: window
    initialPage: Component {
        Page {
            property alias result: card
            CardioCard {
                id: card
                width: parent.width
                report: oura.summaryJson ? (JSON.parse(oura.summaryJson).cardio || {}) : ({})
            }
        }
    }
    Timer {
        repeat: true
        running: true
        interval: 500
        property int ticks: 0
        onTriggered: {
            if (++ticks > 105) {
                console.error("QA CVA_TIMEOUT")
                Qt.quit()
                return
            }
            if (!pageStack.currentPage || oura.busy || !oura.summaryJson) return
            var card = pageStack.currentPage.result
            if (oura.ringName !== "QA DEMO0001" || !card.ready || card.count !== 14)
                console.error("QA CVA_FAILED " + card.report.status)
            else console.log("QA CVA_READY_OK")
            Qt.quit()
        }
    }
}
