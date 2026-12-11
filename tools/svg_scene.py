#!/usr/bin/env python3
"""Record the existing PIL drawing calls as a layered SVG scene.

The art in tools/ is drawn with ImageDraw primitives.  This module swaps the
draw object for a recorder that mirrors every primitive into SVG shapes, so
the editable file comes from the same geometry as the shipped PNG instead of
a separate trace.

Layers are chosen with mark('name') in the drawing code.  A mark only affects
recording; the raster output is untouched.  Re-entering a layer starts a new
run with a numeric suffix so z-order stays exactly the order the artist drew.
"""
from __future__ import annotations

import math
import os
import re
from dataclasses import dataclass, field
from typing import Any, Iterable
from xml.sax.saxutils import escape, quoteattr

from PIL import ImageDraw as _PILImageDraw

RealDraw = _PILImageDraw.ImageDraw

LAYER_TITLES = {
    'legs': 'الأرجل',
    'body': 'الجسم',
    'head': 'الرأس',
    'arms': 'الأذرع',
    'hands': 'اليدين',
    'weapon': 'السلاح',
    'barrel': 'الماسورة',
    'magazine': 'المخزن',
    'grip': 'المقبض',
    'stock': 'الكتف',
    'sight': 'التصويب',
    'hair': 'الشعر',
    'details': 'التفاصيل',
    'artwork': 'الصورة',
}

_scene: "Scene | None" = None
_layer = 'artwork'
_transform: tuple[float, float, float] | None = None


# ------------------------------------------------------------------ scene ---
@dataclass
class Shape:
    tag: str
    attrs: dict[str, Any]


@dataclass
class Scene:
    width: int
    height: int
    out_width: int
    out_height: int
    shapes: list[tuple[str, tuple | None, Shape]] = field(default_factory=list)
    view_transform: str | None = None

    def add(self, tag: str, attrs: dict[str, Any]) -> None:
        self.shapes.append((_layer, _transform, Shape(tag, attrs)))


def start(width: int = 2048, height: int = 2048,
          out_width: int = 512, out_height: int = 512) -> Scene:
    global _scene, _layer, _transform
    _scene = Scene(width, height, out_width, out_height)
    _layer = 'artwork'
    _transform = None
    return _scene


def stop() -> Scene | None:
    global _scene
    scene = _scene
    _scene = None
    return scene


def mark(name: str, rotate: tuple[float, float, float] | None = None) -> None:
    """Make every following primitive belong to layer `name`.

    rotate is (degrees counter-clockwise, cx, cy) and is only used by the
    animation head, which is rendered on its own canvas and then rotated.
    """
    global _layer, _transform
    _layer = name
    _transform = rotate


# ------------------------------------------------------------- recording ---
def _rgba(value) -> str | None:
    if value is None:
        return None
    if isinstance(value, str):
        return value
    try:
        r, g, b, a = value
    except ValueError:
        r, g, b = value
        a = 255
    if a >= 255:
        return f'#{r:02x}{g:02x}{b:02x}'
    return f'rgba({r},{g},{b},{a / 255:.3f})'


def _num(value: float) -> str:
    text = f'{float(value):.2f}'.rstrip('0').rstrip('.')
    return text or '0'


