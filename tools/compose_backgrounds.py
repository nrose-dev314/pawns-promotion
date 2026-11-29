"""Builds Pawn's Promotion background images from Kenney's Platformer Pack Medieval (CC0).

Usage: python3 -I compose.py <tiles_dir> <out_dir>
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageOps

TILES, OUT = sys.argv[1], sys.argv[2]
W, H, S = 1152, 648, 64
os.makedirs(OUT, exist_ok=True)
_cache = {}


def tile(n, tint=(1, 1, 1), mirror=False):
    key = (n, tint, mirror)
    if key not in _cache:
        im = Image.open(os.path.join(TILES, "medievalTile_%03d.png" % n)).convert("RGBA")
        im = im.resize((S, S), Image.LANCZOS)
        if mirror:
            im = ImageOps.mirror(im)
        r, g, b, a = im.split()
        r = r.point(lambda v: int(v * tint[0]))
        g = g.point(lambda v: int(v * tint[1]))
        b = b.point(lambda v: int(v * tint[2]))
        _cache[key] = Image.merge("RGBA", (r, g, b, a))
    return _cache[key]


def put(img, n, col, y, tint=(1, 1, 1), mirror=False):
    t = tile(n, tint, mirror)
    img.alpha_composite(t, (int(col * S), int(y)))


def gradient(img, stops):
    """stops: list of (y, (r,g,b)) sorted by y"""
    d = ImageDraw.Draw(img)
    for y in range(H):
        for i in range(len(stops) - 1):
            y0, c0 = stops[i]
            y1, c1 = stops[i + 1]
            if y0 <= y <= y1:
                t = (y - y0) / max(1, y1 - y0)
                c = tuple(int(c0[k] + (c1[k] - c0[k]) * t) for k in range(3))
                d.line([(0, y), (W, y)], fill=c + (255,))
                break
        else:
            d.line([(0, y), (W, y)], fill=stops[-1][1] + (255,))


def wall_fill(img, tint, ids=(64, 65, 64, 112), y0=0, y1=H, seed=1):
    rng = random.Random(seed)
    y = y0
    while y < y1:
        for col in range(W // S + 1):
            put(img, rng.choice(ids), col, y, tint)
        y += S


# ---------------------------------------------------------------- title
def title_bg():  # royal banner hall (the promotion arch is drawn by the game)
    img = Image.new("RGBA", (W, H), (28, 20, 36, 255))
    wall_fill(img, (0.36, 0.3, 0.44), ids=(64, 65), seed=51)
    d = ImageDraw.Draw(img)
    for x in (40, 1060):
        d.rectangle([x, 0, x + 52, H], fill=(70, 56, 92))
    for cx, col in ((200, (150, 30, 50)), (952, (40, 80, 150))):  # tall hanging banners
        d.polygon([(cx - 70, 0), (cx + 70, 0), (cx + 70, 460), (cx, 410), (cx - 70, 460)], fill=col)
        d.rectangle([cx - 80, 0, cx + 80, 14], fill=(222, 178, 60))
        d.polygon([(cx - 30, 390), (cx - 30, 340), (cx - 14, 364), (cx, 328), (cx + 14, 364), (cx + 30, 340), (cx + 30, 390)], fill=(222, 178, 60))
    for x in (66, 1086):  # torches on the pillars
        img.alpha_composite(tile(187), (x - 32, 470))
    d.rectangle([0, 600, W, H], fill=(46, 36, 52))
    img.save(os.path.join(OUT, "title_bg.png"))


# ---------------------------------------------------------------- lobby
def lobby_bg():
    img = Image.new("RGBA", (W, H), (20, 16, 14, 255))
    wall_fill(img, (0.36, 0.32, 0.3), seed=3)
    crests = [47, 95, 49, 97]
    for i, col in enumerate(range(1, W // S, 3)):
        put(img, crests[i % 4], col, 0, (0.62, 0.55, 0.55))
        put(img, 45, col, S, (0.62, 0.55, 0.55))
    for col in range(2, W // S, 3):
        put(img, 187, col, 70, (0.9, 0.85, 0.8))
    for col in range(W // S + 1):
        put(img, 221 + col % 3, col, H - S + 8, (0.45, 0.38, 0.32))
    img.save(os.path.join(OUT, "lobby_bg.png"))


# ---------------------------------------------------------------- stages
def bg_stone():  # moonlit ruins with torches (option E)
    img = Image.new("RGBA", (W, H))
    gradient(img, [(0, (10, 14, 34)), (320, (30, 40, 72)), (460, (46, 56, 92))])
    stars = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(stars)
    rng = random.Random(3)
    for _ in range(110):
        x, y = rng.randrange(W), rng.randrange(0, 330)
        d.point((x, y), fill=(255, 255, 255, rng.randrange(90, 230)))
    img.alpha_composite(stars)
    d = ImageDraw.Draw(img)
    d.ellipse([60, 40, 150, 130], fill=(236, 232, 210, 255))
    for col in range(W // S + 1):
        hgt = rng.choice([2, 3, 3, 4, 5])
        top = H - hgt * S
        put(img, rng.choice([21, 40, 41, 22, 20]), col, top - S, (0.42, 0.45, 0.6))
        for r in range(hgt):
            put(img, 64 if (r + col) % 2 else 65, col, top + r * S, (0.36, 0.39, 0.54))
        if hgt >= 3 and col % 5 == 2:
            put(img, 187, col, top - 2 * S + 8, (1, 1, 1))
    img.save(os.path.join(OUT, "bg_stone.png"))


def pine(d, x, base, h, color, trunk):
    w = h * 0.42
    d.rectangle([x - h * 0.02, base - h * 0.09, x + h * 0.02, base + 12], fill=trunk)
    for i in range(3):  # three stacked triangles
        top = base - h + i * h * 0.24
        bot = base - h * 0.07 - (2 - i) * h * 0.2
        half = w * (0.55 + i * 0.22)
        d.polygon([(x, top), (x - half, bot), (x + half, bot)], fill=color)

def forest(img, layers, seed):
    rng = random.Random(seed)
    d = ImageDraw.Draw(img)
    for base, hmin, hmax, color, trunk, gap in layers:
        x = rng.randrange(-40, 0)
        while x < W + 60:
            pine(d, x, base + rng.randrange(0, 12), rng.randrange(hmin, hmax), color, trunk)
            x += rng.randrange(gap // 2, gap)
        d.rectangle([0, base, W, H], fill=color)

def palisade(img, top, color, edge):
    d = ImageDraw.Draw(img)
    for x in range(-10, W + 40, 34):
        d.polygon([(x, top + 18), (x + 15, top), (x + 30, top + 18), (x + 30, H), (x, H)], fill=color, outline=edge)
        d.line([(x + 15, top + 22), (x + 15, H)], fill=edge, width=1)
    d.rectangle([0, top + 60, W, top + 72], fill=edge)

def bg_wood():  # misty morning forest (option A)
    img = Image.new("RGBA", (W, H))
    gradient(img, [(0, (176, 206, 214)), (360, (226, 232, 214))])
    forest(img, [(360, 160, 260, (150, 178, 160, 255), (120, 140, 120, 255), 70),
                 (450, 200, 320, (92, 132, 104, 255), (70, 90, 70, 255), 80),
                 (560, 240, 380, (50, 90, 64, 255), (60, 46, 34, 255), 95)], seed=1)
    palisade(img, 560, (150, 102, 62, 255), (104, 68, 40, 255))
    img.save(os.path.join(OUT, "bg_wood.png"))


def bg_slate():  # armory (chosen for levels 7-9)
    img = Image.new("RGBA", (W, H), (20, 22, 28, 255))
    wall_fill(img, (0.3, 0.33, 0.4), ids=(64, 65), seed=41)
    d = ImageDraw.Draw(img)
    def sword(x, y, h):
        d.rectangle([x - 4, y, x + 4, y + h], fill=(196, 206, 218), outline=(120, 130, 146))
        d.polygon([(x - 4, y), (x + 4, y), (x, y - 14)], fill=(196, 206, 218))
        d.rectangle([x - 16, y + h, x + 16, y + h + 7], fill=(176, 132, 60))
        d.rectangle([x - 3, y + h + 7, x + 3, y + h + 28], fill=(110, 72, 40))
        d.ellipse([x - 6, y + h + 26, x + 6, y + h + 38], fill=(200, 160, 60))
    def spear(x, y, h):
        d.rectangle([x - 3, y, x + 3, y + h], fill=(120, 82, 48))
        d.polygon([(x, y - 34), (x - 10, y), (x + 10, y)], fill=(196, 206, 218), outline=(120, 130, 146))
    def rack(x0, x1, top):
        d.rectangle([x0, top, x1, top + 12], fill=(116, 76, 44))
        d.rectangle([x0, top + 170, x1, top + 182], fill=(116, 76, 44))
        d.rectangle([x0, top, x0 + 12, top + 230], fill=(96, 62, 36))
        d.rectangle([x1 - 12, top, x1, top + 230], fill=(96, 62, 36))
    # weapon racks along the bottom, visible below the board
    for x0 in range(10, W, 290):
        d.rectangle([x0, 600, x0 + 260, 610], fill=(116, 76, 44))
        for i in range(4):
            x = x0 + 35 + i * 62
            (sword if i % 2 == 0 else spear)(x, 470, 92)
        d.rectangle([x0, 570, x0 + 260, 580], fill=(116, 76, 44))
    # crossed swords between the shields
    for cx in (160, 544, 928):
        d.line([(cx - 40, 210), (cx + 40, 130)], fill=(196, 206, 218), width=7)
        d.line([(cx + 40, 210), (cx - 40, 130)], fill=(196, 206, 218), width=7)
        d.rectangle([cx - 50, 196, cx - 30, 204], fill=(176, 132, 60))
        d.rectangle([cx + 30, 196, cx + 50, 204], fill=(176, 132, 60))
    for col, crest in ((0, 71), (4, 73), (7, 74), (10, 76), (13, 71), (16, 73)):
        put(img, crest, col, 70, (0.85, 0.8, 0.85))  # shields on the wall
    for col in (2, 9, 15):
        put(img, 187, col, 10, (1, 1, 1))
    d.rectangle([0, 610, W, H], fill=(46, 40, 38))
    img.save(os.path.join(OUT, "bg_slate.png"))


GOLD = (222, 178, 60)
def throne(d, cx, top):
    d.rectangle([cx - 46, top, cx + 46, top + 120], fill=GOLD, outline=(150, 110, 30), width=3)  # back
    d.polygon([(cx - 46, top), (cx, top - 36), (cx + 46, top)], fill=GOLD, outline=(150, 110, 30))
    d.ellipse([cx - 10, top - 50, cx + 10, top - 30], fill=(196, 40, 60))
    d.rectangle([cx - 32, top + 14, cx + 32, top + 100], fill=(150, 30, 50))  # red cushion
    d.rectangle([cx - 62, top + 90, cx + 62, top + 112], fill=GOLD, outline=(150, 110, 30), width=3)  # seat/arms
    d.rectangle([cx - 62, top + 70, cx - 46, top + 112], fill=GOLD)
    d.rectangle([cx + 46, top + 70, cx + 62, top + 112], fill=GOLD)

def bg_final():  # throne room (option A)
    img = Image.new("RGBA", (W, H), (28, 20, 36, 255))
    wall_fill(img, (0.34, 0.28, 0.42), ids=(64, 65), seed=19)
    d = ImageDraw.Draw(img)
    for x in (60, 250, 600, 790):  # pillars
        d.rectangle([x, 0, x + 40, H], fill=(70, 56, 92))
        d.rectangle([x - 6, 0, x + 46, 14], fill=(96, 78, 120))
    royal = [71, 74, 73, 76]
    for i, col in enumerate((2, 6, 11, 13)):
        put(img, royal[i % 4], col, 0, (0.85, 0.78, 0.85))
    throne(d, 406, 46)
    d.polygon([(330, 534), (482, 534), (560, H), (252, H)], fill=(150, 30, 50))  # carpet
    d.line([(330, 534), (252, H)], fill=GOLD, width=4)
    d.line([(482, 534), (560, H)], fill=GOLD, width=4)
    for col in (1, 10):
        put(img, 187, col, 560, (1, 1, 1))
    img.save(os.path.join(OUT, "bg_final.png"))


def nebula(img, seed, colors, count=26):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    rng = random.Random(seed)
    for _ in range(count):
        x, y, r = rng.randrange(W), rng.randrange(H), rng.randrange(80, 220)
        c = rng.choice(colors)
        d.ellipse([x - r, y - r, x + r, y + r], fill=c + (rng.randrange(30, 70),))
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(40)))

def stars(img, seed, n=160, color=(255, 240, 220)):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    rng = random.Random(seed)
    for _ in range(n):
        x, y = rng.randrange(W), rng.randrange(H)
        a = rng.randrange(60, 230)
        d.point((x, y), fill=color + (a,))
        if rng.random() < 0.08:
            d.line([(x - 3, y), (x + 3, y)], fill=color + (a,))
            d.line([(x, y - 3), (x, y + 3)], fill=color + (a,))
    img.alpha_composite(layer)

def vortex(arms=5, alpha=235, width=22, color=(190, 100, 240), core=False):
    img = Image.new("RGBA", (W, H), (6, 4, 12, 255))
    nebula(img, 1, [(80, 30, 120), (30, 20, 70), (120, 40, 90)])
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = 406, 340
    if core:
        for r in range(220, 0, -12):
            d.ellipse([cx - r, cy - r * 0.7, cx + r, cy + r * 0.7], fill=(150, 70, 220, 10))
    for arm in range(arms):
        pts = []
        for t in range(0, 220):
            ang = arm * (2 * math.pi / arms) + t * 0.045
            rad = 20 + t * 3.2
            pts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad * 0.7))
        for i in range(len(pts) - 1):
            k = 1 - i / len(pts)
            d.line([pts[i], pts[i + 1]], fill=color + (int(alpha * k),), width=int(width * k) + 3)
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(4)))
    stars(img, 2, 120)
    gold = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(gold)
    rng = random.Random(3)
    for _ in range(60):
        x, y = rng.randrange(W), rng.randrange(H)
        gd.ellipse([x - 2, y - 2, x + 2, y + 2], fill=(240, 196, 70, rng.randrange(120, 230)))
    img.alpha_composite(gold)
    return img

def lightning(img, starts, seed, glow_color, core_color, glow_w, core_w, glow_a, branches=False):
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    core = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    cd = ImageDraw.Draw(core)
    rng = random.Random(seed)
    def bolt(x, y, dx, dy, steps, w_core, w_glow):
        pts = [(x, y)]
        for _ in range(steps):
            x += dx * rng.randrange(20, 70)
            y += dy * rng.randrange(15, 50)
            pts.append((x, y))
            if branches and rng.random() < 0.35:
                bolt(x, y, dx * rng.choice([1, -1]), dy, rng.randrange(2, 4), max(1, w_core - 1), w_glow // 2)
        gd.line(pts, fill=glow_color + (glow_a,), width=w_glow)
        cd.line(pts, fill=core_color + (255,), width=w_core)
    for x, y in starts:
        bolt(x, y, 1 if x < 400 else -1, 1 if y < 300 else -1, rng.randrange(4, 7), core_w, glow_w)
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(9)))
    img.alpha_composite(core)
    return img

def bg_secret():  # dark dimension: purple vortex with violet forked lightning (variant 4)
    corners = [(40, 60), (720, 20), (30, 560), (760, 600), (420, 610)]
    img = lightning(vortex(), corners, 12, (140, 60, 255), (235, 225, 255), 18, 3, 170, branches=True)
    img.save(os.path.join(OUT, "bg_secret.png"))


for fn in (title_bg, lobby_bg, bg_stone, bg_wood, bg_slate, bg_final, bg_secret):
    fn()
print("done")
