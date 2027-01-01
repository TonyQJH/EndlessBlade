"""Bake the original armory landscape using the project's CC0 floor textures.

uv run --no-project --with numpy --with pillow python tools/paint_overlook.py
All distances below are in screen heights, x=0 through the centre of the pass.
The two outer wings are overscan for the scene camera and wide displays.
"""
from pathlib import Path
from random import Random
from math import pi

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
STONE = ROOT / "assets/textures/cc0"
W, H = 3072, 1440
rand = Random(7419)
rng = np.random.default_rng(624)
X = (np.arange(W, dtype="f")[None, :] - W / 2) / H
Y = np.arange(H, dtype="f")[:, None] / H


def noise(size, frequency, squash=1.0, octaves=6):
    w, h = size
    field = np.zeros((h, w), "f")
    for i in range(octaves):
        f = frequency * 2**i
        grid = rng.standard_normal((max(2, int(f * h / H * squash)), max(2, int(f * w / H))), dtype="f")
        field += np.asarray(Image.fromarray(grid).resize(size, Image.Resampling.BICUBIC)) * 0.57**i
    return field


def tint(scalar, rgb):
    return np.asarray(scalar, dtype="f")[..., None] * np.array(rgb, dtype="f")


def blend(paint, colour, alpha):
    paint += (np.asarray(colour, dtype="f") - paint) * np.clip(alpha, 0, 1)[..., None]


def mist(x, y, width, height):
    return np.exp(-((X - x) / width) ** 2 - ((Y - y) / height) ** 2)


def pos(x, y):
    return round(W * 0.5 + x * H), round(y * H)


def polygon(draw, points, ink):
    draw.polygon([pos(x, y) for x, y in points], ink)


def stroke(draw, points, ink, width=1):
    draw.line([pos(x, y) for x, y in points], ink, width)


def sky():
    smoke = noise((W, H), 4, 1.65, 9)
    cloud = noise((W, H), 9, 2.4, 8)
    white = mist(-0.075, 0.435, 0.475, 0.35)
    paint = tint(np.ones_like(smoke), (7, 15, 24))
    paint += tint(white, (126, 153, 165))
    paint += tint(mist(0.01, 0.61, 0.56, 0.23), (102, 98, 82))
    # A veil of turbulent cloud, with silver edges and a narrow band of clear sky.
    cover = np.clip(0.27 + 0.22 * smoke + cloud * 0.14, 0, 1)
    paint *= (1.0 - cover * (0.8 - 0.34 * white))[..., None]
    paint += tint(np.exp(-((cover - 0.34) * 5.3) ** 2) * white, (19, 23, 23))
    paint += tint(np.diff(cloud, axis=0, prepend=cloud[:1]) * white, (32, 39, 38))
    # The waning disc is behind the wisps and the distant ridge, never an overlay.
    r = np.hypot(X + 0.108, Y - 0.322)
    moon = np.clip(0.99 - cover * 0.72 + smoke * 0.04, 0.1, 1)
    paint += tint(np.exp(-r * 7.4), (89, 66, 38))
    blend(paint, (250, 244, 222), np.clip((0.142 - r) * H, 0, 1) * moon)
    paint += tint(np.exp(-abs(r - 0.142) * 48.0) * moon, (27, 26, 19))
    paint += tint(mist(-0.205, 0.305, 0.09, 0.15) * (1 - cover), (62, 48, 25))
    for i in range(4):
        ridge = noise((W, 1), 4 + i, octaves=9) * 0.042
        d = Y - (0.47 + i * 0.061 - np.abs(X) * 0.28 + ridge)
        alpha = np.clip(d * H, 0, 1) * np.exp(-np.maximum(d, 0) * 8.0)
        blend(paint, (24, 48, 68), alpha * (0.28 + i * 0.12))
    return paint, smoke


