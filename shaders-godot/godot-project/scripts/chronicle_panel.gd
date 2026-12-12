# Chronicle panel — the tank's history read like a book.
#
# A thin view over TankChronicle (tank_chronicle.gd): one chapter per page,
# title ("Day 12 — The Long Dark"), prose paragraphs in the tank's serif
# narrative voice, cast names highlighted. Prose is built lazily by the
# chronicle and cached there, so paging is cheap.
#
# Docks left like the Mind / Residents panels; main.gd owns open/close and
# layout (_toggle_chronicle_panel, hotkey L, rail button 📖).

extends PanelContainer

const TankChronicleScript = preload("res://scripts/tank_chronicle.gd")

var main_ref: Node = null

var _title_lbl: Label = null
var _page_lbl: Label = null
var _body: RichTextLabel = null
var _prev_btn: Button = null
var _next_btn: Button = null
var _pos: int = -1
# Jump to the newest page on the next refresh (first open, or toast "Read it
# in the Chronicle"). Reopening via L / rail keeps the chapter the player was
# reading — otherwise the panel always snaps to latest and feels sticky.
var _jump_latest: bool = true
var _page_scroll: ScrollContainer = null
var _live_hooked: Node = null


func _ready() -> void:
	PanelTheme.apply_panel_chrome(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(PanelTheme.PANEL_MIN_W, 0)
	z_index = 130
	_build_ui()
	visible = false


func _build_ui() -> void:
	# House pattern: header ×, the chapter nav pinned under it, and the page
	# in the shared scroll body (the page used to scroll inside its own
	# RichTextLabel, so it behaved unlike every other panel).
	var shell: Dictionary = PanelTheme.make_panel_shell("Chronicle", close_panel, [], "L")
	var outer: VBoxContainer = shell.root
	var page: VBoxContainer = shell.body
	_page_scroll = shell.scroll
	add_child(outer)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	outer.add_child(nav)
	outer.move_child(nav, 2)
	_prev_btn = PanelTheme.make_icon_button("◀")
	_prev_btn.tooltip_text = tr("Previous chapter")
	_prev_btn.pressed.connect(func() -> void: _turn(-1))
	nav.add_child(_prev_btn)
	_page_lbl = Label.new()
	PanelTheme.as_mono(_page_lbl, PanelTheme.SIZE_CAPTION)
	_page_lbl.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	_page_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(_page_lbl)
	_next_btn = PanelTheme.make_icon_button("▶")
	_next_btn.tooltip_text = tr("Next chapter")
	_next_btn.pressed.connect(func() -> void: _turn(1))
	nav.add_child(_next_btn)
	var copy_btn := PanelTheme.make_icon_button("⧉")
	copy_btn.tooltip_text = tr("Copy this chapter")
	copy_btn.pressed.connect(_copy_chapter)
	nav.add_child(copy_btn)

	_title_lbl = Label.new()
	PanelTheme.as_serif(_title_lbl, PanelTheme.SIZE_SECTION, true)
	_title_lbl.add_theme_color_override("font_color", PanelTheme.TITLE_FG)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_title_lbl)

	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.fit_content = true
	_body.scroll_active = false
	_body.selection_enabled = true
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size = Vector2(0, 240)
	_body.add_theme_color_override("default_color", PanelTheme.LABEL_FG)
	PanelTheme.apply_font(_body, PanelTheme.FONT_SERIF, PanelTheme.SIZE_ITEM)
	page.add_child(_body)


func _dim_hex() -> String:
	return "#" + PanelTheme.DIM_FG.to_html(false)


func _dim_bb(text: String) -> String:
	return "[color=%s]%s[/color]" % [_dim_hex(), text]


func _chronicle() -> Node:
	if main_ref == null:
		return null
	var sim: Variant = main_ref.get("_sim")
	if sim == null or not is_instance_valid(sim) or not (sim is Node):
		return null
	return TankChronicleScript.attach(sim as Node)


