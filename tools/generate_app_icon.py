#!/usr/bin/env python3
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import math

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'assets' / 'icons'
S = 2048

CREAM = (255, 247, 227, 255)
INK = (7, 29, 36, 255)
DARK = (10, 40, 47, 255)
OLIVE = (126, 158, 78, 255)
OLIVE_LIGHT = (164, 196, 102, 255)
OLIVE_DARK = (72, 104, 52, 255)
AMBER = (255, 210, 74, 255)
RED = (204, 55, 52, 255)
BLOOD = (132, 28, 33, 255)
MINT = (53, 214, 178, 255)
ORANGE = (240, 138, 75, 255)


def ints(v):
    if isinstance(v, float):
        return int(round(v))
    if isinstance(v, (tuple, list)):
        return type(v)(ints(x) for x in v)
    return v


_orig_line = ImageDraw.ImageDraw.line
_orig_arc = ImageDraw.ImageDraw.arc
_orig_ellipse = ImageDraw.ImageDraw.ellipse
_orig_round = ImageDraw.ImageDraw.rounded_rectangle
_orig_poly = ImageDraw.ImageDraw.polygon


def safe_line(self, xy, fill=None, width=1, joint=None):
    return _orig_line(self, ints(xy), fill=fill, width=ints(width), joint=joint)


def safe_arc(self, xy, start, end, fill=None, width=1):
    return _orig_arc(self, ints(xy), start, end, fill=fill, width=ints(width))


def safe_ellipse(self, xy, fill=None, outline=None, width=1):
    return _orig_ellipse(self, ints(xy), fill=fill, outline=outline, width=ints(width))


def safe_round(self, xy, radius=0, fill=None, outline=None, width=1, corners=None):
    return _orig_round(self, ints(xy), ints(radius), fill=fill, outline=outline, width=ints(width), corners=corners)


def safe_poly(self, xy, fill=None, outline=None, width=1):
    return _orig_poly(self, ints(xy), fill=fill, outline=outline, width=ints(width))


ImageDraw.ImageDraw.line = safe_line
ImageDraw.ImageDraw.arc = safe_arc
ImageDraw.ImageDraw.ellipse = safe_ellipse
ImageDraw.ImageDraw.rounded_rectangle = safe_round
ImageDraw.ImageDraw.polygon = safe_poly


def background(size=S, with_rune_space=True):
    im = Image.new('RGBA', (size, size))
    d = ImageDraw.Draw(im)
    for y in range(size):
        t = y / (size - 1)
        r = int(8 * (1 - t) + 15 * t)
        g = int(35 * (1 - t) + 75 * t)
        b = int(43 * (1 - t) + 88 * t)
        d.line((0, y, size, y), fill=(r, g, b, 255))
    glow = Image.new('RGBA', (size, size))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((size * .18, size * .10, size * .82, size * .74), fill=(53, 214, 178, 24))
    glow = glow.filter(ImageFilter.GaussianBlur(160))
    im.alpha_composite(glow)
    # subtle radial rings
    d.ellipse((size * .07, size * .07, size * .93, size * .93), outline=(255, 247, 227, 18), width=10)
    d.ellipse((size * .13, size * .13, size * .87, size * .87), outline=(255, 247, 227, 12), width=4)
    return im


