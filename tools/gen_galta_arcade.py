#!/usr/bin/env python3
"""Original top-down art kit for Left 4 Galta ("Galta Arcade" v2).

Drawn from primitives only. No third-party art is used, traced or sampled.
Every character faces +X. Camera: straight down, slight 3/4 tilt (head is
drawn above the shoulders, boots below the hips).

Run:  python3 gen_art.py
"""
from __future__ import annotations

import json
import math
import os

from PIL import Image, ImageDraw

from svg_scene import mark

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CHAR_OUT = os.path.join(ROOT, 'assets', 'sprites', 'characters')
WEAPON_OUT = os.path.join(ROOT, 'assets', 'sprites', 'weapons')
SAMPLES = CHAR_OUT
SHEETS = os.path.join(ROOT, 'docs', 'assets')

S = 512
W = 256
SS = 4

# ---------------------------------------------------------------- palette ---
INK = (13, 11, 10, 255)
INK_COOL = (11, 15, 19, 255)
BONE = (230, 214, 184, 255)
BLOOD = (110, 26, 28, 255)
TEETH = (238, 228, 204, 255)

SKIN = (232, 180, 134, 255)
SKIN_D = (194, 138, 96, 255)
SKIN_H = (247, 212, 176, 255)

MAT = {
    'survivor': dict(main=(178, 112, 64, 255), dark=(122, 72, 38, 255),
                     lite=(214, 150, 96, 255), hat=(150, 86, 50, 255),
                     hat_d=(100, 54, 30, 255), accent=(246, 196, 69, 255),
                     legs=(47, 54, 66, 255), legs_d=(33, 38, 48, 255)),
    'soldier': dict(main=(186, 158, 106, 255), dark=(120, 86, 48, 255),
                    lite=(214, 186, 132, 255), hat=(72, 88, 52, 255),
                    hat_d=(46, 58, 32, 255), accent=(246, 196, 69, 255),
                    legs=(44, 52, 46, 255), legs_d=(30, 36, 32, 255)),
    'woman': dict(main=(196, 70, 96, 255), dark=(136, 38, 60, 255),
                  lite=(228, 112, 134, 255), hat=(108, 56, 40, 255),
                  hat_d=(70, 34, 24, 255), accent=(255, 214, 226, 255),
                  legs=(52, 48, 64, 255), legs_d=(34, 32, 46, 255)),
    'blue': dict(main=(64, 116, 186, 255), dark=(36, 72, 126, 255),
                 lite=(100, 154, 220, 255), hat=(38, 66, 98, 255),
                 hat_d=(24, 44, 68, 255), accent=(86, 217, 240, 255),
                 legs=(42, 52, 68, 255), legs_d=(28, 36, 52, 255)),
}

ENEMY = {
    'normal': dict(skin=(152, 174, 130, 255), dark=(112, 134, 94, 255),
                   cloth=(84, 102, 78, 255), cloth_d=(60, 74, 56, 255)),
    'runner': dict(skin=(200, 180, 124, 255), dark=(156, 136, 86, 255),
                   cloth=(198, 84, 58, 255), cloth_d=(140, 54, 38, 255)),
    'armored': dict(skin=(150, 166, 160, 255), dark=(110, 126, 122, 255),
                    cloth=(80, 94, 106, 255), cloth_d=(54, 66, 76, 255)),
    'brute': dict(skin=(178, 130, 92, 255), dark=(132, 90, 58, 255),
                  cloth=(106, 74, 52, 255), cloth_d=(78, 52, 36, 255)),
    'spitter': dict(skin=(154, 190, 80, 255), dark=(110, 144, 50, 255),
                    cloth=(78, 102, 54, 255), cloth_d=(54, 72, 36, 255)),
    'screamer': dict(skin=(216, 200, 198, 255), dark=(172, 154, 156, 255),
                     cloth=(112, 80, 94, 255), cloth_d=(78, 52, 64, 255)),
    'boss': dict(skin=(162, 64, 54, 255), dark=(112, 38, 34, 255),
                 cloth=(96, 40, 36, 255), cloth_d=(66, 26, 24, 255)),
}

METAL = (110, 122, 134, 255)
METAL_D = (70, 80, 92, 255)
METAL_H = (172, 184, 196, 255)
GRIP = (36, 41, 49, 255)
WOOD = (172, 110, 60, 255)
WOOD_D = (124, 74, 38, 255)


# ------------------------------------------------------------------ pen ---
def _p(v):
    return int(round(v * SS))


def _pts(pts):
    return [(_p(x), _p(y)) for x, y in pts]


def canvas(w=S, h=S):
    return Image.new('RGBA', (w * SS, h * SS), (0, 0, 0, 0))


def save(img, path, size):
    img = img.resize((size, size), Image.Resampling.LANCZOS)
    img.save(path)
    return img


def ell(d, cx, cy, rx, ry, fill, ink=INK, w=12):
    box = (_p(cx - rx), _p(cy - ry), _p(cx + rx), _p(cy + ry))
    d.ellipse(box, fill=fill)
    if ink and w:
        d.ellipse(box, outline=ink, width=_p(w))


def cel(d, cx, cy, rx, ry, base, shade, high, ink=INK, w=12):
    """Flat three-tone disc: base, one crescent shade, one highlight."""
    ell(d, cx, cy, rx, ry, base, ink=None)
    ell(d, cx + 15, cy + 15, rx, ry, shade, ink=None)
    ell(d, cx - 9, cy - 9, rx * 0.92, ry * 0.92, base, ink=None)
    ell(d, cx - 30, cy - 30, rx * 0.30, ry * 0.30, high, ink=None)
    if ink and w:
        d.ellipse((_p(cx - rx), _p(cy - ry), _p(cx + rx), _p(cy + ry)),
                  outline=ink, width=_p(w))


def limb(d, pts, width, fill, shade=None, ink=INK, ow=7):
    """Continuous capsule: one outer outline, no rings at the joints."""
    sp = _pts(pts)
    r = width / 2
    if ink:
        d.line(sp, fill=ink, width=_p(width + ow * 2), joint='curve')
        for x, y in (sp[0], sp[-1]):
            d.ellipse((x - _p(r + ow), y - _p(r + ow), x + _p(r + ow), y + _p(r + ow)),
                      fill=ink)
    if shade:
        d.line([(x + _p(4), y + _p(4)) for x, y in sp], fill=shade,
               width=_p(width), joint='curve')
        for x, y in sp:
            d.ellipse((x - _p(r), y - _p(r), x + _p(r), y + _p(r)), fill=shade)
        d.line(sp, fill=fill, width=_p(width - 8), joint='curve')
    else:
        d.line(sp, fill=fill, width=_p(width), joint='curve')
    for x, y in sp:
        d.ellipse((x - _p(r - 4 if shade else r), y - _p(r - 4 if shade else r),
                   x + _p(r - 4 if shade else r), y + _p(r - 4 if shade else r)), fill=fill)


