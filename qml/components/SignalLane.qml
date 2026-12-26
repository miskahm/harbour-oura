import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Sleep-detail signal lane: label/value gutter + auto-scaled polyline, faint
// fill and dashed mean line. Matches open_health's polysomnograph lanes.
Item {
    id: root

    property string label: ""
    property string valueText: ""
    property var series: []
    property var span: [0, 1]
    // Optional x positions as fractions of the night window (e.g. motion_time).
    // When omitted, samples are spread evenly from span[0] to span[1].
    property var xPositions: []
    property real gutterWidth: Math.round(width * 0.27)
    property string accent: Chart.colors.chart

    implicitHeight: Math.max(Theme.fontSizeLarge * 1.5, Theme.fontSizeSmall * 2.4)

    onSeriesChanged: plot.requestPaint()
    onSpanChanged: plot.requestPaint()
    onXPositionsChanged: plot.requestPaint()
    onAccentChanged: plot.requestPaint()
    onWidthChanged: plot.requestPaint()
    onHeightChanged: plot.requestPaint()
    Component.onCompleted: plot.requestPaint()

    Column {
        anchors {
            left: parent.left
            verticalCenter: parent.verticalCenter
        }
        width: Math.max(0, root.gutterWidth - Theme.paddingSmall)
        spacing: 0

        Label {
            width: parent.width
            text: root.label
            color: Theme.rgba(Theme.primaryColor, 0.58)
            font.pixelSize: Theme.fontSizeTiny
            elide: Text.ElideRight
        }

        Label {
            width: parent.width
            text: root.valueText
            color: Theme.primaryColor
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
        }
    }

    Canvas {
        id: plot
        x: root.gutterWidth
        y: 0
        width: Math.max(0, root.width - root.gutterWidth)
        height: root.height
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            if (width < 2 || height < 2) {
                return;
            }

            // Quiet lane background.
            ctx.globalAlpha = 0.05;
            ctx.fillStyle = "#FFFFFF";
            ctx.fillRect(0, 0, width, height);
            ctx.globalAlpha = 0.14;
            ctx.strokeStyle = Chart.colors.chart;
            ctx.lineWidth = 1;
            for (var g = 0; g < 3; g++) {
                var gy = 6 + (height - 12) * g / 2;
                ctx.beginPath();
                ctx.moveTo(0, gy);
                ctx.lineTo(width, gy);
                ctx.stroke();
            }
            ctx.globalAlpha = 1;

            var vals = Chart.numeric(root.series);
            if (vals.length < 2) {
                return;
            }
            var lo = vals[0];
            var hi = vals[0];
            var i;
            for (i = 1; i < vals.length; i++) {
                if (vals[i] < lo) {
                    lo = vals[i];
                }
                if (vals[i] > hi) {
                    hi = vals[i];
                }
            }
            var rng = Math.max(hi - lo, 1e-6);
            var pad = 8;
            var plotH = Math.max(1, height - pad * 2);
            var sp = root.span && root.span.length >= 2 ? root.span : [0, 1];
            var x0 = width * Math.max(0, Math.min(1, sp[0]));
            var x1 = width * Math.max(0, Math.min(1, sp[1]));
            if (x1 <= x0) {
                x0 = 0;
                x1 = width;
            }
            var n = vals.length;
            var xpos = root.xPositions;
            var useXPos = xpos && xpos.length === n;

            function xOf(idx) {
                if (useXPos) {
                    var f = Number(xpos[idx]);
                    if (!isFinite(f)) {
                        f = n > 1 ? idx / (n - 1) : 0;
                    }
                    f = Math.max(0, Math.min(1, f));
                    return x0 + (x1 - x0) * f;
                }
                return x0 + (x1 - x0) * idx / (n - 1);
            }
            function yOf(v) {
                return pad + (1 - (v - lo) / rng) * plotH;
            }

            // Filled area under the curve.
            ctx.globalAlpha = 0.10;
            ctx.fillStyle = root.accent;
            ctx.beginPath();
            ctx.moveTo(xOf(0), height);
            for (i = 0; i < n; i++) {
                ctx.lineTo(xOf(i), yOf(vals[i]));
            }
            ctx.lineTo(xOf(n - 1), height);
            ctx.closePath();
            ctx.fill();

            // Dashed mean reference.
            var mean = Chart.mean(vals);
            if (mean !== null) {
                var my = yOf(mean);
                ctx.globalAlpha = 0.4;
                ctx.strokeStyle = Chart.colors.chart;
                ctx.lineWidth = 1;
                var t = x0;
                while (t < x1) {
                    var t2 = Math.min(x1, t + 4);
                    ctx.beginPath();
                    ctx.moveTo(t, my);
                    ctx.lineTo(t2, my);
                    ctx.stroke();
                    t += 8;
                }
            }

            // Signal line.
            ctx.globalAlpha = 0.92;
            ctx.strokeStyle = root.accent;
            ctx.lineWidth = 1.8;
            ctx.lineJoin = "round";
            ctx.lineCap = "round";
            ctx.beginPath();
            ctx.moveTo(xOf(0), yOf(vals[0]));
            for (i = 1; i < n; i++) {
                ctx.lineTo(xOf(i), yOf(vals[i]));
            }
            ctx.stroke();
            ctx.globalAlpha = 1;
        }
    }
}
