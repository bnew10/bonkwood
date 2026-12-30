"""Performs and mixes all the audio from modelled instruments: plucked strings, felt piano, flute, strings, brass, drums, guitar.
Run: uv run --with numpy --with scipy --with soundfile tools/make_audio.py [names...]"""
import os, sys
import numpy as np, soundfile as sf
from scipy.signal import lfilter, butter, sosfilt, fftconvolve
SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
rng = np.random.default_rng(5)
want = sys.argv[1:]

def hz(n):
    if not isinstance(n, str): return n
    s = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}[n[0]] + n.count("#") - n[1:].count("b")
    return 440 * 2 ** ((s + 12 * (int(n[-1]) + 1) - 69) / 12)
def T(d): return np.arange(int(d * SR)) / SR
def filt(x, kind, f, o=2): return sosfilt(butter(o, f, kind, fs=SR, output="sos"), x)
def noise(d): return rng.standard_normal(int(d * SR))
def fade(x, a=0.002, r=0.02):
    n, m = max(1, int(a * SR)), max(1, int(r * SR)); x = x.copy(); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m); return x

# --- instruments: (frequency, seconds, velocity) -> mono ---
def pluck(f, d, v, bright=0.5, ring=0.996):
    """A real string in miniature: a burst of noise going round a delay line."""
    N = SR / f; n = int(N - .5); frac = N - .5 - n
    x = np.zeros(int(d * SR)); b = filt(rng.uniform(-1, 1, n), "low", min(SR * .45, 600 + 7000 * bright * v)); b -= np.roll(b, int(n * .22)); x[:n] = b
    a = np.zeros(n + 3); a[0] = 1; g = ring ** (220 / max(f, 110) * 1.0 + .3)
    a[n] -= g * .5 * (1 - frac); a[n + 1] -= g * .5; a[n + 2] -= g * .5 * frac
    return fade(lfilter([1], a, x) * v * .5, .001, min(.25, d * .4))
def harp(f, d, v): return pluck(f, max(d, 2.2), v, .42, .9965)
def bass(f, d, v): return filt(pluck(f, max(d, 1.4), v, .15, .992), "low", 700) * 2.2
def piano(f, d, v):
    t = T(max(d, 1.2) + 1.6); y = 0
    for k in range(1, 13):
        fk = f * k * np.sqrt(1 + .00035 * k * k)
        if fk > 9000: break
        a = np.exp(-k * (.62 - .25 * v)) * (1 if k != 7 else .3); r = (.55 + .35 * k) * (f / 262) ** .5
        for det in (-.35, .3): y = y + a * np.sin(2 * np.pi * (fk + det * k ** .5) * t + k) * (.75 * np.exp(-r * 1.6 * t) + .25 * np.exp(-r * .35 * t))
    thump = filt(noise(.05), "low", 500) * np.exp(-T(.05) * 90)
    y[:len(thump)] += thump * .5
    y *= np.where(t < d + .5, 1, np.exp(-(t - d - .5) * 6)); return fade(y * v * .3, .004, .1)
def flute(f, d, v):
    t = T(d + .18); vib = np.clip((t - .25) * 2.5, 0, 1); ph = 2 * np.pi * np.cumsum(f * (1 + .0045 * vib * np.sin(2 * np.pi * 5.1 * t) - .012 * np.exp(-t * 40))) / SR
    y = np.sin(ph) + .32 * np.sin(2 * ph + .4) * (1 + .3 * vib * np.sin(2 * np.pi * 5.1 * t)) + .12 * np.sin(3 * ph) + .03 * np.sin(4 * ph)
    br = filt(noise(d + .18)[:len(t)], "band", [f * .9, min(f * 3.2, 12000)]); y += br * (.07 + .3 * np.exp(-t * 22))
    env = np.minimum(1, t / .055) * (.86 + .14 * np.sin(np.pi * np.clip(t / d, 0, 1))) * np.clip((d + .18 - t) / .18, 0, 1) ** 1.5; return y * env * v * .3
