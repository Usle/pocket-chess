#!/usr/bin/env python3
"""Packs the project (excluding local/build metadata) into a reproducible source bundle."""
from __future__ import annotations
import hashlib
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "pocket-chess-source.zip"
INCLUDE = ["README.md", "LICENSE", "REFERENCE.jpeg", ".gitignore", ".github", "Config", "docs", "PocketChess", "PocketChess.xcodeproj", "PocketChessTests", "tools", "WebAssets"]
EXCLUDE_PARTS = {".DS_Store", "__pycache__", ".git", "xcuserdata", "node_modules"}


def main():
    OUT.parent.mkdir(parents=True, exist_ok=True)
    files = []
    for item in INCLUDE:
        p = ROOT / item
        if not p.exists():
            print("missing:", p, file=sys.stderr)
            continue
        if p.is_file():
            files.append(p)
        else:
            for f in sorted(p.rglob("*")):
                if not f.is_file():
                    continue
                rel_parts = f.relative_to(ROOT).parts
                if any(part in EXCLUDE_PARTS for part in rel_parts):
                    continue
                if f.suffix in {".pyc", ".xcuserstate"}:
                    continue
                # Workflow files are committed through the GitHub API because the
                # default Actions token is not allowed to modify workflows by git push.
                if ".github" in rel_parts and "workflows" in rel_parts:
                    continue
                files.append(f)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for f in files:
            z.write(f, f.relative_to(ROOT).as_posix())
    digest = hashlib.sha256(OUT.read_bytes()).hexdigest()
    print(f"{OUT.stat().st_size} bytes, {len(files)} files")
    print(digest)


if __name__ == "__main__":
    main()
