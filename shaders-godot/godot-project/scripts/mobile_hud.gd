# Speed dock + mobile action HUD.
#
# The bottom-left speed row (pause + 1× / 2× / 4×) lives inside FooterBar
# on every platform so sim speed is always one tap away — including focus
# mode where the shortcut legend is hidden but speed controls stay.
#
# The bottom-right action cluster (care, camera, residents, photo, undo) is
# mobile-only. Desktop keeps keyboard shortcuts / footer CareDock for those.
#
# Layout: speed row in FooterBar; bottom-right action cluster (mobile).
# Buttons size scales with PanelTheme.touch_size() on touch devices.
# Narrow phones drop text labels and wrap the aquascape tool strip so every
# control stays a full thumb target instead of clipping off-screen.
#
# Idle dim (mobile only): HUD fades after IDLE_DIM_SECONDS of no input;
# main.gd calls notify_input() on every touch to restore instantly.

extends Control

@export var footer_speed_slot: NodePath

signal pause_pressed
signal speed_pressed(scale: float)
signal photo_pressed
signal undo_pressed
signal water_pressed
signal filter_pressed
signal camera_views_pressed
signal residents_pressed
signal aquascape_tool_pressed(tool: String)
signal build_plane_pressed(delta: float)

var _pause_btn: Button
var _speed_btns: Dictionary = {}
var _photo_btn: Button
var _undo_btn: Button
var _water_btn: Button
var _filter_btn: Button
var _camera_views_btn: Button
var _residents_btn: Button
var _build_row: Control = null
var _build_tools_row: HBoxContainer = null
var _build_plane_row: HBoxContainer = null
var _is_mobile: bool = false
var _immersive_mode: bool = false
var _aquascape_mode: bool = false
var _compact_labels: bool = false

var _speed_container: HBoxContainer = null
var _action_container: HBoxContainer = null

var _idle_seconds: float = 0.0
const IDLE_DIM_SECONDS: float = 5.0
const DIM_MODULATE: Color = Color(1, 1, 1, 0.88)
const LIT_MODULATE: Color = Color(1, 1, 1, 1)

const SPEED_STEPS: Array = [
	{"label": "1×", "scale": 1.0},
	{"label": "2×", "scale": 2.0},
	{"label": "4×", "scale": 4.0},
]


func _ready() -> void:
	_is_mobile = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_speed_row()
	if _is_mobile:
		_build_action_row()
		set_process(true)
	_apply_layout()
	get_viewport().size_changed.connect(_on_viewport_resized)


# A resize can change the viewport<->screen ratio, which changes the physical
# size of every button. Re-stamp them, then re-run layout.
func _on_viewport_resized() -> void:
	if _is_mobile:
		_refresh_compact_mode()
		var btn_size: Vector2 = _btn_size()
		var fs: int = _font_size()
		for btn in _all_buttons():
			if btn.has_meta("segment_edge"):
				btn.custom_minimum_size = _segment_size()
			elif btn.has_meta("action_id"):
				_restyle_action_btn(btn)
			else:
				btn.custom_minimum_size = btn_size
				btn.add_theme_font_size_override("font_size", fs)
			if btn.icon != null:
				btn.add_theme_constant_override("icon_max_width", int(round(btn_size.x * 0.62)))
	_apply_layout()


func _all_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for b in [_pause_btn, _photo_btn, _undo_btn, _water_btn, _filter_btn,
			_camera_views_btn, _residents_btn]:
		if b != null:
			out.append(b)
	for k in _speed_btns.keys():
		var sb: Button = _speed_btns[k]
		if sb != null:
			out.append(sb)
	for row in [_build_tools_row, _build_plane_row]:
		if row == null:
			continue
		for c in row.get_children():
			if c is Button:
				out.append(c as Button)
	return out


