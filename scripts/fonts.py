#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["fonttools[woff]==4.69.1"]
# ///
"""Cuts OpenMono Kinky down to what Bloodlight draws, into packaging/fonts.

Usage: scripts/fonts.py FOLDER, with the full .ttf files from an OpenMono release in it.
"""

import sys
from pathlib import Path

from fontTools import subset

# macOS draws whatever is missing in a font of its own.
KEPT = [
    (0x20, 0x7E), (0xA0, 0x17F), (0x1A0, 0x1A1), (0x1AF, 0x1B0), (0x218, 0x21B), (0x2BC, 0x2BC),  # Latin
    (0x300, 0x30C), (0x31B, 0x31B), (0x323, 0x328),  # Accents, which file names can have on their own
    (0x37E, 0x37E), (0x384, 0x3CE),  # Greek
    (0x400, 0x45F), (0x490, 0x493), (0x4B0, 0x4B1), (0x4D8, 0x4D9), (0x4E8, 0x4E9),  # Cyrillic
    (0x1E9E, 0x1E9E), (0x1EA0, 0x1EF9),  # Vietnamese
    (0x2010, 0x2026), (0x2030, 0x2033), (0x2039, 0x203A), (0x20A0, 0x20BF), (0x2116, 0x2116), (0x2122, 0x2122),
    (0x2190, 0x2193), (0x2212, 0x2212), (0x221E, 0x221E), (0x2248, 0x2248), (0x2260, 0x2260), (0x2264, 0x2265),
]
# The ones CoreText applies by itself, ligatures among them.
FEATURES = ["calt", "ccmp", "locl", "mark", "mkmk"]


def upper(char: int) -> int:
    big = chr(char).upper()
    return ord(big) if len(big) == 1 else char


def shrink(source: Path, chars: set[int]) -> None:
    options = subset.Options(
        flavor="woff2", layout_features=FEATURES, name_IDs=[0, 1, 2, 4, 6, 13, 14], hinting=False
    )
    font = subset.load_font(source, options)
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=chars)
    subsetter.subset(font)
    out = Path(__file__).parent.parent / "packaging/fonts" / f"{source.stem}.woff2"
    subset.save_font(font, out, options)
    print(f"{out.name}: {source.stat().st_size:,} to {out.stat().st_size:,} bytes")


if len(sys.argv) != 2:
    sys.exit(__doc__)
folder = Path(sys.argv[1])
chars = {char for first, last in KEPT for char in range(first, last + 1)}
shrink(folder / "OpenMonoKinky-Regular.ttf", chars)
# Only ever draws names and letters in capitals.
shrink(folder / "OpenMonoKinky-SemiBold.ttf", {upper(char) for char in chars})
