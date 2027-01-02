#include "exchange.h"
#include <cstdio>
#include <cstring>

extern "C" int oura_helper_main();

#include <QDateTime>
#include <QtDBus/QtDBus>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QQmlContext>
#include <QQuickView>
#include <QScopedPointer>
#include <QStandardPaths>
#include <QTextStream>
#include <QTimer>
#include <sys/stat.h>
#include <sailfishapp.h>

#include "ouracontroller.h"

namespace {

// Mirror qWarning/qInfo output into <AppDataLocation>/debug.log while keeping
// stderr output for journald / adb logcat style capture.
void fileMessageHandler(QtMsgType type, const QMessageLogContext &, const QString &msg)
{
    static const QString path = OuraController::debugLogPath();
    const char lvl = type == QtDebugMsg ? 'D'
                   : type == QtInfoMsg ? 'I'
                   : type == QtWarningMsg ? 'W'
                   : type == QtCriticalMsg ? 'C'
                   : 'F';

    std::fprintf(stderr, "%c %s\n", lvl, msg.toLocal8Bit().constData());

    QFile f(path);
    const auto mode = f.size() >= 512 * 1024 ? QIODevice::Truncate : QIODevice::Append;
    if (f.open(mode | QIODevice::WriteOnly) &&
            f.setPermissions(QFile::ReadOwner | QFile::WriteOwner)) {
        QTextStream ts(&f);
        ts << QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd hh:mm:ss.zzz"))
           << ' ' << QChar(lvl) << ' ' << msg << '\n';
    }
}

} // namespace

int main(int argc, char *argv[])
{
    umask(0077);
    if (argc > 1 && std::strcmp(argv[1], "--oura-helper") == 0)
        return oura_helper_main();
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    app->setApplicationName(QStringLiteral("harbour-oura"));
    // Must match [X-Sailjail] OrganizationName/ApplicationName in the desktop
    // file so QStandardPaths::AppDataLocation resolves to the jail-visible
    // ~/.local/share/harbour-oura/harbour-oura.
    app->setOrganizationName(QStringLiteral("harbour-oura"));

    qInstallMessageHandler(fileMessageHandler);

    // Heap-allocated, parented to the app; exposed to QML as "oura".
    OuraController *controller = new OuraController(app.data());

    auto session = QDBusConnection::sessionBus();
    session.registerService("harbour-oura.harbour-oura");
    Exchange exchange(true);
    QScopedPointer<QQuickView> view(SailfishApp::createView());
    view->rootContext()->setContextProperty(QStringLiteral("oura"), controller);
    view->rootContext()->setContextProperty(QStringLiteral("exchange"), &exchange);

    view->setTitle(QStringLiteral("Oura"));
    const QUrl source = SailfishApp::pathTo(QStringLiteral("qml/harbour-oura.qml"));
    qInfo() << "startup: mainqml=" << source.toString()
            << "fileExists=" << QFile::exists(source.toLocalFile());
    view->setSource(source);
    view->show();

    // Let the QML root object load before touching persisted state.
    QTimer::singleShot(0, controller, [controller]() {
        controller->initialize();
    });

    return app->exec();
}