def strings(f, d, v, att=.35, bright=2600):
    t = T(d + .7); y = 0
    for i, c in enumerate((-9, -4, 0, 5, 10)):
        fi = f * 2 ** (c / 1200); vib = .003 * np.sin(2 * np.pi * (4.7 + i * .23) * t + i * 2) * np.clip(t - .3, 0, 1); ph = 2 * np.pi * np.cumsum(fi * (1 + vib)) / SR + i * 1.7
        for k in range(1, 22):
            if fi * k > 9000: break
            y = y + np.sin(k * ph) / k / (1 + (fi * k / bright) ** 2)
    env = np.clip(t / att, 0, 1) ** 1.3 * np.clip((d + .7 - t) / .7, 0, 1) ** 1.6; return y * env * v * .09
def pad(f, d, v): return strings(f, d, v, 1.4, 700)
def brass(f, d, v):
    t = T(d + .12); y = 0; vib = 1 + .003 * np.sin(2 * np.pi * 5 * t) * np.clip(t * 3 - .6, 0, 1); ph = 2 * np.pi * np.cumsum(f * vib * (1 - .02 * np.exp(-t * 45))) / SR
    open_ = np.minimum(1, t / .05) * (.7 + .3 * np.exp(-t * 5))
    for k in range(1, 18):
        if f * k > 9000: break
        y = y + np.sin(k * ph) * k ** -.9 * np.clip(open_ * 1.25 - k * .045, 0, 1)
    return y * np.minimum(1, t / .025) * np.clip((d + .12 - t) / .12, 0, 1) * v * .16
def marimba(f, d, v):
    t = T(.9); return fade((np.sin(2 * np.pi * f * t) * np.exp(-t * 7) + .3 * np.sin(2 * np.pi * f * 3.93 * t) * np.exp(-t * 22) + .1 * np.sin(2 * np.pi * f * 9.2 * t) * np.exp(-t * 50)) * v * .6)
def bell(f, d, v):
    t = T(1.8); return fade(sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t * q) for r, a, q in ((1, .6, 2.6), (2.76, .35, 4.5), (5.4, .2, 8), (8.9, .1, 14))) * v * .5)
def chug(f, d, v, open_=False):
    """Two detuned distorted guitars; muted unless open."""
    out = []
    for det in (-5, 6):
        x = 0
        for r in (1, 1.4983, 2): x = x + pluck(f * r * 2 ** (det / 1200), d + (.3 if open_ else .06), v, .7, .997 if open_ else .965)
        x = np.tanh(filt(x, "high", 110) * 16); x = filt(filt(x, "low", 4200, 3), "high", 80); out.append(fade(x, .001, .05) * .2 * v)
    return np.stack(out, 1)
# --- drums ---
def drum(f0, f1, d, v, snap=.3, tone=900):
    t = T(d); f = f1 + (f0 - f1) * np.exp(-t * 26); y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 5.5 / d); s = filt(noise(d), "low", tone) * np.exp(-t * 55) * snap * 2; return fade(np.tanh((y + s) * 1.3) * v * .8)
def frame(v): return drum(150, 82, .5, v, .35, 1400)
def taiko(v): return drum(130, 52, .9, v, .6, 700)
def kick(v): return drum(170, 48, .28, v, .7, 3500)
def snare(v): t = T(.24); return fade((filt(noise(.24), "band", [900, 8500]) * np.exp(-t * 19) * .55 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 26) * .7) * v * .8)
def shaker(v): t = T(.09); return fade(filt(noise(.09), "high", 5200) * np.minimum(1, t / .02) * np.exp(-t * 42) * v * .16)
def hat(v): return fade(filt(noise(.06), "high", 7500) * np.exp(-T(.06) * 70) * v * .3)
def crash(v): t = T(2.2); return fade(filt(noise(2.2), "high", 3500) * np.exp(-t * 2.3) * v * .3, .002, .3)

