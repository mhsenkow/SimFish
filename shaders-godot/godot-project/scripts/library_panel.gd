# Life Library overlay.
#
# Full-screen modal that lists every genotype the player has discovered
# across fish, shrimp, snails, and plants.
# (per-tank + globally pinned), shows one selected species spinning inside
# a faint containment sphere in its own SubViewport, and exposes a genome
# readout. Supports pinning and re-spawning discovered genomes back into
# the active tank so selection can be intentionally guided by the player.
#
# Layout:
#   [ tabs: This Tank | Global ]
#   ┌──────────┬─────────────────────┬───────────────┐
#   │ species  │      preview        │   genome      │
#   │   list   │   (SubViewport)     │   readout +   │
#   │          │   floating fish     │   pin button  │
#   │          │   in sphere         │               │
#   └──────────┴─────────────────────┴───────────────┘
#
# The preview SubViewport owns its own 3D world (so it doesn't share env /
# lighting with the main tank), runs at 384×384, and contains:
#   - a transparent containment sphere mesh
#   - a Pivot Node3D that we rotate (mouse drag / auto-orbit)
#   - one Fish instance, added to Pivot, never registered with a SimDriver
#     so it has no behavior — just its passive swim animation (fins + tail
#     wiggle from _motion_substep when sim is null).

extends PanelContainer

# Visual constants -----------------------------------------------------------

const PREVIEW_SIZE := Vector2i(384, 384)
const PREVIEW_CAM_DISTANCE: float = 2.65
const PREVIEW_CAM_HEIGHT: float = 0.32
const SPHERE_RADIUS: float = 1.55
const AUTO_ORBIT_SPEED: float = 0.35   # rad/s
const DRAG_SENSITIVITY: float = 0.012
const SHRIMP_PREVIEW_SCALE: float = 2.8
const SNAIL_PREVIEW_SCALE: float = 1.6
const PREVIEW_FRAME_INTERVAL: float = 1.0 / 12.0
const MAX_LIST_LINEAGE_EDGES: int = 180
const COMPACT_WIDTH_THRESHOLD: float = 1100.0

# Tabs -----------------------------------------------------------------------

enum Scope { TANK, GLOBAL, ECOSYSTEM, SPECIES }

const RealSpeciesLibrary = preload("res://scripts/real_species_library.gd")
const SnailShell = preload("res://scripts/snail_shell.gd")
const CreatureCreator = preload("res://scripts/creature_creator.gd")

# Static catalog of the maintenance / environmental entities that don't
# go through the regular SpeciesLibrary discovery flow. These appear
# automatically when conditions warrant — bristle worms surface at
# night, tubifex patches grow in dirty water, biofilm peaks as the
# tank ages, etc. The Ecosystem tab pulls from this list with live
# counts patched in from the active world.
const ECOSYSTEM_CATALOG: Array[Dictionary] = [
	{
		"species_key": "ecosystem:clam",
		"display_name": "Freshwater clam",
		"organism_type": "ecosystem",
		"role": "Filter feeder",
		"icon": "🦪",
		"swatches": [Color8(170, 145, 110), Color8(225, 185, 170), Color8(195, 140, 140)],
		"description": "Sessile bivalves planted on the substrate. Open their hinged shells to siphon-feed on waste particles drifting nearby, depositing nutrients back to the substrate. The third major detritivore alongside shrimp + snails.",
		"trigger": "Spawned with the initial freshwater stocking; 3–6 per tank.",
		"grazed_by": "Mantis shrimp (saltwater predator only).",
		"world_count_path": "clams_size",
	},
	{
		"species_key": "ecosystem:trumpet_snail",
		"display_name": "Malaysian trumpet snail",
		"organism_type": "ecosystem",
		"role": "Substrate burrower",
		"icon": "🌀",
		"swatches": [Color8(150, 122, 84), Color8(170, 142, 102), Color8(190, 162, 122)],
		"description": "Tube-shelled burrowers that spend the day buried with only their shell tip visible. Emerge at night to crawl + graze. Slowly aerate the substrate from below — a real benefit in dense planted tanks.",
		"trigger": "Spawned with the initial freshwater stocking; 4–7 per tank.",
		"grazed_by": "Snail-predator fish (puffer, loaches).",
		"world_count_path": "group:trumpet_snails",
	},
	{
		"species_key": "ecosystem:bristle_worm",
		"display_name": "Bristle worm",
		"organism_type": "ecosystem",
		"role": "Nocturnal detritivore",
		"icon": "〰️",
		"swatches": [Color8(220, 200, 170), Color8(245, 235, 210)],
		"description": "Pale tan worms with white side-bristles that hide in the substrate during the day, then emerge after dusk to crawl and eat decaying matter. Distinct from the brown mulm-bound wriggle worms — bristle worms wave-wriggle the full length of their thin body.",
		"trigger": "Freshwater spawn; 2–4 per tank. Hide during the day, surface at night.",
		"grazed_by": "Larger fish during night feeds.",
		"world_count_path": "wriggle_root:BristleWorm",
	},
	{
		"species_key": "ecosystem:sea_cucumber",
		"display_name": "Sea cucumber",
		"organism_type": "ecosystem",
		"role": "Sand-bed sifter",
		"icon": "🥒",
		"swatches": [Color8(150, 116, 80), Color8(112, 84, 56), Color8(195, 165, 125)],
		"description": "Saltwater-only floor crawler with a segmented body and feeding-tentacle fan at its head. Glacial pace; every few seconds it sweeps nearby waste into itself and deposits oxygenating pellets back to the sand. Essential to keeping a reef sand bed from going anaerobic.",
		"trigger": "Spawned with saltwater scenarios only; 2–3 per reef tank.",
		"grazed_by": "Not preyed on in this sim (real ones have toxic anti-predator defenses).",
		"world_count_path": "group:sea_cucumbers",
	},
	{
		"species_key": "ecosystem:tubifex",
		"display_name": "Tubifex worm patch",
		"organism_type": "ecosystem",
		"role": "Chemistry warning",
		"icon": "🩸",
		"swatches": [Color8(145, 38, 32), Color8(180, 58, 48), Color8(210, 90, 70)],
		"description": "Bundles of writhing red worms that appear on the substrate when ammonia > 0.40 or nitrite > 0.55. The visible signal that your tank chemistry is rough — they thrive in unprocessed nitrogen. Despawn as the cycle clears or get grazed by bottom-feeding fish.",
		"trigger": "Triggered by ammonia or nitrite spikes during cycling.",
		"grazed_by": "Bottom-dwelling fish (cory, mudsifter).",
		"world_count_path": "tubifex_root:size",
	},
	{
		"species_key": "ecosystem:mycelium",
		"display_name": "Mycelium patch",
		"organism_type": "ecosystem",
		"role": "Decomposer fungus",
		"icon": "🤍",
		"swatches": [Color8(245, 240, 230), Color8(232, 226, 215), Color8(252, 248, 240)],
		"description": "Pale white filaments that emerge on decaying fish corpses post-death (about 55% of deaths produce a visible patch). Filaments grow over 15 sim seconds, then taper out as the body breaks down. Grazeable by shrimp + snails.",
		"trigger": "Spawned on fish deaths when the cleanup crew can't keep up.",
		"grazed_by": "Shrimp, snails.",
		"world_count_path": "mycelium_root:size",
	},
	{
		"species_key": "ecosystem:biofilm",
		"display_name": "Biofilm patch",
		"organism_type": "ecosystem",
		"role": "Microbial mat",
		"icon": "✨",
		"swatches": [Color8(238, 232, 218), Color8(225, 220, 200), Color8(232, 225, 210)],
		"description": "Pale slime sheets that grow on driftwood + rocks as the tank matures. Distinct from the shader biofilm tint on the wood — these are physical voxel patches that snails + shrimp can graze. Tracks the wood-biofilm aging progress, so they peak around 5 sim-minutes in.",
		"trigger": "Grows on driftwood (~70%) + rocks (~30%) as tank ages.",
		"grazed_by": "Shrimp, snails.",
		"world_count_path": "biofilm_root:size",
	},
	{
		"species_key": "ecosystem:wriggle_worm",
		"display_name": "Wriggle worm (mulm)",
		"organism_type": "ecosystem",
		"role": "Mulm carpet detritivore",
		"icon": "🪱",
		"swatches": [Color8(115, 85, 60), Color8(126, 95, 66), Color8(145, 120, 88)],
		"description": "Small brown worms that live on the mulm carpet — visible signal that your detrital cycle is healthy. They wave-wriggle in place + drift slowly along the substrate. Population tracks the mulm density: more poop, more worms, more processing.",
		"trigger": "Population scales with mulm carpet density.",
		"grazed_by": "Bottom-dwelling fish, shrimp.",
		"world_count_path": "wriggle_root:size",
	},
	{
		"species_key": "ecosystem:microfauna",
		"display_name": "Daphnia / copepod swarm",
		"organism_type": "ecosystem",
		"role": "Tiny prey",
		"icon": "🌫️",
		"swatches": [Color8(220, 230, 250), Color8(200, 215, 245)],
		"description": "Drifting clouds of microscopic crustaceans. About 18% of microfauna spawns drop as a tight 6–10 individual cluster instead of scattered singles, so swarms read as localized prey clouds the fish actively pursue. Filtered out by hang-on-back filter intakes.",
		"trigger": "Always present; population tracked by world's microfauna carrying capacity.",
		"grazed_by": "All fish, especially fry; bladderwort (carnivorous plant, future).",
		"world_count_path": "microfauna_root:size",
	},
	{
		"species_key": "ecosystem:algae_cluster",
		"display_name": "Algae cluster",
		"organism_type": "ecosystem",
		"role": "Primary producer + indicator",
		"icon": "🟢",
		"swatches": [Color8(120, 165, 60), Color8(95, 145, 70), Color8(140, 180, 80)],
		"description": "Photosynthetic algae spawning in four distinct kinds: substrate clusters (default), surface scum at the air-water film, hair algae on hardscape, and GSA (green spot algae) dots on the glass. Bloom dynamics tie to nutrient pressure × plant shortage × floater coverage.",
		"trigger": "Spawns based on bloom_pressure (nutrients vs. plant biomass).",
		"grazed_by": "Otocinclus, plecos, shrimp, algae-grazer fish.",
		"world_count_path": "sim:algae",
	},
]
enum TypeFilter { ALL, FISH, SHRIMP, SNAIL, PLANT }
enum ViewMode { LIST, TREE }

var _scope: int = Scope.TANK
var _type_filter: int = TypeFilter.ALL
var _view_mode: int = ViewMode.LIST

# UI refs (resolved in _build_ui) --------------------------------------------

var _list_root: VBoxContainer = null
var _list_host: Control = null
var _lineage_layer: Control = null
var _row_by_key: Dictionary = {}
var _lineage_edges: Array = []
var _filter_all: Button = null
var _filter_fish: Button = null
var _filter_shrimp: Button = null
var _filter_snail: Button = null
var _filter_plant: Button = null
var _view_list_btn: Button = null
var _view_tree_btn: Button = null
var _list_panel: Control = null
var _tree_scroll: ScrollContainer = null
var _lineage_tree: LineageTreeView = null
var _tab_tank: Button = null
var _tab_global: Button = null
var _tab_ecosystem: Button = null
var _tab_species: Button = null
var _trait_filter: String = ""
var _trait_chips: Array[Button] = []
var _search_query: String = ""
var _search_input: LineEdit = null
var _list_count_label: Label = null

var _preview_viewport: SubViewport = null
var _preview_root: Node3D = null
var _preview_pivot: Node3D = null
var _preview_creature: Node3D = null
var _preview_cam: Camera3D = null
var _preview_texture_rect: TextureRect = null
var _preview_yaw: float = 0.6
var _preview_pitch: float = 0.05
var _preview_auto: bool = true
var _preview_dragging: bool = false
var _preview_drag_last: Vector2 = Vector2.ZERO
var _preview_frame_accum: float = 0.0
var _sim_saved_time_scale: float = 1.0
var _sim_paused_for_panel: bool = false
var _sim_roster_bound: bool = false

