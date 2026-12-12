#!/usr/bin/env python3
"""Generate captioned App Store screenshot sets (macOS, iPad, iPhone) from v0.2.55 captures."""

from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance, ImageFont

REPO = Path(__file__).resolve().parent.parent.parent
SRC_DIR = REPO / "marketing" / "releases" / "v0.2.55" / "screenshots"
OUT_DIR = REPO / "marketing" / "appstore"

SHOTS: list[tuple[str, str, str]] = [
    ("01_walstad_jungle.png", "A Living Pixel Aquarium", "Gentle generative lo-fi & a quiet desktop companion"),
    ("02_underwater_photo.png", "Watch Fish School & Breed", "34 fauna species & 59 aquatic plants"),
    ("03_water_chemistry.png", "Real Walstad Water Chemistry", "Dissolved oxygen, nitrogen cycle & balanced substrates"),
    ("04_residents_follow.png", "Every Creature Has a Routine", "Follow individual lives, lineages & daily habits"),
    ("05_walstad_close.png", "Lush Planted Aquascapes", "18 habitat templates from jungles to saltwater reefs"),
    ("06_nano_cube.png", "One-Time Purchase · No Ads", "No subscriptions · Works completely offline"),
]

TARGETS: list[tuple[str, tuple[int, int]]] = [
    ("mac_2560x1600", (2560, 1600)),
    ("ipad_13", (2752, 2064)),
    ("app_ipad_pro_3gen_129", (2732, 2048)),
    ("app_iphone_67", (2796, 1290)),
    ("app_iphone_61", (2556, 1179)),
]


def load_font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = (
        [
            "/System/Library/Fonts/Supplemental/Avenir Next.ttc",
            "/System/Library/Fonts/HelveticaNeue.ttc",
            "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        ]
        if bold
        else [
            "/System/Library/Fonts/Supplemental/Avenir Next.ttc",
            "/System/Library/Fonts/HelveticaNeue.ttc",
            "/System/Library/Fonts/Supplemental/Arial.ttf",
        ]
    )
    for path in candidates:
        if Path(path).exists():
            try:
                return ImageFont.truetype(path, size=size, index=1 if (bold and path.endswith(".ttc")) else 0)
            except Exception:
                return ImageFont.truetype(path, size=size)
    return ImageFont.load_default()


def cover_crop(img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    sw, sh = img.size
    target_ratio = target_w / target_h
    src_ratio = sw / sh
    if src_ratio > target_ratio:
        new_w = int(sh * target_ratio)
        left = (sw - new_w) // 2
        cropped = img.crop((left, 0, left + new_w, sh))
    else:
        new_h = int(sw / target_ratio)
        top = (sh - new_h) // 2
        cropped = img.crop((0, top, sw, top + new_h))
    return cropped.resize((target_w, target_h), Image.Resampling.NEAREST)


def render_captioned(src: Image.Image, size: tuple[int, int], title: str, subtitle: str) -> Image.Image:
    w, h = size
    # Subtle warmth + saturation polish without losing pixel palette feel
    img = ImageEnhance.Color(src.convert("RGB")).enhance(1.12)
    img = ImageEnhance.Contrast(img).enhance(1.06)

    canvas = Image.new("RGB", (w, h), (11, 21, 28))
    draw = ImageDraw.Draw(canvas)

    # Top gradient header band (16% of height on tall/desktop, 18% on wide iPhone)
    header_h = int(h * (0.19 if (w / h) > 1.9 else 0.165))
    for y in range(header_h + 24):
        t = y / max(1, header_h + 23)
        r = int(11 + 7 * t)
        g = int(21 + 14 * t)
        b = int(28 + 16 * t)
        draw.line([(0, y), (w, y)], fill=(r, g, b))

    # Subtle warm gold accent rule separating header and screenshot frame
    accent_y = header_h - 4
    draw.rectangle([(w // 2 - int(w * 0.08), accent_y), (w // 2 + int(w * 0.08), accent_y + 4)], fill=(214, 184, 126))

    # Fit gameplay frame cleanly below header with sleek padding and thin glass border
    pad_x = int(w * 0.025)
    pad_bottom = int(h * 0.028)
    pad_top = header_h + int(h * 0.018)
    frame_w = w - 2 * pad_x
    frame_h = h - pad_top - pad_bottom

    framed = cover_crop(img, frame_w, frame_h)
    # Border behind screenshot
    draw.rectangle(
        [(pad_x - 3, pad_top - 3), (pad_x + frame_w + 2, pad_top + frame_h + 2)],
        outline=(58, 92, 108),
        width=3,
    )
    canvas.paste(framed, (pad_x, pad_top))

    # Typography
    title_size = max(36, int(header_h * 0.36))
    sub_size = max(22, int(header_h * 0.20))
    title_font = load_font(title_size, bold=True)
    sub_font = load_font(sub_size, bold=False)

    tb = draw.textbbox((0, 0), title, font=title_font)
    tw, th = tb[2] - tb[0], tb[3] - tb[1]
    sb = draw.textbbox((0, 0), subtitle, font=sub_font)
    sw, sh = sb[2] - sb[0], sb[3] - sb[1]

    gap = int(header_h * 0.09)
    total_text_h = th + gap + sh
    ty = max(12, (header_h - total_text_h) // 2 - int(header_h * 0.04))
    tx = (w - tw) // 2
    sy = ty + th + gap
    sx = (w - sw) // 2

    draw.text((tx + 2, ty + 2), title, font=title_font, fill=(4, 10, 14))
    draw.text((tx, ty), title, font=title_font, fill=(240, 248, 252))
    draw.text((sx, sy), subtitle, font=sub_font, fill=(176, 208, 218))
    return canvas


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    count = 0
    for idx, (fname, title, subtitle) in enumerate(SHOTS, start=1):
        src_path = SRC_DIR / fname
        if not src_path.exists():
            raise SystemExit(f"Missing source screenshot: {src_path}")
        src = Image.open(src_path).convert("RGB")
        for prefix, size in TARGETS:
            out_path = OUT_DIR / f"{prefix}_{idx:02d}.png"
            out_img = render_captioned(src, size, title, subtitle)
            out_img.save(out_path, optimize=True)
            count += 1
        print(f"  shot {idx:02d}: {title} ({len(TARGETS)} sizes)")
    print(f"Generated {count} captioned App Store screenshots in {OUT_DIR}")


if __name__ == "__main__":
    main()
