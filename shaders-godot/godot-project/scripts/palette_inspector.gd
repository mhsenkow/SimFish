# Live biotope swatch grid — day + night preview (#2). Usually 48 slots;
# a duotone tank uploads a shorter ramp, so the row is width-driven.
class_name PaletteInspector
extends VBoxContainer

var _day_row: HBoxContainer
var _night_row: HBoxContainer
var _key_label: Label


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	_key_label = PanelTheme.as_mono(Label.new(), PanelTheme.SIZE_CAPTION)
	_key_label.modulate = PanelTheme.DIM_FG
	add_child(_key_label)
	var day_l := PanelTheme.as_sans(Label.new(), PanelTheme.SIZE_CAPTION)
	day_l.text = tr("Day")
	add_child(day_l)
	_day_row = HBoxContainer.new()
	_day_row.add_theme_constant_override("separation", 1)
	add_child(_day_row)
	var night_l := PanelTheme.as_sans(Label.new(), PanelTheme.SIZE_CAPTION)
	night_l.text = tr("Night")
	add_child(night_l)
	_night_row = HBoxContainer.new()
	_night_row.add_theme_constant_override("separation", 1)
	add_child(_night_row)


func refresh_from_main(main: Node) -> void:
	if main == null or not main.has_method("_biotope_palette_textures"):
		return
	var cfg := AppServices.tank_config()
	var key: String = AestheticsRuntime.biotope_palette_key(cfg)
	_key_label.text = tr("Biotope: %s") % key
	var texs: Array = main.call("_biotope_palette_textures", key)
	if texs.size() < 2:
		return
	var day_tex: Texture2D = texs[0]
	var counts: PackedInt32Array = _frame_usage(day_tex, main)
	var used := 0
	var total := 0
	for n in counts:
		total += n
		if n > 0:
			used += 1
	if total > 0:
		_key_label.text = tr("Biotope: %s · %d of %d in this frame") % [key, used, counts.size()]
	_fill_row(_day_row, day_tex, counts)
	_fill_row(_night_row, texs[1] as Texture2D, PackedInt32Array())


func _fill_row(row: HBoxContainer, tex: Texture2D, counts: PackedInt32Array) -> void:
	for c in row.get_children():
		c.queue_free()
	if tex == null:
		return
	var img: Image = tex.get_image()
	if img == null or img.get_width() < 1:
		return
	var slots: int = img.get_width()
	var swatch_w: float = clampf(240.0 / float(slots), 5.0, 40.0)
	var peak := 1
	var sum := 0
	for n in counts:
		peak = maxi(peak, n)
		sum += n
	for i in slots:
		var sw := ColorRect.new()
		var hits := counts[i] if i < counts.size() else 0
		var share := 1.0
		if counts.size() == slots and peak > 0:
			share = float(hits) / float(peak)
		sw.custom_minimum_size = Vector2(swatch_w, 8.0 + 10.0 * share)
		sw.color = img.get_pixel(i, 0)
		if counts.size() == slots and hits == 0:
			sw.modulate = Color(1, 1, 1, 0.35)
		if counts.size() == slots and sum > 0:
			var pct := 100.0 * float(hits) / float(sum)
			sw.tooltip_text = "#%s · %.1f%%" % [sw.color.to_html(false), pct]
		else:
			sw.tooltip_text = "#%s" % sw.color.to_html(false)
		row.add_child(sw)


static func nearest_index(pixel: Color, palette: Image) -> int:
	var best := 0
	var best_d := 999.0
	for i in palette.get_width():
		var swatch := palette.get_pixel(i, 0)
		var dr := pixel.r - swatch.r
		var dg := pixel.g - swatch.g
		var db := pixel.b - swatch.b
		var dist := dr * dr + dg * dg + db * db
		if dist < best_d:
			best_d = dist
			best = i
	return best


func _frame_usage(tex: Texture2D, main: Node) -> PackedInt32Array:
	var counts := PackedInt32Array()
	if tex == null:
		return counts
	var palette: Image = tex.get_image()
	if palette == null or palette.get_width() < 1:
		return counts
	counts.resize(palette.get_width())
	var vp: Variant = main.get("_post_viewport")
	if not (vp is SubViewport):
		return counts
	var frame_tex: ViewportTexture = (vp as SubViewport).get_texture()
	if frame_tex == null:
		return counts
	var frame: Image = frame_tex.get_image()
	if frame == null or frame.is_empty():
		return counts
	var step_x := maxi(1, int(float(frame.get_width()) / 32.0))
	var step_y := maxi(1, int(float(frame.get_height()) / 24.0))
	var y := 0
	while y < frame.get_height():
		var x := 0
		while x < frame.get_width():
			var idx := nearest_index(frame.get_pixel(x, y), palette)
			counts[idx] += 1
			x += step_x
		y += step_y
	return counts