var _detail_name: Label = null
var _detail_source_badge: Label = null
var _detail_meta: Label = null
var _detail_swatches: HBoxContainer = null
var _detail_traits: VBoxContainer = null
var _detail_chips: HBoxContainer = null
var _detail_sentence: Label = null
var _detail_genome_label: Label = null
var _preview_column: Control = null
var _pin_button: Button = null
var _spawn_count: SpinBox = null
var _spawn_button: Button = null
var _share_button: Button = null
var _import_button: Button = null

var _body: HBoxContainer
var _list_column: Control
var _detail_scroll: ScrollContainer
var _detail_body: VBoxContainer
var _compact_layout: bool = false
var _genome_drawer_btn: Button = null
var _genome_drawer_open: bool = false

var _selected_key: String = ""
var _selected_genome: Dictionary = {}
var _selected_organism_type: String = ""
var _list_refresh_pending: bool = false
var _preview_epoch: int = 0
var _scope_group: ButtonGroup = ButtonGroup.new()
var _type_group: ButtonGroup = ButtonGroup.new()
var _view_group: ButtonGroup = ButtonGroup.new()
var _lineage_hint: Label = null


func _ready() -> void:
	_close_panel()
	_build_ui()
	_build_preview_world()
	apply_responsive_layout(get_viewport().get_visible_rect().size.x)
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	_apply_mobile_layout()
	var lib := AppServices.species_library()
	if lib != null and not lib.library_changed.is_connected(_on_library_changed):
		lib.library_changed.connect(_on_library_changed)


func _on_viewport_size_changed() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		apply_responsive_layout(vp.get_visible_rect().size.x)


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.disconnect(_on_viewport_size_changed)
	var lib := AppServices.species_library()
	if lib != null and lib.library_changed.is_connected(_on_library_changed):
		lib.library_changed.disconnect(_on_library_changed)
	# Closing detaches the preview viewport to stop its rendering. It still
	# belongs to this panel and must be released when leaving the tank.
	if is_instance_valid(_preview_viewport) and _preview_viewport.get_parent() == null:
		_preview_viewport.free()
	_preview_viewport = null


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if visible:
		return
	visible = true
	show()
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 200
	_apply_mobile_layout()
	apply_responsive_layout(get_viewport().get_visible_rect().size.x)
	_backfill_discoveries_from_tank()
	_refresh_list()
	set_process(true)
	_pause_sim_for_modal()
	_bind_sim_roster(true)
	_resume_preview_rendering()


# Open (or, if already open, retarget) the panel onto a specific species.
# Residents deep-links use discovery keys (Tank scope). Catalog keys that
# begin with "species:" / "ecosystem:" route to those tabs instead of silently
# missing under Tank.
func select_species(species_key: String, tree: bool = false) -> void:
	open()
	if _search_input != null and _search_query != "":
		_search_input.text = ""
		_search_query = ""
	_set_type_filter(TypeFilter.ALL)
	_set_view_mode(ViewMode.TREE if tree else ViewMode.LIST)
	var want_scope: int = Scope.TANK
	if species_key.begins_with("species:"):
		want_scope = Scope.SPECIES
	elif species_key.begins_with("ecosystem:"):
		want_scope = Scope.ECOSYSTEM
	_set_scope(want_scope)
	# Scope early-return skips refresh; always rebuild so deep-links land.
	if not _row_by_key.has(species_key):
		_refresh_list()
	if species_key != "" and _row_by_key.has(species_key):
		_on_list_item_pressed(species_key)
		return
	if species_key == "":
		return
	# Discovery miss: try Species catalog by stocking id when Residents linked
	# a tank genotype that has not been journaled yet.
	if want_scope == Scope.TANK:
		var catalog_key: String = _catalog_key_for_discovery(species_key)
		if catalog_key != "":
			_set_scope(Scope.SPECIES)
			_refresh_list()
			if _row_by_key.has(catalog_key):
				_on_list_item_pressed(catalog_key)
				if _detail_meta != null:
					_detail_meta.text = tr("Showing catalog entry — not yet a tank discovery.")
				return
	if _detail_meta != null:
		_detail_meta.text = tr("That species is not in this library view yet.")


func close() -> void:
	if not visible:
		_close_panel()
		return
	_close_panel()


func _close_panel() -> void:
	visible = false
	hide()
	var main: Node = get_tree().current_scene
	if main != null and main.has_method("on_modal_closed"):
		main.on_modal_closed( "library")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 0
	set_process(false)
	_resume_sim_after_modal()
	_bind_sim_roster(false)
	_pause_preview_rendering()
	if _preview_texture_rect != null:
		_preview_texture_rect.visible = false


func _apply_mobile_layout() -> void:
	if not (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		return
	# Full-screen on phones so the modal reads clearly and the preview
	# SubViewport cannot sit as a stray black rect in the corner.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_offsets_preset(Control.PRESET_FULL_RECT)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed:
		var k: InputEventKey = event
		if k.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()


# ---- Layout -----------------------------------------------------------------


func _build_ui() -> void:
	# Background dim. We render a ColorRect filling the whole panel before any
	# content so the underlying tank reads as "behind glass" rather than fully
	# obscured — players still get a sense the sim is alive back there.
	PanelTheme.apply_modal_chrome(self)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(outer)

	# ---- Header (house pattern: title + ×), unified scope + trait bar below ----
	outer.add_child(PanelTheme.make_panel_header("Life Library", close))
	var nav_bar := HFlowContainer.new()
	nav_bar.add_theme_constant_override("h_separation", PanelTheme.SPACE_2)
	nav_bar.add_theme_constant_override("v_separation", PanelTheme.SPACE_1)
	outer.add_child(nav_bar)

	_tab_tank = _make_tab_button("This Tank", true)
	_tab_tank.button_group = _scope_group
	_tab_tank.pressed.connect(func(): _set_scope(Scope.TANK))
	nav_bar.add_child(_tab_tank)
	_tab_global = _make_tab_button("Global  📌", false)
	_tab_global.button_group = _scope_group
	_tab_global.pressed.connect(func(): _set_scope(Scope.GLOBAL))
	nav_bar.add_child(_tab_global)
	_tab_ecosystem = _make_tab_button("Ecosystem 🦠", false)
	_tab_ecosystem.button_group = _scope_group
	_tab_ecosystem.pressed.connect(func(): _set_scope(Scope.ECOSYSTEM))
	nav_bar.add_child(_tab_ecosystem)
	_tab_species = _make_tab_button("Species 🌿", false)
	_tab_species.button_group = _scope_group
	_tab_species.pressed.connect(func(): _set_scope(Scope.SPECIES))
	nav_bar.add_child(_tab_species)

	var nav_sep := VSeparator.new()
	nav_sep.custom_minimum_size = Vector2(2, 20)
	nav_sep.modulate = Color(1.0, 1.0, 1.0, 0.35)
	nav_bar.add_child(nav_sep)

	for trait_name in ["Warm", "Small", "Calm"]:
		var chip := _make_filter_button(trait_name, false)
		chip.focus_mode = Control.FOCUS_ALL
		var picked: String = trait_name.to_lower()
		var this_chip: Button = chip
		chip.toggled.connect(func(on: bool) -> void:
			var chosen: String = picked if on else ""
			_set_trait_filter(chosen, this_chip))
		nav_bar.add_child(chip)
		_trait_chips.append(chip)

	outer.add_child(PanelTheme.make_rule())

	# ---- Body (three framed archive columns) ----
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", PanelTheme.SPACE_3)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)

	_body = body
	_list_column = _build_list_column()
	body.add_child(_list_column)
	_preview_column = _build_preview_column()
	body.add_child(_preview_column)
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.name = "SpeciesDetails"
	_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.add_theme_stylebox_override("panel", _make_column_surface())
	body.add_child(_detail_scroll)
	_detail_body = VBoxContainer.new()
	_detail_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_body.add_theme_constant_override("separation", PanelTheme.SPACE_3)
	_detail_scroll.add_child(_detail_body)
	_detail_body.add_child(_build_detail_column())
	outer.add_child(PanelTheme.make_rule())
	var actions := HFlowContainer.new()
	actions.name = "LibraryActions"
	actions.alignment = FlowContainer.ALIGNMENT_END
	actions.add_theme_constant_override("h_separation", PanelTheme.SPACE_2)
	actions.add_theme_constant_override("v_separation", PanelTheme.SPACE_2)
	_spawn_count = SpinBox.new()
	_spawn_count.name = "StockQuantity"
	_spawn_count.min_value = 1
	_spawn_count.max_value = 30
	_spawn_count.step = 1
	_spawn_count.value = 1
	_spawn_count.prefix = tr("Qty ")
	_spawn_count.custom_minimum_size = Vector2(96, 0)
	_spawn_count.tooltip_text = tr("How many to add to the tank")
	actions.add_child(_spawn_count)
	for button in [_share_button, _import_button, _spawn_button, _pin_button]:
		actions.add_child(button)
	outer.add_child(actions)
	PanelTheme.fit_panel_content(outer)


# Below COMPACT_WIDTH_THRESHOLD: list + preview; genome lives in a toggled
# drawer. Wider viewports open a generous three-column specimen gallery.
func apply_responsive_layout(vp_width: float) -> void:
	if _body == null:
		return
	var compact: bool = vp_width < COMPACT_WIDTH_THRESHOLD
	if compact:
		PanelTheme.clamp_panel_width(self, vp_width)
	else:
		var gallery_w: float = clampf(vp_width - 104.0, 960.0, 1280.0)
		custom_minimum_size.x = gallery_w
	_list_column.custom_minimum_size.x = 180.0 if compact else 284.0
	if _list_host != null:
		_list_host.custom_minimum_size.y = 40.0 if compact else 120.0
	_detail_scroll.custom_minimum_size.x = 240.0 if compact else 320.0
	if _preview_column != null:
		_preview_column.custom_minimum_size.x = 0.0 if compact else 360.0
	if _genome_drawer_btn != null:
		_genome_drawer_btn.visible = compact
		if not compact and _genome_drawer_open:
			_genome_drawer_open = false
			_genome_drawer_btn.set_pressed_no_signal(false)
	if compact != _compact_layout:
		_compact_layout = compact
		if _preview_column.get_parent() != _body:
			_preview_column.reparent(_body)
			_body.move_child(_preview_column, 1)
	_preview_column.custom_minimum_size.y = 0.0
	_preview_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.visible = not compact or _genome_drawer_open
	if _detail_scroll.get_parent() != _body:
		_detail_scroll.reparent(_body)


func _on_genome_drawer_toggled(is_open: bool) -> void:
	_genome_drawer_open = is_open
	if _body != null:
		apply_responsive_layout(get_viewport().get_visible_rect().size.x)


# ---- Column 1: species list ----

func _build_list_column() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(248, 0)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_column_surface())

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	card.add_child(v)

	# Title + count on the left, List/Tree toggle on the right.
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", PanelTheme.SPACE_1)
	v.add_child(top_row)
	var title_sec := PanelTheme.make_section("Discovered")
	title_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(title_sec)
	_list_count_label = Label.new()
	_list_count_label.text = ""
	PanelTheme.as_mono(_list_count_label, PanelTheme.SIZE_CAPTION)
	_list_count_label.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	top_row.add_child(_list_count_label)
	_view_list_btn = _make_filter_button("List", true)
	_view_list_btn.button_group = _view_group
	_view_list_btn.pressed.connect(func(): _set_view_mode(ViewMode.LIST))
	top_row.add_child(_view_list_btn)
	_view_tree_btn = _make_filter_button("Tree", false)
	_view_tree_btn.button_group = _view_group
	_view_tree_btn.pressed.connect(func(): _set_view_mode(ViewMode.TREE))
	top_row.add_child(_view_tree_btn)

	# Inline search bar for quick browsing across all 80+ species & discoveries.
	_search_input = LineEdit.new()
	_search_input.placeholder_text = tr("Search species…")
	_search_input.clear_button_enabled = true
	_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_input.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	var search_sb := PanelTheme.flat_box()
	search_sb.bg_color = PanelTheme.token_bg()
	search_sb.border_color = PanelTheme.BORDER
	search_sb.set_border_width_all(1)
	search_sb.set_corner_radius_all(PanelTheme.CORNER_CHIP)
	search_sb.content_margin_left = 8
	search_sb.content_margin_right = 8
	search_sb.content_margin_top = 4
	search_sb.content_margin_bottom = 4
	_search_input.add_theme_stylebox_override("normal", search_sb)
	var search_focus := search_sb.duplicate() as StyleBoxFlat
	search_focus.border_color = PanelTheme.ACCENT_CARE
	_search_input.add_theme_stylebox_override("focus", search_focus)
	_search_input.text_changed.connect(func(txt: String) -> void:
		_search_query = txt.strip_edges().to_lower()
		_refresh_list())
	v.add_child(_search_input)

	var filter_row := HFlowContainer.new()
	filter_row.add_theme_constant_override("h_separation", PanelTheme.SPACE_1)
	filter_row.add_theme_constant_override("v_separation", PanelTheme.SPACE_1)
	v.add_child(filter_row)
	_filter_all = _make_filter_button("All", true)
	_filter_all.button_group = _type_group
	_filter_all.pressed.connect(func(): _set_type_filter(TypeFilter.ALL))
	filter_row.add_child(_filter_all)
	_filter_fish = _make_filter_button("Fish", false)
	_filter_fish.button_group = _type_group
	_filter_fish.pressed.connect(func(): _set_type_filter(TypeFilter.FISH))
	filter_row.add_child(_filter_fish)
	_filter_shrimp = _make_filter_button("Shrimp", false)
	_filter_shrimp.button_group = _type_group
	_filter_shrimp.pressed.connect(func(): _set_type_filter(TypeFilter.SHRIMP))
	filter_row.add_child(_filter_shrimp)
	_filter_snail = _make_filter_button("Snails", false)
	_filter_snail.button_group = _type_group
	_filter_snail.pressed.connect(func(): _set_type_filter(TypeFilter.SNAIL))
	filter_row.add_child(_filter_snail)
	_filter_plant = _make_filter_button("Plants", false)
	_filter_plant.button_group = _type_group
	_filter_plant.pressed.connect(func(): _set_type_filter(TypeFilter.PLANT))
	filter_row.add_child(_filter_plant)

	_list_panel = VBoxContainer.new()
	_list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_panel.add_theme_constant_override("separation", PanelTheme.SPACE_1)
	v.add_child(_list_panel)

	_lineage_hint = Label.new()
	_lineage_hint.text = tr("Lines link offspring → parents")
	_lineage_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lineage_hint.add_theme_font_size_override("font_size", PanelTheme.SIZE_CAPTION)
	_lineage_hint.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	_list_panel.add_child(_lineage_hint)

	_list_host = Control.new()
	_list_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_host.custom_minimum_size = Vector2(0, 120)
	_list_panel.add_child(_list_host)

	_lineage_layer = Control.new()
	_lineage_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lineage_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lineage_layer.draw.connect(_draw_lineage_overlay)
	_list_host.add_child(_lineage_layer)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_host.add_child(scroll)

	_list_root = VBoxContainer.new()
	_list_root.add_theme_constant_override("separation", PanelTheme.SPACE_1)
	_list_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list_root)

	_tree_scroll = ScrollContainer.new()
	_tree_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_tree_scroll.visible = false
	v.add_child(_tree_scroll)

	_lineage_tree = LineageTreeView.new()
	_lineage_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lineage_tree.entry_selected.connect(_select_entry)
	_tree_scroll.add_child(_lineage_tree)

	# Initial placeholder gets replaced on first _refresh_list call; we still
	# put one here so a panel that opens before _refresh_list (defensive) has
	# something readable in the list slot.
	var placeholder := Label.new()
	placeholder.text = tr("Loading…")
	placeholder.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	placeholder.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	_list_root.add_child(placeholder)

	return card


