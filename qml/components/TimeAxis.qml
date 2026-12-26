import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Time axis under a chart: ticks are {label, frac} objects from 0..1 across
// the plot area (inset by leftInset). Labels are clamped inside the item.
Item {
    id: root

    property var ticks: []
    property real leftInset: 0
    property real rightInset: 0
    property bool showTickMarks: true

    width: parent ? parent.width : 0
    height: Theme.fontSizeTiny * 2.0

    onTicksChanged: axisCanvas.requestPaint()
    onLeftInsetChanged: axisCanvas.requestPaint()
    onWidthChanged: axisCanvas.requestPaint()
    onHeightChanged: axisCanvas.requestPaint()
    Component.onCompleted: axisCanvas.requestPaint()

    Canvas {
        id: axisCanvas
        anchors.fill: parent
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            if (!root.showTickMarks || width < 2) {
                return;
            }
            var list = root.ticks;
            if (!list || list.length === 0) {
                return;
            }
            var left = root.leftInset;
            var right = Math.max(left, width - root.rightInset);
            ctx.strokeStyle = Chart.colors.chart;
            ctx.globalAlpha = 0.35;
            ctx.lineWidth = 1;
            for (var i = 0; i < list.length; i++) {
                var t = list[i];
                var frac = Math.max(0, Math.min(1, Number(t.frac)));
                if (!isFinite(frac)) {
                    continue;
                }
                var x = left + (right - left) * frac;
                ctx.beginPath();
                ctx.moveTo(x, 0);
                ctx.lineTo(x, Math.min(4, height * 0.25));
                ctx.stroke();
            }
            ctx.globalAlpha = 1;
        }
    }

    Repeater {
        model: root.ticks

        Label {
            text: modelData.label !== undefined ? String(modelData.label) : ""
            color: Theme.rgba(Theme.primaryColor, 0.56)
            font.pixelSize: Theme.fontSizeTiny
            y: Theme.fontSizeTiny * 0.55
            x: {
                var left = root.leftInset;
                var right = Math.max(left, root.width - root.rightInset);
                var frac = Math.max(0, Math.min(1, Number(modelData.frac)));
                if (!isFinite(frac)) {
                    frac = 0;
                }
                var px = left + (right - left) * frac - width / 2;
                return Math.max(0, Math.min(root.width - width, px));
            }
        }
    }
}
