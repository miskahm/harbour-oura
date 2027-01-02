"""Compare two host helper releases using generated history, without real ring data."""
import argparse
import json
import sqlite3
import statistics
import subprocess
import tempfile
import time
from pathlib import Path


def measure(helper, db):
    times = []
    peak = 0
    for _ in range(6):
        start = time.perf_counter()
        with tempfile.TemporaryFile() as output:
            with subprocess.Popen([helper, "hourly-hr", "--db", db, "--days", "7"],
                                  stdout=output) as child:
                # Read the executable's own high-water mark. wait4 also counts
                # inherited memory from the Python process before exec.
                status = Path(f"/proc/{child.pid}/status")
                while child.poll() is None:
                    try:
                        for line in status.read_text().splitlines():
                            if line.startswith("VmHWM:"):
                                peak = max(peak, int(line.split()[1]))
                    except ProcessLookupError:
                        break
                    time.sleep(0.001)
                if child.wait():
                    raise subprocess.CalledProcessError(child.returncode, child.args)
                times.append(time.perf_counter() - start)
            output.seek(0)
            result = output.read()
    print(f"{helper.name}   median {statistics.median(times[1:])*1000:.1f} ms   peak {peak/1024:.1f} MiB")
    return result


def compare_clock_history(before, after, db):
    # One timestamp every 30 seconds, replacing every 120th packet with
    # a clock anchor. Identical first and last BPM isolate lookup changes.
    conn = sqlite3.connect(db)
    with conn:
        conn.executescript("""
            DELETE FROM events;
            DELETE FROM readings;
            WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i+1 FROM n WHERE i<90000)
            INSERT INTO events(serial, tag, name, ring_timestamp, body, decoded_json, captured_unix)
            SELECT 'DEMO0001', CASE WHEN i%120=0 THEN 66 ELSE 128 END,
              CASE WHEN i%120=0 THEN 'time_sync' ELSE 'green_ibi_quality_event' END,
              i*300, X'1234',
              CASE WHEN i%120=0 THEN '{"unix_time":'||(1790000000+i*30)||'}'
              ELSE '{"hr_bpm":[70,72,73,71,73,70],"ibi_ms":[850,830,820,840,820,850],"quality":[1,1,1,1,1,1]}' END,
              1790000000+i*30 FROM n;
        """)
    conn.close()
    for task, options in (("hourly-hr", ["--days", "7"]), ("summary", ["--tz-offset", "2"])):
        times = [[], []]
        for iteration in range(6):
            outputs = [None, None]
            for index in ((0, 1) if iteration % 2 == 0 else (1, 0)):
                helper = (before, after)[index]
                start = time.perf_counter()
                raw = subprocess.check_output([helper, task, "--db", db, *options])
                if iteration:
                    times[index].append((time.perf_counter() - start) * 1000)
                data = json.loads(raw)["data"]
                data.pop("generated_at", None)
                data.get("device", {}).pop("fresh_hours", None)
                outputs[index] = data
            if outputs[0] != outputs[1]:
                raise SystemExit(f"{task} output changed on clock history")
            if task == "hourly-hr" and not outputs[0]["hours"]:
                raise SystemExit("Synthetic history produced no hourly samples")
        print(f"{task} median {statistics.median(times[0]):.1f} -> {statistics.median(times[1]):.1f} ms")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("--clock-history", action="store_true",
                        help="compare hourly and summary queries over 751 clock anchors")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        db = Path(tmp) / "demo.db"
        subprocess.run(["cargo", "run", "--locked", "--offline", "-q", "-p", "oura-sailfish-helper",
                        "--example", "seed_demo", "--", db, Path(tmp) / "fixtures"],
                       cwd=Path(__file__).resolve().parents[1] / "backend", check=True)
        if args.clock_history:
            return compare_clock_history(args.before.resolve(), args.after.resolve(), db)
        conn = sqlite3.connect(db)
        with conn:
            conn.executescript("""
                WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<200000)
                INSERT INTO events(serial,tag,name,ring_timestamp,body,decoded_json,captured_unix)
                SELECT 'DEMO0001',71,'motion_event',9000000+i*10,X'1234',
                  '{"intensity":0,"orientation":1,"motion":[10,20,30],"regularity":null,"x":1,"y":3,"z":1}',
                  1798206400+i FROM n;
                WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<50000)
                INSERT INTO readings(serial,kind,value,unit,captured_unix)
                SELECT 'DEMO0001','heart_rate_workout',100+i%30,'bpm',1798206400+i FROM n;
            """)
        conn.close()
        if measure(args.before.resolve(), db) != measure(args.after.resolve(), db):
            raise SystemExit("Hourly output changed")
        print("Hourly outputs match byte for byte")


if __name__ == "__main__":
    main()
