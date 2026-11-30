extends SceneTree

# BEAUTY_2000 0522 — saved hex palettes can be named, and bad names are refused.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_user_palettes")
	t.check(AestheticsRuntime.palette_file_ok("frame_1.hex"), "a plain hex file is safe")
	t.check(not AestheticsRuntime.palette_file_ok("../secret.hex"), "a path is refused")
	t.check(AestheticsRuntime.read_hex_palette("missing.hex").is_empty(), "a missing file is empty")
	var planted: String = AestheticsRuntime.biotope_palette_key({
		"palette_name": "user:missing.hex", "tank_preset": "community",
	})
	t.equals(planted, "planted", "a missing saved palette falls back to the biotope")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("Your palettes"), "the color tab lists saved palettes")
	var share: String = FileAccess.get_file_as_string("res://scripts/tank_share.gd")
	t.check(share.contains("palette_file_ok"), "a share code only keeps a safe file name")
	quit(t.finish())
