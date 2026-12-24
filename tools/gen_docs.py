#!/usr/bin/env python3
"""Generates docs/POWER_CARDS.md from PocketChess/Power/PowerCards.swift."""
from __future__ import annotations
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "PocketChess" / "Power" / "PowerCards.swift"
OUT = ROOT / "docs" / "POWER_CARDS.md"

CARD_RE = re.compile(
    r'PowerCard\(id:\s*"([^"]+)",\s*name:\s*"([^"]+)",\s*category:\s*\.(\w+),\s*'
    r'originalText:\s*"((?:[^"\\]|\\.)*)",\s*rulesText:\s*"((?:[^"\\]|\\.)*)"\)',
    re.S,
)

CATEGORY_TITLES = {
    "king": "King cards",
    "rook": "Rook cards",
    "queen": "Queen cards",
    "bishop": "Bishop cards",
    "knight": "Knight cards",
    "pawn": "Pawn cards",
}


def unescape(text: str) -> str:
    return text.replace('\\"', '"').replace("\\n", " ").replace("\\\\", "\\")


def main() -> None:
    source = SRC.read_text(encoding="utf-8")
    cards = CARD_RE.findall(source)
    if len(cards) != 24:
        raise SystemExit(f"expected 24 cards, found {len(cards)}")
    lines = [
        "# Power Chess card reference",
        "",
        "All 24 cards from the supplied reference sheet, in sheet order (6 columns x 4 rows).",
        "Card artwork lives in `PocketChess/Resources/Assets.xcassets/Cards/card_<id>.imageset`",
        "and `WebAssets/cards/card_<id>.png`.",
        "",
        "## General rules",
        "",
        "- Each player brings 6 cards. **Quick Play** deals one random card from each category;",
        "  a **Custom Deck** holds exactly 6 different cards chosen by the player. The opponent of a",
        "  custom deck receives Quick Play cards.",
        "- A Power Card can be played once per game, only on your own turn, and only when no other",
        "  card is waiting for input. Every card takes effect instead of a normal move and ends your turn",
        "  unless it grants extra actions (for example Rook's Sprint or Double Jump).",
        "- While a card is waiting for a target, the prompt bar below the board shows the valid",
        "  squares, choices, **Finish** (when a partial effect may be kept) and **Cancel**. Cancelling",
        "  restores the position before the card was played and does not consume the card.",
        "- Walls, protected pieces and shields last until the opponent completes their next turn.",
        "- Kings can never be captured. Checkmate and stalemate are evaluated after every completed",
        "  card or move. Protected pieces cannot be captured by any normal move or card effect.",
        "- A blocked or impossible card cannot be started: the app explains why instead of wasting it.",
        "",
        "## Card list",
        "",
        "| # | Card | Category | Text on the card |",
        "| --- | --- | --- | --- |",
    ]
    for index, (card_id, name, category, original, _rules) in enumerate(cards, start=1):
        lines.append(f"| {index} | {name} | {category.title()} | {unescape(original)} |")
    lines.append("")

    for category, title in CATEGORY_TITLES.items():
        lines.append(f"## {title}")
        lines.append("")
        for card_id, name, cat, original, rules in cards:
            if cat != category:
                continue
            lines.append(f"### {name}")
            lines.append("")
            lines.append(f"- **ID:** `{card_id}`")
            lines.append(f"- **Artwork:** `card_{card_id}.png`")
            lines.append(f"- **Card text (original):** {unescape(original)}")
            lines.append(f"- **Implemented rule:** {unescape(rules)}")
            lines.append("")
    OUT.write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8")
    print(f"wrote {OUT.relative_to(ROOT)} ({len(cards)} cards, {OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
