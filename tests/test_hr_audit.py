"""Synthetic packet coverage checks. Run with python3 -m unittest discover -s tests."""
import json
import sqlite3
import unittest

from tools.hr_audit import audit


class RecordingEvidence(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(':memory:')
        self.addCleanup(self.db.close)
        self.db.execute('CREATE TABLE events(id INTEGER PRIMARY KEY, serial, ring_timestamp, tag, body, decoded_json)')

    def packet(self, tag, data, body=bytes(14), stamp=1, serial='A'):
        self.db.execute('INSERT INTO events VALUES(NULL,?,?,?,?,?)',
                        (serial, stamp, tag, body, json.dumps(data)))

    def test_pairs_require_matching_ring_time_and_dimensions(self):
        self.packet(0x7e, {'fields': [0]*14})
        second = {'fields': [0]*13}
        self.packet(0x7f, second, stamp=2, serial='B')
        self.packet(0x7f, second, stamp=3)
        self.packet(0x7f, second, body=b'', stamp=2)
        self.assertEqual(audit(self.db)['gait_pairs'], 0)
        self.packet(0x7f, second, stamp=2)
        self.assertEqual(audit(self.db)['gait_pairs'], 1)

    def test_always_on_quality_is_diagnostic_only(self):
        data = {'bpm': [53, 55, 0], 'quality': [1, 1, 255]}
        self.packet(0x86, data, bytes(9))
        self.packet(0x86, data, bytes(8))
        self.packet(0x86, dict(data, quality=[1]), bytes(9))
        self.assertEqual(audit(self.db)['0x86'], {
            'packets': 3, 'decoded': 1, 'unvalidated_samples': 3,
            'quality_counts': {1: 2, 255: 1}})

    def test_sensor_payloads(self):
        self.packet(0x80, {'ibi_ms': [1000], 'quality': [1], 'hr_bpm': [60]}, bytes([125, 8]))
        self.packet(0x5d, {'hr_bpm': [54], 'rmssd_ms': [35]}, bytes([54, 35]))
        for tag, key in [(0x6f, 'spo2_percent'), (0x8b, 'r'), (0x73, 'peaks'),
                         (0x74, 'intensity'), (0x81, 'ppg_samples')]:
            self.packet(tag, None)
            self.packet(tag, {key: []})
            self.packet(tag, {key: [1]})
            self.assertEqual(audit(self.db)[hex(tag)], {'packets': 3, 'decoded': 1})
        result = audit(self.db)
        self.assertEqual(result['0x80']['accepted'], 1)
        self.assertEqual(result['0x5d'], {'packets': 1, 'intervals': 1})
        self.assertEqual(result['0x60']['packets'], 0)