def rrect(d, x0, y0, x1, y1, r, fill, ink=INK, w=9):
    box = (_p(x0), _p(y0), _p(x1), _p(y1))
    d.rounded_rectangle(box, radius=_p(r), fill=fill)
    if ink and w:
        d.rounded_rectangle(box, radius=_p(r), outline=ink, width=_p(w))


def poly(d, pts, fill, ink=INK, w=8):
    sp = _pts(pts)
    d.polygon(sp, fill=fill)
    if ink and w:
        d.line(sp + [sp[0]], fill=ink, width=_p(w), joint='curve')


def tri(d, a, b, c, fill, ink=INK, w=8):
    poly(d, [a, b, c], fill, ink, w)


def dot(d, cx, cy, r, colour):
    d.ellipse((_p(cx - r), _p(cy - r), _p(cx + r), _p(cy + r)), fill=colour)


# --------------------------------------------------------------- people ---
def legs(d, key, pants, pants_d, spread=1.0, thick=1.0):
    """Hips sit behind the shoulders; boots trail at -X."""
    mark('legs')
    y0 = 214 * spread
    y1 = 300 * spread
    limb(d, [(188, y0), (140, y0 - 26), (108, y0 - 34)], 46 * thick, pants, pants_d)
    limb(d, [(188, 512 - y0), (140, 512 - y0 + 26), (108, 512 - y0 + 34)],
         46 * thick, pants, pants_d)
    bx = 92 + (thick - 1) * 22
    limb(d, [(108, y0 - 34), (bx, y0 - 38)], 42 * thick, (32, 38, 48, 255))
    limb(d, [(108, 512 - y0 + 34), (bx, 512 - y0 + 38)], 42 * thick, (32, 38, 48, 255))


def head_survivor(d, m, style, female=False):
    """Top-down head: hat crown at the back, bill + two eyes at the front."""
    mark('head')
    hx, hy, hr = 302, 214, 62
    cel(d, hx, hy, hr, hr, SKIN, SKIN_D, SKIN_H, w=13)

    # --- headgear: crown at the back, band on the front rim --------
    if style == 'cap':
        d.chord((_p(hx - hr - 3), _p(hy - hr - 5), _p(hx + hr - 1), _p(hy + hr - 1)),
                100, 340, fill=m['hat'], outline=INK, width=_p(12))
        d.chord((_p(hx - hr + 7), _p(hy - hr + 3), _p(hx + hr - 15), _p(hy + hr - 13)),
                104, 336, fill=m['lite'], outline=None)
        d.arc((_p(hx - hr + 8), _p(hy - hr + 8), _p(hx + hr - 8), _p(hy + hr - 8)),
              -46, 46, fill=m['hat_d'], width=_p(16))
        # brim tab at the front rim: facing cue at 47 px
        rrect(d, hx + 58, hy - 15, hx + 92, hy + 15, 10, m['hat_d'], ink=INK, w=7)
        d.line(_pts([(hx + 66, hy - 6), (hx + 84, hy - 4)]),
               fill=(255, 255, 255, 34), width=_p(4))
        dot(d, hx - 4, hy - 46, 8, m['hat_d'])
    elif style == 'helmet':
        d.chord((_p(hx - hr - 5), _p(hy - hr - 7), _p(hx + hr + 1), _p(hy + hr + 3)),
                96, 344, fill=m['hat'], outline=INK, width=_p(13))
        d.chord((_p(hx - hr + 5), _p(hy - hr + 1), _p(hx + hr - 13), _p(hy + hr - 7)),
                100, 340, fill=m['lite'], outline=None)
        d.arc((_p(hx - hr + 6), _p(hy - hr + 6), _p(hx + hr - 6), _p(hy + hr - 6)),
              -52, 52, fill=m['hat_d'], width=_p(18))
        rrect(d, hx + 54, hy - 13, hx + 86, hy + 13, 9, m['hat_d'], ink=INK, w=7)
        d.line(_pts([(hx + 30, hy + 52), (hx + 62, hy + 44)]), fill=INK, width=_p(6))
    elif style == 'beanie':
        d.chord((_p(hx - hr - 3), _p(hy - hr - 5), _p(hx + hr - 1), _p(hy + hr - 1)),
                96, 344, fill=m['hat'], outline=INK, width=_p(12))
        d.chord((_p(hx - hr + 7), _p(hy - hr + 3), _p(hx + hr - 17), _p(hy + hr - 11)),
                100, 340, fill=m['lite'], outline=None)
        d.arc((_p(hx - hr + 8), _p(hy - hr + 8), _p(hx + hr - 8), _p(hy + hr - 8)),
              -56, 56, fill=m['hat_d'], width=_p(15))
        dot(d, hx - 6, hy - 50, 9, m['hat_d'])
    elif style == 'ponytail':
        d.chord((_p(hx - hr - 1), _p(hy - hr - 3), _p(hx + hr + 1), _p(hy + hr + 1)),
                102, 338, fill=m['hat'], outline=INK, width=_p(12))
        d.chord((_p(hx - hr + 7), _p(hy - hr + 3), _p(hx + hr - 17), _p(hy + hr - 11)),
                106, 334, fill=m['lite'], outline=None)
        # fringe sweep over the forehead
        poly(d, [(hx + 26, hy - 52), (hx + 56, hy - 26), (hx + 24, hy - 12)],
             m['hat'], w=7)

    # --- face: two eyes just inside the front rim ------------------
    ey = 24
    for sign in (-1, 1):
        dot(d, hx + 42, hy + sign * ey, 10, (32, 26, 22, 255))
        dot(d, hx + 45, hy + sign * ey - 3, 3, (255, 250, 240, 230))
    # nose bump on the rim
    dot(d, hx + hr - 4, hy, 9, SKIN_D)
    # mouth / chin
    d.line(_pts([(hx + 34, hy + 52), (hx + 58, hy + 50)]), fill=(122, 58, 48, 255), width=_p(5))
    if female:
        dot(d, hx + 6, hy + 64, 6, m['accent'])
    d.ellipse((_p(292), _p(168), _p(304), _p(178)), fill=(80, 36, 30, 130))


