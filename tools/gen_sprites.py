#!/usr/bin/env python3
"""Generate original top-down chibi survivor and zombie sprites.

The Bon Bon mini-game was used only as a layout/style reference. These shapes
are drawn from scratch at 4x and downsampled to 256 px so they stay readable
when the game scales them to roughly 56 px.
"""
from __future__ import annotations

import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(__file__)), 'assets', 'sprites', 'characters')
S = 256
SS = 4
INK = (16, 20, 24, 255)


def _p(v: float) -> int:
    return int(round(v * SS))


def _box(box):
    return tuple(_p(v) for v in box)


def new_canvas():
    return Image.new('RGBA', (S * SS, S * SS), (0, 0, 0, 0))


def finish(img, path):
    img = img.resize((S, S), Image.Resampling.LANCZOS)
    img.save(path)


def ell(d, box, fill, outline=INK, width=7, outline_alpha=255):
    d.ellipse(_box(box), fill=fill, outline=outline, width=_p(width))


def rrect(d, box, radius, fill, outline=INK, width=7):
    d.rounded_rectangle(_box(box), radius=_p(radius), fill=fill, outline=outline, width=_p(width))


def poly(d, pts, fill, outline=INK, width=6):
    sp = [(_p(x), _p(y)) for x, y in pts]
    d.polygon(sp, fill=fill)
    if outline and width:
        d.line(sp + [sp[0]], fill=outline, width=_p(width), joint='curve')


def limb(d, pts, fill, width=17, outline=INK, ow=6):
    sp = [(_p(x), _p(y)) for x, y in pts]
    if outline:
        d.line(sp, fill=outline, width=_p(width + ow * 2), joint='curve')
    d.line(sp, fill=fill, width=_p(width), joint='curve')


def claw(d, x, y, fill, tip=(236, 232, 218, 255)):
    for i in range(3):
        yy = y - 8 + i * 8
        limb(d, [(x, yy), (x + 16, yy - 2)], tip, width=4, ow=2)


def player(path, shirt, shirt_dark, pants, skin, hair, helmet=None, cap=None, accent=None):
    img = new_canvas()
    d = ImageDraw.Draw(img)

    # Legs and boots, behind the torso.
    rrect(d, [56, 142, 100, 201], 18, pants, width=7)
    rrect(d, [96, 152, 140, 211], 18, pants, width=7)
    rrect(d, [48, 188, 88, 212], 8, (28, 33, 41, 255), width=5)
    rrect(d, [112, 198, 150, 220], 8, (28, 33, 41, 255), width=5)

    # Backpack.
    rrect(d, [49, 104, 99, 175], 20, shirt_dark, width=7)
    d.line([_p(57), _p(120), _p(57), _p(160)], fill=(0, 0, 0, 55), width=_p(5))
    d.rounded_rectangle(_box([61, 116, 86, 145]), radius=_p(7), fill=(0, 0, 0, 35))

    # Torso.
    ell(d, [76, 91, 174, 190], shirt, width=8)
    d.ellipse(_box([88, 100, 150, 140]), fill=(255, 255, 255, 28))
    # Vest / straps.
    d.line([_p(112), _p(94), _p(124), _p(184)], fill=(28, 34, 44, 235), width=_p(8))
    d.line([_p(143), _p(92), _p(151), _p(183)], fill=(28, 34, 44, 235), width=_p(8))
    d.line([_p(111), _p(136), _p(151), _p(138)], fill=(28, 34, 44, 180), width=_p(5))
    if accent:
        rrect(d, [116, 105, 137, 126], 5, accent, width=5)

    # Arms reaching toward the gun.
    limb(d, [(143, 109), (203, 121)], shirt, width=20, ow=7)
    limb(d, [(146, 165), (205, 149)], shirt, width=20, ow=7)
    # Gloves.
    ell(d, [195, 108, 219, 132], (38, 43, 52, 255), width=5)
    ell(d, [197, 138, 221, 162], (38, 43, 52, 255), width=5)

    # Rifle pointing +x.
    rrect(d, [180, 126, 249, 142], 5, (52, 58, 68, 255), width=5)
    d.rectangle(_box([245, 130, 256, 138]), fill=(28, 32, 40, 255))
    d.rectangle(_box([198, 130, 238, 133]), fill=(104, 114, 128, 255))
    rrect(d, [213, 140, 227, 153], 3, (38, 43, 52, 255), width=4)
    d.line([_p(188), _p(124), _p(207), _p(124)], fill=(28, 32, 40, 255), width=_p(6))

    # Head, facing +x.
    ell(d, [156, 55, 226, 125], hair, width=8)
    ell(d, [181, 66, 228, 113], skin, width=5)
    # Hair fringe / helmet.
    if helmet:
        d.chord(_box([153, 50, 229, 126]), 180, 360, fill=helmet, outline=INK, width=_p(7))
        d.line([_p(158), _p(86), _p(226), _p(86)], fill=(24, 30, 24, 180), width=_p(5))
        d.rectangle(_box([180, 80, 218, 92]), fill=(255, 255, 255, 30))
    elif cap:
        d.chord(_box([152, 50, 228, 124]), 180, 360, fill=cap, outline=INK, width=_p(7))
        d.rectangle(_box([207, 82, 235, 90]), fill=cap, outline=INK, width=_p(4))
    else:
        d.chord(_box([154, 52, 224, 122]), 190, 350, fill=hair, outline=INK, width=_p(6))
    # Eye and brow.
    d.ellipse(_box([203, 80, 211, 88]), fill=(36, 30, 26, 255))
    d.line([_p(199), _p(76), _p(212), _p(75)], fill=INK, width=_p(3))
    d.line([_p(204), _p(99), _p(218), _p(99)], fill=(120, 68, 58, 255), width=_p(3))
    # Ear.
    d.ellipse(_box([180, 84, 191, 97]), fill=skin, outline=INK, width=_p(3))

    # Mud / blood flecks.
    d.ellipse(_box([86, 166, 99, 177]), fill=(92, 42, 34, 120))
    d.ellipse(_box([132, 94, 141, 102]), fill=(92, 42, 34, 100))

    finish(img, path)


