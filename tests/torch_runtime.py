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
