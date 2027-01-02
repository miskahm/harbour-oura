import QtQuick 2.6
import Sailfish.Silica 1.0

// Only in the isolated synthetic test namespace, never packaged.
ApplicationWindow {
    initialPage: Component { Page {} }
    Timer {
        repeat: true
        running: true
        interval: 500
        property int ticks: 0
        onTriggered: {
            if (++ticks > 105) {
                console.error("QA STEPS_TIMEOUT")
                Qt.quit()
                return
            }
            if (oura.busy || !oura.summaryJson) return
            var days = JSON.parse(oura.summaryJson).activity_daily
            var keys = Object.keys(days)
            var day = days[keys[0]]
            if (oura.ringName === "QA DEMO0001" && keys.length === 1 &&
                    day.step_source === "mixed" && day.gait_minutes === 1 &&
                    day.steps === 105 && day.movement_minutes === 2)
                console.log("QA STEPS_READY_OK")
            else console.error("QA STEPS_FAILED")
            Qt.quit()
        }
    }
}
