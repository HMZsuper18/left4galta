#!/usr/bin/env python3
"""Generate the Left 4 Galta character, enemy and weapon asset pack.

This is original art. It is drawn from primitives at 4x and downsampled so the
outlines stay clean at 47-88 px on the tablet. Characters face +X because the
game rotates the whole sprite to the aim angle.
"""
from __future__ import annotations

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
           helmet=None, cap=None, ponytail=False, hood=False, smg=False):
    img = canvas(CH)
    d = ImageDraw.Draw(img)
    ink = INK

    # Legs and boots, behind the body.
    rr(d, [128, 286, 198, 414], 26, pants, width=9)
    rr(d, [186, 306, 252, 428], 26, pants, width=9)
    rr(d, [118, 390, 196, 438], 13, (28, 32, 40, 255), width=7)
    rr(d, [190, 404, 266, 452], 13, (28, 32, 40, 255), width=7)
    # Knee pads.
    ell(d, [154, 330, 190, 366], (38, 44, 52, 255), width=6)
    ell(d, [210, 348, 246, 384], (38, 44, 52, 255), width=6)

    # Backpack / hood mass.
    rr(d, [90, 182, 180, 336], 34, shirt_dark, width=10)
    d.line([p(110), p(206), p(110), p(316)], fill=(0, 0, 0, 55), width=p(7))
    rr(d, [108, 210, 158, 256], 14, (0, 0, 0, 45), width=0)

    # Torso.
    ell(d, [136, 176, 344, 374], shirt, width=11)
    # Vest panels and shoulder straps.
    rr(d, [162, 198, 320, 352], 24, shirt_dark, width=8)
    d.line([p(194), p(198), p(206), p(348)], fill=(15, 18, 22, 220), width=p(9))
    d.line([p(264), p(198), p(272), p(348)], fill=(15, 18, 22, 220), width=p(9))
    d.line([p(196), p(268), p(270), p(268)], fill=(15, 18, 22, 180), width=p(7))
    # Pouches.
    rr(d, [178, 304, 228, 344], 9, (42, 48, 44, 255), width=6)
    rr(d, [236, 304, 286, 344], 9, (42, 48, 44, 255), width=6)
    d.line([p(186), p(320), p(220), p(320)], fill=(0, 0, 0, 80), width=p(4))
    d.line([p(244), p(320), p(278), p(320)], fill=(0, 0, 0, 80), width=p(4))
    # Team patch.
    rr(d, [178, 230, 218, 266], 8, accent, width=5)

    # Upper arms and forearms.
    limb(d, [(286, 222), (382, 250)], shirt, width=46, ow=9)
    limb(d, [(286, 344), (382, 314)], shirt, width=46, ow=9)
    limb(d, [(372, 250), (426, 268)], (38, 42, 50, 255), width=34, ow=8)
    limb(d, [(372, 314), (426, 296)], (38, 42, 50, 255), width=34, ow=8)
    # Shoulder pads.
    ell(d, [262, 188, 342, 254], shirt_dark, width=8)
    ell(d, [262, 318, 342, 378], shirt_dark, width=8)

    # Rifle or SMG.
    if smg:
        rr(d, [330, 270, 470, 302], 7, (54, 60, 70, 255), width=8)
        d.rectangle(box([464, 278, 486, 294]), fill=(28, 32, 40, 255), outline=ink, width=p(4))
        rr(d, [382, 300, 408, 338], 5, (38, 43, 52, 255), width=5)
        d.rectangle(box([338, 276, 372, 282]), fill=(104, 116, 132, 255))
        d.line([p(352), p(266), p(380), p(266)], fill=ink, width=p(6))
    else:
        rr(d, [312, 272, 478, 304], 8, (54, 60, 70, 255), width=9)
        d.rectangle(box([472, 280, 500, 296]), fill=(28, 32, 40, 255), outline=ink, width=p(4))
        rr(d, [360, 298, 390, 344], 6, (38, 43, 52, 255), width=6)
        d.rectangle(box([324, 278, 356, 284]), fill=(104, 116, 132, 255))
        d.line([p(340), p(266), p(368), p(266)], fill=ink, width=p(6))
        d.line([p(420), p(266), p(444), p(266)], fill=ink, width=p(5))
        # Wooden handguard for some survivors.
        if shirt[0] > 140 and shirt[1] < 130:
            rr(d, [390, 274, 438, 302], 5, (126, 82, 48, 255), width=5)

    # Gloves over the gun.
    ell(d, [414, 254, 452, 286], (35, 39, 48, 255), width=6)
    ell(d, [414, 286, 452, 318], (35, 39, 48, 255), width=6)

    # Head.
    if ponytail:
        poly(d, [(314, 140), (292, 190), (300, 246), (338, 236), (334, 168)], hair, width=7)
    if hood:
        ell(d, [286, 194, 378, 282], shirt_dark, width=8)
    ell(d, [300, 110, 442, 252], hair, width=10)
    ell(d, [348, 136, 442, 234], skin, width=7)
    ell(d, [316, 178, 352, 220], skin, width=6)  # ear
    # Hair fringe / helmet / cap.
    if helmet:
        d.chord(box([296, 102, 446, 254]), 180, 360, fill=helmet, outline=ink, width=p(10))
        d.line([p(304), p(166), p(442), p(166)], fill=(20, 26, 20, 170), width=p(6))
        rr(d, [362, 160, 430, 176], 4, (255, 255, 255, 35), width=0)
    elif cap:
        d.chord(box([296, 104, 446, 252]), 180, 360, fill=cap, outline=ink, width=p(10))
        d.rectangle(box([410, 158, 454, 170]), fill=cap, outline=ink, width=p(5))
    else:
        d.chord(box([296, 104, 442, 250]), 190, 350, fill=hair, outline=ink, width=p(8))
    # Eye, brow, mouth.
    d.ellipse(box([396, 166, 410, 180]), fill=(36, 30, 26, 255))
    d.ellipse(box([400, 169, 405, 174]), fill=(255, 248, 230, 255))
    d.line([p(390), p(160), p(414), p(158)], fill=ink, width=p(4))
    d.line([p(400), p(202), p(430), p(202)], fill=(112, 62, 54, 255), width=p(4))
    # Headset for the soldier.
    if helmet:
        d.arc(box([342, 142, 446, 232]), 30, 150, fill=(40, 46, 44, 255), width=p(5))
        d.line([p(384), p(204), p(396), p(228)], fill=(40, 46, 44, 255), width=p(4))

    # Shading and highlights. Light comes from the upper-left.
    img = add_shading(img, [
        ('e', [150, 230, 300, 370], (0, 0, 0, 45)),
        ('e', [220, 300, 340, 372], (0, 0, 0, 50)),
        ('e', [152, 188, 282, 236], (255, 255, 255, 35)),
        ('p', [(160, 360), (240, 360), (220, 420), (140, 404)], (0, 0, 0, 35)),
    ])
    # Scuffs and blood.
    img = overlay(img, lambda sd: (
        sd.ellipse(box([190, 330, 214, 348]), fill=(92, 42, 34, 110)),
        sd.ellipse(box([300, 300, 318, 316]), fill=(92, 42, 34, 90)),
    ))
    finish(img, path, CH)


