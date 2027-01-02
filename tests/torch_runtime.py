"""Small self-contained TorchScript runtime check. Uses synthetic data only."""
import sys
import time
import resource

start = time.monotonic()
import torch

torch.set_num_threads(1)


class Trend(torch.nn.Module):
    def forward(self, values: torch.Tensor):
        valid = values[torch.isfinite(values)]
        if valid.numel() < 2:
            raise RuntimeError("Need two observations")
        return valid.mean(), valid[-1] - valid[0]


if sys.argv[1] == "create":
    torch.jit.script(Trend()).save(sys.argv[2])
else:
    module = torch.jit.load(sys.argv[2], map_location="cpu").eval()
    with torch.no_grad():
        mean, change = module(torch.tensor([54., float("nan"), 62., 64.]))
    assert mean.item() == 60 and change.item() == 10
    print("TorchScript CPU", torch.__version__, "passed",
          round(time.monotonic() - start, 2), "s including import,",
          resource.getrusage(resource.RUSAGE_SELF).ru_maxrss, "KiB peak RSS")

    # Optional private model, staged only by phone-torch.sh --cva.
    from pathlib import Path
    if Path("cva_1_3_0.pt").is_file():
        from local_cva import run_cva
        started = time.monotonic()
        model = torch.jit.load("cva_1_3_0.pt", map_location="cpu").eval()
        phase = (torch.arange(1500) / 50.) % .86
        waveform = 10000 + 500 * (torch.exp(-((phase - .18) / .085) ** 2)
                                  + .32 * torch.exp(-((phase - .42) / .10) ** 2))
        outputs = run_cva(model=model, ppg=waveform.unsqueeze(0), sampling_hz=50,
                          timestamps=[1700000000000], demographics=[1., 1.78, 35., 9.])
        assert outputs[4].shape == (1, 11) and torch.isfinite(outputs[4]).all()
        print("CVA synthetic segment passed", round(time.monotonic() - started, 2),
              "s for load and inference,", resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,
              "KiB peak process RSS")
