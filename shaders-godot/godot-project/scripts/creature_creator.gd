# Creature Creator.
#
# A sandbox modal that lets the player dial in the parameters of a fish,
# shrimp, snail, or plant - colors, body proportions, ornamentation, swim
# pattern - watch a live 3D preview update, then drop a batch (1 / 3 / 5)
# of that exact design straight into the active tank.
#
# The preview reuses the same isolated-SubViewport pattern as the Life
# Library: an own-world viewport renders the actual creature class
# (Fish / Shrimp / Plant) or a small voxel shell (snail) built from the
# current genome dict. Spawning routes through World.spawn_library_entry()
# which already knows how to place every organism type.

extends PanelContainer

# Preview world tuning -------------------------------------------------------
const PREVIEW_SIZE := Vector2i(480, 480)
const PREVIEW_CAM_DISTANCE: float = 4.0
const PREVIEW_CAM_HEIGHT: float = 0.6
const AUTO_ORBIT_SPEED: float = 0.45
const DRAG_SENSITIVITY: float = 0.012
const PREVIEW_FRAME_INTERVAL: float = 1.0 / 12.0
const SPHERE_RADIUS: float = 1.55
const SHRIMP_PREVIEW_SCALE: float = 2.8
const SNAIL_PREVIEW_SCALE: float = 1.6
const SnailShell = preload("res://scripts/snail_shell.gd")
const FishGenomeGenerator = preload("res://scripts/fish_genome_generator.gd")
const RealSpeciesLibrary = preload("res://scripts/real_species_library.gd")

enum Kind { FISH, SHRIMP, SNAIL, PLANT, CORAL, FLOATING, CLAM }

const SWIM_PATTERNS: Array = [
	["School", "school"], ["Shoal", "shoal"], ["Dart", "dart"],
	["Hover", "hover"], ["Cruise", "cruise"], ["Meander", "meander"],
	["Shuffle", "shuffle"],
]
const BODY_SHAPES: Array = [
	["Fusiform (torpedo)", "fusiform"], ["Compressed (disc)", "compressed"],
	["Globiform (round)", "globiform"], ["Anguilliform (eel)", "anguilliform"],
	["Depressed (flat)", "depressed"], ["Sagittiform (pike)", "sagittiform"],
	["Ribbon (eel/knife)", "ribbon"],
]
const TAIL_SHAPES: Array = [
	["Forked", 0], ["Fan", 1], ["Lyre", 2], ["Square", 3],
	["Lunate (crescent)", 4], ["Lanceolate (point)", 5],
]
const PATTERNS: Array = [
	["Solid", 0], ["Lateral stripe", 1], ["Spots", 2], ["Vertical bars", 3],
	["Two-tone band", 4], ["Rear wedge", 5], ["Reticulated (net)", 6],
	["Marbled", 7], ["Head mask", 8], ["Ocellated rows", 9],
	["Lateral line", 10], ["Rosette (leopard)", 11], ["Chevron", 12],
	["Countershaded", 13], ["Constellation", 14],
]
const SHELL_SHAPES: Array = [
	["Turbo (round)", "turbo"], ["Trochus (cone)", "trochus"],
	["Nassarius (small)", "nassarius"], ["Apple (globose)", "apple"],
	["Ramshorn (flat coil)", "ramshorn"], ["Tower (tall spire)", "tower"],
	["Limpet (cap)", "limpet"], ["Conch (flared)", "conch"],
]
const SHRIMP_BODY_SHAPES: Array = [
	["Caridean (shrimp)", "caridean"], ["Crab", "crab"],
	["Lobster / crayfish", "lobster"], ["Mantis", "mantis"],
]
const SHRIMP_PATTERNS: Array = [
	["Solid", 0], ["Bands", 1], ["Saddle spots", 2], ["Stripe", 3],
]
const SNAIL_PATTERNS: Array = [
	["Default", 0], ["Bands", 1], ["Spots", 2], ["Zigzag", 3],
]
const LEAF_FORMS: Array = [
	["Ribbon", "ribbon"], ["Paddle", "paddle"], ["Lance", "lance"],
	["Needle", "needle"], ["Column", "column"],
]
const CORAL_FORMS: Array = [
	["Dome / boulder", "dome"], ["Branching staghorn", "branching"],
	["Soft feathery", "feathery"], ["Table plate", "plate"],
	["Brain folds", "brain"], ["Staghorn fern", "staghorn_fern"],
	["Anemone", "anemone"], ["Sponge", "sponge"],
	["Fresh sponge", "sponge_fresh"], ["Giant clam", "clam"],
	["Fresh hydra", "hydra_fresh"],
	["Marimo moss ball", "marimo"], ["Riccia carpet", "riccia"],
]
const FLOAT_MORPHS: Array = [
	["Duckweed", "duckweed"], ["Frogbit", "frogbit"],
	["Salvinia", "salvinia"], ["Water lettuce", "water_lettuce"],
]

var _kind: int = Kind.FISH
# The live genome the controls edit. Colors stay as Color objects; they're
# consumed directly by each organism's init_genome().
var _genome: Dictionary = {}
var _selected_preset: String = ""
var _selected_shrimp_preset: String = ""
var _selected_snail_preset: String = ""
var _selected_plant_preset: String = ""
var _selected_coral_preset: String = ""
var _selected_floating_preset: String = ""
var _selected_clam_preset: String = ""

# UI refs ---------------------------------------------------------------------
var _controls_root: VBoxContainer = null
var _status: Label = null
var _tab_buttons: Dictionary = {}

# Preview state ---------------------------------------------------------------
var _preview_viewport: SubViewport = null
var _preview_root: Node3D = null
var _preview_pivot: Node3D = null
var _preview_cam: Camera3D = null
var _preview_creature: Node3D = null
var _preview_texture_rect: TextureRect = null
var _preview_yaw: float = 0.6
var _preview_pitch: float = 0.1
# Per-kind camera framing so small creatures (snails, shrimp) fill the
# preview instead of floating tiny in the middle. Set in _select_kind.
var _cam_distance: float = PREVIEW_CAM_DISTANCE
var _cam_target_y: float = PREVIEW_CAM_HEIGHT * 0.3
var _preview_auto: bool = true
var _preview_dragging: bool = false
var _preview_drag_last: Vector2 = Vector2.ZERO
var _preview_frame_accum: float = 0.0

var _world: Node3D = null


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	_build_ui()
	_build_preview_world()
	_select_kind(Kind.FISH, true)


func _notification(what: int) -> void:
	# The hidden preview is detached to stop rendering. It won't be freed
	# with our child nodes when a tank closes with the creator tucked away.
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_preview_viewport) \
			and _preview_viewport.get_parent() == null:
		_preview_viewport.free()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


# Open the creator focused on a specific organism type. Used by the guided
# walkthrough to jump straight to the right tab.
func open_to_kind(kind_str: String) -> void:
	var k: int = Kind.FISH
	match kind_str:
		"shrimp": k = Kind.SHRIMP
		"snail": k = Kind.SNAIL
		"plant": k = Kind.PLANT
		"coral": k = Kind.CORAL
		_: k = Kind.FISH
	if not visible:
		open()
	_select_kind(k, true)


func open() -> void:
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 200
	set_process(true)
	_resume_preview_rendering()
	_reload_preview()


func close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	_pause_preview_rendering()
	var main: Node = get_tree().current_scene
	if main != null and main.has_method("on_modal_closed"):
		main.on_modal_closed( "creator")


# ---- UI construction --------------------------------------------------------

func _build_ui() -> void:
	# Was 800x560, which overflowed a 900x600 layout once the chrome margins
	# were added. The preview and the controls share whatever width there is.
	custom_minimum_size = Vector2(560, 420)
	PanelTheme.apply_modal_chrome(self)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)

	# House header: title + × (Close used to sit at the end of the footer).
	outer.add_child(PanelTheme.make_panel_header(tr("Creature Creator"), close))
	outer.add_child(PanelTheme.make_subtitle(
		tr("Design a custom organism, then stock the tank with it.")))

	# Type tabs — a flow so seven tabs wrap instead of setting the width.
	var tabs := HFlowContainer.new()
	tabs.alignment = FlowContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	outer.add_child(tabs)
	_add_tab(tabs, Kind.FISH, "🐟 Fish")
	_add_tab(tabs, Kind.SHRIMP, "🦐 Shrimp")
	_add_tab(tabs, Kind.SNAIL, "🐌 Snail")
	_add_tab(tabs, Kind.PLANT, "🌿 Plant")
	_add_tab(tabs, Kind.CORAL, "🪸 Coral")
	_add_tab(tabs, Kind.FLOATING, "🪷 Floating")
	_add_tab(tabs, Kind.CLAM, "🦪 Clam")

	outer.add_child(PanelTheme.make_rule())

	# Body: preview on the left, scrollable controls on the right.
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)

	var preview_frame := PanelContainer.new()
	var pstyle := PanelTheme.flat_box()
	pstyle.bg_color = Color(0.04, 0.05, 0.09, 0.95)
	pstyle.border_color = Color8(80, 200, 190)
	pstyle.set_border_width_all(2)
	pstyle.set_corner_radius_all(8)
	preview_frame.add_theme_stylebox_override("panel", pstyle)
	preview_frame.custom_minimum_size = Vector2(340, 340)
	preview_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_frame.size_flags_stretch_ratio = 1.0
	body.add_child(preview_frame)

	_preview_texture_rect = TextureRect.new()
	_preview_texture_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_texture_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_texture_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_preview_texture_rect.gui_input.connect(_on_preview_input)
	preview_frame.add_child(_preview_texture_rect)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.25
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)

	_controls_root = VBoxContainer.new()
	_controls_root.add_theme_constant_override("separation", 6)
	_controls_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_controls_root)

	outer.add_child(PanelTheme.make_rule())

	_status = Label.new()
	_status.text = tr("Pick a type and tune the sliders.")
	_status.add_theme_font_size_override("font_size", 12)
	_status.add_theme_color_override("font_color", Color8(140, 240, 160))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(_status)

	# Footer: actions only, primary ("Add 1") rightmost.
	var randomize_btn := PanelTheme.make_secondary_button("🎲 Randomize")
	randomize_btn.pressed.connect(_randomize)
	var middle: Array[Button] = [randomize_btn]
	for n in [5, 3]:
		var more_btn := PanelTheme.make_secondary_button("Add %d" % n)
		more_btn.pressed.connect(_add_to_tank.bind(n))
		middle.append(more_btn)
	var add_btn := PanelTheme.make_primary_button("Add 1")
	add_btn.pressed.connect(_add_to_tank.bind(1))
	outer.add_child(PanelTheme.make_panel_footer(Callable(), add_btn, middle))