# ---- Column 2: preview viewport ----

func _build_preview_column() -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", PanelTheme.SPACE_2)

	var frame := PanelContainer.new()
	var style := PanelTheme.flat_box()
	style.bg_color = Color(PanelTheme.SHELF_CARD_BG.r, PanelTheme.SHELF_CARD_BG.g, PanelTheme.SHELF_CARD_BG.b, 0.95)
	style.border_color = PanelTheme.BORDER
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(PanelTheme.CORNER_PANEL)
	frame.add_theme_stylebox_override("panel", style)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(frame)

	# We host the SubViewport off the visible tree so it renders in isolation,
	# and route its texture into a TextureRect inside the panel.
	_preview_viewport = SubViewport.new()
	_preview_viewport.size = PREVIEW_SIZE
	_preview_viewport.transparent_bg = true
	_preview_viewport.own_world_3d = true
	_preview_viewport.msaa_3d = Viewport.MSAA_DISABLED
	# Start disabled — panel opens hidden, no reason to render until toggle().
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# Do not parent until the panel opens — SubViewport has no `visible`
	# property, and an idle viewport in the tree can show as a black square
	# on Android. _resume_preview_rendering() adds it when needed.

	_preview_texture_rect = TextureRect.new()
	_preview_texture_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_texture_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_texture_rect.texture = _preview_viewport.get_texture()
	_preview_texture_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_preview_texture_rect.gui_input.connect(_on_preview_input)
	frame.add_child(_preview_texture_rect)

	# Controls strip beneath the preview.
	var controls := HFlowContainer.new()
	controls.add_theme_constant_override("h_separation", PanelTheme.SPACE_2)
	controls.add_theme_constant_override("v_separation", PanelTheme.SPACE_2)
	controls.alignment = FlowContainer.ALIGNMENT_CENTER
	v.add_child(controls)

	var auto := CheckBox.new()
	auto.text = tr("Auto-rotate")
	auto.button_pressed = _preview_auto
	auto.focus_mode = Control.FOCUS_NONE
	auto.toggled.connect(func(p):
		_preview_auto = p
		_request_preview_frame())
	auto.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	auto.add_theme_color_override("font_hover_color", PanelTheme.TITLE_FG)
	auto.add_theme_color_override("font_pressed_color", PanelTheme.TITLE_FG)
	_style_pill_button(auto, false)
	controls.add_child(auto)

	var reset := PanelTheme.make_secondary_button("Reset View")
	reset.pressed.connect(_reset_preview_view)
	controls.add_child(reset)

	_genome_drawer_btn = PanelTheme.make_secondary_button(tr("Genome"))
	_genome_drawer_btn.toggle_mode = true
	_genome_drawer_btn.visible = false
	_genome_drawer_btn.tooltip_text = tr("Show or hide genome readout")
	_genome_drawer_btn.toggled.connect(_on_genome_drawer_toggled)
	controls.add_child(_genome_drawer_btn)

	var hint := Label.new()
	hint.text = tr("drag preview to rotate")
	hint.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	hint.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	controls.add_child(hint)

	return v


# ---- Column 3: detail readout ----

func _build_detail_column() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(260, 0)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", PanelTheme.SPACE_2)

	_detail_name = Label.new()
	_detail_name.text = tr("Select a species")
	PanelTheme.as_serif(_detail_name, PanelTheme.SIZE_SECTION, true)
	_detail_name.add_theme_color_override("font_color", PanelTheme.TITLE_FG)
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_detail_name)

	_detail_source_badge = Label.new()
	_detail_source_badge.text = ""
	_detail_source_badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PanelTheme.as_mono(_detail_source_badge, PanelTheme.SIZE_CAPTION)
	_detail_source_badge.add_theme_color_override("font_color", PanelTheme.SECTION_FG)
	v.add_child(_detail_source_badge)

	_detail_swatches = HBoxContainer.new()
	_detail_swatches.add_theme_constant_override("separation", PanelTheme.SPACE_1)
	v.add_child(_detail_swatches)

	_detail_chips = HBoxContainer.new()
	_detail_chips.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	v.add_child(_detail_chips)

	_detail_sentence = Label.new()
	_detail_sentence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_sentence.custom_minimum_size.x = PanelTheme.description_wrap_width()
	_detail_sentence.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PanelTheme.as_serif_italic(_detail_sentence, PanelTheme.SIZE_CAPTION)
	PanelTheme.paint_fg(_detail_sentence, "dim")
	v.add_child(_detail_sentence)

	v.add_child(PanelTheme.make_rule())
	_detail_genome_label = PanelTheme.make_section("Genome")
	v.add_child(_detail_genome_label)

	_detail_traits = VBoxContainer.new()
	_detail_traits.add_theme_constant_override("separation", PanelTheme.SPACE_1)
	v.add_child(_detail_traits)

	v.add_child(PanelTheme.make_rule())

	_detail_meta = Label.new()
	_detail_meta.text = ""
	_detail_meta.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	_detail_meta.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_detail_meta)

	# Actions are pinned below the gallery, outside both scroll areas.
	_pin_button = PanelTheme.make_primary_button("Pin to Global")
	_pin_button.pressed.connect(_on_pin_pressed)
	_pin_button.disabled = true
	_spawn_button = PanelTheme.make_secondary_button("Spawn in Tank")
	_spawn_button.pressed.connect(_on_spawn_pressed)
	_spawn_button.disabled = true
	# Share / import a strain as a compact code so a discovered lineage can be
	# traded and re-grown in another tank.
	_share_button = PanelTheme.make_secondary_button("Share strain (copy code)")
	_share_button.pressed.connect(_on_share_strain_pressed)
	_share_button.disabled = true
	_import_button = PanelTheme.make_secondary_button("Import strain (paste code)")
	_import_button.pressed.connect(_on_import_strain_pressed)
	_import_button.disabled = true
	return v


# ---- Preview 3D world -------------------------------------------------------

func _build_preview_world() -> void:
	if not _preview_viewport_ok():
		return
	_preview_root = Node3D.new()
	_preview_root.name = "PreviewRoot"
	_preview_viewport.add_child(_preview_root)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = PanelTheme.SHELF_CARD_BG
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(PanelTheme.DIM_FG.r, PanelTheme.DIM_FG.g, PanelTheme.DIM_FG.b, 1.0)
	e.ambient_light_energy = 0.45
	e.glow_enabled = false
	env.environment = e
	_preview_root.add_child(env)

	var key := DirectionalLight3D.new()
	var fixture: Color = Color(1.0, 0.95, 0.85)
	var cfg: Node = AppServices.tank_config()
	if cfg != null and cfg.get("tank_fixture_color") is Color:
		fixture = cfg.get("tank_fixture_color")
	key.light_color = fixture
	key.light_energy = 0.9
	key.transform = Transform3D(Basis().rotated(Vector3.RIGHT, -0.6).rotated(Vector3.UP, -0.7), Vector3.ZERO)
	_preview_root.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(PanelTheme.ACCENT_GOOD.r, PanelTheme.ACCENT_GOOD.g, PanelTheme.ACCENT_GOOD.b, 1.0)
	fill.light_energy = 0.22
	fill.transform = Transform3D(Basis().rotated(Vector3.RIGHT, 0.4).rotated(Vector3.UP, 2.6), Vector3.ZERO)
	_preview_root.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.name = "PortraitRim"
	rim.light_color = PanelTheme.SECTION_FG
	rim.light_energy = 0.42
	rim.transform = Transform3D(Basis().rotated(Vector3.RIGHT, -0.15).rotated(Vector3.UP, 2.4), Vector3.ZERO)
	_preview_root.add_child(rim)

	# Containment sphere — translucent, faint emission rim so it reads as a
	# physical glass orb rather than a flat overlay. The fish floats inside.
	var sphere_mat := StandardMaterial3D.new()
	sphere_mat.albedo_color = Color(PanelTheme.PRIMARY_BG.r, PanelTheme.PRIMARY_BG.g, PanelTheme.PRIMARY_BG.b, 0.10)
	sphere_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sphere_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	sphere_mat.emission_enabled = true
	sphere_mat.emission = Color(PanelTheme.PRIMARY_BG.r, PanelTheme.PRIMARY_BG.g, PanelTheme.PRIMARY_BG.b, 1.0)
	sphere_mat.emission_energy_multiplier = 0.4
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


func _apply_preview_camera() -> void:
	if _preview_cam == null:
		return
	var x: float = sin(_preview_yaw) * cos(_preview_pitch) * PREVIEW_CAM_DISTANCE
	var z: float = cos(_preview_yaw) * cos(_preview_pitch) * PREVIEW_CAM_DISTANCE
	var y: float = sin(_preview_pitch) * PREVIEW_CAM_DISTANCE + PREVIEW_CAM_HEIGHT
	var origin := Vector3(x, y, z)
	var target := Vector3(0, PREVIEW_CAM_HEIGHT * 0.4, 0)
	_preview_cam.position = origin
	var dir := target - origin
	if dir.length_squared() < 0.0001:
		return
	_preview_cam.basis = Basis.looking_at(dir.normalized(), Vector3.UP)


