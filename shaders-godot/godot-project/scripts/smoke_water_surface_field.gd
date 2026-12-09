extends SceneTree

# VISUAL_TRUTH_500 #060 — surface slope field publish + wave terms.

const SurfaceFieldScript := preload("res://scripts/surface_field.gd")


func _peak_abs_height(sf: SurfaceField) -> float:
	var img: Image = sf.pixels()
	var peak: float = 0.0
	for y in img.get_height():
		for x in img.get_width():
			peak = maxf(peak, absf(img.get_pixel(x, y).b))
	return peak


func _init() -> void:
	var t := TestSupport.Suite.new("water_surface_field")
	var sf: SurfaceField = SurfaceFieldScript.new(6.0, 3.0)
	t.check(sf != null, "SurfaceField builds")

	var t0: float = 17.25
	sf.step(t0, Vector2(999.0, 999.0), 0.0, 0.0)
	var tex: ImageTexture = sf.texture()
	t.check(tex != null, "texture() returns an ImageTexture")
	t.check(tex.get_width() == SurfaceField.GRID_W and tex.get_height() == SurfaceField.GRID_H,
		"texture is %d×%d" % [SurfaceField.GRID_W, SurfaceField.GRID_H])

	var img: Image = sf.pixels()
	t.check(img != null and img.get_format() == Image.FORMAT_RGBAF,
		"image is RGBAF")

	var max_slope: float = 0.0
	var max_h: float = 0.0
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			var finite: bool = is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a)
			t.check(finite, "pixel (%d,%d) finite" % [x, y])
			max_slope = maxf(max_slope, maxf(absf(c.r), absf(c.g)))
			max_h = maxf(max_h, absf(c.b))
			t.in_range(c.a, 0.0, 1.0, "floater damping channel")
	t.in_range(max_slope, 0.0, 0.25, "slopes stay in physical range")
	t.in_range(max_h, 0.0, 0.2, "height stays in physical range")

	var open_peak: float = _peak_abs_height(sf)
	sf.step(t0, Vector2(999.0, 999.0), 0.0, 1.0)
	var dense_peak: float = _peak_abs_height(sf)
	t.check(dense_peak < open_peak * 0.85,
		"floater cover damps ripple height (peak %.5f → %.5f)" % [open_peak, dense_peak])
	var dense_a: float = sf.pixels().get_pixel(0, 0).a
	t.in_range(dense_a, SurfaceField.FLOATER_DAMP_FLOOR - 0.02,
		SurfaceField.FLOATER_DAMP_FLOOR + 0.02, "A channel matches floater damping")

	sf.step(t0, Vector2(0.0, 0.0), 0.0, 0.0)
	var cx: int = SurfaceField.GRID_W >> 1
	var cy: int = SurfaceField.GRID_H >> 1
	var calm_center: float = absf(sf.pixels().get_pixel(cx, cy).b)
	sf.step(t0, Vector2(0.0, 0.0), 1.0, 0.0)
	var wedge_center: float = absf(sf.pixels().get_pixel(cx, cy).b)
	t.check(wedge_center > calm_center * 1.35,
		"outflow wedge raises surface at return (|h| %.5f → %.5f)" % [
			calm_center, wedge_center])

	var slope: Vector2 = sf.sample_slope(Vector2(0.5, 0.5))
	t.check(is_finite(slope.x) and is_finite(slope.y), "sample_slope returns finite values")

	RenderingServer.global_shader_parameter_set("iaq_surface_tex", tex)
	t.check(FileAccess.get_file_as_string("res://project.godot").contains("iaq_surface_tex"),
		"iaq_surface_tex is registered in project.godot")

	quit(t.finish())