import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Sleep-stage hypnogram.
// mode "blocks": compact overview bars whose height encodes sleep depth.
// mode "steps": clinical stepped line for the sleep detail polysomnograph.
Item {
    id: root

    property var stages: []
    property string mode: "blocks"

    onStagesChanged: canvas.requestPaint()
    onModeChanged: canvas.requestPaint()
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
            if (width < 2 || height < 2 || !root.stages || root.stages.length === 0) {
                return;
            }
            if (root.mode === "steps") {
                paintSteps(ctx);
            } else {
                paintBlocks(ctx);
            }
        }

        function paintBlocks(ctx) {
            var stages = root.stages;
            var n = stages.length;
            var w = width / n;
            for (var i = 0; i < n; i++) {
                var code = Number(stages[i]);
                var frac = code === 1 ? 1.0
                         : code === 2 ? 0.74
                         : code === 3 ? 0.42
                         : 0.16;
                var h = height * frac;
                ctx.fillStyle = Chart.stageColor(code);
                ctx.fillRect(i * w, height - h, w + 0.5, h);
            }
        }

        function paintSteps(ctx) {
            var stages = root.stages;
            var n = stages.length;
            if (n < 2) {
                return;
            }

            // Subtle lane background.
            ctx.globalAlpha = 0.05;
            ctx.fillStyle = "#FFFFFF";
            ctx.fillRect(0, 0, width, height);
            ctx.globalAlpha = 1;

            var padT = 10;
            var plotH = Math.max(1, height - 20);
            function levelOf(code) {
                if (code === 1) {
                    return 3;
                }
                if (code === 2) {
                    return 2;
                }
                if (code === 3) {
                    return 1;
                }
                return 0;
            }
            function yOf(level) {
                return padT + (level / 3) * plotH;
            }
            function xOf(i) {
                return width * i / (n - 1);
            }

            // Stage grid at awake/REM/light/deep levels.
            ctx.strokeStyle = Chart.colors.chart;
            ctx.globalAlpha = 0.16;
            ctx.lineWidth = 1;
            for (var l = 0; l < 4; l++) {
                var gy = yOf(l);
                ctx.beginPath();
                ctx.moveTo(0, gy);
                ctx.lineTo(width, gy);
                ctx.stroke();
            }
            ctx.globalAlpha = 1;

            var i = 0;
            var prevY = null;
            while (i < n) {
                var code = Number(stages[i]);
                var j = i;
                while (j < n && Number(stages[j]) === code) {
                    j++;
                }
                var x1 = xOf(i);
                var x2 = xOf(Math.min(j, n - 1));
                if (x2 - x1 < 1.5) {
                    x2 = Math.min(width, x1 + 1.5);
                }
                var y = yOf(levelOf(code));

                if (prevY !== null) {
                    ctx.strokeStyle = Chart.colors.chart;
                    ctx.globalAlpha = 0.55;
                    ctx.lineWidth = 1;
                    ctx.beginPath();
                    ctx.moveTo(x1, prevY);
                    ctx.lineTo(x1, y);
                    ctx.stroke();
                }

                ctx.strokeStyle = Chart.stageColor(code);
                ctx.globalAlpha = 0.95;
                ctx.lineWidth = 2.6;
                ctx.lineCap = "round";
                ctx.beginPath();
                ctx.moveTo(x1, y);
                ctx.lineTo(x2, y);
                ctx.stroke();

                prevY = y;
                i = j;
            }
            ctx.globalAlpha = 1;
        }
    }
}
