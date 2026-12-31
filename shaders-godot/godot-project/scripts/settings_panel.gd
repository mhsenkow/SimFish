# Settings panel.
#
# Toggled by the O key (or click the gear). Pushes values into the TankConfig
# autoload as the user drags sliders, then Apply reloads the scene so the
# new tank dimensions / substrate / light are actually rebuilt.
#
# Layout is created procedurally so we don't have to maintain a fragile
# tscn node tree of dozens of UI nodes.

extends PanelContainer

# Preloaded for the same reason ai_director.gd / fish.gd do — the global
# class_name registry isn't reliable before the editor scan completes.
const OllamaOnboarding = preload("res://scripts/ollama_onboarding.gd")
const MindNarrator = preload("res://scripts/mind_narrator.gd")
const KeeperInput = preload("res://scripts/keeper_input.gd")
const TankSizing := preload("res://scripts/tank_sizing.gd")
const FAUNA_MOTION_STEP: float = 0.5
const FAUNA_VALUE_LABEL_W: float = 108.0
const UiNavIcons := preload("res://scripts/ui_nav_icons.gd")
const SETTINGS_SECTIONS_CFG := "user://settings_sections.cfg"

const SETTINGS_TABS: Array[Dictionary] = [
	{"id": "tank", "title": "Tank", "icon": "world"},
	{"id": "stock", "title": "Stock", "icon": "residents"},
	{"id": "environment", "title": "Env", "icon": "object"},
	# Distinct from Stock (residents) — eco_fauna is the schooling/motion tab mark.
	{"id": "fauna", "title": "Fauna", "icon": "eco_fauna"},
	{"id": "ai", "title": "AI", "icon": "create"},
	{"id": "accessibility", "title": "Access", "icon": "appearance"},
	{"id": "advanced", "title": "Adv", "icon": "system"},
]

signal apply_requested

var _shape_option: OptionButton
var _wood_form_option: OptionButton
var _vessel_option: OptionButton
var _vessel_desc: Label
var _new_tank_fit_option: OptionButton
var _w_slider: HSlider
var _d_slider: HSlider
var _h_slider: HSlider
var _light_fixture_option: OptionButton
var _light_height: HSlider
var _light_size: HSlider
var _light_height_label: Label
var _light_size_label: Label
var _light_volumetric_check: CheckBox
var _equipment_in_frame_check: CheckBox
var _music_enabled_check: CheckBox
var _sound_studio_btn: Button
var _substrate_option: OptionButton
var _substrate_desc: Label
var _aeration_option: OptionButton
var _aeration_desc: Label
var _aeration_strength: HSlider
var _aeration_strength_label: Label
var _environment_option: OptionButton
var _weather_option: OptionButton
var _backdrop_option: OptionButton
var _environment_desc: Label
var _aeration_x: HSlider
var _aeration_x_label: Label
var _auto_respawn_check: CheckBox
var _auto_feed_check: CheckBox
var _guardian_autofeed_check: CheckBox
# Performance / mobile battery controls (Advanced tab).
var _battery_saver_check: CheckBox
var _reduced_motion_check: CheckBox
var _calm_check: CheckBox
var _moments_camera_check: CheckBox
var _high_contrast_check: CheckBox
var _colorblind_option: OptionButton
var _minimal_hud_check: CheckBox
var _settings_tabs: TabContainer
var _accessibility_tab_idx: int = -1
var _quiet_magic_check: CheckBox
var _particle_slider: HSlider
var _particle_label: Label
var _crystal_glass_check: CheckBox
var _acrylic_check: CheckBox
var _lily_pipes_check: CheckBox
var _keeper_reflection_check: CheckBox
var _glass_reflection_slider: HSlider
var _glass_reflection_label: Label
var _ui_font_scale_slider: HSlider
var _ui_font_scale_label: Label
var _fps_cap_option: OptionButton
# Restored when Battery saver turns off (ON forces fps_cap=30).
var _fps_cap_before_battery: int = 0
# Restored when Calm turns off (ON forces reduced motion + no moment camera).
# If the panel opens with Calm already saved, keep the quieter settings.
# Only an explicit toggle can capture the previous choices for this panel.
var _pre_calm_reduced_motion: bool = true
var _pre_calm_moments_camera: bool = false
# Controls tagged with a TankConfig property for Detail-level filtering.
var _curated_rows: Array[Control] = []
var _fauna_schooling_slider: HSlider
var _fauna_schooling_label: Label
var _fauna_separation_slider: HSlider
var _fauna_separation_label: Label
var _fauna_pulse_check: CheckBox
var _fauna_pulse_amp_slider: HSlider
var _fauna_pulse_amp_label: Label
var _fauna_wander_slider: HSlider
var _fauna_wander_label: Label
var _fauna_speed_slider: HSlider
var _fauna_speed_label: Label
var _fauna_mourning_check: CheckBox
var _fauna_glance_check: CheckBox
var _motion_wave_slider: HSlider
var _motion_wave_label: Label
var _motion_flank_slider: HSlider
var _motion_flank_label: Label
var _motion_decay_slider: HSlider
var _motion_decay_label: Label
var _preset_option: OptionButton
var _preset_desc: Label
var _diet_chart: RichTextLabel
var _w_label: Label
var _d_label: Label
var _h_label: Label
var _diag_status: Label = null
var _settings_mode_option: OptionButton = null
var _locale_option: OptionButton = null

# AI companion widgets
var _ai_enabled_check: CheckBox
var _ai_chronicle_check: CheckBox
var _ai_embedded_check: CheckBox
var _ai_embedded_endpoint_edit: LineEdit
var _ai_embedded_model_edit: LineEdit
var _guardian_voice_check: CheckBox
var _fish_thought_voice_check: CheckBox
var _keeper_ears_check: CheckBox
var _keeper_gaze_check: CheckBox
var _keeper_mic_check: CheckBox
var _sentience_voice_off_check: CheckBox
var _voice_language_option: OptionButton
var _guardian_dl_progress_label: Label
var _voice_detail_box: VBoxContainer
var _ai_endpoint_edit: LineEdit
var _ai_model_edit: LineEdit
var _ai_theme_edit: LineEdit
var _ai_status_label: Label
var _ai_status_timer: float = 0.0
var _ui_ticker_bound: bool = false
var _co2_slider: HSlider
var _co2_label: Label
var _spectrum_slider: HSlider
var _spectrum_label: Label
var _plant_limit_overlay_check: CheckBox
var _debug_growth_check: CheckBox
var _aquascape_feedback: Label
# Snapshot taken when the panel opens. Preset/substrate stay staged here until
# Apply so autosave can't write a new preset header over an old fauna list.
var _panel_snapshot: Dictionary = {}
var _pending_preset: String = "community"
var _pending_substrate: String = "aquasoil"
var _search_roots: Array[Control] = []
var _fold_row: Dictionary = {}


func _ready() -> void:
	set_process_unhandled_input(true)
	_build_ui()
	_pull_from_config()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if PanelTheme.typing_focus_in_ui(get_viewport()):
		return
	if event.is_action_pressed("ui_cancel"):
		_revert_staged_stocking()
		_bind_ui_ticker(false)
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_O or event.keycode == KEY_ESCAPE:
			_revert_staged_stocking()
			_bind_ui_ticker(false)
			visible = false
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			get_viewport().set_input_as_handled()


func toggle() -> void:
	if PanelTheme.is_panel_open(self):
		_revert_staged_stocking()
		_bind_ui_ticker(false)
		PanelTheme.transition_panel(self, false)
	else:
		PanelTheme.transition_panel(self, true)
		_bind_ui_ticker(true)
		_pull_from_config()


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


func _on_ui_ticker(delta: float) -> void:
	if not visible:
		return
	_ai_status_timer += delta
	if _ai_status_timer >= 1.0:
		_ai_status_timer = 0.0
		_refresh_ai_status()


# Build the inner control tree once. Layout is a VBoxContainer with a title
# row, a scrolling body of section + form rows, and a pinned footer with
# Close / Apply. All visual styling goes through PanelTheme so the panel
# matches Render and Fish-Store side-by-side.
func _build_ui() -> void:
	custom_minimum_size = Vector2(PanelTheme.PANEL_MIN_W, 0)
	PanelTheme.apply_panel_chrome(self)

	# Outer layout: title at the top, scrolling section list in the middle,
	# always-visible footer (Close / Apply) at the bottom. Separation of 8
	# gives the title room to breathe before the scroll body begins.
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)

	outer.add_child(PanelTheme.make_panel_header("Settings", _close_panel, "O"))
	var search := LineEdit.new()
	search.name = "SettingsSearch"
	search.placeholder_text = tr("Search tank, fauna, voice, accessibility…")
	search.clear_button_enabled = true
	search.text_changed.connect(_apply_settings_search)
	outer.add_child(search)
	outer.add_child(PanelTheme.make_rule())

	_settings_tabs = TabContainer.new()
	_settings_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	PanelTheme.compact_tabs(_settings_tabs)
	outer.add_child(_settings_tabs)

	var vbox_tank := _new_settings_tab(_settings_tabs, SETTINGS_TABS[0])
	var vbox_stock := _new_settings_tab(_settings_tabs, SETTINGS_TABS[1])
	var vbox_env := _new_settings_tab(_settings_tabs, SETTINGS_TABS[2])
	var vbox_fauna := _new_settings_tab(_settings_tabs, SETTINGS_TABS[3])
	var vbox_ai := _new_settings_tab(_settings_tabs, SETTINGS_TABS[4])
	var vbox_access := _new_settings_tab(_settings_tabs, SETTINGS_TABS[5])
	_accessibility_tab_idx = _settings_tabs.get_tab_count() - 1
	var vbox_adv := _new_settings_tab(_settings_tabs, SETTINGS_TABS[6])

	_build_tank_tab(vbox_tank)
	_build_stocking_tab(vbox_stock)
	_build_environment_tab(vbox_env)
	_build_fauna_tab(vbox_fauna)
	_build_accessibility_tab(vbox_access, vbox_adv)
	_build_advanced_tab(vbox_adv)
	_build_ai_tab(vbox_ai)

	# Footer buttons — attached to `outer` so they stay pinned at
	# the bottom of the panel below the scroll area. Without this, when the
	# section list grew past the screen height the Apply button scrolled off
	# the bottom and became unreachable.
	var apply := PanelTheme.make_primary_button("Apply (reload tank)")
	apply.pressed.connect(_on_apply)
	# Actions only — Close is the header ×.
	outer.add_child(PanelTheme.make_panel_footer(Callable(), apply))
	_search_roots = [vbox_tank, vbox_stock, vbox_env, vbox_fauna, vbox_ai, vbox_access, vbox_adv]
	PanelTheme.arm_explore_sections(outer)
	PanelTheme.fit_panel_content(outer)


func _build_tank_tab(vbox_tank: VBoxContainer) -> void:
	# -- Tank tab --
	_add_section(vbox_tank, "Shape & size")
	# Browsing beats a dropdown: the picker draws every vessel to a shared
	# scale, which is the only way to see that a 20 long is wide and low or
	# that a nano is a fraction of a 75. The dropdown stays for quick
	# switching once you know what you want.
	var browse := PanelTheme.make_primary_button(tr("Browse tanks…"))
	browse.tooltip_text = tr("See every tank drawn to the same scale")
	browse.pressed.connect(func():
		var m: Node = _main_node()
		if m != null and m.has_method("_toggle_vessel_picker"):
			m.call("_toggle_vessel_picker"))
	_row_host(vbox_tank).add_child(browse)
	_vessel_option = PanelTheme.add_dropdown_row(_row_host(vbox_tank), tr("Vessel preset"))
	for key in TankConfig.VESSEL_PRESETS.keys():
		var vlabel: String = TankConfig.VESSEL_PRESETS[key]["label"]
		_vessel_option.add_item(vlabel)
		_vessel_option.set_item_metadata(_vessel_option.item_count - 1, key)
	_vessel_option.item_selected.connect(func(idx): _on_vessel(idx))
	_vessel_desc = PanelTheme.make_description()
	_row_host(vbox_tank).add_child(_vessel_desc)

	_shape_option = PanelTheme.add_dropdown_row(_row_host(vbox_tank), "Shape")
	for entry in [
			{"key": "box",      "label": "Box (rectangle)"},
			{"key": "cube",     "label": "Cube (square)"},
			{"key": "hex",      "label": "Hexagon"},
			{"key": "triangle", "label": "Triangle"},
			{"key": "cylinder", "label": "Cylinder (round)"},
			{"key": "sphere",   "label": "Sphere (dome bowl)"},
		]:
		_shape_option.add_item(String(entry["label"]))
		_shape_option.set_item_metadata(_shape_option.item_count - 1, entry["key"])
	_shape_option.item_selected.connect(func(idx):
		TankConfig.tank_shape = _shape_option.get_item_metadata(idx)
		TankConfig.vessel_preset = "custom"
		_sync_vessel_dropdown())
	_curate_control(_shape_option, "tank_shape")

	_wood_form_option = PanelTheme.add_dropdown_row(_row_host(vbox_tank), tr("Driftwood"))
	for entry in [
			{"key": "auto",   "label": "Auto (match the tank style)"},
			{"key": "log",    "label": "Log - low arc across the floor"},
			{"key": "branch", "label": "Branch - climbs and forks upward"},
			{"key": "spider", "label": "Spiderwood - thin limbs, spreading"},
			{"key": "stump",  "label": "Stump - squat root mass"},
			{"key": "manzanita", "label": "Manzanita - wide fan, fine tips"},
			{"key": "none",   "label": "None - stone only"},
		]:
		_wood_form_option.add_item(String(entry["label"]))
		_wood_form_option.set_item_metadata(
			_wood_form_option.item_count - 1, String(entry["key"]))
	_wood_form_option.item_selected.connect(func(idx):
		TankConfig.wood_form = String(
			_wood_form_option.get_item_metadata(idx)))
	var wood_hint := PanelTheme.make_description()
	wood_hint.text = tr(
		"Shape of the driftwood, not how much of it. Takes effect on Apply, "
		+ "which rebuilds the hardscape.")
	_row_host(vbox_tank).add_child(wood_hint)

	_new_tank_fit_option = PanelTheme.add_dropdown_row(_row_host(vbox_tank), "New tank footprint")
	for entry in [
			{"key": "auto", "label": "Auto (screen + orientation)"},
			{"key": "rect", "label": "Rectangle (tall/wide box)"},
			{"key": "round", "label": "Round (cylinder)"},
		]:
		_new_tank_fit_option.add_item(String(entry["label"]))
		_new_tank_fit_option.set_item_metadata(_new_tank_fit_option.item_count - 1, entry["key"])
	_new_tank_fit_option.item_selected.connect(func(idx):
		TankConfig.new_tank_fit = _new_tank_fit_option.get_item_metadata(idx)
		TankConfig.request_save_to_disk())
	var fit_hint := PanelTheme.make_description()
	fit_hint.text = tr("Used when you create a new tank. Auto picks a tall cylinder in portrait and a wide box in landscape; desktop defaults are larger.")
	_row_host(vbox_tank).add_child(fit_hint)

	_w_label = Label.new()
	_w_slider = PanelTheme.add_slider_row(_row_host(vbox_tank), "Width", TankSizing.W_MIN, TankSizing.W_MAX, 0.5, _w_label)
	_w_slider.value_changed.connect(func(v): _on_w(v); _update_vessel_desc())

	_d_label = Label.new()
	_d_slider = PanelTheme.add_slider_row(_row_host(vbox_tank), "Depth", TankSizing.D_MIN, TankSizing.D_MAX, 0.5, _d_label)
	_d_slider.value_changed.connect(func(v): _on_d(v); _update_vessel_desc())

	_h_label = Label.new()
	_h_slider = PanelTheme.add_slider_row(_row_host(vbox_tank), "Height", TankSizing.H_MIN, TankSizing.H_MAX, 0.5, _h_label)
	_h_slider.value_changed.connect(func(v): _on_h(v); _update_vessel_desc())

	var reload_badge := PanelTheme.make_description()
	reload_badge.text = tr(
		"Shape, vessel, size, fixture, and light beams need Apply (reload) to rebuild the tank.")
	_row_host(vbox_tank).add_child(reload_badge)

	# -- Light fixture (tank setup) --
	# Intensity, warmth, caustics, and the tank-lights toggle live in the
	# always-visible Light rail popup (💡). Keep the structural fixture
	# placement controls here since they're "tank setup" rather than
	# moment-to-moment lighting feel.
	_add_section(vbox_tank, "Light fixture")

	# (Sun direction moved to the Light panel's 2D pad — see _make_sun_direction_pad
	# in main.gd. Yaw/pitch sliders deleted here so there's only one place to
	# touch them.)

	# Fixture selection (bar / spotlight / gooseneck).
	_light_fixture_option = PanelTheme.add_dropdown_row(_row_host(vbox_tank), "Fixture")
	_light_fixture_option.add_item("Bar (long LED)")
	_light_fixture_option.set_item_metadata(0, "bar")
	_light_fixture_option.add_item("Spotlight (pendant)")
	_light_fixture_option.set_item_metadata(1, "spotlight")
	_light_fixture_option.add_item("Gooseneck (clip-on)")
	_light_fixture_option.set_item_metadata(2, "gooseneck")
	_light_fixture_option.item_selected.connect(func(idx): _on_fixture(idx))

	_light_height_label = Label.new()
	_light_height = PanelTheme.add_slider_row(_row_host(vbox_tank), "Fixture height", 0.5, 4.0, 0.1, _light_height_label)
	_light_height.value_changed.connect(func(v): _on_light_height(v))

	_light_size_label = Label.new()
	_light_size = PanelTheme.add_slider_row(_row_host(vbox_tank), "Fixture size", 0.3, 1.0, 0.05, _light_size_label)
	_light_size.value_changed.connect(func(v): _on_light_size(v))

	_light_volumetric_check = CheckBox.new()
	_light_volumetric_check.text = tr("Show light beams (god rays)")
	_light_volumetric_check.toggled.connect(func(v): _on_volumetric(v))
	_row_host(vbox_tank).add_child(_light_volumetric_check)

	_equipment_in_frame_check = CheckBox.new()
	_equipment_in_frame_check.text = tr("Show equipment in frame")
	_equipment_in_frame_check.toggled.connect(func(v): _on_equipment_in_frame(v))
	_row_host(vbox_tank).add_child(_equipment_in_frame_check)

	var look_hint := PanelTheme.make_description()
	look_hint.text = tr("Sun, warmth, and post-process live in Look → Lighting on the right rail.")
	_row_host(vbox_tank).add_child(look_hint)


