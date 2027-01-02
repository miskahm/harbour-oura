import QtQuick 2.6
import Sailfish.Silica 1.0
import "cover"

// Only run against tests/forget.py's private BlueZ service and isolated data.
ApplicationWindow {
    id: window
    initialPage: Component {
        Page {
            property alias card: coverCheck
            CoverPage { id: coverCheck; width: 300; height: 480 }
        }
    }
    property var card
    property var settings
    property var dialog
    property var setup
    property int phase: 0

    function findDialog(parent) {
        if (parent.__silica_dialog !== undefined) return parent
        var children = parent.children || []
        for (var i = 0; i < children.length; i++) {
            var dialog = findDialog(children[i])
            if (dialog) return dialog
        }
        return null
    }

    function check(condition, message) {
        if (!condition) throw new Error(message)
    }

    function advance() {
        var current = pageStack.currentPage
        if (!current || current.status !== PageStatus.Active) return
        if (phase === 0) {
            check(oura.ringName === "QA isolated ring" && oura.hasKey &&
                  oura.ringAddress === "hci0/dev_00_00_00_00_00_01", "missing synthetic pairing")
            card = current.card
            check(card.summaryEmpty && card.showBattery && card.battery === 100
                  && card.staleBattery && oura.lastSync === 1000, "missing saved battery")
            console.log("QA COVER_BATTERY_OK")
            settings = pageStack.push(Qt.resolvedUrl("pages/SettingsPage.qml"), {}, PageStackAction.Immediate)
            dialog = findDialog(settings)
            check(dialog, "missing forget dialog")
        } else if (phase === 1 || phase === 3 || phase === 5) {
            check(current === settings && oura.hasKey && oura.ringAddress.length, "lost pairing")
            if (phase === 3) {
                check(!oura.errorText, "cancel caused an error")
                console.log("QA CANCEL_OK")
            }
            if (phase === 5) {
                check(oura.errorText.length, "denial was not reported")
                console.log("QA DENIED_OK")
            }
            dialog.open(false, PageStackAction.Immediate)
        } else if (phase === 2 || phase === 4 || phase === 6) {
            check(current === dialog && dialog.canAccept, "forget dialog inactive")
            if (phase === 2) dialog.reject()
            else dialog.accept()
        } else if (phase === 7) {
            if (current === settings) return
            check(!oura.hasKey && !oura.ringAddress && !oura.errorText, "pairing still present")
            check(!card.showBattery && oura.ringBattery === -1 && oura.lastSync === 0, "old battery after forget")
            check(current.step === 1 && !oura.busy, "setup did not reopen")
            console.log("QA FORGOT_OK")
            setup = current
            setup.scanned = true
            setup.selected = {name: "QA isolated ring", id: "QA-device"}
            dialog = findDialog(setup)
            dialog.open(false, PageStackAction.Immediate)
        } else if (phase === 8) {
            check(current === dialog && dialog.canAccept, "missing recovery confirmation")
            dialog.reject()
        } else {
            check(current === setup && current.step === 3 && !oura.busy && !oura.errorText,
                  "cancel recovery changed selection or started a scan")
            console.log("QA RECOVERY_CANCEL_OK")
            timer.stop()
        }
        phase++
    }

    Timer {
        id: timer
        interval: 450
        repeat: true
        running: true
        onTriggered: {
            try { window.advance() }
            catch (e) { stop(); console.log("QA FORGET_ERROR phase=" + phase + " " + e) }
        }
    }
}