# --- room and mix ---
def room(secs, dark):
    t = T(secs); ir = np.stack([noise(secs), noise(secs)], 1); a = np.stack([filt(ir[:, c], "low", dark) for c in (0, 1)], 1); b = np.stack([filt(ir[:, c], "low", dark * .35) for c in (0, 1)], 1)
    k = np.exp(-t * 3)[:, None]; ir = (a * k + b * 1.7 * (1 - k)) * np.exp(-6.9 * t / secs)[:, None]; pre = int(.018 * SR); ir = np.vstack([np.zeros((pre, 2)), ir]); return ir / np.sqrt((ir ** 2).sum(0))
class Mix:
    def __init__(s, secs, loop=False): s.n = int(secs * SR); s.loop = loop; s.dry = np.zeros((s.n + (0 if loop else SR * 6), 2)); s.wet = np.zeros_like(s.dry)
    def add(s, at, x, pan=0., send=.3, gain=1.):
        if x.ndim == 1: x = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1) * 1.2
        i = (int(at * SR) + np.arange(len(x)))
        if s.loop: i %= len(s.dry)
        else: k = (i >= 0) & (i < len(s.dry)); i, x = i[k], x[k]
        s.dry[i] += x * gain; s.wet[i] += x * gain * send
    def out(s, secs=2.6, dark=5200, peak=.8):
        ir = room(secs, dark)
        if s.loop: F = np.fft.rfft; w = np.stack([np.fft.irfft(F(s.wet[:, c]) * F(ir[:, c], len(s.wet)), len(s.wet)) for c in (0, 1)], 1)     # circular: the tail wraps, so loops are seamless
        else: w = np.stack([fftconvolve(s.wet[:, c], ir[:, c])[:len(s.wet)] for c in (0, 1)], 1)
        y = s.dry + w; y = y / np.sqrt((y ** 2).mean()) * .11; y = np.tanh(y * 1.05); return y / max(np.abs(y).max() / peak, 1)
def save(name, make):
    if want and name not in want: return
    y = make(); ext = "ogg" if name.startswith("music") else "wav"; p = os.path.join(OUT, f"{name}.{ext}")
    if ext == "wav": sf.write(p, y, SR, subtype="PCM_16"); return
    with sf.SoundFile(p, "w", SR, 2, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(y), 65536): f.write(y[i:i + 65536])
def tune(s):
    """"D5 1.5, B4 .5, - 1" -> [(beat, note, beats)]"""
    at = 0; out = []
    for q in s.replace("|", ",").split(","):
        q = q.split()
        if not q: continue
        if q[0] != "-": out.append((at, q[0], float(q[1])))
        at += float(q[1])
    return out
hum = lambda s=.012: rng.normal(0, s)

# --- the road: a folk tune for harp, flute, strings and hand drum -----------------------------------
CH = {"G": "G2 D3 G3 B3 D4", "D": "D2 A2 D3 F#3 A3", "Em": "E2 B2 E3 G3 B3", "C": "C2 G2 C3 E3 G3", "Bm": "B1 F#2 B2 D3 F#3", "Am": "A1 E2 A2 C3 E3", "F": "F2 C3 F3 A3 C4", "D/F#": "F#2 A2 D3 F#3 A3",
      "Dm": "D2 A2 D3 F3 A3", "Bb": "Bb1 F2 Bb2 D3 F3", "Gm": "G2 D3 G3 Bb3 D4", "Eb": "Eb2 Bb2 Eb3 G3 Bb3", "Cm": "C2 G2 C3 Eb3 G3"}
