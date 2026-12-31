# New-tank scenario picker.
#
# A self-contained modal that pops up before the player creates a new tank.
# Shows a grid of cards — Default + several themed combos that mix the
# substrate / aeration / preset / lighting axes into recognisable real-world
# vibes (Walstad jungle, Iwagumi stone garden, blackwater biotope, reef,
# cichlid rockwork, freshwater polyp lab, nature aquarium showcase, apex
# predator tank).
#
# Picking a card resolves to a `Dictionary` of TankConfig field overrides,
# applied right after `saves.new_tank()` mints a fresh slot. The picker is
# instantiated by `tank_menu.gd._on_new_pressed`; once a scenario is chosen
# the picker emits `scenario_chosen` and frees itself.
#
# Designed so adding a new scenario is one entry in the SCENARIOS array —
# no UI plumbing required.

extends Control
class_name ScenarioPicker

signal scenario_chosen(scenario: Dictionary)
signal canceled

# Size step chosen in the picker header (TankSizing.SIZE_STEPS). Static so the
# choice survives reopening the picker within a session.
static var _size_scale: float = 1.0
var _panel: PanelContainer
var _template_grid: GridContainer
var _template_scroll: ScrollContainer
var _showing_all: bool = false
var _active_filter: String = "All"
var _search_text: String = ""
var _search_box: LineEdit = null
var _filter_row: HFlowContainer = null
var _filter_buttons: Dictionary = {}
var _browse_btn: Button = null
var _controls_row: BoxContainer = null
var _template_previews: Array[Control] = []
var _size_rows: Array = []  # [size Label, equilibrium Label, scenario, roster Label]
var _summary: Label
var _reset_search: Button

const TEMPLATE_FILTERS: Array[String] = [
	"All", "Pairs & Species", "Community", "Biotope", "Reef", "Nano", "Sculptures",
]

# Each scenario describes the field overrides that get applied to
# TankConfig after the new slot is created. Fields not present here are
# left at the autoload's defaults (or whatever the slot already saved).
# `name` ends up in the tank name; everything else is a TankConfig assignment.
# Each scenario specifies a FULL set of tank dimensions + shape + lighting
# + substrate + stocking. The point is that every scenario produces a
# visibly DIFFERENT tank — not just the species, but the silhouette of
# the glass itself.
#
# `config` keys map 1:1 to TankConfig fields. `name` ends up in the tank
# title. Half-width / half-depth / height let each tank express the
# right footprint for its theme:
#   wide-shallow → Iwagumi (room to breathe)
#   tall-narrow  → Blackwater column (vertical wood)
#   cube         → Reef
#   hex          → Cichlid show tank
#   sphere       → Polyp lab biosphere
#   cylinder     → Nature aquarium column
#
# Plant growth audit (#16): after the soft-min retune, high-CO₂ scenarios no
# longer need to compensate for multiplicative penalty stacking. Values below
# were checked so planted tanks progress in minutes, not tens of minutes.
const TemplateConfig := preload("res://scripts/tank_config.gd")
const TankSizing := preload("res://scripts/tank_sizing.gd")

