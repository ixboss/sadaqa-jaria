#!/usr/bin/env python3
"""Deterministic iOS 26 Light/Dark/Tinted App Icon generator for Ghayth (غَيْث).

Pure Python 3 stdlib (math/struct/zlib/json) — zero external dependencies.
Produces crisp 1024x1024 RGBA PNGs using analytical SDF anti-aliasing:
  - Light  (#F7F4EC warm paper): 3 tapered warm-gold (#D4B56A) rain strokes
                                 over sprouting emerald (#2E7D52) earth arc.
  - Dark   (#0C1813 deep forest): 3 tapered mint (#A7E8B5) rain strokes
                                  over warm-gold (#D4B56A) earth arc.
  - Tinted (#000000 monochrome):  pure white (#FFFFFF) rain strokes + earth arc.
"""

from __future__ import annotations

import json
import math
import os
import struct
import zlib
from pathlib import Path

SIZE = 1024
OUT_DIR = Path(__file__).resolve().parents[2] / "apps/ios-native/Resources/Assets.xcassets/AppIcon.appiconset"


def hex_rgb(value: str) -> tuple[int, int, int]:
    h = value.lstrip("#")
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    if x <= edge0:
        return 0.0
    if x >= edge1:
        return 1.0
    t = (x - edge0) / (edge1 - edge0)
    return t * t * (3.0 - 2.0 * t)


def sd_tapered_capsule(
    px: float,
    py: float,
    ax: float,
    ay: float,
    bx: float,
    by: float,
    r1: float,
    r2: float,
) -> float:
    """Exact-ish SDF for a tapered rain stroke from (ax,ay,r1) to (bx,by,r2)."""
    pax, pay = px - ax, py - ay
    bax, bay = bx - ax, by - ay
    denom = bax * bax + bay * bay
    h = max(0.0, min(1.0, (pax * bax + pay * bay) / denom)) if denom > 0 else 0.0
    dx = pax - bax * h
    dy = pay - bay * h
    r = r1 + (r2 - r1) * h
    return math.hypot(dx, dy) - r


def sd_earth_arc(px: float, py: float) -> float:
    """Graceful upward-bowing earth arc spanning the lower third of the icon."""
    # Center well below the icon so the top rim forms a gentle convex horizon arc
    cx, cy = 512.0, 1280.0
    radius = 602.0
    thickness = 22.0
    # Horizontal taper so ends soften cleanly around x in [210, 814]
    dx = px - cx
    dy = py - cy
    angle = math.atan2(dx, -dy)  # 0 at top center
    max_angle = 0.50  # ~28.6 deg each side
    if abs(angle) <= max_angle:
        radial = abs(math.hypot(dx, dy) - radius)
        # Subtle thinning toward the ends of the arc
        end_fade = 1.0 - 0.35 * (abs(angle) / max_angle) ** 2
        return radial - thickness * end_fade
    # Rounded endcaps at +/- max_angle
    sign = 1.0 if angle >= 0 else -1.0
    ex = cx + math.sin(sign * max_angle) * radius
    ey = cy - math.cos(sign * max_angle) * radius
    return math.hypot(px - ex, py - ey) - thickness * 0.65


def sd_sprout(px: float, py: float) -> float:
    """Delicate sprouting leaf pair rising from the crown of the earth arc."""
    # Crown of earth arc is at (512, 1280 - 602) = (512, 678)
    stem = sd_tapered_capsule(px, py, 512.0, 676.0, 512.0, 618.0, 11.0, 7.0)
    leaf_r = sd_tapered_capsule(px, py, 512.0, 634.0, 560.0, 594.0, 11.0, 5.0)
    leaf_l = sd_tapered_capsule(px, py, 512.0, 642.0, 468.0, 608.0, 10.0, 5.0)
    return min(stem, leaf_r, leaf_l)


# 3 descending tapered rain strokes (tilted ~20 deg right-to-left, center longest)
RAIN_STROKES = (
    # (top_x, top_y, bot_x, bot_y, top_r, bot_r)
    (366.0, 270.0, 304.0, 466.0, 11.0, 26.0),  # left stroke
    (556.0, 206.0, 466.0, 502.0, 13.0, 31.0),  # center flagship stroke
    (734.0, 278.0, 672.0, 474.0, 11.0, 26.0),  # right stroke
)


