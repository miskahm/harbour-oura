import QtQuick 2.6
import Sailfish.Silica 1.0

// Temporary on-device QA harness (not part of the app package).
// Walks every page with immediate navigation, opens every Silica
// dialog via Dialog.open(), waits for PageStatus.Active before inspecting
// geometry/text, then instantiates the cover.
Page {
    id: qa

    property var targets: ["OverviewPage.qml", "HistoryPage.qml", "RingPage.qml", "SettingsPage.qml"]
    property int state: 0
    property int idx: 0
    property int dialogIdx: 0
    property int waits: 0
    property int unstickAttempts: 0
    property var foundDialogs: []
    property var pageRef: null
    property var coverComp: null
    property var coverObj: null
    property string currentName: ""
    property int coverChecks: 0
    property int overflows: 0
    property int truncatedButtons: 0
    property int badTexts: 0
    property int ticks: 0
    property var textLog: []

    function log(msg) {
        console.log("QA " + msg);
    }

    function arr(v) {
        return (v && v.length !== undefined) ? v : [];
    }

    function isActive(item) {
        return item && item.status === PageStatus.Active;
    }

    function inspectRoot(name, root, coordRoot) {
        if (!root) {
            log(name + " NULL_ROOT");
            return;
        }
        var r = coordRoot || root;
        var stats = { count: 0, labels: 0 };
        textLog = [];
        log(name + " size=" + root.width.toFixed(1) + "x" + root.height.toFixed(1)
            + " visible=" + root.visible + " opacity=" + (root.opacity !== undefined ? root.opacity : -1)
            + " status=" + (root.status !== undefined ? root.status : -1)
            + " parent=" + safeType(root.parent)
            + " children=" + (root.children ? root.children.length : -1));
        walk(root, r, name, 0, stats, false);
        if (root === coverObj) {
            if (stats.labels === 0) {
                log("COVER_NOT_INSPECTED " + name);
            } else {
                coverChecks++;
            }
        }
        var joined = arr(textLog).join(" | ");
        if (joined.length > 3000) {
            joined = joined.substring(0, 3000) + "...";
        }
        log(name + " TEXTS[" + arr(textLog).length + "]: " + joined);
        log(name + " inspected=" + stats.count + " labels=" + stats.labels);
    }

    function walk(item, root, path, depth, stats, inheritedOverflow) {
        if (!item || depth > 40) {
            return;
        }
        try {
            walkInner(item, root, path, depth, stats, inheritedOverflow);
        } catch (e) {
            log("WALK_ERROR " + path + " err=" + e);
        }
    }

    function walkInner(item, root, path, depth, stats, inheritedOverflow) {
        if (item !== root && item.__silica_dialog !== undefined) {
            return;
        }
        if (root === coverObj && !item.visible) {
            return;
        }
        var w = item.width;
        var h = item.height;
        var isOverflow = false;
        if (w > 0 && h > 0) {
            stats.count++;
            // Axis-aligned bounds: items can be rotated (Silica PanelBackground
            // uses rotation:180 for Dock.Top), and for a rotated item
            // mapToItem(root, 0, 0) returns the rotated local origin — the
            // visual right edge, not the left — so map all four corners and
            // take min/max instead of assuming origin+width.
            var c1 = item.mapToItem(root, 0, 0);
            var c2 = item.mapToItem(root, w, 0);
            var c3 = item.mapToItem(root, 0, h);
            var c4 = item.mapToItem(root, w, h);
            var left = Math.min(c1.x, c2.x, c3.x, c4.x);
            var right = Math.max(c1.x, c2.x, c3.x, c4.x);
            isOverflow = left < -0.6 || right > root.width + 0.6;
            if (root === coverObj && typeof item.text === "string"
                    && Math.max(c3.y, c4.y) > root.height - root.actionAreaHeight + 0.6) {
                isOverflow = true;
                log("ACTION_OVERLAP " + path + " text=[" + item.text + "]");
            }
            if (isOverflow && !inheritedOverflow) {
                overflows++;
                log("OVERFLOW " + path + " " + safeType(item)
                    + " x=" + left.toFixed(1) + " w=" + w.toFixed(1)
                    + " right=" + right.toFixed(1) + " rootW=" + root.width.toFixed(1));
            }
            if (item.__silica_button === true) {
                if (item.implicitWidth > w + 0.5) {
                    truncatedButtons++;
                    log("BTN_TRUNC " + path + " text=[" + item.text + "] w=" + w.toFixed(1)
                        + " implicitW=" + item.implicitWidth.toFixed(1));
                }
            }
            if (typeof item.text === "string" && item.text.length > 0) {
                stats.labels++;
                if (stats.labels === 1 && root === pageRef) {
                    log("FIRST_LABEL " + currentName + " y=" + item.mapToItem(null, 0, 0).y);
                }
                var s = item.text.replace(/\s+/g, " ");
                if (arr(textLog).indexOf(s) === -1) {
                    textLog.push(s);
                }
                if (/undefined|NaN|\[object Object\]/.test(s)) {
                    badTexts++;
                    log("BAD_TEXT " + path + " text=[" + s + "]");
                }
            }
        }
        var kids = item.children;
        if (!kids) {
            return;
        }
        for (var i = 0; i < kids.length; i++) {
            walk(kids[i], root, path + "/" + i + ":" + safeType(kids[i]), depth + 1, stats,
                 inheritedOverflow || isOverflow);
        }
    }

    function safeType(item) {
        if (!item) {
            return "null";
        }
        var s = String(item);
        var m = s.match(/^([A-Za-z0-9_]+)/);
        return m ? m[1] : "Item";
    }

    function collectDialogs(item, out, depth) {
        if (!item || depth > 25) {
            return;
        }
        if (item.__silica_dialog !== undefined && typeof item.open === "function") {
            out.push(item);
        }
        var kids = item.children;
        if (!kids) {
            return;
        }
        for (var i = 0; i < kids.length; i++) {
            collectDialogs(kids[i], out, depth + 1);
        }
    }

    Timer {
        id: tick
        interval: 500
        repeat: true
        running: true
        onTriggered: qa.step()
    }

    function step() {
        ticks++;
        if (ticks > 1200) {
            log("TICK_BUDGET_EXCEEDED");
            summarize();
            return;
        }
        try {
            stepInner();
        } catch (e) {
            log("STEP_ERROR state=" + state + " idx=" + idx + " dlg=" + dialogIdx
                + " page=" + currentName + " err=" + e);
            if (state >= 1 && state <= 4) {
                state = 4;
            } else {
                tick.stop();
                summarize();
            }
        }
    }

    function summarize() {
        log("SUMMARY overflows=" + overflows + " truncatedButtons=" + truncatedButtons
            + " badTexts=" + badTexts + " demoMode=" + oura.demoMode
            + " summaryLen=" + oura.summaryJson.length
            + " hourlyLen=" + oura.hourlyHrJson.length
            + " coverChecks=" + coverChecks);
        tick.stop();
        state = 8;
        log("ALL_DONE");
    }

    function stepInner() {
        if (state === 0) {
            if (idx >= targets.length) {
                state = 5;
                return;
            }
            currentName = targets[idx];
            foundDialogs = [];
            dialogIdx = 0;
            waits = 0;
            log("PUSH " + currentName + " (pageStack=" + pageStack.depth + ")");
            pageStack.push(Qt.resolvedUrl(currentName), {}, PageStackAction.Immediate);
            state = 1;
        } else if (state === 1) {
            var p = pageStack.currentPage;
            if (!p || p === qa) {
                if (++waits > 16) {
                    log("WAIT_PAGE_TIMEOUT " + currentName + " cur=" + safeType(p));
                    idx++;
                    state = 0;
                    return;
                }
                return;
            }
            if (!isActive(p)) {
                if (++waits > 16) {
                    log("PAGE_NOT_ACTIVE " + currentName + " status=" + p.status);
                }
                return;
            }
            pageRef = p;
            log("PAGE_TOP " + currentName + " y=" + p.mapToItem(null, 0, 0).y);
            waits = 0;
            inspectRoot("PAGE " + currentName, p);
            foundDialogs = [];
            collectDialogs(p, foundDialogs, 0);
            log("DIALOGS " + currentName + " count=" + arr(foundDialogs).length);
            if (arr(foundDialogs).length > 0) {
                openNextDialog();
            } else {
                log("POP_PAGE " + currentName);
                pageStack.pop();
                state = 4;
            }
        } else if (state === 2) {
            var d = pageStack.currentPage;
            if (!d || d === qa || d === pageRef) {
                log("WAIT_DIALOG_GONE " + currentName);
                state = 3;
                return;
            }
            if (!isActive(d)) {
                if (++waits > 8) {
                    log("DIALOG_TIMEOUT " + currentName + " #" + dialogIdx
                        + " visible=" + d.visible + " status=" + d.status);
                    if (unstickAttempts < 3) {
                        unstickAttempts++;
                        diagnoseStack(d);
                        // try to unstick a transition blocked on useAnimator
                        tryUnstick(d);
                        waits = 0;
                        return;
                    }
                    // give up on activation; inspect anyway (geometry may be mid-transition)
                    log("DIALOG_GIVEUP " + currentName + " #" + dialogIdx);
                    inspectRoot("DIALOG " + currentName + " #" + dialogIdx, d);
                    log("CLOSE_DIALOG " + currentName + " #" + dialogIdx);
                    try {
                        d.close();
                    } catch (e2) {
                        log("CLOSE_ERROR " + e2);
                    }
                    waits = 0;
                    state = 3;
                    return;
                }
                log("WAIT_DIALOG_ACTIVE " + currentName + " #" + dialogIdx
                    + " visible=" + d.visible + " status=" + d.status);
                return;
            }
            unstickAttempts = 0;
            waits = 0;
            inspectRoot("DIALOG " + currentName + " #" + dialogIdx, d);
            log("CLOSE_DIALOG " + currentName + " #" + dialogIdx);
            try {
                d.close();
            } catch (e2) {
                log("CLOSE_ERROR " + e2);
            }
            state = 3;
        } else if (state === 3) {
            if (pageStack.currentPage === foundDialogs[dialogIdx]) {
                if (++waits > 16) {
                    log("WAIT_CLOSE_TIMEOUT " + currentName + " #" + dialogIdx);
                    waits = 0;
                    // pop only the dialog (pop(null) would unwind the page too)
                    pageStack.pop(foundDialogs[dialogIdx], PageStackAction.Immediate);
                    return;
                }
                return;
            }
            waits = 0;
            if (dialogIdx + 1 < arr(foundDialogs).length) {
                openNextDialog();
            } else {
                log("POP_PAGE " + currentName);
                pageStack.pop();
                state = 4;
            }
        } else if (state === 4) {
            if (pageStack.currentPage === qa) {
                log("DONE_PAGE " + currentName);
                idx++;
                waits = 0;
                state = 0;
            } else {
                if (++waits > 12) {
                    log("FORCE_POP " + currentName + " cur=" + safeType(pageStack.currentPage));
                    pageStack.pop(null, PageStackAction.Immediate);
                    waits = 0;
                }
            }
        } else if (state === 5) {
            log("COVER_START");
            coverComp = Qt.createComponent(Qt.resolvedUrl("../cover/CoverPage.qml"));
            if (coverComp.status !== Component.Ready) {
                log("COVER_COMP_ERROR " + coverComp.errorString());
                state = 7;
                return;
            }
            coverHost.visible = true;
            coverObj = coverComp.createObject(coverHost, { "width": coverHost.width, "height": coverHost.height });
            if (!coverObj) {
                log("COVER_CREATE_FAILED");
                state = 7;
                return;
            }
            log("COVER_CREATED");
            state = 6;
        } else if (state === 6) {
            inspectRoot("COVER_" + coverObj.slide, coverObj, coverObj);
            if (coverObj.availableSlides.indexOf(coverObj.slide) + 1 < coverObj.slideCount) {
                coverObj.advanceManually(1);
                return;
            }
            if (coverObj.slideCount > 0) {
                var last = coverObj.slide;
                coverObj.advanceManually(1);
                var first = coverObj.slide;
                coverObj.advanceManually(-1);
                if (first !== coverObj.availableSlides[0] || coverObj.slide !== last) {
                    log("COVER_NAVIGATION_ERROR");
                }
            }
            if (coverObj) {
                coverObj.destroy();
                coverObj = null;
            }
            coverHost.visible = false;
            state = 7;
        } else if (state === 7) {
            summarize();
        }
    }

    function openNextDialog() {
        waits = 0;
        unstickAttempts = 0;
        var dlg = foundDialogs[dialogIdx];
        // Seed a plausible device so dialog text bindings are exercised.
        if (dlg.device !== undefined && dlg.device === null) {
            dlg.device = { name: "QA Test Ring", id: "aa:bb:cc:dd:ee:ff" };
        }
        log("OPEN_DIALOG " + currentName + " #" + dialogIdx + " (immediate)");
        // NOTE: this headless environment never progresses XAnimator (the
        // Silica animator-push transition), so Dialog.open() with the default
        // Animated operationType wedges at PageStatus.Activating with the
        // dialog container stuck off-screen (x=screen width). Verified with a
        // bare, content-less Dialog too — a framework/environment issue, not
        // an app bug. Immediate push produces the identical final layout
        // without the transition, so geometry/text QA remains valid.
        dlg.open(false, PageStackAction.Immediate);
        state = 2;
    }

    function containerOf(page) {
        // walk the stack to find the container hosting this page
        try {
            var c = pageStack._currentContainer;
            if (c && c.page === page) {
                return c;
            }
        } catch (e) {
            log("DIAG_ERR " + e);
        }
        return null;
    }

    function diagnoseStack(page) {
        try {
            log("DIAG hns=" + pageStack.horizontalNavigationStyle
                + " orient=" + pageStack._currentOrientation
                + " count=" + pageStack._ongoingTransitionCount
                + " busy=" + pageStack.busy
                + " depth=" + pageStack.depth);
            var c = containerOf(page);
            if (c) {
                log("DIAG container useAnimator=" + c.useAnimator
                    + " dragOffset=" + c.dragOffset
                    + " status=" + c.status
                    + " animRunning=" + c.animationRunning
                    + " x=" + c.x.toFixed(1) + " y=" + c.y.toFixed(1)
                    + " partner=" + safeType(c.transitionPartner)
                    + " partnerUseAnimator=" + (c.transitionPartner ? c.transitionPartner.useAnimator : "-"));
            } else {
                log("DIAG no container for page");
            }
        } catch (e) {
            log("DIAG_ERR " + e);
        }
    }

    function tryUnstick(page) {
        // A useAnimator-driven transition only ends when Behavior on x/y
        // completes and its ScriptAction clears useAnimator. If the Behavior
        // never fires (x/y never change), the stack stays blocked forever.
        // Clearing useAnimator manually fires animationRunningChanged ->
        // animationCompletedTimer -> transitionEnded.
        try {
            pageStack.completeAnimation();
        } catch (e) {
            log("UNSTICK completeAnimation err=" + e);
        }
        var c = containerOf(page);
        if (c) {
            if (c.useAnimator) {
                log("UNSTICK clearing useAnimator on current container");
                c.useAnimator = false;
            }
            var p = c.transitionPartner;
            if (p && p.useAnimator) {
                log("UNSTICK clearing useAnimator on partner");
                p.useAnimator = false;
            }
        }
    }

    Component.onCompleted: {
        log("THEME buttonWidthSmall=" + Theme.buttonWidthSmall
            + " buttonWidthExtraSmall=" + Theme.buttonWidthExtraSmall
            + " paddingLarge=" + Theme.paddingLarge
            + " paddingMedium=" + Theme.paddingMedium
            + " paddingSmall=" + Theme.paddingSmall
            + " horizontalPageMargin=" + Theme.horizontalPageMargin
            + " itemSizeMedium=" + Theme.itemSizeMedium
            + " itemSizeExtraSmall=" + Theme.itemSizeExtraSmall
            + " fontSizeTiny=" + Theme.fontSizeTiny
            + " fontSizeExtraSmall=" + Theme.fontSizeExtraSmall
            + " fontSizeSmall=" + Theme.fontSizeSmall
            + " fontSizeMedium=" + Theme.fontSizeMedium
            + " fontSizeLarge=" + Theme.fontSizeLarge
            + " screen=" + Screen.width + "x" + Screen.height);
    }

    Rectangle {
        id: coverHost
        visible: false
        width: Theme.coverSizeLarge.width
        height: Theme.coverSizeLarge.height
        x: 0
        y: 0
        z: 100
        color: "transparent"
    }
}
