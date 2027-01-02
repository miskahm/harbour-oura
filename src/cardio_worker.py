"""Private CPU worker. Read only gated, dated waveforms on stdin."""
import json
import math
import signal
import sys

signal.alarm(90)
base = "/usr/share/harbour-oura/cva"
sys.path.insert(0, base + "/lib")
import torch

torch.set_num_threads(1)
request = json.load(sys.stdin)
model = torch.jit.load(base + "/cva_1_3_0.pt", map_location="cpu").eval()
daily = {}
with torch.no_grad():
    for day, segments in request["nights"].items():
        times, samples = zip(*segments)
        try:
            age, quality, variance, pwv, metrics = model(
                torch.tensor(samples, dtype=torch.float32), torch.full((len(samples),), 50.),
                torch.tensor(times, dtype=torch.long),
                torch.tensor([request["profile"]], dtype=torch.float32))
        except torch.jit.Error as error:
            if "210," in str(error):
                continue
            raise
        if not all(math.isfinite(x.item()) for x in (age, quality, variance, pwv)):
            continue
        if quality.item() > 0 and age.item() > 0 and pwv.item() > 0:
            daily[day] = [age.item(), pwv.item()]
print(json.dumps(daily, allow_nan=False))