def survivor(path, key, style, female=False):
    m = MAT[key]
    img = canvas()
    d = ImageDraw.Draw(img)

    legs(d, key, m['legs'], m['legs_d'])
    mark('hair')
    if style == 'ponytail':
        # tail sits behind the body: only the tip shows past the jacket
        limb(d, [(250, 280), (196, 318), (150, 356)], 38, m['hat'], m['hat_d'], ow=8)
        limb(d, [(238, 292), (190, 330), (156, 364)], 24, m['hat_d'], None, ow=6)
    mark('body')
    rrect(d, 128, 200, 216, 312, 24, m['dark'], w=10)
    d.line(_pts([(148, 224), (148, 290)]), fill=(255, 255, 255, 22), width=_p(8))

    # shoulder yoke, wide across the facing axis
    slim = key == 'woman'
    top, bot = (168, 344) if slim else (158, 362)
    rrect(d, 160 if slim else 156, top, 314 if slim else 316, bot, 46, m['main'], w=13)
    if key == 'soldier':
        # shoulder pads: flat wide bar in the silhouette
        rrect(d, 176, 146, 292, 188, 16, m['lite'], w=10)
        rrect(d, 176, 332, 292, 374, 16, m['lite'], w=10)
    if key == 'blue':
        # hood bunched behind the head
        ell(d, 292, 212, 62, 70, m['dark'], ink=INK, w=9)
        ell(d, 296, 212, 40, 46, m['main'], ink=None)
    d.chord((_p(180), _p(172), _p(306), _p(348)), 96, 264, fill=None, outline=m['lite'],
            width=_p(7))
    # No collar ring: the smaller head and wider yoke share one silhouette.

    if key == 'blue':
        dot(d, 300, 150, 12, m['accent'])
    head_survivor(d, m, style, female)

    # forearms + hands under the weapon
    mark('arms')
    limb(d, [(316, 344), (340, 318)], 30, m['main'], m['dark'])
    limb(d, [(370, 352), (396, 322)], 28, m['main'], m['dark'])
    rifle(d, 280, 306, key)
    mark('hands')
    ell(d, 352, 320, 21, 19, (42, 47, 57, 255), w=6)
    dot(d, 347, 314, 5, (255, 255, 255, 70))
    ell(d, 404, 312, 19, 17, (42, 47, 57, 255), w=6)

    out = save(img, path, S)
    check(out, 220.5, f'{key} character')
    return out


def rifle(d, x, y, key):
    """Assault rifle / SMG, muzzle to +X, seen from above."""
    mark('weapon')
    small = key == 'woman'
    main = (58, 64, 74, 255)
    # receiver
    rrect(d, x + 6, y - 14, x + 96, y + 16, 7, main, ink=INK_COOL, w=8)
    rrect(d, x + 18, y - 18, x + 74, y - 8, 4, METAL_H, ink=INK_COOL, w=5)
    # handguard
    rrect(d, x + 92, y - 11, x + (128 if small else 142), y + 13, 6,
         WOOD if not small else (52, 58, 68, 255), ink=INK_COOL, w=8)
    # barrel + muzzle
    rrect(d, x + (124 if small else 138), y - 6, x + (158 if small else 182), y + 4, 3,
         METAL_D, ink=INK_COOL, w=7)
    rrect(d, x + (150 if small else 174), y - 10, x + (160 if small else 184), y + 8, 3,
         (38, 44, 52, 255), ink=INK_COOL, w=6)
    # front sight
    rrect(d, x + (132 if small else 150), y - 18, x + (142 if small else 160), y - 2, 3,
         METAL_D, ink=INK_COOL, w=5)
    # magazine
    poly(d, [(x + 34, y + 14), (x + 66, y + 14), (x + 60, y + 56), (x + 30, y + 50)],
         (52, 58, 68, 255), w=8)
    d.line(_pts([(x + 44, y + 22), (x + 42, y + 46)]), fill=(120, 132, 148, 255),
           width=_p(5))
    # pistol grip
    poly(d, [(x + 2, y + 12), (x + 28, y + 12), (x + 22, y + 44), (x - 6, y + 38)],
         GRIP, w=7)
    # stock hint under the body
    rrect(d, x - 26, y - 8, x + 8, y + 10, 5, GRIP, ink=INK_COOL, w=7)


def check(img, radius, label=''):
    a = img.getchannel('A')
    bbox = a.getbbox()
    assert bbox, f'{label}: empty sprite'
    size = img.width
    c = size / 2
    px = a.load()
    worst = 0.0
    for y in range(size):
        for x in range(size):
            if px[x, y] > 8:
                r = math.hypot(x - c, y - c)
                if r > worst:
                    worst = r
    edge = ([px[x, 0] for x in range(size)] + [px[x, size - 1] for x in range(size)] +
            [px[0, y] for y in range(size)] + [px[size - 1, y] for y in range(size)])
    transparent = a.getextrema()[0] == 0
    ok = worst <= radius and max(edge) == 0 and transparent
    print(f'{"OK " if ok else "BAD"} {label:24s} bbox={bbox} radius={worst:5.1f}/{radius}')
    assert ok, f'{label}: radius {worst} / edge {max(edge)}'
    return worst


# --------------------------------------------------------------- enemies ---
# Contour codes: each archetype owns one shape idea that survives at 47 px.
#   normal   one arm thrown forward, the other folded back  (asymmetric L)
#   runner   both arms straight forward, narrow body         (Y fork)
#   armored  flat shoulder bar + slab shield                 (rectangle)
#   brute    two shoulder balls, tiny head                   (pear)
#   spitter  belly wider than shoulders, in front            (circle)
#   screamer hair fan at the back, hands at the mouth        (comet)
#   boss     bone spikes around the back                     (saw)
ENEMY_KIT = {
    'normal': dict(torso=(226, 256, 96, 92), head=(330, 248, 68),
                   arms=[((252, 190), (314, 158), (382, 160), 32),
                         ((252, 324), (344, 332), (392, 302), 34)],
                   legs=1.0, head_gear=None),
    'runner': dict(torso=(228, 256, 88, 84), head=(326, 250, 56),
                   arms=[((248, 200), (334, 202), (404, 214), 28),
                         ((248, 312), (334, 310), (404, 300), 28)],
                   legs=1.06, head_gear=None),
    'armored': dict(torso=(232, 256, 100, 96), head=(330, 250, 58),
                    arms=[((262, 196), (330, 208), (386, 228), 34)],
                    legs=0.96, head_gear='helmet'),
    'brute': dict(torso=(250, 256, 108, 118), head=(344, 256, 46),
                  arms=[((244, 200), (326, 194), (382, 206), 50),
                        ((244, 312), (326, 318), (382, 306), 50)],
                  legs=1.0, head_gear=None),
    'spitter': dict(torso=(212, 256, 76, 76), head=(352, 250, 54),
                    arms=[((240, 208), (306, 196), (368, 206), 26),
                          ((240, 304), (306, 316), (368, 306), 26)],
                    legs=0.94, head_gear=None),
    'screamer': dict(torso=(222, 256, 92, 90), head=(326, 250, 62),
                     arms=[((248, 194), (296, 168), (336, 214), 28),
                           ((248, 318), (296, 344), (336, 298), 28)],
                     legs=1.0, head_gear=None),
    'boss': dict(torso=(238, 256, 114, 120), head=(344, 256, 58),
                 arms=[((250, 200), (326, 192), (386, 206), 46),
                       ((250, 312), (326, 320), (386, 306), 46)],
                 legs=1.02, head_gear=None),
}