A1 = "D5 1.5, B4 .5, G4 1, A4 .5, B4 .5 | A4 1.5, F#4 .5, D4 2 | G4 1, B4 .5, D5 .5, E5 1.5, D5 .5 | C5 1, B4 .5, A4 .5, G4 2 | D5 1.5, B4 .5, G4 1, B4 .5, D5 .5 | F#5 1, E5 .5, D5 .5, A4 2 | "
AA = A1 + "E5 1.5, D5 .5, C5 1, B4 .5, C5 .5 | A4 3, - 1"; AZ = A1 + "C5 1, B4 .5, A4 .5, B4 1, A4 1 | G4 3, - 1"
BB = "G5 1.5, F#5 .5, E5 1, B4 1 | D5 1.5, B4 .5, F#4 2 | E5 1, D5 .5, C5 .5, G4 1, C5 1 | B4 1.5, D5 .5, B4 2 | C5 1, D5 .5, E5 .5, A5 1.5, G5 .5 | G5 1, E5 .5, D5 .5, B4 2 | A4 .5, C5 .5, F5 1, E5 .5, D5 .5, C5 1 | D5 3, - 1"
def road():
    b = 60 / 98; ca = "G D/F# Em C G D".split(); bars = "G C G D".split() + ca + ["C", "D"] + ca + ["D", "G"] + "Em Bm C G Am Em F D".split() + ca + ["D", "G"] + "C D G G".split(); m = Mix(len(bars) * 4 * b)
    for i, c in enumerate(bars):
        ns = CH[c].split(); at = i * 4 * b; full = 12 <= i < 36
        for e, k in enumerate((0, 1, 2, 3, 4, 3, 2, 1) if i < len(bars) - 1 else (0, 1, 2, 3, 4)):
            m.add(at + e * b / 2 + hum() + .02, harp(hz(ns[k]) * (2 if k else 1), 2.4, .5 + .16 * (e % 4 == 0) + hum(.05)), -.35 + k * .12, .35, .72)
        if i >= 4 and i < 38:
            for e, k in ((0, 0), (2, 1)): m.add(at + e * b + hum(), bass(hz(ns[k]), 1.5, .8), 0, .12, .55)
        if full or i >= 36:
            for k in (1, 2, 3, 4): m.add(at, strings(hz(ns[k]) * (1 if k > 1 else 2), 4 * b, .5, .5, 1700), (k - 2.5) * .35, .5, .5 if full else .35)
        if full:
            for e, v in ((0, .8), (1.5, .35), (2, .55), (3, .4), (3.5, .3)): m.add(at + e * b + hum(.006), frame(v), .15, .25, .42)
            for e in range(8): m.add(at + e * b / 2 + hum(.005), shaker(.5 + .4 * (e % 2)), .4, .15, .55)
    for start, s, who in ((4, AA, "f"), (12, AZ, "fs"), (20, BB, "sf"), (28, AZ, "fp")):
        for t, n, d in tune(s):
            at = (start * 4 + t) * b + hum(.01) + .02
            if "f" in who: m.add(at, flute(hz(n), d * b * .96, .8 + hum(.05)), .12, .42, .62 if who[0] == "f" else .4)
            if "s" in who: m.add(at - .06, strings(hz(n) / (1 if who[0] == "s" else 2), d * b, .8, .12, 3000), -.2, .5, .62)
            if "p" in who: m.add(at, piano(hz(n) / 2, d * b, .55), -.1, .4, .5)
    m.add(38 * 4 * b, flute(hz("G5"), 5 * b, .5), .1, .5, .5); return m.out(2.8)
save("music_world", road)

