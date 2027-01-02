"""Deterministic CVA 2.1.5 runtime checks. Only artificial inputs and a fictional profile."""
from pathlib import Path
import sys
import time
import resource
import torch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from local_cva import MODELS, run_cva


def check_model(model):
    profile = [1., 1.78, 35., 9., 75.]
    for label, inputs in [
        ("zeros", torch.zeros(1, 128)),
        ("seed42", torch.randn(16, 128, generator=torch.Generator().manual_seed(42))),
    ]:
        result = run_cva(model=model, embeddings=inputs, demographics=profile)
        metrics = result[4]
        assert metrics.shape == (len(inputs), 11)
        # 2.1.5 explicitly fills eight unsupported columns with NaN.
        assert torch.isfinite(metrics[:, 5:8]).all()
        assert torch.isnan(metrics[:, :5]).all() and torch.isnan(metrics[:, 8:]).all()
        print("Synthetic interface only", label, "aggregate CVA %.4f, PWV %.4f" %
              (result[0].item(), result[3].item()))
    try:
        model(torch.zeros(1, 1500), torch.tensor([profile]))
    except torch.jit.Error as error:
        if "112," not in str(error):
            raise
    else:
        raise AssertionError("Raw waveform passed 2.1.5 validation")
    print("CVA 2.1.5 raw input rejected as expected")


if __name__ == "__main__":
    torch.set_num_threads(1)
    start = time.monotonic()
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else MODELS / "cva_2_1_5.pt"
    with torch.no_grad():
        check_model(torch.jit.load(str(path), map_location="cpu").eval())
    print("CVA 2.1.5 load and checks %.3f s, peak process RSS %d KiB" %
          (time.monotonic() - start, resource.getrusage(resource.RUSAGE_SELF).ru_maxrss))
