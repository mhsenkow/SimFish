# Tank-selection menu.
#
# The new main_scene. Shows a grid of saved tanks; tapping a card opens
# that tank (loads its config, transitions to main.tscn). Players can also
# create new tanks, duplicate existing ones, or delete them here.

extends Control

const MAIN_SCENE := "res://main.tscn"
const GuardianMindOnboarding = preload("res://scripts/guardian_mind_onboarding.gd")
const ShowreelTour = preload("res://scripts/showreel_tour.gd")

var _scene_fade: ColorRect = null
var _title_card: Control = null
var _title_tween: Tween = null
var _guardian_consent_layer: Control = null

@onready var _top_shell: VBoxContainer = $TopBarShell
@onready var _title_label: Label = $TopBarShell/TitleRow/Title
@onready var _action_row: HBoxContainer = $TopBarShell/ActionRow
@onready var _scroll: ScrollContainer = $Scroll
@onready var _grid: GridContainer = $Scroll/Grid
@onready var _empty_hero: CenterContainer = $EmptyHero

var _new_btn: Button = null
var _guided_btn: Button = null
var _design_btn: Button = null
var _showreel_btn: Button = null
var _info_btn: Button = null
var _select_all: CheckBox = null
var _delete_selected_btn: Button = null
var _create_cluster: HBoxContainer = null
var _manage_cluster: HBoxContainer = null
var _overflow_btn: Button = null
var _empty_card: PanelContainer = null
var _shelf_caption: Label = null

var _selected_slots: Dictionary = {}
var _slot_checkboxes: Dictionary = {}
var _listed_slots: Array[int] = []
var _syncing_select_all: bool = false
# Blocks double-submit while a create/open transition is in flight. Set
# before any await so a second Open/Living-tank click cannot race.
var _menu_busy: bool = false
var _transitioning: bool = false


func _ready() -> void:
	# The shelf uses dark cards even when returning from a paper-look tank.
	# Main reapplies the selected tank's own look on entry.
	PanelTheme.apply_look("pixel")
	PanelTheme.install_check_icons()
	_setup_chrome()
	_setup_top_bar()
	_top_shell.resized.connect(_place_shelf_below_header)
	VoxelMat.warm_shader_variants(AppServices.tank_config())
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()
	_refresh()
	call_deferred("_maybe_first_launch_flow")
	call_deferred("_present_opening")
	call_deferred("_maybe_review_demo_autostart")
	call_deferred("_maybe_showreel_autostart")
	var glm := AppServices.guardian_llm()
	if glm != null and glm.has_signal("consent_required"):
		glm.consent_required.connect(_on_guardian_consent_required)
	_setup_gamepad_menu()


## App Review / simulator capture: drop `user://review_demo.flag` (or set
## env `WALSTAD_REVIEW_DEMO=1`) to jump straight into a Quiet Garden living
## tank so a recording can show real gameplay without UI automation.
func _maybe_review_demo_autostart() -> void:
	# Showreel env wins — store capture wants the curated tour, not a single tank.
	if ShowreelTour.wants_autostart():
		return
	var want := OS.get_environment("WALSTAD_REVIEW_DEMO") == "1" \
			or FileAccess.file_exists("user://review_demo.flag")
	if not want:
		return
	var prefs := ConfigFile.new()
	prefs.load("user://global_prefs.cfg")
	prefs.set_value("app", "first_launch_done", true)
	prefs.set_value("app", "walkthrough_offer_seen", true)
	prefs.save("user://global_prefs.cfg")
	# Let the menu finish fading in before we transition.
	await get_tree().create_timer(1.2).timeout
	if not is_inside_tree():
		return
	var saves := AppServices.tank_saves()
	if saves != null:
		var listed: Array = ShowreelTour.filter_shelf_tanks(saves.list_tanks())
		if not listed.is_empty():
			_open_slot(int(listed[0].get("slot", 1)))
			return
	_on_living_tank_pressed()


## Store / Mac App Store capture: `WALSTAD_SHOWREEL=1` or `user://showreel.flag`
## starts the cinematic template tour with HUD hidden.
func _maybe_showreel_autostart() -> void:
	if not ShowreelTour.wants_autostart():
		return
	var prefs := ConfigFile.new()
	prefs.load("user://global_prefs.cfg")
	prefs.set_value("app", "first_launch_done", true)
	prefs.set_value("app", "walkthrough_offer_seen", true)
	prefs.save("user://global_prefs.cfg")
	await get_tree().create_timer(0.9).timeout
	if not is_inside_tree():
		return
	_start_showreel()


func _setup_chrome() -> void:
	var bg: ColorRect = get_node_or_null("Background") as ColorRect
	if bg == null:
		bg = PanelTheme.make_page_background(self)
	var clock: Dictionary = Time.get_datetime_dict_from_system()
	bg.color = PanelTheme.shelf_light(int(clock.get("hour", 12)))
	PanelTheme.as_serif(_title_label, PanelTheme.SIZE_TITLE, true)
	PanelTheme.paint_fg(_title_label, "title")


func _setup_top_bar() -> void:
	var brand := PanelTheme.make_subtitle("walstad loom")
	PanelTheme.as_sans(brand, PanelTheme.SIZE_SMALL, true)
	PanelTheme.paint_fg(brand, "section")
	_top_shell.add_child(brand)
	_top_shell.move_child(brand, 0)
	_shelf_caption = PanelTheme.make_subtitle(
		"Living tank starts a planted world. Templates show each style. Showreel tours showcase tanks for watching or store video.")
	_shelf_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A zero-width autowrap label reports a huge minimum height and used to
	# shove the tank grid below the window.
	_shelf_caption.custom_minimum_size = Vector2(280, 0)
	_top_shell.add_child(_shelf_caption)
	_top_shell.move_child(_shelf_caption, 2)
	_new_btn = PanelTheme.make_primary_button("+ Living tank")
	_new_btn.tooltip_text = tr("Recommended start: planted, stocked, already cycled")
	_new_btn.pressed.connect(_on_living_tank_pressed)
	var templates_btn := PanelTheme.make_secondary_button("Templates")
	templates_btn.tooltip_text = tr("Preview each aquarium style, then open one")
	templates_btn.pressed.connect(_on_new_pressed)

	_showreel_btn = PanelTheme.make_secondary_button(tr("Showreel"))
	_showreel_btn.tooltip_text = tr(
		"Cinematic tour of showcase tanks — hide the HUD and record Steam / Mac store video (Esc to exit)")
	_showreel_btn.pressed.connect(_start_showreel)

	_guided_btn = PanelTheme.make_secondary_button("+ Guided setup")
	_guided_btn.tooltip_text = tr("Create an empty tank and walk through stocking step by step")
	_guided_btn.pressed.connect(_on_guided_pressed)

	_design_btn = PanelTheme.make_secondary_button("Design a scape")
	_design_btn.tooltip_text = tr("New empty tank and open build mode — sculpt before you stock fish")
	_design_btn.pressed.connect(_on_design_scape_pressed)

	_info_btn = PanelTheme.make_ghost_button("Info")
	_info_btn.tooltip_text = tr("Project website and GitHub issues")
	_info_btn.pressed.connect(func(): AppLinks.show_info_popup(self))

	_create_cluster = PanelTheme.make_action_cluster(
		[_new_btn, templates_btn, _showreel_btn, _guided_btn, _design_btn], 8)

	_select_all = CheckBox.new()
	_select_all.text = tr("Select all")
	_select_all.toggled.connect(_on_select_all_toggled)

	_delete_selected_btn = PanelTheme.make_secondary_button(
		"%s  %s" % [UiIcons.menu_glyph("delete"), tr("Delete selected")])
	_delete_selected_btn.disabled = true
	_delete_selected_btn.pressed.connect(_on_delete_selected_confirm)

	_overflow_btn = PanelTheme.make_secondary_button(UiIcons.menu_label("more"))
	_overflow_btn.tooltip_text = UiIcons.menu_tooltip("more")
	_overflow_btn.visible = false
	_overflow_btn.pressed.connect(_toggle_overflow_menu)

	_manage_cluster = PanelTheme.make_action_cluster(
		[_select_all, _delete_selected_btn, _overflow_btn], 8)

	for child in _action_row.get_children():
		child.queue_free()
	# Create actions anchor left (under the title), management + info push to the
	# right edge, with an elastic spacer between so the bar spans the full width
	# instead of bunching every button against the right margin.
	_action_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_action_row.add_child(_create_cluster)
	var bar_spacer := Control.new()
	bar_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_row.add_child(bar_spacer)
	_action_row.add_child(_manage_cluster)
	$TopBarShell/TitleRow.add_child(_info_btn)
	var fs_btn := PanelTheme.make_ghost_button(_fullscreen_button_label())
	fs_btn.name = "FullscreenToggleBtn"
	fs_btn.tooltip_text = tr("Toggle fullscreen / windowed (F11 or Esc)")
	fs_btn.focus_mode = Control.FOCUS_ALL
	fs_btn.pressed.connect(func():
		_toggle_window_fullscreen()
		fs_btn.text = _fullscreen_button_label())
	$TopBarShell/TitleRow.add_child(fs_btn)
	var quit_btn := PanelTheme.make_ghost_button("Quit")
	quit_btn.tooltip_text = tr("Quit to desktop (Cmd/Ctrl+Q)")
	quit_btn.focus_mode = Control.FOCUS_ALL
	quit_btn.pressed.connect(_confirm_quit_from_menu)
	$TopBarShell/TitleRow.add_child(quit_btn)


