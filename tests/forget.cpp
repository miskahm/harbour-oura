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
        assert(app.arguments().at(2) == "scan");
        puts(R"({"ok":true,"data":{"devices":[{"id":"hci1/dev_00_00_00_00_00_01","name":"QA Ring","rssi":-70}]}})");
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
