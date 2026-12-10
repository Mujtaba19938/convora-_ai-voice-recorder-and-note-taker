"""Renders the legacy launcher PNGs (Android 7 and older) from the glyph.

Run once after changing the glyph; the PNGs are committed so CI needs no
image tools: python3 tool/make_icons.py
"""
import os

from PIL import Image, ImageDraw

import convora_glyph as g

SIZES = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
SUPERSAMPLE = 8
OUT = os.path.join(os.path.dirname(__file__), 'android_icons')


def render(size):
    big = size * SUPERSAMPLE
    img = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([0, 0, big - 1, big - 1], fill=g.SAGE)
    # The glyph takes about half the circle's width, centred.
    scale = big * 0.52 / g.WIDTH
    ox = (big - g.WIDTH * scale) / 2
    oy = (big - g.HEIGHT * scale) / 2
    stroke = 2.2 * scale
    white = (255, 255, 255, 255)
    for x, top, bottom in g.bars():
        px = ox + x * scale
        y1, y2 = oy + top * scale, oy + bottom * scale
        d.line([(px, y1), (px, y2)], fill=white, width=round(stroke))
        r = stroke / 2  # round caps
        d.ellipse([px - r, y1 - r, px + r, y1 + r], fill=white)
        d.ellipse([px - r, y2 - r, px + r, y2 + r], fill=white)
    d.polygon([(ox + x * scale, oy + y * scale) for x, y in g.spark_points()],
              fill=white)
    return img.resize((size, size), Image.LANCZOS)


for density, size in SIZES.items():
    folder = os.path.join(OUT, f'mipmap-{density}')
    os.makedirs(folder, exist_ok=True)
    render(size).save(os.path.join(folder, 'ic_launcher.png'), optimize=True)
    print(f'{density}: {size}px')
