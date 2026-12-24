#!/usr/bin/env python3
"""Generates original wood and marble textures, six board themes, a carved stone wall block,
the walnut background, app icon and preview sheets.

Deterministic: the same script always writes the same pixels.
"""
from __future__ import annotations

import json
import math
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / "WebAssets"
ASSETS = ROOT / "PocketChess" / "Resources" / "Assets.xcassets"
PREVIEW = ROOT / "build" / "art"
PREVIEW.mkdir(parents=True, exist_ok=True)
(WEB / "board").mkdir(parents=True, exist_ok=True)
(WEB / "ui").mkdir(parents=True, exist_ok=True)
RNG = np.random.default_rng(412)
CELL = 128


def hex_rgb(h: str):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32)


def smooth_noise(h: int, w: int, cells: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    small = rng.random((cells, cells)).astype(np.float32)
    im = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.Resampling.BICUBIC)
    return np.asarray(im, dtype=np.float32) / 255.0


# --------------------------------------------------------------------------- wood


def wood_field(w: int, h: int, base, dark, grain_axis: str = "x", seed: int = 1, phase: float = 0.0) -> np.ndarray:
    """Lacquered hardwood: long flowing fibres, soft cathedral arches and fine pores."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    a = xx if grain_axis == "x" else yy
    b = yy if grain_axis == "x" else xx
    span_a = w if grain_axis == "x" else h
    span_b = h if grain_axis == "x" else w
    n1 = smooth_noise(h, w, 4, seed) - 0.5
    n2 = smooth_noise(h, w, 16, seed + 7) - 0.5
    n3 = rng.normal(0, 1, (h, w)).astype(np.float32)
    flow = b / span_b
    along = a / span_a
    # slow waviness of the fibres along the board
    wobble = np.sin(along * 4.4 + phase) * 0.75 + np.sin(along * 9.7 + phase * 1.7) * 0.28
    # cathedral arches: nested loops that bend around a drifting centre
    centre = 0.5 + (smooth_noise(h, w, 3, seed + 31) - 0.5) * 0.16
    arch = np.exp(-((flow - centre) ** 2) * 30.0) * np.sin((flow - centre) * 70.0 + n1 * 5.0) * 0.9
    rings = np.sin((flow * 24.0 + wobble + n1 * 3.6) * math.pi)
    lines = np.sin((flow * 68.0 + wobble * 1.7 + n1 * 5.4 + arch * 0.9) * math.pi) * 0.30
    fibres = np.sin((flow * 270.0 + n2 * 3.2 + wobble * 2.4) * math.pi) * 0.10
    pores = np.sin((a * 0.085 + b * 1.75 + n2 * 9.0) * math.pi) * 0.035
    value = 0.5 + rings * 0.125 + lines * 0.085 + arch * 0.095 + n1 * 0.30 + n2 * 0.10 + fibres + pores + n3 * 0.014
    value = np.clip(value, 0, 1)[..., None]
    # three-stop tint: dark heartwood -> base tone -> warm satin highlight
    hi = np.clip(base * 1.24 + 10, 0, 255)
    t = value
    low = dark + (base - dark) * np.clip(t / 0.5, 0, 1)
    high = base + (hi - base) * np.clip((t - 0.5) / 0.5, 0, 1)
    arr = np.where(t < 0.5, low, high)
    return arr.astype(np.float32)


# --------------------------------------------------------------------------- marble


def marble_field(w: int, h: int, base, shade, vein, seed: int = 1, phase: float = 0.0, vein_alpha: float = 0.8) -> np.ndarray:
    """Polished marble: soft mineral clouds crossed by warped veins and hairline cracks."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u = xx / w
    v = yy / h
    n1 = smooth_noise(h, w, 4, seed) - 0.5
    n2 = smooth_noise(h, w, 11, seed + 11) - 0.5
    n3 = smooth_noise(h, w, 28, seed + 23) - 0.5
    # flow runs diagonally across the tile; gentle turbulence bends the veins into long streaks
    f = (u * 0.92 + v * 0.70) * 2.35 + phase * 0.6
    warp = f + n1 * 1.55 + n2 * 0.55
    ridge = 1.0 - np.abs(np.sin(warp * math.pi))
    main_veins = np.clip(ridge, 0, 1) ** 18.0
    fine = np.clip(1.0 - np.abs(np.sin((warp * 2.05 + n2 * 1.6 + 0.35) * math.pi)) * 9.0, 0, 1) ** 2.0
    cloud = np.clip(0.5 + n1 * 1.10 + n2 * 0.62 + n3 * 0.30, 0, 1)[..., None]
    arr = shade * (1.0 - cloud) + base * (0.22 + 0.78 * cloud)
    fine_a = (fine * 0.34)[..., None]
    arr = arr * (1.0 - fine_a) + vein * fine_a
    main_a = (main_veins * vein_alpha)[..., None]
    arr = arr * (1.0 - main_a) + vein * main_a
    # soft mineral bloom around the main veins
    bloom = np.clip(ridge, 0, 1) ** 5.0 * 0.14
    arr = arr * (1.0 - bloom[..., None]) + vein * bloom[..., None]
    # tiny crystalline speckle
    arr += rng.normal(0, 1, (h, w, 1)).astype(np.float32) * 1.8
    return np.clip(arr, 0, 255).astype(np.float32)


