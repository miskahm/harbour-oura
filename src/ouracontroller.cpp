#include "ouracontroller.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileDevice>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QProcess>
#include <QRegExp>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTextStream>
#include <QTimer>

namespace {

const qint64 kMaxHelperOutput = 16 * 1024 * 1024; // cap stdout buffering at 16 MiB

// Parse a JSON file (used for demo fixtures); returns false on any error.
bool readJsonFile(const QString &path, QJsonObject *out, QString *errorMessage)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) {
        *errorMessage = QStringLiteral("Cannot open %1").arg(path);
        return false;
    }
    QJsonParseError perr;
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &perr);
    if (perr.error != QJsonParseError::NoError || !doc.isObject()) {
        *errorMessage = QStringLiteral("Invalid JSON in %1").arg(path);
        return false;
    }
    *out = doc.object();
    return true;
}

} // namespace

// ---------------------------------------------------------------------------
// Pure helpers
// ---------------------------------------------------------------------------

QString OuraController::dataDir()
{
    QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    if (dir.isEmpty()) {
        dir = QDir::homePath() + QStringLiteral("/.local/share/harbour-oura");
    }
    QDir().mkpath(dir);
    return dir;
}

QString OuraController::dbPath()
{
    return dataDir() + QStringLiteral("/oura.db");
}

QString OuraController::keyPath()
{
    return dataDir() + QStringLiteral("/oura.key");
}

QString OuraController::settingsPath()
{
    return dataDir() + QStringLiteral("/settings.json");
}

QString OuraController::debugLogPath()
{
    return dataDir() + QStringLiteral("/debug.log");
}

QString OuraController::helperProgram()
{
    // 1. Explicit env override (handy for host testing).
    const QByteArray env = qgetenv("OURA_HELPER");
    if (!env.isEmpty()) {
        return QString::fromLocal8Bit(env);
    }
    // 2. Next to the app binary (dev builds / portable).
    const QString appDir =
        QCoreApplication::applicationDirPath() + QStringLiteral("/oura-sailfish-helper");
    if (QFile::exists(appDir)) {
        return appDir;
    }
    // 3. Installed location (RPM ships it under /usr/libexec).
    const QString libexec = QStringLiteral("/usr/libexec/harbour-oura/oura-sailfish-helper");
    if (QFile::exists(libexec)) {
        return libexec;
    }
    // 4. Fall back to a bare name so QProcess resolves it via PATH.
    return QStringLiteral("oura-sailfish-helper");
}

QString OuraController::tzOffsetArg()
{
    const double hours = QDateTime::currentDateTime().offsetFromUtc() / 3600.0;
    QString s = QString::number(hours, 'f', 2);
    if (s == QLatin1String("-0.00")) {
        s = QLatin1String("0.00");
    }
    return s;
}

bool OuraController::isValidHexKey(const QString &trimmed)
{
    if (trimmed.length() != 32) {
        return false;
    }
    static const QRegExp hexRe(QStringLiteral("^[0-9a-fA-F]{32}$"));
    return hexRe.exactMatch(trimmed);
}

bool OuraController::parseEnvelope(const QByteArray &stdoutData,
                                   QJsonObject *data, QString *errorMessage)
{
    const QByteArray trimmed = stdoutData.trimmed();
    if (trimmed.isEmpty()) {
        *errorMessage = QStringLiteral("Helper produced no output");
        return false;
    }
    QJsonParseError perr;
    const QJsonDocument doc = QJsonDocument::fromJson(trimmed, &perr);
    if (perr.error != QJsonParseError::NoError || !doc.isObject()) {
        *errorMessage = QStringLiteral("Helper returned invalid JSON");
        return false;
    }
    const QJsonObject obj = doc.object();
    if (obj.value(QStringLiteral("ok")).toBool()) {
        *data = obj.value(QStringLiteral("data")).toObject();
        return true;
    }
    const QJsonObject err = obj.value(QStringLiteral("error")).toObject();
    QString msg = err.value(QStringLiteral("message")).toString();
    if (msg.isEmpty()) {
        msg = QStringLiteral("Unknown error");
    }
    *errorMessage = msg;
    return false;
}

QString OuraController::compactJson(const QJsonObject &object)
{
    return QString::fromUtf8(QJsonDocument(object).toJson(QJsonDocument::Compact));
}

// ---------------------------------------------------------------------------
// Construction
// ---------------------------------------------------------------------------

