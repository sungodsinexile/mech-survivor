"""Makes the two tiling textures that every worn surface shares.

    python tools/make_wear_textures.py        (needs numpy, scipy, pillow)

wear_masks.png   R cracks (1 in the crack)   G chips (raise a threshold to chip more)
                 B broad stains              A scratches running along V
wear_slopes.png  RG slope of the cracks      BA slope of the pits and chips   (0.5 is flat)

Godot must import both as linear data with mipmaps. The .import files next to them do that.
"""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

N = 1024
OUT = Path(__file__).resolve().parent.parent / "materials" / "surfaces"
rng = np.random.default_rng(7)
yy, xx = np.mgrid[0:N, 0:N] / N


def noise(low, high, power=1.6, stretch=(1.0, 1.0)):
    """Tiling cloud noise, 0..1 with an even spread of values."""
    fx = np.fft.fftfreq(N, 1 / N) * stretch[0]
    fy = np.fft.fftfreq(N, 1 / N) * stretch[1]
    f = np.hypot(*np.meshgrid(fx, fy))
    band = np.where((f >= low) & (f <= high), 1 / np.maximum(f, 1) ** power, 0)
    v = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * band).real
    return v.ravel().argsort().argsort().reshape(N, N) / (N * N - 1)


def cracks(cells, width, warp, keep):
    """Edges between random cells, bent, with whole runs missing so nothing looks like a net."""
    p = rng.random((cells, 2))
    tree = cKDTree(p, boxsize=1.0)
    wx = noise(2, 40, 2.1) - 0.5
    wy = noise(2, 40, 2.1) - 0.5
    q = np.stack([(xx + wx * warp) % 1.0, (yy + wy * warp) % 1.0], -1).reshape(-1, 2) % 1.0
    d, _ = tree.query(q, k=2)
    edge = (d[:, 1] - d[:, 0]).reshape(N, N)
    w = width * np.clip((noise(2, 9) - keep) / 0.25, 0, 1) * (0.5 + noise(8, 60))
    return np.clip(1.0 - edge / np.maximum(w, 1e-6), 0, 1) * (w > width * 0.06)


def slope(h, strength):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    return np.clip(gx * 0.5 + 0.5, 0, 1), np.clip(gy * 0.5 + 0.5, 0, 1)


crack = np.maximum(cracks(14, 0.012, 0.07, 0.30), 0.75 * cracks(70, 0.007, 0.03, 0.55))
chip = noise(5, 220, 1.05)
stain = noise(1, 60, 1.7)
scratch = noise(6, 500, 0.5, stretch=(1.0, 22.0))
scratch = np.clip((scratch - 0.86) / 0.14, 0, 1) * np.clip((noise(2, 14) - 0.35) / 0.3, 0, 1)

pits = np.zeros((N, N))
for r, count in ((1.6, 2600), (3.2, 420), (6.0, 60)):
    dots = np.zeros((N, N))
    dots[rng.integers(0, N, count), rng.integers(0, N, count)] = 1
    g = gaussian_filter(dots, r, mode="wrap")
    pits = np.maximum(pits, np.clip(g / g.max() * 1.6, 0, 1))
rough = -pits - 0.5 * np.clip((chip - 0.78) / 0.06, 0, 1)

cx, cy = slope(gaussian_filter(-crack, 0.8, mode="wrap"), 1.5)
px, py = slope(gaussian_filter(rough, 0.7, mode="wrap"), 1.7)


def save(name, *channels):
    Image.fromarray((np.stack(channels, -1) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / name, optimize=True)


OUT.mkdir(parents=True, exist_ok=True)
save("wear_masks.png", crack, chip, stain, scratch)
save("wear_slopes.png", cx, cy, px, py)
