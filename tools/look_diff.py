#!/usr/bin/env python3
"""Mean absolute difference of two PNGs, plus a heatmap (BEAUTY_2000 #0068)."""

import sys
from pathlib import Path

try:
    from PIL import Image, ImageChops, ImageStat
except ImportError:
    sys.exit("look_diff.py needs Pillow: pip install pillow")


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit("usage: look_diff.py a.png b.png")
    a = Image.open(sys.argv[1]).convert("RGB")
    b = Image.open(sys.argv[2]).convert("RGB")
    if a.size != b.size:
        b = b.resize(a.size, Image.Resampling.NEAREST)
    diff = ImageChops.difference(a, b)
    stat = ImageStat.Stat(diff)
    mean = sum(stat.mean) / 3.0
    heat = diff.point(lambda p: min(255, p * 4))
    out = Path("output") / "look_diff.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    heat.save(out)
    print(f"mean_abs {mean:.3f}  heatmap {out}")


if __name__ == "__main__":
    main()
