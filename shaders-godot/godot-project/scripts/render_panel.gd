# Render parameters panel.
#
# Sibling to settings_panel.gd - exposes the 3D rendering pipeline knobs:
# SubViewport resolution, dither strength, palette toggle, fog parameters,
# camera FOV, MSAA. Apply rebuilds the viewport live; fog density + FOV also
# update as you drag.

extends PanelContainer

const _RenderLook := preload("res://scripts/render_look.gd")


var _look_params_box: VBoxContainer
var _res_option: OptionButton
var _film_option: OptionButton
var _dither: HSlider
var _dither_label: Label
var _palette_lock: HSlider
var _palette_lock_label: Label
var _light_shaping: HSlider
var _light_shaping_label: Label
var _water_extinction: HSlider
var _water_extinction_label: Label
var _palette_check: CheckBox
var _region_aware_check: CheckBox
var _dither_world_check: CheckBox
var _blue_noise: HSlider
var _blue_noise_label: Label
var _experimental_check: CheckBox
var _pixel_purity_check: CheckBox
var _colorblind_option: OptionButton
var _render_tabs: TabContainer
const _TAB_POST_PROCESS: int = 2
var _duotone_option: OptionButton
var _duotone_levels: HSlider
var _duotone_levels_label: Label
var _duotone_colorblind_hint: Label
var _palette_inspector: PaletteInspector
var _photo_mode_check: CheckBox
var _signature_shot_btn: Button
var _matured_check: CheckBox
var _bank_lock_check: CheckBox
var _outline: HSlider
var _outline_label: Label
var _crt: HSlider
var _crt_label: Label
var _crt_mode_option: OptionButton
var _crt_mode_desc: Label
var _search_roots: Array[Control] = []
var _palette_size_option: OptionButton
var _dither_pattern_option: OptionButton
var _glass_mode_option: OptionButton
var _cool_shadows_check: CheckBox
var _water_cycle_check: CheckBox
var _dither_flow_check: CheckBox
var _region_pattern_options: Dictionary = {}
var _integer_upscale_check: CheckBox
var _sharp_upscale_check: CheckBox
var _pixel_snap_check: CheckBox
var _fidelity_sticky_key: String = ""
var _follow_dof_check: CheckBox
var _follow_dof_near_check: CheckBox
var _follow_dof_strength: HSlider
var _follow_dof_strength_label: Label
var _follow_dof_far_soft: HSlider
var _follow_dof_far_soft_label: Label
var _follow_dof_near_soft: HSlider
var _follow_dof_near_soft_label: Label
var _follow_dof_focus: HSlider
var _follow_dof_focus_label: Label
var _fog_density: HSlider
var _fog_density_label: Label
var _fog_anisotropy: HSlider
var _fog_anisotropy_label: Label
var _fog_ambient: HSlider
var _fog_ambient_label: Label
var _fov: HSlider
var _fov_label: Label
var _msaa_option: OptionButton
var _fxaa: HSlider
var _fxaa_label: Label
var _deband: HSlider
var _deband_label: Label
var _creature_outline: HSlider
var _creature_outline_label: Label
var _adaptive_check: CheckBox
var _adaptive_target: HSlider
var _adaptive_target_label: Label
var _save_status: Label
# Frame-time mini-sparkline drawn as a Control with a custom _draw.
var _frame_graph: Control = null
var _graph_pts: PackedVector2Array = PackedVector2Array()
var _graph_label_tick: int = 0
var _graph_hist_sum: float = 0.0
var _graph_hist_worst: float = 0.0
var _graph_hist_n: int = 0
var _last_frame_dt: float = -1.0
var _ui_ticker_bound: bool = false
var _frame_graph_label: Label = null
var _mat_hue: HSlider
var _mat_hue_label: Label
var _mat_sat: HSlider
var _mat_sat_label: Label
var _mat_warmth: HSlider
var _mat_warmth_label: Label
var _mat_value: HSlider
var _mat_value_label: Label
var _mat_w_fauna: HSlider
var _mat_w_fauna_label: Label
var _mat_w_foliage: HSlider
var _mat_w_foliage_label: Label
var _mat_w_substrate: HSlider
var _mat_w_substrate_label: Label
var _mat_w_hardscape: HSlider
var _mat_w_hardscape_label: Label
var _mat_w_water: HSlider
var _mat_w_water_label: Label
var _fidelity_buttons: Array[Button] = []
var _fidelity_summary: Label
var _adaptive_block: VBoxContainer

const FIDELITY_PRESETS: Array = [
	{
		"key": "potato",
		"label": "Potato",
		"w": 256, "h": 144, "msaa": 0,
		"shader_tier": 2,
		"tip": "256×144 — integrated GPU / low-end (reduced shader cost)",
	},
	{
		"key": "chunky",
		"label": "Chunky",
		"w": 256, "h": 144, "msaa": 0,
		"shader_tier": 1,
		"tip": "256×144 — deliberate chunky pixel-art (extra dither)",
	},
	{
		"key": "balanced",
		"label": "Balanced",
		"w": 512, "h": 288, "msaa": 0,
		"tip": "512×288 — classic walstad loom pixel scale",
	},
	{
		"key": "sharp",
		"label": "Sharp",
		"w": 768, "h": 432, "msaa": 1,
		"tip": "768×432 with 2× MSAA",
	},
	{
		"key": "high",
		"label": "High",
		"w": 1024, "h": 576, "msaa": 2,
		"tip": "1024×576 with 4× MSAA — default desktop fidelity",
	},
	{
		"key": "mac_safe",
		"label": "Mac Safe",
		"w": 1024, "h": 576, "msaa": 0,
		"shader_tier": 0,
		"tip": "1024×576, MSAA Off, soft FXAA/deband — Metal-stable look",
	},
	{"key": "game_boy", "label": "Game Boy", "w": 160, "h": 144, "msaa": 0, "shader_tier": 2, "tip": "160×144"},
	{"key": "handheld", "label": "Handheld", "w": 240, "h": 160, "msaa": 0, "shader_tier": 2, "tip": "240×160"},
	{"key": "qvga", "label": "320×180", "w": 320, "h": 180, "msaa": 0, "tip": "320×180"},
	{"key": "wide_sd", "label": "480×270", "w": 480, "h": 270, "msaa": 0, "tip": "480×270"},
	{"key": "chunky_16", "label": "Chunky 16", "w": 192, "h": 108, "msaa": 0, "shader_tier": 1,
		"tip": "192×108, outline 0.5, dither 0.4, 16 colours"},
	{"key": "hibit", "label": "Hi-bit", "w": 640, "h": 360, "msaa": 0, "shader_tier": 0,
		"tip": "640×360, outline 0.2, dither 0.8, 48 colours"},
]
const RESOLUTIONS: Array = [
	{"label": "160×144 (Game Boy)", "w": 160, "h": 144},
	{"label": "192×108 (Chunky 16)", "w": 192, "h": 108},
	{"label": "240×160 (Handheld)", "w": 240, "h": 160},
	{"label": "256×144", "w": 256, "h": 144},
	{"label": "320×180", "w": 320, "h": 180},
	{"label": "384×216", "w": 384, "h": 216},
	{"label": "480×270", "w": 480, "h": 270},
	{"label": "512×288", "w": 512, "h": 288},
	{"label": "640×360 (Hi-bit)", "w": 640, "h": 360},
	{"label": "768×432", "w": 768, "h": 432},
	{"label": "1024×576 (high default)", "w": 1024, "h": 576},
]
const MSAA_LABELS: Array[String] = ["Off", "2x", "4x", "8x"]
# Duotone ramps (keys into AestheticsRuntime.DUOTONE_RAMPS). Index order is
# the OptionButton order — append, never reorder.
const DUOTONE_MODES: Array[String] = [
	"none", "moonlight", "handheld", "sepia", "ink", "amber",
]
const DUOTONE_LABELS: Array[String] = [
	"Full color",
	"Duotone — moonlight (navy / ice)",
	"Duotone — handheld (olive / lime)",
	"Duotone — sepia (umber / cream)",
	"Duotone — ink (black / paper)",
	"Duotone — amber (CRT phosphor)",
]


func _ready() -> void:
	set_process_unhandled_input(true)
	_build_ui()
	_pull_from_config()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unhandled_input(event: InputEvent) -> void:
	if PanelTheme.typing_focus_in_ui(get_viewport()):
		return
	if visible and event.is_action_pressed("ui_cancel"):
		_bind_ui_ticker(false)
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		get_viewport().set_input_as_handled()
		return
	# R toggles this panel. (O toggles the settings panel.) Unhandled input
	# lets LineEdit/TextEdit consume typed keys first.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			var main: Node = PanelTheme.main_scene(self)
			if main != null and main.has_method("ui_toggle_side"):
				main.ui_toggle_side( "render")
			else:
				toggle()
			get_viewport().set_input_as_handled()


func toggle() -> void:
	if PanelTheme.is_panel_open(self):
		_bind_ui_ticker(false)
		PanelTheme.transition_panel(self, false)
	else:
		PanelTheme.transition_panel(self, true)
		_bind_ui_ticker(true)
		_pull_from_config()
		_refresh_palette_inspector()


func _bind_ui_ticker(on: bool) -> void:
	var ticker: Node = AppServices.ui_ticker()
	if ticker == null:
		set_process(on and visible)
		return
	if on and visible and not _ui_ticker_bound:
		if not ticker.tick.is_connected(_on_ui_ticker):
			ticker.tick.connect(_on_ui_ticker)
		_ui_ticker_bound = true
		set_process(false)
	elif (not on or not visible) and _ui_ticker_bound:
		if ticker.tick.is_connected(_on_ui_ticker):
			ticker.tick.disconnect(_on_ui_ticker)
		_ui_ticker_bound = false


func _on_ui_ticker(_delta: float) -> void:
	if not visible or _frame_graph == null:
		return
	var main := PanelTheme.main_scene(self)
	if main == null or not main.has_method("get_frame_history_ordered"):
		return
	var hist: PackedFloat32Array = main.get_frame_history_ordered()
	if hist.is_empty():
		return
	var tail: float = hist[hist.size() - 1]
	if tail > 0.0001 and not is_equal_approx(tail, _last_frame_dt):
		_last_frame_dt = tail
		_graph_hist_sum += tail
		_graph_hist_n += 1
		_graph_hist_worst = maxf(_graph_hist_worst, tail)
		_frame_graph.queue_redraw()
		_graph_label_tick += 1
		if _graph_label_tick % 10 == 0:
			_update_frame_graph_label()


func _refresh_palette_inspector() -> void:
	if _palette_inspector == null:
		return
	var main: Node = PanelTheme.main_scene(self)
	_palette_inspector.refresh_from_main(main)


func _mount_faded_tab(tabs: TabContainer, scroll: ScrollContainer) -> void:
	var host := Control.new()
	host.name = scroll.name
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.name = "Body"
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(scroll)
	PanelTheme.attach_list_fades(host)
	tabs.add_child(host)


