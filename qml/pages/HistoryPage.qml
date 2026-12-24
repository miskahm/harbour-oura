import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Format.js" as Format

// Sleep history: nights list (newest first) + selected-night detail +
// hourly HR bars. Plain Flickable + Column: Repeater models change when
// the summary refreshes, so no scroll decorator here (crash workaround).
Page {
    id: page

    // --- data ---------------------------------------------------------------

    property var summary: Format.parseJson(oura.summaryJson)
    property var nights: Format.arr(summary.nights)

    property var hourly: Format.parseJson(oura.hourlyHrJson)
    property var hours: Format.arr(hourly.hours)
    // Show the most recent 24 entries only.
    property var recentHours: hours.length > 24 ? hours.slice(hours.length - 24) : hours
    property var hourScaleData: Format.hourScale(hours)

    property int selectedIndex: 0
    property int clampedIndex: Math.min(selectedIndex, Math.max(nights.length - 1, 0))
    property var selectedNight: (nights.length > 0) ? nights[clampedIndex] : null

    onNightsChanged: {
        // Keep the selection valid when the summary changes.
        if (nights.length === 0) {
            page.selectedIndex = 0;
        } else if (page.selectedIndex >= nights.length) {
            page.selectedIndex = nights.length - 1;
        }
    }

    // --- UI -----------------------------------------------------------------

    PageHeader {
        id: header
        title: qsTr("History")
    }

    Flickable {

        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        clip: true
        contentHeight: content.height + Theme.paddingLarge * 2
        contentWidth: width

        Column {
            id: content
            x: Theme.horizontalPageMargin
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

            // Empty state ----------------------------------------------------

            Label {
                width: parent.width
                visible: page.nights.length === 0 && !oura.busy
                text: qsTr("No sleep nights yet.\nSync your ring or enable demo mode in Settings.")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }

            // Nights list ------------------------------------------------------

            SectionTitle {
                visible: page.nights.length > 0
                text: qsTr("Nights")
            }

            Repeater {
                model: page.nights

                Item {
                    width: parent.width
                    height: nightRow.height + Theme.paddingSmall * 2

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.paddingSmall / 2
                        color: index === page.selectedIndex
                               ? Theme.rgba(Theme.highlightColor, 0.15)
                               : Theme.rgba(Theme.highlightBackgroundColor, 0.08)
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: page.selectedIndex = index
                    }

                    Column {
                        id: nightRow
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: Theme.paddingSmall / 2

                        Row {
                            width: parent.width
                            spacing: Theme.paddingMedium

                            Column {
                                width: parent.width * 0.55
                                spacing: 0

                                Label {
                                    width: parent.width
                                    text: modelData.date || modelData.ymd || ""
                                    color: index === page.selectedIndex
                                           ? Theme.highlightColor : Theme.primaryColor
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: index === page.selectedIndex
                                    elide: Text.ElideRight
                                }

                                Label {
                                    width: parent.width
                                    visible: modelData.start !== undefined && modelData.end !== undefined
                                    text: (modelData.start || "") + " \u2013 " + (modelData.end || "")
                                    color: Theme.secondaryColor
                                    font.pixelSize: Theme.fontSizeTiny
                                    elide: Text.ElideRight
                                }
                            }

                            Column {
                                width: parent.width * 0.45 - parent.spacing
                                spacing: 0

                                Label {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignRight
                                    text: Format.scoreText(modelData.sleep_score)
                                    color: Theme.highlightColor
                                    font.pixelSize: Theme.fontSizeMedium
                                    font.bold: true
                                }

                                Label {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignRight
                                    visible: Format.isNum(modelData.in_bed_h)
                                    text: Format.fmtDurationHours(modelData.in_bed_h)
                                    color: Theme.secondaryColor
                                    font.pixelSize: Theme.fontSizeTiny
                                }
                            }
                        }

                        StageBar {
                            width: parent.width
                            barHeight: Theme.paddingSmall
                            deep: Format.isNum(modelData.deep_pct) ? modelData.deep_pct : 0
                            light: Format.isNum(modelData.light_pct) ? modelData.light_pct : 0
                            rem: Format.isNum(modelData.rem_pct) ? modelData.rem_pct : 0
                            wake: Format.isNum(modelData.wake_pct) ? modelData.wake_pct : 0
                        }
                    }
                }
            }

            // Selected night detail ---------------------------------------------

            Rectangle {
                width: parent.width
                height: nightDetailCol.height + 2 * Theme.paddingLarge
                visible: page.selectedNight !== null
                radius: Theme.paddingSmall
                color: Theme.rgba(Theme.highlightBackgroundColor, 0.12)

                Column {
                    id: nightDetailCol
                    x: Theme.paddingLarge
                    y: Theme.paddingLarge
                    width: parent.width - 2 * Theme.paddingLarge
                    spacing: Theme.paddingSmall

                    SectionTitle {
                        text: {
                            var n = page.selectedNight;
                            if (!n) {
                                return "";
                            }
                            var d = n.date || n.ymd || "";
                            if (n.start && n.end) {
                                d += "  \u00b7  " + n.start + " \u2013 " + n.end;
                            }
                            return d;
                        }
                    }

                    Row {
                        spacing: Theme.paddingLarge

                        Column {
                            spacing: 0

                            Label {
                                text: Format.scoreText(page.selectedNight ? page.selectedNight.sleep_score : null)
                                color: Theme.highlightColor
                                font.pixelSize: Theme.fontSizeHuge
                                font.bold: true
                            }

                            Label {
                                text: qsTr("sleep score")
                                color: Theme.rgba(Theme.highlightColor, 0.75)
                                font.pixelSize: Theme.fontSizeExtraSmall
                            }
                        }

                        Column {
                            spacing: Theme.paddingSmall / 2
                            anchors.verticalCenter: parent.verticalCenter

                            Label {
                                text: {
                                    var n = page.selectedNight;
                                    if (n && Format.isNum(n.in_bed_h)) {
                                        return Format.fmtDurationHours(n.in_bed_h);
                                    }
                                    return "\u2014";
                                }
                                color: Theme.primaryColor
                                font.pixelSize: Theme.fontSizeLarge
                            }

                            Label {
                                text: qsTr("in bed")
                                color: Theme.rgba(Theme.highlightColor, 0.75)
                                font.pixelSize: Theme.fontSizeExtraSmall
                            }
                        }
                    }

                    StageBar {
                        width: parent.width
                        deep: page.selectedNight && Format.isNum(page.selectedNight.deep_pct) ? page.selectedNight.deep_pct : 0
                        light: page.selectedNight && Format.isNum(page.selectedNight.light_pct) ? page.selectedNight.light_pct : 0
                        rem: page.selectedNight && Format.isNum(page.selectedNight.rem_pct) ? page.selectedNight.rem_pct : 0
                        wake: page.selectedNight && Format.isNum(page.selectedNight.wake_pct) ? page.selectedNight.wake_pct : 0
                    }

                    Row {
                        width: parent.width
                        spacing: Theme.paddingMedium

                        Label {
                            width: (parent.width - parent.spacing * 3) / 4
                            text: {
                                var n = page.selectedNight;
                                return (n && Format.isNum(n.deep_pct)) ? Format.fmt(n.deep_pct, 0) + "% deep" : "\u2014";
                            }
                            color: "#3F51B5"
                            font.pixelSize: Theme.fontSizeTiny
                        }

                        Label {
                            width: (parent.width - parent.spacing * 3) / 4
                            text: {
                                var n = page.selectedNight;
                                return (n && Format.isNum(n.light_pct)) ? Format.fmt(n.light_pct, 0) + "% light" : "\u2014";
                            }
                            color: "#4FC3F7"
                            font.pixelSize: Theme.fontSizeTiny
                        }

                        Label {
                            width: (parent.width - parent.spacing * 3) / 4
                            text: {
                                var n = page.selectedNight;
                                return (n && Format.isNum(n.rem_pct)) ? Format.fmt(n.rem_pct, 0) + "% REM" : "\u2014";
                            }
                            color: "#9575CD"
                            font.pixelSize: Theme.fontSizeTiny
                        }

                        Label {
                            width: (parent.width - parent.spacing * 3) / 4
                            text: {
                                var n = page.selectedNight;
                                return (n && Format.isNum(n.wake_pct)) ? Format.fmt(n.wake_pct, 0) + "% awake" : "\u2014";
                            }
                            color: "#FFB74D"
                            font.pixelSize: Theme.fontSizeTiny
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: Theme.paddingSmall / 2

                        Label {
                            width: parent.width
                            text: {
                                var n = page.selectedNight;
                                if (!n) {
                                    return "";
                                }
                                var parts = [];
                                if (Format.isNum(n.hrv_ms)) {
                                    parts.push(qsTr("HRV %1 ms").arg(Format.fmtInt(n.hrv_ms)));
                                }
                                if (Format.isNum(n.rhr)) {
                                    parts.push(qsTr("RHR %1").arg(Format.fmtInt(n.rhr)));
                                }
                                if (Format.isNum(n.skin_temp)) {
                                    parts.push(qsTr("Temp %1 \u00b0C").arg(Format.fmtSigned(n.skin_temp, 2)));
                                }
                                if (Format.isNum(n.spo2_mean)) {
                                    parts.push(qsTr("SpO2 %1%").arg(Format.fmt(n.spo2_mean, 0)));
                                }
                                if (Format.isNum(n.efficiency)) {
                                    parts.push(qsTr("Efficiency %1%").arg(Format.fmt(n.efficiency, 0)));
                                }
                                return parts.join("  \u00b7  ");
                            }
                            color: Theme.secondaryColor
                            font.pixelSize: Theme.fontSizeExtraSmall
                            wrapMode: Text.Wrap
                        }

                        Label {
                            width: parent.width
                            visible: page.selectedNight && page.selectedNight.staging_source !== undefined
                            text: {
                                var n = page.selectedNight;
                                if (!n || !n.staging_source) {
                                    return "";
                                }
                                return qsTr("Staging: %1").arg(n.staging_source);
                            }
                            color: Theme.rgba(Theme.highlightColor, 0.6)
                            font.pixelSize: Theme.fontSizeTiny
                        }
                    }
                }
            }

            // Hourly HR -----------------------------------------------------------

            SectionTitle {
                visible: page.hours.length > 0
                text: qsTr("Hourly heart rate")
            }

            Label {
                width: parent.width
                visible: page.hours.length > 0
                text: {
                    var parts = [];
                    if (Format.isObj(page.hourly.latest) && Format.isNum(page.hourly.latest.bpm)) {
                        parts.push(qsTr("Now %1 bpm").arg(Format.fmtInt(page.hourly.latest.bpm)));
                    }
                    parts.push(qsTr("last %1 hours").arg(page.recentHours.length));
                    return parts.join("  \u00b7  ");
                }
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                wrapMode: Text.Wrap
            }

            Repeater {
                model: page.recentHours

                Item {
                    width: parent.width
                    height: Theme.fontSizeMedium * 1.6
                    visible: Format.isObj(modelData)

                    Label {
                        id: hourTimeLabel
                        width: Theme.fontSizeMedium * 3
                        anchors {
                            left: parent.left
                            verticalCenter: parent.verticalCenter
                        }
                        text: Format.hourLabel(modelData)
                        color: Theme.rgba(Theme.highlightColor, 0.75)
                        font.pixelSize: Theme.fontSizeTiny
                    }

                    Item {
                        id: barArea
                        anchors {
                            left: hourTimeLabel.right
                            right: parent.right
                            rightMargin: Theme.fontSizeMedium * 3.2
                            verticalCenter: parent.verticalCenter
                        }
                        height: Theme.paddingSmall * 2

                        // track
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 2
                            color: Theme.rgba(Theme.highlightBackgroundColor, 0.25)
                        }

                        // low-high range
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            height: Theme.paddingSmall
                            radius: height / 2
                            color: Theme.rgba(Theme.highlightColor, 0.45)
                            x: {
                                var s = page.hourScaleData;
                                if (!Format.isNum(modelData.low) || !Format.isNum(modelData.high)) {
                                    return 0;
                                }
                                return parent.width * (modelData.low - s.min) / (s.max - s.min);
                            }
                            width: {
                                var s = page.hourScaleData;
                                if (!Format.isNum(modelData.low) || !Format.isNum(modelData.high)) {
                                    return 0;
                                }
                                var w = parent.width * (modelData.high - modelData.low) / (s.max - s.min);
                                return Math.max(w, 3);
                            }
                        }

                        // median tick
                        Rectangle {
                            visible: Format.isNum(modelData.median)
                            anchors.verticalCenter: parent.verticalCenter
                            width: 2
                            height: Theme.paddingSmall * 1.6
                            color: Theme.highlightColor
                            x: {
                                var s = page.hourScaleData;
                                if (!Format.isNum(modelData.median)) {
                                    return 0;
                                }
                                return parent.width * (modelData.median - s.min) / (s.max - s.min) - 1;
                            }
                        }
                    }

                    Label {
                        anchors {
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        width: Theme.fontSizeMedium * 3
                        horizontalAlignment: Text.AlignRight
                        text: {
                            if (!Format.isNum(modelData.median)) {
                                return "\u2014";
                            }
                            return Format.fmtInt(modelData.median);
                        }
                        color: Theme.primaryColor
                        font.pixelSize: Theme.fontSizeTiny
                    }
                }
            }

            // Bottom padding
            Item {
                width: parent.width
                height: Theme.paddingSmall
            }
        }
    }
}
