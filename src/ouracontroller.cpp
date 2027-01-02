#include "ouracontroller.h"
#include "stepadjustment.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QtDBus/QtDBus>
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

static void startHelper(QProcess *process, QStringList args)
{
    args.prepend(QStringLiteral("--oura-helper"));
    process->start(QCoreApplication::applicationFilePath(), args);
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
    m_retry.setInterval(10000);
    connect(&m_retry, &QTimer::timeout, this, &OuraController::tryWorkout);
    m_stale.setSingleShot(true);
    connect(&m_stale, &QTimer::timeout, this, [this] {
        setLiveBpm(0);
        setLiveIbiMs(0);
    });
    m_watchdog.setSingleShot(true);
    connect(&m_watchdog, &QTimer::timeout, this, &OuraController::endStream);
    m_forceStop.setSingleShot(true);
    connect(&m_forceStop, &QTimer::timeout, this, [this] {
        if (m_liveProcess) m_liveProcess->kill();
    });
}

OuraController::~OuraController()
{
    if (m_process) {
        disconnect(m_process, nullptr, this, nullptr);
        m_process->kill();
        m_process->deleteLater();
        m_process = nullptr;
    }
    if (m_liveProcess) {
        disconnect(m_liveProcess, nullptr, this, nullptr);
        m_workoutActive = false;
        m_liveProcess->terminate();
        if (!m_liveProcess->waitForFinished(2500)) m_liveProcess->kill();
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
    m_stepGoal = 10000;
    m_ringAddress.clear();
    m_ringName.clear();
    m_hourlyDays = 7;

    QFile f(settingsPath());
    if (f.open(QIODevice::ReadOnly)) {
        QJsonParseError perr;
        const QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &perr);
        if (perr.error == QJsonParseError::NoError && doc.isObject()) {
            const QJsonObject o = doc.object();
            m_activityReviews = o.value("activityReviews").toObject().toVariantMap();
            m_cvaProfile = o.value("cvaProfile").toObject().toVariantMap();
            m_autoSync = o.value("autoSync").toBool(true);
            m_setupDone = o.value(QStringLiteral("setupDone")).toBool();
            m_rotateCover = o.value(QStringLiteral("rotateCover")).toBool(true);
            m_restMode = o.value(QStringLiteral("restMode")).toBool();
            m_hideCalories = o.value(QStringLiteral("hideCalories")).toBool();
            const int bpm = o.value(QStringLiteral("maxHeartRate")).toInt();
            m_maxHeartRate = bpm >= 1 && bpm <= 999 ? bpm : 0;
            const int goal = o.value(QStringLiteral("stepGoal")).toInt();
            if (goal > 0) {
                m_stepGoal = goal;
            }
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
            if (!m_ringAddress.isEmpty() && keyFileUsable()) {
                m_lastSync = qint64(o.value("lastSync").toDouble());
                rememberBattery(o.value("ringBattery").toInt(-1),
                                qint64(o.value("batteryTime").toDouble()));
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

bool OuraController::saveSettings()
{
    QJsonObject o;
    if (!m_activityReviews.isEmpty()) o.insert("activityReviews", QJsonObject::fromVariantMap(m_activityReviews));
    if (!m_cvaProfile.isEmpty()) o.insert("cvaProfile", QJsonObject::fromVariantMap(m_cvaProfile));
    o.insert("autoSync", m_autoSync);
    if (m_lastSync > 0) o.insert("lastSync", double(m_lastSync));
    o.insert(QStringLiteral("setupDone"), m_setupDone);
    o.insert(QStringLiteral("demoMode"), m_demoMode);
    o.insert(QStringLiteral("rotateCover"), m_rotateCover);
    o.insert(QStringLiteral("restMode"), m_restMode);
    o.insert(QStringLiteral("hideCalories"), m_hideCalories);
    o.insert(QStringLiteral("maxHeartRate"), m_maxHeartRate);
    o.insert(QStringLiteral("stepGoal"), m_stepGoal);
    o.insert(QStringLiteral("ringAddress"), m_ringAddress);
    o.insert(QStringLiteral("ringName"), m_ringName);
    if (!m_ringAddress.isEmpty() && m_ringBattery >= 0) {
        o.insert("ringBattery", m_ringBattery);
        o.insert("batteryTime", double(m_batteryTime));
    }
    o.insert(QStringLiteral("hourlyDays"), m_hourlyDays);

    QSaveFile f(settingsPath());
    const QByteArray bytes = QJsonDocument(o).toJson(QJsonDocument::Indented);
    if (!f.open(QIODevice::WriteOnly) || !f.setPermissions(QFile::ReadOwner | QFile::WriteOwner)
            || f.write(bytes) != bytes.size() || !f.commit()) {
        setErrorText(tr("Could not save settings."));
        return false;
    }
    return true;
}

bool OuraController::reviewActivity(const QString &id, const QString &decision)
{
    if (!QRegExp("[0-9]{10}").exactMatch(id)
            || (!decision.isEmpty() && !QRegExp("confirmed(:(walk|run|cycle|strength|other|swim))?|dismissed").exactMatch(decision))
            || (!m_demoMode && !m_hasKey)) return false;
    auto &reviews = m_demoMode ? m_demoReviews : m_activityReviews;
    const QString prior = reviews.value(id).toString();
    if (decision == prior) return true;
    bool recalculate = excludesSteps(prior) != excludesSteps(decision);
    const auto previous = reviews;
    if (decision.isEmpty()) reviews.remove(id);
    else reviews.insert(id, decision);
    // UTC start seconds sort chronologically. Bound storage across syncs.
    while (reviews.size() > 256) {
        recalculate |= excludesSteps(reviews.constBegin().value().toString());
        reviews.erase(reviews.begin());
    }
    if (!m_demoMode && !saveSettings()) {
        reviews = previous;
        return false;
    }
    emit activityReviewsChanged();
    if (recalculate && !m_summaryJson.isEmpty()) {
        auto summary = QJsonDocument::fromJson(m_summaryJson.toUtf8()).object();
        if (adjustReviewedSteps(summary, reviews)) setSummaryJson(compactJson(summary));
    }
    return true;
}

bool OuraController::saveCvaProfile(const QVariantMap &values)
{
    if (m_demoMode || m_busy || m_liveActive || m_workoutActive) return false;
    QVariantMap next;
    if (!values.isEmpty()) {
        const auto v = QJsonObject::fromVariantMap(values);
        const auto sex = v.value("sex").toString();
        const int age = v.value("age").toInt();
        const int height = v.value("heightCm").toInt();
        const int size = v.value("ringSize").toInt();
        const double weight = v.value("weightKg").toDouble();
        if ((sex != "M" && sex != "F") || age < 15 || age > 120 || height < 110
                || height > 250 || size < 4 || size > 15 || !(weight >= 0 && weight < 1000)) {
            setErrorText(tr("Check the cardiovascular profile values."));
            return false;
        }
        next = {{"sex", sex}, {"age", age}, {"heightCm", height}, {"ringSize", size}};
        if (weight > 0) {
            next.insert("weightKg", weight);
            if (v.value("useForEstimates").toBool()) next.insert("useForEstimates", true);
        }
    }
    const auto previous = m_cvaProfile;
    m_cvaProfile = next;
    if (!saveSettings()) {
        m_cvaProfile = previous;
        return false;
    }
    clearCardioResult();
    emit cvaProfileChanged();
    setErrorText(QString());
    if (m_hasKey && QFile::exists(dbPath())) runSummaryTask();
    return true;
}

void OuraController::clearCardioResult()
{
    auto summary = QJsonDocument::fromJson(m_summaryJson.toUtf8()).object();
    if (summary.contains("cardio")) {
        summary.remove("cardio");
        setSummaryJson(compactJson(summary));
    }
}

void OuraController::setRestMode(bool enabled)
{
    if (enabled == m_restMode) return;
    m_restMode = enabled;
    if (!saveSettings()) m_restMode = !enabled;
    emit activityPreferencesChanged();
}

void OuraController::setHideCalories(bool enabled)
{
    if (enabled == m_hideCalories) return;
    m_hideCalories = enabled;
    if (!saveSettings()) m_hideCalories = !enabled;
    emit activityPreferencesChanged();
}

void OuraController::setMaxHeartRate(int bpm)
{
    if (bpm < 0 || bpm > 999 || bpm == m_maxHeartRate) return;
    const int old = m_maxHeartRate;
    m_maxHeartRate = bpm;
    if (!saveSettings()) m_maxHeartRate = old;
    emit activityPreferencesChanged();
}

void OuraController::loadTags()
{
    const QString path = dataDir() + QStringLiteral("/tags.json");
    if (!QFile::exists(path)) return;
    QJsonObject data;
    QString error;
    m_tagsReadable = readJsonFile(path, &data, &error);
    if (m_tagsReadable) m_tags = data.toVariantMap();
    else setErrorText(tr("Cannot read tags.json. The file has been left unchanged."));
    emit tagsChanged();
}

bool OuraController::changeTag(const QString &date, const QString &text, bool add)
{
    const QString tag = text.simplified();
    const QDate day = QDate::fromString(date, Qt::ISODate);
    if (!day.isValid() || day.toString(Qt::ISODate) != date || tag.isEmpty() || tag.size() > 64)
        return false;
    QVariantMap next = tags();
    QStringList list = next.value(date).toStringList();
    const int index = list.indexOf(tag);
    if (add) {
        if (list.contains(tag, Qt::CaseInsensitive)) return false;
        list.append(tag);
    } else {
        if (index < 0) return false;
        list.removeAt(index);
    }
    if (list.isEmpty()) next.remove(date);
    else next.insert(date, list);
    if (m_demoMode) {
        m_demoTags = next;
    } else {
        if (!m_tagsReadable) {
            setErrorText(tr("Cannot update unreadable tags.json."));
            return false;
        }
        QSaveFile file(dataDir() + QStringLiteral("/tags.json"));
        const QByteArray bytes = QJsonDocument(QJsonObject::fromVariantMap(next)).toJson();
        if (!file.open(QIODevice::WriteOnly) ||
            !file.setPermissions(QFile::ReadOwner | QFile::WriteOwner) ||
            file.write(bytes) != bytes.size() || !file.commit()) {
            setErrorText(tr("Could not save tags."));
            return false;
        }
        m_tags = next;
    }
    emit tagsChanged();
    return true;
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
        if (text.contains(QStringLiteral("le-connection-abort-by-local")))
            m_errorText += tr("\nKeep the ring on its powered charger near this phone. If the ring was reset, forget its old pairing in Sailfish Bluetooth settings and scan again.");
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

// The helper and demo loader already return a parsed document. Serialize
// once, after applying any saved reviews, without keeping a second copy.
void OuraController::applySummary(QJsonObject summary)
{
    const auto reviews = activityReviews();
    if (!reviews.isEmpty()) adjustReviewedSteps(summary, reviews);
    setSummaryJson(compactJson(summary));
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

// Only retain a percentage and sample time. Older synced events must not
// overwrite a more recent authenticated reading from pair or refresh.
bool OuraController::rememberBattery(int percent, qint64 timestamp)
{
    if (percent < 0 || percent > 100 || timestamp < 0 || timestamp < m_batteryTime
            || timestamp > QDateTime::currentMSecsSinceEpoch()) return false;
    m_ringBattery = percent;
    m_batteryTime = timestamp;
    emit ringBatteryChanged();
    return true;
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
        emit activityReviewsChanged();
        emit cvaProfileChanged();
        emit tagsChanged();
    }
}

void OuraController::setRingAddressProperty(const QString &address)
{
    if (m_ringAddress != address) {
        clearCardioResult();
        m_lastAttempt = 0;
        m_lastSync = 0;
        emit lastSyncChanged();
        m_ringBattery = -1;
        m_batteryTime = 0;
        emit ringBatteryChanged();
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
    // Only the newest pending history window matters. Never coalesce ring writes.
    if (task.args.value(0) == "hourly-hr") {
        for (auto &pending : m_queue) {
            if (pending.args.value(0) == "hourly-hr") {
                pending = task;
                return;
            }
        }
    }
    m_queue.append(task);
    pumpQueue();
}

void OuraController::pumpQueue()
{
    if (m_process || m_queue.isEmpty()) {
        return; // one at a time; the finished handler pumps again
    }
    m_currentTask = m_queue.takeFirst();
    m_resultDelivered = false;
    m_outBuf.clear();
    m_outputOverflow = false;

    QProcess *proc = new QProcess(this);
    m_process = proc;
    setBusy(true);
    setBusyText(m_currentTask.busyText);

    connect(proc, &QProcess::readyReadStandardOutput, this, [this, proc]() {
        const auto chunk = proc->readAllStandardOutput();
        if (chunk.size() > kMaxHelperOutput - m_outBuf.size()) m_outputOverflow = true;
        if (!m_outputOverflow) m_outBuf.append(chunk);
    });
    // Drain diagnostics without persisting Bluetooth identifiers or raw events.
    proc->setStandardErrorFile(QProcess::nullDevice());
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
                                              .arg(proc->errorString(), QCoreApplication::applicationFilePath()));
                    handleQueueProcessFinished(proc, -1, QProcess::CrashExit);
                }
            });
    connect(proc, static_cast<void (QProcess::*)(int, QProcess::ExitStatus)>(&QProcess::finished),
            this, [this, proc](int exitCode, QProcess::ExitStatus status) {
                handleQueueProcessFinished(proc, exitCode, status);
            });

    startHelper(proc, m_currentTask.args);
}

void OuraController::deliverTaskResult(bool ok, const QJsonObject &data, const QString &error)
{
    if (!m_currentTask.args.isEmpty()) {
        // Keep identifiers, credentials, health data and raw helper errors out of logs.
        const QString command = m_currentTask.args.first();
        if (command == "pair" || command == "scan" || command == "info" || command == "sync") {
            const char *result = ok ? "ok" : error.contains("timed out") ? "timeout"
                : error.contains("Bluetooth pairing") ? "system pairing failed"
                : error.contains("Scan again") ? "device unavailable" : "failed";
            qInfo() << "BLE" << command << result;
        }
    }
    if (m_currentTask.onResult) {
        m_currentTask.onResult(ok, data, error);
    }
}

void OuraController::handleQueueProcessFinished(QProcess *proc, int exitCode,
                                                QProcess::ExitStatus status)
{
    if (!m_resultDelivered) {
        m_resultDelivered = true;

        QJsonObject data;
        QString error;
        bool ok = !m_outputOverflow && parseEnvelope(m_outBuf, &data, &error);
        if (m_outputOverflow) {
            error = tr("Helper output exceeded the size limit.");
        } else if (status == QProcess::CrashExit) {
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

    // Keep busy true across queued follow-ups.
    pumpQueue();
    if (!m_process) {
        setBusy(false);
        setBusyText(QString());
        if (m_workoutActive) QTimer::singleShot(0, this, &OuraController::tryWorkout);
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
            // The database survives Forget Ring and may belong to another
            // device. Only use its fallback reading for a matching identity.
            const auto device = data.value("device").toObject();
            const auto serial = device.value("serial").toString();
            const auto mac = device.value("mac").toString().replace(':', '_');
            const bool match = (!serial.isEmpty() && serial != "unknown"
                                && m_ringName.endsWith(" " + serial))
                || (mac.size() == 17 && m_ringAddress.endsWith("/dev_" + mac, Qt::CaseInsensitive));
            if (m_hasKey && !m_ringAddress.isEmpty() && match) {
                const double age = device.value("battery_fresh_hours").toDouble(-1);
                const qint64 now = QDateTime::currentMSecsSinceEpoch();
                const qint64 sample = age >= 0 && age < now / 3600000.0
                        ? now - qint64(age * 3600000) : 0;
                rememberBattery(device.value("battery_pct").toInt(-1), sample);
            }
            auto summary = data;
            if (!match || !m_hasKey || m_ringAddress.isEmpty()) summary.remove("cardio");
            applySummary(summary);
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
            if (data.value("authenticated").toBool()
                    && rememberBattery(data.value("battery_percent").toInt(-1),
                                       QDateTime::currentMSecsSinceEpoch()))
                saveSettings();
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
    applySummary(obj);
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
    loadTags();
    emit autoSyncChanged();
    emit lastSyncChanged();
    emit activityPreferencesChanged();
    emit rotateCoverChanged();
    emit stepGoalChanged();
    emit demoModeChanged();
    emit activityReviewsChanged();
    emit cvaProfileChanged();
    emit ringAddressChanged();
    emit ringNameChanged();
    emit hourlyDaysChanged();
    updateHasKey();

    if (!m_setupDone && !m_demoMode && !m_hasKey && m_ringAddress.isEmpty())
        emit setupRequested();

    qInfo() << "initialize: demoMode=" << m_demoMode << "hasKey=" << m_hasKey
            << "ringSaved=" << !m_ringAddress.isEmpty()
            << "helper=" << QCoreApplication::applicationFilePath();

    if (m_demoMode) {
        loadDemoSummary();
        loadDemoHourly();
    } else if (QFile::exists(dbPath())) {
        // Load local history before the scheduler requests Bluetooth.
        runSummaryTask();
        runHourlyTask();
    }

    // Routes owns its Sailjail name exclusively while recording. A crash
    // releases the name just like a pause. Also handle activation mid-run.
    auto bus = QDBusConnection::sessionBus();
    if (bus.isConnected()) {
        const QString name = "harbour-routes.harbour-routes";
        auto watcher = new QDBusServiceWatcher(name, bus,
            QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this,
                [this](const QString &, const QString &, const QString &owner) {
            setWorkoutActive(!owner.isEmpty());
        });
        setWorkoutActive(bus.interface()->isServiceRegistered(name).value());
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
    if (m_busy || m_demoMode || m_liveActive || m_workoutActive) return;
    setErrorText(QString());
    HelperTask task;
    setScanResultsJson(QStringLiteral("{}"));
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
    if (m_busy || m_demoMode || m_liveActive || m_workoutActive) return;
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
            setErrorText(error);
            return;
        }
        m_setupDone = true;
        setRingAddressProperty(addr);
        const QString trimmedName = name.trimmed();
        setRingNameProperty(trimmedName.isEmpty() ? QStringLiteral("Oura Ring") : trimmedName);
        setRingInfoJson(compactJson(data));
        if (data.value("authenticated").toBool())
            rememberBattery(data.value("battery_percent").toInt(-1), QDateTime::currentMSecsSinceEpoch());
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
    if (m_busy || m_demoMode || m_liveActive || m_workoutActive) return;
    setErrorText(QString());
    if (m_ringAddress.isEmpty()) {
        setErrorText(QStringLiteral("Scan and pair your ring first"));
        return;
    }
    runInfoTask();
}

void OuraController::configureFeatures(const QVariantMap &changes)
{
    if (m_busy || m_liveActive || m_workoutActive || m_demoMode ||
            m_ringAddress.isEmpty() || !keyFileUsable()) {
        setErrorText(tr("Wait for a paired, idle ring."));
        return;
    }
    setErrorText({});
    setInfoText({});
    HelperTask task;
    const bool writing = !changes.isEmpty();
    task.busyText = writing ? tr("Applying ring features…") : tr("Reading ring features…");
    task.args << "features" << "--address" << m_ringAddress << "--key-file" << keyPath()
              << "--timeout" << "20";
    if (writing)
        task.args << "--changes" << compactJson(QJsonObject::fromVariantMap(changes));
    task.onResult = [this, writing](bool ok, const QJsonObject &data, const QString &error) {
        if (m_demoMode) return;
        const auto modes = data.value("modes").toObject().toVariantMap();
        if (!ok || modes.isEmpty()) {
            setErrorText(writing ? tr("Some changes may have applied. Read the ring again. %1").arg(error)
                                 : (error.isEmpty() ? tr("No feature data returned.") : error));
            emit featuresRead({});
            return;
        }
        if (writing) setInfoText(tr("Ring changes verified."));
        emit featuresRead(modes);
    };
    enqueueTask(task);
}

void OuraController::setAutoSync(bool enabled)
{
    if (enabled == m_autoSync) return;
    m_autoSync = enabled;
    if (!saveSettings()) m_autoSync = !enabled;
    emit autoSyncChanged();
}

bool OuraController::syncIfDue()
{
    if (!m_autoSync || m_demoMode || m_busy || m_liveActive || m_workoutActive || m_ringAddress.isEmpty()
            || !m_hasKey || !keyFileUsable()) return false;
    // In-memory throttle only. Each new app launch gets a fresh attempt.
    const auto now = QDateTime::currentMSecsSinceEpoch();
    if (m_lastAttempt > 0 && now >= m_lastAttempt && now - m_lastAttempt < 5 * 60000)
        return false;
    startSync(true);
    return true;
}

void OuraController::syncNow()
{
    if (m_busy || m_liveActive || m_workoutActive || m_demoMode) return;
    setErrorText(QString());
    if (m_ringAddress.isEmpty()) {
        setErrorText(QStringLiteral("Scan and pair your ring first"));
        emit syncFinished(false);
        return;
    }
    if (!keyFileUsable()) {
        setErrorText(QStringLiteral("Import or create a ring key first"));
        emit syncFinished(false);
        return;
    }

    startSync(false);
}

void OuraController::startSync(bool automatic)
{
    m_syncing = true;
    emit syncingChanged();
    m_lastAttempt = QDateTime::currentMSecsSinceEpoch();
    HelperTask task;
    task.busyText = QStringLiteral("Syncing...");
    task.args << QStringLiteral("sync")
              << QStringLiteral("--address") << m_ringAddress
              << QStringLiteral("--key-file") << keyPath()
              << QStringLiteral("--db") << dbPath()
              << QStringLiteral("--timeout") << QStringLiteral("20");
    task.onResult = [this, automatic](bool ok, const QJsonObject &data, const QString &error) {
        m_syncing = false;
        emit syncingChanged();
        emit syncFinished(ok);
        if (!ok) {
            if (automatic) {
                if (!m_demoMode) setInfoText(tr("Sync failed. Showing saved data. Keep the ring nearby, disconnect other phones and choose Sync now."));
            } else {
                setErrorText(error);
            }
            return;
        }
        m_lastSync = QDateTime::currentMSecsSinceEpoch();
        emit lastSyncChanged();
        rememberBattery(data.value("battery_percent").toInt(-1), m_lastSync);
        saveSettings();
        if (m_demoMode) return;
        const QJsonValue inserted = data.value(QStringLiteral("events_inserted"));
        int count = inserted.isDouble() ? inserted.toInt()
                                        : data.value(QStringLiteral("events_received")).toInt();
        setInfoText(QStringLiteral("Synced %1 new events").arg(count));
        // Reuse the battery reading from the sync connection.
        runSummaryTask();
        runHourlyTask();
    };
    enqueueTask(task);
}

bool OuraController::saveAuthKey(const QString &hex)
{
    if (m_busy || m_liveActive || m_workoutActive || m_demoMode) return false;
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
    const auto bytes = trimmed.toLower().toLatin1() + '\n';
    if (!f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner)
            || f.write(bytes) != bytes.size() || !f.commit()) {
        setErrorText(QStringLiteral("Cannot save key file: %1").arg(f.errorString()));
        return false;
    }

    updateHasKey();
    setInfoText(QStringLiteral("Auth key imported"));
    return true;
}

bool OuraController::finishSetup()
{
    if (m_setupDone) return true;
    m_setupDone = true;
    if (saveSettings()) return true;
    m_setupDone = false;
    return false;
}

// A reboot can change hciN. Match the saved device suffix across adapters,
// and require the Oura service before sending RemoveDevice to BlueZ.
using BluezInterfaces = QMap<QString, QVariantMap>;
using BluezObjects = QMap<QDBusObjectPath, BluezInterfaces>;
Q_DECLARE_METATYPE(BluezInterfaces)
Q_DECLARE_METATYPE(BluezObjects)

static bool removeRingBond(const QString &id)
{
    if (!QRegExp("hci[0-9]+/dev_[0-9A-Fa-f]{2}(_[0-9A-Fa-f]{2}){5}").exactMatch(id))
        return false;
    qDBusRegisterMetaType<BluezInterfaces>();
    qDBusRegisterMetaType<BluezObjects>();
    auto bus = QDBusConnection::systemBus();
    auto get = QDBusMessage::createMethodCall("org.bluez", "/",
        "org.freedesktop.DBus.ObjectManager", "GetManagedObjects");
    QDBusReply<BluezObjects> reply = bus.call(get, QDBus::Block, 1500);
    if (!reply.isValid()) return false;
    const auto objects = reply.value();
    QString path;
    bool powered = false;
    for (auto it = objects.constBegin(); it != objects.constEnd(); ++it) {
        const auto adapter = it.value().value("org.bluez.Adapter1");
        powered |= adapter.value("Powered").toBool();
        const QString candidate = it.key().path();
        if (!candidate.endsWith(id.mid(id.indexOf('/')), Qt::CaseInsensitive)
                || !it.value().contains("org.bluez.Device1")) continue;
        const auto device = it.value().value("org.bluez.Device1");
        if (!device.value("Paired").toBool() && !device.value("Bonded").toBool())
            continue;
        if (!path.isEmpty() || !device.value("UUIDs").toStringList().contains(
                QStringLiteral("98ed0001-a541-11e4-b6a0-0002a5d5c51b"), Qt::CaseInsensitive))
            return false;
        path = candidate;
    }
    // A previous attempt or the user may already have removed the bond.
    if (path.isEmpty()) return powered;
    auto remove = QDBusMessage::createMethodCall("org.bluez",
        path.left(path.lastIndexOf('/')), "org.bluez.Adapter1", "RemoveDevice");
    remove << QVariant::fromValue(QDBusObjectPath(path));
    return bus.call(remove, QDBus::Block, 2500).type() == QDBusMessage::ReplyMessage;
}

bool OuraController::removeStaleBond(const QString &id)
{
    // Recovery for older app versions that discarded the address and key.
    if (m_busy || m_liveActive || !m_ringAddress.isEmpty() || m_hasKey || id.isEmpty())
        return false;
    const auto devices = QJsonDocument::fromJson(m_scanResultsJson.toUtf8())
                             .object().value("devices").toArray();
    for (const auto &device : devices) {
        if (device.toObject().value("id").toString() != id) continue;
        if (!removeRingBond(id)) {
            setErrorText(tr("Could not verify or remove this pairing. Check Sailfish Bluetooth settings."));
            return false;
        }
        setScanResultsJson(QString());
        setErrorText(QString());
        return true;
    }
    setErrorText(tr("Scan again before removing a pairing."));
    return false;
}

bool OuraController::forgetRing()
{
    if (m_busy || m_liveActive || m_workoutActive) {
        setErrorText(tr("Wait for the current ring operation to finish."));
        return false;
    }
    // An imported key can exist before a ring has been selected.
    if (!m_ringAddress.isEmpty() && !removeRingBond(m_ringAddress)) {
        setErrorText(tr("Could not verify or remove the Bluetooth pairing. Turn on Bluetooth and try again. Your app key was kept."));
        return false;
    }
    if (QFile::exists(keyPath()) && !QFile::remove(keyPath())) {
        setErrorText(tr("Could not remove the app key."));
        return false;
    }
    m_setupDone = false;
    m_activityReviews.clear();
    emit activityReviewsChanged();
    m_cvaProfile.clear();
    emit cvaProfileChanged();
    setRingAddressProperty(QString());
    setRingNameProperty(QString());
    setRingInfoJson(QString());
    setScanResultsJson(QString());
    setLiveBpm(0);
    setLiveIbiMs(0);
    updateHasKey();
    if (!saveSettings()) return false;
    setErrorText(QString());
    setInfoText(tr("Ring forgotten. Synced history is still on this phone."));
    return true;
}

void OuraController::setWorkoutActive(bool active)
{
    if (active == m_workoutActive || (active && (m_demoMode || !m_hasKey || m_ringAddress.isEmpty()))) return;
    m_workoutActive = active;
    emit workoutActiveChanged();
    if (active) {
        m_retry.start();
        // Let the spot-check helper disconnect before acquiring the workout stream.
        if (m_liveActive && !m_workoutStream) endStream();
        else tryWorkout();
    } else {
        m_retry.stop();
        if (m_workoutStream) endStream();
    }
}

void OuraController::tryWorkout()
{
    if (m_workoutActive && !m_liveActive && !m_busy && !m_demoMode
            && m_hasKey && !m_ringAddress.isEmpty())
        startLiveHr(30);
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

    if (m_demoMode || !keyFileUsable() || m_liveActive ||
            (m_liveProcess && m_liveProcess->state() != QProcess::NotRunning)) return;
    m_workoutStream = m_workoutActive;
    const int secs = m_workoutStream ? 3600 : qBound(5, seconds, 120);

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
        m_liveProcess->setStandardErrorFile(QProcess::nullDevice());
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
                    m_forceStop.stop();
                    m_watchdog.stop();
                    m_stale.stop();
                    const bool takeOver = !m_workoutStream && m_workoutActive;
                    const bool refresh = m_workoutStream && !m_workoutActive && !m_demoMode;
                    m_workoutStream = false;
                    setLiveActive(false);
                    m_liveBuffer.clear();
                    if (takeOver) QTimer::singleShot(0, this, &OuraController::tryWorkout);
                    if (refresh && QFile::exists(dbPath())) {
                        runHourlyTask();
                        // Recheck suggestions against newly saved workout minutes.
                        runSummaryTask();
                    }
                    if (status == QProcess::CrashExit) {
                        qWarning() << "live-hr crashed, exit code" << exitCode;
                    }
                });
    }

    QStringList args;
    args << (m_workoutStream ? QStringLiteral("workout-hr") : QStringLiteral("live-hr"))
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
    qInfo() << "startLiveHr:" << secs << "seconds";
    startHelper(m_liveProcess, args);
    m_watchdog.start(75000);
}

void OuraController::stopLiveHr()
{
    setWorkoutActive(false); // manual stop opts out until the next resume
    endStream();
}

void OuraController::endStream()
{
    if (m_liveProcess && m_liveProcess->state() != QProcess::NotRunning && !m_forceStop.isActive()) {
        m_liveProcess->terminate();
        m_forceStop.start(3000);
    }
}

void OuraController::clearError()
{
    setErrorText(QString());
}

void OuraController::setDemoMode(bool enabled)
{
    setErrorText(QString());
    if (enabled == m_demoMode) return;
    if (enabled) stopLiveHr();
    setDemoModeProperty(enabled);
    if (!saveSettings()) {
        setDemoModeProperty(!enabled);
        return;
    }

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
        if (!saveSettings()) m_rotateCover = !enabled;
        emit rotateCoverChanged();
    }
}

