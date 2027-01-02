import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Chart.js" as Chart

Page {
    id: page
    backgroundColor: Chart.colors.bg
    readonly property var profile: oura.cvaProfile
    readonly property bool editable: !oura.demoMode && !oura.busy && !oura.liveActive && !oura.workoutActive
    readonly property bool valid: sex.currentIndex > 0 && age.acceptableInput && heightCm.acceptableInput
                                  && ring.acceptableInput && (!weight.text || (weight.acceptableInput && kg > 0))
    readonly property real kg: Number(weight.text.replace(",", "."))
    function save(remove) {
        if (!editable || (!remove && !valid)) return
        if (oura.saveCvaProfile(remove ? {} : {
            sex: sex.currentIndex === 1 ? "F" : "M", age: Number(age.text),
            heightCm: Number(heightCm.text), ringSize: Number(ring.text), weightKg: kg,
            useForEstimates: kg > 0 && estimates.checked
        })) pageStack.pop()
    }
    PageTitleBar {
        id: header
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        title: qsTr("Heart profile")
    }
    SilicaFlickable {
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        contentHeight: content.height + Theme.paddingLarge
        clip: true
        Column {
            id: content
            width: parent.width
            spacing: Theme.paddingMedium
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Chart.colors.ink2
                font.pixelSize: Theme.fontSizeSmall
                text: oura.demoMode ? qsTr("Leave demo mode to edit your profile.")
                      : qsTr("Saved only on this phone. Update your age on your birthday. CVA 1.3.0 uses sex, age, height and ring size. Weight is optional.")
            }
            ComboBox {
                id: sex
                width: parent.width
                label: qsTr("Sex assigned at birth")
                currentIndex: page.profile.sex === "F" ? 1 : page.profile.sex === "M" ? 2 : 0
                menu: ContextMenu {
                    MenuItem { text: qsTr("Select") }
                    MenuItem { text: qsTr("Female") }
                    MenuItem { text: qsTr("Male") }
                }
            }
            TextField {
                id: age
                objectName: "heartAge"
                width: parent.width
                label: qsTr("Age in years (15–120)")
                placeholderText: label
                text: page.profile.age ? String(page.profile.age) : ""
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator { bottom: 15; top: 120 }
            }
            TextField {
                id: heightCm
                width: parent.width
                label: qsTr("Height in cm (110–250)")
                placeholderText: label
                text: page.profile.heightCm ? String(page.profile.heightCm) : ""
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator { bottom: 110; top: 250 }
            }
            TextField {
                id: ring
                width: parent.width
                label: qsTr("Ring size (4–15)")
                placeholderText: label
                text: page.profile.ringSize ? String(page.profile.ringSize) : ""
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator { bottom: 4; top: 15 }
            }
            TextField {
                id: weight
                width: parent.width
                label: qsTr("Weight in kg (optional)")
                placeholderText: label
                text: page.profile.weightKg ? String(page.profile.weightKg) : ""
                inputMethodHints: Qt.ImhFormattedNumbersOnly
                validator: RegExpValidator { regExp: /([0-9]{1,3}([.,][0-9])?)?/ }
            }
            TextSwitch {
                id: estimates
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                enabled: page.editable && page.kg > 0
                checked: page.profile.useForEstimates === true
                text: qsTr("Personalize sleep and activity")
                description: qsTr("Enter weight to use your profile for sleep scores and calorie estimates, including past nights. Otherwise these use default values.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: text.length > 0
                text: oura.errorText
                color: Chart.colors.bad
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Save profile")
                enabled: page.valid && page.editable
                onClicked: page.save(false)
            }
            Button {
                visible: !!page.profile.sex
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Clear profile")
                enabled: page.editable
                onClicked: page.save(true)
            }
        }
        VerticalScrollDecorator {}
    }
}