func _reset_preview_view() -> void:
	_preview_yaw = 0.6
	_preview_pitch = 0.05
	_preview_auto = true
	_apply_preview_camera()
	_request_preview_frame()


# ---- Preview interaction ----

func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_preview_dragging = mb.pressed
			_preview_drag_last = mb.position
			if _preview_dragging:
				_preview_auto = false
	elif event is InputEventMouseMotion and _preview_dragging:
		var mm: InputEventMouseMotion = event
		var dx: float = mm.position.x - _preview_drag_last.x
		var dy: float = mm.position.y - _preview_drag_last.y
		_preview_drag_last = mm.position
		_preview_yaw -= dx * DRAG_SENSITIVITY
		_preview_pitch = clampf(_preview_pitch + dy * DRAG_SENSITIVITY, -1.2, 1.2)
		_apply_preview_camera()
		_request_preview_frame()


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
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _preview_texture_rect != null:
		_preview_texture_rect.texture = _preview_viewport.get_texture()
		_preview_texture_rect.visible = true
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


func _bind_sim_roster(on: bool) -> void:
	var sim := get_tree().root.find_child("SimDriver", true, false)
	if sim == null:
		return
	if on and not _sim_roster_bound:
		if sim.has_signal("creature_added") and not sim.is_connected("creature_added", _on_library_changed):
			sim.connect("creature_added", _on_library_changed)
		if sim.has_signal("creature_removed") and not sim.is_connected("creature_removed", _on_library_changed):
			sim.connect("creature_removed", _on_library_changed)
		_sim_roster_bound = true
	elif not on and _sim_roster_bound:
		if sim.is_connected("creature_added", _on_library_changed):
			sim.disconnect("creature_added", _on_library_changed)
		if sim.is_connected("creature_removed", _on_library_changed):
			sim.disconnect("creature_removed", _on_library_changed)
		_sim_roster_bound = false


func _pause_sim_for_modal() -> void:
	var sim := get_tree().root.find_child("SimDriver", true, false)
	if sim == null:
		return
	var ts_v: Variant = sim.get("time_scale")
	if ts_v == null:
		return
	var ts: float = float(ts_v)
	if ts <= 0.0:
		_sim_paused_for_panel = false
		return
	_sim_saved_time_scale = ts
	sim.set("time_scale", 0.0)
	_sim_paused_for_panel = true


func _resume_sim_after_modal() -> void:
	if not _sim_paused_for_panel:
		return
	var sim := get_tree().root.find_child("SimDriver", true, false)
	if sim == null:
		_sim_paused_for_panel = false
		return
	sim.set("time_scale", _sim_saved_time_scale)
	_sim_paused_for_panel = false


# ---- List + scope -----------------------------------------------------------

func _set_scope(s: int) -> void:
	if _scope == s:
		_sync_scope_buttons()
		return
	_scope = s
	_sync_scope_buttons()
	_refresh_list()


func _sync_scope_buttons() -> void:
	if _tab_tank != null:
		_tab_tank.set_pressed_no_signal(_scope == Scope.TANK)
	if _tab_global != null:
		_tab_global.set_pressed_no_signal(_scope == Scope.GLOBAL)
	if _tab_ecosystem != null:
		_tab_ecosystem.set_pressed_no_signal(_scope == Scope.ECOSYSTEM)
	if _tab_species != null:
		_tab_species.set_pressed_no_signal(_scope == Scope.SPECIES)


func _set_type_filter(f: int) -> void:
	if _type_filter == f:
		_sync_type_filter_buttons()
		return
	_type_filter = f
	_sync_type_filter_buttons()
	_refresh_list()


func _sync_type_filter_buttons() -> void:
	if _filter_all == null:
		return
	_filter_all.set_pressed_no_signal(_type_filter == TypeFilter.ALL)
	_filter_fish.set_pressed_no_signal(_type_filter == TypeFilter.FISH)
	_filter_shrimp.set_pressed_no_signal(_type_filter == TypeFilter.SHRIMP)
	_filter_snail.set_pressed_no_signal(_type_filter == TypeFilter.SNAIL)
	_filter_plant.set_pressed_no_signal(_type_filter == TypeFilter.PLANT)


func _set_view_mode(mode: int) -> void:
	if _view_mode == mode:
		_sync_view_mode_buttons()
		return
	_view_mode = mode
	_sync_view_mode_buttons()
	if _list_panel != null:
		_list_panel.visible = mode == ViewMode.LIST
	if _tree_scroll != null:
		_tree_scroll.visible = mode == ViewMode.TREE
	_refresh_list()


func _sync_view_mode_buttons() -> void:
	if _view_list_btn != null:
		_view_list_btn.set_pressed_no_signal(_view_mode == ViewMode.LIST)
	if _view_tree_btn != null:
		_view_tree_btn.set_pressed_no_signal(_view_mode == ViewMode.TREE)


func _make_column_surface() -> StyleBoxFlat:
	var sb := PanelTheme.flat_box()
	sb.bg_color = Color(PanelTheme.SHELF_CARD_BG.r, PanelTheme.SHELF_CARD_BG.g, PanelTheme.SHELF_CARD_BG.b, 0.72)
	sb.border_color = Color(PanelTheme.BORDER.r, PanelTheme.BORDER.g, PanelTheme.BORDER.b, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(PanelTheme.CORNER_PANEL)
	sb.content_margin_left = PanelTheme.SPACE_2
	sb.content_margin_right = PanelTheme.SPACE_2
	sb.content_margin_top = PanelTheme.SPACE_2
	sb.content_margin_bottom = PanelTheme.SPACE_2
	return sb


func _style_pill_button(b: Button, is_tab: bool) -> void:
	var pad_h: int = 10 if is_tab else 7
	var pad_v: int = 5 if is_tab else 3
	var normal := PanelTheme.flat_box()
	normal.bg_color = Color(PanelTheme.SHELF_CARD_BG.r, PanelTheme.SHELF_CARD_BG.g, PanelTheme.SHELF_CARD_BG.b, 0.55)
	normal.border_color = Color(PanelTheme.BORDER.r, PanelTheme.BORDER.g, PanelTheme.BORDER.b, 0.55)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(PanelTheme.CORNER_CHIP)
	normal.content_margin_left = pad_h
	normal.content_margin_right = pad_h
	normal.content_margin_top = pad_v
	normal.content_margin_bottom = pad_v
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(PanelTheme.PRIMARY_BG.r, PanelTheme.PRIMARY_BG.g, PanelTheme.PRIMARY_BG.b, 0.25)
	hover.border_color = PanelTheme.ACCENT_CARE
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(PanelTheme.PRIMARY_BG.r, PanelTheme.PRIMARY_BG.g, PanelTheme.PRIMARY_BG.b, 0.58)
	pressed.border_color = PanelTheme.ACCENT_CARE
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)