class Keep:
    """One hand-placed skyline. Atmospheric perspective is applied per layer."""

    def __init__(self):
        self.image = Image.new("RGBA", (W, H))
        self.draw = ImageDraw.Draw(self.image)

    def tower(self, x, top, radius, spire=True, pennant=False):
        d, r = self.draw, radius
        # Three facets; the narrow edge faces the centre light.
        sign = 1 if x > 0 else -1
        for start, end, light in ((-1, -0.52, 34), (-0.52, 0.46, 16), (0.46, 1, 2)):
            shade = light + rand.randint(0, 13)
            u = x + sign * start * r
            v = x + sign * end * r
            polygon(d, [(u, top), (v, top), (v, 0.86), (u, 0.86)], (shade, shade, shade))
        for offset in [-0.98, -0.51, 0.46, 0.98]:
            xx = x + offset * r
            stroke(d, [(xx, top - r * 0.16), (xx, 0.85)], (8, 8, 8), max(1, round(r * 100)))
            stroke(d, [(xx - r * 0.055 * sign, top), (xx - r * 0.055 * sign, 0.85)], (48, 48, 48))
        for i in range(4):
            y = top + r * (0.15 + 1.15 * i)
            if y > 0.78:
                break
            stroke(d, [(x - r * 1.1, y), (x + r * 1.1, y)], (7, 7, 7), max(1, round(r * 104)))
            stroke(d, [(x - r, y - r * 0.036), (x + r, y - r * 0.036)], (52, 52, 52))
            for j in [-0.74, -0.21, 0.10, 0.67]:
                u = x + j * r
                colour = (245, 139, 61) if rand.random() < 0.067 else (3, 3, 3)
                polygon(d, [(u, y + 0.76 * r), (u, y + 0.39 * r), (u + 0.06 * r, y + 0.27 * r),
                            (u + 0.12 * r, y + 0.39 * r), (u + 0.12 * r, y + 0.76 * r)], colour)
        # Crenellations, eaves, flanking pinnacles and weather vanes.
        for i in range(-3, 4):
            u = x + r * i / 3
            stroke(d, [(u, top + 0.07 * r), (u, top - 0.23 * r)], (18, 18, 18), max(1, round(r * 240)))
        if spire:
            peak = top - r * rand.uniform(2.9, 5.3)
            polygon(d, [(x - 1.14 * r, top), (x - 0.73 * r, top - r * 0.72), (x, peak),
                        (x + 0.81 * r, top - r * 0.65), (x + 1.1 * r, top)], (8, 8, 8))
            polygon(d, [(x - r * sign * 1.08, top), (x - 0.73 * r * sign, top - r * 0.72),
                        (x, peak), (x - 0.46 * r * sign, top)], (44, 44, 44))
            for direction in [-1, 1]:
                u = x + direction * r * 0.9
                polygon(d, [(u - 0.16 * r, top), (u, top - 1.57 * r), (u + 0.16 * r, top)], (13, 13, 13))
                stroke(d, [(u, top), (u, top - 1.87 * r)], (13, 13, 13))
            stroke(d, [(x, peak - 0.85 * r), (x, peak + r)], (18, 18, 18), 2)
            if pennant:
                t = peak - 0.76 * r
                polygon(d, [(x, t), (x - r * 0.7, t + r * 0.15), (x - r * 2.0, t + 0.06 * r),
                            (x - r * 0.85, t + 0.46 * r), (x, t + 0.41 * r)], (108, 15, 7))

    def bridge(self, start, end, top, n):
        d, span = self.draw, (end - start) / n
        for i in range(n):
            x = start + span * i
            def arch(t):
                return x + span * (0.08 + 0.84 * t), top + span * (0.22 + 0.62 * (1 - (1 - abs(2*t-1)) ** 0.38))
            inside = [arch(t / 28) for t in range(29)]
            polygon(d, [(x, 0.82), (x + 0.08 * span, 0.82)] + inside
                    + [(x + 0.92 * span, 0.82), (x + span, 0.82), (x + span, top), (x, top)], (7, 7, 7))
            stroke(d, inside, (45, 45, 45), 2)
            stroke(d, [(x, top), (x, 0.82)], (41, 41, 41), 3)
            for j in range(6):
                xx = x + span * j / 6
                stroke(d, [(xx, top), (xx, top - 0.003)], (21, 21, 21), 3)

    def composite(self, base, depth, fog, haze, blur):
        layer = np.asarray(self.image.filter(ImageFilter.GaussianBlur(blur)), dtype="f")
        ink = layer[..., :3] * depth + (9, 22, 30)
        alpha = np.clip((fog - Y + haze * 0.033) * 5.2, 0, 1) * layer[..., 3] / 255
        blend(base, ink, alpha * (0.56 + depth * 0.44))


