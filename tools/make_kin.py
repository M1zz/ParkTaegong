#!/usr/bin/env python3
"""Makes the photos and outlines of kinds the kit does not have, out of the two it does: each view is stretched
from the photographed outline onto the new one, and its color moved toward the animal's own.

Usage: python3 tools/make_kin.py            then bake_squid.py and make_catch_picture.py for each id
Input:  art-source/squid-kit/squid/{aori,kouika}.json and .webp   (CC0)
Output: art-source/kin/<id>.json and <id>_{dorsal,ventral,side}.webp
"""
import copy, json
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SRC, OUT = ROOT / "art-source/squid-kit/squid", ROOT / "art-source/kin"
W, H, N = 1672, 941, 64
s = np.linspace(0, 1, N)


def curve(*points):
    """A smooth outline through (position, half width) points."""
    x, y = zip(*points)
    fine = np.interp(np.linspace(-.1, 1.1, 1200), x, y)
    kernel = np.hanning(120)
    soft = np.interp(s, np.linspace(-.1, 1.1, 1200), np.convolve(fine, kernel / kernel.sum(), "same"))
    edge = np.minimum(s, 1 - s).clip(0, .05) / .05       # the two ends stay where they were put
    return soft * edge + np.interp(s, x, y) * (1 - edge)


def at(values, t):
    return np.interp(t, np.linspace(0, 1, len(values)), values)


