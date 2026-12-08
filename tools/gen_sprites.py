#!/usr/bin/env python3
"""Generate high-resolution, directional top-down player and zombie sprites.

The previous placeholder art was 33x43, so it blurred when scaled and had no
readable facing. These are 160x160, draw facing +x (matching the game's angle
convention), and keep the zombie mostly desaturated so the per-type tint works.
"""
from PIL import Image, ImageDraw
import os

OUT = os.path.join(os.path.dirname(os.path.dirname(__file__)), 'assets', 'sprites', 'characters')
S = 160


def outline(draw, shape, fill, width=5, ink=(21, 26, 33, 255)):
    draw.rounded_rectangle(shape, radius=12, fill=fill, outline=ink, width=width)
    return shape


def player(path, shirt, shirt_dark, helmet=None, hair=(58, 40, 30, 255), skin=(226, 178, 132, 255)):
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    ink = (20, 24, 30, 255)
    pants = (44, 50, 64, 255)

    # legs, behind the torso
    d.rounded_rectangle([34, 56, 62, 80], radius=9, fill=pants, outline=ink, width=4)
    d.rounded_rectangle([34, 80, 62, 104], radius=9, fill=pants, outline=ink, width=4)
    # boots
    d.rounded_rectangle([30, 66, 44, 78], radius=5, fill=(28, 32, 40, 255))
    d.rounded_rectangle([30, 82, 44, 94], radius=5, fill=(28, 32, 40, 255))

    # backpack
    d.rounded_rectangle([44, 60, 72, 100], radius=12, fill=shirt_dark, outline=ink, width=4)

    # torso
    d.ellipse([54, 48, 124, 112], fill=shirt, outline=ink, width=5)
    # shoulder shading + vest straps
    d.ellipse([62, 54, 108, 84], fill=(255, 255, 255, 40))
    d.line([74, 54, 80, 106], fill=(28, 34, 44, 210), width=7)
    d.line([94, 52, 100, 108], fill=(28, 34, 44, 210), width=7)

    # arms toward the gun
    d.line([104, 62, 130, 70], fill=shirt, width=18)
    d.line([104, 98, 130, 90], fill=shirt, width=18)
    d.line([104, 62, 130, 70], fill=ink, width=2)
    d.line([104, 98, 130, 90], fill=ink, width=2)
    # gloves
    d.ellipse([124, 62, 140, 78], fill=(38, 42, 52, 255), outline=ink, width=3)
    d.ellipse([124, 82, 140, 98], fill=(38, 42, 52, 255), outline=ink, width=3)

    # rifle pointing +x
    d.rounded_rectangle([118, 73, 152, 87], radius=4, fill=(52, 58, 68, 255), outline=ink, width=3)
    d.rectangle([150, 76, 162, 84], fill=(30, 34, 42, 255))
    d.rectangle([124, 76, 146, 79], fill=(92, 100, 112, 255))

    # head: hair cap with the face toward +x
    d.ellipse([92, 55, 132, 95], fill=hair, outline=ink, width=4)
    d.ellipse([108, 59, 136, 91], fill=skin)
    d.ellipse([114, 66, 120, 72], fill=(60, 44, 34, 255))
    if helmet:
        d.chord([90, 50, 136, 96], start=180, end=360, fill=helmet, outline=ink, width=4)
        d.line([92, 73, 134, 73], fill=(30, 36, 30, 160), width=3)

    img.save(path)


def zombie(path):
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    ink = (18, 22, 26, 255)
    body = (196, 196, 196, 255)
    dark = (142, 142, 142, 255)

    # legs
    d.rounded_rectangle([34, 54, 62, 78], radius=9, fill=dark, outline=ink, width=4)
    d.rounded_rectangle([34, 82, 62, 106], radius=9, fill=dark, outline=ink, width=4)
    # hunched torso
    d.ellipse([50, 52, 122, 108], fill=body, outline=ink, width=5)
    # torn shirt patches
    d.polygon([(62, 58), (86, 66), (70, 86)], fill=dark)
    d.polygon([(94, 92), (116, 84), (110, 104)], fill=dark)
    # exposed ribs
    d.line([70, 78, 92, 84], fill=(120, 120, 120, 255), width=3)
    d.line([72, 88, 94, 92], fill=(120, 120, 120, 255), width=3)

    # arms reaching +x
    d.line([102, 66, 142, 58], fill=body, width=15)
    d.line([102, 96, 142, 104], fill=body, width=15)
    d.line([102, 66, 142, 58], fill=ink, width=2)
    d.line([102, 96, 142, 104], fill=ink, width=2)
    d.ellipse([136, 50, 152, 66], fill=dark, outline=ink, width=3)
    d.ellipse([136, 96, 152, 112], fill=dark, outline=ink, width=3)

    # head with a forward jaw
    d.ellipse([92, 56, 130, 94], fill=body, outline=ink, width=4)
    d.ellipse([114, 66, 136, 86], fill=(214, 214, 214, 255), outline=ink, width=3)
    d.line([122, 72, 132, 76], fill=ink, width=3)
    d.line([122, 82, 132, 78], fill=ink, width=3)
    img.save(path)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    player(os.path.join(OUT, 'player_soldier.png'), (94, 120, 74, 255), (58, 78, 48, 255), helmet=(66, 84, 54, 255))
    player(os.path.join(OUT, 'player_survivor.png'), (168, 112, 72, 255), (112, 72, 44, 255), hair=(64, 46, 32, 255))
    player(os.path.join(OUT, 'player_woman.png'), (160, 74, 88, 255), (104, 44, 56, 255), hair=(92, 56, 40, 255))
    player(os.path.join(OUT, 'player_blue.png'), (70, 108, 168, 255), (44, 70, 116, 255), helmet=(42, 64, 100, 255))
    zombie(os.path.join(OUT, 'zombie.png'))
    for name in ('player_soldier', 'player_survivor', 'player_woman', 'player_blue', 'zombie'):
        print(name, Image.open(os.path.join(OUT, name + '.png')).size)
