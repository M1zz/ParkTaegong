#!/usr/bin/env python3
"""Turns the squid kit's lure photo into a neutral cloth texture the app tints per lure color.

The photo shows one orange lure. Keeping only its brightness (weave, stripes, eye, sinker) lets
EgiEntity multiply in each lure's own body color; the grey sinker uses the same texture untinted.

Usage: python3 tools/bake_egi.py              (needs numpy and Pillow with WebP)
Input:  art-source/squid-kit/egi/egi.json and egi_full.webp   (CC0)
Output: Assets/egi_cloth.jpg and egi.json
"""
import shutil
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "art-source/squid-kit/egi"
OUT = ROOT / "Assets"

photo = np.asarray(Image.open(SRC / "egi_full.webp").convert("RGB"), dtype=np.float64) / 255
# The cloth is saturated orange, so its brightest channel carries the weave best.
value = photo.max(axis=-1)
cloth = np.clip(value / np.percentile(value, 92), 0, 1)
Image.fromarray((cloth * 255 + 0.5).astype(np.uint8)).convert("RGB").save(OUT / "egi_cloth.jpg", quality=90)
shutil.copy(SRC / "egi.json", OUT / "egi.json")
print("baked: egi_cloth.jpg egi.json")
