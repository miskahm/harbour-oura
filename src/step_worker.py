"""Private, one-shot CPU worker. Only minute estimates leave the process."""
import json
import math
import signal
import sys
from bisect import bisect_left

BASE = "/usr/share/harbour-oura/cva"
# Decoder order differs from the step eligibility network's feature order.
COUNTER_COLUMNS = [6, 7, 9, 10, 8, 5, 4, 0, 3, 1, 2]
CHUNK = 2880  # one day at full gait coverage
CONTEXT = 60  # neighbouring pairs for the temporal model


def inputs(rows, width):
    if len(rows) > 32000:
        raise ValueError("too many packets")
    times, features = [], []
    for stamp, values in rows:
        if (type(stamp) is not int or not 0 < stamp < 2**53
                or len(values) != width or not all(math.isfinite(x) for x in values)
                or (times and stamp < times[-1])):
            raise ValueError("invalid packet")
        # A gait pair describes about 30 s. Replayed or overlapping pairs
        # can make the decoder emit the same 10 s observations twice.
        if times and stamp - times[-1] < (27000 if width == 27 else 1):
            continue
        times.append(stamp)
        features.append(values)
    return times, features


def estimate(request, decoder, counter, torch):
    gait, raw = inputs(request["gait"], 27)
    motion, axes = inputs(request["motion"], 8)
    totals = {}
    if not gait or not motion:
        return []
    previous_end = None
    for first in range(0, len(gait), CHUNK):
        last = min(first + CHUNK, len(gait))
        lo, hi = max(0, first - CONTEXT), min(len(gait), last + CONTEXT)
        a = bisect_left(motion, gait[lo] - 60000)
        b = bisect_left(motion, gait[hi-1] + 60001)
        if a == b:
            continue
        stamps, data = decoder(torch.tensor(gait[lo:hi], dtype=torch.int64),
                               torch.tensor(raw[lo:hi], dtype=torch.float32))
        stamps = stamps.flatten()
        n = 3 * (hi - lo)
        if (stamps.dtype != torch.int64 or stamps.numel() != n or data.shape != (n, 11)
                or not data.isfinite().all() or not (stamps.diff() > 0).all()):
            raise ValueError("invalid gait features")
        windows, steps = counter(stamps, data[:, COUNTER_COLUMNS],
                                 torch.tensor(motion[a:b], dtype=torch.int64),
                                 torch.tensor(axes[a:b], dtype=torch.float32))
        if (windows.shape != (n, 2) or windows.dtype != torch.int64 or steps.shape != (n, 1)
                or not torch.equal(windows[:, 1], stamps)):
            raise ValueError("invalid counter windows")
        # Keep each pair's three estimates once, discarding the context.
        core = slice(3 * (first - lo), 3 * (last - lo))
        for (start, end), value in zip(windows[core].tolist(), steps[core, 0].tolist()):
            if (not 9000 <= end - start <= 11000 or not 0 <= value <= 60
                    or (previous_end is not None and start < previous_end - 1000)):
                continue
            # The counter aligns (gait end - 10s) and (motion end - 30s)
            # within 30s. Exclude unsupported windows even for a zero output.
            i = bisect_left(motion, end - 10000)
            if i == len(motion) or motion[i] > end + 50000:
                continue
            previous_end = end
            minute = (start + end) // 120000
            totals[minute] = totals.get(minute, 0.) + value
    return sorted(totals.items())


def main():
    signal.alarm(90)
    sys.path.insert(0, BASE + "/lib")
    import torch

    torch.set_num_threads(1)
    request = json.load(sys.stdin)

    def load(name):
        return torch.jit.load(BASE + "/steps/" + name + ".pt", map_location="cpu").eval()

    with torch.no_grad():
        result = estimate(request, load("steps_motion_decoder_2_0_0"),
                          load("step_counter_1_3_0"), torch)
    print(json.dumps(result, allow_nan=False))


if __name__ == "__main__":
    try:
        main()
    except Exception:
        sys.exit(1)
