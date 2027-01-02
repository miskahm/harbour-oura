"""Read private cva_capture.py records on stdin. Report diagnostics only, never scores."""
import argparse
import json
import sys

import numpy as np


def signal_checks(samples):
    x = np.asarray(samples, dtype=float)
    if x.shape != (1500,) or not np.isfinite(x).all():
        raise ValueError("Expected 1500 finite samples")
    # Exploratory periodicity check assuming 50 Hz. Remove slow drift, avoiding edge padding.
    y = (x[25:-25] - np.convolve(x, np.ones(51)/51, mode='valid'))
    if np.ptp(x) == 0 or np.linalg.norm(y) < 1e-6:
        return {"periodicity": "flat_or_linear"}
    lags = np.arange(15, 101)
    corr = [float(np.corrcoef(y[:-lag], y[lag:])[0, 1])
            if y[:-lag].std() and y[lag:].std() else 0. for lag in lags]
    spectrum = abs(np.fft.rfft(y*np.hanning(y.size)))**2
    freq = np.fft.rfftfreq(y.size, 1/50)
    band = (freq >= .5) & (freq <= 3.34)
    return dict(peak_hz_assuming_50=round(float(freq[band][spectrum[band].argmax()]), 3),
                max_autocorrelation=round(max(corr), 3),
                lag_samples=int(lags[np.argmax(corr)]), unchanged_deltas=int(np.sum(np.diff(x) == 0)))


def controls(samples, encoded_bytes):
    x = np.asarray(samples)
    # One anchor adds three bytes. The first full packet contains 11 samples,
    # subsequent full packets contain 14 deltas. Only simulate this known layout.
    if encoded_bytes == 1503:
        reset = x.copy()
        for i in range(11, len(x), 14):
            reset[i:i+14] -= x[i-1]
        yield "reset", reset.tolist()
    yield "shuffled", np.random.default_rng(42).permutation(x).tolist()
    yield "flat", [samples[0]] * len(samples)


def probe(samples):
    import torch
    from local_cva import run_cva
    # Match the synthetic interface test in tests/local_models.py. No personal estimate.
    try:
        result = run_cva(ppg=[samples], sampling_hz=50, timestamps=[1700000000000],
                         demographics=[1., 1.78, 35., 9.])
    except torch.jit.Error as exc:
        import re
        code = re.search(r"Exception: (\d+),", str(exc))
        return "rejected_" + (code.group(1) if code else "unknown")
    if result[4].shape != (1, 11) or not torch.isfinite(result[4]).all():
        return "invalid_segment_metrics"
    return "finite_outputs_synthetic_profile"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", action="store_true", help="probe trusted local CVA 1.3.0 with synthetic metadata")
    parser.add_argument("--controls", action="store_true", help="compare deliberately degraded inputs")
    args = parser.parse_args()
    for line in sys.stdin:
        item = json.loads(line)
        wave = item["samples"]
        variants = [("continuous", wave)]
        if args.controls:
            variants.extend(controls(wave, item["encoded_bytes"]))
        for name, samples in variants:
            report = dict(variant=name, packets=item["packets"], span_ticks=item["span_ticks"],
                          session_ticks=item["session_ticks"], **signal_checks(samples))
            if args.model:
                report["interface"] = probe(samples)
            print(json.dumps(report))