func _build_ui() -> void:
	custom_minimum_size = Vector2(PanelTheme.PANEL_MIN_W, 0)
	PanelTheme.apply_panel_chrome(self)

	# Outer layout: title + rule at top, scrolling section list in the middle,
	# pinned Close / Apply footer at the bottom.
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)

	outer.add_child(PanelTheme.make_panel_header("Rendering", func(): PanelTheme.transition_panel(self, false), "R"))
	outer.add_child(PanelTheme.make_subtitle(
		"Pick a fidelity tier, then tune the look. Apply rebuilds the render viewport."))
	var search := LineEdit.new()
	search.name = "SettingsSearch"
	search.placeholder_text = tr("Search CRT, dither, palette…")
	search.clear_button_enabled = true
	search.text_changed.connect(_apply_settings_search)
	outer.add_child(search)
	outer.add_child(PanelTheme.make_rule())

	# The fidelity hero used to sit here, directly on `outer`, ABOVE the tabs
	# and outside any scroll container. It is ~600 px of buttons, frame graph
	# and sliders, so on a normal panel height it ate everything and left the
	# tab bodies a ~90 px slot — the Color theme tab was effectively
	# unreachable, since a ScrollContainer that short cannot be scrolled to
	# content you cannot see. It is a tab of its own now: three equal-height
	# scrolling tabs under a pinned title, each with the full panel body.
	_render_tabs = TabContainer.new()
	_render_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_render_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Floor so the footer + title can never squeeze the bodies flat again.
	_render_tabs.custom_minimum_size = Vector2(0, 240)
	outer.add_child(_render_tabs)
	var tabs: TabContainer = _render_tabs

	var look_scroll := ScrollContainer.new()
	look_scroll.name = "Look"
	look_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	look_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mount_faded_tab(tabs, look_scroll)
	var vbox_look := VBoxContainer.new()
	vbox_look.add_theme_constant_override("separation", 8)
	vbox_look.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look_scroll.add_child(vbox_look)

	var fidelity_scroll := ScrollContainer.new()
	fidelity_scroll.name = "Fidelity"
	fidelity_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fidelity_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fidelity_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mount_faded_tab(tabs, fidelity_scroll)

	var vbox_fidelity := VBoxContainer.new()
	vbox_fidelity.add_theme_constant_override("separation", 8)
	vbox_fidelity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fidelity_scroll.add_child(vbox_fidelity)

	var render_scroll := ScrollContainer.new()
	render_scroll.name = "Post-process"
	render_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	render_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	render_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mount_faded_tab(tabs, render_scroll)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	render_scroll.add_child(vbox)

	var color_scroll := ScrollContainer.new()
	color_scroll.name = "Color theme"
	color_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	color_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mount_faded_tab(tabs, color_scroll)

	var vbox_color := VBoxContainer.new()
	vbox_color.add_theme_constant_override("separation", 8)
	vbox_color.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_scroll.add_child(vbox_color)

	_build_look_tab(vbox_look)
	_build_quality_hero(vbox_fidelity)
	_build_rendering_tab(vbox)
	_build_color_tab(vbox_color)
	_search_roots = [vbox_look, vbox_fidelity, vbox, vbox_color]
	# Look is the first tab. Opening still lands on Fidelity, the one-tap tiers.
	tabs.current_tab = 1
	_sync_pixel_only_controls()

	# Footer buttons — attached to `outer` (NOT tab bodies) so Close + Save +
	# Apply stay pinned at the bottom of the panel below the scroll area.
	#
	# Three buttons:
	#   Close  — dismiss the panel, no persistence step (changes already
	#            apply live but won't survive next launch).
	#   Save   — persist current TankConfig render fields to disk WITHOUT
	#            reloading the scene. Use this when you've found a dither
	#            / pixel-art combo you like and want it to stick across
	#            sessions while keeping your tank state intact.
	#   Apply  — save + rebuild the render viewport (resolution / MSAA / fog).
	_save_status = Label.new()
	_save_status.add_theme_font_size_override("font_size", 10)
	_save_status.add_theme_color_override("font_color", Color8(150, 230, 150))
	_save_status.text = ""
	outer.add_child(_save_status)
	var save_btn := PanelTheme.make_secondary_button("Save (no reload)")
	save_btn.pressed.connect(_on_save_only)
	var apply := PanelTheme.make_primary_button("Apply")
	apply.pressed.connect(_on_apply)
	# Actions only (primary rightmost) — Close is the header ×.
	outer.add_child(PanelTheme.make_panel_footer(Callable(), apply, [save_btn]))
	PanelTheme.arm_explore_sections(outer)
	PanelTheme.fit_panel_content(outer)


func _build_look_tab(parent: VBoxContainer) -> void:
	parent.add_child(PanelTheme.make_section("Look"))
	var look_hint := PanelTheme.make_description()
	look_hint.text = tr("Pixel is the default. Watercolor paints the tank as pigment on paper.")
	parent.add_child(look_hint)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	parent.add_child(row)
	for id in _RenderLook.LOOKS.keys():
		var e: Dictionary = _RenderLook.LOOKS[id]
		var btn := PanelTheme.make_secondary_button(tr(String(e.get("label", id))))
		btn.tooltip_text = tr(String(e.get("description", "")))
		btn.pressed.connect(_on_look_selected.bind(String(id)))
		row.add_child(btn)
	var dice := preload("res://scripts/dice_button.gd").new()
	dice.tooltip_text = tr("Pick a look")
	dice.pressed.connect(func() -> void:
		dice.call("roll_face")
		_roll_surprise_look())
	row.add_child(dice)
	var reset := PanelTheme.make_ghost_button("Reset look")
	reset.pressed.connect(_reset_look_params)
	parent.add_child(reset)
	_look_params_box = VBoxContainer.new()
	_look_params_box.add_theme_constant_override("separation", 6)
	parent.add_child(_look_params_box)
	_rebuild_look_params()


func _crt_mode_blurb(mode: int) -> String:
	if mode == 1:
		return "Vertical RGB stripes, like an aperture grille."
	if mode == 2:
		return "Staggered shadow-mask dots."
	if mode == 3:
		return "RGB stripes on the glass, bright enough to keep the picture."
	if mode == 4:
		return "A staggered slot mask on the glass."
	return "Horizontal scanlines. Darkens every other row."


func _on_crt_mode_selected(idx: int) -> void:
	TankConfig.crt_mode = float(idx)
	if _crt_mode_desc != null:
		_crt_mode_desc.text = _crt_mode_blurb(idx)
	var main := PanelTheme.main_scene(self)
	if main != null and main.has_method("apply_render_config"):
		main.apply_render_config()


func _add_region_pattern(parent: Node, label: String, key: String) -> void:
	var box := PanelTheme.add_dropdown_row(parent, label)
	box.add_item("Same as the picture")
	for pattern_name in ["Bayer mix", "Bayer 2x2", "Bayer coarse", "Clustered", "Lines", "Hatch", "Checker", "Halftone", "Stipple"]:
		box.add_item(pattern_name)
	box.selected = int(TankConfig.get(key)) + 1
	box.item_selected.connect(func(idx: int) -> void:
		TankConfig.set(key, idx - 1)
		_commit_render_to_main())
	_region_pattern_options[key] = box


func _paint_dither_chip(pattern: int) -> void:
	var chip := find_child("DitherChip", true, false) as TextureRect
	if chip == null:
		return
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var v: float = 0.5
			if pattern == 1:
				v = float((x % 2) + (y % 2) * 2) / 4.0
			elif pattern == 3:
				v = clampf(Vector2(float(x % 4) - 1.5, float(y % 4) - 1.5).length() / 2.0, 0.0, 1.0)
			elif pattern == 4:
				v = float(y % 4) / 4.0
			elif pattern == 5:
				v = float((x + y) % 5) / 5.0
			elif pattern == 6:
				v = 0.15 if (x + y) % 2 == 0 else 0.85
			else:
				v = float(((x >> 1) + (y >> 1)) % 4) / 4.0
			img.set_pixel(x, y, Color(v, v, v))
	chip.texture = ImageTexture.create_from_image(img)


func _on_look_preset(look_id: String, preset_id: String) -> void:
	_RenderLook.apply_preset(TankConfig, look_id, preset_id)
	_rebuild_look_params()


func _roll_surprise_look() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var prev_id: String = _RenderLook.resolve_id(String(TankConfig.render_look))
	var pick: Dictionary = _RenderLook.random_choice(rng)
	for _try in 3:
		if String(pick.get("look", "pixel")) != prev_id:
			break
		pick = _RenderLook.random_choice(rng)
	var id: String = String(pick.get("look", "pixel"))
	_RenderLook.apply(TankConfig, id)
	var preset: String = String(pick.get("preset", ""))
	if preset != "":
		_RenderLook.apply_preset(TankConfig, id, preset)
	_RenderLook.apply_paired_stock(TankConfig, id)
	_rebuild_look_params()
	_pull_from_config()
	_sync_pixel_only_controls()
	_commit_render_to_main()


func _on_look_selected(id: String) -> void:
	_RenderLook.apply(TankConfig, id)
	_RenderLook.apply_paired_stock(TankConfig, id)
	_rebuild_look_params()
	_pull_from_config()
	_sync_pixel_only_controls()


func _reset_look_params() -> void:
	var id := _RenderLook.resolve_id(String(TankConfig.render_look))
	var all: Dictionary = {}
	var existing: Variant = TankConfig.get("render_look_params")
	if existing is Dictionary:
		all = (existing as Dictionary).duplicate(true)
	all.erase(id)
	TankConfig.set("render_look_params", all)
	_rebuild_look_params()
	var main := PanelTheme.main_scene(self)
	if main != null and main.has_method("apply_render_config"):
		main.apply_render_config()


func _sync_pixel_only_controls() -> void:
	var pixel := _RenderLook.resolve_id(String(TankConfig.render_look)) == "pixel"
	var glass_ok := _RenderLook.allows_finish(String(TankConfig.render_look), "crt")
	var controls: Array = [_dither, _bank_lock_check, _palette_lock, _integer_upscale_check, _pixel_purity_check, _crt, _crt_mode_option]
	for node in controls:
		var item := node as Control
		if item == null:
			continue
		if item is BaseButton:
			(item as BaseButton).disabled = not pixel
		elif item is Range:
			(item as Range).editable = pixel
		elif item is OptionButton:
			(item as OptionButton).disabled = not pixel
		item.tooltip_text = "" if pixel else "Pixel look only"
	if _glass_mode_option != null:
		_glass_mode_option.disabled = not glass_ok
		_glass_mode_option.tooltip_text = "" if glass_ok \
			else tr("Display glass is suppressed on painterly looks")
	_sync_upscale_controls(pixel)
	_sync_duotone_colorblind_controls()


func _sync_upscale_controls(pixel: bool = true) -> void:
	if _sharp_upscale_check == null:
		return
	var int_on := bool(TankConfig.integer_upscale)
	_sharp_upscale_check.disabled = not pixel or not int_on
	if not pixel:
		_sharp_upscale_check.tooltip_text = tr("Pixel look only")
	elif not int_on:
		_sharp_upscale_check.tooltip_text = tr(
			"Needs Integer upscale on (and at least 2× window scale)")
	else:
		_sharp_upscale_check.tooltip_text = tr(
			"Nearest inside each pixel, blended only at the pixel edge")


func _sync_duotone_colorblind_controls() -> void:
	var duo_on := String(TankConfig.duotone_mode) != "none" \
		and String(TankConfig.duotone_mode) != ""
	var cb_idx := AestheticsRuntime.colorblind_option_index(TankConfig.colorblind_palette)
	var cb_on := cb_idx != 0
	# Keep both pickers usable so either side can clear the conflict; warn when
	# they would silently fight (duotone replaces the palette colorblind remaps).
	if _colorblind_option != null:
		_colorblind_option.tooltip_text = tr(
			"Duotone replaces the palette — colorblind remap will not show") \
			if duo_on else ""
	if _duotone_option != null:
		_duotone_option.tooltip_text = tr(
			"Colorblind remap is on — duotone will replace it if you pick a ramp") \
			if cb_on else ""
	if _duotone_colorblind_hint != null:
		if duo_on and cb_on:
			_duotone_colorblind_hint.text = tr(
				"Both are on — duotone replaces the palette, so colorblind remap is idle.")
			_duotone_colorblind_hint.visible = true
		elif duo_on:
			_duotone_colorblind_hint.text = tr(
				"Duotone is active — colorblind remap has nothing to remap.")
			_duotone_colorblind_hint.visible = true
		else:
			_duotone_colorblind_hint.visible = false


