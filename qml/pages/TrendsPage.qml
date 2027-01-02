import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Format.js" as Format
import "../components/Chart.js" as Chart

Page {
    id: page
    readonly property alias chart: trends
    readonly property alias selector: picker
    backgroundColor: Chart.colors.bg
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: content.height + Theme.paddingLarge
        Column {
            id: content
            width: page.width
            spacing: Theme.paddingMedium
            PageHeader { title: qsTr("Trends") }
            ComboBox {
                id: picker
                objectName: "metricPicker"
                width: parent.width
                label: qsTr("Metric")
                menu: ContextMenu {
                    Repeater {
                        model: trends.catalog
                        MenuItem { text: modelData.title }
                    }
                }
            }
            HealthTrends {
                id: trends
                objectName: "metricTrend"
                x: Theme.horizontalPageMargin
                width: page.width - 2 * x
                goal: oura.stepGoal
                detailed: true
                metricKey: catalog[picker.currentIndex] ? catalog[picker.currentIndex].key : "sleep"
                summary: Format.parseJson(oura.summaryJson)
            }
        }
        VerticalScrollDecorator {}
    }
}
