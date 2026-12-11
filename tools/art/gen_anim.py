#!/usr/bin/env python3
"""Animation frames for the Left 4 Galta zombie kit.

Same vector geometry, palette, ink width and safe circle as
../designer/gen_art.py. The only change is that the limb/body anchors take a
small pose offset; colours, primitives and z-order are untouched.

Frames are drawn at 4x and reduced with LANCZOS exactly like gen_art.py.
Every frame is auto-fitted inside the 219.5 px safe radius (never upscaled).

Run:  python3 gen_anim.py
"""
from __future__ import annotations

import json
import math
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
DESIGNER = HERE
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))

import gen_art as G  # noqa: E402
from svg_scene import mark  # noqa: E402
from gen_art import (  # noqa: E402
    BLOOD, BONE, ENEMY, ENEMY_KIT, INK, TEETH, canvas, _p, _pts,
    cel, claw, dot, ell, limb, poly, rrect, teeth, tri,
)

FRAMES = os.path.join(HERE, 'frames')
SHEETS = os.path.join(HERE, 'sheets')
S = 512
SS = G.SS
SAFE = 219.5
KEYS = ['normal', 'runner', 'armored', 'brute', 'spitter', 'screamer', 'boss']
STATES = ('walk', 'attack', 'death')
FPS = {'walk': 8, 'attack': 10, 'death': 8}
DEATH_HOLD = 3


# ------------------------------------------------------------------ poses ---
def pose(**kw):
    p = dict(body_dx=0.0, body_dy=0.0, torso_sy=1.0, stride=0.0,
             leg_splay=0.0, leg_fold=0.0, arm_lunge=0.0, arm_splay=0.0,
             claw=1.0, head_dx=0.0, head_dy=0.0, head_rot=0.0)
    p.update(kw)
    return p


def walk_poses():
    """4-frame cycle: right contact, pass, left contact, pass."""
    out = []
    for i in range(4):
        a = i * math.pi / 2
        out.append(pose(
            stride=round(math.cos(a), 3),
            body_dy=round(math.sin(a) * 6.0, 2),
            body_dx=round(math.sin(a * 2) * 1.5, 2),
            arm_lunge=round(-math.cos(a) * 8.0, 2),
        ))
    return out


ATTACK = [
    pose(body_dx=-8, arm_lunge=-15, arm_splay=6, head_dx=-5,
         stride=.30, torso_sy=1.01, claw=1.08),
    # the claws converge in front of the head: a long reach without leaving
    # the safe circle, and a two-handed pounce read from above
    pose(body_dx=8, arm_lunge=10, arm_splay=-30, head_dx=11,
         stride=.55, torso_sy=.95, claw=1.15),
    pose(body_dx=2, arm_lunge=4, arm_splay=-6, head_dx=2, stride=.15, claw=1.02),
]

DEATH = [
    # hit: knocked back, head snaps down
    pose(body_dx=-6, body_dy=4, torso_sy=.99, stride=.20,
         arm_lunge=-6, arm_splay=5, head_dx=-6, head_dy=9, claw=1.05),
    # buckle: knees give, torso folds
    pose(body_dx=-4, body_dy=14, torso_sy=.86, stride=.05,
         leg_splay=6, leg_fold=.18, arm_lunge=2, arm_splay=12,
         head_dx=14, head_dy=16, head_rot=6),
    # falling: flat, head thrown forward, legs sprawl
    pose(body_dx=4, body_dy=18, torso_sy=.64, leg_splay=8, leg_fold=.45,
         arm_lunge=-4, arm_splay=16, head_dx=28, head_dy=12, claw=.9, head_rot=14),
    # corpse: long, flat, limbs settled. Held.
    pose(body_dx=6, body_dy=20, torso_sy=.50, leg_splay=8, leg_fold=.66,
         arm_lunge=-12, arm_splay=10, head_dx=34, head_dy=10, claw=.55, head_rot=22),
]


