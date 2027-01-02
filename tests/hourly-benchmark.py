"""Compare two host helper releases using generated history, without real ring data."""
import argparse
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        db = Path(tmp) / "demo.db"
        subprocess.run(["cargo", "run", "--locked", "--offline", "-q", "-p", "oura-sailfish-helper",
                        "--example", "seed_demo", "--", db, Path(tmp) / "fixtures"],
                       cwd=Path(__file__).resolve().parents[1] / "backend", check=True)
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
