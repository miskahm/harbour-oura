"""End-to-end gate test. Use a disposable seed_demo database in a new directory."""
import json
import math
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import time


def wave(n):
    def sample(i):
        phase = (i / 50.) % (.86 + n * .001)
        return round(10000 + 475 * (math.exp(-((phase - .18) / .085) ** 2)
                                    + .32 * math.exp(-((phase - .42) / .10) ** 2)))
    x = list(map(sample, range(1500)))
    return b'\x80' + x[0].to_bytes(3, 'little') + bytes((b-a) % 256 for a, b in zip(x,x[1:]))


def check(db, command, runtime, seed=False):
    now = int(time.time())
    epoch = (now // 86400 - 33) * 86400
    with sqlite3.connect(db) as c:
        assert c.execute("SELECT DISTINCT serial FROM device").fetchall() == [('DEMO0001',)]
        c.execute('DELETE FROM events')
        def event(tag, ds, body, data):
            c.execute("""INSERT INTO events(serial, tag, name, ring_timestamp, body, decoded_json, captured_unix)
                     VALUES ('DEMO0001', ?, 'synthetic', ?, ?, ?, ?)""",
                      (tag, ds, body, json.dumps(data), epoch + ds//10))
        event(66, 1000, (epoch+100).to_bytes(4, 'little'), {'unix_time': epoch+100})

        def capture(start, n, status=3):
            event(108, start, bytes([13,1]), {})
            data = wave(n)
            for i in range(0,len(data),14):
                event(129, start + 1 + i//5, data[i:i+14], {})
            event(108, start+311, bytes([13,status]), {})

        def night(days_ago, status=3):
            start = ((33-days_ago)*86400 - 3*3600)*10
            end = start+288000
            capture(start+12000,days_ago,status)
            event(118,end,start.to_bytes(4,'little')+end.to_bytes(4,'little'),
                  {'bedtime_start_ds':start,'bedtime_end_ds':end,'duration_hours':8.0})
            return start

        def summary(expected, state):
            c.commit()
            if seed:
                return
            data = json.loads(subprocess.check_output(command+["summary","--db",str(db),"--tz-offset","0"]))["data"]
            result = data["cardio"]
            assert result['status']==state and result['nights']==expected, (state,result)
            if state == 'ready':
                assert result['accepted'] == 14 and result['age'] > 0 and result['pwv'] > 0
            else:
                assert 'age' not in result and 'pwv' not in result
            print("Passed",expected,state)

        night(30)
        night(29)
        night(18,4)
        for day in range(13,1,-1):
            start=night(day)
        capture(start+24000,2)
        capture(start+350000,2)
        summary(13,'collecting')
        night(1)
        summary(14,'profile')
        db.with_name('settings.json').write_text(json.dumps(dict(ringName="QA DEMO0001", autoSync=False, setupDone=True,
            ringAddress="hci0/dev_00_00_00_00_00_01",
            cvaProfile=dict(age=35,sex='M',heightCm=178,ringSize=9))))
        summary(14,'ready' if runtime else 'runtime')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        db=Path(tmp)/'oura.db'
        with sqlite3.connect('file:'+str(Path(sys.argv[1]).resolve())+'?mode=ro', uri=True) as src:
            with sqlite3.connect(db) as dst:
                src.backup(dst)
        phone = sys.argv[2] == '--phone'
        seed = sys.argv[2] == '--seed'
        check(db, ['/usr/bin/harbour-oura','--oura-helper'] if phone else [sys.argv[2]], phone, seed)
        if seed:
            dest = Path(sys.argv[3])
            dest.mkdir(mode=0o700)
            with sqlite3.connect(db) as src, sqlite3.connect(dest/'oura.db') as dst:
                src.backup(dst)
            (dest/'settings.json').write_bytes(db.with_name('settings.json').read_bytes())
            key = dest/'oura.key'
            key.write_text("0"*32)
            key.chmod(0o600)
