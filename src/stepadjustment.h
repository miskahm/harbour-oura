#pragma once

#include <QJsonObject>
#include <QVariantMap>

inline bool excludesSteps(const QString &decision)
{
    return decision == "confirmed:cycle" || decision == "confirmed:swim";
}

// Recalculate from each unrounded daily estimate so changing or undoing a
// review is idempotent. No energy, readiness or workout data is rewritten.
inline bool adjustReviewedSteps(QJsonObject &summary, const QVariantMap &reviews)
{
    auto daily = summary.value("activity_daily").toObject();
    bool changed = false;
    for (const auto &date : daily.keys()) {
        auto day = daily.value(date).toObject();
        auto windows = day.value("step_windows").toObject();
        if (windows.isEmpty() || !day.value("estimated_steps").isDouble()) continue;
        int removed = 0;
        for (auto item = windows.constBegin(); item != windows.constEnd(); ++item) {
            const QString decision = reviews.value(item.key()).toString();
            if (excludesSteps(decision))
                removed += item.value().toInt();
        }
        if (removed == day.value("excluded_steps").toInt()) continue;
        const int steps = qRound(qMax(0., day.value("estimated_steps").toDouble() - removed) / 100.) * 100;
        day.insert("steps", steps);
        day.insert("distance_m", int(steps * 0.762));
        if (removed) day.insert("excluded_steps", removed);
        else day.remove("excluded_steps");
        daily.insert(date, day);
        changed = true;
    }
    if (changed) summary.insert("activity_daily", daily);
    return changed;
}
