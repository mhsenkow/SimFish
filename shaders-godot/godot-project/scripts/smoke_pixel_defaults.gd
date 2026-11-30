extends SceneTree

# BEAUTY_2000 0591 — new pixel knobs start at the picture we already ship.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pixel_defaults")
	var src: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(src.contains("var highlight_rolloff: float = 0.0"), "highlight softness starts off")
	t.check(src.contains("var dither_animate: float = 0.0"), "dither stays still")
	t.check(src.contains("var pixel_anim_fps: float = 0.0"), "the post frame stays live")
	t.check(src.contains("var crt_curve: float = 0.0"), "the glass starts flat")
	t.check(src.contains("var display_mode: float = 0.0"), "the glass starts clear")
	t.check(src.contains("var caustic_pixel: float = 0.0"), "caustics stay smooth")
	t.check(src.contains("var outline_haze: float = 0.0"), "lines do not fade until asked")
	t.check(src.contains("var depth_fog_bands: float = 0.75"), "depth bands start where they were")
	var classic: Dictionary = RenderLook.PIXEL_STYLES["classic"]
	t.check(int(classic.get("w", 0)) == 1024, "classic is the desktop size")
	t.check(float(classic.get("dither_strength", 0.0)) == 0.72, "classic keeps the shipped dither")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("shader_perf_tier) == 2"), "potato hides knobs its shader lacks")
	quit(t.finish())