# Icon-only marks once five+ care/action buttons cannot fit labeled widths on
# a phone (Views/Fish/Photo alone already need ~240 px; Water+Filter push past
# 360). Keep the full word in tooltip_text.
func _refresh_compact_mode() -> void:
	var win_w: float = get_viewport().get_visible_rect().size.x
	var want_compact: bool = win_w < 520.0
	if want_compact == _compact_labels:
		return
	_compact_labels = want_compact
	for btn in [_water_btn, _filter_btn, _camera_views_btn, _residents_btn,
			_photo_btn, _undo_btn]:
		if btn != null and btn.has_meta("action_id"):
			_restyle_action_btn(btn)
	for row in [_build_tools_row, _build_plane_row]:
		if row == null:
			continue
		for c in row.get_children():
			if c is Button and (c as Button).has_meta("action_id"):
				_restyle_action_btn(c as Button)


func _restyle_action_btn(btn: Button) -> void:
	var action_id: String = String(btn.get_meta("action_id", ""))
	var label: String = String(btn.get_meta("action_label", ""))
	var btn_size: Vector2 = _btn_size()
	var mark: String = UiIcons.mark_text(action_id) if action_id != "" else ""
	if _compact_labels or label == "":
		btn.text = mark if mark != "" else label
		btn.custom_minimum_size = btn_size
		btn.add_theme_font_size_override("font_size", _font_size())
	else:
		btn.text = ("%s %s" % [mark, label]) if mark != "" else label
		btn.custom_minimum_size = Vector2(maxf(btn_size.x, 76.0), btn_size.y)
		PanelTheme.apply_font(btn, UiIcons.mark_font(), 15)
	if btn.icon != null:
		btn.add_theme_constant_override("icon_max_width", int(round(btn_size.x * 0.62)))


func _process(dt: float) -> void:
	if not _is_mobile:
		return
	_idle_seconds += dt
	if _idle_seconds > IDLE_DIM_SECONDS:
		if modulate != DIM_MODULATE:
			modulate = DIM_MODULATE


func notify_input() -> void:
	_idle_seconds = 0.0
	if modulate != LIT_MODULATE:
		modulate = LIT_MODULATE


# Focus mode hides the mobile action cluster; speed dock stays in FooterBar.
func set_immersive_mode(on: bool) -> void:
	_immersive_mode = on
	if _action_container != null:
		_action_container.visible = not on
	if _build_row != null:
		_build_row.visible = _aquascape_mode and not on
	visible = true


# Keep button highlights in sync when speed changes via keyboard or code.
func sync_time_scale(ts: float, selected_scale: float = -1.0) -> void:
	if _pause_btn == null:
		return
	var pick: float = ts if ts > 0.0 else selected_scale
	if pick <= 0.0:
		pick = 1.0
	if ts <= 0.0:
		UiIcons.apply_mark(_pause_btn, "play")
	else:
		UiIcons.apply_mark(_pause_btn, "pause")
	var best_key: float = 1.0
	var best_diff: float = INF
	for s in _speed_btns.keys():
		var diff: float = absf(float(s) - pick)
		if diff < best_diff:
			best_diff = diff
			best_key = float(s)
	_paint_segments(best_key, ts <= 0.0)


# Button size is driven by PanelTheme.min_touch_px(), which converts a ~7 mm
# finger target into viewport pixels for this specific screen. The old
# dpi->scale remap guessed at that relationship and under-sized the cluster on
# any phone whose panel is much wider than our 1536 px render target.
func _btn_size() -> Vector2:
	if not _is_mobile:
		return Vector2(44, 34)
	var edge: float = PanelTheme.touch_size(get_viewport(), 48.0)
	return Vector2(maxf(56.0, edge * 1.16), edge)


func _font_size() -> int:
	if not _is_mobile:
		return 14
	var edge: float = PanelTheme.touch_size(get_viewport(), 48.0)
	return int(round(clampf(18.0 * (edge / 48.0), 18.0, 30.0)))


# Delegates to SafeArea so the action cluster, the top stats bar and the
# footer all read the same notch geometry (they used to disagree — only this
# file did the screen->viewport conversion).
func _safe_area() -> Rect2:
	var win: Vector2 = get_viewport().get_visible_rect().size
	var r: Rect2 = SafeArea.rect(get_viewport())
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return Rect2(0, 0, win.x, win.y)
	if is_equal_approx(r.size.x, win.x) and is_equal_approx(r.size.y, win.y):
		# No cutout reported (desktop, or a bezel-less panel). Keep the old
		# hand-tuned chrome gutters verbatim so the cluster lands exactly where
		# it always has on devices without a cutout.
		var bottom_pad: float = 72.0 if _is_mobile else 16.0
		return Rect2(0, 24, win.x, win.y - bottom_pad)
	return r