OuraController::OuraController(QObject *parent)
    : QObject(parent)
{
}

OuraController::~OuraController()
{
    if (m_process) {
        m_process->kill();
        m_process->deleteLater();
        m_process = nullptr;
    }
    if (m_liveProcess) {
        m_liveProcess->kill();
        m_liveProcess->deleteLater();
        m_liveProcess = nullptr;
    }
}

// ---------------------------------------------------------------------------
// Settings persistence (settings.json)
// ---------------------------------------------------------------------------

void OuraController::loadSettings()
{
    // Defaults per contract.
    m_demoMode = false;
    m_rotateCover = true;
    m_ringAddress.clear();
    m_ringName.clear();
    m_hourlyDays = 7;

    QFile f(settingsPath());
    if (f.open(QIODevice::ReadOnly)) {
        QJsonParseError perr;
        const QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &perr);
        if (perr.error == QJsonParseError::NoError && doc.isObject()) {
            const QJsonObject o = doc.object();
            m_rotateCover = o.value(QStringLiteral("rotateCover")).toBool(true);
            const QJsonValue demo = o.value(QStringLiteral("demoMode"));
            if (demo.isBool()) {
                m_demoMode = demo.toBool();
            }
            const QJsonValue addr = o.value(QStringLiteral("ringAddress"));
            if (addr.isString()) {
                m_ringAddress = addr.toString();
            }
            const QJsonValue name = o.value(QStringLiteral("ringName"));
            if (name.isString()) {
                m_ringName = name.toString();
            }
            const QJsonValue days = o.value(QStringLiteral("hourlyDays"));
            if (days.isDouble()) {
                m_hourlyDays = days.toInt();
            }
        } else {
            qWarning() << "settings.json unparseable, using defaults:" << perr.errorString();
        }
    }
    m_hourlyDays = qBound(1, m_hourlyDays, 90);
    updateHasKey();
}

void OuraController::saveSettings()
{
    QJsonObject o;
    o.insert(QStringLiteral("demoMode"), m_demoMode);
    o.insert(QStringLiteral("rotateCover"), m_rotateCover);
    o.insert(QStringLiteral("ringAddress"), m_ringAddress);
    o.insert(QStringLiteral("ringName"), m_ringName);
    o.insert(QStringLiteral("hourlyDays"), m_hourlyDays);

    QSaveFile f(settingsPath()); // atomic: write temp + rename on commit
    if (!f.open(QIODevice::WriteOnly | QIODevice::Text)) {
        qWarning() << "Cannot open settings file for writing:" << f.errorString();
        return;
    }
    QTextStream ts(&f);
    ts << QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Indented));
    if (!f.commit()) {
        qWarning() << "Cannot persist settings:" << f.errorString();
    }
}

void OuraController::updateHasKey()
{
    bool key = false;
    QFile f(keyPath());
    if (f.exists()) {
        key = f.size() > 0;
    }
    if (key != m_hasKey) {
        m_hasKey = key;
        emit hasKeyChanged();
    }
}

bool OuraController::keyFileUsable() const
{
    QFile f(keyPath());
    return f.exists() && f.size() > 0;
}

// ---------------------------------------------------------------------------
// Property setters (check + emit)
// ---------------------------------------------------------------------------

void OuraController::setBusy(bool busy)
{
    if (m_busy != busy) {
        m_busy = busy;
        emit busyChanged();
    }
}

void OuraController::setBusyText(const QString &text)
{
    if (m_busyText != text) {
        m_busyText = text;
        emit busyTextChanged();
    }
}

void OuraController::setErrorText(const QString &text)
{
    if (m_errorText != text) {
        m_errorText = text;
        emit errorTextChanged();
    }
}

void OuraController::setInfoText(const QString &text)
{
    if (m_infoText != text) {
        m_infoText = text;
        emit infoTextChanged();
    }
}

void OuraController::setSummaryJson(const QString &json)
{
    if (m_summaryJson != json) {
        m_summaryJson = json;
        emit summaryJsonChanged();
    }
}

void OuraController::setHourlyHrJson(const QString &json)
{
    if (m_hourlyHrJson != json) {
        m_hourlyHrJson = json;
        emit hourlyHrChanged();
    }
}

void OuraController::setRingInfoJson(const QString &json)
{
    if (m_ringInfoJson != json) {
        m_ringInfoJson = json;
        emit ringInfoJsonChanged();
    }
}

