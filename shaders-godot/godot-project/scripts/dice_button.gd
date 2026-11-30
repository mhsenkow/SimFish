extends Button

# Drawn die for section exploration. The face changes on every press.

var face: int = 1
var _hot: bool = false


func _ready() -> void:
	name = "ExploreDice"
	focus_mode = Control.FOCUS_NONE
	flat = true
	custom_minimum_size = Vector2(26, 26)
	tooltip_text = "Roll a new combination for this section"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override("normal", empty)
	add_theme_stylebox_override("hover", empty)
	add_theme_stylebox_override("pressed", empty)
	add_theme_stylebox_override("focus", empty)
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
	var rect := Rect2(Vector2(1, 1), size - Vector2(2, 2))
	var fill := Color(0.93, 0.95, 0.98) if _hot else Color(0.84, 0.88, 0.93)
	draw_rect(rect, fill, true)
	draw_rect(rect, Color(0.25, 0.38, 0.52, 0.9), false, 1.0)
	var pip := Color(0.12, 0.16, 0.22)
	var center := size * 0.5
	var gap := size * 0.22
	var pts: Array[Vector2] = []
	if face == 1:
		pts = [center]
	elif face == 2:
		pts = [center + Vector2(-gap.x, -gap.y), center + Vector2(gap.x, gap.y)]
	elif face == 3:
		pts = [center + Vector2(-gap.x, -gap.y), center, center + Vector2(gap.x, gap.y)]
	elif face == 4:
		pts = [
			center + Vector2(-gap.x, -gap.y), center + Vector2(gap.x, -gap.y),
			center + Vector2(-gap.x, gap.y), center + Vector2(gap.x, gap.y),
		]
	elif face == 5:
		pts = [
			center + Vector2(-gap.x, -gap.y), center + Vector2(gap.x, -gap.y),
			center,
			center + Vector2(-gap.x, gap.y), center + Vector2(gap.x, gap.y),
		]
	else:
		pts = [
			center + Vector2(-gap.x, -gap.y), center + Vector2(gap.x, -gap.y),
			center + Vector2(-gap.x, 0.0), center + Vector2(gap.x, 0.0),
			center + Vector2(-gap.x, gap.y), center + Vector2(gap.x, gap.y),
		]
	var radius := maxf(1.35, size.x * 0.07)
	for point in pts:
		draw_circle(point, radius, pip)