func _add_tab(parent: Node, kind: int, label: String) -> void:
	var b := Button.new()
	b.text = label
	b.toggle_mode = true
	# Seven tabs must fit one row inside the modal's padding.
	b.custom_minimum_size = Vector2(100, 32)
	b.pressed.connect(func(): _select_kind(kind))
	parent.add_child(b)
	_tab_buttons[kind] = b


func _select_kind(kind: int, force: bool = false) -> void:
	if kind == _kind and not force:
		return
	_kind = kind
	for k in _tab_buttons.keys():
		(_tab_buttons[k] as Button).button_pressed = (k == kind)
	# Frame the camera for the creature's size so it fills the preview.
	match kind:
		Kind.SHRIMP:
			_cam_distance = 2.7
			_cam_target_y = 0.05
		Kind.SNAIL:
			_cam_distance = 2.2
			_cam_target_y = 0.0
		Kind.PLANT:
			_cam_distance = 4.3
			_cam_target_y = 0.55
		Kind.CORAL:
			_cam_distance = 4.0
			_cam_target_y = 0.45
		Kind.FLOATING:
			_cam_distance = 2.4
			_cam_target_y = 0.0
		Kind.CLAM:
			# Clams are small + lie low on the substrate; pull the camera
			# close + drop the look-at so the shell + siphon dominate.
			_cam_distance = 2.0
			_cam_target_y = 0.0
		_:
			_cam_distance = 3.6
			_cam_target_y = PREVIEW_CAM_HEIGHT * 0.3
	_genome = _default_genome_for(kind)
	_rebuild_controls()
	_apply_preview_camera()
	_reload_preview()


# ---- Per-type default genomes ----------------------------------------------

func _default_genome_for(kind: int) -> Dictionary:
	match kind:
		Kind.SHRIMP:
			return {
				"base_color": Color8(220, 80, 80),
				"accent_color": Color8(255, 235, 205),
				"adult_voxel_scale": 0.12,
				"max_age_s": 360.0,
				"max_speed": 0.9,
				"body_length_factor": 1.0,
				"claw_size": 0.25,
				"defense_spines": 0.0,
				"toxin_level": 0.0,
				"is_cleaner": false,
				"body_shape": "caridean",
				"rostrum_length": 0.3,
				"eye_stalk_length": 0.0,
				"abdomen_curl": 0.6,
				"antenna_length_factor": 1.0,
				"leg_length_factor": 1.0,
				"claw_asymmetry": 0.0,
				"filter_fans": false,
				"pattern_type": 0,
			}
		Kind.SNAIL:
			return {
				"shell_color": Color8(150, 95, 55),
				"shell_accent_color": Color8(95, 55, 30),
				"body_color": Color8(60, 44, 32),
				"shell_size": 1.0,
				"shell_shape": "turbo",
				"shell_spines": 0.0,
				"toxin_level": 0.0,
				"crawl_speed": 1.0,
				"appetite": 1.0,
				"max_age_s": 720.0,
				"spire_height": 1.0,
				"whorl_count": 4,
				"aperture_flare": 0.0,
				"operculum": false,
				"shell_pattern": 0,
			}
		Kind.PLANT:
			return {
				"max_height": 14.0,
				"growth_rate": 0.22,
				"sway_amplitude": 0.25,
				"leaf_form": "ribbon",
				"leaf_length": 5.0,
				"max_roots": 5.0,
				"_ramp_base": Color8(35, 120, 55),
				"_ramp_tip": Color8(155, 220, 95),
			}
		Kind.CORAL:
			return {
				"max_height": 14.0,
				"growth_rate": 0.20,
				"sway_amplitude": 0.08,
				"coral_form": "dome",
				"_ramp_base": Color8(175, 65, 55),
				"_ramp_tip": Color8(255, 225, 175),
				"_tip_color": Color8(255, 245, 210),
			}
		Kind.FLOATING:
			return {
				"morph": "frogbit",
				"leaf_size": 0.38,
				"leaf_count": 6.0,
				"root_length": 0.45,
				"spread_rate": 1.0,
				"base_color": Color8(65, 135, 65),
				"tip_color": Color8(125, 195, 100),
			}
		Kind.CLAM:
			# Matches the Clam.init_genome shape. shell_size is the main
			# dial; colors give the player a quick visual signature.
			return {
				"shell_color": Color8(170, 145, 110),
				"body_color": Color8(225, 185, 170),
				"siphon_color": Color8(195, 140, 140),
				"shell_size": 1.0,
				"max_age_s": 260.0,
				"filter_radius": 1.6,
			}
		_:
			return {
				"base_color": Color8(70, 150, 230),
				"accent_color": Color8(245, 220, 90),
				"tail_color": Color8(245, 120, 60),
				"marking_color": Color8(250, 250, 250),
				"adult_voxel_scale": 0.18,
				"max_age_s": 240.0,
				"max_speed": 1.6,
				"schooling_strength": 1.0,
				"separation_radius": 0.55,
				"preferred_y": 4.0,
				"body_elongation": 1.0,
				"body_depth_factor": 1.0,
				"fin_length_factor": 1.0,
				"finnage": 1.0,
				"swim_pattern": "school",
				"body_shape": "fusiform",
				"form_template": "",
				"tail_shape": 0,
				"pattern_type": 1,
				"bar_edged": false,
				"eye_spot": false,
				"ventral_feelers": false,
				"has_barbels": false,
				"armor_plates": false,
				"adipose_fin": false,
				"body_width_factor": 1.0,
				"snout_length_factor": 1.0,
				"dorsal_length_factor": 1.0,
				"nuchal_hump": 0.0,
				"second_dorsal": false,
				"ventral_sucker": false,
				"barbel_count": 4,
				"eye_sac_size": 0.0,
				"dorsal_absent": false,
				"double_tail": false,
			}


# ---- Controls (rebuilt per type) -------------------------------------------

func _rebuild_controls() -> void:
	# Free immediately so deferred ExploreDice arm never walks queued-for-free
	# headers (lambda captures / find_children ghosts after kind switches).
	while _controls_root.get_child_count() > 0:
		var c: Node = _controls_root.get_child(0)
		_controls_root.remove_child(c)
		c.free()
	match _kind:
		Kind.FISH:    _build_fish_controls()
		Kind.SHRIMP:  _build_shrimp_controls()
		Kind.SNAIL:   _build_snail_controls()
		Kind.PLANT:   _build_plant_controls()
		Kind.CORAL:   _build_coral_controls()
		Kind.FLOATING: _build_floating_controls()
		Kind.CLAM:    _build_clam_controls()
	# Schedule on the owner so a scene change also retires the callback.
	_arm_creator_sections.call_deferred()


func _arm_creator_sections() -> void:
	PanelTheme.arm_explore_sections(_controls_root)


func _build_fish_controls() -> void:
	_controls_root.add_child(PanelTheme.make_section("Start from species"))
	_build_species_preset_dropdown()
	_controls_root.add_child(PanelTheme.make_section("Colors"))
	_add_color("Body", "base_color")
	_add_color("Accent", "accent_color")
	_add_color("Tail", "tail_color")
	_add_color("Marking", "marking_color")
	_controls_root.add_child(PanelTheme.make_section("Body"))
	_add_slider("Size", "adult_voxel_scale", 0.10, 0.34, 0.01)
	_add_slider("Elongation", "body_elongation", 0.6, 1.6, 0.01)
	_add_slider("Depth", "body_depth_factor", 0.6, 1.8, 0.01)
	_add_slider("Width", "body_width_factor", 0.5, 1.8, 0.01)
	_add_slider("Snout length", "snout_length_factor", 0.5, 2.5, 0.05)
	_add_slider("Dorsal length", "dorsal_length_factor", 0.5, 2.2, 0.05)
	_add_slider("Nuchal hump", "nuchal_hump", 0.0, 1.0, 0.02)
	_add_slider("Fin length", "fin_length_factor", 0.6, 2.0, 0.01)
	_add_slider("Finnage (veil)", "finnage", 1.0, 2.0, 0.05)
	_add_slider("Max speed", "max_speed", 0.5, 2.6, 0.05)
	_add_slider("Preferred depth", "preferred_y", 1.8, 5.4, 0.1)
	_controls_root.add_child(PanelTheme.make_section("Form & pattern"))
	_add_dropdown("Swim pattern", "swim_pattern", SWIM_PATTERNS)
	_add_dropdown("Base silhouette", "form_template", FishGenomeGenerator.template_options())
	_add_dropdown("Body shape", "body_shape", BODY_SHAPES)
	_add_dropdown("Tail shape", "tail_shape", TAIL_SHAPES)
	_add_dropdown("Pattern", "pattern_type", PATTERNS)
	_controls_root.add_child(PanelTheme.make_section("Ornamentation"))
	_add_check("Edged bars", "bar_edged")
	_add_check("Eye-spot", "eye_spot")
	_add_check("Ventral feelers", "ventral_feelers")
	_add_check("Second dorsal", "second_dorsal")
	_add_check("Ventral sucker", "ventral_sucker")
	_add_check("Barbels", "has_barbels")
	_add_slider("Barbel count", "barbel_count", 0.0, 8.0, 1.0, "%.0f")
	_add_check("Armor plates", "armor_plates")
	_add_check("Adipose fin", "adipose_fin")
	_add_check("Double tail", "double_tail")
	_add_check("No dorsal fin", "dorsal_absent")
	_add_slider("Eye sacs", "eye_sac_size", 0.0, 1.5, 0.05)