void OuraController::setScanResultsJson(const QString &json)
{
    if (m_scanResultsJson != json) {
        m_scanResultsJson = json;
        emit scanResultsJsonChanged();
    }
}

void OuraController::setDemoModeProperty(bool enabled)
{
    if (m_demoMode != enabled) {
        m_demoMode = enabled;
        emit demoModeChanged();
    }
}

void OuraController::setRingAddressProperty(const QString &address)
{
    if (m_ringAddress != address) {
        m_ringAddress = address;
        emit ringAddressChanged();
    }
}

void OuraController::setRingNameProperty(const QString &name)
{
    if (m_ringName != name) {
        m_ringName = name;
        emit ringNameChanged();
    }
}

void OuraController::setHourlyDaysProperty(int days)
{
    if (m_hourlyDays != days) {
        m_hourlyDays = days;
        emit hourlyDaysChanged();
    }
}

void OuraController::setLiveActive(bool active)
{
    if (m_liveActive != active) {
        m_liveActive = active;
        emit liveActiveChanged();
    }
}

void OuraController::setLiveBpm(int bpm)
{
    if (m_liveBpm != bpm) {
        m_liveBpm = bpm;
        emit liveBpmChanged();
    }
}

void OuraController::setLiveIbiMs(int ibiMs)
{
    if (m_liveIbiMs != ibiMs) {
        m_liveIbiMs = ibiMs;
        emit liveIbiMsChanged();
    }
}

// ---------------------------------------------------------------------------
// Helper queue: at most one queued helper process at a time
// ---------------------------------------------------------------------------

void OuraController::enqueueTask(const HelperTask &task)
{
    HelperTask t = task;
    t.generation = m_generation;
    m_queue.append(t);
    pumpQueue();
}

void OuraController::pumpQueue()
{
    if (m_process || m_queue.isEmpty()) {
        return; // one at a time; the finished handler pumps again
    }
    m_currentTask = m_queue.takeFirst();
    m_currentGeneration = m_currentTask.generation;
    m_resultDelivered = false;
    m_outBuf.clear();
    m_errBuf.clear();

    setBusy(true);
    setBusyText(m_currentTask.busyText);

    QProcess *proc = new QProcess(this);
    m_process = proc;

    connect(proc, &QProcess::readyReadStandardOutput, this, [this, proc]() {
        if (m_outBuf.size() < kMaxHelperOutput) {
            m_outBuf += proc->readAllStandardOutput();
        }
    });
    connect(proc, &QProcess::readyReadStandardError, this, [this, proc]() {
        if (m_errBuf.size() < kMaxHelperOutput) {
            m_errBuf += proc->readAllStandardError();
        }
    });
    // NOTE: QProcess::errorOccurred only exists since Qt 5.14; Sailfish 5.2
    // ships Qt 5.6 where the signal is still called `error`. The static_cast
    // keeps this compiling on both (and silences 5.15 overload quirks).
    connect(proc, static_cast<void (QProcess::*)(QProcess::ProcessError)>(&QProcess::error),
            this, [this, proc](QProcess::ProcessError e) {
                if (e == QProcess::FailedToStart && !m_resultDelivered) {
                    m_resultDelivered = true;
                    deliverTaskResult(false, QJsonObject(),
                                      QStringLiteral("Helper could not start (%1). Is the helper "
                                                     "installed? Looked for: %2")
                                              .arg(proc->errorString(), helperProgram()));
                }
            });
    connect(proc, static_cast<void (QProcess::*)(int, QProcess::ExitStatus)>(&QProcess::finished),
            this, [this, proc](int exitCode, QProcess::ExitStatus status) {
                handleQueueProcessFinished(proc, exitCode, status);
            });

    proc->start(helperProgram(), m_currentTask.args);
}

void OuraController::deliverTaskResult(bool ok, const QJsonObject &data, const QString &error)
{
    if (m_currentTask.generation != m_generation) {
        return; // aborted (e.g. forgetRing)
    }
    if (m_currentTask.onResult) {
        m_currentTask.onResult(ok, data, error);
    }
}

