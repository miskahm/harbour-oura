import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components/Chart.js" as Chart

Page {
    id: page
    backgroundColor: Chart.colors.bg
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: content.height
        Column {
            id: content
            width: parent.width
            PageHeader { title: qsTr("Oura") }
            Repeater {
                model: [
                    { title: qsTr("Trends"), target: "TrendsPage.qml" },
                    { title: qsTr("Tags"), target: "TagsPage.qml" },
                    { title: qsTr("History"), target: "HistoryPage.qml" },
                    { title: qsTr("My ring"), target: "RingPage.qml" },
                    { title: qsTr("Routes"), target: "SyncPage.qml" },
                    { title: qsTr("Settings"), target: "SettingsPage.qml" }
                ]
                BackgroundItem {
                    width: content.width
                    Label {
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.title
                        color: parent.highlighted ? Theme.highlightColor : Chart.colors.ink
                    }
                    onClicked: pageStack.push(Qt.resolvedUrl(modelData.target),
                                              modelData.target === "SyncPage.qml" ? { ring: true } : {})
                }
            }
            TextSwitch {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                text: qsTr("Rest Mode")
                description: qsTr("Pause step goals. Keep recording activity.")
                checked: oura.restMode
                onClicked: oura.setRestMode(!oura.restMode)
            }
        }
        VerticalScrollDecorator {}
    }
}
