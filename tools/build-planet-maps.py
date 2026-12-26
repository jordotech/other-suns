#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "pillow"]
# ///
"""Draw the cartoon maps of the Sun's eight planets, checked before any file is written.

Usage: uv run tools/build-planet-maps.py SOURCES
SOURCES holds four public images, which stay out of the repo:
  Mercury.jpg  NASA/Johns Hopkins APL/Carnegie Institution, PIA17386
  Earth.jpg    NASA Earth Observatory, Blue Marble Next Generation, world.200407.3x5400x2700.jpg
  Mars.jpg     USGS Astrogeology, mars_viking_mdim21_clrmosaic_global_1024.jpg
  Jupiter.jpg  NASA/JPL/Space Science Institute, PIA07782
The other four planets show cloud and are drawn from nothing but their colours. Each map is 2048 x 1024 in a few flat
colours, longitude -180 at the left and north at the top.
"""
import io
import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageFilter

W, H = 2048, 1024
OUT = pathlib.Path(__file__).parent.parent / "OtherSuns/Assets.xcassets/Planets"
lon = np.linspace(-180, 180, W, endpoint=False)[None, :].repeat(H, 0)
lat = np.linspace(90, -90, H)[:, None].repeat(W, 1)
la, lo = np.radians(lat), np.radians(lon)
P = np.stack([np.cos(la) * np.cos(lo), np.cos(la) * np.sin(lo), np.sin(la)], -1)


def noise(seed, f, n=24):
    """Waves across the ball, so there is no seam at the date line or the poles."""
    r, o = np.random.default_rng(seed), 0
    for _ in range(n):
        k = r.normal(size=3)
        o = o + np.sin(P @ (k * f / np.linalg.norm(k)) + r.uniform(0, 2 * np.pi))
    return o / np.sqrt(n / 2)


def blur(a, x, y=None):
    """Gaussian, `x` and `y` in map pixels, wrapped round the date line."""
    def one(a, s, axis):
        k = np.exp(-np.arange(-3 * s, 3 * s + 1) ** 2 / (2 * s * s))
        pad = [(0, 0)] * 2
        pad[axis] = (3 * s, 3 * s)
        a = np.pad(a, pad, mode="wrap" if axis == 1 else "edge")
        return np.apply_along_axis(np.convolve, axis, a, k / k.sum(), "valid")
    return one(one(a, x, 1), y or x, 0)


def source(folder, name, shift=0):
    """A source's red, green and blue, 0 to 255; `shift` turns it so that longitude 0 is in the middle."""
    a = np.asarray(Image.open(folder / f"{name}.jpg").convert("RGB").resize((W, H), Image.LANCZOS), float)
    return np.moveaxis(np.roll(a, shift, 1), -1, 0)


def steps(v, n, inside=None):
    """`v` cut into `n` levels of equal area."""
    chosen = v if inside is None else v[inside]
    return np.digitize(v, np.quantile(chosen, np.linspace(0, 1, n + 1)[1:-1]))


def smooth(index, size=9):
    """Clears specks smaller than a few pixels."""
    wide = np.pad(index.astype("uint8"), ((0, 0), (size, size)), mode="wrap")
    return np.asarray(Image.fromarray(wide).filter(ImageFilter.ModeFilter(size)))[:, size:-size].copy()


def bands(n, count, wobble, seed):
    y = lat / 90 + wobble * noise(seed, 7)
    return np.clip(((y + 1) / 2 * n).astype(int), 0, n - 1) % count


def ellipse(x, y, wide, tall):
    return ((lon - x) / wide) ** 2 + ((lat - y) / tall) ** 2