def sd_rain(px: float, py: float) -> float:
    d = 1e9
    for ax, ay, bx, by, r1, r2 in RAIN_STROKES:
        s = sd_tapered_capsule(px, py, ax, ay, bx, by, r1, r2)
        if s < d:
            d = s
    return d


def blend(bg: tuple[int, int, int], fg: tuple[int, int, int], alpha: float) -> tuple[int, int, int]:
    inv = 1.0 - alpha
    return (
        int(round(bg[0] * inv + fg[0] * alpha)),
        int(round(bg[1] * inv + fg[1] * alpha)),
        int(round(bg[2] * inv + fg[2] * alpha)),
    )


def render_icon(bg_hex: str, rain_hex: str, arc_hex: str) -> bytes:
    bg = hex_rgb(bg_hex)
    rain = hex_rgb(rain_hex)
    arc = hex_rgb(arc_hex)
    aa = 1.5  # 1.5px analytical SDF anti-aliasing band

    rows = bytearray()
    for y in range(SIZE):
        rows.append(0)  # PNG filter type 0 (None)
        py = y + 0.5
        # Fast-path rows outside emblem vertical bounds [175..760]
        if py < 175.0 or py > 760.0:
            rows.extend(bytes((bg[0], bg[1], bg[2], 255)) * SIZE)
            continue

        for x in range(SIZE):
            px = x + 0.5
            # Fast-path horizontal margins outside [180..845]
            if px < 180.0 or px > 845.0:
                rows.extend((bg[0], bg[1], bg[2], 255))
                continue

            r_col, g_col, b_col = bg

            # Earth arc + sprout
            if py >= 565.0:
                d_earth = min(sd_earth_arc(px, py), sd_sprout(px, py))
                if d_earth < aa:
                    a_earth = 1.0 - smoothstep(-aa, aa, d_earth)
                    r_col, g_col, b_col = blend((r_col, g_col, b_col), arc, a_earth)

            # 3 tapered rain strokes
            if py <= 545.0:
                d_rain = sd_rain(px, py)
                if d_rain < aa:
                    a_rain = 1.0 - smoothstep(-aa, aa, d_rain)
                    r_col, g_col, b_col = blend((r_col, g_col, b_col), rain, a_rain)

            rows.extend((r_col, g_col, b_col, 255))

    return encode_png(SIZE, SIZE, bytes(rows))


def png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def encode_png(width: int, height: int, raw_scanlines: bytes) -> bytes:
    sig = b"\x89PNG\r\n\x1a\n"
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)  # 8-bit RGBA
    idat = zlib.compress(raw_scanlines, level=9)
    return sig + png_chunk(b"IHDR", ihdr) + png_chunk(b"IDAT", idat) + png_chunk(b"IEND", b"")


CONTENTS_JSON = {
    "images": [
        {
            "filename": "AppIcon-Light.png",
            "idiom": "universal",
            "platform": "ios",
            "size": "1024x1024",
        },
        {
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "filename": "AppIcon-Dark.png",
            "idiom": "universal",
            "platform": "ios",
            "size": "1024x1024",
        },
        {
            "appearances": [{"appearance": "luminosity", "value": "tinted"}],
            "filename": "AppIcon-Tinted.png",
            "idiom": "universal",
            "platform": "ios",
            "size": "1024x1024",
        },
    ],
    "info": {"author": "xcode", "version": 1},
}


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    variants = [
        ("AppIcon-Light.png", "#F7F4EC", "#D4B56A", "#2E7D52"),
        ("AppIcon-Dark.png", "#0C1813", "#A7E8B5", "#D4B56A"),
        ("AppIcon-Tinted.png", "#000000", "#FFFFFF", "#FFFFFF"),
    ]
    for filename, bg_hex, rain_hex, arc_hex in variants:
        png_bytes = render_icon(bg_hex, rain_hex, arc_hex)
        out_path = OUT_DIR / filename
        out_path.write_bytes(png_bytes)
        print(f"Wrote {out_path.relative_to(OUT_DIR.parents[4])} ({len(png_bytes)} bytes, {SIZE}x{SIZE})")

    contents_path = OUT_DIR / "Contents.json"
    contents_path.write_text(json.dumps(CONTENTS_JSON, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {contents_path.relative_to(OUT_DIR.parents[4])}")


if __name__ == "__main__":
    main()