# --------------------------------------------------------------------------- shared helpers


def add_bevel(square: np.ndarray, light=0.10, dark=0.16) -> np.ndarray:
    h, w, _ = square.shape
    out = square.copy()
    edge = 6
    # soft rounded inner bevel: top-left catches light, bottom-right falls into shadow
    for i in range(edge):
        f = 1.0 - i / edge
        out[i, :, :] += 255 * light * f * 0.42
        out[h - 1 - i, :, :] -= 255 * dark * f * 0.48
        out[:i + 1, i, :] += 255 * light * f * 0.30
        out[h - 1 - i, w - 1 - i, :] -= 255 * dark * f * 0.36
        out[:, w - 1 - i, :] -= 255 * dark * f * 0.26
        out[:, i, :] += 255 * light * f * 0.14
    # dark seam where two squares meet
    out[0, :, :] *= 0.80
    out[:, 0, :] *= 0.80
    return np.clip(out, 0, 255)


def finish_board(name: str, full: np.ndarray) -> Image.Image:
    """Applies studio lighting, lacquer sheen, vignette and a carved frame; writes all copies."""
    side = full.shape[0]
    yy, xx = np.mgrid[0:side, 0:side].astype(np.float32) / side
    # warm directional studio light from the top-left
    light_grad = 1.10 - 0.19 * (xx * 0.55 + yy * 0.65)
    vignette = 1.0 - 0.15 * np.clip(((xx - 0.5) ** 2 + (yy - 0.5) ** 2) * 2.3, 0, 1)
    full = full * (light_grad * vignette)[..., None]
    # diagonal satin sheen across the whole board
    sheen = np.exp(-(((xx + yy) * 0.5 - 0.30) ** 2) * 26.0) * 0.055
    sheen2 = np.exp(-(((xx + yy) * 0.5 - 0.52) ** 2) * 90.0) * 0.028
    full += (sheen + sheen2)[..., None] * np.array([255, 236, 205], dtype=np.float32)
    # carved outer frame: dark rail, inner gold-brown trim line, soft inner shadow
    edge = 9
    full[:edge, :, :] *= 0.58
    full[-edge:, :, :] *= 0.54
    full[:, :edge, :] *= 0.58
    full[:, -edge:, :] *= 0.54
    trim = np.array([236, 202, 138], dtype=np.float32)
    for off, amt in ((edge, 0.42), (edge + 1, 0.18)):
        full[off, edge:side - edge, :] = full[off, edge:side - edge, :] * (1 - amt) + trim * amt
        full[side - 1 - off, edge:side - edge, :] = full[side - 1 - off, edge:side - edge, :] * (1 - amt * 0.6) + trim * amt * 0.6
        full[edge:side - edge, off, :] = full[edge:side - edge, off, :] * (1 - amt) + trim * amt
        full[edge:side - edge, side - 1 - off, :] = full[edge:side - edge, side - 1 - off, :] * (1 - amt * 0.6) + trim * amt * 0.6
    full[edge + 2:edge + 7, :, :] *= 0.90
    full[:, edge + 2:edge + 7, :] *= 0.92
    img = Image.fromarray(np.clip(full, 0, 255).astype(np.uint8), "RGB")
    p = WEB / "board" / f"board_{name}.png"
    img.save(p, optimize=True)
    d = ASSETS / f"board_{name}.imageset"
    d.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(p, d / f"board_{name}.png")
    (d / "Contents.json").write_text(json.dumps({
        "images": [{"filename": f"board_{name}.png", "idiom": "universal", "scale": "1x"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")
    return img


def gloss_tile(tile: np.ndarray, is_light: bool) -> np.ndarray:
    """Adds a subtle lacquer glint in the top-left corner of each square."""
    sq = tile.shape[0]
    yy, xx = np.mgrid[0:sq, 0:sq].astype(np.float32) / sq
    glint = np.exp(-(((xx * 0.75 + yy * 0.75) - 0.16) ** 2) * 34.0) * (0.085 if is_light else 0.05)
    tile = tile + glint[..., None] * np.array([255, 244, 220], dtype=np.float32)
    return np.clip(tile, 0, 255)


def make_wood_board(name: str, light_hex: str, dark_hex: str, grain="x", seed=10) -> Image.Image:
    sq = CELL
    full = np.zeros((sq * 8, sq * 8, 3), dtype=np.float32)
    light = hex_rgb(light_hex)
    dark = hex_rgb(dark_hex)
    for r in range(8):
        for f in range(8):
            is_light = (r + f) % 2 == 0  # a8 is light, a1 is dark
            base = light if is_light else dark
            tone = 1.0 + RNG.uniform(-0.050, 0.050)
            rank = 7 - r
            idx = rank * 8 + f
            tile = wood_field(sq, sq, base, base * (0.60 if is_light else 0.54), grain_axis=grain,
                              seed=seed + idx * 13, phase=float((f - r) * 0.35))
            tile *= tone
            tile = gloss_tile(tile, is_light=is_light)
            tile = add_bevel(tile, 0.10 if is_light else 0.07, 0.11 if is_light else 0.20)
            full[r * sq:(r + 1) * sq, f * sq:(f + 1) * sq, :] = tile
    return finish_board(name, full)


def make_marble_board(name: str, light_hex: str, light_shade: str, light_vein: str,
                      dark_hex: str, dark_shade: str, dark_vein: str, vein_alpha=0.8, seed=120) -> Image.Image:
    sq = CELL
    full = np.zeros((sq * 8, sq * 8, 3), dtype=np.float32)
    light, light_s, light_v = hex_rgb(light_hex), hex_rgb(light_shade), hex_rgb(light_vein)
    dark, dark_s, dark_v = hex_rgb(dark_hex), hex_rgb(dark_shade), hex_rgb(dark_vein)
    for r in range(8):
        for f in range(8):
            is_light = (r + f) % 2 == 0
            tone = 1.0 + RNG.uniform(-0.035, 0.035)
            rank = 7 - r
            idx = rank * 8 + f
            if is_light:
                tile = marble_field(sq, sq, light, light_s, light_v, seed=seed + idx * 17,
                                    phase=float((f - r) * 0.41), vein_alpha=vein_alpha * 0.30)
            else:
                tile = marble_field(sq, sq, dark, dark_s, dark_v, seed=seed + 500 + idx * 17,
                                    phase=float((r + f) * 0.37), vein_alpha=vein_alpha)
            tile *= tone
            tile = gloss_tile(tile, is_light=is_light)
            tile = add_bevel(tile, 0.11 if is_light else 0.08, 0.10 if is_light else 0.22)
            full[r * sq:(r + 1) * sq, f * sq:(f + 1) * sq, :] = tile
    return finish_board(name, full)


# --------------------------------------------------------------------------- backgrounds and UI


def make_walnut_bg():
    w = h = 1024
    arr = wood_field(w, h, hex_rgb("#3B2417"), hex_rgb("#140C08"), grain_axis="x", seed=801)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32) / w
    rr = np.sqrt((xx - 0.5) ** 2 + (yy - 0.5) ** 2)
    arr *= (0.78 - rr * 0.35)[..., None]
    # subtle warm light pool upper left
    pool = np.exp(-(((xx - 0.22) ** 2 + (yy - 0.12) ** 2) * 4.5)) * 0.22
    arr += np.array([120, 74, 30], dtype=np.float32) * pool[..., None]
    img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")
    p = WEB / "ui" / "bg_walnut.jpg"
    img.save(p, quality=90, optimize=True)
    d = ASSETS / "bg_walnut.imageset"
    d.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(p, d / "bg_walnut.jpg")
    (d / "Contents.json").write_text(json.dumps({
        "images": [{"filename": "bg_walnut.jpg", "idiom": "universal", "scale": "1x"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")
    return img


def rounded_mask(size: int, box, radius: int) -> Image.Image:
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle(box, radius=radius, fill=255)
    return m


def make_wall_block():
    """Carved keystone slab with chiselled bricks, a gold inlay rune and a soft drop shadow."""
    w = h = 256
    rng = np.random.default_rng(77)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    # stone grain: banded noise + speckle
    n1 = smooth_noise(h, w, 9, 5) - 0.5
    n2 = smooth_noise(h, w, 26, 9) - 0.5
    speck = rng.normal(0, 1, (h, w)).astype(np.float32)
    stone_val = 0.5 + n1 * 0.75 + n2 * 0.35 + speck * 0.06
    stone_val = np.clip(stone_val, 0, 1)[..., None]
    slate_dark = np.array([58, 56, 58], dtype=np.float32)
    slate_light = np.array([142, 136, 124], dtype=np.float32)
    face = slate_dark + (slate_light - slate_dark) * stone_val
    # light from the top-left across the slab
    grad = (1.16 - (xx / w) * 0.20 - (yy / h) * 0.34)[..., None]
    face = np.clip(face * grad, 0, 255)

    # --- base canvas with soft shadow
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((16, 24, 240, 246), radius=34, fill=(0, 0, 0, 185))
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(7)))

    slab = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    slab.paste(Image.fromarray(face.astype(np.uint8), "RGB"), (0, 0))
    mask = rounded_mask(w, (16, 16, 240, 238), 32)
    slab.putalpha(mask)
    canvas = Image.alpha_composite(canvas, slab)

    d = ImageDraw.Draw(canvas)
    # dark bronze outer rim + inner chiselled edge
    d.rounded_rectangle((16, 16, 240, 238), radius=32, outline=(24, 20, 18, 255), width=7)
    d.rounded_rectangle((22, 22, 234, 232), radius=27, outline=(214, 176, 104, 220), width=3)
    d.rounded_rectangle((28, 28, 228, 226), radius=22, outline=(70, 62, 54, 200), width=3)
    # top-left highlight and bottom-right shade inside the bevel
    d.arc((26, 26, 230, 230), 185, 300, fill=(248, 232, 198, 170), width=4)
    d.arc((26, 26, 230, 230), 10, 120, fill=(18, 14, 12, 190), width=5)

    # --- brick courses (staggered), with mortar groove + lit lower lip
    bricks = [
        (36, 34, 128, 86), (128, 34, 220, 86),
        (36, 94, 84, 146), (84, 94, 172, 146), (172, 94, 220, 146),
        (36, 154, 136, 210), (136, 154, 220, 210),
    ]
    for (x0, y0, x1, y1) in bricks:
        d.rounded_rectangle((x0, y0, x1, y1), radius=6, outline=(30, 26, 24, 235), width=4)
        d.line((x0 + 6, y1 - 2, x1 - 6, y1 - 2), fill=(214, 204, 182, 110), width=2)
        d.line((x0 + 6, y0 + 2, x1 - 6, y0 + 2), fill=(230, 220, 198, 70), width=2)

    # --- chipped corners and hairline cracks
    d.polygon([(204, 24), (226, 24), (222, 44), (208, 38)], fill=(30, 26, 24, 235))
    d.line((150, 36, 160, 58, 148, 72, 156, 84), fill=(26, 22, 20, 220), width=3)
    d.line((52, 100, 72, 110, 66, 126), fill=(26, 22, 20, 210), width=3)
    d.line((180, 160, 196, 172, 190, 190), fill=(26, 22, 20, 210), width=3)

    # --- gold inlay shield rune in the centre, with glow
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    cx, cy = 128, 132
    shield = [(cx, cy - 34), (cx + 30, cy - 22), (cx + 28, cy + 8), (cx, cy + 36), (cx - 28, cy + 8), (cx - 30, cy - 22)]
    gd.polygon(shield, fill=(255, 206, 110, 230))
    glow = glow.filter(ImageFilter.GaussianBlur(9))
    canvas = Image.alpha_composite(canvas, glow)
    d = ImageDraw.Draw(canvas)
    # dark medallion behind the rune
    d.ellipse((88, 92, 168, 172), fill=(34, 28, 24, 235), outline=(212, 172, 98, 255), width=4)
    d.ellipse((95, 99, 161, 165), outline=(120, 92, 48, 220), width=2)
    inner_shield = [(cx, cy - 27), (cx + 23, cy - 18), (cx + 21, cy + 6), (cx, cy + 28), (cx - 21, cy + 6), (cx - 23, cy - 18)]
    d.polygon(inner_shield, fill=(241, 198, 106, 255), outline=(126, 88, 36, 255))
    d.line((cx, cy - 18, cx, cy + 18), fill=(52, 34, 14, 235), width=4)
    d.line((cx - 12, cy - 4, cx + 12, cy - 4), fill=(52, 34, 14, 235), width=4)
    d.line((cx - 8, cy + 8, cx + 8, cy + 8), fill=(52, 34, 14, 200), width=3)
    # specular glints
    d.line((112, 100, 138, 96), fill=(255, 246, 214, 200), width=3)
    d.line((120, 88, 150, 88), fill=(255, 246, 214, 120), width=2)

    img = canvas.filter(ImageFilter.GaussianBlur(0.3))
    p = WEB / "ui" / "wall_block.png"
    img.save(p, optimize=True)
    d2 = ASSETS / "wall_block.imageset"
    d2.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(p, d2 / "wall_block.png")
    (d2 / "Contents.json").write_text(json.dumps({
        "images": [{"filename": "wall_block.png", "idiom": "universal", "scale": "1x"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")


def make_app_icon(bg_img: Image.Image):
    size = 1024
    icon = bg_img.resize((size, size), Image.Resampling.LANCZOS).convert("RGB")
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gp = glow.load()
    for y in range(size):
        for x in range(0, size, 2):
            dist = math.hypot((x - 512) / 600, (y - 500) / 600)
            a = max(0, int(115 * (1 - dist))) if dist < 1 else 0
            if a:
                gp[x, y] = (216, 168, 78, a)
                if x + 1 < size:
                    gp[x + 1, y] = (216, 168, 78, a)
    icon = Image.alpha_composite(icon.convert("RGBA"), glow.filter(ImageFilter.GaussianBlur(36)))
    d = ImageDraw.Draw(icon)
    # gold ring
    d.ellipse((104, 104, 920, 920), outline=(221, 176, 90, 235), width=18)
    d.ellipse((132, 132, 892, 892), outline=(120, 83, 35, 200), width=6)
    # checker plinth
    tile = 104
    ox, oy = 512 - tile * 2, 742
    for r in range(2):
        for c in range(4):
            col = (232, 201, 152, 235) if (r + c) % 2 == 0 else (116, 68, 39, 235)
            d.rectangle((ox + c * tile, oy + r * tile, ox + (c + 1) * tile, oy + (r + 1) * tile), fill=col)
    d.rectangle((ox, oy, ox + tile * 4, oy + tile * 2), outline=(42, 26, 16, 255), width=14)
    icon = icon.convert("RGBA")
    # king piece on top
    king = Image.open(WEB / "pieces" / "piece_classic_wK.png").convert("RGBA")
    king = king.resize((640, 640), Image.Resampling.LANCZOS)
    sh = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sh)
    sd.ellipse((286, 742, 738, 800), fill=(0, 0, 0, 150))
    icon = Image.alpha_composite(icon, sh.filter(ImageFilter.GaussianBlur(20)))
    icon.alpha_composite(king, (192, 112))
    # gold sparkle accents
    d = ImageDraw.Draw(icon)
    for (cx, cy, r) in [(262, 300, 16), (778, 392, 12), (734, 238, 8)]:
        pts = [(cx, cy - r * 2), (cx + r * 0.45, cy - r * 0.45), (cx + r * 2, cy), (cx + r * 0.45, cy + r * 0.45),
               (cx, cy + r * 2), (cx - r * 0.45, cy + r * 0.45), (cx - r * 2, cy), (cx - r * 0.45, cy - r * 0.45)]
        d.polygon(pts, fill=(255, 227, 160, 235))
    final = icon.convert("RGB")
    d = ASSETS / "AppIcon.appiconset"
    d.mkdir(parents=True, exist_ok=True)
    final.save(d / "AppIcon-1024.png", optimize=True)
    (d / "Contents.json").write_text(json.dumps({
        "images": [{"filename": "AppIcon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")
    final.resize((512, 512), Image.Resampling.LANCZOS).save(PREVIEW / "appicon-preview.jpg", quality=92)


def write_single_imageset(name: str, raw: Path, filename: str | None = None):
    d = ASSETS / f"{name}.imageset"
    d.mkdir(parents=True, exist_ok=True)
    fn = filename or raw.name
    shutil.copyfile(raw, d / fn)
    (d / "Contents.json").write_text(json.dumps({
        "images": [{"filename": fn, "idiom": "universal", "scale": "1x"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")


def make_backgrounds():
    # Menu hero is generated separately (tools/hero.jpg) and copied into the asset catalog.
    hero = ROOT / "tools" / "hero.jpg"
    if hero.exists():
        shutil.copyfile(hero, WEB / "ui" / "hero.jpg")
        write_single_imageset("menu_hero", WEB / "ui" / "hero.jpg")


def main():
    boards = {}
    boards["walnut"] = make_wood_board("walnut", "#E5C08B", "#7A482B", grain="x", seed=10)
    boards["green"] = make_wood_board("green", "#EFE2C6", "#3B7254", grain="y", seed=40)
    boards["slate"] = make_wood_board("slate", "#D4DCE6", "#354253", grain="x", seed=70)
    boards["burgundy"] = make_wood_board("burgundy", "#F0E1CC", "#6A2830", grain="y", seed=95)
    boards["obsidian"] = make_marble_board(
        "obsidian",
        light_hex="#DED3BF", light_shade="#B7A98F", light_vein="#7E6F5A",
        dark_hex="#23262F", dark_shade="#0D0F14", dark_vein="#D6AE68",
        vein_alpha=0.78, seed=140)
    boards["jade"] = make_marble_board(
        "jade",
        light_hex="#EAE4D2", light_shade="#C5BBA4", light_vein="#9E9078",
        dark_hex="#2C7264", dark_shade="#10382F", dark_vein="#B9E8D4",
        vein_alpha=0.72, seed=260)
    bg = make_walnut_bg()
    make_wall_block()
    make_app_icon(bg)
    make_backgrounds()
    # preview sheet (downscaled)
    preview = Image.new("RGB", (6 * 258 + 10, 810), "#1b130e")
    for i, (name, img) in enumerate(boards.items()):
        preview.paste(img.resize((250, 250), Image.Resampling.LANCZOS), (10 + i * 258, 10))
    preview.paste(bg.resize((250, 250), Image.Resampling.LANCZOS), (10, 275))
    wall = Image.open(WEB / "ui" / "wall_block.png").convert("RGBA").resize((200, 200), Image.Resampling.LANCZOS)
    preview.paste(wall, (280, 300), wall)
    if (WEB / "ui" / "hero.jpg").exists():
        hero = Image.open(WEB / "ui" / "hero.jpg").convert("RGB")
        hero.thumbnail((520, 250), Image.Resampling.LANCZOS)
        preview.paste(hero, (500, 280))
    preview.save(PREVIEW / "textures-preview.jpg", quality=90)
    crop = boards["walnut"].crop((0, 0, 420, 420)).resize((300, 300), Image.Resampling.LANCZOS)
    crop.save(PREVIEW / "walnut-crop.jpg", quality=90)
    print("Textures, boards, app icon, and preview written.")


if __name__ == "__main__":
    main()