const FEATURED_SPECIES_PRESETS: Array[String] = [
	"betta", "angelfish", "clownfish", "kuhli_loach", "pea_puffer",
	"discus", "neon_tetra", "flowerhorn", "corydoras", "yellow_tang",
	"red_tail_shark", "fantail_goldfish", "black_ghost_knifefish",
	"mandarin_dragonet",
]


func _build_species_preset_dropdown() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = tr("Species preset")
	lbl.custom_minimum_size = Vector2(128, 0)
	lbl.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_SMALL))
	lbl.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var keys_by_idx: Array[String] = [""]
	opt.add_item(tr("(Custom — start from scratch)"))
	var cfg: Node = AppServices.tank_config()
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY") if cfg != null else {}
	var seen: Dictionary = {}
	for sk: String in FEATURED_SPECIES_PRESETS:
		if lib.has(sk):
			var entry: Dictionary = lib[sk]
			var label: String = String(entry.get("label", sk.replace("_", " ").capitalize()))
			opt.add_item("★ " + label)
			keys_by_idx.append(sk)
			seen[sk] = true
	var rest: Array = []
	for k in lib.keys():
		var ks: String = String(k)
		if not seen.has(ks):
			rest.append(ks)
	rest.sort()
	for ks_v in rest:
		var ks: String = String(ks_v)
		var entry: Dictionary = lib[ks]
		if not (entry.get("genome") is Dictionary):
			continue
		var label: String = String(entry.get("label", ks.replace("_", " ").capitalize()))
		opt.add_item(label)
		keys_by_idx.append(ks)
	var sel_idx: int = keys_by_idx.find(_selected_preset)
	if sel_idx >= 0:
		opt.select(sel_idx)
	opt.item_selected.connect(func(idx: int) -> void:
		if idx >= 0 and idx < keys_by_idx.size():
			_apply_species_preset(keys_by_idx[idx])
	)
	row.add_child(opt)
	_controls_root.add_child(row)


func _apply_species_preset(species_key: String) -> void:
	_selected_preset = species_key
	if species_key == "":
		return
	var cfg: Node = AppServices.tank_config()
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY") if cfg != null else {}
	if not lib.has(species_key):
		return
	var entry: Dictionary = lib[species_key]
	var src: Dictionary = entry.get("genome", {})
	if src.is_empty():
		return
	var base: Dictionary = _default_genome_for(Kind.FISH)
	for k in src:
		base[k] = src[k]
	base["species"] = "custom_fish"
	base["form_template"] = species_key
	base["_display_name"] = String(entry.get("label", species_key.replace("_", " ").capitalize()))
	_genome = base
	_rebuild_controls()
	_reload_preview()
	if _status != null:
		_status.text = tr("Loaded %s — morph any slider or color.") % String(base["_display_name"])


const SHRIMP_SPECIES_PRESETS: Array = [
	{"id": "cherry_shrimp", "label": "Red Cherry Shrimp", "genome": {"body_shape": "caridean", "base_color": Color8(215, 36, 36), "accent_color": Color8(245, 95, 78), "adult_voxel_scale": 0.12, "body_length_factor": 1.0, "rostrum_length": 0.45, "eye_stalk_length": 0.15, "abdomen_curl": 0.35, "antenna_length_factor": 1.7, "leg_length_factor": 1.0, "claw_size": 0.12, "claw_asymmetry": 0.0, "pattern_type": 0, "defense_spines": 0.0, "is_cleaner": false, "filter_fans": false, "ghost_crystal": false, "max_speed": 0.85}},
	{"id": "crystal_red", "label": "Crystal Red Bee Shrimp", "genome": {"body_shape": "caridean", "base_color": Color8(242, 240, 236), "accent_color": Color8(210, 28, 34), "adult_voxel_scale": 0.12, "body_length_factor": 0.96, "rostrum_length": 0.40, "eye_stalk_length": 0.15, "abdomen_curl": 0.38, "antenna_length_factor": 1.8, "leg_length_factor": 0.95, "claw_size": 0.10, "claw_asymmetry": 0.0, "pattern_type": 1, "defense_spines": 0.0, "is_cleaner": false, "filter_fans": false, "ghost_crystal": false, "max_speed": 0.80}},
	{"id": "blue_dream", "label": "Blue Dream Shrimp", "genome": {"body_shape": "caridean", "base_color": Color8(24, 72, 208), "accent_color": Color8(68, 138, 245), "adult_voxel_scale": 0.12, "body_length_factor": 1.0, "rostrum_length": 0.45, "eye_stalk_length": 0.15, "abdomen_curl": 0.35, "antenna_length_factor": 1.6, "leg_length_factor": 1.0, "claw_size": 0.12, "claw_asymmetry": 0.0, "pattern_type": 0, "defense_spines": 0.0, "is_cleaner": false, "filter_fans": false, "ghost_crystal": false, "max_speed": 0.85}},
	{"id": "amano_shrimp", "label": "Amano Shrimp", "genome": {"body_shape": "caridean", "base_color": Color8(168, 178, 162), "accent_color": Color8(92, 74, 52), "adult_voxel_scale": 0.16, "body_length_factor": 1.18, "rostrum_length": 0.65, "eye_stalk_length": 0.20, "abdomen_curl": 0.28, "antenna_length_factor": 2.0, "leg_length_factor": 1.05, "claw_size": 0.15, "claw_asymmetry": 0.0, "pattern_type": 2, "defense_spines": 0.0, "is_cleaner": false, "filter_fans": false, "ghost_crystal": true, "max_speed": 1.05}},
	{"id": "bamboo_shrimp", "label": "Bamboo / Wood Shrimp", "genome": {"body_shape": "caridean", "base_color": Color8(168, 108, 62), "accent_color": Color8(232, 204, 152), "adult_voxel_scale": 0.22, "body_length_factor": 1.22, "rostrum_length": 0.50, "eye_stalk_length": 0.18, "abdomen_curl": 0.25, "antenna_length_factor": 1.5, "leg_length_factor": 1.15, "claw_size": 0.20, "claw_asymmetry": 0.0, "pattern_type": 3, "defense_spines": 0.15, "is_cleaner": false, "filter_fans": true, "ghost_crystal": false, "max_speed": 0.65}},
	{"id": "vampire_shrimp", "label": "Vampire Shrimp", "genome": {"body_shape": "caridean", "base_color": Color8(102, 126, 168), "accent_color": Color8(164, 184, 214), "adult_voxel_scale": 0.25, "body_length_factor": 1.15, "rostrum_length": 0.35, "eye_stalk_length": 0.15, "abdomen_curl": 0.22, "antenna_length_factor": 1.4, "leg_length_factor": 1.25, "claw_size": 0.25, "claw_asymmetry": 0.0, "pattern_type": 0, "defense_spines": 0.35, "is_cleaner": false, "filter_fans": true, "ghost_crystal": false, "max_speed": 0.55}},
	{"id": "skunk_cleaner", "label": "Skunk Cleaner Shrimp (Reef)", "genome": {"body_shape": "caridean", "base_color": Color8(228, 62, 34), "accent_color": Color8(248, 248, 246), "adult_voxel_scale": 0.17, "body_length_factor": 1.15, "rostrum_length": 0.70, "eye_stalk_length": 0.22, "abdomen_curl": 0.30, "antenna_length_factor": 2.4, "leg_length_factor": 1.20, "claw_size": 0.15, "claw_asymmetry": 0.0, "pattern_type": 3, "defense_spines": 0.0, "is_cleaner": true, "filter_fans": false, "ghost_crystal": false, "max_speed": 0.95}},
	{"id": "ghost_shrimp", "label": "Ghost / Glass Shrimp", "genome": {"body_shape": "caridean", "base_color": Color8(192, 206, 200), "accent_color": Color8(226, 132, 72), "adult_voxel_scale": 0.14, "body_length_factor": 1.25, "rostrum_length": 1.15, "eye_stalk_length": 0.28, "abdomen_curl": 0.30, "antenna_length_factor": 2.1, "leg_length_factor": 1.15, "claw_size": 0.18, "claw_asymmetry": 0.0, "pattern_type": 0, "defense_spines": 0.0, "is_cleaner": false, "filter_fans": false, "ghost_crystal": true, "max_speed": 0.95}},
	{"id": "red_claw_crab", "label": "Red Claw Crab", "genome": {"body_shape": "crab", "base_color": Color8(78, 68, 52), "accent_color": Color8(218, 44, 34), "adult_voxel_scale": 0.20, "body_length_factor": 0.85, "rostrum_length": 0.0, "eye_stalk_length": 0.68, "abdomen_curl": 0.85, "antenna_length_factor": 0.55, "leg_length_factor": 1.35, "claw_size": 0.78, "claw_asymmetry": 0.15, "pattern_type": 0, "defense_spines": 0.25, "is_cleaner": false, "filter_fans": false, "ghost_crystal": false, "max_speed": 0.70}},
	{"id": "fiddler_crab", "label": "Fiddler Crab", "genome": {"body_shape": "crab", "base_color": Color8(168, 136, 92), "accent_color": Color8(236, 168, 72), "adult_voxel_scale": 0.18, "body_length_factor": 0.85, "rostrum_length": 0.0, "eye_stalk_length": 0.90, "abdomen_curl": 0.85, "antenna_length_factor": 0.50, "leg_length_factor": 1.30, "claw_size": 1.05, "claw_asymmetry": 0.95, "pattern_type": 2, "defense_spines": 0.10, "is_cleaner": false, "filter_fans": false, "ghost_crystal": false, "max_speed": 0.75}},
	{"id": "blue_crayfish", "label": "Electric Blue Crayfish", "genome": {"body_shape": "lobster", "base_color": Color8(28, 108, 228), "accent_color": Color8(92, 178, 250), "adult_voxel_scale": 0.27, "body_length_factor": 1.35, "rostrum_length": 0.75, "eye_stalk_length": 0.35, "abdomen_curl": 0.15, "antenna_length_factor": 2.2, "leg_length_factor": 1.25, "claw_size": 0.96, "claw_asymmetry": 0.10, "pattern_type": 0, "defense_spines": 0.48, "is_cleaner": false, "filter_fans": false, "ghost_crystal": false, "max_speed": 0.65}},
	{"id": "peacock_mantis", "label": "Peacock Mantis Shrimp (Reef)", "genome": {"body_shape": "mantis", "base_color": Color8(36, 158, 92), "accent_color": Color8(236, 84, 42), "adult_voxel_scale": 0.25, "body_length_factor": 1.45, "rostrum_length": 0.55, "eye_stalk_length": 0.88, "abdomen_curl": 0.12, "antenna_length_factor": 1.3, "leg_length_factor": 1.15, "claw_size": 0.72, "claw_asymmetry": 0.0, "pattern_type": 2, "defense_spines": 0.60, "is_cleaner": false, "filter_fans": false, "ghost_crystal": false, "max_speed": 1.25}},
]