# --- quiet hours: felt piano, a lot of air ---------------------------------------------------------
Q1 = "- 1, A4 1, C5 1, E5 1 | G5 3, - 1 | - 1, F5 1, E5 1, C5 1 | D5 4 | - 1, A4 1, C5 1, E5 1 | D5 1.5, C5 .5, G4 2 | A4 1, C5 1, F5 1, E5 1 | "
Q2 = "A5 2, G5 1, F5 1 | F5 1.5, D5 .5, Bb4 2 | - 1, C5 1, A5 2 | G5 3, - 1 | Bb4 1, D5 1, G5 2 | F5 1.5, E5 .5, D5 2 | - 1, D5 1, C5 1, Bb4 1 | G4 4 | "
def quiet():
    b = 60 / 68; a = "F Am Dm Bb F C Bb C".split(); bars = ["F", "Bb"] + a + "Dm Bb F C Gm Dm Bb C".split() + a[:7] + ["F", "F"]; m = Mix(len(bars) * 4 * b)
    for i, c in enumerate(bars):
        ns = CH[c].split(); at = i * 4 * b; soft = .42 + .1 * (10 <= i < 18)
        for e, k in ((0, 0), (1, 1), (2, 3), (3, 2)) if i % 2 == 0 else ((0, 0), (1.5, 2), (2.5, 4)): m.add(at + e * b + hum(.02) + .04, piano(hz(ns[k]), 3 * b, soft + hum(.04)), -.3 + .1 * k, .55, .8)
        if i > 1:
            for k in (1, 2, 4): m.add(at, pad(hz(ns[k]), 4 * b, .5), (k - 2.3) * .4, .7, .62)
        if i % 4 == 3: m.add(at + 2 * b, bell(hz(ns[4]) * 4, 2, .1), .5, .9, .6)
    for t, n, d in tune(Q1 + "C5 4 | " + Q2 + Q1 + "A4 4"):
        at = (8 + t) * b + hum(.018) + .04; m.add(at, piano(hz(n), d * b * 1.2, .6 + hum(.06)), .15, .6, 1.)
        if t >= 64: m.add(at, flute(hz(n), d * b, .3), .3, .8, .3)
    return m.out(4.2, 4200)
save("music_calm", quiet)

# --- under the hill: drones, drips, a far drum ------------------------------------------------------
def deep():
    b = 60 / 63; bars = "Dm Dm Eb Dm Dm Cm Eb Dm Gm Gm Eb Dm Bb Cm Eb Dm".split(); m = Mix(len(bars) * 4 * b, True)
    for i, c in enumerate(bars):
        ns = CH[c].split(); at = i * 4 * b
        for k in (0, 1, 3): m.add(at, pad(hz(ns[k]), 4.6 * b, .8), (k - 1.3) * .4, .8, .9)
        m.add(at, strings(hz("D2"), 4.4 * b, .5, 1.5, 380), 0, .4, .8)
        for e in rng.choice(8, 4, replace=False): m.add(at + e * b / 2 + hum(.02) + .1, harp(hz(ns[rng.integers(2, 5)]) * 2, 2.5, .42), rng.uniform(-.7, .7), .9, .62)
        if i % 2 == 0: m.add(at, taiko(.55), 0, .8, .5); m.add(at + 1.5 * b, taiko(.3), 0, .8, .4)
        if i % 3 == 1: m.add(at + rng.random() * 3, bell(rng.choice([1174, 1396, 1760]), 2, .16), rng.uniform(-.8, .8), 1., .6)
    for t, n, d in tune("A4 3, Bb4 1 | A4 4 | G4 2, Bb4 2 | A4 4 | D5 3, C5 1 | G4 4 | Bb4 1.5, A4 .5, G4 2 | F4 4 | D5 2, Bb4 2 | G4 4 | Eb5 2, D5 1, Bb4 1 | A4 4 | F5 2, D5 2 | Eb5 3, D5 1 | Bb4 2, G4 2 | D4 4"): m.add(t * b + .05, flute(hz(n) / 2, d * b, .55), -.15, .95, .5)
    return m.out(5., 3000)
save("music_dungeon", deep)