func _is_window_fullscreen() -> bool:
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
			or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _fullscreen_button_label() -> String:
	return tr("Windowed") if _is_window_fullscreen() else tr("Fullscreen")


func _toggle_window_fullscreen() -> void:
	if _is_window_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var screen_size: Vector2i = DisplayServer.screen_get_usable_rect().size
		var target := Vector2i(mini(1280, maxi(960, screen_size.x - 80)),
				mini(760, maxi(600, screen_size.y - 80)))
		DisplayServer.window_set_size(target)
		var usable: Rect2i = DisplayServer.screen_get_usable_rect()
		DisplayServer.window_set_position(usable.position + Vector2i((Vector2(usable.size - target) * 0.5).floor()))
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var fs_btn := $TopBarShell/TitleRow.get_node_or_null("FullscreenToggleBtn") as Button
	if fs_btn != null:
		fs_btn.text = _fullscreen_button_label()


func _dismiss_guardian_consent_if_open() -> bool:
	if _guardian_consent_layer == null or not is_instance_valid(_guardian_consent_layer):
		return false
	var dialog := _guardian_consent_layer.find_child("GuardianMindOnboarding", true, false)
	if dialog != null and dialog.has_method("_on_header_close"):
		dialog.call("_on_header_close")
	else:
		_guardian_consent_layer.queue_free()
		_guardian_consent_layer = null
	return true


func _confirm_quit_from_menu() -> void:
	# Never stack MenuQuitConfirm under guardian consent (z 400 vs 450).
	if _dismiss_guardian_consent_if_open():
		return
	var existing := get_node_or_null("MenuQuitConfirm")
	if existing != null:
		existing.queue_free()
		return
	var root := PanelTheme.make_modal_root(self, PanelTheme.Z_MENU_MODAL,
			Callable(), PackedStringArray(["Cancel"]))
	var overlay: Control = root["overlay"]
	overlay.name = "MenuQuitConfirm"
	var center: CenterContainer = root["center"]
	var panel := PanelContainer.new()
	PanelTheme.apply_modal_chrome(panel)
	PanelTheme.layout_modal_panel(panel, get_viewport().get_visible_rect().size, 360.0, 280.0, 0.72, 0.55)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	vb.add_child(PanelTheme.make_living_preview(Color8(140, 200, 170), 1.7, 108.0))
	vb.add_child(PanelTheme.make_title("Quit walstad loom?"))
	vb.add_child(PanelTheme.make_subtitle("Your tanks stay on the shelf."))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var cancel := PanelTheme.make_secondary_button("Cancel")
	cancel.focus_mode = Control.FOCUS_ALL
	cancel.pressed.connect(func(): overlay.queue_free())
	row.add_child(cancel)
	var quit_btn := PanelTheme.make_primary_button("Quit")
	quit_btn.focus_mode = Control.FOCUS_ALL
	quit_btn.pressed.connect(func():
		overlay.queue_free()
		get_tree().quit())
	row.add_child(quit_btn)
	_focus_menu_modal(overlay, cancel)


func _focus_menu_modal(overlay: Control, first: Button) -> void:
	# Keyboard users need the same focus boundary as couch mode.
	PanelTheme.seal_focus_scope(overlay)
	var previous := get_viewport().gui_get_focus_owner()
	if previous != null:
		overlay.tree_exited.connect(_restore_menu_focus.bind(previous.get_instance_id()), CONNECT_ONE_SHOT)
	first.grab_focus()


func _restore_menu_focus(previous_id: int) -> void:
	if not is_inside_tree() or get_viewport().gui_get_focus_owner() != null:
		return
	var previous := instance_from_id(previous_id) as Control
	if previous != null and previous.is_visible_in_tree() and previous.focus_mode != Control.FOCUS_NONE:
		previous.grab_focus()


func _toggle_overflow_menu() -> void:
	var popup := PopupMenu.new()
	popup.add_item(tr("Showreel"), 5)
	popup.add_item(tr("Guided setup"), 2)
	popup.add_item(tr("Design a scape"), 3)
	popup.add_item(tr("Info"), 4)
	if not _listed_slots.is_empty():
		popup.add_separator()
	popup.add_item(tr("Select all"), 0)
	popup.set_item_disabled(popup.get_item_index(0), _listed_slots.is_empty())
	popup.add_item(_delete_selected_btn.text, 1)
	popup.set_item_disabled(popup.get_item_index(1), _delete_selected_btn.disabled)
	popup.id_pressed.connect(func(id: int) -> void:
		if id == 0:
			_select_all.button_pressed = not _select_all.button_pressed
		elif id == 1:
			_on_delete_selected_confirm()
		elif id == 2:
			_on_guided_pressed()
		elif id == 3:
			_on_design_scape_pressed()
		elif id == 4:
			AppLinks.show_info_popup(self)
		elif id == 5:
			_start_showreel())
	add_child(popup)
	popup.popup_hide.connect(popup.queue_free)
	popup.position = _overflow_btn.global_position + Vector2(0, _overflow_btn.size.y)
	popup.popup()


func _apply_responsive_layout() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var compact: bool = vp.x < 1040.0
	var pad: Vector4 = SafeArea.insets(get_viewport())
	var available: float = vp.x - pad.x - pad.z
	var edge: float = maxf(16.0, (available - 1280.0) * 0.5)
	_guided_btn.visible = not compact
	_design_btn.visible = not compact
	# Phone widths cannot fit Living + Templates + Showreel; park Showreel in More.
	if _showreel_btn != null:
		_showreel_btn.visible = not compact
	_manage_cluster.visible = true
	_select_all.visible = not compact and not _listed_slots.is_empty()
	_delete_selected_btn.visible = not compact and not _listed_slots.is_empty()
	_overflow_btn.visible = compact
	_overflow_btn.text = tr("More")
	_info_btn.visible = vp.x >= 900.0
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.clip_text = true
	if _top_shell != null:
		_top_shell.offset_left = edge + pad.x
		_top_shell.offset_right = -(edge + pad.z)
		_top_shell.offset_top = 20.0 + pad.y
		var content_h: float = _top_shell.get_combined_minimum_size().y + 4.0
		var shell_h: float = clampf(content_h, 108.0, 156.0)
		_top_shell.offset_bottom = _top_shell.offset_top + shell_h
		_refit_top_shell.call_deferred()
	if _scroll != null:
		_scroll.offset_left = edge + pad.x
		_scroll.offset_right = -(edge + pad.z)
		_scroll.offset_bottom = -(16.0 + pad.w)
	_empty_hero.offset_left = edge + pad.x
	_empty_hero.offset_right = -(edge + pad.z)
	_empty_hero.offset_bottom = -(16.0 + pad.w)
	_place_shelf_below_header()
	if _empty_card != null:
		_empty_card.custom_minimum_size.x = minf(460.0, available - edge * 2.0)
	var m: Dictionary = _grid_metrics()
	_grid.columns = int(m["cols"])
	for card in _grid.get_children():
		if card is PanelContainer:
			card.custom_minimum_size.x = float(m["card_w"])
			var thumbnail: Control = card.find_child("Thumbnail", true, false)
			if thumbnail != null:
				thumbnail.custom_minimum_size.y = clampf(float(m["card_w"]) * 0.53, 120.0, 210.0)


# Wrapping the caption can grow the header after the viewport resize. Use
# its actual bounds and move only its siblings to avoid a layout loop.
func _place_shelf_below_header() -> void:
	var shelf_top: float = _top_shell.get_rect().end.y + 12.0
	_scroll.offset_top = shelf_top
	_empty_hero.offset_top = shelf_top


