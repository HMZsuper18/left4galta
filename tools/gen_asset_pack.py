#!/usr/bin/env python3
"""Generate the Left 4 Galta character, enemy and weapon asset pack.

This is original art. It is drawn from primitives at 4x and downsampled so the
outlines stay clean at 47-88 px on the tablet. Characters face +X because the
game rotates the whole sprite to the aim angle.
"""
from __future__ import annotations

import json
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(__file__))
CHAR_OUT = os.path.join(ROOT, 'assets', 'sprites', 'characters')
WEAPON_OUT = os.path.join(ROOT, 'assets', 'sprites', 'weapons')
CH = 512
WP = 256
SS = 4
INK = (15, 18, 22, 255)


def p(v: float) -> int:
    return int(round(v * SS))


def box(b):
    return tuple(p(v) for v in b)


def canvas(size: int) -> Image.Image:
    return Image.new('RGBA', (size * SS, size * SS), (0, 0, 0, 0))


def finish(img: Image.Image, path: str, size: int):
    img.resize((size, size), Image.Resampling.LANCZOS).save(path)


def ell(d, b, fill, outline=INK, width=9):
    d.ellipse(box(b), fill=fill, outline=outline, width=p(width))


def rr(d, b, radius, fill, outline=INK, width=9):
    d.rounded_rectangle(box(b), radius=p(radius), fill=fill, outline=outline, width=p(width))


def poly(d, pts, fill, outline=INK, width=8):
    q = [(p(x), p(y)) for x, y in pts]
    d.polygon(q, fill=fill)
    if outline and width:
        d.line(q + [q[0]], fill=outline, width=p(width), joint='curve')


def limb(d, pts, fill, width=18, outline=INK, ow=8):
    q = [(p(x), p(y)) for x, y in pts]
    if outline:
        d.line(q, fill=outline, width=p(width + ow * 2), joint='curve')
    d.line(q, fill=fill, width=p(width), joint='curve')


def overlay(img: Image.Image, painter):
    layer = Image.new('RGBA', img.size, (0, 0, 0, 0))
    painter(ImageDraw.Draw(layer))
    return Image.alpha_composite(img, layer)


def add_shading(img: Image.Image, shapes):
    def paint(d):
        for kind, b, color in shapes:
            if kind == 'e':
                d.ellipse(box(b), fill=color)
            elif kind == 'r':
                d.rounded_rectangle(box(b), radius=p(8), fill=color)
            elif kind == 'p':
                d.polygon([(p(x), p(y)) for x, y in b], fill=color)
    return overlay(img, paint)


