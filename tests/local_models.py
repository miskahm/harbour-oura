"""Optional CPU compatibility smoke test. Run only on trusted local TorchScript files."""
from pathlib import Path
import sys

import torch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from local_cva import MODELS, run_cva


def probe(name, model):
    # Synthetic signals exercise the upstream runner call shapes, not accuracy.
    t = torch.tensor
    if name == "cva_2_1_5":
        # Input contract only. Random features have no physiological meaning.
        result = run_cva(model=model, embeddings=torch.randn(16, 128),
                         demographics=[1., 1.78, 35., 9., 75.])
        assert result[4].size(0) == 16
    elif name == "cva_1_3_0":
        phase = (torch.arange(1500) / 50.) % .86
        waveform = 10000 + 500 * (torch.exp(-((phase - .18) / .085) ** 2)
                                  + .32 * torch.exp(-((phase - .42) / .10) ** 2))
        result = run_cva(model=model, ppg=waveform.repeat(8, 1), sampling_hz=50,
                         timestamps=1700000000000 + torch.arange(8) * 30000,
                         demographics=[1., 1.78, 35., 9.])
        assert result[4].size(0) == 8
    elif name == "atlas_trendline_1_1_0":
        # Probe window lengths and rejection of insufficient history.
        # The metric selector is opaque, so these are synthetic linear series.
        for days, window in [(7, 0), (30, 1), (90, 2), (365, 2), (7, 1)]:
            x = torch.arange(days).float()
            y = torch.linspace(60, 70, days)
            result = model(x, y, torch.ones_like(y), t(window), t(0))
            if days == 7 and window == 1:
                assert not result[14] and torch.isnan(result[0])
            else:
                assert result[14] and abs(result[0].item() - 10 / (days - 1)) < 1e-4
    elif name == "stress_daytime_sensing_1_1_0":
        ts = 1798156800.
        result = model(t([45.]), t([ts], dtype=torch.float64),
                       t([ts - 46800], dtype=torch.float64),
                       t([ts - 18000], dtype=torch.float64), t([50.]), t([55.]), t([1.]))
        assert len(result) > 0
    elif name == "illness_detection_0_5_1":
        nan = float("nan")
        series = [torch.full((30, 1), v) for v in (15., 60., 55., 50., 0., 400., 450., nan, nan)]
        scalars = [t([[v]]) for v in (nan, nan, 35., 23., 1., 2., 55., 3., 50., 5., 0., .2, 400., 20.)]
        result = model(*series, *scalars)
        assert len(result) >= 2 and result[1].numel() == 1
    elif name in ("automatic_activity_detection_3_1_12", "automatic_activity_detection_3_1_15"):
        # 3.1.15 replaces three scalar options with optional settings matrices.
        settings = (None, None, None) if name.endswith("_15") else (t(.5), t(10.), t(0.))
        minutes = torch.arange(1440, dtype=torch.float32)
        def signal(width, value):
            data = torch.full((1440, width), value)
            data[:, 0] = minutes
            return data
        result = model(t([2026., 12., 24., 3.]), t([35., 1., 1.78, 75.] + [float("nan")] * 10),
                       signal(2, 1.), signal(12, 0.), signal(9, 0.), signal(2, 35.),
                       signal(2, 65.), None, None, *settings)
        assert len(result) == 3 and result[0].dim() == 2
    else:
        return False
    return True


def main():
    if not hasattr(torch.jit, "load"):
        sys.exit("Requires torch.jit.load (tested with CPU PyTorch 2.8.0)")
    if "--nssa" in sys.argv:
        import nssa_ops  # noqa: F401 - register open_health sleep operators
    paths = sorted(MODELS.glob("*.pt"))
    if not paths:
        sys.exit("No local models in notes/models")
    torch.manual_seed(0)
    torch.set_num_threads(1)
    loaded = ran = blocked = failed = 0
    with torch.no_grad():
        for path in paths:
            try:
                model = torch.jit.load(str(path), map_location="cpu").eval()
                loaded += 1
                if probe(path.stem, model):
                    ran += 1
                    print("Forward passed", path.name)
            except Exception as error:
                if path.stem == "sleepstaging_2_6_0" and "oura_ops::oura_create_windows" in str(error):
                    blocked += 1
                    print("Missing oura_ops::oura_create_windows", path.name)
                else:
                    failed += 1
                    print("Failed", path.name, type(error).__name__, str(error).strip().split("\n")[-1][:160])
    print(f"{loaded}/{len(paths)} loaded, {ran} forwards passed, {blocked} blocked, {failed} unexpected failures")
    return int(failed > 0)


if __name__ == "__main__":
    sys.exit(main())
