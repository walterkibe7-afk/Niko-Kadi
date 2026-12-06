import xml.etree.ElementTree as ET
from pathlib import Path

dst = Path("assets/cards/skins_refined")
src = Path("assets/cards/skins")

src_count = sum(1 for _ in src.rglob("*.svg"))
dst_count = sum(1 for _ in dst.rglob("*.svg"))
print(f"Source SVGs: {src_count}, Refined SVGs: {dst_count}")

fail = 0
for f in dst.rglob("*.svg"):
    try:
        ET.fromstring(f.read_text(encoding="utf-8"))
    except ET.ParseError as e:
        print(f"INVALID: {f}: {e}")
        fail += 1
print(f"Invalid output SVGs: {fail}")

no_vb = 0
for f in dst.rglob("*.svg"):
    text = f.read_text(encoding="utf-8")
    if 'viewBox="0 0 250 350"' not in text:
        print(f"NO VIEWBOX: {f}")
        no_vb += 1
print(f"Missing viewBox: {no_vb}")

print("\nSample color check (frontier_sheriff card_clubs_07):")
s = (src / "frontier_sheriff" / "card_clubs_07.svg").read_text(encoding="utf-8")
d = (dst / "frontier_sheriff" / "card_clubs_07.svg").read_text(encoding="utf-8")
for color in ["#EAE6DD", "#C9C3B4", "#181818"]:
    in_src = color in s
    in_dst = color in d
    print(f"  {color}: source={in_src}, refined={in_dst}, preserved={in_src and in_dst}")
