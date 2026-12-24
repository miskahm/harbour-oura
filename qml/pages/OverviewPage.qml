import QtQuick 2.6
import Sailfish.Silica 1.0
import "../components"
import "../components/Format.js" as Format

// Main dashboard: latest night, vitals, activity, symptoms.
// Plain Flickable + Column (scroll-decorator-free per Silica traps).
Page {
    id: page

    // --- data ---------------------------------------------------------------

    property var summary: Format.parseJson(oura.summaryJson)
    property var nights: Format.arr(summary.nights)
    property var latestNight: (nights.length > 0) ? nights[0] : null
    property var vitals: Format.obj(summary.vitals)
    property var hrVitals: Format.obj(vitals.hrv)
    property var rhrVitals: Format.obj(vitals.rhr)
    property var hrLatest: Format.isObj(vitals.hr) ? vitals.hr : null
    property var sleepDebt: Format.isObj(summary.sleep_debt) ? summary.sleep_debt : null
    property var symptoms: Format.isObj(summary.symptoms) ? summary.symptoms : null
    property var fitness: Format.obj(summary.fitness)
    property var device: Format.obj(summary.device)

    property var activityKey: Format.latestActivityKey(summary.activity_daily)
    property var activity: Format.isObj(summary.activity_daily) ? summary.activity_daily[activityKey] : null

    property bool hasData: nights.length > 0 || summary.digest !== undefined

    property string symptomStatus: (page.symptoms && page.symptoms.status)
                                   ? String(page.symptoms.status) : ""
    property color symptomColor: symptomStatus === "NO_SIGNS" ? "#66BB6A"
                                 : symptomStatus === "MINOR_SIGNS" ? "#FFB74D"
                                 : symptomStatus.length > 0 ? "#E57373"
                                 : Theme.secondaryColor

    // --- UI -----------------------------------------------------------------

    PageHeader {
        id: header
        title: qsTr("Oura")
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
                visible: oura.demoMode
                text: qsTr("Demo data")
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeExtraSmall
                font.bold: true
            }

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

            // Empty state ------------------------------------------------------

            Column {
                width: parent.width
                visible: !page.hasData && !oura.busy
                spacing: Theme.paddingMedium

                Label {
                    width: parent.width
                    text: qsTr("No data yet")
                    color: Theme.primaryColor
                    font.pixelSize: Theme.fontSizeExtraLarge
                }

                Label {
                    width: parent.width
                    text: qsTr("Pair your ring and sync to see sleep, HRV and activity here. \u201cEnable demo mode\u201d in Settings shows sample data instead.")
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                }

                Row {
                    spacing: Theme.paddingLarge

                    Button {
                        text: qsTr("Pair your ring")
                        onClicked: pageStack.push(Qt.resolvedUrl("RingPage.qml"))
                    }

                    Button {
                        text: qsTr("Open Settings")
                        onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
                    }
                }
            }

            // Sleep score card --------------------------------------------------

            Column {
                width: parent.width
                visible: page.hasData
                spacing: Theme.paddingSmall

                SectionTitle {
                    text: {
                        var n = page.latestNight;
                        if (n && n.date) {
                            return qsTr("Last night \u00b7 %1").arg(n.date);
                        }
                        return qsTr("Sleep");
                    }
                }

                Rectangle {
                    width: parent.width
                    height: scoreCardCol.height + 2 * Theme.paddingLarge
                    radius: Theme.paddingSmall
                    color: Theme.rgba(Theme.highlightBackgroundColor, 0.12)

                    Column {
                        id: scoreCardCol
                        x: Theme.paddingLarge
                        y: Theme.paddingLarge
                        width: parent.width - 2 * Theme.paddingLarge
                        spacing: Theme.paddingSmall / 2

                        Row {
                            spacing: Theme.paddingLarge

                            Column {
                                spacing: 0

                                Label {
                                    text: {
                                        var n = page.latestNight;
                                        if (n && Format.isObj(n.sleep_score) && Format.isNum(n.sleep_score.score)) {
                                            return String(Math.round(n.sleep_score.score));
                                        }
                                        return "\u2014";
                                    }
                                    color: Theme.highlightColor
                                    font.pixelSize: Theme.fontSizeHuge
                                    font.bold: true
                                }

                                Label {
                                    text: qsTr("sleep score / 100")
                                    color: Theme.rgba(Theme.highlightColor, 0.75)
                                    font.pixelSize: Theme.fontSizeExtraSmall
                                }
                            }

                            Column {
                                spacing: Theme.paddingSmall / 2
                                anchors.verticalCenter: parent.verticalCenter

                                Label {
                                    text: {
                                        var n = page.latestNight;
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

                            Column {
                                spacing: Theme.paddingSmall / 2
                                anchors.verticalCenter: parent.verticalCenter

                                Label {
                                    text: {
                                        var n = page.latestNight;
                                        if (n && Format.isNum(n.efficiency)) {
                                            return Format.fmt(n.efficiency, 0) + "%";
                                        }
                                        return "\u2014";
                                    }
                                    color: Theme.primaryColor
                                    font.pixelSize: Theme.fontSizeLarge
                                }

                                Label {
                                    text: qsTr("efficiency")
                                    color: Theme.rgba(Theme.highlightColor, 0.75)
                                    font.pixelSize: Theme.fontSizeExtraSmall
                                }
                            }
                        }

                        StageBar {
                            width: parent.width
                            deep: page.latestNight && Format.isNum(page.latestNight.deep_pct) ? page.latestNight.deep_pct : 0
                            light: page.latestNight && Format.isNum(page.latestNight.light_pct) ? page.latestNight.light_pct : 0
                            rem: page.latestNight && Format.isNum(page.latestNight.rem_pct) ? page.latestNight.rem_pct : 0
                            wake: page.latestNight && Format.isNum(page.latestNight.wake_pct) ? page.latestNight.wake_pct : 0
                        }

                        Row {
                            width: parent.width
                            spacing: Theme.paddingMedium

                            Repeater {
                                model: [
                                    { label: qsTr("Deep"), color: "#3F51B5" },
                                    { label: qsTr("Light"), color: "#4FC3F7" },
                                    { label: qsTr("REM"), color: "#9575CD" },
                                    { label: qsTr("Awake"), color: "#FFB74D" }
                                ]

                                Row {
                                    spacing: Theme.paddingSmall / 2

                                    Rectangle {
                                        width: Theme.fontSizeExtraSmall
                                        height: width
                                        radius: width / 2
                                        color: modelData.color
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Label {
                                        text: modelData.label
                                        color: Theme.rgba(Theme.highlightColor, 0.75)
                                        font.pixelSize: Theme.fontSizeTiny
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Vitals ------------------------------------------------------------

            SectionTitle {
                visible: page.hasData
                text: qsTr("Vitals")
            }

            Column {
                width: parent.width
                visible: page.hasData
                spacing: Theme.paddingMedium

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    StatTile {
                        width: (parent.width - parent.spacing) / 2
                        height: Theme.itemSizeMedium
                        label: qsTr("HRV")
                        value: Format.fmtInt(page.hrVitals.latest)
                        unit: qsTr("ms")
                        sublabel: {
                            var d = page.hrVitals.delta_pct;
                            if (Format.isNum(d)) {
                                return qsTr("%1 vs baseline %2 ms").arg(Format.fmtSigned(d, 0, "%")).arg(Format.fmtInt(page.hrVitals.baseline));
                            }
                            return "";
                        }
                    }

                    StatTile {
                        width: (parent.width - parent.spacing) / 2
                        height: Theme.itemSizeMedium
                        label: qsTr("Resting HR")
                        value: Format.fmtInt(page.rhrVitals.latest)
                        unit: qsTr("bpm")
                        sublabel: {
                            var d = page.rhrVitals.delta_pct;
                            if (Format.isNum(d)) {
                                return qsTr("%1 vs baseline %2 bpm").arg(Format.fmtSigned(d, 0, "%")).arg(Format.fmtInt(page.rhrVitals.baseline));
                            }
                            return "";
                        }
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    StatTile {
                        width: (parent.width - parent.spacing) / 2
                        height: Theme.itemSizeMedium
                        label: qsTr("Skin temp")
                        value: {
                            var n = page.latestNight;
                            if (n && Format.isNum(n.skin_temp)) {
                                return Format.fmtSigned(n.skin_temp, 2, "");
                            }
                            return "\u2014";
                        }
                        unit: qsTr("\u00b0C")
                        sublabel: qsTr("deviation, last night")
                    }

                    StatTile {
                        width: (parent.width - parent.spacing) / 2
                        height: Theme.itemSizeMedium
                        label: qsTr("SpO\u2082")
                        value: {
                            var n = page.latestNight;
                            if (n && Format.isNum(n.spo2_mean)) {
                                return Format.fmt(n.spo2_mean, 0);
                            }
                            return "\u2014";
                        }
                        unit: qsTr("%")
                        sublabel: qsTr("mean, last night")
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    StatTile {
                        width: (parent.width - parent.spacing) / 2
                        height: Theme.itemSizeMedium
                        label: qsTr("Latest HR")
                        value: page.hrLatest ? Format.fmtInt(page.hrLatest.latest) : "\u2014"
                        unit: qsTr("bpm")
                        sublabel: (page.hrLatest && page.hrLatest.hm) ? page.hrLatest.hm : ""
                    }

                    StatTile {
                        width: (parent.width - parent.spacing) / 2
                        height: Theme.itemSizeMedium
                        label: qsTr("Sleep debt")
                        value: {
                            var sd = page.sleepDebt;
                            if (sd && Format.isNum(sd.debt_min)) {
                                return Format.fmtDurationMinutes(sd.debt_min);
                            }
                            return "\u2014";
                        }
                        sublabel: {
                            var sd = page.sleepDebt;
                            if (sd) {
                                return Format.debtStateText(sd.state, sd.debt_min);
                            }
                            return "";
                        }
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    StatTile {
                        width: (parent.width - parent.spacing) / 2
                        height: Theme.itemSizeMedium
                        label: qsTr("Steps")
                        value: page.activity ? Format.fmtInt(page.activity.steps) : "\u2014"
                        sublabel: page.activityKey
                    }

                    StatTile {
                        width: (parent.width - parent.spacing) / 2
                        height: Theme.itemSizeMedium
                        label: qsTr("Active energy")
                        value: page.activity ? Format.fmtInt(page.activity.active_kcal) : "\u2014"
                        unit: qsTr("kcal")
                        sublabel: page.activityKey
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    StatTile {
                        width: (parent.width - parent.spacing) / 2
                        height: Theme.itemSizeMedium
                        label: qsTr("VO\u2082max")
                        value: Format.fmt(page.fitness.vo2max, 1)
                        unit: qsTr("ml/kg/min")
                        sublabel: ""
                    }
                }
            }

            // Symptom radar ------------------------------------------------------

            Rectangle {
                width: parent.width
                height: symptomCardCol.height + 2 * Theme.paddingLarge
                visible: page.symptoms && page.symptoms.available
                radius: Theme.paddingSmall
                color: Theme.rgba(Theme.highlightBackgroundColor, 0.12)

                Column {
                    id: symptomCardCol
                    x: Theme.paddingLarge
                    y: Theme.paddingLarge
                    width: parent.width - 2 * Theme.paddingLarge
                    spacing: Theme.paddingSmall / 2

                    Row {
                        spacing: Theme.paddingSmall / 2

                        Rectangle {
                            width: Theme.paddingMedium
                            height: width
                            radius: width / 2
                            color: page.symptomColor
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Label {
                            text: qsTr("Symptom radar")
                            color: Theme.rgba(Theme.highlightColor, 0.75)
                            font.pixelSize: Theme.fontSizeExtraSmall
                            font.bold: true
                        }
                    }

                    Label {
                        width: parent.width
                        text: Format.symptomStatusText(page.symptoms ? page.symptoms.status : null)
                        color: Theme.primaryColor
                        font.pixelSize: Theme.fontSizeMedium
                        wrapMode: Text.Wrap
                    }

                    Label {
                        width: parent.width
                        visible: page.symptoms && Format.isObj(page.symptoms.biomarkers) && page.symptoms.biomarkers.length > 0
                        text: {
                            var labels = [];
                            if (!page.symptoms) {
                                return "";
                            }
                            var bm = Format.arr(page.symptoms.biomarkers);
                            for (var i = 0; i < bm.length; i++) {
                                if (bm[i] && bm[i].label) {
                                    labels.push(String(bm[i].label));
                                }
                            }
                            return labels.join(", ");
                        }
                        color: Theme.secondaryColor
                        font.pixelSize: Theme.fontSizeExtraSmall
                        wrapMode: Text.Wrap
                    }
                }
            }

            // Device line ---------------------------------------------------------

            Label {
                width: parent.width
                visible: page.hasData && page.device.serial !== undefined
                text: {
                    var parts = [];
                    if (page.device.serial) {
                        parts.push(page.device.serial);
                    }
                    if (page.device.firmware) {
                        parts.push("fw " + page.device.firmware);
                    }
                    if (page.device.nights !== undefined) {
                        parts.push(page.device.nights + " nights");
                    }
                    return parts.join("  \u00b7  ");
                }
                color: Theme.rgba(Theme.highlightColor, 0.6)
                font.pixelSize: Theme.fontSizeTiny
                elide: Text.ElideRight
            }

            // Navigation ------------------------------------------------------------

            Separator {
                width: parent.width
                visible: page.hasData
                color: Theme.rgba(Theme.highlightColor, 0.2)
            }

            Row {
                width: parent.width
                spacing: Theme.paddingLarge

                Button {
                    text: qsTr("Sync now")
                    enabled: !oura.busy && oura.ringAddress.length > 0 && oura.hasKey
                    onClicked: oura.syncNow()
                }

                Button {
                    text: qsTr("History")
                    enabled: !oura.busy
                    onClicked: pageStack.push(Qt.resolvedUrl("HistoryPage.qml"))
                }
            }

            Row {
                width: parent.width
                spacing: Theme.paddingLarge

                Button {
                    text: qsTr("Ring")
                    onClicked: pageStack.push(Qt.resolvedUrl("RingPage.qml"))
                }

                Button {
                    text: qsTr("Settings")
                    onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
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