func _make_filter_button(text: String, active: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = active
	b.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	b.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	b.add_theme_color_override("font_hover_color", PanelTheme.TITLE_FG)
	b.add_theme_color_override("font_pressed_color", PanelTheme.TITLE_FG)
	_style_pill_button(b, false)
	return b


func _make_tab_button(text: String, active: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = active
	b.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	b.add_theme_color_override("font_pressed_color", PanelTheme.TITLE_FG)
	b.add_theme_color_override("font_hover_color", PanelTheme.TITLE_FG)
	_style_pill_button(b, true)
	return b


func _backfill_discoveries_from_tank() -> void:
	var sim := get_tree().root.find_child("SimDriver", true, false)
	if sim != null and sim.has_method("sync_species_discoveries"):
		sim.sync_species_discoveries()


func _on_library_changed(_unused: Variant = null) -> void:
	if not visible:
		return
	if _list_refresh_pending:
		return
	_list_refresh_pending = true
	call_deferred("_deferred_refresh_list")


func _deferred_refresh_list() -> void:
	_list_refresh_pending = false
	if visible:
		_refresh_list()


func _refresh_list() -> void:
	if _list_root == null:
		return
	for c in _list_root.get_children():
		c.queue_free()
	_row_by_key.clear()
	_lineage_edges.clear()
	var entries: Array = _filter_entries(_current_scope_entries())
	if _list_count_label != null:
		_list_count_label.text = "%d" % entries.size()
	if _lineage_hint != null:
		_lineage_hint.visible = _scope == Scope.TANK or _scope == Scope.GLOBAL
	if entries.is_empty():
		var empty_box := VBoxContainer.new()
		empty_box.add_theme_constant_override("separation", PanelTheme.SPACE_3)
		# Sketch for true empty scopes; search/filter empties stay text-only.
		if _scope == Scope.TANK or _scope == Scope.GLOBAL:
			empty_box.add_child(EmptyStateSketch.new())
		var empty := Label.new()
		match _scope:
			Scope.TANK:
				empty.text = tr("No discoveries yet.\nFish, shrimp, snails, and plants appear here as they breed,\nevolve, and spread in the tank.")
			Scope.GLOBAL:
				empty.text = tr("No global pins yet.\nOpen 'This Tank' and pin lineages you want to keep.")
			Scope.ECOSYSTEM:
				empty.text = tr("No ecosystem entries match this search.")
			_:
				empty.text = tr("No species match this search.")
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_color_override("font_color", PanelTheme.DIM_FG)
		empty.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
		empty_box.add_child(empty)
		_list_root.add_child(empty_box)
		var next := PanelTheme.make_secondary_button(
			tr("Close and watch the tank") if _scope == Scope.TANK else tr("Show this tank"))
		next.pressed.connect(func() -> void:
			if _scope == Scope.TANK:
				close()
			else:
				_set_scope(Scope.TANK))
		_list_root.add_child(next)
		_select_entry({})
		return
	# Sort by generation (founders first) then newest discovery — reads as a tree.
	entries.sort_custom(func(a, b):
		var ga: int = int(a.get("generation", 0))
		var gb: int = int(b.get("generation", 0))
		if ga != gb:
			return ga < gb
		return int(a.get("first_seen_unix", 0)) > int(b.get("first_seen_unix", 0)))
	for entry in entries:
		var item: Control = _make_list_item(entry)
		_list_root.add_child(item)
		var k: String = String(entry.get("species_key", ""))
		if k != "":
			_row_by_key[k] = item
	if _view_mode == ViewMode.LIST:
		# Large libraries can generate hundreds of overlay lines; cap to keep
		# UI rendering lightweight when the panel opens.
		if entries.size() <= MAX_LIST_LINEAGE_EDGES:
			_build_lineage_edges(entries)
		else:
			_lineage_edges.clear()
		call_deferred("_sync_lineage_overlay")
	if _lineage_tree != null:
		_lineage_tree.set_entries(entries, _selected_key)
	# Auto-select first entry if nothing currently selected, or the previously
	# selected one if it's still around.
	var keep: Dictionary = _find_entry_in_list(entries, _selected_key)
	if keep.is_empty():
		_select_entry(entries[0])
	else:
		_select_entry(keep)


func _current_scope_entries() -> Array:
	if _scope == Scope.ECOSYSTEM:
		return _ecosystem_entries_with_live_counts()
	if _scope == Scope.SPECIES:
		return _real_species_entries()
	var lib := AppServices.species_library()
	if lib == null:
		return []
	return lib.get_tank_entries() if _scope == Scope.TANK else lib.get_global_entries()


# Convert RealSpeciesLibrary + Creator presets into the dict shape the library
# list already renders. Fish come from TankConfig; plants from
# RealSpeciesLibrary; shrimp/snails/coral/floaters/clams from CreatureCreator.
func _real_species_entries() -> Array:
	var out: Array = _fish_species_entries()
	out.append_array(_creator_preset_entries(
		CreatureCreator.SHRIMP_SPECIES_PRESETS, "shrimp", "🦐", "Freshwater shrimp"))
	out.append_array(_creator_preset_entries(
		CreatureCreator.SNAIL_SPECIES_PRESETS, "snail", "🐌", "Snail"))
	out.append_array(_creator_preset_entries(
		CreatureCreator.CORAL_SPECIES_PRESETS, "coral", "🪸", "Coral / sessile"))
	out.append_array(_creator_floating_entries())
	out.append_array(_creator_preset_entries(
		CreatureCreator.CLAM_SPECIES_PRESETS, "clam", "🦪", "Filter clam"))
	for e_v in RealSpeciesLibrary.entries():
		var e: Dictionary = e_v
		var genome: Dictionary = e.get("genome", {})
		var ramp: Array = genome.get("ramp_override", [])
		var swatches: Array = []
		# Sample 4 colors from the ramp for the row swatch strip.
		for i in [0, 2, 3, 5]:
			if i < ramp.size():
				swatches.append(ramp[i])
		var care: String = "%s light · CO2 %s · %s · %s" % [
			String(e.get("light", "med")).capitalize(),
			String(e.get("co2", "opt")),
			"Epiphyte" if String(e.get("substrate", "yes")) == "epi" else "Substrate-rooted",
			String(e.get("difficulty", "easy")).capitalize() + " care",
		]
		var origin: String = String(e.get("origin", ""))
		var role: String = String(e.get("role", ""))
		var description: String = "%s\n\n%s\n\n%s%s" % [
			String(e.get("description", "")),
			care,
			"Role: " + role,
			"\nOrigin: " + origin if origin != "" else "",
		]
		# Build the full genome dict the standard `_select_entry` → preview
		# path expects. Must include `organism_type: "plant"` so the spawn
		# helper picks the plant branch, plus the latin/common name and
		# species_id so plant.init() can stamp them onto the instance.
		var full_genome: Dictionary = genome.duplicate(true)
		full_genome["organism_type"] = "plant"
		full_genome["species"] = "plant"
		full_genome["latin_name"] = String(e.get("latin_name", ""))
		full_genome["common_name"] = String(e.get("common_name", ""))
		full_genome["species_id"] = String(e.get("id", ""))
		full_genome["plant_name"] = String(e.get("common_name", ""))
		full_genome["parent_lineage"] = "Real species"
		out.append({
			"species_key": "species:" + String(e.get("id", "")),
			"display_name": String(e.get("common_name", "")),
			"organism_type": "plant",
			"role": role,
			"icon": "🌱",
			"swatches": swatches,
			"description": description,
			"trigger": "Spawn from the library — click 'Spawn this species' below.",
			"grazed_by": "Snails / shrimp graze surface algae on slow-growers.",
			"world_count_path": "",
			# Standard `genome` key so _select_entry / _spawn_preview_plant
			# can read it without a special-case for real-species entries.
			"genome": full_genome,
			"_real_species_id": String(e.get("id", "")),
			"_real_latin": String(e.get("latin_name", "")),
			"_real_category": String(e.get("category", "")),
		})
	return out


# Map Creator preset arrays into Species-tab rows with spawnable genomes.
func _creator_preset_entries(presets: Array, otype: String, icon: String, role: String) -> Array:
	var out: Array = []
	for item_v in presets:
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v
		var id: String = String(item.get("id", ""))
		if id == "":
			continue
		var genome: Dictionary = (item.get("genome", {}) as Dictionary).duplicate(true)
		genome["organism_type"] = otype
		genome["species"] = id
		# Coral Creator presets store ramp as _ramp_base/_ramp_tip/_tip_color —
		# bake the same shape spawn_coral_from_genome / Coral.init expect.
		if otype == "coral":
			_bake_coral_ramp(genome)
		var label: String = String(item.get("label", id.capitalize()))
		var swatches: Array = []
		for color_key in ["base_color", "accent_color", "shell_color", "body_color", "ramp_override", "_ramp_base", "_ramp_tip"]:
			var c: Variant = genome.get(color_key, null)
			if c is Color:
				swatches.append(c)
			elif color_key == "ramp_override" and c is Array and (c as Array).size() > 0:
				var ramp: Array = c
				swatches.append(ramp[0])
				swatches.append(ramp[ramp.size() - 1])
		out.append({
			"species_key": "species:%s:%s" % [otype, id],
			"display_name": label,
			"organism_type": otype,
			"role": role,
			"icon": icon,
			"description": label,
			"swatches": swatches,
			"genome": genome,
			"_real_latin": String(genome.get("latin_name", "")),
		})
	return out


func _bake_coral_ramp(genome: Dictionary) -> void:
	if genome.get("ramp_override") is Array and (genome["ramp_override"] as Array).size() == 6:
		if not genome.has("tip_color"):
			genome["tip_color"] = genome.get("_tip_color", Color8(255, 245, 210))
		genome.erase("_ramp_base")
		genome.erase("_ramp_tip")
		genome.erase("_tip_color")
		return
	var base: Color = genome.get("_ramp_base", Color8(35, 120, 55))
	var tip: Color = genome.get("_ramp_tip", Color8(155, 220, 95))
	var ramp: Array = []
	for i in 6:
		ramp.append(base.lerp(tip, float(i) / 5.0))
	genome["ramp_override"] = ramp
	if not genome.has("tip_color"):
		genome["tip_color"] = genome.get("_tip_color", Color8(255, 245, 210))
	genome.erase("_ramp_base")
	genome.erase("_ramp_tip")
	genome.erase("_tip_color")


func _creator_floating_entries() -> Array:
	var out: Array = []
	for item_v in CreatureCreator.FLOATING_SPECIES_PRESETS:
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v
		var id: String = String(item.get("id", ""))
		if id == "":
			continue
		var genome: Dictionary = (item.get("genome", {}) as Dictionary).duplicate(true)
		genome["organism_type"] = "plant"
		genome["species"] = "plant"
		genome["floating"] = true
		genome["species_id"] = id
		genome["common_name"] = String(item.get("label", id.capitalize()))
		genome["plant_name"] = genome["common_name"]
		var swatches: Array = []
		for color_key in ["base_color", "tip_color"]:
			var c: Variant = genome.get(color_key, null)
			if c is Color:
				swatches.append(c)
		out.append({
			"species_key": "species:floating:" + id,
			"display_name": String(item.get("label", id.capitalize())),
			"organism_type": "plant",
			"role": "Floating plant",
			"icon": "🍃",
			"description": String(item.get("label", "")),
			"swatches": swatches,
			"genome": genome,
			"_real_latin": "",
		})
	return out


# Best-effort catalog key when a Residents discovery key is missing from Tank.
func _catalog_key_for_discovery(species_key: String) -> String:
	var parts: PackedStringArray = species_key.split(":")
	if parts.is_empty():
		return ""
	var head: String = parts[0]
	if head == "fish" and parts.size() >= 2:
		return "species:fish:" + parts[1]
	if head == "shrimp" and parts.size() >= 2:
		return "species:shrimp:" + parts[1]
	if head == "snail" and parts.size() >= 2:
		return "species:snail:" + parts[1]
	if head == "plant" and parts.size() >= 2:
		return "species:" + parts[1]
	return ""


# Use the actual stocking genomes so library previews and spawned fish agree.
# This includes the existing procedural species alongside named aquarium fish.
func _fish_species_entries() -> Array:
	var out: Array = []
	var cfg: Node = AppServices.tank_config()
	if cfg == null:
		return out
	var catalog: Dictionary = cfg.get("SPECIES_LIBRARY")
	for key: String in catalog:
		var entry: Dictionary = catalog[key]
		var genome: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
		genome["organism_type"] = "fish"
		genome["species"] = key
		var water: String = String(genome.get("water_type",
			"saltwater" if key == "reef_fish" else "freshwater"))
		var habit: String = String(genome.get("swim_pattern", "shoal"))
		var fg: Dictionary = FishSpeciesData.field_guide_for(key)
		var latin: String = String(genome.get("latin_name", fg.get("latin", "")))
		if latin != "" and not genome.has("latin_name"):
			genome["latin_name"] = latin
		out.append({
			"species_key": "species:fish:" + key,
			"display_name": String(entry.get("label", key.capitalize())),
			"organism_type": "fish", "icon": "🐟",
			"description": "%s\n\n%s · %s" % [
				String(entry.get("description", "")), water.capitalize(), habit.capitalize()],
			"role": water.capitalize() + " fish",
			"swatches": [genome.get("base_color", Color.GRAY),
				genome.get("accent_color", Color.GRAY)],
			"genome": genome,
			"_real_latin": latin,
		})
	return out


# Walk the static ECOSYSTEM_CATALOG and patch in live counts from the
# active world so the entry rows can show "Clams: 5" / "Tubifex: 0".
# Counts are derived from each entry's `world_count_path` field, which
# encodes how to find the live population. See the helper below.
func _ecosystem_entries_with_live_counts() -> Array:
	var world: Node = get_tree().root.find_child("World", true, false)
	if world == null:
		world = get_tree().current_scene
	var out: Array = []
	for entry_const in ECOSYSTEM_CATALOG:
		var entry: Dictionary = entry_const.duplicate(true)
		entry["count_seen"] = _ecosystem_live_count(world,
			String(entry.get("world_count_path", "")))
		out.append(entry)
	return out


# Resolve a `world_count_path` string into the live population count.
# Supported shapes:
#   "clams_size"          → world.sim.clams.size()
#   "tubifex_root:size"   → world.tubifex_root.get_child_count()
#   "group:trumpet_snails" → group "trumpet_snails" total
#   "sim:algae"           → world.sim.algae.size()
func _ecosystem_live_count(world: Node, path: String) -> int:
	if world == null or path == "":
		return 0
	if path == "clams_size":
		var sim: Node = world.get_node_or_null("SimDriver")
		if sim != null:
			var v: Variant = sim.get("clams")
			if v is Array:
				return (v as Array).size()
		return 0
	if path.begins_with("group:"):
		var grp: String = path.substr(6)
		return get_tree().get_nodes_in_group(grp).size()
	if path.begins_with("sim:"):
		var key: String = path.substr(4)
		var sim2: Node = world.get_node_or_null("SimDriver")
		if sim2 != null:
			var v2: Variant = sim2.get(key)
			if v2 is Array:
				return (v2 as Array).size()
		return 0
	# Default: "root:size" → world.<root>.get_child_count()
	# Or "<root>:Klass"     → count of children of class Klass under <root>
	var parts: PackedStringArray = path.split(":")
	if parts.size() == 2:
		var root_name: String = parts[0]
		var leaf: String = parts[1]
		var root: Node = world.get_node_or_null(root_name)
		if root == null:
			return 0
		if leaf == "size":
			return root.get_child_count()
		# Class filter — walk children, count those whose script's
		# class_name matches the leaf string.
		var n: int = 0
		for c in root.get_children():
			if c == null or not is_instance_valid(c):
				continue
			var s: Script = c.get_script()
			if s == null:
				continue
			# Compare by resource_path filename root since class_name
			# isn't directly queryable from a script ref in GDScript 4.
			var rp: String = s.resource_path.get_file().get_basename()
			if rp.to_lower() == leaf.to_lower():
				n += 1
		return n
	return 0


func _filter_entries(entries: Array) -> Array:
	var pool: Array = entries
	# Ecosystem scope skips the genome-type filter — only search narrows it.
	if _scope != Scope.ECOSYSTEM and _type_filter != TypeFilter.ALL:
		var want: String = {
			TypeFilter.FISH: SpeciesLibrary.ORGANISM_FISH,
			TypeFilter.SHRIMP: SpeciesLibrary.ORGANISM_SHRIMP,
			TypeFilter.SNAIL: SpeciesLibrary.ORGANISM_SNAIL,
			TypeFilter.PLANT: SpeciesLibrary.ORGANISM_PLANT,
		}.get(_type_filter, "")
		var by_type: Array = []
		for e in pool:
			if e is Dictionary:
				var otype: String = String(e.get("organism_type", SpeciesLibrary.ORGANISM_FISH))
				if otype == want:
					by_type.append(e)
		pool = by_type
	if _scope != Scope.ECOSYSTEM and _trait_filter != "":
		var by_trait: Array = []
		for row in pool:
			if row is Dictionary and _entry_matches_trait(row, _trait_filter):
				by_trait.append(row)
		pool = by_trait
	if _search_query != "":
		var by_q: Array = []
		for row in pool:
			if row is Dictionary and _entry_matches_search(row, _search_query):
				by_q.append(row)
		pool = by_q
	return pool


func _entry_matches_search(row: Dictionary, query: String) -> bool:
	var genome: Dictionary = {}
	var raw: Variant = row.get("genome", {})
	if raw is Dictionary:
		genome = raw
	var species_id: String = String(genome.get("species", genome.get("species_id", "")))
	var fg_latin: String = ""
	if String(row.get("organism_type", "")) == SpeciesLibrary.ORGANISM_FISH and species_id != "":
		fg_latin = String(FishSpeciesData.field_guide_for(species_id).get("latin", ""))
	var hay: String = " ".join(PackedStringArray([
		String(row.get("display_name", "")),
		String(row.get("organism_type", "")),
		String(row.get("role", "")),
		String(row.get("description", "")),
		String(row.get("species_key", "")),
		String(row.get("trigger", "")),
		String(row.get("grazed_by", "")),
		String(row.get("_real_latin", "")),
		String(row.get("_real_species_id", "")),
		String(row.get("_real_category", "")),
		String(genome.get("latin_name", "")),
		String(genome.get("common_name", "")),
		species_id,
		String(genome.get("species_id", "")),
		String(genome.get("subspecies_id", "")),
		String(genome.get("plant_name", "")),
		String(genome.get("leaf_form", "")),
		String(genome.get("swim_pattern", "")),
		String(genome.get("shell_shape", "")),
		String(genome.get("coral_form", "")),
		String(genome.get("morph", "")),
		fg_latin,
	])).to_lower()
	return hay.contains(query)


func _set_trait_filter(next: String, source: Button) -> void:
	_trait_filter = next
	for chip in _trait_chips:
		if chip != source:
			chip.set_pressed_no_signal(false)
	if visible:
		_deferred_refresh_list()


func _entry_matches_trait(entry: Dictionary, trait_id: String) -> bool:
	var genome: Dictionary = {}
	var raw: Variant = entry.get("genome", {})
	if raw is Dictionary:
		genome = raw
	var body_scale: float = float(genome.get("adult_voxel_scale", genome.get("body_length_factor", 1.0)))
	var habit: String = String(genome.get("swim_pattern", genome.get("leaf_form", ""))).to_lower()
	var tint: Variant = genome.get("body_color", genome.get("color", null))
	var warm: bool = true
	if tint is Color:
		warm = (tint as Color).r >= (tint as Color).b
	if trait_id == "warm":
		return warm
	if trait_id == "small":
		return body_scale < 1.05
	if trait_id == "calm":
		return habit == "" or habit.contains("still") or habit.contains("hover") or habit.contains("rosette")
	return true


func _build_lineage_edges(entries: Array) -> void:
	_lineage_edges.clear()
	var keys_in_view: Dictionary = {}
	for e in entries:
		if e is Dictionary:
			keys_in_view[String(e.get("species_key", ""))] = true
	for e in entries:
		if not (e is Dictionary):
			continue
		var child_key: String = String(e.get("species_key", ""))
		if child_key == "":
			continue
		var pks: Variant = e.get("parent_keys", [])
		if not (pks is Array):
			continue
		for pk in pks:
			var parent_key: String = String(pk)
			if parent_key != "" and keys_in_view.has(parent_key):
				_lineage_edges.append({"from": parent_key, "to": child_key})


func _sync_lineage_overlay() -> void:
	if _lineage_layer != null:
		_lineage_layer.queue_redraw()


func _draw_lineage_overlay() -> void:
	if _lineage_layer == null or _lineage_edges.is_empty():
		return
	var line_col := Color(PanelTheme.PRIMARY_BG.r, PanelTheme.PRIMARY_BG.g, PanelTheme.PRIMARY_BG.b, 0.55)
	for edge in _lineage_edges:
		var from_key: String = String(edge.get("from", ""))
		var to_key: String = String(edge.get("to", ""))
		if not _row_by_key.has(from_key) or not _row_by_key.has(to_key):
			continue
		var from_ctrl: Control = _row_by_key[from_key] as Control
		var to_ctrl: Control = _row_by_key[to_key] as Control
		if from_ctrl == null or to_ctrl == null:
			continue
		var p_from: Vector2 = _control_center_in_layer(from_ctrl)
		var p_to: Vector2 = _control_center_in_layer(to_ctrl)
		_lineage_layer.draw_line(p_from, p_to, line_col, 2.0, true)
		_lineage_layer.draw_circle(p_from, 3.0, Color(PanelTheme.SECTION_FG.r, PanelTheme.SECTION_FG.g, PanelTheme.SECTION_FG.b, 0.75))


func _control_center_in_layer(ctrl: Control) -> Vector2:
	var rect: Rect2 = ctrl.get_global_rect()
	var center: Vector2 = rect.position + rect.size * 0.5
	return _lineage_layer.get_global_transform().affine_inverse() * center


func _find_entry_in_list(arr: Array, key: String) -> Dictionary:
	for e in arr:
		if e is Dictionary and String(e.get("species_key", "")) == key:
			return e
	return {}


func _make_list_item(entry: Dictionary) -> Control:
	var btn := Button.new()
	var key: String = String(entry.get("species_key", ""))
	var display: String = String(entry.get("display_name", "creature"))
	var otype: String = String(entry.get("organism_type", SpeciesLibrary.ORGANISM_FISH))
	var gen: int = int(entry.get("generation", 0))
	var is_pin: bool = false
	var lib := AppServices.species_library()
	if lib != null and _scope == Scope.TANK:
		is_pin = lib.is_pinned(key)
	var icon: String = _organism_icon(otype)
	var indent: String = "  ".repeat(mini(gen, 6))
	var marker: String = " 📌" if is_pin else ""
	btn.text = "%s%s %s · g%d%s" % [indent, icon, display, gen, marker]
	btn.clip_text = true
	var lineage: String = String(entry.get("parent_lineage", ""))
	btn.tooltip_text = tr("%s · %s · gen %d\nfrom: %s") % [display, otype, gen, lineage]
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 30)
	btn.add_theme_color_override("font_color", PanelTheme.TITLE_FG if key == _selected_key else PanelTheme.LABEL_FG)
	btn.add_theme_color_override("font_hover_color", PanelTheme.TITLE_FG)
	btn.add_theme_color_override("font_pressed_color", PanelTheme.PRIMARY_FG)
	var row_hover := PanelTheme.flat_box()
	row_hover.bg_color = Color(PanelTheme.PRIMARY_BG.r, PanelTheme.PRIMARY_BG.g, PanelTheme.PRIMARY_BG.b, 0.22)
	row_hover.set_corner_radius_all(PanelTheme.CORNER_CHIP)
	row_hover.content_margin_left = PanelTheme.SPACE_2
	row_hover.content_margin_right = PanelTheme.SPACE_2
	row_hover.content_margin_top = PanelTheme.SPACE_1
	row_hover.content_margin_bottom = PanelTheme.SPACE_1
	btn.add_theme_stylebox_override("hover", row_hover)
	if key == _selected_key:
		var sel := PanelTheme.flat_box()
		sel.bg_color = Color(PanelTheme.PRIMARY_BG.r, PanelTheme.PRIMARY_BG.g, PanelTheme.PRIMARY_BG.b, 0.48)
		sel.border_color = PanelTheme.ACCENT_CARE
		sel.border_width_left = 3
		sel.set_corner_radius_all(PanelTheme.CORNER_CHIP)
		sel.content_margin_left = PanelTheme.SPACE_2
		sel.content_margin_right = PanelTheme.SPACE_2
		sel.content_margin_top = PanelTheme.SPACE_1
		sel.content_margin_bottom = PanelTheme.SPACE_1
		btn.add_theme_stylebox_override("normal", sel)
		btn.add_theme_stylebox_override("hover", sel)
	else:
		var idle := PanelTheme.flat_box(Color(0, 0, 0, 0), PanelTheme.CORNER_CHIP)
		idle.content_margin_left = PanelTheme.SPACE_2
		idle.content_margin_right = PanelTheme.SPACE_2
		idle.content_margin_top = PanelTheme.SPACE_1
		idle.content_margin_bottom = PanelTheme.SPACE_1
		btn.add_theme_stylebox_override("normal", idle)
	btn.pressed.connect(_on_list_item_pressed.bind(key))
	return btn


func _on_list_item_pressed(species_key: String) -> void:
	var entries: Array = _filter_entries(_current_scope_entries())
	_select_entry(_find_entry_in_list(entries, species_key))


# ---- Detail panel -----------------------------------------------------------

func _select_entry(entry: Dictionary) -> void:
	_preview_epoch += 1
	var load_epoch: int = _preview_epoch
	if entry.is_empty():
		_selected_key = ""
		_selected_genome = {}
		_selected_organism_type = ""
		_detail_name.text = tr("Select a species")
		_detail_source_badge.text = ""
		_detail_meta.text = ""
		_clear_children(_detail_swatches)
		_clear_children(_detail_traits)
		_clear_species_card()
		_pin_button.disabled = true
		_spawn_button.disabled = true
		if _share_button != null:
			_share_button.disabled = true
		if _import_button != null:
			_import_button.disabled = true
		# Reset preview visibility + section label so a tab switch
		# back to Tank/Global doesn't leave the ecosystem-hidden state.
		if _preview_column != null:
			_preview_column.visible = _scope != Scope.ECOSYSTEM
		if _detail_genome_label != null:
			_detail_genome_label.text = tr("Field guide") if _scope == Scope.ECOSYSTEM else "Genome"
		_clear_preview_creature()
		return

	_selected_key = String(entry.get("species_key", ""))
	if _lineage_tree != null:
		_lineage_tree.set_selected_key(_selected_key)
	# Ecosystem entries use a different render path — they have no
	# genome / generation / parent_keys, just a role description + a
	# trigger + a grazed-by list. Branch early so the rest of this
	# function (which assumes a real genome) doesn't run.
	if String(entry.get("organism_type", "")) == "ecosystem":
		_select_ecosystem_entry(entry)
		return
	# Re-show preview column + restore Genome section label in case the
	# last selection was an ecosystem entry (which hides both).
	var previewable: bool = String(entry.get("organism_type", "")) in [
		SpeciesLibrary.ORGANISM_FISH,
		SpeciesLibrary.ORGANISM_SHRIMP,
		SpeciesLibrary.ORGANISM_SNAIL,
		SpeciesLibrary.ORGANISM_PLANT,
	]
	if _preview_column != null:
		_preview_column.visible = previewable
	if _detail_genome_label != null:
		_detail_genome_label.text = tr("Genome")
	var genome_raw: Dictionary = entry.get("genome", {})
	var genome: Dictionary = SpeciesLibrary.genome_from_serialisable(genome_raw)
	var otype: String = String(entry.get("organism_type", SpeciesLibrary.organism_type(genome)))
	_selected_genome = genome.duplicate(true)
	_selected_organism_type = otype

	_detail_name.text = "%s %s" % [_organism_icon(otype), String(entry.get("display_name", "?"))]
	var src: String = String(entry.get("source", ""))
	var src_label: String = {
		"founder": "Founder cohort",
		"adopt": "Adopted",
		"store": "Adopted",  # legacy saves (pre-rename)
		"evolved": "Bred in tank",
		"speciated": "Emergent subspecies",
	}.get(src, src)
	var gen: int = int(entry.get("generation", 0))
	var lineage: String = String(entry.get("parent_lineage", "Founders"))
	var latin: String = String(entry.get("_real_latin", genome.get("latin_name", "")))
	var water_lbl: String = String(genome.get("water_type", "")).capitalize()
	if _scope == Scope.SPECIES:
		var cat_parts: PackedStringArray = PackedStringArray()
		if latin != "":
			cat_parts.append(latin)
		if water_lbl != "":
			cat_parts.append(water_lbl)
		elif otype == SpeciesLibrary.ORGANISM_PLANT:
			cat_parts.append("Aquatic plant")
		elif otype != "":
			cat_parts.append(otype.capitalize())
		if cat_parts.is_empty():
			cat_parts.append(otype.capitalize())
		_detail_source_badge.text = " · ".join(cat_parts)
	else:
		var badge_parts: PackedStringArray = PackedStringArray([otype.capitalize()])
		if src_label != "":
			badge_parts.append(src_label)
		badge_parts.append("gen %d" % gen)
		badge_parts.append("seen %d" % int(entry.get("count_seen", 1)))
		_detail_source_badge.text = " · ".join(badge_parts)

	_clear_children(_detail_swatches)
	_populate_swatches(genome, otype)

	_clear_children(_detail_traits)
	_add_trait("Type", otype)
	_add_trait("Lineage", lineage)
	var pks: Variant = entry.get("parent_keys", [])
	if pks is Array and (pks as Array).size() > 0:
		_add_trait("Parent keys", ", ".join(pks))
	_populate_traits(genome, otype)
	_show_species_card(entry, genome, otype)

	var first_unix: int = int(entry.get("first_seen_unix", 0))
	if first_unix > 0:
		_detail_meta.text = tr("First seen %s ago") % _format_elapsed(
			int(Time.get_unix_time_from_system()) - first_unix)
	else:
		_detail_meta.text = ""

	# Pin button reflects current pin state.
	var lib := AppServices.species_library()
	var pinned: bool = lib != null and lib.is_pinned(_selected_key)
	if _scope == Scope.GLOBAL:
		_pin_button.text = tr("Unpin from Global")
		_pin_button.disabled = false
	else:
		_pin_button.text = tr("Unpin from Global") if pinned else tr("Pin to Global")
		_pin_button.disabled = false
	_pin_button.tooltip_text = ""
	_spawn_button.disabled = false
	_spawn_button.text = tr("Spawn in Tank")
	if _share_button != null:
		_share_button.disabled = false
	if _import_button != null:
		_import_button.disabled = false
	_spawn_button.tooltip_text = ""

	if previewable:
		call_deferred("_load_preview_creature", genome, otype, load_epoch)
	else:
		_clear_preview_creature()


func _organism_icon(otype: String) -> String:
	match otype:
		SpeciesLibrary.ORGANISM_SHRIMP:
			return "🦐"
		SpeciesLibrary.ORGANISM_SNAIL:
			return "🐌"
		SpeciesLibrary.ORGANISM_PLANT:
			return "🌿"
		"coral":
			return "🪸"
		"clam":
			return "🦪"
		_:
			return "🐟"


func _populate_swatches(genome: Dictionary, otype: String) -> void:
	match otype:
		SpeciesLibrary.ORGANISM_SNAIL:
			_add_swatch(genome.get("shell_color", Color.WHITE), 32)
		SpeciesLibrary.ORGANISM_PLANT:
			var ramp: Variant = genome.get("ramp_override", [])
			if ramp is Array:
				var step: int = maxi(1, int((ramp as Array).size() / 4.0))
				for i in range(0, (ramp as Array).size(), step):
					_add_swatch((ramp as Array)[i], 22)
		_:
			_add_swatch(genome.get("base_color", Color.WHITE), 32)
			_add_swatch(genome.get("accent_color", Color.GRAY), 18)
			if otype == SpeciesLibrary.ORGANISM_FISH:
				_add_swatch(genome.get("tail_color", genome.get("accent_color", Color.GRAY)), 18)


func _human_label(raw: String) -> String:
	var cleaned: String = raw.strip_edges().replace("_", " ")
	if cleaned == "":
		return "—"
	return cleaned.left(1).to_upper() + cleaned.substr(1)


func _populate_traits(genome: Dictionary, otype: String) -> void:
	match otype:
		SpeciesLibrary.ORGANISM_SHRIMP:
			_add_trait("Species", _human_label(String(genome.get("species", "shrimp"))))
			_add_trait("Size", "%.2f" % float(genome.get("adult_voxel_scale", 0.1)))
			_add_trait("Length", "%.2f" % float(genome.get("body_length_factor", 1.0)))
			_add_trait("Claws", "%.2f" % float(genome.get("claw_size", 0.25)))
			_add_trait("Max speed", "%.2f" % float(genome.get("max_speed", 0.85)))
			if genome.get("is_cleaner", false):
				_add_trait("Role", "Cleaner shrimp")
		SpeciesLibrary.ORGANISM_SNAIL:
			_add_trait("Shell shape", _human_label(String(genome.get("shell_shape", "turbo"))))
			_add_trait("Shell size", "%.2f" % float(genome.get("shell_size", 1.0)))
		SpeciesLibrary.ORGANISM_PLANT:
			var p_latin: String = String(genome.get("latin_name", ""))
			if p_latin != "":
				_add_trait("Scientific name", p_latin)
			_add_trait("Form", _human_label(String(genome.get("leaf_form", "column"))))
			_add_trait("Max height", str(int(genome.get("max_height", 12))))
			_add_trait("Growth", "%.2f" % float(genome.get("growth_rate", 0.18)))
		_:
			var sp_key: String = String(genome.get("species", "?"))
			var fg: Dictionary = FishSpeciesData.field_guide_for(sp_key)
			_add_trait("Species", _human_label(sp_key))
			var latin: String = String(genome.get("latin_name", fg.get("latin", "")))
			if latin != "":
				_add_trait("Scientific name", latin)
			var wt: String = String(genome.get("water_type", fg.get("water", "")))
			if wt != "":
				_add_trait("Water", _human_label(wt))
			var temp_s: String = String(genome.get("temp_c", fg.get("temp", "")))
			if temp_s != "":
				_add_trait("Temperature", temp_s)
			var ph_s: String = String(genome.get("ph_range", fg.get("ph", "")))
			if ph_s != "":
				_add_trait("pH range", ph_s)
			var diet_s: String = String(genome.get("diet", fg.get("diet", "")))
			if diet_s != "":
				_add_trait("Diet", diet_s)
			var orig_s: String = String(genome.get("origin", fg.get("origin", "")))
			if orig_s != "":
				_add_trait("Origin", orig_s)
			var sid: String = String(genome.get("subspecies_id", ""))
			if sid != "" and sid != sp_key:
				_add_trait("Subspecies", _human_label(sid))
			_add_trait("Swim", _human_label(String(genome.get("swim_pattern", "?"))))
			_add_trait("Body", _human_label(String(genome.get("body_shape", "fusiform"))))
			_add_trait("Locomotion", _human_label(_infer_locomotion(genome)))
			_add_trait("Layer", _human_label(_layer_label(float(genome.get("preferred_y", 3.5)))))
			_add_trait("Size", "%.2f" % float(genome.get("adult_voxel_scale", 0.18)))
			_add_trait("Size potential", "%.2f" % float(genome.get("size_potential", 1.0)))
			_add_trait("Elongation", "%.2f" % float(genome.get("body_elongation", 1.0)))
			_add_trait("Depth", "%.2f" % float(genome.get("body_depth_factor", 1.0)))
			_add_trait("Jaw claws", "%.2f" % float(genome.get("jaw_claw_size", 0.0)))
			_add_trait("Schooling", "%.2f" % float(genome.get("schooling_strength", 1.0)))
			_add_trait("Max speed", "%.2f" % float(genome.get("max_speed", 1.8)))
			_add_trait("Herbivory", "%.2f" % float(genome.get("herbivory", 0.0)))
			_add_trait("Fecundity", "%.2f" % float(genome.get("fecundity", 0.7)))


func _clear_species_card() -> void:
	if _detail_chips != null:
		_clear_children(_detail_chips)
	if _detail_sentence != null:
		_detail_sentence.text = ""


func _plant_form_mark(form: String) -> String:
	var key: String = form.to_lower()
	if key.contains("carpet") or key.contains("moss"):
		return "▭"
	if key.contains("stem") or key.contains("column"):
		return "▮"
	if key.contains("rosette") or key.contains("broad"):
		return "◉"
	return "❀"


func _chip_label(text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	var plate := PanelTheme.flat_box()
	plate.bg_color = Color(PanelTheme.BG.r, PanelTheme.BG.g, PanelTheme.BG.b, 0.92)
	plate.set_corner_radius_all(PanelTheme.CORNER_CHIP)
	plate.content_margin_left = PanelTheme.SPACE_2
	plate.content_margin_right = PanelTheme.SPACE_2
	plate.content_margin_top = PanelTheme.SPACE_1
	plate.content_margin_bottom = PanelTheme.SPACE_1
	chip.add_theme_stylebox_override("panel", plate)
	var label := Label.new()
	label.text = text
	PanelTheme.as_mono(label, PanelTheme.SIZE_CAPTION)
	PanelTheme.paint_fg(label, "label")
	chip.add_child(label)
	return chip


func _show_species_card(entry: Dictionary, genome: Dictionary, otype: String) -> void:
	_clear_species_card()
	if _detail_chips == null or _detail_sentence == null:
		return
	var species_key: String = String(genome.get("species", otype))
	var species_nice: String = _human_label(species_key)
	var habit: String = String(genome.get("swim_pattern", genome.get("leaf_form", "still")))
	var form: String = _human_label(habit) if habit != "" else "Quiet"
	if otype == "plant":
		form = "%s %s" % [_plant_form_mark(habit), form]
	var fg: Dictionary = FishSpeciesData.field_guide_for(species_key) if otype == SpeciesLibrary.ORGANISM_FISH else {}
	var lead_chip: String = _human_label(String(genome.get("water_type", fg.get("water", otype))))
	var third_chip: String = String(fg.get("diet", form)) if not fg.is_empty() else form
	var chips: PackedStringArray = PackedStringArray([
		lead_chip,
		species_nice,
		third_chip,
	])
	for i in 3:
		_detail_chips.add_child(_chip_label(chips[i]))
	var curated: String = String(entry.get("description", "")).strip_edges()
	if curated != "":
		var lead_para: String = curated.split("\n\n", false)[0]
		_detail_sentence.text = lead_para
	else:
		var display: String = String(entry.get("display_name", species_nice))
		_detail_sentence.text = tr("%s — %s swimmer.") % [display, form.to_lower()]


func _show_ecosystem_card(entry: Dictionary) -> void:
	_clear_species_card()
	if _detail_chips == null or _detail_sentence == null:
		return
	var role: String = String(entry.get("role", "life"))
	var trigger: String = String(entry.get("trigger", "the tank"))
	var grazed: String = String(entry.get("grazed_by", "the tank"))
	for word in [role, trigger, grazed]:
		_detail_chips.add_child(_chip_label(word))
	var told: String = String(entry.get("description", ""))
	if told == "":
		told = "%s shows up when %s." % [String(entry.get("display_name", "This")), trigger]
	_detail_sentence.text = told


func _select_ecosystem_entry(entry: Dictionary) -> void:
	# Render an ecosystem catalog entry. No genome, no lineage — just
	# role + description + trigger + grazed_by + live count. Pin and
	# spawn are disabled because these are environmental (you can't
	# "pin" a tubifex outbreak; it's not a lineage).
	_selected_genome = {}
	_selected_organism_type = "ecosystem"
	_detail_name.text = "%s  %s" % [
		String(entry.get("icon", "🦠")),
		String(entry.get("display_name", "?")),
	]
	_detail_source_badge.text = tr("%s · live count %d") % [
		String(entry.get("role", "—")),
		int(entry.get("count_seen", 0)),
	]
	_clear_children(_detail_swatches)
	for c in entry.get("swatches", []):
		if c is Color:
			_populate_swatch_single(c)
	_clear_children(_detail_traits)
	_add_trait("Role", String(entry.get("role", "—")))
	_add_trait("Trigger", String(entry.get("trigger", "—")))
	_add_trait("Grazed by", String(entry.get("grazed_by", "—")))
	_add_trait_block("Description", String(entry.get("description", "")), true)
	_show_ecosystem_card(entry)
	_detail_meta.text = ""
	# Relabel "Genome" section to "Field guide" — these aren't genomes.
	if _detail_genome_label != null:
		_detail_genome_label.text = tr("Field guide")
	# Hide the preview column entirely. Ecosystem entities don't have
	# a single canonical preview creature (a "tubifex patch" is many
	# worms; a "biofilm patch" is slime; a "swarm" is a cloud) — the
	# 3D preview would either mislead or look empty.
	if _preview_column != null:
		_preview_column.visible = false
	# These are environmental — pinning + spawning are off-flow.
	_pin_button.disabled = true
	_pin_button.text = tr("(environmental)")
	_pin_button.tooltip_text = tr("Ecosystem entities aren't lineages — they appear automatically based on tank conditions.")
	_spawn_button.disabled = true
	_spawn_button.text = tr("(automatic)")
	_spawn_button.tooltip_text = tr("These spawn from chemistry, death, age, or stocking — not directly.")
	if _share_button != null:
		_share_button.disabled = true
	if _import_button != null:
		_import_button.disabled = true
	# No preview creature.
	_clear_preview_creature()


# Helper: add a single color swatch to the detail panel. Mirrors the
# inline swatch builder in _populate_swatches but for a single color.
func _populate_swatch_single(c: Color) -> void:
	if _detail_swatches == null:
		return
	var rect := ColorRect.new()
	rect.color = c
	rect.custom_minimum_size = Vector2(24, 24)
	_detail_swatches.add_child(rect)


# Multi-line trait entry — for long descriptions that need wrapping.
func _add_trait_block(label: String, value: String, serif_value: bool = false) -> void:
	if _detail_traits == null:
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", PanelTheme.SPACE_1)
	var l := Label.new()
	l.text = label
	l.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	l.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	v.add_child(l)
	var t := Label.new()
	t.text = value
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if serif_value:
		PanelTheme.as_serif(t, PanelTheme.SIZE_BODY)
	else:
		t.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_SMALL))
	v.add_child(t)
	_detail_traits.add_child(v)


