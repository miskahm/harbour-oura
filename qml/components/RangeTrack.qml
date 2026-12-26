import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Biomarker value against its normal range: a band plus a dot. Out-of-range
// values get the warning colour, otherwise neutral chart ink.
Item {
    id: root

    property real value: 0
    property real lower: 0
    property real upper: 1
    property bool outOfRange: false
    property string tone: outOfRange ? Chart.colors.bad : Chart.colors.chart

    width: parent ? parent.width : 0
    height: Theme.paddingMedium

    onValueChanged: canvas.requestPaint()
    onLowerChanged: canvas.requestPaint()
    onUpperChanged: canvas.requestPaint()
    onOutOfRangeChanged: canvas.requestPaint()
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
            var span = Math.max(root.upper - root.lower, 1e-6);
            var domainLo = Math.min(root.lower - span, root.value - span * 0.2);
            var domainHi = Math.max(root.upper + span, root.value + span * 0.2);
            var domainSpan = Math.max(domainHi - domainLo, 1e-6);
            function xOf(v) {
                var norm = (v - domainLo) / domainSpan;
                if (norm < 0) {
                    norm = 0;
                }
                if (norm > 1) {
                    norm = 1;
                }
                return width * norm;
            }
            var midY = height / 2;

            // Baseline rule.
            ctx.globalAlpha = 0.35;
            ctx.strokeStyle = Chart.colors.chart;
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(0, midY);
            ctx.lineTo(width, midY);
            ctx.stroke();

            // Normal band.
            var bx0 = xOf(root.lower);
            var bx1 = xOf(root.upper);
            ctx.globalAlpha = 0.22;
            ctx.fillStyle = Chart.colors.chart;
            ctx.fillRect(bx0, midY - height * 0.3, Math.max(2, bx1 - bx0), height * 0.6);

            // Value marker.
            ctx.globalAlpha = 0.95;
            ctx.fillStyle = root.outOfRange ? Chart.colors.bad : Chart.colors.chart;
            var r = Math.min(height * 0.24, 6);
            ctx.beginPath();
            ctx.arc(xOf(root.value), midY, r, 0, Math.PI * 2);
            ctx.fill();
            ctx.globalAlpha = 1;
        }
    }
}
