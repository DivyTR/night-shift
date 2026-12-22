"""Paints the workstation's wallpaper: soft layered waves, like any company laptop's default.

    python3 tools/wallpaper.py      -> assets/ui/wallpaper.png
"""
from pathlib import Path

import numpy as np
from PIL import Image

W, H, S = 1920, 1080, 2
OUT = Path(__file__).resolve().parent.parent / "assets" / "ui" / "wallpaper.png"


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float) / 255


x = np.linspace(0, 1, W * S)[None, :]
y = np.linspace(0, 1, H * S)[:, None]
img = rgb("#0c1830") + (rgb("#1b3a5c") - rgb("#0c1830")) * np.clip(y * 0.9 + x * 0.25, 0, 1)[..., None]
glow = np.exp(-(((x - 0.74) / 0.42) ** 2 + ((y - 0.36) / 0.4) ** 2))
img = img + glow[..., None] * rgb("#1f5b78") * 0.55
# Each wave: height of its crest, how it swings, and its colours at the crest and below it.
WAVES = [(0.50, 0.110, 0.80, 0.2, "#2b6f8c", "#14324f"), (0.60, 0.095, 0.95, 1.5, "#2a8290", "#123048"),
         (0.70, 0.085, 0.75, 2.9, "#23597f", "#0f2540"), (0.80, 0.070, 1.05, 4.1, "#1d4a6e", "#0c1c33"),
         (0.91, 0.055, 0.85, 5.6, "#173a5a", "#091527")]
for level, swing, freq, phase, top, low in WAVES:
    crest = level + swing * np.sin(2 * np.pi * freq * x + phase) + swing * 0.35 * np.sin(2 * np.pi * freq * 1.9 * x + phase * 1.7)
    depth = y - crest
    inside = np.clip(depth * H * S / 2 + 0.5, 0, 1)[..., None]
    shade = np.exp(-np.clip(depth, 0, None) / 0.13)[..., None]
    img *= 1 - 0.35 * np.exp(-np.clip(-depth, 0, None) / 0.03)[..., None] * (1 - inside)  # shadow on the one behind
    img = img * (1 - inside) + (rgb(low) + (rgb(top) - rgb(low)) * shade) * inside
img = img.reshape(H, S, W, S, 3).mean(axis=(1, 3))
img += np.random.default_rng(1).uniform(-0.6, 0.6, img.shape) / 255  # no banding in the dark
OUT.parent.mkdir(parents=True, exist_ok=True)
Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT)
print("saved", OUT.name)
