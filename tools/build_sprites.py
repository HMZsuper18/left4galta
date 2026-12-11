#!/usr/bin/env python3
"""Rebuild the runtime PNGs/atlases from the handoff sprite tree.

    python3 tools/build_sprites.py              # pack existing frame PNGs
    python3 tools/build_sprites.py --from-svg    # rasterise the SVG edits first

The second form is the artist loop: edit a frame in VectorCraft, save it back
over the same SVG, run this command, launch the game.  Canvas size comes from
the sprite.json next to the frames.
"""
from __future__ import annotations

import argparse
import json
import os
import sys

import cairosvg

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

from export_sprites import (  # noqa: E402
    SPRITES, Writer, contact_sheet, copy_runtime, pack_atlases,
)


def rasterise() -> int:
    count = 0
    for folder, dirs, files in os.walk(SPRITES):
        dirs[:] = [d for d in dirs if d not in ('parts', 'runtime')]
        if 'sprite.json' not in files:
            continue
        with open(os.path.join(folder, 'sprite.json'), encoding='utf-8') as f:
            meta = json.load(f)
        width, height = meta['canvas']
        for name in files:
            if not name.endswith('.svg'):
                continue
            svg = os.path.join(folder, name)
            png = os.path.join(folder, name[:-4] + '.png')
            cairosvg.svg2png(url=svg, write_to=png,
                             output_width=width, output_height=height)
            count += 1
    return count


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument('--from-svg', action='store_true',
                        help='rasterise every frame SVG over its PNG first')
    args = parser.parse_args()

    if args.from_svg:
        print(f'rasterised {rasterise()} frames from SVG')

    w = Writer(force=True)
    copy_runtime(w)
    pack_atlases(w)
    contact_sheet(w)
    print(f'packed runtime assets ({w.written} files)')


if __name__ == '__main__':
    main()
