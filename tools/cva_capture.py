"""Audit feature 13 sessions read-only. Never print raw samples by default."""
import argparse
import collections
import json
import os
import stat
from pathlib import Path
import sqlite3
import sys


def unpack(stream):
    """Signed little-endian 24-bit anchors and signed 8-bit deltas."""
    values = []
    pos = 0
    while pos < len(stream):
        byte = stream[pos]
        pos += 1
        if byte == 0x80:
            if pos + 3 > len(stream):
                raise ValueError("truncated_anchor")
            value = int.from_bytes(stream[pos:pos+3], 'little', signed=True)
            pos += 3
        else:
            if not values:
                raise ValueError("missing_anchor")
            value = values[-1] + (byte if byte < 128 else byte - 256)
        if not -(1 << 23) <= value < (1 << 23):
            raise ValueError("overflow")
        values.append(value)
    return values


def reconstruct(packets):
    if not packets:
        raise ValueError("empty")
    if any(len(body) != 14 for _, body in packets[:-1]) or not 1 <= len(packets[-1][1]) <= 14:
        raise ValueError("packet_length")
    if any(b <= a for (a, _), (b, _) in zip(packets, packets[1:])):
        raise ValueError("packet_order")
    # Concatenate within a single session only. Even an anchor can cross a packet boundary.
    wave = unpack(b''.join(body for _, body in packets))
    if len(wave) != 1500:
        raise ValueError("sample_count")
    return wave


def sessions(rows, counts):
    active = {}
    for serial, stamp, tag, body in rows:
        if tag == 0x81:
            if serial in active:
                active[serial][1].append((stamp, body))
            else:
                counts["orphan_packets"] += 1
            continue
        if tag != 0x6c or not body or body[0] != 13:
            continue
        prior = active.pop(serial, None)
        status = body[1] if len(body) >= 2 else None
        if status in (0, 1):
            if prior:
                counts["interrupted"] += 1
            active[serial] = (stamp, [])
        elif status != 3:
            counts["aborted"] += 1
        elif prior is None:
            counts["missing_start"] += 1
        else:
            start, packets = prior
            try:
                wave = reconstruct(packets)
                if not start <= packets[0][0] <= packets[-1][0] <= stamp:
                    raise ValueError("session_order")
            except ValueError as exc:
                counts[str(exc)] += 1
                continue
            counts["complete"] += 1
            yield dict(packets=len(packets), encoded_bytes=sum(len(b) for _, b in packets),
                       span_ticks=packets[-1][0]-packets[0][0],
                       session_ticks=stamp-start, samples=wave)
    counts["unfinished"] += len(active)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("database", type=Path)
    parser.add_argument("--private-pipe", action="store_true",
                        help="stream sensitive, identifier-free waveforms only to a local analysis pipe")
    args = parser.parse_args()
    if args.private_pipe and not stat.S_ISFIFO(os.fstat(sys.stdout.fileno()).st_mode):
        parser.error("private waveform output requires a pipe")
    counts = collections.Counter()
    with sqlite3.connect(args.database.resolve().as_uri() + '?mode=ro', uri=True) as db:
        rows = db.execute("SELECT serial,ring_timestamp,tag,body FROM events WHERE tag IN (108,129) ORDER BY id")
        for record in sessions(rows, counts):
            if not args.private_pipe:
                record["samples"] = len(record["samples"])
            print(json.dumps(record))
    print(json.dumps(dict(counts)), file=sys.stderr)