def zombie(path, skin, shirt, dark, lean=1.0, bulky=1.0, armored=False,
           bloated=False, screamer=False, boss=False):
    img = new_canvas()
    d = ImageDraw.Draw(img)

    # Legs.
    leg_w = 42 * bulky
    rrect(d, [52, 142, 52 + leg_w, 203], 16, dark, width=7)
    rrect(d, [93, 152, 93 + leg_w, 214], 16, dark, width=7)
    rrect(d, [45, 190, 80, 214], 7, (25, 28, 32, 255), width=5)

    # Hunched body.
    body_w = 104 * bulky
    body_h = 102 * (1.06 if bloated else 1.0)
    ell(d, [72, 88, 72 + body_w, 88 + body_h], skin, width=8)
    # Torn shirt.
    poly(d, [(82, 96), (128, 108), (98, 148)], shirt, width=5)
    poly(d, [(136, 168), (176, 150), (164, 190)], shirt, width=5)
    # Ribs / belly.
    if bloated:
        ell(d, [100, 130, 174, 192], (154, 190, 96, 255), width=5)
        d.ellipse(_box([116, 146, 158, 180]), fill=(196, 224, 108, 90))
        for i in range(3):
            d.ellipse(_box([110 + i * 18, 186, 118 + i * 18, 194]), fill=(154, 190, 96, 255))
    else:
        for i in range(3):
            d.line([_p(88), _p(118 + i * 12), _p(128), _p(122 + i * 12)], fill=(126, 126, 118, 180), width=_p(4))

    # Arms reaching +x.
    reach = 226 if not boss else 241
    limb(d, [(148, 111), (reach, 86 if not screamer else 72)], skin, width=int(17 * bulky), ow=7)
    limb(d, [(148, 168), (reach, 190)], skin, width=int(17 * bulky), ow=7)
    ell(d, [reach - 4, 76 if not screamer else 62, reach + 14, 98 if not screamer else 84], skin, width=4)
    ell(d, [reach - 4, 180, reach + 14, 202], skin, width=4)
    claw(d, reach + 6, 84 if not screamer else 70, skin)
    claw(d, reach + 6, 190, skin)

    # Head with a forward jaw.
    head_x = 178
    head_y = 86
    head_r = 34 if not boss else 40
    ell(d, [head_x - head_r, head_y - head_r, head_x + head_r, head_y + head_r], skin, width=8)
    # Long hair for the screamer.
    if screamer:
        for i in range(5):
            d.line([_p(head_x - 24 + i * 8), _p(head_y - 22), _p(head_x - 42 + i * 5), _p(head_y + 22)],
                   fill=(44, 32, 40, 255), width=_p(5))
    # Jaw.
    ell(d, [head_x + 5, head_y - 10, head_x + 40, head_y + 22], skin, width=5)
    # Eye(s).
    d.ellipse(_box([head_x + 12, head_y - 15, head_x + 22, head_y - 5]), fill=(232, 56, 48, 255))
    d.ellipse(_box([head_x + 15, head_y - 12, head_x + 19, head_y - 8]), fill=(255, 236, 190, 255))
    # Mouth.
    if screamer:
        ell(d, [head_x + 15, head_y + 2, head_x + 38, head_y + 24], (54, 20, 24, 255), width=3)
        for i in range(3):
            d.rectangle(_box([head_x + 20 + i * 6, head_y + 4, head_x + 22 + i * 6, head_y + 10]), fill=(240, 232, 210, 255))
    else:
        d.line([_p(head_x + 18), _p(head_y + 12), _p(head_x + 36), _p(head_y + 10)], fill=(54, 20, 24, 255), width=_p(4))
        for i in range(3):
            d.line([_p(head_x + 20 + i * 5), _p(head_y + 10), _p(head_x + 22 + i * 5), _p(head_y + 15)],
                   fill=(240, 232, 210, 255), width=_p(2))

    if armored:
        # Plates and helmet.
        rrect(d, [80, 94, 156, 154], 16, (120, 132, 148, 255), width=6)
        rrect(d, [90, 108, 146, 140], 10, (82, 94, 110, 255), width=4)
        d.chord(_box([head_x - 38, head_y - 40, head_x + 38, head_y + 32]), 180, 360,
                fill=(92, 104, 120, 255), outline=INK, width=_p(7))
        rrect(d, [head_x - 32, head_y - 12, head_x + 30, head_y + 2], 4, (58, 66, 78, 255), width=4)
        # Shield on the left arm.
        ell(d, [120, 158, 186, 214], (74, 84, 98, 255), width=6)
        ell(d, [132, 168, 174, 204], (110, 120, 136, 255), width=4)

    if boss:
        # Spikes and heavy shoulders.
        for i in range(4):
            x = 82 + i * 18
            poly(d, [(x, 92), (x + 10, 62), (x + 20, 92)], (72, 36, 34, 255), width=4)
        ell(d, [70, 100, 122, 156], (88, 42, 40, 255), width=6)
        ell(d, [130, 170, 182, 216], (88, 42, 40, 255), width=6)
        d.line([_p(184), _p(60), _p(194), _p(30)], fill=(48, 24, 22, 255), width=_p(7))
        d.line([_p(202), _p(62), _p(222), _p(36)], fill=(48, 24, 22, 255), width=_p(7))

    # Blood.
    d.ellipse(_box([96, 178, 120, 194]), fill=(92, 16, 18, 150))
    d.ellipse(_box([164, 196, 181, 207]), fill=(92, 16, 18, 130))

    finish(img, path)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    player(os.path.join(OUT, 'player_survivor.png'),
           (170, 112, 72, 255), (108, 68, 42, 255), (44, 50, 64, 255),
           (226, 178, 132, 255), (62, 44, 30, 255), cap=(154, 88, 54, 255),
           accent=(246, 196, 69, 255))
    player(os.path.join(OUT, 'player_soldier.png'),
           (94, 120, 74, 255), (56, 76, 46, 255), (40, 48, 44, 255),
           (222, 172, 124, 255), (54, 40, 28, 255), helmet=(66, 84, 54, 255),
           accent=(246, 196, 69, 255))
    player(os.path.join(OUT, 'player_woman.png'),
           (164, 74, 92, 255), (102, 42, 56, 255), (46, 48, 60, 255),
           (232, 186, 142, 255), (96, 52, 34, 255), accent=(255, 212, 224, 255))
    player(os.path.join(OUT, 'player_blue.png'),
           (70, 108, 168, 255), (42, 68, 114, 255), (38, 46, 62, 255),
           (214, 164, 118, 255), (42, 36, 30, 255), cap=(42, 64, 100, 255),
           accent=(92, 200, 255, 255))

    zombie(os.path.join(OUT, 'zombie_normal.png'),
           (148, 176, 128, 255), (88, 104, 82, 255), (98, 110, 86, 255))
    zombie(os.path.join(OUT, 'zombie_runner.png'),
           (176, 172, 140, 255), (150, 60, 48, 255), (94, 66, 54, 255), lean=1.0)
    zombie(os.path.join(OUT, 'zombie_armored.png'),
           (158, 172, 154, 255), (80, 88, 94, 255), (98, 106, 110, 255), armored=True)
    zombie(os.path.join(OUT, 'zombie_brute.png'),
           (154, 126, 100, 255), (104, 72, 50, 255), (92, 66, 50, 255), bulky=1.3)
    zombie(os.path.join(OUT, 'zombie_spitter.png'),
           (132, 164, 112, 255), (70, 92, 60, 255), (84, 104, 70, 255), bloated=True)
    zombie(os.path.join(OUT, 'zombie_screamer.png'),
           (206, 184, 184, 255), (98, 66, 78, 255), (118, 82, 92, 255), screamer=True)
    zombie(os.path.join(OUT, 'zombie_boss.png'),
           (138, 76, 66, 255), (78, 38, 36, 255), (82, 46, 42, 255), bulky=1.2, boss=True)

    for name in sorted(os.listdir(OUT)):
        if name.endswith('.png'):
            print(name, Image.open(os.path.join(OUT, name)).size)