func _on_pin_pressed() -> void:
	var lib := AppServices.species_library()
	if lib == null or _selected_key == "":
		return
	if lib.is_pinned(_selected_key):
		lib.unpin_from_global(_selected_key)
	else:
		lib.pin_to_global(_selected_key)


func _on_share_strain_pressed() -> void:
	if _selected_genome.is_empty():
		return
	var lib := AppServices.species_library()
	if lib == null:
		return
	var code: String = lib.encode_strain(_selected_genome)
	if code == "":
		_detail_meta.text = tr("Could not encode this strain.")
		return
	DisplayServer.clipboard_set(code)
	_detail_meta.text = tr("Strain code copied to clipboard (%d chars). Paste it to a friend.") % code.length()


func _on_import_strain_pressed() -> void:
	var lib := AppServices.species_library()
	if lib == null:
		return
	var g: Dictionary = lib.decode_strain(DisplayServer.clipboard_get())
	if g.is_empty():
		_detail_meta.text = tr("No valid strain code on the clipboard.")
		return
	var world: Node = get_tree().root.find_child("World", true, false)
	if world == null:
		world = get_tree().current_scene
	if world == null or not world.has_method("spawn_library_entry"):
		_detail_meta.text = tr("Cannot import: world not available.")
		return
	var otype: String = String(g.get("organism_type", "fish"))
	var ok: bool = not not world.spawn_library_entry(g, otype)
	_detail_meta.text = tr("Imported strain into your tank.") if ok else _spawn_failure_text(world, tr("Import failed (incompatible tank?)."))


