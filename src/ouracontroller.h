#ifndef OURACONTROLLER_H
#define OURACONTROLLER_H

#include <QCoreApplication>

#include <QObject>
#include <QVariantMap>
#include <QProcess>
#include <QString>
#include <QStringList>
#include <QVector>
#include <QTimer>
#include <functional>

class QJsonObject;

// Controller exposed to QML as the "oura" context property.
//
// Talks to the Rust helper (oura-sailfish-helper) exclusively through
// asynchronous QProcess calls. One helper command runs at a time; further
// commands are queued (see HelperTask). The live-HR stream runs in its own
// QProcess outside the queue.
class OuraController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool syncing READ syncing NOTIFY syncingChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString busyText READ busyText NOTIFY busyTextChanged)
    Q_PROPERTY(QString errorText READ errorText NOTIFY errorTextChanged)
    Q_PROPERTY(QString infoText READ infoText NOTIFY infoTextChanged)
    Q_PROPERTY(QString summaryJson READ summaryJson NOTIFY summaryJsonChanged)
    Q_PROPERTY(QString hourlyHrJson READ hourlyHrJson NOTIFY hourlyHrChanged)
    Q_PROPERTY(bool autoSync READ autoSync NOTIFY autoSyncChanged)
    Q_PROPERTY(qint64 lastSync READ lastSync NOTIFY lastSyncChanged)
    Q_PROPERTY(int ringBattery READ ringBattery NOTIFY ringBatteryChanged)
    Q_PROPERTY(qint64 batteryTime READ batteryTime NOTIFY ringBatteryChanged)
    Q_PROPERTY(QString ringInfoJson READ ringInfoJson NOTIFY ringInfoJsonChanged)
    Q_PROPERTY(QString scanResultsJson READ scanResultsJson NOTIFY scanResultsJsonChanged)
    Q_PROPERTY(bool demoMode READ demoMode NOTIFY demoModeChanged)
    Q_PROPERTY(bool rotateCover READ rotateCover NOTIFY rotateCoverChanged)
    Q_PROPERTY(bool restMode READ restMode NOTIFY activityPreferencesChanged)
    Q_PROPERTY(bool hideCalories READ hideCalories NOTIFY activityPreferencesChanged)
    Q_PROPERTY(int maxHeartRate READ maxHeartRate NOTIFY activityPreferencesChanged)
    Q_PROPERTY(QVariantMap cvaProfile READ cvaProfile NOTIFY cvaProfileChanged)
    Q_PROPERTY(QVariantMap activityReviews READ activityReviews NOTIFY activityReviewsChanged)
    Q_PROPERTY(QVariantMap tags READ tags NOTIFY tagsChanged)
    Q_PROPERTY(int stepGoal READ stepGoal NOTIFY stepGoalChanged)
    Q_PROPERTY(bool hasKey READ hasKey NOTIFY hasKeyChanged)
    Q_PROPERTY(QString ringAddress READ ringAddress NOTIFY ringAddressChanged)
    Q_PROPERTY(QString ringName READ ringName NOTIFY ringNameChanged)
    Q_PROPERTY(int hourlyDays READ hourlyDays NOTIFY hourlyDaysChanged)
    Q_PROPERTY(bool workoutActive READ workoutActive NOTIFY workoutActiveChanged)
    Q_PROPERTY(bool liveActive READ liveActive NOTIFY liveActiveChanged)
    Q_PROPERTY(int liveBpm READ liveBpm NOTIFY liveBpmChanged)
    Q_PROPERTY(int liveIbiMs READ liveIbiMs NOTIFY liveIbiMsChanged)