func _build_stocking_tab(vbox_stock: VBoxContainer) -> void:
	# -- Stocking tab --
	_add_section(vbox_stock, "Preset")

	_preset_option = OptionButton.new()
	_preset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_option.custom_minimum_size = Vector2(0, 30)
	for key in TankConfig.TANK_PRESETS.keys():
		var label: String = TankConfig.TANK_PRESETS[key]["label"]
		_preset_option.add_item(label)
		_preset_option.set_item_metadata(_preset_option.item_count - 1, key)
	_preset_option.item_selected.connect(func(idx): _on_preset(idx))
	_row_host(vbox_stock).add_child(_preset_option)
	_preset_desc = PanelTheme.make_description()
	_row_host(vbox_stock).add_child(_preset_desc)

	_add_section(vbox_stock, "Species & diet")
	_diet_chart = RichTextLabel.new()
	_diet_chart.bbcode_enabled = true
	_diet_chart.fit_content = true
	_diet_chart.scroll_active = false
	_diet_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diet_chart.add_theme_color_override("default_color", PanelTheme.LABEL_FG)
	_diet_chart.add_theme_font_size_override("normal_font_size", 11)
	_row_host(vbox_stock).add_child(_diet_chart)

	_build_density_section(vbox_stock)


func _build_environment_tab(vbox_env: VBoxContainer) -> void:
	# -- Environment tab --
	_add_section(vbox_env, "Substrate")
	_substrate_option = OptionButton.new()
	_substrate_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_substrate_option.custom_minimum_size = Vector2(0, 30)
	for key in TankConfig.SUBSTRATE_PROFILES.keys():
		var label: String = TankConfig.SUBSTRATE_PROFILES[key]["label"]
		_substrate_option.add_item(label)
		_substrate_option.set_item_metadata(_substrate_option.item_count - 1, key)
	_substrate_option.item_selected.connect(func(idx): _on_substrate(idx))
	_row_host(vbox_env).add_child(_substrate_option)
	_substrate_desc = PanelTheme.make_description()
	_row_host(vbox_env).add_child(_substrate_desc)

	# -- Aeration --
	# Picks a fixture type (disk / stick / filter / none) which is rebuilt on
	# Apply, plus strength + lateral position that the rebuild reads from
	# TankConfig.
	_add_section(vbox_env, "Aeration")
	_aeration_option = OptionButton.new()
	_aeration_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aeration_option.custom_minimum_size = Vector2(0, 30)
	for key in TankConfig.AERATION_PROFILES.keys():
		var label: String = TankConfig.AERATION_PROFILES[key]["label"]
		_aeration_option.add_item(label)
		_aeration_option.set_item_metadata(_aeration_option.item_count - 1, key)
	_aeration_option.item_selected.connect(func(idx): _on_aeration(idx))
	_row_host(vbox_env).add_child(_aeration_option)
	_aeration_desc = PanelTheme.make_description()
	_row_host(vbox_env).add_child(_aeration_desc)
	_aeration_strength_label = Label.new()
	_aeration_strength = PanelTheme.add_slider_row(_row_host(vbox_env), "Air strength", 0.0, 1.0, 0.05,
		_aeration_strength_label)
	_aeration_strength.value_changed.connect(func(v): _on_aeration_strength(v))
	_aeration_x_label = Label.new()
	_aeration_x = PanelTheme.add_slider_row(_row_host(vbox_env), "Position (left↔right)", -1.0, 1.0, 0.05,
		_aeration_x_label)
	_aeration_x.value_changed.connect(func(v): _on_aeration_x(v))

	# -- Aquascape templates --
	# One-click planting layouts from curated real-world styles. Each pulls
	# from RealSpeciesLibrary so the planting reads as a coordinated theme
	# rather than a random scatter. The template ADDS plants live (no
	# reload required) and immediately autosaves so the new plants survive
	# the next Apply / reload of the scene.
	_add_section(vbox_env, "Plants — Aquascape Templates")
	var aq_desc := PanelTheme.make_description()
	aq_desc.text = tr("Drop a curated planting from a real aquascape style. Adds plants live — no Apply needed.")
	_row_host(vbox_env).add_child(aq_desc)
	var aq_row1 := HBoxContainer.new()
	aq_row1.add_theme_constant_override("separation", 6)
	_row_host(vbox_env).add_child(aq_row1)
	for tpl in [["nature", "🌿 Nature"], ["iwagumi", "🪨 Iwagumi"], ["dutch", "🌹 Dutch"]]:
		var b := PanelTheme.make_secondary_button(tpl[1])
		var tname: String = tpl[0]
		b.tooltip_text = _aquascape_template_tooltip(tname)
		b.pressed.connect(func(): _apply_aquascape_template(tname))
		aq_row1.add_child(b)
	var aq_row2 := HBoxContainer.new()
	aq_row2.add_theme_constant_override("separation", 6)
	_row_host(vbox_env).add_child(aq_row2)
	for tpl2 in [["jungle", "🌳 Jungle"], ["shrimp_tank", "🦐 Shrimp Tank"]]:
		var b2 := PanelTheme.make_secondary_button(tpl2[1])
		var tname2: String = tpl2[0]
		b2.tooltip_text = _aquascape_template_tooltip(tname2)
		b2.pressed.connect(func(): _apply_aquascape_template(tname2))
		aq_row2.add_child(b2)
	# Inline feedback label — sits directly under the buttons so the
	# "X plants placed" toast is actually visible. Previously the toast
	# went to the AI status label, which was scrolled off-screen.
	_aquascape_feedback = Label.new()
	_aquascape_feedback.add_theme_font_size_override("font_size", 11)
	_aquascape_feedback.add_theme_color_override("font_color", Color8(180, 195, 220))
	_aquascape_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aquascape_feedback.text = ""
	_row_host(vbox_env).add_child(_aquascape_feedback)

	# -- CO2 dosing --
	# Drives plant growth rate floors, red-pigment intensification, and
	# pearling bubble streams. Off = passive equilibrium; high = a
	# pressurized dosing rig supporting demanding species like Rotala
	# macrandra and HC Cuba.
	_add_section(vbox_env, "Plants — CO2 dosing")
	_co2_label = Label.new()
	_co2_slider = PanelTheme.add_slider_row(_row_host(vbox_env), "CO2 level", 0.0, 1.0, 0.05, _co2_label)
	_co2_slider.value_changed.connect(_on_co2_level_changed)
	var co2_desc := PanelTheme.make_description()
	co2_desc.text = tr("0 = off · 0.3 = passive · 0.6 = medium · 1.0 = pressurized. Higher CO2 makes red plants redden and stems pearl visibly.")
	_row_host(vbox_env).add_child(co2_desc)
	# Light spectrum slider — cool↔warm LED tuning. Real aquascapers swap
	# bulbs to bring out reds or greens; we expose the same lever.
	_spectrum_label = Label.new()
	_spectrum_slider = PanelTheme.add_slider_row(_row_host(vbox_env), "Light spectrum",
		0.0, 1.0, 0.05, _spectrum_label)
	_spectrum_slider.value_changed.connect(_on_light_spectrum_changed)
	var sp_desc := PanelTheme.make_description()
	sp_desc.text = tr("0 = cool / blue (boosts greens) · 0.5 = neutral · 1.0 = warm / red (boosts reds).")
	_row_host(vbox_env).add_child(sp_desc)
	_plant_limit_overlay_check = CheckBox.new()
	_plant_limit_overlay_check.text = tr("Plant limiting-factor tint (light / CO₂ / nutrient)")
	_plant_limit_overlay_check.toggled.connect(func(v): TankConfig.plant_limit_overlay = v)
	_row_host(vbox_env).add_child(_plant_limit_overlay_check)
	_debug_growth_check = CheckBox.new()
	_debug_growth_check.text = tr("Log growth diagnostics (seconds per voxel, every ~10 s)")
	_debug_growth_check.toggled.connect(func(v): TankConfig.debug_growth_logging = v)
	_row_host(vbox_env).add_child(_debug_growth_check)

	# -- Room --
	# The "scene" around the tank — desk, wall, lamp, plant. Default is
	# "void" (no room) to preserve the classic isolated look; other
	# presets dress up the tank for a cozier feel.
	_add_section(vbox_env, "Room")
	_environment_option = OptionButton.new()
	_environment_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_environment_option.custom_minimum_size = Vector2(0, 30)
	for key in TankConfig.ENVIRONMENT_PRESETS.keys():
		var label: String = TankConfig.ENVIRONMENT_PRESETS[key]["label"]
		_environment_option.add_item(label)
		_environment_option.set_item_metadata(_environment_option.item_count - 1, key)
	_environment_option.item_selected.connect(func(idx): _on_environment(idx))
	_row_host(vbox_env).add_child(_environment_option)
	var room_cards := HFlowContainer.new()
	room_cards.add_theme_constant_override("h_separation", 4)
	room_cards.add_theme_constant_override("v_separation", 4)
	for room_key in TankConfig.ENVIRONMENT_PRESETS.keys():
		var room_preset: Dictionary = TankConfig.ENVIRONMENT_PRESETS[room_key]
		var room_btn := Button.new()
		room_btn.custom_minimum_size = Vector2(36, 28)
		room_btn.tooltip_text = String(room_preset.get("label", room_key))
		var wall_swatch := ColorRect.new()
		wall_swatch.color = _room_swatch(room_preset, "wall_color", PanelTheme.SWATCH_FALLBACK)
		wall_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wall_swatch.set_anchors_preset(Control.PRESET_FULL_RECT)
		wall_swatch.offset_left = 3.0
		wall_swatch.offset_top = 3.0
		wall_swatch.offset_right = -3.0
		wall_swatch.offset_bottom = -3.0
		room_btn.add_child(wall_swatch)
		var accent_swatch := ColorRect.new()
		accent_swatch.color = _room_swatch(room_preset, "accent_color", wall_swatch.color)
		accent_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		accent_swatch.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		accent_swatch.offset_top = -6.0
		room_btn.add_child(accent_swatch)
		var picked_room: String = String(room_key)
		room_btn.pressed.connect(func() -> void: _select_environment_card(picked_room))
		room_cards.add_child(room_btn)
	_row_host(vbox_env).add_child(room_cards)
	_weather_option = OptionButton.new()
	_weather_option.custom_minimum_size = Vector2(0, 30)
	var weather_ids: Array[String] = ["auto", "clear", "cloudy", "rain", "snow", "fog", "storm"]
	var weather_labels: Array[String] = ["Weather: auto", "Clear", "Cloudy", "Rain", "Snow", "Fog", "Storm"]
	for i in weather_ids.size():
		_weather_option.add_item(weather_labels[i])
		_weather_option.set_item_metadata(i, weather_ids[i])
	_weather_option.item_selected.connect(func(idx: int):
		TankConfig.window_weather = String(_weather_option.get_item_metadata(idx))
		TankConfig.request_save_to_disk())
	_row_host(vbox_env).add_child(_weather_option)
	_backdrop_option = OptionButton.new()
	_backdrop_option.custom_minimum_size = Vector2(0, 30)
	_backdrop_option.tooltip_text = tr("Panel behind the glass. Custom image backgrounds are deferred.")
	var back_ids: Array[String] = ["auto", "clear", "black", "frosted", "blue", "gradient", "painted"]
	var back_labels: Array[String] = ["Backdrop: auto", "Clear", "Black", "Frosted white", "Blue", "Gradient", "Painted"]
	for i in back_ids.size():
		_backdrop_option.add_item(back_labels[i])
		_backdrop_option.set_item_metadata(i, back_ids[i])
	_backdrop_option.item_selected.connect(func(idx: int):
		TankConfig.tank_background = String(_backdrop_option.get_item_metadata(idx))
		TankConfig.request_save_to_disk())
	_row_host(vbox_env).add_child(_backdrop_option)
	_environment_desc = PanelTheme.make_description()
	_row_host(vbox_env).add_child(_environment_desc)


func _build_fauna_tab(vbox_fauna: VBoxContainer) -> void:
	# -- Fauna tab (live swim/grouping — no Apply/reload required) --
	_add_section(vbox_fauna, "Schooling")
	var fauna_school_hint := PanelTheme.make_description()
	fauna_school_hint.text = tr("Adjust how tightly fish school and spread through the tank. Sliders snap to preset steps — changes apply immediately.")
	_row_host(vbox_fauna).add_child(fauna_school_hint)
	_fauna_schooling_label = Label.new()
	_fauna_schooling_slider = PanelTheme.add_slider_row(
		vbox_fauna, "Schooling intensity", 0.0, 2.0, FAUNA_MOTION_STEP,
		_fauna_schooling_label, 5, FAUNA_VALUE_LABEL_W)
	_bind_fauna_slider(_fauna_schooling_slider, 0.0, 2.0,
		func(v: float) -> void:
			TankConfig.fauna_schooling_mult = v
			_fauna_schooling_label.text = _fauna_schooling_caption(v))
	_curate_control(_fauna_schooling_slider, "fauna_schooling_mult")
	_fauna_separation_label = Label.new()
	_fauna_separation_slider = PanelTheme.add_slider_row(
		vbox_fauna, "Personal space", 0.5, 2.0, FAUNA_MOTION_STEP,
		_fauna_separation_label, 4, FAUNA_VALUE_LABEL_W)
	_bind_fauna_slider(_fauna_separation_slider, 0.5, 2.0,
		func(v: float) -> void:
			TankConfig.fauna_separation_mult = v
			_fauna_separation_label.text = _fauna_separation_caption(v))
	_curate_control(_fauna_separation_slider, "fauna_separation_mult")
	_fauna_pulse_check = CheckBox.new()
	_fauna_pulse_check.text = tr("School breathing pulse (synchronized tighten/loosen)")
	_fauna_pulse_check.toggled.connect(func(v):
		TankConfig.fauna_school_pulse_enabled = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_fauna).add_child(_fauna_pulse_check)
	_curate_control(_fauna_pulse_check, "fauna_school_pulse_enabled")
	_fauna_pulse_amp_label = Label.new()
	_fauna_pulse_amp_slider = PanelTheme.add_slider_row(
		vbox_fauna, "Pulse amplitude", 0.0, 0.3, 0.01, _fauna_pulse_amp_label)
	_fauna_pulse_amp_slider.value_changed.connect(func(v):
		TankConfig.fauna_school_pulse_amplitude = v
		_fauna_pulse_amp_label.text = "%.2f" % v
		TankConfig.request_save_to_disk())
	_curate_control(_fauna_pulse_amp_slider, "fauna_school_pulse_amplitude")

	_add_section(vbox_fauna, "Movement")
	var fauna_move_hint := PanelTheme.make_description()
	fauna_move_hint.text = tr("Wander and speed use four preset steps each — each notch should look clearly different in the tank.")
	_row_host(vbox_fauna).add_child(fauna_move_hint)
	_fauna_wander_label = Label.new()
	_fauna_wander_slider = PanelTheme.add_slider_row(
		vbox_fauna, "Wander / roam", 0.0, 2.0, FAUNA_MOTION_STEP,
		_fauna_wander_label, 5, FAUNA_VALUE_LABEL_W)
	_bind_fauna_slider(_fauna_wander_slider, 0.0, 2.0,
		func(v: float) -> void:
			TankConfig.fauna_wander_mult = v
			_fauna_wander_label.text = _fauna_wander_caption(v))
	_curate_control(_fauna_wander_slider, "fauna_wander_mult")
	_fauna_speed_label = Label.new()
	_fauna_speed_slider = PanelTheme.add_slider_row(
		vbox_fauna, "Swim speed", 0.5, 2.0, FAUNA_MOTION_STEP,
		_fauna_speed_label, 4, FAUNA_VALUE_LABEL_W)
	_bind_fauna_slider(_fauna_speed_slider, 0.5, 2.0,
		func(v: float) -> void:
			TankConfig.fauna_speed_mult = v
			_fauna_speed_label.text = _fauna_speed_caption(v))
	_curate_control(_fauna_speed_slider, "fauna_speed_mult")

	_add_section(vbox_fauna, "Murmuration tuning")
	var motion_hint := PanelTheme.make_description()
	motion_hint.text = tr("Wave speed and flank bias shape how turns travel through schools. Applies live.")
	_row_host(vbox_fauna).add_child(motion_hint)
	_motion_wave_label = Label.new()
	_motion_wave_slider = PanelTheme.add_slider_row(
		vbox_fauna, "Manoeuvre wave speed", 2.0, 12.0, 0.25, _motion_wave_label)
	_motion_wave_slider.value_changed.connect(func(v):
		TankConfig.motion_wave_speed = v
		_motion_wave_label.text = "%.1f" % v
		TankConfig.request_save_to_disk())
	_curate_control(_motion_wave_slider, "motion_wave_speed")
	_motion_flank_label = Label.new()
	_motion_flank_slider = PanelTheme.add_slider_row(
		vbox_fauna, "Flank coupling", 0.0, 1.2, 0.05, _motion_flank_label)
	_motion_flank_slider.value_changed.connect(func(v):
		TankConfig.motion_flank_bias = v
		_motion_flank_label.text = "%.2f" % v
		TankConfig.request_save_to_disk())
	_curate_control(_motion_flank_slider, "motion_flank_bias")
	_motion_decay_label = Label.new()
	_motion_decay_slider = PanelTheme.add_slider_row(
		vbox_fauna, "Agitation decay", 0.8, 6.0, 0.1, _motion_decay_label)
	_motion_decay_slider.value_changed.connect(func(v):
		TankConfig.motion_agitation_decay = v
		_motion_decay_label.text = "%.1f" % v
		TankConfig.request_save_to_disk())
	_curate_control(_motion_decay_slider, "motion_agitation_decay")

	_add_section(vbox_fauna, "Social reactions")
	_fauna_mourning_check = CheckBox.new()
	_fauna_mourning_check.text = tr("Mourning behavior after deaths (school tightens + slows)")
	_fauna_mourning_check.toggled.connect(func(v):
		TankConfig.fauna_mourning_enabled = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_fauna).add_child(_fauna_mourning_check)
	_curate_control(_fauna_mourning_check, "fauna_mourning_enabled")
	_fauna_glance_check = CheckBox.new()
	_fauna_glance_check.text = tr("Player attention (bold fish drift toward camera stare)")
	_fauna_glance_check.toggled.connect(func(v):
		TankConfig.fauna_player_glance_enabled = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_fauna).add_child(_fauna_glance_check)
	_curate_control(_fauna_glance_check, "fauna_player_glance_enabled")


