import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Horizontal stacked sleep-stage band (deep / light / REM / wake). Values are
// percentages; segments are clipped to the rounded track like open_health.
Item {
    id: root

    property real deep: 0
    property real light: 0
    property real rem: 0
    property real wake: 0
    property int barHeight: Theme.paddingMedium

    implicitHeight: barHeight + Theme.paddingSmall / 2

    property color deepColor: Chart.colors.deep
    property color lightColor: Chart.colors.light
    property color remColor: Chart.colors.rem
    property color wakeColor: Chart.colors.wake

    onDeepChanged: canvas.requestPaint()
    onLightChanged: canvas.requestPaint()
    onRemChanged: canvas.requestPaint()
    onWakeChanged: canvas.requestPaint()
    onBarHeightChanged: canvas.requestPaint()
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
            var y = (height - root.barHeight) / 2;
            var r = Math.min(root.barHeight / 2, width / 2);

            function trackPath() {
                ctx.beginPath();
                ctx.moveTo(r, y);
                ctx.lineTo(width - r, y);
                ctx.arc(width - r, y + r, r, -Math.PI / 2, Math.PI / 2);
                ctx.lineTo(r, y + root.barHeight);
                ctx.arc(r, y + r, r, Math.PI / 2, 3 * Math.PI / 2);
                ctx.closePath();
            }

            // Track.
            trackPath();
            ctx.fillStyle = Chart.colors.rule;
            ctx.globalAlpha = 0.75;
            ctx.fill();
            ctx.globalAlpha = 1;

            var parts = [
                { pct: root.deep, color: root.deepColor },
                { pct: root.light, color: root.lightColor },
                { pct: root.rem, color: root.remColor },
                { pct: root.wake, color: root.wakeColor }
            ];
            var total = 0;
            for (var k = 0; k < parts.length; k++) {
                var pv = Number(parts[k].pct);
                if (isFinite(pv) && pv > 0) {
                    parts[k].pct = pv;
                    total += pv;
                } else {
                    parts[k].pct = 0;
                }
            }
            if (total <= 0) {
                return;
            }

            ctx.save();
            trackPath();
            ctx.clip();
            var x = 0;
            for (var i = 0; i < parts.length; i++) {
                var w = width * parts[i].pct / total;
                if (w > 0) {
                    ctx.fillStyle = parts[i].color;
                    ctx.fillRect(x, y, w + 0.5, root.barHeight);
                    x += w;
                }
            }
            ctx.restore();
        }
    }
}