# ------------------------------------------------------------------ parts ---
def legs_anim(d, pants, pants_d, spread=1.0, thick=1.0,
              stride=0.0, splay=0.0, fold=0.0):
    """Same two capsules as gen_art.legs(); boots move, hips do not.

    The safe circle leaves almost no room behind the trailing boot, so the
    back swing is short and tucks inward, while the front swing is long. The
    two boots still separate by ~48 px at the extremes.
    """
    mark('legs')
    y0 = 214 * spread

    def swing(s, fwd, back):
        return s * fwd if s > 0 else s * back

    for out, s in ((-1, stride), (1, -stride)):
        # splay is measured away from the centre line, fold retracts the foot
        kx = swing(s, 18, 7)
        ax = swing(s, 28, 9)
        bx = swing(s, 36, 10)
        tuck = -out * 12 * max(0.0, -s)  # trailing boot steps in behind the body
        hip_y = y0 if out < 0 else 512 - y0
        knee = (140 + kx, hip_y + out * 26 + out * splay * .45)
        ankle = (108 + ax, hip_y + out * 34 + out * splay * .95 + tuck * .5)
        boot = (92 + (thick - 1) * 22 + bx,
                hip_y + out * 38 + out * splay * 1.08 + tuck)
        if fold:
            knee = (knee[0] + 34 * fold, knee[1])
            ankle = (ankle[0] + 56 * fold, ankle[1])
            boot = (boot[0] + 62 * fold, boot[1])
        limb(d, [(188, hip_y), knee, ankle], 46 * thick, pants, pants_d)
        limb(d, [ankle, boot], 42 * thick, (32, 38, 48, 255))


def body_of(pose_, ty):
    return ty + pose_['body_dy']


def tr(pose_, x, y, ty):
    """Torso-space point -> posed point (Y squash about the torso centre)."""
    return (x + pose_['body_dx'], ty + pose_['body_dy'] + (y - ty) * pose_['torso_sy'])


def draw_head(d, key, e, kit, hx2, hy2):
    """Head block from gen_art.zombie(), drawn at a posed centre."""
    skin, shade = e['skin'], e['dark']
    hr = kit['head'][2]

    if key == 'screamer':
        for i in range(7):
            a = math.radians(128 + i * 17)
            x1 = hx2 + math.cos(a) * (hr - 14)
            y1 = hy2 + math.sin(a) * (hr - 14)
            x2 = hx2 + math.cos(a) * (hr + 88 + (i % 3) * 14)
            y2 = hy2 + math.sin(a) * (hr + 88 + (i % 3) * 14)
            limb(d, [(x1, y1), (x2, y2)], 18, (44, 33, 43, 255), (28, 21, 30, 255), ow=6)
    cel(d, hx2, hy2, hr, hr, skin, shade, e['skin'], w=12)
    poly(d, [(hx2 + 16, hy2 - 30), (hx2 + 52, hy2 - 18), (hx2 + 50, hy2 + 20),
             (hx2 + 14, hy2 + 30)], shade, w=6)
    if key == 'spitter':
        d.ellipse((_p(hx2 + 22), _p(hy2 - 6), _p(hx2 + 48), _p(hy2 + 22)),
                  fill=(48, 22, 14, 255), outline=INK, width=_p(5))
        dot(d, hx2 + 34, hy2 + 10, 6, (186, 226, 70, 255))
    elif key == 'screamer':
        d.ellipse((_p(hx2 + 18), _p(hy2 - 20), _p(hx2 + 54), _p(hy2 + 22)),
                  fill=(44, 16, 22, 255), outline=INK, width=_p(6))
        for i in range(3):
            d.rectangle((_p(hx2 + 26 + i * 9), _p(hy2 - 14),
                         _p(hx2 + 30 + i * 9), _p(hy2 - 2)), fill=TEETH)
    else:
        d.line(_pts([(hx2 + 24, hy2 + 12), (hx2 + 48, hy2 + 10)]),
               fill=(38, 14, 16, 255), width=_p(6))
        teeth(d, hx2 + 28, hy2 + 12, 7)
    for sign in (-1, 1):
        dot(d, hx2 + 22, hy2 + sign * 24, 11, (232, 56, 48, 255))
        d.ellipse((_p(hx2 + 11), _p(hy2 + sign * 24 - 11),
                   _p(hx2 + 33), _p(hy2 + sign * 24 + 11)),
                  outline=INK, width=_p(4))
        dot(d, hx2 + 19, hy2 + sign * 24 - 3, 3, (255, 246, 218, 255))
    d.line(_pts([(hx2 - 8, hy2 - hr + 12), (hx2 + 30, hy2 - hr + 20)]),
           fill=INK, width=_p(6))

    if kit['head_gear'] == 'helmet':
        d.chord((_p(hx2 - hr - 6), _p(hy2 - hr - 8), _p(hx2 + hr + 2), _p(hy2 + hr + 2)),
                92, 348, fill=(94, 108, 122, 255), outline=INK, width=_p(11))
        poly(d, [(hx2 + 34, hy2 - 56), (hx2 + 56, hy2 - 44), (hx2 + 58, hy2 + 44),
                 (hx2 + 34, hy2 + 56)], (66, 78, 90, 255), w=7)
        rrect(d, hx2 + 20, hy2 + 40, hx2 + 52, hy2 + 54, 5, (44, 54, 64, 255),
              ink=INK, w=5)

    if key == 'boss':
        tri(d, (hx2 - 10, hy2 - hr + 6), (hx2 + 22, hy2 - hr - 26),
            (hx2 + 30, hy2 - hr + 14), BONE, w=7)
        tri(d, (hx2 - 10, hy2 + hr - 6), (hx2 + 22, hy2 + hr + 26),
            (hx2 + 30, hy2 + hr - 14), BONE, w=7)


