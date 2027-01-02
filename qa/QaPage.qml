import QtQuick 2.6
import QtTest 1.0 as QuickTest
import Sailfish.Silica 1.0

// Temporary on-device QA harness (not part of the app package).
// Walks every page with immediate navigation, opens every Silica
// dialog via Dialog.open(), waits for PageStatus.Active before inspecting
// geometry/text, then instantiates the cover.
Page {
    id: qa

    property var targets: ["OverviewPage.qml", "HistoryPage.qml", "RingPage.qml", "MenuPage.qml", "SettingsPage.qml", "HeartProfilePage.qml", "FeaturesPage.qml", "TagsPage.qml", "TrendsPage.qml", "SyncPage.qml"]
    property int state: 0
    QuickTest.TestEvent { id: events }

    function findNamed(item, name) {
        if (item.objectName === name) return item;
        if (!item.children) return null;
        for (var i = 0; i < item.children.length; ++i) {
            var found = findNamed(item.children[i], name);
            if (found) return found;
        }
        return null;
    }

    function swipe(item, dx, dy) {
        var x = item.width * (dx > 0 ? 0.15 : 0.85);
        var y = item.height * (dy ? 0.75 : item.objectName === "dashboardPager" ? 0.14 : 0.5);
        events.mousePress(item, x, y, Qt.LeftButton, Qt.NoModifier, 10);
        events.mouseMove(item, x + (dx ? (dx > 0 ? 5 : -5) : 0), y, 15, Qt.LeftButton);
        for (var i = 1; i <= 12; ++i)
            events.mouseMove(item, x + dx * i / 12, y + dy * i / 12, 12, Qt.LeftButton);
        if (item.objectName === "trendScrubber" && !item.pressed) log("SCRUB_ERROR chart lost pointer");
        events.mouseRelease(item, x + dx, y + dy, Qt.LeftButton, Qt.NoModifier, 10);
    }

    property int dashboardStep: 0
    property int insightStep: 0
    property int nightTest: 0
    property int tabTest: 0

    function tap(item) {
        events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, 15);
    }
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
    property bool setupSeen: false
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
            log("WALK_ERROR " + path + " err=" + e + " stack=" + e.stack);
        }
    }

    function walkInner(item, root, path, depth, stats, inheritedOverflow) {
        if (item.objectName === "dashboardPager") {
            walk(item.currentItem, item.currentItem, path + "/tab", depth + 1, stats, false);
            return;
        }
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

    // QtTest pointer events process the event loop during their delays.
    property bool sendingEvents: false
    function step() {
        if (sendingEvents) return;
        sendingEvents = true;
        try { advanceTest(); } finally { sendingEvents = false; }
    }

    function advanceTest() {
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
                + " page=" + currentName + " err=" + e + " stack=" + e.stack);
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

    function setMonth(item) {
        if (item.days === 7 && item.dataSet !== undefined) {
            item.days = 30;
            return true;
        }
        for (var i = 0; i < item.children.length; ++i)
            if (setMonth(item.children[i])) return true;
        return false;
    }

    function clickTab(p, index) {
        var tabs = findNamed(p, "dashboardTabs");
        events.mouseClick(tabs, (index + 0.5) * tabs.width / 3, tabs.height / 2,
                          Qt.LeftButton, Qt.NoModifier, 15);
    }

    function checkDashboard(p, pager) {
        var names = ["Today", "Vitals", "My Health 7", "My Health 30"];
        var expectedTab = [0, 1, 2, 2, 2, 1, 0, 0][dashboardStep];
        log("GESTURE step=" + dashboardStep + " x=" + pager.contentX + " tab=" + p.tab + " moving=" + pager.moving);
        if (pager.moving) return;
        if (p.tab !== expectedTab) {
            log("SWIPE_ERROR step=" + dashboardStep + " actual=" + p.tab);
            dashboardStep = 7;
        }
        if (dashboardStep === 0 && insightStep < 4 && oura.activityReviews !== undefined) {
            var readiness = findNamed(p, "readinessCard")
            var motion = findNamed(p, "movementReview")
            var workout = findNamed(p, "workoutCard")
            var sport = findNamed(p, "movementSport")
            var stress = findNamed(p, "stressCard")
            var training = findNamed(p, "trainingCard")
            if (!readiness || !motion || !motion.visible || !readiness.visible) {
                log("INSIGHTS_ERROR missing cards")
                insightStep = 4
                return
            }
            if (insightStep === 0) {
                if (training) training.expanded = true
                var pulse = findNamed(p, "quietPulse")
                if (pulse) {
                    if (!pulse.visible || !pulse.latest || pulse.latest.quiet_pulse.baseline !== 67 || pulse.latest.quiet_pulse.low.bpm !== 59 ||
                            pulse.latest.quiet_pulse.high.bpm !== 79) log("PULSE_ERROR quiet range")
                    else log("PULSE_OK")
                    pulse.expanded = true
                }
                if (stress) {
                    stress.expanded = true
                    stress.selected = 40
                }
                readiness.expanded = true
                readiness.position = 1
                if (workout && sport) {
                    oura.setMaxHeartRate(180)
                    workout.expanded = true
                    sport.currentIndex = 2
                    oura.reviewActivity(motion.current.id, motion.labels[sport.currentIndex])
                } else {
                    oura.reviewActivity(motion.current.id, "confirmed")
                }
                motion.reviewed = true
            } else if (insightStep === 1) {
                inspectRoot("PAGE Contributor history", p)
                if (training) {
                    if (!training.visible || training.weeks.length !== 4 || training.week.points !== 500 ||
                            training.report.points !== 100 || !stress || stress.periods.length !== 2 ||
                            stress.periods[0].start !== 40 || stress.periods[1].state !== 3)
                        log("TRAINING_ERROR weekly load or stress periods")
                    else log("TRAINING_OK")
                    training.expanded = false
                }
                if (stress) {
                    if (!stress.visible || !stress.ready || stress.mature || stress.timeline[40] !== 0 ||
                            textLog.join(" ").indexOf("10:00 · Restored") < 0)
                        log("STRESS_ERROR timeline or calibration")
                    if (stress.week !== undefined && (stress.rated || stress.week.pairs !== 0 ||
                            !stress.week.through || textLog.join(" ").indexOf("Cumulative stress") < 0))
                        log("STRESS_ERROR weekly calibration")
                    stress.position = 5
                }
                if (readiness.night.wake_ymd !== p.nights[1].wake_ymd ||
                        textLog.join(" ").indexOf("HRV balance") < 0 ||
                        motion.decision !== (sport ? "confirmed:run" : "confirmed")) log("INSIGHTS_ERROR contributors or confirmation")
                if (workout && sport) {
                    if (textLog.join(" ").indexOf("Zone 5") < 0 || !workout.visible ||
                            workout.recording.covered_s !== 580 || workout.zones[5] !== 100 ||
                            sport.currentIndex !== 2) log("WORKOUT_ERROR coverage, zone or sport")
                    else log("WORKOUT_OK")
                    if (workout.estimate !== undefined && (workout.estimate.covered_s !== 600 || motion.current.active_min !== 30))
                        log("WORKOUT_ERROR movement coverage")
                    workout.expanded = false
                    oura.setMaxHeartRate(0)
                }
                oura.reviewActivity(motion.current.id, "dismissed")
            } else if (insightStep === 2) {
                if (stress) {
                    if (stress.ready || stress.selected !== -1 || stress.day.baseline_days !== 4)
                        log("STRESS_ERROR day navigation")
                    stress.position = 0
                    stress.expanded = false
                    log("STRESS_OK")
                }
                if (motion.decision !== "dismissed") log("INSIGHTS_ERROR dismissal")
                if (sport && motion.labels.indexOf("confirmed:swim") >= 0) {
                    var id = motion.current.id
                    var dayKey = motion.current.day
                    var coverage = findNamed(p, "movementCoverage")
                    if (coverage && coverage.text.indexOf("23:59") >= 0 &&
                            coverage.text.indexOf(p.activityKey) >= 0) log("MOVEMENT_TIME_OK")
                    if (coverage && coverage.text.indexOf("movement intensity") >= 0 &&
                            p.activity.step_source === "intensity") log("STEP_SOURCE_OK")
                    var initial = p.summary.activity_daily[dayKey].steps
                    var kcal = p.summary.activity_daily[dayKey].active_kcal
                    for (var i = 0; i < 2; i++) {
                        var label = i === 0 ? "confirmed:cycle" : "confirmed:swim"
                        if (!oura.reviewActivity(id, label) ||
                                p.summary.activity_daily[dayKey].steps !== initial - 4500 ||
                                p.summary.activity_daily[dayKey].active_kcal !== kcal)
                            log("WORKOUT_ERROR step correction " + label)
                    }
                    if (!oura.reviewActivity(id, "confirmed:run") ||
                            p.summary.activity_daily[dayKey].steps !== initial)
                        log("WORKOUT_ERROR step restoration")
                    else if (workout && workout.estimate && workout.estimate.covered_s === 600)
                        log("STEP_REVIEW_OK")
                }
                oura.reviewActivity(motion.current.id, "")
                readiness.position = 0
                readiness.expanded = false
                motion.reviewed = false
                // The ten-night fixture only exercises calibration. Feed a
                // separate mature report to the QA card for one render cycle.
                if (stress && stress.week !== undefined) {
                    var sample = JSON.parse(JSON.stringify(stress.report))
                    sample.days[0].resilience = {level:3, complete:25, recent:12, load:32, rest:60, night:78}
                    sample.days[0].cumulative = {through:"2026-12-20", pairs:21, level:1,
                        load:32, heart:26, sleep:30, temperature_pairs:20}
                    stress.report = sample
                    stress.expanded = true
                }
            } else {
                if (stress && stress.week !== undefined) {
                    inspectRoot("PAGE Weekly contributors", p)
                    var labels = textLog.join(" ")
                    if (!stress.rated || !stress.mature || labels.indexOf("Heart strain · 26") < 0 ||
                            labels.indexOf("Night recovery · 78") < 0 ||
                            labels.indexOf("Temperature excluded") < 0 || labels.indexOf("Temperature change ·") >= 0)
                        log("CUMULATIVE_ERROR mature contributors")
                    else log("CUMULATIVE_OK")
                    stress.expanded = false
                    stress.report = Qt.binding(function() { return p.summary.stress })
                }
                if (motion.entries.length !== motion.sessions.length || motion.decision)
                    log("INSIGHTS_ERROR undo")
                log("INSIGHTS_OK")
            }
            insightStep++
            return
        }
        if (dashboardStep === 1 && nightTest < 2) {
            if (nightTest === 1) {
                if (p.vitalIndex !== 1) log("VITALS_ERROR earlier night");
                inspectRoot("PAGE Previous vitals", p);
                if (textLog.indexOf(p.nights[1].wake_ymd) < 0) log("VITALS_ERROR date");
            }
            tap(findNamed(pager.currentItem, nightTest++ === 0 ? "olderNight" : "newerNight"));
            return;
        }
        if (dashboardStep === 1 && p.vitalIndex !== 0) log("VITALS_ERROR latest night");
        if (dashboardStep < 4) {
            inspectRoot("PAGE " + names[dashboardStep], p);
            if (dashboardStep >= 2) {
                if (textLog.join(" ").indexOf("10 of 14 nights") < 0)
                    log("TREND_ERROR missing sleep timing");
                var days = dashboardStep === 2 ? 7 : 30;
                var expected = (days === 7 ? 7 : 10) + " of " + days + " days recorded";
                if (textLog.join(" ").indexOf(expected) < 0)
                    log("TREND_ERROR missing " + expected);
            }
        }
        if (dashboardStep < 7) {
            var step = dashboardStep++;
            if (step === 2) {
                if (!setMonth(pager.currentItem)) log("TREND_ERROR missing month control");
            } else if (step === 3) {
                var chart = findNamed(pager.currentItem, "trendScrubber");
                swipe(chart, chart.width * 0.65, 0);
            } else if (step === 6) {
                swipe(pager, 0, -pager.height * 0.45);
            } else {
                swipe(pager, pager.width * (step < 2 ? -0.7 : 0.7), 0);
            }
            return;
        }
        if (pager.currentItem.contentY <= 0) log("SCROLL_ERROR no vertical movement");
        clickTab(p, 2);
        tabTest++;
    }

    property int featureStep: 0

    function checkFeatures(p) {
        if (currentName === "FeaturesPage.qml" && !p.loaded) {
            if (p.paired) log("SENSOR_ERROR expected isolated test data");
            p.reset({"2":1,"3":0,"4":0,"8":1,"11":0,"13":null});
            return true;
        }
        if (currentName === "SettingsPage.qml") {
            if (featureStep === 0) {
                tap(findNamed(p, "autoSyncSwitch"));
                tap(findNamed(p, "restModeSwitch"));
                tap(findNamed(p, "calorieSwitch"));
                findNamed(p, "maxHeartRateField").text = "184";
                tap(findNamed(p, "saveMax"));
                featureStep++;
                return true;
            }
            if (oura.autoSync || !oura.restMode || !oura.hideCalories || oura.maxHeartRate !== 184)
                log("PREFERENCE_ERROR rest=" + oura.restMode + " hide=" + oura.hideCalories + " max=" + oura.maxHeartRate);
        }
        if (currentName === "TagsPage.qml") {
            if (featureStep === 1) {
                p.dateKey = "2026-12-24";
                findNamed(p, "tagEntry").text = "QA coffee";
                tap(findNamed(p, "addTag"));
                featureStep++;
                return true;
            }
            if (featureStep === 2) {
                if (p.tags.length !== 1 || p.tags[0] !== "QA coffee"
                    || oura.changeTag(p.dateKey, " QA   COFFEE ", true)
                    || oura.changeTag("2026-02-31", "test", true)) log("TAG_ERROR validation");
                tap(findNamed(p, "removeTag"));
                featureStep++;
                return true;
            }
            if (p.tags.length || !oura.changeTag(p.dateKey, "QA saved", true)) log("TAG_ERROR removal");
        }
        if (currentName === "TrendsPage.qml") {
            var trend = p.chart;
            if (featureStep === 3) {
                if (trend.catalog.length !== 20) log("TREND_ERROR calorie filter");
                p.selector.currentIndex = 3;
                featureStep++;
                return true;
            }
            if (trend.metricKey !== "steps") log("TREND_ERROR picker");
            if (oura.demoMode && featureStep === 4) {
                inspectRoot("PAGE Weekly trend", p)
                if (textLog.join(" ").indexOf("Fitted weekly change") >= 0) log("TREND_OK")
                tap(findNamed(p, "earlierPeriod"));
                featureStep++;
                return true;
            }
            if (oura.demoMode && featureStep === 5) {
                if (trend.offset !== 1) log("TREND_ERROR period");
                trend.days = 365;
                featureStep++;
                return true;
            }
            if (oura.demoMode && trend.offset !== 0) log("TREND_ERROR period reset");
            log("FEATURES_OK");
        }
        return false;
    }

    function stepInner() {
        if (ticks === 1 && !oura.demoMode && oura.tags["2026-12-24"]) {
            if (!setupSeen && !oura.autoSync && oura.tags["2026-12-24"][0] === "QA saved" && oura.restMode
                    && oura.hideCalories && oura.maxHeartRate === 184
                    && oura.changeTag("2026-12-24", "QA saved", false))
                log("RESTART_OK");
            else log("RESTART_ERROR");
            tick.stop();
            return;
        }
        if (ticks === 1) {
            var setup = pageStack.currentPage;
            if (oura.demoMode) {
                if (setupSeen) log("SETUP_ERROR unexpected wizard");
            } else {
                if (!setupSeen || !setup || setup.step !== 1) {
                    log("SETUP_ERROR missing wizard");
                    return;
                }
                inspectRoot("PAGE SetupPage.qml", setup);
                setup.scanned = true;
                setup.selected = {name: "QA Ring", id: "QA-device"};
                if (setup.step !== 3) log("SETUP_ERROR missing confirmation");
                inspectRoot("PAGE Setup confirmation", setup);
                setup.selected = null;
                setup.scanned = false;
                tap(findNamed(setup, "setupSkip"));
                if (pageStack.currentPage !== qa || oura.busy) log("SETUP_ERROR skip");
                else log("SETUP_SKIP_OK");
                return;
            }
        }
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
            var params = currentName === "SyncPage.qml" ? { ring: true } : {};
            pageStack.push(Qt.resolvedUrl(currentName), params, PageStackAction.Immediate);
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
            if (checkFeatures(p)) return;
            if (currentName === "SyncPage.qml" && typeof p.matchWorkout === "function") {
                if (oura.demoMode && p.motion) log("ROUTE_ERROR matched demo to real routes")
                var row = {sport:"Run",date:"2026-12-24",time:"17:30",ms:600000,meters:2000}
                var minute = Math.floor(new Date(2026,11,24,17,30).getTime() / 60000)
                if (!oura.demoMode) p.motion = [[minute,10,150]]
                p.snapshot = {status:"QA", rows:[row]}
                var match = p.matchWorkout(row)
                if (oura.demoMode ? !!match : (!match || match.cadence !== 150 || match.seen !== 9)) log("ROUTE_ERROR cadence")
                else {
                    if (!oura.demoMode) {
                        p.motion = [[minute + 1, 4, 150], [minute + 6, 4, 150]]
                        var partial = p.matchWorkout(row)
                        if (!partial || partial.seen !== 8 || partial.cadence !== null)
                            log("ROUTE_ERROR incomplete coverage")
                        p.motion = [[minute, 10, 150]]
                    }
                    log("ROUTE_OK")
                }
            }
            log("PAGE_TOP " + currentName + " y=" + p.mapToItem(null, 0, 0).y);
            waits = 0;
            if (currentName === "OverviewPage.qml" && oura.demoMode) {
                var pager = findNamed(p, "dashboardPager");
                if (dashboardStep === 7 && tabTest > 0) {
                    if (pager.moving) return;
                    if (p.tab !== (tabTest === 1 ? 2 : 0)) log("TAP_ERROR tab=" + p.tab);
                    if (tabTest === 1) {
                        clickTab(p, 0);
                        tabTest++;
                        return;
                    }
                    log("GESTURES_OK");
                } else {
                    checkDashboard(p, pager);
                    return;
                }
            } else if (currentName === "HistoryPage.qml" && oura.demoMode && p.viewMode === 0) {
                inspectRoot("PAGE Sleep history", p);
                p.viewMode = 1;
                return;
            } else {
                inspectRoot("PAGE " + currentName, p);
            }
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
            if (currentName === "SettingsPage.qml") {
                if (!findNamed(d, "forgetWarning")) log("FORGET_ERROR missing warning");
                else log("FORGET_WARNING_OK");
            }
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
            if (coverObj.showBattery) log("COVER_ERROR real battery in demo or unpaired state");
            coverObj.battery = 100;
            log("COVER_CREATED");
            state = 6;
        } else if (state === 6) {
            if (coverObj.activityFooter().indexOf("kcal") >= 0) log("COVER_ERROR calories");
            var percent = findNamed(coverObj, "coverPercent");
            if (!percent || percent.text !== "~100%" || percent.truncated)
                log("COVER_ERROR battery label");
            if (coverObj.latestNight && coverObj.sleepLine().indexOf("asleep") < 0)
                log("COVER_ERROR sleep duration");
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