const SNAIL_SPECIES_PRESETS: Array = [
	{"id": "red_ramshorn", "label": "Red Ramshorn Snail", "genome": {"shell_shape": "ramshorn", "shell_color": Color8(186, 46, 38), "shell_accent_color": Color8(128, 26, 22), "body_color": Color8(212, 58, 48), "shell_size": 0.88, "spire_height": 0.45, "whorl_count": 4, "aperture_flare": 0.15, "shell_pattern": 0, "shell_spines": 0.0, "operculum": false, "crawl_speed": 1.05}},
	{"id": "zebra_nerite", "label": "Zebra Nerite Snail", "genome": {"shell_shape": "turbo", "shell_color": Color8(186, 152, 68), "shell_accent_color": Color8(22, 20, 18), "body_color": Color8(92, 86, 76), "shell_size": 0.85, "spire_height": 0.65, "whorl_count": 3, "aperture_flare": 0.20, "shell_pattern": 1, "shell_spines": 0.0, "operculum": true, "crawl_speed": 0.90}},
	{"id": "horned_nerite", "label": "Horned Nerite Snail", "genome": {"shell_shape": "turbo", "shell_color": Color8(192, 162, 58), "shell_accent_color": Color8(26, 24, 20), "body_color": Color8(84, 78, 68), "shell_size": 0.68, "spire_height": 0.60, "whorl_count": 3, "aperture_flare": 0.18, "shell_pattern": 1, "shell_spines": 0.78, "operculum": true, "crawl_speed": 0.95}},
	{"id": "gold_mystery", "label": "Gold Mystery Snail", "genome": {"shell_shape": "apple", "shell_color": Color8(232, 194, 58), "shell_accent_color": Color8(196, 152, 34), "body_color": Color8(238, 226, 198), "shell_size": 1.35, "spire_height": 0.95, "whorl_count": 4, "aperture_flare": 0.30, "shell_pattern": 0, "shell_spines": 0.0, "operculum": true, "crawl_speed": 1.15}},
	{"id": "blue_mystery", "label": "Blue Mystery Snail", "genome": {"shell_shape": "apple", "shell_color": Color8(112, 134, 162), "shell_accent_color": Color8(74, 92, 118), "body_color": Color8(68, 76, 88), "shell_size": 1.30, "spire_height": 0.95, "whorl_count": 4, "aperture_flare": 0.30, "shell_pattern": 0, "shell_spines": 0.0, "operculum": true, "crawl_speed": 1.10}},
	{"id": "trumpet_snail", "label": "Malaysian Trumpet Snail", "genome": {"shell_shape": "tower", "shell_color": Color8(152, 124, 86), "shell_accent_color": Color8(96, 62, 42), "body_color": Color8(116, 108, 96), "shell_size": 0.74, "spire_height": 1.85, "whorl_count": 7, "aperture_flare": 0.10, "shell_pattern": 2, "shell_spines": 0.0, "operculum": true, "crawl_speed": 0.85}},
	{"id": "assassin_snail", "label": "Assassin Snail", "genome": {"shell_shape": "conch", "shell_color": Color8(204, 166, 64), "shell_accent_color": Color8(48, 30, 18), "body_color": Color8(162, 152, 126), "shell_size": 0.92, "spire_height": 1.38, "whorl_count": 5, "aperture_flare": 0.35, "shell_pattern": 1, "shell_spines": 0.0, "operculum": true, "crawl_speed": 1.25}},
	{"id": "rabbit_snail", "label": "Yellow Rabbit Snail", "genome": {"shell_shape": "tower", "shell_color": Color8(64, 46, 32), "shell_accent_color": Color8(96, 72, 50), "body_color": Color8(232, 154, 38), "shell_size": 1.40, "spire_height": 1.95, "whorl_count": 8, "aperture_flare": 0.12, "shell_pattern": 0, "shell_spines": 0.15, "operculum": true, "crawl_speed": 0.65}},
	{"id": "freshwater_limpet", "label": "Freshwater Limpet", "genome": {"shell_shape": "limpet", "shell_color": Color8(186, 178, 152), "shell_accent_color": Color8(146, 138, 116), "body_color": Color8(212, 206, 188), "shell_size": 0.56, "spire_height": 0.40, "whorl_count": 3, "aperture_flare": 0.65, "shell_pattern": 0, "shell_spines": 0.0, "operculum": false, "crawl_speed": 0.70}},
	{"id": "banded_trochus", "label": "Banded Trochus Snail (Reef)", "genome": {"shell_shape": "trochus", "shell_color": Color8(224, 214, 192), "shell_accent_color": Color8(152, 42, 46), "body_color": Color8(188, 176, 154), "shell_size": 1.05, "spire_height": 1.18, "whorl_count": 5, "aperture_flare": 0.22, "shell_pattern": 3, "shell_spines": 0.0, "operculum": true, "crawl_speed": 1.00}},
]


func _build_shrimp_preset_dropdown() -> void:
	_build_static_preset_dropdown(SHRIMP_SPECIES_PRESETS, _selected_shrimp_preset, _apply_shrimp_preset)


func _build_snail_preset_dropdown() -> void:
	_build_static_preset_dropdown(SNAIL_SPECIES_PRESETS, _selected_snail_preset, _apply_snail_preset)


func _build_static_preset_dropdown(presets: Array, current_id: String, on_select: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = tr("Species preset")
	lbl.custom_minimum_size = Vector2(128, 0)
	lbl.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_SMALL))
	lbl.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ids: Array[String] = [""]
	opt.add_item(tr("(Custom — start from scratch)"))
	for item_v in presets:
		var item: Dictionary = item_v
		opt.add_item("★ " + String(item.get("label", "")))
		ids.append(String(item.get("id", "")))
	var sel_idx: int = ids.find(current_id)
	if sel_idx >= 0:
		opt.select(sel_idx)
	opt.item_selected.connect(func(idx: int) -> void:
		if idx >= 0 and idx < ids.size():
			on_select.call(ids[idx])
	)
	row.add_child(opt)
	_controls_root.add_child(row)


func _apply_shrimp_preset(preset_id: String) -> void:
	_selected_shrimp_preset = preset_id
	_apply_static_preset(Kind.SHRIMP, SHRIMP_SPECIES_PRESETS, preset_id, "custom_shrimp")


func _apply_snail_preset(preset_id: String) -> void:
	_selected_snail_preset = preset_id
	_apply_static_preset(Kind.SNAIL, SNAIL_SPECIES_PRESETS, preset_id, "custom_snail")


func _apply_static_preset(kind: int, presets: Array, preset_id: String, species_key: String) -> void:
	if preset_id == "":
		return
	for item_v in presets:
		var item: Dictionary = item_v
		if String(item.get("id", "")) == preset_id:
			var base: Dictionary = _default_genome_for(kind)
			var src: Dictionary = item.get("genome", {})
			for k in src:
				base[k] = src[k]
			base["species"] = species_key
			base["_display_name"] = String(item.get("label", species_key))
			_genome = base
			_rebuild_controls()
			_reload_preview()
			if _status != null:
				_status.text = tr("Loaded %s — morph any slider or color.") % String(base["_display_name"])
			return


const CORAL_SPECIES_PRESETS: Array = [
	{"id": "staghorn_acropora", "label": "Green Staghorn Acropora (Reef)", "genome": {"coral_form": "branching", "_ramp_base": Color8(48, 128, 72), "_ramp_tip": Color8(118, 224, 134), "_tip_color": Color8(210, 248, 215), "max_height": 18.0, "growth_rate": 0.22, "sway_amplitude": 0.04}},
	{"id": "brain_coral", "label": "Maze Brain Coral (Reef)", "genome": {"coral_form": "brain", "_ramp_base": Color8(62, 136, 98), "_ramp_tip": Color8(172, 228, 128), "_tip_color": Color8(224, 244, 178), "max_height": 10.0, "growth_rate": 0.12, "sway_amplitude": 0.02}},
	{"id": "rose_anemone", "label": "Rose Bubble-Tip Anemone (Reef)", "genome": {"coral_form": "anemone", "_ramp_base": Color8(168, 42, 72), "_ramp_tip": Color8(244, 112, 146), "_tip_color": Color8(255, 198, 214), "max_height": 12.0, "growth_rate": 0.16, "sway_amplitude": 0.34}},
	{"id": "table_acropora", "label": "Purple Table Acropora (Reef)", "genome": {"coral_form": "plate", "_ramp_base": Color8(102, 54, 146), "_ramp_tip": Color8(186, 128, 232), "_tip_color": Color8(236, 214, 255), "max_height": 12.0, "growth_rate": 0.18, "sway_amplitude": 0.02}},
	{"id": "gorgonian_fan", "label": "Sea Fan Gorgonian (Reef)", "genome": {"coral_form": "feathery", "_ramp_base": Color8(192, 74, 48), "_ramp_tip": Color8(246, 152, 92), "_tip_color": Color8(255, 222, 168), "max_height": 20.0, "growth_rate": 0.20, "sway_amplitude": 0.26}},
	{"id": "blue_sponge", "label": "Blue Reef Sponge (Reef)", "genome": {"coral_form": "sponge", "_ramp_base": Color8(36, 92, 186), "_ramp_tip": Color8(88, 168, 242), "_tip_color": Color8(168, 222, 255), "max_height": 14.0, "growth_rate": 0.14, "sway_amplitude": 0.04}},
	{"id": "marimo_moss", "label": "Marimo Moss Ball (Freshwater)", "genome": {"coral_form": "marimo", "_ramp_base": Color8(32, 86, 44), "_ramp_tip": Color8(68, 148, 72), "_tip_color": Color8(96, 184, 92), "max_height": 8.0, "growth_rate": 0.08, "sway_amplitude": 0.04}},
	{"id": "riccia_carpet", "label": "Riccia Fluitans Carpet (Freshwater)", "genome": {"coral_form": "riccia", "_ramp_base": Color8(64, 142, 48), "_ramp_tip": Color8(146, 222, 82), "_tip_color": Color8(196, 248, 128), "max_height": 6.0, "growth_rate": 0.28, "sway_amplitude": 0.10}},
	{"id": "fresh_hydra", "label": "Green Freshwater Hydra (Freshwater)", "genome": {"coral_form": "hydra_fresh", "_ramp_base": Color8(72, 146, 78), "_ramp_tip": Color8(142, 212, 132), "_tip_color": Color8(196, 238, 182), "max_height": 7.0, "growth_rate": 0.18, "sway_amplitude": 0.36}},
]

