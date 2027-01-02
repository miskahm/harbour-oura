"""Optional synthetic tests for the isolated PyTorch step worker."""
from pathlib import Path
import sys
import unittest

import torch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))
import step_worker as worker

T = 1800000000000
MINUTE = T // 60000


def packets(offsets):
    return {"gait": [[T + d, [0] * 27] for d in offsets],
            "motion": [[T + d, [0] * 8] for d in offsets]}


def decoder(stamps, data):
    assert stamps.dtype == torch.int64 and data.dtype == torch.float32
    ends = (stamps[:, None] + torch.tensor([-20000, -10000, 0])).flatten()
    return ends[:, None], torch.arange(11).repeat(len(ends), 1).float()


def counter(stamps, data, mt, motion):
    assert data[0].tolist() == [6, 7, 9, 10, 8, 5, 4, 0, 3, 1, 2]
    assert mt.dtype == torch.int64 and motion.dtype == torch.float32
    return torch.stack([stamps - 10000, stamps], 1), torch.ones(len(stamps), 1)


def run(request):
    return worker.estimate(request, decoder, counter, torch)


class StepTest(unittest.TestCase):
    def test_midpoints_and_epoch_precision(self):
        # The last midpoint is exactly one millisecond before a new minute.
        self.assertEqual(run(packets([4999])), [(MINUTE - 1, 3.)])
        self.assertEqual(run(packets([5000])), [(MINUTE - 1, 2.), (MINUTE, 1.)])

    def test_replays_gaps_and_alignment(self):
        self.assertEqual(run(packets([])), [])
        self.assertEqual(run(packets([30000, 30000, 30100, 60000, 150000])),
                         [(MINUTE, 6.), (MINUTE + 2, 3.)])
        request = packets([30000])
        request["motion"] = []
        self.assertEqual(run(request), [])
        request["motion"] = [[T + 80000, [0] * 8]]
        self.assertEqual(run(request), [(MINUTE, 1.)])
        request["motion"][0][0] += 1
        self.assertEqual(run(request), [])

    def test_reject_invalid(self):
        with self.assertRaises(ValueError):
            run(packets([30000, 10000]))
        request = packets([30000])
        request["motion"][0][1][0] = float("nan")
        with self.assertRaises(ValueError):
            run(request)

    def test_context_counted_once(self):
        n = worker.CHUNK + 4
        totals = run(packets(range(30000, n * 30000 + 1, 30000)))
        self.assertEqual(len(totals), n // 2)
        self.assertEqual(sum(v for _, v in totals), n * 3)

    def test_trusted_local_models(self):
        def load(name):
            path = ROOT / "notes/models" / (name + ".pt")
            if not path.exists():
                self.skipTest("local step models absent")
            return torch.jit.load(str(path), map_location="cpu").eval()

        with torch.no_grad():
            result = worker.estimate(packets([30000, 60000, 150000]),
                                     load("steps_motion_decoder_2_0_0"),
                                     load("step_counter_1_3_0"), torch)
            self.assertEqual(result, [(MINUTE, 0.), (MINUTE + 2, 0.)])


if __name__ == "__main__":
    torch.set_num_threads(1)
    unittest.main()