func _rebuild_look_params() -> void:
	if _look_params_box == null:
		return
	while _look_params_box.get_child_count() > 0:
		var child := _look_params_box.get_child(0)
		_look_params_box.remove_child(child)
		child.free()
	var id := _RenderLook.resolve_id(String(TankConfig.render_look))
	var presets: Variant = _RenderLook.entry(id).get("presets", {})
	if presets is Dictionary and not (presets as Dictionary).is_empty():
		var preset_row := HFlowContainer.new()
		preset_row.add_theme_constant_override("h_separation", 8)
		_look_params_box.add_child(preset_row)
		for preset_id in (presets as Dictionary).keys():
			var spec: Dictionary = (presets as Dictionary)[preset_id]
			var preset_btn := PanelTheme.make_secondary_button(String(spec.get("label", preset_id)))
			preset_btn.pressed.connect(_on_look_preset.bind(id, String(preset_id)))
			preset_row.add_child(preset_btn)
	if id == "pixel":
		var style_row := HFlowContainer.new()
		style_row.add_theme_constant_override("h_separation", 8)
		style_row.add_theme_constant_override("v_separation", 8)
		_look_params_box.add_child(style_row)
		for style_id in _RenderLook.PIXEL_STYLES.keys():
			var style: Dictionary = _RenderLook.PIXEL_STYLES[style_id]
			var style_btn := PanelTheme.make_secondary_button(tr(String(style.get("label", style_id))))
			style_btn.pressed.connect(_on_pixel_style.bind(String(style_id)))
			style_row.add_child(style_btn)
		_add_pixel_knob("Vibrance", "quantize_vibrance", 0.0, 1.5, 0.05)
		_add_pixel_knob("Hue keeping", "quantize_chroma_weight", 0.0, 12.0, 0.5)
		_add_pixel_knob("Bank strictness", "bank_soft_penalty", 0.0, 0.2, 0.005)
		_add_pixel_knob("Keep water at dusk", "tint_water_keep", 0.0, 1.0, 0.05)
		_add_pixel_knob("Outline bias", "outline_subject_bias", 0.0, 1.0, 0.02)
		_add_pixel_knob("Substrate dither", "dither_substrate_coarse", 0.0, 1.0, 0.05)
		_add_pixel_knob("Dither size", "dither_cell_user", 1.0, 3.0, 1.0)
		_add_pixel_knob("Room dither", "room_dither_scale", 0.0, 1.0, 0.05)
		_add_pixel_knob("Pixel aspect", "pixel_aspect", 1.0, 1.2, 0.1)
		_add_pixel_knob("Outline colour", "outline_color_mode", 0.0, 2.0, 1.0)
		_add_pixel_knob("Light-facing line", "outline_selout", 0.0, 1.0, 0.05)
		_add_pixel_knob("Outside line only", "outline_exterior", 0.0, 1.0, 1.0)
		_add_pixel_knob("Haze line", "outline_haze", 0.0, 1.0, 0.05)
		_add_pixel_knob("Night glow line", "glow_outline", 0.0, 1.0, 1.0)
		_add_pixel_knob("Depth bands", "depth_fog_bands", 0.0, 1.0, 0.05)
		_add_pixel_knob("Band count", "depth_fog_band_count", 0.0, 6.0, 1.0)
		_add_pixel_knob("Ray bands", "beam_posterize", 0.0, 1.0, 0.02)
		_add_pixel_knob("Pixel caustics", "caustic_pixel", 0.0, 1.0, 1.0)
		_add_pixel_knob("Sparkle pixels", "sparkle_pixels", 0.0, 1.0, 1.0)
		_add_pixel_knob("Animate dither", "dither_animate", 0.0, 1.0, 1.0)
		_add_pixel_knob("Pixel frames", "pixel_anim_fps", 0.0, 15.0, 1.0)
		_add_pixel_knob("Stepped caustics", "caustic_step", 0.0, 1.0, 1.0)
		_add_pixel_knob("Plant outline", "plant_outline_strength", 0.0, 1.0, 0.05)
		_add_pixel_knob("Stone outline", "hardscape_outline_strength", 0.0, 1.0, 0.05)
		_add_pixel_knob("Outline thickness", "outline_px", 1.0, 2.0, 1.0)
		_add_pixel_knob("Sticker shadow", "outline_drop", 0.0, 1.0, 0.05)
		_add_pixel_knob("Outline debug", "outline_debug", 0.0, 1.0, 1.0)
		_add_pixel_knob("Night strength", "night_palette_scale", 0.0, 1.5, 0.05)
		_add_pixel_knob("Letterbox vignette", "vignette_letterbox", 0.0, 1.0, 1.0)
		_add_pixel_knob("Grain size", "film_grain_size", 1.0, 2.0, 1.0)
		_add_pixel_knob("Shadow dither", "dither_shadows_only", 0.0, 1.0, 1.0)
	for spec_v in _RenderLook.params_of(id):
		if not spec_v is Dictionary:
			continue
		var spec: Dictionary = spec_v
		var key := String(spec.get("key", ""))
		if key.is_empty():
			continue
		var value_label := Label.new()
		var current := _RenderLook.param_value(TankConfig, id, key)
		value_label.text = "%.2f" % current
		var slider := PanelTheme.add_slider_row(_look_params_box, String(spec.get("label", key)),
			float(spec.get("min", 0.0)), float(spec.get("max", 1.0)),
			float(spec.get("step", 0.01)), value_label)
		slider.value = current
		slider.value_changed.connect(_on_look_param.bind(key, value_label))


func _add_pixel_knob(label_text: String, key: String, lo: float, hi: float, step: float) -> void:
	var value_label := Label.new()
	var current := float(TankConfig.get(key))
	value_label.text = "%.2f" % current
	var slider := PanelTheme.add_slider_row(_look_params_box, tr(label_text), lo, hi, step, value_label)
	slider.value = current
	if int(TankConfig.shader_perf_tier) == 2:
		slider.editable = false
		slider.tooltip_text = tr("The potato tier uses a smaller shader.")
	slider.value_changed.connect(_on_pixel_knob.bind(key, value_label))


func _on_pixel_style(style_id: String) -> void:
	_RenderLook.apply_pixel_style(TankConfig, style_id)
	_rebuild_look_params()
	_pull_from_config()
	_commit_render_to_main()


func _on_pixel_knob(v: float, key: String, value_label: Label) -> void:
	value_label.text = "%.2f" % v
	TankConfig.set(key, v)
	var main := PanelTheme.main_scene(self)
	if main != null and main.has_method("apply_render_config"):
		main.apply_render_config()


func _on_look_param(v: float, key: String, value_label: Label) -> void:
	value_label.text = "%.2f" % v
	var main := PanelTheme.main_scene(self)
	if main != null and main.has_method("push_look_uniform"):
		main.call("push_look_uniform", key, v)


func _build_quality_hero(parent: VBoxContainer) -> void:
	_add_section(parent, "Fidelity")
	var hero_hint := PanelTheme.make_description()
	hero_hint.text = tr("One tap sets render resolution + MSAA. Use Apply to rebuild the viewport. On Mac, MSAA stays Off (Metal stability).")
	parent.add_child(hero_hint)

	var fidelity_row := HFlowContainer.new()
	fidelity_row.add_theme_constant_override("h_separation", 6)
	fidelity_row.add_theme_constant_override("v_separation", 6)
	parent.add_child(fidelity_row)
	_fidelity_buttons.clear()
	for preset in FIDELITY_PRESETS:
		var btn := PanelTheme.make_secondary_button(String(preset["label"]))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.tooltip_text = String(preset["tip"])
		var p: Dictionary = preset
		btn.pressed.connect(func(): _apply_fidelity_preset(p))
		PanelTheme.style_hud_toggle_button(btn, false)
		fidelity_row.add_child(btn)
		_fidelity_buttons.append(btn)

	_fidelity_summary = PanelTheme.make_description()
	parent.add_child(_fidelity_summary)

	_adaptive_block = VBoxContainer.new()
	_adaptive_block.add_theme_constant_override("separation", 6)
	parent.add_child(_adaptive_block)

	_adaptive_check = CheckBox.new()
	_adaptive_check.text = tr("Auto-adjust fidelity to hit target FPS")
	_adaptive_check.button_pressed = false
	_adaptive_check.tooltip_text = tr("Steps resolution down when the GPU can't keep up, back up when there's headroom.")
	_adaptive_check.toggled.connect(func(v):
		TankConfig.adaptive_quality = v
		_sync_adaptive_controls())
	_adaptive_block.add_child(_adaptive_check)

	_frame_graph_label = Label.new()
	_frame_graph_label.text = "—"
	PanelTheme.as_mono(_frame_graph_label, PanelTheme.SIZE_CAPTION)
	_adaptive_block.add_child(_frame_graph_label)
	var spark_hint := PanelTheme.make_description()
	spark_hint.text = tr("Green line = target frame budget; spikes above = hitch frames.")
	_adaptive_block.add_child(spark_hint)

	_frame_graph = Control.new()
	_frame_graph.custom_minimum_size = Vector2(0, 48)
	_frame_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame_graph.draw.connect(_draw_frame_graph)
	_adaptive_block.add_child(_frame_graph)

	_adaptive_target_label = Label.new()
	_adaptive_target = PanelTheme.add_slider_row(
		_adaptive_block, "Target FPS", 30.0, 120.0, 5.0, _adaptive_target_label)
	_adaptive_target.value_changed.connect(func(v):
		TankConfig.adaptive_quality_target_fps = int(v)
		_adaptive_target_label.text = "%d" % int(v))

	_add_section(parent, "Exact resolution")
	_res_option = OptionButton.new()
	_res_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_option.custom_minimum_size = Vector2(0, 30)
	for r in RESOLUTIONS:
		_res_option.add_item(String(r["label"]))
	_res_option.item_selected.connect(func(idx): _on_resolution(idx))
	parent.add_child(_res_option)
	var res_hint := PanelTheme.make_description()
	res_hint.text = tr("Fine-tune between tiers — overrides the fidelity buttons above.")
	parent.add_child(res_hint)

	_msaa_option = PanelTheme.add_dropdown_row(parent, "MSAA")
	for label in MSAA_LABELS:
		_msaa_option.add_item(label)
	_msaa_option.item_selected.connect(func(idx):
		TankConfig.msaa = 0 if OS.get_name() == "macOS" else idx
		if OS.get_name() == "macOS":
			_msaa_option.select(0)
		_fidelity_sticky_key = ""
		_sync_fidelity_buttons()
		_update_fidelity_summary()
		_commit_render_to_main())
	_fxaa_label = Label.new()
	_fxaa = PanelTheme.add_slider_row(parent, "Display FXAA", 0.0, 1.0, 0.05, _fxaa_label)
	_fxaa.value_changed.connect(func(v):
		TankConfig.display_fxaa = v
		_fxaa_label.text = "%.2f" % v
		_push_live_quantize_param("fxaa_strength", v))
	_deband_label = Label.new()
	_deband = PanelTheme.add_slider_row(parent, "Deband", 0.0, 1.0, 0.05, _deband_label)
	_deband.value_changed.connect(func(v):
		TankConfig.display_deband = v
		_deband_label.text = "%.2f" % v
		_push_live_quantize_param("deband_strength", v))
	var aa_hint := PanelTheme.make_description()
	aa_hint.text = tr("FXAA/deband soften edges without Metal MSAA. Mac Safe turns both on.")
	parent.add_child(aa_hint)
	_creature_outline_label = Label.new()
	_creature_outline = PanelTheme.add_slider_row(
		parent, "Creature outline", 0.0, 1.0, 0.02, _creature_outline_label)
	_creature_outline.value_changed.connect(func(v):
		TankConfig.creature_outline_strength = v
		_creature_outline_label.text = "%.2f" % v
		_push_live_quantize_param("creature_outline_strength", v))


