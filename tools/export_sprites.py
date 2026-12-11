#!/usr/bin/env python3
"""Export the sprite kit as layered SVG + exact PNG, in the handoff tree.

    assets/sprites/{type}/{name}/{keyframe}/001.svg
    assets/sprites/{type}/{name}/{keyframe}/001.png
    assets/sprites/{type}/{name}/{keyframe}/parts/{layer}.svg

The SVG is the editable file: every body part is a named group, so VectorCraft
opens it as separate layers.  The PNG is the exact raster the game ships and
the reference the artists can compare against.

Existing files are protected: if a file no longer matches the hash recorded in
assets/sprites/.sources.json it was edited by a person, and this script leaves
it alone unless --force is passed.  Runtime atlases are build outputs and are
always refreshed from the frame PNGs.

Run:  python3 tools/export_sprites.py
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import importlib.util
import io
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, 'art'))

import svg_scene as scene_lib  # noqa: E402

SPRITES = os.path.join(ROOT, 'assets', 'sprites')
RUNTIME = os.path.join(SPRITES, 'runtime')
DATA = os.path.join(ROOT, 'assets', 'data')
SOURCES = os.path.join(SPRITES, '.sources.json')
CANVAS = 512

# name -> (key, style, female)
SURVIVORS = {
    'player_survivor': ('survivor', 'cap', False),
    'player_soldier': ('soldier', 'helmet', False),
    'player_woman': ('woman', 'ponytail', True),
    'player_blue': ('blue', 'beanie', False),
}
ZOMBIES = ['normal', 'runner', 'armored', 'brute', 'spitter', 'screamer', 'boss']
ZOMBIE_STATES = ('walk', 'attack', 'death')
ZOMBIE_FPS = {'walk': 8, 'attack': 10, 'death': 8}
ATLAS_CELL = 192
ATLAS_COLUMNS = 6
ATLAS_ROWS = 2


def load_module(name: str, path: str):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def sha(path: str) -> str:
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 16), b''):
            h.update(chunk)
    return h.hexdigest()


class Writer:
    def __init__(self, force: bool):
        self.force = force
        self.manifest = {'generated': {}}
        if os.path.exists(SOURCES):
            with open(SOURCES, encoding='utf-8') as f:
                self.manifest = json.load(f)
        self.generated = self.manifest.setdefault('generated', {})
        self.skipped: list[str] = []
        self.written = 0

    def protect(self, path: str) -> bool:
        """True when the file at path must be left alone (human edit)."""
        rel = os.path.relpath(path, SPRITES).replace(os.sep, '/')
        if self.force or not os.path.exists(path):
            return False
        expected = self.generated.get(rel)
        if expected is None:
            # A file the exporter never wrote: treat it as the artist's.
            return True
        if sha(path) != expected:
            return True
        return False

    def text(self, path: str, text: str) -> None:
        if self.protect(path):
            self.skipped.append(os.path.relpath(path, ROOT))
            return
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'w', encoding='utf-8') as f:
            f.write(text)
        rel = os.path.relpath(path, SPRITES).replace(os.sep, '/')
        self.generated[rel] = sha(path)
        self.written += 1

    def png(self, path: str, image: Image.Image) -> None:
        if self.protect(path):
            self.skipped.append(os.path.relpath(path, ROOT))
            return
        os.makedirs(os.path.dirname(path), exist_ok=True)
        image.save(path)
        rel = os.path.relpath(path, SPRITES).replace(os.sep, '/')
        self.generated[rel] = sha(path)
        self.written += 1

    def save_manifest(self) -> None:
        os.makedirs(os.path.dirname(SOURCES), exist_ok=True)
        with open(SOURCES, 'w', encoding='utf-8') as f:
            json.dump(self.manifest, f, indent=2, sort_keys=True)
            f.write('\n')


def meta(name: str, kind: str, source: str, layers: list[str],
         frames: dict, canvas=(512, 512), safe=None) -> dict:
    data = {
        'name': name,
        'type': kind,
        'canvas': list(canvas),
        'facing': '+X',
        'source': source,
        'layers': layers,
        'frames': frames,
    }
    if safe is not None:
        data['safe_radius'] = safe
    return data


def frame_dir(kind: str, name: str, keyframe: str) -> str:
    return os.path.join(SPRITES, kind, name, keyframe)


def export_static(w: Writer, G, kind: str, name: str, render, size: int,
                  source: str, safe: float | None = None) -> None:
    folder = frame_dir(kind, name, 'idle')
    os.makedirs(folder, exist_ok=True)
    png_path = os.path.join(folder, '001.png')
    scene = scene_lib.start(width=size * 4, height=size * 4,
                            out_width=size, out_height=size)
    image = render(png_path)
    scene = scene_lib.stop()
    assert scene is not None
    w.png(png_path, image)
    w.text(os.path.join(folder, '001.svg'), scene_lib.svg(scene))
    for layer in scene_lib.layers(scene):
        w.text(os.path.join(folder, 'parts', f'{layer}.svg'),
               scene_lib.part_svg(scene, layer))
    keys = {'idle': {'count': 1, 'fps': 0, 'files': ['001']}}
    w.text(os.path.join(SPRITES, kind, name, 'sprite.json'),
           json.dumps(meta(name, kind, source, scene_lib.layers(scene), keys,
                           canvas=(size, size), safe=safe),
                      ensure_ascii=False, indent=2) + '\n')


def export_animations(w: Writer, A) -> None:
    for key in ZOMBIES:
        tex = f'zombie_{key}'
        frames, _maxr, scale = A.frame_images(key)
        poses = {'walk': A.walk_poses(), 'attack': A.ATTACK, 'death': A.DEATH}
        layers: list[str] = []
        n = max(1, int(round(512 * scale)))
        for state in ZOMBIE_STATES:
            for index, pose in enumerate(poses[state]):
                folder = frame_dir('zombies', tex, state)
                png_path = os.path.join(folder, f'{index + 1:03}.png')
                scene = scene_lib.start()
                A.zombie_frame(key, pose)
                scene = scene_lib.stop()
                assert scene is not None
                if scale < 1.0:
                    dx = (2048 - n * 4) / 2
                    scene.view_transform = (
                        f'translate({dx:.2f} {dx:.2f}) scale({scale:.6f})')
                image = next(im for st, i, im in frames if st == state and i == index)
                w.png(png_path, image)
                w.text(os.path.join(folder, f'{index + 1:03}.svg'),
                       scene_lib.svg(scene))
                for layer in scene_lib.layers(scene):
                    if layer not in layers:
                        layers.append(layer)
                    w.text(os.path.join(folder, 'parts', f'{layer}.svg'),
                           scene_lib.part_svg(scene, layer))
        keys = {
            state: {'count': len(poses[state]), 'fps': ZOMBIE_FPS[state],
                    'files': [f'{i + 1:03}' for i in range(len(poses[state]))]}
            for state in ZOMBIE_STATES
        }
        w.text(os.path.join(SPRITES, 'zombies', tex, 'sprite.json'),
               json.dumps(meta(tex, 'zombies', 'tools/art/gen_anim.py', layers,
                               keys, safe=219.5),
                          ensure_ascii=False, indent=2) + '\n')


def wrap_raster_tile(w: Writer, name: str) -> None:
    folder = frame_dir('tiles', name, 'idle')
    png_path = os.path.join(folder, '001.png')
    if not os.path.exists(png_path):
        print(f'  tile missing, skipped: {png_path}')
        return
    raw = open(png_path, 'rb').read()
    b64 = base64.b64encode(raw).decode('ascii')
    width, height = Image.open(png_path).size
    svg = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg" '
        'xmlns:xlink="http://www.w3.org/1999/xlink" '
        f'width="{width}" height="{height}" viewBox="0 0 {width} {height}">\n'
        '  <g id="artwork">\n'
        '    <title>الصورة</title>\n'
        f'    <image x="0" y="0" width="{width}" height="{height}" '
        f'xlink:href="data:image/png;base64,{b64}"/>\n'
        '  </g>\n</svg>\n'
    )
    w.text(os.path.join(folder, '001.svg'), svg)
    w.text(os.path.join(SPRITES, 'tiles', name, 'sprite.json'),
           json.dumps(meta(name, 'tiles',
                           'external raster, original source unknown',
                           ['artwork'],
                           {'idle': {'count': 1, 'fps': 0, 'files': ['001']}},
                           canvas=(width, height)),
                      ensure_ascii=False, indent=2) + '\n')


def copy_runtime(w: Writer) -> None:
    pairs = []
    for name in SURVIVORS:
        pairs.append((os.path.join(SPRITES, 'characters', name, 'idle', '001.png'),
                      os.path.join(RUNTIME, 'characters', f'{name}.png')))
    for key in ZOMBIES:
        tex = f'zombie_{key}'
        pairs.append((os.path.join(SPRITES, 'characters', tex, 'idle', '001.png'),
                      os.path.join(RUNTIME, 'characters', f'{tex}.png')))
    for name in sorted(os.listdir(os.path.join(SPRITES, 'weapons'))):
        src = os.path.join(SPRITES, 'weapons', name, 'idle', '001.png')
        if os.path.isdir(os.path.join(SPRITES, 'weapons', name)) and os.path.exists(src):
            pairs.append((src, os.path.join(RUNTIME, 'weapons', f'{name}.png')))
    for name in sorted(os.listdir(os.path.join(SPRITES, 'tiles'))):
        src = os.path.join(SPRITES, 'tiles', name, 'idle', '001.png')
        if os.path.isdir(os.path.join(SPRITES, 'tiles', name)) and os.path.exists(src):
            pairs.append((src, os.path.join(RUNTIME, 'tiles', f'{name}.png')))
    for src, dst in pairs:
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copyfile(src, dst)
        w.written += 1


def pack_atlases(w: Writer) -> None:
    out = os.path.join(RUNTIME, 'zombies', 'anim')
    os.makedirs(out, exist_ok=True)
    for key in ZOMBIES:
        tex = f'zombie_{key}'
        atlas = Image.new('RGBA', (ATLAS_CELL * ATLAS_COLUMNS,
                                   ATLAS_CELL * ATLAS_ROWS), (0, 0, 0, 0))
        index = 0
        for state in ZOMBIE_STATES:
            folder = os.path.join(SPRITES, 'zombies', tex, state)
            files = sorted(f for f in os.listdir(folder) if f.endswith('.png'))
            for file in files:
                frame = Image.open(os.path.join(folder, file)).convert('RGBA')
                frame = frame.resize((ATLAS_CELL, ATLAS_CELL),
                                     Image.Resampling.LANCZOS)
                x = (index % ATLAS_COLUMNS) * ATLAS_CELL
                y = (index // ATLAS_COLUMNS) * ATLAS_CELL
                atlas.alpha_composite(frame, (x, y))
                index += 1
        assert index <= ATLAS_COLUMNS * ATLAS_ROWS, f'{tex}: too many frames'
        atlas.save(os.path.join(out, f'{tex}.png'))
        w.written += 1


def contact_sheet(w: Writer) -> None:
    """One overview image for the artist: stills, weapons, first anim frame."""
    items: list[tuple[str, str]] = []
    for name in SURVIVORS:
        items.append((name, os.path.join(SPRITES, 'characters', name, 'idle', '001.png')))
    for key in ZOMBIES:
        tex = f'zombie_{key}'
        items.append((tex, os.path.join(SPRITES, 'characters', tex, 'idle', '001.png')))
    for name in sorted(os.listdir(os.path.join(SPRITES, 'weapons'))):
        if not os.path.isdir(os.path.join(SPRITES, 'weapons', name)):
            continue
        items.append((name.replace('weapon_', ''),
                      os.path.join(SPRITES, 'weapons', name, 'idle', '001.png')))
    cols = 5
    cell = 230
    rows = (len(items) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * cell, rows * cell), (7, 18, 15, 255))
    d = ImageDraw.Draw(sheet)
    for i, (label, path) in enumerate(items):
        im = Image.open(path).convert('RGBA')
        thumb = im.resize((170, 170), Image.Resampling.LANCZOS)
        x = (i % cols) * cell + 30
        y = (i // cols) * cell + 20
        sheet.alpha_composite(thumb, (x, y))
        d.text((x, y + 180), label, fill=(214, 230, 218, 255))
    path = os.path.join(SPRITES, '_contact-sheet.png')
    w.png(path, sheet)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument('--force', action='store_true',
                        help='overwrite even files that were edited by hand')
    parser.add_argument('--no-contact', action='store_true')
    args = parser.parse_args()

    w = Writer(args.force)
    scene_lib.install()
    G = load_module('gen_galta_arcade',
                    os.path.join(HERE, 'gen_galta_arcade.py'))
    A = load_module('gen_anim', os.path.join(HERE, 'art', 'gen_anim.py'))

    for name, (key, style, female) in SURVIVORS.items():
        export_static(w, G, 'characters', name,
                      lambda path, k=key, s=style, f=female:
                      G.survivor(path, k, s, f),
                      512, 'tools/gen_galta_arcade.py', safe=220.5)
    for key in ZOMBIES:
        tex = f'zombie_{key}'
        export_static(w, G, 'characters', tex,
                      lambda path, k=key: G.zombie(path, k),
                      512, 'tools/gen_galta_arcade.py', safe=219.5)

    for key in G.WEAPONS:
        name = f'weapon_{key}'

        def render(path, k=key):
            img, d = G.weapon_base()
            G.mark('weapon')
            G.WEAPONS[k](d)
            return G.finish_weapon(img, path, k)

        export_static(w, G, 'weapons', name, render, 256,
                      'tools/gen_galta_arcade.py')

    export_animations(w, A)
    for name in ('floor_grass', 'wall_dark', 'bench', 'crate'):
        wrap_raster_tile(w, name)

    copy_runtime(w)
    pack_atlases(w)
    if not args.no_contact:
        contact_sheet(w)
    w.save_manifest()

    print(f'wrote {w.written} files')
    if w.skipped:
        print(f'kept {len(w.skipped)} hand-edited files (use --force to replace):')
        for path in w.skipped[:20]:
            print(f'  {path}')


if __name__ == '__main__':
    main()
