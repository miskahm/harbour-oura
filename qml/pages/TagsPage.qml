import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Chart.js" as Chart
import "../components/Format.js" as Format
import "../components/Trends.js" as Trends

Page {
    id: page
    backgroundColor: Chart.colors.bg
    property string dateKey: {
        if (oura.demoMode) {
            var s = Format.parseJson(oura.summaryJson);
            var last = Trends.calendar(Format.arr(s.nights), s.activity_daily).last;
            if (last !== null) return Trends.dateLabel(last);
        }
        return Qt.formatDate(new Date(), "yyyy-MM-dd");
    }
    property var tags: oura.tags[dateKey] || []
    property string notice
    onDateKeyChanged: notice = ""

    function change(text, add) {
        if (oura.changeTag(dateKey, text, add)) {
            notice = "";
            if (add) {
                entry.text = "";
                entry.focus = false;
            }
        } else {
            notice = oura.errorText || qsTr("Choose a different tag for this day.");
        }
    }

    SilicaFlickable {
        id: scroller
        anchors.fill: parent
        contentHeight: content.height + Theme.paddingLarge
        Column {
            id: content
            width: parent.width
            spacing: Theme.paddingMedium
            PageHeader { title: qsTr("Tags") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                text: oura.demoMode ? qsTr("Demo tags disappear when the app closes.")
                                    : qsTr("Tags stay on this phone. Sleep charts use the wake date.")
                wrapMode: Text.Wrap
                color: Chart.colors.muted
                font.pixelSize: Theme.fontSizeSmall
            }
            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                NavButton {
                    objectName: "earlierTagDay"
                    onClicked: page.dateKey = Trends.dateLabel(Trends.dayNumber(page.dateKey) - 1)
                }
                BackgroundItem {
                    height: Theme.itemSizeExtraSmall
                    width: parent.width - 2 * Theme.itemSizeExtraSmall
                    Label {
                        anchors.centerIn: parent
                        text: page.dateKey
                        color: Theme.highlightColor
                    }
                    onClicked: {
                        var parts = page.dateKey.split("-");
                        var dialog = pageStack.push("Sailfish.Silica.DatePickerDialog", {
                            date: new Date(+parts[0], +parts[1] - 1, +parts[2], 12)
                        });
                        dialog.accepted.connect(function() {
                            page.dateKey = Qt.formatDate(dialog.date, "yyyy-MM-dd");
                        });
                    }
                }
                NavButton {
                    glyph: "›"
                    onClicked: page.dateKey = Trends.dateLabel(Trends.dayNumber(page.dateKey) + 1)
                }
            }
            Row {
                width: parent.width
                TextField {
                    id: entry
                    objectName: "tagEntry"
                    width: parent.width - addButton.width - Theme.horizontalPageMargin
                    placeholderText: qsTr("New tag")
                    label: qsTr("New tag")
                    maximumLength: 64
                    inputMethodHints: Qt.ImhNoPredictiveText
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: if (addButton.enabled) page.change(text, true)
                }
                Button {
                    id: addButton
                    objectName: "addTag"
                    width: parent.width * 0.3
                    text: qsTr("Add")
                    enabled: entry.text.trim().length > 0
                    onClicked: page.change(entry.text, true)
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                visible: page.notice.length > 0
                text: page.notice
                wrapMode: Text.Wrap
                color: Chart.colors.bad
                font.pixelSize: Theme.fontSizeSmall
            }
            Repeater {
                model: page.tags
                Row {
                    x: Theme.horizontalPageMargin
                    width: content.width - 2*x
                    Label {
                        width: parent.width - remove.width
                        anchors.verticalCenter: parent.verticalCenter
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: modelData
                        color: Chart.colors.ink
                    }
                    IconButton {
                        id: remove
                        objectName: "removeTag"
                        icon.source: "image://theme/icon-m-clear"
                        onClicked: page.change(modelData, false)
                    }
                }
            }
            SectionHeader { text: qsTr("Quick add") }
            Flow {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                spacing: Theme.paddingSmall
                Repeater {
                    model: [qsTr("Coffee"), qsTr("Late meal"), qsTr("Travel"), qsTr("Exercise"), qsTr("Nap"), qsTr("Alcohol")]
                    Button {
                        width: (content.width - 2 * Theme.horizontalPageMargin - Theme.paddingSmall) / 2
                        text: modelData
                        enabled: page.tags.indexOf(modelData) < 0
                        onClicked: page.change(modelData, true)
                    }
                }
            }
            SectionHeader { text: qsTr("Tagged days") }
            Repeater {
                model: Object.keys(oura.tags).sort().reverse()
                BackgroundItem {
                    width: content.width
                    height: Math.max(Theme.itemSizeMedium, tagLine.implicitHeight + 2 * Theme.paddingMedium)
                    Label {
                        id: tagLine
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2*x
                        anchors.verticalCenter: parent.verticalCenter
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: modelData + "   " + (oura.tags[modelData] || []).join(" · ")
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    onClicked: {
                        page.dateKey = modelData;
                        scroller.contentY = 0;
                    }
                }
            }
        }
        VerticalScrollDecorator {}
    }
}