void OuraController::handleQueueProcessFinished(QProcess *proc, int exitCode,
                                                QProcess::ExitStatus status)
{
    const int generation = m_currentGeneration;

    if (!m_resultDelivered && generation == m_generation) {
        m_resultDelivered = true;

        // Helper diagnostics go to stderr; forward them to debug.log.
        if (!m_errBuf.isEmpty()) {
            qWarning().noquote()
                << "helper stderr:" << QString::fromUtf8(m_errBuf).trimmed();
        }

        QJsonObject data;
        QString error;
        bool ok = parseEnvelope(m_outBuf, &data, &error);
        if (status == QProcess::CrashExit) {
            ok = false;
            error = QStringLiteral("Helper crashed (exit %1)").arg(exitCode);
        } else if (!ok && exitCode != 0 &&
                   (error == QLatin1String("Helper produced no output") ||
                    error == QLatin1String("Helper returned invalid JSON"))) {
            error += QStringLiteral(" (exit %1)").arg(exitCode);
        }
        deliverTaskResult(ok, data, error);
    }

    if (proc == m_process) {
        proc->deleteLater();
        m_process = nullptr;
    }

    if (generation != m_generation) {
        // Work was aborted; queue was cleared by the aborting call.
        m_queue.clear();
        setBusy(false);
        setBusyText(QString());
        return;
    }

    // Chain: queued follow-ups (e.g. sync -> summary/hourly/info) keep busy true.
    pumpQueue();
    if (!m_process) {
        setBusy(false);
        setBusyText(QString());
    }
}

// ---------------------------------------------------------------------------
// Internal helper tasks (shared by refresh* methods and syncNow chaining)
// ---------------------------------------------------------------------------

void OuraController::runSummaryTask()
{
    HelperTask task;
    task.busyText = QStringLiteral("Loading summary...");
    task.args << QStringLiteral("summary")
              << QStringLiteral("--db") << dbPath()
              << QStringLiteral("--tz-offset") << tzOffsetArg();
    task.onResult = [this](bool ok, const QJsonObject &data, const QString &error) {
        // A refresh may finish after the user switched to sample data.
        if (m_demoMode) {
            return;
        }
        if (ok) {
            setSummaryJson(compactJson(data));
        } else {
            setSummaryJson(QString());
            if (error.contains(QLatin1String("no decoded events"), Qt::CaseInsensitive)) {
                setInfoText(QStringLiteral("No decoded events yet - sync your ring"));
            } else {
                setErrorText(error);
            }
        }
    };
    enqueueTask(task);
}

void OuraController::runHourlyTask()
{
    HelperTask task;
    task.busyText = QStringLiteral("Loading history...");
    task.args << QStringLiteral("hourly-hr")
              << QStringLiteral("--db") << dbPath()
              << QStringLiteral("--tz-offset") << tzOffsetArg()
              << QStringLiteral("--days") << QString::number(m_hourlyDays);
    task.onResult = [this](bool ok, const QJsonObject &data, const QString &error) {
        // A refresh may finish after the user switched to sample data.
        if (m_demoMode) {
            return;
        }
        if (ok) {
            setHourlyHrJson(compactJson(data));
        } else {
            setHourlyHrJson(QString());
            if (error.contains(QLatin1String("no decoded events"), Qt::CaseInsensitive)) {
                setInfoText(QStringLiteral("No decoded events yet - sync your ring"));
            } else {
                setErrorText(error);
            }
        }
    };
    enqueueTask(task);
}

void OuraController::runInfoTask()
{
    HelperTask task;
    task.busyText = QStringLiteral("Reading ring info...");
    task.args << QStringLiteral("info")
              << QStringLiteral("--address") << m_ringAddress;
    if (keyFileUsable()) {
        task.args << QStringLiteral("--key-file") << keyPath();
    }
    task.args << QStringLiteral("--timeout") << QStringLiteral("20");
    task.onResult = [this](bool ok, const QJsonObject &data, const QString &error) {
        if (ok) {
            setRingInfoJson(compactJson(data));
        } else {
            setErrorText(error);
        }
    };
    enqueueTask(task);
}

void OuraController::loadDemoSummary()
{
    QJsonObject obj;
    QString error;
    if (!readJsonFile(QStringLiteral(":/fixtures/demo_summary.json"), &obj, &error)) {
        setErrorText(QStringLiteral("Demo fixture unavailable: %1").arg(error));
        return;
    }
    setSummaryJson(compactJson(obj));
}

