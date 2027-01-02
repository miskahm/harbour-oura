"""Read-only ring packet consistency checks. Print aggregates only."""
import collections
import json
import sqlite3
import statistics
import sys
from pathlib import Path


def unpack(tag, body):
    if tag == 0x60 and len(body) == 14:
        # Six high octets, six interleaved amplitude/parity octets,
        # then six 2-bit fields in network order and a shift nibble.
        pairs = int.from_bytes(body[-2:], 'big') >> 4
        return [(body[i] << 3) | (((pairs >> (10 - 2*i)) & 3) << 1)
                | (body[i+6] & 1) for i in range(6)]
    if tag == 0x80 and body and len(body) % 2 == 0:
        return [a*8 + b%8 for a, b in zip(body[::2], body[1::2])]
    return []


def recording_evidence(db):
    # These are observations across the database, independent of current modes.
    fields = {0x6f: 'spo2_percent', 0x8b: 'r', 0x73: 'peaks', 0x74: 'intensity',
              0x86: 'bpm', 0x81: 'ppg_samples', 0x7e: 'fields', 0x7f: 'fields'}
    result = {hex(tag): {'packets': 0, 'decoded': 0} for tag in fields}
    quality = collections.Counter()
    placeholders = ','.join('?' for _ in fields)
    halves = {0x7e: set(), 0x7f: set()}
    for tag, serial, stamp, size, payload in db.execute(
            'SELECT tag,serial,ring_timestamp,length(body),decoded_json FROM events '
            f'WHERE tag IN ({placeholders})', tuple(fields)):
        stats = result[hex(tag)]
        stats['packets'] += 1
        data = json.loads(payload or 'null')
        samples = data.get(fields[tag]) if isinstance(data, dict) else None
        if not isinstance(samples, list) or not samples:
            continue
        if tag == 0x86:
            codes = data.get('quality')
            if (not isinstance(codes, list) or len(codes) != len(samples)
                    or size != 3 + 2 * len(samples)
                    or not all(type(v) is int and 0 <= v <= 255 for v in samples + codes)):
                continue
            quality.update(codes)
        if tag in halves:
            if size != 14 or len(samples) != (14 if tag == 0x7e else 13):
                continue
            halves[tag].add((serial, stamp))
        stats['decoded'] += 1
    result['0x86'].update(unvalidated_samples=sum(quality.values()), quality_counts=dict(quality))
    result['gait_pairs'] = sum((serial, (stamp + 1) & 0xffffffff) in halves[0x7f]
                               for serial, stamp in halves[0x7e])
    return result


def audit(db):
    result = recording_evidence(db)
    for tag in (0x80, 0x60, 0x5d):
        stats = collections.Counter()
        errors = []
        previous = {}
        for serial, stamp, body, payload in db.execute(
                'SELECT serial,ring_timestamp,body,decoded_json FROM events WHERE tag=? ORDER BY id', (tag,)):
            stats['packets'] += 1
            v = json.loads(payload or 'null') or {}
            if tag == 0x5d:
                if not body or len(body) % 2 or list(body[::2]) != v.get('hr_bpm') or list(body[1::2]) != v.get('rmssd_ms'):
                    stats['mismatch'] += 1
                else:
                    stats['intervals'] += len(body)//2
                continue
            ibis = unpack(tag, body)
            if not ibis or ibis != v.get('ibi_ms'):
                stats['mismatch'] += 1
                continue
            stats['intervals'] += len(ibis)
            quality = [(b >> 3) & 3 for b in body[1::2]] if tag == 0x80 else [1]*6
            valid = [60000//i for i, q in zip(ibis, quality) if q == 1 and 300 <= i <= 2000]
            if valid != v.get('hr_bpm') or (tag == 0x80 and quality != v.get('quality')):
                stats['mismatch'] += 1
            stats['accepted' if tag == 0x80 else 'plausible_only'] += len(valid)
            if tag == 0x60:
                # The bottom three bits alone cannot turn 60 bpm into >100.
                stats['fast_even_at_max_low_bits'] += sum(300 <= i and (i | 7) < 600 for i in ibis)
                if serial in previous:
                    delta = (stamp - previous[serial]) * 100
                    if 0 < delta <= 12000:
                        errors.append(abs(delta - sum(ibis)))
                previous[serial] = stamp
        if errors:
            stats['adjacent_pairs'] = len(errors)
            stats['median_end_stamp_residual_ms'] = statistics.median(errors)
        result[hex(tag)] = {'packets': 0, **stats}
    return result


if __name__ == '__main__':
    path = Path(sys.argv[1]).resolve().as_uri()
    with sqlite3.connect(path + '?mode=ro', uri=True) as db:
        print(json.dumps(audit(db), indent=2))