const FLOATING_SPECIES_PRESETS: Array = [
	{"id": "duckweed", "label": "Common Duckweed (Lemna minor)", "genome": {"morph": "duckweed", "base_color": Color8(78, 162, 54), "tip_color": Color8(146, 214, 88), "leaf_size": 0.16, "leaf_count": 3.0, "root_length": 0.12, "spread_rate": 2.2}},
	{"id": "amazon_frogbit", "label": "Amazon Frogbit (Limnobium)", "genome": {"morph": "frogbit", "base_color": Color8(58, 134, 58), "tip_color": Color8(122, 196, 98), "leaf_size": 0.42, "leaf_count": 6.0, "root_length": 1.15, "spread_rate": 1.25}},
	{"id": "salvinia_minima", "label": "Water Spangles (Salvinia minima)", "genome": {"morph": "salvinia", "base_color": Color8(74, 142, 62), "tip_color": Color8(152, 196, 114), "leaf_size": 0.28, "leaf_count": 7.0, "root_length": 0.40, "spread_rate": 1.65}},
	{"id": "water_lettuce", "label": "Dwarf Water Lettuce (Pistia)", "genome": {"morph": "water_lettuce", "base_color": Color8(92, 158, 86), "tip_color": Color8(168, 214, 148), "leaf_size": 0.58, "leaf_count": 8.0, "root_length": 1.30, "spread_rate": 1.10}},
	{"id": "red_root_floater", "label": "Red Root Floater (Phyllanthus)", "genome": {"morph": "frogbit", "base_color": Color8(146, 78, 62), "tip_color": Color8(212, 92, 74), "leaf_size": 0.32, "leaf_count": 6.0, "root_length": 0.55, "spread_rate": 1.05}},
]

const CLAM_SPECIES_PRESETS: Array = [
	{"id": "asian_gold_clam", "label": "Asian Gold Clam (Corbicula)", "genome": {"shell_color": Color8(194, 162, 92), "body_color": Color8(232, 204, 178), "siphon_color": Color8(214, 154, 132), "shell_size": 0.95, "max_age_s": 320.0, "filter_radius": 1.75}},
	{"id": "freshwater_mussel", "label": "Freshwater River Mussel (Unio)", "genome": {"shell_color": Color8(72, 62, 52), "body_color": Color8(196, 168, 152), "siphon_color": Color8(162, 128, 114), "shell_size": 1.35, "max_age_s": 440.0, "filter_radius": 2.15}},
	{"id": "pea_clam", "label": "Fingernail / Pea Clam (Pisidium)", "genome": {"shell_color": Color8(186, 178, 156), "body_color": Color8(224, 216, 198), "siphon_color": Color8(212, 192, 176), "shell_size": 0.64, "max_age_s": 220.0, "filter_radius": 1.10}},
	{"id": "tridacna_clam", "label": "Giant Tridacna Clam (Reef)", "genome": {"shell_color": Color8(216, 208, 188), "body_color": Color8(38, 112, 224), "siphon_color": Color8(72, 218, 204), "shell_size": 1.55, "max_age_s": 480.0, "filter_radius": 2.35}},
]


func _build_plant_preset_dropdown() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = tr("Species preset")
	lbl.custom_minimum_size = Vector2(128, 0)
	lbl.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_SMALL))
	lbl.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ids: Array[String] = [""]
	opt.add_item(tr("(Custom — start from scratch)"))
	for entry_v in RealSpeciesLibrary.entries():
		var entry: Dictionary = entry_v
		if String(entry.get("category", "")) == "floating":
			continue
		var pid: String = String(entry.get("id", ""))
		var cname: String = String(entry.get("common_name", pid))
		opt.add_item("★ " + cname)
		ids.append(pid)
	var sel_idx: int = ids.find(_selected_plant_preset)
	if sel_idx >= 0:
		opt.select(sel_idx)
	opt.item_selected.connect(func(idx: int) -> void:
		if idx >= 0 and idx < ids.size():
			_apply_plant_preset(ids[idx])
	)
	row.add_child(opt)
	_controls_root.add_child(row)


func _apply_plant_preset(preset_id: String) -> void:
	_selected_plant_preset = preset_id
	if preset_id == "":
		return
	for entry_v in RealSpeciesLibrary.entries():
		var entry: Dictionary = entry_v
		if String(entry.get("id", "")) == preset_id:
			var base: Dictionary = _default_genome_for(Kind.PLANT)
			var src: Dictionary = entry.get("genome", {})
			for k in src:
				if k != "ramp_override":
					base[k] = src[k]
			var ramp: Variant = src.get("ramp_override", null)
			if ramp is Array and (ramp as Array).size() >= 2:
				var ra: Array = ramp
				base["_ramp_base"] = ra[0]
				base["_ramp_tip"] = ra[ra.size() - 1]
			base["species"] = "custom_plant"
			base["_display_name"] = String(entry.get("common_name", preset_id))
			_genome = base
			_rebuild_controls()
			_reload_preview()
			if _status != null:
				_status.text = tr("Loaded %s — morph any slider or color.") % String(base["_display_name"])
			return


func _build_coral_preset_dropdown() -> void:
	_build_static_preset_dropdown(CORAL_SPECIES_PRESETS, _selected_coral_preset, _apply_coral_preset)


func _apply_coral_preset(preset_id: String) -> void:
	_selected_coral_preset = preset_id
	_apply_static_preset(Kind.CORAL, CORAL_SPECIES_PRESETS, preset_id, "custom_coral")


func _build_floating_preset_dropdown() -> void:
	_build_static_preset_dropdown(FLOATING_SPECIES_PRESETS, _selected_floating_preset, _apply_floating_preset)


func _apply_floating_preset(preset_id: String) -> void:
	_selected_floating_preset = preset_id
	_apply_static_preset(Kind.FLOATING, FLOATING_SPECIES_PRESETS, preset_id, "custom_floating")


func _build_clam_preset_dropdown() -> void:
	_build_static_preset_dropdown(CLAM_SPECIES_PRESETS, _selected_clam_preset, _apply_clam_preset)


func _apply_clam_preset(preset_id: String) -> void:
	_selected_clam_preset = preset_id
	_apply_static_preset(Kind.CLAM, CLAM_SPECIES_PRESETS, preset_id, "custom_clam")


func _build_shrimp_controls() -> void:
	_controls_root.add_child(PanelTheme.make_section("Start from species"))
	_build_shrimp_preset_dropdown()
	_controls_root.add_child(PanelTheme.make_section("Colors"))
	_add_color("Body", "base_color")
	_add_color("Accent", "accent_color")
	_controls_root.add_child(PanelTheme.make_section("Body"))
	_add_dropdown("Body shape", "body_shape", SHRIMP_BODY_SHAPES)
	_add_slider("Size", "adult_voxel_scale", 0.06, 0.30, 0.01)
	_add_slider("Length", "body_length_factor", 0.75, 1.7, 0.01)
	_add_slider("Rostrum length", "rostrum_length", 0.0, 1.5, 0.05)
	_add_slider("Eye stalks", "eye_stalk_length", 0.0, 1.0, 0.02)
	_add_slider("Abdomen curl", "abdomen_curl", 0.0, 1.0, 0.02)
	_add_slider("Antenna length", "antenna_length_factor", 0.5, 2.5, 0.05)
	_add_slider("Leg length", "leg_length_factor", 0.5, 2.0, 0.05)
	_add_slider("Max speed", "max_speed", 0.4, 1.6, 0.05)
	_controls_root.add_child(PanelTheme.make_section("Claws & pattern"))
	_add_slider("Claw size", "claw_size", 0.0, 1.2, 0.02)
	_add_slider("Claw asymmetry", "claw_asymmetry", 0.0, 1.0, 0.02)
	_add_dropdown("Pattern", "pattern_type", SHRIMP_PATTERNS)
	_controls_root.add_child(PanelTheme.make_section("Defenses & role"))
	_add_slider("Defense spines", "defense_spines", 0.0, 1.0, 0.02)
	_add_slider("Toxin level", "toxin_level", 0.0, 1.0, 0.02)
	_add_check("Cleaner shrimp", "is_cleaner")
	_add_check("Filter fans", "filter_fans")