public:
    explicit OuraController(QObject *parent = nullptr);
    ~OuraController() override;

    bool syncing() const { return m_syncing; }
    bool busy() const { return m_busy; }
    QString busyText() const { return m_busyText; }
    QString errorText() const { return m_errorText; }
    QString infoText() const { return m_infoText; }
    QString summaryJson() const { return m_summaryJson; }
    QString hourlyHrJson() const { return m_hourlyHrJson; }
    bool autoSync() const { return m_autoSync; }
    qint64 lastSync() const { return m_lastSync; }
    int ringBattery() const { return m_ringBattery; }
    qint64 batteryTime() const { return m_batteryTime; }
    QString ringInfoJson() const { return m_ringInfoJson; }
    QString scanResultsJson() const { return m_scanResultsJson; }
    bool demoMode() const { return m_demoMode; }
    bool rotateCover() const { return m_rotateCover; }
    bool restMode() const { return m_restMode; }
    bool hideCalories() const { return m_hideCalories; }
    int maxHeartRate() const { return m_maxHeartRate; }
    QVariantMap cvaProfile() const { return m_demoMode ? QVariantMap() : m_cvaProfile; }
    QVariantMap activityReviews() const { return m_demoMode ? m_demoReviews : m_activityReviews; }
    QVariantMap tags() const { return m_demoMode ? m_demoTags : m_tags; }
    int stepGoal() const { return m_stepGoal; }
    bool hasKey() const { return m_hasKey; }
    QString ringAddress() const { return m_ringAddress; }
    QString ringName() const { return m_ringName; }
    int hourlyDays() const { return m_hourlyDays; }
    bool workoutActive() const { return m_workoutActive; }
    bool liveActive() const { return m_liveActive; }
    int liveBpm() const { return m_liveBpm; }
    int liveIbiMs() const { return m_liveIbiMs; }

    // --- Pure helpers (static, host-testable) ---
    static QString dataDir();                 // AppDataLocation with fallback + mkpath
    static QString dbPath();
    static QString keyPath();
    static QString settingsPath();
    static QString debugLogPath();
    static QString tzOffsetArg();             // current UTC offset in hours, 2 decimals
    static bool isValidHexKey(const QString &trimmed); // exactly 32 hex chars
    static bool parseEnvelope(const QByteArray &stdoutData,
                              QJsonObject *data, QString *errorMessage);
    static QString compactJson(const QJsonObject &object);

    Q_INVOKABLE QString helperPath() const { return QCoreApplication::applicationFilePath(); }

public slots:
    void initialize();
    bool reviewActivity(const QString &id, const QString &decision);
    bool saveCvaProfile(const QVariantMap &values);
    void refreshSummary();
    void refreshHourlyHr();
    void scanRings();
    void pairRing(const QString &address, const QString &name);
    void refreshInfo();
    void configureFeatures(const QVariantMap &changes);
    void syncNow();
    bool syncIfDue();
    void setAutoSync(bool enabled);
    bool saveAuthKey(const QString &hex);
    bool forgetRing();
    bool removeStaleBond(const QString &id);
    bool finishSetup();
    void startLiveHr(int seconds);
    void stopLiveHr();
    void clearError();
    void setDemoMode(bool enabled);
    void setRotateCover(bool enabled);
    void setRestMode(bool enabled);
    void setHideCalories(bool enabled);
    void setMaxHeartRate(int bpm);
    bool changeTag(const QString &date, const QString &text, bool add);
    void setStepGoal(int steps);
    void setHourlyDays(int days);

signals:
    void setupRequested();
    void featuresRead(const QVariantMap &modes);
    void activityReviewsChanged();
    void cvaProfileChanged();
    void syncingChanged();
    void syncFinished(bool success);
    void busyChanged();
    void busyTextChanged();
    void errorTextChanged();
    void infoTextChanged();
    void summaryJsonChanged();
    void hourlyHrChanged();
    void ringInfoJsonChanged();
    void autoSyncChanged();
    void lastSyncChanged();
    void ringBatteryChanged();
    void scanResultsJsonChanged();
    void demoModeChanged();
    void rotateCoverChanged();
    void stepGoalChanged();
    void activityPreferencesChanged();
    void tagsChanged();
    void hasKeyChanged();
    void ringAddressChanged();
    void ringNameChanged();
    void hourlyDaysChanged();
    void workoutActiveChanged();
    void liveActiveChanged();
    void liveBpmChanged();
    void liveIbiMsChanged();

