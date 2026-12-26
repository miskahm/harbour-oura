import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Movement ridge from the 96 x 15-min activity_profile buckets (MET above rest).
Item {
    id: root

    property var profile: []
    property string accent: Chart.colors.chart

    onProfileChanged: canvas.requestPaint()
    onAccentChanged: canvas.requestPaint()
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
            var vals = Chart.numeric(root.profile);
            if (vals.length < 2) {
                return;
            }
            var peak = 0.5;
            for (var p = 0; p < vals.length; p++) {
                if (vals[p] > peak) {
                    peak = vals[p];
                }
            }
            var n = vals.length;
            function xOf(i) {
                return width * i / (n - 1);
            }
            function yOf(v) {
                var norm = Math.min(1, Math.max(0, v / peak));
                return height * (1 - norm);
            }

            // Faint baseline.
            ctx.globalAlpha = 0.25;
            ctx.strokeStyle = Chart.colors.chart;
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(0, height - 1);
            ctx.lineTo(width, height - 1);
            ctx.stroke();

            // Filled ridge.
            ctx.globalAlpha = 0.14;
            ctx.fillStyle = root.accent;
            ctx.beginPath();
            ctx.moveTo(0, height);
            for (var i = 0; i < n; i++) {
                ctx.lineTo(xOf(i), yOf(vals[i]));
            }
            ctx.lineTo(width, height);
            ctx.closePath();
            ctx.fill();

            // Line.
            ctx.globalAlpha = 0.88;
            ctx.strokeStyle = root.accent;
            ctx.lineWidth = 2;
            ctx.lineJoin = "round";
            ctx.lineCap = "round";
            ctx.beginPath();
            ctx.moveTo(xOf(0), yOf(vals[0]));
            for (var k = 1; k < n; k++) {
                ctx.lineTo(xOf(k), yOf(vals[k]));
            }
            ctx.stroke();
            ctx.globalAlpha = 1;
        }
    }
}
