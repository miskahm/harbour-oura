"""Generate two MET minutes. A valid zero from the model replaces just one."""
from pathlib import Path
import json
import sqlite3
import sys

dest = Path(sys.argv[2])
dest.mkdir(mode=0o700)
with sqlite3.connect(sys.argv[1]) as src, sqlite3.connect(dest / 'oura.db') as db:
    src.backup(db)
    db.execute('DELETE FROM events')
    epoch = 1797206400

    def event(tag, ds, body, payload):
        db.execute("""INSERT INTO events(serial, tag, name, ring_timestamp, body, decoded_json, captured_unix)
            VALUES ('DEMO0001', ?, 'synthetic', ?, ?, ?, ?)""",
            (tag, ds, body, json.dumps(payload), epoch + ds // 10))

    event(66, 1000, (epoch+100).to_bytes(4, 'little'), {'unix_time': epoch+100})
    for ds in (6300, 6600):
        event(71, ds, bytes(6), {'motion_seconds': 0})
        event(126, ds, bytes(14), {})
        event(127, ds+1, bytes(14), {})
    event(80, 6600, bytes([0,40,40]), {'met': [4., 4.]})
(dest / 'settings.json').write_text(json.dumps(dict(ringName="QA DEMO0001", autoSync=False,
    setupDone=True, ringAddress="hci0/dev_00_00_00_00_00_01")))
key = dest / 'oura.key'
key.write_text('0' * 32)
key.chmod(0o600)
