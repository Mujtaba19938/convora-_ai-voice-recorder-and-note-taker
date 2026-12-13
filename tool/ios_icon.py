"""Draws the iPhone app icon, tool/ios_icon/AppIcon-1024.png.

The same glyph as the Android launcher icon: Convora's four waveform bars in
white on the brand sage, at the Android icon's proportions (46 of 108).
iOS rounds the corners itself, so the square is left square and opaque.

Needs Pillow; run it after changing tool/convora_glyph.py, and commit the PNG
(CI uses the PNG and doesn't need Pillow).

Usage: python3 tool/ios_icon.py
"""
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(__file__))
import convora_glyph as g  # noqa: E402

SIZE = 1024
SS = 4  # supersampling for smooth edges
canvas = SIZE * SS
(tx, ty), scale = g.centre_transform(canvas, canvas * 46 / 108)

image = Image.new('RGB', (canvas, canvas), g.SAGE)
draw = ImageDraw.Draw(image)
width = g.STROKE * scale
r = width / 2
for x, top, bottom in g.bars():
    cx = tx + x * scale
    y0 = ty + top * scale
    y1 = ty + bottom * scale
    draw.rounded_rectangle((cx - r, y0 - r, cx + r, y1 + r), radius=r, fill='white')

out = os.path.join(os.path.dirname(__file__), 'ios_icon', 'AppIcon-1024.png')
image.resize((SIZE, SIZE), Image.LANCZOS).save(out, optimize=True)
print(out)
