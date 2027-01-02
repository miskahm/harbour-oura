#include "ouracontroller.h"
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <cassert>
#include <QTimer>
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
        if (cmd == "sync") {
            if (qEnvironmentVariableIsSet("OURA_TEST_FAIL")) {
                puts(R"({"ok":false,"error":{"code":"timeout","message":"offline"}})");
                return 1;
            }
            puts(R"({"ok":true,"data":{"events_inserted":2,"battery_percent":0}})");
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
