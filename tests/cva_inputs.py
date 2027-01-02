"""Model-free input validation tests for the optional PyTorch host adapter."""
from pathlib import Path
import sys
import unittest

import torch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from local_cva import run_cva


class CvaInputTests(unittest.TestCase):
    def test_raw_segments_are_not_embeddings(self):
        with self.assertRaisesRegex(ValueError, "128"):
            run_cva(embeddings=torch.zeros(2, 1500), demographics=[1, 1.78, 35, 9, 75])

    def test_invalid_signal_metadata(self):
        for rate, times in [(140, [1, 2]), (50, [1]), (50, [2, 1]), (50, [1, 1])]:
            with self.subTest(rate=rate, times=times), self.assertRaises(ValueError):
                run_cva(ppg=torch.zeros(2, 1500), demographics=[1, 1.78, 35, 9],
                        sampling_hz=rate, timestamps=times)

    def test_invalid_aggregates(self):
        def invalid(*args):
            return [torch.tensor(float("nan"))] * 5
        with self.assertRaisesRegex(ValueError, "aggregate"):
            run_cva(embeddings=torch.zeros(2, 128), demographics=[1, 1.78, 35, 9, 75],
                    model=invalid)


if __name__ == "__main__":
    unittest.main()