func _build_rendering_tab(vbox: VBoxContainer) -> void:
	var palette_body := _make_fold_section(vbox, "Palette & quantize", true)
	_palette_check = CheckBox.new()
	_palette_check.text = tr("Enable palette quantization")
	_palette_check.toggled.connect(func(v):
		TankConfig.palette_enabled = v
		_commit_render_to_main())
	palette_body.add_child(_palette_check)
	_tag_search(_palette_check, "palette")
	_palette_size_option = OptionButton.new()
	_palette_size_option.add_item("Full palette", 0)
	_palette_size_option.add_item("48 colours", 48)
	_palette_size_option.add_item("32 colours", 32)
	_palette_size_option.add_item("16 colours", 16)
	_palette_size_option.add_item("8 colours", 8)
	_select_option_by_id(_palette_size_option, TankConfig.palette_limit)
	_palette_size_option.item_selected.connect(func(idx: int) -> void:
		TankConfig.palette_limit = _palette_size_option.get_item_id(idx)
		_commit_render_to_main())
	palette_body.add_child(_palette_size_option)
	_tag_search(_palette_size_option, "palette")
	_dither_label = Label.new()
	_dither = PanelTheme.add_slider_row(palette_body, "Dither strength", 0.0, 1.0, 0.05, _dither_label)
	_tag_search(palette_body.get_child(palette_body.get_child_count() - 1), "dither")
	_dither.value_changed.connect(func(v): _on_dither(v))
	var soft_label := Label.new()
	var soft := PanelTheme.add_slider_row(
		palette_body, tr("Highlight softness"), 0.0, 1.0, 0.05, soft_label)
	soft.value = TankConfig.highlight_rolloff
	soft_label.text = "%.2f" % TankConfig.highlight_rolloff
	soft.value_changed.connect(func(v: float) -> void:
		TankConfig.highlight_rolloff = v
		soft_label.text = "%.2f" % v
		_push_live_quantize_param("highlight_rolloff", v))
	_dither_pattern_option = PanelTheme.add_dropdown_row(palette_body, "Dither pattern")
	for pattern_name in ["Bayer mix", "Bayer 2x2", "Bayer coarse", "Clustered", "Lines", "Hatch", "Checker", "Halftone", "Stipple"]:
		_dither_pattern_option.add_item(pattern_name)
	_dither_pattern_option.selected = int(TankConfig.dither_pattern)
	_dither_pattern_option.item_selected.connect(func(idx: int):
		TankConfig.dither_pattern = idx
		_paint_dither_chip(idx)
		_commit_render_to_main())
	_tag_search(palette_body.get_child(palette_body.get_child_count() - 1), "dither")
	var chip := TextureRect.new()
	chip.name = "DitherChip"
	chip.custom_minimum_size = Vector2(16, 16)
	chip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	palette_body.add_child(chip)
	_paint_dither_chip(int(TankConfig.dither_pattern))
	_add_region_pattern(palette_body, "Water dither", "dither_pattern_water")
	_add_region_pattern(palette_body, "Bed dither", "dither_pattern_substrate")
	_add_region_pattern(palette_body, "Room dither", "dither_pattern_room")
	_water_cycle_check = CheckBox.new()
	_water_cycle_check.text = tr("Cycle water colours")
	_water_cycle_check.tooltip_text = tr("Rotate three water colours every 0.4 s. Still when motion is reduced.")
	_water_cycle_check.button_pressed = TankConfig.water_palette_cycle
	_water_cycle_check.toggled.connect(func(on: bool) -> void:
		TankConfig.water_palette_cycle = on
		_commit_render_to_main())
	palette_body.add_child(_water_cycle_check)
	_cool_shadows_check = CheckBox.new()
	_cool_shadows_check.text = tr("Cool shadows")
	_cool_shadows_check.tooltip_text = tr("Shift the darkest two steps of each ramp 15° toward blue")
	_cool_shadows_check.button_pressed = TankConfig.cool_shadows
	_cool_shadows_check.toggled.connect(func(on: bool) -> void:
		TankConfig.cool_shadows = on
		_commit_render_to_main())
	palette_body.add_child(_cool_shadows_check)
	var angle_label := Label.new()
	var angle := PanelTheme.add_slider_row(palette_body, "Dither angle", 0.0, 180.0, 5.0, angle_label)
	angle.value = TankConfig.dither_angle
	angle_label.text = "%d°" % int(TankConfig.dither_angle)
	angle.value_changed.connect(func(v: float) -> void:
		TankConfig.dither_angle = v
		angle_label.text = "%d°" % int(v)
		_push_live_quantize_param("dither_angle", v))
	_dither_flow_check = CheckBox.new()
	_dither_flow_check.text = tr("Dither follows the current")
	_dither_flow_check.button_pressed = TankConfig.dither_flow > 0.5
	_dither_flow_check.toggled.connect(func(on: bool) -> void:
		TankConfig.dither_flow = 1.0 if on else 0.0
		_commit_render_to_main())
	palette_body.add_child(_dither_flow_check)
	# VISUAL_DIRECTIONS #5 — the final nearest-palette snap. At 1.0 every pixel
	# the game emits is a palette entry; below that the post chain's outline,
	# grain and FXAA are allowed to drift off it, which is what a reproducible
	# capture measured as 15,535 colours out of a 48-entry palette.
	_palette_lock_label = Label.new()
	_palette_lock = PanelTheme.add_slider_row(
		palette_body, "Palette lock", 0.0, 1.0, 0.05, _palette_lock_label)
	_palette_lock.tooltip_text = \
		"Re-snap the finished frame onto the palette. 1 = strict 48 colours."
	_palette_lock.value_changed.connect(func(v: float):
		TankConfig.palette_lock = v
		_palette_lock_label.text = "%.2f" % v
		_push_live_quantize_param("palette_lock", v))
	# VISUAL_DIRECTIONS #1 — how hard the tank's own fixture shapes a lit room.
	# 0 is the pre-2026-09-13 behaviour where the cone multiplied by one and
	# nothing in the tank responded to the lamp.
	_light_shaping_label = Label.new()
	_light_shaping = PanelTheme.add_slider_row(
		palette_body, "Light shaping", 0.0, 1.0, 0.05, _light_shaping_label)
	_light_shaping.tooltip_text = \
		"How much the fixture's cone shapes the tank. 0 = flat, unlit look."
	_light_shaping.value_changed.connect(func(v: float):
		TankConfig.light_shaping = v
		_light_shaping_label.text = "%.2f" % v
		var main_n: Node = PanelTheme.main_scene(self)
		if main_n != null and main_n.has_method("apply_render_config"):
			main_n.apply_render_config())
	# Water column: how hard the tank's water eats light on its way to the eye.
	# Red goes first, so raising this pushes depth toward blue-green and gives
	# the tank atmospheric perspective. 0 renders the contents as if in air.
	_water_extinction_label = Label.new()
	_water_extinction = PanelTheme.add_slider_row(
		palette_body, "Water depth colour", 0.0, 1.5, 0.05, _water_extinction_label)
	_water_extinction.tooltip_text = \
		"How much the water absorbs light. Higher = deeper, bluer distance."
	_water_extinction.value_changed.connect(func(v: float):
		TankConfig.water_extinction = v
		_water_extinction_label.text = "%.2f" % v)
	_region_aware_check = CheckBox.new()
	_region_aware_check.text = tr("Region-aware dither (recommended)")
	_region_aware_check.toggled.connect(func(v): TankConfig.dither_region_aware = v)
	palette_body.add_child(_region_aware_check)
	_dither_world_check = CheckBox.new()
	_dither_world_check.text = tr("World-space dither lock (less shimmer on pan)")
	_dither_world_check.toggled.connect(func(v):
		TankConfig.dither_world_lock = v
		_push_live_quantize())
	palette_body.add_child(_dither_world_check)
	_blue_noise_label = Label.new()
	_blue_noise = PanelTheme.add_slider_row(palette_body, "Blue-noise blend", 0.0, 1.0, 0.05, _blue_noise_label)
	_blue_noise.value_changed.connect(func(v):
		TankConfig.blue_noise_amount = v
		_blue_noise_label.text = "%.2f" % v
		_push_live_quantize())
	_bank_lock_check = CheckBox.new()
	_bank_lock_check.text = tr("Palette bank lock (8-bit feel)")
	_bank_lock_check.toggled.connect(func(v): TankConfig.palette_bank_lock = v)
	palette_body.add_child(_bank_lock_check)
	var rad_desc := PanelTheme.make_description()
	rad_desc.text = tr("Smart dither: heavier on muted water/fog, lighter on saturated fauna.")
	palette_body.add_child(rad_desc)
	var bl_desc := PanelTheme.make_description()
	bl_desc.text = tr("Bank lock restricts each pixel to a local palette slice for a truer 8-bit look.")
	palette_body.add_child(bl_desc)
	_palette_inspector = PaletteInspector.new()
	palette_body.add_child(_palette_inspector)

	var capture_body := _make_fold_section(vbox, "Capture & photo", false)
	_photo_mode_check = CheckBox.new()
	_photo_mode_check.text = tr("Photo mode grade on screenshots")
	_photo_mode_check.tooltip_text = tr("Boosts bloom, vignette, and glow while saving a capture.")
	_photo_mode_check.toggled.connect(func(v): TankConfig.photo_mode_enhanced = v)
	capture_body.add_child(_photo_mode_check)
	var photo_desc := PanelTheme.make_description()
	photo_desc.text = tr("F12 saves a clean capture; H hides chrome first. Shift+F12 runs the signature poster preset.")
	capture_body.add_child(photo_desc)
	_signature_shot_btn = PanelTheme.make_secondary_button("Signature shot (Shift+F12)")
	_signature_shot_btn.pressed.connect(func():
		var main: Node = PanelTheme.main_scene(self)
		if main != null and main.has_method("_take_signature_shot"):
			main.call("_take_signature_shot"))
	capture_body.add_child(_signature_shot_btn)

	var polish_body := _make_fold_section(vbox, "Pixel-art polish", false)
	_outline_label = Label.new()
	_outline = PanelTheme.add_slider_row(polish_body, "Outline strength", 0.0, 1.0, 0.05, _outline_label)
	_outline.value_changed.connect(func(v):
		TankConfig.outline_strength = v
		_outline_label.text = "%.2f" % v)
	_crt_label = Label.new()
	_crt = PanelTheme.add_slider_row(polish_body, "CRT scanlines", 0.0, 1.0, 0.05, _crt_label)
	_tag_search(polish_body.get_child(polish_body.get_child_count() - 1), "crt")
	_crt.value_changed.connect(func(v):
		TankConfig.crt_strength = v
		_crt_label.text = "%.2f" % v)
	_crt_mode_option = OptionButton.new()
	_crt_mode_option.add_item("Scanlines", 0)
	_crt_mode_option.add_item("Aperture grille", 1)
	_crt_mode_option.add_item("Shadow mask", 2)
	_crt_mode_option.add_item("RGB grille", 3)
	_crt_mode_option.add_item("Slot mask", 4)
	_crt_mode_option.item_selected.connect(_on_crt_mode_selected)
	polish_body.add_child(_crt_mode_option)
	_tag_search(_crt_mode_option, "crt")
	_crt_mode_desc = PanelTheme.make_description()
	_crt_mode_desc.text = _crt_mode_blurb(0)
	polish_body.add_child(_crt_mode_desc)
	var curve_label := Label.new()
	var curve := PanelTheme.add_slider_row(polish_body, "Screen curve", 0.0, 1.0, 0.05, curve_label)
	curve.value = TankConfig.crt_curve
	curve_label.text = "%.2f" % TankConfig.crt_curve
	curve.value_changed.connect(func(v: float) -> void:
		TankConfig.crt_curve = v
		curve_label.text = "%.2f" % v
		_commit_render_to_main())
	var phosphor_label := Label.new()
	var phosphor := PanelTheme.add_slider_row(polish_body, "Phosphor bloom", 0.0, 1.0, 0.05, phosphor_label)
	phosphor.value = TankConfig.phosphor_bloom
	phosphor_label.text = "%.2f" % TankConfig.phosphor_bloom
	phosphor.value_changed.connect(func(v: float) -> void:
		TankConfig.phosphor_bloom = v
		phosphor_label.text = "%.2f" % v
		_commit_render_to_main())
	var bezel_label := Label.new()
	var bezel := PanelTheme.add_slider_row(polish_body, "Bezel", 0.0, 1.0, 0.05, bezel_label)
	bezel.value = TankConfig.display_bezel
	bezel_label.text = "%.2f" % TankConfig.display_bezel
	bezel.value_changed.connect(func(v: float) -> void:
		TankConfig.display_bezel = v
		bezel_label.text = "%.2f" % v
		_commit_render_to_main())
	_glass_mode_option = OptionButton.new()
	_glass_mode_option.add_item("Glass clear", 0)
	_glass_mode_option.add_item("LCD grid", 1)
	_glass_mode_option.add_item("E-ink", 2)
	_glass_mode_option.selected = int(TankConfig.display_mode)
	_glass_mode_option.item_selected.connect(func(idx: int) -> void:
		TankConfig.display_mode = float(idx)
		_commit_render_to_main())
	polish_body.add_child(_glass_mode_option)
	_integer_upscale_check = CheckBox.new()
	_integer_upscale_check.text = tr("Integer upscale (eliminate sub-pixel shimmer)")
	_integer_upscale_check.toggled.connect(func(v):
		TankConfig.integer_upscale = v
		_sync_upscale_controls(_RenderLook.resolve_id(String(TankConfig.render_look)) == "pixel")
		_commit_render_to_main())
	polish_body.add_child(_integer_upscale_check)
	_sharp_upscale_check = CheckBox.new()
	_sharp_upscale_check.text = tr("Sharp bilinear upscale")
	_sharp_upscale_check.tooltip_text = tr("Nearest inside each pixel, blended only at the pixel edge")
	_sharp_upscale_check.toggled.connect(func(v: bool):
		if v and not TankConfig.integer_upscale:
			TankConfig.integer_upscale = true
			if _integer_upscale_check != null:
				_integer_upscale_check.set_block_signals(true)
				_integer_upscale_check.button_pressed = true
				_integer_upscale_check.set_block_signals(false)
		TankConfig.upscale_mode = "sharp" if v else ""
		_sync_upscale_controls(_RenderLook.resolve_id(String(TankConfig.render_look)) == "pixel")
		_commit_render_to_main())
	polish_body.add_child(_sharp_upscale_check)
	_pixel_snap_check = CheckBox.new()
	_pixel_snap_check.text = tr("Pixel-snap camera")
	_pixel_snap_check.toggled.connect(func(v): TankConfig.pixel_snap_camera = v)
	polish_body.add_child(_pixel_snap_check)
	_pixel_purity_check = CheckBox.new()
	_pixel_purity_check.text = tr("True 8-bit purity (bank-lock + heavy dither)")
	_pixel_purity_check.toggled.connect(func(v):
		TankConfig.pixel_purity = v
		var main: Node = PanelTheme.main_scene(self)
		if main != null and main.has_method("apply_render_config"):
			main.apply_render_config())
	polish_body.add_child(_pixel_purity_check)
	_colorblind_option = OptionButton.new()
	_colorblind_option.add_item("Standard palette", 0)
	_colorblind_option.add_item("Protanopia-friendly", 1)
	_colorblind_option.add_item("Deuteranopia-friendly", 2)
	_colorblind_option.add_item("Tritanopia-friendly", 3)
	_colorblind_option.item_selected.connect(func(idx: int):
		var main: Node = PanelTheme.main_scene(self)
		if idx > 0 and String(TankConfig.duotone_mode) != "none" \
				and String(TankConfig.duotone_mode) != "":
			TankConfig.duotone_mode = "none"
			if _duotone_option != null:
				_duotone_option.set_block_signals(true)
				_duotone_option.select(0)
				_duotone_option.set_block_signals(false)
		AestheticsRuntime.apply_colorblind_palette_index(idx, main, false)
		_notify_settings_colorblind_option()
		_sync_duotone_colorblind_controls())
	polish_body.add_child(_colorblind_option)
	_duotone_colorblind_hint = PanelTheme.make_description()
	_duotone_colorblind_hint.visible = false
	polish_body.add_child(_duotone_colorblind_hint)
	var colorblind_link_desc := PanelTheme.make_description()
	colorblind_link_desc.text = tr("The same control lives under Settings → Accessibility.")
	polish_body.add_child(colorblind_link_desc)
	var access_link := PanelTheme.make_chip_button(tr("Settings → Accessibility"))
	access_link.pressed.connect(_open_accessibility_link)
	polish_body.add_child(access_link)

	var effects_body := _make_fold_section(vbox, "Fauna & tank startup", false)
	_experimental_check = CheckBox.new()
	_experimental_check.text = tr("Amplify fauna sheen (SSS + iridescence)")
	_experimental_check.toggled.connect(func(v): TankConfig.experimental_visuals = v)
	effects_body.add_child(_experimental_check)
	var exp_desc := PanelTheme.make_description()
	exp_desc.text = tr("Rebuilds fauna materials — click Apply after toggling.")
	effects_body.add_child(exp_desc)
	_matured_check = CheckBox.new()
	_matured_check.text = tr("New tanks start established (skip the cycle)")
	_matured_check.toggled.connect(func(v):
		TankConfig.start_matured = v
		TankConfig.cycle_start_mode = "established" if v else "fresh")
	effects_body.add_child(_matured_check)
	var mat_desc := PanelTheme.make_description()
	mat_desc.text = tr("Applies to newly created tanks only — cycled chemistry, biofilm patina, mixed ages.")
	effects_body.add_child(mat_desc)

	var dof_body := _make_fold_section(vbox, "Follow depth-of-field", false)
	_follow_dof_check = CheckBox.new()
	_follow_dof_check.text = tr("Blur background while following a creature")
	_follow_dof_check.toggled.connect(func(v):
		TankConfig.follow_depth_of_field = v
		_sync_follow_dof_controls())
	dof_body.add_child(_follow_dof_check)
	_follow_dof_strength_label = Label.new()
	_follow_dof_strength = PanelTheme.add_slider_row(dof_body, "DOF strength", 0.0, 0.25, 0.005, _follow_dof_strength_label)
	_follow_dof_strength.value_changed.connect(func(v):
		TankConfig.follow_dof_blur_strength = v
		_follow_dof_strength_label.text = "%.3f" % v)
	_follow_dof_focus_label = Label.new()
	_follow_dof_focus = PanelTheme.add_slider_row(dof_body, "Focus margin", 0.2, 4.0, 0.1, _follow_dof_focus_label)
	_follow_dof_focus.value_changed.connect(func(v):
		TankConfig.follow_dof_focus_margin = v
		_follow_dof_focus_label.text = "%.1f" % v)
	_follow_dof_far_soft_label = Label.new()
	_follow_dof_far_soft = PanelTheme.add_slider_row(dof_body, "Far softness", 0.3, 8.0, 0.1, _follow_dof_far_soft_label)
	_follow_dof_far_soft.value_changed.connect(func(v):
		TankConfig.follow_dof_far_softness = v
		_follow_dof_far_soft_label.text = "%.1f" % v)
	_follow_dof_near_soft_label = Label.new()
	_follow_dof_near_soft = PanelTheme.add_slider_row(dof_body, "Near softness", 0.3, 8.0, 0.1, _follow_dof_near_soft_label)
	_follow_dof_near_soft.value_changed.connect(func(v):
		TankConfig.follow_dof_near_softness = v
		_follow_dof_near_soft_label.text = "%.1f" % v)
	_follow_dof_near_check = CheckBox.new()
	_follow_dof_near_check.text = tr("Blur foreground (near DOF)")
	_follow_dof_near_check.toggled.connect(func(v): TankConfig.follow_dof_near_enabled = v)
	dof_body.add_child(_follow_dof_near_check)

	var fog_body := _make_fold_section(vbox, "Volumetric fog", true)
	_fog_density_label = Label.new()
	_fog_density = PanelTheme.add_slider_row(fog_body, "Density", 0.0, 0.08, 0.005, _fog_density_label)
	_fog_density.value_changed.connect(func(v): _on_fog_density(v))
	_fog_anisotropy_label = Label.new()
	_fog_anisotropy = PanelTheme.add_slider_row(fog_body, "Anisotropy", -0.9, 0.9, 0.05, _fog_anisotropy_label)
	_fog_anisotropy.value_changed.connect(func(v): _on_fog_anisotropy(v))
	_fog_ambient_label = Label.new()
	_fog_ambient = PanelTheme.add_slider_row(fog_body, "Ambient inject", 0.0, 0.5, 0.02, _fog_ambient_label)
	_fog_ambient.value_changed.connect(func(v): _on_fog_ambient(v))

	var camera_body := _make_fold_section(vbox, "Camera", true)
	_fov_label = Label.new()
	_fov = PanelTheme.add_slider_row(camera_body, "Field of view", 30.0, 90.0, 1.0, _fov_label)
	_fov.value_changed.connect(func(v): _on_fov(v))