def player(path, shirt, shirt_dark, pants, skin, hair, accent,
           helmet=None, cap=None, ponytail=False, hood=False, smg=False,
           body_w=190, gun_len=120, pack=True):
    img = canvas(CH)
    d = ImageDraw.Draw(img)
    ink = INK

    # Legs and boots, behind the body. Seen from overhead, they sit on the -X
    # side of the torso, not below it.
    rr(d, [96, 182, 178, 240], 24, pants, width=9)
    rr(d, [96, 274, 178, 334], 24, pants, width=9)
    rr(d, [68, 190, 118, 232], 18, (28, 32, 40, 255), width=7)
    rr(d, [68, 284, 118, 328], 18, (28, 32, 40, 255), width=7)
    ell(d, [116, 196, 152, 228], (38, 44, 52, 255), width=6)
    ell(d, [116, 288, 152, 320], (38, 44, 52, 255), width=6)

    # Backpack or hood mass.
    if pack:
        rr(d, [76, 176, 176, 338], 32, shirt_dark, width=10)
        d.line([p(96), p(200), p(96), p(316)], fill=(0, 0, 0, 55), width=p(7))
        rr(d, [94, 204, 144, 250], 14, (0, 0, 0, 45), width=0)

    # Torso: a broad top-down oval, centred slightly behind the head.
    ell(d, [118, 158, 118 + body_w, 362], shirt, width=11)
    rr(d, [145, 188, 118 + body_w - 14, 338], 24, shirt_dark, width=8)
    d.line([p(178), p(190), p(186), p(334)], fill=(15, 18, 22, 220), width=p(9))
    d.line([p(246), p(190), p(254), p(334)], fill=(15, 18, 22, 220), width=p(9))
    d.line([p(180), p(260), p(252), p(260)], fill=(15, 18, 22, 180), width=p(7))
    rr(d, [164, 300, 214, 338], 9, (42, 48, 44, 255), width=6)
    rr(d, [222, 300, 272, 338], 9, (42, 48, 44, 255), width=6)
    rr(d, [164, 222, 204, 258], 8, accent, width=5)

    # Shoulders and arms, reaching +X.
    shoulder = 118 + body_w - 18
    ell(d, [shoulder - 30, 174, shoulder + 34, 238], shirt_dark, width=8)
    ell(d, [shoulder - 30, 300, shoulder + 34, 362], shirt_dark, width=8)
    limb(d, [(shoulder, 206), (382, 228)], shirt, width=46, ow=9)
    limb(d, [(shoulder, 314), (382, 288)], shirt, width=46, ow=9)
    limb(d, [(372, 228), (408, 244)], (38, 42, 50, 255), width=34, ow=8)
    limb(d, [(372, 288), (408, 272)], (38, 42, 50, 255), width=34, ow=8)

    # Gun radiating along +X from the centre line.
    end = 336 + gun_len
    rr(d, [330, 238, end, 274], 8, (54, 60, 70, 255), width=9)
    d.rectangle(box([end - 2, 246, end + 14, 266]), fill=(28, 32, 40, 255), outline=ink, width=p(4))
    rr(d, [378, 270, 406, 314], 6, (38, 43, 52, 255), width=6)
    d.rectangle(box([344, 244, 374, 250]), fill=(104, 116, 132, 255))
    d.line([p(356), p(232), p(384), p(232)], fill=ink, width=p(6))
    if not smg:
        d.line([p(414), p(232), p(438), p(232)], fill=ink, width=p(5))
        if shirt[0] > 140 and shirt[1] < 150:
            rr(d, [386, 240, 430, 272], 5, (126, 82, 48, 255), width=5)

    # Gloves wrapping the grip.
    ell(d, [366, 218, 404, 252], (35, 39, 48, 255), width=6)
    ell(d, [366, 262, 404, 296], (35, 39, 48, 255), width=6)
    for i in range(3):
        d.line([p(374 + i * 9), p(228), p(380 + i * 9), p(216)], fill=(58, 64, 76, 255), width=p(6))

    # Head on the pivot. The face is a narrow wedge at the front, so 90/180/270
    # keep the head upright instead of exposing a profile.
    if ponytail:
        poly(d, [(176, 218), (150, 246), (160, 306), (204, 300), (196, 236)], hair, width=7)
    if hood:
        ell(d, [168, 184, 302, 328], shirt_dark, width=8)
    ell(d, [176, 176, 336, 336], hair if not (helmet or cap) else (helmet or cap), width=10)
    # Ears at the sides of the head.
    ell(d, [222, 166, 254, 198], skin, width=5)
    ell(d, [222, 314, 254, 346], skin, width=5)
    # Top-down head reads: a visor, cap brim or forehead at the front. No
    # profile eyes or mouth, so 90/180/270 stay upright.
    if helmet:
        rr(d, [304, 216, 344, 296], 8, (26, 34, 36, 255), width=5)
        rr(d, [312, 232, 332, 250], 4, (126, 208, 218, 255), width=3)
        rr(d, [312, 262, 332, 280], 4, (126, 208, 218, 255), width=3)
    elif cap:
        rr(d, [308, 224, 350, 288], 7, cap, width=5)
        ell(d, [330, 240, 350, 272], skin, width=4)
        d.line([p(312), p(254), p(342), p(254)], fill=(20, 24, 28, 150), width=p(3))
    else:
        ell(d, [318, 236, 346, 276], skin, width=4)
        d.line([p(314), p(254), p(340), p(254)], fill=(80, 48, 42, 180), width=p(3))

    # Cap / helmet details sit over the back of the head.
    if helmet:
        d.arc(box([180, 180, 332, 332]), 190, 350, fill=None, width=p(6))
        d.line([p(200), p(224), p(200), p(288)], fill=(24, 30, 24, 170), width=p(6))
        d.line([p(220), p(202), p(310), p(202)], fill=(255, 255, 255, 30), width=p(5))
        d.arc(box([220, 170, 320, 342]), 30, 150, fill=(40, 46, 44, 255), width=p(5))
    elif cap:
        d.chord(box([178, 176, 336, 336]), 180, 360, fill=cap, outline=ink, width=p(9))
        d.rectangle(box([310, 238, 344, 276]), fill=cap, outline=ink, width=p(5))
    else:
        d.chord(box([176, 176, 336, 336]), 190, 350, fill=hair, outline=ink, width=p(8))

    # Shading and highlights.
    img = add_shading(img, [
        ('e', [132, 200, 292, 362], (0, 0, 0, 45)),
        ('e', [150, 176, 270, 226], (255, 255, 255, 35)),
        ('p', [(110, 320), (190, 320), (170, 380), (90, 364)], (0, 0, 0, 35)),
    ])
    img = overlay(img, lambda sd: (
        sd.ellipse(box([164, 318, 188, 336]), fill=(92, 42, 34, 110)),
        sd.ellipse(box([282, 300, 300, 316]), fill=(92, 42, 34, 90)),
    ))
    finish(img, path, CH)