# --- King Bonk: guitars, taiko, brass ---------------------------------------------------------------
def king():
    b = 60 / 152; roots = "E2 E2 F2 D2 E2 E2 G2 F2".split() * 2 + "C2 D2 E2 E2 C2 D2 F2 B1".split() + "E2 E2 F2 D2 E2 G2 F2 E2".split(); m = Mix(len(roots) * 4 * b, True)
    for i, r in enumerate(roots):
        at = i * 4 * b; f = hz(r); half = 16 <= i < 24
        if half: m.add(at, chug(f * (2 if f < 70 else 1), 3.7 * b, .9, True), send=.2, gain=.85)
        else:
            for s in (0, 1, 1.5, 2, 3, 3.5, 4, 5, 5.5, 6, 6.5, 7, 7.5): m.add(at + s * b / 2, chug(f, .3 * b if s % 2 else .42 * b, .85 if s % 2 else 1., s in (0, 6) and i % 2 == 1), send=.1, gain=.8)
        for s in ((0, 2.5) if half else (0, .75, 1.5, 2, 2.75, 3.5)): m.add(at + s * b, kick(1.), 0, .06, .7)
        for s in ((2,) if half else (1, 3)): m.add(at + s * b, snare(1.), .05, .25, .72)
        for s in range(8): m.add(at + s * b / 2, hat(.7 if s % 2 else 1), .35, .08, .55)
        for s, v in ((0, 1), (1.5, .6), (3, .7), (3.5, .8)): m.add(at + s * b, taiko(v), -.25, .35, .6)
        if i % 8 == 7:
            for s in range(8): m.add(at + (2 + s / 4) * b, snare(.4 + s * .07), .05, .25, .6)
        if i % 8 == 0: m.add(at, crash(1), -.3, .3, .8)
        m.add(at, bass(f * (2 if f < 45 else 1), 4 * b, 1.), 0, .05, .6)
        for k in (2, 3): m.add(at, strings(f * k, 4 * b, .6, .08, 2500), (k - 2.5), .4, .45)
    R = "E5 1.5, D5 .5, E5 1, G5 1 | A5 .5, G5 .5, E5 1, D5 1, B4 1 | F5 1.5, E5 .5, C5 1, F5 1 | F#5 .5, E5 .5, D5 1, A4 2 | E5 1.5, D5 .5, E5 1, B5 1 | A5 .5, G5 .5, E5 1, G5 1, A5 1 | B5 2, G5 1, D5 1 | C6 1, B5 .5, A5 .5, F5 2 | "
    H = "G5 4 | F#5 3, A5 1 | B5 4 | G5 2, E5 2 | C6 3, B5 1 | A5 2, F#5 2 | A5 2, C6 2 | B5 4 | "
    for off, s, w in ((32, R, 1), (64, H, 2), (96, R, 3)):
        for t, n, d in tune(s):
            at = (off + t) * b
            if w != 2: m.add(at, brass(hz(n) / 2, d * b * .85, 1.), -.2, .35, .95); m.add(at, brass(hz(n) / 4, d * b * .85, .9), .25, .35, .7)
            if w >= 2: m.add(at, strings(hz(n), d * b, 1., .1, 3800), .2, .5, 1.); m.add(at, strings(hz(n) / 2, d * b, 1., .1, 3000), -.3, .5, .8)
    return m.out(1.9, 5000, .88)
save("music_boss", king)

# --- effects ----------------------------------------------------------------------------------------
def fx(parts, peak=.8, wet=.12, secs=.7):
    n = max(int(at * SR) + len(x) for at, x in parts); y = np.zeros(n + int(secs * SR * (wet > 0)))
    for at, x in parts: i = int(at * SR); y[i:i + len(x)] += x
    if wet: y = y + fftconvolve(y, room(secs, 4000)[:, 0])[:len(y)] * wet
    return fade(y / np.abs(y).max() * peak, .0008, .03)
def modes(f, ratios, decays, d=.6, bend=0.):
    t = T(d); ph = 2 * np.pi * np.cumsum(f * (1 + bend * np.exp(-t * 60))) / SR; return sum(np.sin(ph * r) * np.exp(-t * q) / (1 + i * .5) for i, (r, q) in enumerate(zip(ratios, decays)))
def whoosh(d, lo, hi, shape=2.):
    x = noise(d); t = np.linspace(0, 1, len(x)); y = np.zeros_like(x); c = np.sin(np.pi * t ** .8)
    for k in range(6): f = lo * (hi / lo) ** (k / 5); y += filt(x, "band", [f * .8, f * 1.25]) * np.exp(-((c - k / 5) * 3.2) ** 2)
    return y * np.sin(np.pi * t) ** shape
