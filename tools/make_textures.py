"""Paints every material as tileable 64px pixel art: colour in RGB, height in A.
Run: uv run --with numpy --with pillow tools/make_textures.py"""
import numpy as np, os
from PIL import Image, ImageDraw
N = 64
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
rng = np.random.default_rng(11)
Y, X = np.mgrid[0:N, 0:N]

def norm(a): return (a - a.min()) / (a.max() - a.min() + 1e-9)
def noise(beta=1.6, lo=1, hi=32, sx=1.0, sy=1.0):
    """Tileable filtered noise; larger beta = blobbier. sx/sy stretch it."""
    f = np.fft.fft2(rng.standard_normal((N, N)))
    fy, fx = np.meshgrid(np.fft.fftfreq(N) * N * sy, np.fft.fftfreq(N) * N * sx, indexing="ij")
    k = np.hypot(fx, fy); k[0, 0] = 1
    f *= np.where((k >= lo) & (k <= hi), k ** -beta, 0)
    return norm(np.real(np.fft.ifft2(f)))
def ramp(h, cols, dither=0.06):
    """Quantise a height map onto a hand-picked palette, dark to light."""
    c = np.array([[int(s[i:i + 2], 16) for i in (0, 2, 4)] for s in cols], float)
    q = np.clip((h + (rng.random((N, N)) - .5) * dither) * len(cols), 0, len(cols) - 1).astype(int)
    return c[q]
def eq(h):  # equalise so every palette step gets used
    return h.ravel().argsort().argsort().reshape(N, N) / (N * N - 1)
def cells(n, jitter=0.8, sy=1):
    """Tileable voronoi: distance to edge and a random id per cell."""
    g = int(n ** .5); pts = np.array([((i + .5 + (rng.random() - .5) * jitter) * N / g, (j + .5 + (rng.random() - .5) * jitter) * N / g) for i in range(g) for j in range(g)])
    d = np.stack([np.hypot((X - p[0] + N / 2) % N - N / 2, ((Y - p[1] + N / 2) % N - N / 2) * sy) for p in pts])
    o = np.sort(d, 0); return o[1] - o[0], rng.random(len(pts))[d.argmin(0)]
layers = []
def add(rgb, h): layers.append(np.dstack([np.clip(rgb, 0, 255), np.clip(h, 0, 1) * 255]).astype(np.uint8))

