#!/usr/bin/env python3
"""Composes the menu and browser-lobby hero still from Pocket Chess's own textures and pieces."""
from __future__ import annotations

import math
import random
import shutil
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / "WebAssets"
W, H = 1400, 900
rng = random.Random(7)


def piece(name: str, size: int) -> Image.Image:
    return Image.open(WEB / "pieces" / f"{name}.png").convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)


def shadow_for(size: int, w: int, h: int) -> Image.Image:
    sh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.ellipse((size // 2 - int(size * 0.34), h - (size // 12), size // 2 + int(size * 0.34), h + (size // 24)), fill=(0, 0, 0, 205))
    return sh.filter(ImageFilter.GaussianBlur(size // 28))


def main():
    bg = Image.open(WEB / "ui" / "bg_walnut.jpg").convert("RGB").resize((W, H), Image.Resampling.LANCZOS)
    canvas = bg.filter(ImageFilter.GaussianBlur(2)).convert("RGBA")
    # Deepen the top and left so type stays readable.
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    for y in range(H):
        for x in range(0, W, 4):
            a = int(150 * max(0, 1 - (x / W) * 0.95) + 40 * (y / H))
            sd.rectangle((x, y, x + 4, y + 1), fill=(10, 6, 4, min(210, a)))
    canvas = Image.alpha_composite(canvas, shade)

    # Warm halo behind the board and king.
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gp = glow.load()
    for y in range(H):
        for x in range(W):
            dist = math.hypot((x - 840) / 560, (y - 360) / 370)
            a = max(0.0, 1.0 - dist)
            if a > 0:
                gp[x, y] = (232, 180, 86, int(150 * (a ** 2.2)))
    canvas = Image.alpha_composite(canvas, glow.filter(ImageFilter.GaussianBlur(46)))

    # Board plane: a large crop, rotated a little like a tabletop.
    board = Image.open(WEB / "board" / "board_walnut.png").convert("RGB").resize((1320, 1320), Image.Resampling.LANCZOS)
    board = board.rotate(-7, resample=Image.Resampling.BICUBIC, expand=False)
    # Perspective squash: board lies away from camera.
    board = board.resize((1320, 760), Image.Resampling.LANCZOS)
    board_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    board_layer.paste(board.convert("RGBA"), (430, 360))
    # Fade the board edges into the background with a radial mask.
    mask = Image.new("L", (W, H), 0)
    md = ImageDraw.Draw(mask)
    md.ellipse((170, 420, 1640, 1180), fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(120))
    # Keep the top edge of the board softly feathered.
    board_layer.putalpha(mask)
    canvas = Image.alpha_composite(canvas, board_layer)

    # Darken board slightly for contrast.
    dark = Image.new("RGBA", (W, H), (18, 10, 6, 90))
    canvas = Image.alpha_composite(canvas, dark)

    # Pieces: knight on the left, king hero, pawn foreground.
    placements = [
        ("piece_classic_bN", 520, 300, 520, 0),
        ("piece_classic_wK", 620, 790, 90, 1),
        ("piece_classic_bQ", 430, 1010, 390, 2),
        ("piece_classic_wP", 250, 620, 590, 3),
    ]
    for name, size, x, y, idx in placements:
        img = piece(name, size)
        # Piece shadow at its base.
        sh = shadow_for(size, W, H)
        sh_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        base_y = y + int(size * 0.86)
        sh_layer.paste(sh, (x, 0), Image.new("L", (W, H), 255))
        # Simpler, reliable ellipse shadow:
        sh_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        sd = ImageDraw.Draw(sh_layer)
        sd.ellipse((x + size * 0.18, base_y - size * 0.03, x + size * 0.82, base_y + size * 0.10), fill=(0, 0, 0, 170))
        sh_layer = sh_layer.filter(ImageFilter.GaussianBlur(size * 0.035))
        canvas = Image.alpha_composite(canvas, sh_layer)
        canvas.alpha_composite(img, (x, y))

    # Golden dust and vignette.
    fx = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    fd = ImageDraw.Draw(fx)
    for _ in range(90):
        px, py = rng.randint(420, 1380), rng.randint(60, 650)
        r = rng.choice([1, 1, 2, 2, 3])
        a = rng.randint(55, 150)
        fd.ellipse((px - r, py - r, px + r, py + r), fill=(255, 220, 148, a))
    fx = fx.filter(ImageFilter.GaussianBlur(0.8))
    canvas = Image.alpha_composite(canvas, fx)

    # Vignette border.
    vig = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    vd = ImageDraw.Draw(vig)
    for i in range(90):
        a = int(130 * (i / 90) ** 2.2)
        vd.rectangle((i, i, W - i - 1, H - i - 1), outline=(8, 5, 3, a), width=1)
    canvas = Image.alpha_composite(canvas, vig)

    out = canvas.convert("RGB")
    out.save(ROOT / "build" / "art" / "hero.jpg", quality=91, optimize=True)
    (WEB / "ui").mkdir(parents=True, exist_ok=True)
    out.save(WEB / "ui" / "hero.jpg", quality=88, optimize=True)
    # Native asset catalog copy.
    d = ROOT / "PocketChess" / "Resources" / "Assets.xcassets" / "menu_hero.imageset"
    d.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(WEB / "ui" / "hero.jpg", d / "menu_hero.jpg")
    (d / "Contents.json").write_text('{\n  "images" : [\n    {\n      "filename" : "menu_hero.jpg",\n      "idiom" : "universal",\n      "scale" : "1x"\n    }\n  ],\n  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  }\n}\n')
    print("Hero written", out.size)


if __name__ == "__main__":
    main()