func _build_snail_controls() -> void:
	_controls_root.add_child(PanelTheme.make_section("Start from species"))
	_build_snail_preset_dropdown()
	_controls_root.add_child(PanelTheme.make_section("Shell"))
	_add_color("Shell color", "shell_color")
	_add_color("Shell banding", "shell_accent_color")
	_add_slider("Shell size", "shell_size", 0.5, 1.6, 0.02)
	_add_dropdown("Shell shape", "shell_shape", SHELL_SHAPES)
	_add_slider("Spire height", "spire_height", 0.4, 2.0, 0.05)
	_add_slider("Whorls", "whorl_count", 3.0, 8.0, 1.0, "%.0f")
	_add_slider("Aperture flare", "aperture_flare", 0.0, 1.0, 0.02)
	_add_dropdown("Pattern", "shell_pattern", SNAIL_PATTERNS)
	_add_slider("Shell spines", "shell_spines", 0.0, 1.0, 0.02)
	_add_slider("Toxin level", "toxin_level", 0.0, 1.0, 0.02)
	_add_check("Operculum", "operculum")
	_controls_root.add_child(PanelTheme.make_section("Body & behavior"))
	_add_color("Body color", "body_color")
	_add_slider("Crawl speed", "crawl_speed", 0.4, 2.0, 0.05)
	_add_slider("Appetite", "appetite", 0.5, 1.8, 0.05)
	_add_slider("Lifespan (s)", "max_age_s", 300.0, 1200.0, 10.0, "%.0f")


func _build_plant_controls() -> void:
	_controls_root.add_child(PanelTheme.make_section("Start from species"))
	_build_plant_preset_dropdown()
	_controls_root.add_child(PanelTheme.make_section("Foliage color"))
	_add_color("Base", "_ramp_base")
	_add_color("Tip", "_ramp_tip")
	_controls_root.add_child(PanelTheme.make_section("Growth"))
	_add_slider("Max height", "max_height", 4.0, 30.0, 1.0, "%.0f")
	_add_slider("Growth rate", "growth_rate", 0.06, 0.55, 0.01)
	_add_slider("Sway", "sway_amplitude", 0.0, 1.0, 0.02)
	_add_slider("Leaf length", "leaf_length", 1.0, 12.0, 1.0, "%.0f")
	_add_slider("Roots", "max_roots", 2.0, 12.0, 1.0, "%.0f")
	_controls_root.add_child(PanelTheme.make_section("Form"))
	_add_dropdown("Leaf form", "leaf_form", LEAF_FORMS)


func _build_coral_controls() -> void:
	_controls_root.add_child(PanelTheme.make_section("Start from species"))
	_build_coral_preset_dropdown()
	_controls_root.add_child(PanelTheme.make_section("Polyp color"))
	_add_color("Base", "_ramp_base")
	_add_color("Tip ramp", "_ramp_tip")
	_add_color("Growth tip", "_tip_color")
	_controls_root.add_child(PanelTheme.make_section("Growth"))
	_add_slider("Max height", "max_height", 4.0, 28.0, 1.0, "%.0f")
	_add_slider("Growth rate", "growth_rate", 0.06, 0.45, 0.01)
	_add_slider("Sway", "sway_amplitude", 0.0, 0.45, 0.01)
	_controls_root.add_child(PanelTheme.make_section("Form"))
	_add_dropdown("Coral form", "coral_form", CORAL_FORMS)


func _build_floating_controls() -> void:
	_controls_root.add_child(PanelTheme.make_section("Start from species"))
	_build_floating_preset_dropdown()
	_controls_root.add_child(PanelTheme.make_section("Floating plant"))
	_add_dropdown("Type", "morph", FLOAT_MORPHS)
	_add_color("Leaf color", "base_color")
	_add_color("Leaf tip", "tip_color")
	_add_slider("Leaf size", "leaf_size", 0.12, 0.7, 0.02)
	_add_slider("Leaf count", "leaf_count", 1.0, 9.0, 1.0, "%.0f")
	_add_slider("Root length", "root_length", 0.05, 1.4, 0.05)
	_add_slider("Spread rate", "spread_rate", 0.2, 2.5, 0.05)


func _build_clam_controls() -> void:
	_controls_root.add_child(PanelTheme.make_section("Start from species"))
	_build_clam_preset_dropdown()
	_controls_root.add_child(PanelTheme.make_section("Shell"))
	_add_color("Shell color", "shell_color")
	_add_slider("Shell size", "shell_size", 0.6, 1.6, 0.02)
	_controls_root.add_child(PanelTheme.make_section("Mantle & siphon"))
	_add_color("Mantle color", "body_color")
	_add_color("Siphon color", "siphon_color")
	_controls_root.add_child(PanelTheme.make_section("Life cycle"))
	_add_slider("Lifespan (s)", "max_age_s", 120.0, 480.0, 10.0, "%.0f")
	_add_slider("Filter radius", "filter_radius", 0.8, 2.4, 0.05)


# ---- Control widget builders -----------------------------------------------

func _add_slider(label: String, key: String, mn: float, mx: float,
		step: float, fmt: String = "%.2f") -> void:
	var vl := Label.new()
	var s: HSlider = PanelTheme.add_slider_row(_controls_root, label, mn, mx, step, vl)
	s.value = clampf(float(_genome.get(key, mn)), mn, mx)
	vl.text = fmt % s.value
	s.value_changed.connect(func(v: float):
		_genome[key] = v
		vl.text = fmt % v
		_on_param_changed())


func _add_dropdown(label: String, key: String, options: Array) -> void:
	var ob: OptionButton = PanelTheme.add_dropdown_row(_controls_root, label)
	var cur: Variant = _genome.get(key)
	for i in options.size():
		ob.add_item(String(options[i][0]))
		ob.set_item_metadata(i, options[i][1])
		if _dropdown_value_matches(options[i][1], cur):
			ob.select(i)
	ob.item_selected.connect(func(idx: int):
		_genome[key] = ob.get_item_metadata(idx)
		_on_param_changed())


func _dropdown_value_matches(option_val: Variant, cur: Variant) -> bool:
	if option_val == cur:
		return true
	# Tail/pattern indices can arrive as int or float from sliders / saves.
	if (option_val is int or option_val is float) and (cur is int or cur is float):
		return int(option_val) == int(cur)
	return false


func _add_check(label: String, key: String) -> void:
	var cb := CheckBox.new()
	cb.text = label
	cb.button_pressed = not not _genome.get(key, false)
	cb.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	cb.toggled.connect(func(p: bool):
		_genome[key] = p
		_on_param_changed())
	_controls_root.add_child(cb)


const _SAFE_PALETTE: Array[Color] = [
	Color(0.93, 0.55, 0.22),
	Color(0.82, 0.24, 0.2),
	Color(0.25, 0.45, 0.78),
	Color(0.22, 0.58, 0.4),
	Color(0.92, 0.84, 0.48),
	Color(0.55, 0.34, 0.72),
	Color(0.9, 0.9, 0.92),
	Color(0.16, 0.17, 0.22),
]


func _nearest_palette(c: Color) -> Color:
	var best: Color = _SAFE_PALETTE[0]
	var best_d: float = 99.0
	for swatch in _SAFE_PALETTE:
		var dr: float = c.r - swatch.r
		var dg: float = c.g - swatch.g
		var db: float = c.b - swatch.b
		var dist: float = dr * dr + dg * dg + db * db
		if dist < best_d:
			best = swatch
			best_d = dist
	return best