def zombie(path, skin, shirt, dark, bulky=1.0, armored=False, bloated=False,
           screamer=False, boss=False, runner=False):
    img = canvas(CH)
    d = ImageDraw.Draw(img)
    ink = INK

    # Legs.
    lw = 62 * bulky
    rr(d, [112, 288, 112 + lw, 420], 24, dark, width=9)
    rr(d, [184, 310, 184 + lw, 436], 24, dark, width=9)
    rr(d, [102, 400, 178, 448], 12, (26, 30, 36, 255), width=7)
    rr(d, [190, 414, 268, 460], 12, (26, 30, 36, 255), width=7)

    # Torso.
    bw = 200 * bulky
    bh = 196 * (1.12 if bloated else 1.0)
    ell(d, [110, 174, 110 + bw, 174 + bh], skin, width=11)
    # Torn shirt.
    poly(d, [(132, 190), (222, 210), (170, 286)], shirt, width=7)
    poly(d, [(220, 320), (300, 286), (286, 360)], shirt, width=7)
    if bloated:
        ell(d, [166, 260, 320, 388], (148, 190, 96, 255), width=7)
        ell(d, [192, 290, 280, 360], (198, 224, 108, 90), width=0)
        # Acid drips.
        for x, y in [(180, 384), (210, 398), (252, 388), (286, 402)]:
            ell(d, [x, y, x + 15, y + 26], (152, 196, 74, 255), width=4)
    else:
        for i in range(3):
            d.line([p(150), p(230 + i * 24), p(226), p(236 + i * 24)],
                   fill=(126, 126, 118, 190), width=p(6))

    # Arms reaching forward.
    reach = 452 if not boss else 476
    limb(d, [(286, 212), (reach, 130 if not screamer else 112)], skin, width=int(34 * bulky), ow=9)
    limb(d, [(286, 326), (reach, 382)], skin, width=int(34 * bulky), ow=9)
    ell(d, [reach - 8, 106 if not screamer else 90, reach + 34, 154 if not screamer else 132], skin, width=6)
    ell(d, [reach - 8, 360, reach + 34, 410], skin, width=6)
    # Claws.
    for i in range(3):
        yy = (116 if not screamer else 98) + i * 12
        limb(d, [(reach + 22, yy), (reach + 44, yy - 4)], (236, 232, 218, 255), width=6, ow=3)
    for i in range(3):
        yy = 372 + i * 11
        limb(d, [(reach + 22, yy), (reach + 44, yy + 3)], (236, 232, 218, 255), width=6, ow=3)

    # Head with a forward jaw.
    hx, hy, hr = 344, 174, 66 if not boss else 78
    ell(d, [hx - hr, hy - hr, hx + hr, hy + hr], skin, width=11)
    # Long, stringy hair for the screamer.
    if screamer:
        for i in range(6):
            d.line([p(hx - 48 + i * 14), p(hy - 44), p(hx - 78 + i * 10), p(hy + 42)],
                   fill=(44, 32, 40, 255), width=p(10))
    # Jaw.
    ell(d, [hx + 18, hy - 22, hx + 88, hy + 44], skin, width=7)
    # Eye.
    d.ellipse(box([hx + 26, hy - 32, hx + 50, hy - 8]), fill=(228, 52, 46, 255))
    d.ellipse(box([hx + 33, hy - 27, hx + 42, hy - 18]), fill=(255, 240, 200, 255))
    # Mouth.
    if screamer:
        ell(d, [hx + 30, hy + 4, hx + 80, hy + 42], (54, 20, 24, 255), width=5)
        for i in range(4):
            d.rectangle(box([hx + 38 + i * 10, hy + 8, hx + 42 + i * 10, hy + 20]), fill=(240, 232, 210, 255))
    else:
        d.line([p(hx + 34), p(hy + 22), p(hx + 72), p(hy + 18)], fill=(54, 20, 24, 255), width=p(7))
        for i in range(3):
            d.line([p(hx + 40 + i * 9), p(hy + 18), p(hx + 44 + i * 9), p(hy + 28)],
                   fill=(240, 232, 210, 255), width=p(4))

    if runner:
        # Wild hair tufts.
        for i in range(4):
            poly(d, [(hx - 54, hy - 34 + i * 16), (hx - 82, hy - 44 + i * 16), (hx - 56, hy - 18 + i * 16)],
                 dark, width=4)

    if armored:
        # Heavy chest plate, helmet and shield.
        rr(d, [128, 190, 286, 322], 26, (122, 134, 150, 255), width=9)
        rr(d, [148, 214, 266, 292], 16, (80, 92, 108, 255), width=6)
        d.chord(box([hx - 70, hy - 70, hx + 74, hy + 42]), 180, 360,
                fill=(92, 104, 120, 255), outline=ink, width=p(10))
        rr(d, [hx - 54, hy - 30, hx + 52, hy - 6], 5, (58, 66, 78, 255), width=5)
        ell(d, [350, 290, 462, 402], (72, 82, 98, 255), width=8)
        ell(d, [372, 312, 442, 382], (112, 122, 138, 255), width=5)

    if boss:
        # Spikes, heavy shoulders, ember eyes.
        for i in range(5):
            x = 122 + i * 34
            poly(d, [(x, 176), (x + 20, 116), (x + 42, 176)], (72, 36, 34, 255), width=6)
        ell(d, [96, 210, 176, 306], (88, 42, 40, 255), width=8)
        ell(d, [280, 316, 360, 412], (88, 42, 40, 255), width=8)
        d.line([p(hx + 42), p(hy - 60), p(hx + 58), p(hy - 104)], fill=(48, 24, 22, 255), width=p(11))
        d.line([p(hx + 70), p(hy - 54), p(hx + 98), p(hy - 88)], fill=(48, 24, 22, 255), width=p(9))

    # Shading and blood.
    img = add_shading(img, [
        ('e', [150, 250, 300, 388], (0, 0, 0, 55)),
        ('e', [170, 190, 300, 250], (255, 255, 255, 28)),
        ('p', [(140, 350), (230, 350), (210, 430), (120, 414)], (0, 0, 0, 40)),
    ])
    img = overlay(img, lambda sd: (
        sd.ellipse(box([170, 330, 208, 362]), fill=(92, 16, 18, 140)),
        sd.ellipse(box([300, 382, 330, 402]), fill=(92, 16, 18, 120)),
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
        d.arc(box([94, 128, 142, 172]), 0, 180, fill=ink, width=p(5))
        rr(d, [80, 94, 104, 108], 3, metal_hi, width=3)
        rr(d, [58, 118, 92, 130], 3, accent, width=3)
        d.rectangle(box([188, 104, 206, 110]), fill=metal_hi)
    elif kind == 'ak47':
        poly(d, [(14, 112), (84, 108), (92, 150), (26, 160)], wood, width=7)
        rr(d, [78, 104, 178, 146], 7, metal, width=7)
        rr(d, [170, 106, 224, 142], 6, wood, width=6)
        d.rectangle(box([222, 116, 252, 128]), fill=dark, outline=ink, width=p(4))
        poly(d, [(112, 142), (158, 142), (146, 208), (104, 204)], dark, width=6)
        d.line([p(90), p(116), p(166), p(116)], fill=metal_hi, width=p(5))
        d.line([p(190), p(100), p(196), p(112)], fill=dark, width=p(6))
        d.rectangle(box([232, 112, 246, 120]), fill=accent)
    elif kind == 'awm':
        poly(d, [(16, 112), (98, 106), (110, 156), (26, 168)], (52, 74, 56, 255), width=7)
        rr(d, [96, 104, 192, 144], 7, metal, width=7)
        rr(d, [188, 114, 250, 128], 4, dark, width=5)
        rr(d, [112, 82, 174, 108], 9, dark, width=6)
        ell(d, [122, 84, 140, 106], metal_hi, width=3)
        ell(d, [150, 84, 168, 106], metal_hi, width=3)
        d.line([p(182), p(132), p(206), p(158)], fill=metal_hi, width=p(6))
        d.line([p(150), p(146), p(150), p(196)], fill=dark, width=p(5))
        d.line([p(132), p(196), p(162), p(196)], fill=dark, width=p(5))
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
        d.line([p(22), p(118), p(54), p(118)], fill=dark, width=p(6))
        d.line([p(22), p(118), p(22), p(150)], fill=dark, width=p(6))
        d.line([p(22), p(150), p(54), p(146)], fill=dark, width=p(6))
        d.line([p(62), p(122), p(150), p(122)], fill=metal_hi, width=p(5))
        d.rectangle(box([70, 138, 94, 146]), fill=accent)
    elif kind == 'mp5':
        rr(d, [54, 108, 184, 146], 10, metal, width=7)
        rr(d, [178, 116, 222, 132], 4, dark, width=5)
        poly(d, [(116, 142), (158, 142), (150, 200), (112, 194)], dark, width=6)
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
           (168, 112, 72, 255), (108, 68, 42, 255), (48, 54, 68, 255),
           (226, 178, 132, 255), (62, 44, 30, 255), (246, 196, 69, 255),
           cap=(150, 86, 52, 255))
    player(os.path.join(CHAR_OUT, 'player_soldier.png'),
           (94, 120, 74, 255), (56, 76, 46, 255), (42, 50, 46, 255),
           (222, 172, 124, 255), (54, 40, 28, 255), (246, 196, 69, 255),
           helmet=(66, 84, 54, 255))
    player(os.path.join(CHAR_OUT, 'player_woman.png'),
           (164, 74, 92, 255), (102, 42, 56, 255), (48, 50, 62, 255),
           (232, 186, 142, 255), (96, 52, 34, 255), (255, 212, 224, 255),
           ponytail=True, smg=True)
    player(os.path.join(CHAR_OUT, 'player_blue.png'),
           (70, 108, 168, 255), (42, 68, 114, 255), (40, 48, 64, 255),
           (214, 164, 118, 255), (42, 36, 30, 255), (92, 200, 255, 255),
           cap=(42, 64, 100, 255), hood=True)

    zombie(os.path.join(CHAR_OUT, 'zombie_normal.png'),
           (148, 176, 128, 255), (88, 104, 82, 255), (98, 110, 86, 255))
    zombie(os.path.join(CHAR_OUT, 'zombie_runner.png'),
           (176, 172, 140, 255), (150, 60, 48, 255), (94, 66, 54, 255), runner=True)
    zombie(os.path.join(CHAR_OUT, 'zombie_armored.png'),
           (158, 172, 154, 255), (80, 88, 94, 255), (98, 106, 110, 255), armored=True)
    zombie(os.path.join(CHAR_OUT, 'zombie_brute.png'),
           (154, 126, 100, 255), (104, 72, 50, 255), (92, 66, 50, 255), bulky=1.3)
    zombie(os.path.join(CHAR_OUT, 'zombie_spitter.png'),
           (132, 164, 112, 255), (70, 92, 60, 255), (84, 104, 70, 255), bloated=True)
    zombie(os.path.join(CHAR_OUT, 'zombie_screamer.png'),
           (206, 184, 184, 255), (98, 66, 78, 255), (118, 82, 92, 255), screamer=True)
    zombie(os.path.join(CHAR_OUT, 'zombie_boss.png'),
           (138, 76, 66, 255), (78, 38, 36, 255), (82, 46, 42, 255), bulky=1.2, boss=True)

    for kind in ['pistol', 'ak47', 'awm', 'minigun', 'mp40', 'mp5', 'rpg7', 'shotgun']:
        weapon(os.path.join(WEAPON_OUT, f'weapon_{kind}.png'), kind)

    print('generated', len(os.listdir(CHAR_OUT)), 'character files and', len(os.listdir(WEAPON_OUT)), 'weapon files')
