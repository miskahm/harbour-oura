#include "exchange.h"
#include <QTemporaryDir>
#include <cassert>

int main()
{
    QTemporaryDir tmp;
    assert(tmp.isValid());
    Exchange exchange(true, tmp.path());
    const QString summary = R"({"activity_daily":{"2026-12-24":{"steps":7200,"active_kcal":310,"tags":["private"]}},"tags":{"2026-12-24":["private"]}})";
    QFile snapshot(tmp.filePath("oura-v1.json"));
    exchange.publishRing(summary, true, false);
    assert(!snapshot.exists());
    for (bool hide : {false, true}) {
        exchange.publishRing(summary, false, hide);
        assert(snapshot.open(QIODevice::ReadOnly));
        const auto bytes = snapshot.readAll();
        snapshot.close();
        assert(!bytes.contains("private") && !bytes.contains("tags"));
        const auto rows = QJsonDocument::fromJson(bytes).object().value("rows").toArray();
        assert(rows.size() == 1 && rows.at(0).toObject().value("steps").toInt() == 7200);
        assert(rows.at(0).toObject().contains("active_kcal") == !hide);
    }
}