func _build_speed_row() -> void:
	var slot: Node = get_node_or_null(footer_speed_slot) if footer_speed_slot != NodePath("") else null
	_speed_container = HBoxContainer.new()
	_speed_container.name = "SpeedSegments"
	_speed_container.add_theme_constant_override("separation", 0)
	_speed_container.mouse_filter = Control.MOUSE_FILTER_STOP
	if slot != null:
		slot.add_child(_speed_container)
	else:
		add_child(_speed_container)

	_pause_btn = _make_btn("", Color8(220, 180, 80), "pause")
	_pause_btn.tooltip_text = tr("Pause / resume the simulation (P)")
	_pause_btn.set_meta("segment_edge", "left")
	_pause_btn.pressed.connect(func():
		_buzz(18)
		pause_pressed.emit())
	_speed_container.add_child(_pause_btn)

	var step_i := 0
	for entry in SPEED_STEPS:
		step_i += 1
		var btn := _make_btn(String(entry["label"]), Color8(180, 200, 220))
		var rate: float = float(entry["scale"])
		var edge := "right" if step_i == SPEED_STEPS.size() else "mid"
		btn.set_meta("segment_edge", edge)
		btn.tooltip_text = tr("Run the tank at %s") % String(entry["label"])
		btn.pressed.connect(func():
			_buzz(12)
			speed_pressed.emit(rate))
		_speed_container.add_child(btn)
		_speed_btns[rate] = btn
	_paint_segments(1.0, false)


func _build_action_row() -> void:
	_action_container = HBoxContainer.new()
	_action_container.add_theme_constant_override("separation", 6)
	_action_container.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_action_container)

	# Care first — thumb-reachable Water / Filter parity with the footer CareDock
	# (PLAYER_WISH #94). main.gd already wires water_pressed / filter_pressed.
	_water_btn = _make_action_btn(tr("Water"), Color8(140, 190, 220), "water")
	_water_btn.tooltip_text = UiIcons.care_tooltip("water")
	_water_btn.pressed.connect(func():
		_buzz(16)
		water_pressed.emit())
	_action_container.add_child(_water_btn)

	_filter_btn = _make_action_btn(tr("Filter"), Color8(160, 180, 210), "filter")
	_filter_btn.tooltip_text = UiIcons.care_tooltip("filter")
	_filter_btn.pressed.connect(func():
		_buzz(16)
		filter_pressed.emit())
	_action_container.add_child(_filter_btn)

	_camera_views_btn = _make_action_btn(tr("Views"), Color8(180, 210, 240), "camera")
	_camera_views_btn.tooltip_text = tr("Open Camera Views — presets, saved views, FOV, auto-orbit")
	_camera_views_btn.pressed.connect(func():
		_buzz(14)
		camera_views_pressed.emit())
	_action_container.add_child(_camera_views_btn)

	_residents_btn = _make_action_btn(tr("Fish"), Color8(200, 200, 240), "residents")
	_residents_btn.tooltip_text = tr("Residents — follow & favorite your creatures")
	_residents_btn.pressed.connect(func():
		_buzz(14)
		residents_pressed.emit())
	_action_container.add_child(_residents_btn)

	_photo_btn = _make_action_btn(tr("Photo"), Color8(150, 200, 170), "photo")
	_photo_btn.tooltip_text = tr("Photo mode — hide the menus and frame a shot")
	_photo_btn.pressed.connect(func():
		_buzz(25)
		photo_pressed.emit())
	_action_container.add_child(_photo_btn)

	_undo_btn = _make_action_btn(tr("Undo"), Color8(220, 130, 130), "undo")
	_undo_btn.tooltip_text = tr("Undo the last aquascape change")
	_undo_btn.pressed.connect(func():
		_buzz(15)
		undo_pressed.emit())
	_undo_btn.visible = false
	_action_container.add_child(_undo_btn)
	_build_build_tool_row()
	_refresh_compact_mode()


