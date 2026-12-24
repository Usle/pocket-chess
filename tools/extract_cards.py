#!/usr/bin/env python3
"""Extract the 24 Power Chess cards from the supplied 1536x1024 reference sheet.

The reference is a 6 x 4 grid of hand-drawn cards. Card rows are not the same
height, so each crop is found from the dark border lines inside each grid cell.
Outputs:
  - WebAssets/cards/card_<id>.png (raw files for the Safari client)
  - PocketChess/Resources/Assets.xcassets/Cards/card_<id>.imageset/ (native app)
  - docs/cards/contact-sheet.png (verification sheet)
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "REFERENCE.jpeg"
if not SRC.exists():
    SRC = ROOT / "docs" / "reference" / "card-sheet.jpg"

NAMES = [
    # Row 1
    "king_royal_shield", "king_royal_retreat", "king_emergency_call",
    "king_last_stand", "rook_rooks_sprint", "rook_castle_wall",
    # Row 2
    "rook_cannon", "rook_teleport", "queen_sniper", "queen_queens_gambit",
    "queen_royal_dominance", "queen_chaos_move",
    # Row 3
    "bishop_long_shot", "bishop_portal", "bishop_diagonal_barrage",
    "bishop_color_control", "knight_knight_jump", "knight_double_jump",
    # Row 4
    "knight_fork", "knight_swap", "pawn_en_passant", "pawn_promotion_boost",
    "pawn_pawn_rush", "pawn_sacrifice",
]

# Six column cells and four row cells in the 1536 x 1024 sheet.
COL_CELLS = [(1, 255), (255, 511), (512, 767), (767, 1022), (1023, 1279), (1280, 1535)]
ROW_CELLS = [(1, 295), (295, 553), (553, 794), (794, 1023)]


def find_card_bounds(gray: np.ndarray, x0: int, x1: int, y0: int, y1: int):
    cell = gray[y0:y1, x0:x1]
    h, w = cell.shape
    col_dark = (cell < 95).sum(axis=0)
    row_dark = (cell < 95).sum(axis=1)
    xs = np.where(col_dark > h * 0.55)[0]
    ys = np.where(row_dark > w * 0.55)[0]
    if len(xs) == 0 or len(ys) == 0:
        raise RuntimeError(f"Could not find border in cell {(x0, y0, x1, y1)}")
    return (x0 + int(xs.min()), y0 + int(ys.min()), x0 + int(xs.max()) + 1, y0 + int(ys.max()) + 1)


def write_imageset(asset_root: Path, name: str, png: Path):
    imageset = asset_root / f"{name}.imageset"
    imageset.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(png, imageset / png.name)
    contents = {
        "images": [{"filename": png.name, "idiom": "universal", "scale": "1x"}],
        "info": {"author": "xcode", "version": 1},
    }
    (imageset / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n", encoding="utf-8")


def main():
    im = Image.open(SRC).convert("RGB")
    if im.size != (1536, 1024):
        raise SystemExit(f"Expected 1536x1024 reference, got {im.size}")
    gray = np.array(im.convert("L"))
    web_dir = ROOT / "WebAssets" / "cards"
    web_dir.mkdir(parents=True, exist_ok=True)
    asset_root = ROOT / "PocketChess" / "Resources" / "Assets.xcassets" / "Cards"
    asset_root.mkdir(parents=True, exist_ok=True)
    docs_dir = ROOT / "docs" / "cards"
    docs_dir.mkdir(parents=True, exist_ok=True)

    crops = []
    idx = 0
    for ri, (y0, y1) in enumerate(ROW_CELLS):
        for ci, (x0, x1) in enumerate(COL_CELLS):
            name = NAMES[idx]
            bounds = find_card_bounds(gray, x0, x1, y0, y1)
            card = im.crop(bounds)
            # Keep the original pixels; add a 2 px white breathing margin only.
            padded = Image.new("RGB", (card.width + 4, card.height + 4), "white")
            padded.paste(card, (2, 2))
            png = web_dir / f"card_{name}.png"
            padded.save(png, "PNG", optimize=True)
            write_imageset(asset_root, f"card_{name}", png)
            crops.append((name, padded, bounds))
            print(f"{idx + 1:2d}. {name:28s} {bounds} -> {padded.size}")
            idx += 1

    # Verification contact sheet, rebuilt from the crops (not the source sheet).
    thumb_w, thumb_h, gap = 256, 256, 10
    sheet = Image.new("RGB", (6 * thumb_w + 7 * gap, 4 * thumb_h + 5 * gap), (27, 19, 14))
    draw = ImageDraw.Draw(sheet)
    for i, (name, card, _) in enumerate(crops):
        r, c = divmod(i, 6)
        x = gap + c * (thumb_w + gap)
        y = gap + r * (thumb_h + gap)
        draw.rounded_rectangle((x, y, x + thumb_w, y + thumb_h), radius=12, fill=(244, 232, 210))
        fit = card.copy()
        fit.thumbnail((thumb_w - 16, thumb_h - 16), Image.Resampling.LANCZOS)
        sheet.paste(fit, (x + (thumb_w - fit.width) // 2, y + (thumb_h - fit.height) // 2))
    sheet.save(docs_dir / "contact-sheet.png", optimize=True)
    print(f"Wrote {len(crops)} cards and docs/cards/contact-sheet.png")


if __name__ == "__main__":
    main()