# A header that was laid out wide keeps that width after the wide-only buttons
# hide, centred off both edges of a phone screen. Godot re-fits an anchored
# control only when an offset changes, so nudge one once the layout settles.
func _refit_top_shell() -> void:
	if _top_shell == null or not is_instance_valid(_top_shell):
		return
	var want: float = size.x - _top_shell.offset_left + _top_shell.offset_right
	if _top_shell.size.x <= want + 0.5:
		return
	var left: float = _top_shell.offset_left
	_top_shell.offset_left = left + 1.0
	_top_shell.offset_left = left


# Divide a centered shelf into cards that keep their names and actions readable.
const _GRID_H_SEP: float = 16.0
const _CARD_TARGET_W: float = 320.0


func _grid_metrics() -> Dictionary:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var pad: Vector4 = SafeArea.insets(get_viewport())
	var avail: float = minf(1280.0, vp.x - 32.0 - pad.x - pad.z) - 16.0
	var cols: int = clampi(int(floor((avail + _GRID_H_SEP) / (_CARD_TARGET_W + _GRID_H_SEP))), 1, 4)
	if vp.x < PanelTheme.MOBILE_NARROW_W:
		cols = 1
	var card_w: float = maxf(0.0, (avail - _GRID_H_SEP * float(cols - 1)) / float(cols))
	return {"cols": cols, "card_w": card_w}


func _refresh() -> void:
	# remove_child before queue_free so a second refresh in the same frame
	# cannot stack ghost cards that are still parented until idle free.
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_slot_checkboxes.clear()
	_listed_slots.clear()
	var saves := AppServices.tank_saves()
	if saves == null:
		return
	var tanks: Array = ShowreelTour.filter_shelf_tanks(saves.list_tanks())
	var has_tanks: bool = not tanks.is_empty()
	_empty_hero.visible = not has_tanks
	_scroll.visible = has_tanks
	if not has_tanks:
		_build_empty_hero()
	else:
		_clear_empty_hero()
	for entry in tanks:
		var slot: int = int(entry["slot"])
		_listed_slots.append(slot)
		_grid.add_child(_make_card(entry))
	if has_tanks:
		_grid.add_child(_make_new_tank_card())
	_stagger_cards()
	_prune_stale_selection()
	_sync_select_all_checkbox()
	_update_bulk_delete_ui()
	_apply_responsive_layout()
	call_deferred("_focus_first_menu_control")


func _clear_empty_hero() -> void:
	if _empty_card != null and is_instance_valid(_empty_card):
		var old: Control = _empty_card
		_empty_card = null
		if old.get_parent() != null:
			old.get_parent().remove_child(old)
		old.queue_free()
	for c in _empty_hero.get_children():
		_empty_hero.remove_child(c)
		c.queue_free()


func _build_empty_hero() -> void:
	_clear_empty_hero()
	_empty_card = PanelContainer.new()
	PanelTheme.apply_shelf_card_chrome(_empty_card)
	_empty_card.custom_minimum_size = Vector2(320, 0)
	_empty_hero.add_child(_empty_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_empty_card.add_child(vb)

	vb.add_child(EmptyStateSketch.new())
	var hero_title := PanelTheme.make_title(tr("Start your first living world"))
	hero_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hero_title)
	var body := PanelTheme.make_subtitle(
		tr("Living tank is the easy start: plants, fish, and a settled filter. Templates are other styles, with a picture of each. Showreel plays a cinematic tour of the best setups. Guided setup is an empty tank you stock yourself."))
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(body)

	var cta := PanelTheme.make_primary_button(tr("Start a living garden →"))
	cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cta.pressed.connect(_on_living_tank_pressed)
	vb.add_child(cta)

	# Mirror the body copy so first-run players are not trapped on Living-only.
	var secondary := HBoxContainer.new()
	secondary.alignment = BoxContainer.ALIGNMENT_CENTER
	secondary.add_theme_constant_override("separation", 8)
	var templates_cta := PanelTheme.make_secondary_button(tr("Templates"))
	templates_cta.pressed.connect(_on_new_pressed)
	secondary.add_child(templates_cta)
	var showreel_cta := PanelTheme.make_secondary_button(tr("Showreel"))
	showreel_cta.tooltip_text = tr("Cinematic tour of showcase tanks")
	showreel_cta.pressed.connect(_start_showreel)
	secondary.add_child(showreel_cta)
	var guided_cta := PanelTheme.make_secondary_button(tr("Guided setup"))
	guided_cta.pressed.connect(_on_guided_pressed)
	secondary.add_child(guided_cta)
	vb.add_child(secondary)


func _slot_water_colors(slot: int) -> Dictionary:
	var saves: Node = AppServices.tank_saves()
	var path: String = ""
	if saves != null and saves.has_method("config_path"):
		path = String(saves.call("config_path", slot))
	return preload("res://scripts/tank_thumbnail.gd").water_colors_from_config(path)


# VISUAL_TRUTH_500 #401 — saved shelf photo, with legacy thumb.png fallback.
func _slot_thumbnail_path(slot: int, entry: Dictionary) -> String:
	var from_meta: String = String(entry.get("thumbnail_path", "")).strip_edges()
	if from_meta != "" and FileAccess.file_exists(from_meta):
		return from_meta
	var saves: Node = AppServices.tank_saves()
	if saves == null:
		return ""
	if saves.has_method("thumbnail_path"):
		var canonical: String = String(saves.thumbnail_path(slot))
		if FileAccess.file_exists(canonical):
			return canonical
	if saves.has_method("slot_dir"):
		var legacy: String = String(saves.slot_dir(slot)) + "/thumb.png"
		if FileAccess.file_exists(legacy):
			return legacy
	return ""


