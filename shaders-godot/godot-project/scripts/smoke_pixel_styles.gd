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
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("_on_pixel_style"), "the pixel look shows the style cards")
	quit(t.finish())
