extends PanelContainer
class_name NotificationsPanel

# The notification centre, carved out of main.gd (messaging consolidation).
#
# ~407 lines of notification-panel code lived in main.gd across 18 functions,
# tangled together with the toast lane, the badge and the store. The split
# here is deliberate:
#
#   * main keeps the STORE — pushing, capping, dedup, the unread badge. That
#     is where messages arrive from, and it stays put.
#   * this panel owns PRESENTATION and its own filter/sort state.
#
# It is handed the array on refresh rather than reaching back into main for
# it, so the panel can be exercised on its own (smoke_notifications_panel).
#
# Follows the panel contract enforced by smoke_panel_contract.gd.

signal cleared

const FILTER_ALL := "all"

enum Sort { NEWEST, OLDEST, SEVERITY }

const SEV_INFO := "info"
const SEV_IMPORTANT := "important"
const SEV_CRITICAL := "critical"

var main_ref: Node = null

var _list: VBoxContainer = null
var _kind_opt: OptionButton = null
var _sev_opt: OptionButton = null
var _sort_opt: OptionButton = null

var _filter_kind: String = FILTER_ALL
var _filter_severity: String = FILTER_ALL
var _sort: int = Sort.NEWEST

# Last array handed to refresh(), so a filter change can re-render without
# the caller having to push it again.
var _source: Array = []


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(PanelTheme.PANEL_MIN_W, 360)
	z_index = 110
	PanelTheme.apply_panel_chrome(self)
	_build_ui()


func _build_ui() -> void:
	# House pattern: header ×, filters pinned under it, the list in the
	# shared scroll body, "Clear all" as the footer action.
	var clear_btn := PanelTheme.make_secondary_button(tr("Clear all"))
	clear_btn.pressed.connect(func(): cleared.emit())
	var shell: Dictionary = PanelTheme.make_panel_shell(tr("Notifications"),
		_request_close, [clear_btn])
	var root: VBoxContainer = shell.root
	add_child(root)

	# Flow, not a row: three dropdowns side by side need ~560 px and forced
	# the panel wider than PANEL_MIN_W. They wrap onto a second line instead.
	var controls := HFlowContainer.new()
	controls.add_theme_constant_override("h_separation", PanelTheme.SPACE_2)
	controls.add_theme_constant_override("v_separation", PanelTheme.SPACE_2)
	root.add_child(controls)
	root.move_child(controls, 2)

	_kind_opt = OptionButton.new()
	for i in range(CommsInbox.KIND_FILTER_ENTRIES.size()):
		_kind_opt.add_item(String(CommsInbox.KIND_FILTER_ENTRIES[i].get("label", "Kind")), i)
	_kind_opt.item_selected.connect(_on_kind_selected)
	PanelTheme.style_dropdown(_kind_opt)
	controls.add_child(_kind_opt)

	_sev_opt = OptionButton.new()
	_sev_opt.add_item(tr("Severity: All"), 0)
	_sev_opt.add_item(tr("Severity: Info"), 1)
	_sev_opt.add_item(tr("Severity: Important"), 2)
	_sev_opt.add_item(tr("Severity: Critical"), 3)
	_sev_opt.item_selected.connect(_on_severity_selected)
	PanelTheme.style_dropdown(_sev_opt)
	controls.add_child(_sev_opt)

	_sort_opt = OptionButton.new()
	_sort_opt.add_item(tr("Sort: Newest"), Sort.NEWEST)
	_sort_opt.add_item(tr("Sort: Oldest"), Sort.OLDEST)
	_sort_opt.add_item(tr("Sort: Severity"), Sort.SEVERITY)
	_sort_opt.item_selected.connect(_on_sort_selected)
	PanelTheme.style_dropdown(_sort_opt)
	controls.add_child(_sort_opt)

	_list = shell.body
	_list.add_theme_constant_override("separation", PanelTheme.SPACE_2)


# --- Filtering + sorting (pure, so the smoke can check them directly) ------

static func severity_rank(sev: String) -> int:
	match sev:
		SEV_CRITICAL: return 2
		SEV_IMPORTANT: return 1
		_: return 0