private:
    struct HelperTask {
        QString busyText;
        QStringList args;
        std::function<void(bool ok, const QJsonObject &data, const QString &error)> onResult;
    };

    void loadSettings();
    bool saveSettings();
    void loadTags();
    void updateHasKey();
    bool keyFileUsable() const;

    void enqueueTask(const HelperTask &task);
    void pumpQueue();
    void deliverTaskResult(bool ok, const QJsonObject &data, const QString &error);
    void handleQueueProcessFinished(QProcess *proc, int exitCode, QProcess::ExitStatus status);

    // Internal (queued) helper runs shared by refresh* and syncNow chaining.
    void clearCardioResult();
    void runSummaryTask();
    void runHourlyTask();
    void startSync(bool automatic);
    void runInfoTask();
    void loadDemoSummary();
    void loadDemoHourly();
    void processLiveLine(const QByteArray &line);

    void setBusy(bool busy);
    void setBusyText(const QString &text);
    void setErrorText(const QString &text);
    void setInfoText(const QString &text);
    void applySummary(QJsonObject summary);
    void setSummaryJson(const QString &json);
    void setHourlyHrJson(const QString &json);
    bool rememberBattery(int percent, qint64 timestamp);
    void setRingInfoJson(const QString &json);
    void setScanResultsJson(const QString &json);
    void setDemoModeProperty(bool enabled);
    void setRingAddressProperty(const QString &address);
    void setRingNameProperty(const QString &name);
    void setHourlyDaysProperty(int days);
    void setLiveActive(bool active);
    void setLiveBpm(int bpm);
    void setLiveIbiMs(int ibiMs);

    // Simple message state
    bool m_syncing = false;
    bool m_busy = false;
    QString m_busyText;
    QString m_errorText;
    QString m_infoText;

    // JSON payload properties (compact objects, or empty)
    QString m_summaryJson;
    QString m_hourlyHrJson;
    QString m_ringInfoJson;
    QString m_scanResultsJson;

    // Persisted settings (mirrored in settings.json)
    bool m_setupDone = false;
    bool m_demoMode = false;
    bool m_rotateCover = true;
    bool m_restMode = false;
    bool m_hideCalories = false;
    int m_maxHeartRate = 0;
    QVariantMap m_activityReviews, m_demoReviews;
    QVariantMap m_cvaProfile;
    QVariantMap m_tags, m_demoTags;
    bool m_tagsReadable = true;
    int m_stepGoal = 10000;
    bool m_hasKey = false;
    bool m_autoSync = true;
    qint64 m_lastSync = 0;
    qint64 m_lastAttempt = 0;
    int m_ringBattery = -1;
    qint64 m_batteryTime = 0;
    QString m_ringAddress;
    QString m_ringName;
    int m_hourlyDays = 7;

    void setWorkoutActive(bool active);
    void tryWorkout();
    void endStream();
    bool m_workoutActive = false;
    bool m_workoutStream = false;
    QTimer m_retry, m_stale, m_watchdog, m_forceStop;

    // Live HR state
    bool m_liveActive = false;
    int m_liveBpm = 0;
    int m_liveIbiMs = 0;

    // Queue of helper commands (one process at a time)
    QVector<HelperTask> m_queue;
    QProcess *m_process = nullptr;      // current queued helper process
    HelperTask m_currentTask;
    QByteArray m_outBuf;
    bool m_outputOverflow = false;
    bool m_resultDelivered = false;

    // Live HR stream (separate from the queue)
    QProcess *m_liveProcess = nullptr;
    QByteArray m_liveBuffer;
};

#endif // OURACONTROLLER_H