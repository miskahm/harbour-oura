#include "ouracontroller.h"
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <cassert>
#include <QTimer>
#include <QtDBus/QtDBus>
#include <cstdio>

static void writeFixture(const QString &path, const QByteArray &bytes) {
    QFile f(path);
    assert(f.open(QIODevice::WriteOnly));
    assert(f.write(bytes) == bytes.size());
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    assert(qEnvironmentVariableIsSet("OURA_TEST_BUS"));
    assert(!qgetenv("DBUS_SESSION_BUS_ADDRESS").isEmpty());
    assert(qgetenv("DBUS_SYSTEM_BUS_ADDRESS") == qgetenv("DBUS_SESSION_BUS_ADDRESS"));
    assert(qgetenv("XDG_DATA_HOME").startsWith(qgetenv("XDG_RUNTIME_DIR") + "/"));
    const QString mode = app.arguments().at(1);
    if (mode == "--oura-helper") {
        const auto cmd = app.arguments().at(2);
        if (cmd == "workout-hr" || cmd == "live-hr") {
            puts(cmd == "workout-hr" ? R"({"type":"sample","bpm":81,"ibi_ms":733})"
                                     : R"({"type":"sample","bpm":72,"ibi_ms":833})");
            fflush(stdout);
            return app.exec();
        }
        if (cmd == "features") {
            if (qEnvironmentVariableIsSet("OURA_TEST_FAIL")) {
                puts(R"({"ok":false,"error":{"message":"refused"}})");
                return 1;
            }
            const auto idx = app.arguments().indexOf("--changes");
            if (idx >= 0) {
                const auto changes = QJsonDocument::fromJson(app.arguments().at(idx+1).toUtf8()).object();
                assert(changes.size() == 2 && changes.value("11").toInt() == 1 && changes.value("3").toInt() == 1);
                puts(R"({"ok":true,"data":{"modes":{"11":1,"3":1}}})");
            } else {
                puts(R"({"ok":true,"data":{"modes":{"11":0,"3":0}}})");
            }
            return 0;
        }
        if (cmd == "sync") {
            if (qEnvironmentVariableIsSet("OURA_TEST_FAIL")) {
                puts(R"({"ok":false,"error":{"code":"timeout","message":"offline"}})");
                return 1;
            }
            puts(R"({"ok":true,"data":{"events_inserted":2,"battery_percent":0}})");
            return 0;
        }
        if (cmd == "summary" && qEnvironmentVariableIsSet("OURA_TEST_STEPS")) {
            puts(R"({"ok":true,"data":{"activity_daily":{"2026-12-24":{"steps":7200,"estimated_steps":7160,"step_windows":{"1798126200":3150}}}}})");
            return 0;
        }
        if (cmd == "summary" || cmd == "hourly-hr") {
            puts(R"({"ok":true,"data":{"device":{"serial":"TEST","battery_pct":42,"battery_fresh_hours":2}}})");
            return 0;
        }
        assert(cmd == "scan");
        puts(R"({"ok":true,"data":{"devices":[{"id":"hci1/dev_00_00_00_00_00_01","name":"QA Ring","rssi":-70}]}})");
        return 0;
    }
    if (mode == "workout") {
        using C = OuraController;
        writeFixture(C::settingsPath(), R"({"ringAddress":"synthetic","autoSync":false})");
        writeFixture(C::keyPath(), QByteArray(32, '0'));
        auto bus = QDBusConnection::sessionBus();
        const QString name = "harbour-routes.harbour-routes";
        auto until = [](std::function<bool()> done) {
            QElapsedTimer clock;
            clock.start();
            while (!done() && clock.elapsed() < 3000)
                QCoreApplication::processEvents(QEventLoop::AllEvents, 25);
            assert(done());
        };
        assert(bus.registerService(name));
        C c;
        c.initialize();
        until([&] { return c.workoutActive() && c.liveActive() && c.liveBpm() == 81; });
        assert(bus.unregisterService(name));
        until([&] { return !c.workoutActive() && !c.liveActive(); });
        c.startLiveHr(30);
        until([&] { return c.liveActive() && c.liveBpm() == 72; });
        assert(bus.registerService(name));
        until([&] { return c.workoutActive() && c.liveActive() && c.liveBpm() == 81; });
        c.stopLiveHr();
        until([&] { return !c.liveActive() && !c.workoutActive(); });
        assert(bus.unregisterService(name));
        assert(c.reviewActivity("1798126200", "confirmed:run"));
        assert(!c.reviewActivity("1798126200", "confirmed:invalid"));
        assert(c.activityReviews().value("1798126200").toString() == "confirmed:run");
        qputenv("OURA_TEST_STEPS", "1");
        writeFixture(C::dbPath(), {});
        c.refreshSummary();
        until([&] { return !c.busy() && c.summaryJson().contains("step_windows"); });
        auto steps = [&]() {
            return QJsonDocument::fromJson(c.summaryJson().toUtf8()).object()
                .value("activity_daily").toObject().value("2026-12-24").toObject().value("steps").toInt();
        };
        int changes = 0;
        QObject::connect(&c, &C::summaryJsonChanged, &c, [&] { ++changes; });
        assert(c.reviewActivity("1798126200", "dismissed"));
        assert(steps() == 7200 && changes == 0);
        assert(c.reviewActivity("1798126200", "confirmed:cycle"));
        assert(steps() == 4000 && changes == 1);
        assert(c.reviewActivity("1798126200", "confirmed:swim"));
        c.refreshSummary();
        until([&] { return !c.busy(); });
        assert(steps() == 4000 && changes == 1);
        assert(c.reviewActivity("1798126200", ""));
        assert(steps() == 7200 && changes == 2);
        c.setDemoMode(true);
        assert(c.activityReviews().isEmpty());
        assert(bus.registerService(name));
        QCoreApplication::processEvents();
        assert(!c.workoutActive() && !c.liveActive());
        return 0;
    }
    if (mode == "scheduler") {
        using C = OuraController;
        writeFixture(C::settingsPath(), QJsonDocument(QJsonObject{
            {"ringAddress", "synthetic"}, {"ringName", "Oura TEST"}
        }).toJson());
        writeFixture(C::keyPath(), QByteArray(32, '0'));
        C c;
        c.initialize();
        assert(c.autoSync() && !c.busy() && c.lastSync() == 0);
        c.setAutoSync(false);
        assert(!c.syncIfDue());
        c.setAutoSync(true);
        c.setDemoMode(true);
        assert(!c.syncIfDue());
        c.setDemoMode(false);
        auto waitIdle = [&]() {
            QEventLoop loop;
            QObject::connect(&c, &C::busyChanged, &loop, [&]() {
                if (!c.busy()) loop.quit();
            });
            QTimer::singleShot(5000, &loop, &QEventLoop::quit);
            loop.exec();
            assert(!c.busy());
        };
        QVariantMap modes;
        QObject::connect(&c, &C::featuresRead, &c, [&](const QVariantMap &data) { modes = data; });
        c.configureFeatures({});
        waitIdle();
        assert(modes.size() == 2 && modes.value("3").toInt() == 0);
        const QVariantMap enable = {{"11", 1}, {"3", 1}};
        c.configureFeatures(enable);
        waitIdle();
        assert(modes == enable && c.infoText().contains("verified"));
        qputenv("OURA_TEST_FAIL", "1");
        c.configureFeatures({{"3", 0}});
        waitIdle();
        assert(modes.isEmpty() && c.errorText().contains("Read the ring again"));
        qunsetenv("OURA_TEST_FAIL");
        c.refreshSummary();
        assert(c.syncIfDue() && c.busy() && !c.syncIfDue());
        waitIdle();
        assert(c.ringBattery() == 0 && c.batteryTime() > 0 && c.lastSync() > 0);
        assert(!c.syncIfDue());
        C reopened;
        reopened.initialize();
        assert(reopened.ringBattery() == 0 && reopened.lastSync() == c.lastSync());
        qputenv("OURA_TEST_FAIL", "1");
        assert(reopened.syncIfDue());
        QEventLoop retry;
        QObject::connect(&reopened, &C::busyChanged, &retry, [&]() {
            if (!reopened.busy()) retry.quit();
        });
        QTimer::singleShot(5000, &retry, &QEventLoop::quit);
        retry.exec();
        assert(!reopened.busy() && !reopened.syncIfDue());
        assert(reopened.lastSync() == c.lastSync() && reopened.ringBattery() == 0);
        assert(reopened.errorText().isEmpty() && reopened.infoText().contains("failed"));
        return 0;
    }
    if (mode == "recovery") {
        OuraController c;
        c.initialize();
        c.scanRings();
        assert(!c.forgetRing());
        QObject::connect(&c, &OuraController::busyChanged, [&]() {
            if (!c.busy()) app.quit();
        });
        QTimer::singleShot(5000, &app, &QCoreApplication::quit);
        app.exec();
        assert(!c.busy());
        assert(!c.removeStaleBond("hci1/dev_00_00_00_00_00_02"));
        assert(c.removeStaleBond("hci1/dev_00_00_00_00_00_01"));
        assert(c.scanResultsJson().isEmpty());
        return 0;
    }
    const bool success = mode == "paired" || mode == "absent" || mode == "keyOnly";
    const QString id = mode == "keyOnly" ? "" : "hci0/dev_00_00_00_00_00_01";
    using C = OuraController;
    writeFixture(C::settingsPath(), QJsonDocument(QJsonObject{
        {"ringAddress", id}, {"setupDone", true}
    }).toJson());
    writeFixture(C::keyPath(), QByteArray(32, '0'));
    C c;
    c.initialize();
    assert(c.hasKey());
    writeFixture(C::dbPath(), "history");
    assert(!c.removeStaleBond("hci1/dev_00_00_00_00_00_02"));
    assert(c.forgetRing() == success);
    assert(c.hasKey() == !success && QFile::exists(C::keyPath()) == !success);
    assert(c.ringAddress() == (success ? QString() : id));
    QFile db(C::dbPath());
    assert(db.open(QIODevice::ReadOnly) && db.readAll() == "history");
    QFile settings(C::settingsPath());
    assert(settings.open(QIODevice::ReadOnly));
    const auto saved = QJsonDocument::fromJson(settings.readAll()).object();
    assert(saved.value("setupDone").toBool() == !success);
    assert(saved.value("ringAddress").toString() == c.ringAddress());
}