def mercury(folder):
    r, g, b = source(folder, "Mercury", W // 2)
    # The poles are smeared by the map's shape, so they fade to the middle tone.
    warm, bright = blur(r - b, 6), blur((r + g + b) / 3, 5)
    edge = np.clip((np.abs(lat) - 66) / 10, 0, 1)
    v = warm * (1 - edge) + np.median(warm) * edge + 12 * noise(3, 9) * edge
    i = steps(v, 4)
    i[(bright - blur(bright, 40) > 16) & (edge == 0)] = 4  # young craters and their rays
    return smooth(i), [0x7D7787, 0x968D98, 0xAFA3A6, 0xC7B8B2, 0xE9DFD6]


def venus(_):
    return np.floor((noise(5, 4) + lat / 28) * 1.6).astype(int) % 4, [0xE9D48A, 0xF5E6AE, 0xDCC06E, 0xF0DB98]


def earth(folder):
    r, g, b = source(folder, "Earth")
    sea = blur(((r + g + b < 95) & (b > r + 4) | (r + g + b < 30)).astype(float), 3) > 0.5
    shallow = blur((~sea).astype(float), 9) > 0.08
    i = np.where(noise(14, 2.5) > 0, 1, 0)
    i[shallow] = 2
    green, dry = 3 + (blur(g + r, 6) < 135), blur(r - b, 6) > 45
    i[~sea] = np.where(dry & (blur(r, 6) > 115), 5, green)[~sea]
    ice = blur((np.minimum(np.minimum(r, g), b) > 175).astype(float), 4) > 0.5
    i[ice & (np.abs(lat) > 55) | (lat + 3 * noise(16, 9) > 82) | (lat < -86)] = 6
    return smooth(i), [0x2F69D9, 0x3D7DF0, 0x58B4F5, 0x58B957, 0x3E9A4B, 0xEBCB7A, 0xF7FBFF]


def mars(folder):
    r, g, b = source(folder, "Mars")
    v = blur(r, 6)
    i = steps(v, 4, np.abs(lat) < 65)
    i[(lat + 3 * noise(7, 9) > 79) | (lat - 3 * noise(9, 9) < -84)] = 4
    return smooth(i), [0x9C3F24, 0xC65A33, 0xE07B49, 0xEFA06B, 0xFFF4EA]


def jupiter(folder):
    r, g, b = source(folder, "Jupiter")
    light, red = blur((r + g + b) / 3, 14, 4), blur(r - b, 14, 4)
    i = np.where(red > 62, 0, np.where(red > 34, 1, np.where(light > 178, 3, 2)))
    i[(np.abs(lat) > 52)] = np.where(noise(1, 5) * 4 + np.abs(lat) > 66, 1, 2)[np.abs(lat) > 52]
    spot = ellipse(*SPOT, 11, 7)
    i[spot < 1.6], i[spot < 1], i[spot < 0.35] = 3, 4, 5
    return smooth(i), [0xB56A45, 0xD09A6A, 0xE8C79A, 0xF8ECD4, 0xD2553B, 0xE8775A]


SPOT = -47, -20  # the Great Red Spot, where the source has it; the real one drifts


def saturn(_):
    return bands(13, 4, 0.006, 2), [0xF2DDA6, 0xE3C27E, 0xF8EBC4, 0xD9B26C]


def uranus(_):
    return bands(7, 3, 0.02, 4), [0x9FE3E6, 0xB4ECEC, 0x8FD8DF]


def neptune(_):
    i = bands(8, 3, 0.03, 3)
    i[ellipse(30, -20, 16, 7) < 1] = 3
    return i, [0x3E6BEB, 0x4F86F7, 0x3458CF, 0x24409E]


def png(index, colors):
    image = Image.fromarray(index.astype("uint8"), "P")
    image.putpalette([c >> s & 255 for c in colors for s in (16, 8, 0)])
    data = io.BytesIO()
    image.save(data, "PNG", optimize=True)
    return data.getvalue()


def check(maps, files):
    def at(name, x, y):
        index, colors = maps[name]
        return colors[index[round((90 - y) / 180 * (H - 1)), round((x + 180) / 360 * W) % W]]
    rgb = lambda c: (c >> 16, c >> 8 & 255, c & 255)
    sea = {0x2F69D9, 0x3D7DF0, 0x58B4F5}
    for x, y in [(20, 0), (-100, 45), (133, -25), (-60, -5), (100, 60)]:
        assert at("Earth", x, y) not in sea, f"Earth should be land at {x}, {y}"
    for x, y in [(-30, 0), (-150, 0), (80, -30), (-40, 40)]:
        assert at("Earth", x, y) in sea, f"Earth should be sea at {x}, {y}"
    assert at("Earth", 15, 23) == 0xEBCB7A, "the Sahara is sand"
    assert at("Earth", 0, -85) == at("Earth", -42, 74) == 0xF7FBFF, "Antarctica and Greenland are ice"
    assert sum(rgb(at("Mars", 70, 10))) < sum(rgb(at("Mars", 20, 20))), "Syrtis Major is darker than Arabia"
    assert at("Mercury", 162, 31) != at("Mercury", -20, 0), "Caloris stands out"
    red = lambda c: rgb(c)[0] - rgb(c)[2]
    assert red(at("Jupiter", SPOT[0], SPOT[1] + 5)) > red(at("Jupiter", SPOT[0] + 180, -22)), "the spot is redder"
    for name, (index, colors) in maps.items():
        assert index.shape == (H, W) and index.max() < len(colors), name
        seam = np.mean(index[:, 0] != index[:, -1])
        inside = max(np.mean(index[:, c] != index[:, c + 1]) for c in range(0, W - 1, 64))
        assert seam <= inside + 0.02, f"{name} has a seam: {seam:.3f}, {inside:.3f}"
    assert sum(map(len, files.values())) < 1_000_000, "over 1 MB"


def main():
    folder = pathlib.Path(sys.argv[1])
    draw = dict(Mercury=mercury, Venus=venus, Earth=earth, Mars=mars, Jupiter=jupiter, Saturn=saturn, Uranus=uranus, Neptune=neptune)
    maps = {name: f(folder) for name, f in draw.items()}
    files = {name: png(*m) for name, m in maps.items()}
    check(maps, files)
    info = {"author": "xcode", "version": 1}
    OUT.mkdir(exist_ok=True)
    (OUT / "Contents.json").write_text(json.dumps({"info": info, "properties": {"provides-namespace": True}}, indent=2) + "\n")
    for name, data in files.items():
        home = OUT / f"{name}.imageset"
        home.mkdir(exist_ok=True)
        (home / f"{name}.png").write_bytes(data)
        images = [{"filename": f"{name}.png", "idiom": "universal"}]
        (home / "Contents.json").write_text(json.dumps({"images": images, "info": info}, indent=2) + "\n")
    print(f"ok, {len(files)} maps, {sum(map(len, files.values())) / 1000:.0f} kB")


main()
