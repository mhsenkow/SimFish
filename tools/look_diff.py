#!/usr/bin/env python3
"""Mean absolute difference of two PNGs, plus a heatmap (BEAUTY_2000 #0068 / QA-005).

Usage:
    look_diff.py a.png b.png [out.png] [--threshold FLOAT] [--json]
"""

import argparse
import json
import sys
from pathlib import Path

def main() -> int:
    parser = argparse.ArgumentParser(description="Compute mean abs diff + heatmap between two PNGs.")
    parser.add_argument("a", help="Baseline PNG")
    parser.add_argument("b", help="Candidate PNG")
    parser.add_argument("out", nargs="?", default="output/look_diff.png", help="Heatmap output PNG")
    parser.add_argument("--threshold", type=float, default=None,
                        help="Fail (exit 1) if mean_abs exceeds this threshold")
    parser.add_argument("--json", action="store_true", dest="as_json",
                        help="Emit JSON payload to stdout")
    args = parser.parse_args()

    try:
        from PIL import Image, ImageChops, ImageStat
    except ImportError:
        sys.exit("look_diff.py needs Pillow: pip install pillow")

    a = Image.open(args.a).convert("RGB")
    b = Image.open(args.b).convert("RGB")
    resized = False
    if a.size != b.size:
        b = b.resize(a.size, Image.Resampling.NEAREST)
        resized = True
    diff = ImageChops.difference(a, b)
    stat = ImageStat.Stat(diff)
    mean = sum(stat.mean) / 3.0
    max_channel = max(ex[1] for ex in stat.extrema)
    heat = diff.point(lambda p: min(255, p * 4))
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    heat.save(out)

    passed = True if args.threshold is None else (mean <= args.threshold)
    if args.as_json:
        print(json.dumps({
            "a": args.a,
            "b": args.b,
            "heatmap": str(out),
            "mean_abs": round(mean, 4),
            "max_channel_diff": max_channel,
            "resized": resized,
            "threshold": args.threshold,
            "passed": passed,
        }))
    else:
        print(f"mean_abs {mean:.3f}  max_diff {max_channel}  heatmap {out}")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
