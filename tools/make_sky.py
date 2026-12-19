#!/usr/bin/env python3
"""Paints the sky for each hour, and the ripples on the water, into Assets/.

Each sky comes twice from the same function: `sky_<hour>.jpg` is the whole sphere (the sea, the squid and the rod
are lit by it and mirror it), `view_<hour>.jpg` is the part the angler faces, at finer detail. So what is in the
sky and what is on the water always agree.

World axes: +x out to sea, +y up, +z right. Usage: python3 tools/make_sky.py
"""
import numpy as np
from pathlib import Path
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "Assets"


def lerp(a, b, t):
    return a + (b - a) * t[..., None]


def smooth(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def noise(x, y, seed):
    """Smooth value noise, 0...1."""
    xi, yi = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    u, v = x - xi, y - yi
    u, v = u * u * u * (u * (u * 6 - 15) + 10), v * v * v * (v * (v * 6 - 15) + 10)

    def h(a, b):
        n = (a * 374761393 + b * 668265263 + seed * 974634467) & 0xFFFFFFFF
        n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0

    return (h(xi, yi) * (1 - u) + h(xi + 1, yi) * u) * (1 - v) + (h(xi, yi + 1) * (1 - u) + h(xi + 1, yi + 1) * u) * v


def fbm(x, y, seed, octaves=7):
    total, amp, out = 0, 0.5, 0
    for o in range(octaves):
        out = out + amp * noise(x, y, seed + o)
        total += amp
        amp *= 0.52
        x, y = 1.9 * x + 0.6 * y + 3.1, 1.9 * y - 0.6 * x + 1.7   # turned a little each time, so no grid shows
    return out / total


def direction(azimuth, elevation):
    a, e = np.radians(azimuth), np.radians(elevation)
    return np.array([np.cos(e) * np.cos(a), np.sin(e), np.cos(e) * np.sin(a)])


# azimuth (right of straight out to sea) and elevation of the sun or moon, in degrees; FishingSceneView has the same.
LIGHT = {"day": (-32, 38), "dusk": (-9, 4.5), "night": (-8, 17)}


def sky(hour, d):
    up = np.clip(d[..., 1], 0, 1)
    light = direction(*LIGHT[hour])
    near = np.clip(d @ light, -1, 1)
    angle = np.degrees(np.arccos(near))
    c = lambda *rgb: np.array(rgb, dtype=float)
    base = np.broadcast_to

    if hour == "day":
        out = lerp(base(c(.74, .87, .95), d.shape), c(.33, .62, .9), smooth(0, .35, up))
        out = lerp(out, c(.12, .36, .74), smooth(.25, 1, up))
        out = out + c(1, .95, .85) * (0.35 * np.exp(-angle / 9))[..., None]
    elif hour == "dusk":
        out = lerp(base(c(1, .62, .3), d.shape), c(.93, .46, .36), smooth(0, .13, up))
        out = lerp(out, c(.5, .31, .46), smooth(.1, .36, up))
        out = lerp(out, c(.13, .16, .36), smooth(.3, .85, up))
        away = smooth(20, 150, angle)                       # the sky behind the angler is already blue
        out = lerp(out, c(.3, .3, .46) * (1 - .4 * up[..., None]), .75 * away)
        out = out + c(1, .62, .22) * (0.55 * np.exp(-angle / 7))[..., None]
    else:
        out = lerp(base(c(.085, .15, .25), d.shape), c(.03, .062, .14), smooth(0, .3, up))
        out = lerp(out, c(.012, .022, .06), smooth(.25, 1, up))
        out = out + c(.42, .55, .75) * (0.4 * np.exp(-angle / 4.5) + .1 * np.exp(-angle / 16))[..., None]

    # Clouds lie on a flat layer overhead, so they stretch and crowd toward the horizon as real ones do.
    flat = 1 / (up + .09)
    x, y = d[..., 0] * flat, d[..., 2] * flat
    if hour == "day":
        n = fbm(x * 1.1 + 4, y * 1.1 + 9, 11)
        toward = fbm(x * 1.1 + 4 + .12 * light[0], y * 1.1 + 9 + .12 * light[2], 11)
        cover, shade = smooth(.5, .7, n), np.clip(.75 + 3.2 * (n - toward), 0, 1)
        tint = lerp(base(c(.66, .73, .82), d.shape), c(1, 1, .99), shade)
        cover = cover * .92
    elif hour == "dusk":
        n = fbm(x * .55 + 2, y * 1.5 + 5, 31)
        cover = smooth(.47, .72, n)
        lit = np.exp(-angle / 26) * (1 - .65 * smooth(.6, .8, n))      # thin edges burn, thick middles stay dark
        tint = lerp(base(c(.36, .24, .38), d.shape), c(1, .66, .36), np.clip(1.5 * lit, 0, 1))
        cover = cover * .85
    else:
        n = fbm(x * .7 + 7, y * 1.3 + 2, 53)
        cover = smooth(.5, .78, n) * .7
        tint = lerp(base(c(.05, .075, .13), d.shape), c(.5, .6, .76), np.clip(1.1 * np.exp(-angle / 11), 0, 1))
    cover = cover * smooth(.0, .07, up)
    out = lerp(out, tint, cover)

    if hour == "dusk":
        disc = smooth(1.65, 1.35, angle)
        out = lerp(out, c(1, .95, .74), disc)
        out = out + c(1, .75, .4) * (.5 * np.exp(-np.clip(angle - 1.4, 0, None) / 1.3))[..., None]
    elif hour == "night":
        disc = smooth(1.5, 1.38, angle)
        side, rise = np.cross(light, [0, 1, 0]), None
        side = side / np.linalg.norm(side)
        rise = np.cross(side, light)
        maria = fbm((d @ side) * 70 + 5, (d @ rise) * 70 + 3, 71, 4)
        moon = c(.98, .97, .9) * (.74 + .26 * smooth(.35, .62, maria))[..., None]
        out = lerp(out, moon, disc * (1 - .5 * cover))
    else:
        out = lerp(out, c(1, 1, .96), smooth(2.2, 1.4, angle))
    return out


def save(image, name, rng):
    # A grain of noise keeps the long gradients from breaking into bands.
    image = np.clip(image, 0, 1) * 255 + rng.uniform(-.8, .8, image.shape[:2])[..., None]
    Image.fromarray(np.clip(image + .5, 0, 255).astype(np.uint8)).save(OUT / name, quality=93, subsampling=0)
    print(name, (OUT / name).stat().st_size // 1024, "KB")


def vectors(azimuth, elevation):
    a, e = np.meshgrid(azimuth, elevation)
    return np.stack([np.cos(e) * np.cos(a), np.sin(e), np.cos(e) * np.sin(a)], -1)


def ripples():
    """A tiling normal map of wind ripples: many small waves, all running roughly one way."""
    size, rng = 512, np.random.default_rng(4)
    t = np.arange(size) / size * 2 * np.pi
    u, v = np.meshgrid(t, t)
    dx = dy = 0
    for _ in range(90):
        k = rng.uniform(2, 26)
        a = rng.normal(0, .65)
        i, j = round(k * np.cos(a)), round(k * np.sin(a))
        if i == 0 and j == 0:
            continue
        wave = np.cos(i * u + j * v + rng.uniform(0, 6.28)) * .055 / (np.hypot(i, j) ** .35)
        dx, dy = dx + i / np.hypot(i, j) * wave, dy + j / np.hypot(i, j) * wave
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * .5 + .5) * 255 + .5).astype(np.uint8)).save(OUT / "ripples.png")


