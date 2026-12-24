#!/usr/bin/env python3
"""Grafik G8: Blatt-/Nadelkarten prozedural (eigene Werke, keine Fremdquellen) – wiederholbar.

Ziel: assets/textures/vegetation/laub_atlas.webp (1024², RGBA, 2×2 Felder à 512):
  (0,0) Eiche/Linde: Blattbüschel   (1,0) Pappel: kleine rundliche Blätter
  (0,1) Fichte: hängender Zweig (Ansatz oben Mitte)   (1,1) Kiefer: Nadelbüschel
RGB = Blattfarbe (sRGB) mit Selbstverschattung, A = Deckung. Farben außerhalb der Deckung werden
aufgefüllt (keine dunklen Säume in den Mip-Stufen).

Aufruf (aus game/):  python3 tools/gen_vegetation_tex.py
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GAME, "assets", "textures", "vegetation", "laub_atlas.webp")
SS = 3              # Überabtastung
N = 512 * SS


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c) + (255,)


def leaf(d, x, y, ang, ln, wd, col, rng, pointed=0.35):
    """Ein Blatt: Stiel bei (x, y), Spitze in Richtung ang; zwei Hälften leicht verschieden hell, Mittelrippe."""
    ca, sa = math.cos(ang), math.sin(ang)
    left, right, mid = [], [], []
    for k in range(13):
        t = k / 12.0
        w = wd * math.sin(math.pi * min(t, 1.0) ** 0.8) ** (1.0 - pointed * 0.4) * (1.0 + 0.10 * math.sin(t * 17.0))
        px, py = x + ca * ln * t, y + sa * ln * t
        mid.append((px, py))
        left.append((px - sa * w, py + ca * w))
        right.append((px + sa * w, py - ca * w))
    f = rng.uniform(0.9, 1.08)
    d.polygon(left + mid[::-1], fill=shade(col, f * 1.07))
    d.polygon(right + mid[::-1], fill=shade(col, f * 0.90))
    d.line(mid[:11], fill=shade(col, f * 1.28), width=max(1, SS))


def cluster(rng, colors, count, ln, wd, pointed, radius=0.47):
    """Büschel: Zweige von der Mitte, Blätter in Lagen (hinten dunkel, vorn hell)."""
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = N / 2
    for _ in range(7):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(0.2, radius * 0.8) * N
        d.line([(c, c), (c + math.cos(a) * r, c + math.sin(a) * r)], fill=(66, 52, 36, 255), width=4 * SS)
    for i in range(count):
        t = i / count
        a = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(rng.random()) * (radius * N - ln * N * 0.8)
        x, y = c + math.cos(a) * r, c + math.sin(a) * r
        col = rng.choice(colors)
        light = 0.62 + 0.45 * t + 0.14 * (c - y) / N     # vorn/oben heller
        leaf(d, x, y, a + rng.uniform(-1.3, 1.3), ln * N * rng.uniform(0.75, 1.15), wd * N * rng.uniform(0.8, 1.15),
             shade(col, light)[:3], rng, pointed)
    return im


def needle(d, x, y, ang, ln, col, w):
    d.line([(x, y), (x + math.cos(ang) * ln, y + math.sin(ang) * ln)], fill=col, width=w)


def spruce(rng):
    """Fichtenzweig: Haupttrieb von oben nach unten, hängende Seitentriebe, dicht benadelt."""
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cols = [(52, 78, 50), (60, 88, 54), (46, 70, 48), (70, 96, 56)]

    def twig(x0, y0, x1, y1, nlen, light):
        d.line([(x0, y0), (x1, y1)], fill=(72, 56, 40, 255), width=3 * SS)
        L = math.hypot(x1 - x0, y1 - y0)
        ang = math.atan2(y1 - y0, x1 - x0)
        for i in range(int(L / (2.6 * SS))):
            t = i / max(L / (2.6 * SS), 1)
            px, py = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            for s in (-1, 1):
                a = ang + s * rng.uniform(0.55, 1.15)
                needle(d, px, py, a, nlen * (1.0 - 0.4 * t) * rng.uniform(0.7, 1.15),
                       shade(rng.choice(cols), light * rng.uniform(0.85, 1.2)), int(2.4 * SS))

    for i in range(11):
        t = i / 10.0
        y = N * (0.05 + 0.74 * t)
        for s in (-1, 1):
            ex = N * 0.5 + s * N * (0.46 * (1.0 - 0.75 * t) + 0.05) * rng.uniform(0.85, 1.05)
            ey = y + N * rng.uniform(0.07, 0.17)
            twig(N * 0.5, y, ex, ey, 0.055 * N, 0.75 + 0.35 * t)
    twig(N * 0.5, 0, N * 0.5, N * 0.93, 0.065 * N, 1.1)
    return im


def pine(rng):
    """Kiefer: Nadelbüschel an kurzen Trieben."""
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cols = [(68, 92, 58), (78, 102, 62), (58, 82, 56), (88, 108, 66)]
    c = N / 2
    heads = []
    for i in range(34):
        a = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(rng.random()) * 0.33 * N
        heads.append((c + math.cos(a) * r, c + math.sin(a) * r * 0.85))
    for i, (x, y) in enumerate(heads):
        d.line([(c, c), (x, y)], fill=(96, 68, 46, 255), width=3 * SS)
    for i, (x, y) in enumerate(heads):
        light = 0.65 + 0.5 * i / len(heads)
        for k in range(75):
            a = rng.uniform(0, 2 * math.pi)
            needle(d, x, y, a, rng.uniform(0.07, 0.14) * N, shade(rng.choice(cols), light * rng.uniform(0.85, 1.2)), int(1.8 * SS))
    return im


def bleed(im):
    """Farbe unter A = 0 aus der Umgebung auffüllen."""
    a = np.asarray(im).astype(np.float32) / 255.0
    rgb, al = a[..., :3], a[..., 3:]
    out = rgb * al
    wt = al.copy()
    for rad in (2, 6, 16, 48):
        def blur(x):
            return np.asarray(Image.fromarray((np.clip(x, 0, 1) * 255).astype(np.uint8).squeeze())
                              .filter(ImageFilter.GaussianBlur(rad))).astype(np.float32) / 255.0
        b = blur(out)
        w = blur(wt)[..., None]
        fill = b / np.maximum(w, 1e-3)
        hole = (wt < 0.01) & (w > 0.004)
        out = np.where(hole, fill, out)
        wt = np.where(hole, 1.0, wt)
    col = np.where(wt > 0.01, out / np.maximum(wt, 1e-3), 0.0)
    mean = (rgb * al).sum((0, 1)) / al.sum()
    col = np.where(wt > 0.01, col, mean)
    return Image.fromarray((np.clip(np.concatenate([col, al], -1), 0, 1) * 255).astype(np.uint8), "RGBA")


def main():
    rng = random.Random(1938)
    cells = [
        cluster(rng, [(84, 112, 50), (96, 122, 54), (72, 100, 46), (106, 128, 58)], 260, 0.115, 0.042, 0.35),
        cluster(rng, [(100, 126, 56), (116, 138, 62), (88, 112, 52), (124, 140, 70)], 330, 0.082, 0.038, 0.1),
        spruce(rng),
        pine(rng),
    ]
    atlas = Image.new("RGBA", (1024, 1024))
    for i, c in enumerate(cells):
        small = c.resize((512, 512), Image.LANCZOS)
        atlas.paste(bleed(small), ((i % 2) * 512, (i // 2) * 512))
    atlas.save(OUT, "WEBP", lossless=False, quality=92, exact=True)
    for i in range(4):
        a = np.asarray(atlas.crop(((i % 2) * 512, (i // 2) * 512, (i % 2) * 512 + 512, (i // 2) * 512 + 512))).astype(float)
        m = a[..., 3] > 127
        print("Feld %d: Deckung %.2f, Mittelfarbe %s" % (i, m.mean(), np.round(a[m][:, :3].mean(0))))
    print("geschrieben:", OUT, os.path.getsize(OUT), "Byte")


main()