def draw_rune(d, cx, cy, scale=1.0):
    ring = 610 * scale
    # outer ring
    d.ellipse((cx - ring, cy - ring, cx + ring, cy + ring), outline=CREAM, width=int(70 * scale))
    d.ellipse((cx - ring + 42 * scale, cy - ring + 42 * scale, cx + ring - 42 * scale, cy + ring - 42 * scale),
              outline=(53, 214, 178, 180), width=int(22 * scale))
    # crosshair ticks
    for a in (0, 90, 180, 270):
        r = math.radians(a)
        x1 = cx + math.cos(r) * (ring + 20 * scale)
        y1 = cy + math.sin(r) * (ring + 20 * scale)
        x2 = cx + math.cos(r) * (ring + 185 * scale)
        y2 = cy + math.sin(r) * (ring + 185 * scale)
        d.line((x1, y1, x2, y2), fill=CREAM, width=int(72 * scale))
    # head
    hx, hy = cx, cy + 25 * scale
    pts = [
        (hx - 340, hy - 430), (hx - 270, hy - 560), (hx - 80, hy - 610), (hx + 110, hy - 610),
        (hx + 300, hy - 550), (hx + 350, hy - 420), (hx + 325, hy - 210), (hx + 285, hy - 40),
        (hx + 285, hy + 190), (hx + 190, hy + 320), (hx + 55, hy + 300), (hx + 10, hy + 205),
        (hx - 60, hy + 205), (hx - 135, hy + 300), (hx - 260, hy + 320), (hx - 330, hy + 190),
        (hx - 320, hy - 40), (hx - 360, hy - 220),
    ]
    pts = [(hx + (x - hx) * scale, hy + (y - hy) * scale) for x, y in pts]
    d.polygon(pts, fill=INK, outline=CREAM, width=int(48 * scale))
    inner = [(hx + (x - hx) * 0.94, hy + (y - hy) * 0.94) for x, y in pts]
    d.polygon(inner, fill=OLIVE, outline=OLIVE_DARK, width=int(30 * scale))
    # highlight + scars
    d.polygon([
        (hx - 250 * scale, hy - 330 * scale), (hx - 70 * scale, hy - 500 * scale),
        (hx + 90 * scale, hy - 470 * scale), (hx - 50 * scale, hy - 300 * scale),
    ], fill=OLIVE_LIGHT)
    d.line((hx - 280 * scale, hy - 230 * scale, hx - 190 * scale, hy - 155 * scale, hx - 230 * scale, hy - 45 * scale),
           fill=(150, 38, 42, 255), width=int(22 * scale))
    d.line((hx + 220 * scale, hy - 300 * scale, hx + 150 * scale, hy - 230 * scale),
           fill=(150, 38, 42, 255), width=int(16 * scale))
    # eyes
    for ex in (-145, 145):
        d.ellipse((hx + (ex - 100) * scale, hy - 260 * scale, hx + (ex + 100) * scale, hy - 65 * scale), fill=INK)
        d.ellipse((hx + (ex - 68) * scale, hy - 225 * scale, hx + (ex + 68) * scale, hy - 92 * scale), fill=AMBER)
        d.ellipse((hx + (ex - 27) * scale, hy - 190 * scale, hx + (ex + 27) * scale, hy - 136 * scale), fill=RED)
        d.ellipse((hx + (ex - 10) * scale, hy - 174 * scale, hx + (ex + 10) * scale, hy - 154 * scale), fill=INK)
    # nose
    d.polygon([
        (hx - 25 * scale, hy - 25 * scale), (hx + 25 * scale, hy - 25 * scale),
        (hx + 10 * scale, hy + 50 * scale), (hx - 10 * scale, hy + 50 * scale),
    ], fill=OLIVE_DARK)
    # mouth
    d.rounded_rectangle((hx - 185 * scale, hy + 100 * scale, hx + 185 * scale, hy + 275 * scale),
                        radius=int(30 * scale), fill=INK)
    d.rounded_rectangle((hx - 150 * scale, hy + 130 * scale, hx + 150 * scale, hy + 175 * scale),
                        radius=int(12 * scale), fill=(108, 22, 28, 255))
    for tx in range(-135, 136, 54):
        d.rounded_rectangle((hx + (tx - 15) * scale, hy + 175 * scale, hx + (tx + 15) * scale, hy + 245 * scale),
                            radius=int(5 * scale), fill=CREAM)
        d.rounded_rectangle((hx + (tx - 15) * scale, hy + 105 * scale, hx + (tx + 15) * scale, hy + 138 * scale),
                            radius=int(5 * scale), fill=CREAM)
    d.line((hx + 150 * scale, hy + 245 * scale, hx + 170 * scale, hy + 340 * scale), fill=BLOOD, width=int(18 * scale))
    d.ellipse((hx + 144 * scale, hy + 330 * scale, hx + 190 * scale, hy + 375 * scale), fill=BLOOD)
    # small highlight
    d.arc((hx - 310 * scale, hy - 560 * scale, hx + 290 * scale, hy - 100 * scale), 200, 330,
          fill=(255, 255, 255, 50), width=int(26 * scale))


def make():
    OUT.mkdir(parents=True, exist_ok=True)
    bg = background(S)
    master = bg.copy()
    md = ImageDraw.Draw(master)
    draw_rune(md, S // 2, S // 2, 1.0)
    master.resize((512, 512), Image.Resampling.LANCZOS).save(OUT / 'icon.png', optimize=True)

    fg = Image.new('RGBA', (S, S))
    fd = ImageDraw.Draw(fg)
    draw_rune(fd, S // 2, S // 2, 0.92)
    fg.resize((432, 432), Image.Resampling.LANCZOS).save(OUT / 'icon_foreground.png', optimize=True)
    bg.resize((432, 432), Image.Resampling.LANCZOS).save(OUT / 'icon_background.png', optimize=True)

    # monochrome: white rune with transparent eye/mouth cutouts
    mono_mask = Image.new('L', (S, S), 0)
    m = ImageDraw.Draw(mono_mask)
    ring = 610
    cx = cy = S // 2
    m.ellipse((cx - ring, cy - ring, cx + ring, cy + ring), outline=255, width=70)
    for a in (0, 90, 180, 270):
        r = math.radians(a)
        m.line((cx + math.cos(r) * (ring + 20), cy + math.sin(r) * (ring + 20),
                cx + math.cos(r) * (ring + 185), cy + math.sin(r) * (ring + 185)), fill=255, width=72)
    hx, hy = cx, cy + 25
    pts = [
        (hx - 340, hy - 430), (hx - 270, hy - 560), (hx - 80, hy - 610), (hx + 110, hy - 610),
        (hx + 300, hy - 550), (hx + 350, hy - 420), (hx + 325, hy - 210), (hx + 285, hy - 40),
        (hx + 285, hy + 190), (hx + 190, hy + 320), (hx + 55, hy + 300), (hx + 10, hy + 205),
        (hx - 60, hy + 205), (hx - 135, hy + 300), (hx - 260, hy + 320), (hx - 330, hy + 190),
        (hx - 320, hy - 40), (hx - 360, hy - 220),
    ]
    m.polygon(pts, fill=255)
    for ex in (-145, 145):
        m.ellipse((hx + ex - 90, hy - 250, hx + ex + 90, hy - 75), fill=0)
    m.rounded_rectangle((hx - 170, hy + 115, hx + 170, hy + 260), radius=30, fill=0)
    mono_mask = mono_mask.resize((432, 432), Image.Resampling.LANCZOS)
    mono = Image.new('RGBA', (432, 432), (255, 255, 255, 0))
    mono.paste((255, 255, 255, 255), (0, 0), mono_mask)
    mono.save(OUT / 'icon_monochrome.png', optimize=True)
    print('icon written')


if __name__ == '__main__':
    make()