func _tag_search(node: Node, words: String) -> void:
	node.set_meta("search_words", words)


func _apply_settings_search(query: String) -> void:
	var q := query.strip_edges().to_lower()
	for root in _search_roots:
		for child in root.get_children():
			if not child is CanvasItem:
				continue
			if q.is_empty():
				(child as CanvasItem).visible = true
			else:
				(child as CanvasItem).visible = _search_hit(child, q)
		if q.is_empty():
			_restore_fold_bodies(root)
		else:
			_open_matching_folds(root, q)


func _search_hit(node: Node, q: String) -> bool:
	var blob := ""
	if node.has_meta("search_words"):
		blob += String(node.get_meta("search_words"))
	if node is Button:
		blob += " " + (node as Button).text
	elif node is Label:
		blob += " " + (node as Label).text
	if blob.to_lower().contains(q):
		return true
	for child in node.get_children():
		if _search_hit(child, q):
			return true
	return false


func _open_matching_folds(node: Node, q: String) -> void:
	if node is Button and bool(node.get_meta("explore_fold", false)) and node.has_meta("fold_body"):
		var body: CanvasItem = node.get_meta("fold_body") as CanvasItem
		if body != null and _search_hit(body, q):
			body.visible = true
	for child in node.get_children():
		_open_matching_folds(child, q)


func _restore_fold_bodies(node: Node) -> void:
	# ExploreDice carries explore_fold without fold_body; has_meta first
	# (get_meta(..., null) still errors when the key is absent).
	if node is Button and bool(node.get_meta("explore_fold", false)) and node.has_meta("fold_body"):
		var body: CanvasItem = node.get_meta("fold_body") as CanvasItem
		if body != null:
			body.visible = String((node as Button).text).begins_with("▼")
	for child in node.get_children():
		_restore_fold_bodies(child)


func _make_fold_section(parent: VBoxContainer, title: String, start_open: bool) -> VBoxContainer:
	parent.add_child(PanelTheme.make_spacer(4))
	var section_root := VBoxContainer.new()
	section_root.add_theme_constant_override("separation", 6)
	parent.add_child(section_root)
	var header := Button.new()
	header.focus_mode = Control.FOCUS_NONE
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.text = ("%s  %s" % ["▼", title]) if start_open else ("%s  %s" % ["▶", title])
	PanelTheme.as_sans(header, PanelTheme.SIZE_CAPTION, true)
	header.add_theme_color_override("font_color", PanelTheme.SECTION_FG)
	var header_normal := PanelTheme.flat_box()
	header_normal.bg_color = Color(0, 0, 0, 0)
	header_normal.border_color = PanelTheme.BORDER
	header_normal.border_width_bottom = 1
	header_normal.content_margin_left = 8
	header_normal.content_margin_right = 8
	header_normal.content_margin_top = 6
	header_normal.content_margin_bottom = 6
	var header_hover := header_normal.duplicate()
	header_hover.bg_color = PanelTheme.SECTION_HEADER_HOVER_BG
	header.add_theme_stylebox_override("normal", header_normal)
	header.add_theme_stylebox_override("hover", header_hover)
	header.add_theme_stylebox_override("pressed", header_hover)
	header.set_meta("explore_fold", true)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.visible = start_open
	header.set_meta("fold_body", body)
	section_root.add_child(header)
	section_root.add_child(body)
	header.pressed.connect(func():
		body.visible = not body.visible
		header.text = ("%s  %s" % ["▼", title]) if body.visible else ("%s  %s" % ["▶", title]))
	return body


func _apply_fidelity_preset(preset: Dictionary) -> void:
	TankConfig.render_width = int(preset["w"])
	TankConfig.render_height = int(preset["h"])
	TankConfig.msaa = int(preset["msaa"])
	TankConfig.shader_perf_tier = int(preset.get("shader_tier", 0))
	var key: String = String(preset.get("key", ""))
	_fidelity_sticky_key = key
	if key == "potato":
		TankConfig.dither_strength = maxf(TankConfig.dither_strength, 0.88)
		TankConfig.integer_upscale = true
		TankConfig.outline_strength = 0.0
		TankConfig.crt_strength = 0.0
	elif key == "chunky":
		TankConfig.dither_strength = maxf(TankConfig.dither_strength, 0.92)
		TankConfig.integer_upscale = true
		TankConfig.shader_perf_tier = 1
	elif key == "chunky_16":
		TankConfig.dither_strength = 0.4
		TankConfig.outline_strength = 0.5
		TankConfig.palette_limit = 16
		TankConfig.integer_upscale = true
	elif key == "hibit":
		TankConfig.dither_strength = 0.8
		TankConfig.outline_strength = 0.2
		TankConfig.palette_limit = 48
		TankConfig.shader_perf_tier = 0
	elif key in ["sharp", "high"]:
		TankConfig.shader_perf_tier = 0
	elif key == "mac_safe":
		TankConfig.msaa = 0
		TankConfig.shader_perf_tier = 0
		TankConfig.creature_outline_strength = 0.18
		TankConfig.display_fxaa = 0.45
		TankConfig.display_deband = 0.35
		TankConfig.outline_strength = 0.0
		TankConfig.crt_strength = 0.0
		TankConfig.integer_upscale = false
	if OS.get_name() == "macOS":
		TankConfig.msaa = 0
	_pull_resolution_option()
	if _msaa_option != null:
		_msaa_option.select(int(TankConfig.msaa))
	if _fxaa != null:
		_fxaa.set_block_signals(true)
		_fxaa.value = float(TankConfig.display_fxaa)
		_fxaa.set_block_signals(false)
		_fxaa_label.text = "%.2f" % float(TankConfig.display_fxaa)
	if _deband != null:
		_deband.set_block_signals(true)
		_deband.value = float(TankConfig.display_deband)
		_deband.set_block_signals(false)
		_deband_label.text = "%.2f" % float(TankConfig.display_deband)
	if _creature_outline != null:
		_creature_outline.set_block_signals(true)
		_creature_outline.value = float(TankConfig.creature_outline_strength)
		_creature_outline.set_block_signals(false)
		_creature_outline_label.text = "%.2f" % float(TankConfig.creature_outline_strength)
	_pull_palette_size_option()
	_sync_upscale_controls(_RenderLook.resolve_id(String(TankConfig.render_look)) == "pixel")
	_sync_fidelity_buttons()
	_update_fidelity_summary()
	_commit_render_to_main()


