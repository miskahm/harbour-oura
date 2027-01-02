import QtQuick 2.6
import Nemo.KeepAlive 1.2

// Native wakeups work while the app process exists, including a minimized cover.
Item {
    id: scheduler
    visible: false
    readonly property bool eligible: oura.autoSync && !oura.demoMode
                                     && oura.hasKey && oura.ringAddress.length > 0
    property bool pending: false
    property bool holding: false

    onEligibleChanged: pending = eligible
    Component.onCompleted: pending = eligible
    Connections {
        target: Qt.application
        onStateChanged: if (scheduler.eligible && Qt.application.state === Qt.ApplicationActive)
                            scheduler.pending = true
    }
    Connections {
        target: oura
        onBusyChanged: if (!oura.busy) scheduler.holding = false
    }

    function attempt() {
        if (!eligible) return
        if (oura.busy || oura.liveActive || oura.workoutActive) {
            pending = true
            return
        }
        pending = false
        if (oura.syncIfDue()) holding = true
    }

    // Let startup load the cached dashboard first. Defer while another operation
    // owns the ring, without a polling timer.
    Timer {
        interval: 1500
        running: scheduler.pending && scheduler.eligible && !oura.busy && !oura.liveActive && !oura.workoutActive
        onTriggered: scheduler.attempt()
    }
    BackgroundJob {
        id: hourly
        enabled: scheduler.eligible
        triggeredOnEnable: false
        frequency: BackgroundJob.OneHour
        onTriggered: {
            try { scheduler.attempt() } finally { hourly.finished() }
        }
    }
    KeepAlive { enabled: scheduler.holding || oura.liveActive || oura.workoutActive }
    Timer {
        interval: 180000
        running: scheduler.holding
        onTriggered: scheduler.holding = false
    }
}