def zombie(path, key):
    e = ENEMY[key]
    kit = ENEMY_KIT[key]
    skin, shade = e['skin'], e['dark']
    tx, ty, trx, try_ = kit['torso']
    img = canvas()
    d = ImageDraw.Draw(img)

    legs(d, key, shade, e['cloth_d'], spread=kit['legs'],
         thick=1.4 if key == 'brute' else 1.0)

    mark('body')
    if key == 'boss':
        for ang, ln in ((144, 58), (160, 70), (178, 74), (196, 70), (214, 58)):
            a = math.radians(ang)
            bx, by = tx + math.cos(a) * (trx - 6), ty + math.sin(a) * (try_ - 6)
            tipx = tx + math.cos(a) * (trx + ln)
            tipy = ty + math.sin(a) * (try_ + ln)
            nx, ny = -math.sin(a), math.cos(a)
            tri(d, (bx + nx * 19, by + ny * 19), (tipx, tipy),
                (bx - nx * 19, by - ny * 19), BONE, w=7)

    if key == 'spitter':
        # belly is the front contour: it sticks out past the head
        cel(d, 276, 256, 104, 100, (172, 208, 88, 255), (118, 156, 50, 255),
            (196, 226, 116, 255), w=13)
        for sx, sy, sr in ((258, 214, 15), (290, 292, 17), (296, 220, 10)):
            dot(d, sx, sy, sr, (112, 148, 48, 255))
    cel(d, tx, ty, trx, try_, skin, shade, e['skin'], w=14)

    # torn shirt / armour on the back half
    poly(d, [(tx - trx + 18, ty - try_ * 0.7), (tx + trx - 30, ty - try_ * 0.8),
             (tx + trx - 48, ty - try_ * 0.1), (tx - trx + 10, ty - try_ * 0.15)],
         e['cloth'], w=7)
    poly(d, [(tx - trx + 24, ty + try_ * 0.35), (tx + trx - 34, ty + try_ * 0.42),
             (tx + trx - 56, ty + try_ * 0.9), (tx - trx + 16, ty + try_ * 0.82)],
         e['cloth_d'], w=7)

    if key == 'armored':
        rrect(d, tx - 62, ty - 116, tx + 60, ty - 74, 12, (124, 140, 154, 255), w=9)
        rrect(d, tx - 62, ty + 74, tx + 60, ty + 116, 12, (124, 140, 154, 255), w=9)
        # slab shield on the near side, the rectangle in the silhouette
        poly(d, [(318, 292), (404, 312), (396, 386), (310, 366)], (86, 100, 114, 255), w=11)
        poly(d, [(330, 306), (390, 320), (382, 372), (322, 358)], (130, 148, 162, 255), w=7)
        d.line(_pts([(352, 322), (352, 364)]), fill=(52, 62, 72, 255), width=_p(8))

    if key == 'brute':
        cel(d, tx - 34, ty - 92, 58, 54, skin, shade, e['cloth'], w=11)
        cel(d, tx - 34, ty + 92, 58, 54, skin, shade, e['cloth'], w=11)
    if key == 'boss':
        cel(d, tx - 4, ty - 86, 54, 48, e['cloth'], e['cloth_d'], shade, w=10)
        cel(d, tx - 4, ty + 86, 54, 48, e['cloth'], e['cloth_d'], shade, w=10)

    # arms
    mark('arms')
    for (sx, sy), (ex, ey), (hx, hy), aw in kit['arms']:
        if key == 'armored' and sy > ty:
            continue
        limb(d, [(sx, sy), (ex, ey), (hx, hy)], aw, skin, shade)
        claw(d, hx, hy, skin, shade, inward=(key == 'screamer'),
             scale=1.3 if key in ('brute', 'boss') else 1.0)

    # head
    mark('head')
    hx, hy, hr = kit['head']
    if key == 'screamer':
        for i in range(7):
            a = math.radians(128 + i * 17)
            x1 = hx + math.cos(a) * (hr - 14)
            y1 = hy + math.sin(a) * (hr - 14)
            x2 = hx + math.cos(a) * (hr + 88 + (i % 3) * 14)
            y2 = hy + math.sin(a) * (hr + 88 + (i % 3) * 14)
            limb(d, [(x1, y1), (x2, y2)], 18, (44, 33, 43, 255), (28, 21, 30, 255), ow=6)
    cel(d, hx, hy, hr, hr, skin, shade, e['skin'], w=12)
    # snout, pushed +X: facing cue at every rotation
    poly(d, [(hx + 16, hy - 30), (hx + 52, hy - 18), (hx + 50, hy + 20),
             (hx + 14, hy + 30)], shade, w=6)
    if key == 'spitter':
        d.ellipse((_p(hx + 22), _p(hy - 6), _p(hx + 48), _p(hy + 22)),
                  fill=(48, 22, 14, 255), outline=INK, width=_p(5))
        dot(d, hx + 34, hy + 10, 6, (186, 226, 70, 255))
    elif key == 'screamer':
        d.ellipse((_p(hx + 18), _p(hy - 20), _p(hx + 54), _p(hy + 22)),
                  fill=(44, 16, 22, 255), outline=INK, width=_p(6))
        for i in range(3):
            d.rectangle((_p(hx + 26 + i * 9), _p(hy - 14), _p(hx + 30 + i * 9), _p(hy - 2)),
                        fill=TEETH)
    else:
        d.line(_pts([(hx + 24, hy + 12), (hx + 48, hy + 10)]), fill=(38, 14, 16, 255),
               width=_p(6))
        teeth(d, hx + 28, hy + 12, 7)
    # eyes: one glowing pair on the rim
    for sign in (-1, 1):
        dot(d, hx + 22, hy + sign * 24, 11, (232, 56, 48, 255))
        d.ellipse((_p(hx + 11), _p(hy + sign * 24 - 11), _p(hx + 33), _p(hy + sign * 24 + 11)),
                  outline=INK, width=_p(4))
        dot(d, hx + 19, hy + sign * 24 - 3, 3, (255, 246, 218, 255))
    d.line(_pts([(hx - 8, hy - hr + 12), (hx + 30, hy - hr + 20)]), fill=INK, width=_p(6))

    if kit['head_gear'] == 'helmet':
        d.chord((_p(hx - hr - 6), _p(hy - hr - 8), _p(hx + hr + 2), _p(hy + hr + 2)),
                92, 348, fill=(94, 108, 122, 255), outline=INK, width=_p(11))
        poly(d, [(hx + 34, hy - 56), (hx + 56, hy - 44), (hx + 58, hy + 44),
                 (hx + 34, hy + 56)], (66, 78, 90, 255), w=7)
        rrect(d, hx + 20, hy + 40, hx + 52, hy + 54, 5, (44, 54, 64, 255), ink=INK, w=5)

    mark('details')
    if key == 'normal':
        d.line(_pts([(tx - 20, ty - 24), (tx + 14, ty - 16), (tx + 2, ty + 16)]),
               fill=(92, 106, 78, 255), width=_p(6))
    if key == 'runner':
        tri(d, (170, 300), (100, 330), (134, 262), e['cloth'], w=7)
        d.line(_pts([(176, 288), (208, 296)]), fill=BLOOD, width=_p(7))
    if key == 'boss':
        tri(d, (hx - 10, hy - hr + 6), (hx + 22, hy - hr - 26), (hx + 30, hy - hr + 14),
            BONE, w=7)
        tri(d, (hx - 10, hy + hr - 6), (hx + 22, hy + hr + 26), (hx + 30, hy + hr - 14),
            BONE, w=7)

    out = save(img, path, S)
    check(out, 219.5, f"{key} enemy")
    return out


