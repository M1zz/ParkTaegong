#!/usr/bin/env python3
"""Draws the fish: no photographs, only numbers. Each is an outline, its fins, its colors and its markings, seen from the side
with the nose to the left. The flounder is drawn as it lies, seen from above.

Usage: python3 tools/make_fish.py [id ...]
Output: Assets/fish_<id>.png (skin and fins, laid over the model), fish_<id>.json (its outline), fish_<id>_cutout.png (its picture)
"""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "Assets"
W, H, UP = 1400, 700, 2         # drawn at twice the size
N = 64
rng = np.random.default_rng(7)


def gaussian_filter(field, size):
    """Blurred along its first two sides."""
    size = size[0] if isinstance(size, tuple) else size
    reach = int(3 * size) + 1
    bell = np.exp(-.5 * (np.arange(-reach, reach + 1) / size) ** 2)
    bell /= bell.sum()
    for side in (0, 1):
        pad = [(0, 0)] * field.ndim
        pad[side] = (reach, reach)
        wide, out = np.pad(field, pad, mode="edge"), np.zeros(field.shape, np.float32)
        for i, share in enumerate(bell):
            out += share * (wide[i:i + field.shape[0]] if side == 0 else wide[:, i:i + field.shape[1]])
        field = out
    return field


def curve(*points):
    """A smooth line through (position, value) points, as a function. It never swings past them."""
    x, y = (np.array(v, dtype=float) for v in zip(*points))
    d = np.diff(y) / np.diff(x)
    m = np.concatenate([[d[0]], np.where(d[1:] * d[:-1] > 0, 2 * d[1:] * d[:-1] / np.where(d[1:] + d[:-1] == 0, 1, d[1:] + d[:-1]), 0), [d[-1]]])

    def line(t):
        t = np.clip(t, x[0], x[-1])
        i = np.clip(np.searchsorted(x, t, side="right") - 1, 0, len(x) - 2)
        wide = x[i + 1] - x[i]
        u = (t - x[i]) / wide
        return (y[i] * (1 + 2 * u) * (1 - u) ** 2 + m[i] * wide * u * (1 - u) ** 2
                + y[i + 1] * u * u * (3 - 2 * u) + m[i + 1] * wide * u * u * (u - 1))
    return line


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(shape, size):
    field = gaussian_filter(rng.standard_normal((shape[0] // 4, shape[1] // 4)), size / 4)
    field = np.asarray(Image.fromarray((field / field.std()).astype(np.float32)).resize((shape[1], shape[0]), Image.BICUBIC))
    return field


# Positions run from 0 at the nose to 1 at the root of the tail; every length is a share of that.
def oval(deep, at, tail, nose=.5, flat=1.0):
    """The back and the belly of a common fish: how deep, where deepest, and how thin before the tail."""
    back = curve((0, .004), (.04, deep * .24 * nose * 2), (.14, deep * .33 * nose * 2 + deep * .06), (at, deep * .52), (.72, deep * .36), (.92, tail), (1, tail * 1.1))
    belly = curve((0, .004), (.04, deep * .16), (.14, deep * .34), (at + .05, deep * .48 * flat), (.72, deep * .31), (.92, tail), (1, tail * 1.1))
    return back, belly


FISH = {
    "bollak": dict(sl=.18, kg=.13, outline=oval(.37, .34, .048), fat=.46, back="5a4a38", side="9a8260", belly="d9cdb2", scale=.02,
                   dorsal=[(.27, .62, .12, 12), (.62, .84, .12, 0)], anal=[(.64, .82, .11, 0)], tail=(.22, .15, .06), pectoral=(.31, .04, .24),
                   fin="7d6a4c", eye=(.135, .062, .052), mouth=.105, bars=(6, .34, "3c3022"), mottle=.12),
    "ureok": dict(sl=.30, kg=.55, outline=oval(.36, .33, .05), fat=.5, back="2b2d2c", side="55574f", belly="b9b6a6", scale=.016,
                  dorsal=[(.27, .64, .11, 13), (.64, .86, .11, 0)], anal=[(.66, .83, .1, 0)], tail=(.2, .15, .03), pectoral=(.32, .05, .22),
                  fin="3a3b37", eye=(.14, .066, .036), mouth=.13, bars=(4, .25, "1b1c1b"), mottle=.45),
    "gwangeo": dict(sl=.42, kg=1.0, outline=(curve((0, .004), (.05, .07), (.18, .15), (.45, .2), (.75, .14), (.93, .05), (1, .05)),
                                            curve((0, .004), (.05, .06), (.18, .145), (.45, .2), (.75, .14), (.93, .05), (1, .05))),
                    fat=.2, back="6b5836", side="7a6640", belly="6b5836", scale=.011, flat=True,
                    dorsal=[(.08, .9, .075, 0)], anal=[(.24, .9, .075, 0)], tail=(.19, .11, -.14), pectoral=(.27, .0, .13),
                    fin="6d5b3c", eye=(.135, .012, .026), eye2=(.12, .075, .026), mouth=.12, mottle=.5, ocelli=True),
    "nongeo": dict(sl=.60, kg=2.2, outline=oval(.25, .36, .04, .46), fat=.52, back="4c5a52", side="a9b3ac", belly="f2f3ee", scale=.0135, shine=1,
                   dorsal=[(.36, .57, .1, 11), (.6, .79, .085, 0)], anal=[(.66, .8, .085, 0)], tail=(.22, .14, .4), pectoral=(.29, .035, .14),
                   fin="77817a", eye=(.095, .032, .023), mouth=.1, spots=("26302c", 46, .0055, .55)),
    "jeongaengi": dict(sl=.22, kg=.15, outline=oval(.27, .36, .016, .5), fat=.5, back="3f6660", side="b5bfb4", belly="f6f5ee", scale=.011, shine=1,
                       dorsal=[(.33, .5, .12, 8), (.53, .93, .075, 0)], anal=[(.58, .93, .07, 0)], tail=(.24, .17, .68), pectoral=(.29, .0, .28),
                       fin="a39c5e", eye=(.115, .035, .036), mouth=.06, scutes=True, gill=True),
    "godeungeo": dict(sl=.32, kg=.45, outline=oval(.215, .4, .012, .5), fat=.66, back="1f5a6d", side="a8bfc0", belly="f7f7f2", scale=.006, shine=1,
                      dorsal=[(.33, .47, .09, 9), (.64, .76, .055, 0)], anal=[(.65, .77, .05, 0)], finlets=5, tail=(.2, .14, .74), pectoral=(.27, .01, .11),
                      fin="4e666a", eye=(.1, .025, .026), mouth=.075, scribble="0f3040"),
    "gamseongdom": dict(sl=.36, kg=1.1, outline=oval(.45, .36, .05, .52), fat=.4, back="3d4347", side="8f979a", belly="e3e5e2", scale=.02, shine=.7,
                        dorsal=[(.27, .62, .125, 11), (.62, .87, .085, 0)], anal=[(.64, .84, .085, 0)], tail=(.25, .19, .42), pectoral=(.32, -.01, .32),
                        fin="33383b", eye=(.15, .075, .034), mouth=.09, bars=(7, .3, "23282b")),
    "chamdom": dict(sl=.40, kg=1.4, outline=oval(.43, .34, .048, .56), fat=.4, back="b0483c", side="df8f80", belly="f7e2da", scale=.02, shine=.6,
                    dorsal=[(.28, .62, .115, 12), (.62, .87, .08, 0)], anal=[(.65, .85, .08, 0)], tail=(.27, .2, .55), pectoral=(.31, -.02, .34),
                    fin="d0705f", eye=(.155, .075, .034), mouth=.09, spots=("4fb4e6", 60, .006, .95)),
    "galchi": dict(sl=1.0, kg=.45, outline=(curve((0, .002), (.03, .012), (.08, .023), (.25, .031), (.6, .025), (.88, .009), (1, .001)),
                                           curve((0, .003), (.03, .014), (.08, .024), (.25, .031), (.6, .025), (.88, .009), (1, .001))),
                   fat=.3, back="8d99a5", side="dfe5ea", belly="f2f5f7", scale=0, shine=1.4, dorsal=[(.085, .9, .026, 0)], anal=[], tail=None,
                   pectoral=(.11, -.005, .035), fin="aab2b8", eye=(.042, .006, .0085), mouth=.05, teeth=True),
    "samchi": dict(sl=.62, kg=1.8, outline=oval(.175, .4, .012, .46), fat=.56, back="3c5568", side="b3bec4", belly="f5f6f4", scale=.005, shine=1,
                   dorsal=[(.25, .52, .065, 16), (.55, .68, .07, 0)], anal=[(.57, .7, .065, 0)], finlets=8, tail=(.19, .16, .8), pectoral=(.23, .005, .12),
                   fin="465866", eye=(.085, .018, .0165), mouth=.085, spots=("2d4150", 70, .0095, .7), rows=True),
}


def draw(name):
    f = FISH[name]
    top, bot = f["outline"]
    w, h = W * UP, H * UP
    tail_len = f["tail"][0] if f["tail"] else 0
    k = min(w * .94 / (1 + tail_len * 1.02), h * .9 / (2 * max(top(.4) + f["dorsal"][0][2], bot(.45) + .13 * (len(f["anal"]) > 0))))
    x0, yc = (w - k * (1 + tail_len)) / 2, h / 2
    X, Y = np.meshgrid(np.arange(w, dtype=np.float32), np.arange(h, dtype=np.float32))
    x, y = (X - x0) / k, (yc - Y) / k              # y is up
    t, b = top(x), bot(x)
    px = 1 / k
    inside = (x > 0) & (x < 1)
    half = np.where(y > 0, t, b)
    v = np.where(inside, y / np.maximum(half, 1e-4), 2)        # 1 on the back's edge, -1 on the belly's
    body = np.clip((half - np.abs(y)) / px / 1.5 + .5, 0, 1) * inside

    back, side, belly, fin = (rgb(f[c]) for c in ("back", "side", "belly", "fin"))
    mix = lambda a, c, m: a * (1 - m[..., None]) + c * m[..., None]
    soft = noise((h, w), 26)
    if f.get("flat"):
        col = np.ones((h, w, 3)) * side
    else:
        col = mix(np.ones((h, w, 3)) * side, back, step(.12, .78, v + .05 * soft))
        col = mix(col, belly, step(.05, -.62, v + .05 * soft))
    head = step(.27, .2, x + .035 * (v ** 2))
    if f.get("bars"):
        n, strength, tone = f["bars"]
        wave = .5 + .5 * np.cos((x * 1.0 + .03 * np.sin(v * 2.5) + .012 * soft - .3) * 2 * np.pi * n / .75)
        col = mix(col, rgb(tone), strength * step(.45, .95, wave) * step(-.55, .25, v) * (1 - .6 * head))
    if f.get("mottle"):
        m = noise((h, w), 34) * .6 + noise((h, w), 12) * .5
        col = mix(col, back * .55, f["mottle"] * step(.3, 1.2, m) * (1 if f.get("flat") else step(-.75, .1, v)))
        col = mix(col, side * 1.35 + .04, f["mottle"] * .5 * step(.4, 1.4, -m))
    if f.get("ocelli"):
        for _ in range(60):
            cx, cv, r = rng.uniform(.14, .92), rng.uniform(-.86, .86), rng.uniform(.006, .014)
            d = np.hypot(x - cx, y - cv * float(top(cx))) / r
            pale = rng.random() < .55
            col = mix(col, rgb("d9cda6" if pale else "2f2515"), .6 * step(1.15, .75, d))
            if pale: col = mix(col, rgb("3a2e1a"), .5 * step(.35, .0, np.abs(d - 1.35)))
    if f.get("scribble"):
        wig = np.sin(x * 92 + 5 * np.sin(y * 62 + 1.3 * soft) + 1.2 * soft)
        col = mix(col, rgb(f["scribble"]), .88 * step(.1, .55, wig) * step(.2, .36, v) * step(.14, .2, x))
        dots = np.sin(x * 125 + 2 * soft) * np.sin(y * 170 + 1.5 * soft)
        col = mix(col, rgb("5f7f86"), .35 * step(.5, .8, dots) * step(.1, -.02, v) * step(-.6, -.3, v) * step(.2, .3, x))
    if f.get("spots"):
        tone, n, r0, strength = f["spots"]
        for i in range(n):
            cx = rng.uniform(.2, .9)
            cv = [.42, .08, -.26][i % 3] + rng.uniform(-.1, .1) if f.get("rows") else rng.uniform(.05, .85)
            r = r0 * rng.uniform(.65, 1.25)
            d = np.hypot((x - cx) * (.75 if f.get("rows") else 1), y - cv * float(top(cx) if cv > 0 else bot(cx))) / r
            col = mix(col, rgb(tone), strength * step(1.2, .7, d))

    # Scales: each row laps over the next toward the tail.
    if f["scale"]:
        # Every other column stands half a scale lower. Where they lap, the one nearer the head is on top.
        size = f["scale"]
        sx, sy = x / (size * .62), y / size
        lap, seen = np.full((h, w), 1.0, np.float32), np.zeros((h, w), bool)
        for c in (-1, 0, 1):
            col_at = np.floor(sx) + c
            low = .5 * (col_at % 2)
            d = np.hypot((sx - col_at) * .62, sy - low - np.round(sy - low)) / .68
            hit = (d < 1) & ~seen
            lap[hit] = d[hit]
            seen |= hit
        edge = step(.78, .98, lap)
        amount = step(.2, .26, x + .03 * v * v) * step(1.0, .9, x) * step(1.0, .85, np.abs(v))
        col = col * (1 + (.1 * (.6 - lap) - .2 * edge) * amount)[..., None]
        glint = noise((h, w), 5)
        col = col + (.05 * glint * amount * f.get("shine", .3))[..., None]
    # The sheen along a silver flank.
    if f.get("shine"):
        band = np.exp(-((v - .02) / .34) ** 2)
        col = col * .86 + (.1 * f["shine"] * band * (1 + .5 * noise((h, w), 60)))[..., None] * np.array([1, 1.02, 1.05])
    # The line along its side.
    if not f.get("flat"):
        dip = t * (.42 - .3 * step(.35, .75, x)) if not f.get("scutes") else t * (.5 - .5 * step(.4, .62, x))
        line = np.exp(-((y - dip) / .0025) ** 2) * step(.22, .26, x) * step(1, .97, x)
        col = col * (1 - .28 * line)[..., None]
        if f.get("scutes"):
            plate = step(.011, .007, np.abs(y - dip)) * step(.55, .66, x) * (.55 + .45 * np.sin(x * 420))
            col = mix(col, rgb("d8d7c2"), .75 * plate)
    # It runs out into the tail.
    if f["tail"]: col = mix(col, fin, .85 * step(.93, 1.0, x))
    # The head: its plate, the edge of the gill cover, the mouth, the eye.
    gx = .235 if not f.get("ribbon") and f["sl"] < .95 else .09
    gill = gx + .035 * np.cos(np.clip(v, -1, 1) * 1.5) - .03
    span = gx / .235
    col = col * (1 - .3 * np.exp(-((x - gill) / (.005 * span)) ** 2) * step(.95, .6, np.abs(v)))[..., None]
    col = col * (1 - .14 * np.exp(-((x - gill + .05 * span) / (.006 * span)) ** 2) * step(.7, .4, np.abs(v + .1)))[..., None]
    col = mix(col, side * .9 + .06, .22 * step(gill, gill - .05 * span, x) * step(.9, .3, np.abs(v)))
    if f.get("gill"):
        col = mix(col, rgb("101413"), .9 * step(1.1, .7, np.hypot(x - gx - .005, (y - .02)) / .012))
    m = f["mouth"]
    lip = -.35 * x if not f.get("flat") else .0 * x
    jaw = np.exp(-((y - lip - .0) / (.0038 * max(span, .5))) ** 2) * (x > 0) * step(m, m * .92, x)
    col = col * (1 - .7 * jaw)[..., None]
    if f.get("teeth"):
        col = mix(col, np.ones(3), .8 * step(.0045, .003, np.abs(y - lip)) * step(.2, .8, np.sin(x * 900)) * step(m, m * .9, x) * (x > .004))
    for e in ("eye", "eye2"):
        if e not in f: continue
        ex, ey, er = f[e]
        er *= .84
        d = np.hypot(x - ex, y - ey) / er
        col = col * (1 - .25 * step(1.5, 1.0, d))[..., None]
        col = mix(col, rgb("1a1612"), .8 * step(1.12, 1.0, d))
        iris = rgb("a8843a") if not f.get("shine") else rgb("b9ac7c")
        col = mix(col, iris[None, None] * (1.15 - .5 * np.clip(d - .5, 0, 1) + .2 * np.clip((ey - y) / er, -1, 1))[..., None], step(1, .9, d))
        col = mix(col, rgb("050607"), step(.6, .52, d))
        col = mix(col, np.ones(3), .95 * step(.2, .12, np.hypot(x - ex + .28 * er, y - ey - .3 * er) / er))

    alpha, fins = body.copy(), np.zeros((h, w))
    paint = np.where(body[..., None] > .5, col, 0)

    def lay(mask, color):
        nonlocal paint, alpha
        show = mask * (1 - body)
        paint = paint * (1 - show[..., None]) + color * show[..., None]
        alpha = np.maximum(alpha, show * .93)

    def rays(u, n, spine):
        r = np.abs((u * n) % 1 - .5) * 2
        return (.72 + .4 * step(.35, .9, r)) if spine else (.8 + .28 * r)

    for group, sign, edge in ((f["dorsal"], 1, top), (f["anal"], -1, bot)):
        for a, z, tall, spines in group:
            base = x.copy()
            for _ in range(3):
                d = sign * y - edge(base)
                base = x - .5 * np.maximum(d, 0)
            d = sign * y - edge(base)
            u = np.clip((base - a) / (z - a), -.2, 1.2)
            up = np.clip(u, 0, 1)
            if spines:
                tooth = (u * spines) % 1
                high = tall * step(-.02, .22, u) * (1 - .45 * u) * (1 - .34 * tooth)
                tone = rays(u, spines, True)
            else:
                high = tall * step(-.03, .16, u) * (1 - .5 * up ** 1.4) * step(1.02, .94, u)
                if z - a > .5: high = tall * np.sin(np.clip(u, 0, 1) * np.pi) ** .45
                tone = rays(u, int((z - a) * 90) + 6, False)
            mask = np.clip((high - d) / px / 2, 0, 1) * (d > -2 * px) * (u > 0) * (u < 1)
            color = fin * tone[..., None] * (1.08 - .35 * np.clip(d / tall, 0, 1))[..., None]
            if f.get("ocelli"): color = mix(color, rgb("33291a"), .55 * step(.4, 1.1, noise((h, w), 18)))
            lay(mask, color)
    for i in range(f.get("finlets", 0)):
        at = .79 + .035 * i if f["finlets"] < 6 else .72 + .031 * i
        for sign, edge in ((1, top), (-1, bot)):
            d = sign * y - edge(x)
            u = (x - at) / .026
            lay(np.clip((.016 * (1 - u) * (u > 0) * (u < 1) + .004 - d) / px, 0, 1) * (d > -px) * (u > 0) * (u < 1), fin * np.ones((h, w, 1)))
    if f["tail"]:
        long, spread, fork = f["tail"]
        xi = (x - .985) / (long + .015)
        root = float(top(1))
        wide = root + (spread - root) * np.clip(xi, 0, 1) ** .72
        q = np.clip(np.abs(y) / wide, 0, 1.2)
        end = 1 - fork * np.clip(1 - q, 0, 1) ** 1.25 if fork > 0 else 1 + fork * q ** 2.4
        mask = np.clip((wide - np.abs(y)) / px, 0, 1) * np.clip((end - xi) * long / px, 0, 1) * (xi > 0)
        tone = rays(y / wide * .5 + .5, 26, False) * (1 - .22 * step(.75, 1, xi / np.maximum(end, .2)))
        color = fin * tone[..., None]
        if name == "chamdom": color = mix(color, rgb("2a1513"), .85 * step(.9, .99, xi / np.maximum(end, .2)))
        if f.get("ocelli"): color = mix(color, rgb("33291a"), .55 * step(.4, 1.1, noise((h, w), 18)))
        lay(mask, color)

    # The pectoral fin, on a picture of its own: the model wears one on each side.
    px0, py0, plen = f["pectoral"]
    a, b2 = (x - px0) / plen, (y - py0 + .25 * (x - px0)) / plen
    leaf = (.3 if plen < .26 else .22) * np.clip(np.sin(np.clip(a, 0, 1) ** (.6 if plen < .26 else .5) * np.pi), 0, 1) ** .85
    pec = np.clip((leaf - np.abs(b2)) * plen / px / 2, 0, 1) * (a > 0) * (a < 1)
    pecs = np.clip(fin * 1.12, 0, 1) * rays(np.clip(b2 / np.maximum(leaf, .02), -1, 1) * .5 + .5, 9, False)[..., None]

    def save(image, a, file, size, crop=False):
        rgba = np.dstack([np.clip(image, 0, 1), np.clip(a, 0, 1)])
        # Color runs out past the edge, so nothing dark bleeds in when it is made smaller.
        solid = rgba[..., 3] > .02
        blur, weight = gaussian_filter(rgba[..., :3] * solid[..., None], 2.5), gaussian_filter(solid.astype(np.float32), 2.5)
        rgba[..., :3] = np.where(solid[..., None], rgba[..., :3], blur / np.maximum(weight, 1e-3)[..., None])
        picture = Image.fromarray((np.clip(rgba, 0, 1) * 255 + .5).astype(np.uint8), "RGBA")
        if crop:
            ys, xs = np.where(a > .05)
            picture = picture.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
            picture.thumbnail((size, size), Image.LANCZOS)
        else:
            picture = picture.resize((W, H), Image.LANCZOS)
        picture.save(OUT / file, optimize=True)

    skin = np.where(inside[..., None] & (body > 0)[..., None], col, paint)
    save(np.where(body[..., None] > .5, col, paint), alpha, f"fish_{name}.png", 0)
    small = pec > 0
    ys, xs = np.where(small)
    box = (max(0, xs.min() - 4), max(0, ys.min() - 4), xs.max() + 4, ys.max() + 4)
    piece = Image.fromarray((np.clip(np.dstack([np.broadcast_to(pecs, (h, w, 3)), pec * .9]), 0, 1) * 255).astype(np.uint8)[box[1]:box[3], box[0]:box[2]], "RGBA")
    piece.thumbnail((256, 256), Image.LANCZOS)
    piece.save(OUT / f"fish_{name}_fin.png", optimize=True)

    # The picture is lit from above, as the model is by its own lamps.
    round_ = np.sqrt(np.clip(1 - v ** 2, 0, 1))
    light = np.where(body > .5, .62 + .5 * round_ + (.12 * v if not f.get("flat") else 0), 1)
    lit = np.where(body[..., None] > .5, col, paint) * light[..., None]
    gloss = np.exp(-((v - .5) / .13) ** 2) * step(.02, .15, x) * step(.98, .8, x) * (body > .5) * (0 if f.get("flat") else .2)
    lit = lit + gloss[..., None]
    lit = lit * (1 - pec * .92)[..., None] + pecs * .95 * (pec * .92)[..., None]
    save(lit, np.maximum(alpha, pec * .9), f"fish_{name}_cutout.png", 900, crop=True)

    s = np.linspace(0, 1, N)
    tall = (top(s) + bot(s)) / 2
    wide = tall * f["fat"] * np.where(s < .25, 1.15, 1.1 - .35 * step(.5, 1, s))
    (OUT / f"fish_{name}.json").write_text(json.dumps(dict(
        id=name, length=f["sl"], weight=f["kg"], flat=bool(f.get("flat")),
        top=top(s).round(5).tolist(), bottom=bot(s).round(5).tolist(), width=wide.round(5).tolist(),
        frame=dict(x0=x0 / UP, yc=yc / UP, k=k / UP, w=W, h=H), tail=tail_len,
        pectoral=dict(x=px0, y=py0, left=(px0 - (box[0] - x0) / k), right=((box[2] - x0) / k - px0), up=((yc - box[1]) / k - py0), down=(py0 - (yc - box[3]) / k)))))
    print(name, round(k / UP), flush=True)


if __name__ == "__main__":
    from multiprocessing import Pool
    names = sys.argv[1:] or list(FISH)
    with Pool(4) as pool:
        pool.map(draw, names)