void OuraController::loadDemoHourly()
{
    QJsonObject obj;
    QString error;
    if (!readJsonFile(QStringLiteral(":/fixtures/demo_hourly_hr.json"), &obj, &error)) {
        setErrorText(QStringLiteral("Demo fixture unavailable: %1").arg(error));
        return;
    }
    setHourlyHrJson(compactJson(obj));
}

// ---------------------------------------------------------------------------
// Public API (Q_INVOKABLE)
// ---------------------------------------------------------------------------

void OuraController::initialize()
{
    loadSettings();
    emit rotateCoverChanged();
    emit demoModeChanged();
    emit ringAddressChanged();
    emit ringNameChanged();
    emit hourlyDaysChanged();
    updateHasKey();

    qInfo() << "initialize: demoMode=" << m_demoMode << "hasKey=" << m_hasKey
            << "ringAddress=" << m_ringAddress << "db=" << dbPath()
            << "helper=" << helperProgram();

    if (m_demoMode) {
        loadDemoSummary();
        loadDemoHourly();
    } else if (QFile::exists(dbPath())) {
        // Offline refresh only; never auto-connect to BLE on startup.
        runSummaryTask();
        runHourlyTask();
    }
}

void OuraController::refreshSummary()
{
    setErrorText(QString());
    if (m_demoMode) {
        loadDemoSummary();
        return;
    }
    if (!QFile::exists(dbPath())) {
        setSummaryJson(QString());
        setInfoText(QStringLiteral("No synced data yet"));
        return;
    }
    runSummaryTask();
}

void OuraController::refreshHourlyHr()
{
    setErrorText(QString());
    if (m_demoMode) {
        loadDemoHourly();
        return;
    }
    if (!QFile::exists(dbPath())) {
        setHourlyHrJson(QString());
        setInfoText(QStringLiteral("No synced data yet"));
        return;
    }
    runHourlyTask();
}

void OuraController::scanRings()
{
    setErrorText(QString());
    HelperTask task;
    task.busyText = QStringLiteral("Scanning...");
    task.args << QStringLiteral("scan") << QStringLiteral("--timeout") << QStringLiteral("12");
    task.onResult = [this](bool ok, const QJsonObject &data, const QString &error) {
        if (!ok) {
            setErrorText(error);
            return;
        }
        setScanResultsJson(compactJson(data));
        const QJsonArray devices = data.value(QStringLiteral("devices")).toArray();
        if (devices.isEmpty()) {
            setInfoText(QStringLiteral("No Oura rings found nearby"));
        } else {
            setInfoText(QStringLiteral("%1 ring(s) found nearby").arg(devices.size()));
        }
    };
    enqueueTask(task);
}

void OuraController::pairRing(const QString &address, const QString &name)
{
    setErrorText(QString());
    const QString addr = address.trimmed();
    if (addr.isEmpty()) {
        setErrorText(QStringLiteral("Ring address is required"));
        return;
    }

    HelperTask task;
    task.busyText = QStringLiteral("Pairing...");
    // The helper reuses an existing key file or generates + saves one (0600).
    task.args << QStringLiteral("pair")
              << QStringLiteral("--address") << addr
              << QStringLiteral("--key-file") << keyPath()
              << QStringLiteral("--timeout") << QStringLiteral("20");
    task.onResult = [this, addr, name](bool ok, const QJsonObject &data, const QString &error) {
        if (!ok) {
            QString msg = error;
            if (msg.contains(QLatin1String("auth"), Qt::CaseInsensitive)) {
                msg += QStringLiteral(" Hint: factory-reset the ring, then pair again.");
            }
            setErrorText(msg);
            return;
        }
        setRingAddressProperty(addr);
        const QString trimmedName = name.trimmed();
        setRingNameProperty(trimmedName.isEmpty() ? QStringLiteral("Oura Ring") : trimmedName);
        setRingInfoJson(compactJson(data));
        updateHasKey(); // helper saved oura.key
        saveSettings();
        if (data.value(QStringLiteral("authenticated")).toBool()) {
            setInfoText(QStringLiteral("Paired with Oura Ring"));
        } else {
            setErrorText(QStringLiteral(
                "Paired, but authentication failed. Factory-reset the ring and pair again."));
        }
    };
    enqueueTask(task);
}

void OuraController::refreshInfo()
{
    setErrorText(QString());
    if (m_ringAddress.isEmpty()) {
        setErrorText(QStringLiteral("Scan and pair your ring first"));
        return;
    }
    runInfoTask();
}