func _commit_render_to_main() -> void:
	var main: Node = PanelTheme.main_scene(self)
	if main != null and main.has_method("apply_render_config"):
		main.apply_render_config()


func sync_colorblind_option() -> void:
	if _colorblind_option == null:
		return
	var idx := AestheticsRuntime.colorblind_option_index(TankConfig.colorblind_palette)
	_colorblind_option.set_block_signals(true)
	_colorblind_option.select(idx)
	_colorblind_option.set_block_signals(false)


func focus_post_process_tab() -> void:
	if _render_tabs != null:
		_render_tabs.current_tab = _TAB_POST_PROCESS


func _notify_settings_colorblind_option() -> void:
	var main: Node = PanelTheme.main_scene(self)
	if main == null:
		return
	var sp: Variant = main.get("settings_panel")
	if sp != null and sp.has_method("_sync_colorblind_option"):
		sp.call("_sync_colorblind_option")


func _open_accessibility_link() -> void:
	var main: Node = PanelTheme.main_scene(self)
	if main == null:
		return
	var sp: Variant = main.get("settings_panel")
	if sp != null and sp is Control and PanelTheme.is_panel_open(sp as Control):
		if sp.has_method("focus_settings_tab"):
			sp.call("focus_settings_tab", "Accessibility")
		return
	if main.has_method("ui_toggle_side"):
		main.ui_toggle_side( "settings")
	sp = main.get("settings_panel")
	if sp != null and sp.has_method("focus_settings_tab"):
		sp.call("focus_settings_tab", "Accessibility")


func _fidelity_preset_index() -> int:
	# Honour the last one-tap tier while its footprint still matches — macOS
	# forces MSAA Off, which would otherwise collapse High → Mac Safe.
	if _fidelity_sticky_key != "":
		for i in FIDELITY_PRESETS.size():
			var sticky: Dictionary = FIDELITY_PRESETS[i]
			if String(sticky.get("key", "")) != _fidelity_sticky_key:
				continue
			if int(sticky["w"]) != TankConfig.render_width \
					or int(sticky["h"]) != TankConfig.render_height \
					or int(sticky.get("shader_tier", 0)) != int(TankConfig.shader_perf_tier):
				break
			var expect_msaa: int = int(sticky["msaa"])
			if OS.get_name() == "macOS":
				expect_msaa = 0
			if expect_msaa == int(TankConfig.msaa):
				return i
			break
		_fidelity_sticky_key = ""
	for i in FIDELITY_PRESETS.size():
		var p: Dictionary = FIDELITY_PRESETS[i]
		if int(p["w"]) == TankConfig.render_width \
				and int(p["h"]) == TankConfig.render_height \
				and int(p["msaa"]) == int(TankConfig.msaa) \
				and int(p.get("shader_tier", 0)) == int(TankConfig.shader_perf_tier):
			# Prefer Mac Safe when FXAA is on at high res / MSAA off.
			if String(p.get("key", "")) == "mac_safe" \
					and float(TankConfig.display_fxaa) < 0.2:
				continue
			if String(p.get("key", "")) == "high" \
					and float(TankConfig.display_fxaa) >= 0.2 \
					and int(TankConfig.msaa) == 0:
				continue
			return i
	return -1


func _sync_fidelity_buttons() -> void:
	var active_idx: int = _fidelity_preset_index()
	for i in _fidelity_buttons.size():
		PanelTheme.style_hud_toggle_button(_fidelity_buttons[i], i == active_idx)
	_update_fidelity_summary()


func _update_fidelity_summary() -> void:
	if _fidelity_summary == null:
		return
	var msaa_label: String = MSAA_LABELS[clampi(int(TankConfig.msaa), 0, MSAA_LABELS.size() - 1)]
	var tier_label: String = "Custom"
	var idx: int = _fidelity_preset_index()
	if idx >= 0:
		tier_label = String(FIDELITY_PRESETS[idx]["label"])
	var adaptive_note: String = ""
	if TankConfig.adaptive_quality:
		adaptive_note = " · auto-adjust on (%d fps target)" % TankConfig.adaptive_quality_target_fps
	_fidelity_summary.text = tr("Active: %s — %d×%d · MSAA %s%s") % [
		tier_label,
		TankConfig.render_width,
		TankConfig.render_height,
		msaa_label,
		adaptive_note,
	]


func _sync_adaptive_controls() -> void:
	var on: bool = TankConfig.adaptive_quality
	if _adaptive_check != null:
		_adaptive_check.set_block_signals(true)
		_adaptive_check.button_pressed = on
		_adaptive_check.set_block_signals(false)
	for ctrl in [_adaptive_target, _frame_graph]:
		if ctrl != null:
			ctrl.modulate.a = 1.0 if on else 0.45
			if ctrl is Range:
				(ctrl as Range).editable = on
	if _adaptive_target_label != null:
		_adaptive_target_label.modulate.a = 1.0 if on else 0.45
	if _frame_graph_label != null:
		_frame_graph_label.modulate.a = 1.0 if on else 0.45
	_update_fidelity_summary()


func _pull_resolution_option() -> void:
	if _res_option == null:
		return
	_res_option.set_block_signals(true)
	# Drop a prior trailing "Current —" custom row before matching.
	while _res_option.item_count > RESOLUTIONS.size():
		_res_option.remove_item(_res_option.item_count - 1)
	var matched := false
	for i in RESOLUTIONS.size():
		var r: Dictionary = RESOLUTIONS[i]
		if int(r["w"]) == TankConfig.render_width and int(r["h"]) == TankConfig.render_height:
			_res_option.select(i)
			matched = true
			break
	if not matched:
		var custom := "Current — %d×%d" % [TankConfig.render_width, TankConfig.render_height]
		_res_option.add_item(custom)
		_res_option.select(_res_option.item_count - 1)
	_res_option.set_block_signals(false)


func _pull_palette_size_option() -> void:
	if _palette_size_option == null:
		return
	_select_option_by_id(_palette_size_option, TankConfig.palette_limit)
	if _palette_size_option.selected < 0:
		_palette_size_option.set_block_signals(true)
		_palette_size_option.select(0)
		_palette_size_option.set_block_signals(false)


func _pull_film_option() -> void:
	if _film_option == null:
		return
	var match_key := _matched_film_stock_key()
	if match_key == "":
		return
	_film_option.set_block_signals(true)
	for i in _film_option.item_count:
		if String(_film_option.get_item_metadata(i)) == match_key:
			_film_option.select(i)
			break
	_film_option.set_block_signals(false)


func _matched_film_stock_key() -> String:
	for k in TankConfig.FILM_STOCKS.keys():
		var d: Variant = TankConfig.FILM_STOCKS[k]
		if not (d is Dictionary):
			continue
		var stock: Dictionary = d
		if not is_equal_approx(float(stock.get("material_hue_shift", 0.0)),
				TankConfig.material_hue_shift):
			continue
		if not is_equal_approx(float(stock.get("material_saturation", 1.0)),
				TankConfig.material_saturation):
			continue
		if not is_equal_approx(float(stock.get("material_warmth", 0.0)),
				TankConfig.material_warmth):
			continue
		if not is_equal_approx(float(stock.get("material_value", 1.0)),
				TankConfig.material_value):
			continue
		if not is_equal_approx(float(stock.get("dither_strength", 0.0)),
				TankConfig.dither_strength):
			continue
		if not is_equal_approx(float(stock.get("pp_vignette_strength", 0.0)),
				TankConfig.pp_vignette_strength):
			continue
		if not is_equal_approx(float(stock.get("pp_bloom_strength", 0.0)),
				TankConfig.pp_bloom_strength):
			continue
		return String(k)
	return ""


