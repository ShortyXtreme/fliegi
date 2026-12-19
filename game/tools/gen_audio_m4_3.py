#!/usr/bin/env python3
"""M4.3 (K9): prozedurale Klänge für Flak, Bomben und Gebäudetreffer (eigene Synthese, keine Fremdaufnahmen).

flak_shot     Flak-Schuss (scharfer Knall + Mündungswumms), ca. 0,8 s
flak_burst    Detonation in der Luft (Knall mit Splitterknistern), ca. 1,1 s
bomb_impact   Bombeneinschlag (tiefer Schlag, Druckwelle, rollendes Grollen), ca. 3,5 s
building_hit  Gebäudetreffer (Einschlag auf Holz/Stein, Trümmerklappern), ca. 1,0 s

Aufruf: python3 tools/gen_audio_m4_3.py game/assets/audio   (benötigt numpy, scipy, ffmpeg)
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy.signal import lfilter

SR = 22050
rng = np.random.default_rng(43)


def lp(x, a):
    return lfilter([a], [1.0, -(1.0 - a)], x)


def noise(n):
    return rng.standard_normal(n)


def tt(d):
    return np.arange(int(d * SR)) / SR


def crack(t, decay, bright):
    """Scharfer Knall: Rauschen, hochpassgefiltert, schnell abklingend."""
    n = noise(len(t))
    n = n - lp(n, bright)
    return n * np.exp(-t / decay)


def boom(t, f0, f1, decay):
    f = f1 + (f0 - f1) * np.exp(-t / (decay * 0.5))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay)


def impulses(t, count, span, decay):
    """Knistern/Trümmer: zufällige kurze Impulse."""
    x = np.zeros(len(t))
    for _ in range(count):
        i = int(rng.uniform(0, span) * SR)
        k = int(0.012 * SR)
        if i + k < len(x):
            x[i:i + k] += noise(k) * np.exp(-np.arange(k) / (0.003 * SR)) * rng.uniform(0.3, 1.0) * np.exp(-i / SR / decay)
    return x


def flak_shot():
    t = tt(0.8)
    x = 1.0 * crack(t, 0.035, 0.5) + 0.9 * boom(t, 160, 70, 0.12) + 0.25 * lp(noise(len(t)), 0.08) * np.exp(-t / 0.25)
    x += 0.15 * np.sin(2 * np.pi * 900 * t) * np.exp(-t / 0.05)   # metallischer Schlag
    return x * np.clip(t / 0.002, 0, 1)


def flak_burst():
    t = tt(1.1)
    x = 1.0 * crack(t, 0.05, 0.35) + 0.8 * boom(t, 110, 50, 0.2)
    x += 0.7 * impulses(t, 28, 0.35, 0.25)                       # Splitter
    x += 0.3 * lp(noise(len(t)), 0.05) * np.exp(-t / 0.35)
    return x * np.clip(t / 0.002, 0, 1)


def bomb_impact():
    t = tt(3.5)
    x = 1.0 * boom(t, 70, 28, 0.9) + 0.6 * crack(t, 0.08, 0.2)
    x += 0.7 * lp(noise(len(t)), 0.02) * np.exp(-t / 1.1)         # Grollen
    roll = 0.5 + 0.5 * np.sin(2 * np.pi * 7 * t)
    x += 0.25 * lp(noise(len(t)), 0.03) * roll * np.exp(-t / 1.6)  # rollender Nachhall
    x += 0.35 * impulses(t, 40, 1.5, 1.0)                          # Erde/Trümmer
    return x * np.clip(t / 0.004, 0, 1) * np.clip((3.5 - t) / 0.4, 0, 1)


def building_hit():
    t = tt(1.0)
    x = 0.8 * crack(t, 0.04, 0.25) + 0.9 * boom(t, 130, 60, 0.15)
    x += 0.8 * impulses(t, 22, 0.7, 0.35)                         # Trümmerklappern
    x += 0.2 * lp(noise(len(t)), 0.06) * np.exp(-t / 0.3)
    return x * np.clip(t / 0.002, 0, 1)


def write(path, x):
    x = x / max(np.max(np.abs(x)), 1e-6) * 0.9
    pcm = (x * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "4", path], check=True)
    os.unlink(tmp)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "game/assets/audio"
    for name, fn in [("flak_shot", flak_shot), ("flak_burst", flak_burst),
                     ("bomb_impact", bomb_impact), ("building_hit", building_hit)]:
        write(os.path.join(out, name + ".ogg"), fn())
        print("geschrieben", name)


if __name__ == "__main__":
    main()
