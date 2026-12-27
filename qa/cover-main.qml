import QtQuick 2.6
import Sailfish.Silica 1.0
import "pages"
import "cover"

// Run with isolated demo settings. Exercise the real minimized cover.
ApplicationWindow {
    id: window
    initialPage: Component { OverviewPage {} }
    allowedOrientations: Orientation.Portrait

    Timer {
        interval: 2000
        running: true
        onTriggered: window.deactivate()
    }

    cover: Component {
        CoverPage {
            id: card
            property int initialSlide: -1
            property bool automatic: false
            onStatusChanged: console.log("QA COVER_STATUS", status)

            Timer {
                interval: 17000
                running: card.status === Cover.Active && card.slideCount > 1
                triggeredOnStart: true
                repeat: true
                onTriggered: {
                    if (card.initialSlide < 0) {
                        card.automatic = oura.rotateCover
                        card.initialSlide = card.slide
                        card.advanceManually(-1)
                        var previous = card.slide
                        card.advanceManually(1)
                        if (previous === card.slide || card.slide !== card.initialSlide)
                            console.error("QA COVER_NAVIGATION_ERROR")
                    } else {
                        var expected = card.automatic ? card.availableSlides[1] : card.initialSlide
                        console.log("QA COVER_MODE", card.automatic, "slide", card.slide,
                                    "expected", expected, card.slide === expected ? "PASS" : "FAIL")
                        stop()
                    }
                }
            }
        }
    }
}