func _build_color_tab(vbox: VBoxContainer) -> void:
	var hint := PanelTheme.make_description()
	hint.text = tr("Global material tint overlay — does not change saved fish or plant genomes. Preview is live.")
	vbox.add_child(hint)

	_add_section(vbox, "Classic palettes")
	var classic_hint := PanelTheme.make_description()
	classic_hint.text = tr("Small palettes made for this tank. Night is derived from the same colours.")
	vbox.add_child(classic_hint)
	for classic_name in AestheticsRuntime.BUILTIN_PALETTES:
		var classic_file: String = String(classic_name)
		var classic_btn := PanelTheme.make_secondary_button(classic_file.get_basename().replace("_", " "))
		classic_btn.pressed.connect(func() -> void:
			TankConfig.palette_name = "built:" + classic_file
			_commit_render_to_main())
		vbox.add_child(classic_btn)

	_add_section(vbox, "Your palettes")
	var saved_hint := PanelTheme.make_description()
	saved_hint.text = tr("Palettes saved from a photo. Picking one replaces the biotope colours. The tank palette button clears it.")
	vbox.add_child(saved_hint)
	var saved: PackedStringArray = AestheticsRuntime.list_user_palettes()
	if saved.is_empty():
		var none := PanelTheme.make_description()
		none.text = tr("None yet. In photo mode, Palette saves this frame.")
		vbox.add_child(none)
	else:
		for file_name in saved:
			var picked: String = String(file_name)
			var pick := PanelTheme.make_secondary_button(picked.get_basename())
			pick.pressed.connect(func() -> void:
				TankConfig.palette_name = "user:" + picked
				_commit_render_to_main())
			vbox.add_child(pick)
		var clear_palette := PanelTheme.make_secondary_button("Use the tank palette")
		clear_palette.pressed.connect(func() -> void:
			TankConfig.palette_name = ""
			_commit_render_to_main())
		vbox.add_child(clear_palette)

	_add_section(vbox, "Duotone")
	var duotone_desc := PanelTheme.make_description()
	duotone_desc.text = tr("Quantizes the whole tank through one two-color ramp — "
		+ "this overrides the biotope palette and every tint below. "
		+ "Fewer tones = harder 1-bit stipple.")
	vbox.add_child(duotone_desc)
	_duotone_option = OptionButton.new()
	for i in DUOTONE_MODES.size():
		_duotone_option.add_item(tr(DUOTONE_LABELS[i]), i)
	_duotone_option.item_selected.connect(func(idx: int):
		TankConfig.duotone_mode = DUOTONE_MODES[clampi(idx, 0, DUOTONE_MODES.size() - 1)]
		if idx > 0:
			var main: Node = PanelTheme.main_scene(self)
			AestheticsRuntime.apply_colorblind_palette_index(0, main, false)
			sync_colorblind_option()
			_notify_settings_colorblind_option()
		_sync_duotone_colorblind_controls()
		_commit_render_to_main())
	vbox.add_child(_duotone_option)
	_duotone_levels_label = Label.new()
	_duotone_levels = PanelTheme.add_slider_row(vbox, "Tones", 2.0, 16.0, 1.0,
		_duotone_levels_label)
	_duotone_levels.value_changed.connect(func(v):
		TankConfig.duotone_levels = int(v)
		_duotone_levels_label.text = "%d" % int(v)
		_commit_render_to_main())

	_add_section(vbox, "Film stock")
	var film_hint := PanelTheme.make_description()
	film_hint.text = tr("One-tap mood presets — set tint, dither, vignette and bloom together. Save to keep.")
	vbox.add_child(film_hint)
	_film_option = OptionButton.new()
	for k in TankConfig.FILM_STOCKS.keys():
		var stock: Dictionary = TankConfig.FILM_STOCKS[k]
		_film_option.add_item(String(stock.get("label", k)))
		_film_option.set_item_metadata(_film_option.item_count - 1, String(k))
	_film_option.item_selected.connect(_on_film_stock_selected)
	vbox.add_child(_film_option)

	_add_section(vbox, "Global tint")
	_mat_hue_label = Label.new()
	_mat_hue = PanelTheme.add_slider_row(vbox, "Hue shift", -0.5, 0.5, 0.01, _mat_hue_label)
	_mat_hue.value_changed.connect(func(v):
		TankConfig.material_hue_shift = v
		_mat_hue_label.text = "%.2f" % v
		_apply_material_palette())
	_mat_sat_label = Label.new()
	_mat_sat = PanelTheme.add_slider_row(vbox, "Saturation", 0.5, 1.5, 0.01, _mat_sat_label)
	_mat_sat.value_changed.connect(func(v):
		TankConfig.material_saturation = v
		_mat_sat_label.text = "%.2f" % v
		_apply_material_palette())
	_mat_warmth_label = Label.new()
	_mat_warmth = PanelTheme.add_slider_row(vbox, "Warmth", -1.0, 1.0, 0.01, _mat_warmth_label)
	_mat_warmth.value_changed.connect(func(v):
		TankConfig.material_warmth = v
		_mat_warmth_label.text = "%.2f" % v
		_apply_material_palette())
	_mat_value_label = Label.new()
	_mat_value = PanelTheme.add_slider_row(vbox, "Brightness", 0.7, 1.3, 0.01, _mat_value_label)
	_mat_value.value_changed.connect(func(v):
		TankConfig.material_value = v
		_mat_value_label.text = "%.2f" % v
		_apply_material_palette())

	_add_section(vbox, "Category blend")
	var blend_hint := PanelTheme.make_description()
	blend_hint.text = tr("How strongly the global tint affects each material family (0 = unchanged).")
	vbox.add_child(blend_hint)
	_mat_w_fauna_label = Label.new()
	_mat_w_fauna = PanelTheme.add_slider_row(vbox, "Fauna", 0.0, 1.0, 0.01, _mat_w_fauna_label)
	_mat_w_fauna.value_changed.connect(func(v):
		TankConfig.material_weight_fauna = v
		_mat_w_fauna_label.text = "%.2f" % v
		_apply_material_palette())
	_mat_w_foliage_label = Label.new()
	_mat_w_foliage = PanelTheme.add_slider_row(vbox, "Plants", 0.0, 1.0, 0.01, _mat_w_foliage_label)
	_mat_w_foliage.value_changed.connect(func(v):
		TankConfig.material_weight_foliage = v
		_mat_w_foliage_label.text = "%.2f" % v
		_apply_material_palette())
	_mat_w_substrate_label = Label.new()
	_mat_w_substrate = PanelTheme.add_slider_row(vbox, "Substrate", 0.0, 1.0, 0.01, _mat_w_substrate_label)
	_mat_w_substrate.value_changed.connect(func(v):
		TankConfig.material_weight_substrate = v
		_mat_w_substrate_label.text = "%.2f" % v
		_apply_material_palette())
	_mat_w_hardscape_label = Label.new()
	_mat_w_hardscape = PanelTheme.add_slider_row(vbox, "Hardscape", 0.0, 1.0, 0.01, _mat_w_hardscape_label)
	_mat_w_hardscape.value_changed.connect(func(v):
		TankConfig.material_weight_hardscape = v
		_mat_w_hardscape_label.text = "%.2f" % v
		_apply_material_palette())
	_mat_w_water_label = Label.new()
	_mat_w_water = PanelTheme.add_slider_row(vbox, "Water", 0.0, 1.0, 0.01, _mat_w_water_label)
	_mat_w_water.value_changed.connect(func(v):
		TankConfig.material_weight_water = v
		_mat_w_water_label.text = "%.2f" % v
		_apply_material_palette())


# Persist render settings to disk without rebuilding the scene.
func _on_save_only() -> void:
	TankConfig.save_to_disk()
	if _save_status != null:
		_save_status.text = tr("✓ Saved. Settings will persist across reloads.")


# Section header with a 4-px spacer above so each group reads as a chunk
# instead of running into the previous slider row.
func _add_section(parent: Node, label: String) -> void:
	parent.add_child(PanelTheme.make_spacer(4))
	parent.add_child(PanelTheme.make_section(label))


func _pull_from_config() -> void:
	_pull_resolution_option()
	_dither.value = TankConfig.dither_strength
	_sync_slider(_palette_lock, TankConfig.palette_lock)
	_sync_slider(_light_shaping, TankConfig.light_shaping)
	if _water_extinction != null:
		_water_extinction.set_block_signals(true)
		_water_extinction.value = TankConfig.water_extinction
		_water_extinction.set_block_signals(false)
		_water_extinction_label.text = "%.2f" % TankConfig.water_extinction
	_palette_check.button_pressed = TankConfig.palette_enabled
	if _experimental_check != null:
		_experimental_check.button_pressed = TankConfig.experimental_visuals
	if _matured_check != null:
		_matured_check.button_pressed = TankConfig.start_matured
	# Pixel-art polish controls — block signals so set_pressed doesn't
	# bounce back through the toggled callback and overwrite TankConfig.
	if _region_aware_check != null:
		_region_aware_check.set_block_signals(true)
		_region_aware_check.button_pressed = TankConfig.dither_region_aware
		_region_aware_check.set_block_signals(false)
	if _dither_world_check != null:
		_dither_world_check.set_block_signals(true)
		_dither_world_check.button_pressed = TankConfig.dither_world_lock
		_dither_world_check.set_block_signals(false)
	if _blue_noise != null:
		_blue_noise.set_block_signals(true)
		_blue_noise.value = TankConfig.blue_noise_amount
		_blue_noise.set_block_signals(false)
		if _blue_noise_label != null:
			_blue_noise_label.text = "%.2f" % TankConfig.blue_noise_amount
	if _bank_lock_check != null:
		_bank_lock_check.set_block_signals(true)
		_bank_lock_check.button_pressed = TankConfig.palette_bank_lock
		_bank_lock_check.set_block_signals(false)
	if _outline != null:
		_outline.set_block_signals(true)
		_outline.value = TankConfig.outline_strength
		_outline.set_block_signals(false)
		if _outline_label != null:
			_outline_label.text = "%.2f" % TankConfig.outline_strength
	if _crt != null:
		_crt.set_block_signals(true)
		_crt.value = TankConfig.crt_strength
		_crt.set_block_signals(false)
		if _crt_label != null:
			_crt_label.text = "%.2f" % TankConfig.crt_strength
	if _crt_mode_option != null:
		var mode := clampi(
			int(round(TankConfig.crt_mode)), 0, maxi(_crt_mode_option.item_count - 1, 0))
		_crt_mode_option.set_block_signals(true)
		_crt_mode_option.select(mode)
		_crt_mode_option.set_block_signals(false)
		if _crt_mode_desc != null:
			_crt_mode_desc.text = _crt_mode_blurb(mode)
	_pull_palette_size_option()
	_pull_film_option()
	if _dither_pattern_option != null:
		var pat := clampi(int(TankConfig.dither_pattern), 0, maxi(_dither_pattern_option.item_count - 1, 0))
		_dither_pattern_option.set_block_signals(true)
		_dither_pattern_option.select(pat)
		_dither_pattern_option.set_block_signals(false)
		_paint_dither_chip(pat)
	for region_key in _region_pattern_options.keys():
		var region_ob := _region_pattern_options[region_key] as OptionButton
		if region_ob == null:
			continue
		var region_idx := clampi(int(TankConfig.get(String(region_key))) + 1, 0, maxi(region_ob.item_count - 1, 0))
		region_ob.set_block_signals(true)
		region_ob.select(region_idx)
		region_ob.set_block_signals(false)
	if _water_cycle_check != null:
		_water_cycle_check.set_block_signals(true)
		_water_cycle_check.button_pressed = TankConfig.water_palette_cycle
		_water_cycle_check.set_block_signals(false)
	if _cool_shadows_check != null:
		_cool_shadows_check.set_block_signals(true)
		_cool_shadows_check.button_pressed = TankConfig.cool_shadows
		_cool_shadows_check.set_block_signals(false)
	if _dither_flow_check != null:
		_dither_flow_check.set_block_signals(true)
		_dither_flow_check.button_pressed = TankConfig.dither_flow > 0.5
		_dither_flow_check.set_block_signals(false)
	if _glass_mode_option != null:
		var glass_idx := clampi(int(TankConfig.display_mode), 0, maxi(_glass_mode_option.item_count - 1, 0))
		_glass_mode_option.set_block_signals(true)
		_glass_mode_option.select(glass_idx)
		_glass_mode_option.set_block_signals(false)
	if _integer_upscale_check != null:
		_integer_upscale_check.set_block_signals(true)
		_integer_upscale_check.button_pressed = TankConfig.integer_upscale
		_integer_upscale_check.set_block_signals(false)
	if _sharp_upscale_check != null:
		_sharp_upscale_check.set_block_signals(true)
		_sharp_upscale_check.button_pressed = String(TankConfig.upscale_mode) == "sharp"
		_sharp_upscale_check.set_block_signals(false)
	if _pixel_snap_check != null:
		_pixel_snap_check.set_block_signals(true)
		_pixel_snap_check.button_pressed = TankConfig.pixel_snap_camera
		_pixel_snap_check.set_block_signals(false)
	if _pixel_purity_check != null:
		_pixel_purity_check.set_block_signals(true)
		_pixel_purity_check.button_pressed = TankConfig.pixel_purity
		_pixel_purity_check.set_block_signals(false)
	sync_colorblind_option()
	if _duotone_option != null:
		var duo_idx: int = DUOTONE_MODES.find(TankConfig.duotone_mode)
		_duotone_option.set_block_signals(true)
		_duotone_option.select(maxi(duo_idx, 0))
		_duotone_option.set_block_signals(false)
	if _duotone_levels != null:
		_duotone_levels.set_block_signals(true)
		_duotone_levels.value = float(TankConfig.duotone_levels)
		_duotone_levels.set_block_signals(false)
		_duotone_levels_label.text = "%d" % TankConfig.duotone_levels
	if _photo_mode_check != null:
		_photo_mode_check.set_block_signals(true)
		_photo_mode_check.button_pressed = TankConfig.photo_mode_enhanced
		_photo_mode_check.set_block_signals(false)
	_refresh_palette_inspector()
	if _follow_dof_check != null:
		_follow_dof_check.set_block_signals(true)
		_follow_dof_check.button_pressed = TankConfig.follow_depth_of_field
		_follow_dof_check.set_block_signals(false)
	if _follow_dof_strength != null:
		_follow_dof_strength.set_block_signals(true)
		_follow_dof_strength.value = TankConfig.follow_dof_blur_strength
		_follow_dof_strength.set_block_signals(false)
		_follow_dof_strength_label.text = "%.3f" % TankConfig.follow_dof_blur_strength
	if _follow_dof_focus != null:
		_follow_dof_focus.set_block_signals(true)
		_follow_dof_focus.value = TankConfig.follow_dof_focus_margin
		_follow_dof_focus.set_block_signals(false)
		_follow_dof_focus_label.text = "%.1f" % TankConfig.follow_dof_focus_margin
	if _follow_dof_far_soft != null:
		_follow_dof_far_soft.set_block_signals(true)
		_follow_dof_far_soft.value = TankConfig.follow_dof_far_softness
		_follow_dof_far_soft.set_block_signals(false)
		_follow_dof_far_soft_label.text = "%.1f" % TankConfig.follow_dof_far_softness
	if _follow_dof_near_soft != null:
		_follow_dof_near_soft.set_block_signals(true)
		_follow_dof_near_soft.value = TankConfig.follow_dof_near_softness
		_follow_dof_near_soft.set_block_signals(false)
		_follow_dof_near_soft_label.text = "%.1f" % TankConfig.follow_dof_near_softness
	if _follow_dof_near_check != null:
		_follow_dof_near_check.set_block_signals(true)
		_follow_dof_near_check.button_pressed = TankConfig.follow_dof_near_enabled
		_follow_dof_near_check.set_block_signals(false)
	_sync_follow_dof_controls()
	_fog_density.value = TankConfig.fog_density
	_fog_anisotropy.value = TankConfig.fog_anisotropy
	_fog_ambient.value = TankConfig.fog_ambient_inject
	_fov.set_block_signals(true)
	_fov.value = TankConfig.camera_fov
	_fov.set_block_signals(false)
	_msaa_option.select(int(TankConfig.msaa))
	if _fxaa != null:
		_fxaa.set_block_signals(true)
		_fxaa.value = float(TankConfig.display_fxaa)
		_fxaa.set_block_signals(false)
		_fxaa_label.text = "%.2f" % float(TankConfig.display_fxaa)
	if _deband != null:
		_deband.set_block_signals(true)
		_deband.value = float(TankConfig.display_deband)
		_deband.set_block_signals(false)
		_deband_label.text = "%.2f" % float(TankConfig.display_deband)
	if _creature_outline != null:
		_creature_outline.set_block_signals(true)
		_creature_outline.value = float(TankConfig.creature_outline_strength)
		_creature_outline.set_block_signals(false)
		_creature_outline_label.text = "%.2f" % float(TankConfig.creature_outline_strength)
	_sync_fidelity_buttons()
	_sync_adaptive_controls()
	if _adaptive_target != null:
		_adaptive_target.value = float(TankConfig.adaptive_quality_target_fps)
	if _adaptive_target_label != null:
		_adaptive_target_label.text = "%d" % TankConfig.adaptive_quality_target_fps
	_sync_material_sliders()
	_pull_film_option()
	_sync_pixel_only_controls()
	_update_labels()