def shaft():
    """A shaft of light under water: bright at the top middle, gone at the sides and the bottom."""
    x, y = np.meshgrid((np.arange(64) + .5) / 64, (np.arange(128) + .5) / 128)
    image = np.full((128, 64, 4), 255, np.uint8)
    image[..., 3] = 255 * np.sin(np.pi * x) ** 2 * (1 - y) ** 1.3
    Image.fromarray(image).save(OUT / "shaft.png")


if __name__ == "__main__":
    rng = np.random.default_rng(1)
    for hour in LIGHT:
        # Whole sphere, 1024 x 512: the middle of the picture is -z, and it runs toward +x on the right.
        w, h = 1024, 512
        u, v = (np.arange(w) + .5) / w, (np.arange(h) + .5) / h
        d = vectors((u - .5) * 2 * np.pi - np.pi / 2, (.5 - v) * np.pi)
        whole = sky(hour, d)
        below = smooth(0, -.12, d[..., 1])                  # under the horizon: dim, as the sea is
        save(whole * (1 - .8 * below[..., None]), f"sky_{hour}.jpg", rng)
        # What the angler faces: 45 degrees to either side, from just under the horizon to 57 up.
        a, e = np.radians(np.linspace(-45, 45, 2048)), np.radians(np.linspace(57, -3, 1365))
        save(sky(hour, vectors(a, e)), f"view_{hour}.jpg", rng)
    ripples()
    shaft()