def crack(d, lo, hi, q): return filt(noise(d), "band", [lo, hi]) * np.exp(-T(d) * q)
WOOD = ((1, 2.57, 4.9, 7.1), (18, 32, 55, 80)); PAN = ((1, 1.52, 2.41, 3.7, 5.2, 7.3), (9, 12, 15, 20, 28, 36))
def chord(ns, inst, v=.7, d=1.4, roll=0.): return [(i * roll, inst(hz(n), d, v)) for i, n in enumerate(ns.split())]
def phrase(s, beat, inst, v=.8): return [(t * beat, inst(hz(n), d * beat, v)) for t, n, d in tune(s)]
def beam(d, lo, hi):
    """An energy blade going past: a buzzing low chord that bends up and away again."""
    t = T(d); f = lo + (hi - lo) * np.sin(np.pi * t / d); ph = 2 * np.pi * np.cumsum(f) / SR
    y = sum(np.sin(ph * k + k) / k ** .8 for k in (1, 2, 3, 4, 5, 7)) + .7 * np.sin(ph * 1.013)
    return fade(np.tanh(y * .9) * np.sin(np.pi * t / d) ** .7, .004, .05)
def jet():
    """Seamless loop: noise shaped in the frequency domain wraps round by itself."""
    n = SR * 2; f = np.fft.rfftfreq(n, 1 / SR); shape = 1 / (1 + (f / 420) ** 2) + .18 * np.exp(-((f - 2600) / 1500) ** 2); shape[f < 45] = 0
    y = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * shape, n); return y / np.abs(y).max() * .6
save("jet", jet)
def zap():
    t = T(.22); f = 260 + 2300 * np.exp(-t * 26); ph = 2 * np.pi * np.cumsum(f) / SR
    return fade(np.tanh((np.sin(ph) + .5 * np.sin(ph * 2.01) + .3 * np.sin(ph * .5)) * 1.4) * np.exp(-t * 15), .001, .04)