def skyline(paint, smoke):
    for i in range(3):
        castle = Keep()
        for _ in range(140):
            x = rand.uniform(-0.78, 0.78)
            y = rand.uniform(0.52, 0.71) + 0.059 * i - 0.26 * abs(x)
            castle.tower(x, y, rand.uniform(0.003, 0.011) * (1 + i * 0.29), rand.random() < 0.71)
        if i == 0:
            for x, y, r in [(-0.21, 0.49, 0.013), (-0.28, 0.465, 0.019), (0.34, 0.353, 0.025)]:
                castle.tower(x, y, r)
        if i == 1:
            castle.bridge(-0.41, 0.35, 0.561, 10)
            for x, y, r in [(0.245, 0.356, 0.026), (0.29, 0.39, 0.016), (0.195, 0.416, 0.019),
                            (0.234, 0.457, 0.018), (0.167, 0.48, 0.015), (0.31, 0.50, 0.023)]:
                castle.tower(x, y, r, True, True)
        if i == 2:
            for x, y, r in [(-0.256, 0.53, 0.015), (-0.31, 0.481, 0.022), (-0.174, 0.601, 0.016)]:
                castle.tower(x, y, r, True, True)
            castle.bridge(-0.42, 0.31, 0.667, 6)
        castle.composite(paint, 0.13 + 0.17 * i, 0.59 + 0.086 * i, smoke, 1.65 - 0.59 * i)
    fog = noise((W, H), 6, 3.5, 7)
    blend(paint, (173, 192, 197), mist(-0.048, 0.70, 0.37, 0.13) * (0.70 + fog * 0.16))
    turrets = Keep()
    for x, y, r in [(-0.44, 0.17, 0.062), (-0.372, 0.36, 0.035),
                    (0.412, 0.19, 0.054), (0.366, 0.42, 0.042), (0.48, 0.36, 0.046)]:
        turrets.tower(x, y, r, False)
    turrets.composite(paint, 0.81, 0.79, fog, 0.7)
    # Split the foreground parapet into broken slabs rather than a hard horizon.
    rubble = Image.new("L", (W, H))
    draw = ImageDraw.Draw(rubble)
    for _ in range(640):
        x = rand.uniform(0.16, 0.92) * rand.choice((-1, 1))
        y = rand.uniform(0.81, 0.99) - 0.46 * abs(x)
        polygon(draw, [(x, 0.87), (x - 0.023, y + 0.014), (x + 0.014, y),
                       (x + 0.037, y + 0.024), (x + 0.051, 0.87)], rand.randint(190, 255))
    blend(paint, (12, 22, 28), np.asarray(rubble, "f") / 255)
    birds = Image.new("L", (W, H))
    draw = ImageDraw.Draw(birds)
    for _ in range(24):
        x = rand.gauss(-0.19, 0.058)
        y = rand.gauss(0.392 + 0.4 * x, 0.041)
        a = rand.uniform(0.002, 0.010)
        stroke(draw, [(x - a, y - a * 0.35), (x, y), (x + a * 0.49, y - a * rand.uniform(0.3, 1.05))],
               rand.randint(130, 220), round(1 + a * 100))
    blend(paint, (9, 19, 22), np.asarray(birds.filter(ImageFilter.GaussianBlur(0.6)), "f") / 255)


