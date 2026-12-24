extends SceneTree

# BEAUTY_2000 0250 — pixel pigment is off by default and scales the drift at 0.3.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pixel_pigment")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(cfg.contains("var pixel_pigment: float = 0.0"), "pixel pigment defaults off")
	var manifest: String = FileAccess.get_file_as_string("res://scripts/config_curation.gd")
	t.check(manifest.contains("\"pixel_pigment\""), "the setting is classified")
	var shader: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(shader.contains("uniform float pixel_pigment : hint_range(0.0, 1.0) = 0.0"),
		"the pixel pass defaults to no pigment")
	t.check(shader.contains("if (pixel_pigment > 0.001)"), "zero skips the extra sample")
	# Same UV as the frame, so a bowl bends the pigment with the picture.
	t.check(shader.contains("src += texture(pigment_tex, base_uv).rgb * pixel_pigment"),
		"pigment is composited before the quantize")
	var potato: String = FileAccess.get_file_as_string("res://shaders/palette_quantize_potato.gdshader")
	t.check(potato.contains("src += texture(pigment_tex, UV).rgb * pixel_pigment"),
		"the potato pass composites the same way")
	t.approx(_composite(0.4, 1.0, 0.0), 0.4, "at 0 the frame is unchanged", 0.001)
	t.approx(_composite(0.4, 1.0, 0.3), 0.7, "at 0.3 the drift lifts the source by 0.3", 0.001)
	quit(t.finish())


func _composite(src: float, pig: float, amount: float) -> float:
	return clampf(src + pig * amount, 0.0, 1.0)