func _build_accessibility_tab(vbox_access: VBoxContainer, vbox_adv: VBoxContainer) -> void:
	# -- Accessibility tab --
	_add_section(vbox_access, "Reading and motion")
	_reduced_motion_check = CheckBox.new()
	_reduced_motion_check.text = tr("Reduced motion (less sway, pulse, auto-orbit)")
	_reduced_motion_check.tooltip_text = tr("Turns off school pulse, plant sway, and cinematic auto-orbit.")
	_reduced_motion_check.toggled.connect(func(v):
		TankConfig.reduced_motion = v
		if not v and bool(TankConfig.calm_mode):
			TankConfig.calm_mode = false
			if _calm_check != null:
				_calm_check.set_pressed_no_signal(false)
		TankConfig.request_save_to_disk())
	_calm_check = CheckBox.new()
	_calm_check.text = tr("Calm")
	_calm_check.tooltip_text = tr("Reduced motion, no moment camera, and fewer toasts. One switch.")
	_calm_check.button_pressed = bool(TankConfig.calm_mode)
	_calm_check.toggled.connect(_on_calm_toggled)
	_row_host(vbox_access).add_child(_calm_check)
	_curate_control(_calm_check, "calm_mode")
	var stir_easy := CheckBox.new()
	stir_easy.text = tr("Stir without Ctrl")
	stir_easy.tooltip_text = tr("Drag in open water stirs even without holding Ctrl.")
	stir_easy.button_pressed = bool(TankConfig.stir_easy)
	stir_easy.toggled.connect(func(v: bool) -> void:
		TankConfig.stir_easy = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(stir_easy)
	_row_host(vbox_access).add_child(_reduced_motion_check)
	_curate_control(_reduced_motion_check, "reduced_motion")
	_high_contrast_check = CheckBox.new()
	_high_contrast_check.text = tr("High contrast")
	_high_contrast_check.tooltip_text = tr("Black panels and white type.")
	_high_contrast_check.button_pressed = bool(TankConfig.high_contrast)
	_high_contrast_check.toggled.connect(func(v: bool) -> void:
		TankConfig.high_contrast = v
		PanelTheme.apply_contrast(v, get_tree().root)
		TankConfig.request_save_to_disk())
	_row_host(vbox_access).add_child(_high_contrast_check)
	_add_section(vbox_access, "Color vision")
	_colorblind_option = OptionButton.new()
	_colorblind_option.add_item(tr("Standard palette"), 0)
	_colorblind_option.add_item(tr("Protanopia-friendly"), 1)
	_colorblind_option.add_item(tr("Deuteranopia-friendly"), 2)
	_colorblind_option.add_item(tr("Tritanopia-friendly"), 3)
	_colorblind_option.tooltip_text = tr(
		"Remaps the pixel palette for common color-vision differences.")
	_colorblind_option.item_selected.connect(_on_colorblind_option_selected)
	_row_host(vbox_access).add_child(_colorblind_option)
	var colorblind_desc := PanelTheme.make_description()
	colorblind_desc.text = tr(
		"Fish and plants keep their hues relative to each other — only the on-screen palette shifts.")
	_row_host(vbox_access).add_child(colorblind_desc)
	var render_polish_link := PanelTheme.make_chip_button(tr("Render → Pixel-art polish"))
	render_polish_link.pressed.connect(_open_render_polish_link)
	_row_host(vbox_access).add_child(render_polish_link)
	_minimal_hud_check = CheckBox.new()
	_minimal_hud_check.text = tr("Minimal HUD")
	_minimal_hud_check.tooltip_text = tr("Hide the HUD until the pointer is at the screen edge.")
	_minimal_hud_check.button_pressed = bool(TankConfig.minimal_hud)
	_minimal_hud_check.toggled.connect(func(v: bool) -> void:
		TankConfig.minimal_hud = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_access).add_child(_minimal_hud_check)
	var idle_tour := CheckBox.new()
	idle_tour.name = "IdleCinemaTour"
	idle_tour.text = tr("Idle cinema tour")
	idle_tour.tooltip_text = tr("After you leave the tank alone, play a slow tour of push, follow, and wide shots.")
	idle_tour.toggled.connect(func(v: bool):
		TankConfig.idle_cinema_tour = v
		TankConfig.request_save_to_disk())
	idle_tour.button_pressed = bool(TankConfig.idle_cinema_tour)
	_row_host(vbox_adv).add_child(idle_tour)
	var stir_drag := CheckBox.new()
	stir_drag.text = tr("Stir with drag")
	stir_drag.tooltip_text = tr("Hold Ctrl and drag through open water to push the current. On a touch screen, one finger in open water stirs and the glass edge still orbits.")
	stir_drag.toggled.connect(func(v: bool):
		TankConfig.stir_with_drag = v
		TankConfig.request_save_to_disk())
	stir_drag.button_pressed = bool(TankConfig.stir_with_drag)
	_row_host(vbox_adv).add_child(stir_drag)
	_moments_camera_check = CheckBox.new()
	_moments_camera_check.text = tr("Moment camera")
	_moments_camera_check.tooltip_text = tr("The first dawn, the first fry, and the first flower may ease the camera. The tour still has its own switch.")
	_moments_camera_check.toggled.connect(func(v: bool):
		TankConfig.moments_camera = v
		if v and bool(TankConfig.calm_mode):
			TankConfig.calm_mode = false
			if _calm_check != null:
				_calm_check.set_pressed_no_signal(false)
		TankConfig.request_save_to_disk())
	_moments_camera_check.button_pressed = bool(TankConfig.moments_camera)
	_row_host(vbox_adv).add_child(_moments_camera_check)
	_curate_control(_moments_camera_check, "moments_camera")
	var season_pin := OptionButton.new()
	for season_name in ["auto", "winter", "spring", "summer", "autumn"]:
		season_pin.add_item(season_name)
	season_pin.tooltip_text = tr("Pin a season, or leave it on auto to follow the date. South of the equator flips the year.")
	var hemi := CheckBox.new()
	hemi.text = tr("Southern hemisphere")
	hemi.button_pressed = int(TankConfig.season_hemisphere) < 0
	hemi.toggled.connect(func(v: bool) -> void:
		TankConfig.season_hemisphere = -1 if v else 1
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(hemi)
	var pin_now: String = String(TankConfig.season_pin)
	for i in season_pin.item_count:
		if season_pin.get_item_text(i) == pin_now:
			season_pin.select(i)
	season_pin.item_selected.connect(func(idx: int) -> void:
		TankConfig.season_pin = season_pin.get_item_text(idx)
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(season_pin)
	var calendar_on := CheckBox.new()
	calendar_on.text = tr("Calendar")
	calendar_on.tooltip_text = tr("Moons, solstices, a spring week of flowers, and birthdays. Nothing is taken away when a day passes.")
	calendar_on.button_pressed = bool(TankConfig.calendar_enabled)
	calendar_on.toggled.connect(func(v: bool) -> void:
		TankConfig.calendar_enabled = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(calendar_on)
	var winter_on := CheckBox.new()
	winter_on.text = tr("Winter lights")
	winter_on.button_pressed = bool(TankConfig.winter_lights)
	winter_on.toggled.connect(func(v: bool) -> void:
		TankConfig.winter_lights = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(winter_on)
	_quiet_magic_check = CheckBox.new()
	_quiet_magic_check.text = tr("Quiet magic (glimmer, glitter, petals)")
	_quiet_magic_check.tooltip_text = tr("Small sparks at golden hour, when a school turns, and when fry are born. Stays off if reduced motion is on.")
	_quiet_magic_check.toggled.connect(func(v):
		TankConfig.quiet_magic = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(_quiet_magic_check)
	_particle_label = Label.new()
	_particle_slider = PanelTheme.add_slider_row(
		vbox_adv, "Particles", 0.0, 1.5, 0.05, _particle_label)
	_particle_slider.tooltip_text = tr("How many specks, motes and ribbons. 1 is the usual tank. 0 hides them.")
	_particle_slider.value = float(TankConfig.particle_scale)
	_particle_label.text = "%.2f" % float(TankConfig.particle_scale)
	_particle_slider.value_changed.connect(func(v: float) -> void:
		TankConfig.particle_scale = v
		_particle_label.text = "%.2f" % v
		TankConfig.request_save_to_disk()
		var live: Node = get_tree().current_scene if get_tree() != null else null
		if live != null and live.has_method("_apply_battery_saver_visuals"):
			live.call("_apply_battery_saver_visuals"))
	_curate_control(_particle_slider, "particle_scale")
	_crystal_glass_check = CheckBox.new()
	_crystal_glass_check.text = tr("Crystal glass (no green edge)")
	_crystal_glass_check.tooltip_text = tr(
		"Low-iron glass. The pane edges lose the green tint of ordinary tank glass. Applies live.")
	_crystal_glass_check.toggled.connect(func(v):
		TankConfig.crystal_glass = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(_crystal_glass_check)
	_curate_control(_crystal_glass_check, "crystal_glass")
	_acrylic_check = CheckBox.new()
	_acrylic_check.text = tr("Acrylic tank")
	_acrylic_check.tooltip_text = tr(
		"The panes bow a little and the edges go warm instead of green. Applies live.")
	_acrylic_check.toggled.connect(func(v: bool) -> void:
		TankConfig.acrylic_tank = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(_acrylic_check)
	_curate_control(_acrylic_check, "acrylic_tank")
	_lily_pipes_check = CheckBox.new()
	_lily_pipes_check.text = tr("Lily pipes (clear glass filter)")
	_lily_pipes_check.tooltip_text = tr("Replaces the dark filter pipes with pale glass. Shows on the next tank build.")
	_lily_pipes_check.toggled.connect(func(v):
		TankConfig.lily_pipes = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(_lily_pipes_check)
	_curate_control(_lily_pipes_check, "lily_pipes")
	_keeper_reflection_check = CheckBox.new()
	_keeper_reflection_check.text = tr("Keeper on the glass")
	_keeper_reflection_check.tooltip_text = tr("A faint dark shape on the front pane when the room is lit. Off by default.")
	_keeper_reflection_check.toggled.connect(func(v):
		TankConfig.keeper_reflection = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(_keeper_reflection_check)
	_glass_reflection_label = Label.new()
	_glass_reflection_slider = PanelTheme.add_slider_row(
		vbox_adv, "Glass reflection", 0.0, 1.5, 0.05, _glass_reflection_label)
	_glass_reflection_slider.value_changed.connect(func(v: float):
		TankConfig.glass_reflection = v
		_glass_reflection_label.text = "%d%%" % int(round(v * 100.0))
		TankConfig.request_save_to_disk())
	var font_desc := PanelTheme.make_description()
	font_desc.text = tr("Reopen panels after changing font size.")
	_row_host(vbox_access).add_child(font_desc)
	_ui_font_scale_label = Label.new()
	_ui_font_scale_slider = PanelTheme.add_slider_row(
		vbox_access, "UI font scale", 0.8, 1.5, 0.05, _ui_font_scale_label)
	_ui_font_scale_slider.value_changed.connect(func(v: float):
		TankConfig.ui_font_scale = v
		_ui_font_scale_label.text = "%.0f%%" % (v * 100.0)
		TankConfig.request_save_to_disk())


func _build_advanced_tab(vbox_adv: VBoxContainer) -> void:
	_add_section(vbox_adv, "Automation")
	_auto_respawn_check = CheckBox.new()
	_auto_respawn_check.text = tr("Auto-respawn when tank is empty (~6 fish + cleanup crew)")
	_auto_respawn_check.toggled.connect(func(v):
		TankConfig.auto_respawn_fauna = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(_auto_respawn_check)
	_curate_control(_auto_respawn_check, "auto_respawn_fauna")

	_auto_feed_check = CheckBox.new()
	_auto_feed_check.text = tr("Auto-feed (screensaver mode — simulates ⌘+click feeding)")
	_auto_feed_check.toggled.connect(func(v):
		TankConfig.auto_feed_fauna = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(_auto_feed_check)
	_curate_control(_auto_feed_check, "auto_feed_fauna")
	_guardian_autofeed_check = CheckBox.new()
	_guardian_autofeed_check.text = tr("Guardian may turn on auto-feed when starving")
	_guardian_autofeed_check.button_pressed = TankConfig.guardian_may_enable_autofeed
	_guardian_autofeed_check.toggled.connect(func(v):
		TankConfig.guardian_may_enable_autofeed = v
		TankConfig.request_save_to_disk())
	_row_host(vbox_adv).add_child(_guardian_autofeed_check)
	_curate_control(_guardian_autofeed_check, "guardian_may_enable_autofeed")

	_add_section(vbox_adv, "Sound")
	var sound_hint := PanelTheme.make_description()
	sound_hint.text = tr("Enable sound and mix layers in Sound Studio (Look → Sound, or M).")
	_row_host(vbox_adv).add_child(sound_hint)
	_sound_studio_btn = PanelTheme.make_primary_button("Open Sound Studio…")
	_sound_studio_btn.pressed.connect(_open_sound_studio)
	_row_host(vbox_adv).add_child(_sound_studio_btn)

	# Performance / battery. Surfaced everywhere but most relevant on mobile.
	# Battery Saver forces fps_cap to 30 and reduces visual overhead; the
	# user can also pick a specific cap (Off / 30 / 60 / 120) for finer
	# control. Saved via TankConfig so it persists across sessions and is
	# applied at scene-load by main._apply_fps_cap().
	_add_section(vbox_adv, "Performance")
	_battery_saver_check = CheckBox.new()
	_battery_saver_check.text = tr("Battery saver (caps at 30fps, lighter visuals)")
	_battery_saver_check.toggled.connect(func(v):
		TankConfig.battery_saver = v
		if v:
			var cur_cap: int = int(TankConfig.fps_cap)
			if cur_cap != 30:
				_fps_cap_before_battery = cur_cap
			TankConfig.fps_cap = 30
			_select_fps_option(30)
		else:
			TankConfig.fps_cap = _fps_cap_before_battery
			_select_fps_option(int(TankConfig.fps_cap))
		TankConfig.request_save_to_disk()
		_apply_fps_cap_live()
		# Live-apply the visual side too — the main scene owns the display
		# ShaderMaterial. Without this the toggle would only take effect
		# after a scene reload.
		var main: Node = get_tree().current_scene
		if main != null and main.has_method("_apply_battery_saver_visuals"):
			main._apply_battery_saver_visuals())
	_row_host(vbox_adv).add_child(_battery_saver_check)
	_curate_control(_battery_saver_check, "battery_saver")
	_fps_cap_option = PanelTheme.add_dropdown_row(_row_host(vbox_adv), "Frame rate cap")
	for entry in [
			{"label": "Uncapped", "value": 0},
			{"label": "30 fps (best battery)", "value": 30},
			{"label": "60 fps", "value": 60},
			{"label": "120 fps (high-refresh)", "value": 120},
		]:
		_fps_cap_option.add_item(String(entry["label"]))
		_fps_cap_option.set_item_metadata(_fps_cap_option.item_count - 1, int(entry["value"]))
	_fps_cap_option.item_selected.connect(func(idx):
		var v: int = int(_fps_cap_option.get_item_metadata(idx))
		TankConfig.fps_cap = v
		if v != 30:
			_fps_cap_before_battery = v
		# Choosing anything other than 30 implicitly turns battery saver off.
		if v != 30 and bool(TankConfig.battery_saver):
			TankConfig.battery_saver = false
			_battery_saver_check.set_pressed_no_signal(false)
		TankConfig.request_save_to_disk()
		_apply_fps_cap_live())
	_curate_control(_fps_cap_option, "fps_cap")

	# --- Settings verbosity (BROAD_DIRECTIONS #18) ---
	# TankConfig carries 284 properties, of which only 19 are first-session
	# essentials and 32 are not settings at all (persisted state / save
	# bookkeeping). This lets the screen admit that instead of presenting
	# everything at once. ConfigCuration owns the classification; the gate
	# in smoke_config_curation.gd keeps it honest as knobs are added.
	_add_section(vbox_adv, "Settings detail")
	var mode_hint := PanelTheme.make_description()
	var _cc: Dictionary = ConfigCuration.summary()
	mode_hint.text = (
		"%d settings across %d properties. Simple shows the %d that matter "
		% [int(_cc["settings"]), int(_cc["total"]),
			ConfigCuration.properties_in_tier(ConfigCuration.TIER_ESSENTIAL).size()]
		+ "first; Expert adds debug knobs. Nothing is removed — only hidden."
	)
	_row_host(vbox_adv).add_child(mode_hint)
	_settings_mode_option = PanelTheme.add_dropdown_row(_row_host(vbox_adv), "Detail level")
	for entry in [
			{"label": "Simple", "value": ConfigCuration.MODE_SIMPLE},
			{"label": "Advanced", "value": ConfigCuration.MODE_ADVANCED},
			{"label": "Expert", "value": ConfigCuration.MODE_EXPERT},
		]:
		_settings_mode_option.add_item(String(entry["label"]))
		_settings_mode_option.set_item_metadata(
			_settings_mode_option.item_count - 1, String(entry["value"]))
	_sync_settings_mode()
	_settings_mode_option.item_selected.connect(func(idx):
		TankConfig.settings_mode = String(_settings_mode_option.get_item_metadata(idx))
		TankConfig.request_save_to_disk()
		_apply_detail_mode())
	_curate_control(_settings_mode_option, "settings_mode")

	# --- Language (BROAD_DIRECTIONS #14) ---
	_add_section(vbox_adv, tr("Language"))
	var lang_hint := PanelTheme.make_description()
	lang_hint.text = tr(
		"Pseudolocale renders every translated string in brackets with accents. "
		+ "Anything still in plain English was never wrapped for translation, "
		+ "and anything clipped will not survive a real one."
	)
	_row_host(vbox_adv).add_child(lang_hint)
	_locale_option = PanelTheme.add_dropdown_row(_row_host(vbox_adv), tr("Language"))
	var i18n: Node = AppServices.localization()
	if i18n != null:
		for entry in i18n.available_locales():
			_locale_option.add_item(String(entry["label"]))
			_locale_option.set_item_metadata(
				_locale_option.item_count - 1, String(entry["code"]))
	_sync_locale_option()
	_locale_option.item_selected.connect(func(idx):
		var code: String = String(_locale_option.get_item_metadata(idx))
		TankConfig.locale = code
		TankConfig.request_save_to_disk()
		var svc: Node = AppServices.localization()
		if svc != null:
			svc.set_locale(code))

	# --- Sharing (BROAD_DIRECTIONS #19) ---
	_add_section(vbox_adv, "Share this tank")
	var share_hint := PanelTheme.make_description()
	share_hint.text = (
		"Copies a code carrying this tank's seed and setup. Photos (F12) are "
		+ "saved as postcards with the seed burned in, plus a .txt sidecar "
		+ "holding the code."
	)
	_row_host(vbox_adv).add_child(share_hint)
	var share_btn := PanelTheme.make_secondary_button("Copy tank code")
	share_btn.pressed.connect(func():
		var m: Node = _main_node()
		if m != null and m.has_method("copy_share_code"):
			m.copy_share_code())
	_row_host(vbox_adv).add_child(share_btn)

	# --- Diagnostics (BROAD_DIRECTIONS #5) ---
	# A player-facing bug-report path: previously there was none, and the
	# game kept no log at all, so "my tank broke" arrived with no evidence.
	_add_section(vbox_adv, "Diagnostics")
	var diag_hint := PanelTheme.make_description()
	diag_hint.text = (
		"Copies build, platform, current tank state and the recent log to "
		+ "your clipboard for a bug report. Nothing is sent anywhere — "
		+ "the game has no telemetry."
	)
	_row_host(vbox_adv).add_child(diag_hint)
	_diag_status = Label.new()
	_diag_status.add_theme_font_size_override("font_size", 11)
	_diag_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diag_status.text = _diag_summary()
	_row_host(vbox_adv).add_child(_diag_status)
	var diag_btn := PanelTheme.make_secondary_button("Copy diagnostics")
	diag_btn.pressed.connect(_on_copy_diagnostics)
	_row_host(vbox_adv).add_child(diag_btn)

	_add_section(vbox_adv, "Reset & clear")
	var reset_clear_hint := PanelTheme.make_description()
	reset_clear_hint.text = tr(
		"These actions change or erase the active tank. You will be asked to confirm.")
	_row_host(vbox_adv).add_child(reset_clear_hint)
	var reset_settings_btn := PanelTheme.make_danger_button(tr("Reset settings to defaults"))
	PanelTheme.bind_destructive_confirm(
		reset_settings_btn,
		self,
		tr("Reset all tank settings to their factory defaults?\nThe scene reloads immediately."),
		tr("Reset"),
		_on_reset_settings_confirmed)
	_row_host(vbox_adv).add_child(reset_settings_btn)
	var clear_save_btn := PanelTheme.make_danger_button(tr("Clear active tank save"))
	PanelTheme.bind_destructive_confirm(
		clear_save_btn,
		self,
		tr("Clear the saved state for this tank slot?\nFish, plants, and layout will be rebuilt on reload."),
		tr("Clear save"),
		_on_clear_active_save_confirmed)
	_row_host(vbox_adv).add_child(clear_save_btn)


func _build_ai_tab(vbox_ai: VBoxContainer) -> void:
	# -- AI tab --
	# Voice first (on-device, private) — separate from optional Ollama names/chronicle.
	_add_section(vbox_ai, "Voice & thoughts (on-device)")
	var voice_desc := PanelTheme.make_description()
	voice_desc.text = (
		"Fish minds always run in the simulation — moods, memory, behavior. "
		+ "This section controls optional text: Guardian diary lines and fish thoughts when you follow them. "
		+ "Nothing leaves your machine.")
	_row_host(vbox_ai).add_child(voice_desc)
	_sentience_voice_off_check = CheckBox.new()
	_sentience_voice_off_check.text = tr("Quiet mode — hide voice text and ambient toasts")
	_sentience_voice_off_check.toggled.connect(_on_sentience_voice_off_toggled)
	_row_host(vbox_ai).add_child(_sentience_voice_off_check)
	_voice_detail_box = VBoxContainer.new()
	_voice_detail_box.add_theme_constant_override("separation", 6)
	_row_host(vbox_ai).add_child(_voice_detail_box)
	_guardian_voice_check = CheckBox.new()
	_guardian_voice_check.text = tr("Guardian voice and local chat")
	_guardian_voice_check.toggled.connect(_on_guardian_voice_toggled)
	_voice_detail_box.add_child(_guardian_voice_check)
	_fish_thought_voice_check = CheckBox.new()
	_fish_thought_voice_check.text = tr("Fish thoughts when following or inspecting")
	_fish_thought_voice_check.toggled.connect(_on_fish_thought_voice_toggled)
	_voice_detail_box.add_child(_fish_thought_voice_check)
	_add_section(vbox_ai, "Keeper ears (local)")
	var keeper_desc := PanelTheme.make_description()
	keeper_desc.text = (
		"Chat needs the on-device model. Your words can affect mood and trust. "
		+ "Gaze and cursor are optional social signals. Mic uses volume only — no speech-to-text.")
	_row_host(vbox_ai).add_child(keeper_desc)
	_keeper_ears_check = CheckBox.new()
	_keeper_ears_check.text = tr("Talk to the tank or a followed fish")
	_keeper_ears_check.toggled.connect(_on_keeper_ears_toggled)
	_row_host(vbox_ai).add_child(_keeper_ears_check)
	_keeper_gaze_check = CheckBox.new()
	_keeper_gaze_check.text = tr("Sustained gaze as social signal")
	_keeper_gaze_check.toggled.connect(_on_keeper_gaze_toggled)
	_row_host(vbox_ai).add_child(_keeper_gaze_check)
	_keeper_mic_check = CheckBox.new()
	_keeper_mic_check.text = tr("Microphone room presence (opt-in)")
	_keeper_mic_check.toggled.connect(_on_keeper_mic_toggled)
	_row_host(vbox_ai).add_child(_keeper_mic_check)
	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 6)
	_voice_detail_box.add_child(lang_row)
	var lang_lbl := Label.new()
	lang_lbl.text = tr("Voice language:")
	lang_lbl.add_theme_font_size_override("font_size", 11)
	lang_row.add_child(lang_lbl)
	_voice_language_option = OptionButton.new()
	_voice_language_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_language_option.add_item("System default", 0)
	_voice_language_option.set_item_metadata(0, "")
	for code in ["en", "es", "fr", "de", "pt", "ja", "ko", "zh"]:
		var label: String = str(MindNarrator.LOCALE_LABELS.get(code, code))
		var idx: int = _voice_language_option.item_count
		_voice_language_option.add_item(label, idx)
		_voice_language_option.set_item_metadata(idx, code)
	_voice_language_option.item_selected.connect(_on_voice_language_selected)
	lang_row.add_child(_voice_language_option)
	var guardian_dl_desc := PanelTheme.make_description()
	guardian_dl_desc.text = tr("Steam builds include the model. Slim builds download once (~250MB, resumable).")
	_voice_detail_box.add_child(guardian_dl_desc)
	_guardian_dl_progress_label = Label.new()
	_guardian_dl_progress_label.add_theme_font_size_override("font_size", 11)
	_guardian_dl_progress_label.add_theme_color_override("font_color", Color8(180, 195, 220))
	_guardian_dl_progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_voice_detail_box.add_child(_guardian_dl_progress_label)
	var guardian_dl_btn := PanelTheme.make_secondary_button("Download Guardian mind")
	guardian_dl_btn.name = "GuardianDownloadBtn"
	guardian_dl_btn.pressed.connect(_on_guardian_download_pressed)
	_voice_detail_box.add_child(guardian_dl_btn)

	_add_section(vbox_ai, "AI Companion (optional Ollama)")
	# Local Ollama bridge. Off ships with the same offline name pool the AI
	# uses as fallback, so toggling this is purely additive — nothing breaks
	# when it's unreachable, players just keep the built-in experience.
	_ai_enabled_check = CheckBox.new()
	_ai_enabled_check.text = tr("Enable AI (local Ollama)")
	_ai_enabled_check.toggled.connect(_on_ai_enabled_toggled)
	_row_host(vbox_ai).add_child(_ai_enabled_check)
	_curate_control(_ai_enabled_check, "ai_enabled")
	var ai_desc := PanelTheme.make_description()
	ai_desc.text = (
		"Optional generative AI (local only): fish names, moods, and tank "
		+ "chronicle lines via Ollama and/or the built-in Guardian model. "
		+ "Nothing is sent to a remote server. Disclosed in the Steam Content Survey."
	)
	_row_host(vbox_ai).add_child(ai_desc)
	# Status line — driven by AIDirector.status_summary()
	_ai_status_label = Label.new()
	_ai_status_label.add_theme_font_size_override("font_size", 11)
	_ai_status_label.add_theme_color_override("font_color", Color8(180, 195, 220))
	_ai_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_host(vbox_ai).add_child(_ai_status_label)
	var ai_row1 := HBoxContainer.new()
	ai_row1.add_theme_constant_override("separation", 6)
	_row_host(vbox_ai).add_child(ai_row1)
	var ep_lbl := Label.new()
	ep_lbl.text = tr("Endpoint:")
	ep_lbl.add_theme_font_size_override("font_size", 11)
	ai_row1.add_child(ep_lbl)
	_ai_endpoint_edit = LineEdit.new()
	_ai_endpoint_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_endpoint_edit.placeholder_text = "http://localhost:11434"
	_ai_endpoint_edit.text_changed.connect(_on_ai_endpoint_changed)
	ai_row1.add_child(_ai_endpoint_edit)
	_curate_control(ai_row1, "ai_endpoint")
	var ai_row2 := HBoxContainer.new()
	ai_row2.add_theme_constant_override("separation", 6)
	_row_host(vbox_ai).add_child(ai_row2)
	var md_lbl := Label.new()
	md_lbl.text = tr("Model:")
	md_lbl.add_theme_font_size_override("font_size", 11)
	ai_row2.add_child(md_lbl)
	_ai_model_edit = LineEdit.new()
	_ai_model_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_model_edit.placeholder_text = "qwen2.5:3b"
	_ai_model_edit.text_changed.connect(_on_ai_model_changed)
	ai_row2.add_child(_ai_model_edit)
	_curate_control(ai_row2, "ai_model")
	# Naming theme
	var ai_row3 := HBoxContainer.new()
	ai_row3.add_theme_constant_override("separation", 6)
	_row_host(vbox_ai).add_child(ai_row3)
	var th_lbl := Label.new()
	th_lbl.text = tr("Naming theme:")
	th_lbl.add_theme_font_size_override("font_size", 11)
	ai_row3.add_child(th_lbl)
	_ai_theme_edit = LineEdit.new()
	_ai_theme_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_theme_edit.placeholder_text = "(optional) e.g. Greek gods, trees, planets"
	_ai_theme_edit.text_changed.connect(_on_ai_theme_changed)
	ai_row3.add_child(_ai_theme_edit)
	_curate_control(ai_row3, "ai_naming_theme")
	# Chronicle toggle
	_ai_chronicle_check = CheckBox.new()
	_ai_chronicle_check.text = tr("Write tank chronicle (ambient sentences)")
	_ai_chronicle_check.toggled.connect(_on_ai_chronicle_toggled)
	_row_host(vbox_ai).add_child(_ai_chronicle_check)
	_curate_control(_ai_chronicle_check, "ai_chronicle")
	_add_section(vbox_ai, "Advanced: HTTP fallback (optional)")
	var embedded_desc := PanelTheme.make_description()
	embedded_desc.text = tr("Only if you run a separate /api/generate server. Normal play uses the built-in model above.")
	_row_host(vbox_ai).add_child(embedded_desc)
	_ai_embedded_check = CheckBox.new()
	_ai_embedded_check.text = tr("Enable HTTP embedded fallback")
	_ai_embedded_check.toggled.connect(_on_ai_embedded_toggled)
	_row_host(vbox_ai).add_child(_ai_embedded_check)
	_curate_control(_ai_embedded_check, "ai_embedded_enabled")
	var embedded_row := HBoxContainer.new()
	embedded_row.add_theme_constant_override("separation", 6)
	_row_host(vbox_ai).add_child(embedded_row)
	var emb_lbl := Label.new()
	emb_lbl.text = tr("Embedded endpoint:")
	emb_lbl.add_theme_font_size_override("font_size", 11)
	embedded_row.add_child(emb_lbl)
	_ai_embedded_endpoint_edit = LineEdit.new()
	_ai_embedded_endpoint_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_embedded_endpoint_edit.placeholder_text = "http://127.0.0.1:8080"
	_ai_embedded_endpoint_edit.text_changed.connect(_on_ai_embedded_endpoint_changed)
	embedded_row.add_child(_ai_embedded_endpoint_edit)
	_curate_control(embedded_row, "ai_embedded_endpoint")
	var embedded_row2 := HBoxContainer.new()
	embedded_row2.add_theme_constant_override("separation", 6)
	_row_host(vbox_ai).add_child(embedded_row2)
	var emb_md := Label.new()
	emb_md.text = tr("Embedded model:")
	emb_md.add_theme_font_size_override("font_size", 11)
	embedded_row2.add_child(emb_md)
	_ai_embedded_model_edit = LineEdit.new()
	_ai_embedded_model_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_embedded_model_edit.placeholder_text = "Qwen2.5-0.5B-Instruct-Q4_K_M"
	_ai_embedded_model_edit.text_changed.connect(_on_ai_embedded_model_changed)
	embedded_row2.add_child(_ai_embedded_model_edit)
	_curate_control(embedded_row2, "ai_embedded_model")
	var ai_btn_row := HBoxContainer.new()
	ai_btn_row.add_theme_constant_override("separation", 6)
	_row_host(vbox_ai).add_child(ai_btn_row)
	var test_btn := PanelTheme.make_secondary_button("Test connection")
	test_btn.pressed.connect(_on_ai_test_pressed)
	ai_btn_row.add_child(test_btn)
	# "Use installed" auto-substitutes a sensible model from whatever the
	# user already has pulled. Removes the friction of typing model names
	# or downloading new ones when their Ollama already has llama3/qwen/etc.
	var pick_btn := PanelTheme.make_secondary_button("Use installed model")
	pick_btn.pressed.connect(_on_ai_pick_installed)
	ai_btn_row.add_child(pick_btn)
	var onboard_btn := PanelTheme.make_secondary_button("Install Ollama…")
	onboard_btn.pressed.connect(_on_ai_onboard_pressed)
	ai_btn_row.add_child(onboard_btn)



# Header × / Escape-equivalent: drop staged stocking edits and hide.
func _close_panel() -> void:
	_revert_staged_stocking()
	# Live Fauna / automation / AI edits queue a coalesced save; flush so
	# Esc after a live edit cannot lose the change on quit.
	TankConfig.flush_pending_settings()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _new_settings_tab(tabs: TabContainer, spec: Dictionary) -> VBoxContainer:
	var tab_id: String = String(spec.get("id", "tab"))
	var title: String = tr(String(spec.get("title", tab_id)))
	var icon_id: String = String(spec.get("icon", ""))
	var host := Control.new()
	host.name = tab_id
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(host)
	var tab_idx := tabs.get_tab_count() - 1
	tabs.set_tab_title(tab_idx, title)
	tabs.set_tab_metadata(tab_idx, tab_id)
	if icon_id != "" and UiNavIcons.has(icon_id):
		tabs.set_tab_icon(tab_idx, UiNavIcons.texture(icon_id))
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	host.add_child(scroll)
	PanelTheme.attach_list_fades(host)
	var vbox := VBoxContainer.new()
	vbox.set_meta("settings_tab_id", tab_id)
	vbox.add_theme_constant_override("separation", 8)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)
	return vbox


func _snap_fauna(v: float, lo: float, hi: float) -> float:
	return clampf(snapped(v, FAUNA_MOTION_STEP), lo, hi)


func _bind_fauna_slider(slider: HSlider, lo: float, hi: float, setter: Callable) -> void:
	slider.value_changed.connect(func(v: float) -> void:
		var snapped_v: float = _snap_fauna(v, lo, hi)
		if not is_equal_approx(snapped_v, v):
			slider.set_value_no_signal(snapped_v)
		setter.call(snapped_v)
		TankConfig.request_save_to_disk()
	)


# Tag a control (or its HBox row) for ConfigCuration Detail-level filtering.
func _curate_control(control: Control, prop: String) -> void:
	if control == null or prop == "":
		return
	var row: Control = control
	var parent_n: Node = control.get_parent()
	if parent_n is HBoxContainer:
		row = parent_n as Control
	row.set_meta("config_prop", prop)
	if not _curated_rows.has(row):
		_curated_rows.append(row)


func _apply_detail_mode() -> void:
	var mode: String = String(TankConfig.settings_mode)
	for row in _curated_rows:
		if row == null or not is_instance_valid(row):
			continue
		var prop: String = String(row.get_meta("config_prop", ""))
		if prop == "":
			continue
		row.visible = ConfigCuration.mode_allows(prop, mode)


func _on_calm_toggled(on: bool) -> void:
	TankConfig.calm_mode = on
	if on:
		_pre_calm_reduced_motion = bool(TankConfig.reduced_motion)
		_pre_calm_moments_camera = bool(TankConfig.moments_camera)
		TankConfig.reduced_motion = true
		TankConfig.moments_camera = false
	else:
		TankConfig.reduced_motion = _pre_calm_reduced_motion
		TankConfig.moments_camera = _pre_calm_moments_camera
	if _reduced_motion_check != null:
		_reduced_motion_check.set_pressed_no_signal(bool(TankConfig.reduced_motion))
	if _moments_camera_check != null:
		_moments_camera_check.set_pressed_no_signal(bool(TankConfig.moments_camera))
	TankConfig.request_save_to_disk()


func _fauna_schooling_caption(v: float) -> String:
	match int(round(v / FAUNA_MOTION_STEP)):
		0: return "Loose · %.1f" % v
		1: return "Drift · %.1f" % v
		2: return "Balanced · %.1f" % v
		3: return "Tight · %.1f" % v
		_: return "Dense · %.1f" % v


func _fauna_separation_caption(v: float) -> String:
	match int(round((v - 0.5) / FAUNA_MOTION_STEP)):
		0: return "Close · %.1f" % v
		1: return "Normal · %.1f" % v
		2: return "Roomy · %.1f" % v
		_: return "Wide · %.1f" % v


func _fauna_wander_caption(v: float) -> String:
	match int(round(v / FAUNA_MOTION_STEP)):
		0: return "Cornered · %.1f" % v
		1: return "Home · %.1f" % v
		2: return "Balanced · %.1f" % v
		3: return "Roam · %.1f" % v
		_: return "Explorer · %.1f" % v


func _fauna_speed_caption(v: float) -> String:
	match int(round((v - 0.5) / FAUNA_MOTION_STEP)):
		0: return "Slow · %.1f" % v
		1: return "Natural · %.1f" % v
		2: return "Energetic · %.1f" % v
		_: return "Fast · %.1f" % v


func _row_host(tab: VBoxContainer) -> Node:
	return _fold_row.get(tab, tab)


func _tab_id_for(tab: VBoxContainer) -> String:
	if tab.has_meta("settings_tab_id"):
		return String(tab.get_meta("settings_tab_id"))
	return "settings"


func _section_cfg_key(tab: VBoxContainer, title: String) -> String:
	return "%s/%s" % [_tab_id_for(tab), title]


func _load_section_open(key: String, default_open: bool = true) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_SECTIONS_CFG) != OK:
		return default_open
	return bool(cfg.get_value("sections", key, default_open))


func _save_section_open(key: String, open: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_SECTIONS_CFG)
	cfg.set_value("sections", key, open)
	cfg.save(SETTINGS_SECTIONS_CFG)


func _make_fold_section(tab: VBoxContainer, title: String) -> VBoxContainer:
	tab.add_child(PanelTheme.make_spacer(4))
	var section_root := VBoxContainer.new()
	section_root.add_theme_constant_override("separation", 6)
	section_root.set_meta("search_words", title)
	tab.add_child(section_root)
	var cfg_key := _section_cfg_key(tab, title)
	var start_open := _load_section_open(cfg_key, true)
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
	if title in [
		"Reading and motion",
		"Automation",
		"Performance",
		"Voice & thoughts (on-device)",
		"Keeper ears (local)",
		"AI Companion (optional Ollama)",
		"Advanced: HTTP fallback (optional)",
	]:
		header.set_meta("explore_skip", true)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.visible = start_open
	header.set_meta("fold_body", body)
	section_root.add_child(header)
	section_root.add_child(body)
	header.pressed.connect(func() -> void:
		body.visible = not body.visible
		header.text = ("%s  %s" % ["▼", title]) if body.visible else ("%s  %s" % ["▶", title])
		_save_section_open(cfg_key, body.visible))
	return body


# Fold section header; controls below route through _row_host(tab) until the next section.
func _add_section(parent: Node, label: String) -> void:
	if parent is VBoxContainer:
		var tab := parent as VBoxContainer
		var body := _make_fold_section(tab, label)
		_fold_row[tab] = body
	else:
		parent.add_child(PanelTheme.make_spacer(4))
		var head := PanelTheme.make_section(label)
		head.set_meta("search_words", label)
		parent.add_child(head)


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


func _open_matching_folds(node: Node, q: String) -> void:
	if node is Button and bool(node.get_meta("explore_fold", false)) and node.has_meta("fold_body"):
		var body: CanvasItem = node.get_meta("fold_body") as CanvasItem
		if body != null and _search_hit(body, q):
			body.visible = true
	for child in node.get_children():
		_open_matching_folds(child, q)


func _restore_fold_bodies(node: Node) -> void:
	# ExploreDice also carries explore_fold but has no fold_body — has_meta first
	# (get_meta(..., null) still errors when the key is absent).
	if node is Button and bool(node.get_meta("explore_fold", false)) and node.has_meta("fold_body"):
		var body: CanvasItem = node.get_meta("fold_body") as CanvasItem
		if body != null:
			body.visible = String((node as Button).text).begins_with("▼")
	for child in node.get_children():
		_restore_fold_bodies(child)


func _search_hit(node: Node, q: String) -> bool:
	var blob := ""
	if node.has_meta("search_words"):
		blob += String(node.get_meta("search_words"))
	if node is Button:
		blob += " " + (node as Button).text
	elif node is Label:
		blob += " " + (node as Label).text
	elif node is CheckBox:
		blob += " " + (node as CheckBox).text
	elif node is LineEdit:
		blob += " " + (node as LineEdit).placeholder_text
	elif node is OptionButton:
		var ob := node as OptionButton
		for i in ob.item_count:
			blob += " " + ob.get_item_text(i)
	elif node is RichTextLabel:
		blob += " " + (node as RichTextLabel).get_parsed_text()
	if blob.to_lower().contains(q):
		return true
	for child in node.get_children():
		if _search_hit(child, q):
			return true
	return false


# ---- Density & limits ----------------------------------------------------
#
# Two dials that answer two different questions:
#
#   "How full should a healthy tank be?"  → Density budget (ecology).
#     Scales the soft carrying capacities the sim derives from plant
#     biomass, aeration and volume. Below 1.0 the tank runs pristine and
#     understocked; above 1.0 the player has asked for crowding and the
#     fish accumulate stocking stress for it.
#
#   "How many nodes may ever exist?"      → Hard ceilings (performance).
#     Absolute counts nothing may exceed. These exist so a tank left
#     breeding overnight can't grind the frame rate down.
#
# The captions under each slider spell out the live number for the tank
# as currently sized, because "60 fish" means something very different in
# a nano cube than in a 75-gallon.

# Sliders are built from one table so adding a creature kind is a single
# row here plus a row in TankConfig.POP_CAP_DEFAULTS.
const _DENSITY_ROWS: Array[Dictionary] = [
	{"kind": "fish",       "label": "Fish",        "field": "pop_cap_fish"},
	{"kind": "snail",      "label": "Snails",      "field": "pop_cap_snail"},
	{"kind": "shrimp",     "label": "Shrimp",      "field": "pop_cap_shrimp"},
	{"kind": "plant",      "label": "Plants",      "field": "pop_cap_plant"},
	{"kind": "floater",    "label": "Floaters",    "field": "pop_cap_floater"},
	{"kind": "microfauna", "label": "Microfauna",  "field": "pop_cap_microfauna"},
]

var _density_slider: HSlider = null
var _density_label: Label = null
var _density_caption: Label = null
var _pop_scale_check: CheckBox = null
# kind -> {"slider": HSlider, "value": Label}
var _pop_cap_rows: Dictionary = {}
var _pop_cap_caption: Label = null


func _build_density_section(parent: Node) -> void:
	_add_section(parent, "Density & limits")
	var body := parent
	if parent is VBoxContainer:
		body = _row_host(parent as VBoxContainer)

	var intro := PanelTheme.make_description()
	intro.text = (
		"Density is an ecology dial — it scales how much life the tank's plants, "
		+ "aeration and volume will support. The ceilings below are a hard stop on "
		+ "how many things can ever exist, so a tank left running overnight can't "
		+ "breed itself into a slideshow.")
	body.add_child(intro)

	_density_label = Label.new()
	_density_slider = PanelTheme.add_slider_row(
		body, "Density budget", 0.35, 1.60, 0.05, _density_label, 0, 64.0)
	_density_slider.value_changed.connect(func(v: float):
		TankConfig.density_budget = v
		_refresh_density_readouts()
		TankConfig.request_save_to_disk())

	_density_caption = PanelTheme.make_description()
	body.add_child(_density_caption)

	body.add_child(PanelTheme.make_spacer(4))
	_pop_scale_check = CheckBox.new()
	_pop_scale_check.text = tr("Scale ceilings with tank size")
	_pop_scale_check.tooltip_text = (
		"On: a nano cube gets proportionally lower ceilings than a 75-gallon. "
		+ "Off: every tank uses the raw numbers below.")
	_pop_scale_check.toggled.connect(func(v: bool):
		TankConfig.pop_scale_with_tank = v
		_refresh_density_readouts()
		TankConfig.request_save_to_disk())
	body.add_child(_pop_scale_check)

	for row in _DENSITY_ROWS:
		var kind: String = String(row["kind"])
		var defaults: Dictionary = TankConfig.POP_CAP_DEFAULTS.get(kind, {})
		var value_label := Label.new()
		var slider: HSlider = PanelTheme.add_slider_row(
			body, "Max " + String(row["label"]).to_lower(),
			float(defaults.get("slider_min", 1)),
			float(defaults.get("slider_max", 100)),
			1.0, value_label, 0, 64.0)
		var field: String = String(row["field"])
		slider.value_changed.connect(func(v: float):
			TankConfig.set(field, int(v))
			_refresh_density_readouts()
			TankConfig.request_save_to_disk())
		_pop_cap_rows[kind] = {"slider": slider, "value": value_label}

	_pop_cap_caption = PanelTheme.make_description()
	body.add_child(_pop_cap_caption)

	_sync_density_controls()


# Push TankConfig → widgets. Called on open and after reset-to-defaults.
func _sync_density_controls() -> void:
	if _density_slider == null:
		return
	_density_slider.set_block_signals(true)
	_density_slider.value = float(TankConfig.density_budget)
	_density_slider.set_block_signals(false)
	if _pop_scale_check != null:
		_pop_scale_check.set_pressed_no_signal(bool(TankConfig.pop_scale_with_tank))
	for row in _DENSITY_ROWS:
		var kind: String = String(row["kind"])
		var widgets: Dictionary = _pop_cap_rows.get(kind, {})
		var slider: HSlider = widgets.get("slider")
		if slider == null:
			continue
		slider.set_block_signals(true)
		slider.value = float(TankConfig.get(String(row["field"])))
		slider.set_block_signals(false)
	_refresh_density_readouts()


# Widgets → captions. The effective numbers depend on tank size, so this
# also has to re-run whenever the shape/size sliders move.
func _refresh_density_readouts() -> void:
	if _density_label == null:
		return
	var d: float = float(TankConfig.density_budget)
	_density_label.text = "%.2f×" % d
	var mood: String = "balanced"
	if d < 0.70:
		mood = "sparse — pristine water, lots of open space"
	elif d < 0.95:
		mood = "understocked — forgiving, slow to foul"
	elif d <= 1.15:
		mood = "balanced — the tuned default"
	elif d <= 1.35:
		mood = "busy — expect stocking stress in a weak tank"
	else:
		mood = "crowded — fish take ongoing stress above capacity"
	if _density_caption != null:
		_density_caption.text = mood

	var ratio: float = TankConfig.tank_volume_ratio()
	var parts: PackedStringArray = PackedStringArray()
	for row in _DENSITY_ROWS:
		var kind: String = String(row["kind"])
		var widgets: Dictionary = _pop_cap_rows.get(kind, {})
		var value_label: Label = widgets.get("value")
		var effective: int = TankConfig.population_hard_cap(kind)
		if value_label != null:
			value_label.text = str(effective)
		parts.append("%s %d" % [String(row["label"]).to_lower(), effective])
	if _pop_cap_caption != null:
		var scale_note: String = "this tank is %.2f× the reference volume" % ratio
		if not bool(TankConfig.pop_scale_with_tank):
			scale_note = "size scaling off — raw numbers apply to every tank"
		_pop_cap_caption.text = ("Effective ceilings (" + scale_note + "): "
			+ ", ".join(parts) + ".")


# ---- Push/pull TankConfig ----

func _pull_from_config() -> void:
	_panel_snapshot = {
		"tank_preset": TankConfig.tank_preset,
		"substrate_type": TankConfig.substrate_type,
	}
	_pending_preset = TankConfig.tank_preset
	_pending_substrate = TankConfig.substrate_type
	# Tank shape dropdown.
	for i in _vessel_option.item_count:
		if _vessel_option.get_item_metadata(i) == TankConfig.vessel_preset:
			_vessel_option.select(i)
			break
	_update_vessel_desc()
	for i in _shape_option.item_count:
		if _shape_option.get_item_metadata(i) == TankConfig.tank_shape:
			_shape_option.select(i)
			break
	if _wood_form_option != null:
		for i in _wood_form_option.item_count:
			if String(_wood_form_option.get_item_metadata(i)) \
					== String(TankConfig.wood_form):
				_wood_form_option.select(i)
				break
	if _new_tank_fit_option != null:
		for i in _new_tank_fit_option.item_count:
			if _new_tank_fit_option.get_item_metadata(i) == TankConfig.new_tank_fit:
				_new_tank_fit_option.select(i)
				break
	# No signal: value_changed -> _on_w() would mark the vessel "custom" and
	# snap the dims to the slider step just because the panel was opened.
	_w_slider.set_value_no_signal(TankConfig.tank_half_w * 2.0)
	_d_slider.set_value_no_signal(TankConfig.tank_half_d * 2.0)
	_h_slider.set_value_no_signal(TankConfig.tank_height)
	_light_height.value = TankConfig.light_height
	_light_size.value = TankConfig.light_size
	_light_volumetric_check.button_pressed = TankConfig.light_volumetric
	if _equipment_in_frame_check != null:
		_equipment_in_frame_check.button_pressed = bool(TankConfig.get("equipment_in_frame"))
	if _music_enabled_check != null:
		_music_enabled_check.button_pressed = TankConfig.music_enabled
	# Pick the fixture option matching current type.
	for i in _light_fixture_option.item_count:
		if _light_fixture_option.get_item_metadata(i) == TankConfig.light_fixture:
			_light_fixture_option.select(i)
			break
	_update_value_labels()
	# Heal legacy save data: if the staged preset forces a substrate (e.g.
	# reef → ocean_sand) but pending substrate doesn't match, fix the staging
	# silently so the UI matches what Apply will build.
	var cur_preset: Dictionary = TankConfig.TANK_PRESETS.get(_pending_preset, {})
	var forced_sub: String = String(cur_preset.get("substrate", ""))
	if forced_sub != "" and TankConfig.SUBSTRATE_PROFILES.has(forced_sub) \
			and _pending_substrate != forced_sub:
		_pending_substrate = forced_sub
	_sync_substrate_dropdown()
	# Aeration.
	for i in _aeration_option.item_count:
		if _aeration_option.get_item_metadata(i) == TankConfig.aeration_type:
			_aeration_option.select(i)
			break
	_aeration_strength.value = TankConfig.aeration_strength
	_aeration_x.value = TankConfig.aeration_x_frac
	_update_aeration_desc()
	_aeration_strength_label.text = "%.2f" % _aeration_strength.value
	_aeration_x_label.text = "%.2f" % _aeration_x.value
	# Sync the environment dropdown to the saved preset.
	if _environment_option != null:
		for i in _environment_option.item_count:
			if _environment_option.get_item_metadata(i) == TankConfig.environment_preset:
				_environment_option.select(i)
	if _weather_option != null:
		for i in _weather_option.item_count:
			if String(_weather_option.get_item_metadata(i)) == TankConfig.window_weather:
				_weather_option.select(i)
	if _backdrop_option != null:
		for i in _backdrop_option.item_count:
			if String(_backdrop_option.get_item_metadata(i)) == TankConfig.tank_background:
				_backdrop_option.select(i)
				break
		_update_environment_desc()
	_auto_respawn_check.button_pressed = TankConfig.auto_respawn_fauna
	_auto_feed_check.button_pressed = TankConfig.auto_feed_fauna
	if _guardian_autofeed_check != null:
		_guardian_autofeed_check.set_pressed_no_signal(
			bool(TankConfig.guardian_may_enable_autofeed))
	if _battery_saver_check != null:
		_battery_saver_check.button_pressed = bool(TankConfig.battery_saver)
	var pull_cap: int = int(TankConfig.fps_cap)
	if pull_cap != 30:
		_fps_cap_before_battery = pull_cap
	if _reduced_motion_check != null:
		_reduced_motion_check.set_pressed_no_signal(bool(TankConfig.reduced_motion))
	if _calm_check != null:
		_calm_check.set_pressed_no_signal(bool(TankConfig.calm_mode))
	if _moments_camera_check != null:
		_moments_camera_check.set_pressed_no_signal(bool(TankConfig.moments_camera))
	if _high_contrast_check != null:
		_high_contrast_check.set_pressed_no_signal(bool(TankConfig.high_contrast))
	_sync_colorblind_option()
	if _minimal_hud_check != null:
		_minimal_hud_check.set_pressed_no_signal(bool(TankConfig.minimal_hud))
	if _quiet_magic_check != null:
		_quiet_magic_check.button_pressed = bool(TankConfig.quiet_magic)
	if _particle_slider != null:
		_particle_slider.set_value_no_signal(float(TankConfig.particle_scale))
	if _particle_label != null:
		_particle_label.text = "%.2f" % float(TankConfig.particle_scale)
	if _crystal_glass_check != null:
		_crystal_glass_check.button_pressed = bool(TankConfig.crystal_glass)
	if _acrylic_check != null:
		_acrylic_check.button_pressed = bool(TankConfig.acrylic_tank)
	if _lily_pipes_check != null:
		_lily_pipes_check.button_pressed = bool(TankConfig.lily_pipes)
	if _keeper_reflection_check != null:
		_keeper_reflection_check.button_pressed = bool(TankConfig.keeper_reflection)
	if _glass_reflection_slider != null:
		_glass_reflection_slider.set_block_signals(true)
		_glass_reflection_slider.value = float(TankConfig.glass_reflection)
		_glass_reflection_slider.set_block_signals(false)
		if _glass_reflection_label != null:
			_glass_reflection_label.text = "%d%%" % int(round(float(TankConfig.glass_reflection) * 100.0))
	if _ui_font_scale_slider != null:
		_ui_font_scale_slider.set_block_signals(true)
		_ui_font_scale_slider.value = float(TankConfig.ui_font_scale)
		_ui_font_scale_slider.set_block_signals(false)
		if _ui_font_scale_label != null:
			_ui_font_scale_label.text = "%.0f%%" % (float(TankConfig.ui_font_scale) * 100.0)
	if _fps_cap_option != null:
		_select_fps_option(int(TankConfig.fps_cap))
	_sync_density_controls()
	if _fauna_schooling_slider != null:
		var school_v: float = _snap_fauna(TankConfig.fauna_schooling_mult, 0.0, 2.0)
		TankConfig.fauna_schooling_mult = school_v
		_fauna_schooling_slider.set_block_signals(true)
		_fauna_schooling_slider.value = school_v
		_fauna_schooling_slider.set_block_signals(false)
		_fauna_schooling_label.text = _fauna_schooling_caption(school_v)
	if _fauna_separation_slider != null:
		var sep_v: float = _snap_fauna(TankConfig.fauna_separation_mult, 0.5, 2.0)
		TankConfig.fauna_separation_mult = sep_v
		_fauna_separation_slider.set_block_signals(true)
		_fauna_separation_slider.value = sep_v
		_fauna_separation_slider.set_block_signals(false)
		_fauna_separation_label.text = _fauna_separation_caption(sep_v)
	if _fauna_pulse_check != null:
		_fauna_pulse_check.button_pressed = TankConfig.fauna_school_pulse_enabled
	if _fauna_pulse_amp_slider != null:
		_fauna_pulse_amp_slider.set_block_signals(true)
		_fauna_pulse_amp_slider.value = TankConfig.fauna_school_pulse_amplitude
		_fauna_pulse_amp_slider.set_block_signals(false)
		_fauna_pulse_amp_label.text = "%.2f" % TankConfig.fauna_school_pulse_amplitude
	if _fauna_wander_slider != null:
		var wander_v: float = _snap_fauna(TankConfig.fauna_wander_mult, 0.0, 2.0)
		TankConfig.fauna_wander_mult = wander_v
		_fauna_wander_slider.set_block_signals(true)
		_fauna_wander_slider.value = wander_v
		_fauna_wander_slider.set_block_signals(false)
		_fauna_wander_label.text = _fauna_wander_caption(wander_v)
	if _fauna_speed_slider != null:
		var speed_v: float = _snap_fauna(TankConfig.fauna_speed_mult, 0.5, 2.0)
		TankConfig.fauna_speed_mult = speed_v
		_fauna_speed_slider.set_block_signals(true)
		_fauna_speed_slider.value = speed_v
		_fauna_speed_slider.set_block_signals(false)
		_fauna_speed_label.text = _fauna_speed_caption(speed_v)
	if _motion_wave_slider != null:
		_motion_wave_slider.set_block_signals(true)
		_motion_wave_slider.value = TankConfig.motion_wave_speed
		_motion_wave_slider.set_block_signals(false)
		_motion_wave_label.text = "%.1f" % TankConfig.motion_wave_speed
	if _motion_flank_slider != null:
		_motion_flank_slider.set_block_signals(true)
		_motion_flank_slider.value = TankConfig.motion_flank_bias
		_motion_flank_slider.set_block_signals(false)
		_motion_flank_label.text = "%.2f" % TankConfig.motion_flank_bias
	if _motion_decay_slider != null:
		_motion_decay_slider.set_block_signals(true)
		_motion_decay_slider.value = TankConfig.motion_agitation_decay
		_motion_decay_slider.set_block_signals(false)
		_motion_decay_label.text = "%.1f" % TankConfig.motion_agitation_decay
	if _fauna_mourning_check != null:
		_fauna_mourning_check.button_pressed = TankConfig.fauna_mourning_enabled
	if _fauna_glance_check != null:
		_fauna_glance_check.button_pressed = TankConfig.fauna_player_glance_enabled
	# Pick the option matching current preset. Block signals so select()
	# can't fire _on_preset and mutate TankConfig while we're syncing UI.
	_preset_option.set_block_signals(true)
	for i in _preset_option.item_count:
		if _preset_option.get_item_metadata(i) == _pending_preset:
			_preset_option.select(i)
			break
	_preset_option.set_block_signals(false)
	_update_preset_desc()
	# CO2 slider
	if _co2_slider != null:
		_co2_slider.set_block_signals(true)
		_co2_slider.value = float(TankConfig.co2_level)
		_co2_slider.set_block_signals(false)
		if _co2_label != null:
			_co2_label.text = "%.2f" % TankConfig.co2_level
	# Light spectrum slider
	if _spectrum_slider != null:
		_spectrum_slider.set_block_signals(true)
		_spectrum_slider.value = float(TankConfig.light_spectrum)
		_spectrum_slider.set_block_signals(false)
		if _spectrum_label != null:
			_spectrum_label.text = "%.2f" % TankConfig.light_spectrum
	if _plant_limit_overlay_check != null:
		_plant_limit_overlay_check.button_pressed = TankConfig.plant_limit_overlay
	if _debug_growth_check != null:
		_debug_growth_check.button_pressed = TankConfig.debug_growth_logging
	# AI Companion widgets
	if _ai_enabled_check != null:
		_ai_enabled_check.set_block_signals(true)
		_ai_enabled_check.button_pressed = TankConfig.ai_enabled
		_ai_enabled_check.set_block_signals(false)
	if _ai_chronicle_check != null:
		_ai_chronicle_check.set_block_signals(true)
		_ai_chronicle_check.button_pressed = TankConfig.ai_chronicle
		_ai_chronicle_check.set_block_signals(false)
	if _ai_embedded_check != null:
		_ai_embedded_check.set_block_signals(true)
		_ai_embedded_check.button_pressed = TankConfig.ai_embedded_enabled
		_ai_embedded_check.set_block_signals(false)
	if _guardian_voice_check != null:
		_guardian_voice_check.set_block_signals(true)
		_guardian_voice_check.button_pressed = TankConfig.guardian_voice_enabled
		_guardian_voice_check.set_block_signals(false)
	if _sentience_voice_off_check != null:
		_sentience_voice_off_check.set_block_signals(true)
		_sentience_voice_off_check.button_pressed = TankConfig.sentience_voice_off
		_sentience_voice_off_check.set_block_signals(false)
	_sync_voice_detail_enabled()
	if _voice_language_option != null:
		_voice_language_option.set_block_signals(true)
		var want: String = String(TankConfig.voice_language)
		for i in _voice_language_option.item_count:
			if String(_voice_language_option.get_item_metadata(i)) == want:
				_voice_language_option.select(i)
				break
		_voice_language_option.set_block_signals(false)
	if _fish_thought_voice_check != null:
		_fish_thought_voice_check.set_block_signals(true)
		_fish_thought_voice_check.button_pressed = TankConfig.fish_thought_voice_enabled
		_fish_thought_voice_check.set_block_signals(false)
	if _keeper_ears_check != null:
		_keeper_ears_check.set_block_signals(true)
		_keeper_ears_check.button_pressed = TankConfig.keeper_ears_enabled
		_keeper_ears_check.set_block_signals(false)
	if _keeper_gaze_check != null:
		_keeper_gaze_check.set_block_signals(true)
		_keeper_gaze_check.button_pressed = TankConfig.keeper_gaze_enabled
		_keeper_gaze_check.set_block_signals(false)
	if _keeper_mic_check != null:
		_keeper_mic_check.set_block_signals(true)
		_keeper_mic_check.button_pressed = TankConfig.keeper_mic_enabled
		_keeper_mic_check.set_block_signals(false)
	if _ai_embedded_endpoint_edit != null:
		_ai_embedded_endpoint_edit.text = TankConfig.ai_embedded_endpoint
	if _ai_embedded_model_edit != null:
		_ai_embedded_model_edit.text = TankConfig.ai_embedded_model
	_sync_guardian_download_button()
	if _ai_endpoint_edit != null:
		_ai_endpoint_edit.text = TankConfig.ai_endpoint
	if _ai_model_edit != null:
		_ai_model_edit.text = TankConfig.ai_model
	if _ai_theme_edit != null:
		_ai_theme_edit.text = TankConfig.ai_naming_theme
	_refresh_ai_status()


func _refresh_ai_status() -> void:
	if _ai_status_label == null:
		return
	var ai := AppServices.ai_director()
	if ai == null:
		_ai_status_label.text = tr("AI Director unavailable.")
	else:
		_ai_status_label.text = String(ai.status_summary())
	_sync_guardian_download_button()
	_sync_guardian_download_progress()


func _sync_guardian_download_progress() -> void:
	if _guardian_dl_progress_label == null:
		return
	var glm := AppServices.guardian_llm()
	if glm == null:
		_guardian_dl_progress_label.text = ""
		return
	var st: String = String(glm.call("status_summary")) if glm.has_method("status_summary") else ""
	if st.to_lower().contains("download"):
		_guardian_dl_progress_label.text = st
	else:
		_guardian_dl_progress_label.text = ""


func _push_ai_to_director() -> void:
	var ai := AppServices.ai_director()
	if ai == null:
		return
	ai.apply_config({
		"ai_enabled": TankConfig.ai_enabled,
		"ai_endpoint": TankConfig.ai_endpoint,
		"ai_model": TankConfig.ai_model,
		"ai_naming_theme": TankConfig.ai_naming_theme,
		"ai_chronicle": TankConfig.ai_chronicle,
		"ai_embedded_enabled": TankConfig.ai_embedded_enabled,
		"ai_embedded_endpoint": TankConfig.ai_embedded_endpoint,
		"ai_embedded_model": TankConfig.ai_embedded_model,
		"guardian_voice_enabled": TankConfig.guardian_voice_enabled,
		"fish_thought_voice_enabled": TankConfig.fish_thought_voice_enabled,
		"sentience_voice_off": TankConfig.sentience_voice_off,
		"voice_language": TankConfig.voice_language,
	})


func _apply_aquascape_template(template_name: String) -> void:
	# Param renamed from `name` (shadows Node.name) so the editor stops
	# flagging this on every reload.
	var world: Node = get_tree().root.find_child("World", true, false)
	if world == null:
		_set_aquascape_feedback("World not found — can't place plants.", false)
		return
	if not world.has_method("apply_aquascape_template"):
		_set_aquascape_feedback("Template support missing — restart the app.", false)
		return
	var planted: int = int(world.apply_aquascape_template(template_name))
	# Force an immediate autosave so the new plants survive the next
	# scene reload (Apply, autosave, tank-switch). Without this, hitting
	# Apply right after templating wipes the plants because save_state
	# hadn't captured them yet.
	var main: Node = get_tree().current_scene
	if main != null and main.has_method("save_active_tank"):
		main.save_active_tank(true)  # skip_thumbnail
	var label: String
	if planted > 0:
		label = "✓ %s template — %d plants added live. Already saved." % [
			template_name.capitalize(), planted]
		_set_aquascape_feedback(label, true)
	else:
		label = "%s template — no plants placed (tank may be full or hardscape missing)." \
			% template_name.capitalize()
		_set_aquascape_feedback(label, false)


func _set_aquascape_feedback(text: String, ok: bool) -> void:
	if _aquascape_feedback == null:
		return
	var col: Color = Color8(150, 230, 150) if ok else Color8(230, 165, 120)
	_aquascape_feedback.add_theme_color_override("font_color", col)
	_aquascape_feedback.text = text


# Human-readable tooltip describing what each template plants. Shown on
# button hover so the player knows the style before committing.
func _aquascape_template_tooltip(template_id: String) -> String:
	match template_id:
		"nature":
			return "Nature aquarium — Monte Carlo carpet (8), Cryptocoryne wendtii (3), Rotala rotundifolia (3), Anubias nana (2), Java fern (1)."
		"iwagumi":
			return "Iwagumi minimalist — Dwarf hairgrass carpet (12), Blyxa japonica (1). Pairs best with a few rocks."
		"dutch":
			return "Dutch street — Crypt wendtii brown (2), Rotala H'ra (4), Ludwigia Super Red (3), Alternanthera reineckii (2), Java fern (1). Red plant heaven."
		"jungle":
			return "Wild jungle — Amazon swords (2), Vallisneria curtain (4), Anubias barteri (3), Dwarf sagittaria (5)."
		"shrimp_tank":
			return "Shrimp playground — Monte Carlo (6), Bucephalandra kedagang (2), Java fern Windelov (1), Anubias petite (2), Christmas moss (3)."
		_:
			return "Aquascape template."


func _on_co2_level_changed(v: float) -> void:
	TankConfig.co2_level = clampf(v, 0.0, 1.0)
	if _co2_label != null:
		_co2_label.text = "%.2f" % v


func _on_light_spectrum_changed(v: float) -> void:
	TankConfig.light_spectrum = clampf(v, 0.0, 1.0)
	if _spectrum_label != null:
		_spectrum_label.text = "%.2f" % v


func _on_ai_enabled_toggled(on: bool) -> void:
	TankConfig.ai_enabled = on
	TankConfig.request_save_to_disk()
	_push_ai_to_director()
	# If the user just turned it on and has never seen the onboarding
	# modal, pop it automatically — saves them hunting for the button.
	if on and not TankConfig.ai_onboarding_seen:
		_on_ai_onboard_pressed()


func _on_ai_chronicle_toggled(on: bool) -> void:
	TankConfig.ai_chronicle = on
	TankConfig.request_save_to_disk()
	_push_ai_to_director()


func _on_ai_embedded_toggled(on: bool) -> void:
	TankConfig.ai_embedded_enabled = on
	TankConfig.request_save_to_disk()
	_push_ai_to_director()


func _on_guardian_download_pressed() -> void:
	TankConfig.guardian_mind_consent = "accepted"
	TankConfig.guardian_voice_enabled = true
	if _guardian_voice_check != null:
		_guardian_voice_check.set_pressed_no_signal(true)
	TankConfig.request_save_to_disk()
	_push_ai_to_director()
	var glm := AppServices.guardian_llm()
	if glm != null and glm.has_method("ensure_boot"):
		glm.call("ensure_boot")
	if glm != null and glm.has_method("begin_load_if_needed"):
		glm.begin_load_if_needed()
	_sync_guardian_download_button()


func _sync_guardian_download_button() -> void:
	var btn := find_child("GuardianDownloadBtn", true, false) as Button
	if btn == null:
		return
	var glm := AppServices.guardian_llm()
	var llm_ready: bool = glm != null and glm.has_method("is_ready") and bool(glm.call("is_ready"))
	var declined: bool = str(TankConfig.guardian_mind_consent) == "declined"
	if glm == null:
		btn.visible = false
		return
	var busy: bool = glm.state in [glm.State.DOWNLOADING, glm.State.LOADING]
	btn.visible = not busy and (declined or not llm_ready)
	btn.text = tr("Enable local model") if glm.has_bundled_model() else tr("Download Guardian mind")


func _on_guardian_voice_toggled(on: bool) -> void:
	if on and TankConfig.sentience_voice_off:
		TankConfig.sentience_voice_off = false
		if _sentience_voice_off_check != null:
			_sentience_voice_off_check.set_pressed_no_signal(false)
		_sync_voice_detail_enabled()
	TankConfig.guardian_voice_enabled = on
	TankConfig.request_save_to_disk()
	_push_ai_to_director()
	var glm := AppServices.guardian_llm()
	if glm != null and on and glm.has_method("ensure_boot"):
		glm.call("ensure_boot")
	if glm != null and on and glm.has_method("begin_load_if_needed"):
		glm.begin_load_if_needed()
	_sync_guardian_download_button()


func _on_fish_thought_voice_toggled(on: bool) -> void:
	if on and TankConfig.sentience_voice_off:
		TankConfig.sentience_voice_off = false
		if _sentience_voice_off_check != null:
			_sentience_voice_off_check.set_pressed_no_signal(false)
		_sync_voice_detail_enabled()
	TankConfig.fish_thought_voice_enabled = on
	TankConfig.request_save_to_disk()
	_push_ai_to_director()


func _on_keeper_ears_toggled(on: bool) -> void:
	TankConfig.keeper_ears_enabled = on
	TankConfig.request_save_to_disk()


func _on_keeper_gaze_toggled(on: bool) -> void:
	TankConfig.keeper_gaze_enabled = on
	TankConfig.request_save_to_disk()


func _on_keeper_mic_toggled(on: bool) -> void:
	TankConfig.keeper_mic_enabled = on
	if not on:
		KeeperInput.set_mic_rms(0.0)
	TankConfig.request_save_to_disk()


func _on_sentience_voice_off_toggled(on: bool) -> void:
	TankConfig.sentience_voice_off = on
	TankConfig.request_save_to_disk()
	_sync_voice_detail_enabled()
	_push_ai_to_director()


func _sync_voice_detail_enabled() -> void:
	var quiet: bool = TankConfig.sentience_voice_off
	if _voice_detail_box != null:
		_voice_detail_box.visible = not quiet
	if _guardian_voice_check != null:
		_guardian_voice_check.disabled = quiet
	if _fish_thought_voice_check != null:
		_fish_thought_voice_check.disabled = quiet
	if _voice_language_option != null:
		_voice_language_option.disabled = quiet


func _on_voice_language_selected(idx: int) -> void:
	if _voice_language_option == null:
		return
	TankConfig.voice_language = String(_voice_language_option.get_item_metadata(idx))
	TankConfig.request_save_to_disk()
	_push_ai_to_director()


func _on_ai_embedded_endpoint_changed(text: String) -> void:
	TankConfig.ai_embedded_endpoint = text.strip_edges()
	TankConfig.request_save_to_disk()
	_push_ai_to_director()


func _on_ai_embedded_model_changed(text: String) -> void:
	TankConfig.ai_embedded_model = text.strip_edges()
	TankConfig.request_save_to_disk()
	_push_ai_to_director()


func _on_ai_endpoint_changed(text: String) -> void:
	TankConfig.ai_endpoint = text.strip_edges()
	TankConfig.request_save_to_disk()
	_push_ai_to_director()


func _on_ai_model_changed(text: String) -> void:
	TankConfig.ai_model = text.strip_edges()
	TankConfig.request_save_to_disk()
	_push_ai_to_director()


func _on_ai_theme_changed(text: String) -> void:
	TankConfig.ai_naming_theme = text.strip_edges()
	TankConfig.request_save_to_disk()
	_push_ai_to_director()


func _on_ai_test_pressed() -> void:
	_push_ai_to_director()
	var ai := AppServices.ai_director()
	if ai != null:
		if not TankConfig.ai_enabled:
			TankConfig.ai_enabled = true
			_ai_enabled_check.button_pressed = true
			TankConfig.request_save_to_disk()
			_push_ai_to_director()
		ai.test_connection()
		_refresh_ai_status()


func _on_ai_pick_installed() -> void:
	# Make sure we have a fresh list, then auto-swap the model field to
	# the best installed candidate. Two-step: if available_models is empty
	# (never tested), fire a test first and re-enter on the connection
	# signal; otherwise pick + apply + re-test immediately.
	var ai := AppServices.ai_director()
	if ai == null:
		return
	if not TankConfig.ai_enabled:
		TankConfig.ai_enabled = true
		_ai_enabled_check.button_pressed = true
		TankConfig.request_save_to_disk()
		_push_ai_to_director()
	if (ai.available_models as PackedStringArray).is_empty():
		# No model list yet — fire a test. The test response will populate
		# available_models; the user can click this button again afterward.
		# We also subscribe one-shot to the signal so the swap happens
		# automatically without a second click.
		_ai_status_label.add_theme_color_override("font_color", Color8(180, 195, 220))
		_ai_status_label.text = tr("Probing Ollama…")
		ai.test_connection()
		if not ai.connection_tested.is_connected(_on_ai_pick_after_probe):
			ai.connection_tested.connect(_on_ai_pick_after_probe, CONNECT_ONE_SHOT)
		return
	_apply_picked_model(ai)


func _on_ai_pick_after_probe(_success: bool, _msg: String) -> void:
	var ai := AppServices.ai_director()
	if ai != null:
		_apply_picked_model(ai)


func _apply_picked_model(ai: Node) -> void:
	var pick: String = String(ai.pick_best_installed_model())
	if pick == "":
		_ai_status_label.add_theme_color_override("font_color", Color8(230, 120, 120))
		_ai_status_label.text = tr("No suitable installed model found. Try `ollama pull qwen2.5:3b` in a terminal.")
		return
	TankConfig.ai_model = pick
	_ai_model_edit.text = pick
	TankConfig.request_save_to_disk()
	_push_ai_to_director()
	ai.test_connection()
	_ai_status_label.add_theme_color_override("font_color", Color8(150, 230, 150))
	_ai_status_label.text = tr("Switched to `%s` and re-testing…") % pick


func _on_ai_onboard_pressed() -> void:
	TankConfig.ai_onboarding_seen = true
	TankConfig.request_save_to_disk()
	# Full-rect modal root so clicks outside cannot orbit the tank.
	var root: Node = get_tree().current_scene
	if root == null:
		return
	if root.get_node_or_null("OllamaOnboardingModal") != null:
		return
	var modal_root := PanelTheme.make_modal_root(root, PanelTheme.Z_GUARDIAN,
			Callable(), PackedStringArray(["Skip"]))
	var overlay: Control = modal_root["overlay"]
	overlay.name = "OllamaOnboardingModal"
	var center: CenterContainer = modal_root["center"]
	var modal: PanelContainer = OllamaOnboarding.new()
	center.add_child(modal)
	if modal.has_signal("closed"):
		modal.closed.connect(func() -> void:
			if is_instance_valid(overlay):
				overlay.queue_free()
			_refresh_ai_status())


func _update_value_labels() -> void:
	_w_label.text = "%.1f" % _w_slider.value
	_d_label.text = "%.1f" % _d_slider.value
	_h_label.text = "%.1f" % _h_slider.value
	_light_height_label.text = "%.1f" % _light_height.value
	_light_size_label.text = "%.2f" % _light_size.value


func _on_light_height(v: float) -> void:
	TankConfig.light_height = v
	_light_height_label.text = "%.1f" % v


func _on_light_size(v: float) -> void:
	TankConfig.light_size = v
	_light_size_label.text = "%.2f" % v


func _on_fixture(idx: int) -> void:
	TankConfig.light_fixture = _light_fixture_option.get_item_metadata(idx)


func _on_volumetric(v: bool) -> void:
	TankConfig.light_volumetric = v


func _on_equipment_in_frame(v: bool) -> void:
	# REAL_TANK_FIDELITY #162 — live toggle; World hides meshes next fidelity tick.
	TankConfig.set("equipment_in_frame", v)
	TankConfig.request_save_to_disk()


func _on_music_enabled(v: bool) -> void:
	TankConfig.music_enabled = v
	# Only flash-mute when turning the score off. Calling silence on enable
	# left the bed at −80 dB until the next ambient tick restored it.
	if v:
		return
	var ml: MainLoop = Engine.get_main_loop()
	if not (ml is SceneTree):
		return
	var scene: Node = (ml as SceneTree).current_scene
	if scene == null:
		return
	var amb: Node = scene.get_node_or_null("AmbientAudio")
	if amb != null and amb.has_method("silence_immediately"):
		amb.silence_immediately()


func _open_sound_studio() -> void:
	var main: Node = get_tree().current_scene
	if main == null:
		return
	if main.has_method("ui_open_side"):
		main.ui_open_side( "sound")


func _update_substrate_desc() -> void:
	var key: String = TankConfig.substrate_type
	var profile: Dictionary = TankConfig.SUBSTRATE_PROFILES.get(key, {})
	_substrate_desc.text = profile.get("description", "")


func _on_w(v: float) -> void:
	TankConfig.tank_half_w = v * 0.5
	TankConfig.vessel_preset = "custom"
	_sync_vessel_dropdown()
	_w_label.text = "%.1f" % v
	# Hard ceilings scale with volume — keep the Density captions honest.
	_refresh_density_readouts()


func _on_d(v: float) -> void:
	TankConfig.tank_half_d = v * 0.5
	TankConfig.vessel_preset = "custom"
	_sync_vessel_dropdown()
	_d_label.text = "%.1f" % v
	# Hard ceilings scale with volume — keep the Density captions honest.
	_refresh_density_readouts()


func _on_h(v: float) -> void:
	TankConfig.tank_height = v
	TankConfig.vessel_preset = "custom"
	_sync_vessel_dropdown()
	_h_label.text = "%.1f" % v
	# Hard ceilings scale with volume — keep the Density captions honest.
	_refresh_density_readouts()


func _on_substrate(idx: int) -> void:
	_pending_substrate = _substrate_option.get_item_metadata(idx)
	_sync_substrate_dropdown()


func _on_aeration(idx: int) -> void:
	TankConfig.aeration_type = _aeration_option.get_item_metadata(idx)
	_update_aeration_desc()
	_sync_aeration_live()


func _sync_aeration_live() -> void:
	var main: Node = get_tree().current_scene
	if main == null:
		return
	var sim: Node = main.get("_sim") if main.get("_sim") != null else null
	if sim != null and sim.has_method("sync_aeration_from_config"):
		sim.sync_aeration_from_config(true)


func _on_vessel(idx: int) -> void:
	var slug: String = _vessel_option.get_item_metadata(idx)
	var old_w: float = TankConfig.tank_half_w
	var old_d: float = TankConfig.tank_half_d
	TankConfig.begin_settings_batch()
	TankConfig.apply_vessel_preset(slug)
	if not is_equal_approx(TankConfig.tank_half_w, old_w) \
			or not is_equal_approx(TankConfig.tank_half_d, old_d):
		TankConfig.rebuild_terrain_on_load = true
	_update_vessel_desc()
	# Push preset dimensions into sliders + shape dropdown without marking custom.
	for i in _shape_option.item_count:
		if _shape_option.get_item_metadata(i) == TankConfig.tank_shape:
			_shape_option.select(i)
			break
	# No signal: value_changed -> _on_w() would mark the vessel "custom" and
	# snap the dims to the slider step just because the panel was opened.
	_w_slider.set_value_no_signal(TankConfig.tank_half_w * 2.0)
	_d_slider.set_value_no_signal(TankConfig.tank_half_d * 2.0)
	_h_slider.set_value_no_signal(TankConfig.tank_height)
	_update_value_labels()
	_refresh_density_readouts()
	TankConfig.end_settings_batch()


func _sync_vessel_dropdown() -> void:
	if _vessel_option == null:
		return
	for i in _vessel_option.item_count:
		if _vessel_option.get_item_metadata(i) == TankConfig.vessel_preset:
			_vessel_option.select(i)
			break
	_update_vessel_desc()


# Describe the vessel the way a shop would: real dimensions, real volume, and
# what it will actually hold. "half_w 8.0" told the player nothing; "75 gallon
# · 48 × 18 × 21 in · holds a community of 36+ small fish" tells them
# everything (tank realism pass — see scripts/tank_spec.gd).
func _update_vessel_desc() -> void:
	var key: String = TankConfig.vessel_preset
	var preset: Dictionary = TankConfig.VESSEL_PRESETS.get(key, {})
	if _vessel_desc == null:
		return
	var lines: Array[String] = []
	# Catalogue vessels quote their nominal size; custom geometry is measured.
	if TankSpec.has_spec(key):
		lines.append("%s  ·  %s"
			% [TankSpec.volume_label(key), TankSpec.dimensions_label(key)])
	else:
		lines.append(TankSpec.measured_label(
			TankConfig.tank_shape, TankConfig.tank_half_w, TankConfig.tank_half_d,
			TankConfig.tank_height, TankConfig.water_surface_fraction))
	var blurb: String = String(preset.get("description", ""))
	if not blurb.is_empty():
		lines.append(blurb)
	lines.append(TankSpec.stocking_hint(
		TankConfig.tank_shape, TankConfig.tank_half_w, TankConfig.tank_half_d,
		TankConfig.tank_height, TankConfig.water_surface_fraction))
	_vessel_desc.text = "\n".join(lines)


func _on_environment(idx: int) -> void:
	TankConfig.begin_settings_batch()
	TankConfig.environment_preset = _environment_option.get_item_metadata(idx)
	_update_environment_desc()
	var suggested: String = TankConfig.suggested_lighting_for_environment(TankConfig.environment_preset)
	if suggested != "" and TankConfig.has_method("apply_lighting_preset"):
		TankConfig.apply_lighting_preset(suggested)
	TankConfig.end_settings_batch()


func _room_swatch(preset: Dictionary, key: String, fallback: Color) -> Color:
	var raw: Variant = preset.get(key, null)
	if raw is Array and (raw as Array).size() >= 3:
		return Color8(int(raw[0]), int(raw[1]), int(raw[2]))
	return fallback


func _select_environment_card(room_id: String) -> void:
	if _environment_option == null:
		return
	for i in _environment_option.item_count:
		if String(_environment_option.get_item_metadata(i)) == room_id:
			_environment_option.select(i)
			return


func _update_environment_desc() -> void:
	var key: String = TankConfig.environment_preset
	var preset: Dictionary = TankConfig.ENVIRONMENT_PRESETS.get(key, {})
	if _environment_desc != null:
		_environment_desc.text = String(preset.get("description", ""))


func _on_aeration_strength(v: float) -> void:
	TankConfig.aeration_strength = v
	_aeration_strength_label.text = "%.2f" % v
	_sync_aeration_live()


func _on_aeration_x(v: float) -> void:
	TankConfig.aeration_x_frac = v
	_aeration_x_label.text = "%.2f" % v


func _update_aeration_desc() -> void:
	var key: String = TankConfig.aeration_type
	var profile: Dictionary = TankConfig.AERATION_PROFILES.get(key, {})
	_aeration_desc.text = profile.get("description", "")


func _on_preset(idx: int) -> void:
	var new_key: String = _preset_option.get_item_metadata(idx)
	_pending_preset = new_key
	# Some presets force a specific substrate (e.g. "reef" → "ocean_sand").
	# Stage that choice so autosave can't desync preset header from fauna.
	var preset: Dictionary = TankConfig.TANK_PRESETS.get(new_key, {})
	var forced: String = String(preset.get("substrate", ""))
	if forced != "" and TankConfig.SUBSTRATE_PROFILES.has(forced):
		_pending_substrate = forced
	_sync_substrate_dropdown()
	_update_preset_desc()
	_update_diet_chart()


# Re-select the substrate dropdown item that matches TankConfig.substrate_type
# AND lock the dropdown if the current preset forces a specific substrate (so
# the user can't pick a conflicting one — they'd need to change preset first).
# Pulled out of _pull_from_config so _on_preset can call it after a cascade.
func _sync_substrate_dropdown() -> void:
	if _substrate_option == null:
		return
	_substrate_option.set_block_signals(true)
	for i in _substrate_option.item_count:
		if _substrate_option.get_item_metadata(i) == _pending_substrate:
			_substrate_option.select(i)
			break
	_substrate_option.set_block_signals(false)
	var preset: Dictionary = TankConfig.TANK_PRESETS.get(_pending_preset, {})
	var forced: String = String(preset.get("substrate", ""))
	_substrate_option.disabled = forced != ""
	# A muted hint reminds the player why the control is locked.
	if _substrate_desc != null:
		if forced != "":
			var preset_label: String = String(preset.get("label", _pending_preset))
			var profile: Dictionary = TankConfig.SUBSTRATE_PROFILES.get(forced, {})
			_substrate_desc.text = tr("%s\n(locked by preset: %s)") % [
				String(profile.get("description", "")),
				preset_label,
			]
		else:
			var cur_profile: Dictionary = TankConfig.SUBSTRATE_PROFILES.get(
				_pending_substrate, {})
			_substrate_desc.text = String(cur_profile.get("description", ""))


func _update_diet_chart() -> void:
	if _diet_chart == null:
		return
	_diet_chart.text = _build_diet_chart()


func _preset_stocking_dict() -> Dictionary:
	var key: String = _pending_preset
	if key == "custom":
		return {
			"glassdart": TankConfig.custom_glassdart_count,
			"mudsifter": TankConfig.custom_mudsifter_count,
			"betta": 1,
			"shrimp": TankConfig.custom_shrimp_count,
		}
	var preset: Dictionary = TankConfig.TANK_PRESETS.get(key, {})
	return preset.get("stocking", {})


func _build_diet_chart() -> String:
	var c_dim := "#9aa8c8"
	var preset_key: String = _pending_preset
	var preset: Dictionary = TankConfig.TANK_PRESETS.get(preset_key, {})
	var stocking: Dictionary = _preset_stocking_dict()

	if preset_key == "empty":
		return "[color=%s]No preset fauna — stock by hand with the Creature Creator.[/color]" % c_dim

	if stocking.is_empty():
		return "[color=%s]This preset spawns no fish. Use the Creature Creator to add fauna.[/color]" % c_dim

	var preset_label: String = String(preset.get("label", preset_key))
	var header: String = "[color=%s]In \"%s\" preset:[/color]" % [c_dim, preset_label]
	return header + "\n" + _format_diet_lines(stocking)


func _format_diet_lines(stocking: Dictionary) -> String:
	# Per-species diet summary for the preset's stocking dict, sorted by
	# water-column position so the eye walks top→bottom of the tank.
	var c_herb := "#86c084"
	var c_omni := "#d6b070"
	var c_carn := "#e07070"
	var c_special := "#e0c060"
	var c_dim := "#9aa8c8"
	var entries: Array = []
	for species_name in stocking.keys():
		if species_name == "shrimp":
			continue
		if not TankConfig.SPECIES_LIBRARY.has(species_name):
			continue
		var entry: Dictionary = TankConfig.SPECIES_LIBRARY[species_name]
		var g: Dictionary = entry.get("genome", {})
		var py: float = float(g.get("preferred_y", 3.5))
		entries.append({
			"label": entry.get("label", species_name),
			"g": g,
			"py": py,
			"count": int(stocking[species_name]),
		})
	entries.sort_custom(func(a, b): return float(a["py"]) > float(b["py"]))

	var lines: Array[String] = []
	for e in entries:
		var count: int = int(e["count"])
		if count <= 0:
			continue
		var label: String = String(e["label"])
		var g: Dictionary = e["g"]
		var py: float = float(e["py"])

		var herb: float = float(g.get("herbivory", 0.0))
		var trophic: String
		if herb >= 0.9:
			trophic = "[color=%s]herbivore[/color]" % c_herb
		elif herb >= 0.4:
			trophic = "[color=%s]omnivore[/color]" % c_omni
		else:
			trophic = "[color=%s]carnivore[/color]" % c_carn

		var habitat: String
		if py >= 4.8:
			habitat = "surface"
		elif py <= 2.5:
			habitat = "bottom"
		else:
			habitat = "mid"

		var sz: float = float(g.get("adult_voxel_scale", 0.18))
		var size_class: String
		if sz < 0.14:
			size_class = "tiny"
		elif sz < 0.20:
			size_class = "small"
		elif sz < 0.25:
			size_class = "medium"
		else:
			size_class = "large"

		var sch: float = float(g.get("schooling_strength", 0.5))
		var social: String
		if sch >= 1.2:
			social = "school"
		elif sch >= 0.5:
			social = "shoal"
		else:
			social = "solo"

		var specials: Array[String] = []
		if g.get("snail_predator", false):
			specials.append("[color=%s]snail-hunter[/color]" % c_special)
		if g.get("algae_grazer", false):
			specials.append("[color=%s]algae-grazer[/color]" % c_special)
		if g.get("mixed_morphs", false):
			specials.append("[color=%s]mixed morphs[/color]" % c_special)

		var dim_tags: String = "[color=%s]%s · %s · %s[/color]" % [
			c_dim, habitat, size_class, social,
		]
		var special_str: String = ""
		if not specials.is_empty():
			special_str = "  " + " ".join(specials)
		lines.append("• %s ×%d  %s  %s%s" % [label, count, trophic, dim_tags, special_str])

	if stocking.has("shrimp"):
		var shrimp_n: int = int(stocking["shrimp"])
		if shrimp_n > 0:
			lines.append(
				"• Shrimp ×%d  [color=%s]omnivore[/color]  [color=%s]bottom · tiny · shoal[/color]"
				% [shrimp_n, c_omni, c_dim]
			)

	if lines.is_empty():
		return "[color=%s](no fish in this preset)[/color]" % c_dim
	return "\n".join(lines)


func _update_preset_desc() -> void:
	var key: String = _pending_preset
	var preset: Dictionary = TankConfig.TANK_PRESETS.get(key, {})
	var desc: String = preset.get("description", "")
	if key != "custom":
		var stocking_dict: Dictionary = preset.get("stocking", {})
		var stocking_parts: Array[String] = []
		for species_name in stocking_dict.keys():
			var count: int = int(stocking_dict[species_name])
			if count <= 0:
				continue
			var label: String = species_name.capitalize()
			if species_name == "shrimp":
				label = "Shrimp"
			elif TankConfig.SPECIES_LIBRARY.has(species_name):
				label = TankConfig.SPECIES_LIBRARY[species_name]["label"]
			stocking_parts.append("%s %d" % [label, count])
		var stocking: String = "Initial stocking: " + ", ".join(stocking_parts)
		var spread: String = "Phenotype spread: %.1f×" % float(preset.get("phenotype_spread", 1.0))
		var forced_sub: String = String(preset.get("substrate", ""))
		var snail_note: String = ""
		if forced_sub == "ocean_sand":
			snail_note = "\nAlso spawns 8 marine founder snails on glass/substrate."
		elif not stocking_dict.is_empty():
			snail_note = "\nAlso spawns 6 founder snails on glass/substrate."
		desc = desc + "\n" + stocking + snail_note + "\n" + spread
		desc += "\nApply reloads the tank; population may differ if a save is restored."
	_preset_desc.text = desc
	_update_diet_chart()


func _commit_staged_stocking() -> void:
	TankConfig.tank_preset = _pending_preset
	TankConfig.substrate_type = _pending_substrate
	var suggested: String = WorldAtmosphere.water_for_scenario(_pending_preset)
	if suggested != "" and TankConfig.water_preset != "custom":
		TankConfig.water_preset = suggested


func _revert_staged_stocking() -> void:
	if _panel_snapshot.is_empty():
		return
	TankConfig.tank_preset = String(_panel_snapshot.get("tank_preset", TankConfig.tank_preset))
	TankConfig.substrate_type = String(_panel_snapshot.get("substrate_type", TankConfig.substrate_type))


func _stocking_settings_changed() -> bool:
	return _pending_preset != String(_panel_snapshot.get("tank_preset", "")) \
		or _pending_substrate != String(_panel_snapshot.get("substrate_type", ""))


func _on_apply() -> void:
	# Preserve camera before the reload so the view doesn't snap back to
	# defaults. Main node has save_camera_state() that stashes yaw/pitch/etc
	# into TankConfig + saves to disk.
	var main: Node = PanelTheme.main_scene(self)
	if main != null and main.has_method("save_camera_state"):
		main.save_camera_state()
	TankConfig.begin_settings_batch()
	_commit_staged_stocking()
	# Drop stale fauna whenever stocking/substrate changed in this panel OR
	# the on-disk save's header doesn't match what we're applying. Without
	# staging, autosave could rewrite tank_preset while keeping old fish.
	var saves := AppServices.tank_saves()
	if saves != null:
		var clear_save: bool = _stocking_settings_changed()
		if not clear_save and saves.has_method("is_active_save_compatible"):
			clear_save = not saves.is_active_save_compatible()
		if clear_save and saves.has_method("clear_active_state"):
			saves.clear_active_state()
	TankConfig.rebuild_terrain_on_load = true
	TankConfig.end_settings_batch(true)
	_panel_snapshot = {}
	apply_requested.emit()
	var tree := PanelTheme.main_tree(self)
	if tree != null:
		tree.reload_current_scene()


# --- Performance helpers ---
# Select the dropdown item whose metadata matches the given cap value.
# Falls back to "Uncapped" if none match.
func _select_fps_option(cap: int) -> void:
	for i in _fps_cap_option.item_count:
		if int(_fps_cap_option.get_item_metadata(i)) == cap:
			_fps_cap_option.select(i)
			return
	_fps_cap_option.select(0)


# Apply the chosen fps cap immediately so the user sees the change without
# reloading the scene. Engine.max_fps = 0 means uncapped.
func _apply_fps_cap_live() -> void:
	Engine.max_fps = int(TankConfig.fps_cap)


# --- Diagnostics (BROAD_DIRECTIONS #5) -------------------------------------

func _applog() -> Node:
	return AppServices.app_log()


func _diag_summary() -> String:
	var lg: Node = _applog()
	if lg == null:
		return "Log unavailable."
	var counts: Dictionary = lg.level_counts()
	return "%s — %d warnings, %d errors this session." % [
		lg.session_header_line(),
		int(counts.get("WARN", 0)),
		int(counts.get("ERROR", 0)),
	]


func _on_copy_diagnostics() -> void:
	var lg: Node = _applog()
	if lg == null:
		return
	DisplayServer.clipboard_set(lg.export_report())
	lg.info("ui", "diagnostics copied to clipboard")
	if _diag_status != null:
		_diag_status.text = tr("Copied to clipboard. ") + _diag_summary()


func _on_reset_settings_confirmed() -> void:
	var main: Node = PanelTheme.main_scene(self)
	if main != null and main.has_method("save_camera_state"):
		main.save_camera_state()
	TankConfig.begin_settings_batch()
	TankConfig.reset_to_defaults()
	TankConfig.end_settings_batch(true)
	_panel_snapshot = {}
	apply_requested.emit()
	var tree := PanelTheme.main_tree(self)
	if tree != null:
		tree.reload_current_scene()


func _on_clear_active_save_confirmed() -> void:
	var saves := AppServices.tank_saves()
	if saves != null and saves.has_method("clear_active_state"):
		saves.clear_active_state()
	TankConfig.rebuild_terrain_on_load = true
	_panel_snapshot = {}
	apply_requested.emit()
	var tree := PanelTheme.main_tree(self)
	if tree != null:
		tree.reload_current_scene()


# Reflect the saved verbosity mode in the dropdown (BROAD_DIRECTIONS #18).
func _sync_settings_mode() -> void:
	if _settings_mode_option == null:
		return
	var want: String = String(TankConfig.settings_mode)
	for i in _settings_mode_option.item_count:
		if String(_settings_mode_option.get_item_metadata(i)) == want:
			_settings_mode_option.select(i)
			_apply_detail_mode()
			return
	_settings_mode_option.select(0)
	_apply_detail_mode()


# The main scene node, for the few actions that live there (share code).
func _main_node() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).current_scene
	return null


func focus_settings_tab(tab_title: String) -> void:
	if _settings_tabs == null:
		return
	var legacy := {
		"Accessibility": "accessibility",
		"Stocking": "stock",
		"Environment": "environment",
		"Advanced": "advanced",
	}
	var want_id: String = String(legacy.get(tab_title, tab_title)).to_lower()
	for i in _settings_tabs.get_tab_count():
		var meta_id := String(_settings_tabs.get_tab_metadata(i))
		if meta_id == want_id or _settings_tabs.get_tab_title(i) == tab_title:
			_settings_tabs.current_tab = i
			return


func _sync_colorblind_option() -> void:
	if _colorblind_option == null:
		return
	var idx := AestheticsRuntime.colorblind_option_index(TankConfig.colorblind_palette)
	_colorblind_option.set_block_signals(true)
	_colorblind_option.select(idx)
	_colorblind_option.set_block_signals(false)


func _on_colorblind_option_selected(idx: int) -> void:
	var main := _main_node()
	AestheticsRuntime.apply_colorblind_palette_index(idx, main, true)
	_notify_render_colorblind_option()


func _notify_render_colorblind_option() -> void:
	var main := _main_node()
	if main == null:
		return
	var rp: Variant = main.get("render_panel")
	if rp != null and rp.has_method("sync_colorblind_option"):
		rp.call("sync_colorblind_option")


func _open_render_polish_link() -> void:
	var main := _main_node()
	if main == null:
		return
	var rp: Variant = main.get("render_panel")
	if rp != null and PanelTheme.is_panel_open(rp as Control):
		if rp.has_method("focus_post_process_tab"):
			rp.call("focus_post_process_tab")
		return
	if main.has_method("ui_toggle_side"):
		main.ui_toggle_side( "render")
	if rp != null and rp.has_method("focus_post_process_tab"):
		rp.call("focus_post_process_tab")


# Reflect the saved locale in the dropdown (BROAD_DIRECTIONS #14).
func _sync_locale_option() -> void:
	# item_count can be 0 when the Localization autoload is unavailable (test
	# hosts, tool scripts). select() on an empty popup is an index error, so
	# leave the empty dropdown alone rather than crashing the whole panel.
	if _locale_option == null or _locale_option.item_count == 0:
		return
	var want: String = String(TankConfig.locale)
	for i in _locale_option.item_count:
		if String(_locale_option.get_item_metadata(i)) == want:
			_locale_option.select(i)
			return
	_locale_option.select(0)
