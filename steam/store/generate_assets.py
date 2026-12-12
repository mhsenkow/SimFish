#!/usr/bin/env python3
"""Generate Steam store assets from marketing art and gameplay captures."""

from __future__ import annotations

import shutil
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent.parent
MARKETING = REPO / "marketing"
SOURCE = REPO / "output" / "godot_mm.png"
PREVIEW = REPO / "output" / "walstad_loom_preview.png"
LOGO_DIR = MARKETING / "logo"
OUT = ROOT / "assets"

SCREENSHOT_SIZE = (1920, 1080)

# Store page capsules (the "Store assets 0/4" checklist).
MARKETING_CAPSULES: dict[str, str] = {
    "header_capsule_920x430.png": "header_capsule.png",
    "small_capsule_462x174.png": "small_capsule.png",
    "main_capsule_1232x706.png": "main_capsule.png",
    "hero_capsule_748x896.png": "vert.png",
}

CAPSULES = {
    "header_capsule_920x430": (920, 430),
    "small_capsule_462x174": (462, 174),
    "main_capsule_1232x706": (1232, 706),
    "hero_capsule_748x896": (748, 896),
    "library_capsule_600x900": (600, 900),
    "library_hero_3840x1240": (3840, 1240),
    "library_logo_1280x720": (1280, 720),
    "library_header_920x430": (920, 430),
}