class RecordingDraw(RealDraw):
    """A real ImageDraw that also copies each primitive into the scene.

    Pillow calls its own line() while filling curve joints and polygon()
    corners.  Those nested calls are already part of the parent shape, so a
    busy flag keeps them out of the SVG.
    """

    def __init__(self, im, mode=None):
        super().__init__(im, mode)
        self._busy = 0

    def _add(self, tag, attrs):
        if _scene and not self._busy:
            _scene.add(tag, attrs)

    def ellipse(self, xy, fill=None, outline=None, width=1):
        x0, y0, x1, y1 = xy
        self._add('ellipse', dict(
            cx=(x0 + x1) / 2, cy=(y0 + y1) / 2,
            rx=abs(x1 - x0) / 2, ry=abs(y1 - y0) / 2,
            fill=_rgba(fill), stroke=_rgba(outline),
            stroke_width=width if outline else 0))
        self._busy += 1
        try:
            return super().ellipse(xy, fill=fill, outline=outline, width=width)
        finally:
            self._busy -= 1

    def chord(self, xy, start, end, fill=None, outline=None, width=1):
        x0, y0, x1, y1 = xy
        self._add('chord', dict(
            cx=(x0 + x1) / 2, cy=(y0 + y1) / 2,
            rx=abs(x1 - x0) / 2, ry=abs(y1 - y0) / 2,
            start=start, end=end,
            fill=_rgba(fill), stroke=_rgba(outline),
            stroke_width=width if outline else 0))
        self._busy += 1
        try:
            return super().chord(xy, start, end, fill=fill, outline=outline,
                                 width=width)
        finally:
            self._busy -= 1

    def arc(self, xy, start, end, fill=None, width=1):
        x0, y0, x1, y1 = xy
        self._add('arc', dict(
            cx=(x0 + x1) / 2, cy=(y0 + y1) / 2,
            rx=abs(x1 - x0) / 2, ry=abs(y1 - y0) / 2,
            start=start, end=end, stroke=_rgba(fill),
            stroke_width=width))
        self._busy += 1
        try:
            return super().arc(xy, start, end, fill=fill, width=width)
        finally:
            self._busy -= 1

    def line(self, xy, fill=None, width=1, joint=None):
        self._add('line', dict(
            points=[(float(x), float(y)) for x, y in xy],
            stroke=_rgba(fill), stroke_width=width, joint=joint))
        self._busy += 1
        try:
            return super().line(xy, fill=fill, width=width, joint=joint)
        finally:
            self._busy -= 1

    def polygon(self, xy, fill=None, outline=None, width=1):
        self._add('polygon', dict(
            points=[(float(x), float(y)) for x, y in xy],
            fill=_rgba(fill), stroke=_rgba(outline), stroke_width=width))
        self._busy += 1
        try:
            return super().polygon(xy, fill=fill, outline=outline)
        finally:
            self._busy -= 1

    def rectangle(self, xy, fill=None, outline=None, width=1):
        x0, y0, x1, y1 = xy
        self._add('rect', dict(
            x=x0, y=y0, w=x1 - x0, h=y1 - y0, rx=0,
            fill=_rgba(fill), stroke=_rgba(outline),
            stroke_width=width if outline else 0))
        self._busy += 1
        try:
            return super().rectangle(xy, fill=fill, outline=outline, width=width)
        finally:
            self._busy -= 1

    def rounded_rectangle(self, xy, radius=0, fill=None, outline=None, width=1):
        x0, y0, x1, y1 = xy
        self._add('rect', dict(
            x=x0, y=y0, w=x1 - x0, h=y1 - y0, rx=radius,
            fill=_rgba(fill), stroke=_rgba(outline),
            stroke_width=width if outline else 0))
        self._busy += 1
        try:
            return super().rounded_rectangle(xy, radius=radius, fill=fill,
                                             outline=outline, width=width)
        finally:
            self._busy -= 1


def install() -> None:
    """Route ImageDraw.Draw through RecordingDraw for the rest of the run."""
    _PILImageDraw.Draw = RecordingDraw


# --------------------------------------------------------------- emitting ---
def _point(cx, cy, rx, ry, angle):
    a = math.radians(angle)
    return cx + rx * math.cos(a), cy + ry * math.sin(a)


def _arc_path(cx, cy, rx, ry, start, end, close=False, inset=0.0):
    rx = max(0.01, rx - inset)
    ry = max(0.01, ry - inset)
    delta = (end - start) % 360
    if delta < 0.01:
        delta = 360
    p1 = _point(cx, cy, rx, ry, start)
    p2 = _point(cx, cy, rx, ry, end)
    large = 1 if delta > 180 else 0
    d = (f'M {_num(p1[0])} {_num(p1[1])} '
         f'A {_num(rx)} {_num(ry)} 0 {large} 1 {_num(p2[0])} {_num(p2[1])}')
    if close:
        d += ' Z'
    return d


def _attrs(**kw) -> str:
    out = []
    for key, value in kw.items():
        if value is None:
            continue
        if isinstance(value, float):
            value = _num(value)
        out.append(f'{key.replace("_", "-")}="{value}"')
    return ' '.join(out)


