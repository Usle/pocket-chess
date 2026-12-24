#!/usr/bin/env python3
"""Coarse cross-reference check for Pocket Chess Swift sources.

For a list of known receivers (properties of our own types), it verifies that
every member name used after `receiver.` or `receiver?.` is declared somewhere
in the project's Swift sources. It is not a substitute for a compiler, but it
catches typos in member names before waiting for a CI round trip.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = sorted(
    p for p in ROOT.rglob("*.swift")
    if "build" not in p.parts and ".git" not in p.parts
)

DECL_PAT = re.compile(
    r"\b(?:var|let|func|case)\s+([A-Za-z_][A-Za-z0-9_]*)"
)

RECEIVERS = {
    "settings": "AppSettings",
    "session": "GameSession",
    "pending": "PendingPowerAction",
    "hands": "PlayerHands",
    "card": "PowerCard",
    "effects": "PowerEffects",
    "snapshot": "MatchSnapshot",
    "Haptics": "Haptics",
    "PowerDeckBuilder": "PowerDeckBuilder",
    "PowerCardCatalog": "PowerCardCatalog",
    "NetworkInfo": "NetworkInfo",
    "StaticWebServer": "StaticWebServer",
    "WebSocketCodec": "WebSocketCodec",
    "HTTPParser": "HTTPParser",
    "SnapshotBuilder": "SnapshotBuilder",
    "WireCodec": "WireCodec",
    "ChessAI": "ChessAI",
    "SoundManager": "SoundManager",
    "GameSession": "GameSession",
    "MatchServer": "MatchServer",
    "AppSettings": "AppSettings",
}

# Members provided by Swift/Foundation/SwiftUI/UIKit or by synthesized Codable/Identifiable/Hashable conformances.
SWIFT_BUILTINS = {
    "self", "init", "Type", "some", "none", "map", "flatMap", "compactMap", "filter", "first", "last",
    "count", "isEmpty", "contains", "allSatisfy", "sorted", "sort", "append", "removeAll", "remove",
    "removeLast", "removeFirst", "insert", "enumerated", "prefix", "suffix", "joined", "reduce",
    "forEach", "min", "max", "randomElement", "shuffled", "index", "indices", "startIndex", "endIndex",
    "description", "hashValue", "rawValue", "id", "title", "lowercased", "uppercased", "hasPrefix",
    "hasSuffix", "replacingOccurrences", "trimmingCharacters", "data", "string", "count", "name",
    "shared", "standard", "main", "current", "general", "systemName", "init", "dictionary", "array",
    "stringValue", "doubleValue", "integerValue", "intValue", "setValue", "value", "key", "tag",
    "offset", "element", "publisher", "removeDuplicates", "sink", "store", "assign", "objectWillChange",
    "send", "subject", "decode", "encode", "contains", "isSuperset", "isSubset", "union", "intersection",
    "subtracting", "insert", "update", "formUnion", "formIntersection", "toggle", "clamped",
    "firstIndex", "lastIndex", "distance", "index", "key", "value", "next", "previous", "upperBound",
    "lowerBound", "arc4random_uniform", "random", "now", "zero", "pi", "infinity", "nan",
    "setCategory", "setActive",
}

def main() -> int:
    decls: set[str] = set()
    sources: dict[Path, str] = {}
    for path in FILES:
        text = path.read_text(encoding="utf-8")
        sources[path] = text
        decls.update(DECL_PAT.findall(text))
    # Also allow argument labels: `label Name:` in func declarations.
    for path, text in sources.items():
        for m in re.finditer(r"\bfunc\s+[A-Za-z_][A-Za-z0-9_]*\s*(?:<[^>]*>)?\s*\(([^)]*)\)", text, re.S):
            for arg in m.group(1).split(","):
                part = arg.strip()
                if not part:
                    continue
                label = part.split(":")[0].split()[0].strip()
                if label and label != "_":
                    decls.add(label)
    problems: list[str] = []
    for receiver in RECEIVERS:
        pat = re.compile(rf"\b{re.escape(receiver)}\??\.([A-Za-z_][A-Za-z0-9_]*)")
        for path, text in sources.items():
            for lineno, line in enumerate(text.splitlines(), start=1):
                if line.lstrip().startswith("//"):
                    continue
                for m in pat.finditer(line):
                    member = m.group(1)
                    if member in decls or member in SWIFT_BUILTINS or member[0].isupper():
                        continue
                    problems.append(f"{path.relative_to(ROOT)}:{lineno}: {receiver}.{member}")
    if problems:
        print("\n".join(sorted(set(problems))))
        print(f"{len(set(problems))} possible unresolved members")
        return 1
    print("no unresolved members for checked receivers")
    return 0


if __name__ == "__main__":
    sys.exit(main())
