#include "exchange.h"
#include <cstdio>
#include <dlfcn.h>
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

// Sailjail exposes system libraries and the application data directory. Load
// the optional Python runtime only in a dedicated child, with a fixed script.
int runModelWorker(const char *resource)
{
    void *lib = dlopen("libpython3.11.so.1.0", RTLD_NOW | RTLD_GLOBAL);
    if (!lib) return 1;
    auto run = reinterpret_cast<int (*)(int, char **)>(dlsym(lib, "Py_BytesMain"));
    QFile script(QString::fromLatin1(resource));
    if (!run || !script.open(QIODevice::ReadOnly)) return 1;
    auto code = script.readAll();
    char name[] = "/usr/bin/harbour-oura";
    char isolated[] = "-I", noBytecode[] = "-B", noSite[] = "-S", command[] = "-c";
    char *args[] = {name, isolated, noBytecode, noSite, command, code.data(), nullptr};
    return run(6, args);
}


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
    if (argc == 2 && std::strcmp(argv[1], "--oura-cva-worker") == 0)
        return runModelWorker(":/worker/cardio_worker.py");
    if (argc == 2 && std::strcmp(argv[1], "--oura-step-worker") == 0)
        return runModelWorker(":/worker/step_worker.py");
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