def _shape_xml(shape: Shape) -> str:
    a = shape.attrs
    tag = shape.tag

    if tag == 'ellipse':
        fill, stroke, sw = a['fill'], a['stroke'], a['stroke_width']
        parts = []
        if fill:
            parts.append(f'<ellipse {_attrs(cx=a["cx"], cy=a["cy"], rx=a["rx"], ry=a["ry"], fill=fill)}/>')
        if stroke and sw:
            inset = sw / 2
            rx, ry = max(.01, a['rx'] - inset), max(.01, a['ry'] - inset)
            parts.append(f'<ellipse {_attrs(cx=a["cx"], cy=a["cy"], rx=rx, ry=ry, fill="none", stroke=stroke, stroke_width=sw)}/>')
        return ''.join(parts)

    if tag == 'chord':
        fill, stroke, sw = a['fill'], a['stroke'], a['stroke_width']
        parts = []
        if fill:
            parts.append(f'<path {_attrs(d=_arc_path(a["cx"], a["cy"], a["rx"], a["ry"], a["start"], a["end"], close=True), fill=fill)}/>')
        if stroke and sw:
            parts.append(f'<path {_attrs(d=_arc_path(a["cx"], a["cy"], a["rx"], a["ry"], a["start"], a["end"], close=True, inset=sw / 2), fill="none", stroke=stroke, stroke_width=sw)}/>')
        return ''.join(parts)

    if tag == 'arc':
        return f'<path {_attrs(d=_arc_path(a["cx"], a["cy"], a["rx"], a["ry"], a["start"], a["end"]), fill="none", stroke=a["stroke"], stroke_width=a["stroke_width"], stroke_linecap="round")}/>'

    if tag == 'line':
        pts = ' '.join(f'{_num(x)},{_num(y)}' for x, y in a['points'])
        join = 'round' if a['joint'] == 'curve' else 'miter'
        cap = 'round' if a['joint'] == 'curve' else 'butt'
        return f'<polyline {_attrs(points=pts, fill="none", stroke=a["stroke"], stroke_width=a["stroke_width"], stroke_linejoin=join, stroke_linecap=cap)}/>'

    if tag == 'polygon':
        pts = ' '.join(f'{_num(x)},{_num(y)}' for x, y in a['points'])
        parts = []
        if a['fill']:
            parts.append(f'<polygon {_attrs(points=pts, fill=a["fill"], stroke="none")}/>')
        if a['stroke']:
            parts.append(f'<polygon {_attrs(points=pts, fill="none", stroke=a["stroke"], stroke_width=a["stroke_width"] or 1, stroke_linejoin="round")}/>')
        return ''.join(parts)

    if tag == 'rect':
        fill, stroke, sw = a['fill'], a['stroke'], a['stroke_width']
        parts = []
        if fill:
            parts.append(f'<rect {_attrs(x=a["x"], y=a["y"], width=a["w"], height=a["h"], rx=a["rx"] or None, fill=fill)}/>')
        if stroke and sw:
            inset = sw / 2
            parts.append(f'<rect {_attrs(x=a["x"] + inset, y=a["y"] + inset, width=max(.01, a["w"] - sw), height=max(.01, a["h"] - sw), rx=max(0, (a["rx"] or 0) - inset) or None, fill="none", stroke=stroke, stroke_width=sw)}/>')
        return ''.join(parts)

    return ''


def _runs(scene: Scene, only: str | None = None):
    runs: list[dict] = []
    counts: dict[str, int] = {}
    for layer, transform, shape in scene.shapes:
        if only and layer != only:
            continue
        if not runs or runs[-1]['layer'] != layer or runs[-1]['transform'] != transform:
            counts[layer] = counts.get(layer, 0) + 1
            run_id = layer if counts[layer] == 1 else f'{layer}-{counts[layer]}'
            runs.append(dict(layer=layer, run_id=run_id, transform=transform, shapes=[]))
        runs[-1]['shapes'].append(shape)
    return runs


def _svg(scene: Scene, runs: Iterable[dict], width=None, height=None) -> str:
    width = width or scene.out_width
    height = height or scene.out_height
    body = []
    for run in runs:
        title = LAYER_TITLES.get(run['layer'], run['layer'])
        attrs = f'id={quoteattr(run["run_id"])}'
        if run['transform']:
            angle, cx, cy = run['transform']
            # PIL rotates counter-clockwise; SVG rotate() is clockwise.
            attrs += f' transform="rotate({_num(-angle)} {_num(cx)} {_num(cy)})"'
        inner = ''.join(_shape_xml(s) for s in run['shapes'])
        body.append(f'  <g {attrs}>\n    <title>{escape(title)}</title>\n    {inner}\n  </g>')
    if scene.view_transform:
        body = [f'  <g transform="{scene.view_transform}">\n' + '\n'.join(body) + '\n  </g>']
    text = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="0 0 {scene.width} {scene.height}">\n'
        '  <title>Left 4 Galta sprite</title>\n'
        + '\n'.join(body) + '\n</svg>\n'
    )
    # SVG 1.1 has no rgba() colour.  usvg (VectorCraft) accepts it, but plain
    # hex + opacity imports cleanly everywhere, including older browsers.
    text = re.sub(
        r'(fill|stroke)="rgba\((\d+),(\d+),(\d+),([0-9.]+)\)"',
        lambda m: (f'{m.group(1)}="#{int(m.group(2)):02x}{int(m.group(3)):02x}'
                   f'{int(m.group(4)):02x}" {m.group(1)}-opacity="{m.group(5)}"'),
        text)
    return text


def svg(scene: Scene) -> str:
    return _svg(scene, _runs(scene))


def layers(scene: Scene) -> list[str]:
    seen = []
    for layer, _transform, _shape in scene.shapes:
        if layer not in seen:
            seen.append(layer)
    return seen


def part_svg(scene: Scene, layer: str) -> str:
    return _svg(scene, _runs(scene, only=layer))


def write(path: str, text: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
