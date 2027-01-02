import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components/Format.js" as Format
import "../components/Chart.js" as Chart

Page {
    id: page
    backgroundColor: Chart.colors.bg
    property bool scanned: false
    property var selected: null
    property var devices: Format.arr(Format.parseJson(oura.scanResultsJson).devices)
    readonly property bool paired: oura.hasKey && oura.ringAddress.length > 0
    readonly property int step: paired ? 4 : selected ? 3 : scanned ? 2 : 1
    backNavigation: !oura.busy

    Dialog {
        id: recovery
        canAccept: !!page.selected && !oura.busy && !oura.hasKey && !oura.ringAddress
        onAccepted: {
            if (oura.removeStaleBond(page.selected.id)) {
                page.selected = null
                oura.scanRings()
            }
        }
        Column {
            x: Theme.horizontalPageMargin
            width: recovery.width - 2 * x
            spacing: Theme.paddingMedium
            DialogHeader { title: qsTr("Remove pairing?") }
            Label {
                width: parent.width
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                text: qsTr("Remove the old Bluetooth pairing for %1 from all apps on this phone and scan again? This does not reset the ring or erase synced history.")
                        .arg(page.selected ? page.selected.name + " (" + page.selected.id + ")" : "")
            }
        }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: content.height + Theme.paddingLarge
        Column {
            id: content
            x: Theme.horizontalPageMargin
            width: page.width - 2 * x
            spacing: Theme.paddingMedium
            PageHeader { title: qsTr("Add a ring") }
            Label {
                width: parent.width
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeLarge
                wrapMode: Text.Wrap
                text: [qsTr("1 · Prepare your ring"), qsTr("2 · Find your ring"),
                       qsTr("3 · Confirm pairing"), qsTr("Ring connected")][page.step - 1]
            }
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: page.paired ? qsTr("Your key is stored on this phone. Open My ring to sync your data.")
                    : page.selected ? qsTr("Pair with %1?\n%2\n\nApprove any Bluetooth prompt. If Sailfish requires it, pair in Settings → Bluetooth, then scan again here. Your key stays on this phone.")
                                      .arg(page.selected.name).arg(page.selected.id)
                    : !page.scanned ? qsTr("Turn on Bluetooth. Put your ring on its powered charger near this phone. Disconnect it from other phones.")
                    : oura.busy ? qsTr("Keep your ring on the charger.")
                    : page.devices.length ? qsTr("Select your ring to continue.")
                    : qsTr("No ring detected. Check the charger and try scanning again.")
            }
            Label {
                width: parent.width
                visible: !page.paired && !page.selected
                text: qsTr("If the ring was reset, its Bluetooth address may have changed. Scan again before pairing. A factory reset erases unsynced data.")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
            }
            Label {
                width: parent.width
                visible: oura.busy || oura.errorText.length > 0
                text: oura.busy ? oura.busyText : oura.errorText
                textFormat: Text.PlainText
                color: oura.busy ? Theme.highlightColor : "#E57373"
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
            }
            Repeater {
                model: page.step === 2 && !oura.busy ? page.devices : []
                BackgroundItem {
                    width: content.width
                    height: Theme.itemSizeMedium
                    onClicked: page.selected = modelData
                    Column {
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        Label {
                            width: parent.width
                            text: modelData.name + " · " + modelData.rssi + " dBm"
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.highlightColor
                        }
                        Label {
                            width: parent.width
                            text: modelData.id
                            font.pixelSize: Theme.fontSizeExtraSmall
                            elide: Text.ElideRight
                        }
                    }
                }
            }
            Button {
                width: parent.width
                visible: !page.paired && page.selected !== null
                enabled: !oura.busy
                text: qsTr("Pair ring")
                onClicked: oura.pairRing(page.selected.id, page.selected.name)
            }
            Button {
                width: parent.width
                visible: !page.paired
                enabled: !oura.busy
                text: page.scanned ? qsTr("Scan again") : qsTr("Find my ring")
                onClicked: {
                    page.selected = null
                    page.scanned = true
                    oura.scanRings()
                }
            }
            Button {
                width: parent.width
                visible: page.step === 3 && !oura.hasKey && !oura.ringAddress
                enabled: !oura.busy
                text: qsTr("Remove old pairing")
                onClicked: recovery.open()
            }
            Button {
                objectName: "setupSkip"
                width: parent.width
                enabled: !oura.busy
                text: page.paired ? qsTr("Done") : qsTr("Skip for now")
                onClicked: if (oura.finishSetup()) pageStack.pop(undefined, PageStackAction.Immediate)
            }
            Label {
                visible: !page.paired
                width: parent.width
                text: qsTr("You can return from the menu under My ring.")
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                wrapMode: Text.Wrap
            }
        }
        VerticalScrollDecorator {}
    }
}
