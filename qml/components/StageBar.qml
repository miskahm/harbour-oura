import QtQuick 2.6
import Sailfish.Silica 1.0

// Horizontal stacked bar for sleep stage percentages
// (deep / light / REM / wake). Values are percentages; the bar
// normalizes to their sum and hides itself when all are zero.
Item {
    id: root

    property real deep: 0
    property real light: 0
    property real rem: 0
    property real wake: 0
    property int barHeight: Theme.paddingMedium

    implicitHeight: barHeight + Theme.paddingSmall / 2

    // Fixed accent colors (readable in both ambiences)
    readonly property color deepColor: "#3F51B5"
    readonly property color lightColor: "#4FC3F7"
    readonly property color remColor: "#9575CD"
    readonly property color wakeColor: "#FFB74D"

    property real total: Math.max(deep + light + rem + wake, 0.0001)
    readonly property bool hasData: (deep + light + rem + wake) > 0

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.barHeight
        radius: height / 2
        color: Theme.rgba(Theme.highlightBackgroundColor, 0.2)
        visible: root.hasData
    }

    Rectangle {
        id: segDeep
        anchors.verticalCenter: parent.verticalCenter
        height: root.barHeight
        radius: height / 2
        color: root.deepColor
        visible: root.hasData && root.deep > 0
        width: root.hasData ? parent.width * root.deep / root.total : 0
    }

    Rectangle {
        id: segLight
        anchors.verticalCenter: parent.verticalCenter
        x: segDeep.x + segDeep.width
        height: root.barHeight
        radius: height / 2
        color: root.lightColor
        visible: root.hasData && root.light > 0
        width: root.hasData ? parent.width * root.light / root.total : 0
    }

    Rectangle {
        id: segRem
        anchors.verticalCenter: parent.verticalCenter
        x: segLight.x + segLight.width
        height: root.barHeight
        radius: height / 2
        color: root.remColor
        visible: root.hasData && root.rem > 0
        width: root.hasData ? parent.width * root.rem / root.total : 0
    }

    Rectangle {
        id: segWake
        anchors.verticalCenter: parent.verticalCenter
        x: segRem.x + segRem.width
        height: root.barHeight
        radius: height / 2
        color: root.wakeColor
        visible: root.hasData && root.wake > 0
        width: root.hasData ? parent.width * root.wake / root.total : 0
    }
}
