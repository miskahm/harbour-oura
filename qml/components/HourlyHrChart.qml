import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Hourly heart-rate range bars: vertical low-high range per hour with a median
// dot, plus quiet horizontal grid lines.
Item {
    id: root

    property var hours: []
    property real scaleMin: 40
    property real scaleMax: 100

    onHoursChanged: canvas.requestPaint()
    onScaleMinChanged: canvas.requestPaint()
    onScaleMaxChanged: canvas.requestPaint()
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
            if (width < 4 || height < 4) {
                return;
            }
            var hours = root.hours;
            if (!hours || hours.length === 0) {
                return;
            }
            var lo = root.scaleMin;
            var hi = root.scaleMax;
            if (!Chart.isNum(lo) || !Chart.isNum(hi) || hi <= lo) {
                lo = 40;
                hi = 100;
            }
            var padX = 6;
            var padY = 8;
            var plotW = Math.max(1, width - padX * 2);
            var plotH = Math.max(1, height - padY * 2);
            function yOf(v) {
                var norm = (v - lo) / (hi - lo);
                if (norm < 0) {
                    norm = 0;
                }
                if (norm > 1) {
                    norm = 1;
                }
                return padY + (1 - norm) * plotH;
            }

            // Horizontal grid.
            ctx.strokeStyle = Chart.colors.chart;
            ctx.lineWidth = 1;
            for (var g = 0; g < 3; g++) {
                var gy = padY + plotH * g / 2;
                ctx.globalAlpha = g === 2 ? 0.2 : 0.12;
                ctx.beginPath();
                ctx.moveTo(padX, gy);
                ctx.lineTo(width - padX, gy);
                ctx.stroke();
            }

            var n = hours.length;
            var slot = plotW / n;
            var barW = Math.max(2.5, slot * 0.34);
            var dotR = Math.max(1.6, Math.min(3.2, barW * 0.36));

            for (var i = 0; i < n; i++) {
                var h = hours[i];
                if (!h || !Chart.isNum(h.low) || !Chart.isNum(h.high)) {
                    continue;
                }
                var cx = padX + slot * (i + 0.5);
                var y1 = yOf(h.low);
                var y2 = yOf(h.high);
                if (Math.abs(y2 - y1) < barW) {
                    y1 -= barW / 2;
                    y2 += barW / 2;
                }

                ctx.globalAlpha = 0.45;
                ctx.strokeStyle = Chart.colors.chart;
                ctx.lineWidth = barW;
                ctx.lineCap = "round";
                ctx.beginPath();
                ctx.moveTo(cx, y1);
                ctx.lineTo(cx, y2);
                ctx.stroke();

                if (Chart.isNum(h.median)) {
                    ctx.globalAlpha = 0.95;
                    ctx.fillStyle = Chart.colors.ink;
                    ctx.beginPath();
                    ctx.arc(cx, yOf(h.median), dotR, 0, Math.PI * 2);
                    ctx.fill();
                }
            }
            ctx.globalAlpha = 1;
        }
    }
}
