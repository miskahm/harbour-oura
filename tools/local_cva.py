"""Local CPU adapter for trusted CVA models. Never substitute raw PPG for embeddings."""
from pathlib import Path

import torch

MODELS = Path(__file__).resolve().parents[1] / "notes" / "models"


@torch.no_grad()
def run_cva(*, demographics, ppg=None, timestamps=None, sampling_hz=None,
            embeddings=None, model=None):
    """Use 1.3.0 with 50 Hz PPG or 2.1.5 with genuine precomputed embeddings.

    demographics is [sex, height_m, age, ring_size] plus weight_kg for 2.1.5.
    The optional model argument allows reuse of a loaded CPU module.
    """
    if (ppg is None) == (embeddings is None):
        raise ValueError("Provide either PPG or embeddings")
    raw = ppg is not None
    version = "1_3_0" if raw else "2_1_5"
    width = 1500 if raw else 128
    x = torch.as_tensor(ppg if raw else embeddings, dtype=torch.float32, device="cpu")
    if x.ndim != 2 or not x.size(0) or x.size(1) != width or not torch.isfinite(x).all():
        raise ValueError(f"CVA {version} requires finite [N,{width}] inputs")
    demo = torch.as_tensor(demographics, dtype=torch.float32, device="cpu")
    if demo.shape != (4 if raw else 5,) or not torch.isfinite(demo).all():
        raise ValueError(f"Invalid demographics for CVA {version}")
    args = [x]
    if raw:
        if sampling_hz != 50 or timestamps is None:
            raise ValueError("Raw CVA requires 50 Hz PPG and one timestamp per segment")
        times = torch.as_tensor(timestamps, device="cpu")
        if times.shape != (len(x),) or times.is_floating_point() or not (times[1:] > times[:-1]).all():
            raise ValueError("Expected increasing integer timestamps, one per segment")
        args.extend([torch.full((len(x),), 50.), times.long()])
    elif timestamps is not None or sampling_hz is not None:
        raise ValueError("Sampling metadata belongs to the raw PPG input only")
    if model is None:
        model = torch.jit.load(str(MODELS / f"cva_{version}.pt"), map_location="cpu").eval()
    result = model(*args, demo.unsqueeze(0))
    if len(result) != 5 or any(v.numel() != 1 or not torch.isfinite(v).all() for v in result[:4]):
        raise ValueError("CVA returned invalid aggregate outputs")
    return result
