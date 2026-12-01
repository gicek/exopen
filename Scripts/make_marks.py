#!/usr/bin/env python3
"""Generates the Exopen mark (a cursor in a rounded square) as SVG, one source for every size.

The cursor's shape is fixed: six vertices traced from the original drawing, each with its own corner
radius. Only the stroke weights and proportions change per size, because a hairline that reads at 1024 px
disappears at 16 pt (optical sizing).

    Scripts/make_marks.py    design/logo/*.svg (previews), the menu bar and toolbar images in the asset catalogs, and
                             the Icon Composer app icon (AppIcon.icon)
"""
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Cursor centerline, traced from the original 1024 px drawing: (x, y, corner radius), y down.
CURSOR = [
    (224, 183, 58),   # tip
    (780, 345, 46),   # right wing
    (657, 497, 16),   # notch between wing and tail (concave)
    (755, 628, 72),   # tail end, first half of its round cap
    (652, 742, 72),   # tail end, second half
    (522, 622, 18),   # notch between tail and body (concave)
    (387, 750, 45),   # bottom-left wing
]


def fillet_path(points, scale, offset):
    """Closed path through `points` with each corner rounded by its radius (an arc tangent to both
    edges), in SVG path syntax."""
    pts = [((x * scale + offset[0]), (y * scale + offset[1]), r * scale) for x, y, r in points]
    n = len(pts)
    segments = []
    for i in range(n):
        px, py, _ = pts[i - 1]
        cx, cy, r = pts[i]
        nx, ny, _ = pts[(i + 1) % n]
        v1 = (px - cx, py - cy)
        v2 = (nx - cx, ny - cy)
        l1, l2 = math.hypot(*v1), math.hypot(*v2)
        u1, u2 = (v1[0] / l1, v1[1] / l1), (v2[0] / l2, v2[1] / l2)
        angle = math.acos(max(-1, min(1, u1[0] * u2[0] + u1[1] * u2[1])))
        t = r / math.tan(angle / 2)
        t = min(t, l1 * 0.45, l2 * 0.45)
        radius = t * math.tan(angle / 2)
        start = (cx + u1[0] * t, cy + u1[1] * t)
        end = (cx + u2[0] * t, cy + u2[1] * t)
        sweep = 1 if (u1[0] * u2[1] - u1[1] * u2[0]) < 0 else 0
        segments.append((start, end, radius, sweep))
    d = f"M{segments[0][0][0]:.3f} {segments[0][0][1]:.3f}"
    for i, (start, end, radius, sweep) in enumerate(segments):
        if i > 0:
            d += f" L{start[0]:.3f} {start[1]:.3f}"
        d += f" A{radius:.3f} {radius:.3f} 0 0 {sweep} {end[0]:.3f} {end[1]:.3f}"
    return d + " Z"


def cursor_bounds():
    xs = [p[0] for p in CURSOR]
    ys = [p[1] for p in CURSOR]
    return min(xs), min(ys), max(xs), max(ys)


def mark_svg(size, square_inset, square_stroke, corner_ratio, cursor_width, cursor_stroke, color="#000"):
    """The mark on a `size` canvas. `cursor_width` is the cursor's centerline width as a fraction of
    the square; the cursor is centered in the square by its outline's bounding box."""
    side = size - 2 * square_inset
    radius = side * corner_ratio
    x0, y0, x1, y1 = cursor_bounds()
    scale = side * cursor_width / (x1 - x0)
    cx = (x0 + x1) / 2 * scale
    cy = (y0 + y1) / 2 * scale
    offset = (size / 2 - cx, size / 2 - cy)
    d = fillet_path(CURSOR, scale, offset)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">
  <rect x="{square_inset}" y="{square_inset}" width="{side}" height="{side}" rx="{radius:.3f}" fill="none" stroke="{color}" stroke-width="{square_stroke}"/>
  <path d="{d}" fill="none" stroke="{color}" stroke-width="{cursor_stroke}" stroke-linejoin="round" stroke-linecap="round"/>
