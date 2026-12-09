class_name EmptyStateSketch
extends Control

# VISUAL_TRUTH_500 #442 — warm line-art tank for empty panel heroes.

const MIN_W: float = 112.0
const MIN_H: float = 80.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(MIN_W, MIN_H)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var box: Vector2 = size
	if box.x < 12.0 or box.y < 12.0:
		return
	var pad: float = 6.0
	var sketch := Rect2(pad, pad, box.x - pad * 2.0, box.y - pad * 2.0)
	_draw_tank(sketch)


func _draw_tank(r: Rect2) -> void:
	var rim: Color = PanelTheme.HUD_BORDER
	var ink: Color = PanelTheme.DIM_FG
	var lw: float = 1.0

	draw_rect(r, rim, false, lw)
	var lip_y: float = r.position.y + 2.5
	draw_line(Vector2(r.position.x + 1.5, lip_y), Vector2(r.end.x - 1.5, lip_y), rim, 1.25)

	var water_base: float = r.position.y + r.size.y * 0.36
	var wave := PackedVector2Array()
	var steps: int = maxi(10, int(r.size.x / 5.0))
	for i in steps + 1:
		var t: float = float(i) / float(steps)
		var x: float = r.position.x + r.size.x * t
		var wobble: float = sin(t * TAU * 1.15) * 1.6 + sin(t * TAU * 2.45 + 0.4) * 0.55
		wave.append(Vector2(x, water_base + wobble))
	draw_polyline(wave, ink, lw)

	var floor_y: float = r.end.y - 3.0
	draw_line(Vector2(r.position.x + 3.0, floor_y), Vector2(r.end.x - 3.0, floor_y), ink, lw)

	var stems: int = 3 if r.size.x >= 88.0 else 2
	var xs: PackedFloat32Array = PackedFloat32Array([0.2, 0.5, 0.74])
	for i in stems:
		var base_x: float = r.position.x + r.size.x * xs[i]
		var stem_top: float = water_base + r.size.y * (0.14 + float(i) * 0.04)
		draw_line(Vector2(base_x, floor_y), Vector2(base_x - 1.0, stem_top), ink, lw)
		draw_line(Vector2(base_x - 1.0, stem_top + 5.0), Vector2(base_x - 6.0, stem_top + 1.0), ink, lw)
		draw_line(Vector2(base_x - 1.0, stem_top + 7.0), Vector2(base_x + 5.0, stem_top + 3.0), ink, lw)

	var fish_len: float = minf(r.size.x, r.size.y) * 0.18
	_draw_fish_silhouette(
		Vector2(r.position.x + r.size.x * 0.58, water_base + r.size.y * 0.3),
		fish_len,
		ink,
	)


func _draw_fish_silhouette(center: Vector2, length: float, col: Color) -> void:
	if length < 4.0:
		return
	var half: float = length * 0.5
	var nose: Vector2 = Vector2(center.x + half, center.y)
	var body := PackedVector2Array([
		Vector2(center.x - half, center.y),
		Vector2(center.x - half * 0.15, center.y - half * 0.38),
		nose + Vector2(-half * 0.12, -half * 0.14),
		nose,
		nose + Vector2(-half * 0.12, half * 0.14),
		Vector2(center.x - half * 0.15, center.y + half * 0.38),
	])
	body.append(body[0])
	draw_polyline(body, col, 1.0)
	var tail_root: Vector2 = Vector2(center.x - half, center.y)
	var tail_span: float = length * 0.32
	draw_line(tail_root, tail_root + Vector2(-tail_span, -tail_span * 0.55), col, 1.0)
	draw_line(tail_root, tail_root + Vector2(-tail_span, tail_span * 0.55), col, 1.0)
	draw_circle(Vector2(center.x + half * 0.42, center.y - half * 0.06), 0.85, col)