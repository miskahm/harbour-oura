import QtQuick 2.6
import Sailfish.Silica 1.0
import "pages"
import "cover"
import "components"

ApplicationWindow {
    id: window

    initialPage: Component { QaPage { setupSeen: window.setupRequested } }
    property bool setupRequested: false
    Connections {
        target: oura
        onSetupRequested: {
            window.setupRequested = true
            pageStack.push(Qt.resolvedUrl("pages/SetupPage.qml"), {}, PageStackAction.Immediate)
        }
    }
    AutoSync {}
    cover: Component { CoverPage {} }
    allowedOrientations: Orientation.Portrait
}