func _add_color(label: String, key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_controls_root.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(160, 0)
	l.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	row.add_child(l)
	var cp := ColorPickerButton.new()
	cp.custom_minimum_size = Vector2(0, 28)
	cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cp.edit_alpha = false
	var stored: Variant = _genome.get(key, Color.WHITE)
	var start: Color = stored if stored is Color else Color.WHITE
	cp.color = _nearest_palette(start)
	cp.color_changed.connect(func(c: Color):
		var safe: Color = _nearest_palette(c)
		_genome[key] = safe
		_on_param_changed()
		var drift: float = absf(safe.r - c.r) + absf(safe.g - c.g) + absf(safe.b - c.b)
		if drift > 0.04:
			cp.color = safe)
	row.add_child(cp)


func _on_param_changed() -> void:
	_reload_preview()


# ---- Genome assembly --------------------------------------------------------

func _otype_string() -> String:
	match _kind:
		Kind.SHRIMP: return "shrimp"
		Kind.SNAIL:  return "snail"
		Kind.PLANT:  return "plant"
		Kind.CORAL:  return "coral"
		Kind.FLOATING: return "plant"
		Kind.CLAM:   return "clam"
		_:           return "fish"


# Build the genome dict handed to the spawner / preview. Strips editor-only
# keys (the plant ramp endpoints) and materialises derived fields.
func _current_genome() -> Dictionary:
	var g: Dictionary = _genome.duplicate(true)
	var otype: String = _otype_string()
	g["organism_type"] = otype
	match _kind:
		Kind.FISH:
			g["species"] = "custom_fish"
			g["_display_name"] = "Designer Fish"
		Kind.SHRIMP:
			g["species"] = "custom_shrimp"
			g["_display_name"] = "Designer Shrimp"
		Kind.SNAIL:
			g["species"] = "custom_snail"
			g["snail_name"] = "Designer Snail"
		Kind.PLANT:
			g["species"] = "custom_plant"
			g["plant_name"] = "Designer Plant"
			g["ramp_override"] = _plant_ramp()
			g.erase("_ramp_base")
			g.erase("_ramp_tip")
		Kind.CORAL:
			g["species"] = "custom_coral"
			g["plant_name"] = "Designer Coral"
			g["ramp_override"] = _plant_ramp()
			g["tip_color"] = g.get("_tip_color", Color8(255, 245, 210))
			g.erase("_ramp_base")
			g.erase("_ramp_tip")
			g.erase("_tip_color")
		Kind.FLOATING:
			g["floating"] = true
			g["species"] = "floating_" + String(g.get("morph", "duckweed"))
			g["plant_name"] = "Designer floating plant"
		Kind.CLAM:
			g["species"] = "custom_clam"
			g["clam_name"] = "Designer Clam"
	return g


func _plant_ramp() -> Array:
	var base: Color = _genome.get("_ramp_base", Color8(35, 120, 55))
	var tip: Color = _genome.get("_ramp_tip", Color8(155, 220, 95))
	var ramp: Array = []
	for i in 6:
		ramp.append(base.lerp(tip, float(i) / 5.0))
	return ramp


# ---- Randomize --------------------------------------------------------------

func _randomize() -> void:
	match _kind:
		Kind.FISH:
			var generated: Dictionary = FishGenomeGenerator.random_genome("custom_fish")
			for k in generated:
				_genome[k] = generated[k]
		Kind.SHRIMP:
			_genome["base_color"] = Color.from_hsv(randf(), randf_range(0.5, 1.0), randf_range(0.7, 1.0))
			_genome["accent_color"] = Color.from_hsv(randf(), randf_range(0.2, 0.8), randf_range(0.85, 1.0))
			_genome["adult_voxel_scale"] = randf_range(0.07, 0.26)
			_genome["body_length_factor"] = randf_range(0.8, 1.6)
			_genome["max_speed"] = randf_range(0.5, 1.5)
			_genome["defense_spines"] = randf_range(0.0, 1.0)
			_genome["toxin_level"] = randf_range(0.0, 1.0)
			# Body plan drives the matching appendage genes (crab → stalked eyes
			# + tucked abdomen, lobster → big claw + straight tail, etc.).
			var sshape: String = SHRIMP_BODY_SHAPES[randi() % SHRIMP_BODY_SHAPES.size()][1]
			_genome["body_shape"] = sshape
			var claw: float = randf_range(0.1, 0.6)
			var claw_asym: float = 0.0
			var eye_stalk: float = 0.0
			var abdomen: float = randf_range(0.4, 0.8)
			var antenna: float = randf_range(0.8, 1.5)
			var filter_fans: bool = false
			var rostrum: float = randf_range(0.1, 0.8)
			match sshape:
				"crab":
					eye_stalk = randf_range(0.5, 0.9); abdomen = randf_range(0.8, 1.0)
					antenna = randf_range(0.3, 0.6); rostrum = 0.0
					claw = randf_range(0.4, 0.9); claw_asym = randf_range(0.0, 0.9)
				"lobster":
					claw = randf_range(0.6, 1.1); abdomen = randf_range(0.0, 0.3)
					antenna = randf_range(1.3, 2.2)
				"mantis":
					eye_stalk = randf_range(0.5, 0.9); claw = randf_range(0.4, 0.8)
				_:
					filter_fans = randf() < 0.25
					_genome["is_cleaner"] = randf() < 0.35
			_genome["claw_size"] = claw
			_genome["claw_asymmetry"] = claw_asym
			_genome["eye_stalk_length"] = eye_stalk
			_genome["abdomen_curl"] = abdomen
			_genome["antenna_length_factor"] = antenna
			_genome["leg_length_factor"] = randf_range(0.7, 1.6)
			_genome["rostrum_length"] = rostrum
			_genome["filter_fans"] = filter_fans
			_genome["pattern_type"] = SHRIMP_PATTERNS[randi() % SHRIMP_PATTERNS.size()][1]
			if sshape != "caridean":
				_genome["is_cleaner"] = false
		Kind.SNAIL:
			var sh: float = randf()
			_genome["shell_color"] = Color.from_hsv(sh, randf_range(0.4, 1.0), randf_range(0.6, 1.0))
			_genome["shell_accent_color"] = Color.from_hsv(fposmod(sh + randf_range(-0.1, 0.1), 1.0), randf_range(0.4, 1.0), randf_range(0.25, 0.7))
			_genome["body_color"] = Color.from_hsv(randf(), randf_range(0.2, 0.7), randf_range(0.2, 0.6))
			_genome["shell_size"] = randf_range(0.55, 1.55)
			# Shell shape drives spire / whorl / flare so a tower reads tall,
			# a conch reads flared, etc.
			var shsh: String = SHELL_SHAPES[randi() % SHELL_SHAPES.size()][1]
			_genome["shell_shape"] = shsh
			var spire: float = randf_range(0.8, 1.2)
			var whorls: int = randi_range(3, 6)
			var flare: float = randf_range(0.0, 0.2)
			match shsh:
				"tower":
					spire = randf_range(1.3, 2.0); whorls = randi_range(6, 8)
				"conch":
					flare = randf_range(0.5, 0.9)
				"trochus":
					spire = randf_range(1.0, 1.5); whorls = randi_range(5, 7)
				"ramshorn":
					whorls = randi_range(5, 8)
			_genome["spire_height"] = spire
			_genome["whorl_count"] = whorls
			_genome["aperture_flare"] = flare
			_genome["operculum"] = randf() < 0.4
			_genome["shell_pattern"] = SNAIL_PATTERNS[randi() % SNAIL_PATTERNS.size()][1]
			_genome["shell_spines"] = randf_range(0.0, 0.6)
			_genome["toxin_level"] = randf_range(0.0, 1.0)
			_genome["crawl_speed"] = randf_range(0.5, 1.8)
			_genome["appetite"] = randf_range(0.6, 1.6)
			_genome["max_age_s"] = float(randi_range(360, 1100))
		Kind.PLANT:
			_randomize_plant()
		Kind.CORAL:
			_genome["_ramp_base"] = Color.from_hsv(randf_range(0.0, 0.12), randf_range(0.45, 0.95), randf_range(0.45, 0.85))
			_genome["_ramp_tip"] = Color.from_hsv(randf_range(0.05, 0.18), randf_range(0.35, 0.85), randf_range(0.75, 1.0))
			_genome["_tip_color"] = Color.from_hsv(randf_range(0.08, 0.2), randf_range(0.2, 0.7), randf_range(0.85, 1.0))
			_genome["max_height"] = float(randi_range(6, 22))
			_genome["growth_rate"] = randf_range(0.1, 0.38)
			_genome["sway_amplitude"] = randf_range(0.02, 0.35)
			_genome["coral_form"] = CORAL_FORMS[randi() % CORAL_FORMS.size()][1]
		Kind.FLOATING:
			var fh: float = randf_range(0.22, 0.38)
			_genome["morph"] = FLOAT_MORPHS[randi() % FLOAT_MORPHS.size()][1]
			_genome["base_color"] = Color.from_hsv(fh, randf_range(0.45, 0.75), randf_range(0.4, 0.62))
			_genome["tip_color"] = Color.from_hsv(fposmod(fh - 0.03, 1.0), randf_range(0.4, 0.7), randf_range(0.62, 0.9))
			_genome["leaf_size"] = randf_range(0.16, 0.6)
			_genome["leaf_count"] = float(randi_range(2, 8))
			_genome["root_length"] = randf_range(0.15, 1.1)
			_genome["spread_rate"] = randf_range(0.5, 2.0)
		Kind.CLAM:
			# Previously the Clam tab's Randomize did nothing — now it rolls a
			# coherent clam like every other type.
			var ch: float = randf_range(0.04, 0.16)
			_genome["shell_color"] = Color.from_hsv(ch, randf_range(0.2, 0.5), randf_range(0.5, 0.85))
			_genome["body_color"] = Color.from_hsv(fposmod(ch + 0.03, 1.0), randf_range(0.2, 0.5), randf_range(0.6, 0.9))
			_genome["siphon_color"] = Color.from_hsv(fposmod(randf_range(0.92, 1.05), 1.0), randf_range(0.3, 0.6), randf_range(0.6, 0.9))
			_genome["shell_size"] = randf_range(0.6, 1.6)
			_genome["filter_radius"] = randf_range(1.0, 2.4)
			_genome["max_age_s"] = float(randi_range(180, 360))
	_rebuild_controls()
	_reload_preview()


func _randomize_plant(plant_seed: int = -1) -> void:
	# Generated designer plants are the intentional production consumer of the
	# constrained sampler. Hand-authored library stock remains exact.
	_genome = ProceduralPlantSpecies.sample(plant_seed)
	var ramp: Array = _genome.get("ramp_override", [])
	if ramp.size() == 6:
		_genome["_ramp_base"] = ramp[0]
		_genome["_ramp_tip"] = ramp[5]
	_genome.erase("ramp_override")


# ---- Spawning into the tank -------------------------------------------------

func _resolve_world() -> void:
	if _world != null and is_instance_valid(_world):
		return
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var scene: Node = (ml as SceneTree).current_scene
		if scene != null:
			_world = scene.get_node_or_null("SubViewport/World")
	if _world == null and ml is SceneTree:
		var found: Node = (ml as SceneTree).root.find_child("World", true, false)
		if found is Node3D:
			_world = found


func _add_to_tank(count: int) -> void:
	_resolve_world()
	if _world == null or not _world.has_method("spawn_library_entry"):
		_status.text = tr("Tank not available right now.")
		return
	var otype: String = _otype_string()
	var added: int = 0
	var genome: Dictionary = _current_genome()
	for i in count:
		if _world.spawn_library_entry(genome, otype):
			added += 1
	if added > 0:
		_status.text = tr("Added %d %s to the tank.") % [added, _kind_plural(added)]
	else:
		var reason: Variant = _world.get("last_spawn_failure")
		_status.text = String(reason) if reason is String and not String(reason).is_empty() \
			else tr("Could not place any (tank may be full).")


func _kind_plural(n: int) -> String:
	match _kind:
		Kind.SHRIMP: return "shrimp"
		Kind.SNAIL:  return "snail" if n == 1 else "snails"
		Kind.PLANT:  return "plant" if n == 1 else "plants"
		Kind.CORAL:  return "coral" if n == 1 else "corals"
		Kind.FLOATING: return "floating plant" if n == 1 else "floating plants"
		Kind.CLAM:   return "clam" if n == 1 else "clams"
		_:           return "fish"


# ---- Live preview -----------------------------------------------------------

func _build_preview_world() -> void:
	_preview_viewport = SubViewport.new()
	_preview_viewport.size = PREVIEW_SIZE
	_preview_viewport.transparent_bg = true
	_preview_viewport.own_world_3d = true
	_preview_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

	_preview_root = Node3D.new()
	_preview_root.name = "PreviewRoot"
	_preview_viewport.add_child(_preview_root)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.03, 0.04, 0.08, 1.0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.78, 0.85, 0.96, 1.0)
	e.ambient_light_energy = 0.9
	env.environment = e
	_preview_root.add_child(env)

	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.96, 0.88, 1.0)
	key.light_energy = 0.8
	key.transform = Transform3D(Basis().rotated(Vector3.RIGHT, -0.6).rotated(Vector3.UP, -0.7), Vector3.ZERO)
	_preview_root.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.5, 0.62, 0.88, 1.0)
	fill.light_energy = 0.35
	fill.transform = Transform3D(Basis().rotated(Vector3.RIGHT, 0.4).rotated(Vector3.UP, 2.6), Vector3.ZERO)
	_preview_root.add_child(fill)

	var sphere_mat := StandardMaterial3D.new()
	sphere_mat.albedo_color = Color(0.45, 0.65, 0.95, 0.08)
	sphere_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sphere_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	sphere_mat.emission_enabled = true
	sphere_mat.emission = Color(0.30, 0.50, 0.80, 1.0)
	sphere_mat.emission_energy_multiplier = 0.35
	var sphere := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = SPHERE_RADIUS
	sphere_mesh.height = SPHERE_RADIUS * 2.0
	sphere_mesh.radial_segments = 32
	sphere_mesh.rings = 16
	sphere.mesh = sphere_mesh
	sphere.material_override = sphere_mat
	_preview_root.add_child(sphere)

	_preview_pivot = Node3D.new()
	_preview_pivot.name = "Pivot"
	_preview_root.add_child(_preview_pivot)

	_preview_cam = Camera3D.new()
	_preview_cam.fov = 35.0
	_preview_cam.near = 0.05
	_preview_cam.far = 50.0
	_preview_root.add_child(_preview_cam)
	_apply_preview_camera()


