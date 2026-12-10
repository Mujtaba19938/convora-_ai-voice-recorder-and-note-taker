"""The Convora glyph: four waveform bars and a spark.

Same geometry as `_GlyphPainter` in lib/core/widgets/convora_logo.dart,
drawn in a 20 x 18 box. Shared by the icon scripts.
"""

WIDTH = 20.0
HEIGHT = 18.0
BAR_HEIGHTS = [0.35, 0.75, 1.0, 0.55]
SPARK_RADIUS = 3.5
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


def spark_centre():
    return (WIDTH - SPARK_RADIUS, SPARK_RADIUS)


def spark_path_data():
    """SVG / Android path data for the four-point star."""
    cx, cy = spark_centre()
    r = SPARK_RADIUS
    return (
        f'M{cx:g},{cy - r:g} Q{cx:g},{cy:g} {cx + r:g},{cy:g} '
        f'Q{cx:g},{cy:g} {cx:g},{cy + r:g} '
        f'Q{cx:g},{cy:g} {cx - r:g},{cy:g} '
        f'Q{cx:g},{cy:g} {cx:g},{cy - r:g} Z'
    )


def spark_points(steps=24):
    """The star as a polygon, for raster drawing."""
    cx, cy = spark_centre()
    r = SPARK_RADIUS
    corners = [(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)]
    pts = []
    for i in range(4):
        a, b = corners[i], corners[(i + 1) % 4]
        for s in range(steps):
            t = s / steps
            # Quadratic Bezier from a to b with the centre as control point.
            x = (1 - t) ** 2 * a[0] + 2 * (1 - t) * t * cx + t * t * b[0]
            y = (1 - t) ** 2 * a[1] + 2 * (1 - t) * t * cy + t * t * b[1]
            pts.append((x, y))
    return pts


def vector_group(stroke_width, color, translate, scale):
    """An Android vector-drawable <group> drawing the glyph."""
    tx, ty = translate
    lines = [
        f'<group android:translateX="{tx:g}" android:translateY="{ty:g}" '
        f'android:scaleX="{scale:g}" android:scaleY="{scale:g}">'
    ]
    for x, top, bottom in bars():
        lines.append(
            f'  <path android:pathData="M{x:g},{top:g} L{x:g},{bottom:g}" '
            f'android:strokeColor="{color}" android:strokeWidth="{stroke_width:g}" '
            'android:strokeLineCap="round"/>'
        )
    lines.append(
        f'  <path android:pathData="{spark_path_data()}" '
        f'android:fillColor="{color}"/>'
    )
    lines.append('</group>')
    return '\n    '.join(lines)
