import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Smooth open_health-style sparkline: monotone cubic line, faint halo, quiet
// sample dots and an optional dashed baseline. Fixed palette for the chart ink
// (matches open_health dark) so drawings stay legible in Silica ambiences.
Item {
    id: root

    property var series: []
    property var baselineValue: null
    property string accent: Chart.colors.chart
    property bool showDots: true
    property bool showBaseline: true

    width: parent ? parent.width : 0
    height: Theme.fontSizeLarge * 1.25

    onSeriesChanged: canvas.requestPaint()
    onAccentChanged: canvas.requestPaint()
    onBaselineValueChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Component.onCompleted: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            if (width < 2 || height < 2) {
                return;
            }
            var values = Chart.numeric(root.series);
            if (values.length < 2) {
                if (values.length === 1) {
                    var px = width / 2;
                    var py = height / 2;
                    ctx.beginPath();
                    ctx.arc(px, py, 2.4, 0, Math.PI * 2);
                    ctx.fillStyle = root.accent;
                    ctx.fill();
                }
                return;
            }

            var lo = values[0];
            var hi = values[0];
            for (var i = 1; i < values.length; i++) {
                if (values[i] < lo) {
                    lo = values[i];
                }
                if (values[i] > hi) {
                    hi = values[i];
                }
            }
            var observedSpan = hi - lo;
            var padding = Math.max(observedSpan, 1e-6) * 0.12;
            var domainLo = lo - padding;
            var domainSpan = Math.max(observedSpan + padding * 2, 1e-6);
            var inset = 3;
            var chartH = Math.max(1, height - inset * 2);
            var n = values.length;
            var pts = [];
            for (var k = 0; k < n; k++) {
                var norm = observedSpan <= 1e-6 ? 0.5 : (values[k] - domainLo) / domainSpan;
                pts.push({
                    x: inset + (width - inset * 2) * k / (n - 1),
                    y: inset + chartH * (1 - norm)
                });
            }

            if (root.showBaseline && Chart.isNum(root.baselineValue)
                    && root.baselineValue >= lo && root.baselineValue <= hi) {
                var by = inset + chartH * (1 - (root.baselineValue - domainLo) / domainSpan);
                drawDashed(ctx, inset, by, width - inset, by);
            }

            var path = monotonePath(pts);

            // Wide faint halo + crisp line, like the open_health sparkline.
            ctx.globalAlpha = 0.12;
            ctx.strokeStyle = root.accent;
            ctx.lineWidth = 4.5;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            path(ctx);
            ctx.stroke();

            ctx.globalAlpha = 0.9;
            ctx.lineWidth = 1.8;
            path(ctx);
            ctx.stroke();

            if (root.showDots) {
                for (var p = 0; p < pts.length; p++) {
                    ctx.globalAlpha = p === pts.length - 1 ? 0.95 : 0.55;
                    ctx.fillStyle = root.accent;
                    ctx.beginPath();
                    ctx.arc(pts[p].x, pts[p].y, p === pts.length - 1 ? 2.6 : 1.9, 0, Math.PI * 2);
                    ctx.fill();
                }
            }
            ctx.globalAlpha = 1;
        }

        function drawDashed(ctx, x1, y1, x2, y2) {
            ctx.save();
            ctx.globalAlpha = 0.5;
            ctx.strokeStyle = Chart.colors.chart;
            ctx.lineWidth = 1;
            var dx = x2 - x1;
            var dy = y2 - y1;
            var len = Math.sqrt(dx * dx + dy * dy);
            if (len < 1) {
                ctx.restore();
                return;
            }
            var dash = 4;
            var gap = 4;
            var t = 0;
            while (t < len) {
                var t2 = Math.min(len, t + dash);
                ctx.beginPath();
                ctx.moveTo(x1 + dx * t / len, y1 + dy * t / len);
                ctx.lineTo(x1 + dx * t2 / len, y1 + dy * t2 / len);
                ctx.stroke();
                t += dash + gap;
            }
            ctx.restore();
        }

        // Fritsch-Carlson monotone cubic interpolation, returning a draw closure.
        function monotonePath(pts) {
            var n = pts.length;
            var deltas = [];
            for (var i = 0; i < n - 1; i++) {
                var dx = pts[i + 1].x - pts[i].x;
                if (Math.abs(dx) <= 1e-6) {
                    return polylinePath(pts);
                }
                deltas.push((pts[i + 1].y - pts[i].y) / dx);
            }
            var tangents = [];
            tangents[0] = deltas[0];
            tangents[n - 1] = deltas[deltas.length - 1];
            if (n > 2) {
                for (var j = 1; j < n - 1; j++) {
                    tangents[j] = (deltas[j - 1] * deltas[j] <= 0)
                        ? 0 : (deltas[j - 1] + deltas[j]) / 2;
                }
            }
            var raw = tangents.slice();
            for (var d = 0; d < deltas.length; d++) {
                if (deltas[d] === 0) {
                    tangents[d] = 0;
                    tangents[d + 1] = 0;
                    continue;
                }
                var a = raw[d] / deltas[d];
                var b = raw[d + 1] / deltas[d];
                var magnitude = a * a + b * b;
                if (magnitude > 9) {
                    var scale = 3 / Math.sqrt(magnitude);
                    tangents[d] = scale * a * deltas[d];
                    tangents[d + 1] = scale * b * deltas[d];
                }
            }
            return function(ctx) {
                ctx.beginPath();
                ctx.moveTo(pts[0].x, pts[0].y);
                for (var q = 0; q < n - 1; q++) {
                    var w = pts[q + 1].x - pts[q].x;
                    ctx.bezierCurveTo(
                        pts[q].x + w / 3, pts[q].y + tangents[q] * w / 3,
                        pts[q + 1].x - w / 3, pts[q + 1].y - tangents[q + 1] * w / 3,
                        pts[q + 1].x, pts[q + 1].y
                    );
                }
            };
        }

        function polylinePath(pts) {
            return function(ctx) {
                ctx.beginPath();
                ctx.moveTo(pts[0].x, pts[0].y);
                for (var i = 1; i < pts.length; i++) {
                    ctx.lineTo(pts[i].x, pts[i].y);
                }
            };
        }
    }
}