</svg>
'''


MARKS = {
    # Menu bar: 18 pt template image. Heavier strokes so it matches the filled icons beside it.
    "exopen-menubar.svg": dict(size=18, square_inset=1.25, square_stroke=1.5, corner_ratio=0.27, cursor_width=0.63, cursor_stroke=1.6),
    # Finder toolbar: 18 pt template image, the line weight of the system's toolbar symbols.
    "exopen-toolbar.svg": dict(size=18, square_inset=1.0, square_stroke=1.25, corner_ratio=0.27, cursor_width=0.63, cursor_stroke=1.4),
    # Master drawing, 1024 px: the proportions of the original, square slightly rounder.
    "exopen-mark.svg": dict(size=1024, square_inset=124, square_stroke=16, corner_ratio=0.22, cursor_width=0.68, cursor_stroke=38),
}


def scaled(spec, size):
    """The same drawing on a larger canvas: every length scaled, proportions unchanged."""
    factor = size / spec["size"]
    return dict(spec, size=size, square_inset=spec["square_inset"] * factor,
                square_stroke=spec["square_stroke"] * factor, cursor_stroke=spec["cursor_stroke"] * factor)


# The small icons at 1024 on a transparent canvas, for design work and previews.
MARKS["exopen-logo-1024-menubar.svg"] = scaled(MARKS["exopen-menubar.svg"], 1024)
MARKS["exopen-logo-1024-toolbar.svg"] = scaled(MARKS["exopen-toolbar.svg"], 1024)


# MARK: - App icon

# The background is a Finder window filling the whole canvas (macOS masks it to its icon shape). The
# foreground is the cursor alone, its tip at the end of the first line.
TRAFFIC_LIGHTS = [("#FF5F57", "#E0443E"), ("#FEBC2E", "#DEA123"), ("#28C840", "#1AAB29")]
CURSOR_TOP, CURSOR_MID, CURSOR_BOTTOM = "#A99BFF", "#6C58F2", "#3A24C0"
# Cursor placement: its tip just past the end of the first line.
CURSOR_SCALE = 0.80
CURSOR_TIP = (362, 404)


def icon_background():
    lights = "".join(
        f'<circle cx="{150 + i * 96}" cy="128" r="34" fill="{fill}" stroke="{edge}" stroke-width="4"/>'
        for i, (fill, edge) in enumerate(TRAFFIC_LIGHTS)
    )
    # Three plain lines for the window's contents, like the ruled lines of Notes.
    rows = [
        f'<rect x="112" y="{y - 16}" width="{width}" height="32" rx="16" fill="#DCDEE6"/>'
        for y, width in [(412, 400), (512, 320), (612, 360)]
    ]
    return f'''<defs>
    <linearGradient id="bar" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F4F4F6"/><stop offset="1" stop-color="#E7E7EC"/></linearGradient>
    <linearGradient id="body" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#F1F2F6"/></linearGradient>
  </defs>
  <rect width="1024" height="1024" fill="url(#body)"/>
  <rect width="1024" height="256" fill="url(#bar)"/>
  <rect y="255" width="1024" height="3" fill="#D5D6DD"/>
  {lights}
  {"".join(rows)}'''


def icon_cursor_path():
    tip_x, tip_y, _ = CURSOR[0]
    offset = (CURSOR_TIP[0] - tip_x * CURSOR_SCALE, CURSOR_TIP[1] - tip_y * CURSOR_SCALE)
    return fillet_path(CURSOR, CURSOR_SCALE, offset)


def icon_foreground(shadow):
    """The cursor as a solid shape: the original outline filled, so its edge is the outline's outer edge.
    A white rim separates it from the window; the gradient is lit from the top left."""
    d = icon_cursor_path()
    # One gradient in canvas coordinates for fill and stroke alike, so the two meet without a seam.
    tip_x, tip_y, _ = CURSOR[0]
    x0, y0 = CURSOR_TIP
    x1 = x0 + (max(p[0] for p in CURSOR) - tip_x) * CURSOR_SCALE
    y1 = y0 + (max(p[1] for p in CURSOR) - tip_y) * CURSOR_SCALE
    body = 38 * CURSOR_SCALE * 1.6   # the outline's stroke, a little heavier at icon size
    rim = 18
    shadow_layers = "".join(
        f'<path d="{d}" transform="translate(6 {16 + g * 0.5})" fill="#1A1060" stroke="#1A1060" '
        f'stroke-width="{body + 2 * rim + g * 2:.1f}" stroke-linejoin="round" fill-opacity="0.03" stroke-opacity="0.03"/>'
        for g in range(0, 48, 3)
    ) if shadow else ""
    return f'''<defs>
    <linearGradient id="cursor" gradientUnits="userSpaceOnUse" x1="{x0:.0f}" y1="{y0:.0f}" x2="{x1:.0f}" y2="{y1:.0f}"><stop offset="0" stop-color="{CURSOR_TOP}"/><stop offset="0.45" stop-color="{CURSOR_MID}"/><stop offset="1" stop-color="{CURSOR_BOTTOM}"/></linearGradient>
  </defs>
  {shadow_layers}
  <path d="{d}" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="{body + 2 * rim:.1f}" stroke-linejoin="round"/>
  <path d="{d}" fill="url(#cursor)" stroke="url(#cursor)" stroke-width="{body:.1f}" stroke-linejoin="round"/>'''


def svg(body, clip=False):
    # The preview is clipped to the macOS icon shape; the layers are full-bleed squares, as Icon
    # Composer expects.
    if clip:
        body = f'<clipPath id="shape"><rect width="1024" height="1024" rx="230"/></clipPath>\n  <g clip-path="url(#shape)">{body}</g>'
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n  {body}\n</svg>\n'


ICONS = {
    "exopen-appicon-1024.svg": svg(icon_background() + icon_foreground(shadow=True), clip=True),
}


def icon_package(path, background, foreground):
    """An Icon Composer document: the window as the bottom group, the foreground as a group above it with
    a shadow, so macOS 26 renders real depth. Xcode also derives the icons for older macOS from it."""
    import json
    assets = path / "Assets"
    assets.mkdir(parents=True, exist_ok=True)
    (assets / "background.svg").write_text(svg(background))
    (assets / "foreground.svg").write_text(svg(foreground))
    layer = lambda name: {"image-name": f"{name}.svg", "name": name, "position": {"scale": 1, "translation-in-points": [0, 0]}}
    document = {
        "fill": "automatic",
        "groups": [
            {"layers": [layer("foreground")], "name": "foreground",
             "shadow": {"kind": "neutral", "opacity": 0.55}, "translucency": {"enabled": False, "value": 0.5}},
            {"layers": [layer("background")], "name": "background",
             "shadow": {"kind": "none", "opacity": 0.5}, "translucency": {"enabled": False, "value": 0.5}},
        ],
        "supported-platforms": {"squares": ["macOS"]},
    }
    (path / "icon.json").write_text(json.dumps(document, indent=2) + "\n")


def template_imageset(path, svg_text):
    """A vector template image in an asset catalog: macOS tints it for the menu bar and toolbar."""
    import json
    path.mkdir(parents=True, exist_ok=True)
    (path / "mark.svg").write_text(svg_text)
    (path / "Contents.json").write_text(json.dumps({
        "images": [{"filename": "mark.svg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"},
    }, indent=2) + "\n")


# What design/logo holds: the menu bar and toolbar marks at 1024 on a transparent canvas, and the app icon
# as a preview. The build uses the asset catalog images and AppIcon.icon below, not these.
DESIGN_FILES = {
    "exopen-logo-1024-menubar.svg": lambda: mark_svg(**MARKS["exopen-logo-1024-menubar.svg"]),
    "exopen-logo-1024-toolbar.svg": lambda: mark_svg(**MARKS["exopen-logo-1024-toolbar.svg"]),
    "exopen-appicon-1024.svg": lambda: ICONS["exopen-appicon-1024.svg"],
}

if __name__ == "__main__":
    out = ROOT / "design/logo"
    out.mkdir(parents=True, exist_ok=True)
    for name, make in DESIGN_FILES.items():
        (out / name).write_text(make())
        print(f"==> design/logo/{name}")

    # What the build uses.
    template_imageset(ROOT / "Exopen/Resources/Assets.xcassets/MenuBarIcon.imageset", mark_svg(**MARKS["exopen-menubar.svg"]))
    template_imageset(ROOT / "FinderExtension/Assets.xcassets/ToolbarIcon.imageset", mark_svg(**MARKS["exopen-toolbar.svg"]))
    icon_package(ROOT / "Exopen/Resources/AppIcon.icon", icon_background(), icon_foreground(shadow=False))
    print("==> Exopen/Resources/AppIcon.icon")