def grassy(cols, blades, seed_h):
    h = eq(noise(1.5, 1, 20)) * .55 + .12
    for _ in range(blades):             # little upright strokes, light at the tip
        x, y, l = rng.integers(N), rng.integers(N), rng.integers(3, 7); lean = rng.choice([-1, 0, 0, 1]); b = rng.random() * .3
        for i in range(l): h[(y - i) % N, (x + lean * (i // 3)) % N] = .35 + b + .35 * i / l
    return ramp(h, cols, .03), h
add(*grassy(["3f7a35", "4c8f3a", "5da23f", "71b445", "8cc654", "aed76a"], 330, 0))      # 0 meadow
add(*grassy(["1f4a3a", "28593c", "336a3f", "417c43", "57904a", "76a657"], 300, 0))      # 1 forest floor
h = eq(noise(1.7, 2, 28)) * .6 + .1
e, i = cells(49, 1.0); peb = (i > .84) & (e > 2.4); h = np.where(peb, .62 + .3 * i, h * .92)
add(ramp(h, ["7a5238", "8c6142", "a0734c", "b38759", "c79d6b", "dcb986"]), h)               # 2 dirt
h = norm(np.sin((Y + 5 * noise(2, 1, 4)) * 2 * np.pi * 6 / N) * .5 + noise(1, 2, 32) * 1.1); add(ramp(eq(h) * .8 + .15, ["d2ad74", "dfbd84", "ebcd96", "f4dcab", "fbeac2"]), h)  # 3 sand
def rocky(cols, n=16):
    e, i = cells(n, 1.0, 1.7); h = np.clip(e / 7, 0, 1) * .5 + i * .28 + eq(noise(1.4, 2, 30)) * .25
    h = np.where(e < 1.2, .02, h); return ramp(h, cols), h
add(*rocky(["6d4038", "8a5243", "a4674e", "bd7f5c", "d39a70", "e8b98c"]))                    # 4 canyon rock
add(*rocky(["2c2440", "3b3054", "4c3f69", "5f507e", "776795", "9584ae"], 25))                # 5 ash
G = lambda cols: cols
grey = ["8f8c98", "a8a5ae", "bebbc2", "d2cfd3", "e6e3e4", "f8f5f2"]
soft = ["c9c5cf", "d6d2d8", "e2dfe2", "ecebea", "f6f4f1"]
h = eq(noise(1.2, 3, 32)); add(ramp(h * .5 + .42, soft), h * .35 + .4)                      # 6 skin: barely there
h = eq(noise(1.3, 1, 32, sx=1, sy=5)); h = np.clip(h * 1.1 - .05, 0, 1); add(ramp(h, ["77707f", "948d97", "b1aaaf", "cbc5c6", "e3dedb", "f6f2ec"]), h)   # 7 bark
w = 16; row = Y // w; h = eq(noise(1.2, 1, 32, sx=6, sy=1)) * .45 + .35 + (np.array([.0, .14, .05, .2])[row]); h = np.where(Y % w == 0, .02, h); h = np.where((X + row * 23) % N == 0, .05, h)
h = np.where(((X + row * 23) % N == 3) & (Y % w == 5), .02, h); add(ramp(h, grey), h)         # 8 planks
r = Y // 16; xx = (X + (r % 2) * 8) % 16; yy = Y % 16; arc = yy - (13 - 3 * np.abs((xx - 7.5) / 7.5) ** 2.2 * 1.6)
idr = rng.random((4, 5))[r, ((X + (r % 2) * 8) // 16) % 4]; h = .35 + yy / 16 * .35 + idr * .25; h = np.where((xx == 0) | (arc > 1.2), .03, h); add(ramp(h, grey), h)   # 9 shingles
r = Y // 16; xx = (X + (r % 2) * 16) % 32; yy = Y % 16; ed = np.minimum(np.minimum(xx, 31 - xx), np.minimum(yy, 15 - yy)); idr = rng.random((4, 2))[r, ((X + (r % 2) * 16) // 32) % 2]
h = np.clip(ed / 3, 0, 1) * .4 + idr * .25 + eq(noise(1.2, 3, 32)) * .3; h = np.where(ed < 1, .02, h); add(ramp(h, grey), h)                                          # 10 bricks
h = eq(noise(1.9, 1, 32)); add(ramp(h * .45 + .5, soft), h * .3 + .5)                        # 11 plaster
e, i = cells(16, .7); h = np.clip(e / 4, 0, 1) * .45 + i * .3 + eq(noise(1.2, 3, 32)) * .22; h = np.where(e < 1.6, .02, h); add(ramp(h, grey), h)                       # 12 flagstone
add(*rocky(grey, 9))                                                                          # 13 grey rock
h = .5 + .25 * ((X + Y) % 4 < 2) + .15 * eq(noise(1.6, 1, 20)); add(ramp(h, soft), h)         # 14 cloth
Image.fromarray(np.vstack(layers), "RGBA").save(os.path.join(OUT, "materials.png"))

# leaf sprays, alpha cut: 0 broadleaf, 1 needles
def leaves(kind):
    S = 64; im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    for k in range(95 if kind == 0 else 130):
        a = rng.random() * 2 * np.pi; r = (rng.random() ** .6) * 25; x, y = 32 + r * np.cos(a), 32 + r * np.sin(a); t = k / 110
        v = int(130 + 110 * t + rng.integers(-14, 14)); c = (min(v, 255),) * 3 + (255,)
        ang = a + rng.normal(0, .5); L = 6.5 if kind == 0 else 9; W = 2.9 if kind == 0 else 1.0
        p = [(x + L * np.cos(ang), y + L * np.sin(ang)), (x + W * np.cos(ang + 1.57), y + W * np.sin(ang + 1.57)), (x - L * .6 * np.cos(ang), y - L * .6 * np.sin(ang)), (x - W * np.cos(ang + 1.57), y - W * np.sin(ang + 1.57))]
        d.polygon(p, fill=c)
        if kind == 0: d.line([p[2], p[0]], fill=(max(v - 38, 0),) * 3 + (255,))
    return im
im = Image.new("RGBA", (128, 64)); im.paste(leaves(0), (0, 0)); im.paste(leaves(1), (64, 0)); im.save(os.path.join(OUT, "leaves.png"))
if os.environ.get("SHEET"):
    s = Image.new("RGB", (5 * 260, 3 * 260))
    for k, l in enumerate(layers): s.paste(Image.fromarray(np.tile(l[..., :3], (2, 2, 1))).resize((256, 256), 0), ((k % 5) * 260, (k // 5) * 260))
    s.save(os.environ["SHEET"])
Image.fromarray((np.dstack([eq(noise(1.8, 1, 24)), eq(noise(2.4, 1, 8)), eq(noise(1.2, 3, 32))]) * 255).astype(np.uint8)).save(os.path.join(OUT, "noise.png"))