def claw(d, x, y, skin, shade, scale=1.0, inward=False):
    """Three bone claws pointing +X (or -X when inward)."""
    r = 21 * scale
    ell(d, x, y, r, r, skin, ink=INK, w=7)
    direction = -1 if inward else 1
    for i in range(3):
        yy = y - 14 * scale + i * 14 * scale
        tri(d, (x + direction * 12 * scale, yy - 7 * scale),
            (x + direction * 44 * scale, yy + (0 if i != 1 else 5)), 
            (x + direction * 12 * scale, yy + 7 * scale), BONE, w=5)


def teeth(d, x, y, n):
    for i in range(3):
        tri(d, (x + i * n, y - 4), (x + i * n + n // 2, y + 7), (x + i * n + n, y - 4),
            TEETH, w=3)


# --------------------------------------------------------------- weapons ---
def weapon_base():
    img = canvas(W, W)
    return img, ImageDraw.Draw(img)


def finish_weapon(img, path, name):
    out = save(img, path, W)
    check(out, 123, f'weapon {name}')
    return out


def weapon_pistol(d):
    mark('body')
    rrect(d, 54, 104, 198, 140, 8, (72, 80, 90, 255), ink=INK_COOL, w=8)
    rrect(d, 64, 96, 184, 112, 5, METAL_H, ink=INK_COOL, w=6)
    mark('barrel')
    rrect(d, 190, 110, 224, 134, 4, METAL_D, ink=INK_COOL, w=7)
    mark('grip')
    poly(d, [(84, 136), (148, 136), (136, 204), (84, 204)], GRIP, w=8)
    d.line(_pts([(94, 150), (92, 192)]), fill=(90, 100, 112, 255), width=_p(6))
    d.arc((_p(102), _p(132), _p(148), _p(170)), 10, 160, fill=INK_COOL, width=_p(6))
    mark('sight')
    rrect(d, 76, 104, 94, 140, 4, (52, 58, 68, 255), ink=INK_COOL, w=5)
    rrect(d, 196, 100, 204, 110, 2, METAL_H, ink=INK_COOL, w=4)


def weapon_ak47(d):
    mark('stock')
    rrect(d, 16, 112, 76, 148, 8, WOOD, ink=INK_COOL, w=8)
    mark('body')
    rrect(d, 64, 104, 172, 146, 7, (62, 70, 80, 255), ink=INK_COOL, w=8)
    rrect(d, 94, 100, 144, 112, 4, METAL_H, ink=INK_COOL, w=5)
    rrect(d, 154, 106, 208, 142, 6, WOOD, ink=INK_COOL, w=8)
    mark('barrel')
    rrect(d, 202, 116, 242, 130, 4, METAL_D, ink=INK_COOL, w=7)
    rrect(d, 218, 104, 228, 120, 3, METAL_D, ink=INK_COOL, w=5)
    mark('magazine')
    poly(d, [(110, 144), (154, 144), (148, 200), (118, 208)],
         (54, 60, 70, 255), w=8)
    d.line(_pts([(124, 156), (122, 192)]), fill=(118, 130, 146, 255), width=_p(5))
    mark('grip')
    poly(d, [(72, 144), (102, 144), (92, 184), (64, 178)], GRIP, w=7)
    d.arc((_p(98), _p(158), _p(132), _p(190)), 10, 160, fill=INK_COOL, width=_p(5))
    mark('sight')
    rrect(d, 58, 100, 72, 110, 2, METAL_D, ink=INK_COOL, w=4)


def weapon_awm(d):
    mark('stock')
    rrect(d, 14, 118, 90, 158, 8, (58, 74, 62, 255), ink=INK_COOL, w=8)
    poly(d, [(58, 118), (84, 158), (72, 190), (50, 182)], (48, 62, 52, 255), w=7)
    mark('body')
    rrect(d, 82, 112, 184, 152, 7, (64, 80, 68, 255), ink=INK_COOL, w=8)
    mark('barrel')
    rrect(d, 180, 122, 246, 138, 4, METAL_D, ink=INK_COOL, w=7)
    mark('sight')
    rrect(d, 94, 76, 174, 106, 12, (44, 50, 58, 255), ink=INK_COOL, w=8)
    rrect(d, 122, 104, 144, 118, 3, METAL_D, ink=INK_COOL, w=4)
    rrect(d, 102, 80, 166, 92, 5, METAL_H, ink=None)
    rrect(d, 90, 84, 104, 110, 4, METAL_D, ink=INK_COOL, w=5)
    rrect(d, 166, 82, 184, 108, 4, METAL_D, ink=INK_COOL, w=5)
    mark('magazine')
    rrect(d, 122, 148, 144, 166, 4, METAL_D, ink=INK_COOL, w=5)
    mark('grip')
    poly(d, [(144, 156), (168, 168), (164, 178), (142, 170)], GRIP, w=5)
    rrect(d, 58, 144, 80, 158, 3, GRIP, ink=INK_COOL, w=5)


def weapon_minigun(d):
    mark('body')
    rrect(d, 112, 100, 244, 156, 12, METAL, ink=INK_COOL, w=9)
    mark('barrel')
    for i in range(4):
        y = 106 + i * 12
        d.rectangle((_p(110), _p(y), _p(238), _p(y + 6)), fill=(44, 50, 58, 255))
        d.rectangle((_p(110), _p(y), _p(238), _p(y + 2)), fill=METAL_H)
    rrect(d, 230, 96, 246, 160, 7, (58, 66, 76, 255), ink=INK_COOL, w=7)
    mark('stock')
    rrect(d, 44, 88, 126, 168, 18, (74, 84, 96, 255), ink=INK_COOL, w=9)
    ell(d, 90, 128, 30, 30, (98, 110, 124, 255), ink=INK_COOL, w=7)
    ell(d, 90, 128, 11, 11, (48, 54, 62, 255), ink=INK_COOL, w=4)
    mark('grip')
    rrect(d, 38, 150, 74, 178, 6, GRIP, ink=INK_COOL, w=6)
    rrect(d, 82, 162, 118, 182, 5, (52, 58, 68, 255), ink=INK_COOL, w=5)
    mark('sight')
    rrect(d, 150, 84, 198, 100, 5, (52, 58, 68, 255), ink=INK_COOL, w=5)


def weapon_mp40(d):
    mark('body')
    rrect(d, 68, 112, 188, 148, 14, (72, 80, 90, 255), ink=INK_COOL, w=8)
    rrect(d, 116, 104, 172, 118, 5, METAL_H, ink=INK_COOL, w=5)
    mark('barrel')
    rrect(d, 184, 122, 224, 138, 4, METAL_D, ink=INK_COOL, w=7)
    mark('magazine')
    rrect(d, 120, 144, 158, 202, 5, (54, 60, 70, 255), ink=INK_COOL, w=8)
    d.line(_pts([(130, 156), (130, 192)]), fill=(118, 130, 146, 255), width=_p(5))
    mark('grip')
    poly(d, [(76, 144), (110, 144), (102, 180), (70, 174)], GRIP, w=7)
    mark('stock')
    d.line(_pts([(72, 118), (26, 132), (28, 156), (68, 144)]), fill=(50, 56, 66, 255),
           width=_p(8), joint='curve')
    d.line(_pts([(72, 118), (26, 132), (28, 156), (68, 144)]), fill=(96, 106, 120, 255),
           width=_p(3), joint='curve')
    mark('sight')
    rrect(d, 140, 100, 154, 112, 3, METAL_D, ink=INK_COOL, w=4)


def weapon_mp5(d):
    mark('body')
    rrect(d, 60, 110, 174, 146, 12, (76, 84, 94, 255), ink=INK_COOL, w=8)
    rrect(d, 168, 118, 206, 138, 5, (58, 66, 76, 255), ink=INK_COOL, w=7)
    mark('barrel')
    rrect(d, 198, 122, 224, 134, 3, METAL_D, ink=INK_COOL, w=6)
    mark('magazine')
    poly(d, [(110, 142), (148, 142), (156, 188), (124, 196)],
         (54, 60, 70, 255), w=8)
    d.line(_pts([(122, 154), (128, 182)]), fill=(118, 130, 146, 255), width=_p(5))
    mark('grip')
    poly(d, [(72, 142), (104, 142), (96, 178), (66, 172)], GRIP, w=7)
    mark('stock')
    rrect(d, 28, 110, 68, 122, 4, (52, 58, 68, 255), ink=INK_COOL, w=6)
    rrect(d, 28, 130, 68, 142, 4, (52, 58, 68, 255), ink=INK_COOL, w=6)
    mark('sight')
    rrect(d, 136, 100, 156, 112, 3, (52, 58, 68, 255), ink=INK_COOL, w=4)


def weapon_rpg7(d):
    mark('body')
    rrect(d, 34, 106, 212, 154, 26, (94, 106, 80, 255), ink=INK_COOL, w=9)
    rrect(d, 44, 114, 196, 130, 9, (122, 136, 102, 255), ink=None)
    poly(d, [(208, 92), (246, 128), (208, 166)], (158, 68, 56, 255), w=8)
    poly(d, [(212, 116), (234, 128), (212, 142)], (198, 98, 78, 255), w=4)
    rrect(d, 202, 100, 220, 160, 8, (66, 74, 58, 255), ink=INK_COOL, w=7)
    mark('stock')
    poly(d, [(40, 96), (18, 130), (40, 164)], (66, 74, 58, 255), w=8)
    mark('grip')
    rrect(d, 94, 148, 120, 198, 6, GRIP, ink=INK_COOL, w=6)
    rrect(d, 136, 148, 156, 182, 5, (54, 62, 48, 255), ink=INK_COOL, w=5)
    mark('sight')
    rrect(d, 168, 88, 194, 108, 5, (48, 54, 62, 255), ink=INK_COOL, w=5)
    mark('details')
    for i in range(3):
        d.line(_pts([(68 + i * 34, 110), (68 + i * 34, 150)]), fill=(60, 68, 52, 255),
               width=_p(5))


def weapon_shotgun(d):
    mark('stock')
    rrect(d, 20, 110, 94, 154, 8, WOOD, ink=INK_COOL, w=8)
    mark('grip')
    poly(d, [(68, 110), (94, 154), (84, 182), (58, 172)], (52, 58, 68, 255), w=7)
    mark('barrel')
    rrect(d, 90, 108, 194, 128, 12, METAL, ink=INK_COOL, w=8)
    rrect(d, 90, 132, 194, 152, 12, METAL_D, ink=INK_COOL, w=8)
    rrect(d, 188, 112, 244, 126, 4, (52, 58, 68, 255), ink=INK_COOL, w=7)
    rrect(d, 188, 134, 244, 148, 4, (52, 58, 68, 255), ink=INK_COOL, w=7)
    mark('body')
    rrect(d, 126, 102, 176, 158, 10, (126, 90, 54, 255), ink=INK_COOL, w=8)
    for i in range(3):
        d.line(_pts([(134 + i * 14, 110), (134 + i * 14, 150)]), fill=(90, 62, 36, 255),
               width=_p(5))
    mark('details')
    rrect(d, 146, 156, 166, 166, 3, (52, 58, 68, 255), ink=INK_COOL, w=4)
    d.arc((_p(98), _p(148), _p(138), _p(178)), 200, 350, fill=INK_COOL, width=_p(5))


WEAPONS = {
    'pistol': weapon_pistol, 'ak47': weapon_ak47, 'awm': weapon_awm,
    'minigun': weapon_minigun, 'mp40': weapon_mp40, 'mp5': weapon_mp5,
    'rpg7': weapon_rpg7, 'shotgun': weapon_shotgun,
}


def make_weapon(name):
    img, d = weapon_base()
    mark('body')
    WEAPONS[name](d)
    return finish_weapon(img, os.path.join(WEAPON_OUT, f'weapon_{name}.png'), name)


# ----------------------------------------------------------------- sheets ---
def silhouette(img, px):
    a = img.getchannel('A').resize((px, px), Image.Resampling.LANCZOS)
    out = Image.new('RGBA', (px, px), (0, 0, 0, 0))
    ink = Image.new('RGBA', (px, px), (10, 13, 12, 255))
    out.paste(ink, (0, 0), a.point(lambda v: 255 if v > 90 else 0))
    return out


def sheet(items, path, cols, cell, title=''):
    rows = math.ceil(len(items) / cols)
    top = 46
    sh = Image.new('RGBA', (cols * cell, rows * cell + top), (6, 44, 26, 255))
    d = ImageDraw.Draw(sh)
    if title:
        d.text((18, 16), title, fill=(226, 238, 228, 255))
    for i, (label, im) in enumerate(items):
        x = (i % cols) * cell
        y = top + (i // cols) * cell
        sh.alpha_composite(im, (x + (cell - im.width) // 2, y + 10))
        d.text((x + 14, y + cell - 30), label.upper(), fill=(200, 220, 206, 235))
    sh.convert('RGB').save(path)
    return sh


def rotation_sheet(imgs, path, sizes=(88, 56, 47)):
    cell = max(sizes) + 56
    block_h = cell * len(imgs)
    sh = Image.new('RGBA', (cell * 4, (block_h + 34) * len(sizes) + 8), (6, 44, 26, 255))
    d = ImageDraw.Draw(sh)
    y = 10
    for s in sizes:
        d.text((16, y + 4), f'{s} PX', fill=(210, 228, 214, 235))
        y += 30
        for r, im in enumerate(imgs):
            for c, ang in enumerate((0, 90, 180, 270)):
                small = im.resize((s, s), Image.Resampling.LANCZOS).rotate(
                    -ang, resample=Image.Resampling.BICUBIC)
                x = c * cell + (cell - s) // 2
                yy = y + r * cell
                shadow = Image.new('RGBA', (s, s), (0, 0, 0, 255))
                sh.paste(shadow, (x + 3, yy + 6),
                         small.getchannel('A').point(lambda v: int(v * 0.4)))
                sh.alpha_composite(small, (x, yy))
        y += block_h + 4
    sh.convert('RGB').save(path)
    return sh


def palette_sheet(path):
    groups = [
        ('INK', [(INK, '#0D0B0A', 'outline'), (INK_COOL, '#0B0F13', 'metal line'),
                 (BONE, '#E6D6B8', 'claw/spike'), (BLOOD, '#6E1A1C', 'blood'),
                 ((6, 44, 26, 255), '#062C1A', 'floor')]),
        ('SKIN', [(SKIN, '#E8B486', 'base'), (SKIN_D, '#C28A60', 'shade'),
                  (SKIN_H, '#F7D4B0', 'highlight')]),
        ('SURVIVORS', [(MAT[k]['main'], '#%02X%02X%02X' % MAT[k]['main'][:3], k) for k in MAT]),
        ('ENEMIES', [(ENEMY[k]['skin'], '#%02X%02X%02X' % ENEMY[k]['skin'][:3], k) for k in ENEMY]),
        ('GEAR', [(METAL, '#6E7A86', 'metal'), (METAL_D, '#46505C', 'metal shade'),
                  (METAL_H, '#ACB8C4', 'metal light'), (GRIP, '#242931', 'grip'),
                  (WOOD, '#AC6E3C', 'wood')]),
    ]
    cw, ch = 172, 118
    cols = max(len(g[1]) for g in groups)
    sh = Image.new('RGBA', (cols * cw + 140, len(groups) * ch + 26), (10, 14, 18, 255))
    d = ImageDraw.Draw(sh)
    for r, (name, sw) in enumerate(groups):
        d.text((18, 26 + r * ch + 26), name, fill=(240, 244, 248, 255))
        for c, (rgba, hx, note) in enumerate(sw):
            x = 140 + c * cw
            y = 16 + r * ch
            d.rounded_rectangle((x, y, x + cw - 16, y + 62), radius=8, fill=rgba)
            d.text((x + 2, y + 68), hx, fill=(200, 210, 222, 255))
            d.text((x + 2, y + 82), note, fill=(130, 144, 158, 255))
    sh.convert('RGB').save(path)
    return sh


# ------------------------------------------------------------------- main ---
def legacy_main():
    """Old flat-output run, kept for the sheet code below. Not the entry point."""
    os.makedirs(CHAR_OUT, exist_ok=True)
    os.makedirs(WEAPON_OUT, exist_ok=True)
    os.makedirs(SHEETS, exist_ok=True)

    survivors = {
        'player_survivor': survivor(os.path.join(SAMPLES, 'player_survivor.png'),
                                    'survivor', 'cap'),
        'player_soldier': survivor(os.path.join(SAMPLES, 'player_soldier.png'),
                                   'soldier', 'helmet'),
        'player_woman': survivor(os.path.join(SAMPLES, 'player_woman.png'),
                                 'woman', 'ponytail', female=True),
        'player_blue': survivor(os.path.join(SAMPLES, 'player_blue.png'),
                                'blue', 'beanie'),
    }
    enemies = {f'zombie_{k}': zombie(os.path.join(SAMPLES, f'zombie_{k}.png'), k)
               for k in ENEMY}
    weapons = {f'weapon_{k}': make_weapon(k) for k in WEAPONS}

    hero = [survivors['player_survivor'], enemies['zombie_brute']]

    colour = [(k.split('_', 1)[1], im.resize((128, 128)))
              for k, im in {**survivors, **enemies}.items()]
    sheet(colour, os.path.join(SHEETS, 'roster-colour.png'), cols=6, cell=170,
          title='GALTA ARCADE / 11 ARCHETYPES / 128 PX ON #062C1A')

    sil = [(k.split('_', 1)[1], silhouette(im, 96))
           for k, im in {**survivors, **enemies}.items()]
    sheet(sil, os.path.join(SHEETS, 'roster-silhouette.png'), cols=6, cell=140,
          title='SILHOUETTE TEST / NO COLOUR')

    rotation_sheet(hero, os.path.join(SHEETS, 'rotation-proof.png'))

    # every archetype at in-game size, four aim angles
    order = list(survivors.items()) + list(enemies.items())
    cell = 96
    grid = Image.new('RGBA', (4 * cell + 220, len(order) * cell + 60), (6, 44, 26, 255))
    gd = ImageDraw.Draw(grid)
    gd.text((18, 16), 'AIM ROTATION / 56 PX / 0-90-180-270', fill=(226, 238, 228, 255))
    for i, ang in enumerate((0, 90, 180, 270)):
        gd.text((220 + i * cell + 12, 40), f'{ang}', fill=(150, 176, 158, 255))
    for r, (name, im) in enumerate(order):
        y = 60 + r * cell
        gd.text((18, y + 34), name.split('_', 1)[-1].upper(), fill=(200, 220, 206, 235))
        for c, ang in enumerate((0, 90, 180, 270)):
            small = im.resize((56, 56), Image.Resampling.LANCZOS).rotate(
                -ang, resample=Image.Resampling.BICUBIC)
            x = 220 + c * cell + 20
            sh = Image.new('RGBA', (56, 56), (0, 0, 0, 255))
            grid.paste(sh, (x + 3, y + 20 + 5),
                       small.getchannel('A').point(lambda v: int(v * 0.4)))
            grid.alpha_composite(small, (x, y + 20))
    grid.convert('RGB').save(os.path.join(SHEETS, 'rotation-all.png'))

    wsheet = Image.new('RGBA', (4 * 300, 2 * 230), (6, 44, 26, 255))
    wd = ImageDraw.Draw(wsheet)
    for i, (k, im) in enumerate(weapons.items()):
        x = (i % 4) * 300
        y = (i // 4) * 230
        wsheet.alpha_composite(im.resize((256, 256)), (x + 18, y))
        small = im.resize((34, 34), Image.Resampling.LANCZOS)
        wsheet.alpha_composite(small, (x + 244, y + 42))
        wd.text((x + 20, y + 196), k.replace('weapon_', '').upper(),
                fill=(206, 222, 210, 235))
    wsheet.convert('RGB').save(os.path.join(SHEETS, 'weapons-sheet.png'))

    palette_sheet(os.path.join(SHEETS, 'palette.png'))

    frames = {}
    for name in WEAPONS:
        path = os.path.join(WEAPON_OUT, f'weapon_{name}.png')
        bbox = Image.open(path).getchannel('A').getbbox()
        frames[name] = [bbox[0], bbox[1], bbox[2] - bbox[0], bbox[3] - bbox[1]] if bbox else [0, 0, W, W]
    with open(os.path.join(ROOT, 'assets', 'data', 'weapon_frames.json'), 'w') as f:
        json.dump(frames, f, indent=2)
        f.write('\n')
    print('done')


def main():
    """Write the handoff sprite tree, not the old flat folders."""
    from export_sprites import main as export_main
    export_main()


if __name__ == '__main__':
    main()


# --------------------------------------------------------------- one-pager ---
def style_card_png(path):
    from PIL import ImageFont
    reg = '/usr/share/fonts/dejavu-sans-fonts/DejaVuSans.ttf'
    bold = '/usr/share/fonts/dejavu-sans-fonts/DejaVuSans-Bold.ttf'
    F = lambda p, s: ImageFont.truetype(p, s)
    Wd, Ht = 1680, 1330
    sh = Image.new('RGB', (Wd, Ht), (10, 14, 18))
    d = ImageDraw.Draw(sh)

    def text(x, y, s, size=20, fill=(216, 228, 236), b=False):
        d.text((x, y), s, font=F(bold if b else reg, size), fill=fill)

    text(48, 40, 'GALTA ARCADE', 42, (242, 246, 250), True)
    text(48, 96, 'Top-down chibi asset language for Left 4 Galta', 22, (150, 166, 178))
    text(1330, 44, 'v1 / 2026-12-08', 18, (120, 136, 148))
    d.line((48, 136, Wd - 48, 136), fill=(40, 52, 62), width=2)

    # hero trio
    trio = [os.path.join(CHAR_OUT, 'player_survivor.png'), os.path.join(CHAR_OUT, 'zombie_brute.png'), os.path.join(WEAPON_OUT, 'weapon_ak47.png')]
    x = 48
    for i, f in enumerate(trio):
        im = Image.open(f).convert('RGBA')
        s = 300 if i < 2 else 260
        im = im.resize((s, s), Image.Resampling.LANCZOS)
        sh.paste(im, (x, 168), im)
        text(x, 168 + s + 6, f.replace('.png', '').replace('_', ' ').upper(), 18,
             (150, 170, 158))
        x += s + 34

    # palette strip
    text(48, 880, 'PALETTE', 20, (242, 246, 250), True)
    sw = [(INK, '0D0B0A ink'), (INK_COOL, '0B0F13 gear line'), (BONE, 'E6D6B8 bone'),
          (BLOOD, '6E1A1C blood'), (SKIN, 'E8B486 skin'), (SKIN_D, 'C28A60 skin shade'),
          (SKIN_H, 'F7D4B0 skin light')]
    x = 48
    for c, lab in sw:
        d.rounded_rectangle((x, 920, x + 170, 980), radius=8, fill=c,
                            outline=(58, 70, 80), width=1)
        text(x, 988, '#' + lab.split()[0], 17, (170, 186, 196))
        text(x, 1010, ' '.join(lab.split()[1:]), 15, (110, 126, 138))
        x += 186

    sw2 = [(MAT['survivor']['main'], 'B27040 survivor'), (MAT['soldier']['main'], '70804E soldier'),
           (MAT['woman']['main'], 'C44660 woman'), (MAT['blue']['main'], '4074BA blue'),
           (ENEMY['normal']['skin'], '98AE82 normal'), (ENEMY['runner']['skin'], 'C8B47C runner'),
           (ENEMY['armored']['skin'], '96A6A0 armored')]
    x = 48
    for c, lab in sw2:
        d.rounded_rectangle((x, 1046, x + 170, 1106), radius=8, fill=c,
                            outline=(58, 70, 80), width=1)
        text(x, 1114, '#' + lab.split()[0], 17, (170, 186, 196))
        text(x, 1136, ' '.join(lab.split()[1:]), 15, (110, 126, 138))
        x += 186
    sw3 = [(ENEMY['brute']['skin'], 'B2825C brute'), (ENEMY['spitter']['skin'], '9ABE50 spitter'),
           (ENEMY['screamer']['skin'], 'D8C8C6 screamer'), (ENEMY['boss']['skin'], 'A24036 boss'),
           (METAL, '6E7A86 metal'), (METAL_H, 'ACB8C4 metal light'), (WOOD, 'AC6E3C wood')]
    x = 48
    for c, lab in sw3:
        d.rounded_rectangle((x, 1178, x + 170, 1238), radius=8, fill=c,
                            outline=(58, 70, 80), width=1)
        text(x, 1246, '#' + lab.split()[0], 17, (170, 186, 196))
        text(x, 1268, ' '.join(lab.split()[1:]), 15, (110, 126, 138))
        x += 186

    # rules column
    rules = [
        ('LINE', '14 px ink on 512 (1.3 px at 47).'),
        ('', 'Detail 7-8 px. No line thinner than 6.'),
        ('SHADE', 'One crescent at +15,+15, one light at -30,-30.'),
        ('', 'Three flat tones per material, no gradients.'),
        ('LIGHT', 'Top-left in sprite space, rotates with the body.'),
        ('', 'Never light from screen-up only.'),
        ('VALUE', 'Head lightest, torso mid, legs darkest.'),
        ('', 'That order is the front/back cue at 47 px.'),
        ('FLOOR', 'Ink is 1.29:1 on #062C1A: internal, not vs floor.'),
        ('', 'Fill carries the floor contrast (3.2-9.4:1).'),
    ]
    y = 150
    for k, v in rules:
        text(1050, y, k, 19, (246, 196, 69), True)
        text(1150, y, v, 19, (200, 214, 224))
        y += 44
    text(1050, y + 10, 'SILHOUETTE CODES', 20, (242, 246, 250), True)
    codes = ['normal: one arm thrown, one folded',
             'runner: both arms forward, rag tail',
             'armored: flat bar + slab shield',
             'brute: two shoulder balls, tiny head',
             'spitter: belly forward of the head',
             'screamer: hair fan, hands at mouth',
             'boss: bone spikes around the back']
    y += 46
    for c in codes:
        text(1050, y, c, 17, (176, 192, 202))
        y += 30
    sh.save(path)