save("zap", lambda: fx([(0, zap() * .8), (0, crack(.03, 1500, 9000, 150) * .5), (0, drum(190, 80, .07, .5))], .6, .1))
save("swing", lambda: fx([(0, beam(.26, 95, 190) * .8), (0, whoosh(.2, 350, 2600) * .6)], .6, .04))
save("bonk", lambda: fx([(0, modes(310, *WOOD, .35, .35)), (0, modes(520, *PAN, .35) * .35), (0, crack(.03, 800, 7000, 160) * 1.2), (0, drum(170, 60, .16, .9))]))
save("bigbonk", lambda: fx([(0, modes(205, *WOOD, .5, .5) * 1.2), (0, modes(330, *PAN, .8) * .55), (0, crack(.06, 500, 7000, 80) * 1.3), (0, drum(150, 40, .4, 1.3))], .92, .2, .9))
save("chop", lambda: fx([(0, modes(420, *WOOD, .25, .15)), (0, crack(.05, 1200, 7000, 90) * 1.5), (.012, crack(.09, 400, 2600, 45)), (0, drum(140, 80, .12, .6))], .75))
save("clink", lambda: fx([(0, modes(1480, (1, 1.83, 2.71, 4.1), (11, 14, 20, 30), .6)), (0, crack(.03, 2500, 11000, 170) * 1.4), (0, modes(380, *WOOD, .12) * .6)], .6, .15))
save("coin", lambda: fx([(0, bell(1975, 1, .7)), (.055, bell(2637, 1, .9)), (0, crack(.012, 5000, 12000, 300) * .4)], .45, .1))
save("pickup", lambda: fx([(0, marimba(587, .5, .8)), (.05, marimba(880, .5, 1.))], .5, .15))
save("hurt", lambda: fx([(0, drum(210, 62, .3, 1.2, .9, 2500)), (0, modes(240, *PAN, .5, .4) * .5), (.01, crack(.12, 300, 2200, 28) * .9)], .85))
save("jump", lambda: fx([(0, whoosh(.2, 260, 1300, 1.5)), (0, drum(190, 110, .09, .25))], .4, 0))
save("roll", lambda: fx([(0, whoosh(.3, 180, 900, 1.2)), (.05, crack(.2, 200, 1200, 14) * .4), (.17, drum(130, 70, .1, .4))], .55, 0))
save("throw", lambda: fx([(0, whoosh(.24, 500, 3600, 1.4))], .55, .05))
save("wobble", lambda: fx([(0, modes(340, *WOOD, .14)), (.1, modes(290, *WOOD, .16)), (.1, crack(.03, 900, 5000, 120) * .5)], .6))
save("escape", lambda: fx([(0, crack(.16, 1000, 9000, 30) * 1.2), (0, modes(500, *WOOD, .2, .6)), (.03, whoosh(.3, 2400, 400, 1.2))], .65))
save("alert", lambda: fx([(0, pluck(hz("E5"), .5, 1., .8, .99)), (.07, pluck(hz("B5"), .7, 1., .8, .992)), (.07, marimba(hz("B5"), .5, .6))], .55, .2))
save("blip", lambda: fx([(0, modes(980, *WOOD, .06) * .7)], .22, 0))
save("select", lambda: fx([(0, marimba(hz("G5"), .3, .7)), (.05, marimba(hz("D6"), .3, .8))], .4, .12))
save("slam", lambda: fx([(0, drum(120, 30, 1.1, 1.6, .8, 900)), (0, crack(.7, 60, 900, 7) * 1.1)] + [(.05 + rng.random() * .4, crack(.05, 500, 4000, 80) * rng.random() * .7) for _ in range(16)], .95, .25, 1.2))
save("splash", lambda: fx([(0, crack(.4, 500, 8000, 12)), (.02, crack(.5, 200, 1500, 9) * .7)] + [(.08 + rng.random() * .3, fade(np.sin(2 * np.pi * np.cumsum(np.linspace(500, 1300, 1800) * rng.uniform(.6, 1.6)) / SR) * .5)) for _ in range(9)], .6, .15))
save("eat", lambda: fx([(k * .13, crack(.09, 700, 5500, 38) * (1 - .15 * k)) for k in range(3)] + [(.44, marimba(hz("C5"), .4, .5)), (.52, marimba(hz("G5"), .5, .5))], .6))
save("caught", lambda: fx(chord("C4 E4 G4 C5 E5 G5 C6", harp, .9, 2, .055) + phrase("- 1, G5 .5, C6 1.6", .3, flute) + [(.32, strings(hz(n), 1., .8, .1)) for n in ("C4", "G4", "E5")] + [(.35, bell(hz("C7"), 1, .25))], .7, .5, 1.8))
save("levelup", lambda: fx(phrase("G4 .5, C5 .5, E5 .5, G5 .5, C6 2", .2, brass) + phrase("E4 .5, G4 .5, C5 .5, E5 .5, G5 2", .2, brass, .6) + [(.4, strings(hz(n), .8, .9, .06)) for n in ("C3", "G3", "E4", "C5")] + [(.4, taiko(.7)), (.4, bell(hz("C7"), 1, .3))] + chord("C5 E5 G5 C6 E6 G6", harp, .7, 1.5, .04), .72, .45, 1.8))
F = "C5 .5, C5 .25, C5 .25, F5 1, A5 .5, G5 .5, F5 .5, C6 2.2"
save("fanfare", lambda: fx(phrase(F, .3, brass) + phrase("A4 .5, A4 .25, A4 .25, C5 1, F5 .5, E5 .5, C5 .5, A5 2.2", .3, brass, .75) + phrase("F3 1, F3 1, F3 1, C3 .5, F3 2.2", .3, brass, .8) + [(k * .3, taiko(.6)) for k in (0, 1, 2, 3.5)] + [(1.05, strings(hz(n), .9, 1., .08)) for n in ("F3", "C4", "A4", "F5")] + [(1.05, crash(.5))], .8, .45, 2.))
save("death", lambda: fx(phrase("A4 1, G4 1, F4 1, E4 1, D4 3", .27, brass, .7) + phrase("D3 2, Bb2 2, D3 3", .27, strings, 1.) + [(1.08, taiko(.9)), (1.08, bell(hz("D4"), 1, .3))], .75, .5, 2.2))