def standard(paint, x, y, w, length, lean):
    """Wind distortion and gold stitching follow the folds of the same fabric."""
    v = (Y - y) / length
    hem = w * (np.sin(7 * v) * 0.038 + np.cos(12 * v) * 0.021 + 0.12 * v**4 * np.sin(15 * v))
    u = (X - x - lean * v**2 - hem) / w
    uv = u + 0.026 * np.sin(9 * v + 6 * u) + 0.012 * np.cos(14 * v - 5 * u)
    wrinkles = np.cos(18 * uv) + 0.47 * np.cos(47 * uv) + 0.2 * np.cos(77 * uv + 7 * v)
    weather = noise((W, H), 37, 0.63, 6)
    fray = rng.random(53, "f")
    rag = np.take(fray, np.clip((uv * 53).astype(int), 0, 52))
    end = 0.93 - 0.19 * np.cos(u * pi) - 0.25 * rag**3 + 0.037 * wrinkles
    seam = abs(u - 0.5)
    mask = (seam + weather * 0.01 * v < 0.5) & (v >= 0) & (v + 0.033 * weather < end)
    light = np.clip(0.48 + 0.25 * wrinkles + 0.18 * v + weather * 0.042, 0.13, 1.22)
    red = tint(light, (122, 22, 19)) + (4, 3, 9)
    # A hollow compass set into an elongated diamond.
    dx = abs(uv - 0.49)
    dy = abs(v + 0.006 * wrinkles - 0.474) * (length / w)
    crest = ((dx + 0.51 * dy < 0.315) & (dx + 0.51 * dy > 0.285)) | (
        (np.minimum(dx, dy) * 4.6 + np.maximum(dx, dy * 0.52) < 0.385) & (dx + dy > 0.079))
    gold = crest | (abs(seam - 0.451) < 0.009) | (abs(seam - 0.414) < 0.004)
    blend(red, tint(light, (208, 155, 86)), gold * (0.82 - weather * 0.26))
    cloth = Image.fromarray(mask.astype("uint8") * 255).filter(ImageFilter.GaussianBlur(0.55))
    blend(paint, red, np.asarray(cloth, "f") / 255)


def stones(paint):
    floor = int(0.755 * H)
    depth = Y[floor:] - 0.71
    u = ((X / depth * 0.113 + 0.6) * 1024).astype(int) % 1024
    v = (0.075 / depth * 1024).astype(int) % 1024
    def tex(kind):
        tile = Image.open(STONE / f"cobblestone_floor_001_{kind}.jpg").resize((1024, 1024))
        return np.asarray(tile, dtype="f")[v, u] / 255.0
    diff = tex("diff").mean(axis=2)
    normal = tex("nor_gl")[..., 1] - 0.5
    rough = tex("rough")
    if rough.ndim == 3:
        rough = rough.mean(axis=2)
    ground = tint(diff * 0.47 + normal * 0.25, (107, 132, 143))
    light = np.exp(-(X * 3.6) ** 2 - depth * 5.0)
    glint = np.clip((1.0 - rough - normal * 2.5) * 1.4, 0, 1)
    ground += tint(light * (0.2 + glint + diff), (121, 144, 154))
    for x in [-0.26, 0.29]:
        ground += tint(glint * np.exp(-((X - x) * 9) ** 2 - depth * 6.0), (165, 60, 19))
    blend(paint[floor:], ground, (depth - 0.047 - normal * 0.027) * 124)


def main():
    paint, smoke = sky()
    skyline(paint, smoke)
    standard(paint, 0.367, -0.155, 0.102, 0.63, -0.023)
    standard(paint, -0.454, -0.13, 0.169, 0.78, 0.031)
    stones(paint)
    for x in [-0.305, 0.28]:
        glow = mist(x, 0.731, 0.113, 0.094) * np.clip(0.49 + smoke * 0.16, 0, 1)
        paint += tint(glow, (207, 86, 21))
        for _ in range(6):
            cx = rand.gauss(x, 0.039)
            paint += tint(mist(cx, rand.uniform(0.723, 0.752), 0.0011, 0.0037), (224, 110, 34))
    # A little tooth across everything, including the engraved metal at the edges.
    paint *= np.exp(-0.93 * (X**2 + (Y - 0.45) ** 2))[..., None]
    patina = noise((W, H), 52, 1, 5)
    paint += (patina * 1.7 + rng.standard_normal((H, W), dtype="f") * 2.05)[..., None]
    target = ROOT / "assets/ui/overlook.webp"
    Image.fromarray(np.clip(paint, 0, 255).astype("uint8")).save(target, quality=93, method=6)
    print(f"{target.name}: {W} x {H}, {target.stat().st_size // 1024} KiB")


if __name__ == "__main__":
    main()