func _hook_live_refresh(c: Node) -> void:
	if c == null or not c.has_signal("chapter_closed"):
		return
	if _live_hooked == c:
		return
	if _live_hooked != null and is_instance_valid(_live_hooked) \
			and _live_hooked.chapter_closed.is_connected(_on_chapter_closed):
		_live_hooked.chapter_closed.disconnect(_on_chapter_closed)
	_live_hooked = c
	if not c.chapter_closed.is_connected(_on_chapter_closed):
		c.chapter_closed.connect(_on_chapter_closed)


func _on_chapter_closed(_index: int, _title: String) -> void:
	if visible:
		# Stay on the chapter the player is reading; only refresh labels/body.
		refresh()


## Toast / deep-link: next refresh shows the newest chapter.
func jump_to_latest() -> void:
	_jump_latest = true


func _turn(delta: int) -> void:
	var c: Node = _chronicle()
	if c == null:
		return
	var n: int = int(c.call("view_count"))
	_pos = clampi(_pos + delta, 0, maxi(0, n - 1))
	_jump_latest = false
	refresh()


func _show_empty(no_sim: bool) -> void:
	if _title_lbl == null or _page_lbl == null or _body == null:
		return
	_title_lbl.text = tr("Nothing written yet")
	_page_lbl.text = "—"
	var msg: String = tr("Open a tank to begin its chronicle.") if no_sim \
			else tr("The tank has not lived long enough to have a story. Give it a few days.")
	_body.text = _dim_bb(msg)
	if _prev_btn != null:
		_prev_btn.disabled = true
	if _next_btn != null:
		_next_btn.disabled = true


func refresh() -> void:
	if _title_lbl == null or _body == null or _page_lbl == null:
		return
	var c: Node = _chronicle()
	if c == null:
		_show_empty(true)
		return
	_hook_live_refresh(c)
	var n: int = int(c.call("view_count"))
	if n <= 0:
		_show_empty(false)
		return
	if _jump_latest or _pos < 0:
		_jump_latest = false
		_pos = n - 1
	_pos = clampi(_pos, 0, n - 1)
	var prose_v: Variant = c.call("view_at", _pos)
	var prose: Dictionary = prose_v if prose_v is Dictionary else {}
	var title: String = String(prose.get("title", ""))
	if title.strip_edges() == "":
		title = tr("Untitled chapter")
	if bool(prose.get("open", false)):
		title += "  " + tr("(still being written)")
	_title_lbl.text = title
	var first_num: int = int(c.call("dropped_count")) + 1
	_page_lbl.text = tr("Chapter %d of %d") % [first_num + _pos, first_num + n - 1]
	var d0: int = int(prose.get("d0", 1))
	var d1: int = int(prose.get("d1", d0))
	var span: String = tr("Day %d") % d0 if d1 <= d0 else tr("Days %d–%d") % [d0, d1]
	var body_bb: String = TankChronicleScript.prose_bbcode(prose)
	if body_bb.strip_edges() == "":
		body_bb = _dim_bb(tr("This chapter has no readable story yet."))
	_body.text = "%s\n\n%s" % [_dim_bb(span), body_bb]
	if _page_scroll != null:
		_page_scroll.scroll_vertical = 0
	_prev_btn.disabled = _pos <= 0
	_next_btn.disabled = _pos >= n - 1


func _copy_chapter() -> void:
	var c: Node = _chronicle()
	if c == null:
		return
	var n: int = int(c.call("view_count"))
	if n <= 0:
		return
	var pos: int = clampi(_pos if _pos >= 0 else n - 1, 0, n - 1)
	var prose_v: Variant = c.call("view_at", pos)
	if not (prose_v is Dictionary):
		return
	DisplayServer.clipboard_set(TankChronicleScript.plain_text(prose_v))


func close_panel() -> void:
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: Key = (event as InputEventKey).keycode
		if k == KEY_ESCAPE:
			close_panel()
			get_viewport().set_input_as_handled()
		elif k == KEY_BRACKETLEFT or k == KEY_PAGEUP:
			_turn(-1)
			get_viewport().set_input_as_handled()
		elif k == KEY_BRACKETRIGHT or k == KEY_PAGEDOWN:
			_turn(1)
			get_viewport().set_input_as_handled()