def crop_to_ratio(img: Image.Image, ratio: float, center_x: float, center_y: float, scale: float) -> Image.Image:
    w, h = img.size
    crop_h = int(h / scale)
    crop_w = int(crop_h * ratio)
    crop_w = min(crop_w, w)
    crop_h = int(crop_w / ratio)
    cx = int(w * center_x)
    cy = int(h * center_y)
    left = max(0, min(w - crop_w, cx - crop_w // 2))
    top = max(0, min(h - crop_h, cy - crop_h // 2))
    return img.crop((left, top, left + crop_w, top + crop_h))


def crop_16_9(img: Image.Image, center_x: float, center_y: float, scale: float) -> Image.Image:
    return crop_to_ratio(img, 16 / 9, center_x, center_y, scale)


def fit_cover(img: Image.Image, size: tuple[int, int]) -> Image.Image:
    tw, th = size
    ratio = tw / th
    cropped = crop_to_ratio(img, ratio, 0.5, 0.5, 1.0)
    return cropped.resize(size, Image.Resampling.LANCZOS)


def load_rgb(path: Path) -> Image.Image:
    return Image.open(path).convert("RGB")


def load_rgba(path: Path) -> Image.Image:
    return Image.open(path).convert("RGBA")


def project_version() -> str:
    return (REPO / "shaders-godot/godot-project/project.godot").read_text().split('config/version="', 1)[1].split('"', 1)[0]


def release_screenshots_dir() -> Path:
    return MARKETING / "releases" / f"v{project_version()}" / "screenshots"


def compose_titled_capsule(
    bg: Image.Image,
    wordmark: Image.Image,
    size: tuple[int, int],
    *,
    center_x: float = 0.50,
    center_y: float = 0.50,
    scale: float = 1.0,
    wordmark_width_frac: float = 0.68,
    wordmark_y_frac: float = 0.72,
    scrim_bottom: float = 0.72,
    scrim_top: float = 0.0,
) -> Image.Image:
    """Composite transparent RGBA wordmark over crisp gameplay art with soft gradient scrim."""
    w, h = size
    cropped = crop_to_ratio(bg, w / h, center_x, center_y, scale)
    # Boost warmth & saturation so foreground fish and planted greens pop at thumbnail size
    cropped = ImageEnhance.Color(cropped).enhance(1.24)
    cropped = ImageEnhance.Contrast(cropped).enhance(1.12)
    cropped = ImageEnhance.Brightness(cropped).enhance(1.04)
    # NEAREST keeps pixel-art blocks crisp; LANCZOS only if downscaling heavily
    resample = Image.Resampling.LANCZOS if cropped.width > w * 1.4 else Image.Resampling.NEAREST
    base = cropped.resize(size, resample).convert("RGBA")

    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    # Subtle warm sunlit water-surface sheen across top third
    sun_h = max(1, int(h * 0.38))
    for y in range(sun_h):
        t = 1.0 - (y / sun_h)
        alpha = int(34 * (t ** 1.6))
        if alpha > 0:
            draw.line([(0, y), (w, y)], fill=(255, 232, 170, alpha))
    if scrim_bottom > 0.0:
        for y in range(h):
            t = y / max(1, h - 1)
            alpha = int(215 * scrim_bottom * (t ** 1.85))
            if alpha > 0:
                draw.line([(0, y), (w, y)], fill=(6, 16, 22, alpha))
    if scrim_top > 0.0:
        for y in range(h):
            t = 1.0 - (y / max(1, h - 1))
            alpha = int(195 * scrim_top * (t ** 2.0))
            if alpha > 0:
                draw.line([(0, y), (w, y)], fill=(6, 16, 22, alpha))

    composed = Image.alpha_composite(base, overlay)

    # Trim transparent margins of wordmark before scaling so sizing is exact
    bbox = wordmark.getbbox()
    wm = wordmark.crop(bbox) if bbox else wordmark
    target_w = int(w * wordmark_width_frac)
    target_h = max(1, int(wm.height * (target_w / max(1, wm.width))))
    max_h = int(h * 0.62)
    if target_h > max_h:
        target_h = max_h
        target_w = max(1, int(wm.width * (target_h / max(1, wm.height))))
    wm_scaled = wm.resize((target_w, target_h), Image.Resampling.LANCZOS)

    wx = (w - target_w) // 2
    wy = int(h * wordmark_y_frac - target_h / 2)
    wy = max(int(h * 0.06), min(h - target_h - int(h * 0.06), wy))

    # Soft dark halo behind wordmark so it pops cleanly at small Discovery Queue sizes
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    wm_alpha = wm_scaled.split()[3]
    dark_fill = Image.new("RGBA", wm_scaled.size, (4, 12, 18, 215))
    shadow.paste(dark_fill, (wx, wy + max(2, h // 120)), wm_alpha)
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=max(3, w // 110)))
    composed = Image.alpha_composite(composed, shadow)
    composed.alpha_composite(wm_scaled, (wx, wy))
    return composed.convert("RGB")


def save_screenshots() -> list[Path]:
    """Use hand-captured gameplay shots from marketing/ when present."""
    shots_dir = OUT / "screenshots"
    shots_dir.mkdir(parents=True, exist_ok=True)

    gameplay = sorted(release_screenshots_dir().glob("*.png"))
    gameplay = gameplay or sorted(MARKETING.glob("Screenshot*.png"))
    if gameplay:
        paths: list[Path] = []
        for idx, path in enumerate(gameplay[:6], start=1):
            img = load_rgb(path)
            if abs((img.width / img.height) - (16 / 9)) > 0.02:
                img = crop_16_9(img, 0.5, 0.50, 1.0)
            out_path = shots_dir / f"{idx:02d}_gameplay.png"
            img.resize(SCREENSHOT_SIZE, Image.Resampling.NEAREST).save(out_path, optimize=True)
            paths.append(out_path)
            print(f"  screenshot: {out_path.name} <- {path.name}")
        if len(paths) < 5:
            raise SystemExit(f"Need at least 5 gameplay screenshots, found {len(gameplay)} in marketing/")
        return paths

    # Fallback when no hand captures exist yet.
    sources: list[tuple[str, Path, float, float, float]] = [
        ("01_gameplay_main", SOURCE, 0.50, 0.48, 1.0),
        ("02_gameplay_creature", SOURCE, 0.22, 0.45, 1.25),
        ("03_reef_tank", MARKETING / "back.png", 0.50, 0.50, 1.0),
        ("04_reef_coral", MARKETING / "back.png", 0.78, 0.48, 1.35),
        ("05_preview_art", PREVIEW, 0.50, 0.50, 1.0),
    ]

    paths = []
    for name, path, cx, cy, scale in sources:
        if not path.exists():
            print(f"  skip screenshot (missing): {path}")
            continue
        img = load_rgb(path)
        cropped = crop_16_9(img, cx, cy, scale).resize(SCREENSHOT_SIZE, Image.Resampling.LANCZOS)
        out_path = shots_dir / f"{name}.png"
        cropped.save(out_path, optimize=True)
        paths.append(out_path)
        print(f"  screenshot: {out_path.name} <- {path.name}")

    if len(paths) < 5:
        raise SystemExit(f"Need 5 screenshots, only got {len(paths)}.")
    return paths[:5]


def copy_marketing_capsules() -> dict[str, Image.Image]:
    """Compose fresh v0.2.55 capsules when release captures exist, else copy marketing/."""
    caps_dir = OUT / "capsules"
    caps_dir.mkdir(parents=True, exist_ok=True)
    loaded: dict[str, Image.Image] = {}

    rel_dir = release_screenshots_dir()
    wordmark_path = LOGO_DIR / "wordmark_1280x720.png"
    hero_shot = rel_dir / "01_walstad_jungle.png"
    photo_shot = rel_dir / "02_underwater_photo.png"

    if hero_shot.exists() and photo_shot.exists() and wordmark_path.exists():
        hero_bg = load_rgb(hero_shot)
        photo_bg = load_rgb(photo_shot)
        wm = load_rgba(wordmark_path)

        specs = {
            "main_capsule_1232x706.png": (
                "main_capsule.png",
                compose_titled_capsule(
                    hero_bg, wm, (1232, 706),
                    center_x=0.49, center_y=0.52, scale=1.06,
                    wordmark_width_frac=0.56, wordmark_y_frac=0.77, scrim_bottom=0.88,
                ),
            ),
            "header_capsule_920x430.png": (
                "header_capsule.png",
                compose_titled_capsule(
                    photo_bg, wm, (920, 430),
                    center_x=0.52, center_y=0.60, scale=1.16,
                    wordmark_width_frac=0.56, wordmark_y_frac=0.73, scrim_bottom=0.88,
                ),
            ),
            "small_capsule_462x174.png": (
                "small_capsule.png",
                compose_titled_capsule(
                    photo_bg, wm, (462, 174),
                    center_x=0.52, center_y=0.60, scale=1.18,
                    wordmark_width_frac=0.68, wordmark_y_frac=0.56, scrim_bottom=0.92, scrim_top=0.40,
                ),
            ),
            "hero_capsule_748x896.png": (
                "vert.png",
                compose_titled_capsule(
                    photo_bg, wm, (748, 896),
                    center_x=0.50, center_y=0.52, scale=1.0,
                    wordmark_width_frac=0.78, wordmark_y_frac=0.22, scrim_bottom=0.35, scrim_top=0.82,
                ),
            ),
        }
        for out_name, (mkt_name, img) in specs.items():
            img.save(MARKETING / mkt_name, optimize=True)
            img.save(caps_dir / out_name, optimize=True)
            loaded[out_name] = img
            print(f"  capsule: {out_name} (composed -> marketing/{mkt_name})")

        # Clean panoramic Library Hero (no title; Steam overlays Library Logo)
        back = crop_to_ratio(hero_bg, 3840 / 1240, 0.50, 0.50, 1.0).resize((1920, 620), Image.Resampling.NEAREST)
        back.save(MARKETING / "back.png", optimize=True)
        return loaded

    for out_name, src_name in MARKETING_CAPSULES.items():
        src = MARKETING / src_name
        if not src.exists():
            raise SystemExit(f"Missing marketing capsule: {src}")
        img = load_rgb(src)
        expected = CAPSULES[out_name.replace(".png", "")]
        if img.size != expected:
            img = fit_cover(img, expected)
        dest = caps_dir / out_name
        img.save(dest, optimize=True)
        loaded[out_name] = img
        print(f"  capsule: {out_name} <- {src_name}")

    return loaded


def save_derived_capsules(loaded: dict[str, Image.Image]) -> list[Path]:
    """Fill Steam slots that aren't in marketing/ yet."""
    caps_dir = OUT / "capsules"
    paths: list[Path] = list(caps_dir.glob("*.png"))
    main = loaded.get("main_capsule_1232x706.png")
    vert = loaded.get("hero_capsule_748x896.png")
    header = loaded.get("header_capsule_920x430.png")
    hero_src = release_screenshots_dir() / "01_walstad_jungle.png"
    reef = MARKETING / "back.png"
    hero_img = load_rgb(hero_src) if hero_src.exists() else (load_rgb(reef) if reef.exists() else main)

    derived: list[tuple[str, Image.Image | None, tuple[int, int]]] = [
        ("library_header_920x430.png", header, (920, 430)),
        ("library_hero_3840x1240.png", hero_img, (3840, 1240)),
        ("library_capsule_600x900.png", vert, (600, 900)),
        ("library_logo_1280x720.png", None, (1280, 720)),
    ]

    for name, src, size in derived:
        if (caps_dir / name).exists():
            continue
        if "library_logo" in name:
            # Steam Library Logo MUST be a transparent RGBA PNG.
            wordmark = LOGO_DIR / "wordmark_1280x720.png"
            if not wordmark.exists():
                raise SystemExit(f"Missing transparent RGBA wordmark: {wordmark}")
            out = load_rgba(wordmark)
            if out.size != size:
                out = out.resize(size, Image.Resampling.LANCZOS)
        elif src is None:
            continue
        elif "library_hero" in name:
            out = crop_to_ratio(src, size[0] / size[1], 0.50, 0.50, 1.0).resize(size, Image.Resampling.NEAREST)
        else:
            out = fit_cover(src, size)
        out.save(caps_dir / name, optimize=True)
        paths.append(caps_dir / name)
        print(f"  derived capsule: {name} ({out.mode} {out.size[0]}x{out.size[1]})")

    return sorted(set(paths))


def pick_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        "/System/Library/Fonts/Supplemental/Avenir Next.ttc",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
    ]
    for candidate in candidates:
        if Path(candidate).exists():
            return ImageFont.truetype(candidate, size=size)
    return ImageFont.load_default()


def compose_capsule(bg: Image.Image, size: tuple[int, int], title: str) -> Image.Image:
    w, h = size
    cover = crop_16_9(bg, 0.5, 0.48, 1.05).resize((w, h), Image.Resampling.LANCZOS)
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    for y in range(h):
        alpha = int(180 * (y / h) ** 1.6)
        draw.line([(0, y), (w, y)], fill=(8, 12, 18, alpha))
    composed = Image.alpha_composite(cover.convert("RGBA"), overlay)
    draw = ImageDraw.Draw(composed)
    font_size = max(18, int(h * 0.18))
    font = pick_font(font_size)
    bbox = draw.textbbox((0, 0), title, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    x = (w - tw) // 2
    y = h - th - max(8, h // 12)
    draw.text((x + 2, y + 2), title, font=font, fill=(0, 0, 0, 180))
    draw.text((x, y), title, font=font, fill=(230, 245, 255, 255))
    return composed.convert("RGB")


def save_icons() -> list[Path]:
    icons_dir = OUT / "icons"
    icons_dir.mkdir(parents=True, exist_ok=True)
    logo_512 = LOGO_DIR / "icon_512.png"
    if logo_512.exists():
        icon = Image.open(logo_512).convert("RGBA")
    else:
        icon = Image.new("RGBA", (512, 512), (30, 90, 120, 255))

    paths: list[Path] = []
    for size in (32, 256, 512):
        src = LOGO_DIR / f"icon_{size}.png"
        if src.exists():
            img = Image.open(src).convert("RGBA")
        else:
            img = icon.resize((size, size), Image.Resampling.NEAREST)
        path = icons_dir / f"icon_{size}.png"
        img.save(path, optimize=True)
        paths.append(path)

    client_icon = icons_dir / "clienticon.png"
    if (LOGO_DIR / "icon_32.png").exists():
        Image.open(LOGO_DIR / "icon_32.png").convert("RGBA").save(client_icon, optimize=True)
    else:
        icon.resize((32, 32), Image.Resampling.NEAREST).save(client_icon, optimize=True)
    paths.append(client_icon)

    # Steamworks' "Client Icon" field only accepts .ico — a PNG is rejected at
    # upload, which is how the store ended up showing a placeholder instead of
    # the game's icon. Windows and macOS embed their icons from res://icon.png
    # at export time; Linux binaries carry no icon at all, so on Steam Deck and
    # the Linux client this .ico is the ONLY icon Steam has to work with.
    paths.append(save_client_ico(icons_dir, icon))
    return paths


# Sizes Windows/Steam pick between. 256 is stored PNG-compressed inside the
# .ico (Vista+ convention), the rest as classic BMP frames.
CLIENT_ICO_SIZES = (16, 24, 32, 48, 64, 128, 256)


def save_client_ico(icons_dir: Path, fallback: Image.Image) -> Path:
    frames: list[Image.Image] = []
    for size in CLIENT_ICO_SIZES:
        src = LOGO_DIR / f"icon_{size}.png"
        if src.exists():
            # Prefer hand-sized art when it exists — a 16px downscale of the
            # 512 loses the one-pixel highlights the pixel art is built on.
            frames.append(Image.open(src).convert("RGBA"))
        else:
            frames.append(fallback.resize((size, size), Image.Resampling.NEAREST))
    out = icons_dir / "clienticon.ico"
    # Pillow writes the LAST-appended set from `sizes`, so hand the largest
    # frame in as the base and the rest as append_images.
    frames[-1].save(out, format="ICO",
                    sizes=[(s, s) for s in CLIENT_ICO_SIZES],
                    append_images=frames[:-1])
    return out


def validate_steam_assets() -> None:
    """Assert every Steam Graphical Asset matches exact dimensions, mode, and integrity."""
    errors: list[str] = []
    caps_dir = OUT / "capsules"
    for stem, expected_size in CAPSULES.items():
        p = caps_dir / f"{stem}.png"
        if not p.exists():
            errors.append(f"missing capsule: {p.name}")
            continue
        with Image.open(p) as im:
            im.load()
            if im.size != expected_size:
                errors.append(f"{p.name}: size {im.size} != {expected_size}")
            if stem == "library_logo_1280x720":
                if im.mode != "RGBA":
                    errors.append(f"{p.name}: must be RGBA transparent PNG, got {im.mode}")
                elif im.getpixel((0, 0))[3] != 0:
                    errors.append(f"{p.name}: corner pixel alpha is {im.getpixel((0, 0))[3]}, expected 0 (transparent)")
            elif im.mode != "RGB":
                errors.append(f"{p.name}: expected RGB, got {im.mode}")

    ico = OUT / "icons" / "clienticon.ico"
    if not ico.exists():
        errors.append("missing icons/clienticon.ico")
    else:
        with Image.open(ico) as im:
            im.load()
            if im.format != "ICO":
                errors.append(f"clienticon.ico: format {im.format} != ICO")

    shots = sorted((OUT / "screenshots").glob("*.png"))
    if len(shots) < 5:
        errors.append(f"screenshots: expected >=5, found {len(shots)}")
    for s in shots:
        with Image.open(s) as im:
            im.load()
            if im.size != SCREENSHOT_SIZE:
                errors.append(f"{s.name}: size {im.size} != {SCREENSHOT_SIZE}")
            if im.mode != "RGB":
                errors.append(f"{s.name}: mode {im.mode} != RGB")

    if errors:
        raise SystemExit("Steam asset validation FAILED:\n  - " + "\n  - ".join(errors))
    print(f"  validation PASS: {len(CAPSULES)} capsules, {len(shots)} screenshots, clienticon.ico")


def main() -> None:
    if not MARKETING.exists():
        raise SystemExit(f"Missing marketing folder: {MARKETING}")
    if not release_screenshots_dir().exists() and not sorted(MARKETING.glob("Screenshot*.png")) and not SOURCE.exists():
        raise SystemExit(f"Missing gameplay capture: {SOURCE}")
    if not (LOGO_DIR / "icon_512.png").exists() or not (LOGO_DIR / "wordmark_1280x720.png").exists():
        print("Generating logo…")
        import generate_logo

        generate_logo.main()

    # Clean static asset subdirs while preserving assets/trailer/
    OUT.mkdir(parents=True, exist_ok=True)
    for sub in ("capsules", "screenshots", "icons"):
        target = OUT / sub
        if target.exists():
            shutil.rmtree(target)

    print("Building capsules…")
    loaded = copy_marketing_capsules()
    print("Deriving remaining capsules…")
    capsules = save_derived_capsules(loaded)
    print("Building diverse screenshots…")
    screenshots = save_screenshots()
    print("Building icons…")
    icons = save_icons()
    print("Validating Steam assets…")
    validate_steam_assets()
    print(
        f"\nReady: {len(screenshots)} screenshots, {len(capsules)} capsules, {len(icons)} icons"
        f"\n  → {OUT}\n"
        f"Upload at: https://partner.steamgames.com/admin/game/edit/1202304?activetab=tab_graphicalassets"
    )


if __name__ == "__main__":
    main()