func _make_card(entry: Dictionary) -> Control:
	var slot: int = int(entry["slot"])
	var card := PanelContainer.new()
	var card_w: float = float(_grid_metrics()["card_w"])
	card.custom_minimum_size = Vector2(card_w, 0)
	PanelTheme.apply_shelf_card_chrome(card)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.set_meta("tank_slot", slot)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var thumb_h: float = clampf(card_w * 0.53, 120.0, 210.0)
	var thumb_wrap := PanelContainer.new()
	thumb_wrap.name = "Thumbnail"
	thumb_wrap.custom_minimum_size = Vector2(0, thumb_h)
	var thumb_style := PanelTheme.flat_box()
	thumb_style.bg_color = Color(
		PanelTheme.HUD_BG.r, PanelTheme.HUD_BG.g, PanelTheme.HUD_BG.b, 1.0)
	thumb_style.set_corner_radius_all(PanelTheme.CORNER_CHIP)
	thumb_wrap.add_theme_stylebox_override("panel", thumb_style)
	vb.add_child(thumb_wrap)

	var photo: Texture2D
	var thumb_path: String = _slot_thumbnail_path(slot, entry)
	if thumb_path != "":
		var img: Image = preload("res://scripts/tank_thumbnail.gd").load_image(thumb_path)
		if img != null:
			photo = ImageTexture.create_from_image(img)
	var water_colors: Dictionary = _slot_water_colors(slot)
	if photo == null and bool(entry.get("has_saved_state", false)):
		var water: Color = water_colors["top"] if bool(water_colors.get("set", false)) else Color("25434b")
		photo = ImageTexture.create_from_image(
			preload("res://scripts/tank_thumbnail.gd").illustration(slot, water))
		thumb_wrap.tooltip_text = tr("Tank illustration — a fresh photo is saved when you open it.")
	if photo == null:
		thumb_wrap.tooltip_text = tr("This tank has not been opened yet.")
		var ph := ColorRect.new()
		ph.color = Color(
			PanelTheme.HUD_BG.r, PanelTheme.HUD_BG.g, PanelTheme.HUD_BG.b, 1.0)
		ph.set_anchors_preset(Control.PRESET_FULL_RECT)
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var prev_shader: Shader = load("res://shaders/tank_preview.gdshader")
		if prev_shader != null:
			var mat := ShaderMaterial.new()
			mat.shader = prev_shader
			mat.set_shader_parameter("seed", float(slot) * 0.37)
			var idle := 0.35
			if AccessibilityRuntime.reduced_motion_enabled():
				idle = 0.0
			mat.set_shader_parameter("shimmer_speed", idle)
			if bool(water_colors.get("set", false)):
				mat.set_shader_parameter("top_color", water_colors["top"])
				mat.set_shader_parameter("bottom_color", water_colors["bottom"])
			ph.material = mat
		thumb_wrap.add_child(ph)
	else:
		var thumb := TextureRect.new()
		thumb.set_anchors_preset(Control.PRESET_FULL_RECT)
		thumb.offset_left = 2.0
		thumb.offset_top = 2.0
		thumb.offset_right = -2.0
		thumb.offset_bottom = -2.0
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.texture = photo
		thumb.material = _living_photo(slot)
		thumb_wrap.add_child(thumb)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	vb.add_child(title_row)

	# Leading select checkbox — folded into the title row so the card opens
	# straight into the thumbnail instead of a floating "Select" band up top.
	var select_cb := CheckBox.new()
	select_cb.tooltip_text = tr("Select for bulk delete")
	select_cb.button_pressed = _selected_slots.has(slot)
	select_cb.toggled.connect(func(on: bool): _set_slot_selected(slot, on))
	title_row.add_child(select_cb)
	_slot_checkboxes[slot] = select_cb

	var tank_name: String = String(entry.get("name", "Tank %d" % slot))
	var name_lbl := Label.new()
	PanelTheme.ellipsize(name_lbl, tank_name)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	name_lbl.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	name_lbl.tooltip_text = tr("Click to rename")
	PanelTheme.as_serif(name_lbl, PanelTheme.SIZE_ITEM, true)
	PanelTheme.paint_fg(name_lbl, "title")
	title_row.add_child(name_lbl)

	var name_edit := LineEdit.new()
	name_edit.text = tank_name
	name_edit.visible = false
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.placeholder_text = tr("Tank name")
	name_edit.caret_blink = true
	title_row.add_child(name_edit)

	# Pencil stays quiet until the card is hovered (always soft on touch).
	# Clicking the title or the pencil swaps the label for an inline field.
	# Desktop: hide entirely when idle — modulate.a=0 still hit-tests.
	var edit_hint := PanelTheme.make_icon_button(UiIcons.menu_glyph("edit"))
	edit_hint.tooltip_text = UiIcons.menu_tooltip("edit")
	edit_hint.focus_mode = Control.FOCUS_NONE
	title_row.add_child(edit_hint)
	card.set_meta("rename_hint", edit_hint)
	card.set_meta("rename_label", name_lbl)
	card.set_meta("renaming", false)
	_sync_rename_hint(card, false)

	var begin_rename := func() -> void:
		if name_edit.visible:
			return
		card.set_meta("renaming", true)
		name_lbl.visible = false
		edit_hint.visible = false
		name_edit.visible = true
		name_edit.text = name_lbl.text
		name_edit.grab_focus()
		name_edit.select_all()
	var end_rename := func(commit: bool) -> void:
		if not name_edit.visible:
			return
		# Hide first so a focus_exited from blur cannot re-enter and commit
		# after Escape has already cancelled.
		var typed: String = name_edit.text
		name_edit.visible = false
		name_lbl.visible = true
		card.set_meta("renaming", false)
		_sync_rename_hint(card, bool(card.get_meta("hovered", false)))
		if commit:
			_commit_tank_rename(slot, typed, name_edit, name_lbl)
		else:
			name_edit.text = name_lbl.text
	name_edit.text_submitted.connect(func(_new_name: String):
		end_rename.call(true))
	name_edit.focus_exited.connect(func():
		if name_edit.visible:
			end_rename.call(true))
	name_edit.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventKey and ev.pressed and not ev.echo \
				and (ev as InputEventKey).keycode == KEY_ESCAPE:
			end_rename.call(false)
			name_edit.accept_event())
	name_lbl.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed \
				and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			begin_rename.call()
			name_lbl.accept_event())
	edit_hint.pressed.connect(begin_rename)

	var lived: float = float(entry.get("tank_age_s", 0.0)) / 864.0
	if lived >= 100.0:
		var badge := Label.new()
		badge.text = tr("kept")
		badge.tooltip_text = tr("This tank has been kept for a hundred days.")
		PanelTheme.as_serif_italic(badge, PanelTheme.SIZE_CAPTION)
		badge.add_theme_color_override("font_color", PanelTheme.ACCENT_CARE)
		title_row.add_child(badge)
		title_row.move_child(badge, edit_hint.get_index())

	# Meta block: tighter rhythm than the rest of the card so the cycle/day
	# glance and the run-history line read as one paragraph, not two bands.
	var meta_box := VBoxContainer.new()
	meta_box.add_theme_constant_override("separation", 3)
	meta_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(_card_facts(entry, meta_box))

	# Only show the glance line when there's something to say — the old
	# "Tap to open" fallback just echoed the Open tank button below it.
	var glance: String = _format_status_glance(entry)
	if glance != "":
		var status := Label.new()
		status.text = glance
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		PanelTheme.as_mono(status, PanelTheme.SIZE_CAPTION)
		PanelTheme.paint_fg(status, "label")
		meta_box.add_child(status)

	var sub := Label.new()
	sub.text = _format_subtitle(entry)
	PanelTheme.paint_fg(sub, "dim")
	PanelTheme.as_sans(sub, PanelTheme.SIZE_SMALL)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_box.add_child(sub)

	# Breath between the status paragraph and the CTA row.
	var action_gap := Control.new()
	action_gap.custom_minimum_size = Vector2(0, 4)
	# Align Open across a row even when some cards have more history.
	action_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(action_gap)

	var open_btn := PanelTheme.make_primary_button("Open tank")
	open_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_btn.focus_mode = Control.FOCUS_ALL
	open_btn.pressed.connect(func(): _on_open(slot))
	open_btn.set_meta("tank_open_slot", slot)

	var dup_btn := PanelTheme.make_icon_button(UiIcons.menu_glyph("duplicate"))
	dup_btn.tooltip_text = UiIcons.menu_tooltip("duplicate")
	dup_btn.pressed.connect(func(): _on_duplicate(slot))

	var del_btn := PanelTheme.make_icon_button(UiIcons.menu_glyph("delete"))
	del_btn.tooltip_text = UiIcons.menu_tooltip("delete")
	del_btn.add_theme_color_override("font_hover_color", _delete_action_fg(0.82))
	del_btn.add_theme_color_override("font_pressed_color", _delete_action_fg(0.65))
	del_btn.pressed.connect(func():
		_on_delete_confirm([slot], [tank_name]))

	var secondary_actions := HBoxContainer.new()
	secondary_actions.add_theme_constant_override("separation", 6)
	secondary_actions.add_child(dup_btn)
	secondary_actions.add_child(del_btn)

	var actions := HBoxContainer.new()
	actions.name = "CardActions"
	actions.add_theme_constant_override("separation", 6)
	actions.add_child(open_btn)
	actions.add_child(secondary_actions)
	vb.add_child(actions)
	card.set_meta("hovered", false)
	card.set_meta("card_actions", secondary_actions)
	_wire_card_action_focus(card, [
		open_btn, dup_btn, del_btn, select_cb, name_edit, edit_hint])
	_sync_card_actions(card, false, false)
	return card


func _setup_gamepad_menu() -> void:
	var gp := AppServices.gamepad_input()
	if gp == null:
		return
	if not gp.active_changed.is_connected(_on_menu_gamepad_active):
		gp.active_changed.connect(_on_menu_gamepad_active)
	if not gp.joy_connected.is_connected(_on_menu_joy_connected):
		gp.joy_connected.connect(_on_menu_joy_connected)
	_on_menu_gamepad_active(gp.is_gamepad_active())


func _on_menu_joy_connected(_device: int, joy_name: String) -> void:
	# Lightweight label flash via title tooltip — menu has no feed toast.
	if _title_label != null:
		_title_label.tooltip_text = tr("Controller connected — %s") % joy_name


func _on_menu_gamepad_active(active: bool) -> void:
	PanelTheme.apply_couch_focus_tree(self, active)
	if _new_btn != null:
		_new_btn.focus_mode = Control.FOCUS_ALL
	if _guided_btn != null:
		_guided_btn.focus_mode = Control.FOCUS_ALL
	if _design_btn != null:
		_design_btn.focus_mode = Control.FOCUS_ALL
	if active:
		call_deferred("_focus_first_menu_control")


func _focus_first_menu_control() -> void:
	var gp := AppServices.gamepad_input()
	if gp == null or not gp.couch_focus_wanted():
		return
	# Connecting a controller while a modal is open must not activate the shelf behind it.
	for modal in ["MenuQuitConfirm", "MenuOrientationPicker", "MenuWalkthroughOffer",
			"MenuDeleteConfirm", "ScenarioPicker", "InfoPopup"]:
		if has_node(modal):
			return
	var open_btns: Array[Button] = []
	for card in _grid.get_children():
		_collect_open_buttons(card, open_btns)
	# Wire vertical neighbors for D-pad.
	for i in range(open_btns.size()):
		var b: Button = open_btns[i]
		if i > 0:
			b.focus_neighbor_top = open_btns[i - 1].get_path()
		if i + 1 < open_btns.size():
			b.focus_neighbor_bottom = open_btns[i + 1].get_path()
		if _new_btn != null:
			b.focus_neighbor_left = _new_btn.get_path()
	# Keep card chrome (checkbox / icon buttons) out of the D-pad path so
	# focus stays on Open / New / Guided actions.
	_suppress_card_chrome_focus()
	if not open_btns.is_empty():
		open_btns[0].grab_focus()
	elif _new_btn != null:
		_new_btn.grab_focus()