def zombie_frame(key, p):
    e = ENEMY[key]
    kit = ENEMY_KIT[key]
    skin, shade = e['skin'], e['dark']
    tx, ty, trx, try_ = kit['torso']
    bdx, bdy = p['body_dx'], p['body_dy']
    tx2, ty2 = tx + bdx, ty + bdy
    # the heavy archetypes keep more body under them: a brute or boss corpse
    # is a mound, not a pancake, and its shoulder balls stay full size
    sy = max(p['torso_sy'], .80) if key in ('brute', 'boss') else p['torso_sy']
    try2 = try_ * sy

    img = canvas()
    d = ImageDraw.Draw(img)

    legs_anim(d, shade, e['cloth_d'], spread=kit['legs'],
              thick=1.4 if key == 'brute' else 1.0,
              stride=p['stride'], splay=p['leg_splay'], fold=p['leg_fold'])

    mark('body')
    if key == 'boss':
        for ang, ln in ((144, 58), (160, 70), (178, 74), (196, 70), (214, 58)):
            a = math.radians(ang)
            bx, by = tx2 + math.cos(a) * (trx - 6), ty2 + math.sin(a) * (try2 - 6)
            tipx = tx2 + math.cos(a) * (trx + ln)
            tipy = ty2 + math.sin(a) * (try2 + ln * sy)
            nx, ny = -math.sin(a), math.cos(a)
            tri(d, (bx + nx * 19, by + ny * 19), (tipx, tipy),
                (bx - nx * 19, by - ny * 19), BONE, w=7)

    if key == 'spitter':
        cel(d, 276 + bdx, ty2, 104, 100 * sy,
            (172, 208, 88, 255), (118, 156, 50, 255),
            (196, 226, 116, 255), w=13)
        for px_, py_, pr_ in ((258, 214, 15), (290, 292, 17), (296, 220, 10)):
            px, py = tr(p, px_, py_, ty)
            dot(d, px, py, pr_, (112, 148, 48, 255))

    cel(d, tx2, ty2, trx, try2, skin, shade, e['skin'], w=14)

    # torn shirt: y offsets live in torso space so the squash is uniform
    p1 = tr(p, tx - trx + 18, ty - try_ * .7, ty)
    p2 = tr(p, tx + trx - 30, ty - try_ * .8, ty)
    p3 = tr(p, tx + trx - 48, ty - try_ * .1, ty)
    p4 = tr(p, tx - trx + 10, ty - try_ * .15, ty)
    poly(d, [p1, p2, p3, p4], e['cloth'], w=7)
    q1 = tr(p, tx - trx + 24, ty + try_ * .35, ty)
    q2 = tr(p, tx + trx - 34, ty + try_ * .42, ty)
    q3 = tr(p, tx + trx - 56, ty + try_ * .9, ty)
    q4 = tr(p, tx - trx + 16, ty + try_ * .82, ty)
    poly(d, [q1, q2, q3, q4], e['cloth_d'], w=7)

    if key == 'armored':
        rrect(d, tx2 - 62, ty2 - 116 * sy,
              tx2 + 60, ty2 - 74 * sy, 12, (124, 140, 154, 255), w=9)
        rrect(d, tx2 - 62, ty2 + 74 * sy,
              tx2 + 60, ty2 + 116 * sy, 12, (124, 140, 154, 255), w=9)
        sh1 = tr(p, 318, 292, ty)
        sh2 = tr(p, 404, 312, ty)
        sh3 = tr(p, 396, 386, ty)
        sh4 = tr(p, 310, 366, ty)
        poly(d, [sh1, sh2, sh3, sh4], (86, 100, 114, 255), w=11)
        i1 = tr(p, 330, 306, ty)
        i2 = tr(p, 390, 320, ty)
        i3 = tr(p, 382, 372, ty)
        i4 = tr(p, 322, 358, ty)
        poly(d, [i1, i2, i3, i4], (130, 148, 162, 255), w=7)
        l1 = tr(p, 352, 322, ty)
        l2 = tr(p, 352, 364, ty)
        d.line(_pts([l1, l2]), fill=(52, 62, 72, 255), width=_p(8))

    if key == 'brute':
        cel(d, tx2 - 34, ty2 - 92 * sy, 58, 54 * max(.9, sy),
            skin, shade, e['cloth'], w=11)
        cel(d, tx2 - 34, ty2 + 92 * sy, 58, 54 * max(.9, sy),
            skin, shade, e['cloth'], w=11)
    if key == 'boss':
        cel(d, tx2 - 4, ty2 - 86 * sy, 54, 48 * max(1.0, sy),
            e['cloth'], e['cloth_d'], shade, w=10)
        cel(d, tx2 - 4, ty2 + 86 * sy, 54, 48 * max(1.0, sy),
            e['cloth'], e['cloth_d'], shade, w=10)

    # arms: shoulder follows the body, the hand takes the full lunge/splay
    mark('arms')
    for i, ((asx, asy), (ex, ey), (hx, hy), aw) in enumerate(kit['arms']):
        if key == 'armored' and asy > ty:
            continue
        out = -1 if asy < ty else 1
        sx2, sy2 = asx + bdx, asy + bdy
        ex2 = ex + bdx + p['arm_lunge'] * .45
        ey2 = ey + bdy + out * p['arm_splay'] * .45
        hx2 = hx + bdx + p['arm_lunge']
        hy2 = hy + bdy + out * p['arm_splay']
        limb(d, [(sx2, sy2), (ex2, ey2), (hx2, hy2)], aw, skin, shade)
        claw(d, hx2, hy2, skin, shade, inward=(key == 'screamer'),
             scale=(1.3 if key in ('brute', 'boss') else 1.0) * p['claw'])

    # head is drawn on its own layer so the death frames can roll it aside
    # without breaking the same z-order (head above arms, above torso)
    hx, hy, hr = kit['head']
    hx2 = hx + bdx + p['head_dx']
    hy2 = hy + bdy + p['head_dy']
    head_layer = canvas()
    hd = ImageDraw.Draw(head_layer)
    rot = p['head_rot'] * (.55 if key == 'screamer' else 1.0)
    mark('head', rotate=(rot, _p(hx2), _p(hy2)))
    draw_head(hd, key, e, kit, hx2, hy2)
    if rot:
        head_layer = head_layer.rotate(
            rot, resample=Image.Resampling.BICUBIC, center=(_p(hx2), _p(hy2)))
    img.alpha_composite(head_layer)

    mark('details')
    if key == 'normal':
        n1 = tr(p, tx - 20, ty - 24, ty)
        n2 = tr(p, tx + 14, ty - 16, ty)
        n3 = tr(p, tx + 2, ty + 16, ty)
        d.line(_pts([n1, n2, n3]), fill=(92, 106, 78, 255), width=_p(6))
    if key == 'runner':
        b1 = tr(p, 170, 300, ty)
        b2 = tr(p, 100, 330, ty)
        b3 = tr(p, 134, 262, ty)
        tri(d, b1, b2, b3, e['cloth'], w=7)
        r1 = tr(p, 176, 288, ty)
        r2 = tr(p, 208, 296, ty)
        d.line(_pts([r1, r2]), fill=BLOOD, width=_p(7))
    if key == 'boss':
        tri(d, (hx2 - 10, hy2 - hr + 6), (hx2 + 22, hy2 - hr - 26),
            (hx2 + 30, hy2 - hr + 14), BONE, w=7)
        tri(d, (hx2 - 10, hy2 + hr - 6), (hx2 + 22, hy2 + hr + 26),
            (hx2 + 30, hy2 + hr - 14), BONE, w=7)

    return img