func _build_build_tool_row() -> void:
	# Two rows on phones: five sculpt tools above Up/Down. A single 7-button
	# HBox needs ~556 px labeled / ~416 px icon-only — wider than every common
	# phone — so the old row clipped hit targets past the safe edge.
	_build_row = VBoxContainer.new()
	_build_row.add_theme_constant_override("separation", 4)
	_build_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_build_row.visible = false
	add_child(_build_row)
	_build_tools_row = HBoxContainer.new()
	_build_tools_row.add_theme_constant_override("separation", 4)
	_build_tools_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_build_row.add_child(_build_tools_row)
	_build_plane_row = HBoxContainer.new()
	_build_plane_row.add_theme_constant_override("separation", 4)
	_build_plane_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_build_plane_row.alignment = BoxContainer.ALIGNMENT_END
	_build_row.add_child(_build_plane_row)
	var tools: Array[Dictionary] = [
		{"tool": "block", "icon": "block", "label": tr("Sculpt")},
		{"tool": "eraser", "icon": "eraser", "label": tr("Erase")},
		{"tool": "line", "icon": "line", "label": tr("Line")},
		{"tool": "object", "icon": "object", "label": tr("Place")},
		{"tool": "paste", "icon": "paste", "label": tr("Paste")},
	]
	for t in tools:
		var btn := _make_action_btn(String(t["label"]), Color8(200, 220, 255), String(t["icon"]))
		var tool_key: String = String(t["tool"])
		btn.pressed.connect(func():
			_buzz(10)
			aquascape_tool_pressed.emit(tool_key))
		_build_tools_row.add_child(btn)
	var up := _make_action_btn(tr("Up"), Color8(180, 200, 220), "up")
	up.pressed.connect(func():
		_buzz(8)
		build_plane_pressed.emit(1.0))
	_build_plane_row.add_child(up)
	var down := _make_action_btn(tr("Down"), Color8(180, 200, 220), "down")
	down.pressed.connect(func():
		_buzz(8)
		build_plane_pressed.emit(-1.0))
	_build_plane_row.add_child(down)


func _apply_layout() -> void:
	if _action_container == null:
		return
	_refresh_compact_mode()
	var safe: Rect2 = _safe_area()
	var btn_size: Vector2 = _btn_size()
	var win: Vector2 = get_viewport().get_visible_rect().size
	# Product rail dock is always "right" (main._want_bottom_rail returns false).
	# Never reserve RAIL_BOTTOM_HEIGHT in portrait — that phantom lift used to
	# park the action cluster under the vertical rail icons.
	var footer_clearance: float = PanelTheme.FOOTER_HEIGHT
	var rail_inset: float = PanelTheme.rail_chrome_inset(get_viewport()) + 8.0
	var bottom_y: float = safe.position.y + safe.size.y - footer_clearance - 10.0
	var right_x: float = minf(safe.position.x + safe.size.x - 16.0, win.x - rail_inset)
	var left_limit: float = safe.position.x + 12.0
	_action_container.anchor_left = 0.0
	_action_container.anchor_top = 0.0
	_action_container.anchor_right = 0.0
	_action_container.anchor_bottom = 0.0
	var action_min: Vector2 = _action_container.get_combined_minimum_size()
	var action_w: float = minf(action_min.x, maxf(0.0, right_x - left_limit))
	action_w = maxf(action_w, btn_size.x)
	_action_container.offset_left = right_x - action_w
	_action_container.offset_top = bottom_y - btn_size.y
	_action_container.offset_right = right_x
	_action_container.offset_bottom = bottom_y
	if _build_row != null:
		var build_min: Vector2 = _build_row.get_combined_minimum_size()
		var build_h: float = maxf(build_min.y, btn_size.y * 2.0 + 4.0)
		_build_row.anchor_left = 0.0
		_build_row.anchor_top = 0.0
		_build_row.anchor_right = 0.0
		_build_row.anchor_bottom = 0.0
		if _is_mobile:
			# One thumb: the build tools sit just above the action cluster,
			# clamped to the safe width so no button clips past the left edge.
			var stacked_w: float = minf(build_min.x, right_x - left_limit)
			stacked_w = maxf(stacked_w, btn_size.x)
			_build_row.offset_right = right_x
			_build_row.offset_left = right_x - stacked_w
			_build_row.offset_bottom = _action_container.offset_top - 8.0
			_build_row.offset_top = _build_row.offset_bottom - build_h
		else:
			var build_w: float = maxf(build_min.x, btn_size.x * 5.0 + 20.0)
			var left_clear: float = safe.position.x + 304.0
			var max_left: float = maxf(safe.position.x + 12.0, _action_container.offset_left - build_w - 12.0)
			var build_left: float = minf(left_clear, max_left)
			_build_row.offset_left = build_left
			_build_row.offset_top = bottom_y - build_h
			_build_row.offset_right = build_left + build_w
			_build_row.offset_bottom = bottom_y


