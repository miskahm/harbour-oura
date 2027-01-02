"""Optional NumPy checks for the host-only signal diagnostics."""
import unittest
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
from cva_probe import controls, signal_checks


class SignalTests(unittest.TestCase):
    def test_periodic_and_degraded(self):
        wave = (10000 + 100*np.sin(np.arange(1500)*2*np.pi/50)).round().astype(int).tolist()
        result = signal_checks(wave)
        self.assertAlmostEqual(result['peak_hz_assuming_50'], 1.0)
        self.assertGreater(result['max_autocorrelation'], .99)
        checks = dict(controls(wave, 1503))
        self.assertLess(signal_checks(checks['shuffled'])['max_autocorrelation'], .2)
        self.assertEqual(signal_checks(checks['flat'])['periodicity'], 'flat_or_linear')
        self.assertNotIn('reset', dict(controls(wave, 1506)))
        for i in (11, 25, 39):
            self.assertEqual(checks['reset'][i], wave[i] - wave[i-1])

    def test_malformed(self):
        for wave in [[1]*1499, [float("nan")]*1500]:
            with self.assertRaises(ValueError):
                signal_checks(wave)


if __name__ == '__main__':
    unittest.main()
