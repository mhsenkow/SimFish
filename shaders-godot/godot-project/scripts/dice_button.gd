extends Button

# Drawn die for section exploration. The face changes on every press.
# It is outlined in the panel's label ink so it sits in the chrome; a filled
# light tile was the brightest thing in every panel and read as a blank square.

const SIDE_MAX: float = 16.0

var face: int = 5
var _hot: bool = false
var _box := PanelTheme.flat_box()


func _ready() -> void:
	name = "ExploreDice"
	focus_mode = Control.FOCUS_NONE
	flat = true
	custom_minimum_size = Vector2(24, 24)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if tooltip_text.is_empty():
		tooltip_text = "Roll a new combination for this section"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override("normal", empty)
	add_theme_stylebox_override("hover", empty)
	add_theme_stylebox_override("pressed", empty)
	add_theme_stylebox_override("focus", empty)
	_box.set_border_width_all(1)
	_box.set_corner_radius_all(3)
	_box.anti_aliasing = true
	mouse_entered.connect(func() -> void:
		_hot = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hot = false
		queue_redraw())


func roll_face() -> void:
	var nxt := face
	while nxt == face:
		nxt = (randi() % 6) + 1
	face = nxt
	queue_redraw()


func _draw() -> void:
	var side: float = minf(minf(size.x, size.y) - 6.0, SIDE_MAX)
	var rect := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
	var ink: Color = PanelTheme.fg_for("title" if _hot else "label")
	_box.bg_color = Color(ink, 0.16 if _hot else 0.05)
	_box.border_color = Color(ink, 0.9 if _hot else 0.5)
	draw_style_box(_box, rect)
	var pip := Color(ink, 0.95 if _hot else 0.7)
	var center := rect.get_center()
	var gap := side * 0.26
	var pts: Array[Vector2] = []
	if face == 1:
		pts = [center]
	elif face == 2:
		pts = [center + Vector2(-gap, -gap), center + Vector2(gap, gap)]
	elif face == 3:
		pts = [center + Vector2(-gap, -gap), center, center + Vector2(gap, gap)]
	elif face == 4:
		pts = [
			center + Vector2(-gap, -gap), center + Vector2(gap, -gap),
			center + Vector2(-gap, gap), center + Vector2(gap, gap),
		]
	elif face == 5:
		pts = [
			center + Vector2(-gap, -gap), center + Vector2(gap, -gap),
			center,
			center + Vector2(-gap, gap), center + Vector2(gap, gap),
		]
	else:
		pts = [
			center + Vector2(-gap, -gap), center + Vector2(gap, -gap),
			center + Vector2(-gap, 0.0), center + Vector2(gap, 0.0),
			center + Vector2(-gap, gap), center + Vector2(gap, gap),
		]
	var radius := maxf(1.1, side * 0.085)
	for point in pts:
		draw_circle(point, radius, pip, true, -1.0, true)