func _select_option_by_id(ob: OptionButton, id: int) -> void:
	if ob == null:
		return
	ob.set_block_signals(true)
	for i in ob.item_count:
		if ob.get_item_id(i) == id:
			ob.select(i)
			break
	ob.set_block_signals(false)


func _sync_follow_dof_controls() -> void:
	var on: bool = TankConfig.follow_depth_of_field
	for ctrl in [_follow_dof_strength, _follow_dof_focus, _follow_dof_far_soft, _follow_dof_near_soft]:
		if ctrl != null:
			ctrl.editable = on
			ctrl.modulate.a = 1.0 if on else 0.45
	if _follow_dof_near_check != null:
		_follow_dof_near_check.disabled = not on
		_follow_dof_near_check.modulate.a = 1.0 if on else 0.45


func _sync_material_sliders() -> void:
	if _mat_hue == null:
		return
	_mat_hue.set_block_signals(true)
	_mat_hue.value = TankConfig.material_hue_shift
	_mat_hue.set_block_signals(false)
	_mat_hue_label.text = "%.2f" % TankConfig.material_hue_shift
	_mat_sat.set_block_signals(true)
	_mat_sat.value = TankConfig.material_saturation
	_mat_sat.set_block_signals(false)
	_mat_sat_label.text = "%.2f" % TankConfig.material_saturation
	_mat_warmth.set_block_signals(true)
	_mat_warmth.value = TankConfig.material_warmth
	_mat_warmth.set_block_signals(false)
	_mat_warmth_label.text = "%.2f" % TankConfig.material_warmth
	_mat_value.set_block_signals(true)
	_mat_value.value = TankConfig.material_value
	_mat_value.set_block_signals(false)
	_mat_value_label.text = "%.2f" % TankConfig.material_value
	_mat_w_fauna.set_block_signals(true)
	_mat_w_fauna.value = TankConfig.material_weight_fauna
	_mat_w_fauna.set_block_signals(false)
	_mat_w_fauna_label.text = "%.2f" % TankConfig.material_weight_fauna
	_mat_w_foliage.set_block_signals(true)
	_mat_w_foliage.value = TankConfig.material_weight_foliage
	_mat_w_foliage.set_block_signals(false)
	_mat_w_foliage_label.text = "%.2f" % TankConfig.material_weight_foliage
	_mat_w_substrate.set_block_signals(true)
	_mat_w_substrate.value = TankConfig.material_weight_substrate
	_mat_w_substrate.set_block_signals(false)
	_mat_w_substrate_label.text = "%.2f" % TankConfig.material_weight_substrate
	_mat_w_hardscape.set_block_signals(true)
	_mat_w_hardscape.value = TankConfig.material_weight_hardscape
	_mat_w_hardscape.set_block_signals(false)
	_mat_w_hardscape_label.text = "%.2f" % TankConfig.material_weight_hardscape
	_mat_w_water.set_block_signals(true)
	_mat_w_water.value = TankConfig.material_weight_water
	_mat_w_water.set_block_signals(false)
	_mat_w_water_label.text = "%.2f" % TankConfig.material_weight_water


func _update_frame_graph_label() -> void:
	if _frame_graph_label == null:
		return
	if _graph_hist_n <= 0:
		_frame_graph_label.text = "—"
		return
	var avg_dt: float = _graph_hist_sum / float(_graph_hist_n)
	var avg_fps: float = 1.0 / avg_dt
	var worst_fps: float = 1.0 / maxf(_graph_hist_worst, 0.0001)
	var label: String = "avg %.0f fps · 1%% low %.0f fps" % [avg_fps, worst_fps]
	if _frame_graph_label.text != label:
		_frame_graph_label.text = label


func _draw_frame_graph() -> void:
	if _frame_graph == null:
		return
	var main := PanelTheme.main_scene(self)
	if main == null or not main.has_method("get_frame_history_ordered"):
		return
	var hist: PackedFloat32Array = main.get_frame_history_ordered()
	var w: float = _frame_graph.size.x
	var h: float = _frame_graph.size.y
	if w <= 4 or h <= 4 or hist.size() == 0:
		return
	# Background.
	_frame_graph.draw_rect(Rect2(Vector2.ZERO, _frame_graph.size),
		PanelTheme.GRAPH_BG, true)
	# Budget reference line at 1/target_fps frame time (the "good" line).
	var target_fps: float = float(TankConfig.adaptive_quality_target_fps)
	var budget_dt: float = 1.0 / maxf(target_fps, 10.0)
	# Y axis maps 0..2× budget to bottom..top. >2× budget = pinned to top.
	var y_max_dt: float = budget_dt * 2.0
	var budget_y: float = h - clampf(budget_dt / y_max_dt, 0.0, 1.0) * h
	_frame_graph.draw_line(
		Vector2(0, budget_y), Vector2(w, budget_y),
		PanelTheme.GRAPH_BUDGET, 1.0)
	# Sample line — reuse polyline buffer.
	if _graph_pts.size() != hist.size():
		_graph_pts.resize(hist.size())
	for i in hist.size():
		var dt_v: float = hist[i]
		if dt_v <= 0.0:
			dt_v = 0.0
		var x: float = float(i) / float(maxi(1, hist.size() - 1)) * w
		var ynorm: float = clampf(dt_v / y_max_dt, 0.0, 1.0)
		var y: float = h - ynorm * h
		_graph_pts[i] = Vector2(x, y)
	if _graph_pts.size() >= 2:
		_frame_graph.draw_polyline(_graph_pts, PanelTheme.GRAPH_SAMPLE, 1.2)


# Set a slider without re-firing its value_changed handler. Several of these
# write straight back into TankConfig, so a plain assignment during a refresh
# is a write disguised as a read.
func _sync_slider(slider: HSlider, value: float) -> void:
	if slider == null:
		return
	slider.set_block_signals(true)
	slider.value = value
	slider.set_block_signals(false)


func _update_labels() -> void:
	_dither_label.text = "%.2f" % _dither.value
	if _palette_lock_label != null:
		_palette_lock_label.text = "%.2f" % _palette_lock.value
	if _light_shaping_label != null:
		_light_shaping_label.text = "%.2f" % _light_shaping.value
	_fog_density_label.text = "%.3f" % _fog_density.value
	_fog_anisotropy_label.text = "%.2f" % _fog_anisotropy.value
	_fog_ambient_label.text = "%.2f" % _fog_ambient.value
	_fov_label.text = "%d°" % int(_fov.value)


func _on_resolution(idx: int) -> void:
	if idx < 0 or idx >= RESOLUTIONS.size():
		# Trailing "Current —" custom row — keep live size, don't clobber.
		return
	var r: Dictionary = RESOLUTIONS[idx]
	TankConfig.render_width = int(r["w"])
	TankConfig.render_height = int(r["h"])
	_fidelity_sticky_key = ""
	_sync_fidelity_buttons()
	_update_fidelity_summary()
	_commit_render_to_main()


func _on_dither(v: float) -> void:
	TankConfig.dither_strength = v
	_dither_label.text = "%.2f" % v
	_push_live_quantize_param("dither_strength", v)


func _push_live_quantize() -> void:
	var main := PanelTheme.main_scene(self)
	if main == null:
		return
	var display := main.get_node_or_null("Display")
	if display == null or not (display.material is ShaderMaterial):
		return
	var sm := display.material as ShaderMaterial
	sm.set_shader_parameter("dither_world_lock", 1.0 if TankConfig.dither_world_lock else 0.0)
	sm.set_shader_parameter("blue_noise_amount", float(TankConfig.blue_noise_amount))
	sm.set_shader_parameter("dither_world_origin",
			Vector2(float(TankConfig.camera_target_x), float(TankConfig.camera_target_z)))


func _push_live_quantize_param(param_name: String, value: Variant) -> void:
	var main := PanelTheme.main_scene(self)
	if main != null:
		var display := main.get_node_or_null("Display")
		if display != null and display.material is ShaderMaterial:
			(display.material as ShaderMaterial).set_shader_parameter(param_name, value)


func _on_fog_density(v: float) -> void:
	TankConfig.fog_density = v
	_fog_density_label.text = "%.3f" % v
	_apply_fog_live()


func _on_fog_anisotropy(v: float) -> void:
	TankConfig.fog_anisotropy = v
	_fog_anisotropy_label.text = "%.2f" % v
	_apply_fog_live()


func _on_fog_ambient(v: float) -> void:
	TankConfig.fog_ambient_inject = v
	_fog_ambient_label.text = "%.2f" % v
	_apply_fog_live()


func _apply_fog_live() -> void:
	var main := PanelTheme.main_scene(self)
	if main == null:
		return
	var we := main.get_node_or_null("SubViewport/World/WorldEnvironment")
	if we != null and we.environment != null:
		we.environment.volumetric_fog_density = TankConfig.fog_density
		we.environment.volumetric_fog_anisotropy = TankConfig.fog_anisotropy
		we.environment.volumetric_fog_ambient_inject = TankConfig.fog_ambient_inject


func _on_fov(v: float) -> void:
	TankConfig.camera_fov = v
	_fov_label.text = "%d°" % int(v)
	# Live: update the active camera.
	var main := PanelTheme.main_scene(self)
	if main == null:
		return
	var cam := main.get_node_or_null("SubViewport/World/Camera3D")
	if cam != null:
		cam.fov = v


func _on_film_stock_selected(idx: int) -> void:
	if _film_option == null:
		return
	TankConfig.apply_film_stock(String(_film_option.get_item_metadata(idx)))
	# Tint applies on demand; the post knobs (dither/vignette/bloom) are pushed
	# every frame from TankConfig, so just refresh the panel + material tint.
	_apply_material_palette()
	_sync_material_sliders()
	if _dither != null:
		_dither.value = TankConfig.dither_strength
	_sync_slider(_palette_lock, TankConfig.palette_lock)
	_sync_slider(_light_shaping, TankConfig.light_shaping)
	if _water_extinction != null:
		_water_extinction.set_block_signals(true)
		_water_extinction.value = TankConfig.water_extinction
		_water_extinction.set_block_signals(false)
	_update_labels()


func _apply_material_palette() -> void:
	var main := PanelTheme.main_scene(self)
	if main != null and main.has_method("apply_material_palette"):
		main.call("apply_material_palette")


func _on_apply() -> void:
	_bind_ui_ticker(false)
	var main := PanelTheme.main_scene(self)
	if main != null and main.has_method("save_camera_state"):
		main.save_camera_state()
	TankConfig.save_to_disk()
	if main != null and main.has_method("apply_render_config"):
		main.apply_render_config()
		return
	var tree := PanelTheme.main_tree(self)
	if tree != null:
		tree.reload_current_scene()