def zombie(path, skin, shirt, dark, bulky=1.0, armored=False, bloated=False,
           screamer=False, boss=False, runner=False, body_w=190, head_r=70,
           one_arm=False):
    img = canvas(CH)
    d = ImageDraw.Draw(img)
    ink = INK

    # Legs behind the body.
    rr(d, [92, 184, 178, 242], 24, dark, width=9)
    rr(d, [92, 274, 178, 334], 24, dark, width=9)
    rr(d, [64, 192, 116, 234], 18, (26, 30, 36, 255), width=7)
    rr(d, [64, 282, 116, 326], 18, (26, 30, 36, 255), width=7)

    # Main mass, behind the head.
    ell(d, [118, 158, 118 + body_w, 362], skin, width=11)
    poly(d, [(136, 176), (222, 198), (172, 276)], shirt, width=7)
    poly(d, [(212, 312), (292, 280), (276, 354)], shirt, width=7)
    if bloated:
        ell(d, [156, 266, 348, 390], (148, 190, 96, 255), width=7)
        ell(d, [184, 294, 276, 362], (198, 224, 108, 90), width=0)
        for x, y in [(172, 382), (204, 396), (246, 386), (280, 400)]:
            ell(d, [x, y, x + 15, y + 26], (152, 196, 74, 255), width=4)
    else:
        for i in range(3):
            d.line([p(142), p(222 + i * 24), p(220), p(228 + i * 24)],
                   fill=(126, 126, 118, 190), width=p(6))

    # Arms reaching +X. Normal has one arm hanging so its silhouette differs
    # from the runner at a glance.
    shoulder = 118 + body_w - 16
    reach = 426 if not boss else 424
    limb(d, [(shoulder, 204), (reach, 176)], skin, width=int(34 * bulky), ow=9)
    if one_arm:
        limb(d, [(shoulder, 314), (330, 356), (360, 382)], skin, width=int(30 * bulky), ow=9)
        ell(d, [344, 350, 386, 394], skin, width=6)
        for i in range(3):
            yy = 356 + i * 10
            limb(d, [(372, yy), (394, yy + 4)], (236, 232, 218, 255), width=6, ow=3)
    else:
        limb(d, [(shoulder, 314), (reach, 338)], skin, width=int(34 * bulky), ow=9)
        ell(d, [reach - 8, 318, reach + 32, 358], skin, width=6)
        for i in range(3):
            yy = 326 + i * 10
            limb(d, [(reach + 20, yy), (reach + 42, yy + 3)], (236, 232, 218, 255), width=6, ow=3)
    ell(d, [reach - 8, 158, reach + 32, 198], skin, width=6)
    for i in range(3):
        yy = 166 + i * 10
        limb(d, [(reach + 20, yy), (reach + 42, yy - 3)], (236, 232, 218, 255), width=6, ow=3)

    # Head on the pivot, with two forward eyes instead of a profile face.
    hx, hy = 256, 256
    ell(d, [hx - head_r, hy - head_r, hx + head_r, hy + head_r], skin, width=11)
    # Top-down head: eyes sit at the front edge; no profile jaw or cheek.
    d.ellipse(box([hx + head_r - 8, hy - 28, hx + head_r + 14, hy - 6]), fill=(228, 52, 46, 255))
    d.ellipse(box([hx + head_r - 8, hy + 8, hx + head_r + 14, hy + 30]), fill=(228, 52, 46, 255))
    d.ellipse(box([hx + head_r, hy - 22, hx + head_r + 7, hy - 15]), fill=(255, 240, 200, 255))
    d.ellipse(box([hx + head_r, hy + 14, hx + head_r + 7, hy + 21]), fill=(255, 240, 200, 255))
    if screamer:
        ell(d, [hx + head_r - 4, hy - 16, hx + head_r + 30, hy + 18], (54, 20, 24, 255), width=5)
        for i in range(4):
            d.rectangle(box([hx + head_r + 2 + i * 7, hy - 10, hx + head_r + 6 + i * 7, hy - 1]),
                        fill=(240, 232, 210, 255))
    else:
        d.line([p(hx + head_r), p(hy - 10), p(hx + head_r + 26), p(hy - 8)], fill=(54, 20, 24, 255), width=p(5))
        for i in range(3):
            d.line([p(hx + head_r + 2 + i * 7), p(hy - 9), p(hx + head_r + 6 + i * 7), p(hy + 1)],
                   fill=(240, 232, 210, 255), width=p(3))

    if runner:
        for i in range(4):
            poly(d, [(178, 208 + i * 22), (142, 196 + i * 22), (176, 234 + i * 22)], dark, width=4)
    if armored:
        rr(d, [128, 184, 292, 336], 26, (122, 134, 150, 255), width=9)
        rr(d, [150, 210, 270, 310], 16, (80, 92, 108, 255), width=6)
        d.chord(box([hx - head_r, hy - head_r, hx + head_r, hy + head_r]), 180, 360,
                fill=(92, 104, 120, 255), outline=ink, width=p(10))
        # Broad shield in front.
        rr(d, [340, 274, 460, 392], 18, (72, 82, 98, 255), width=8)
        rr(d, [360, 294, 440, 372], 12, (112, 122, 138, 255), width=5)
        d.line([p(400), p(286), p(400), p(380)], fill=(58, 66, 78, 255), width=p(6))
    if boss:
        for i in range(5):
            x = 108 + i * 30
            poly(d, [(x, 208), (x - 20, 160), (x + 18, 188)], (72, 36, 34, 255), width=6)
        ell(d, [86, 220, 170, 316], (88, 42, 40, 255), width=8)
        ell(d, [260, 320, 344, 408], (88, 42, 40, 255), width=8)
        d.line([p(hx - head_r - 8), p(hy - 44), p(hx - head_r - 42), p(hy - 82)], fill=(48, 24, 22, 255), width=p(11))
        d.line([p(hx - head_r - 8), p(hy + 44), p(hx - head_r - 42), p(hy + 82)], fill=(48, 24, 22, 255), width=p(9))

    # Shading, blood and highlights.
    img = add_shading(img, [
        ('e', [140, 220, 296, 388], (0, 0, 0, 55)),
        ('e', [160, 180, 286, 242], (255, 255, 255, 28)),
        ('p', [(120, 326), (208, 326), (190, 404), (104, 386)], (0, 0, 0, 40)),
    ])
    img = overlay(img, lambda sd: (
        sd.ellipse(box([156, 326, 194, 356]), fill=(92, 16, 18, 140)),
        sd.ellipse(box([286, 378, 316, 398]), fill=(92, 16, 18, 120)),
    ))
    finish(img, path, CH)