func _on_spawn_pressed() -> void:
	if _selected_key == "" or _selected_genome.is_empty():
		return
	var world: Node = get_tree().root.find_child("World", true, false)
	if world == null:
		world = get_tree().current_scene
	if world == null or not world.has_method("spawn_library_entry"):
		_detail_meta.text = tr("Cannot spawn: world not available.")
		return
	var requested: int = int(_spawn_count.value) if _spawn_count != null else 1
	var spawned: int = 0
	for i in requested:
		if not world.spawn_library_entry(_selected_genome.duplicate(true), _selected_organism_type):
			break
		spawned += 1
	if spawned == requested:
		_detail_meta.text = tr("Added %d to the tank.") % spawned
	else:
		_detail_meta.text = tr("Added %d of %d. ") % [spawned, requested] \
			+ _spawn_failure_text(world, tr("Spawn failed for this entry."))


func _spawn_failure_text(world: Node, fallback: String) -> String:
	var reason: Variant = world.get("last_spawn_failure")
	return String(reason) if reason is String and not String(reason).is_empty() else fallback


# ---- Preview creature lifecycle ---------------------------------------------

func _clear_preview_creature() -> void:
	if _preview_creature != null and is_instance_valid(_preview_creature):
		_preview_creature.queue_free()
	_preview_creature = null


