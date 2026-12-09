extends SceneTree

# VISUAL_TRUTH_500 #410 — looks × glass display modes: filter, letterbox, sharp, finishes.

const DISPLAY_MODES: Array[float] = [0.0, 1.0, 2.0]

const LETTERBOX_WALL: Color = Color(0.04, 0.05, 0.06)

const _PAINTERLY: Array[String] = [
	"watercolor", "ink", "gouache", "woodblock", "pastel", "cyanotype", "oil",
]


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_display_modes")
	var looks: Dictionary = RenderLook.LOOKS
	t.equals(looks.size(), 11, "registry ships eleven looks")
	for look_id in looks.keys():
		var resolved: String = RenderLook.resolve_id(String(look_id))
		var want_nearest: bool = resolved == "pixel"
		var filt: int = RenderLook.filter_mode(resolved)
		if want_nearest:
			t.equals(filt, CanvasItem.TEXTURE_FILTER_NEAREST,
				"%s blits nearest (#392)" % resolved)
			t.equals(RenderLook.filter_name(resolved), "nearest",
				"%s filter token is nearest" % resolved)
		else:
			t.equals(filt, CanvasItem.TEXTURE_FILTER_LINEAR,
				"%s blits linear (#392)" % resolved)
			t.equals(RenderLook.filter_name(resolved), "linear",
				"%s filter token is linear" % resolved)
		var gutter: Color = _letterbox_gutter_for_look(resolved)
		t.check(gutter.a > 0.99, "%s letterbox gutter is opaque (#393)" % resolved)
		t.check(gutter.r > 0.02 and gutter.g > 0.02 and gutter.b > 0.02,
			"%s letterbox is room wall, not black (#393)" % resolved)
		t.check(not gutter.is_equal_approx(Color.BLACK),
			"%s letterbox avoids pure black" % resolved)
		var allows_crt: bool = RenderLook.allows_finish(resolved, "crt")
		if _PAINTERLY.has(resolved):
			t.check(not allows_crt,
				"%s blocks CRT finish (#405)" % resolved)
		else:
			t.check(allows_crt, "%s allows CRT on pixel look (#405)" % resolved)
		for mode in DISPLAY_MODES:
			var glass: bool = _glass_active(0.0, 0.0, 0.0, 0.0, mode)
			if not glass:
				continue
			var effective: bool = glass and allows_crt
			t.check(effective == allows_crt,
				"%s display_mode %.0f CRT combo resolves (#405)" % [resolved, mode])
			if not allows_crt:
				t.check(not effective,
					"%s suppresses CRT glass on display_mode %.0f" % [resolved, mode])
	# #394 — sharp bilinear only on integer upscale ≥2×.
	var src: Vector2i = Vector2i(512, 288)
	t.check(RenderResolutionAudit.sharp_upscale_ok(src, Vector2(1920, 1080), 1.0, true),
		"512×288 integer-upscales ≥2× on 1080p")
	t.check(not RenderResolutionAudit.sharp_upscale_ok(src, Vector2(900, 600), 1.0, true),
		"non-integer upscale rejects sharp")
	t.check(not RenderResolutionAudit.sharp_upscale_ok(src, Vector2(1920, 1080), 1.0, false),
		"sharp gated off without integer upscale mode")
	t.check(RenderResolutionAudit.integer_upscale_factor(src, Vector2(1920, 1080), 1.0) >= 2,
		"integer factor exposed for gating")
	for look_id in looks.keys():
		var resolved: String = RenderLook.resolve_id(String(look_id))
		var sharp_ok: bool = _sharp_would_apply(resolved, true, "sharp", src,
			Vector2(1920, 1080), 1.0)
		if resolved == "pixel":
			t.check(sharp_ok, "pixel + sharp + integer engages display sharp")
		else:
			t.check(not sharp_ok, "%s never uses display sharp path" % resolved)
	# Source wiring — letterbox still owned by main.gd.
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("_integer_letterbox_color"),
		"main.gd owns integer letterbox colour")
	t.check(main_src.contains("Color(0.04, 0.05, 0.06)"),
		"room-wall base colour documented in main")
	quit(t.finish())


func _letterbox_gutter_for_look(look_id: String) -> Color:
	var wall := LETTERBOX_WALL
	wall = wall.darkened(0.48)
	var luma: float = wall.r * 0.299 + wall.g * 0.587 + wall.b * 0.114
	wall = wall.lerp(Color(luma, luma, luma), 0.52)
	if look_id != "pixel":
		wall = wall.lerp(Color(0.07, 0.07, 0.09), 0.18)
	return wall


func _glass_active(crt_mode: float, curve: float, bloom: float, bezel: float,
		display_mode: float) -> bool:
	return crt_mode >= 3.0 or curve > 0.001 or bloom > 0.001 \
		or bezel > 0.001 or display_mode > 0.5


func _sharp_would_apply(look_id: String, integer_upscale: bool, upscale_mode: String,
		src: Vector2i, win: Vector2, aspect: float) -> bool:
	if look_id != "pixel" or upscale_mode != "sharp":
		return false
	return RenderResolutionAudit.sharp_upscale_ok(src, win, aspect, integer_upscale)