#!/usr/bin/env python3
"""Cuts the squid out of the kit's photo from above, along the outline measured from it, for the collection.

Usage: python3 tools/make_catch_picture.py [aori|kouika|hanchi|surume|madako]
Input:  art-source/squid-kit/squid/<id>.json and <id>_dorsal.webp   (CC0)
Output: Assets/squid_<id>_cutout.png
"""
import json
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ID = sys.argv[1] if len(sys.argv) > 1 else "aori"
ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / ("art-source/squid-kit/squid" if ID in ("aori", "kouika") else "art-source/kin")
shape = json.loads((SRC / f"{ID}.json").read_text())
photo = Image.open(SRC / f"{ID}_dorsal.webp").convert("RGB")
D, SS = shape["dorsal"], 3
x0, yc, k = D["x0"], D["yc"], D["k"]


def at(values, t):
    return np.interp(t, np.linspace(0, 1, len(values)), values)


def layer(opacity, draw):
    mask = Image.new("L", (photo.width * SS, photo.height * SS), 0)
    draw(ImageDraw.Draw(mask), opacity)
    return mask


def band(xs, half):
    """An outline `half` wide on either side of the midline."""
    return [(x * SS, (yc - h) * SS) for x, h in zip(xs, half)] + [(x * SS, (yc + h) * SS) for x, h in zip(xs[::-1], half[::-1])]


t = np.linspace(0, 1, 200)
mantle, fin, head = shape["mantle"], shape["fin"], shape["head"]
along = x0 + t * mantle["len"] * k
body = at(mantle["w"], t) * k
wing = body + np.where(t >= fin["s0"], at(fin["w"], (t - fin["s0"]) / (fin["s1"] - fin["s0"])), 0) * k


def solid(d, o):
    d.polygon(band(along, body), fill=o)
    d.polygon(band(x0 - (t * 1.15 - .15) * head["len"] * k, at(head["w"], t) * k), fill=o)
    ex, ey, er = shape["eye"]["px"]
    for y in (ey, 2 * yc - ey):
        d.ellipse([(ex - er * .62) * SS, (y - er * .5) * SS, (ex + er * .62) * SS, (y + er * .5) * SS], fill=o)
    for track in shape["armTracks"]["tracks"]:
        xs, ys, n = shape["armTracks"]["x"], track["y"], len(track["y"])
        for i in range((n - 1) * 12):
            u = i / 12
            x, y = np.interp(u, range(n), xs), np.interp(u, range(n), ys)
            r = track["hw"] * (1 - .75 * max(0, u / (n - 1) - .55) / .45)
            d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=o)
    # From the head to where the arms part.
    reach = max(abs(v["y"][0] - yc) + v["hw"] for v in shape["armTracks"]["tracks"]) - 3
    neck = np.linspace(x0 - head["len"] * k, shape["armTracks"]["x"][0] - 8, 30)
    d.polygon(band(neck, np.linspace(head["w"][-1] * k, reach, 30)), fill=o)


alpha = ImageChops.lighter(layer(215, lambda d, o: d.polygon(band(along, wing), fill=o)), layer(255, solid))
alpha = alpha.resize(photo.size, Image.LANCZOS).filter(ImageFilter.GaussianBlur(.8))
photo.putalpha(alpha)
out = photo.crop(alpha.getbbox())
out.thumbnail((760, 760), Image.LANCZOS)
out.save(ROOT / f"Assets/squid_{ID}_cutout.png", optimize=True)
print(out.size, (ROOT / f"Assets/squid_{ID}_cutout.png").stat().st_size // 1024, "KB")