func _apply_preview_camera() -> void:
	if _preview_cam == null:
		return
	var x: float = sin(_preview_yaw) * cos(_preview_pitch) * _cam_distance
	var z: float = cos(_preview_yaw) * cos(_preview_pitch) * _cam_distance
	var y: float = sin(_preview_pitch) * _cam_distance + PREVIEW_CAM_HEIGHT
	var origin := Vector3(x, y, z)
	var target := Vector3(0, _cam_target_y, 0)
	_preview_cam.position = origin
	var dir := target - origin
	if dir.length_squared() < 0.0001:
		return
	_preview_cam.basis = Basis.looking_at(dir.normalized(), Vector3.UP)


func _clear_preview_creature() -> void:
	if _preview_creature != null and is_instance_valid(_preview_creature):
		_preview_creature.queue_free()
	_preview_creature = null


func _reload_preview() -> void:
	if _preview_pivot == null or not visible:
		return
	_clear_preview_creature()
	var g: Dictionary = _current_genome()
	match _kind:
		Kind.SHRIMP: _preview_creature = _spawn_preview_shrimp(g)
		Kind.SNAIL:  _preview_creature = _spawn_preview_snail(g)
		Kind.PLANT:  _preview_creature = _spawn_preview_plant(g)
		Kind.CORAL:  _preview_creature = _spawn_preview_coral(g)
		Kind.FLOATING: _preview_creature = _spawn_preview_floating(g)
		Kind.CLAM:   _preview_creature = _spawn_preview_clam(g)
		_:           _preview_creature = _spawn_preview_fish(g)
	_request_preview_frame()


func _freeze(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)


func _spawn_preview_fish(g: Dictionary) -> Node3D:
	var f := Fish.new()
	_preview_pivot.add_child(f)
	f.position = Vector3.ZERO
	g.erase("preferred_y_frac")
	f.maturity = Fish.MATURITY_ADULT
	f.init_genome(g)
	f.pose_as_adult_portrait()
	f.scale = Vector3.ONE
	f.target_velocity = Vector3.ZERO
	f.speed = 0.0
	f.heading = Vector3(3, 0, -1)
	f.basis = Basis.looking_at(Vector3(0, 0, -1), Vector3.UP)
	_freeze(f)
	return f


func _spawn_preview_shrimp(g: Dictionary) -> Node3D:
	var s := Shrimp.new()
	_preview_pivot.add_child(s)
	s.maturity = Shrimp.MATURITY_ADULT
	s.init_genome(g)
	s.position = Vector3(0, 0.05, 0)
	s.scale = Vector3.ONE * SHRIMP_PREVIEW_SCALE
	s.velocity = Vector3.ZERO
	s.speed = 0.0
	s.heading = Vector3(0, 0, -1)
	_freeze(s)
	return s


func _spawn_preview_plant(g: Dictionary) -> Node3D:
	var p := Plant.new()
	_preview_pivot.add_child(p)
	p.position = Vector3(0, -0.7, 0)
	var ramp: Variant = g.get("ramp_override", [])
	if ramp is Array and (ramp as Array).size() == 6:
		p.ramp_override = (ramp as Array).duplicate()
	p.init(mini(6, int(g.get("max_height", 8))), {
		"max_height": int(g.get("max_height", 12)),
		"growth_rate": float(g.get("growth_rate", 0.18)),
		"sway_amplitude": float(g.get("sway_amplitude", 0.25)),
		"leaf_form": String(g.get("leaf_form", "ribbon")),
		"leaf_length": int(g.get("leaf_length", 4)),
	})
	_freeze(p)
	return p


func _spawn_preview_coral(g: Dictionary) -> Node3D:
	var c := Coral.new()
	_preview_pivot.add_child(c)
	c.position = Vector3(0, -0.7, 0)
	c.coral_form = String(g.get("coral_form", "dome"))
	c.tip_color = g.get("tip_color", Color8(255, 245, 215))
	var ramp: Variant = g.get("ramp_override", [])
	if ramp is Array and (ramp as Array).size() == 6:
		c.ramp_override = (ramp as Array).duplicate()
	c.init(mini(5, int(g.get("max_height", 10))), {
		"max_height": int(g.get("max_height", 12)),
		"growth_rate": float(g.get("growth_rate", 0.18)),
		"sway_amplitude": float(g.get("sway_amplitude", 0.08)),
	})
	_freeze(c)
	return c


func _spawn_preview_floating(g: Dictionary) -> Node3D:
	var fp := FloatingPlant.new()
	_preview_pivot.add_child(fp)
	fp.position = Vector3(0, 0.1, 0)
	# Scale up so the small surface plant fills the preview sphere.
	fp.scale = Vector3.ONE * 2.6
	fp.init_genome(g)
	return fp


func _spawn_preview_clam(g: Dictionary) -> Node3D:
	var cl: Node3D = preload("res://scripts/clam.gd").new()
	_preview_pivot.add_child(cl)
	# Anchor low + scale up so the small shell + siphon read in the
	# preview sphere. Clams hug the substrate in real placement.
	cl.position = Vector3(0, -0.55, 0)
	cl.scale = Vector3.ONE * 3.6
	cl.maturity = 1   # MATURITY_ADULT
	cl.init_genome(g)
	_freeze(cl)
	return cl


# Snail: a plain Node3D with a small voxel shell (do NOT attach snail.gd —
# its _process would crawl the mesh out of the preview sphere).
func _spawn_preview_snail(g: Dictionary) -> Node3D:
	var sn := Node3D.new()
	sn.name = "PreviewSnail"
	_preview_pivot.add_child(sn)
	sn.position = Vector3(0, 0.0, 0)
	sn.rotation.y = PI * 0.5
	sn.scale = Vector3.ONE * SNAIL_PREVIEW_SCALE
	# Build the shell from the shared module so the preview matches the live
	# snail exactly — every shape, spire height, whorl count, pattern, flare
	# and operculum, instead of the old 4-shape preview stub.
	var add_box := func(par: Node3D, pos: Vector3, sz: Vector3, col: Color) -> void:
		_snail_box(par, pos, sz, VoxelMat.make_fauna(col))
	SnailShell.build(sn, g, add_box)
	return sn


func _snail_box(parent: Node3D, pos: Vector3, box_size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMat.get_box(box_size)
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)


# ---- Preview rendering control ----------------------------------------------

func _process(dt: float) -> void:
	if not visible:
		return
	if _preview_auto:
		_preview_frame_accum += dt
		if _preview_frame_accum >= PREVIEW_FRAME_INTERVAL:
			_preview_frame_accum = 0.0
			_preview_yaw -= PREVIEW_FRAME_INTERVAL * AUTO_ORBIT_SPEED
			_apply_preview_camera()
			_request_preview_frame()


func _preview_viewport_ok() -> bool:
	return _preview_viewport != null and is_instance_valid(_preview_viewport)


func _resume_preview_rendering() -> void:
	if not _preview_viewport_ok():
		return
	if _preview_viewport.get_parent() != self:
		add_child(_preview_viewport)
		move_child(_preview_viewport, 0)
	if _preview_texture_rect != null:
		_preview_texture_rect.texture = _preview_viewport.get_texture()
	_apply_preview_camera()
	_preview_frame_accum = 0.0
	_request_preview_frame()


func _pause_preview_rendering() -> void:
	if not _preview_viewport_ok():
		return
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _preview_viewport.get_parent() == self:
		remove_child(_preview_viewport)


func _request_preview_frame() -> void:
	if not _preview_viewport_ok():
		return
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_preview_dragging = mb.pressed
			_preview_drag_last = mb.position
			if mb.pressed:
				_preview_auto = false
	elif event is InputEventMouseMotion and _preview_dragging:
		var mm := event as InputEventMouseMotion
		var delta: Vector2 = mm.position - _preview_drag_last
		_preview_drag_last = mm.position
		_preview_yaw -= delta.x * DRAG_SENSITIVITY
		_preview_pitch = clampf(_preview_pitch + delta.y * DRAG_SENSITIVITY, -1.2, 1.2)
		_apply_preview_camera()
		_request_preview_frame()
