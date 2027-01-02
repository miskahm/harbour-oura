import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Chart.js" as Chart

// Settings: demo mode, history window, forget ring, privacy/about.
Page {
    id: page
    backgroundColor: Chart.colors.bg
    showNavigationIndicator: false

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
        title: qsTr("Settings")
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

            // Demo mode --------------------------------------------------------

            SectionTitle {
                text: qsTr("Data source")
            }

            TextSwitch {
                width: parent.width
                text: qsTr("Demo mode")
                description: qsTr("Use bundled sample data instead of your ring. No ring needed.")
                checked: oura.demoMode
                // Invert the model, not the switch's checked state (Silica gotcha).
                onClicked: oura.setDemoMode(!oura.demoMode)
            }

            SectionTitle { text: qsTr("Activity") }

            TextSwitch {
                objectName: "restModeSwitch"
                width: parent.width
                text: qsTr("Rest Mode")
                description: qsTr("Pause step goals and progress reminders until you switch this off. Recording and sync continue.")
                checked: oura.restMode
                onClicked: oura.setRestMode(!oura.restMode)
            }

            TextSwitch {
                objectName: "calorieSwitch"
                width: parent.width
                text: qsTr("Hide calories")
                description: qsTr("Hide calorie counts and omit them from new Routes shares. Share again or remove the old file to update an existing snapshot.")
                checked: oura.hideCalories
                onClicked: oura.setHideCalories(!oura.hideCalories)
            }

            Row {
                width: parent.width
                spacing: Theme.paddingMedium
                TextField {
                    id: maxField
                    objectName: "maxHeartRateField"
                    width: parent.width - saveMax.width - parent.spacing
                    label: qsTr("Max heart rate (bpm)")
                    placeholderText: label
                    inputMethodHints: Qt.ImhDigitsOnly
                    validator: RegExpValidator { regExp: /([1-9][0-9]{0,2})?/ }
                    text: oura.maxHeartRate ? String(oura.maxHeartRate) : ""
                    function save() {
                        oura.setMaxHeartRate(Number(text));
                        focus = false;
                    }
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: if (acceptableInput) save()
                }
                Button {
                    id: saveMax
                    objectName: "saveMax"
                    width: parent.width * 0.35
                    text: maxField.text.length ? qsTr("Save") : qsTr("Reset")
                    enabled: maxField.acceptableInput && Number(maxField.text) !== oura.maxHeartRate
                    onClicked: maxField.save()
                }
            }

            Label {
                width: parent.width
                text: qsTr("Optional. Show live heart rate as a percentage of your maximum. Clear the field and tap Reset to remove it.")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                wrapMode: Text.Wrap
            }

            SectionTitle {
                text: qsTr("Daily step goal")
            }

            Row {
                width: parent.width
                spacing: Theme.paddingMedium

                TextField {
                    id: goalField
                    width: parent.width - saveGoal.width - parent.spacing
                    label: qsTr("Steps per day")
                    placeholderText: qsTr("Steps per day")
                    text: String(oura.stepGoal)
                    inputMethodHints: Qt.ImhDigitsOnly
                    validator: RegExpValidator { regExp: /[1-9][0-9]{0,5}/ }
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: if (acceptableInput) save()
                    function save() {
                        oura.setStepGoal(Number(text))
                        focus = false
                    }
                }

                Button {
                    id: saveGoal
                    width: parent.width * 0.35
                    text: qsTr("Save")
                    enabled: goalField.acceptableInput && Number(goalField.text) !== oura.stepGoal
                    onClicked: goalField.save()
                }
            }

            SectionTitle {
                text: qsTr("Home screen cover")
            }

            TextSwitch {
                width: parent.width
                text: qsTr("Rotate automatically")
                description: oura.rotateCover
                    ? qsTr("Change pages every 15 seconds. Use the arrows to switch at any time.")
                    : qsTr("Manual mode. Use the arrows to change pages.")
                checked: oura.rotateCover
                onClicked: oura.setRotateCover(!oura.rotateCover)
            }

            // History window ----------------------------------------------------

            SectionTitle {
                text: qsTr("Heart rate history window")
            }

            Label {
                width: parent.width
                text: qsTr("How many days of hourly heart-rate data to load on the History page.")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                wrapMode: Text.Wrap
            }

            Column {
                width: parent.width
                spacing: Theme.paddingSmall

                Row {
                    id: daysRow1
                    width: parent.width
                    spacing: Theme.paddingSmall

                    Repeater {
                        model: [7, 14]

                        Button {
                            width: (daysRow1.width - daysRow1.spacing) / 2
                            text: modelData + " d"
                            color: oura.hourlyDays === modelData
                                   ? Chart.colors.good : Theme.primaryColor
                            onClicked: oura.setHourlyDays(modelData)
                        }
                    }
                }

                Row {
                    id: daysRow2
                    width: parent.width
                    spacing: Theme.paddingSmall

                    Repeater {
                        model: [30, 90]

                        Button {
                            width: (daysRow2.width - daysRow2.spacing) / 2
                            text: modelData + " d"
                            color: oura.hourlyDays === modelData
                                   ? Chart.colors.good : Theme.primaryColor
                            onClicked: oura.setHourlyDays(modelData)
                        }
                    }
                }
            }

            // Forget ring -----------------------------------------------------------

            SectionTitle {
                text: qsTr("Ring")
            }

            Button {
                text: qsTr("Forget ring")
                enabled: oura.ringAddress.length > 0 || oura.hasKey
                onClicked: { forgetDlg.removeBond = false; forgetDlg.open() }
            }

            // Privacy / about ------------------------------------------------------------

            SectionTitle {
                text: qsTr("Privacy & about")
            }

            Column {
                width: parent.width
                spacing: Theme.paddingSmall / 2

                Label {
                    width: parent.width
                    text: qsTr("All data stays on this phone. The app talks to the ring only over local Bluetooth LE — there is no Oura cloud account, no server and no telemetry.")
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    text: qsTr("Synced nights, heart-rate data and the auth key are stored in the app's private data directory. \u201cForget ring\u201d removes the key and pairing but keeps the local database.")
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    text: qsTr("Ring protocol: open_oura. Summary computation: open_health (both MIT, Th0rgal). This app ships a small local helper binary (oura-sailfish-helper) that performs Bluetooth work; it never accesses the network.")
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }

                Label {
                    width: parent.width
                    text: qsTr("Sleep scores and symptom radar are estimates computed locally from your ring data, not medical advice.")
                    color: Theme.rgba(Theme.primaryColor, 0.52)
                    font.pixelSize: Theme.fontSizeTiny
                    wrapMode: Text.Wrap
                }
            }

            // Bottom padding
            Item {
                width: parent.width
                height: Theme.paddingSmall
            }
        }
    }

    // Forget ring confirmation ---------------------------------------------------

    Dialog {
        id: forgetDlg
        canAccept: true
        property bool removeBond: false
        onAccepted: oura.forgetRing(removeBond)

        // NOTE: lazy Loader + margin anchors, Column fills Loader width —
        // see RingPage pairDlg for why (Loader resizes its item; a
        // parent-width binding on the Column would be clobbered).
        Loader {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Theme.horizontalPageMargin
            anchors.rightMargin: Theme.horizontalPageMargin
            active: forgetDlg._activated

            // No width binding on the Column: the Loader sizes it (see
            // RingPage pairDlg for the full rationale).
            sourceComponent: Column {
                spacing: Theme.paddingSmall

                DialogHeader {
                    title: qsTr("Forget ring?")
                }

                TextSwitch {
                    width: parent.width
                    visible: oura.ringAddress.length > 0
                    text: qsTr("Also remove Bluetooth pairing")
                    description: qsTr("Use this when moving or resetting the ring. This affects all apps on this phone.")
                    checked: forgetDlg.removeBond
                    onClicked: forgetDlg.removeBond = checked
                }

                Label {
                    width: parent.width
                    text: qsTr("This removes the saved ring pairing and deletes the auth key from this phone. Your local database of synced nights is kept, so demo/summary data remains until the next sync.")
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