void OuraController::syncNow()
{
    setErrorText(QString());
    if (m_ringAddress.isEmpty()) {
        setErrorText(QStringLiteral("Scan and pair your ring first"));
        return;
    }
    if (!keyFileUsable()) {
        setErrorText(QStringLiteral("Import or create a ring key first"));
        return;
    }

    HelperTask task;
    task.busyText = QStringLiteral("Syncing...");
    task.args << QStringLiteral("sync")
              << QStringLiteral("--address") << m_ringAddress
              << QStringLiteral("--key-file") << keyPath()
              << QStringLiteral("--db") << dbPath()
              << QStringLiteral("--timeout") << QStringLiteral("20");
    task.onResult = [this](bool ok, const QJsonObject &data, const QString &error) {
        if (!ok) {
            QString msg = error;
            if (msg.contains(QLatin1String("auth"), Qt::CaseInsensitive)) {
                msg += QStringLiteral(" Hint: factory-reset the ring and pair again, "
                                      "or import the ring key from Settings.");
            }
            setErrorText(msg);
            return;
        }
        const QJsonValue inserted = data.value(QStringLiteral("events_inserted"));
        int count = inserted.isDouble() ? inserted.toInt()
                                        : data.value(QStringLiteral("events_received")).toInt();
        setInfoText(QStringLiteral("Synced %1 new events").arg(count));
        // Chained offline refreshes; queued while sync's result is delivered,
        // so `busy` stays true across the whole chain.
        if (!m_demoMode) {
            runSummaryTask();
            runHourlyTask();
        }
        runInfoTask();
    };
    enqueueTask(task);
}

bool OuraController::saveAuthKey(const QString &hex)
{
    setErrorText(QString());
    const QString trimmed = hex.trimmed();
    if (!isValidHexKey(trimmed)) {
        setErrorText(QStringLiteral("Auth key must be exactly 32 hexadecimal characters"));
        return false;
    }

    QSaveFile f(keyPath()); // atomic write
    if (!f.open(QIODevice::WriteOnly | QIODevice::Text)) {
        setErrorText(QStringLiteral("Cannot write key file: %1").arg(f.errorString()));
        return false;
    }
    f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner); // 0600
    QTextStream ts(&f);
    ts << trimmed.toLower() << '\n';
    if (!f.commit()) {
        setErrorText(QStringLiteral("Cannot save key file: %1").arg(f.errorString()));
        return false;
    }

    updateHasKey();
    setInfoText(QStringLiteral("Auth key imported"));
    return true;
}

void OuraController::forgetRing()
{
    // Stop all helper activity; queued results are discarded via generation bump.
    stopLiveHr();
    ++m_generation;
    m_queue.clear();
    if (m_process) {
        m_process->kill();
    }

    QFile::remove(keyPath()); // keep oura.db (documented in README/PLAN)
    setRingAddressProperty(QString());
    setRingNameProperty(QString());
    setRingInfoJson(QString());
    setScanResultsJson(QString());
    setSummaryJson(QString());
    setHourlyHrJson(QString());
    setLiveBpm(0);
    setLiveIbiMs(0);
    updateHasKey();
    saveSettings();
    setErrorText(QString());
    setInfoText(QStringLiteral("Ring forgotten"));
    qInfo() << "forgetRing: key removed, DB kept at" << dbPath();
}

