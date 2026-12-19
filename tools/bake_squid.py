#!/usr/bin/env python3
"""Bakes the squid kit's three photos (dorsal, ventral, side) into textures the app can use
with a standard material. Mirrors formOf / buildMantle / headGeometry / bakePhoto in the kit's
squid-kit.js; the Swift mesh in SquidMesh.swift uses the same parameterization for its UVs.

Usage: python3 tools/bake_squid.py [aori|kouika|hanchi|surume|madako]      (needs numpy and Pillow with WebP)
Input:  art-source/squid-kit/squid/<id>.json and <id>_*.webp   (CC0)
Output: Assets/squid_<id>_{body,fin,dorsal,side}.* and squid_<id>.json
"""
import json, shutil, sys
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Assets"
ID = sys.argv[1] if len(sys.argv) > 1 else "aori"
SRC = ROOT / ("art-source/squid-kit/squid" if ID in ("aori", "kouika") else "art-source/kin")   # kin: see make_kin.py
HEIGHT_FIX = 0.8 if ID == "kouika" else 1.0          # SQUIDS.<id>.heightFix
MANTLE_W, HEAD_W, TEX_H = 1024, 256, 512   # atlas: mantle on the left, head on the right

shape = json.loads((SRC / f"{ID}.json").read_text())

def srgb_to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)

def linear_to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)

def load(view):
    return srgb_to_linear(np.asarray(Image.open(SRC / f"{ID}_{view}.webp").convert("RGB"), dtype=np.float64) / 255)

photos = {v: load(v) for v in ("dorsal", "ventral", "side")}

def sample(arr, t):
    arr = np.asarray(arr)
    x = np.clip(t, 0, 1) * (len(arr) - 1)
    i = np.minimum(len(arr) - 2, np.floor(x).astype(int))
    return arr[i] + (arr[i + 1] - arr[i]) * (x - i)

def bilinear(img, px, py):
    h, w, _ = img.shape
    px = np.clip(px, 0, w - 1.001); py = np.clip(py, 0, h - 1.001)
    x0 = np.floor(px).astype(int); y0 = np.floor(py).astype(int)
    fx = (px - x0)[..., None]; fy = (py - y0)[..., None]
    return (img[y0, x0] * (1 - fx) * (1 - fy) + img[y0, x0 + 1] * fx * (1 - fy)
            + img[y0 + 1, x0] * (1 - fx) * fy + img[y0 + 1, x0 + 1] * fx * fy)

def project(P, N):
    """bakePhoto: blend the three photos by which way the surface faces."""
    D, V, S = shape["dorsal"], shape["ventral"], shape["side"]
    x, y, z = P[..., 0], P[..., 1], P[..., 2]
    top = bilinear(photos["dorsal"], D["x0"] - z * D["k"], D["yc"] + x * D["k"])
    bot = bilinear(photos["ventral"], V["x0"] - z * V["k"], V["yc"] + x * V["k"])
    side = bilinear(photos["side"], S["x0"] - z * S["k"], S["yc"] - y / HEIGHT_FIX * S["k"])
    wt = np.maximum(0, N[..., 1]) ** 3
    wb = np.maximum(0, -N[..., 1]) ** 3
    ws = np.abs(N[..., 0]) ** 3 * 1.1
    total = wt + wb + ws
    total[total == 0] = 1
    return (top * wt[..., None] + bot * wb[..., None] + side * ws[..., None]) / total[..., None]

def normals(P):
    """Outward normals of a (rows along the body, cols around it) grid."""
    du = np.gradient(P, axis=0)
    dv = (np.roll(P, -1, axis=1) - np.roll(P, 1, axis=1)) / 2
    n = np.cross(du, dv)
    n /= np.maximum(1e-12, np.linalg.norm(n, axis=-1, keepdims=True))
    radial = P.copy(); radial[..., 2] = 0
    flip = np.sum(n * radial, axis=-1) < 0
    n[flip] *= -1
    return n