def grade(photo, tint, strength, light=1.0, contrast=1.0):
    """Keeps the skin's own light and dark, and moves its color to `tint`."""
    lum = photo @ np.array([.3, .59, .11])
    mean = np.asarray(Image.fromarray((lum * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(60))) / 255
    lum = np.clip((mean + (lum - mean) * contrast) * light, 0, 1)[..., None]
    target = np.array(tint) / (np.array(tint) @ np.array([.3, .59, .11])) * lum
    return np.clip(photo * light * (1 - strength) + target * strength, 0, 1)


KINDS = {
    # Swordtip squid: long and slim, a diamond of fin over the back half, short arms, pale with fine red dots.
    "hanchi": dict(
        base="aori", k=3250, x0=470,
        mantle=dict(len=.335, w=curve((0, .033), (.15, .0355), (.5, .035), (.75, .025), (.92, .011), (1, 0)), tall=.95),
        fin=dict(s0=.36, s1=1.0, w=curve((0, 0), (.2, .022), (.45, .044), (.6, .041), (.85, .016), (1, 0))),
        head=dict(len=.044, width=.78), arms=.085,
        color=dict(dorsal=((.86, .62, .56), .55, 1.2, 1.1), ventral=((.92, .84, .82), .5, 1.1, 1), side=((.88, .68, .63), .55, 1.15, 1.1))),
    # Japanese flying squid: a tube with a short arrowhead of fin at the tail, brick red with a dark band down the back.
    "surume": dict(
        base="aori", k=3600, x0=530,
        mantle=dict(len=.265, w=curve((0, .035), (.2, .0385), (.55, .037), (.8, .023), (.94, .009), (1, 0)), tall=1.0),
        fin=dict(s0=.6, s1=1.0, w=curve((0, 0), (.12, .024), (.36, .058), (.55, .05), (.85, .017), (1, 0))),
        head=dict(len=.046, width=.85), arms=.1, band=True,
        color=dict(dorsal=((.5, .29, .22), .65, .85, 1.25), ventral=((.85, .74, .7), .5, 1, 1), side=((.6, .4, .33), .6, .95, 1.2))),
    # Common octopus: a round bag of a body, no fins, and eight arms three times as long.
    "madako": dict(
        base="kouika", k=2750, x0=1150,
        mantle=dict(len=.135, w=curve((0, .027), (.2, .036), (.55, .052), (.8, .047), (.94, .028), (1, 0)), tall=1.12),
        fin=None, head=dict(len=.05, width=.78), arms=.33, fan=True, eye=dict(y=.021, r=.0085),
        color=dict(dorsal=((.55, .31, .21), .7, .85, 1.35), ventral=((.78, .66, .6), .5, 1, 1), side=((.58, .35, .25), .7, .9, 1.3))),
    # Webfoot octopus: a hand's length of octopus, an egg of a body on arms twice as long, sandy gray.
    "iidako": dict(
        base="kouika", k=5200, x0=1130,
        mantle=dict(len=.078, w=curve((0, .0155), (.2, .021), (.55, .028), (.8, .025), (.94, .015), (1, 0)), tall=1.12),
        fin=None, head=dict(len=.027, width=.42), arms=.15, fan=True, eye=dict(y=.0115, r=.0048),
        color=dict(dorsal=((.56, .46, .34), .7, .95, 1.3), ventral=((.8, .74, .66), .5, 1, 1), side=((.58, .48, .37), .7, 1, 1.25))),
}


def photograph(base, view):
    return np.asarray(Image.open(SRC / f"{base}_{view}.webp").convert("RGB"), dtype=np.float64) / 255


def read(photo, px, py):
    px, py = np.clip(px, 0, photo.shape[1] - 1.001), np.clip(py, 0, photo.shape[0] - 1.001)
    x, y = np.floor(px).astype(int), np.floor(py).astype(int)
    fx, fy = (px - x)[..., None], (py - y)[..., None]
    return (photo[y, x] * (1 - fx) + photo[y, x + 1] * fx) * (1 - fy) + (photo[y + 1, x] * (1 - fx) + photo[y + 1, x + 1] * fx) * fy


def make(name, kind):
    old = json.loads((SRC / f"{kind['base']}.json").read_text())
    new = copy.deepcopy(old)
    k = kind["k"]
    m, hd = kind["mantle"], kind["head"]
    ratio = m["w"].max() / max(old["mantle"]["w"])
    tall = lambda side: (m["w"] * np.array(at(old["mantle"][side], s)) / np.maximum(1e-4, at(old["mantle"]["w"], s))).clip(0, .06) * m["tall"]
    new["id"] = name
    new["mantle"] = dict(len=m["len"], w=m["w"].round(5).tolist(), top=tall("top").round(5).tolist(), bot=tall("bot").round(5).tolist())
    new["fin"] = dict(s0=kind["fin"]["s0"], s1=1.0, w=np.interp(np.linspace(0, 1, 48), s, kind["fin"]["w"]).round(5).tolist()) if kind["fin"] \
        else dict(s0=.1, s1=.9, w=[0.0] * 48)
    for key in ("w", "top", "bot"):
        new["head"][key] = [round(v * hd["width"], 5) for v in old["head"][key]]
    new["head"]["len"] = hd["len"]
    new["arms"] = dict(len=kind["arms"], bundle=round(old["arms"]["bundle"] * hd["width"], 5))
    e = old["eye"]
    z = e["z"] / old["head"]["len"] * hd["len"]
    r = kind.get("eye", {}).get("r", e["r"] * hd["width"])
    new["eye"] = dict(z=z, y=kind.get("eye", {}).get("y", e["y"] * hd["width"]), r=r, x=e["x"] * hd["width"])
    for view in ("dorsal", "ventral", "side"):
        new[view] = dict(x0=float(kind["x0"]), yc=H / 2, k=float(k), w=W, h=H)
    new["eye"]["px"] = [round(kind["x0"] - z * k), round(H / 2 - new["eye"]["x"] * k), round(r * k * .62)]

    X, Y = np.meshgrid(np.arange(W, dtype=float), np.arange(H, dtype=float))
    for view in ("dorsal", "ventral", "side"):
        photo, f = photograph(kind["base"], view), old[view]
        # Along the body: tail, opening, front of the head, arm tips.
        ends = lambda o: [-o["mantle"]["len"], 0, o["head"]["len"], o["head"]["len"] + o["arms"]["len"], o["head"]["len"] + o["arms"]["len"] * 1.2]
        z = (kind["x0"] - X) / k
        z_old = np.interp(z, ends(new), ends(old))
        px = f["x0"] - z_old * f["k"]

        def half(o, side):
            """The half width of the animal at each column, sideways or up and down."""
            zz = z if o is new else z_old
            key = {"dorsal": "w", "ventral": "w", "side": "top" if side < 0 else "bot"}[view]
            body = at(o["mantle"][key], (-zz / o["mantle"]["len"]).clip(0, 1))
            head = at(o["head"][key], ((zz / o["head"]["len"] + .15) / 1.15).clip(0, 1))
            reach = ((zz - o["head"]["len"]) / o["arms"]["len"]).clip(0, 1)
            return np.maximum(1e-3, np.where(zz < 0, body, head * (1 - .45 * reach)))

        out = np.zeros((H, W, 3))
        for side in (-1, 1):
            d = (Y - H / 2) / k * side
            a, b = half(new, side), half(old, side)
            inside = d * b / a
            if view == "side":
                off = np.minimum(inside, b * .97)
            else:
                fin = lambda o: at(o["fin"]["w"], ((-(z if o is new else z_old) / o["mantle"]["len"] - o["fin"]["s0"]) / (o["fin"]["s1"] - o["fin"]["s0"])).clip(0, 1)) * (z < 0)
                wing, was = fin(new), fin(old)
                over = ((d - a) / np.maximum(1e-3, wing)).clip(0, 1) * (wing > 1e-3)
                off = np.where(d <= a, np.minimum(inside, b * .98), b + over * was * .97)
            half_plane = d >= 0
            py = f["yc"] + side * off * f["k"]
            out[half_plane] = read(photo, px, py)[half_plane]
        tint, strength, light, contrast = kind["color"][view]
        out = grade(out, tint, strength, light, contrast)
        if kind.get("band") and view == "dorsal":
            stripe = np.exp(-((Y - H / 2) / k / .0095) ** 2)[..., None] * (z < 0)[..., None]
            out = out * (1 - .55 * stripe)
        if view == "dorsal":
            if kind.get("fan"):
                out, new["armTracks"] = fan(out, photo, old, new, kind)
            else:
                t = old["armTracks"]
                xs = np.interp((f["x0"] - np.array(t["x"])) / f["k"], ends(old), ends(new))
                squeeze = hd["width"] * k / f["k"]
                new["armTracks"] = dict(x=(kind["x0"] - xs * k).round(1).tolist(),
                                        tracks=[dict(y=(H / 2 + (np.array(v["y"]) - f["yc"]) * squeeze).round(1).tolist(), hw=round(v["hw"] * squeeze, 1)) for v in t["tracks"]])
        Image.fromarray((out * 255 + .5).astype(np.uint8)).save(OUT / f"{name}_{view}.webp", quality=90)
    (OUT / f"{name}.json").write_text(json.dumps(new))
    print(name, round(ratio, 2))


def fan(out, photo, old, new, kind):
    """Eight long arms, fanned out and curling at the ends, each painted from one arm of the photograph."""
    k, tint = kind["k"], kind["color"]["dorsal"]
    n, start = 24, kind["x0"] - new["head"]["len"] * .8 * k
    length = new["arms"]["len"] * k
    xs = start - np.linspace(0, 1, n) * length
    tracks, u = [], np.linspace(0, 1, n)
    strips = old["armTracks"]
    for i in range(8):
        lane = (i - 3.5) / 3.5
        y = H / 2 + lane * (.022 * k + (u ** .8) * .1 * k) + np.sin(u * 5 + i * 1.7) * 16 * u
        tracks.append(dict(y=y.round(1).tolist(), hw=round(.0125 * k, 1)))
        strip = strips["tracks"][[0, 1, 2, 2, 3, 3, 4, 5][i]]
        U, V = np.meshgrid(np.linspace(0, 1, int(length * 1.6)), np.linspace(-1, 1, 110))
        sx = at(strips["x"], U * .9)
        sy = at(strip["y"], U * .9) + V * strip["hw"] * .8
        color = grade(read(photo, sx, sy), *tint) * (1 - .45 * V[..., None] ** 2)
        r = .0125 * k * (1 - .75 * (U - .55).clip(0) / .45) * 1.06
        X, Y = (start - U * length).round().astype(int), (at(y, U) + V * r).round().astype(int)
        good = (X >= 0) & (X < W) & (Y >= 0) & (Y < H)
        out[Y[good], X[good]] = color[good]
    return out, dict(x=xs.round(1).tolist(), tracks=tracks)


OUT.mkdir(exist_ok=True)
for name, kind in KINDS.items():
    make(name, kind)