func _load_preview_creature(genome: Dictionary, otype: String, epoch: int = -1) -> void:
	# Drop stale deferred loads after filter clear / rapid re-selection.
	if epoch >= 0 and epoch != _preview_epoch:
		return
	if not visible:
		return
	_clear_preview_creature()
	if _preview_pivot == null or genome.is_empty():
		return
	var g: Dictionary = genome.duplicate(true)
	match otype:
		SpeciesLibrary.ORGANISM_SHRIMP:
			_preview_creature = _spawn_preview_shrimp(g)
		SpeciesLibrary.ORGANISM_SNAIL:
			_preview_creature = _spawn_preview_snail(g)
		SpeciesLibrary.ORGANISM_PLANT:
			_preview_creature = _spawn_preview_plant(g)
		SpeciesLibrary.ORGANISM_FISH:
			_preview_creature = _spawn_preview_fish(g)
		_:
			# Coral / clam / unknown — no portrait mesh yet.
			return
	_request_preview_frame()


func _spawn_preview_fish(g: Dictionary) -> Fish:
	var f := Fish.new()
	# Stable reference portraits when reopening a species.
	f.id = "library:%s:%d" % [String(g.get("species", "fish")), hash(g)]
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
	_freeze_preview_creature(f)
	return f


func _spawn_preview_shrimp(g: Dictionary) -> Shrimp:
	var s := Shrimp.new()
	_preview_pivot.add_child(s)
	s.position = Vector3(0, 0.05, 0)
	# init_genome builds the body at current maturity — fry scale is invisible
	# in the preview sphere.
	s.maturity = Shrimp.MATURITY_ADULT
	s.init_genome(g)
	s.position = Vector3(0, 0.05, 0)
	s.scale = Vector3.ONE * SHRIMP_PREVIEW_SCALE
	s.velocity = Vector3.ZERO
	s.speed = 0.0
	s.heading = Vector3(0, 0, -1)
	_freeze_preview_creature(s)
	return s


func _spawn_preview_snail(g: Dictionary) -> Node3D:
	# Plain Node3D — do NOT attach snail.gd or _process will crawl the mesh
	# off-screen / queue_free in the isolated preview world.
	var sn := Node3D.new()
	sn.name = "PreviewSnail"
	_preview_pivot.add_child(sn)
	sn.position = Vector3(0, 0.05, 0)
	sn.rotation.y = PI * 0.5
	sn.scale = Vector3.ONE * SNAIL_PREVIEW_SCALE
	_build_preview_snail_shell(sn, g)
	return sn


func _freeze_preview_creature(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	_disable_preview_lod(node)


# Preview camera is ~4u away; tank LOD ranges can hide MultiMesh fauna batches.
func _disable_preview_lod(node: Node) -> void:
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			var gi: GeometryInstance3D = n
			gi.visibility_range_begin = 0.0
			gi.visibility_range_end = 0.0
			gi.visibility_range_end_margin = 0.0
		for c in n.get_children():
			stack.push_back(c)


func _build_preview_snail_shell(snail: Node3D, g: Dictionary) -> void:
	# Use the same shell architecture as the live tank and Creator, including
	# ramshorn/tower shapes and heritable markings rather than legacy cubes.
	var genome: Dictionary = g.duplicate(true)
	for key in ["shell_color", "shell_accent_color", "body_color"]:
		if genome.has(key):
			genome[key] = _preview_color(genome[key])
	var add_box := func(parent: Node3D, pos: Vector3, size_v: Vector3, color: Color):
		var voxel := MeshInstance3D.new()
		voxel.mesh = VoxelMat.get_box(size_v)
		voxel.position = pos
		voxel.material_override = VoxelMat.make_fauna(color)
		parent.add_child(voxel)
	SnailShell.build(snail, genome, add_box)
	var ss: float = maxf(0.2, float(genome.get("shell_size", 1.0)))
	var body: Color = genome.get("body_color", Color8(44, 31, 21))
	for side in [-1.0, 1.0]:
		add_box.call(snail, Vector3(0.10, -0.01 * ss, side * 0.06),
			Vector3(0.03, 0.10 * ss, 0.03), body)


func _preview_color(c: Variant) -> Color:
	if c is Color:
		return c
	if c is Array and (c as Array).size() >= 3:
		var a: Array = c
		return Color(float(a[0]), float(a[1]), float(a[2]),
			float(a[3]) if a.size() >= 4 else 1.0)
	return Color8(135, 44, 176)


func _spawn_preview_plant(g: Dictionary) -> Plant:
	var p := Plant.new()
	_preview_pivot.add_child(p)
	p.position = Vector3(0, -0.5, 0)
	var ramp: Variant = g.get("ramp_override", [])
	if ramp is Array and (ramp as Array).size() == 6:
		p.ramp_override = (ramp as Array).duplicate()
	# Forward the FULL trait set so real-species presets actually render as
	# themselves in preview (Anubias as a spade, Buce with iridescence,
	# Java Fern on a rhizome, RRF as a cordate, etc.). Plant.init() reads
	# what it knows and ignores the rest.
	var preview_height: int = mini(6, int(g.get("max_height", 8)))
	p.init(preview_height, {
		"max_height": int(g.get("max_height", 12)),
		"growth_rate": float(g.get("growth_rate", 0.18)),
		"sway_amplitude": float(g.get("sway_amplitude", 0.25)),
		"leaf_form": String(g.get("leaf_form", "column")),
		"leaf_length": int(g.get("leaf_length", 4)),
		"leaf_size_mult": float(g.get("leaf_size_mult", 1.0)),
		"is_epiphyte": bool(g.get("is_epiphyte", false)),
		"is_carpet": bool(g.get("is_carpet", false)),
		"whorled_leaves": bool(g.get("whorled_leaves", false)),
		"variegation": float(g.get("variegation", 0.0)),
		"quilted": bool(g.get("quilted", false)),
		"wavy_edges": bool(g.get("wavy_edges", false)),
		"iridescence": float(g.get("iridescence", 0.0)),
		"red_potential": float(g.get("red_potential", 0.0)),
		"co2_demand": float(g.get("co2_demand", 0.3)),
		"melt_susceptibility": float(g.get("melt_susceptibility", 0.0)),
		"has_plantlets": bool(g.get("has_plantlets", false)),
		"underside_tone": g.get("underside_tone", null),
		"latin_name": String(g.get("latin_name", "")),
		"common_name": String(g.get("common_name", "")),
		"species_id": String(g.get("species_id", "")),
		"plant_name": String(g.get("plant_name", "")),
		"parent_lineage": String(g.get("parent_lineage", "")),
	})
	# Preview plants don't have a SimDriver so the emersed-form animation
	# wouldn't auto-fade. Skip it entirely so the preview reads "final form."
	p._emersed_remaining = 0.0
	_freeze_preview_creature(p)
	return p


# ---- Detail helpers ---------------------------------------------------------

func _add_swatch(c: Variant, width: int) -> void:
	var s := ColorRect.new()
	s.custom_minimum_size = Vector2(width, 28)
	if c is Color:
		s.color = c
	elif c is Array and (c as Array).size() >= 3:
		var a: Array = c
		s.color = Color(float(a[0]), float(a[1]), float(a[2]))
	else:
		s.color = Color.WHITE
	_detail_swatches.add_child(s)


func _add_trait(label: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	l.add_theme_color_override("font_color", PanelTheme.SECTION_FG)
	l.custom_minimum_size = Vector2(96, 0)
	row.add_child(l)
	var v := Label.new()
	v.text = value
	v.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	v.add_theme_color_override("font_color", PanelTheme.VALUE_FG)
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	_detail_traits.add_child(row)


func _clear_children(parent: Node) -> void:
	for c in parent.get_children():
		c.queue_free()


func _layer_label(py: float) -> String:
	if py >= 4.6:
		return "top"
	if py <= 2.5:
		return "bottom"
	return "mid"


# Mirror fish.gd's locomotion selection so the readout matches what the fish
# actually does. Cheap duplication; pulling the rule out into a shared helper
# isn't worth coupling library_panel to fish.gd internals.
func _infer_locomotion(g: Dictionary) -> String:
	if g.has("locomotion_type"):
		return String(g["locomotion_type"])
	match String(g.get("body_shape", "")):
		"anguilliform":
			return "anguilliform"
		"globiform":
			return "ostraciiform"
		"compressed":
			return "labriform"
		_:
			return "subcarangiform"


func _format_elapsed(secs: int) -> String:
	if secs < 60:
		return "%ds" % secs
	if secs < 3600:
		return "%dm" % int(secs / 60.0)
	if secs < 86400:
		return "%dh" % int(secs / 3600.0)
	return "%dd" % int(secs / 86400.0)
