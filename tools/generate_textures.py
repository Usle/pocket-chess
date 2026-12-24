#!/usr/bin/env python3
"""Generates original wood textures, four board themes, a stone wall block, app icon and launch art."""
from __future__ import annotations

import json
import math
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / "WebAssets"
ASSETS = ROOT / "PocketChess" / "Resources" / "Assets.xcassets"
PREVIEW = ROOT / "build" / "art"
PREVIEW.mkdir(parents=True, exist_ok=True)
(WEB / "board").mkdir(parents=True, exist_ok=True)
(WEB / "ui").mkdir(parents=True, exist_ok=True)
RNG = np.random.default_rng(412)


def hex_rgb(h: str):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32)


def smooth_noise(h: int, w: int, cells: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    small = rng.random((cells, cells)).astype(np.float32)
    im = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.Resampling.BICUBIC)
    return np.asarray(im, dtype=np.float32) / 255.0


def wood_field(w: int, h: int, base, dark, grain_axis: str = "x", seed: int = 1, phase: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    a = xx if grain_axis == "x" else yy
    b = yy if grain_axis == "x" else xx
    n1 = smooth_noise(h, w, 5, seed) - 0.5
    n2 = smooth_noise(h, w, 19, seed + 7) - 0.5
    n3 = rng.normal(0, 1, (h, w)).astype(np.float32)
    # Long flowing wood fibres plus fine pore noise.
    flow = b / (h if grain_axis == "x" else w)
    rings = np.sin((flow * 42.0 + n1 * 5.2 + np.sin(a * 0.011 + phase) * 1.1) * math.pi)
    streaks = np.sin((flow * 115.0 + n1 * 8.0 + phase * 2.0) * math.pi) * 0.35
    fibres = np.sin((flow * 430.0 + n2 * 3.0) * math.pi) * 0.12
    value = 0.5 + rings * 0.17 + streaks * 0.10 + n1 * 0.34 + n2 * 0.12 + fibres + n3 * 0.022
    value = np.clip(value, 0, 1)[..., None]
    # A second tint step adds warm/cool depth between dark and light board tones.
    arr = dark * (1 - value) + base * value
    return arr


def add_bevel(square: np.ndarray, light=0.10, dark=0.16) -> np.ndarray:
    h, w, _ = square.shape
    out = square.copy()
    edge = 5
    # soft inner bevel; top-left catches light, bottom-right falls into shadow
    for i in range(edge):
        f = (1 - i / edge)
        out[i, :, :] += 255 * light * f * 0.45
        out[:i + 1, i, :] += 255 * light * f * 0.35
        out[h - 1 - i, :, :] -= 255 * dark * f * 0.55
        out[:, w - 1 - i, :] -= 255 * dark * f * 0.35
        out[:i + 1, :, :] -= 255 * dark * f * 0.15
        out[:, :i + 1, :] += 255 * light * f * 0.12
    # one-pixel dark seam between squares
    out[0, :, :] *= 0.86
    out[:, 0, :] *= 0.86
    return np.clip(out, 0, 255)


def make_board(light_hex, dark_hex, name: str, grain="x", seed=10):
    sq = 128
    full = np.zeros((sq * 8, sq * 8, 3), dtype=np.float32)
    light = hex_rgb(light_hex)
    dark = hex_rgb(dark_hex)
    for r in range(8):
        for f in range(8):
            is_light = (r + f) % 2 == 0  # a8 is light, a1 is dark
            base = light if is_light else dark
            tone = 1.0 + RNG.uniform(-0.055, 0.055)
            # Setup board perspective: display row 0 = rank 8.
            rank = 7 - r
            idx = rank * 8 + f
            tile = wood_field(sq, sq, base, base * (0.62 if is_light else 0.56), grain_axis=grain,
                              seed=seed + idx * 13, phase=float((f - r) * 0.35))
            tile *= tone
            # Slight variation of grain direction by rank for a crafted wooden board.
            tile = add_bevel(tile, 0.09 if is_light else 0.06, 0.10 if is_light else 0.18)
            full[r * sq:(r + 1) * sq, f * sq:(f + 1) * sq, :] = tile
    # Warm directional studio light from the top-left.
    yy, xx = np.mgrid[0:sq * 8, 0:sq * 8].astype(np.float32) / (sq * 8)
    light_grad = 1.10 - 0.20 * (xx * 0.55 + yy * 0.65)
    vignette = 1.0 - 0.12 * np.clip(((xx - 0.5) ** 2 + (yy - 0.5) ** 2) * 2.2, 0, 1)
    full *= (light_grad * vignette)[..., None]
    img = Image.fromarray(np.clip(full, 0, 255).astype(np.uint8), "RGB")
    p = WEB / "board" / f"board_{name}.png"
    img.save(p, optimize=True)
    # Asset catalog imageset
    d = ASSETS / f"board_{name}.imageset"
    d.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(p, d / f"board_{name}.png")
    (d / "Contents.json").write_text(json.dumps({
        "images": [{"filename": f"board_{name}.png", "idiom": "universal", "scale": "1x"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")
    return img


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


def make_wall_block():
    w = h = 256
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # stone slab with brick joints and gold-ish rim so it reads on either square colour
    d.rounded_rectangle((14, 20, 242, 238), radius=26, fill=(83, 78, 72, 245), outline=(28, 22, 18, 255), width=7)
    d.rounded_rectangle((24, 30, 232, 222), radius=20, fill=(116, 108, 98, 245))
    d.rounded_rectangle((24, 30, 232, 222), radius=20, outline=(176, 164, 146, 180), width=3)
    joints = [(30, 92, 226, 92), (30, 160, 226, 160), (118, 32, 118, 92), (166, 92, 166, 160), (88, 160, 88, 220)]
    for x0, y0, x1, y1 in joints:
        d.line((x0, y0, x1, y1), fill=(45, 40, 36, 230), width=6)
    # top highlight and bottom shadow
    d.line((42, 40, 214, 40), fill=(230, 218, 196, 120), width=4)
    d.line((40, 212, 216, 212), fill=(25, 20, 16, 150), width=5)
    # cracks / chips
    d.line((150, 42, 158, 66, 146, 78), fill=(50, 44, 38, 170), width=3)
    d.line((60, 126, 82, 136, 78, 150), fill=(50, 44, 38, 170), width=3)
    img = img.filter(ImageFilter.GaussianBlur(0.35))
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
    overlay = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    # radial warm glow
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
    # soft shadow behind piece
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
    boards["walnut"] = make_board("#E5C08B", "#7A482B", "walnut", grain="x", seed=10)
    boards["green"] = make_board("#EFE2C6", "#3B7254", "green", grain="y", seed=40)
    boards["slate"] = make_board("#D4DCE6", "#354253", "slate", grain="x", seed=70)
    boards["burgundy"] = make_board("#F0E1CC", "#6A2830", "burgundy", grain="y", seed=95)
    bg = make_walnut_bg()
    make_wall_block()
    make_app_icon(bg)
    make_backgrounds()
    # preview sheet (downscaled)
    preview = Image.new("RGB", (1040, 540), "#1b130e")
    for i, (name, img) in enumerate(boards.items()):
        preview.paste(img.resize((250, 250), Image.Resampling.LANCZOS), (10 + i * 258, 10))
    preview.paste(bg.resize((250, 250), Image.Resampling.LANCZOS), (10, 275))
    if (WEB / "ui" / "hero.jpg").exists():
        hero = Image.open(WEB / "ui" / "hero.jpg").convert("RGB")
        hero.thumbnail((520, 250), Image.Resampling.LANCZOS)
        preview.paste(hero, (280, 280))
    preview.save(PREVIEW / "textures-preview.jpg", quality=90)
    print("Textures, boards, app icon, and preview written.")


if __name__ == "__main__":
    main()
