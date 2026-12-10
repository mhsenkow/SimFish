#!/usr/bin/env python3
"""Generate walstad loom logo mark and wordmark (pixel-art style)."""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent.parent
OUT = REPO / "marketing" / "logo"
GODOT_ICON = REPO / "shaders-godot" / "godot-project" / "icon.png"

# Game palette
BG = (22, 48, 64)
WATER_DEEP = (11, 26, 34)
WATER = (52, 99, 117)
WATER_LIGHT = (105, 161, 179)
FRAME = (196, 196, 214)
FRAME_DARK = (112, 112, 128)
SUBSTRATE = (120, 85, 56)
SAND = (205, 176, 136)
PLANT = (87, 162, 83)
PLANT_MID = (62, 122, 64)
PLANT_DARK = (44, 90, 48)
FISH = (195, 59, 59)
FISH_TAIL = (230, 201, 42)
MENISCUS = (224, 238, 242)
WOOD = (149, 113, 78)
WOOD_LIGHT = (177, 143, 110)
SLATE = (38, 52, 64)
SLATE_LIGHT = (52, 68, 82)
TEXT = (230, 245, 255)
TEXT_SHADOW = (18, 28, 36)

NATIVE = 64


def px(img: Image.Image, x: int, y: int, color: tuple[int, int, int]) -> None:
    if 0 <= x < img.width and 0 <= y < img.height:
        img.putpixel((x, y), color)


def rect(img: Image.Image, x0: int, y0: int, x1: int, y1: int, color: tuple[int, int, int]) -> None:
    draw = ImageDraw.Draw(img)
    draw.rectangle((x0, y0, x1, y1), fill=color)


def line_pixels(img: Image.Image, points: list[tuple[int, int]], color: tuple[int, int, int], thick: int = 1) -> None:
    draw = ImageDraw.Draw(img)
    if len(points) < 2:
        return
    for i in range(len(points) - 1):
        draw.line([points[i], points[i + 1]], fill=color, width=thick)


def build_icon_mark() -> Image.Image:
    img = Image.new("RGB", (NATIVE, NATIVE), BG)

    # Tank glass frame
    rect(img, 8, 10, 55, 55, FRAME_DARK)
    rect(img, 10, 12, 53, 53, FRAME)
    rect(img, 12, 14, 51, 51, WATER_DEEP)

    # Water gradient bands
    for y in range(14, 44):
        t = (y - 14) / 30
        c = tuple(int(WATER_DEEP[i] + (WATER_LIGHT[i] - WATER_DEEP[i]) * (1 - t * 0.65)) for i in range(3))
        rect(img, 13, y, 50, y, c)

    # Meniscus
    rect(img, 13, 14, 50, 14, MENISCUS)

    # Substrate
    rect(img, 13, 44, 50, 50, SUBSTRATE)
    rect(img, 13, 50, 50, 50, SAND)

    # Loom weave: two stems crossing
    left_stem = [(18, 49), (20, 40), (24, 28), (28, 20), (31, 18)]
    right_stem = [(45, 49), (43, 38), (39, 26), (35, 19), (32, 17)]
    line_pixels(img, left_stem, PLANT_DARK, thick=2)
    line_pixels(img, right_stem, PLANT_MID, thick=2)
    line_pixels(img, left_stem, PLANT, thick=1)
    line_pixels(img, right_stem, PLANT, thick=1)

    # Small leaves at stem tips
    for x, y in [(28, 19), (35, 18), (31, 17)]:
        rect(img, x - 1, y - 2, x + 1, y, PLANT)
        rect(img, x, y - 1, x + 2, y + 1, PLANT_MID)

    # Fish
    rect(img, 36, 30, 40, 31, FISH)
    rect(img, 41, 30, 42, 31, FISH_TAIL)
    px(img, 37, 30, TEXT)

    # Cabinet base
    rect(img, 6, 56, 57, 58, FRAME_DARK)
    rect(img, 7, 57, 56, 57, FRAME)

    return img


def upscale_nearest(img: Image.Image, size: int) -> Image.Image:
    return img.resize((size, size), Image.Resampling.NEAREST)


def pick_font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        "/System/Library/Fonts/Supplemental/Avenir Next.ttc",
        "/System/Library/Fonts/HelveticaNeue.ttc",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
    ]
    for candidate in candidates:
        if Path(candidate).exists():
            try:
                # Avenir Next.ttc index 7 is Heavy, index 0 is Bold
                idx = 7 if (bold and candidate.endswith("Avenir Next.ttc")) else (0 if candidate.endswith(".ttc") else 0)
                return ImageFont.truetype(candidate, size=size, index=idx)
            except Exception:
                return ImageFont.truetype(candidate, size=size)
    return ImageFont.load_default()


def draw_notched_frame(draw: ImageDraw.ImageDraw, box: tuple[int, int, int, int], color: tuple[int, int, int], notch: int) -> None:
    x0, y0, x1, y1 = box
    draw.rectangle(box, outline=color, width=notch)
    for x, y in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        draw.rectangle((x - notch, y - notch, x + notch, y + notch), fill=color)


