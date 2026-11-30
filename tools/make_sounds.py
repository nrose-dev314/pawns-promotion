"""Builds every sound in res://audio/ from the Kenney CC0 audio packs.

Some sounds are Kenney files used as-is, some are Kenney files layered together,
and a few (rock crumble gravel, the checkmate fanfare, the credits song, the
funeral bell) are generated from scratch with numpy.

Usage:
    python tools/make_sounds.py <folder with the unzipped Kenney audio packs> audio

Needs: numpy, and ffmpeg on the PATH (used to read and write .ogg files).
Packs: RPG Audio, Interface Sounds, Music Jingles (all from kenney.nl, CC0).
"""
import os
import subprocess
import sys

import numpy as np

SR = 44100
rng = np.random.default_rng(7)
NOTES = {"C3": 130.8, "G3": 196.0, "A3": 220.0, "B3": 246.9, "C4": 261.6, "D4": 293.7,
         "E4": 329.6, "F4": 349.2, "G4": 392.0, "A4": 440.0, "B4": 493.9, "C5": 523.3,
         "D5": 587.3, "E5": 659.3, "F5": 698.5, "G5": 784.0, "C6": 1046.5}


# ---------- file helpers ----------
def index_packs(folder):
    found = {}
    for root, _, files in os.walk(folder):
        for f in files:
            if f.endswith(".ogg"):
                found[f[:-4]] = os.path.join(root, f)
    return found