# Rows that survive the current filters, in the current sort order.
func visible_rows(source: Array) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for n in source:
		if not (n is Dictionary):
			continue
		var d: Dictionary = n
		if _filter_kind != FILTER_ALL and String(d.get("kind", "system")) != _filter_kind:
			continue
		if _filter_severity != FILTER_ALL \
				and String(d.get("severity", SEV_INFO)) != _filter_severity:
			continue
		rows.append(d)
	var mode: int = _sort
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if mode == Sort.OLDEST:
			return int(a.get("ts", 0)) < int(b.get("ts", 0))
		if mode == Sort.SEVERITY:
			var ar: int = severity_rank(String(a.get("severity", SEV_INFO)))
			var br: int = severity_rank(String(b.get("severity", SEV_INFO)))
			if ar == br:
				return int(a.get("ts", 0)) > int(b.get("ts", 0))
			return ar > br
		return int(a.get("ts", 0)) > int(b.get("ts", 0)))
	return rows


static func format_age(unix_ts: int, now_unix: int = -1) -> String:
	var now: int = now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	var delta: int = maxi(0, now - unix_ts)
	if delta < 60:
		return "%ds ago" % delta
	if delta < 3600:
		return "%dm ago" % int(delta / 60.0)
	var h: int = int(delta / 3600.0)
	if h < 24:
		return "%dh ago" % h
	return "%dd ago" % int(delta / 86400.0)


# --- Rendering -------------------------------------------------------------

func refresh(source: Array) -> void:
	_source = source
	if _list == null:
		return
	for c in _list.get_children():
		c.queue_free()
	var rows: Array[Dictionary] = visible_rows(source)
	if rows.is_empty():
		var empty_box := VBoxContainer.new()
		empty_box.add_theme_constant_override("separation", PanelTheme.SPACE_3)
		# Sketch only for a truly empty inbox — filter-mismatch keeps text-only
		# so it stays a filter tip, not a "start here" hero.
		if source.is_empty():
			empty_box.add_child(EmptyStateSketch.new())
		var empty := Label.new()
		# Distinguish "nothing has happened" from "your filter hides it" —
		# the same message for both is how a filter gets left on by accident.
		empty.text = tr("No notifications yet.") if source.is_empty() \
			else tr("No notifications match this filter.")
		empty.add_theme_font_size_override("font_size",
			PanelTheme.scaled_size(PanelTheme.SIZE_BODY))
		empty.add_theme_color_override("font_color", PanelTheme.DIM_FG)
		empty_box.add_child(empty)
		_list.add_child(empty_box)
		return
	var last_day := ""
	for n in rows:
		var stamp := int(n.get("ts", 0))
		var key := day_key(stamp)
		if key != last_day:
			last_day = key
			_list.add_child(_day_heading(stamp))
		_list.add_child(build_row(n))


func build_row(n: Dictionary) -> Control:
	var row := PanelContainer.new()
	var style := PanelTheme.flat_box()
	style.bg_color = Color(PanelTheme.HUD_BG.r, PanelTheme.HUD_BG.g, PanelTheme.HUD_BG.b, 0.78)
	# A severity stripe, matching the toast accents so a message looks the
	# same urgency wherever it is read.
	var lvl: int = Toast.level_for_severity(
		String(n.get("severity", SEV_INFO)), String(n.get("kind", "")))
	style.border_color = Toast.LEVEL_ACCENT.get(lvl, Toast.LEVEL_ACCENT[Toast.Level.INFO])
	style.border_width_left = 3
	style.set_corner_radius_all(PanelTheme.CORNER_PANEL)
	style.content_margin_left = PanelTheme.SPACE_3
	style.content_margin_top = PanelTheme.SPACE_2
	style.content_margin_right = PanelTheme.SPACE_3
	style.content_margin_bottom = PanelTheme.SPACE_2
	row.add_theme_stylebox_override("panel", style)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hb)
	var thumb: Control = _note_thumb(n)
	if thumb != null:
		hb.add_child(thumb)

	var icon := Label.new()
	icon.text = CommsInbox.kind_icon(String(n.get("kind", "system")))
	icon.custom_minimum_size = Vector2(20, 0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_theme_font_size_override("font_size",
		PanelTheme.scaled_size(PanelTheme.SIZE_ITEM))
	hb.add_child(icon)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)

	var title := Label.new()
	# display_title carries the repeat count for coalesced rows — three
	# collapses in a row is one entry reading "(x3)", not three entries
	# (VISUAL_DIRECTIONS #19).
	title.text = "%s · %s" % [CommsInbox.display_title(n),
		format_age(int(n.get("ts", 0)))]
	title.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	title.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_SMALL))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(title)

	var body := Label.new()
	body.text = String(n.get("body", ""))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	body.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(body)

	# Click-through: follow the subject when the row carries one (same path
	# as toast focus). Rows without a subject stay display-only.
	var meta: Dictionary = n.get("meta", {}) if n.get("meta", {}) is Dictionary else {}
	var subject_id: String = String(meta.get("subject_id", ""))
	if subject_id != "":
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.gui_input.connect(_on_row_gui_input.bind(subject_id))
	else:
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row


