import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Chart.js" as Chart
import "../components/Features.js" as Features

Page {
    id: page
    backgroundColor: Chart.colors.bg
    property var modes: ({})
    property var draft: ({})
    readonly property bool paired: !oura.demoMode && oura.hasKey && oura.ringAddress.length > 0
    readonly property bool idle: !oura.busy && !oura.liveActive && !oura.workoutActive
    readonly property bool loaded: Object.keys(modes).length > 0
    readonly property int changes: Object.keys(draft).length
    readonly property var items: [
        { key: 2, name: qsTr("Daytime heart rate"), hint: qsTr("Sample when movement is low.") },
        { key: 8, name: qsTr("Resting heart rate"), hint: qsTr("Record heart rate during sleep.") },
        { key: 11, name: qsTr("Step motion"), hint: qsTr("Record motion for activity tracking. Turning this off also disables exercise heart rate.") },
        { key: 3, name: qsTr("Exercise heart rate"), hint: qsTr("Enable automatic exercise sensing and step motion. Routes uses a separate live stream.") },
        { key: 4, name: qsTr("Blood oxygen (SpO₂)"), hint: qsTr("Collect oxygen measurements during sleep.") },
        { key: 13, name: qsTr("PPG sampler"), hint: qsTr("Collect optical pulse data for cardiovascular age analysis. This does not enable a score.") }
    ]
    function reset(values) {
        modes = values
        draft = {}
    }
    onPairedChanged: if (!paired) reset({})
    Connections {
        target: oura
        onFeaturesRead: {
            page.reset(modes)
            scroller.contentY = 0
        }
        onRingAddressChanged: page.reset({})
    }
    PageTitleBar {
        id: header
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        title: qsTr("Ring features")
    }
    SilicaFlickable {
        id: scroller
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        contentHeight: content.height + Theme.paddingLarge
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
                text: !page.paired ? qsTr("Pair a ring and leave demo mode to manage its sensors.")
                      : oura.busy ? oura.busyText
                      : !page.idle ? qsTr("Wait until the heart rate session ends.")
                      : qsTr("These switches control automatic recording on the ring. Additional sensors may shorten battery life. Changes take effect only when you apply them.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.paired && page.idle && text.length > 0
                text: oura.errorText || (page.loaded && !page.changes ? oura.infoText : "")
                wrapMode: Text.Wrap
                color: oura.errorText ? Chart.colors.bad : Chart.colors.good
                font.pixelSize: Theme.fontSizeSmall
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.changes ? qsTr("Discard changes") : qsTr("Read from ring")
                visible: page.paired
                enabled: page.idle
                onClicked: {
                    if (page.changes) page.draft = {}
                    else oura.configureFeatures({})
                }
            }
            Repeater {
                model: page.loaded ? page.items : []
                TextSwitch {
                    x: Theme.horizontalPageMargin
                    width: content.width - 2 * x
                    automaticCheck: false
                    readonly property int code: modelData.key
                    readonly property var original: page.modes[code]
                    readonly property bool edited: page.draft[code] !== undefined
                    checked: (edited ? page.draft[code] : original) === 1
                    enabled: page.paired && page.idle && Features.editable(original)
                             && !(code === 3 && !checked && !Features.editable(page.modes[11]))
                             && !(code === 11 && checked && !Features.editable(page.modes[3]))
                    text: modelData.name
                    description: !Features.editable(original) ? qsTr("Unavailable or busy")
                                 : (edited ? qsTr("Pending · ") : "") + modelData.hint
                    onClicked: page.draft = Features.toggle(page.modes, page.draft, code)
                }
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: page.loaded
                enabled: page.paired && page.idle && page.changes > 0
                text: page.changes ? qsTr("Apply changes (%1)").arg(page.changes) : qsTr("Apply changes")
                onClicked: {
                    oura.configureFeatures(page.draft)
                    scroller.contentY = 0
                }
            }
        }
        VerticalScrollDecorator {}
    }
}
