#include "exchange.h"
#include "stepadjustment.h"
#include <QTemporaryDir>
#include <cassert>

int main()
{
    auto data = QJsonDocument::fromJson(R"({"activity_daily":{"2026-12-24":{"steps":7160,"estimated_steps":7160,"active_kcal":310,"step_windows":{"1":3150,"2":1500}}}})").object();
    const auto day = [&] { return data.value("activity_daily").toObject().value("2026-12-24").toObject(); };
    for (int repeat = 0; repeat < 2; ++repeat) {
        assert(adjustReviewedSteps(data, {{"1","confirmed:cycle"},{"2","confirmed:swim"}}) == (repeat == 0));
        assert(day().value("steps").toInt() == 2510);
        assert(day().value("distance_m").toInt() == 1912);
        assert(day().value("active_kcal").toInt() == 310);
    }
    assert(adjustReviewedSteps(data, {{"1","confirmed:run"},{"2","dismissed"}}));
    assert(!adjustReviewedSteps(data, {}));
    assert(day().value("steps").toInt() == 7160 && !day().contains("excluded_steps"));
    QTemporaryDir tmp;
    assert(tmp.isValid());
    Exchange exchange(true, tmp.path());
    const QString summary = R"({"route_motion":[[123,9,150]],"activity_daily":{"2026-12-24":{"steps":7200,"active_kcal":310,"tags":["private"]}},"tags":{"2026-12-24":["private"]}})";
    QFile snapshot(tmp.filePath("oura-v1.json"));
    exchange.publishRing(summary, true, false);
    assert(!snapshot.exists());
    for (bool hide : {false, true}) {
        exchange.publishRing(summary, false, hide);
        assert(snapshot.open(QIODevice::ReadOnly));
        const auto bytes = snapshot.readAll();
        snapshot.close();
        assert(!bytes.contains("route_motion") && !bytes.contains("private") && !bytes.contains("tags"));
        const auto rows = QJsonDocument::fromJson(bytes).object().value("rows").toArray();
        assert(rows.size() == 1 && rows.at(0).toObject().value("steps").toInt() == 7200);
        assert(rows.at(0).toObject().contains("active_kcal") == !hide);
    }
}