def _draw_outlined_text(
    draw: ImageDraw.ImageDraw,
    pos: tuple[int, int],
    text: str,
    font: ImageFont.FreeTypeFont | ImageFont.ImageFont,
    fill: tuple[int, int, int, int],
    outline: tuple[int, int, int, int],
    stroke: int = 4,
    shadow_offset: tuple[int, int] = (0, 6),
) -> None:
    x, y = pos
    # Soft dark drop shadow for legibility on any water/room background
    sx, sy = shadow_offset
    draw.text((x + sx, y + sy), text, font=font, fill=(8, 16, 22, 195), stroke_width=stroke + 2, stroke_fill=(8, 16, 22, 180))
    draw.text((x, y), text, font=font, fill=fill, stroke_width=stroke, stroke_fill=outline)


def build_wordmark(size: tuple[int, int] = (1280, 720)) -> Image.Image:
    """True RGBA transparent wordmark for Steam Library Logo and capsule overlays."""
    w, h = size
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    title_font = pick_font(int(h * 0.24), bold=True)
    subtitle_font = pick_font(int(h * 0.165), bold=True)

    title = "WALSTAD"
    subtitle = "L O O M"

    tb = draw.textbbox((0, 0), title, font=title_font)
    tw, th = tb[2] - tb[0], tb[3] - tb[1]
    sb = draw.textbbox((0, 0), subtitle, font=subtitle_font)
    sw, sh = sb[2] - sb[0], sb[3] - sb[1]

    rule_h = max(3, int(h * 0.008))
    gap_top = int(h * 0.055)
    gap_bot = int(h * 0.045)
    total_h = th + gap_top + rule_h + gap_bot + sh
    y = (h - total_h) // 2

    x_title = (w - tw) // 2 - tb[0]
    x_sub = (w - sw) // 2 - sb[0]

    stroke_t = max(3, int(h * 0.011))
    stroke_s = max(2, int(h * 0.009))
    outline_col = (12, 26, 34, 245)

    _draw_outlined_text(
        draw,
        (x_title, y - tb[1]),
        title,
        title_font,
        fill=(242, 249, 252, 255),
        outline=outline_col,
        stroke=stroke_t,
        shadow_offset=(0, max(4, int(h * 0.014))),
    )

    # Subtle warm gold rule + tiny teal-green diamond accent
    rule_y = y + th + gap_top
    rule_w = int(tw * 0.72)
    rx0 = (w - rule_w) // 2
    rx1 = rx0 + rule_w
    draw.rectangle((rx0, rule_y + 2, rx1, rule_y + rule_h + 2), fill=(8, 16, 22, 180))
    draw.rectangle((rx0, rule_y, rx1, rule_y + rule_h), fill=(214, 182, 126, 245))
    mid_x = w // 2
    d = max(5, int(h * 0.016))
    draw.polygon(
        [(mid_x, rule_y - d), (mid_x + d, rule_y + rule_h // 2), (mid_x, rule_y + rule_h + d), (mid_x - d, rule_y + rule_h // 2)],
        fill=(110, 196, 134, 255),
        outline=outline_col,
    )

    y_sub = rule_y + rule_h + gap_bot
    _draw_outlined_text(
        draw,
        (x_sub, y_sub - sb[1]),
        subtitle,
        subtitle_font,
        fill=(196, 232, 240, 255),
        outline=outline_col,
        stroke=stroke_s,
        shadow_offset=(0, max(3, int(h * 0.011))),
    )

    return img


def build_horizontal_lockup(size: tuple[int, int] = (1232, 706)) -> Image.Image:
    """Icon + transparent wordmark side by side for wide banners."""
    w, h = size
    img = Image.new("RGBA", (w, h), (*BG, 255))
    mark = upscale_nearest(build_icon_mark(), int(h * 0.50)).convert("RGBA")
    word = build_wordmark((int(w * 0.64), int(h * 0.68)))
    img.alpha_composite(mark, (int(w * 0.07), (h - mark.height) // 2))
    img.alpha_composite(word, (int(w * 0.31), (h - word.height) // 2))
    return img.convert("RGB")


def save_png(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)
    print(f"  {path.relative_to(REPO)}")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    mark = build_icon_mark()

    print("Logo mark (app icon):")
    for size in (32, 128, 256, 512, 1024):
        save_png(upscale_nearest(mark, size), OUT / f"icon_{size}.png")

    print("Wordmark:")
    save_png(build_wordmark(), OUT / "wordmark_1280x720.png")
    save_png(build_wordmark((640, 360)), OUT / "wordmark_640x360.png")

    print("Lockup:")
    save_png(build_horizontal_lockup(), OUT / "lockup_1232x706.png")

    # Godot project icon
    save_png(upscale_nearest(mark, 512), GODOT_ICON)

    print(f"\nDone → {OUT}")


if __name__ == "__main__":
    main()
