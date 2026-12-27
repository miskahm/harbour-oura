import QtQuick 2.6
import Sailfish.Silica 1.0
import "Chart.js" as Chart

// Slim replacement for Silica's tall PageHeader. Keeps the Sailfish-style
// right-aligned page title (plus an optional left-aligned status/detail) while
// starting the page content right below the status bar.
Item {
    id: root

    property string title: ""
    property string detail: ""
    property color titleColor: Chart.colors.ink
    property color detailColor: Theme.secondaryHighlightColor
    // In portrait, Silica may already inset the page below the status bar.
    // Reserve only the remaining space when the page fills the screen.
    property real statusBarHeight: Theme.paddingMedium + Theme.paddingSmall + Theme.iconSizeExtraSmall
    readonly property real pageInset: parent ? Math.max(0, Screen.height - parent.height) : 0
    property real topPadding: Math.max(0, Math.max(Screen.topCutout.height, statusBarHeight) - pageInset)
    property real bottomPadding: Theme.paddingSmall

    width: parent ? parent.width : 0
    height: row.height + root.topPadding + root.bottomPadding

    Item {
        id: row
        y: root.topPadding
        width: parent.width
        height: Math.max(titleLabel.implicitHeight, detailLabel.implicitHeight)

        Label {
            id: detailLabel
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width * 0.5)
            visible: root.detail.length > 0
            text: root.detail
            color: root.detailColor
            font.pixelSize: Theme.fontSizeExtraSmall
            font.bold: true
            font.letterSpacing: 1.2
            font.capitalization: Font.AllUppercase
            elide: Text.ElideRight
        }

        Label {
            id: titleLabel
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: detailLabel.visible
                   ? parent.width - detailLabel.width - Theme.paddingMedium
                   : parent.width
            horizontalAlignment: Text.AlignRight
            text: root.title
            color: root.titleColor
            font.pixelSize: Theme.fontSizeLarge
            font.family: Theme.fontFamilyHeading
            elide: Text.ElideRight
        }
    }
}