func _suppress_card_chrome_focus() -> void:
	for card in _grid.get_children():
		_set_chrome_focus_none(card)


func _set_chrome_focus_none(n: Node) -> void:
	if n is BaseButton and not (n as BaseButton).has_meta("tank_open_slot"):
		# Leave top-bar New/Guided/Design alone (not under _grid).
		(n as BaseButton).focus_mode = Control.FOCUS_NONE
	for c in n.get_children():
		_set_chrome_focus_none(c)


func _collect_open_buttons(n: Node, out: Array[Button]) -> void:
	if n is Button and (n as Button).has_meta("tank_open_slot"):
		out.append(n as Button)
	for c in n.get_children():
		_collect_open_buttons(c, out)


# Godot may navigate with D-pad while ui_accept joy binding is missing —
# activate the focused control ourselves on Cross / ui_accept / feed.
func _unhandled_input(event: InputEvent) -> void:
	if _title_card != null and is_instance_valid(_title_card) and event.is_pressed() and not event.is_echo():
		_dismiss_title_card()
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		var is_fs_shortcut: bool = kev.keycode == KEY_F11 \
				or ((kev.keycode == KEY_ENTER or kev.keycode == KEY_KP_ENTER) and kev.alt_pressed) \
				or (kev.keycode == KEY_F and kev.ctrl_pressed and kev.meta_pressed)
		if is_fs_shortcut:
			_toggle_window_fullscreen()
			get_viewport().set_input_as_handled()
			return
		if kev.keycode == KEY_Q and (kev.meta_pressed or kev.ctrl_pressed):
			_confirm_quit_from_menu()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel") \
			or (event is InputEventKey and event.keycode == KEY_ESCAPE) \
			or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B):
		_handle_menu_back()
		get_viewport().set_input_as_handled()
		return
	var accept: bool = event.is_action_pressed("ui_accept") \
			or event.is_action_pressed("feed")
	if not accept and event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		accept = jb.button_index == JOY_BUTTON_A
	if not accept:
		return
	if _activate_focused_button():
		get_viewport().set_input_as_handled()


func _handle_menu_back() -> void:
	var info_popup := get_node_or_null("InfoPopup")
	if info_popup != null:
		info_popup.queue_free()
		return
	if _dismiss_guardian_consent_if_open():
		return
	for modal in ["MenuWalkthroughOffer", "MenuOrientationPicker", "MenuDeleteConfirm", "MenuQuitConfirm"]:
		var overlay := get_node_or_null(modal)
		if overlay != null:
			if modal == "MenuWalkthroughOffer":
				_pending_scenario.clear()
			overlay.queue_free()
			return
	if _is_window_fullscreen():
		_toggle_window_fullscreen()
		return
	_confirm_quit_from_menu()


func _activate_focused_button() -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus == null or not is_ancestor_of(focus):
		return false
	if focus is BaseButton:
		var btn: BaseButton = focus as BaseButton
		if btn.disabled or not btn.visible:
			return false
		btn.pressed.emit()
		return true
	return false


func _format_status_glance(entry: Dictionary) -> String:
	var cycle_l: String = String(entry.get("cycle_label", ""))
	var day_l: String = String(entry.get("sim_day_label", ""))
	var parts: Array[String] = []
	if cycle_l != "":
		parts.append(cycle_l)
	if day_l != "":
		parts.append(day_l)
	var amb: String = String(entry.get("ambient_hint", ""))
	if amb != "":
		parts.append(amb)
	if parts.is_empty():
		return ""
	return " · ".join(parts)


func _commit_tank_rename(slot: int, new_name: String, field: LineEdit, label: Label) -> void:
	var saves := AppServices.tank_saves()
	if saves == null:
		return
	var meta: Dictionary = saves.get_tank_meta(slot)
	var old_name: String = String(meta.get("name", ""))
	var trimmed: String = new_name.strip_edges()
	if trimmed == "":
		trimmed = "Tank %d" % slot
	field.visible = false
	label.visible = true
	var card: Control = _card_for_rename_field(field)
	if card != null:
		card.set_meta("renaming", false)
		_sync_rename_hint(card, bool(card.get_meta("hovered", false)))
	if trimmed == old_name:
		field.text = old_name if old_name != "" else trimmed
		label.text = field.text
		return
	var saved: String = saves.rename_tank(slot, trimmed)
	field.text = saved
	label.text = saved


func _card_for_rename_field(field: Control) -> Control:
	var n: Node = field
	while n != null:
		if n is Control and (n as Control).has_meta("tank_slot"):
			return n as Control
		n = n.get_parent()
	return null


func _wire_card_action_focus(card: Control, controls: Array) -> void:
	var reveal := func() -> void:
		var hover: bool = bool(card.get_meta("hovered", false))
		var revealed: bool = hover or _card_has_focus(card)
		_sync_rename_hint(card, revealed)
		_sync_card_actions(card, revealed, true)
	for node in controls:
		if node is Control:
			(node as Control).focus_entered.connect(reveal)


func _card_has_focus(card: Control) -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return focus != null and card.is_ancestor_of(focus)