void OuraController::setStepGoal(int steps)
{
    if (steps > 0 && steps != m_stepGoal) {
        const auto old = m_stepGoal;
        m_stepGoal = steps;
        if (!saveSettings()) m_stepGoal = old;
        emit stepGoalChanged();
    }
}

void OuraController::setHourlyDays(int days)
{
    setErrorText(QString());
    const int next = qBound(1, days, 90);
    if (m_hourlyDays == next) return;
    const int old = m_hourlyDays;
    setHourlyDaysProperty(next);
    if (!saveSettings()) {
        setHourlyDaysProperty(old);
        return;
    }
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
        qWarning() << "live-hr: invalid response";
        return;
    }
    const QJsonObject obj = doc.object();
    const QString type = obj.value(QStringLiteral("type")).toString();
    if (type == QLatin1String("sample")) {
        m_stale.start(10000);
        m_watchdog.start(45000);
        setLiveBpm(obj.value(QStringLiteral("bpm")).toInt());
        setLiveIbiMs(obj.value(QStringLiteral("ibi_ms")).toInt());
    } else if (type == QLatin1String("error")) {
        QString msg = obj.value(QStringLiteral("message")).toString();
        if (msg.isEmpty()) {
            msg = QStringLiteral("Live heart rate failed");
        }
        setErrorText(msg); // finished releases the ring after the helper disconnects
    } else if (type == QLatin1String("done")) {
        setInfoText(QStringLiteral("Live heart rate ended (%1 samples)")
                        .arg(obj.value(QStringLiteral("samples")).toInt()));
    }
    // "started" and unknown types are ignored.
}