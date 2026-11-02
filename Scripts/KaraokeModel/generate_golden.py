#!/usr/bin/env python3
"""Regenerate synthetic golden data from unmodified PyTorch HTDemucs.

Run in the same isolated Python 3.12 environment as convert_core.py.
No user music is read. The original model's FFT and inverse FFT are used,
independently of the Swift/Accelerate implementation under test.
"""
import json
from pathlib import Path

import numpy as np
import torch
from demucs.pretrained import get_model

torch.set_num_threads(4)
root = Path(__file__).resolve().parents[2]
n = 343980
state = 57
audio = []
for channel in range(2):
    x = np.zeros(n, dtype=np.float32)
    for i in range(n):
        state = (1664525 * state + 1013904223) & 0xffffffff
        noise = np.float32(np.float32((state >> 8) & 65535) / np.float32(65535) - np.float32(.5))
        tone = np.float32(.15 * np.sin(i * (.0628 + channel * .004)))
        x[i] = np.float32(noise * np.float32(.2) + tone)
    audio.append(x)

model = get_model('htdemucs').models[0].eval()
mix = torch.tensor(np.array(audio)[None])
with torch.no_grad():
    vocals = model(mix).numpy()[0, 3]
    spectrum = model._spec(mix)
    roundtrip = model._ispec(spectrum, n)
indices = list(range(4096, n - 4096, 4096))
spectral_indices = list(range(0, 2048 * 336, 4096))
record = {
    'seed': 57, 'samples': n, 'indices': indices,
    'vocals': vocals[:, indices].tolist(),
    'rms': np.sqrt(np.mean(vocals * vocals, axis=1)).tolist(),
    'inputFirst': [x[:10].tolist() for x in audio],
    'spectralIndices': spectral_indices,
    'stftReal': [spectrum[0, c].real.flatten()[spectral_indices].tolist() for c in range(2)],
    'stftImag': [spectrum[0, c].imag.flatten()[spectral_indices].tolist() for c in range(2)],
    'roundtrip': [roundtrip[0, c, indices].tolist() for c in range(2)],
}
destination = root / 'Tests/Fixtures/karaoke-golden.json'
destination.write_text(json.dumps(record, indent=2) + '\n')
print(destination)