func _sync_card_actions(card: Control, revealed: bool, instant: bool = false) -> void:
	var row: Control = card.get_meta("card_actions", null) as Control
	if row == null or not is_instance_valid(row):
		return
	if bool(card.get_meta("renaming", false)) and not revealed:
		revealed = true
	var goal_a: float = 1.0 if revealed else 0.0
	if PanelTheme.is_touch_device():
		row.visible = true
		goal_a = 0.88 if revealed else 0.62
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		for child in row.get_children():
			if child is Control:
				(child as Control).mouse_filter = Control.MOUSE_FILTER_STOP
	elif revealed:
		row.visible = true
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		for child in row.get_children():
			if child is Control:
				(child as Control).mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for child in row.get_children():
			if child is Control:
				(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if instant or AccessibilityRuntime.reduced_motion_enabled():
		row.modulate.a = goal_a
		if goal_a <= 0.0 and not PanelTheme.is_touch_device():
			row.visible = false
		return
	if absf(row.modulate.a - goal_a) < 0.02:
		row.modulate.a = goal_a
		if goal_a <= 0.0 and not PanelTheme.is_touch_device():
			row.visible = false
		return
	row.visible = true
	var tw := row.create_tween()
	tw.tween_property(row, "modulate:a", goal_a, 0.12)
	if goal_a <= 0.0 and not PanelTheme.is_touch_device():
		tw.tween_callback(func() -> void:
			if row.modulate.a <= 0.05:
				row.visible = false)


func _sync_rename_hint(card: Control, hovered: bool) -> void:
	var hint: Control = card.get_meta("rename_hint", null) as Control
	if hint == null or not is_instance_valid(hint):
		return
	if bool(card.get_meta("renaming", false)):
		hint.visible = false
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	if PanelTheme.is_touch_device():
		hint.visible = true
		hint.mouse_filter = Control.MOUSE_FILTER_STOP
		hint.modulate.a = 0.7 if hovered else 0.55
	else:
		# Hidden controls do not hit-test or reserve a dead click strip.
		hint.visible = hovered
		hint.mouse_filter = Control.MOUSE_FILTER_STOP if hovered else Control.MOUSE_FILTER_IGNORE
		hint.modulate.a = 0.85 if hovered else 0.0
	var label: Label = card.get_meta("rename_label", null) as Label
	if label != null and is_instance_valid(label) and label.visible:
		label.add_theme_color_override(
			"font_color", PanelTheme.fg_for("value") if hovered else PanelTheme.fg_for("title"))


func _set_slot_selected(slot: int, selected: bool) -> void:
	if selected:
		_selected_slots[slot] = true
	else:
		_selected_slots.erase(slot)
	_sync_select_all_checkbox()
	_update_bulk_delete_ui()


func _on_select_all_toggled(on: bool) -> void:
	if _syncing_select_all:
		return
	_selected_slots.clear()
	if on:
		for slot in _listed_slots:
			_selected_slots[slot] = true
	for slot in _slot_checkboxes.keys():
		var cb: CheckBox = _slot_checkboxes[slot]
		if cb != null and is_instance_valid(cb):
			cb.button_pressed = on
	_update_bulk_delete_ui()


func _sync_select_all_checkbox() -> void:
	_syncing_select_all = true
	if _listed_slots.is_empty():
		_select_all.button_pressed = false
	else:
		var all_selected: bool = true
		for slot in _listed_slots:
			if not _selected_slots.has(slot):
				all_selected = false
				break
		_select_all.button_pressed = all_selected
	_syncing_select_all = false


func _update_bulk_delete_ui() -> void:
	var n: int = _selected_slots.size()
	_delete_selected_btn.disabled = n <= 0
	var glyph := UiIcons.menu_glyph("delete")
	if n <= 0:
		_delete_selected_btn.text = "%s  %s" % [glyph, tr("Delete selected")]
	elif n == 1:
		_delete_selected_btn.text = "%s  %s" % [glyph, tr("Delete selected")]
	else:
		_delete_selected_btn.text = "%s  %s" % [glyph, tr("Delete selected (%d)") % n]
	# Warm the label when there is something to destroy so the action reads
	# as armed, not just another quiet chrome button.
	if n > 0:
		_delete_selected_btn.add_theme_color_override("font_color", _delete_action_fg(0.92))
		_delete_selected_btn.add_theme_color_override("font_hover_color", _delete_action_fg(1.0))
	else:
		_delete_selected_btn.remove_theme_color_override("font_color")
		_delete_selected_btn.remove_theme_color_override("font_hover_color")


func _prune_stale_selection() -> void:
	for slot in _selected_slots.keys():
		if slot not in _listed_slots:
			_selected_slots.erase(slot)


func _delete_action_fg(strength: float) -> Color:
	var care := PanelTheme.ACCENT_CARE
	return Color(
		lerpf(PanelTheme.VALUE_FG.r, care.r, 0.35) * strength,
		lerpf(PanelTheme.VALUE_FG.g, care.g, 0.72) * strength,
		lerpf(PanelTheme.VALUE_FG.b, care.b, 0.55) * strength,
		1.0)


# Hover legend for tank-card status discs (VISUAL_TRUTH #455).
func _health_disc_legend_tooltip() -> String:
	return tr(
		"Tank health disc:\n"
		+ "• Doing well — water is steady\n"
		+ "• Needs a look — worth checking soon\n"
		+ "• Struggling — intervene now"
	)


# Keep the disc beside the metadata even when there are no species to list.
func _card_facts(entry: Dictionary, meta_box: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	if entry.has("health"):
		var health: float = float(entry.get("health", 1.0))
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_PASS
		var disc := PanelTheme.flat_box()
		disc.set_corner_radius_all(PanelTheme.CORNER_CHIP)
		disc.anti_aliasing = true
		var state_label: String
		if health >= 0.75:
			disc.bg_color = PanelTheme.ACCENT_GOOD
			state_label = tr("Doing well")
		elif health >= 0.4:
			disc.bg_color = PanelTheme.ACCENT_CARE
			state_label = tr("Needs a look")
		else:
			disc.bg_color = Color(1.0, 0.45, 0.45, 0.92)
			state_label = tr("Struggling")
		dot.tooltip_text = "%s\n%s" % [state_label, _health_disc_legend_tooltip()]
		dot.add_theme_stylebox_override("panel", disc)
		row.add_child(dot)
	var names: PackedStringArray = PackedStringArray()
	for raw in entry.get("species_ids", []):
		var species_id: String = String(raw)
		if species_id != "":
			names.append(species_id.replace("_", " ").capitalize())
	if not names.is_empty():
		var who := Label.new()
		PanelTheme.ellipsize(who, " · ".join(names))
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		PanelTheme.as_sans(who, PanelTheme.SIZE_SMALL, true)
		PanelTheme.paint_fg(who, "label")
		meta_box.add_child(who)
	row.add_child(meta_box)
	return row


func _make_new_tank_card() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(float(_grid_metrics()["card_w"]), 180)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# Opens the template picker (same as top-bar Templates), not Living tank.
	card.tooltip_text = tr("Preview each aquarium style, then open one")
	var glass := PanelTheme.flat_box()
	glass.bg_color = Color(
		PanelTheme.HUD_BG.r, PanelTheme.HUD_BG.g, PanelTheme.HUD_BG.b, 0.18)
	glass.border_color = Color(
		PanelTheme.HUD_BORDER.r, PanelTheme.HUD_BORDER.g, PanelTheme.HUD_BORDER.b, 0.38)
	glass.set_border_width_all(1)
	glass.set_corner_radius_all(PanelTheme.CORNER_PANEL)
	card.add_theme_stylebox_override("panel", glass)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(stack)
	var plus := Label.new()
	plus.text = "+"
	plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.as_serif(plus, PanelTheme.SIZE_DISPLAY)
	PanelTheme.paint_fg(plus, "dim")
	stack.add_child(plus)
	var caption := Label.new()
	caption.text = tr("Templates")
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_SMALL))
	PanelTheme.paint_fg(caption, "dim")
	stack.add_child(caption)
	card.mouse_entered.connect(func() -> void:
		glass.border_color.a = 0.8
		plus.add_theme_color_override("font_color", PanelTheme.TITLE_FG))
	card.mouse_exited.connect(func() -> void:
		glass.border_color.a = 0.38
		PanelTheme.paint_fg(plus, "dim"))
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_on_new_pressed())
	return card


func _format_subtitle(entry: Dictionary) -> String:
	var runtime_s: int = int(entry.get("runtime_s", 0))
	var last_opened: int = int(entry.get("last_opened_unix", 0))
	var run_str: String = _fmt_duration(runtime_s)
	var when_str: String = "never"
	if last_opened > 0:
		var ago: int = int(Time.get_unix_time_from_system()) - last_opened
		when_str = _fmt_duration(ago) + " ago"
	return "Ran for %s · last opened %s" % [run_str, when_str]


func _fmt_duration(seconds: int) -> String:
	if seconds < 60:
		return "%ds" % seconds
	if seconds < 3600:
		return "%dm" % int(seconds / 60.0)
	if seconds < 86400:
		var h: int = int(seconds / 3600.0)
		var m: int = int((seconds % 3600) / 60.0)
		return "%dh %dm" % [h, m] if m > 0 else "%dh" % h
	return "%dd" % int(seconds / 86400.0)


func _claim_menu_busy() -> bool:
	if _menu_busy or _scene_fade != null or _transitioning:
		return false
	_menu_busy = true
	_set_shelf_actions_locked(true)
	return true


func _release_menu_busy() -> void:
	_menu_busy = false
	if _scene_fade == null and not _transitioning:
		_set_shelf_actions_locked(false)


func _set_shelf_actions_locked(locked: bool) -> void:
	# Disable Open/create/delete while a transition is in flight so a second
	# press cannot queue or fire during the card-grow await.
	for btn in [_new_btn, _guided_btn, _design_btn]:
		if btn != null:
			btn.disabled = locked
	if _delete_selected_btn != null:
		if locked:
			_delete_selected_btn.disabled = true
		else:
			_update_bulk_delete_ui()
	if _overflow_btn != null:
		_overflow_btn.disabled = locked
	for n in find_children("*", "Button", true, false):
		if n is Button and (n as Button).has_meta("tank_open_slot"):
			(n as Button).disabled = locked
	if _empty_card != null and is_instance_valid(_empty_card):
		for n in _empty_card.find_children("*", "BaseButton", true, false):
			(n as BaseButton).disabled = locked


func _on_design_scape_pressed() -> void:
	if not _claim_menu_busy():
		return
	var saves := AppServices.tank_saves()
	var cfg := AppServices.tank_config()
	if saves == null or cfg == null:
		_release_menu_busy()
		return
	ShowreelTour.stop(cfg)
	var slot: int = saves.new_tank("Design scape")
	cfg.switch_to_slot(slot)
	cfg.tank_preset = "empty"
	cfg.aquascape_pending = true
	cfg.save_to_disk()
	_transition_to_main()


func _on_guided_pressed() -> void:
	if not _claim_menu_busy():
		return
	var saves := AppServices.tank_saves()
	var cfg := AppServices.tank_config()
	if saves == null or cfg == null:
		_release_menu_busy()
		return
	ShowreelTour.stop(cfg)
	var slot: int = saves.new_tank("Guided tank")
	cfg.switch_to_slot(slot)
	cfg.tank_preset = "empty"
	cfg.walkthrough_pending = true
	cfg.save_to_disk()
	_transition_to_main()


func _on_living_tank_pressed() -> void:
	if _menu_busy or _scene_fade != null or _transitioning:
		return
	if _is_mobile():
		_show_orientation_picker(_start_quiet_garden)
		return
	_start_quiet_garden()


func _start_quiet_garden() -> void:
	var scenario: Dictionary = ScenarioPicker.SCENARIOS[0].duplicate(true)
	scenario["name"] = "Quiet Garden"
	_finish_new_tank(scenario)


func _on_new_pressed() -> void:
	if _menu_busy or _scene_fade != null or _transitioning:
		return
	if get_node_or_null("ScenarioPicker") != null:
		return
	if _is_mobile():
		_show_orientation_picker(_open_scenario_picker)
		return
	_open_scenario_picker()