void OuraController::startLiveHr(int seconds)
{
    setErrorText(QString());
    if (m_busy) {
        setErrorText(QStringLiteral("Wait for the current operation to finish"));
        return;
    }
    if (m_ringAddress.isEmpty()) {
        setErrorText(QStringLiteral("Scan and pair your ring first"));
        return;
    }

    stopLiveHr(); // never run two live streams

    const int secs = qBound(5, seconds, 120);

    if (!m_liveProcess) {
        m_liveProcess = new QProcess(this);
        connect(m_liveProcess, &QProcess::readyReadStandardOutput, this, [this]() {
            m_liveBuffer += m_liveProcess->readAllStandardOutput();
            int idx;
            while ((idx = m_liveBuffer.indexOf('\n')) >= 0) {
                const QByteArray line = m_liveBuffer.left(idx);
                m_liveBuffer.remove(0, idx + 1);
                processLiveLine(line);
            }
        });
        connect(m_liveProcess, &QProcess::readyReadStandardError, this, [this]() {
            const QByteArray err = m_liveProcess->readAllStandardError();
            if (!err.isEmpty()) {
                qWarning().noquote() << "live-hr stderr:" << QString::fromUtf8(err).trimmed();
            }
        });
        connect(m_liveProcess,
                static_cast<void (QProcess::*)(QProcess::ProcessError)>(&QProcess::error),
                this, [this](QProcess::ProcessError e) {
                    if (e == QProcess::FailedToStart) {
                        setErrorText(QStringLiteral("Helper could not start (%1)").arg(
                            m_liveProcess->errorString()));
                        setLiveActive(false);
                    }
                });
        connect(m_liveProcess,
                static_cast<void (QProcess::*)(int, QProcess::ExitStatus)>(&QProcess::finished),
                this, [this](int exitCode, QProcess::ExitStatus status) {
                    setLiveActive(false);
                    m_liveBuffer.clear();
                    if (status == QProcess::CrashExit) {
                        qWarning() << "live-hr crashed, exit code" << exitCode;
                    }
                });
    }

    QStringList args;
    args << QStringLiteral("live-hr")
         << QStringLiteral("--address") << m_ringAddress;
    if (keyFileUsable()) {
        args << QStringLiteral("--key-file") << keyPath();
    }
    args << QStringLiteral("--db") << dbPath()
         << QStringLiteral("--seconds") << QString::number(secs)
         << QStringLiteral("--timeout") << QStringLiteral("20");

    m_liveBuffer.clear();
    setLiveBpm(0);
    setLiveIbiMs(0);
    setLiveActive(true);
    qInfo() << "startLiveHr:" << secs << "seconds, address" << m_ringAddress;
    m_liveProcess->start(helperProgram(), args);
}

void OuraController::stopLiveHr()
{
    if (m_liveProcess &&
        (m_liveProcess->state() == QProcess::Running ||
         m_liveProcess->state() == QProcess::Starting)) {
        m_liveProcess->kill(); // finishing handler resets liveActive; no error set
    }
    setLiveActive(false);
    m_liveBuffer.clear();
}

void OuraController::clearError()
{
    setErrorText(QString());
}

void OuraController::setDemoMode(bool enabled)
{
    setErrorText(QString());
    setDemoModeProperty(enabled);
    saveSettings();

    if (enabled) {
        loadDemoSummary();
        loadDemoHourly();
        setInfoText(QStringLiteral("Demo mode: showing bundled sample data"));
    } else {
        setSummaryJson(QString());
        setHourlyHrJson(QString());
        setInfoText(QString());
        if (QFile::exists(dbPath())) {
            runSummaryTask();
            runHourlyTask();
        } else {
            setInfoText(QStringLiteral("No synced data yet"));
        }
    }
}

void OuraController::setRotateCover(bool enabled)
{
    if (m_rotateCover != enabled) {
        m_rotateCover = enabled;
        saveSettings();
        emit rotateCoverChanged();
    }
}

void OuraController::setHourlyDays(int days)
{
    setErrorText(QString());
    setHourlyDaysProperty(qBound(1, days, 90));
    saveSettings();
    refreshHourlyHr();
}

void OuraController::processLiveLine(const QByteArray &line)
{
    const QByteArray trimmed = line.trimmed();
    if (trimmed.isEmpty()) {
        return;
    }
    QJsonParseError perr;
    const QJsonDocument doc = QJsonDocument::fromJson(trimmed, &perr);
    if (perr.error != QJsonParseError::NoError || !doc.isObject()) {
        qWarning() << "live-hr: unparseable line:" << QString::fromUtf8(trimmed);
        return;
    }
    const QJsonObject obj = doc.object();
    const QString type = obj.value(QStringLiteral("type")).toString();
    if (type == QLatin1String("sample")) {
        setLiveBpm(obj.value(QStringLiteral("bpm")).toInt());
        setLiveIbiMs(obj.value(QStringLiteral("ibi_ms")).toInt());
    } else if (type == QLatin1String("error")) {
        QString msg = obj.value(QStringLiteral("message")).toString();
        if (msg.isEmpty()) {
            msg = QStringLiteral("Live heart rate failed");
        }
        setErrorText(msg);
        setLiveActive(false);
    } else if (type == QLatin1String("done")) {
        setInfoText(QStringLiteral("Live heart rate ended (%1 samples)")
                        .arg(obj.value(QStringLiteral("samples")).toInt()));
    }
    // "started" and unknown types are ignored.
}