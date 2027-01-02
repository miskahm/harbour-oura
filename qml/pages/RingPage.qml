import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Format.js" as Format
import "../components/Chart.js" as Chart

// Ring connection: saved ring, scan/pair, device info, live HR, auth key.
// Plain Flickable + Column (scan results are a Repeater with a changing model).
Page {
    id: page
    backgroundColor: Chart.colors.bg
    showNavigationIndicator: false

    // --- data ---------------------------------------------------------------

    readonly property bool canConnect: !oura.demoMode && !oura.busy && !oura.liveActive && !oura.workoutActive
    property var ringInfo: Format.parseJson(oura.ringInfoJson)
    property var scanResults: Format.parseJson(oura.scanResultsJson)
    property var devices: Format.arr(scanResults.devices)

    function saveKey() {
        var ok = oura.saveAuthKey(keyField.text);
        if (ok) {
            keyField.text = "";
        }
    }

    function infoLine(label, value, unit) {
        if (value === null || value === undefined || value === "") {
            return "";
        }
        return label + ": " + String(value) + (unit || "");
    }

    // --- UI -----------------------------------------------------------------

    PageTitleBar {
        id: header
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            leftMargin: Theme.horizontalPageMargin
            rightMargin: Theme.horizontalPageMargin
        }
        title: qsTr("Ring")
    }

    Flickable {

        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        clip: true
        contentHeight: content.y + content.height + Theme.paddingLarge * 2
        contentWidth: width

        Column {
            id: content
            x: Theme.horizontalPageMargin
            y: Theme.paddingSmall
            width: page.width - 2 * Theme.horizontalPageMargin
            spacing: Theme.paddingMedium

            // Status rows ----------------------------------------------------

            Label {
                width: parent.width
                visible: oura.busy
                text: (oura.busyText.length > 0) ? oura.busyText : qsTr("Working\u2026")
                color: Theme.primaryColor
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }

            Label {
                width: parent.width
                visible: oura.errorText.length > 0
                text: oura.errorText
                color: "#E57373"
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }

            Label {
                width: parent.width
                visible: !oura.busy && oura.errorText.length === 0 && oura.infoText.length > 0
                text: oura.infoText
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                wrapMode: Text.Wrap
            }

            Button {
                width: parent.width
                visible: !oura.ringAddress && !oura.demoMode
                enabled: page.canConnect
                text: qsTr("Guided setup")
                onClicked: pageStack.push(Qt.resolvedUrl("SetupPage.qml"))
            }

            // Saved ring -------------------------------------------------------

            SectionTitle {
                text: qsTr("Your ring")
            }

            Rectangle {
                width: parent.width
                height: ringCardCol.height + 2 * Theme.paddingLarge
                radius: Theme.paddingMedium
                color: Chart.colors.card
                border.width: 1
                border.color: Chart.colors.rule

                Column {
                    id: ringCardCol
                    x: Theme.paddingLarge
                    y: Theme.paddingLarge
                    width: parent.width - 2 * Theme.paddingLarge
                    spacing: Theme.paddingSmall / 2

                    Row {
                        spacing: Theme.paddingSmall

                        Label {
                            text: (oura.ringName.length > 0) ? oura.ringName : qsTr("Not paired")
                            color: Theme.primaryColor
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }

                        Rectangle {
                            visible: oura.ringAddress.length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: keyBadge.implicitWidth + Theme.paddingMedium
                            height: Theme.paddingLarge
                            radius: height / 2
                            color: oura.hasKey
                                   ? Theme.rgba("#66BB6A", 0.25)
                                   : Theme.rgba("#FFB74D", 0.25)

                            Label {
                                id: keyBadge
                                anchors.centerIn: parent
                                text: oura.hasKey ? qsTr("Key saved") : qsTr("No key")
                                color: Theme.primaryColor
                                font.pixelSize: Theme.fontSizeTiny
                            }
                        }
                    }

                    Label {
                        width: parent.width
                        visible: oura.ringAddress.length > 0
                        text: oura.ringAddress
                        color: Theme.secondaryColor
                        font.pixelSize: Theme.fontSizeExtraSmall
                        elide: Text.ElideRight
                    }

                    Label {
                        width: parent.width
                        visible: oura.ringAddress.length === 0
                        text: qsTr("Use guided setup or scan below. If you have an existing ring key, import it before pairing.")
                        color: Theme.secondaryColor
                        font.pixelSize: Theme.fontSizeExtraSmall
                        wrapMode: Text.Wrap
                    }
                }
            }

            Row {
                id: scanButtons
                width: parent.width
                spacing: Theme.paddingSmall

                Button {
                    width: (scanButtons.width - scanButtons.spacing) / 2
                    text: qsTr("Scan")
                    enabled: page.canConnect
                    onClicked: oura.scanRings()
                }

                Button {
                    width: (scanButtons.width - scanButtons.spacing) / 2
                    text: qsTr("Refresh info")
                    enabled: page.canConnect && oura.ringAddress.length > 0
                    onClicked: oura.refreshInfo()
                }
            }

            Button {
                width: parent.width
                text: qsTr("Sync now")
                enabled: page.canConnect && oura.ringAddress.length > 0 && oura.hasKey
                onClicked: oura.syncNow()
            }

            // Scan results --------------------------------------------------------

            SectionTitle {
                visible: page.devices.length > 0
                text: qsTr("Scan results")
            }

            Repeater {
                model: page.devices

                Item {
                    width: parent.width
                    height: Theme.itemSizeMedium * 0.75

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: Theme.paddingSmall / 2
                        radius: Theme.paddingMedium
                        color: Chart.colors.card
                        border.width: 1
                        border.color: Chart.colors.rule
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            pairDlg.device = modelData;
                            pairDlg.open();
                        }
                    }

                    Row {
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: Theme.paddingMedium
                            rightMargin: Theme.paddingMedium
                        }
                        spacing: Theme.paddingMedium

                        Column {
                            width: parent.width * 0.6
                            spacing: 0

                            Label {
                                width: parent.width
                                text: modelData.name || qsTr("Unknown device")
                                color: Theme.primaryColor
                                font.pixelSize: Theme.fontSizeSmall
                                elide: Text.ElideRight
                            }

                            Label {
                                width: parent.width
                                text: modelData.id || ""
                                color: Theme.secondaryColor
                                font.pixelSize: Theme.fontSizeTiny
                                elide: Text.ElideRight
                            }
                        }

                        Label {
                            width: parent.width * 0.4 - parent.spacing
                            horizontalAlignment: Text.AlignRight
                            anchors.verticalCenter: parent.verticalCenter
                            text: Format.isNum(modelData.rssi)
                                  ? Format.fmtInt(modelData.rssi) + " dBm" : ""
                            color: Theme.secondaryHighlightColor
                            font.pixelSize: Theme.fontSizeExtraSmall
                        }
                    }
                }
            }

            // Live heart rate --------------------------------------------------------

            SectionTitle {
                text: qsTr("Live heart rate")
            }

            Rectangle {
                width: parent.width
                height: liveCardCol.height + 2 * Theme.paddingLarge
                radius: Theme.paddingMedium
                color: Chart.colors.card
                border.width: 1
                border.color: Chart.colors.rule

                Column {
                    id: liveCardCol
                    x: Theme.paddingLarge
                    y: Theme.paddingLarge
                    width: parent.width - 2 * Theme.paddingLarge
                    spacing: Theme.paddingSmall / 2

                    Row {
                        spacing: Theme.paddingLarge

                        Column {
                            spacing: 0

                            Label {
                                text: (oura.liveActive && oura.liveBpm > 0)
                                      ? String(oura.liveBpm) : "\u2014"
                                color: (oura.liveActive && oura.liveBpm > 0)
                                       ? Chart.colors.ink : Theme.rgba(Theme.primaryColor, 0.45)
                                font.pixelSize: Theme.fontSizeHuge
                                font.bold: true
                            }

                            Label {
                                text: oura.liveActive && oura.liveBpm > 0 && oura.maxHeartRate > 0
                                      ? qsTr("bpm · %1% of max").arg(Math.round(100 * oura.liveBpm / oura.maxHeartRate))
                                      : qsTr("bpm")
                                color: Theme.rgba(Theme.primaryColor, 0.62)
                                font.pixelSize: Theme.fontSizeExtraSmall
                            }
                        }

                        Column {
                            spacing: 0
                            anchors.verticalCenter: parent.verticalCenter

                            Label {
                                text: (oura.liveActive && oura.liveIbiMs > 0)
                                      ? Format.fmtInt(oura.liveIbiMs) + " ms" : "\u2014"
                                color: Theme.primaryColor
                                font.pixelSize: Theme.fontSizeLarge
                            }

                            Label {
                                text: qsTr("IBI")
                                color: Theme.rgba(Theme.primaryColor, 0.62)
                                font.pixelSize: Theme.fontSizeExtraSmall
                            }
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: Theme.paddingLarge

                        Button {
                            width: (parent.width - parent.spacing) / 2
                            text: qsTr("Start 30 s")
                            enabled: page.canConnect && oura.ringAddress.length > 0 && oura.hasKey
                            onClicked: oura.startLiveHr(30)
                        }

                        Button {
                            width: (parent.width - parent.spacing) / 2
                            text: qsTr("Stop")
                            enabled: oura.liveActive
                            onClicked: oura.stopLiveHr()
                        }
                    }

                    Label {
                        width: parent.width
                        text: (oura.ringAddress.length === 0)
                              ? qsTr("Pair a ring first.")
                              : qsTr("Measures heart rate directly over Bluetooth while you stay still.")
                        color: Theme.secondaryColor
                        font.pixelSize: Theme.fontSizeExtraSmall
                        wrapMode: Text.Wrap
                    }
                }
            }

            // Device info --------------------------------------------------------------

            SectionTitle {
                text: qsTr("Device info")
            }

            Column {
                width: parent.width
                spacing: Theme.paddingSmall / 2

                Label {
                    width: parent.width
                    visible: page.infoLine("Firmware", page.ringInfo.firmware) !== ""
                    text: page.infoLine(qsTr("Firmware"), page.ringInfo.firmware)
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    visible: page.infoLine("API", page.ringInfo.api_version) !== ""
                    text: page.infoLine(qsTr("API"), page.ringInfo.api_version)
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    visible: page.infoLine("Model", page.ringInfo.hardware_id) !== ""
                    text: page.infoLine(qsTr("Model"), page.ringInfo.hardware_id)
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    visible: page.infoLine("Serial", page.ringInfo.serial) !== ""
                    text: page.infoLine(qsTr("Serial"), page.ringInfo.serial)
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    visible: page.infoLine("MAC", page.ringInfo.mac) !== ""
                    text: page.infoLine(qsTr("MAC"), page.ringInfo.mac)
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    visible: !oura.demoMode && oura.ringBattery >= 0
                    text: qsTr("Last battery reading · %1%").arg(oura.ringBattery)
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    visible: page.ringInfo.authenticated === true
                    text: qsTr("Authentication: OK")
                    color: "#66BB6A"
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    visible: page.ringInfo.authenticated === false
                    text: {
                        var msg = qsTr("Authentication: failed");
                        if (page.ringInfo.auth_error) {
                            msg += " \u2014 " + String(page.ringInfo.auth_error);
                        }
                        return msg;
                    }
                    color: "#E57373"
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    visible: Object.keys(page.ringInfo).length === 0
                    text: qsTr("For device details, press \u201cRefresh info\u201d.")
                    color: Theme.rgba(Theme.primaryColor, 0.52)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }
            }

            // Auth key import -----------------------------------------------------------

            SectionTitle {
                text: qsTr("Auth key")
            }

            Column {
                width: parent.width
                spacing: Theme.paddingSmall / 2

                Label {
                    width: parent.width
                    text: qsTr("If your ring was already paired in the Oura app, export its 32-character hex key (from a rooted Android backup) and paste it here. The key is stored locally with 0600 permissions and never uploaded.")
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                TextField {
                    id: keyField
                    enabled: page.canConnect
                    echoMode: TextInput.Password
                    width: parent.width
                    label: qsTr("Auth key")
                    placeholderText: qsTr("32 hex characters")
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: page.saveKey()
                }

                Button {
                    text: qsTr("Save key")
                    enabled: page.canConnect && keyField.text.length > 0
                    onClicked: page.saveKey()
                }
            }

            // Bottom padding
            Item {
                width: parent.width
                height: Theme.paddingSmall
            }
        }
    }

    // Pair confirmation dialog --------------------------------------------------

    Dialog {
        id: pairDlg
        canAccept: true
        property var device: null

        onAccepted: {
            if (pairDlg.device) {
                var name = pairDlg.device.name || pairDlg.device.id;
                oura.pairRing(pairDlg.device.id, name);
                pairDlg.device = null;
            }
        }

        // NOTE: content is lazy-loaded through the Loader (active once the
        // dialog activates) so DialogHeader wires up its flickable/overlay
        // like every other Silica dialog. The Loader carries the horizontal
        // page margins via anchors; the Column simply fills it. Do NOT put a
        // width binding to parent on the Column and do NOT use anchors.fill:
        // QQuickLoader resizes its loaded item to the loader's own size, so a
        // full-width loader would clobber the margins and push content past
        // the right screen edge.
        Loader {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Theme.horizontalPageMargin
            anchors.rightMargin: Theme.horizontalPageMargin
            active: pairDlg._activated

            // No width binding on the Column: the Loader sizes it to its own
            // (margined) width, and a parent.width binding would re-evaluate
            // against a null parent when the dialog is closed and destroyed.
            sourceComponent: Column {
                spacing: Theme.paddingSmall

                DialogHeader {
                    title: qsTr("Pair ring?")
                }

                Label {
                    width: parent.width
                    text: {
                        var d = pairDlg.device;
                        var what = (d && (d.name || d.id)) ? (d.name ? d.name + " (" + d.id + ")" : d.id) : "";
                        return qsTr("Pair with %1?\n\n" +
                                    "The ring must be factory-reset first (all data on the ring is erased) " +
                                    "unless you have its auth key saved. A new encryption key is generated " +
                                    "and stored only on this phone.").arg(what);
                    }
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    visible: oura.busy
                    text: oura.busyText
                    color: Theme.primaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                }
            }
        }
    }
}