func _is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


func _open_scenario_picker() -> void:
	if get_node_or_null("ScenarioPicker") != null:
		return
	var picker: ScenarioPicker = ScenarioPicker.new()
	picker.name = "ScenarioPicker"
	add_child(picker)
	picker.scenario_chosen.connect(_on_scenario_chosen)
	picker.canceled.connect(func(): pass)


func _show_orientation_picker(then: Callable = Callable()) -> void:
	var existing := get_node_or_null("MenuOrientationPicker")
	if existing != null:
		return
	var cont: Callable = then if then.is_valid() else Callable(_open_scenario_picker)
	var root := PanelTheme.make_modal_root(self, PanelTheme.Z_MENU_MODAL,
			Callable(), PackedStringArray(["Auto"]))
	var overlay: Control = root["overlay"]
	overlay.name = "MenuOrientationPicker"
	var center: CenterContainer = root["center"]

	var panel := PanelContainer.new()
	PanelTheme.apply_modal_chrome(panel)
	PanelTheme.layout_modal_panel(panel, get_viewport().get_visible_rect().size, 340.0, 320.0, 0.94, 0.75)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	vb.add_child(PanelTheme.make_title("Tank orientation"))
	vb.add_child(PanelTheme.make_subtitle(
		"Pick the shape that fits how you hold the phone. Change later in Settings → Tank."))

	var make_choice := func(label: String, fit: String, desc: String) -> Button:
		var b := PanelTheme.make_secondary_button("%s — %s" % [label, desc])
		b.pressed.connect(func():
			var cfg := AppServices.tank_config()
			if cfg != null:
				cfg.new_tank_fit = fit
				cfg.save_to_disk()
			overlay.queue_free()
			cont.call())
		return b

	var auto_choice: Button = make_choice.call("Auto", "auto",
		"match screen — portrait gives cylinder, landscape gives box")
	vb.add_child(auto_choice)
	vb.add_child(make_choice.call("Portrait", "round", "tall cylindrical tank"))
	vb.add_child(make_choice.call("Landscape", "rect", "wide rectangular tank"))

	var footer := PanelTheme.make_panel_footer(func(): overlay.queue_free())
	vb.add_child(footer)
	_focus_menu_modal(overlay, auto_choice)


func _on_scenario_chosen(scenario: Dictionary) -> void:
	var saves := AppServices.tank_saves()
	var cfg := AppServices.tank_config()
	if saves == null or cfg == null:
		return
	if not _walkthrough_offer_seen():
		_pending_scenario = scenario
		_show_walkthrough_offer()
		return
	_finish_new_tank(scenario)


var _pending_scenario: Dictionary = {}


func _walkthrough_offer_seen() -> bool:
	var path := "user://global_prefs.cfg"
	var file := ConfigFile.new()
	if file.load(path) == OK:
		return SaveHelpers._flag(file.get_value("app", "walkthrough_offer_seen", false), false)
	return false


func _set_walkthrough_offer_seen() -> void:
	var file := ConfigFile.new()
	file.load("user://global_prefs.cfg")
	file.set_value("app", "walkthrough_offer_seen", true)
	file.save("user://global_prefs.cfg")


func _show_walkthrough_offer() -> void:
	var existing := get_node_or_null("MenuWalkthroughOffer")
	if existing != null:
		return
	var root := PanelTheme.make_modal_root(self, PanelTheme.Z_MENU_MODAL,
			Callable(), PackedStringArray(["Guided tour"]))
	var overlay: Control = root["overlay"]
	overlay.name = "MenuWalkthroughOffer"
	var center: CenterContainer = root["center"]

	var panel := PanelContainer.new()
	PanelTheme.apply_modal_chrome(panel)
	PanelTheme.layout_modal_panel(panel, get_viewport().get_visible_rect().size, 400.0, 220.0, 0.88, 0.5)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	vb.add_child(PanelTheme.make_title("Take a guided tour?"))
	var body := PanelTheme.make_subtitle(
		"Walk through aquascaping and stocking step by step, or jump straight into your new tank.")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(body)

	var skip := PanelTheme.make_secondary_button("Skip")
	skip.pressed.connect(func():
		_set_walkthrough_offer_seen()
		overlay.queue_free()
		_finish_new_tank(_pending_scenario))

	var yes := PanelTheme.make_primary_button("Guided tour")
	yes.pressed.connect(func():
		_set_walkthrough_offer_seen()
		overlay.queue_free()
		_finish_new_tank(_pending_scenario, true))

	vb.add_child(PanelTheme.make_rule())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	row.add_child(skip)
	row.add_child(yes)
	vb.add_child(row)
	_focus_menu_modal(overlay, yes)


func _start_showreel() -> void:
	if not _claim_menu_busy():
		return
	if not ShowreelTour.start():
		_release_menu_busy()
		_show_toast(tr("Could not start showreel"))
		return
	_show_toast(tr("Showreel · Esc exits · → next"))
	_transition_to_main()


func _finish_new_tank(scenario: Dictionary, guided: bool = false) -> void:
	if not _claim_menu_busy():
		return
	var saves := AppServices.tank_saves()
	var cfg := AppServices.tank_config()
	if saves == null or cfg == null:
		_release_menu_busy()
		return
	# Leaving the shelf for a real tank must not keep the reel armed.
	ShowreelTour.stop(cfg)
	var tank_name: String = String(scenario.get("name", "New tank"))
	var slot: int = saves.new_tank(tank_name)
	cfg.switch_to_slot(slot)
	ScenarioPicker.apply_scenario(scenario, cfg)
	if guided:
		cfg.tank_preset = "empty"
		cfg.walkthrough_pending = true
		cfg.walkthrough_scenario_preset = String(scenario.get("config", {}).get("tank_preset", "classic_community"))
	cfg.save_to_disk()
	_show_toast("Saved '%s'" % tank_name)
	_transition_to_main()


func _process(_dt: float) -> void:
	if _grid == null:
		return
	for child in _grid.get_children():
		if child is Control:
			_sync_card_hover(child as Control)


func _sync_card_hover(card: Control) -> void:
	if not card.has_meta("tank_slot"):
		return
	var inside: bool = card.get_global_rect().has_point(card.get_global_mouse_position())
	var was: bool = bool(card.get_meta("hovered", false))
	var show_chrome: bool = inside or _card_has_focus(card)
	if inside != was:
		card.set_meta("hovered", inside)
		_apply_card_hover(card, show_chrome)
	elif show_chrome != _card_action_visible(card):
		_sync_rename_hint(card, show_chrome)
		_sync_card_actions(card, show_chrome, false)


func _card_action_visible(card: Control) -> bool:
	var row: Control = card.get_meta("card_actions", null) as Control
	return row != null and is_instance_valid(row) and row.visible and row.modulate.a > 0.1


func _apply_card_hover(card: Control, on: bool) -> void:
	var rest_y: float = float(card.get_meta("rest_y", card.position.y))
	if on:
		rest_y = card.position.y
		card.set_meta("rest_y", rest_y)
	var goal_y: float = rest_y - 2.0 if on else rest_y
	var bright := Color(1.08, 1.08, 1.06, card.modulate.a) if on else Color(1, 1, 1, card.modulate.a)
	var shimmer: ShaderMaterial = _card_shimmer(card)
	if shimmer != null:
		var rate := 0.35
		if AccessibilityRuntime.reduced_motion_enabled():
			rate = 0.0
		elif on:
			rate = 1.65
		shimmer.set_shader_parameter("shimmer_speed", rate)
	_sync_rename_hint(card, on)
	_sync_card_actions(card, on, false)
	if AccessibilityRuntime.reduced_motion_enabled():
		card.position.y = goal_y
		card.modulate = bright
		return
	var tw := card.create_tween()
	tw.set_parallel(true)
	tw.tween_property(card, "position:y", goal_y, 0.12)
	tw.tween_property(card, "modulate", bright, 0.12)