def weapon(path, kind):
    img = canvas(WP)
    d = ImageDraw.Draw(img)
    ink = INK
    metal = (64, 72, 84, 255)
    metal_hi = (128, 140, 156, 255)
    dark = (34, 39, 48, 255)
    wood = (122, 78, 46, 255)
    wood_hi = (164, 108, 64, 255)
    accent = (246, 122, 40, 255)

    def base(b):
        rr(d, b, 6, metal, width=6)

    if kind == 'pistol':
        rr(d, [62, 102, 186, 134], 8, metal, width=6)
        d.rectangle(box([184, 110, 222, 126]), fill=dark, outline=ink, width=p(4))
        poly(d, [(74, 132), (116, 132), (100, 202), (62, 202)], dark, width=5)
        # Trigger guard attached to slide and grip.
        d.line([(p(92), p(132)), (p(92), p(160)), (p(116), p(172)), (p(140), p(160)), (p(140), p(134))], fill=ink, width=p(6))
        d.line([(p(96), p(134)), (p(96), p(158)), (p(116), p(168)), (p(136), p(158)), (p(136), p(134))], fill=metal, width=p(3))
        rr(d, [80, 94, 104, 108], 3, metal_hi, width=3)
        rr(d, [58, 118, 92, 130], 3, accent, width=3)
        d.rectangle(box([188, 104, 206, 110]), fill=metal_hi)
    elif kind == 'ak47':
        poly(d, [(14, 112), (84, 108), (92, 150), (26, 160)], wood, width=7)
        rr(d, [78, 104, 178, 146], 7, metal, width=7)
        rr(d, [170, 106, 224, 142], 6, wood, width=6)
        d.rectangle(box([222, 116, 252, 128]), fill=dark, outline=ink, width=p(4))
        poly(d, [(112, 142), (158, 142), (146, 208), (104, 204)], dark, width=6)
        poly(d, [(88, 144), (112, 144), (104, 196), (80, 196)], dark, width=5)
        d.line([p(90), p(116), p(166), p(116)], fill=metal_hi, width=p(5))
        d.line([p(190), p(100), p(196), p(112)], fill=dark, width=p(6))
        d.rectangle(box([232, 112, 246, 120]), fill=accent)
    elif kind == 'awm':
        poly(d, [(16, 112), (98, 106), (110, 156), (26, 168)], (52, 74, 56, 255), width=7)
        rr(d, [96, 104, 192, 144], 7, metal, width=7)
        rr(d, [188, 114, 250, 128], 4, dark, width=5)
        rr(d, [110, 82, 178, 108], 11, dark, width=6)
        rr(d, [118, 86, 130, 104], 4, metal_hi, width=3)
        rr(d, [160, 86, 172, 104], 4, metal_hi, width=3)
        rr(d, [136, 104, 154, 116], 3, metal_hi, width=3)
        # Bipod with a collar on the barrel.
        rr(d, [196, 126, 210, 140], 3, metal_hi, width=3)
        d.line([(p(202), p(138)), (p(186), p(194))], fill=dark, width=p(6))
        d.line([(p(204), p(138)), (p(220), p(194))], fill=dark, width=p(6))
        d.line([(p(182), p(194)), (p(192), p(194))], fill=dark, width=p(4))
        d.line([(p(216), p(194)), (p(226), p(194))], fill=dark, width=p(4))
        d.rectangle(box([206, 108, 222, 114]), fill=accent)
    elif kind == 'minigun':
        rr(d, [38, 100, 150, 166], 16, metal, width=7)
        for i in range(3):
            y = 112 + i * 18
            rr(d, [140, y, 238, y + 12], 5, dark, width=5)
            d.rectangle(box([234, y + 3, 246, y + 9]), fill=metal_hi)
        rr(d, [54, 150, 124, 216], 8, dark, width=6)
        d.line([p(62), p(166), p(112), p(166)], fill=accent, width=p(6))
        rr(d, [70, 92, 118, 108], 4, metal_hi, width=4)
    elif kind == 'mp40':
        rr(d, [48, 112, 190, 146], 8, metal, width=7)
        rr(d, [186, 118, 230, 132], 4, dark, width=5)
        rr(d, [110, 144, 142, 216], 5, dark, width=5)
        rr(d, [16, 114, 58, 150], 7, dark, width=5)
        rr(d, [26, 122, 52, 142], 4, metal_hi, width=3)
        d.line([(p(54), p(130)), (p(70), p(130))], fill=metal_hi, width=p(7))
        d.line([p(62), p(122), p(150), p(122)], fill=metal_hi, width=p(5))
        d.rectangle(box([70, 138, 94, 146]), fill=accent)
    elif kind == 'mp5':
        rr(d, [54, 108, 184, 146], 10, metal, width=7)
        rr(d, [178, 116, 222, 132], 4, dark, width=5)
        poly(d, [(116, 142), (158, 142), (150, 200), (112, 194)], dark, width=6)
        rr(d, [16, 114, 70, 148], 8, dark, width=5)
        rr(d, [28, 122, 62, 140], 4, metal_hi, width=3)
        d.line([(p(66), p(130)), (p(86), p(130))], fill=metal_hi, width=p(6))
        rr(d, [176, 100, 218, 136], 6, dark, width=5)
        d.line([p(70), p(118), p(166), p(118)], fill=metal_hi, width=p(5))
        d.rectangle(box([72, 138, 104, 146]), fill=accent)
    elif kind == 'rpg7':
        rr(d, [30, 108, 230, 146], 16, (78, 94, 66, 255), width=8)
        poly(d, [(222, 96), (252, 108), (252, 148), (222, 158)], (180, 72, 48, 255), width=6)
        rr(d, [96, 104, 154, 148], 7, wood, width=6)
        d.line([p(104), p(116), p(146), p(116)], fill=wood_hi, width=p(5))
        poly(d, [(116, 146), (140, 146), (138, 190), (112, 190)], dark, width=5)
        poly(d, [(166, 146), (190, 146), (188, 190), (162, 190)], dark, width=5)
        rr(d, [108, 92, 132, 108], 3, metal_hi, width=4)
        d.rectangle(box([60, 120, 82, 128]), fill=accent)
    elif kind == 'shotgun':
        poly(d, [(16, 116), (90, 108), (100, 158), (28, 170)], wood, width=7)
        rr(d, [82, 108, 166, 146], 8, metal, width=7)
        rr(d, [158, 112, 214, 144], 7, wood, width=6)
        rr(d, [210, 116, 250, 130], 4, dark, width=5)
        rr(d, [176, 144, 232, 158], 4, dark, width=5)
        d.line([p(94), p(120), p(160), p(120)], fill=metal_hi, width=p(5))
        d.rectangle(box([208, 110, 226, 116]), fill=accent)
    else:
        base([40, 112, 220, 140])

    finish(img, path, WP)


