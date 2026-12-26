import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Format.js" as Format
import "../components/Chart.js" as Chart

// Compact home-screen cover. Safe with empty/partial summary data.
CoverBackground {
    id: root

    property var summary: Format.parseJson(oura.summaryJson)
    property var latestNight: (Format.arr(summary.nights).length > 0)
                              ? summary.nights[0] : null

    Column {
        anchors.fill: parent
        anchors.margins: Theme.paddingMedium
        spacing: Theme.paddingSmall

        Row {
            width: parent.width
            spacing: Theme.paddingSmall

            Label {
                text: qsTr("Oura")
                color: Chart.colors.ink
                font.pixelSize: Theme.fontSizeMedium
                font.bold: true
            }

            Label {
                visible: oura.demoMode
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("DEMO")
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeTiny
                font.bold: true
            }
        }

        // Busy state wins over everything else.
        Label {
            width: parent.width
            visible: oura.busy
            text: (oura.busyText.length > 0) ? oura.busyText : qsTr("Working\u2026")
            color: Theme.primaryColor
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
            elide: Text.ElideRight
        }

        Label {
            width: parent.width
            visible: !oura.busy && root.summaryEmpty
            text: qsTr("No data\nOpen app to sync")
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
            wrapMode: Text.Wrap
        }

        Column {
            width: parent.width
            visible: !oura.busy && !root.summaryEmpty

            Label {
                width: parent.width
                text: qsTr("Sleep score %1").arg(Format.scoreText(root.latestSleepScore))
                color: Theme.primaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                elide: Text.ElideRight
            }

            Label {
                width: parent.width
                visible: Format.isNum(root.hrvLatest) || Format.isNum(root.rhrLatest)
                text: {
                    var parts = [];
                    if (Format.isNum(root.hrvLatest)) {
                        parts.push("HRV " + Format.fmtInt(root.hrvLatest) + " ms");
                    }
                    if (Format.isNum(root.rhrLatest)) {
                        parts.push("RHR " + Format.fmtInt(root.rhrLatest));
                    }
                    return parts.join("  \u00b7  ");
                }
                color: Theme.primaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                elide: Text.ElideRight
            }

            Label {
                width: parent.width
                visible: root.digest.length > 0
                text: root.digest
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeTiny
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }
    }

    // --- derived values ----------------------------------------------------

    property bool summaryEmpty: {
        var s = root.summary;
        if (!Format.isObj(s)) {
            return true;
        }
        return Format.arr(s.nights).length === 0 && s.digest === undefined;
    }

    property var latestSleepScore: (root.latestNight && Format.isObj(root.latestNight.sleep_score))
                                   ? root.latestNight.sleep_score : null

    property var hrvLatest: (Format.isObj(summary.vitals) && Format.isObj(summary.vitals.hrv))
                            ? summary.vitals.hrv.latest : null
    property var rhrLatest: (Format.isObj(summary.vitals) && Format.isObj(summary.vitals.rhr))
                            ? summary.vitals.rhr.latest : null
    property string digest: (typeof summary.digest === "string") ? summary.digest : ""
}