func _on_row_gui_input(event: InputEvent, subject_id: String) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if main_ref != null and is_instance_valid(main_ref) \
			and main_ref.has_method("_focus_toast_subject"):
		main_ref.call("_focus_toast_subject", subject_id)
		get_viewport().set_input_as_handled()


const _MONTHS: PackedStringArray = [
	"Jan", "Feb", "Mar", "Apr", "May", "Jun",
	"Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
]


static func day_key(unix_ts: int) -> String:
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(unix_ts)
	return "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])]


static func day_heading_text(unix_ts: int, now_unix: int = -1) -> String:
	var now: int = now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	if day_key(unix_ts) == day_key(now):
		return "Today"
	# Subtract a day from calendar noon, not raw now-86400 — DST spring/
	# fall transitions make a bare 86400s offset land on the wrong local day.
	var today: Dictionary = Time.get_datetime_dict_from_unix_time(now)
	var noon_today: int = int(Time.get_unix_time_from_datetime_dict({
		"year": int(today["year"]),
		"month": int(today["month"]),
		"day": int(today["day"]),
		"hour": 12,
		"minute": 0,
		"second": 0,
	}))
	if day_key(unix_ts) == day_key(noon_today - 86400):
		return "Yesterday"
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(unix_ts)
	var month_i: int = clampi(int(d["month"]) - 1, 0, _MONTHS.size() - 1)
	return "%d %s" % [int(d["day"]), _MONTHS[month_i]]


func _day_heading(unix_ts: int) -> Label:
	var lbl := Label.new()
	lbl.name = "DayHeading_%s" % day_key(unix_ts)
	lbl.set_meta("day_heading", true)
	lbl.text = day_heading_text(unix_ts)
	PanelTheme.as_mono(lbl, PanelTheme.SIZE_CAPTION)
	lbl.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	return lbl


# Only a note that carries a real picture gets one. A stand-in water tile on
# every row repeated the same image down the list and animated each copy.
func _note_thumb(n: Dictionary) -> Control:
	var path := String(n.get("thumbnail", ""))
	if path == "" or not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	if img.load(path) != OK:
		return null
	var tex := TextureRect.new()
	tex.name = "NoteThumb"
	tex.custom_minimum_size = Vector2(28, 28)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex.texture = ImageTexture.create_from_image(img)
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tex


# --- Controls --------------------------------------------------------------

func _on_kind_selected(idx: int) -> void:
	_filter_kind = FILTER_ALL
	if idx >= 0 and idx < CommsInbox.KIND_FILTER_ENTRIES.size():
		_filter_kind = String(CommsInbox.KIND_FILTER_ENTRIES[idx].get("id", FILTER_ALL))
	refresh(_source)


func _on_severity_selected(idx: int) -> void:
	match idx:
		1: _filter_severity = SEV_INFO
		2: _filter_severity = SEV_IMPORTANT
		3: _filter_severity = SEV_CRITICAL
		_: _filter_severity = FILTER_ALL
	refresh(_source)


func _on_sort_selected(idx: int) -> void:
	_sort = clampi(idx, Sort.NEWEST, Sort.SEVERITY)
	refresh(_source)


func _request_close() -> void:
	if main_ref != null and is_instance_valid(main_ref) \
			and main_ref.has_method("close_notifications_panel"):
		main_ref.call("close_notifications_panel")
	else:
		visible = false
