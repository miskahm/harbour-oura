"""Model-free tests for the private optical capture audit."""
from collections import Counter
import unittest

from tools.cva_capture import sessions, unpack


def anchor(value):
    return b'\x80' + value.to_bytes(3, 'little', signed=True)


def recording(serial='A', level=1000, stream=None):
    if stream is None:
        stream = anchor(level) + b'\x01' * 1499
    yield serial, 0, 0x6c, bytes([13, 1])
    for offset in range(0, len(stream), 14):
        yield serial, 1 + offset // 14, 0x81, stream[offset:offset+14]
    yield serial, 310, 0x6c, bytes([13, 3])


class CvaCaptureTests(unittest.TestCase):
    def read(self, rows):
        self.stats = Counter()
        return list(sessions(rows, self.stats))

    def test_carry_and_signed_deltas(self):
        self.assertEqual(unpack(anchor(-2) + b'\xff\x02' + anchor(25)), [-2, -3, -1, 25])
        item, = self.read(recording())
        self.assertEqual(item['packets'], 108)
        self.assertEqual(item['samples'], list(range(1000, 2500)))

    def test_anchor_split_at_every_byte(self):
        for offset in (11, 12, 13):
            data = anchor(100) + bytes(offset - 4) + anchor(-33) + bytes(1502 - offset)
            item, = self.read(recording(stream=data))
            self.assertEqual(item['samples'][offset-4:offset-2], [100, -33])

    def test_serial_and_session_isolation(self):
        rows = [r for pair in zip(recording(), recording('B', 70)) for r in pair]
        items = self.read(rows + list(recording(level=20)))
        self.assertEqual([x['samples'][-1] for x in items], [2499, 1569, 1519])

    def test_broken_sessions(self):
        rows = list(recording())
        self.assertFalse(self.read(rows[1:]))
        self.assertFalse(self.read(rows[:-1]))
        self.assertFalse(self.read(rows[:-1] + [('A', 310, 0x6c, bytes([13, 4]))]))
        self.assertFalse(self.read(rows[:6] + rows[7:]))
        self.assertEqual(self.stats['sample_count'], 1)
        self.assertFalse(self.read(rows[:6] + rows[5:]))
        self.assertEqual(self.stats['packet_order'], 1)
        self.assertEqual(len(self.read(rows[:3] + rows)), 1)
        self.assertEqual(self.stats["interrupted"], 1)
        # A restarted session may stand on its own if it has all its rows.

    def test_corrupt_bytes(self):
        for data in [b'\x01', b'\x80\xff', anchor(8388607) + b'\x01']:
            with self.assertRaises(ValueError):
                unpack(data)