func _living_photo(slot: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/tank_preview.gdshader")
	mat.set_shader_parameter("photo_mix", 1.0)
	mat.set_shader_parameter("seed", float(slot) * 0.37)
	var rate := 0.35
	if AccessibilityRuntime.reduced_motion_enabled():
		rate = 0.0
	mat.set_shader_parameter("shimmer_speed", rate)
	return mat


func _card_shimmer(node: Node) -> ShaderMaterial:
	if node is CanvasItem:
		var mat: Material = (node as CanvasItem).material
		if mat is ShaderMaterial:
			var shader_mat: ShaderMaterial = mat as ShaderMaterial
			var sh: Shader = shader_mat.shader
			if sh != null and sh.resource_path.ends_with("tank_preview.gdshader"):
				return shader_mat
	for child in node.get_children():
		var hit: ShaderMaterial = _card_shimmer(child)
		if hit != null:
			return hit
	return null


func _stagger_cards() -> void:
	if AccessibilityRuntime.reduced_motion_enabled():
		return
	var step: int = 0
	for child in _grid.get_children():
		if not (child is Control):
			continue
		var card: Control = child as Control
		var delay: float = float(step) * 0.04
		step += 1
		card.modulate.a = 0.0
		var tw := card.create_tween()
		tw.tween_interval(delay)
		tw.tween_property(card, "modulate:a", 1.0, 0.22)


func _present_opening() -> void:
	# The name card belongs to a cold start. Coming back from a tank reloads
	# this scene, so the flag lives on Engine, which outlives the scene.
	if AccessibilityRuntime.reduced_motion_enabled() or Engine.has_meta(&"walstad_title_shown"):
		_fade_in_menu()
		return
	if OS.get_environment("WALSTAD_REVIEW_DEMO") == "1" \
			or ShowreelTour.wants_autostart():
		return
	Engine.set_meta(&"walstad_title_shown", true)
	_show_title_card()


func _show_title_card() -> void:
	var layer := Control.new()
	layer.name = "TitleCard"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.z_index = PanelTheme.Z_TUTORIAL + 8
	var water := ColorRect.new()
	water.set_anchors_preset(Control.PRESET_FULL_RECT)
	water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shimmer := ShaderMaterial.new()
	shimmer.shader = load("res://shaders/tank_preview.gdshader")
	shimmer.set_shader_parameter("shimmer_speed", 0.45)
	water.material = shimmer
	layer.add_child(water)
	var title := Label.new()
	title.text = "walstad loom"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.as_serif(title, PanelTheme.SIZE_DISPLAY)
	PanelTheme.paint_fg(title, "title")
	layer.add_child(title)
	var hint := Label.new()
	hint.text = tr("Click or press a key")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -48.0
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.as_mono(hint, PanelTheme.SIZE_CAPTION)
	PanelTheme.paint_fg(hint, "dim")
	layer.add_child(hint)
	layer.gui_input.connect(func(ev: InputEvent) -> void:
		if ev.is_pressed():
			_dismiss_title_card())
	add_child(layer)
	_title_card = layer
	_title_tween = create_tween()
	_title_tween.tween_interval(2.0)
	_title_tween.tween_property(layer, "modulate:a", 0.0, 0.35)
	_title_tween.tween_callback(_dismiss_title_card)


func _dismiss_title_card() -> void:
	if _title_tween != null and _title_tween.is_valid():
		_title_tween.kill()
	_title_tween = null
	if _title_card == null or not is_instance_valid(_title_card):
		_title_card = null
		return
	var card: Control = _title_card
	_title_card = null
	card.queue_free()


func _fade_in_menu() -> void:
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.color = Color.BLACK
	overlay.modulate.a = 1.0
	overlay.z_index = PanelTheme.Z_TUTORIAL + 5
	add_child(overlay)
	var tw := create_tween()
	tw.tween_property(overlay, "modulate:a", 0.0, 0.45) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(overlay.queue_free)


func _card_for_slot(slot: int) -> Control:
	if slot < 0:
		return null
	for node in find_children("*", "PanelContainer", true, false):
		if int(node.get_meta("tank_slot", -1)) == slot and node is Control:
			return node as Control
	return null


func _transition_to_main(slot: int = -1) -> void:
	# Claim before any await so a second Open/create cannot start a
	# parallel transition while the card-grow tween is still running.
	if _scene_fade != null or _transitioning:
		return
	_transitioning = true
	_menu_busy = true
	_set_shelf_actions_locked(true)
	var card: Control = _card_for_slot(slot)
	if card != null and not AccessibilityRuntime.reduced_motion_enabled():
		card.pivot_offset = card.size * 0.5
		var grow := create_tween()
		grow.tween_property(card, "scale", Vector2(6.0, 6.0), 0.42) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		await grow.finished
		if not is_inside_tree():
			return
	if _scene_fade != null:
		return
	_scene_fade = ColorRect.new()
	_scene_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scene_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	_scene_fade.color = Color.BLACK
	_scene_fade.modulate.a = 0.0
	_scene_fade.z_index = PanelTheme.Z_TUTORIAL + 10
	add_child(_scene_fade)
	var tw := create_tween()
	tw.tween_property(_scene_fade, "modulate:a", 1.0, 0.38) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): get_tree().change_scene_to_file(MAIN_SCENE))


func _maybe_first_launch_flow() -> void:
	var file := ConfigFile.new()
	file.load("user://global_prefs.cfg")
	if SaveHelpers._flag(file.get_value("app", "first_launch_done", false), false):
		return
	var saves := AppServices.tank_saves()
	if saves == null or not saves.list_tanks().is_empty():
		return
	_new_btn.grab_focus()
	file.set_value("app", "first_launch_done", true)
	file.save("user://global_prefs.cfg")


func _show_toast(msg: String) -> void:
	var lab := Label.new()
	lab.text = msg
	lab.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	lab.offset_top = -48.0
	lab.offset_bottom = -16.0
	PanelTheme.as_sans(lab, PanelTheme.SIZE_BODY)
	lab.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	add_child(lab)
	var tw := create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(lab, "modulate:a", 0.0, 0.6)
	tw.tween_callback(lab.queue_free)


func _on_open(slot: int) -> void:
	_open_slot(slot)


func _open_slot(slot: int) -> void:
	# Lock Open immediately — before switch_to_slot / grow await / fade.
	if not _claim_menu_busy():
		return
	var cfg := AppServices.tank_config()
	if cfg == null:
		_release_menu_busy()
		return
	ShowreelTour.stop(cfg)
	cfg.switch_to_slot(slot)
	_transition_to_main(slot)


func _on_duplicate(slot: int) -> void:
	if _menu_busy or _scene_fade != null or _transitioning:
		return
	var saves := AppServices.tank_saves()
	if saves == null:
		return
	saves.duplicate_tank(slot)
	_show_toast("Duplicated tank")
	_refresh()


func _on_delete_selected_confirm() -> void:
	if _selected_slots.is_empty():
		return
	var slots: Array[int] = []
	var names: Array[String] = []
	var saves := AppServices.tank_saves()
	if saves == null:
		return
	for entry in saves.list_tanks():
		var slot: int = int(entry["slot"])
		if not _selected_slots.has(slot):
			continue
		slots.append(slot)
		names.append(String(entry.get("name", "Tank %d" % slot)))
	if slots.is_empty():
		return
	_on_delete_confirm(slots, names)


func _on_delete_confirm(slots: Array, names: Array) -> void:
	var existing := get_node_or_null("MenuDeleteConfirm")
	if existing != null:
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "MenuDeleteConfirm"
	if slots.size() == 1:
		dialog.dialog_text = tr("Delete \"%s\"?\nThis cannot be undone.") % names[0]
	else:
		var preview: String = ", ".join(names.slice(0, 3))
		if names.size() > 3:
			preview += ", …"
		dialog.dialog_text = tr("Delete %d tanks?\n\n%s\n\nThis cannot be undone.") % [slots.size(), preview]
	dialog.ok_button_text = tr("Delete")
	add_child(dialog)
	dialog.confirmed.connect(func():
		var saves := AppServices.tank_saves()
		if saves != null:
			for slot in slots:
				saves.delete_tank(int(slot))
			_selected_slots.clear()
			_refresh()
		dialog.queue_free())
	dialog.canceled.connect(func(): dialog.queue_free())
	dialog.popup_centered()
	# Default to the reversible action for both single and bulk deletion.
	dialog.get_cancel_button().grab_focus()


func _on_guardian_consent_required(needs_download: bool) -> void:
	if _guardian_consent_layer != null and is_instance_valid(_guardian_consent_layer):
		return
	var glm := AppServices.guardian_llm()
	if glm == null:
		return
	var root := PanelTheme.make_modal_root(self, PanelTheme.Z_GUARDIAN)
	var backdrop: Control = root["overlay"]
	_guardian_consent_layer = backdrop
	var mode: int = GuardianMindOnboarding.Mode.DOWNLOAD if needs_download \
			else GuardianMindOnboarding.Mode.BUNDLED_INFO
	var modal: PanelContainer = GuardianMindOnboarding.open_in(backdrop, mode)
	modal.closed.connect(func(accepted: bool) -> void:
		if is_instance_valid(backdrop):
			backdrop.queue_free()
		_guardian_consent_layer = null
		if needs_download:
			glm.on_consent_result(accepted)
		else:
			glm.on_bundled_info_dismissed(accepted))
