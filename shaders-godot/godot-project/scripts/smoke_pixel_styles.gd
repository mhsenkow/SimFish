extends SceneTree

# BEAUTY_2000 0581 — the pixel look has named styles.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pixel_styles")
	var styles: Dictionary = RenderLook.PIXEL_STYLES
	t.check(styles.has("pocket"), "pocket is a style")
	t.check(int(styles["pocket"].get("w", 0)) == 160, "pocket is 160 wide")
	t.check(String(styles["pocket"].get("duotone_mode", "")) == "handheld", "pocket uses the handheld tones")
	t.check(int(styles["sixteen"].get("palette_limit", 0)) == 32, "sixteen-bit keeps 32 colours")
	t.check(float(styles["arcade"].get("crt_curve", 0.0)) == 0.15, "arcade curves a little")
	t.check(float(styles["mono"].get("display_mode", 0.0)) == 2.0, "monochrome uses e-ink")
	t.check(styles.has("night_market") and styles.has("diorama"), "night market and diorama are styles")
	var soft: Dictionary = styles["soft"]
	t.check(String(soft.get("label", "")) == "Soft pixel", "soft pixel is a style")
	t.check(int(soft.get("w", 0)) == 480 and int(soft.get("h", 0)) == 270, "soft pixel is 480x270")
	t.check(float(soft.get("dither_strength", 1.0)) == 0.3, "soft pixel dithers lightly")
	t.check(float(soft.get("outline_strength", 1.0)) == 0.0, "soft pixel has no outline")
	t.check(String(soft.get("upscale_mode", "")) == "sharp", "soft pixel uses sharp bilinear")
	var printed: Dictionary = styles["print"]
	t.check(String(printed.get("label", "")) == "Print", "print is a style")
	t.check(int(printed.get("palette_limit", 0)) == 8, "print keeps eight colours")
	t.check(int(printed.get("dither_pattern", 0)) == 7, "print uses halftone dots")
	t.check(bool(printed.get("paper_finish", false)), "print asks for paper")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("_on_pixel_style"), "the pixel look shows the style cards")
	quit(t.finish())
