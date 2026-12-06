#!/usr/bin/env python3
"""
Refine playing card SVGs for better readability at Godot gameplay display sizes.

Preserves: colours, borders, frames, decorative details, artistic style,
rank/suit info, corner index orientation, viewBox proportions, SVG validity.

Output: assets/cards/skins_refined/<deck>/<filename>  (originals never touched)
"""

import re
import os
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

SRC_ROOT = Path("assets/cards/skins")
DST_ROOT = Path("assets/cards/skins_refined")

# Scale multipliers by value range.
# Small symbols (corner suits, tiny central pips): bigger boost.
# Medium illustrations (central pips, border deco): moderate boost.
# Corner rank numbers: modest boost (they're already largest).
MULTIPLIERS = [
    (0.10, 0.29, 1.50),   # small symbols
    (0.30, 0.79, 1.40),   # medium illustrations
    (0.80, 1.29, 1.25),   # corner rank numbers
]

def multiplier_for(val: float) -> float:
    for lo, hi, mult in MULTIPLIERS:
        if lo <= abs(val) <= hi:
            return mult
    return 1.0  # unchanged

# Match scale( N ) or scale( N, M )
SCALE_RE = re.compile(r"scale\(\s*(-?[\d.]+)\s*(?:,\s*(-?[\d.]+)\s*)?\)")

def scale_replacer(match) -> str:
    a = float(match.group(1))
    b_str = match.group(2)
    if b_str is not None:
        b = float(b_str)
        # Two different values: likely mirroring (scale(-1, 1)) — leave alone.
        if a != b:
            return match.group(0)
        # Two identical values: treat as single.
        val = a
    else:
        val = a

    mult = multiplier_for(val)
    new_val = val * mult
    if b_str is not None:
        return f"scale({new_val}, {new_val})"
    return f"scale({new_val})"

def refine_svg(src_path: Path, dst_path: Path) -> tuple[bool, str]:
    """Process one SVG file. Returns (ok, error_message)."""
    try:
        text = src_path.read_text(encoding="utf-8")
    except Exception as e:
        return False, f"read error: {e}"

    # Validate input XML first.
    try:
        ET.fromstring(text)
    except ET.ParseError as e:
        return False, f"input XML invalid: {e}"

    # Replace scale() values.
    new_text, n_subs = SCALE_RE.subn(scale_replacer, text)

    # Validate output XML.
    try:
        ET.fromstring(new_text)
    except ET.ParseError as e:
        return False, f"output XML invalid: {e}"

    # Write output.
    dst_path.parent.mkdir(parents=True, exist_ok=True)
    dst_path.write_text(new_text, encoding="utf-8")
    return True, f"{n_subs} scale(s) adjusted"

def main():
    if not SRC_ROOT.exists():
        print(f"Source root not found: {SRC_ROOT}")
        return

    decks = sorted([d for d in SRC_ROOT.iterdir() if d.is_dir()])
    print(f"Found {len(decks)} deck directories\n")

    total_files = 0
    total_ok = 0
    total_fail = 0
    total_subs = 0

    for deck_dir in decks:
        deck_name = deck_dir.name
        svg_files = sorted(deck_dir.glob("*.svg"))
        deck_ok = 0
        deck_fail = 0
        deck_subs = 0

        for svg_file in svg_files:
            total_files += 1
            rel = svg_file.relative_to(SRC_ROOT)
            dst_path = DST_ROOT / rel

            ok, msg = refine_svg(svg_file, dst_path)
            if ok:
                total_ok += 1
                deck_ok += 1
                total_subs += int(msg.split()[0])
                deck_subs += int(msg.split()[0])
            else:
                total_fail += 1
                deck_fail += 1
                print(f"  FAIL {rel}: {msg}")

        print(f"{deck_name}: {deck_ok} OK, {deck_fail} FAIL, {deck_subs} scale adjustments")

    print(f"\n=== Summary ===")
    print(f"Total files:   {total_files}")
    print(f"Successful:    {total_ok}")
    print(f"Failed:        {total_fail}")
    print(f"Scale edits:   {total_subs}")
    print(f"Output root:   {DST_ROOT}")

if __name__ == "__main__":
    main()