# phi starts at the belly midline (-pi/2) so the seam hides underneath, as in the kit.
phi = -np.pi / 2 + (np.arange(TEX_H) + 0.5) / TEX_H * 2 * np.pi
cos, sin = np.cos(phi)[None, :], np.sin(phi)[None, :]
m, hd = shape["mantle"], shape["head"]
head_at = lambda arr, h: sample(arr, (h + 0.15) / 1.15)

def mantle_grid():
    t = (np.arange(MANTLE_W) + 0.5) / MANTLE_W
    s = (-0.035 + 1.035 * (1 - (1 - t) ** 1.35))[:, None]
    sc = np.clip(s, 0, 1)
    a = sample(m["w"], sc) * np.ones_like(cos)
    b = np.where(sin >= 0, sample(m["top"], sc), sample(m["bot"], sc)) * HEIGHT_FIX
    # Collar: blend into the head's back edge where the mantle overlaps it (s < 0).
    ct = np.where(s < 0, -s / 0.035, 0)
    a = a + (head_at(hd["w"], 0.0) * 0.97 - a) * ct
    head_b = np.where(sin >= 0, head_at(hd["top"], 0.0), head_at(hd["bot"], 0.0)) * HEIGHT_FIX * 0.97
    b = b + (head_b - b) * ct
    return np.stack([a * cos, b * sin, -s * m["len"] * np.ones_like(cos)], axis=-1)

def head_grid():
    t = (np.arange(HEAD_W) + 0.5) / HEAD_W
    h = (-0.15 + 1.15 * t)[:, None]
    a = head_at(hd["w"], h) * np.ones_like(cos)
    b = np.where(sin >= 0, head_at(hd["top"], h), head_at(hd["bot"], h)) * HEIGHT_FIX
    return np.stack([a * cos, b * sin, h * hd["len"] * np.ones_like(cos)], axis=-1)

def to_image(linear):
    return Image.fromarray((linear_to_srgb(linear) * 255 + 0.5).astype(np.uint8))

OUT.mkdir(parents=True, exist_ok=True)

# Body atlas: columns run along the body, rows around it.
parts = [project(P, normals(P)) for P in (mantle_grid(), head_grid())]
atlas = np.concatenate(parts, axis=0).transpose(1, 0, 2)
to_image(atlas).save(OUT / f"squid_{ID}_body.png")

# Fin: the photo shows a translucent membrane over a dark backdrop; split it into the membrane's
# own color and its coverage (C = a*F + (1-a)*bg), as the kit's skin shader does.
lum = lambda c: c @ np.array([0.2126, 0.7152, 0.0722])
bg = srgb_to_linear(np.array(shape["bg"]))
FIN_LUM, FIN_MIN, FIN_OPACITY = 0.19, 0.6, 0.82
d = photos["dorsal"]
alpha = np.clip((lum(d) - lum(bg)) / max(0.05, FIN_LUM - lum(bg)), FIN_MIN, 1.0)[..., None]
color = np.clip((d - (1 - alpha) * bg) / alpha, 0, 1)
rgba = np.concatenate([linear_to_srgb(color), alpha * FIN_OPACITY], axis=-1)
Image.fromarray((rgba * 255 + 0.5).astype(np.uint8)).resize((1024, 576), Image.LANCZOS).save(OUT / f"squid_{ID}_fin.png")

# Arms read the dorsal photo directly and eyes the side photo.
for view in ("dorsal", "side"):
    Image.open(SRC / f"{ID}_{view}.webp").convert("RGB").resize((1024, 576), Image.LANCZOS).save(
        OUT / f"squid_{ID}_{view}.jpg", quality=90)

shutil.copy(SRC / f"{ID}.json", OUT / f"squid_{ID}.json")
print("baked:", *(p.name for p in sorted(OUT.glob(f"squid_{ID}*"))))