const SCENARIOS: Array[Dictionary] = [
	{
		"id": "beginner_sandbox",
		"name": "Beginner Sandbox",
		"tagline": "Easiest start · established cycle · gentle stocking",
		"body": "Start with an established community and a clear view of the feeding area. Drop in a little food and watch the tetras gather above the corydoras.",
		"accent_color": Color8(130, 210, 160),
		"silhouette": "🌱🐟",
		"hero_cam": {"yaw": -0.38, "pitch": 0.14, "radius": 24.0, "height": 4.3},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "aquasoil",
			"relief_preset": "grade",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		# HOLISTIC #019 — composition / water intent (not a universal density score).
		"visual_intent": {
			"focal_subject": "small mid-water school near soft plant clumps",
			"quiet_region": "open front-left sand / gravel reading space",
			"dominant_plant_form": "mixed stem + low carpet accents",
			"water_character": "clear, slightly warm daylight column",
		},
		"config": {
			"tank_preset": "classic_community",
			"tank_background": "gradient",
			"cycle_start_mode": "established",
			"substrate_type": "aquasoil",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 11.5,
			"tank_half_d": 6.5,
			"tank_height": 9.0,
			"stocking_ref_dims": Vector3(9.0, 5.0, 7.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.20,
			"light_fixture": "bar",
			"environment_preset": "bedroom_desk",
			"lighting_preset": "cozy_shop",
			"co2_level": 0.2,
			"light_spectrum": 0.50,
			"camera_yaw": -0.35,
			"camera_pitch": 0.16,
			"camera_radius": 25.8,
			"camera_target_y": 4.4,
			"camera_fov": 46.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "walstad",
		"name": "Walstad Jungle",
		"tagline": "Dense planted community · tetras · grazing shrimp",
		"body": "Follow cardinal tetras and harlequin rasboras through the stems. Watch the bottom for corydoras, then look along the branches for shrimp grazing in the moss.",
		"accent_color": Color8(120, 195, 110),
		"silhouette": "🌿🐠",
		"hero_cam": {"yaw": -0.58, "pitch": 0.10, "radius": 26.5, "height": 4.6},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "aquasoil",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "classic_community",
			"cycle_start_mode": "established",
			"substrate_type": "aquasoil",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 12.5,
			"tank_half_d": 7.0,
			"tank_height": 10.0,
			"stocking_ref_dims": Vector3(10.0, 5.5, 8.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.23,
			"light_fixture": "bar",
			"environment_preset": "bedroom_desk",
			"lighting_preset": "cozy_shop",
			"co2_level": 0.3,
			"light_spectrum": 0.55,
			"camera_yaw": -0.62,
			"camera_pitch": 0.12,
			"camera_radius": 27.7,
			"camera_target_y": 4.8,
			"camera_fov": 48.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "iwagumi",
		"name": "Iwagumi Stone Garden",
		"tagline": "Wide shallows · pale sand · two schools",
		"body": "Cardinal tetras and chili rasboras cross a wide, sunlit stretch of open water. Below them, shrimp browse the low carpet among three stones.",
		"accent_color": Color8(220, 215, 200),
		"hero_cam": {"yaw": -0.08, "pitch": 0.02, "radius": 30.5, "height": 3.3},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "sand",
			"relief_preset": "worn_path",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"visual_intent": {
			"focal_subject": "asymmetric stone triad with tight tetra school",
			"quiet_region": "wide empty sand plane (negative space is the hero)",
			"dominant_plant_form": "sparse carpet or nearly bare sand",
			"water_character": "bright cool clear; hard sunlight edges",
			"composition_profile": "stone_garden",
		},
		"config": {
			"tank_preset": "iwagumi_school",
			"substrate_type": "sand",
			# A carpet-only sand scape can't carry an 18-fish school through the
			# night on surface exchange alone (dawn O2 crashed). A discreet sponge
			# filter (disk), run a touch stronger, adds the gentle gas turnover a
			# real Iwagumi needs to hold the dawn O2 trough above the stress band.
			"aeration_type": "disk",
			"aeration_strength": 0.9,
			"tank_shape": "box",
			"tank_half_w": 15.0,
			"tank_half_d": 5.5,
			"tank_height": 7.5,
			"stocking_ref_dims": Vector3(12.0, 4.0, 6.0),
			"water_surface_fraction": 0.92,
			"substrate_depth_fraction": 0.18,
			"light_fixture": "bar",
			"environment_preset": "sunny_window",
			"lighting_preset": "sunny",
			# Iwagumi paradox fix (#62): bright light + sand + almost no plants
			# + high CO2 was an algae farm. Modest CO2 the carpet can actually
			# use keeps the negative space clean instead of greening over.
			"co2_level": 0.25,
			"light_spectrum": 0.35,
			"cycle_start_mode": "established",
			"camera_yaw": -0.06,
			"camera_pitch": 0.05,
			"camera_radius": 32.3,
			"camera_target_y": 3.5,
			"camera_fov": 40.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "blackwater",
		"name": "Blackwater Biotope",
		"tagline": "Tall narrow column · driftwood-stained water · dim warm",
		"body": "A tall tank of amber water, where pale roots fan out below a mossy trunk. Aquasoil floor, filter intake, warm dim pendant. Killifish dart at the surface, corydoras shuffle the leaf litter, guppies hold mid-water. Wood and leaves keep staining the water tea-brown. Dark-cabinet room.",
		"accent_color": Color8(135, 95, 60),
		# VT #483 regrade: lower target + mild downward pitch so the tall
		# column reads as volume instead of a canopy-up worm's-eye frame.
		"hero_cam": {"yaw": -0.55, "pitch": 0.14, "radius": 24.5, "height": 5.0},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "aquasoil",
			"relief_preset": "hill",
			"leaf_litter": true,
			"pebble_scatter": false,
		},
		"visual_intent": {
			"focal_subject": "vertical driftwood silhouette against tea-stained water",
			"quiet_region": "lower leaf-litter pocket and shadowed corners",
			"dominant_plant_form": "sparse stems / litter; wood over greenery",
			"water_character": "tea-stained depth; healthy amber column, not poor clarity",
		},
		"config": {
			"tank_preset": "blackwater_biotope",
			"substrate_type": "aquasoil",
			"aeration_type": "filter",
			"light_fixture": "spotlight",
			"environment_preset": "blackwater_den",
			"lighting_preset": "dim_warm",
			"film_stock": "blackwater",
			"co2_level": 0.0,
			"light_spectrum": 0.80,
			"tank_shape": "box",
			"tank_half_w": 7.5,
			"tank_half_d": 5.0,
			"tank_height": 13.5,
			"stocking_ref_dims": Vector3(6.0, 4.0, 11.0),
			"cycle_start_mode": "established",
			"camera_yaw": -0.55,
			"camera_pitch": 0.14,
			"camera_radius": 24.5,
			"camera_target_y": 5.0,
			"camera_fov": 52.0,
			"water_surface_fraction": 0.95,
			"substrate_depth_fraction": 0.26,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "reef",
		"name": "Coral Reef Cube",
		"tagline": "Cube tank · ocean sand · corals + clams · bleaching + night biolum",
		"body": "Saltwater rimless cube with twin coral bommies framing an open swim channel. Ocean-sand substrate spawns corals, anemones, clams, and sponges that pulse, bleach under heat stress, and glow at night. Stocked with ocellaris clownfish, blue hippo & yellow tangs, green chromis, royal gramma, firefish gobies, and pajama cardinals.",
		"accent_color": Color8(255, 150, 110),
		"hero_cam": {"yaw": -0.75, "pitch": 0.22, "radius": 15.5, "height": 3.6},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "ocean_sand",
			"relief_preset": "grade",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"visual_intent": {
			"focal_subject": "coral mound + host anemone with reef fish",
			"quiet_region": "open blue mid-water above sand apron",
			"dominant_plant_form": "hard/soft coral structure (no freshwater canopy)",
			"water_character": "clear oceanic blue; night biolum accents",
		},
		"config": {
			"tank_preset": "reef",
			"substrate_type": "ocean_sand",
			"aeration_type": "stick",
			"light_fixture": "spotlight",
			"environment_preset": "sunny_window",
			"lighting_preset": "reef",
			"co2_level": 0.0,
			"light_spectrum": 0.20,
			"cycle_start_mode": "established",
			"light_warmth": 0.72,
			"tank_shape": "cube",
			"tank_half_w": 8.0,
			"tank_half_d": 8.0,
			"tank_height": 10.0,
			"stocking_ref_dims": Vector3(6.5, 6.5, 8.0),
			"camera_yaw": -0.78,
			"camera_pitch": 0.22,
			"camera_radius": 21.7,
			"camera_target_y": 4.5,
			"camera_fov": 45.0,
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.18,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "cichlid_rock",
		"name": "Cichlid Hex Showtank",
		"tagline": "Hexagonal show · sand + stones · territorial pairs",
		"body": "A hexagonal show tank (six glass walls) so each territorial pair claims a wedge of the floor. A stacked outcrop with a slate cave faces a single rival stone across open sand. Angelfish, ram and krib pairs share it with a lone severum, and a cory team patrols the centre.",
		"accent_color": Color8(220, 180, 220),
		"hero_cam": {"yaw": -1.02, "pitch": 0.30, "radius": 24.5, "height": 5.0},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "sand",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "cichlid_pairs",
			"substrate_type": "sand",
			"aeration_type": "filter",
			"tank_shape": "hex",
			"tank_half_w": 9.0,
			"tank_half_d": 9.0,
			"tank_height": 12.5,
			"stocking_ref_dims": Vector3(7.0, 7.0, 10.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.22,
			"light_fixture": "spotlight",
			"environment_preset": "bedroom_desk",
			"lighting_preset": "cozy_shop",
			"co2_level": 0.2,
			"light_spectrum": 0.50,
			"cycle_start_mode": "established",
			"camera_yaw": -1.05,
			"camera_pitch": 0.34,
			"camera_radius": 28.0,
			"camera_target_y": 5.2,
			"camera_fov": 50.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "polyp_lab",
		"name": "Polyp Biosphere",
		"tagline": "Spherical bowl · NO fish · hydra colonies + clams + shrimp",
		"body": "Speculative dome biosphere — a literal sphere tank, no fish at all. The detrital loop IS the entertainment: dense cherry shrimp colony, filter-feeding clams in the substrate, and freshwater hydra polyps (real Hydra viridis-style organisms) seeded as the sessile centerpiece. Eco-complete floor, one gentle airline and nothing else, neutral light. Watch the bloom-and-crash cycles instead of the fauna drama.",
		"accent_color": Color8(180, 230, 140),
		"hero_cam": {"yaw": 0.28, "pitch": 0.08, "radius": 15.0, "height": 4.1},
		"terrain_relief": {
			"slope_plan": "bowl",
			"substrate_profile": "eco_complete",
			"relief_preset": "valley",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "polyp_lab",
			"substrate_type": "eco_complete",
			# A single gentle airline. With no aeration the 24-shrimp colony
			# sat on the 0.24 dawn O2 floor every night of a 3-day soak.
			"aeration_type": "stick",
			"aeration_strength": 0.3,
			"tank_shape": "sphere",
			"tank_half_w": 8.0,
			"tank_half_d": 8.0,
			"tank_height": 9.5,
			"stocking_ref_dims": Vector3(6.5, 6.5, 7.5),
			"water_surface_fraction": 0.90,
			"substrate_depth_fraction": 0.26,
			"light_fixture": "spotlight",
			"environment_preset": "forest_window",
			"lighting_preset": "planted",
			"co2_level": 0.0,
			"light_spectrum": 0.45,
			"cycle_start_mode": "established",
			"camera_yaw": 0.30,
			"camera_pitch": 0.10,
			"camera_radius": 18.6,
			"camera_target_y": 4.3,
			"camera_fov": 55.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "nature_aquarium",
		"name": "Nature Aquarium Column",
		"tagline": "Cylindrical column · lush plants · every behavior on display",
		"body": "Cylindrical column tank (rounded glass, no corners). Aquasoil + filter + bright neutral light. Curated stocking puts the simulation's full vocabulary on screen at once: angelfish + dwarf gourami pairs (territorial mouthbrooders), killifish surface darts, guppy parallel-display courtship, corydoras substrate-shuffle. Amano-style cleaners station with stressed fish. Lush plants + java fern epiphytes on driftwood.",
		"accent_color": Color8(160, 220, 200),
		"hero_cam": {"yaw": -0.48, "pitch": -0.04, "radius": 22.5, "height": 5.8},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "aquasoil",
			"relief_preset": "grade",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "showcase",
			"cycle_start_mode": "established",
			"substrate_type": "aquasoil",
			"aeration_type": "filter",
			"tank_shape": "cylinder",
			"tank_half_w": 8.5,
			"tank_half_d": 8.5,
			"tank_height": 12.5,
			"stocking_ref_dims": Vector3(7.0, 7.0, 10.0),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.20,
			"light_fixture": "spotlight",
			"environment_preset": "dark_cabinet",
			"lighting_preset": "planted",
			"co2_level": 0.5,
			"light_spectrum": 0.60,
			"camera_yaw": -0.50,
			"camera_pitch": -0.02,
			"camera_radius": 25.7,
			"camera_target_y": 6.0,
			"camera_fov": 44.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "apex_predator",
		"name": "Apex Predator Den",
		"tagline": "Two rock dens · open middle · betta vs. puffer territories",
		"body": "A dim, dark-floored tank with a rock den in each of two opposite corners: a tall dragon-stone crag for one apex, a low boulder cave for the other. Sparse plants keep the fish silhouettes dominant. Filter for flow, unlit room, warm lamp. A glassdart school and a few guppies try to hold the open middle where neither the betta nor the dwarf puffer can reach.",
		"accent_color": Color8(220, 100, 100),
		"hero_cam": {"yaw": -0.28, "pitch": 0.15, "radius": 21.5, "height": 4.2},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "eco_complete",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "apex_tank",
			"substrate_type": "eco_complete",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 11.5,
			"tank_half_d": 7.0,
			"tank_height": 9.5,
			"stocking_ref_dims": Vector3(9.0, 5.5, 7.5),
			"water_surface_fraction": 0.92,
			"substrate_depth_fraction": 0.24,
			"light_fixture": "spotlight",
			"environment_preset": "void",
			"lighting_preset": "cozy_shop",
			"co2_level": 0.0,
			"light_spectrum": 0.65,
			"cycle_start_mode": "established",
			"camera_yaw": -0.30,
			"camera_pitch": 0.15,
			"camera_radius": 24.2,
			"camera_target_y": 4.1,
			"camera_fov": 54.0,
			"vessel_preset": "custom",
		},
	},
	# ---- New scenarios (added with the plant-realism + AI pass) ----
	{
		"id": "shrimp_sanctuary",
		"name": "Shrimp Sanctuary",
		"tagline": "Small planted box · cherry colony · no fish predators",
		"body": "Nano shrimp-focused tank — small footprint (5×4×5), dense Monte Carlo carpet + bucephalandra on small stones, Christmas moss and a pale spiderwood branch, with cholla wood, clay tubes and a marimo ball to graze. No predator fish, just a heavy cherry shrimp colony with amano cleaners + a few snails. Eco-complete fertile substrate, gentle disk aeration, planted-spectrum LED for the carpet.",
		"accent_color": Color8(220, 90, 110),
		"hero_cam": {"yaw": -0.42, "pitch": 0.13, "radius": 13.5, "height": 3.0},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "eco_complete",
			"relief_preset": "grade",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "shrimp_sanctuary",
			"substrate_type": "eco_complete",
			"aeration_type": "disk",
			"tank_shape": "box",
			"tank_half_w": 8.5,
			"tank_half_d": 6.0,
			"tank_height": 7.5,
			"stocking_ref_dims": Vector3(7.0, 5.0, 6.0),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.24,
			"light_fixture": "bar",
			"environment_preset": "bedroom_desk",
			"lighting_preset": "planted",
			"co2_level": 0.45,
			"light_spectrum": 0.55,
			"cycle_start_mode": "established",
			"camera_yaw": -0.45,
			"camera_pitch": 0.13,
			"camera_radius": 15.9,
			"camera_target_y": 3.2,
			"camera_fov": 38.0,
			"vessel_preset": "custom",
		},
		"lighting_overrides": {"global_intensity": 0.70, "global_warmth": 0.64},
	},
	{
		"id": "dutch_competition",
		"name": "Dutch Competition",
		"tagline": "Wide tank · pressurized CO2 · red-plant heaven",
		"body": "Aquascaping-competition Dutch street. Wide footprint showcases alternating streets of coppery-red stems and feathery green fanwort behind a low band of green and rose Crypts, against a black backdrop. High CO2 + a warm lamp push the reds. Filter for flow, aquasoil substrate. Schools of neon, ember and rummy-nose tetras cross in front of the streets, with shrimp working the carpet.",
		"accent_color": Color8(230, 110, 90),
		"hero_cam": {"yaw": 0.02, "pitch": 0.08, "radius": 31.5, "height": 4.9},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "aquasoil",
			"relief_preset": "terrace",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "tetra_school",
			"substrate_type": "aquasoil",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 15.0,
			"tank_half_d": 6.5,
			"tank_height": 11.0,
			"stocking_ref_dims": Vector3(12.0, 5.0, 9.0),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.22,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"co2_level": 0.7,
			"light_spectrum": 0.75,
			"cycle_start_mode": "established",
			"camera_yaw": 0.00,
			"camera_pitch": 0.10,
			"camera_radius": 33.9,
			"camera_target_y": 5.1,
			"camera_fov": 42.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "nano_reef",
		"name": "Nano Reef",
		"tagline": "Tiny cube · high warmth · bleaching tutorial tank",
		"body": "Compact marine cube with warm LEDs and gentle aeration — corals glow at night, while overheating can bleach colonies if warmth isn't managed. Stocked with a bonded clownfish pair, a darting firefish goby, and a sand-perching watchman goby around one stacked rock pinnacle.",
		"accent_color": Color8(255, 175, 95),
		"hero_cam": {"yaw": -0.88, "pitch": 0.22, "radius": 14.5, "height": 3.5},
		"terrain_relief": {
			"slope_plan": "island",
			"substrate_profile": "ocean_sand",
			"relief_preset": "island",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "nano_reef",
			"substrate_type": "ocean_sand",
			# "Minimal" aeration, not none: unaerated, the cube hit the 0.24 O2
			# floor every dawn and the clownfish lived in the hypoxia band.
			"aeration_type": "stick",
			"aeration_strength": 0.35,
			"tank_shape": "cube",
			"tank_half_w": 7.0,
			"tank_half_d": 7.0,
			"tank_height": 8.0,
			"stocking_ref_dims": Vector3(5.5, 5.5, 6.5),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.16,
			"light_fixture": "spotlight",
			"environment_preset": "bedroom_desk",
			"lighting_preset": "reef",
			"co2_level": 0.0,
			"light_spectrum": 0.20,
			"cycle_start_mode": "established",
			# Warm enough to teach bleaching (turn the heater on or push
			# warmth up and it goes), but at 0.82 it bleached to 0.93 on its
			# own within a day of a fresh tank.
			"light_warmth": 0.74,
			"heater_enabled": false,
			"camera_yaw": -0.90,
			"camera_pitch": 0.26,
			"camera_radius": 17.0,
			"camera_target_y": 3.7,
			"camera_fov": 47.0,
			"vessel_preset": "custom",
		},
	},
	# ---- Keeper reference tanks ----
	# Modelled directly on photographs of the real tanks this game is based
	# on. The scenarios above are idealised scapes; these three are what a
	# tank looks like when somebody actually lives with it — pest snails,
	# biofilm on the glass, hair algae on old leaves, a drift of empty
	# shells in the low spot, equipment visibly in shot. They're here so
	# "make it look like my tank" is a starting point, not a fight against
	# the presets. Fidelity backlog: docs/REAL_TANK_FIDELITY_200.md.
	{
		"id": "snail_bar",
		"name": "Snail Bar",
		"tagline": "Gravel over soil · airstone column · snails are the livestock",
		"body": "A working tank, not a showpiece. Mixed pea gravel banks against a single layered ochre stone, a fine-bubble airstone runs a visible column up the back glass, and the water carries a faint haze. Big pond snails graze the glass, Malaysian trumpets plough the gravel at night, three guppies pass through. The front glass shows the substrate in cross-section — dark soil under a gravel cap — which is half the reason the photo reads as real.",
		"accent_color": Color8(196, 174, 118),
		"silhouette": "🐌🪨",
		"hero_cam": {"yaw": -0.52, "pitch": -0.02, "radius": 18.5, "height": 5.0},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "inert_gravel",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "snail_bar",
			"cycle_start_mode": "established",
			"substrate_type": "inert_gravel",
			"aeration_type": "stick",
			"aeration_strength": 1.0,
			"tank_shape": "box",
			"tank_half_w": 11.0,
			"tank_half_d": 5.5,
			"tank_height": 8.5,
			"stocking_ref_dims": Vector3(9.0, 4.5, 7.0),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.28,
			"light_fixture": "bar",
			"environment_preset": "bedroom_desk",
			"lighting_preset": "cozy_shop",
			"co2_level": 0.0,
			"light_spectrum": 0.45,
			"camera_pitch": -0.04,
			"camera_radius": 20.7,
			"camera_yaw": -0.55,
			"camera_target_y": 5.3,
			"camera_fov": 46.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "valli_jungle",
		"name": "Vallisneria Jungle",
		"tagline": "Blades floor-to-surface · ramshorn bed · warm backlight",
		"body": "Vallisneria has taken the whole tank — runners floor to surface, then bending over and lying along it, so the light comes through a green wall rather than down onto a scape. A ramshorn colony works the soil line and empty shells drift into the low spot at the front. Guppy fry hide in the blades. Hair algae on the older leaves. Driftwood is in there somewhere, mostly buried.",
		"accent_color": Color8(126, 186, 84),
		"silhouette": "🌾🐌",
		"hero_cam": {"yaw": -0.45, "pitch": -0.06, "radius": 25.0, "height": 5.0},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "aquasoil",
			"relief_preset": "grade",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		# HOLISTIC #019/#021 — dense wall-of-blades identity; composition
		# expects a soft focal offset, not an open-garden power point.
		"visual_intent": {
			"focal_subject": "floor-to-surface vallisneria wall with fry in blades",
			"quiet_region": "front low shell pocket / sparse soil edge",
			"dominant_plant_form": "dense vertical blade canopy",
			"water_character": "green-filtered backlight; soft mid clarity",
			"composition_profile": "dense_jungle",
		},
		"config": {
			"tank_preset": "valli_jungle",
			"cycle_start_mode": "established",
			"substrate_type": "aquasoil",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 11.0,
			"tank_half_d": 5.5,
			"tank_height": 12.0,
			"stocking_ref_dims": Vector3(9.0, 4.5, 9.5),
			"water_surface_fraction": 0.95,
			"substrate_depth_fraction": 0.28,
			"light_fixture": "bar",
			"environment_preset": "blackwater_den",
			"lighting_preset": "backlit_jungle",
			"co2_level": 0.15,
			"light_spectrum": 0.62,
			# Slightly front-and-center so the mid-water passage and fish read;
			# pitch keeps a little of the luminous canopy without cropping it.
			"camera_pitch": -0.05,
			"camera_radius": 23.2,
			"camera_yaw": -0.48,
			"camera_target_y": 5.2,
			"camera_fov": 48.0,
			"vessel_preset": "custom",
		},
		# Warm from behind, but low enough that the blades stay green.
		"lighting_overrides": {"backlight_intensity": 0.30, "global_intensity": 0.62},
	},
	{
		"id": "hex_jungle",
		"name": "Hex Jungle",
		"tagline": "Tall hex column · pink LED · glass cloche · red ramshorns",
		"body": "The keeper's own tank: a tall hexagonal column in the corner of a green room. Vallisneria floor to surface, a floating mat trailing long root curtains, a glass cloche on the gravel wearing a hair-algae mound, and red ramshorns on every pane. Endlers and guppies crowd the top third; rummy-nose and ember tetras hold lower. A pink LED bar on top and a warm lamp glowing through the blades from behind.",
		"accent_color": Color8(214, 120, 170),
		"silhouette": "🌾🐌",
		"hero_cam": {"yaw": -0.50, "pitch": -0.02, "radius": 28.5, "height": 7.8},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "aquasoil",
			"relief_preset": "grade",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"visual_intent": {
			"focal_subject": "upper-third crowd + glass cloche with hair algae",
			"quiet_region": "lower hex wedge away from the cloche",
			"dominant_plant_form": "tall blade forest + floating root curtains",
			"water_character": "pink-LED tint through green blades; warm backlight",
			"composition_profile": "dense_jungle",
		},
		"config": {
			"tank_preset": "hex_jungle",
			"cycle_start_mode": "established",
			"substrate_type": "aquasoil",
			"aeration_type": "filter",
			"vessel_preset": "custom",
			"tank_shape": "hex",
			"tank_half_w": 7.6,
			"tank_half_d": 7.6,
			"tank_height": 17.0,
			"stocking_ref_dims": Vector3(6.5, 6.5, 15.0),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.18,
			"light_fixture": "bar",
			"environment_preset": "green_corner",
			"lighting_preset": "backlit_jungle",
			"co2_level": 0.15,
			"light_spectrum": 0.60,
			# Eye level about two thirds up the column, where the crowd is.
			"camera_pitch": -0.04,
			"camera_radius": 31.0,
			"camera_yaw": -0.52,
			"camera_target_y": 8.2,
			"camera_fov": 48.0,
		},
		# Applied AFTER the lighting preset (which resets the rig keys), so
		# this tank keeps the backlit_jungle mood with its own colours: the
		# pink LED bar the photos are lit by and a warmer, yellower lamp.
		"lighting_overrides": {
			"tank_fixture_color": Color(1.0, 0.90, 0.95),
			# The rig multiplies fixture colour by this tint: pink in both cut
			# green twice and the valli rendered beige. Lamp kept low so it does
			# not wash the blades out.
			"light_tint_rgb": Color(0.88, 1.0, 0.92),
			"backlight_color": Color(1.0, 0.76, 0.34),
			"backlight_intensity": 0.30,
			"global_intensity": 0.70,
			"tank_fixture_intensity": 0.75,
		},
	},
	{
		"id": "counter_nano",
		"name": "Counter Nano",
		"tagline": "Rimless cube · clip-on LED · floating garden on top",
		"body": "The small cube that lives on a bathroom counter under a clip-on gooseneck LED, airline arcing in over the rim. One upright stone, one wood branch, moss over both — under a thick floating mat of duckweed and salvinia with a hyacinth rosette trailing roots down the column. Green dust on the glass. Deliberately understocked: shrimp, chili rasboras, bumblebee gobies, and the surface doing the work.",
		"accent_color": Color8(140, 200, 170),
		"silhouette": "🪴🫧",
		"hero_cam": {"yaw": -0.38, "pitch": 0.26, "radius": 11.8, "height": 4.5},
		"terrain_relief": {
			"slope_plan": "island",
			"substrate_profile": "aquasoil",
			"relief_preset": "island",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "counter_nano",
			"cycle_start_mode": "established",
			"substrate_type": "aquasoil",
			"aeration_type": "stick",
			"aeration_strength": 0.8,
			"substrate_depth_fraction": 0.28,
			"light_fixture": "gooseneck",
			"environment_preset": "counter_mirror",
			"lighting_preset": "shop_display",
			"co2_level": 0.0,
			"light_spectrum": 0.48,
			"camera_pitch": 0.30,
			"camera_radius": 14.1,
			"tank_shape": "cube",
			"tank_half_w": 5.5,
			"tank_half_d": 5.5,
			"tank_height": 8.0,
			"stocking_ref_dims": Vector3(4.5, 4.5, 6.5),
			"camera_yaw": -0.40,
			"camera_target_y": 4.7,
			"camera_fov": 43.0,
			"water_surface_fraction": 0.94,
			"vessel_preset": "custom",
		},
		"lighting_overrides": {
			"tank_fixture_color": Color(0.97, 1.0, 0.80),
			"tank_fixture_intensity": 0.86,
			"global_intensity": 0.56,
			"global_warmth": 0.58,
		},
	},
	{
		"id": "night_lamp",
		"name": "Night Lamp",
		"tagline": "Corner hex · dark room · one clip-on beam",
		"body": "The room light is off and the window behind is night. One clip-on gooseneck lamp is clamped over the back right corner, throwing a hard warm cone down and across the tank. Tall vallisneria catches it edge-on and glows; catappa leaves gone soft and amber sit in the lit pool on the gravel. Everything the beam misses falls to black. The lamp head itself is the brightest thing in the frame.",
		"accent_color": Color8(255, 206, 110),
		"silhouette": "🔦🌾",
		# VT #483 regrade: offset yaw toward the lit corner and drop height so
		# the gooseneck beam crosses the frame instead of a dead-center tree.
		"hero_cam": {"yaw": -0.95, "pitch": 0.08, "radius": 22.5, "height": 5.0},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "inert_gravel",
			"relief_preset": "grade",
			"leaf_litter": true,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "night_lamp",
			"cycle_start_mode": "established",
			"substrate_type": "inert_gravel",
			"aeration_type": "filter",
			"vessel_preset": "custom",
			"tank_shape": "hex",
			"tank_half_w": 6.5,
			"tank_half_d": 6.5,
			"tank_height": 13.5,
			"stocking_ref_dims": Vector3(5.0, 5.0, 11.0),
			"water_surface_fraction": 0.95,
			"substrate_depth_fraction": 0.20,
			"light_fixture": "gooseneck",
			"environment_preset": "night_window",
			"lighting_preset": "clip_spot_night",
			"co2_level": 0.0,
			"light_spectrum": 0.70,
			# Offset toward the gooseneck corner; level pitch keeps the hex
			# volume and lit corridor readable (VT #483).
			"camera_yaw": -0.95,
			"camera_pitch": 0.08,
			"camera_radius": 22.5,
			"camera_target_y": 5.0,
			"camera_fov": 52.0,
		},
	},
	# ---- Wildcard: AI-or-random tank generation ----
	# When AIDirector is enabled + connected, this scenario opens a text
	# input dialog ("Describe your dream tank…") and asks Ollama to design
	# a coherent set of TankConfig overrides. Without AI it rolls a random
	# valid combination from constrained pools. The "config" dict here is
	# only used as a fallback if both AI and random paths fail; normally
	# the scenario chosen handler overwrites it with the generated config
	# before applying.
	{
		"id": "mated_oscars",
		"name": "Mated Oscar Pair",
		"tagline": "2 mated Oscars · slate & driftwood · bold personality tank",
		"body": "Two mated Oscars ruling a deep, dramatic hardscape tank. Heavy driftwood, flat dark slate, sand floor, and strong filtration — no small fish they can swallow, just two big expressive cichlids watching you through the glass.",
		"accent_color": Color8(224, 118, 42),
		"hero_cam": {"yaw": -0.42, "pitch": 0.16, "radius": 26.5, "height": 5.0},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "sand",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "mated_oscars",
			"substrate_type": "sand",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 13.5,
			"tank_half_d": 7.0,
			"tank_height": 11.0,
			"stocking_ref_dims": Vector3(11.0, 5.5, 9.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.20,
			"light_fixture": "spotlight",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": -0.42,
			"camera_pitch": 0.16,
			"camera_radius": 28.0,
			"camera_target_y": 5.0,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "mated_rams",
		"name": "Mated Dwarf Cichlids",
		"tagline": "2 mated rams · spawning slate · neon tetra & panda cory dither",
		"body": "A classic bonded pair of dwarf cichlids defending a quiet corner of flat spawning slate and almond leaves, while a calm school of neon tetras and four panda corys keep the open water lively.",
		"accent_color": Color8(116, 198, 232),
		"hero_cam": {"yaw": -0.38, "pitch": 0.15, "radius": 23.0, "height": 4.6},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "sand",
			"relief_preset": "grade",
			"leaf_litter": true,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "mated_rams",
			"substrate_type": "sand",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 11.5,
			"tank_half_d": 6.0,
			"tank_height": 9.5,
			"stocking_ref_dims": Vector3(9.5, 5.0, 8.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.22,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": -0.38,
			"camera_pitch": 0.15,
			"camera_radius": 25.0,
			"camera_target_y": 4.6,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "pea_puffer_shoal",
		"name": "Five Pea Puffers",
		"tagline": "5 murder beans · dense sightline-broken planted jungle",
		"body": "A mischievous shoal of five pea puffers hovering like tiny helicopters through thick stems and mossy wood. Densely planted to break lines of sight so each puffer can patrol its own hunting patch.",
		"accent_color": Color8(198, 214, 96),
		"hero_cam": {"yaw": -0.44, "pitch": 0.18, "radius": 20.5, "height": 4.2},
		"terrain_relief": {
			"slope_plan": "island",
			"substrate_profile": "aquasoil",
			"relief_preset": "island",
			"leaf_litter": true,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "pea_puffer_shoal",
			"substrate_type": "aquasoil",
			"aeration_type": "disk",
			"tank_shape": "box",
			"tank_half_w": 9.5,
			"tank_half_d": 5.5,
			"tank_height": 8.5,
			"stocking_ref_dims": Vector3(8.5, 4.8, 7.5),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.24,
			"light_fixture": "bar",
			"environment_preset": "forest_window",
			"lighting_preset": "planted",
			"cycle_start_mode": "established",
			"camera_yaw": -0.44,
			"camera_pitch": 0.18,
			"camera_radius": 22.0,
			"camera_target_y": 4.2,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
		"lighting_overrides": {
			"tank_fixture_color": Color(1.0, 0.93, 0.80),
			"global_warmth": 0.72,
		},
	},
	{
		"id": "fancy_goldfish_zen",
		"name": "Fancy Goldfish Courtyard",
		"tagline": "Bubble-eye & fantail goldfish · river pebbles · serene zen",
		"body": "Two bubble-eye and three fantail goldfish drifting gracefully past a torii gate, a lit stone lantern and hardy broad-leaf greens. Gentle filtration, open swimming lanes, and warm courtyard light.",
		"accent_color": Color8(244, 152, 54),
		"hero_cam": {"yaw": -0.36, "pitch": 0.22, "radius": 24.5, "height": 4.6},
		"terrain_relief": {
			"slope_plan": "bowl",
			"substrate_profile": "sand",
			"relief_preset": "worn_path",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"lighting_overrides": {
			"tank_fixture_color": Color(1.0, 0.77, 0.83),
			"tank_fixture_intensity": 0.8,
			"global_intensity": 0.56,
			"global_warmth": 0.66,
		},
		"config": {
			"tank_preset": "fancy_goldfish_zen",
			"substrate_type": "sand",
			"aeration_type": "disk",
			"tank_shape": "box",
			"tank_half_w": 12.0,
			"tank_half_d": 6.5,
			"tank_height": 9.5,
			"stocking_ref_dims": Vector3(10.0, 5.2, 8.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.20,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": -0.36,
			"camera_pitch": 0.22,
			"camera_radius": 26.0,
			"camera_target_y": 4.6,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "clownfish_tang_reef",
		"name": "Clownfish & Tang Reef",
		"tagline": "Mated clownfish pair + yellow tang · sunlit coral reef",
		"body": "An unmistakable marine showcase: a bonded pair of ocellaris clownfish wiggling near the rockwork while a bright lemon yellow tang glides effortlessly across the sunlit coral reef.",
		"accent_color": Color8(246, 186, 48),
		"hero_cam": {"yaw": -0.46, "pitch": 0.16, "radius": 23.5, "height": 4.8},
		"terrain_relief": {
			"slope_plan": "island",
			"substrate_profile": "ocean_sand",
			"relief_preset": "island",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "clownfish_tang_reef",
			"substrate_type": "ocean_sand",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 11.5,
			"tank_half_d": 6.0,
			"tank_height": 9.5,
			"stocking_ref_dims": Vector3(9.5, 5.0, 8.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.20,
			"light_fixture": "bar",
			"environment_preset": "sunny_window",
			"lighting_preset": "reef",
			"cycle_start_mode": "established",
			"camera_yaw": -0.46,
			"camera_pitch": 0.16,
			"camera_radius": 25.0,
			"camera_target_y": 4.8,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "clown_loach_river",
		"name": "Clown Loach Riverbed",
		"tagline": "5 clown loaches · 5 panda corys · rummy-nose dither shoal",
		"body": "A bustling Asian-Amazon river floor: five playful orange-and-black clown loaches weave between two cobble banks and the sand channel that parts them, alongside five panda corys, topped by a crisp school of rummy-nose tetras.",
		"accent_color": Color8(240, 128, 46),
		"hero_cam": {"yaw": -0.40, "pitch": 0.16, "radius": 26.0, "height": 4.8},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "sand",
			"relief_preset": "worn_path",
			"leaf_litter": true,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "clown_loach_river",
			"substrate_type": "sand",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 13.0,
			"tank_half_d": 6.5,
			"tank_height": 10.0,
			"stocking_ref_dims": Vector3(10.5, 5.2, 8.5),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.22,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": -0.40,
			"camera_pitch": 0.16,
			"camera_radius": 27.5,
			"camera_target_y": 4.8,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
		"lighting_overrides": {"tank_fixture_intensity": 0.54},
	},
	{
		"id": "betta_blackwater",
		"name": "Halfmoon Betta Sanctuary",
		"tagline": "1 show halfmoon betta · almond leaf litter · warm blackwater",
		"body": "A quiet, tea-stained desktop sanctuary built for one show halfmoon betta and a colony of grazing shrimp. Soft spotlighting, leaf litter, and gentle filtration keep those sweeping fins unruffled.",
		"accent_color": Color8(186, 98, 224),
		"hero_cam": {"yaw": -0.45, "pitch": 0.18, "radius": 18.5, "height": 4.2},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "aquasoil",
			"relief_preset": "hill",
			"leaf_litter": true,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "betta_blackwater",
			"substrate_type": "aquasoil",
			"aeration_type": "disk",
			"aeration_strength": 0.25,
			"tank_shape": "box",
			"tank_half_w": 8.0,
			"tank_half_d": 5.0,
			"tank_height": 8.0,
			"stocking_ref_dims": Vector3(7.0, 4.5, 7.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.22,
			"light_fixture": "spotlight",
			"environment_preset": "blackwater_den",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": -0.45,
			"camera_pitch": 0.18,
			"camera_radius": 19.5,
			"camera_target_y": 4.2,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "discus_cathedral",
		"name": "Discus Cathedral",
		"tagline": "5 royal discus · 12 cardinal tetras · tall rimless showcase",
		"body": "A tall, serene showpiece built for five slow-gliding discus with plenty of vertical room. A stone arch stands on a raised step behind ruined columns, cardinal tetras shimmer through the mid-water and five panda corys keep the pale sand spotless.",
		"accent_color": Color8(88, 178, 232),
		"hero_cam": {"yaw": 0.32, "pitch": 0.10, "radius": 25.0, "height": 5.8},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "sand",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "discus_cathedral",
			"substrate_type": "sand",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 10.5,
			"tank_half_d": 5.2,
			"tank_height": 11.2,
			"stocking_ref_dims": Vector3(9.5, 4.8, 10.0),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.15,
			"light_fixture": "pendant",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": 0.32,
			"camera_pitch": 0.10,
			"camera_radius": 26.5,
			"camera_target_y": 5.8,
			"camera_fov": 42.0,
			"vessel_preset": "custom",
		},
		"lighting_overrides": {
			"tank_fixture_intensity": 0.58,
			"global_intensity": 0.46,
		},
	},
	{
		"id": "apisto_harem",
		"name": "Apistogramma Harem",
		"tagline": "4 dwarf cichlids · 10 ember tetras · blackwater leaf bed",
		"body": "One showy male apisto and three females carving out territory among warm almond leaf litter and coconut-shell and clay-pot caves, while ten glowing ember tetras act as calm dither fish overhead.",
		"accent_color": Color8(232, 144, 66),
		"hero_cam": {"yaw": -0.26, "pitch": 0.19, "radius": 20.5, "height": 3.8},
		"terrain_relief": {
			"slope_plan": "bowl",
			"substrate_profile": "aquasoil",
			"relief_preset": "hill",
			"leaf_litter": true,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "apisto_harem",
			"substrate_type": "aquasoil",
			"aeration_type": "disk",
			"aeration_strength": 0.25,
			"tank_shape": "box",
			"tank_half_w": 8.8,
			"tank_half_d": 5.0,
			"tank_height": 7.6,
			"stocking_ref_dims": Vector3(8.0, 4.6, 7.0),
			"water_surface_fraction": 0.92,
			"substrate_depth_fraction": 0.21,
			"light_fixture": "spotlight",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": -0.26,
			"camera_pitch": 0.19,
			"camera_radius": 21.5,
			"camera_target_y": 3.8,
			"camera_fov": 44.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "kuhli_noodle_den",
		"name": "Kuhli Loach Noodle Den",
		"tagline": "8 banded kuhli loaches · 10 harlequin rasboras · soft sand",
		"body": "A dim, gentle creek bed where eight striped kuhli loaches tangle and weave through a den of side-by-side hollow logs, river stones and fine sand, with harlequin rasboras cruising above.",
		"accent_color": Color8(216, 168, 92),
		"hero_cam": {"yaw": 0.36, "pitch": 0.22, "radius": 21.0, "height": 3.6},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "sand",
			"relief_preset": "valley",
			"leaf_litter": true,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "kuhli_noodle_den",
			"substrate_type": "sand",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 9.2,
			"tank_half_d": 5.0,
			"tank_height": 7.2,
			"stocking_ref_dims": Vector3(8.4, 4.6, 6.8),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.20,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": 0.36,
			"camera_pitch": 0.22,
			"camera_radius": 22.0,
			"camera_target_y": 3.6,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "hillstream_rapid",
		"name": "Hillstream Loach Rapid",
		"tagline": "6 hillstream loaches · danios and white clouds · cool high-flow river",
		"body": "A wide, shallow mountain-stream tank built for high oxygen and brisk current. Six flat hillstream loaches cling to a run of river stones that steps down across the bed while danios and white clouds zip through the water above.",
		"accent_color": Color8(94, 198, 178),
		"hero_cam": {"yaw": -0.16, "pitch": 0.14, "radius": 23.0, "height": 3.2},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "inert_gravel",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "hillstream_rapid",
			"substrate_type": "inert_gravel",
			"aeration_type": "bubble_wall",
			"tank_shape": "box",
			"tank_half_w": 11.0,
			"tank_half_d": 4.8,
			"tank_height": 6.4,
			"stocking_ref_dims": Vector3(10.0, 4.5, 6.0),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.18,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "shop_display",
			"cycle_start_mode": "established",
			"camera_yaw": -0.16,
			"camera_pitch": 0.14,
			"camera_radius": 24.5,
			"camera_target_y": 3.2,
			"camera_fov": 43.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "shell_dweller_lake",
		"name": "Tanganyika Rift Lake",
		"tagline": "2 frontosa · 4 yellow labs · 4 demasoni · pale sand & rock",
		"body": "Bright alkaline Rift Lake sand and layered limestone ledges patrolled by two stately frontosa alongside vivid electric-yellow and sapphire-striped cichlids.",
		"accent_color": Color8(92, 168, 242),
		"hero_cam": {"yaw": 0.24, "pitch": 0.16, "radius": 24.0, "height": 4.4},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "sand",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "shell_dweller_lake",
			"substrate_type": "sand",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 11.2,
			"tank_half_d": 5.2,
			"tank_height": 8.4,
			"stocking_ref_dims": Vector3(10.2, 4.8, 7.8),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.17,
			"light_fixture": "bar",
			"environment_preset": "sunny_window",
			"lighting_preset": "shop_display",
			"cycle_start_mode": "established",
			"camera_yaw": 0.24,
			"camera_pitch": 0.16,
			"camera_radius": 25.0,
			"camera_target_y": 4.4,
			"camera_fov": 43.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "sunken_ruins",
		"name": "Sunken Temple Ruins",
		"tagline": "16 cardinal tetras · 6 congo tetras · 2 bristlenose plecos",
		"body": "Warm shafts of pendant light illuminate an overgrown sunken temple where sixteen cardinal tetras and six iridescent congo tetras drift above two grazing bristlenose plecos.",
		"accent_color": Color8(102, 206, 164),
		"hero_cam": {"yaw": -0.34, "pitch": 0.15, "radius": 22.8, "height": 4.5},
		"terrain_relief": {
			"slope_plan": "island",
			"substrate_profile": "aquasoil",
			"relief_preset": "island",
			"leaf_litter": true,
			"pebble_scatter": false,
		},
		"lighting_overrides": {
			"tank_fixture_color": Color(1.0, 0.92, 0.78),
			"tank_fixture_intensity": 0.86,
			"global_intensity": 0.58,
			"global_warmth": 0.72,
		},
		"config": {
			"tank_preset": "sunken_ruins",
			"substrate_type": "aquasoil",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 10.2,
			"tank_half_d": 5.2,
			"tank_height": 8.8,
			"stocking_ref_dims": Vector3(9.4, 4.8, 8.2),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.19,
			"light_fixture": "pendant",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": -0.34,
			"camera_pitch": 0.15,
			"camera_radius": 24.0,
			"camera_target_y": 4.5,
			"camera_fov": 44.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "tiger_barb_school",
		"name": "Tiger Barb Storm",
		"tagline": "9 tiger barbs · 1 red-tail shark · 4 yoyo loaches",
		"body": "A lively, tightly-knit storm of nine striped tiger barbs keeps fin-nipping inside their own pack while a velvety red-tail shark and four playful yoyo loaches rule the riverbed below.",
		"accent_color": Color8(242, 152, 54),
		"hero_cam": {"yaw": 0.19, "pitch": 0.17, "radius": 22.2, "height": 4.1},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "inert_gravel",
			"relief_preset": "valley",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "tiger_barb_school",
			"substrate_type": "inert_gravel",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 10.0,
			"tank_half_d": 5.0,
			"tank_height": 8.0,
			"stocking_ref_dims": Vector3(9.2, 4.6, 7.6),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.18,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "cozy_shop",
			"cycle_start_mode": "established",
			"camera_yaw": 0.19,
			"camera_pitch": 0.17,
			"camera_radius": 23.2,
			"camera_target_y": 4.1,
			"camera_fov": 44.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "flowerhorn_monolith",
		"name": "Flowerhorn Wet-Pet Showcase",
		"tagline": "1 showpiece flowerhorn · clean bright sand · monolith spire",
		"body": "A bold, uncluttered wet-pet tank designed around one interactive centerpiece flowerhorn. Open pale sand keeps swimming lanes clear around a dramatic dragon-stone spire and terracotta cave.",
		"accent_color": Color8(236, 98, 128),
		"hero_cam": {"yaw": -0.18, "pitch": 0.12, "radius": 24.6, "height": 4.4},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "sand",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "flowerhorn_monolith",
			"substrate_type": "sand",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 10.4,
			"tank_half_d": 5.2,
			"tank_height": 8.6,
			"stocking_ref_dims": Vector3(9.6, 4.8, 8.0),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.16,
			"light_fixture": "pendant",
			"environment_preset": "void",
			"lighting_preset": "cozy_shop",
			"cycle_start_mode": "established",
			"camera_yaw": -0.18,
			"camera_pitch": 0.12,
			"camera_radius": 23.6,
			"camera_target_y": 4.4,
			"camera_fov": 43.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "angelfish_pillar",
		"name": "Angelfish Hex Pillar",
		"tagline": "4 angelfish · 8 rummy-nose · tall hexagonal column",
		"body": "A striking hexagonal showcase column whose vertical height lets four angelfish fan their sweeping dorsal and anal fins around a stepped dragon-stone pillar while rummy-nose tetras orbit it.",
		"accent_color": Color8(192, 186, 236),
		"hero_cam": {"yaw": 0.42, "pitch": 0.11, "radius": 23.5, "height": 5.6},
		"terrain_relief": {
			"slope_plan": "island",
			"substrate_profile": "aquasoil",
			"relief_preset": "island",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "angelfish_pillar",
			"substrate_type": "aquasoil",
			"aeration_type": "airstone",
			"tank_shape": "hex",
			"tank_half_w": 7.6,
			"tank_half_d": 7.6,
			"tank_height": 11.4,
			"stocking_ref_dims": Vector3(7.2, 7.2, 10.6),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.16,
			"light_fixture": "pendant",
			"environment_preset": "void",
			"lighting_preset": "cozy_shop",
			"cycle_start_mode": "established",
			"camera_yaw": 0.42,
			"camera_pitch": 0.11,
			"camera_radius": 24.5,
			"camera_target_y": 5.6,
			"camera_fov": 43.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "betta_sorority",
		"name": "Planted Betta Sorority",
		"tagline": "5 jewel bettas · 6 shrimp · dense sightline-breaking garden",
		"body": "A heavily planted aquasoil garden packed with leaf perches, a coconut hide, and moss balls so five colorful bettas can explore peacefully with plenty of cover.",
		"accent_color": Color8(214, 112, 198),
		"hero_cam": {"yaw": -0.29, "pitch": 0.16, "radius": 21.8, "height": 4.0},
		"terrain_relief": {
			"slope_plan": "bowl",
			"substrate_profile": "aquasoil",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "betta_sorority",
			"substrate_type": "aquasoil",
			"aeration_type": "disk",
			"aeration_strength": 0.25,
			"tank_shape": "box",
			"tank_half_w": 9.6,
			"tank_half_d": 5.0,
			"tank_height": 7.8,
			"stocking_ref_dims": Vector3(8.8, 4.6, 7.4),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.20,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": -0.29,
			"camera_pitch": 0.16,
			"camera_radius": 22.8,
			"camera_target_y": 4.0,
			"camera_fov": 44.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "glass_catfish_twilight",
		"name": "Ghost Catfish Twilight",
		"tagline": "8 glass catfish · 6 ember tetras · dim twilight over sunken logs",
		"body": "Eight translucent ghost catfish hover together in a gentle current around sunken logs and a spreading branch, lit softly in dim, warm twilight with six glowing ember tetras.",
		"accent_color": Color8(132, 178, 224),
		"hero_cam": {"yaw": 0.28, "pitch": 0.18, "radius": 21.4, "height": 3.9},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "aquasoil",
			"relief_preset": "valley",
			"leaf_litter": true,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "glass_catfish_twilight",
			"substrate_type": "aquasoil",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 9.4,
			"tank_half_d": 5.0,
			"tank_height": 7.6,
			"stocking_ref_dims": Vector3(8.6, 4.6, 7.2),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.19,
			"light_fixture": "spotlight",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": 0.28,
			"camera_pitch": 0.18,
			"camera_radius": 22.4,
			"camera_target_y": 3.9,
			"camera_fov": 44.0,
			"vessel_preset": "custom",
		},
		"lighting_overrides": {"tank_fixture_intensity": 0.56, "moonlight_enabled": true, "moonlight_intensity": 0.35},
	},
	{
		"id": "killifish_moss_cube",
		"name": "Killifish Bonsai Cube",
		"tagline": "6 killifish · 6 shrimp · bonsai driftwood rimless cube",
		"body": "A crisp rimless desktop cube built around a miniature bonsai driftwood tree, velvety moss balls, and a tidy glass shrimp dish beneath six jewel-bright killifish.",
		"accent_color": Color8(116, 214, 134),
		"hero_cam": {"yaw": -0.38, "pitch": 0.20, "radius": 18.2, "height": 3.8},
		"terrain_relief": {
			"slope_plan": "island",
			"substrate_profile": "aquasoil",
			"relief_preset": "island",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "killifish_moss_cube",
			"substrate_type": "aquasoil",
			"aeration_type": "disk",
			"aeration_strength": 0.25,
			"tank_shape": "cube",
			"tank_half_w": 6.4,
			"tank_half_d": 6.4,
			"tank_height": 7.4,
			"stocking_ref_dims": Vector3(6.0, 6.0, 7.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.20,
			"light_fixture": "pendant",
			"environment_preset": "void",
			"lighting_preset": "cozy_shop",
			"cycle_start_mode": "established",
			"camera_yaw": -0.38,
			"camera_pitch": 0.20,
			"camera_radius": 19.2,
			"camera_target_y": 3.8,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
		"lighting_overrides": {
			"tank_fixture_intensity": 0.86,
			"global_intensity": 0.58,
		},
	},
	{
		"id": "hatchetfish_canopy",
		"name": "Amazon Canopy Stream",
		"tagline": "8 hatchetfish · 6 panda corys · sunlit top-to-bottom strata",
		"body": "A textbook Amazonian contrast: eight keel-bellied hatchetfish cruise just beneath a surface canopy of vallisneria, lily pads and mossy branches while six whiskered panda corys sift fine sand and fallen leaves below.",
		"accent_color": Color8(164, 214, 232),
		"hero_cam": {"yaw": 0.21, "pitch": 0.03, "radius": 23.4, "height": 4.2},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "sand",
			"relief_preset": "hill",
			"leaf_litter": true,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "hatchetfish_canopy",
			"substrate_type": "sand",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 10.6,
			"tank_half_d": 5.0,
			"tank_height": 8.2,
			"stocking_ref_dims": Vector3(9.8, 4.6, 7.6),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.18,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": 0.21,
			"camera_pitch": 0.03,
			"camera_radius": 24.4,
			"camera_target_y": 4.2,
			"camera_fov": 43.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "jelly_cylinder",
		"name": "360° Cylinder Showcase",
		"tagline": "3 angelfish · 12 neon tetras · tall rimless glass cylinder",
		"body": "A sculptural 360-degree glass cylinder where three angelfish and twelve neon tetras orbit a tall, forking driftwood tree beside a sleek blown-glass lily pipe.",
		"accent_color": Color8(138, 206, 244),
		"hero_cam": {"yaw": 0.48, "pitch": 0.13, "radius": 24.0, "height": 5.5},
		"terrain_relief": {
			"slope_plan": "island",
			"substrate_profile": "sand",
			"relief_preset": "island",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"lighting_overrides": {
			"tank_fixture_color": Color(1.0, 0.80, 0.73),
			"tank_fixture_intensity": 0.8,
			"global_intensity": 0.56,
			"global_warmth": 0.68,
		},
		"config": {
			"tank_preset": "jelly_cylinder",
			"substrate_type": "sand",
			"aeration_type": "airstone",
			"tank_shape": "cylinder",
			"tank_half_w": 7.4,
			"tank_half_d": 7.4,
			"tank_height": 11.0,
			"stocking_ref_dims": Vector3(7.0, 7.0, 10.2),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.16,
			"light_fixture": "pendant",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": 0.48,
			"camera_pitch": 0.13,
			"camera_radius": 25.0,
			"camera_target_y": 5.5,
			"camera_fov": 43.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "figure_eight_brackish",
		"name": "Brackish Figure-Eight Cove",
		"tagline": "3 figure-eight puffers · 4 bumblebee gobies · mangrove cove",
		"body": "Three inquisitive figure-eight puffers inspect slate ledges and spiral shells while four tiny yellow-and-black bumblebee gobies hop between mopani roots.",
		"accent_color": Color8(236, 198, 78),
		"hero_cam": {"yaw": -0.22, "pitch": 0.17, "radius": 21.8, "height": 3.9},
		"terrain_relief": {
			"slope_plan": "side_bank",
			"substrate_profile": "sand",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "figure_eight_brackish",
			"substrate_type": "sand",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 9.8,
			"tank_half_d": 5.0,
			"tank_height": 7.8,
			"stocking_ref_dims": Vector3(9.0, 4.6, 7.4),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.18,
			"light_fixture": "bar",
			"environment_preset": "void",
			"lighting_preset": "cozy_shop",
			"cycle_start_mode": "established",
			"camera_yaw": -0.22,
			"camera_pitch": 0.17,
			"camera_radius": 22.8,
			"camera_target_y": 3.9,
			"camera_fov": 44.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "pearl_gourami_palace",
		"name": "Pearl Gourami Tea Garden",
		"tagline": "4 pearl gouramis · 12 harlequin rasboras · 4 kuhli loaches",
		"body": "A tranquil tea garden with a shrine at its heart: a wooden gate and seated statue on a raised terrace, two glowing stone lanterns and a bonsai, where four pearl gouramis trail delicate feelers above rasboras and kuhlis.",
		"accent_color": Color8(226, 162, 118),
		"hero_cam": {"yaw": 0.27, "pitch": 0.15, "radius": 23.0, "height": 4.3},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "aquasoil",
			"relief_preset": "hill",
			"leaf_litter": true,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "pearl_gourami_palace",
			"substrate_type": "aquasoil",
			"aeration_type": "disk",
			"aeration_strength": 0.25,
			"tank_shape": "box",
			"tank_half_w": 10.4,
			"tank_half_d": 5.2,
			"tank_height": 8.4,
			"stocking_ref_dims": Vector3(9.6, 4.8, 7.8),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.19,
			"light_fixture": "pendant",
			"environment_preset": "void",
			"lighting_preset": "cozy_shop",
			"cycle_start_mode": "established",
			"camera_yaw": 0.27,
			"camera_pitch": 0.15,
			"camera_radius": 24.0,
			"camera_target_y": 4.3,
			"camera_fov": 43.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "swordtail_guppy_meadow",
		"name": "Livebearer Sunlit Meadow",
		"tagline": "4 swordtails · 8 guppies · 4 platies · breeder sponge filter",
		"body": "A vibrant, forgiving community meadow packed with moss balls, cholla wood, and a fry-safe sponge filter — nonstop flashing fins and easy livebearer breeding.",
		"accent_color": Color8(248, 134, 72),
		"hero_cam": {"yaw": -0.15, "pitch": 0.14, "radius": 21.6, "height": 4.0},
		"terrain_relief": {
			"slope_plan": "bowl",
			"substrate_profile": "aquasoil",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "swordtail_guppy_meadow",
			"substrate_type": "aquasoil",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 9.6,
			"tank_half_d": 5.0,
			"tank_height": 7.8,
			"stocking_ref_dims": Vector3(8.8, 4.6, 7.4),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.18,
			"light_fixture": "bar",
			"environment_preset": "sunny_window",
			"lighting_preset": "noon_spring",
			"cycle_start_mode": "established",
			"camera_yaw": -0.15,
			"camera_pitch": 0.14,
			"camera_radius": 22.6,
			"camera_target_y": 4.0,
			"camera_fov": 44.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "severum_amazon",
		"name": "Amazon Severum Driftwood",
		"tagline": "2 mated severums · 10 congo tetras · 2 bristlenose plecos",
		"body": "Two gentle-giant severums patrol a sweeping South American driftwood river alongside iridescent congo tetras and two cave-loving bristlenose plecos.",
		"accent_color": Color8(224, 184, 86),
		"hero_cam": {"yaw": 0.31, "pitch": 0.14, "radius": 24.8, "height": 4.6},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "sand",
			"relief_preset": "valley",
			"leaf_litter": true,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "severum_amazon",
			"substrate_type": "sand",
			"aeration_type": "airstone",
			"tank_shape": "box",
			"tank_half_w": 11.2,
			"tank_half_d": 5.4,
			"tank_height": 8.8,
			"stocking_ref_dims": Vector3(10.4, 5.0, 8.2),
			"water_surface_fraction": 0.94,
			"substrate_depth_fraction": 0.17,
			"light_fixture": "pendant",
			"environment_preset": "void",
			"lighting_preset": "dim_warm",
			"cycle_start_mode": "established",
			"camera_yaw": 0.31,
			"camera_pitch": 0.14,
			"camera_radius": 25.8,
			"camera_target_y": 4.6,
			"camera_fov": 42.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "marimo_sphere_desk",
		"name": "Desktop Marimo Shrimp Globe",
		"tagline": "12 grazing shrimp · velvety marimo moss balls · glass sphere",
		"body": "A serene desktop glass sphere built around plush marimo moss balls, porous cholla wood, and a clear glass feeding dish for a peaceful colony of twelve shrimp.",
		"accent_color": Color8(94, 196, 118),
		# VT #483 regrade: side-on sphere silhouette instead of a top-down
		# look into an empty upper water band.
		"hero_cam": {"yaw": -0.62, "pitch": 0.16, "radius": 19.8, "height": 3.4},
		"terrain_relief": {
			"slope_plan": "bowl",
			"substrate_profile": "aquasoil",
			"relief_preset": "hill",
			"leaf_litter": false,
			"pebble_scatter": true,
		},
		"config": {
			"tank_preset": "marimo_sphere_desk",
			"substrate_type": "aquasoil",
			"aeration_type": "disk",
			"aeration_strength": 0.25,
			"tank_shape": "sphere",
			"tank_half_w": 6.2,
			"tank_half_d": 6.2,
			"tank_height": 7.4,
			"stocking_ref_dims": Vector3(5.8, 5.8, 6.8),
			"water_surface_fraction": 0.90,
			"substrate_depth_fraction": 0.22,
			"light_fixture": "spotlight",
			"environment_preset": "void",
			"lighting_preset": "cozy_shop",
			"cycle_start_mode": "established",
			"camera_yaw": -0.62,
			"camera_pitch": 0.16,
			"camera_radius": 19.8,
			"camera_target_y": 3.4,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
	},
	{
		"id": "crane_marsh",
		"name": "Crane Marsh",
		"tagline": "Chili rasboras · porcelain crane · dawn light",
		"body": "A porcelain crane stands over a shallow meadow. Follow the red school across the open water to a pink lotus lamp, then look among the leaves for shrimp.",
		"accent_color": Color8(248, 170, 153),
		"silhouette": "🪶",
		"hero_cam": {"yaw": -0.18, "pitch": 0.12, "radius": 15.6, "height": 2.9},
		"terrain_relief": {
			"slope_plan": "back_high", "substrate_profile": "aquasoil",
			"relief_preset": "grade", "leaf_litter": false, "pebble_scatter": true,
		},
		"config": {
			"tank_preset": "crane_marsh", "cycle_start_mode": "established",
			"substrate_type": "aquasoil", "aeration_type": "filter", "aeration_strength": 0.90,
			"tank_shape": "box", "vessel_preset": "custom",
			"tank_half_w": 8.5, "tank_half_d": 4.0, "tank_height": 5.6,
			"stocking_ref_dims": Vector3(8.5, 4.0, 5.6),
			"water_surface_fraction": 0.92, "substrate_depth_fraction": 0.20,
			"light_fixture": "bar", "environment_preset": "void",
			"lighting_preset": "dawn_mist",
			"camera_yaw": -0.18, "camera_pitch": 0.12, "camera_radius": 15.6,
			"camera_target_y": 2.9, "camera_fov": 45.0,
		},
	},
	{
		"id": "bronze_grotto",
		"name": "Bronze Grotto",
		"tagline": "Shrimp and snails · moss · warm desk light",
		"body": "Spot the gold spiral on the bronze snail, then find the living snails grazing nearby. Shrimp slip between cholla wood and little clay tubes along the gravel bank.",
		"accent_color": Color8(228, 176, 98),
		"silhouette": "🐌",
		"hero_cam": {"yaw": -0.24, "pitch": 0.14, "radius": 11.6, "height": 2.95},
		"terrain_relief": {
			"slope_plan": "side_bank", "substrate_profile": "inert_gravel",
			"relief_preset": "hill", "leaf_litter": false, "pebble_scatter": true,
		},
		"config": {
			"tank_preset": "bronze_grotto", "cycle_start_mode": "established",
			"substrate_type": "inert_gravel", "aeration_type": "disk", "aeration_strength": 0.75,
			"tank_shape": "box", "vessel_preset": "custom",
			"tank_half_w": 5.0, "tank_half_d": 4.0, "tank_height": 6.0,
			"stocking_ref_dims": Vector3(5.0, 4.0, 6.0),
			"water_surface_fraction": 0.94, "substrate_depth_fraction": 0.23,
			"light_fixture": "spotlight", "environment_preset": "bedroom_desk",
			"lighting_preset": "cozy_shop",
			"camera_yaw": -0.24, "camera_pitch": 0.14, "camera_radius": 11.6,
			"camera_target_y": 2.95, "camera_fov": 45.0,
		},
	},
	{
		"id": "wildcard",
		"name": "✨ Surprise Me",
		"tagline": "Random tank — or AI-designed if Ollama is connected",
		"body": "Roll the dice on a fresh tank. If you have AI enabled, this asks Ollama to design a coherent tank around a short prompt you type in ('zen carpet only', 'chaotic alien biosphere', 'red plant showcase'). Otherwise it picks a valid combination at random — substrate, shape, dimensions, stocking, lighting — that won't crash but might surprise you.",
		"accent_color": Color8(220, 200, 255),
		"is_wildcard": true,
		"hero_cam": {"yaw": -0.40, "pitch": 0.15, "radius": 21.0, "height": 4.6},
		"terrain_relief": {
			"slope_plan": "back_high",
			"substrate_profile": "aquasoil",
			"relief_preset": "grade",
			"leaf_litter": false,
			"pebble_scatter": false,
		},
		"config": {
			"tank_preset": "community",
			"substrate_type": "aquasoil",
			"aeration_type": "filter",
			"tank_shape": "box",
			"tank_half_w": 12.5,
			"tank_half_d": 6.5,
			"tank_height": 10.0,
			"stocking_ref_dims": Vector3(10.0, 5.0, 8.0),
			"water_surface_fraction": 0.93,
			"substrate_depth_fraction": 0.22,
			"light_fixture": "bar",
			"environment_preset": "bedroom_desk",
			"lighting_preset": "cozy_shop",
			"cycle_start_mode": "established",
			"camera_yaw": -0.42,
			"camera_pitch": 0.18,
			"camera_radius": 27.9,
			"camera_target_y": 4.8,
			"camera_fov": 45.0,
			"vessel_preset": "custom",
		},
	},
]


const _DEFAULT_HERO_CAM: Dictionary = {
	"yaw": -0.42,
	"pitch": 0.12,
	"radius": 20.0,
	"height": 4.5,
}

const _DEFAULT_SLOPE_PLAN: String = "back_high"
const SLOPE_PLAN_IDS: Array[String] = ["back_high", "side_bank", "island", "bowl"]
# VISUAL_TRUTH_500 #170 — authored relief sculpt mode per scenario biotope.
const RELIEF_PRESET_IDS: Array[String] = [
	"grade", "hill", "valley", "terrace", "island", "worn_path",
]
const TERRAIN_BIOTOPE_KEYS: Array[String] = [
	"slope_plan", "substrate_profile", "relief_preset", "leaf_litter", "pebble_scatter",
]


# VISUAL_TRUTH_500 #012 — per-scenario hero framing for captures and default
# camera seed (applied by #386). `height` is the orbit target Y (world units).
static func hero_cam_for(scenario_id: String) -> Dictionary:
	for sc in SCENARIOS:
		if String(sc.get("id", "")) == scenario_id:
			var cam: Variant = sc.get("hero_cam", _DEFAULT_HERO_CAM)
			if cam is Dictionary:
				return (cam as Dictionary).duplicate()
			break
	return _DEFAULT_HERO_CAM.duplicate()


# VISUAL_TRUTH_500 #136 — substrate slope direction authored per template.
static func terrain_slope_plan_for(scenario_id: String) -> String:
	for sc in SCENARIOS:
		if String(sc.get("id", "")) == scenario_id:
			var relief_v: Variant = sc.get("terrain_relief", {})
			if relief_v is Dictionary:
				var plan: String = String((relief_v as Dictionary).get("slope_plan", _DEFAULT_SLOPE_PLAN))
				if plan in SLOPE_PLAN_IDS:
					return plan
			break
	return _DEFAULT_SLOPE_PLAN


# VISUAL_TRUTH_500 #170 — full substrate biotope metadata for relief + litter/scatter.
static func terrain_relief_for(scenario_id: String) -> Dictionary:
	for sc in SCENARIOS:
		if String(sc.get("id", "")) == scenario_id:
			var relief_v: Variant = sc.get("terrain_relief", {})
			if relief_v is Dictionary:
				return (relief_v as Dictionary).duplicate()
			break
	return {"slope_plan": _DEFAULT_SLOPE_PLAN}


static func terrain_substrate_profile_for(scenario_id: String) -> String:
	return String(terrain_relief_for(scenario_id).get("substrate_profile", ""))


static func terrain_relief_preset_for(scenario_id: String) -> String:
	return String(terrain_relief_for(scenario_id).get("relief_preset", ""))


static func terrain_leaf_litter_for(scenario_id: String) -> bool:
	return bool(terrain_relief_for(scenario_id).get("leaf_litter", false))


static func terrain_pebble_scatter_for(scenario_id: String) -> bool:
	return bool(terrain_relief_for(scenario_id).get("pebble_scatter", false))


# Pool of valid options the wildcard random path samples from. Tuned so
# every combination produces a coherent (non-broken) tank.
const _WILD_SUBSTRATES: Array = ["aquasoil", "sand", "eco_complete", "inert_gravel"]
const _WILD_SHAPES: Array = ["box", "cylinder", "cube", "hex"]
const _WILD_PRESETS: Array = ["classic_community", "community", "tetra_school",
	"showcase", "apex_tank", "blackwater_biotope", "cichlid_pairs", "polyp_lab"]
const _WILD_AERATIONS: Array = ["filter", "disk", "stick", "none"]
const _WILD_LIGHTING: Array = ["planted", "cozy_shop", "sunny", "dim_warm", "reef"]
const _WILD_ENVS: Array = ["bedroom_desk", "sunny_window", "dark_cabinet", "forest_window"]


# Roll a random scenario config. Picks coherent values from the pools
# above and stamps them into a fresh config Dictionary. Tank dimensions
# are constrained to a sensible footprint so we don't spawn a 1×40×1
# noodle. Saltwater substrate forces reef preset to avoid plants-on-
# coral-sand mismatch.
static func random_wildcard_config() -> Dictionary:
	var sub: String = _WILD_SUBSTRATES[randi() % _WILD_SUBSTRATES.size()]
	# 20% chance to upgrade to saltwater reef.
	if randf() < 0.2:
		sub = "ocean_sand"
	var preset: String = "reef" if sub == "ocean_sand" \
		else _WILD_PRESETS[randi() % _WILD_PRESETS.size()]
	var shape: String = _WILD_SHAPES[randi() % _WILD_SHAPES.size()]
	# Dimensions: small to large, but always plausible for the shape.
	# Same scale as the authored templates (TankSizing.SIZE_SCALE).
	var half_w: float = randf_range(5.5, 14.0)
	var half_d: float = randf_range(4.5, 8.5) if shape == "box" else half_w
	var height: float = randf_range(6.5, 11.5)
	# CO2 + spectrum pair sensibly: high CO2 + warm spectrum for planted,
	# zero CO2 + cool spectrum for reef.
	var co2: float = 0.0 if sub == "ocean_sand" else randf_range(0.0, 0.9)
	var spectrum: float = 0.25 if sub == "ocean_sand" else randf_range(0.4, 0.8)
	var aeration: String = _WILD_AERATIONS[randi() % _WILD_AERATIONS.size()]
	# Coherence pass (#70): don't roll a tank that reliably crashes. A
	# heavy-stocking preset on a poor (low-nutrient) substrate with no aeration
	# has no O2 buffer and no plant uptake — force at least an air disk so the
	# random tank can actually balance instead of suffocating overnight.
	var heavy_presets: Array = ["classic_community", "community", "showcase",
		"cichlid_pairs", "diverse"]
	var poor_substrate: bool = sub == "sand" or sub == "inert_gravel"
	if aeration == "none" and (poor_substrate or heavy_presets.has(preset)):
		aeration = "disk"
	# Demanding CO2 only makes sense with a substrate / spectrum that can use
	# it; on a poor substrate keep CO2 modest so it doesn't just feed algae.
	if poor_substrate and co2 > 0.4:
		co2 = randf_range(0.0, 0.35)
	return {
		"tank_preset": preset,
		"substrate_type": sub,
		"aeration_type": aeration,
		"tank_shape": shape,
		"tank_half_w": half_w,
		"tank_half_d": half_d,
		"tank_height": height,
		"stocking_ref_dims": Vector3(half_w, half_d, height) / TankSizing.SIZE_SCALE,
		"water_surface_fraction": randf_range(0.88, 0.95),
		"substrate_depth_fraction": randf_range(0.16, 0.26),
		"light_fixture": "spotlight" if randf() < 0.4 else "bar",
		"environment_preset": _WILD_ENVS[randi() % _WILD_ENVS.size()],
		"lighting_preset": _WILD_LIGHTING[randi() % _WILD_LIGHTING.size()],
		"co2_level": co2,
		"light_spectrum": spectrum,
		"cycle_start_mode": "established",
	}


# Build the modal procedurally so we don't have to ship a .tscn for it.
func _ready() -> void:
	z_index = PanelTheme.Z_MENU_MODAL
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	# Keep shelf titles from showing through the picker heading.
	backdrop.color = Color(PanelTheme.MODAL_SCRIM, 0.92)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_cancel())
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	_panel = panel
	PanelTheme.apply_modal_chrome(panel)
	var layout0: Dictionary = _template_layout_metrics()
	_apply_template_panel_size(layout0["target"])
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(func(_e): pass)
	center.add_child(panel)
	get_viewport().size_changed.connect(_layout_templates)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(vb)

	vb.add_child(PanelTheme.make_panel_header("Choose a tank template", _cancel))
	_summary = PanelTheme.make_subtitle("")
	vb.add_child(_summary)

	vb.add_child(_build_size_row())

	_controls_row = BoxContainer.new()
	_controls_row.add_theme_constant_override("separation", 8)
	_controls_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controls_row.visible = false
	_search_box = LineEdit.new()
	_search_box.placeholder_text = tr("Fish, plants, decor, shape…")
	_search_box.tooltip_text = tr("Combine words to narrow your search, like easy shrimp or lotus lamp.")
	_search_box.clear_button_enabled = true
	_search_box.custom_minimum_size = Vector2(220, 28)
	_search_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_search_box.text_changed.connect(func(q: String) -> void:
		_search_text = q.strip_edges().to_lower()
		_filter_template_cards())
	_controls_row.add_child(_search_box)

	_filter_row = HFlowContainer.new()
	_filter_row.add_theme_constant_override("h_separation", 5)
	_filter_row.add_theme_constant_override("v_separation", 4)
	_filter_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter_row.size_flags_stretch_ratio = 1.45
	for flt in TEMPLATE_FILTERS:
		var fb := Button.new()
		fb.text = flt
		PanelTheme.style_compact_tool_button(fb, flt == _active_filter)
		fb.pressed.connect(func(f = flt):
			_active_filter = f
			_refresh_filter_buttons()
			_filter_template_cards())
		_filter_buttons[flt] = fb
		_filter_row.add_child(fb)
	_controls_row.add_child(_filter_row)
	vb.add_child(_controls_row)
	_reset_search = PanelTheme.make_secondary_button(tr("Clear search and filters"))
	_reset_search.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_reset_search.pressed.connect(_clear_template_filters)
	vb.add_child(_reset_search)
	var scroll := ScrollContainer.new()
	_template_scroll = scroll
	scroll.resized.connect(_fit_template_previews)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var grid := GridContainer.new()
	_template_grid = grid
	grid.columns = int(layout0["columns"])
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)

	# Recommended doorway first (ONBOARDING #14); Browse expands the catalogue.
	_rebuild_template_grid()

	var extras: Array = _extra_scenarios()
	if not extras.is_empty():
		var expand_row := HBoxContainer.new()
		expand_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_browse_btn = PanelTheme.make_secondary_button(
			"Browse all %d templates" % SCENARIOS.size())
		_browse_btn.pressed.connect(_toggle_browse_all)
		expand_row.add_child(_browse_btn)
		vb.add_child(expand_row)

	_sync_browse_chrome()
	_layout_templates()

	# Pad: jump focus onto first "Open this tank" so Cross doesn't fire New
	# behind the modal.
	PanelTheme.schedule_couch_focus(self, PackedStringArray(["▶ Use", "▶ Open", "Use template"]))


const Ol = preload("res://scripts/onboarding_legibility.gd")


func _ordered_scenarios() -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for pick_id in Ol.CURATED_PICKS:
		for sc in SCENARIOS:
			if String(sc.get("id", "")) == pick_id:
				out.append(sc)
				seen[pick_id] = true
				break
	return out


func _extra_scenarios() -> Array:
	var curated: Dictionary = {}
	for pick_id in Ol.CURATED_PICKS:
		curated[pick_id] = true
	var out: Array = []
	for sc in SCENARIOS:
		var sid: String = String(sc.get("id", ""))
		if not curated.has(sid):
			out.append(sc)
	return out


func _refresh_filter_buttons() -> void:
	for k in _filter_buttons.keys():
		var fb: Button = _filter_buttons[k] as Button
		if fb != null:
			PanelTheme.style_compact_tool_button(fb, String(k) == _active_filter)


func _toggle_browse_all() -> void:
	_showing_all = not _showing_all
	if not _showing_all:
		_clear_template_filters()
	_sync_browse_chrome()
	_rebuild_template_grid()
	_layout_templates()


func _sync_browse_chrome() -> void:
	if _browse_btn != null and is_instance_valid(_browse_btn):
		_browse_btn.text = tr("Show recommended templates") if _showing_all \
				else tr("Browse all %d templates") % SCENARIOS.size()
	if _controls_row != null and is_instance_valid(_controls_row):
		_controls_row.visible = _showing_all


func _scenario_matches_filter(sc: Dictionary, flt: String) -> bool:
	if flt == "All":
		return true
	var sid: String = String(sc.get("id", ""))
	var cfg: Dictionary = sc.get("config", {})
	var preset: String = String(cfg.get("tank_preset", ""))
	var hw: float = float(cfg.get("tank_half_w", 6.0))
	match flt:
		"Sculptures":
			var data: Dictionary = TemplateConfig.TANK_PRESETS.get(preset, {})
			for item in data.get("starter_objects", []):
				if item.get("id", "") in ["stone_lantern", "buddha_statue", "emerald_horse",
						"bronze_snail", "porcelain_crane", "lotus_lamp"]:
					return true
			return false
		"Pairs & Species":
			return sid in ["mated_oscars", "mated_rams", "pea_puffer_shoal",
				"fancy_goldfish_zen", "betta_blackwater", "apex_predator",
				"shrimp_sanctuary", "snail_bar", "polyp_lab", "apisto_harem",
				"discus_cathedral", "kuhli_noodle_den", "hillstream_rapid",
				"shell_dweller_lake", "tiger_barb_school", "flowerhorn_monolith",
				"betta_sorority", "glass_catfish_twilight", "figure_eight_brackish",
				"severum_amazon", "marimo_sphere_desk", "bronze_grotto"]
		"Reef":
			return sid in ["reef", "nano_reef", "clownfish_tang_reef"] or preset.contains("reef")
		"Biotope":
			return sid in ["blackwater", "cichlid_rock", "walstad", "clown_loach_river",
				"valli_jungle", "hex_jungle", "betta_blackwater", "apisto_harem",
				"kuhli_noodle_den", "hillstream_rapid", "shell_dweller_lake",
				"sunken_ruins", "glass_catfish_twilight", "hatchetfish_canopy",
				"figure_eight_brackish", "pearl_gourami_palace", "severum_amazon"]
		"Nano":
			return hw <= 6.5 or sid in ["nano_reef", "counter_nano", "night_lamp",
				"shrimp_sanctuary", "betta_blackwater", "killifish_moss_cube",
				"marimo_sphere_desk"]
		"Community":
			return sid in ["beginner_sandbox", "nature_aquarium", "dutch_competition",
				"iwagumi", "mated_rams", "clown_loach_river", "walstad", "wildcard",
				"discus_cathedral", "kuhli_noodle_den", "sunken_ruins", "tiger_barb_school",
				"angelfish_pillar", "killifish_moss_cube", "hatchetfish_canopy",
				"jelly_cylinder", "pearl_gourami_palace", "swordtail_guppy_meadow", "crane_marsh"]
	return true


func _rebuild_template_grid() -> void:
	if _template_grid == null:
		return
	for child in _template_grid.get_children():
		_template_grid.remove_child(child)
		child.queue_free()
	_size_rows.clear()
	_template_previews.clear()
	var list: Array = SCENARIOS if _showing_all else _ordered_scenarios()
	for template in list:
		_template_grid.add_child(_build_card(template))
	_filter_template_cards()


func _clear_template_filters() -> void:
	_search_text = ""
	_active_filter = "All"
	_search_box.text = ""
	_refresh_filter_buttons()
	if _showing_all:
		_filter_template_cards()
		_search_box.grab_focus()


# Keep cards alive while typing. Rebuilding the whole grid on each keypress
# reloads preview textures and loses the user's expanded details.
func _filter_template_cards() -> void:
	var terms := _search_text.replace("_", " ").split(" ", false)
	var count := 0
	for card: Control in _template_grid.get_children():
		var show_card := true
		if _showing_all:
			show_card = _scenario_matches_filter(card.get_meta("scenario"), _active_filter)
			var searchable: String = card.get_meta("searchable")
			for term in terms:
				if term in ["easy", "moderate", "hard"]:
					if term == card.get_meta("difficulty"):
						continue
					show_card = false
					break
				if not searchable.contains(term):
					show_card = false
					break
		card.visible = show_card
		if show_card:
			count += 1
	_reset_search.visible = count == 0
	if not _showing_all:
		_summary.text = tr("Change the tank size to compare volume and starting populations.")
	elif count == 0:
		_summary.text = tr("No templates match. Try fewer words or a different category.")
	else:
		_summary.text = tr("%d of %d templates · Search by difficulty, residents, plants or decor.") % [count, SCENARIOS.size()]
	_template_scroll.scroll_vertical = 0
	_fit_template_previews()


static func _starter_names(preset: Dictionary) -> String:
	var names: Array[String] = []
	for item in preset.get("starter_objects", []):
		var id := String(item.get("id", ""))
		var label := String(AquascapeObjectLibrary.get_object(id).get("name", id.capitalize()))
		if not names.has(label):
			names.append(label)
	return ", ".join(names)


static func _searchable_text(sc: Dictionary, preset: Dictionary, decor: String) -> String:
	var terms := PackedStringArray([sc.id, sc.name, sc.tagline, sc.body])
	if not sc.get("is_wildcard", false):
		var cfg: Dictionary = sc.config
		var lighting: Dictionary = TemplateConfig.LIGHTING_PRESETS.get(cfg.get("lighting_preset", ""), {})
		terms.append_array(PackedStringArray([cfg.get("tank_shape", ""), cfg.get("substrate_type", ""),
			lighting.get("label", ""), decor]))
		terms.append(_stock_badge_text(sc))
		for key in preset.get("stocking", {}):
			terms.append(key)
		var palette: Dictionary = preset.get("plant_palette", {})
		for key in palette:
			if float(palette[key]) > 0.0:
				terms.append({"valli": "vallisneria", "crypt": "cryptocoryne"}.get(key, key))
	return " ".join(terms).replace("_", " ").to_lower()


func _fit_template_previews() -> void:
	# Reserve the bottom of the first row for the roster, description and
	# actions. Short windows can otherwise clip the Use buttons entirely.
	var preview_height := clampf(_template_scroll.size.y - 246.0, 112.0, 184.0)
	for preview in _template_previews:
		preview.custom_minimum_size.y = preview_height


static func _stock_badge_text(sc: Dictionary, scale_factor: float = 1.0) -> String:
	if sc.get("is_wildcard", false):
		return "Stocking revealed after the roll"
	var cfg: Dictionary = sc.get("config", {})
	var preset_key: String = String(cfg.get("tank_preset", ""))
	var presets: Dictionary = TemplateConfig.TANK_PRESETS
	if not presets.has(preset_key):
		return ""
	var p: Dictionary = presets[preset_key]
	var stocking: Dictionary = p.get("stocking", {})
	var parts: Array[String] = []
	for sp_k in stocking.keys():
		var v: Variant = stocking[sp_k]
		if (v is int or v is float) and int(v) > 0:
			var entry: Dictionary = TemplateConfig.SPECIES_LIBRARY.get(sp_k, {})
			var nice := String(entry.get("label", String(sp_k).capitalize()))
			parts.append("%d %s" % [TankSizing.scale_count(int(v), scale_factor), nice])
	# Snail colonies spawn separately from scaled fish and shrimp groups.
	if p.has("snail_morph"):
		parts.append(String(p.snail_morph).capitalize() + " snails")
	var mysteries := clampi(int(p.get("mystery_snails", 0)), 0, 4)
	if mysteries > 0:
		parts.append("1 Mystery snail" if mysteries == 1 else "%d Mystery snails" % mysteries)
	return " · ".join(parts)


# The preview cards stay dark even when the surrounding picker uses paper ink.
func _card_caption(text: String) -> Label:
	var caption := Label.new()
	caption.text = text
	PanelTheme.as_sans(caption, PanelTheme.SIZE_SMALL)
	caption.add_theme_color_override("font_color",
		PanelTheme.HC_DIM if PanelTheme.high_contrast() else PanelTheme.DIM_FG)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return caption


func _build_card(sc: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_style := PanelTheme.make_shelf_card_style()
	card_style.content_margin_left = 8
	card_style.content_margin_right = 8
	card_style.content_margin_top = 8
	card_style.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", card_style)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var accent_color: Color = sc.get("accent_color", PanelTheme.TITLE_FG)
	var sid: String = String(sc.get("id", ""))
	var meta: Dictionary = Ol.SCENARIO_META.get(sid, {})
	var tier_i: int = int(meta.get("tier", 1))
	var wildcard := bool(sc.get("is_wildcard", false))
	var preset: Dictionary = TemplateConfig.TANK_PRESETS.get(sc.config.get("tank_preset", ""), {})
	var decor := "" if wildcard else _starter_names(preset)
	card.set_meta("scenario", sc)
	card.set_meta("searchable", _searchable_text(sc, preset, decor))
	card.set_meta("difficulty", Ol.tier_label(tier_i).to_lower())

	# Visual hero container with overlaid difficulty pill in top-right corner.
	var hero := Control.new()
	_template_previews.append(hero)
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.clip_contents = true
	var preview := TextureRect.new()
	preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shot_path := "res://assets/template_previews/%s.png" % sid
	if ResourceLoader.exists(shot_path):
		preview.texture = load(shot_path)
	hero.add_child(preview)

	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 6)
	pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var pill_sb := PanelTheme.flat_box()
	pill_sb.bg_color = Color(0.05, 0.06, 0.09, 0.82)
	pill_sb.border_color = Color(Ol.tier_color(tier_i).r, Ol.tier_color(tier_i).g, Ol.tier_color(tier_i).b, 0.55)
	pill_sb.border_width_left = 1
	pill_sb.border_width_top = 1
	pill_sb.border_width_right = 1
	pill_sb.border_width_bottom = 1
	pill_sb.corner_radius_top_left = 10
	pill_sb.corner_radius_top_right = 10
	pill_sb.corner_radius_bottom_left = 10
	pill_sb.corner_radius_bottom_right = 10
	pill_sb.content_margin_left = 7
	pill_sb.content_margin_right = 7
	pill_sb.content_margin_top = 2
	pill_sb.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", pill_sb)
	var badge := Label.new()
	badge.text = ("★ " if bool(meta.get("recommended", false)) else "") + Ol.tier_label(tier_i)
	badge.autowrap_mode = TextServer.AUTOWRAP_OFF
	badge.add_theme_color_override("font_color", Ol.tier_color(tier_i))
	PanelTheme.as_sans(badge, PanelTheme.SIZE_CAPTION, true)
	pill.add_child(badge)
	hero.add_child(pill)
	vb.add_child(hero)

	var accent := ColorRect.new()
	accent.color = accent_color
	accent.custom_minimum_size.y = 2
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(accent)

	# Long names and rosters can wrap on a phone without widening the grid.
	var title := Label.new()
	title.text = String(sc.get("name", "Template"))
	PanelTheme.as_serif(title, PanelTheme.SIZE_ITEM, true)
	title.add_theme_color_override("font_color",
		PanelTheme.HC_FG if PanelTheme.high_contrast() else PanelTheme.TITLE_FG)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = 2
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(title)

	var stock_lbl := _card_caption("")
	stock_lbl.max_lines_visible = 2
	stock_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stock_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(stock_lbl)

	# Recessed scrollable copy box so every card stays uniform height while
	# keeping full descriptions readable in place with a slim scrollbar.
	var copy_box := PanelContainer.new()
	copy_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var copy_sb := PanelTheme.flat_box()
	copy_sb.bg_color = Color(0.05, 0.06, 0.09, 0.48)
	copy_sb.corner_radius_top_left = 6
	copy_sb.corner_radius_top_right = 6
	copy_sb.corner_radius_bottom_left = 6
	copy_sb.corner_radius_bottom_right = 6
	copy_sb.content_margin_left = 7
	copy_sb.content_margin_right = 5
	copy_sb.content_margin_top = 5
	copy_sb.content_margin_bottom = 5
	copy_box.add_theme_stylebox_override("panel", copy_sb)

	var text_scroll := ScrollContainer.new()
	text_scroll.custom_minimum_size = Vector2(0, 94)
	text_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	text_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	text_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vbar := text_scroll.get_v_scroll_bar()
	if vbar != null:
		vbar.custom_minimum_size.x = 5
		var grab := PanelTheme.flat_box()
		grab.bg_color = Color(0.55, 0.62, 0.72, 0.45)
		grab.corner_radius_top_left = 3
		grab.corner_radius_top_right = 3
		grab.corner_radius_bottom_left = 3
		grab.corner_radius_bottom_right = 3
		var track := PanelTheme.flat_box()
		track.bg_color = Color(0.0, 0.0, 0.0, 0.15)
		track.content_margin_left = 2
		track.content_margin_right = 2
		vbar.add_theme_stylebox_override("grabber", grab)
		vbar.add_theme_stylebox_override("grabber_highlight", grab)
		vbar.add_theme_stylebox_override("grabber_pressed", grab)
		vbar.add_theme_stylebox_override("scroll", track)

	var text_vb := VBoxContainer.new()
	text_vb.add_theme_constant_override("separation", 3)
	text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tag := PanelTheme.as_sans(Label.new(), PanelTheme.SIZE_SMALL, true) as Label
	tag.text = String(sc.get("tagline", ""))
	tag.add_theme_color_override("font_color",
		PanelTheme.HC_FG if PanelTheme.high_contrast() else PanelTheme.TITLE_FG)
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vb.add_child(tag)
	var body_blurb := _card_caption(String(sc.get("body", "")))
	body_blurb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vb.add_child(body_blurb)
	if bool(meta.get("maint_warning", false)):
		var warning := _card_caption("Higher maintenance · best after your first tank")
		warning.add_theme_color_override("font_color", Ol.tier_color(2))
		warning.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vb.add_child(warning)
	text_scroll.add_child(text_vb)
	copy_box.add_child(text_scroll)
	vb.add_child(copy_box)

	var details := VBoxContainer.new()
	details.name = "TemplateDetails"
	details.visible = false
	details.add_theme_constant_override("separation", 6)
	vb.add_child(details)
	for text in [String(meta.get("tier_why", "")),
		(tr("Decor · %s") % decor) if not decor.is_empty() else "",
		"" if wildcard else Ol.scenario_whats_in_tank(sc.get("config", {}))]:
		if text.strip_edges().is_empty():
			continue
		details.add_child(_card_caption(text))
	var eq_lbl := _card_caption("")
	PanelTheme.as_sans(eq_lbl, PanelTheme.SIZE_SMALL, true)
	eq_lbl.tooltip_text = Ol.equilibrium_tooltip()
	details.add_child(eq_lbl)

	# Compact footer: single-line dimensions left, small icon info + compact Use pill right.
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 5)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	var size_lbl := _card_caption("")
	size_lbl.max_lines_visible = 2
	size_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	size_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(size_lbl)
	_size_rows.append([size_lbl, eq_lbl, sc, stock_lbl])
	_refresh_size_row(size_lbl, eq_lbl, sc, stock_lbl)

	var more := PanelTheme.make_ghost_button("ⓘ")
	more.tooltip_text = tr("Show tank details & equilibrium notes")
	more.custom_minimum_size = Vector2(34, 34)
	more.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_BODY))
	more.toggle_mode = true
	more.toggled.connect(func(on: bool):
		details.visible = on
		stock_lbl.max_lines_visible = -1 if on else 2
		_refresh_roster_text(stock_lbl)
		more.text = "✕" if on else "ⓘ")
	actions.add_child(more)

	var pick := PanelTheme.make_primary_button("▶ Use")
	pick.tooltip_text = tr("Use template")
	pick.custom_minimum_size = Vector2(68, 34)
	pick.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_BODY))
	pick.pressed.connect(func(): _pick(sc))
	actions.add_child(pick)
	vb.add_child(actions)
	vb.move_child(details, vb.get_child_count() - 1)
	return card


func _template_layout_metrics() -> Dictionary:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var pad: Vector4 = SafeArea.insets(get_viewport())
	var available := Vector2(vp.x - pad.x - pad.z, vp.y - pad.y - pad.w)
	var height: float = maxf(420.0, available.y - 24.0)
	var target := Vector2(minf(1680.0, available.x - 24.0), height)
	var inner_w: float = maxf(1.0, target.x - 32.0)
	var columns: int = clampi(int(floor(inner_w / PanelTheme.SHELF_CARD_MAX_W)), 1, 4)
	return {"target": target, "columns": columns}


func _apply_template_panel_size(target: Vector2) -> void:
	if _panel == null:
		return
	_panel.custom_minimum_size = target
	_panel.size = target


func _layout_templates() -> void:
	if _panel == null:
		return
	var metrics: Dictionary = _template_layout_metrics()
	# Give filters the full row on narrow screens. Sharing the row with
	# search can turn the filters into a tall column beside the field.
	var target: Vector2 = metrics["target"]
	_controls_row.vertical = target.x < 860.0
	_apply_template_panel_size(target)
	if _template_grid != null:
		_template_grid.columns = int(metrics["columns"])


# Compute a rough "this tank wants to settle around N residents" line from the
# scenario's stocking preset, so each card advertises its balanced end-state.
func _equilibrium_hint(preset_key: String, stock_scale: float = 1.0) -> String:
	if preset_key == "":
		return ""
	var cfg := AppServices.tank_config()
	if cfg == null:
		return ""
	var preset: Dictionary = cfg.TANK_PRESETS.get(preset_key, {})
	var stocking: Dictionary = preset.get("stocking", {})
	var fish_n: int = 0
	var shrimp_n: int = 0
	for k in stocking.keys():
		if String(k) == "shrimp":
			shrimp_n = TankSizing.scale_count(int(stocking[k]), stock_scale)
		else:
			fish_n += TankSizing.scale_count(int(stocking[k]), stock_scale)
	var parts: Array = []
	if fish_n > 0:
		parts.append("~%d fish" % fish_n)
	if shrimp_n > 0:
		parts.append("~%d shrimp" % shrimp_n)
	if parts.is_empty():
		return "Fishless — the detritus loop is the show"
	return "Settles around " + ", ".join(parts) + " once balanced"


func _build_size_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.text = tr("Tank size")
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	label.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_SMALL))
	row.add_child(label)
	var group := ButtonGroup.new()
	for step in TankSizing.SIZE_STEPS:
		var b := PanelTheme.make_secondary_button(String(step["label"]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 26)
		b.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_SMALL))
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_ALL
		b.tooltip_text = tr(String(step["hint"]))
		var step_scale: float = float(step["scale"])
		b.button_pressed = is_equal_approx(step_scale, _size_scale)
		b.pressed.connect(func() -> void: _set_size_scale(step_scale))
		row.add_child(b)
	return row


func _set_size_scale(s: float) -> void:
	_size_scale = s
	for r in _size_rows:
		_refresh_size_row(r[0], r[1], r[2], r[3])


func _refresh_size_row(size_lbl: Label, eq_lbl: Label, sc: Dictionary, stock_lbl: Label) -> void:
	var config: Dictionary = sc.get("config", {})
	if bool(sc.get("is_wildcard", false)):
		stock_lbl.tooltip_text = tr(_stock_badge_text(sc))
		_refresh_roster_text(stock_lbl)
		size_lbl.text = tr("Random (%s)") % tr(_size_step_label())
		return
	var shape: String = String(config.get("tank_shape", "box"))
	var d: Vector3 = TankSizing.scaled_dims(float(config.get("tank_half_w", 8.0)),
		float(config.get("tank_half_d", 4.0)), float(config.get("tank_height", 7.0)), _size_scale)
	size_lbl.text = TankSizing.size_caption(shape, d.x, d.y, d.z,
		float(config.get("water_surface_fraction", 0.93)))
	var ref: Vector3 = config.get("stocking_ref_dims", Vector3.ZERO)
	var k: float = TankSizing.stocking_scale_for(shape, d, ref)
	stock_lbl.tooltip_text = _stock_badge_text(sc, k)
	_refresh_roster_text(stock_lbl)
	stock_lbl.visible = not stock_lbl.text.is_empty()
	stock_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	eq_lbl.text = "⚖ " + _equilibrium_hint(String(config.get("tank_preset", "")), k)


func _refresh_roster_text(stock_lbl: Label) -> void:
	var groups := stock_lbl.tooltip_text.split(" · ")
	if stock_lbl.max_lines_visible > 0 and groups.size() > 3:
		stock_lbl.text = tr("%s · +%d more") % [" · ".join(groups.slice(0, 3)), groups.size() - 3]
	else:
		stock_lbl.text = stock_lbl.tooltip_text


func _size_step_label() -> String:
	for step in TankSizing.SIZE_STEPS:
		if is_equal_approx(float(step["scale"]), _size_scale):
			return String(step["label"])
	return "Standard"


# Every exit path stamps the chosen size step; apply_scenario applies it.
func _emit_chosen(sc: Dictionary) -> void:
	sc["size_scale"] = _size_scale
	scenario_chosen.emit(sc)


func _pick(sc: Dictionary) -> void:
	# Wildcard branch — either roll random or pop a prompt for AI.
	if bool(sc.get("is_wildcard", false)):
		_pick_wildcard(sc)
		return
	# Emit a duplicate so the caller can't accidentally mutate the
	# global SCENARIOS constant.
	_emit_chosen(sc.duplicate(true))
	queue_free()


# Wildcard click handler. If AIDirector is enabled + connected, pop a
# small prompt input dialog and ask Ollama to design a tank around the
# user's description. Otherwise (or if AI fails) generate a random valid
# combination via random_wildcard_config().
func _pick_wildcard(sc: Dictionary) -> void:
	var ai: Node = AppServices.ai_director()
	var ai_ready: bool = ai != null and bool(ai.enabled) \
		and int(ai.conn_state) == int(ai.ConnState.OK)
	if not ai_ready:
		var rolled_cfg: Dictionary = random_wildcard_config()
		_show_wildcard_preview(sc, rolled_cfg)
		return
	# AI path — pop a tiny input dialog over the picker. The user types
	# a description, we ask Ollama to translate it into a config dict,
	# then emit. Falls back to random on any failure.
	_open_ai_prompt(sc, ai)


# Build a small text-input modal layered above the picker. On submit we
# call AIDirector to translate the prompt into a config dict; on cancel
# we drop back to the picker.
func _open_ai_prompt(sc: Dictionary, ai: Node) -> void:
	var root := PanelTheme.make_modal_root(self, PanelTheme.Z_MENU_MODAL)
	var overlay: Control = root["overlay"]
	var center: CenterContainer = root["center"]

	var panel := PanelContainer.new()
	PanelTheme.apply_modal_chrome(panel)
	PanelTheme.layout_modal_panel(panel, get_viewport().get_visible_rect().size, 480.0, 260.0, 0.9, 0.6)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	vb.add_child(PanelTheme.make_title("✨ Describe your dream tank"))
	var subtitle := PanelTheme.make_subtitle(
		"Ollama (%s) will design a tank around your description." % String(ai.model))
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(subtitle)
	vb.add_child(PanelTheme.make_rule())
	var hint := PanelTheme.make_description()
	hint.text = tr("Examples: 'red plant showcase', 'zen carpet only', 'chaotic alien biosphere', 'shrimp paradise'.")
	vb.add_child(hint)

	var input := LineEdit.new()
	input.placeholder_text = "your tank vibe…"
	input.custom_minimum_size = Vector2(0, 36)
	vb.add_child(input)
	var status := Label.new()
	status.add_theme_font_size_override("font_size", PanelTheme.SIZE_CAPTION)
	status.add_theme_color_override("font_color", PanelTheme.SECTION_FG)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(status)

	vb.add_child(PanelTheme.make_spacer(2))
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", 8)
	vb.add_child(btns)
	var cancel_btn := PanelTheme.make_secondary_button("Cancel")
	btns.add_child(cancel_btn)
	var roll_btn := PanelTheme.make_secondary_button("Skip AI — roll random")
	btns.add_child(roll_btn)
	var go_btn := PanelTheme.make_primary_button("Design tank")
	btns.add_child(go_btn)

	# Cancel just removes the prompt overlay; user can pick another card.
	cancel_btn.pressed.connect(func():
		overlay.queue_free())
	# Skip AI → random path (same as the no-AI branch in _pick_wildcard).
	roll_btn.pressed.connect(func():
		var rolled: Dictionary = sc.duplicate(true)
		rolled["config"] = random_wildcard_config()
		rolled["name"] = "✨ Surprise tank"
		_emit_chosen(rolled)
		queue_free())
	# Design via AI: send the prompt to AIDirector.design_tank.
	go_btn.pressed.connect(func():
		var prompt: String = input.text.strip_edges()
		if prompt == "":
			status.text = tr("Type a few words first, or hit 'Skip AI'.")
			return
		status.add_theme_color_override("font_color", PanelTheme.SECTION_FG)
		status.text = tr("Asking %s to design your tank…") % String(ai.model)
		go_btn.disabled = true
		_request_ai_design(sc, ai, prompt, status, go_btn))


# Fire the AI design request. AIDirector.design_tank emits a one-shot
# `tank_designed(config)` signal back when the LLM response lands; we
# subscribe with CONNECT_ONE_SHOT so the picker doesn't accumulate
# listeners across retries.
func _request_ai_design(sc: Dictionary, ai: Node, prompt: String,
		status: Label, go_btn: Button) -> void:
	if not ai.has_method("design_tank"):
		# Fallback: roll random if the director doesn't have the helper.
		status.text = tr("AI design helper missing — rolling random instead.")
		var rolled: Dictionary = sc.duplicate(true)
		rolled["config"] = random_wildcard_config()
		_emit_chosen(rolled)
		queue_free()
		return
	if not ai.is_connected("tank_designed", _on_ai_tank_designed):
		ai.tank_designed.connect(_on_ai_tank_designed.bind(sc, status, go_btn), CONNECT_ONE_SHOT)
	ai.design_tank(prompt)


# AIDirector emits tank_designed when the LLM returns a config. Apply
# defaults for any missing fields (the LLM may omit some) before emitting.
func _on_ai_tank_designed(config: Dictionary, sc: Dictionary, status: Label, go_btn: Button) -> void:
	if config.is_empty():
		status.add_theme_color_override("font_color", Color8(230, 165, 120))
		status.text = tr("AI returned an empty design — rolling random instead.")
		if go_btn != null:
			go_btn.disabled = false
		var rolled: Dictionary = sc.duplicate(true)
		rolled["config"] = random_wildcard_config()
		_emit_chosen(rolled)
		queue_free()
		return
	var rolled2: Dictionary = sc.duplicate(true)
	# Merge AI-supplied fields over the wildcard defaults so any missing
	# keys (LLM partial output) get a safe baseline.
	var merged: Dictionary = rolled2.get("config", {}).duplicate(true)
	for k in config.keys():
		merged[k] = config[k]
	rolled2["config"] = merged
	rolled2["name"] = "✨ AI-designed tank"
	_emit_chosen(rolled2)
	queue_free()


func _show_wildcard_preview(sc: Dictionary, rolled_cfg: Dictionary) -> void:
	var cfg_holder: Array = [rolled_cfg.duplicate(true)]
	var root := PanelTheme.make_modal_root(self, PanelTheme.Z_MENU_MODAL,
			Callable(), PackedStringArray(["Open this tank"]))
	var center: CenterContainer = root["center"]

	var panel := PanelContainer.new()
	PanelTheme.apply_modal_chrome(panel)
	PanelTheme.layout_modal_panel(panel, get_viewport().get_visible_rect().size, 420.0, 240.0, 0.86, 0.5)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	vb.add_child(PanelTheme.make_title("Surprise roll"))
	vb.add_child(PanelTheme.make_rule())
	var summary := PanelTheme.as_sans(Label.new(), PanelTheme.SIZE_BODY) as Label
	summary.text = Ol.wildcard_summary(cfg_holder[0])
	summary.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(summary)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var reroll := PanelTheme.make_secondary_button("Re-roll")
	row.add_child(reroll)
	var accept := PanelTheme.make_primary_button("Open this tank")
	row.add_child(accept)
	reroll.pressed.connect(func():
		cfg_holder[0] = random_wildcard_config()
		summary.text = Ol.wildcard_summary(cfg_holder[0]))
	accept.pressed.connect(func():
		var rolled: Dictionary = sc.duplicate(true)
		rolled["config"] = cfg_holder[0].duplicate(true)
		rolled["name"] = "✨ Surprise tank"
		rolled["body"] = "Randomly generated. " + String(rolled["body"])
		_emit_chosen(rolled)
		queue_free())


func _cancel() -> void:
	canceled.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel") \
			or (event is InputEventJoypadButton \
				and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B):
		_cancel()
		get_viewport().set_input_as_handled()
		return
	# Cross / ui_accept: activate focused Open / Close / More when tank_menu's
	# handler doesn't see us as the focus owner yet.
	var accept: bool = event.is_action_pressed("ui_accept") \
			or event.is_action_pressed("feed")
	if not accept and event is InputEventJoypadButton:
		accept = (event as InputEventJoypadButton).button_index == JOY_BUTTON_A
	if not accept:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is BaseButton and is_ancestor_of(focus):
		(focus as BaseButton).pressed.emit()
		get_viewport().set_input_as_handled()


# Apply a chosen scenario's config dict to the TankConfig autoload. Idempotent
# field-by-field assignment — any keys not in the scenario are left alone.
static func apply_scenario(scenario: Dictionary, cfg: Node) -> void:
	if cfg == null:
		return
	cfg.set("scenario_template_id", String(scenario.get("id", "")))
	var config: Dictionary = scenario.get("config", {})
	var lighting_slug: String = ""
	if config.has("vessel_preset") and cfg.has_method("apply_vessel_preset"):
		cfg.apply_vessel_preset(String(config["vessel_preset"]))
	for key in config.keys():
		if key == "vessel_preset":
			continue
		if key == "lighting_preset":
			lighting_slug = String(config[key])
			continue
		if key == "film_stock" and cfg.has_method("apply_film_stock"):
			cfg.apply_film_stock(String(config[key]))
			continue
		cfg.set(String(key), config[key])
	# Picker size step (Compact..Grand) multiplies the template's own size.
	# stocking_ref_dims stays at the authored size, so stocking and plant
	# fill follow the glass.
	var size_scale: float = float(scenario.get("size_scale", 1.0))
	if not is_equal_approx(size_scale, 1.0) and config.has("tank_half_w"):
		var d: Vector3 = TankSizing.scaled_dims(float(cfg.get("tank_half_w")),
			float(cfg.get("tank_half_d")), float(cfg.get("tank_height")), size_scale)
		cfg.set("tank_half_w", d.x)
		cfg.set("tank_half_d", d.y)
		cfg.set("tank_height", d.z)
	if lighting_slug != "" and cfg.has_method("apply_lighting_preset"):
		cfg.apply_lighting_preset(lighting_slug)
	# Per-scenario lighting colours that must survive the preset: the preset
	# resets every rig key, so anything set in "config" that it also touches
	# would be silently overwritten. Kept out of "config" on purpose - some
	# keys (light_tint_rgb) are rig keys owned by the lighting system.
	var overrides: Dictionary = scenario.get("lighting_overrides", {})
	for key in overrides.keys():
		if String(key) in cfg:
			cfg.set(String(key), overrides[key])
	if config.has("cycle_start_mode"):
		cfg.start_matured = (String(cfg.cycle_start_mode) == "established")
	else:
		cfg.cycle_start_mode = "established"
		cfg.start_matured = true
