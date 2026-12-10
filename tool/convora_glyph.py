"""The Convora app-icon glyph: four waveform bars, centred.

Bar positions and heights match `_GlyphPainter` in
lib/core/widgets/convora_logo.dart (in its 20 x 18 box); the icon leaves out
the logo's spark. Shared by the icon scripts.
"""

HEIGHT = 18.0
BAR_HEIGHTS = [0.35, 0.75, 1.0, 0.55]
STROKE = 2.2  # bar width, in glyph units
SAGE = '#2F5D4E'  # Palette.sage700, the brand colour


def bars():
    """(x, top, bottom) of each bar's centre line."""
    cy = HEIGHT * 0.6
    out = []
    for i, h in enumerate(BAR_HEIGHTS):
        x = 1.5 + i * 3.6
        half = h * HEIGHT * 0.75 / 2
        out.append((x, cy - half, cy + half))
    return out


def bars_box(stroke=STROKE):
    """(left, top, right, bottom) of the bars, round caps included."""
    b = bars()
    r = stroke / 2
    return (min(x for x, _, _ in b) - r, min(t for _, t, _ in b) - r,
            max(x for x, _, _ in b) + r, max(e for _, _, e in b) + r)


def centre_transform(canvas, target_height, stroke=STROKE):
    """(translate, scale) that makes the bars `target_height` tall and puts
    their centre at the centre of a square `canvas`."""
    left, top, right, bottom = bars_box(stroke)
    scale = target_height / (bottom - top)
    tx = canvas / 2 - (left + right) / 2 * scale
    ty = canvas / 2 - (top + bottom) / 2 * scale
    return (tx, ty), scale


def vector_group(color, canvas, target_height):
    """An Android vector-drawable <group> drawing the bars, centred."""
    (tx, ty), scale = centre_transform(canvas, target_height)
    lines = [
        f'<group android:translateX="{tx:.4g}" android:translateY="{ty:.4g}" '
        f'android:scaleX="{scale:.4g}" android:scaleY="{scale:.4g}">'
    ]
    for x, top, bottom in bars():
        lines.append(
            f'  <path android:pathData="M{x:g},{top:g} L{x:g},{bottom:g}" '
            f'android:strokeColor="{color}" android:strokeWidth="{STROKE:g}" '
            'android:strokeLineCap="round"/>'
        )
    lines.append('</group>')
    return '\n    '.join(lines)