func _make_btn(label: String, color: Color, icon_id: String = "") -> Button:
	var btn := Button.new()
	btn.text = label
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = _btn_size()
	btn.add_theme_font_size_override("font_size", _font_size())
	btn.add_theme_color_override("font_color", color)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	PanelTheme.style_hud_toggle_button(btn, false)
	if icon_id != "":
		btn.custom_minimum_size = _btn_size()
		UiIcons.apply_mark(btn, icon_id)
		if label != "":
			var mark: String = UiIcons.mark_text(icon_id)
			btn.text = ("%s %s" % [mark, label]) if mark != "" else label
			PanelTheme.apply_font(btn, UiIcons.mark_font(), 15)
			btn.custom_minimum_size = Vector2(maxf(_btn_size().x, 76.0), _btn_size().y)
		btn.tooltip_text = String(UiIcons.MARK_TIPS.get(icon_id, btn.tooltip_text))
	return btn


func _make_action_btn(label: String, color: Color, icon_id: String) -> Button:
	var btn := _make_btn(label, color, icon_id)
	btn.set_meta("action_id", icon_id)
	btn.set_meta("action_label", label)
	_restyle_action_btn(btn)
	return btn


func _paint_segments(active: float, paused: bool) -> void:
	if _pause_btn != null:
		_style_segment(_pause_btn, "left", paused)
	var n := _speed_btns.size()
	var i := 0
	for s in _speed_btns.keys():
		i += 1
		var btn: Button = _speed_btns[s]
		var edge := "right" if i == n else "mid"
		var on := is_equal_approx(float(s), active)
		_style_segment(btn, edge, on)


func _style_segment(btn: Button, edge: String, active: bool) -> void:
	var bg := PanelTheme.PRIMARY_BG if active else Color(0.08, 0.10, 0.14, 0.9)
	btn.add_theme_stylebox_override("normal", _segment_box(edge, bg))
	btn.add_theme_stylebox_override("hover", _segment_box(edge, bg.lightened(0.08)))
	btn.add_theme_stylebox_override("pressed", _segment_box(edge, PanelTheme.PRIMARY_BG))
	btn.add_theme_stylebox_override("focus", _segment_box(edge, bg))
	btn.add_theme_color_override("font_color", PanelTheme.PRIMARY_FG if active else PanelTheme.LABEL_FG)
	btn.custom_minimum_size = _segment_size()


func _segment_size() -> Vector2:
	if not _is_mobile:
		return Vector2(44, 30)
	var edge := PanelTheme.touch_size(get_viewport(), 44.0)
	return Vector2(edge, edge)


func _segment_box(edge: String, bg: Color) -> StyleBoxFlat:
	var sb := PanelTheme.flat_box()
	sb.bg_color = bg
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	var radius := 8
	if edge == "left":
		sb.corner_radius_top_left = radius
		sb.corner_radius_bottom_left = radius
	elif edge == "right":
		sb.corner_radius_top_right = radius
		sb.corner_radius_bottom_right = radius
	if edge != "right":
		sb.border_width_right = 1
		sb.border_color = PanelTheme.BORDER
	return sb


func set_aquascape_mode(on: bool) -> void:
	_aquascape_mode = on
	if _undo_btn != null:
		_undo_btn.visible = on
	if _build_row != null:
		_build_row.visible = on and not _immersive_mode
	_apply_layout()


func _buzz(duration_ms: int) -> void:
	if _is_mobile:
		Input.vibrate_handheld(duration_ms)