if __name__ == '__main__':
    os.makedirs(CHAR_OUT, exist_ok=True)
    os.makedirs(WEAPON_OUT, exist_ok=True)

    player(os.path.join(CHAR_OUT, 'player_survivor.png'),
           (196, 150, 96, 255), (120, 82, 48, 255), (48, 54, 68, 255),
           (226, 178, 132, 255), (62, 44, 30, 255), (246, 196, 69, 255),
           cap=(150, 86, 52, 255), body_w=190, gun_len=120, pack=True)
    player(os.path.join(CHAR_OUT, 'player_soldier.png'),
           (186, 158, 106, 255), (62, 82, 52, 255), (42, 50, 46, 255),
           (222, 172, 124, 255), (54, 40, 28, 255), (246, 196, 69, 255),
           helmet=(66, 84, 54, 255), body_w=210, gun_len=120, pack=False)
    player(os.path.join(CHAR_OUT, 'player_woman.png'),
           (176, 78, 96, 255), (108, 44, 58, 255), (48, 50, 62, 255),
           (232, 186, 142, 255), (96, 52, 34, 255), (255, 212, 224, 255),
           ponytail=True, smg=True, body_w=158, gun_len=70, pack=False)
    player(os.path.join(CHAR_OUT, 'player_blue.png'),
           (78, 116, 176, 255), (42, 68, 114, 255), (40, 48, 64, 255),
           (214, 164, 118, 255), (42, 36, 30, 255), (92, 200, 255, 255),
           cap=(42, 64, 100, 255), hood=True, body_w=180, gun_len=95, pack=True)

    zombie(os.path.join(CHAR_OUT, 'zombie_normal.png'),
           (148, 176, 128, 255), (88, 104, 82, 255), (98, 110, 86, 255),
           body_w=190, head_r=70, one_arm=True)
    zombie(os.path.join(CHAR_OUT, 'zombie_runner.png'),
           (176, 172, 140, 255), (150, 60, 48, 255), (94, 66, 54, 255),
           body_w=150, head_r=55, runner=True)
    zombie(os.path.join(CHAR_OUT, 'zombie_armored.png'),
           (158, 172, 154, 255), (80, 88, 94, 255), (98, 106, 110, 255),
           body_w=210, head_r=60, armored=True)
    zombie(os.path.join(CHAR_OUT, 'zombie_brute.png'),
           (154, 126, 100, 255), (104, 72, 50, 255), (92, 66, 50, 255),
           body_w=280, head_r=45, bulky=1.3)
    zombie(os.path.join(CHAR_OUT, 'zombie_spitter.png'),
           (132, 164, 112, 255), (70, 92, 60, 255), (84, 104, 70, 255),
           body_w=200, head_r=60, bloated=True)
    zombie(os.path.join(CHAR_OUT, 'zombie_screamer.png'),
           (206, 184, 184, 255), (98, 66, 78, 255), (118, 82, 92, 255),
           body_w=160, head_r=60, screamer=True)
    zombie(os.path.join(CHAR_OUT, 'zombie_boss.png'),
           (138, 76, 66, 255), (78, 38, 36, 255), (82, 46, 42, 255),
           body_w=260, head_r=78, bulky=1.2, boss=True)

    frames = {}
    for kind in ['pistol', 'ak47', 'awm', 'minigun', 'mp40', 'mp5', 'rpg7', 'shotgun']:
        path = os.path.join(WEAPON_OUT, f'weapon_{kind}.png')
        weapon(path, kind)
        bbox = Image.open(path).getchannel('A').getbbox()
        if bbox:
            frames[kind] = [bbox[0], bbox[1], bbox[2] - bbox[0], bbox[3] - bbox[1]]
        else:
            frames[kind] = [0, 0, WP, WP]
    with open(os.path.join(ROOT, 'assets', 'data', 'weapon_frames.json'), 'w') as f:
        json.dump(frames, f, indent=2)
        f.write('\n')

    print('generated', len(os.listdir(CHAR_OUT)), 'character files and', len(os.listdir(WEAPON_OUT)), 'weapon files')
