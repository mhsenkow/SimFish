class_name FlowScreenCpu
extends RefCounted

# CPU screen-space flow map (BEAUTY_2000 #0204). Used when the canvas
# sampler3D path is turned off, and by the flow smoke without a camera.
# RG encodes screen velocity around 0.5. A is coverage.


static func encode(screen_velocity: Vector2, scale: float = 2.0) -> Vector2:
	return Vector2(0.5, 0.5) + screen_velocity * scale


static func fill_box(img: Image, origin: Vector3, size: Vector3, sample_at: Callable) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var u := (float(x) + 0.5) / float(w)
			var v := (float(y) + 0.5) / float(h)
			var pos := origin + Vector3(u * size.x, (1.0 - v) * size.y, size.z * 0.5)
			var vel: Vector3 = sample_at.call(pos)
			var screen := Vector2(vel.x, -vel.y)
			var enc := encode(screen)
			var coverage := 1.0 if size.length_squared() > 0.0 else 0.0
			img.set_pixel(x, y, Color(enc.x, enc.y, clampf(vel.length(), 0.0, 1.0), coverage))


static func neutral_image(w: int = 32, h: int = 18) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBAF)
	img.fill(Color(0.5, 0.5, 0.0, 0.0))
	return img
