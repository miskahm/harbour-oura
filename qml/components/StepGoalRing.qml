import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart
import "Format.js" as Format

Item {
    id: ring
    property var steps: null
    property bool paused: false
    property int goal: 10000
    readonly property bool recorded: Format.isNum(steps) && steps >= 0
    readonly property real progress: !paused && recorded && goal > 0 ? Math.min(1, steps / goal) : 0
    readonly property real remaining: recorded && !paused ? Math.max(0, goal - steps) : 0

    height: width
    onProgressChanged: arc.requestPaint()
    onVisibleChanged: if (visible) arc.requestPaint()

    Canvas {
        id: arc
        anchors.fill: parent
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            if (width < 4) return
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var center = width / 2
            ctx.lineWidth = width * 0.055
            ctx.lineCap = "round"
            var radius = center - ctx.lineWidth / 2 - 1
            var start = -Math.PI / 2
            ctx.beginPath()
            ctx.arc(center, center, radius, 0, 2 * Math.PI, false)
            ctx.strokeStyle = Chart.colors.rule
            ctx.stroke()
            if (ring.progress > 0) {
                ctx.beginPath()
                ctx.arc(center, center, radius, start, start + 2 * Math.PI * ring.progress, false)
                ctx.strokeStyle = Chart.colors.good
                ctx.stroke()
            }
        }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width * 0.74
        spacing: ring.width * 0.01

        Label {
            width: parent.width
            text: qsTr("Steps")
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 1.4
            font.pixelSize: ring.width * 0.077
            color: Chart.colors.muted
            horizontalAlignment: Text.AlignHCenter
        }
        Label {
            width: parent.width
            text: ring.recorded ? Format.fmtCount(ring.steps) : "\u2014"
            font.pixelSize: ring.width * 0.18
            font.bold: true
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: ring.width * 0.09
            color: Chart.colors.ink
            horizontalAlignment: Text.AlignHCenter
        }
        Label {
            width: parent.width
            text: ring.paused ? qsTr("Rest Mode") : qsTr("Goal %1").arg(Format.fmtCount(ring.goal))
            font.pixelSize: ring.width * 0.09
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: ring.width * 0.06
            color: Chart.colors.ink2
            horizontalAlignment: Text.AlignHCenter
        }
        Label {
            width: parent.width * 0.85
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !ring.paused
            text: ring.recorded ? qsTr("%1 to go").arg(Format.fmtCount(ring.remaining)) : qsTr("No data")
            font.pixelSize: ring.width * 0.09
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: ring.width * 0.055
            color: ring.recorded ? Chart.colors.good : Chart.colors.muted
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