# --------------------------------------------------------------- raster ---
def max_radius(img):
    a = img.getchannel('A')
    px = a.load()
    c = img.width / 2
    worst = 0.0
    for y in range(img.height):
        row = y - c
        for x in range(img.width):
            if px[x, y] > 8:
                r = math.hypot(x - c, row)
                if r > worst:
                    worst = r
    return worst


def fit(img, scale=None):
    """Downsample 4x art. One scale per texture keeps the frames from pulsing."""
    if scale is None:
        out = img.resize((S, S), Image.Resampling.LANCZOS)
        r = max_radius(out)
        scale = min(1.0, (SAFE - 1.0) / r) if r > SAFE - 0.5 else 1.0
    if scale >= 1.0:
        return img.resize((S, S), Image.Resampling.LANCZOS)
    n = max(1, int(round(S * scale)))
    small = img.resize((n, n), Image.Resampling.LANCZOS)
    out = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    out.paste(small, ((S - n) // 2, (S - n) // 2))
    return out


def bbox_height(img):
    b = img.getchannel('A').getbbox()
    return b[3] - b[1]


def edge_alpha(img):
    a = img.getchannel('A')
    px = a.load()
    return max([px[x, 0] for x in range(S)] + [px[x, S - 1] for x in range(S)] +
               [px[0, y] for y in range(S)] + [px[S - 1, y] for y in range(S)])


def frame_images(key):
    """Render one archetype at the exact scale main() ships.

    Returns (frames, max_radius_before_fit, scale) where frames is a list of
    (state, index, 512px image).  The exporter and main() share this so the
    editable source cannot drift from the raster.
    """
    big, sizes = [], []
    states = (('walk', walk_poses()), ('attack', ATTACK), ('death', DEATH))
    for state, poses in states:
        for p in poses:
            im = zombie_frame(key, p)
            small = im.resize((S, S), Image.Resampling.LANCZOS)
            big.append(im)
            sizes.append(max_radius(small))
    scale = min(1.0, (SAFE - 1.0) / max(sizes))
    frames, n = [], 0
    for state, poses in states:
        for i, _p_ in enumerate(poses):
            frames.append((state, i, fit(big[n], scale)))
            n += 1
    return frames, max(sizes), scale


def main():
    os.makedirs(FRAMES, exist_ok=True)
    os.makedirs(SHEETS, exist_ok=True)
    manifest = {
        '_note': ('Frames are 512x512 RGBA, facing +X, drawn by gen_anim.py from the '
                  'same geometry as designer/gen_art.py. death holds on the last '
                  'index (see deathHold) until the corpse is removed.'),
        'frameSize': S,
        'facing': '+X',
        'safeRadius': SAFE,
        'walkFps': 8, 'attackFps': 10, 'deathFps': 8,
        'deathHold': DEATH_HOLD,
    }
    stats = {}
    for key in KEYS:
        tex = f'zombie_{key}'
        d = os.path.join(FRAMES, tex)
        os.makedirs(d, exist_ok=True)
        manifest[tex] = {}
        stats[key] = {}
        frames, maxr, scale = frame_images(key)
        print(f'{tex:20s} frames={len(frames)} maxr={maxr:.1f} scale={scale:.3f}')
        for state in STATES:
            files = []
            for st, index, img in frames:
                if st != state:
                    continue
                name = f'zombie_{key}_{state}_{index}.png'
                img.save(os.path.join(d, name))
                files.append(f'{tex}/{name}')
                h = bbox_height(img)
                stats[key].setdefault(state, []).append(h)
                r = max_radius(img)
                assert r <= SAFE and edge_alpha(img) == 0, (key, state, index, r)
            manifest[tex][state] = files
            manifest[tex][f'{state}Fps'] = FPS[state]
        manifest[tex]['deathHold'] = DEATH_HOLD
        print(f'{tex:20s} walk={stats[key]["walk"]} attack={stats[key]["attack"]} '
              f'death={stats[key]["death"]}')

    with open(os.path.join(HERE, 'zombie_anim.json'), 'w') as f:
        json.dump(manifest, f, indent=2)
        f.write('\n')
    print('wrote zombie_anim.json')


if __name__ == '__main__':
    main()