def load(name, semitones_down=0):
    """Reads a Kenney sound as mono floats; pitches it down by resampling."""
    rate = int(SR * 2 ** (-semitones_down / 12))
    raw = subprocess.run(["ffmpeg", "-v", "quiet", "-i", PACK[name], "-ac", "1", "-ar", str(rate),
                          "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


def save(path, x, peak_db=-1.0):
    x = x / (np.abs(x).max() + 1e-9) * 10 ** (peak_db / 20)
    n = min(len(x), int(SR * 0.03))
    x[-n:] *= np.linspace(1, 0, n)  # short fade so nothing clicks at the end
    subprocess.run(["ffmpeg", "-v", "quiet", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "6", path], input=x.astype(np.float32).tobytes())


# ---------- building blocks ----------
def mix(*parts):
    """parts: (samples, start_seconds, gain)"""
    n = max(int(start * SR) + len(x) for x, start, _ in parts)
    out = np.zeros(n, np.float32)
    for x, start, gain in parts:
        s = int(start * SR)
        out[s:s + len(x)] += x * gain
    return out


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    prev = 0.0
    for i, v in enumerate(x):
        prev = (1 - a) * v + a * prev
        y[i] = prev
    return y


def reverb(x, amount=0.3, length=1.2):
    n = int(SR * length)
    ir = np.random.default_rng(1).standard_normal(n) * np.exp(-np.linspace(0, 7, n))
    ir = lowpass(ir.astype(np.float32), 5000)
    wet = np.convolve(x, ir)[:len(x) + n]
    wet = wet / np.abs(wet).max() * np.abs(x).max()
    out = np.zeros(len(wet), np.float32)
    out[:len(x)] += x
    return out + wet * amount


def whoosh(length, f_start, f_end, gain=1.0):
    n = int(SR * length)
    noise = np.random.default_rng(3).standard_normal(n).astype(np.float32)
    env = np.sin(np.linspace(0, np.pi, n)) ** 2
    cut = np.geomspace(f_start, f_end, n)
    y = np.zeros(n, np.float32)
    prev = 0.0
    for i in range(n):
        a = np.exp(-2 * np.pi * cut[i] / SR)
        prev = (1 - a) * noise[i] + a * prev
        y[i] = prev
    return y * env * gain


def bell(freq, length=1.0):
    t = np.arange(int(SR * length)) / SR
    partials = [(1, 1, 3), (2, 0.4, 5), (2.76, 0.2, 7), (4.07, 0.1, 9)]
    return sum(a * np.sin(2 * np.pi * freq * m * t) * np.exp(-t * d) for m, a, d in partials).astype(np.float32)


def funeral_bell(freq, length=2.2):
    t = np.arange(int(SR * length)) / SR
    partials = [(0.5, 0.6, 1.2), (1, 1, 1.8), (1.19, 0.5, 2.5), (1.5, 0.35, 3), (2, 0.3, 3.5), (2.74, 0.15, 5)]
    y = sum(a * np.sin(2 * np.pi * freq * m * t) * np.exp(-t * d) for m, a, d in partials)
    return (y * np.minimum(t / 0.005, 1)).astype(np.float32)


def rubble(length):
    """Lots of tiny filtered noise grains, thinning out: gravel falling."""
    n = int(SR * length)
    y = np.zeros(n, np.float32)
    t = 0.0
    while t < length * 0.85:
        g_len = int(SR * rng.uniform(0.004, 0.03))
        s = int(t * SR)
        grain = rng.standard_normal(g_len).astype(np.float32) * np.exp(-np.linspace(0, 6, g_len))
        grain = lowpass(grain, rng.uniform(900, 3500)) * rng.uniform(0.3, 1.0) * (1 - t / length) ** 1.5
        y[s:s + g_len] += grain[:n - s]
        t += rng.exponential(0.012 + 0.05 * t)
    return y


def tone(freq, length, kind, gain=1.0):
    t = np.arange(int(SR * length)) / SR
    if kind == "harp":
        y = sum(np.sin(2 * np.pi * freq * h * t) * np.exp(-t * (3 + h * 1.5)) / h for h in (1, 2, 3, 4))
    elif kind == "brass":
        y = sum(np.sin(2 * np.pi * freq * h * t) * 0.9 ** h for h in range(1, 9))
        y = y * np.minimum(t / 0.03, 1) * np.exp(-np.maximum(t - length * 0.7, 0) * 12)
        y = lowpass(y.astype(np.float32), 2500)
    else:  # soft pad
        y = sum(np.sin(2 * np.pi * freq * h * t + 0.003 * np.sin(2 * np.pi * 4 * t)) * 0.5 ** h for h in (1, 2, 3))
        y = y * np.minimum(t / 0.3, 1) * np.minimum((length - t) / 0.4, 1)
    return (np.asarray(y) * gain).astype(np.float32)


def melody(notes, kind, bpm, gain=1.0):
    """notes: (note name or frequency or '-', beats)"""
    beat = 60 / bpm
    parts, t = [], 0.0
    for note, beats in notes:
        if note != "-":
            freq = NOTES[note] if isinstance(note, str) else note
            length = beats * beat + (0.6 if kind == "harp" else 0)
            parts.append((tone(freq, length, kind, gain), t, 1))
        t += beats * beat
    return mix(*parts)


# ---------- the game's sounds ----------
def build():
    s = {}
    s["move"] = load("bookPlace1")
    s["enemy_move"] = load("bookPlace3")
    s["hit"] = load("chop")
    s["death_slice"] = load("knifeSlice")
    s["enemy_hit"] = load("dropLeather")
    s["regen"] = load("confirmation_002")
    s["victory"] = load("jingles_PIZZI02")
    s["select"] = load("select_001")

    boom_t = np.arange(int(SR * 0.45)) / SR
    boom = (np.sin(2 * np.pi * (90 - 50 * boom_t / 0.45) * boom_t) * np.exp(-boom_t * 9)).astype(np.float32)
    s["crit"] = mix((load("chop"), 0, 1), (load("knifeSlice2"), 0, 0.7), (boom, 0, 1.0))
    s["line_attack"] = mix((whoosh(0.4, 400, 4500), 0, 0.8), (load("chop"), 0.2, 1),
                           (load("chop", 2), 0.32, 0.6), (load("chop", 4), 0.44, 0.4))
    s["death_fall"] = mix((load("creak3", -3), 0, 0.5), (load("bookPlace2"), 0.18, 1),
                          (load("bookPlace1", -5), 0.33, 0.35), (load("bookPlace3", -7), 0.43, 0.18))
    s["death_crumble"] = mix((load("chop", 5), 0, 1), (rubble(0.9), 0.05, 0.8))
    s["summon"] = reverb(mix((load("confirmation_002"), 0, 1), (load("glass_004"), 0.1, 0.6)), 0.5, 1.2)
    s["player_defeated"] = reverb(mix((funeral_bell(196.0), 0, 1), (funeral_bell(155.6), 0.9, 0.9),
                                      (funeral_bell(130.8, 2.8), 1.8, 0.9)), 0.4, 1.8)
    s["level_up"] = reverb(load("jingles_STEEL06"), 0.3, 1.0)
    s["promotion"] = reverb(load("jingles_STEEL12"), 0.25, 1.0)
    s["unlock"] = reverb(mix((load("maximize_005"), 0, 0.6), (load("glass_002"), 0.15, 1),
                             (load("glass_001", -7), 0.3, 0.8)), 0.4, 1.0)
    s["locked"] = mix((load("metalClick", 3), 0, 1), (load("metalLatch", 4), 0.12, 0.7))

    # The sealed secret tower: a heavy, deep latch with a low boom and an eerie shimmer
    t = np.arange(int(SR * 1.2)) / SR
    boom2 = (np.sin(2 * np.pi * (60 - 22 * t) * t) * np.exp(-t * 4)).astype(np.float32)
    shimmer = mix((load("glass_004", 9), 0, 0.5), (load("glass_002", 14), 0.08, 0.4))
    s["locked_secret"] = reverb(mix((load("metalLatch", 9), 0, 1), (boom2, 0, 0.9),
                                    (lowpass(shimmer, 2500), 0.12, 0.8)), 0.55, 2.0)

    # Checkmate: da-da-da-DAAA fanfare with confetti pops
    fanfare = melody([("C4", .33), ("C4", .33), ("C4", .33), ("G4", 1), ("E4", .5), ("G4", .5), ("C5", 2)], "brass", 150)
    low = melody([("C3", 1), ("-", 1), ("C3", .5), ("G3", .5), ("C3", 2)], "brass", 150, 0.5)
    pops = mix(*[(load("glass_00%d" % (i % 3 + 1), -5), t, 0.6) for i, t in enumerate([1.6, 1.75, 1.9, 2.05, 2.3])])
    s["checkmate"] = reverb(mix((fanfare, 0, 1), (low, 0, 1), (pops, 0, 1)), 0.3, 1.2)

    # Secret victory / credits song: an original tune in C major (harp, arpeggios, soft pad)
    tune = [("E4", 1), ("G4", 1), ("C5", 1.5), ("B4", .5), ("A4", 1), ("G4", 1), ("E4", 2),
            ("F4", 1), ("A4", 1), ("D5", 1.5), ("C5", .5), ("B4", 1), ("G4", 1), ("A4", 2),
            ("E5", 1), ("D5", 1), ("C5", 1), ("A4", 1), ("G4", 1.5), ("A4", .5), ("B4", 1), ("D5", 1),
            ("C5", 1), ("G4", 1), ("E4", 1), ("G4", 1), ("C5", 4)]
    chords = [("C3", 4), ("A3", 4), ("F4", 4), ("G3", 4), ("E4", 4), ("A3", 4), ("G3", 4), ("C3", 4)]
    arps = [(NOTES[n] * m, 1) for n, _ in chords for m in (1, 1.5, 2, 1.5)]
    song = mix((melody(tune, "harp", 96), 0, 1), (melody(chords, "pad", 96, 0.6), 0, 0.8),
               (melody(arps, "harp", 96, 0.35), 0, 1))
    s["secret_song"] = reverb(song, 0.35, 1.6)
    return s


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    PACK = index_packs(sys.argv[1])
    os.makedirs(sys.argv[2], exist_ok=True)
    quieter = {"locked_secret": -2, "enemy_hit": -7, "enemy_move": -3, "move": -3, "select": -4, "locked": -3,
               "unlock": -2, "player_defeated": -2}
    for name, samples in build().items():
        save(os.path.join(sys.argv[2], name + ".ogg"), samples, quieter.get(name, -1))
        print("wrote", name)
