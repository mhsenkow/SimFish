# walstad loom 3D voxel world.
#
# Builds the static environment (substrate, hardscape, water volume, glass)
# and the initial population (plants, fish, snails). Then hands off to a
# SimDriver child for ongoing generative behavior.
#
# Subsystems extracted to WorldWaterVisuals + WorldFloaterManager helpers.

extends Node3D
class_name World

const RealSpeciesLibrary = preload("res://scripts/real_species_library.gd")
const TankSizing := preload("res://scripts/tank_sizing.gd")
# Preloaded rather than reached by class_name: a class added since the last
# editor import is not yet in the global class cache, so a CLI run (the capture
# harness, a headless smoke) fails to parse this file entirely. Cheap insurance
# for any newly-added class.
# Named *Script so they do not shadow the global class names once the editor
# has registered them — the preload is for CLI runs before that import, not a
# replacement for the class.
const ScapeCompositionScript = preload("res://scripts/scape_composition.gd")
const CareFeedbackScript = preload("res://scripts/care_feedback.gd")
const MicrofaunaSwarm = preload("res://scripts/microfauna_swarm.gd")
const TankFlowFieldScript = preload("res://scripts/tank_flow_field.gd")
const SurfaceFieldScript = preload("res://scripts/surface_field.gd")
const HardscapeOccludersScript = preload("res://scripts/hardscape_occluders.gd")
const PlantEcologyAdapterScript = preload("res://scripts/plant_ecology_adapter.gd")
const SeedMoteDynamics = preload("res://scripts/seed_mote_dynamics.gd")
const SeedPlantScripts = preload("res://scripts/plant_seed_scripts.gd")
const SeedPlantBase = preload("res://scripts/plant.gd")
const _ObjectMeshes = preload("res://scripts/aquascape_object_meshes.gd")
const _ObjectLib = preload("res://scripts/aquascape_object_library.gd")
const EpiphyteAttachment = preload("res://scripts/epiphyte_attachment.gd")

# How much tannin has leached into the water (0..1). Driftwood releases it
# slowly; visible as a brown tint in the water material.
var tannins: float = 0.0
var _water_mesh: MeshInstance3D = null
var _water_material_ref: ShaderMaterial = null
var _visuals: AquariumVisuals = null
var _glass_material_ref: ShaderMaterial = null
var _caustics_mat: ShaderMaterial = null
var _loading_from_save: bool = false
var _mulm_voxels: Array = []
var _film_voxels: Array = []
var _film_root: Node3D = null
var _film_maintain_t: float = 0.0
var _understory_t: float = 48.0
var algae_root: Node3D = null
var clams_root: Node3D = null
# Driftwood voxels captured in _build_hardscape so the biofilm tick can
# tint a growing fraction over time. Real driftwood develops a fuzzy
# white biofilm in the first 1-2 weeks of a new tank, then settles back
# as bacteria balance out and shrimp / otos graze it.
var _driftwood_voxels: Array[MeshInstance3D] = []
var _last_contact_ao_points: Array = []
var _last_hardscape_footprint_pos: Array = []
var _last_hardscape_footprint_dir_len: Array = []
const _HARDSCAPE_FOOTPRINT_SLOTS: int = 16
const _OPAQUE_BLOB_SHADOW_SLOTS: int = 32
# Which side of the tank the focal mass leans to, -1 or +1. Drawn once from
# the seeded RNG so a tank is asymmetric the same way every time it is built
# (VISUAL_DIRECTIONS #17). 0 = not yet drawn.
var _focal_side_cache: int = 0
# How far the hardscape slides toward the focal power-point, as a fraction of
# the power-point's own offset.
#
# OFF, DELIBERATELY. The machinery below works and the composition metric liked
# it — measured focal offset went 0.062 (no bias) -> 0.085 (plant bias only)
# -> 0.103 (shift 0.6). Then `smoke_scenario_layouts` failed, and it was right
# to: sliding the wood does not just move the wood. Plants are placed against
# `_is_hardscape_occupied`, so a displaced tangle REJECTS the plantings the
# layouts are contracted to produce — `apex_tank` lost its corner refuge
# (1 corner plant of 22) and `polyp_lab`'s carpet drifted past its radius.
# Confirmed by bisection: with this at 0.0 and the plant bias untouched, the
# layout smoke passes.
#
# The lesson is that hardscape and planting are coupled through occupancy, so
# moving one without re-authoring the other trades a composition metric for a
# layout guarantee. Getting past ~0.12 needs the layouts to compose AROUND a
# focal mass — a background stand set back in Z beside the wood — which is a
# layout change, not a constant. Left here, wired and documented, so that work
# has somewhere to start.
#
# (Item counts also vary 91-104 between runs of the same seed, because the
# layout spawn interleaves `await get_tree().process_frame`. Differences under
# ~0.03 in the measured offset are noise.)
const HARDSCAPE_FOCAL_SHIFT: float = 0.0
# Substrate ripple-sculpting state. Phase walks forward in sim-time so the
# sand bed's ripple pattern evolves over sim-minutes. Strength + direction
# are static per session; aeration angle drives the direction so flow
# direction is visible in the substrate texture.
var _substrate_ripple_phase: float = 0.0
var _substrate_ripple_strength: float = 0.18
var _substrate_ripple_dir: Vector2 = Vector2(1.0, 0.35)
# Rock voxels — captured so epiphytes (java fern, anubias) can attach to
# rock surfaces, not just driftwood. We pick from upper-surface voxels at
# spawn time so the plant sits visibly on top of a stone.
var _rock_voxels: Array[MeshInstance3D] = []
const HairMoundScript = preload("res://scripts/hair_mound.gd")
var _hair_mounds: Node3D = null
var _hardscape_occupancy: Dictionary = {}
var _hardscape_occluder_stats: Dictionary = {}
const HARDSCAPE_CELL_SIZE: float = 0.55
const VOXEL_SIZE: float = 0.32
# Glass mineral spots — tiny pale voxels that accumulate at the waterline
# over time, mimicking the calcium / hard-water spots that real tanks
# develop after a few weeks. Caps at MINERAL_SPOT_CAP so the glass
# doesn't get fully encrusted.
var _mineral_spots: Array[MeshInstance3D] = []
var _mineral_progress_t: float = 0.0
const MINERAL_SPOT_CAP: int = 35
var _heater_world_pos: Vector3 = Vector3.ZERO
var _heater_glow: OmniLight3D = null
var _heater_led: MeshInstance3D = null
var _filter_standby_led: MeshInstance3D = null
var _filter_outflow_foam: Node3D = null
var _strip_standby_led: MeshInstance3D = null
var _room_wall_strip_led: MeshInstance3D = null
var _thermo_fluid: MeshInstance3D = null
var _feeding_ring_center: Vector3 = Vector3.ZERO
# Biofilm progress 0..1. Climbs slowly over the first few real-time
# minutes, peaks around 0.65, then decays back toward a balanced level
# as the "biofilm gets grazed" — the visible bloom-and-settle that all
# new tanks show. Saved/loaded via TankConfig if we ever want to
# persist it across sessions; for now it's per-session.
var biofilm_progress: float = 0.0
# REAL_TANK_FIDELITY_200 — glass dust, graze tracks, turbidity spikes, cap toasts.
var fidelity: TankFidelityRuntime = TankFidelityRuntime.new()
var _tank_phi_coherence: float = 0.5


func set_tank_phi_coherence(v: float) -> void:
	_tank_phi_coherence = clampf(v, 0.0, 1.0)


var _biofilm_apply_t: float = 0.0
# Microfauna swarm + detrital worm carpet. Both are pure-visual entity
# populations maintained by _process below — they're not part of the
# brain tick loop because nothing makes decisions about them, they just
# drift and squirm. Adds tank-feel at small scale (real Walstad tanks
# always have a teeming film of copepods + worms).
var microfauna_root: MicrofaunaSwarm = null
var tubifex_root: Node3D = null
var _tubifex_check_t: float = 0.0
var mycelium_root: Node3D = null
var _mycelium_check_t: float = 0.0
var biofilm_root: Node3D = null
var _biofilm_check_t: float = 0.0
var motion_debug: MotionDebugOverlay = null
var wriggle_root: Node3D = null
# Worms spawn proportional to mulm carpet density — no fixed ceiling.
const WRIGGLE_PER_MULM_FRAC: float = 0.55
# Maintenance cadence — refilling every frame is fine cost-wise but the
# RNG variance reads better when we batch into 0.8 s slices.
var _wriggle_refill_t: float = 0.0
var _tiny_life_scalar_cache: Dictionary = {"micro": 1.0, "wriggle": 1.0}
var _tiny_life_scalar_ttl: float = 0.0
const LIFE_BOUNDS_INTERVAL: float = 0.22
var _world_cadence_booted: bool = false

# Coarse environment field — light penetration + warmth sampled on a 1 m grid
# and refreshed ~4 Hz so hundreds of plant ticks don't each query floaters.
const ENV_FIELD_CELL: float = 1.0
const ENV_FIELD_REBUILD_S: float = 0.25
var _env_field_t: float = 0.0
var _env_light: Dictionary = {}
var _env_warmth: Dictionary = {}
var _env_field_ready: bool = false
# Coarse tank velocity grid — aeration seed + creature wakes (#37).
var _flow_field: TankFlowField = null
var _surface_field: SurfaceField = null
var _surface_field_time_s: float = 0.0
var _surface_tex_bound: ImageTexture = null
var _surface_step_skip: int = 0
var _flow_tex_bound: ImageTexture3D = null
var _flow_tick_accum: float = 0.0
const FLOW_TICK_INTERVAL: float = 0.10
var _filter_jet_pos: Vector3 = Vector3.ZERO
var _filter_flow_origin: Vector3 = Vector3.ZERO
# What drives the water (REAL_TANK top-10 #4), recorded by the aerator
# builders: {"kind": "disk"|"stick"|"filter", ...positions}. Empty = none.
var _flow_equipment: Dictionary = {}
# Snail founders past the original few use their own generator (see
# _build_snails) so colony size cannot move later placements.
var _snail_rng := RandomNumberGenerator.new()
var _snail_legacy_founders: int = 6
# Upward-facing ledges on the live rock, highest first, that the coral
# spawner settles corals onto (_build_live_rock / _coral_base).
var _live_rock_perches: Array[Vector3] = []
const REEF_WATER_CLARITY: float = 0.72
var _flow_refresh_t: float = 0.0
var _flow_tex_serial: int = -1
# Seconds between obstacle / plant-bed refreshes of the water current.
const FLOW_SCENE_REFRESH_S: float = 4.0
var _flow_lane_mote_t: float = 0.0
var _flow_lane_motes: Array = []
const FLOW_LANE_MOTE_CAP: int = 22

# Naturalism #441 — named strains / drift bookkeeping for the plant meadow.
var plant_lineages: PlantLineageRegistry = PlantLineageRegistry.new()

# Shared pearling emitter pool (replaces per-plant GPUParticles3D nodes).
var _pearling_pool: Array[GPUParticles3D] = []
var _cut_streams: Array[GPUParticles3D] = []
var _pearling_pool_root: Node3D = null
const PEARLING_POOL_SIZE: int = 22

# Tank dimensions read from TankConfig at _ready so the user can resize.
# Treated as plain vars (was const) so settings can change them.
var TANK_HALF_W: float = 8.0
var TANK_HALF_D: float = 4.0
var TANK_HEIGHT: float = 7.0
var WATER_HEIGHT: float = 6.5
# Floaters sit ON the meniscus, not inside the water volume mesh — otherwise
# depth_draw_opaque water eats their pixels and they flicker half-visible.
const FLOATER_SURFACE_ABOVE: float = 0.045
var SUBSTRATE_DEPTH: float = 1.6
# Substrate color ramp (overridden by TankConfig substrate profile).
var ACTIVE_SOIL_RAMP: Array = []
# Active substrate profile resolved at _ready (honors preset.substrate
# overrides like the reef preset's ocean_sand). Used to decide between
# plant vs coral spawn paths via the is_saltwater flag.
var _active_substrate_profile: Dictionary = {}
# Fading bottom-dweller tracks. xy = world xz packed as Vector4(x, z, radius, life).
var _sand_tracks: Array[Vector4] = []


func floater_surface_y() -> float:
	return WATER_HEIGHT + FLOATER_SURFACE_ABOVE

# Coral recruitment timer (saltwater only). Ticks down in _process; when
# zero, spawns a tiny new coral somewhere on the substrate via larval-
# drift analogy. Reset to a random value in CORAL_RECRUIT_MIN..MAX.
var _coral_recruit_timer: float = 30.0   # first recruit after ~30s
const CORAL_RECRUIT_MIN: float = 22.0
const CORAL_RECRUIT_MAX: float = 42.0
# Tank shape: "box" / "cube" / "hex" / "triangle" / "cylinder" / "sphere". Read from TankConfig.
var TANK_SHAPE: String = "box"
var _footprint_cache: TankFootprint = null

# ---- Palette (chosen so the quantize shader has good targets) ----
const C_WATER_DEEP    := Color(0.02, 0.07, 0.12)
const C_WATER_SHALLOW := Color(0.48, 0.70, 0.74)
const C_GLASS         := Color(0.93, 0.97, 0.98)
const C_SOIL_RAMP := [
	Color8(26, 18, 12),
	Color8(44, 31, 21),
	Color8(67, 47, 31),
	Color8(93, 65, 40),
	Color8(120, 85, 56),
	Color8(149, 113, 78),
]
const C_GRAVEL := Color8(85, 85, 96)
const C_DRIFTWOOD_DARK := Color8(44, 31, 21)
const C_DRIFTWOOD_LIGHT := Color8(93, 65, 40)
const C_SNAIL_SHELL := Color8(165, 55, 210)
const C_SNAIL_BODY := Color8(55, 38, 28)
const C_STONE_DARK := Color8(42, 42, 48)
const C_STONE_LIGHT := Color8(85, 85, 96)
# Each kind is a colour ramp, a vein rule, and a shape bias.
const _StoneKindLib = preload("res://scripts/stone_kinds.gd")
const STONE_KINDS := _StoneKindLib.KINDS
const _WoodKindLib = preload("res://scripts/wood_kinds.gd")
const WOOD_KINDS := _WoodKindLib.KINDS
const _HardscapeAge = preload("res://scripts/hardscape_age.gd")

var _rng := RandomNumberGenerator.new()
var _stone_kind: String = "grey_ridge"
var _wood_kind: String = "red_brown"
var _patina_preview_days: float = -1.0
var _scrub_sparkle: float = 0.0
var _scrub_hold: float = 0.0
var _stone_strata: Vector3 = Vector3.ZERO
var sim: SimDriver = null
var substrate_grid: SubstrateGrid = null
var terrain_grid: TerrainVoxelGrid = null
var _substrate_container: Node3D = null
var fauna_root: Node3D = null
var plants_root: Node3D = null
var waste_root: Node3D = null
# True once _ready() has run to completion (stocking, cycle start, mature
# cold start). _ready() awaits frames while it builds, so "node ready" and
# "plants exist" both fire long before the founding fish are in the water.
# Harnesses that step the sim headlessly must wait on this instead.
var build_complete: bool = false
# Named stage of staged construction (HOLISTIC #004). Captures poll this so a
# timeout can name the unfinished stage instead of guessing frame waits.
# Values: init → structure → stocking → fixtures → complete.
var build_stage: String = "init"


func _set_build_stage(stage: String) -> void:
	build_stage = stage
	print_verbose("[walstad_loom] build_stage=", stage)


func _ready() -> void:
	_set_build_stage("init")
	# Pull tank dimensions + substrate profile from the autoload config.
	# Settings panel writes here and reloads the scene to apply.
	var cfg := AppServices.tank_config()
	_cfg_node = cfg
	MotionEvents.subscribe(&"gulp", _on_surface_gulp)
	# Active substrate profile - normally driven by cfg.substrate_type, but
	# certain presets (e.g. "reef") declare a substrate override that wins
	# without writing back to the saved config. We resolve once here and
	# reuse below + later in _ready.
	_active_substrate_profile = {}
	if cfg != null:
		TANK_HALF_W = float(cfg.tank_half_w)
		TANK_HALF_D = float(cfg.tank_half_d)
		TANK_HEIGHT = float(cfg.tank_height)
		# Cube shape: enforce equal W=D (use the smaller of the two so it fits).
		TANK_SHAPE = String(cfg.tank_shape)
		_footprint_cache = null
		if TANK_SHAPE == "cube":
			var m: float = minf(TANK_HALF_W, TANK_HALF_D)
			TANK_HALF_W = m
			TANK_HALF_D = m
		elif TANK_SHAPE == "cylinder" or TANK_SHAPE == "sphere":
			var rad: float = minf(TANK_HALF_W, TANK_HALF_D)
			TANK_HALF_W = rad
			TANK_HALF_D = rad
		WATER_HEIGHT = TANK_HEIGHT * float(cfg.water_surface_fraction)
		SUBSTRATE_DEPTH = TANK_HEIGHT * float(cfg.substrate_depth_fraction)
		_active_substrate_profile = cfg.current_substrate_profile()
		# Preset-driven substrate override (reef preset → ocean_sand).
		var preset_for_substrate: Dictionary = cfg.current_tank_preset()
		var preset_substrate: String = String(preset_for_substrate.get("substrate", ""))
		if preset_substrate != "":
			var override_profile: Dictionary = TankConfig.SUBSTRATE_PROFILES.get(
				preset_substrate, {})
			if not override_profile.is_empty():
				_active_substrate_profile = override_profile
		ACTIVE_SOIL_RAMP = _active_substrate_profile.get("colors", C_SOIL_RAMP)
	else:
		ACTIVE_SOIL_RAMP = C_SOIL_RAMP

	# Seed comes from env var WALSTAD_LOOM_SEED if set, otherwise default. Lets
	# users replay a specific tank by exporting the env var before launch.
	var seed_env: String = OS.get_environment("WALSTAD_LOOM_SEED")
	var seed_value: int = 0xCAFEF155
	if seed_env != "":
		seed_value = seed_env.hash() if not seed_env.is_valid_int() else int(seed_env)
	_rng.seed = seed_value
	# Sim driver first so other builders can register into it.
	sim = SimDriver.new()
	sim.name = "SimDriver"
	sim.tank_seed = seed_value
	sim.begin_habitat_build()
	add_child(sim)
	# Pipe AIDirector chronicle lines into the sim's story_events log so
	# they surface in the existing story dialog. Cheap connection; fires
	# at most every 18 seconds when AI chronicle is on, never otherwise.
	var ai_d: Node = AppServices.ai_director()
	if ai_d != null and ai_d.has_signal("chronicle_line") \
			and not ai_d.chronicle_line.is_connected(_on_ai_chronicle_line):
		ai_d.chronicle_line.connect(_on_ai_chronicle_line)
	substrate_grid = SubstrateGrid.new()
	substrate_grid.name = "SubstrateGrid"
	add_child(substrate_grid)
	var fp_grid := TankFootprint.from_values(TANK_SHAPE, TANK_HALF_W, TANK_HALF_D)
	fp_grid.substrate_y = SUBSTRATE_DEPTH
	fp_grid.water_y = WATER_HEIGHT
	fp_grid.tank_height = TANK_HEIGHT
	var grid_ext: Vector2 = fp_grid.bounding_half_extents(0.5)
	substrate_grid.init(grid_ext.x, grid_ext.y, 1.0)
	# Apply substrate fertility from the resolved active profile (honors
	# any preset.substrate override - see top of _ready).
	if not _active_substrate_profile.is_empty():
		substrate_grid.baseline_override = float(
			_active_substrate_profile.get("nutrient_baseline", 0.30))
		substrate_grid.reservoir_leak_override = float(
			_active_substrate_profile.get("reservoir_leak", 0.00015))
	sim.substrate = substrate_grid
	sim.substrate_top_y = SUBSTRATE_DEPTH
	sim.world_bounds = AABB(
		Vector3(-grid_ext.x + 0.3, SUBSTRATE_DEPTH + 0.2, -grid_ext.y + 0.3),
		Vector3((grid_ext.x - 0.3) * 2.0, WATER_HEIGHT - SUBSTRATE_DEPTH - 0.4,
				(grid_ext.y - 0.3) * 2.0)
	)
	sim.world = self

	plants_root = Node3D.new(); plants_root.name = "Plants"; add_child(plants_root)
	fauna_root = Node3D.new(); fauna_root.name = "Fauna"; add_child(fauna_root)
	waste_root = Node3D.new(); waste_root.name = "Waste"; add_child(waste_root)
	var waste_batch := WasteParticleBatch.new()
	waste_batch.name = "WasteBatch"
	waste_root.add_child(waste_batch)
	algae_root = Node3D.new(); algae_root.name = "Algae"; add_child(algae_root)
	clams_root = Node3D.new(); clams_root.name = "Clams"; add_child(clams_root)
	microfauna_root = MicrofaunaSwarm.new(); microfauna_root.name = "Microfauna"; add_child(microfauna_root)
	microfauna_root.sim = sim
	tubifex_root = Node3D.new(); tubifex_root.name = "Tubifex"; add_child(tubifex_root)
	mycelium_root = Node3D.new(); mycelium_root.name = "Mycelium"; add_child(mycelium_root)
	biofilm_root = Node3D.new(); biofilm_root.name = "BiofilmPatches"; add_child(biofilm_root)
	wriggle_root = Node3D.new(); wriggle_root.name = "WriggleWorms"; add_child(wriggle_root)
	motion_debug = MotionDebugOverlay.new()
	motion_debug.name = "MotionDebug"
	motion_debug.sim = sim
	add_child(motion_debug)
	sim.plants_root = plants_root
	sim.fauna_root = fauna_root
	sim.waste_root = waste_root
	sim.waste_batch = waste_batch
	sim.algae_root = algae_root
	sim.clams_root = clams_root
	_boot_world_cadence()

	# Stagger the build across frames so the GPU command buffer can drain
	# between resource batches. Doing everything synchronously hammered Metal
	# on macOS and tripped fence timeouts during the first render frame.
	# Spawn functions themselves also yield internally (see each function).
	# Initialize caustics material early so _build_substrate() can apply it
	# as next_pass on top-row MultiMesh materials during the build phase.
	if _caustics_mat == null:
		_caustics_mat = ShaderMaterial.new()
		_caustics_mat.shader = load("res://shaders/caustics.gdshader")
		_caustics_mat.set_shader_parameter("aquatic_detail", maxi(_aquatic_shader_detail, 0))
		BakedCaustics.apply_to_material(_caustics_mat)
	_set_build_stage("structure")
	_build_substrate()
	_apply_water_wave_scale_uniforms()
	# Empty / guided tanks (walkthrough): start the tank completely bare so
	# the player stocks plants, fauna, snails, and hardscape themselves.
	var cfg_empty := AppServices.tank_config()
	var start_empty: bool = cfg_empty != null and String(cfg_empty.tank_preset) == "empty"
	_build_hardscape(not start_empty)
	_build_water_volume()
	_build_glass()
	_build_tank_backdrop()
	sim.snails_root = _build_snails(not start_empty)
	_build_light_fixture()
	_setup_caustics()
	await get_tree().process_frame

	# When the active tank has a saved state.json AND that save is compatible
	# with the current tank settings (specifically substrate type — saltwater
	# saves can't restore into a freshwater tank because corals and freshwater
	# plants aren't interchangeable), skip the procedural stocking entirely.
	# SimDriver.load_state() will restock from disk right after _ready
	# completes. If the save is INCOMPATIBLE (substrate type changed between
	# sessions), we silently delete it and run the initial spawn instead —
	# the user's substrate choice wins.
	# Reset the SpeciesLibrary's per-tank discovery list. The autoload is a
	# singleton that survives scene reloads, so if the player returns from
	# menu into a different tank, last-tank's discoveries would otherwise
	# leak. The loading branch overwrites this with the saved set; the
	# fresh-spawn branch starts from zero and accumulates as founders enter.
	var lib_for_reset := AppServices.species_library()
	if lib_for_reset != null:
		lib_for_reset.clear_tank()

	var saves := AppServices.tank_saves()
	_loading_from_save = false
	# A capture run must neither read nor write the player's tank.
	# SaveManager already refuses to load or save under capture_mode, but this
	# block would still DELETE the active slot's state.json on a substrate
	# mismatch (a capture of any scenario whose substrate differs from the
	# player's tank did exactly that), and would still set _loading_from_save
	# from the player's slot, which skips the founders while the load itself
	# is blocked, so the capture renders a bare tank.
	if TankConfig.capture_mode:
		saves = null
	if saves != null:
		if saves.has_state_for_active_slot() and not saves.is_active_save_compatible():
			var cfg_for_log := AppServices.tank_config()
			var cur_sub: String = String(cfg_for_log.substrate_type) if cfg_for_log != null else "?"
			print_verbose("[walstad_loom] save substrate mismatch (saved=%s, current=%s); discarding state.json" % [
				saves.peek_saved_substrate_type(), cur_sub,
			])
			saves.clear_active_state()
		_loading_from_save = saves.has_state_for_active_slot()

	# Saltwater branch: ocean_sand substrate replaces freshwater plants
	# with a reef of corals. Floaters / lily pads / math plants don't
	# exist in saltwater either (they're freshwater forms) so we skip
	# them entirely. Shrimp are also skipped further down via the same
	# is_saltwater check.
	_set_build_stage("stocking")
	if start_empty:
		# Guided/empty tank: spawn nothing. The player builds it up via the
		# walkthrough using the creature creator + aquascape tools.
		pass
	elif not _loading_from_save:
		if _active_substrate_profile.get("is_saltwater", false):
			await _spawn_initial_corals()
			await get_tree().process_frame
		else:
			await _spawn_initial_plants()
			await get_tree().process_frame

			_spawn_floaters()
			_spawn_lily_pads()
			_spawn_math_plants()
			await get_tree().process_frame

		await _spawn_initial_fish()
		if _stocking_shrimp_count() > 0:
			if _active_substrate_profile.get("is_saltwater", false):
				await _spawn_marine_shrimp()
			else:
				await _spawn_initial_shrimp()
		_build_clams()
		_build_trumpet_snails()
		_build_bristle_worms()
		_build_sea_cucumbers()
		await get_tree().process_frame
	else:
		# Lily pads + math plants restored via SimDriver.load_state → restore_ambient.
		pass

	_set_build_stage("fixtures")
	# Builds the water current too (_init_flow_field), once the aerator that
	# drives it exists.
	_spawn_aeration_system()
	_spawn_mulm_layer()
	_spawn_leaf_litter()
	_spawn_water_ambience()
	_visuals = AquariumVisuals.new()
	_visuals.name = "AquariumVisuals"
	add_child(_visuals)
	_visuals.setup(self, sim)
	var glass_node := get_node_or_null("Glass")
	if glass_node != null and _glass_material_ref != null:
		_visuals.register_glass(glass_node, _glass_material_ref)
	# Tank heater — a small red rod tucked behind the substrate with a
	# faint warm glow. Cheap visual cue that the tank is "running."
	_build_heater()
	# Room environment: desk + wall + lamp + books that the tank "sits on."
	# Lifts the scene from "voxels in void" to "aquarium in a room." Defaults
	# to "void" (no room) so existing tanks open unchanged.
	_build_room_environment()
	# Seed the microfauna swarm to roughly the steady-state target so the
	# tank reads as "alive at small scale" from the first second instead of
	# fading in over the first 30s. _process maintains the count from here.
	if not start_empty:
		_spawn_initial_microfauna(microfauna_carrying_capacity())
	# Rebind in case anything recreated the container during stocking.
	if sim.snails_root == null or not is_instance_valid(sim.snails_root):
		sim.snails_root = _find_snails_container()
	# Snails spawn before clear_tank(); fish/shrimp register on spawn. Sync
	# once so founders of every type appear in the Life Library.
	if sim.has_method("sync_species_discoveries"):
		sim.sync_species_discoveries()
	# Hardscape container - fry hide-at-log behavior reads this.
	sim.hardscape_root = get_node_or_null("Hardscape")
	# Seed the substrate with some uneven nutrients so plants in nutrient-rich
	# spots immediately start to outpace the others - visible variance.
	_seed_nutrient_hotspots()
	# Instant-mature cold start: make a freshly-stocked tank read as established
	# (patina + lineage depth + mixed ages) instead of brand-new. Fresh spawn only.
	if not start_empty and not _loading_from_save and TankConfig.start_matured:
		_apply_mature_cold_start()
	if not start_empty and not _loading_from_save and sim != null \
			and sim.has_method("apply_cycle_start_from_config"):
		sim.apply_cycle_start_from_config()

	# Find the directional light so we can dim it on the day/night cycle.
	# The light is a sibling under SubViewport/World, accessible by name.
	var parent := get_parent()
	if parent != null:
		_directional_light = parent.get_node_or_null("DirectionalLight3D")
		_world_environment = parent.get_node_or_null("WorldEnvironment")
		# Toggle volumetric beams based on TankConfig.light_volumetric.
		var we := parent.get_node_or_null("WorldEnvironment")
		if we != null and we.environment != null and cfg != null:
			# Disable heavy built-in volumetric fog to avoid macOS fence timeouts / performance degradation.
			# The light beams are now drawn via super-performant shader meshes.
			we.environment.volumetric_fog_enabled = false

	sim.finish_habitat_build()
	build_complete = true
	_set_build_stage("complete")
	print_verbose("[walstad_loom] world built: ", get_child_count(), " top-level nodes; ",
		  sim.fish.size(), " fish, ", sim.shrimp.size(), " shrimp, ",
		  sim.plants.size(), " plants")



var _directional_light: DirectionalLight3D = null
var _world_environment: WorldEnvironment = null
# Current adaptive water-light tier.  Cached so a quality controller polling
# at render rate does not issue redundant RenderingServer material updates.
var _aquatic_shader_detail: int = -1
# Optional accent / moonlight nodes — created on first _update_accent_lights
# call so they only exist when the user enables them. Each is an OmniLight3D
# positioned mid-water; moonlight is a faint cool DirectionalLight3D that
# only contributes at deep night.
var _moonlight: DirectionalLight3D = null
var _backlight: OmniLight3D = null
var _accent1_light: OmniLight3D = null
var _accent2_light: OmniLight3D = null
const _ENV_AMBIENT_DAY: float = 0.28
const _ENV_AMBIENT_NIGHT: float = 0.04
# Hard cap — room ambient never exceeds ~mid-water value (#27).
const _ROOM_AMBIENT_CAP: float = 0.32

# Lofi room environment dynamic variables
var _room_sky_mat: ShaderMaterial = null
var _sun_patch: MeshInstance3D = null
var _room_sun_patch_wall: MeshInstance3D = null
var _room_window_dust: GPUParticles3D = null
var _room_window_state: Dictionary = {}
var _room_stars: Array[MeshInstance3D] = []
var _room_tank_spill: OmniLight3D = null
var _room_wall_bounce: OmniLight3D = null
var _room_side_light: OmniLight3D = null
var _room_desk_rim: SpotLight3D = null
var _room_window_glow: OmniLight3D = null
var _room_wall_scallop: MeshInstance3D = null
var _room_wall_scallop_mat: StandardMaterial3D = null
var _room_floor_caustic: MeshInstance3D = null
var _room_floor_caustic_mat: ShaderMaterial = null
var _room_fill_color: Color = Color(0, 0, 0)
var _caustic_bake_done: bool = false
var _surface_dimples: Array[Dictionary] = []
var _room_haze_base: Color = Color(0.20, 0.18, 0.17)
var _room_clock_hour_pivot: Node3D = null
var _room_clock_min_pivot: Node3D = null
var _room_record_disc: MeshInstance3D = null
var _room_mug_steam: GPUParticles3D = null
var _room_lamp_light: OmniLight3D = null
var _room_lamp_glow: MeshInstance3D = null
var _room_lamp_on: bool = true
var _room_plant_sway: Node3D = null
var _room_curtain_sway: Node3D = null
var _food_tin_lid: MeshInstance3D = null
var _food_tin_open: float = 0.0
var _tank_backdrop: MeshInstance3D = null
var _backdrop_mode: String = "clear"
var _ceiling_ripple: MeshInstance3D = null
var _room_record_speed: float = 0.0
var _room_lava_lamp_blobs: Array[MeshInstance3D] = []
var _room_lava_lamp_light: OmniLight3D = null
var _room_time_passed: float = 0.0

# Day/night light + caustics + god-ray shader-parameter writes are
# throttled to 10 Hz. The daylight cycle takes 360 s, so the values being
# pushed to shaders change by <1% per tenth of a second — writing them
# every render frame is pure waste and shows up under profiling as one
# of the larger per-frame costs in a populated tank.
const LIGHT_CYCLE_INTERVAL: float = 0.1
var _light_cycle_accum: float = 0.0
var _last_caustic_intensity: float = -1.0
var _last_caustic_color: Color = Color(0.55, 0.75, 0.95)
var _last_glass_shape_id: float = -1.0
var _last_glass_shape_band: float = -1.0
var _last_glass_reflection: float = -1.0
var _last_glass_sparkle: float = -1.0
var _last_glass_rim: float = -1.0
var _last_glass_water_y: float = -1.0
var _last_glass_caustic_band: float = -1.0
var _cached_lighting: Dictionary = {}
var _cached_water_column: Dictionary = {}

# Cosmetic ambient animation (stars, clock hands, vinyl disc, lava lamp, water
# tint, floater drift, math-plant / lily-pad sway) is throttled to 10 Hz. It's
# purely visual and slow enough that 10 Hz is indistinguishable from per-frame,
# but at 60+ fps the sin/cos/sqrt loops + Vector3 allocations were a measurable
# per-frame cost in a populated tank. The accumulated dt (`adt`) is passed in so
# phase-based motion advances at exactly the same rate as before.
const AMBIENT_VISUAL_INTERVAL: float = 0.1
var _ambient_accum: float = 0.0
# Reused across frames so the floater-drift cleanup never allocates a fresh Array.
var _dead_floaters_scratch: Array = []
# Cached TankConfig autoload — never moves, so the per-frame /root/TankConfig
# path lookups in _process are wasteful. Resolved once in _ready.
var _cfg_node: Node = null


# Drive the global water-column uniforms from the tank's actual water state.
# Tannins darken and swing the residue amber (blackwater); turbidity adds
# broadband attenuation and in-scatter (a milky tank, not a dark one).
func _push_water_column() -> void:
	# Resolve TankConfig properly rather than trusting _cfg_node: it is null on
	# some boot paths, and silently falling back to the constant meant the
	# player's Render-panel setting was ignored in exactly those cases.
	var cfg: Node = _cfg_node
	if cfg == null or not is_instance_valid(cfg):
		cfg = AppServices.tank_config()
	var strength: float = VoxelMat.WATER_EXTINCTION_DEFAULT
	if cfg != null and cfg.get("water_extinction") != null:
		strength = float(cfg.get("water_extinction"))
	if strength <= 0.001:
		VoxelMat.disable_water_column()
		return
	var turb: float = 0.0
	if _water_material_ref != null:
		var th: Variant = _water_material_ref.get_shader_parameter("turbidity_haze")
		if th != null:
			turb = float(th)
	var depth_gain: float = VoxelMat.WATER_DEPTH_GAIN_DEFAULT
	if cfg != null and cfg.get("depth_legibility") != null:
		depth_gain = float(cfg.get("depth_legibility"))
	# HOLISTIC #048 — blackwater contrast: tea depth without near-subject crush.
	var Aesthetics := preload("res://scripts/aesthetics_runtime.gd")
	var bw: Dictionary = Aesthetics.blackwater_contrast_bundle(
		Aesthetics.biotope_palette_key(cfg))
	if not bw.is_empty():
		strength *= float(bw.get("extinction_scale", 1.0))
		depth_gain = float(bw.get("depth_legibility", depth_gain))
	# Reef water is the clearest water in the hobby - keepers chase it with
	# skimmers and carbon - and the reef cube is the deepest view in the game
	# (16 units front to back). Full freshwater haze turned it to pale fog,
	# which the palette then rounded to neon cyan (REAL_TANK top-10 #10).
	var is_reef: bool = bool(_active_substrate_profile.get("is_saltwater", false))
	if is_reef:
		strength *= REEF_WATER_CLARITY
		turb *= 0.35
	VoxelMat.push_water_column(WATER_HEIGHT, strength, tannins, turb, depth_gain,
		TANK_HALF_W, TANK_HALF_D, is_reef)


func _refresh_atmosphere_caches(adt: float) -> void:
	if sim == null:
		return
	var fresh: Dictionary = WorldAtmosphere.day_night_lighting(sim, _cfg_node)
	for k in fresh:
		if k == "atmosphere" and fresh[k] is Dictionary:
			var atm_dst: Dictionary = _cached_lighting.get("atmosphere", {})
			if atm_dst.is_empty() and not _cached_lighting.has("atmosphere"):
				_cached_lighting["atmosphere"] = atm_dst
			for ak in fresh[k]:
				atm_dst[ak] = fresh[k][ak]
		else:
			_cached_lighting[k] = fresh[k]
	var bloom: float = float(sim.bloom_intensity)
	var wc = sim.water_chemistry if sim.get("water_chemistry") != null else null
	var atm: Dictionary = _cached_lighting.get("atmosphere", {})
	var pair: Array = WorldAtmosphere.clean_water_colors(_cfg_node, C_WATER_SHALLOW, C_WATER_DEEP)
	var shallow_c: Color = pair[0]
	var deep_c: Color = pair[1]
	var wc_fresh: Dictionary = WorldAtmosphere.water_column_bundle(
		tannins, bloom, floater_coverage(), wc,
		shallow_c, deep_c, float(atm.get("tannin_affinity", 0.0)))
	for wk in wc_fresh:
		_cached_water_column[wk] = wc_fresh[wk]
	var leach_days: float = _hardscape_age_days()
	var leach: float = _HardscapeAge.tannin_leach(leach_days)
	var obj_tannin: float = object_tannin_level()
	if leach > 0.05 or obj_tannin > 0.02:
		var cap: float = maxf(0.55, obj_tannin)
		var rate: float = maxf(leach, obj_tannin * 1.4)
		tannins = minf(cap, tannins + 0.00014 * adt * rate)
	else:
		tannins = move_toward(tannins, 0.08, adt * 0.00005)


func advance_substrate_ripple(sdt: float) -> void:
	_substrate_ripple_phase += sdt * 0.018


func _boot_world_cadence() -> void:
	if _world_cadence_booted:
		return
	_world_cadence_booted = true
	SimCadence.every(ENV_FIELD_REBUILD_S, Callable(self, "_cadence_env_field"), 0.05)
	SimCadence.every(LIFE_BOUNDS_INTERVAL, Callable(self, "_cadence_life_bounds"), 0.11)


func _cadence_env_field(_dt: float) -> void:
	_rebuild_environment_field()


func _on_ai_chronicle_line(text: String, _tags: PackedStringArray) -> void:
	if sim != null and sim.has_method("log_story_event"):
		sim.log_story_event(text)


func _exit_tree() -> void:
	var ai_d: Node = AppServices.ai_director()
	if ai_d != null and ai_d.has_signal("chronicle_line") \
			and ai_d.chronicle_line.is_connected(_on_ai_chronicle_line):
		ai_d.chronicle_line.disconnect(_on_ai_chronicle_line)
	if _flow_field != null:
		_flow_field.flush()
	if _surface_field != null:
		_surface_field.flush()
	MindBoidsBuffer.reset_for_test()


func _cadence_life_bounds(_dt: float) -> void:
	_enforce_all_life_bounds()


func _process(dt: float) -> void:
	var sdt: float = dt
	if sim != null:
		sdt = dt * float(sim.time_scale)
	_stamp_school_ribbons(dt)
	_tick_bubble_column(dt)
	_tick_filter_jet(dt)
	_tick_filter_outflow_foam(dt)

	# Update lofi room environment animations
	_room_time_passed += sdt

	if _build_graze_cells > 0:
		_build_patina = clampf(
			_build_patina + sdt * 0.000035 * float(_build_graze_cells), 0.0, 1.0)
		if Engine.get_process_frames() % 120 == 0:
			_refresh_build_patina_tints()
	if Engine.get_process_frames() % 30 == 0:
		VoxelMat.update_substrate_ripple(
			_substrate_ripple_phase, _substrate_ripple_strength, _substrate_ripple_dir)

	# Cosmetic ambient visuals (sky/stars/clock/disc/lava/water tint/floater
	# drift/sway) are throttled to 10 Hz. `_ambient_due` gates each block below;
	# `adt` is the sim-scaled time elapsed since the last cosmetic update so
	# phase- and rate-based motion advances exactly as it did per-frame.
	_ambient_accum += dt
	var _ambient_due: bool = _ambient_accum >= AMBIENT_VISUAL_INTERVAL
	var adt: float = sdt
	if _ambient_due:
		var _amb_ts: float = float(sim.time_scale) if sim != null else 1.0
		adt = _ambient_accum * _amb_ts
		_ambient_accum = 0.0

	_tick_flow_and_room_visuals(dt, sdt, adt, _ambient_due)
	_tick_microfauna_and_fidelity(sdt, adt, _ambient_due)
	_tick_daylight_cycle(dt, sdt)

	# Floater drift + surface-plant sway are cosmetic and slow; run them on the
	# 10 Hz ambient cadence with accumulated dt so motion looks identical.
	if _ambient_due:
		_drift_floaters(adt)
		_sway_surface_plants(adt)
		_tick_foliage_gust(adt)

	# Floating-plant growth: a light + nutrient + grazing driven step that
	# spreads the surface mat when conditions favor it and thins it back when
	# crowded, grazed, or dark. See _floater_growth_step.
	_duckweed_accum += sdt
	if _duckweed_accum >= FLOATER_GROWTH_INTERVAL:
		_duckweed_accum = 0.0
		_floater_growth_step()




func _tick_flow_and_room_visuals(dt: float, sdt: float, adt: float, _ambient_due: bool) -> void:
	# Water time is real time: fast-forward speeds the ecology, not the physics
	# of a current, so the solver steps on wall-clock dt.
	_flow_tick_accum += dt
	if _flow_tick_accum >= FLOW_TICK_INTERVAL:
		if _flow_field != null:
			_flow_field.tick(minf(_flow_tick_accum, 0.2))
			_publish_flow_texture()
			_surface_field_time_s += minf(_flow_tick_accum, 0.2)
			_publish_surface_texture()
		_flow_tick_accum = 0.0
	_flow_refresh_t -= dt
	if _flow_refresh_t <= 0.0 and _flow_field != null:
		_flow_refresh_t = FLOW_SCENE_REFRESH_S
		_refresh_flow_scene()

	_tick_flow_lane_motes(sdt)
	_tick_flow_overlay(sdt)

	if _ambient_due and sim != null:
		_refresh_atmosphere_caches(adt)
		var ln: Dictionary = _cached_lighting
		var dl: float = ln["dl"]
		var sunset_hour: float = ln["sunset_hour"]
		var deep_night: float = ln["deep_night"]
		_maybe_glimmer(sunset_hour)
		_maybe_anniversary()
		var sun_phase: float = fposmod(float(sim.day_phase), 1.0)
		_tick_room_sun_patches(dl, sun_phase, sunset_hour)
		if _heater_glow != null and _cfg_node != null:
			var hon: bool = not not _cfg_node.heater_enabled
			if hon:
				var shimmer: float = 0.58 + sin(_room_time_passed * 3.6) * 0.11 \
						+ sin(_room_time_passed * 8.2) * 0.05
				_heater_glow.light_energy = shimmer
			else:
				_heater_glow.light_energy = 0.04
			_heater_glow.visible = hon
			if _heater_led != null and _heater_led.material_override is ShaderMaterial:
				var led_mat: ShaderMaterial = _heater_led.material_override as ShaderMaterial
				# VISUAL_TRUTH_500 #374 — red while heating, green at temp, dim when off.
				var heat_on: bool = hon and _heater_glow.light_energy > 0.45
				var led_col: Color
				if heat_on:
					led_col = Color(1.0, 0.34, 0.10)
				elif hon:
					led_col = Color(0.22, 0.82, 0.38)
				else:
					led_col = Color(0.22, 0.22, 0.26)
				led_mat.set_shader_parameter("albedo", led_col)
			if _thermo_fluid != null:
				var heat: float = 0.72 if hon else 0.38
				_thermo_fluid.scale.y = heat
				_thermo_fluid.position.y = _thermo_fluid.get_meta("base_y", _thermo_fluid.position.y) + heat * 0.22
		var room_lit_led: float = 1.0
		if _cfg_node != null:
			room_lit_led = 1.0 - clampf(float(_cfg_node.room_darkness), 0.0, 1.0)
		_tick_standby_pins(room_lit_led)

		# 1. Update Sky Color
		if _room_sky_mat != null:
			var sky_col: Color
			var golden: Color = Color8(245, 168, 108)
			var dusk_orange: Color = Color8(210, 175, 155)
			var day_blue: Color = Color8(145, 188, 228)
			var night_dark: Color = Color8(22, 24, 36)
			if sim != null:
				var phase: float = fposmod(float(sim.day_phase), 1.0)
				var dawn_c := Color8(255, 176, 120)
				var dusk_c := Color8(196, 104, 72)
				if phase < 0.08 or phase > 0.94:
					sky_col = night_dark.lerp(dawn_c, 0.42)
				elif phase < 0.22:
					sky_col = dawn_c.lerp(day_blue, (phase - 0.08) / 0.14)
				elif phase < 0.7:
					sky_col = day_blue
				elif phase < 0.86:
					sky_col = day_blue.lerp(dusk_c, (phase - 0.7) / 0.16)
				else:
					sky_col = dusk_c.lerp(night_dark, (phase - 0.86) / 0.08)
			elif dl > 0.65:
				sky_col = dusk_orange.lerp(day_blue, (dl - 0.65) / 0.35)
			elif dl > 0.2:
				sky_col = night_dark.lerp(dusk_orange, (dl - 0.2) / 0.45)
			else:
				sky_col = night_dark
			if sunset_hour > 0.01:
				sky_col = sky_col.lerp(golden, sunset_hour * 0.48)
			if deep_night > 0.45:
				sky_col = sky_col.lerp(night_dark, smoothstep(0.45, 1.0, deep_night) * 0.62)
			if not _room_window_state.is_empty():
				var weather_pick: String = String(_cfg_node.get("window_weather")) if _cfg_node != null else ""
				if weather_pick != "" and weather_pick != "auto":
					_room_window_state["weather"] = weather_pick
				if _cfg_node != null:
					var season_win: Dictionary = WorldAtmosphere.seasonal_light_for(_cfg_node)
					_room_window_state["season"] = String(season_win.get("name", ""))
					_room_window_state["season_tree"] = season_win.get("tree", Color.WHITE)
					var win_profile: Dictionary = {}
					if _cfg_node.has_method("current_environment_profile"):
						win_profile = _cfg_node.current_environment_profile()
					_room_window_state["has_window"] = bool(win_profile.get("include_window", true))
					_room_window_state["pinned_weather"] = String(_cfg_node.get("window_weather"))
					_room_window_state["sun_low"] = sunset_hour
				sky_col = WorldRoomBuilder.tick_window(
					_room_window_state, ln, _room_time_passed, sky_col)
				_room_sky_mat = _room_window_state.get("sky_mat", _room_sky_mat)
			else:
				_room_sky_mat.set_shader_parameter("albedo", sky_col)
				var show_stars: bool = (dl < 0.25)
				for star in _room_stars:
					if is_instance_valid(star):
						star.visible = show_stars
						if show_stars:
							var offset_phase: float = star.position.x * 12.3 + star.position.y * 7.9
							var scale_factor: float = 0.7 + 0.3 * sin(_room_time_passed * 3.5 + offset_phase)
							star.scale = Vector3(scale_factor, scale_factor, scale_factor)

		# Tank fixture bleed onto desk + back wall.
		if _room_tank_spill != null or _room_wall_bounce != null:
			var fix_col: Color = Color(1.0, 0.95, 0.85)
			var fix_e: float = 0.5
			if _cfg_node != null:
				fix_col = LightingRig.tint_light(_cfg_node.tank_fixture_color,
					LightingRig.config_light_tint(_cfg_node))
				fix_e = float(_cfg_node.tank_fixture_intensity)
			var room_dark: float = 0.0
			if _cfg_node != null:
				room_dark = clampf(float(_cfg_node.room_darkness), 0.0, 1.0)
			# Night crushes the room whether or not the player asked for it
			# (VISUAL_DIRECTIONS #15). Same effective value the shaped cone
			# uses, so the room lights and the shader agree about the hour.
			room_dark = LightingRig.effective_room_darkness(
				room_dark, float(ln.get("deep_night", 0.0)))
			WorldRoomBuilder.tick_room_lights(
				_room_tank_spill, _room_wall_bounce, _room_side_light,
				_room_desk_rim, _room_window_glow, ln,
				fix_col, fix_e, ln["tank_lights_on"], -0.6, _room_haze_base,
				room_dark)
			if _room_wall_scallop_mat != null and _room_wall_scallop != null:
				var deep_n: float = float(ln.get("deep_night", 0.0))
				var night_on: float = deep_n * (1.0 if ln["tank_lights_on"] else 0.12)
				var scallop_a: float = lerpf(0.05, 0.26, night_on) \
						* clampf(fix_e * 0.55 + 0.35, 0.35, 1.0)
				var scallop_col: Color = fix_col.lerp(Color(1.0, 0.94, 0.82), 0.35)
				scallop_col.a = scallop_a
				_room_wall_scallop_mat.albedo_color = scallop_col
				_room_wall_scallop.visible = scallop_a > 0.02

	# 3. Update Clock hands (sim day-phase or wall time per room preset)
	if _ambient_due and _room_clock_hour_pivot != null and _room_clock_min_pivot != null:
		var clk: Dictionary = WorldAtmosphere.clock_hand_rotations(_cfg_node, sim)
		_room_clock_hour_pivot.rotation.z = clk["hour_z"]
		_room_clock_min_pivot.rotation.z = clk["min_z"]
	if _ambient_due:
		_note_room_tone(sim)
		_tick_calendar_decor()
		_restore_memorials()
		_settle_overgrowth()
	if _ambient_due and _room_mug_steam != null and sim != null:
		var morning: float = fposmod(float(sim.day_phase), 1.0)
		_room_mug_steam.emitting = morning > 0.05 and morning < 0.28
	if _ambient_due and _room_plant_sway != null and _cfg_node != null \
			and String(_cfg_node.environment_preset).contains("window"):
		_room_plant_sway.rotation.z = sin(_room_time_passed * 0.7) * 0.05
	if _ambient_due and _room_curtain_sway != null:
		if AccessibilityRuntime.reduced_motion_enabled():
			_room_curtain_sway.rotation.z = 0.0
		else:
			_room_curtain_sway.rotation.z = sin(_room_time_passed * 0.22) * 0.042
	if _ambient_due and _room_window_dust != null:
		var shaft_dl: float = float(_cached_lighting.get("dl", 0.0))
		var shaft_on: bool = shaft_dl > 0.18 \
				and not AccessibilityRuntime.reduced_motion_enabled()
		_room_window_dust.emitting = shaft_on
	if _ambient_due and _tank_backdrop != null and sim != null \
			and _backdrop_mode in ["gradient", "frosted_film"]:
		var grad: Color
		var window_wash: float = 0.0
		if _backdrop_mode == "frosted_film":
			window_wash = clampf(float(_cached_lighting.get("dl", 0.55)), 0.0, 1.0)
			var top := Color(0.94, 0.96, 0.98).lerp(Color(1.02, 0.98, 0.9), window_wash * 0.65)
			var foot := Color(0.78, 0.82, 0.86).lerp(Color(0.66, 0.7, 0.76), 1.0 - window_wash)
			grad = foot.lerp(top, 0.58 + window_wash * 0.28)
		else:
			# Follow the room light continuously through sunrise and sunset.
			var daylight := clampf(float(_cached_lighting.get("dl", 0.55)), 0.0, 1.0)
			grad = Color8(24, 37, 70).lerp(Color8(35, 144, 197), daylight)
			grad = grad.lerp(Color8(185, 126, 98), daylight * (1.0 - daylight))
		if _tank_backdrop.material_override is ShaderMaterial:
			var frost_mat: ShaderMaterial = _tank_backdrop.material_override as ShaderMaterial
			frost_mat.set_shader_parameter("albedo", grad)
			if _backdrop_mode == "frosted_film":
				frost_mat.set_shader_parameter("palette_value", 0.55 + window_wash * 0.35)
	if _ambient_due and _ceiling_ripple != null:
		var night: float = float(_cached_lighting.get("deep_night", 0.0))
		_ceiling_ripple.visible = night > 0.45 and _vessel_style() != 6.0
		_ceiling_ripple.position.x = sin(_room_time_passed * 0.35) * 0.35
	if _ambient_due and _food_tin_lid != null:
		_food_tin_open = maxf(0.0, _food_tin_open - adt)
		_food_tin_lid.rotation.x = lerpf(0.0, -1.15, clampf(_food_tin_open, 0.0, 1.0))

	# 4. Update spinning vinyl record disc (synced to music state)
	if _ambient_due and _room_record_disc != null:
		var cfg_player := _cfg_node
		var target_speed: float = 1.5 if (cfg_player != null and cfg_player.music_enabled) else 0.0
		var mr_rec := get_tree().get_first_node_in_group("music_reactive")
		if mr_rec != null and mr_rec.has_method("is_external_playing") and mr_rec.is_external_playing():
			var drive: Dictionary = mr_rec.get_drive() if mr_rec.has_method("get_drive") else {}
			target_speed = 2.2 + float(drive.get("energy", 0.5)) * 1.8
		_room_record_speed = lerpf(_room_record_speed, target_speed, adt * 2.0)
		if _room_record_speed > 0.001:
			_room_record_disc.rotate_y(-adt * _room_record_speed)

	# 5. Update Lava Lamp blobs & glow
	if _ambient_due and _room_lava_lamp_blobs.size() >= 2:
		var blob1 := _room_lava_lamp_blobs[0]
		if is_instance_valid(blob1):
			var b1_y: float = -0.6 + 0.35 + sin(_room_time_passed * 0.45) * 0.20
			blob1.position.y = b1_y
			var b1_vel: float = cos(_room_time_passed * 0.45) * 0.20 * 0.45
			var stretch_y: float = 1.0 + absf(b1_vel) * 0.8
			var stretch_xz: float = 1.0 / sqrt(stretch_y)
			blob1.scale = Vector3(stretch_xz, stretch_y, stretch_xz)
			
		var blob2 := _room_lava_lamp_blobs[1]
		if is_instance_valid(blob2):
			var b2_y: float = -0.6 + 0.65 + cos(_room_time_passed * 0.35 + 0.8) * 0.20
			blob2.position.y = b2_y
			var b2_vel: float = -sin(_room_time_passed * 0.35 + 0.8) * 0.20 * 0.35
			var stretch_y: float = 1.0 + absf(b2_vel) * 0.8
			var stretch_xz: float = 1.0 / sqrt(stretch_y)
			blob2.scale = Vector3(stretch_xz, stretch_y, stretch_xz)
			
		if is_instance_valid(_room_lava_lamp_light):
			var lava_night: float = float(_cached_lighting.get("deep_night", 0.0))
			_room_lava_lamp_light.light_energy = (0.12 + 0.08 * sin(_room_time_passed * 2.2)) * lerpf(1.0, 1.85, lava_night)
			_room_lava_lamp_light.light_color = Color(1.0, 0.55, 0.85).lerp(Color(1.0, 0.72, 0.42), lava_night)


func _tick_microfauna_and_fidelity(sdt: float, adt: float, _ambient_due: bool) -> void:
	# Keep the microfauna swarm + detrital worms topped up. Cheap (one
	# child_count + a handful of conditional spawns per ~1 s window).
	_maintain_microfauna(sdt)
	_maintain_wriggle_worms(sdt)
	_maintain_tubifex_patches(sdt)
	_maintain_mycelium_patches(sdt)
	_maintain_biofilm_patches(sdt)
	_maintain_substrate_film(sdt)
	# Fidelity state is deliberately slow-moving (biofilm, glass dust,
	# turbidity and hardware visibility). Updating its many material uniforms
	# at render rate was wasted driver work; it now rides the existing 10 Hz
	# ambient cadence with the accumulated, sim-scaled delta below.
	_understory_t = maxf(0.0, _understory_t - sdt)
	if _understory_t <= 0.0:
		_understory_t = randf_range(42.0, 72.0)
		_maybe_walstad_understory()
	# Mineral spots on glass. One slow accumulator tick — every 20-40
	# sim seconds we add a single pale voxel at the waterline on a
	# random wall. Capped so the glass doesn't fully crust over.
	_mineral_progress_t -= sdt
	if _mineral_progress_t <= 0.0:
		var aged: float = clampf(_hardscape_age_days() / 120.0, 0.0, 1.0)
		_mineral_progress_t = lerpf(36.0, 14.0, aged)
		_maybe_add_mineral_spot()
	# Driftwood biofilm: rises over the first ~5 sim-minutes to ~0.65
	# then very slowly decays as if grazed. We refresh the tints every
	# 2 s rather than per-frame since the change is glacial.
	_biofilm_apply_t -= sdt
	if _biofilm_apply_t <= 0.0:
		_biofilm_apply_t = 2.0
		var target: float = _HardscapeAge.biofilm_target(_hardscape_age_days())
		if sim != null and _hardscape_age_days() < 4.0:
			target += clampf(float(sim.bloom_intensity), 0.0, 1.0) * 0.08
		var delta: float = (target - biofilm_progress) * sdt * 0.004
		if biofilm_progress < target:
			delta += sdt * 0.0008
		biofilm_progress = clampf(biofilm_progress + delta, 0.0, 0.7)
		if _scrub_sparkle > 0.0:
			_scrub_sparkle = maxf(0.0, _scrub_sparkle - 0.35)
		if _scrub_hold > 0.0:
			_scrub_hold = maxf(0.0, _scrub_hold - 2.0)
		_push_hardscape_age()
		_apply_biofilm_tints()
		_apply_driftwood_wet_lines()
	# Coral recruitment (saltwater tanks only). Larval settlement is limited
	# by substrate space and competition - and by the plant ceiling, which it
	# used to skip, adding 1-3 corals every ~35 s for the whole session.
	if _active_substrate_profile.get("is_saltwater", false) and not plants_at_capacity():
		_coral_recruit_timer = maxf(0.0, _coral_recruit_timer - sdt)
		if _coral_recruit_timer <= 0.0:
			_coral_recruit_timer = randf_range(CORAL_RECRUIT_MIN, CORAL_RECRUIT_MAX)
			_maybe_recruit_coral()
	if _ambient_due:
		_tick_tank_fidelity(adt)
		if _visuals != null:
			_visuals.tick(adt, true)
	if _ambient_due and _water_material_ref != null and not _cached_water_column.is_empty():
		var column: Dictionary = _cached_water_column
		_tick_surface_dimples(adt)
		var ln_w: Dictionary = _cached_lighting if not _cached_lighting.is_empty() \
			else WorldAtmosphere.day_night_lighting(sim, _cfg_node)
		var atm: Dictionary = ln_w.get("atmosphere", {})
		var ice: float = WorldAtmosphere.ice_lens_uniform(ln_w, atm)
		WorldAtmosphere.apply_water_shader(_water_material_ref, column, ln_w, ice)
		WorldAtmosphere.apply_water_preset_bias(_water_material_ref, _cfg_node, column)
		WorldAtmosphere.apply_tank_depth_bias(_water_material_ref, _cfg_node)
		_water_material_ref.set_shader_parameter("vessel_style", _vessel_style())
		if _vessel_style() == 6.0:
			var lid_reflect: float = float(_water_material_ref.get_shader_parameter("surface_reflection"))
			_water_material_ref.set_shader_parameter("surface_reflection", lid_reflect * 0.45)
		_note_surface_food()
		_note_surface_flow()
		if _cfg_node != null:
			var band_n: int = int(_cfg_node.get("depth_fog_band_count"))
			if band_n <= 0:
				_water_material_ref.set_shader_parameter("depth_fog_bands", 0.0)
			else:
				_water_material_ref.set_shader_parameter("depth_fog_bands", float(_cfg_node.get("depth_fog_bands")))
				_water_material_ref.set_shader_parameter("depth_fog_band_count", maxi(band_n, 2))
			_water_material_ref.set_shader_parameter("caustic_pixel", float(_cfg_node.get("caustic_pixel")))
			_water_material_ref.set_shader_parameter("sparkle_pixels", float(_cfg_node.get("sparkle_pixels")))
			_water_material_ref.set_shader_parameter("caustic_step", float(_cfg_node.get("caustic_step")))
		_apply_water_clarity()
		_apply_water_sparkle()
		_apply_water_fresh()
		_tick_topdown_surface(sdt)
		_apply_surface_dimples_to_water()
		if _visuals != null and not _cached_water_column.is_empty():
			var snow_preset := ""
			if _cfg_node != null:
				snow_preset = String(_cfg_node.water_preset)
			var snow_night: float = float(_cached_lighting.get("deep_night", 0.0))
			var snow_mulm: float = clampf(float(_mulm_voxels.size()) / 90.0, 0.0, 1.0)
			_visuals.sync_snow_density(
				float(_cached_water_column.get("transmittance", 1.0)),
				snow_mulm, snow_night, snow_preset)
			_push_biolum_motes()
		if sim != null and _visuals != null:
			var dp: float = ln_w["dp"]
			var trans: float = float(column.get("transmittance", 1.0))
			var bact: float = float(column.get("bacterial_bloom", 0.0))
			var caust_base: float = _last_caustic_intensity if _last_caustic_intensity >= 0.0 else 0.55
			var caust_i: float = WorldAtmosphere.modulate_caustic_intensity(
				caust_base, trans, bact)
			# Duckweed / lily mats steal surface light — dim caustics tank-wide
			# and sell the "shaded column" read under dense floaters.
			caust_i *= (1.0 - floater_coverage() * 0.42)
			_push_floater_caustic_holes()
			_visuals.sync_aquatic_uniforms(caust_i, _last_caustic_color, WATER_HEIGHT, dp, 0.35)
			var foliage_light: float = SimGate.irradiance(sim, ln_w["dl"])
			var bloom: float = float(column.get("bloom_haze", 0.0))
			var fvec: Vector3 = foliage_flow_vec()
			_visuals.sync_foliage_uniforms(
				clampf(bloom * 0.55 + 0.32, 0.0, 0.75), WATER_HEIGHT, foliage_light,
				fvec, clampf(fvec.length() * 2.2, 0.0, 1.0))


func _tick_daylight_cycle(dt: float, sdt: float) -> void:
	# Day/night light cycle. The DirectionalLight gives soft ambient room
	# light; the SpotLight3Ds in the fixture give the focused aquarium beam.
	# Both are dimmed by the day/night cycle. Throttled to 10 Hz using
	# real-time dt (not sim-scaled) — at 16× fast-forward we still only
	# write shader parameters 10 times a second, which is plenty for an
	# arc that takes seconds to visibly change.
	_light_cycle_accum += dt
	if sim != null and _light_cycle_accum >= LIGHT_CYCLE_INTERVAL:
		_light_cycle_accum = 0.0
		_refresh_light_fixture_from_config()
		if _cached_lighting.is_empty() or _cached_water_column.is_empty():
			_refresh_atmosphere_caches(0.0)
		var ln: Dictionary = _cached_lighting
		var dl: float = ln["dl"]
		var sunset_hour: float = ln["sunset_hour"]
		var deep_night: float = ln["deep_night"]
		var tank_lights_on: bool = ln["tank_lights_on"]
		var cfg2 := _cfg_node
		# Split controls (see TankConfig comments): global_* drives sun + room
		# colour, tank_fixture_* drives the artificial overhead.
		var global_energy: float = 0.5
		var global_warmth: float = 0.6
		var fixture_energy: float = 0.5
		var fixture_color: Color = Color(1.0, 0.95, 0.85)
		var sunset_drama: float = 1.0
		if cfg2 != null:
			global_energy = float(cfg2.global_intensity)
			global_warmth = float(cfg2.global_warmth)
			fixture_energy = LightingRig.fixture_output(cfg2, dl)
			fixture_color = LightingRig.tint_light(cfg2.tank_fixture_color,
				LightingRig.config_light_tint(cfg2))
			sunset_drama = float(cfg2.sunset_drama)
		var mv := _music_visual_node()
		if mv != null and mv.has_method("light_fixture_mul"):
			fixture_energy *= float(mv.light_fixture_mul())
			var warm_mix: float = 0.0
			if mv.has_method("light_beam_warmth_mix"):
				warm_mix = float(mv.light_beam_warmth_mix())
			elif mv.has_method("visual_mix"):
				var mix: Dictionary = mv.visual_mix()
				warm_mix = float(mix.get("light_warmth", 0.0))
			if warm_mix > 0.001:
				fixture_color = fixture_color.lerp(Color(1.0, 0.72, 0.48), warm_mix)
		# The dimmer includes the RGB value; keep chromaticity separate so a
		# grey/dark color choice is not multiplied into brightness twice.
		var fixture_rgb: Vector3 = LightingRig.linear_light_rgb(fixture_color)
		var fixture_peak: float = maxf(fixture_rgb.x, maxf(fixture_rgb.y, fixture_rgb.z))
		if fixture_peak > 0.0001:
			fixture_color = Color(fixture_rgb.x / fixture_peak,
				fixture_rgb.y / fixture_peak, fixture_rgb.z / fixture_peak).linear_to_srgb()
		if fixture_energy > 0.001 and fixture_energy < 0.32:
			var warm_k: float = (0.32 - fixture_energy) / 0.32
			fixture_color = fixture_color.lerp(Color(1.0, 0.74, 0.46), warm_k * 0.55)
		if cfg2 != null and sim != null \
				and AestheticsRuntime.biotope_palette_key(cfg2) == "reef":
			var actinic_phase: float = fposmod(float(sim.day_phase), 1.0)
			var actinic_window: float = 10.0 / 1440.0
			var dawn_span: float = minf(actinic_phase, 1.0 - actinic_phase)
			var dusk_span: float = absf(actinic_phase - 0.5)
			if dawn_span < actinic_window or dusk_span < actinic_window:
				fixture_color = Color(0.28, 0.48, 1.0)
		# Sunset drama amplifies dusk warmth + how deep night dips. 0 flattens
		# the cycle to a steady mid-day, 2 makes sunset golden and midnight
		# truly dark. Clamped so users can't crash deep_night past 1.0.
		sunset_drama = clampf(sunset_drama, 0.0, 2.5)
		sunset_hour = clampf(sunset_hour * sunset_drama, 0.0, 1.5)
		deep_night = clampf(deep_night * lerpf(0.55, 1.25, sunset_drama * 0.45), 0.0, 1.0)
		# Master kill switch: zero out energies so every downstream multiplier
		# collapses to ~0 (directional/spot/fill all read from these).
		# Room darkness (see TankConfig). Crushes the ROOM - sun, ambient and
		# background - and deliberately leaves fixture_energy alone, so the
		# tank stays lit while everything around it goes to black. This is a
		# different axis from global_intensity, which dims the sun but keeps
		# the scene reading as one evenly-lit room.
		var darkness: float = 0.0
		if cfg2 != null:
			darkness = clampf(float(cfg2.room_darkness), 0.0, 1.0)
		if darkness > 0.001:
			global_energy = LightingRig.darkened(global_energy, darkness)
		var master_on: bool = cfg2 == null or bool(cfg2.light_master_enabled)
		if not master_on:
			global_energy = 0.0
			fixture_energy = 0.0
			tank_lights_on = false
		var day_beam: Color = Color(0.55, 0.65, 0.95).lerp(
			Color(1.0, 0.95, 0.80), global_warmth)
		var sunset_beam: Color = Color(1.0, 0.78, 0.58)
		var night_beam: Color = Color(1.0, 0.96, 0.88).lerp(
			Color(1.0, 0.94, 0.78), global_warmth * 0.55)
		var beam_color: Color = day_beam
		if sunset_hour > 0.01:
			beam_color = day_beam.lerp(sunset_beam, minf(sunset_hour, 1.0))
		if deep_night > 0.35:
			beam_color = beam_color.lerp(night_beam, smoothstep(0.35, 1.0, deep_night))
		if cfg2 != null and sim != null:
			var dp: float = fposmod(float(sim.day_phase), 1.0)
			if dp < 0.12:
				beam_color = beam_color.lerp(cfg2.tod_dawn_color, (1.0 - dp / 0.12) * 0.58)
			elif dp > 0.44 and dp < 0.58:
				var dusk_t: float = 1.0 - absf(dp - 0.51) / 0.07
				beam_color = beam_color.lerp(cfg2.tod_dusk_color, clampf(dusk_t, 0.0, 1.0) * 0.65)
			var planted: bool = String(cfg2.get("lighting_preset")) == "planted"
			var key: Dictionary = WorldAtmosphere.day_keyframe(dp, planted)
			beam_color = beam_color.lerp(key["color"], 0.42)
			global_energy *= lerpf(0.82, 1.0, float(key["energy"]))
			var season_now: Dictionary = WorldAtmosphere.seasonal_light_for(cfg2)
			global_energy *= float(season_now.get("energy", 1.0))
			var lived_days: float = _hardscape_age_days()
			if lived_days > 30.0:
				var mature: float = clampf((lived_days - 30.0) / 220.0, 0.0, 1.0)
				beam_color = beam_color.lerp(Color(1.0, 0.9, 0.72), mature * 0.22)
				global_energy *= lerpf(1.0, 0.94, mature)
			beam_color = beam_color.lerp(Color(1.0, 0.9, 0.75), maxf(0.0, float(season_now.get("hue", 0.0))) * 1.5)
			if float(season_now.get("hue", 0.0)) < 0.0:
				beam_color = beam_color.lerp(Color(0.75, 0.84, 0.98), absf(float(season_now.get("hue", 0.0))) * 1.5)
		if mv != null and mv.has_method("light_beam_warmth_mix"):
			var beam_warm: float = float(mv.light_beam_warmth_mix())
			if beam_warm > 0.001:
				beam_color = beam_color.lerp(Color(1.0, 0.55, 0.38), beam_warm * 0.45)
		# Room fill fades at night; sunset keeps a warm wash in the room.
		var room_dl: float = dl * (1.0 - deep_night * 0.98) + sunset_hour * 0.14
		room_dl = clampf(room_dl, 0.0, 1.0)
		var room_warm: Color = Color(1.0, 0.82, 0.68)
		var room_color: Color = beam_color.lerp(room_warm, minf(sunset_hour, 1.0) * 0.38)
		# Room mood: the weather outside the window bleeds into the tank. An
		# overcast/rainy day cools and dims the room fill so the whole vivarium
		# shares the gloom; clear/sunset days stay warm. Cheap dict read.
		var has_win: bool = true
		if _cfg_node != null and _cfg_node.has_method("current_environment_profile"):
			has_win = bool(_cfg_node.current_environment_profile().get("include_window", false))
		var weather: String = "clear"
		if has_win:
			weather = String(_room_window_state.get("weather", "clear"))
		var rain_audio := _tank_audio()
		if rain_audio != null and rain_audio.has_method("set_rain_amount"):
			var rain_amt: float = 0.0
			if weather == "rain":
				rain_amt = 0.65
			if (weather == "rain" or weather == "storm") and _vessel_style() != 6.0:
				_rain_ring_wait -= 0.1
				if _rain_ring_wait <= 0.0:
					_rain_ring_wait = 0.4
					_push_surface_dimple(
						randf_range(-TANK_HALF_W * 0.7, TANK_HALF_W * 0.7),
						randf_range(-TANK_HALF_D * 0.7, TANK_HALF_D * 0.7),
						0.45)
				if quiet_magic_enabled():
					_rain_spark_x += 0.22
					if _rain_spark_x > TANK_HALF_W * 0.65:
						_rain_spark_x = -TANK_HALF_W * 0.65
					_push_surface_dimple(_rain_spark_x, randf_range(-0.35, 0.35), 0.28)
			elif weather == "storm":
				rain_amt = 1.0
			rain_audio.set_rain_amount(rain_amt)
		if has_win:
			room_dl *= float(_room_window_state.get("weather_dim", 1.0))
			var cloud_dim: float = float(_room_window_state.get("passing_cloud", 0.0))
			room_dl *= 1.0 - cloud_dim * 0.15
			if float(_room_window_state.get("after_rain", 0.0)) > 0.0:
				room_color = room_color.lerp(Color(1.0, 0.98, 0.94), 0.28)
				room_dl = minf(1.15, room_dl * 1.08)
		if has_win and (weather == "rain" or weather == "cloudy" or weather == "storm" or weather == "fog"):
			room_color = room_color.lerp(Color(0.62, 0.70, 0.85), 0.28 if weather == "storm" else 0.16)
		if _directional_light != null:
			_directional_light.light_color = room_color
		# Tank fixture: tracks daylight during the day, stays bright at night
		# when the player leaves tank_lights_on enabled. Uses the user-picked
		# fixture color (not the global beam color) so reef-blue, planted-pink,
		# etc. read correctly.
		var spot_day: float = fixture_energy * 6.0
		var spot_night: float = fixture_energy * 8.0
		# Darkness counts as night here: see LightingRig.lamp_dominance. A
		# blacked-out room hands the scene to the lamp whatever the clock says.
		var lamp_rule: float = LightingRig.lamp_dominance(deep_night, darkness)
		var spot_energy: float = lerpf(spot_day, spot_night, lamp_rule)
		var sphere_soft: bool = TANK_SHAPE == "sphere"
		if sphere_soft:
			spot_energy *= 0.68
		# Fixture spotlights take the user's RGB at night; day blends toward
		# the global beam so the cycle still feels like a sun arc.
		var fixture_lit: Color = fixture_color
		var fixture_active_pre: bool = tank_lights_on and master_on and fixture_energy > 0.0
		for spot in _light_fixture_spots:
			if not is_instance_valid(spot):
				continue
			spot.light_color = fixture_lit
			spot.light_energy = spot_energy if fixture_active_pre else 0.0
		if _sphere_fill_light != null and is_instance_valid(_sphere_fill_light):
			_sphere_fill_light.light_color = fixture_lit.lerp(Color(0.72, 0.86, 1.0), 0.24)
			var fill_day: float = fixture_energy * 0.55
			var fill_night: float = fixture_energy * 0.42
			var fill_e: float = lerpf(fill_day, fill_night, deep_night)
			if sphere_soft:
				fill_e *= 1.35
			_sphere_fill_light.light_energy = fill_e if fixture_active_pre else 0.0
		if _directional_light != null:
			var night_only: float = clampf(deep_night * darkness, 0.0, 1.0)
			var dir_floor: float = lerpf(0.012, 0.0, night_only)
			var dir_e: float = (dir_floor + room_dl * (global_energy * 0.48)) if master_on else 0.0
			if sphere_soft:
				dir_e *= 1.28
			_directional_light.light_energy = dir_e
			# Sun direction — yaw 0..1 maps to full circle, pitch 0..1 maps from
			# top-down (-90°) to horizontal (0°). Now actually drives the sun
			# instead of just biasing plant phototropism.
			if cfg2 != null:
				var yaw_deg: float = (float(cfg2.light_yaw) - 0.5) * 360.0
				if sim != null and sim.get("day_phase") != null:
					yaw_deg += (fposmod(float(sim.day_phase), 1.0) - 0.25) * 70.0
				var pitch_deg: float = lerpf(-90.0, -10.0, clampf(float(cfg2.light_pitch), 0.0, 1.0))
				_directional_light.rotation = Vector3(
					deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0)
		if is_instance_valid(_light_fixture_root) and cfg2 != null:
			_reaim_light_spots(float(cfg2.spot_aim_x), float(cfg2.spot_aim_z))
			_update_light_beams()
		var foliage_light_dir := Vector3(0.25, -0.8, 0.35)
		if _directional_light != null:
			foliage_light_dir = -_directional_light.global_basis.z
		VoxelMat.update_foliage_golden_hour(
			clampf(sunset_hour, 0.0, 1.0), foliage_light_dir,
			AccessibilityRuntime.reduced_motion_enabled())
		_update_accent_lights(cfg2, deep_night, master_on)
		var fixture_active: bool = fixture_active_pre
		_tick_lamp_fade(sdt, fixture_active)
		if not fixture_active:
			var cool_k: float = clampf(_lamp_cool_t / 20.0, 0.0, 1.0)
			fixture_color = fixture_color.lerp(Color(0.55, 0.68, 0.92), cool_k * 0.7)
		var dawn_top: float = 0.0
		if sim != null:
			var dawn_dp: float = fposmod(float(sim.day_phase), 1.0)
			if dawn_dp < 0.02:
				dawn_top = 1.0 - dawn_dp / 0.02
			elif dawn_dp > 0.985:
				dawn_top = (dawn_dp - 0.985) / 0.015
		VoxelMat.set_dawn_band(dawn_top)
		_sync_fluoro_gain(cfg2, fixture_color, deep_night)
		var sun_energy: float = room_dl * global_energy * 2.0 if master_on else 0.0
		var sun_dir := Vector3.UP
		if is_instance_valid(_directional_light):
			sun_dir = _directional_light.global_basis.z.normalized()
		RenderingServer.global_shader_parameter_set("iaq_sun_light",
			Vector4(sun_dir.x, sun_dir.y, sun_dir.z, sun_energy))
		var sun_rgb: Vector3 = LightingRig.linear_light_rgb(room_color)
		RenderingServer.global_shader_parameter_set("iaq_sun_tint",
			Vector4(sun_rgb.x, sun_rgb.y, sun_rgb.z, 0.0))
		_cache_plant_light(dl, cfg2)
		# Unconditional: the shaped cone must reach the foliage shaders even
		# when volumetric beams are off, because it is what lights the
		# plants, not just what draws the visible shaft.
		# VISUAL_DIRECTIONS #15 — night crushes the room on the clock, not only
		# when the player finds the room_darkness slider. Without this the
		# day/night cycle is a tint: the same composition at midnight as at
		# noon, in a different colour.
		var room_dark_now: float = LightingRig.effective_room_darkness(
			darkness, deep_night)
		_sync_beam_cone_globals(fixture_color, fixture_energy, room_dark_now,
			fixture_active)
		_sync_tank_glow_globals(fixture_color, fixture_energy, room_dark_now,
			fixture_active)
		var fixture_glow: float = LightingRig.lamp_dominance(deep_night, darkness) \
			* (1.0 if fixture_active else 0.0)
		fixture_glow *= clampf(fixture_energy * 1.85, 0.0, 1.0)
		_sync_fixture_housing_glow(fixture_active, fixture_energy, fixture_color, dl, deep_night)
		if _glass_material_ref != null and sim != null and sim.get("plants") != null:
			var plant_shade: float = 0.0
			if sim.plants.size() >= 6:
				plant_shade = 0.5
			_glass_material_ref.set_shader_parameter("plant_back_shade", plant_shade)
		var bubble_mat: ShaderMaterial = VoxelMat.get_bubble_material()
		if bubble_mat != null:
			var glint: float = 1.35 if deep_night > 0.45 and fixture_active else 1.0
			bubble_mat.set_shader_parameter("emissive_boost", glint)
			var bubble_tint: Color = fixture_color
			if deep_night > 0.45 and not fixture_active and is_instance_valid(_moonlight) and _moonlight.visible:
				bubble_tint = _moonlight.light_color
			bubble_mat.set_shader_parameter("bubble_color", Color(bubble_tint.r, bubble_tint.g, bubble_tint.b, 0.42))
			bubble_mat.set_shader_parameter("o2_tint", 0.0)
		var room_only_day: bool = master_on and not fixture_active and deep_night < 0.30 \
			and dl > 0.16
		var moon_scotopic: float = 0.0
		if master_on and not fixture_active and deep_night > 0.40 \
				and is_instance_valid(_moonlight) and _moonlight.visible:
			moon_scotopic = smoothstep(0.40, 0.92, deep_night)
		if _world_environment != null and _world_environment.environment != null:
			var env: Environment = _world_environment.environment
			if master_on:
				var base_amb: float = lerpf(
					_ENV_AMBIENT_DAY, _ENV_AMBIENT_NIGHT, deep_night)
				# VISUAL_TRUTH_500 #082 — fixture off by day: room ambient only, legible silhouettes.
				if room_only_day:
					base_amb = lerpf(base_amb, _ENV_AMBIENT_DAY * 0.62 + 0.06, clampf(dl, 0.0, 1.0))
				# Ambient floor lifts the night minimum so dark scenes stay legible
				# without the user having to crank intensity. 0 = legacy (very dark).
				var floor_v: float = 0.0
				if cfg2 != null:
					floor_v = clampf(float(cfg2.ambient_floor), 0.0, 1.0) * 0.35
				# Tank must stay the brightest thing — clamp room ambient (#27).
				env.ambient_light_energy = LightingRig.darkened_ambient(
					maxf(base_amb, floor_v), _ROOM_AMBIENT_CAP, darkness)
				var amb_day := Color(0.44, 0.50, 0.60)
				var amb_night := Color(0.07, 0.09, 0.12)
				env.ambient_light_color = amb_day.lerp(amb_night, smoothstep(0.0, 1.0, deep_night))
				if room_only_day:
					env.ambient_light_color = env.ambient_light_color.lerp(
						Color(0.50, 0.56, 0.64), clampf(dl, 0.0, 1.0) * 0.55)
				# VISUAL_TRUTH_500 #073 — scotopic grey outside the narrow moon pool.
				if moon_scotopic > 0.001:
					var scotopic: Color = Color(0.06, 0.07, 0.10)
					env.ambient_light_color = env.ambient_light_color.lerp(
						scotopic, moon_scotopic * 0.72)
					env.ambient_light_energy = lerpf(
						env.ambient_light_energy, _ENV_AMBIENT_NIGHT + floor_v * 0.5,
						moon_scotopic * 0.35)
				if floor_v > 0.001:
					env.ambient_light_color = env.ambient_light_color.lerp(
						Color(0.62, 0.74, 0.88), clampf(floor_v * 1.4, 0.0, 0.45))
				if _room_fill_color.r + _room_fill_color.g + _room_fill_color.b > 0.08:
					env.ambient_light_color = env.ambient_light_color.lerp(_room_fill_color, 0.10)
			else:
				env.ambient_light_energy = 0.0
		# Fixture wash uses the user-picked fixture color at night so a blue
		# reef fixture lights the water blue from the top down.
		var glow_color: Color = fixture_color
		var plant_n: float = 0.0
		if sim != null and sim.get("plants") != null:
			plant_n = float(sim.plants.size())
		var spectrum: float = 0.5
		if cfg2 != null:
			spectrum = clampf(float(cfg2.light_spectrum), 0.0, 1.0)
		if room_only_day:
			spectrum = lerpf(spectrum, 0.38, clampf(dl, 0.0, 1.0) * 0.62)
		VoxelMat.set_light_response(clampf(plant_n / 18.0, 0.0, 1.0), spectrum)
		VoxelMat.update_fixture_glow(fixture_glow, glow_color, WATER_HEIGHT, SUBSTRATE_DEPTH)

		# Sync caustics material — global_energy drives the daytime caustic
		# intensity, fixture_energy gates the night-time pattern when tank lights
		# stay on.
		var caustic_color: Color = beam_color.lerp(fixture_color,
			fixture_energy / maxf(0.0001, fixture_energy + dl * global_energy))
		var caustic_phase := _caustic_pattern_phase()
		var caustic_speed_scale := 0.4 if AccessibilityRuntime.reduced_motion_enabled() else 1.0
		var night_k := 0.0
		if not tank_lights_on:
			night_k = clampf(deep_night, 0.0, 1.0)
		if _caustics_mat != null:
			var show_caustics: bool = true
			if cfg2 != null:
				show_caustics = not not cfg2.light_caustics

			var intensity: float = 0.0
			if show_caustics:
				var caust_day: float = clampf(dl * global_energy * 2.0, 0.0, 1.0)
				var caust_night: float = 0.0
				if tank_lights_on:
					caust_night = clampf(fixture_energy * 1.25, 0.0, 1.0)
				intensity = maxf(caust_day, caust_night * clampf(deep_night, 0.0, 1.0))
				if room_only_day:
					intensity = caust_day * lerpf(0.72, 1.0, clampf(dl, 0.0, 1.0))
				if cfg2 != null:
					intensity *= clampf(float(cfg2.caustic_intensity_user), 0.0, 2.0)
				var trans: float = float(_cached_water_column.get("transmittance", 1.0))
				var bact: float = float(_cached_water_column.get("bacterial_bloom", 0.0))
				intensity = WorldAtmosphere.modulate_caustic_intensity(intensity, trans, bact)
				intensity *= _weather_ray_scale()
			if mv != null and mv.has_method("caustic_mul"):
				intensity *= float(mv.caustic_mul())
			intensity *= lerpf(0.90, 1.10, _tank_phi_coherence)
			if night_k > 0.01:
				caustic_color = caustic_color.lerp(Color(0.55, 0.74, 1.0), night_k)
				intensity *= lerpf(1.0, 0.32, night_k)
				caustic_speed_scale *= lerpf(1.0, 0.55, night_k)
			var caustics_changed: bool = absf(intensity - _last_caustic_intensity) > 0.02 \
				or absf(caustic_color.r - _last_caustic_color.r) > 0.04 \
				or absf(caustic_color.g - _last_caustic_color.g) > 0.04 \
				or absf(caustic_color.b - _last_caustic_color.b) > 0.04
			if caustics_changed:
				_last_caustic_intensity = intensity
				_last_caustic_color = caustic_color
				if show_caustics:
					_caustics_mat.set_shader_parameter("caustic_intensity", intensity)
					_caustics_mat.set_shader_parameter("light_color", caustic_color)
					_caustics_mat.set_shader_parameter("day_phase_offset",
							float(sim.day_phase) if sim != null else 0.0)
				else:
					_caustics_mat.set_shader_parameter("caustic_intensity", 0.0)
				if _water_material_ref != null:
					_water_material_ref.set_shader_parameter(
						"caustic_intensity", intensity if show_caustics else 0.0)
					_water_material_ref.set_shader_parameter("light_color", caustic_color)
					_water_material_ref.set_shader_parameter("day_phase_offset",
						float(sim.day_phase) if sim != null else 0.0)
			_caustics_mat.set_shader_parameter("caustic_phase", caustic_phase)
			_caustics_mat.set_shader_parameter("caustic_speed", 0.8 * caustic_speed_scale)
			VoxelMat.update_caustic_uniforms(intensity if show_caustics else 0.0, caustic_color, caustic_speed_scale, WATER_HEIGHT, caustic_phase)
		_push_substrate_shadow_clarity()

		_sync_glass_lighting(dl, fixture_energy, deep_night, master_on, tank_lights_on,
			room_only_day)
		_sync_moon_night_water(moon_scotopic, fixture_active)

		# Sync god ray materials to the light cycle and Render panel parameters.
		var density: float = 0.02
		var anisotropy: float = 0.3
		if cfg2 != null:
			density = float(cfg2.fog_density)
			anisotropy = float(cfg2.fog_anisotropy)
		
		# Base beam opacity scales with daylight + user density settings.
		# At deep night only the aquarium fixture contributes — no moonlight floor.
		var base_alpha: float = density * 10.0
		var ray_alpha: float = base_alpha * fixture_energy * 2.0
		if TANK_SHAPE == "sphere":
			ray_alpha *= 0.52
		if fixture_active:
			ray_alpha = maxf(ray_alpha, fixture_energy * 0.16)
		var trans_ray: float = float(_cached_water_column.get("transmittance", 1.0))
		ray_alpha = WorldAtmosphere.modulate_god_ray_alpha(ray_alpha, trans_ray)
		ray_alpha *= _weather_ray_scale()
		var turb_k: float = clampf((1.0 - trans_ray) / 0.62, 0.0, 1.0)
		var scattered: float = ray_alpha * lerpf(1.0, 1.48, turb_k)
		ray_alpha = minf(scattered, ray_alpha + 0.14)
		# Per-tank shaft strength, lifted by room darkness - a visible beam
		# only reads against a dark surround, so the darker the room the more
		# of the shaft survives.
		var beam_cfg := _cfg_node
		if beam_cfg != null:
			# The EFFECTIVE darkness, not the raw setting (VISUAL_DIRECTIONS
			# #13/#15). A visible shaft only reads against a dark surround, and
			# night now supplies that surround on its own — so the beams come
			# out at night without the player having to find a slider, which is
			# what kept the whole volumetric path out of the default frame.
			var eff_dark: float = LightingRig.effective_room_darkness(
				float(beam_cfg.room_darkness), deep_night)
			if bool(_active_substrate_profile.get("is_saltwater", false)) and fixture_active:
				# High-intensity reef LEDs punch visible cones through clear
				# blue water even in a lit midday room.
				eff_dark = maxf(eff_dark, 0.58)
			ray_alpha = LightingRig.beam_alpha(
				ray_alpha, float(beam_cfg.beam_strength), eff_dark)
			if bool(_active_substrate_profile.get("is_saltwater", false)) and fixture_active \
					and float(beam_cfg.beam_strength) > 0.01:
				ray_alpha = maxf(ray_alpha, fixture_energy * 0.20)
		if cfg2 != null and not bool(cfg2.light_volumetric):
			ray_alpha = 0.0
		var moon_rays: bool = false
		var ray_tint: Color = fixture_color
		if not fixture_active and is_instance_valid(_moonlight) and _moonlight.visible \
				and _moonlight.light_energy > 0.02 and deep_night > 0.45:
			moon_rays = true
			ray_alpha = clampf(0.02 + _moonlight.light_energy * 0.045, 0.0, 0.065)
			ray_tint = Color(0.62, 0.76, 0.98)
		_sync_light_beam_visibility(ray_alpha > 0.0 and (fixture_active or moon_rays), ray_tint)
		var ray_color := Color(ray_tint.r, ray_tint.g, ray_tint.b, ray_alpha)
		# Slightly higher exponent → softer cylinder edges (less "solid cone").
		var exponent: float = lerp(1.35, 2.65, (anisotropy + 0.9) / 1.8)
		var filter_neglect: float = 0.0
		if sim != null and sim.has_method("get_filter_clog"):
			filter_neglect = clampf(float(sim.get_filter_clog()) / 0.5, 0.0, 1.0)

		for mat in _god_ray_materials:
			if mat != null:
				mat.set_shader_parameter("beam_color", ray_color)
				if _cfg_node != null:
					mat.set_shader_parameter("beam_posterize", float(_cfg_node.get("beam_posterize")))
				mat.set_shader_parameter("falloff_exponent", exponent)
				mat.set_shader_parameter("water_surface_y", WATER_HEIGHT)
				var clear_ray: float = clampf(float(_cached_water_column.get("transmittance", 1.0)), 0.0, 1.0)
				mat.set_shader_parameter("depth_dissipation", lerpf(0.92, 0.38, clear_ray))
				var sunset_w: float = 0.0
				if _cached_lighting.has("sunset_hour"):
					sunset_w = float(_cached_lighting["sunset_hour"])
				mat.set_shader_parameter("sunset_warmth", clampf(sunset_w, 0.0, 1.0))
				var mulm_extra: float = clampf((float(_mulm_voxels.size()) - 40.0) / 80.0, 0.0, 1.0) * 0.16
				var mature_motes: float = clampf((_hardscape_age_days() - 30.0) / 220.0, 0.0, 1.0)
				# VISUAL_TRUTH #342 — neglected filter media lets fines slip through.
				var shaft_motes: float = clampf(
					dl * 0.22 + mulm_extra + mature_motes * 0.08 + filter_neglect * 0.13, 0.04, 0.5)
				mat.set_shader_parameter("dust_mote_density", shaft_motes)
				mat.set_shader_parameter("mote_density",
					clampf(0.62 + shaft_motes * 0.38 + filter_neglect * 0.08, 0.55, 0.92))
				var streak_night := float(_cached_lighting.get("deep_night", 0.0))
				var streak_lights := bool(_cached_lighting.get("tank_lights_on", true))
				var streak_wave := WorldAtmosphere.surface_wave_speed(streak_lights, streak_night)
				if AccessibilityRuntime.reduced_motion_enabled():
					streak_wave *= 0.35
				mat.set_shader_parameter("streak_speed", streak_wave * 0.0294)
		if _water_material_ref != null and sim != null:
			var flow: float = clampf(float(sim.aeration_flow_rate), 0.0, 1.0)
			var wave_amp: float = 0.022 + flow * 0.020
			if String(sim.aeration_fixture) == "filter":
				wave_amp += flow * 0.014
			var wind: float = float(_room_window_state.get("wind", 0.0)) if _room_has_window() else 0.0
			var wave_boost: float = 1.0
			if _visuals != null and _visuals.has_method("screenshot_boost_active") \
					and _visuals.screenshot_boost_active():
				wave_boost = 1.35
			_water_material_ref.set_shader_parameter("wave_amplitude",
				wave_amp * _water_wave_user_scale() * (1.0 + wind) * wave_boost)
			_water_material_ref.set_shader_parameter("wave2_amplitude", 0.012 * wave_boost)
			var night := float(_cached_lighting.get("deep_night", 0.0))
			var lights_on := bool(_cached_lighting.get("tank_lights_on", true))
			var speed := WorldAtmosphere.surface_wave_speed(lights_on, night)
			if AccessibilityRuntime.reduced_motion_enabled():
				speed *= 0.35
			_water_material_ref.set_shader_parameter("wave_speed", speed)
			if _room_floor_caustic_mat != null:
				_room_floor_caustic_mat.set_shader_parameter("wave_speed", speed)
			VoxelMat.update_substrate_wave_speed(speed)
			var view_radius := 15.5
			if _cfg_node != null:
				view_radius = float(_cfg_node.get("camera_radius"))
			_water_material_ref.set_shader_parameter("camera_radius", view_radius)
			var glint_w: float = maxf(TANK_HALF_W * 1.35, 4.0)
			var glint_x := 0.0
			var cam := _find_tank_camera()
			if cam != null:
				glint_x = sin(cam.global_rotation.y) * TANK_HALF_W * 0.65
			_water_material_ref.set_shader_parameter("fixture_glint_center", glint_x)
			_water_material_ref.set_shader_parameter("fixture_glint_width", glint_w)
			var outlet := Vector2(999.0, 999.0)
			var outflow := 0.0
			var outlet_v: Variant = _flow_equipment.get("outlet", null)
			if outlet_v is Vector3:
				var spout: Vector3 = outlet_v
				outlet = Vector2(spout.x, spout.z)
				outflow = 1.0
			_water_material_ref.set_shader_parameter("outflow_xz", outlet)
			_water_material_ref.set_shader_parameter("outflow_gain", outflow)
		if _room_floor_caustic_mat != null:
			var floor_i: float = maxf(0.0, _last_caustic_intensity)
			if cfg2 != null and not cfg2.light_caustics:
				floor_i = 0.0
			floor_i *= lerpf(0.35, 1.0, deep_night if tank_lights_on else dl * 0.5)
			_room_floor_caustic_mat.set_shader_parameter("caustic_intensity", clampf(floor_i * 0.55, 0.0, 0.85))
			_room_floor_caustic_mat.set_shader_parameter("light_color", beam_color)
			_room_floor_caustic_mat.set_shader_parameter("caustic_phase", caustic_phase)
			_room_floor_caustic_mat.set_shader_parameter("caustic_speed", 0.8 * caustic_speed_scale)
			if _room_floor_caustic != null:
				_room_floor_caustic.visible = floor_i > 0.02 and fixture_active
		if _water_material_ref != null and _flow_field != null \
				and _water_material_ref.get_shader_parameter("pond_wake_activity") != null:
			var probe: Vector3 = Vector3(0.0, WATER_HEIGHT * 0.55, 0.0)
			var fs: float = flow_strength_at(probe)
			_water_material_ref.set_shader_parameter(
				"pond_wake_activity", clampf(fs * 0.45, 0.0, 0.55))
		# Soft fish occluders + substrate blob shadows share one fish[] scan.
		_update_fish_lighting_contributors()



## Extends Main's post-process quality ladder to the costly procedural water
## lighting. Tier zero is always the authored, three-scale look.  The lower
## tiers preserve the broad moving light cues while avoiding dozens of Worley
## distance evaluations per shaded pixel on an overloaded GPU.
func set_aquatic_shader_detail(detail: int) -> void:
	var next: int = clampi(detail, 0, 3)
	if next == _aquatic_shader_detail:
		return
	_aquatic_shader_detail = next
	if _water_material_ref != null:
		_water_material_ref.set_shader_parameter("aquatic_detail", next)
	if _caustics_mat != null:
		_caustics_mat.set_shader_parameter("aquatic_detail", next)
	if _room_floor_caustic_mat != null:
		_room_floor_caustic_mat.set_shader_parameter("aquatic_detail", next)


func _tick_tank_fidelity(sdt: float) -> void:
	if not _caustic_bake_done and Engine.get_process_frames() >= 1:
		BakedCaustics.finish_after_first_frame()
		_caustic_bake_done = true
	if fidelity == null:
		return
	fidelity.tick_cap_toast(sdt)
	# Item 200 — auto-tune ceilings from PerfGovernor budget pressure.
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg != null:
		var pressure: float = float(PerfGovernor.budget_pressure)
		var cur: float = float(cfg.get("pop_cap_pressure_scale"))
		cfg.set("pop_cap_pressure_scale",
			TankFidelityRuntime.auto_tune_cap_scale(pressure, cur))
	# Push the water-column extinction globals. One write per ambient tick
	# (10 Hz) covers every in-tank shader — see palette_tint.gdshaderinc.
	_push_water_column()
	# Feed turbidity spike into water column cosmetics.
	if _water_material_ref != null:
		var water_mat := _water_material_ref
		if fidelity.turbidity_spike > 0.01:
			var cur_t: float = float(water_mat.get_shader_parameter("turbidity_haze"))
			ShaderUniformLedger.write(water_mat, &"turbidity_haze",
				clampf(cur_t + fidelity.turbidity_spike * 0.45, 0.0, 0.95))
		var heater_on := _heater_glow != null
		var low_tier := cfg != null and int(cfg.get("shader_perf_tier")) >= 2
		var shimmer := 0.55 if heater_on else 0.0
		var seam := 0.42 if heater_on else 0.0
		if low_tier:
			shimmer = 0.0
			seam = 0.0
		var heater_shader_pos := Vector3(0.0, -999.0, 0.0)
		if shimmer > 0.01:
			heater_shader_pos = _heater_world_pos
		ShaderUniformLedger.write(water_mat, &"heater_pos", heater_shader_pos)
		ShaderUniformLedger.write(water_mat, &"heater_shimmer", shimmer)
		var side_veil_val := _water_side_veil_amount()
		ShaderUniformLedger.write(water_mat, &"side_veil", side_veil_val)
		ShaderUniformLedger.write(water_mat, &"thermal_seam", seam)
		ShaderUniformLedger.write(water_mat, &"thermal_seam_y",
			lerpf(SUBSTRATE_DEPTH, WATER_HEIGHT, 0.62))
		ShaderUniformLedger.write(water_mat, &"tannin_depth_ramp",
			clampf(tannins * 1.2, 0.0, 1.0))
		var botanical := Vector2(999.0, 999.0)
		var botanical_amt := 0.0
		if not _driftwood_voxels.is_empty() and is_instance_valid(_driftwood_voxels[0]):
			var wood_pos: Vector3 = _driftwood_voxels[0].global_position
			botanical = Vector2(wood_pos.x, wood_pos.z)
			botanical_amt = clampf(tannins, 0.0, 1.0)
		if low_tier:
			botanical_amt = 0.0
		ShaderUniformLedger.write(water_mat, &"botanical_xz", botanical)
		ShaderUniformLedger.write(water_mat, &"botanical_tint", botanical_amt)
		if _film_break_t > 0.0:
			_film_break_t = maxf(0.0, _film_break_t - 0.35)
		var film_amt := 0.0 if low_tier else _film_break_t
		ShaderUniformLedger.write(water_mat, &"film_break", film_amt)
		ShaderUniformLedger.write(water_mat, &"film_break_xz", _film_break_xz)
		ShaderUniformLedger.write(water_mat, &"bed_attenuation", 0.42)
		_food_film = maxf(0.0, _food_film - 0.015)
		var protein := clampf(0.25 - floater_coverage() * 0.2 + _food_film, 0.0, 0.75)
		if low_tier:
			protein = 0.0
		ShaderUniformLedger.write(water_mat, &"protein_film", protein)
		var cone := 0.55
		var mirror := 0.32
		if low_tier:
			cone = 0.0
			mirror = 0.0
		ShaderUniformLedger.write(water_mat, &"turbidity_cone", cone)
		ShaderUniformLedger.write(water_mat, &"underside_mirror", mirror)
		var preset_id: String = String(cfg.get("tank_preset")) if cfg != null else ""
		if preset_id == "valli_jungle" or preset_id == "hex_jungle":
			ShaderUniformLedger.write(water_mat, &"column_own_color", 0.35)
			ShaderUniformLedger.write(water_mat, &"column_tint_rgb", Color(0.45, 0.68, 0.38))
		if String(cfg.get("aeration_type") if cfg != null else "") in ["stick", "disk"]:
			var glow := 0.0 if low_tier else 0.55
			ShaderUniformLedger.write(water_mat, &"bubble_column_glow", glow)
			ShaderUniformLedger.write(water_mat, &"bubble_column_pos",
				Vector3(-TANK_HALF_W * 0.55, SUBSTRATE_DEPTH + 0.3, -TANK_HALF_D * 0.4))
			_bubble_pop_t += 0.1
			if _bubble_pop_t >= 0.45:
				_bubble_pop_t = 0.0
				spawn_burst_ripple(Vector3(
					-TANK_HALF_W * 0.55, WATER_HEIGHT - 0.02, -TANK_HALF_D * 0.4), 0.55)
		if _light_fixture_root != null:
			ShaderUniformLedger.write(water_mat, &"fixture_world_pos",
				_light_fixture_root.global_position)
	# Periodically refresh substrate strata as roots / MTS / mulm change.
	if fmod(Time.get_ticks_msec() / 1000.0, 8.0) < sdt + 0.05:
		_apply_substrate_fidelity_strata()
	# Empty-shell bury drift (#84).
	_tick_empty_shells(sdt)
	# Item 162 — show/hide equipment meshes without rebuilding the tank.
	_apply_equipment_in_frame()


func _apply_equipment_in_frame() -> void:
	# REAL_TANK_FIDELITY #162 — aesthetic choice: hide plumbing/fixtures in shot.
	var visible_now: bool = true
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg != null:
		visible_now = SaveHelpers._flag(cfg.get("equipment_in_frame"), false)
	if bool(get_meta("photo_hide_gear", false)):
		visible_now = false
	for node_name: String in ["Aeration", "Heater"]:
		var n: Node = get_node_or_null(node_name)
		if n is Node3D:
			(n as Node3D).visible = visible_now
	if _light_fixture_root == null:
		return
	# Keep SpotLights so the tank still illuminates; hide fixture body + beams.
	for child in _light_fixture_root.get_children():
		if child is Light3D:
			continue
		if child is Node3D:
			(child as Node3D).visible = visible_now


func wipe_glass_dust(amount: float = 0.85, at: Vector3 = Vector3.INF) -> void:
	# REAL_TANK_FIDELITY #21/#90 — player wipe maintenance action.
	if fidelity != null:
		var where: Vector3 = at
		if not where.is_finite():
			where = Vector3(0.0, WATER_HEIGHT * 0.55, 0.0)
		fidelity.wipe_glass(amount, where)


func disturb_substrate(amount: float = 0.55) -> void:
	# Items 48 — turbidity spike after planting / hardscape moves.
	if fidelity != null:
		fidelity.spike_turbidity(amount)


var _empty_shells: Array = []
# Shells dissolve: once buried they soften over a few sim days and their
# calcium returns to the water as hardness, the way spent shells do in a
# soil tank. Before this they were permanent draw calls that piled up for
# the whole session (snails live 12 minutes).
const EMPTY_SHELL_DISSOLVE_S: float = 1800.0
const EMPTY_SHELL_MAX: int = 40
const EMPTY_SHELL_GH_RETURN: float = 0.02


func spawn_empty_snail_shell(pos: Vector3, color: Color, size: float = 1.0,
		shape: String = "turbo") -> void:
	# REAL_TANK_FIDELITY #83/#109 — persistent empty shell in the low spot.
	var shell := MeshInstance3D.new()
	shell.name = "EmptyShell"
	var s: float = 0.12 * size
	# Ramshorn empties are flatter discs; pond empties stay rounded.
	if shape == "ramshorn":
		shell.mesh = VoxelMat.get_box(Vector3(s * 1.6, s * 0.35, s * 1.6))
	else:
		shell.mesh = VoxelMat.get_box(Vector3(s * 1.4, s * 0.7, s * 1.1))
	var bleach: Color = color.lightened(0.35).lerp(Color8(210, 200, 180), 0.55)
	shell.material_override = VoxelMat.make(bleach)
	# Bias toward the front-glass trough (#84) — shells collect in the low spot.
	var xz := Vector2(pos.x, pos.z)
	if absf(xz.y) < TANK_HALF_D * 0.55:
		xz.y = lerpf(xz.y, TANK_HALF_D * 0.72, 0.55)
	var floor_p: Vector3 = spawn_position_on_floor(xz.x, xz.y, 0.02)
	shell.position = floor_p
	shell.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.3, 0.3))
	add_child(shell)
	_empty_shells.append({"node": shell, "age": 0.0, "bury": 0.0})


func _tick_empty_shells(sdt: float) -> void:
	var kept: Array = []
	# Oldest first: past the cap, the oldest shells dissolve early.
	var excess: int = _empty_shells.size() - EMPTY_SHELL_MAX
	for entry_v in _empty_shells:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var n: Variant = entry.get("node")
		if n == null or not is_instance_valid(n):
			continue
		entry["age"] = float(entry.get("age", 0.0)) + sdt
		if float(entry["age"]) >= EMPTY_SHELL_DISSOLVE_S or excess > 0:
			excess -= 1
			_dissolve_empty_shell(n as Node)
			continue
		# Half-bury over time (#84) — deeper sink into the gravel trough.
		var bury: float = clampf(float(entry["age"]) / 280.0, 0.0, 0.85)
		entry["bury"] = bury
		var node3: Node3D = n as Node3D
		var floor_y: float = column_surface_y(node3.position.x, node3.position.z)
		node3.position.y = floor_y - bury * 0.16
		kept.append(entry)
	_empty_shells = kept
	# Seed a front-glass trough pile on reference valli jungle.
	if _empty_shells.is_empty() and (cfg_preset_is("valli_jungle") or cfg_preset_is("hex_jungle")):
		for i in 14:
			var xz: Vector2 = _sample_substrate_xz(0.35, 0.72)
			xz.y = lerpf(xz.y, TANK_HALF_D * 0.78, 0.65)
			spawn_empty_snail_shell(
				Vector3(xz.x, SUBSTRATE_DEPTH, xz.y),
				Color8(180, 140, 120), randf_range(0.35, 1.15), "ramshorn")


func _dissolve_empty_shell(n: Node) -> void:
	n.queue_free()
	if sim != null and sim.water_chemistry != null:
		sim.water_chemistry.gh = minf(float(sim.water_chemistry.gh) + EMPTY_SHELL_GH_RETURN, 12.0)


func cfg_preset_is(id: String) -> bool:
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	return cfg != null and String(cfg.get("tank_preset")) == id


func _tick_foliage_gust(adt: float) -> void:
	_gust_timer += adt
	if _gust_wave_age < 3.0:
		_gust_wave_age += adt
		VoxelMat.update_foliage_gust(_gust_wave_origin, _gust_wave_radius,
			_gust_wave_age, _gust_wave_dir, _gust_wave_strength)
	if sim != null and not sim.fish.is_empty() \
			and not AccessibilityRuntime.reduced_motion_enabled():
		var fish_i: int = int(_gust_timer * 8.0) % sim.fish.size()
		var swimmer: Node = sim.fish[fish_i]
		if is_instance_valid(swimmer) and swimmer.get("speed") != null \
				and float(swimmer.speed) > 1.05 and swimmer.has_method("effective_size") \
				and float(swimmer.effective_size()) > 1.05:
			var swim_pos: Vector3 = (swimmer as Node3D).global_position
			var heading: Vector3 = Vector3.FORWARD
			if swimmer.get("heading") != null:
				heading = swimmer.heading
			var looked: int = mini(10, sim.plants.size())
			for step in looked:
				var plant: Node = sim.plants[(fish_i + step) % sim.plants.size()]
				if not is_instance_valid(plant) or not plant.has_method("apply_gust_tilt"):
					continue
				if plant.global_position.distance_squared_to(swim_pos) > 2.89:
					continue
				plant.apply_gust_tilt(Vector2(heading.x, heading.z), 0.55)
	if _gust_timer < _gust_next_s:
		return
	_gust_timer = 0.0
	_gust_next_s = randf_range(28.0, 52.0)
	if sim == null:
		return
	if AccessibilityRuntime.reduced_motion_enabled() or sim.plants.is_empty():
		VoxelMat.update_foliage_gust(Vector3.ZERO, 0.0, 3.0, Vector3.RIGHT, 0.0)
		return
	var dir := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	if dir.length_squared() < 1e-4:
		return
	dir = dir.normalized()
	var source: Node3D = sim.plants[randi() % sim.plants.size()] as Node3D
	if source == null or not is_instance_valid(source):
		return
	_gust_wave_origin = source.global_position
	_gust_wave_radius = randf_range(2.2, 4.8)
	_gust_wave_age = 0.0
	_gust_wave_dir = dir
	_gust_wave_strength = randf_range(0.35, 0.75)
	VoxelMat.update_foliage_gust(_gust_wave_origin, _gust_wave_radius,
		0.0, dir, _gust_wave_strength)
	for p in sim.plants:
		if is_instance_valid(p) and p.has_method("apply_gust_tilt"):
			var distance_gain: float = 1.0 - clampf(
				p.global_position.distance_to(_gust_wave_origin) / _gust_wave_radius, 0.0, 1.0)
			if distance_gain > 0.0:
				p.apply_gust_tilt(Vector2(dir.x, dir.z), _gust_wave_strength * distance_gain)


func _lily_pad_shade_at(world_pos: Vector3) -> float:
	var weight: float = 0.0
	var r2: float = WorldWaterVisuals.LOCAL_SHADE_RADIUS * WorldWaterVisuals.LOCAL_SHADE_RADIUS
	for lp in _lily_pads:
		if not is_instance_valid(lp):
			continue
		if not lp.has_method("effective_shade_radius"):
			continue
		var shade_r: float = float(lp.call("effective_shade_radius"))
		if shade_r <= 0.01:
			continue
		var lp_pos: Vector3 = lp.global_position
		var dx: float = lp_pos.x - world_pos.x
		var dz: float = lp_pos.z - world_pos.z
		var d2: float = dx * dx + dz * dz
		if d2 > r2:
			continue
		var falloff: float = 1.0 - sqrt(d2) / WorldWaterVisuals.LOCAL_SHADE_RADIUS
		weight += falloff * shade_r * 0.42
	return clampf(weight / 2.5, 0.0, 0.55)


func query_lily_pads_in_radius(pos: Vector3, radius: float) -> Array:
	var out: Array = []
	var r2: float = radius * radius
	for lp in _lily_pads:
		if not is_instance_valid(lp):
			continue
		var lp_pos: Vector3 = lp.global_position
		if lp.has_method("surface_rest_position"):
			lp_pos = lp.surface_rest_position()
		var dx: float = lp_pos.x - pos.x
		var dz: float = lp_pos.z - pos.z
		if dx * dx + dz * dz <= r2:
			out.append(lp)
	return out


func _nudge_lily_pads_near(pos: Vector3, radius: float = 1.4) -> void:
	var r2: float = radius * radius
	for lp in _lily_pads:
		if not is_instance_valid(lp):
			continue
		var lp_pos: Vector3 = lp.global_position
		var dx: float = lp_pos.x - pos.x
		var dz: float = lp_pos.z - pos.z
		if dx * dx + dz * dz <= r2 and lp.has_method("nudge_ripple"):
			lp.nudge_ripple(clampf(1.4 - sqrt(dx * dx + dz * dz) / radius, 0.35, 1.0))


func _floater_glass_margin(fp: FloatingPlant) -> float:
	return _FLOATER_SURFACE_MARGIN + fp.leaf_size * 0.38


# Soft steering + step clamp so mats drift away from glass before a hard hit.
func _constrain_floater_drift(vel: Vector3, pos: Vector3, margin: float) -> Vector3:
	var push: Vector3 = FaunaBoundary.lateral_push(self, pos, margin, 0.62, vel)
	if push.length_squared() > 1e-6:
		var h_vel: Vector3 = Vector3(vel.x, 0.0, vel.z)
		var outward: Vector3 = -push.normalized()
		var out_spd: float = h_vel.dot(outward)
		if out_spd > 0.0:
			h_vel -= outward * out_spd
		vel = Vector3(h_vel.x, vel.y, h_vel.z)
	var lat: Dictionary = tank_lateral_boundary_info(pos, margin)
	var clearance: float = float(lat.get("clearance", 99.0))
	var inward: Vector3 = lat.get("inward", Vector3.ZERO)
	inward.y = 0.0
	if inward.length_squared() > 1e-6 and clearance < margin * 0.55:
		inward = inward.normalized()
		var nudge: float = (margin * 0.55 - clearance) * 0.55
		vel.x += inward.x * nudge
		vel.z += inward.z * nudge
	var step: float = Vector2(vel.x, vel.z).length()
	if step > 1e-6:
		var ahead: Vector3 = pos + Vector3(vel.x, 0.0, vel.z)
		var ahead_clear: float = float(
			tank_lateral_boundary_info(ahead, margin).get("clearance", 99.0))
		if ahead_clear < step * 0.85:
			var step_scale: float = clampf(ahead_clear / maxf(step * 0.85, 0.01), 0.12, 1.0)
			vel.x *= step_scale
			vel.z *= step_scale
	return vel


# Hard clamp + specular bounce; tangential motion slides along curved glass.
func _resolve_floater_glass(pos: Vector3, vel: Vector3, margin: float,
		surface_y: float) -> Dictionary:
	var px: float = pos.x
	var pz: float = pos.z
	var clamped: Vector2 = clamp_xz_in_tank(px, pz, margin, surface_y)
	var hit: bool = absf(clamped.x - px) > 0.0004 or absf(clamped.y - pz) > 0.0004
	var out_pos: Vector3 = pos
	out_pos.x = clamped.x
	out_pos.z = clamped.y
	var lat: Dictionary = tank_lateral_boundary_info(out_pos, margin)
	var wall_n: Vector3 = lat.get("inward", Vector3.ZERO)
	wall_n.y = 0.0
	if wall_n.length_squared() < 1e-6:
		var xz: Vector2 = Vector2(out_pos.x, out_pos.z)
		if xz.length_squared() > 1e-6:
			wall_n = Vector3(-xz.x, 0.0, -xz.y) / xz.length()
		else:
			wall_n = Vector3(1.0, 0.0, 0.0)
	else:
		wall_n = wall_n.normalized()
	var clearance: float = float(lat.get("clearance", 99.0))
	var h_vel: Vector3 = Vector3(vel.x, 0.0, vel.z)
	if hit or clearance < margin * 0.2:
		var vn: float = h_vel.dot(wall_n)
		if vn < 0.0:
			var tangent: Vector3 = h_vel - wall_n * vn
			h_vel = tangent + wall_n * (-vn * _FLOATER_BOUNCE_DAMP)
		elif hit:
			h_vel += wall_n * lerpf(0.012, 0.038, 1.0 - clampf(clearance / margin, 0.0, 1.0))
	var out_vel: Vector3 = Vector3(h_vel.x, vel.y, h_vel.z)
	if not out_pos.is_finite():
		out_pos = Vector3(clamped.x, pos.y, clamped.y)
	if not out_vel.is_finite():
		out_vel = Vector3.ZERO
	return {"position": out_pos, "vel": out_vel}


# Floaters v2 surface physics: meniscus drift, raft cohesion, soft collision,
# glass bounce, filter shove, ripple bob, daughter tether. 10 Hz + adt.
func _drift_floaters(adt: float) -> void:
	_floater_t += adt
	var surface_y: float = floater_surface_y()
	_sanitize_floater_positions()
	_rebuild_floater_grid()
	_dead_floaters_scratch.clear()
	# Global surface current: filter return + slow room air drift.
	var drift_vec: Vector3 = Vector3.ZERO
	if sim != null and sim.filter_intake_pos != Vector3.ZERO:
		var jet: Vector3 = sim.filter_intake_pos
		jet.y = 0.0
		if jet.length_squared() > 1e-4:
			# Return jet pushes mats away from the intake corner.
			drift_vec = -jet.normalized() * 0.028
	drift_vec += Vector3(sin(_floater_t * 0.08), 0, cos(_floater_t * 0.06)) * 0.018
	# REAL_TANK_FIDELITY #55 — bias mats toward downwind / down-current glass.
	drift_vec += Vector3(signf(drift_vec.x) * 0.012, 0.0, signf(drift_vec.z) * 0.010)
	var flow_probe: Vector3 = sample_flow(Vector3(0.0, surface_y - 0.05, 0.0))
	if flow_probe.length_squared() > 1e-6:
		drift_vec += Vector3(flow_probe.x, 0.0, flow_probe.z) * 0.04
	var dance_pull: Vector3 = Vector3.ZERO
	var dance_strength: float = 0.0
	var mc: Node = AppServices.music_context() if TopdownMotion.pond_active else null
	if mc != null:
		if mc.has_method("get_context"):
			var ctx: Dictionary = mc.get_context()
			if SaveHelpers._flag(ctx.get("active", false), false) and float(ctx.get("energy", 0.0)) > 0.35:
				dance_strength = clampf(float(ctx.get("energy", 0.0)) * 0.42, 0.0, 0.55)
				if sim != null and sim.has_method("_school_centroid_xz"):
					dance_pull = sim._school_centroid_xz()
	surface_drift_vec = drift_vec
	for f in _floaters:
		if not is_instance_valid(f):
			_dead_floaters_scratch.append(f)
			continue
		if not (f is FloatingPlant):
			continue
		var fp: FloatingPlant = f
		if fp.turion_buried:
			continue
		var margin: float = _floater_glass_margin(fp)
		var iid: int = fp.get_instance_id()
		var vel: Vector3 = _floater_vel.get(iid, Vector3.ZERO)
		var ph: float = fp.get_meta("phase", 0.0)
		vel += drift_vec * adt
		if dance_strength > 0.05:
			vel += TopdownMotion.floater_dance_pull(dance_strength, dance_pull, fp.position) * adt * 18.0
		if sim != null:
			for fish_n in sim.fish:
				if not is_instance_valid(fish_n) or fish_n.get("_dying") == true:
					continue
				var fish_pos: Vector3 = fish_n.global_position
				if fish_pos.y > surface_y - 1.8:
					continue
				var sep_x: float = fp.position.x - fish_pos.x
				var sep_z: float = fp.position.z - fish_pos.z
				var d2: float = sep_x * sep_x + sep_z * sep_z
				if d2 < 2.8 and d2 > 0.02:
					var push: Vector3 = Vector3(sep_x, 0.0, sep_z).normalized() * adt * 0.85
					fp.position.x += push.x
					fp.position.z += push.z
					vel += push * 2.2
		var neighbors: Array = query_floaters_in_radius(fp.position, 0.75, true)
		# Surface-tension cohesion — drift toward raft centroid, not tank center.
		if neighbors.size() > 1 and neighbors.size() < 14:
			var centroid: Vector3 = Vector3.ZERO
			var n_n: int = 0
			for nb in neighbors:
				if nb == fp:
					continue
				var nb_pos: Vector3 = (nb as FloatingPlant).position
				if not nb_pos.is_finite():
					continue
				centroid += nb_pos
				n_n += 1
			if n_n > 0:
				centroid /= float(n_n)
				var to_c: Vector3 = centroid - fp.position
				to_c.y = 0.0
				var dist_c: float = to_c.length()
				var pack: float = clampf(float(neighbors.size()) / 10.0, 0.0, 1.0)
				if dist_c > 0.14 and dist_c < 1.6 and to_c.length_squared() > 1e-6:
					var cohesion: float = lerpf(0.14, 0.03, pack) * fp.vitality
					vel += to_c.normalized() * adt * cohesion
		# Soft meniscus collision — floaters push apart instead of stacking.
		for nb in neighbors:
			if nb == fp:
				continue
			var other: FloatingPlant = nb
			if not other.position.is_finite():
				continue
			var sep: Vector3 = fp.position - other.position
			sep.y = 0.0
			var dist: float = sep.length()
			var min_sep: float = maxf(0.14, (fp.leaf_size + other.leaf_size) * 0.52)
			if fp.morph in ["duckweed", "azolla"]:
				min_sep = maxf(min_sep, 0.22)
			if dist < min_sep and dist > 1e-4:
				var push: Vector3 = sep.normalized() * (min_sep - dist)
				fp.position.x += push.x * 0.72
				fp.position.z += push.z * 0.72
				vel += push * (3.4 * adt)
			elif dist <= 1e-4:
				var jitter := Vector3(randf() - 0.5, 0.0, randf() - 0.5)
				if jitter.length_squared() > 1e-6:
					jitter = jitter.normalized() * min_sep * 0.35
					fp.position.x += jitter.x
					fp.position.z += jitter.z
		if sim != null and sim.filter_intake_pos != Vector3.ZERO:
			var to_out: Vector3 = fp.position - sim.filter_intake_pos
			to_out.y = 0.0
			var d_out: float = to_out.length()
			if d_out < 1.2 and d_out > 0.01:
				vel += to_out.normalized() * adt * (1.2 - d_out) * 0.42
		var snagged: bool = _hardscape_cover_density(fp.position.x, fp.position.z, 0.3) > 0.35
		if snagged:
			vel *= 0.12
		else:
			vel.x += sin(_floater_t * 0.15 + ph) * 0.022 * adt
			vel.z += cos(_floater_t * 0.12 + ph * 1.3) * 0.022 * adt
		# Daughter tether — spring to bud offset, not a fixed corner bias.
		if fp.linked_parent_id != "" and fp.tether_timer < 4.5:
			fp.tether_timer += adt
			var parent_v: Variant = _floater_by_id.get(fp.linked_parent_id)
			if is_instance_valid(parent_v) and parent_v is FloatingPlant:
				var parent: FloatingPlant = parent_v
				if parent.position.is_finite():
					var rest: Vector3 = fp.get_meta("tether_offset", Vector3.ZERO)
					if rest.length_squared() < 1e-6:
						rest = fp.position - parent.position
						rest.y = 0.0
						fp.set_meta("tether_offset", rest)
					var anchor: Vector3 = parent.position + rest
					anchor.y = surface_y
					var spring: float = clampf(fp.tether_timer / 2.8, 0.0, 1.0)
					var to_anchor: Vector3 = anchor - fp.position
					to_anchor.y = 0.0
					if to_anchor.length_squared() > 1e-6:
						vel += to_anchor.normalized() * adt * lerpf(1.0, 0.35, spring)
		vel = _constrain_floater_drift(vel, fp.position, margin)
		if not vel.is_finite():
			vel = Vector3.ZERO
		fp.position.x += vel.x
		fp.position.z += vel.z
		var glass: Dictionary = _resolve_floater_glass(
			fp.position, vel, margin, surface_y)
		fp.position = glass["position"]
		vel = glass["vel"]
		if vel is Vector3 and not (vel as Vector3).is_finite():
			vel = Vector3.ZERO
		vel *= _FLOATER_DRAG
		var ripple_bob: float = sin(_floater_t * 0.7 + ph + fp.position.x * 0.4) * 0.015
		fp.position.y = surface_y - fp.surface_sink() + ripple_bob
		if fp.spin_rate > 0.0:
			fp.rotation.y += adt * fp.spin_rate
		_sanitize_floater_node(fp, surface_y)
		_floater_vel[iid] = vel
	for df in _dead_floaters_scratch:
		_floaters.erase(df)
		_floater_vel.erase(df.get_instance_id() if is_instance_valid(df) else 0)


# Lily-pad + math-plant (nautilus / cattail / moss) sway. Their tick() advances
# an internal sin phase, so running at 10 Hz with accumulated dt keeps the sway
# rate identical — slow sway reads as perfectly smooth at 10 Hz.
func _music_visual_node() -> Node:
	var mc := AppServices.music_context()
	if mc != null and mc.is_active():
		return mc
	var mr := get_tree().get_first_node_in_group("music_reactive")
	if mr != null and mr.has_method("is_active") and mr.is_active():
		return mr
	return null


func _sway_surface_plants(adt: float) -> void:
	var sway_dt: float = adt * AccessibilityRuntime.motion_scale()
	var mv := _music_visual_node()
	if mv != null and mv.has_method("plant_sway_mult"):
		sway_dt *= float(mv.plant_sway_mult())
	var ecology_biomass: float = 0.0
	for mp in _math_plants:
		if not is_instance_valid(mp):
			continue
		if mp.has_method("tick"):
			mp.tick(sway_dt)
		ecology_biomass += _tick_surface_plant_ecology(mp, adt)
	_lily_pad_t += adt
	for lp in _lily_pads:
		if not is_instance_valid(lp):
			continue
		if lp.has_method("tick"):
			lp.tick(sway_dt)
		ecology_biomass += _tick_surface_plant_ecology(lp, adt)
	# Holistic #141 — floaters share the same ecology budget as other surface flora.
	for f in _floaters:
		if not is_instance_valid(f) or not (f is FloatingPlant):
			continue
		var fp: FloatingPlant = f
		if fp.turion_buried:
			continue
		ecology_biomass += _tick_surface_plant_ecology(fp, adt)
	_surface_plant_biomass = ecology_biomass
	if sim != null:
		sim.surface_plant_biomass = ecology_biomass
	for id_v in _surface_ecology_adapters.keys():
		var cached: Variant = _surface_ecology_adapters[id_v]
		if cached == null or not cached.is_alive():
			_surface_ecology_adapters.erase(id_v)


func _tick_surface_plant_ecology(host: Node, dt: float) -> float:
	var id: int = host.get_instance_id()
	var adapter: Variant = _surface_ecology_adapters.get(id)
	if adapter == null:
		adapter = PlantEcologyAdapterScript.new(host)
		_surface_ecology_adapters[id] = adapter
	adapter.tick(dt, sim.substrate if sim != null else null, sim)
	return float(adapter.biomass())


func surface_plant_biomass() -> float:
	return _surface_plant_biomass


# ---- Materials ----

func _solid_mat(color: Color, pos: Vector3 = Vector3.ZERO) -> ShaderMaterial:
	var c: Color = color
	if pos != Vector3.ZERO:
		var h: float = fposmod(sin(pos.x * 11.7 + pos.y * 7.3 + pos.z * 5.9) * 12961.7, 1.0)
		c = color.lightened(h * 0.14 - 0.05).darkened(0.06 * (1.0 - h))
	return VoxelMat.make(c)


func _fauna_mat(color: Color) -> ShaderMaterial:
	return VoxelMat.make_fauna(color)


func _glass_mat() -> ShaderMaterial:
	var shape_id: float = 0.0
	if TANK_SHAPE == "cylinder":
		shape_id = 1.0
	elif TANK_SHAPE == "sphere":
		shape_id = 2.0
	_glass_material_ref = VoxelMat.make_glass(shape_id, WATER_HEIGHT)
	return _glass_material_ref


func _water_mat() -> ShaderMaterial:
	var shallow := Color(C_WATER_SHALLOW.r, C_WATER_SHALLOW.g, C_WATER_SHALLOW.b, 0.12)
	var deep := Color(C_WATER_DEEP.r, C_WATER_DEEP.g, C_WATER_DEEP.b, 0.20)
	var m := VoxelMat.make_water(shallow, deep, SUBSTRATE_DEPTH, WATER_HEIGHT)
	m.set_shader_parameter("wave_amplitude", 0.028)
	m.set_shader_parameter("wave_scale", _water_wave_scale())
	m.set_shader_parameter("caustic_intensity", 0.55)
	m.set_shader_parameter("aquatic_detail", maxi(_aquatic_shader_detail, 0))
	var shape_id: float = 0.0
	if TANK_SHAPE == "cylinder":
		shape_id = 1.0
	elif TANK_SHAPE == "sphere":
		shape_id = 2.0
	m.set_shader_parameter("tank_shape_id", shape_id)
	m.set_shader_parameter("vessel_style", _vessel_style())
	return m


func _vessel_style() -> float:
	var id := ""
	if _cfg_node != null:
		id = str(_cfg_node.get("tank_preset"))
	if id == "fishbowl" or TANK_SHAPE == "sphere":
		return 1.0
	if id == "round_column" or TANK_SHAPE == "cylinder":
		return 2.0
	if id == "hex_pan" or TANK_SHAPE == "hex":
		return 3.0
	if id == "rimless_60p":
		return 4.0
	if id == "nano_5g":
		return 5.0
	if id == "long_20g" or id == "standard_120g":
		return 6.0
	return 0.0


func _vessel_trim_profile() -> String:
	if _cfg_node != null and _cfg_node.has_method("resolve_vessel_trim_profile"):
		return str(_cfg_node.call("resolve_vessel_trim_profile"))
	return "black_plastic"


func _vessel_silicone_style() -> String:
	if _cfg_node != null and _cfg_node.has_method("resolve_vessel_silicone_style"):
		return str(_cfg_node.call("resolve_vessel_silicone_style"))
	return "black"


func _vessel_trim_kit_colors(profile: String) -> Dictionary:
	# VISUAL_TRUTH_500 #108 — trim strip + highlight per kit profile.
	match profile:
		"oak_veneer":
			return {
				"top_strip": Color8(72, 46, 28),
				"top_hi": Color8(168, 122, 80),
				"base_strip": Color8(86, 52, 30),
				"base_hi": Color8(150, 106, 68),
			}
		"aluminium":
			return {
				"top_strip": Color8(96, 100, 106),
				"top_hi": Color8(210, 216, 224),
				"base_strip": Color8(104, 108, 114),
				"base_hi": Color8(196, 202, 210),
			}
		_:
			return {
				"top_strip": Color8(18, 18, 22),
				"top_hi": Color8(214, 224, 232),
				"base_strip": Color8(8, 8, 10),
				"base_hi": Color8(70, 74, 78),
			}


# Shape-aware particle emission — box tanks use rectangular extents; curved
# tanks use ring/sphere so ripples and haze don't spawn in the void outside glass.
func configure_meniscus_emission(pm: ParticleProcessMaterial, band_height: float = 0.02) -> void:
	if TANK_SHAPE == "cylinder":
		var r: float = _footprint().effective_radius(0.5)
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_radius = r
		pm.emission_ring_inner_radius = 0.0
		pm.emission_ring_height = band_height
	elif TANK_SHAPE == "sphere":
		var r: float = _footprint().effective_radius(0.45)
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = r * 0.88
	else:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(
			TANK_HALF_W - 0.5, band_height, TANK_HALF_D - 0.5)


func configure_column_emission(pm: ParticleProcessMaterial, half_height: float,
		inset: float = 0.65) -> void:
	if TANK_SHAPE == "cylinder":
		var r: float = _footprint().effective_radius(inset)
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_radius = r
		pm.emission_ring_inner_radius = 0.0
		pm.emission_ring_height = half_height
	elif TANK_SHAPE == "sphere":
		var r: float = _footprint().effective_radius(inset)
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = r * 0.72
	else:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(
			TANK_HALF_W - 0.8, half_height, TANK_HALF_D - 0.8)


# ---- Static environment builders ----

func _add_cube(parent: Node, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMat.get_box(size)
	mi.position = pos
	if mat != null:
		mi.material_override = mat
	parent.add_child(mi)
	return mi


# Public so main.gd / aquascape mode can clamp clicks to the tank footprint.
func is_inside_tank(x: float, z: float, margin: float = 0.0, world_y: float = NAN) -> bool:
	if is_nan(world_y):
		world_y = SUBSTRATE_DEPTH
	return _footprint().is_inside(x, z, margin, world_y)


func clamp_xz_in_tank(x: float, z: float, margin: float = 0.25,
		world_y: float = NAN) -> Vector2:
	return _footprint().clamp_inside(x, z, margin, world_y)


func fits_plant_at(x: float, z: float, radius: float, margin: float = 0.25,
		world_y: float = NAN) -> bool:
	if is_nan(world_y):
		world_y = column_surface_y(x, z)
	return _footprint().fits_point_with_radius(x, z, radius, margin, world_y)


func lateral_room_at(x: float, z: float, margin: float = 0.25,
		world_y: float = NAN) -> float:
	if is_nan(world_y):
		world_y = column_surface_y(x, z)
	return _footprint().lateral_room(x, z, margin, world_y)


func tank_boundary_info(p: Vector3, margin: float = 0.25) -> Dictionary:
	return _footprint().boundary_info(p.x, p.y, p.z, margin)


func tank_lateral_boundary_info(p: Vector3, margin: float = 0.25) -> Dictionary:
	return _footprint().lateral_boundary_info(p.x, p.y, p.z, margin)


func tank_vertical_boundary_info(p: Vector3, margin: float = 0.25,
		floor_band: float = -1.0, ceil_band: float = -1.0) -> Dictionary:
	var fb: float = 0.50 if floor_band < 0.0 else floor_band
	var cb: float = 0.42 if ceil_band < 0.0 else ceil_band
	return _footprint().vertical_boundary_info(p.x, p.y, p.z, margin, fb, cb)


func preferred_y_at(x: float, z: float, frac: float, floor_y: float = NAN) -> float:
	# Holistic #081: preferred_y_frac maps the full water column (0=substrate,
	# 1=surface). Swim margins stay in locomotion; do not bake them into frac.
	return _footprint().column_fraction_to_y(x, z, frac, 0.0, floor_y)


func toggle_motion_debug() -> bool:
	if motion_debug == null:
		return false
	motion_debug.toggle()
	return motion_debug.enabled


func clamp_plant_site(x: float, z: float, radius: float, margin: float = 0.25,
		world_y: float = NAN) -> Vector2:
	if is_nan(world_y):
		world_y = column_surface_y(x, z)
	var fp := _footprint()
	# Horizontal clamp uses the substrate disk — same fix as spawn_position_on_floor.
	var xz: Vector2 = fp.clamp_inside(x, z, margin + radius, SUBSTRATE_DEPTH)
	if fp.fits_point_with_radius(xz.x, xz.y, radius, margin, world_y):
		return xz
	# Search in rings around the requested site — never collapse to tank center
	# (that turned sphere/cylinder edge spawns into a single central pile).
	for ring in [0.12, 0.24, 0.36, 0.50, 0.65, 0.82]:
		for seg in 8:
			var ang: float = float(seg) * TAU / 8.0
			var q: Vector2 = xz + Vector2(cos(ang), sin(ang)) * (radius + ring)
			q = fp.clamp_inside(q.x, q.y, margin + radius, SUBSTRATE_DEPTH)
			if fp.fits_point_with_radius(q.x, q.y, radius, margin, world_y):
				return q
	for _i in 12:
		var jitter: Vector2 = Vector2(
			_rng.randf_range(-0.75, 0.75), _rng.randf_range(-0.75, 0.75))
		var q2: Vector2 = fp.clamp_inside(
			xz.x + jitter.x, xz.y + jitter.y, margin + radius, SUBSTRATE_DEPTH)
		if fp.fits_point_with_radius(q2.x, q2.y, radius, margin, world_y):
			return q2
	return xz


func clamp_xyz_in_tank(p: Vector3, margin: float = 0.25,
		body_radius: float = 0.0) -> Vector3:
	if not p.is_finite():
		p = Vector3.ZERO
	var total_margin: float = margin + maxf(0.0, body_radius)
	var c: Vector3 = _footprint().clamp_inside_3d(p, total_margin)
	c = SaveHelpers.sanitize_vec3(c, p)
	if p.y <= WATER_HEIGHT + 0.12:
		c.y = minf(c.y, WATER_HEIGHT - total_margin)
	if body_radius > 0.0 and not _footprint().fits_point_with_radius(
			c.x, c.z, body_radius, margin, c.y):
		var xz: Vector2 = _footprint().clamp_inside(p.x, p.z, margin + body_radius, c.y)
		c.x = xz.x
		c.z = xz.y
		c = _footprint().clamp_inside_3d(c, total_margin)
	return SaveHelpers.sanitize_vec3(c, p)


func enforce_entity_in_tank(node: Node3D, margin: float = 0.25,
		body_radius: float = 0.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	var total_m: float = margin + maxf(0.0, body_radius)
	var c: Vector3 = clamp_xyz_in_tank(node.global_position, margin, body_radius)
	node.global_position = c
	if is_inside_tank_volume(c.x, c.y, c.z, total_m * 0.5):
		return
	# Curved / polygon tanks can still fail the volume probe after clamp.
	# Slide onto the nearest wall — never snap to tank center (reads as a bounce).
	var info: Dictionary = tank_lateral_boundary_info(c, total_m * 0.55)
	var inward: Vector3 = info.get("inward", Vector3.ZERO)
	inward.y = 0.0
	if inward.length_squared() > 1e-6:
		node.global_position = boundary_point_on_wall(
			c.y, inward.normalized(), total_m * 0.45)
	else:
		node.global_position = clamp_xyz_in_tank(c, margin + 0.08, body_radius)


func _enforce_all_life_bounds() -> void:
	if sim == null:
		return
	# Fauna bounds (fish, shrimp, snails, eggs, waste) are enforced on the
	# same cadence by sim_driver._enforce_all_fauna_in_tank — skip here to
	# avoid walking the same arrays twice every ~0.22 s.
	for a in sim.algae:
		if is_instance_valid(a) and a is Node3D:
			enforce_entity_in_tank(a as Node3D, 0.22, 0.12)
	# Microfauna self-clamp inside the MicrofaunaSwarm tick — no per-node pass.
	if wriggle_root != null:
		for w in wriggle_root.get_children():
			if is_instance_valid(w) and w is Node3D:
				enforce_entity_in_tank(w as Node3D, 0.20, 0.06)


func is_inside_tank_volume(x: float, y: float, z: float, margin: float = 0.0) -> bool:
	return _footprint().is_inside_3d(x, y, z, margin)


func clamp_to_tank(p: Vector3, margin: float = 0.2) -> Vector3:
	return clamp_xyz_in_tank(p, margin)


func clamp_emergent_in_tank(p: Vector3, margin: float = 0.25) -> Vector3:
	# Canopy / flowers may rise above the water line (sphere bowl opening).
	if TANK_SHAPE == "sphere":
		return _footprint().clamp_inside_3d(p, margin)
	return clamp_xyz_in_tank(p, margin)


func _footprint() -> TankFootprint:
	if _footprint_cache == null:
		_footprint_cache = TankFootprint.from_values(TANK_SHAPE, TANK_HALF_W, TANK_HALF_D)
		_footprint_cache.substrate_y = SUBSTRATE_DEPTH
		_footprint_cache.water_y = WATER_HEIGHT
		_footprint_cache.tank_height = TANK_HEIGHT
	return _footprint_cache


func _water_wave_scale() -> float:
	var fp := _footprint()
	var span: float = maxf(fp.half_w * 2.0, fp.half_d * 2.0)
	return clampf(2.8 / maxf(span, 1.2), 0.28, 0.55)


func _apply_water_wave_scale_uniforms() -> void:
	var ws: float = _water_wave_scale()
	if _caustics_mat != null:
		_caustics_mat.set_shader_parameter("wave_scale", ws)
	VoxelMat.update_substrate_wave_scale(ws)


# Public XZ sampler. Used by SimDriver when it needs a random tank-interior
# position for algae or anything else spawned at runtime, without exposing
# the private RNG / sampling internals.
func sample_xz_in_tank(margin: float = 0.4) -> Vector2:
	return _footprint().random_point(margin, _rng)


func _is_inside_tank(x: float, z: float, margin: float = 0.0) -> bool:
	return _footprint().is_inside(x, z, margin)


func _substrate_voxel_ok(x: float, y: float, z: float, margin: float) -> bool:
	if TANK_SHAPE == "sphere":
		return _sphere_substrate_voxel_ok(x, y, z, margin)
	return _footprint().is_substrate_voxel(x, y, z, margin)


# Aquascape sculpting: allow stacking above the default substrate depth up to
# the water line, as long as XZ stays inside the tank footprint.
func _sculpt_voxel_ok(x: float, y: float, z: float, margin: float) -> bool:
	if y < -0.05 or y > WATER_HEIGHT - 0.35:
		return false
	if TANK_SHAPE == "sphere":
		return _sphere_sculpt_voxel_ok(x, y, z, margin)
	return _footprint().is_inside(x, z, margin)


func _sphere_sculpt_voxel_ok(x: float, y: float, z: float, margin: float) -> bool:
	var bowl: Dictionary = _sphere_bowl_params()
	if bowl.is_empty():
		return false
	var R: float = float(bowl["R"]) - margin - 0.14
	var cy: float = float(bowl["cy"])
	if y < 0.0 or y > WATER_HEIGHT - 0.35:
		return false
	var r_max: float = _bowl_ring_radius(R, cy, y)
	if y < cy - 0.05:
		var dy_below: float = cy - y
		if dy_below > R:
			return false
		r_max = minf(r_max, sqrt(maxf(0.0, R * R - dy_below * dy_below)))
	return x * x + z * z <= r_max * r_max


func _terrain_cell_ok(x: float, y: float, z: float, margin: float) -> bool:
	# Bed cells live in the substrate prism; stacked sculpt rows sit above
	# substrate_y but below SUBSTRATE_DEPTH + one cell — they must still render.
	if y <= SUBSTRATE_DEPTH + TerrainVoxelGrid.CELL_SIZE * 0.6:
		if _substrate_voxel_ok(x, y, z, margin):
			return true
	return _sculpt_voxel_ok(x, y, z, margin)


func _sample_point_in_tank(y_min: float, y_max: float, margin: float = 0.35) -> Vector3:
	return _footprint().random_point_in_volume(y_min, y_max, margin, _rng)


# Shape-aware 3D spawn for fish — spreads schools through the water column,
# critical for dome bowls where the usable XZ ring shrinks with height.
func _apply_founding_cohort_spread(g: Dictionary, i: int, count: int) -> void:
	if count <= 1:
		return
	# Vertical spread on every tank shape — schools shouldn't seed as one slab —
	# but across the SPECIES band, not the whole column (FishDepthBands: the
	# old 10%..86% ladder erased depth stratification between species).
	g["preferred_y_frac"] = _FishDepthBands.cohort_frac(g, i, count,
		randf_range(-1.0, 1.0), _REF_SUBSTRATE_Y, _REF_COLUMN_HEIGHT)
	# Ring-seed home territories so patrol zones cover the footprint from day one.
	var fp := _footprint()
	var ring_a: float = TAU * float(i) / float(count) + randf_range(-0.3, 0.3)
	var ring_r: float = fp.effective_radius(0.35) * randf_range(0.40, 0.88)
	g["home_x"] = cos(ring_a) * ring_r
	g["home_z"] = sin(ring_a) * ring_r


func _fish_spawn_body_radius(g: Dictionary) -> float:
	var voxel_scale: float = float(g.get("adult_voxel_scale", 0.18))
	var max_g: float = float(g.get("max_growth", 1.35))
	return clampf(voxel_scale * 7.5 * max_g * 0.42, 0.32, 1.1)


func _spawn_pos_clear_of_fish(pos: Vector3, body_r: float) -> bool:
	if fauna_root == null:
		return true
	for c in fauna_root.get_children():
		if not is_instance_valid(c) or not (c is Fish):
			continue
		var other: Fish = c as Fish
		if other._dying:
			continue
		var sep: float = body_r + clampf(other.adult_voxel_scale * other._maturity_scale() * 2.2, 0.28, 0.9)
		if other.global_position.distance_squared_to(pos) < sep * sep:
			return false
	return true


func _sample_fish_spawn_pos(g: Dictionary = {}) -> Vector3:
	var y_min: float = SUBSTRATE_DEPTH + 0.35
	var y_max: float = WATER_HEIGHT - 0.45
	var col: float = maxf(0.5, y_max - y_min)
	var col_frac: float = randf()
	if g.has("preferred_y_frac"):
		col_frac = clampf(float(g["preferred_y_frac"]), 0.05, 0.95)
	elif g.has("preferred_y"):
		col_frac = clampf((float(g["preferred_y"]) - SUBSTRATE_DEPTH) / col, 0.05, 0.95)
	col_frac = clampf(col_frac + randf_range(-0.1, 0.1), 0.05, 0.95)
	var body_r: float = _fish_spawn_body_radius(g)
	var fallback: Vector3 = clamp_xyz_in_tank(_sample_point_in_tank(y_min, y_max, 0.35), 0.35)
	for _attempt in 40:
		var pt: Vector3
		if TANK_SHAPE == "sphere" or TANK_SHAPE == "cylinder":
			var target_y: float = lerpf(y_min, y_max, col_frac)
			pt = _sample_point_in_tank(
				target_y - col * 0.08, target_y + col * 0.08, 0.35)
			if not is_inside_tank_volume(pt.x, pt.y, pt.z, 0.32):
				continue
			pt = clamp_xyz_in_tank(pt, 0.35)
		else:
			var target_y: float = lerpf(y_min, y_max, col_frac)
			pt = clamp_xyz_in_tank(_sample_point_in_tank(
				target_y - col * 0.08, target_y + col * 0.08, 0.35), 0.35)
		if _spawn_pos_clear_of_fish(pt, body_r):
			return pt
		fallback = pt
	return fallback


func _substrate_edge_bias(default: float = 0.48) -> float:
	if TANK_SHAPE == "sphere":
		return default
	if TANK_SHAPE == "cylinder":
		return default * 0.45
	return 0.0


# Ecology-driven carrying capacities (soft limits from tank volume + state).
func _tank_volume_proxy() -> float:
	var fp := _footprint()
	var r: float = fp.effective_radius(0.35)
	var col: float = maxf(1.0, WATER_HEIGHT - SUBSTRATE_DEPTH)
	return r * r * col


func algae_carrying_capacity() -> int:
	var bloom: float = float(sim.bloom_intensity) if sim != null else 0.0
	return maxi(24, int(_tank_volume_proxy() * (1.8 + bloom * 2.2)))


# Apply the player's density budget + the hard node ceiling to a soft
# ecological capacity. Goes through the node path rather than the bare
# autoload identifier so this file still compiles under the headless
# `extends SceneTree` smoke scripts, which run without autoloads.
func _pop_cap(kind: String, soft: int) -> int:
	var cfg: Node = AppServices.tank_config()
	if cfg == null or not cfg.has_method("population_cap"):
		return soft
	return int(cfg.population_cap(kind, soft))


func snail_carrying_capacity() -> int:
	return _pop_cap("snail", maxi(4, int(_tank_volume_proxy() * 0.22)))


func shrimp_carrying_capacity() -> int:
	return _pop_cap("shrimp", maxi(6, int(_tank_volume_proxy() * 0.38)))


# Fraction of a grazer's hunger climb the glass/wood/leaf biofilm covers.
# A mature film feeds about half the carrying capacity almost fully; past that
# it is shared thinner, so algae, waste and leaves decide whether a colony
# grows. Without it the Walstad cleanup crew starved out within fifteen
# minutes (temporal soak: shrimp 22 -> 2, snails 13 -> 3). Cached per frame -
# every snail and shrimp asks.
const BIOFILM_GRAZE_MAX_SHARE: float = 0.95
var _graze_share_frame: int = -1
var _graze_share: Dictionary = {}


func biofilm_graze_share(kind: String) -> float:
	var frame: int = Engine.get_process_frames()
	if frame != _graze_share_frame:
		_graze_share_frame = frame
		_graze_share.clear()
	if _graze_share.has(kind):
		return float(_graze_share[kind])
	var film: float = clampf(biofilm_progress / 0.7, 0.0, 1.0)
	var n: int = 0
	var cap: int = 1
	if sim != null:
		if kind == "snail":
			n = int(sim.snail_count)
			cap = snail_carrying_capacity()
		else:
			n = sim.shrimp.size()
			cap = shrimp_carrying_capacity()
	var support: float = clampf(float(cap) * 0.5 / float(maxi(n, 1)), 0.0, 1.0)
	var share: float = BIOFILM_GRAZE_MAX_SHARE * film * support
	_graze_share[kind] = share
	return share


# Hard ceiling on live Plant nodes. Plants had no global limit — runner
# propagation only self-limited spatially, so a dense carpet scape left
# running for hours could grow node count without bound. `propagate_plant`
# and the autonomous branch of `spawn_seedling` both consult this.
func plant_carrying_capacity() -> int:
	var soft: int = maxi(12, int(_tank_volume_proxy() * 2.6))
	return _pop_cap("plant", soft)


func plants_at_capacity() -> bool:
	if sim == null:
		return false
	return sim.plants.size() >= plant_carrying_capacity()


# `along` (-1..1) slides the scan origin along the wall, so a colony can be
# spread across a wall instead of every founder landing at its centre.
func boundary_point_on_wall(y: float, wall_n: Vector3, inset: float = 0.07,
		along: float = 0.0) -> Vector3:
	var n: Vector3 = wall_n.normalized()
	if n.dot(Vector3.UP) > 0.85:
		var xz: Vector2 = _sample_substrate_xz(0.35, 0.18, 0.15)
		return clamp_xyz_in_tank(
			Vector3(xz.x, SUBSTRATE_DEPTH + 0.08, xz.y), 0.32, 0.08)
	var fp := _footprint()
	var from := Vector3(0.0, y, 0.0)
	if absf(along) > 0.001:
		var tangent := Vector3(-n.z, 0.0, n.x)
		var reach: float = absf(tangent.x) * fp.half_w + absf(tangent.z) * fp.half_d
		from += tangent * clampf(along, -1.0, 1.0) * reach * 0.82
	var dir: Vector3 = -n
	if dir.length_squared() < 1e-6:
		dir = Vector3(1.0, 0.0, 0.0)
	dir = dir.normalized()
	var max_scan: float = maxf(fp.half_w, fp.half_d) * 2.4
	var step: float = maxf(0.08, max_scan / 56.0)
	var last_good: Vector3 = from
	var dist: float = 0.0
	while dist <= max_scan:
		var q: Vector3 = from + dir * dist
		if fp.is_inside_3d(q.x, q.y, q.z, 0.22):
			last_good = q
		elif dist > step:
			return clamp_xyz_in_tank(last_good + n * inset, 0.30, 0.08)
		dist += step
	return clamp_xyz_in_tank(last_good + n * inset, 0.30, 0.08)


func _snail_founder_layout_hex(is_saltwater: bool) -> Array:
	var corners: Array = _tank_footprint_corners()
	var y_fracs: Array = [0.32, 0.52, 0.28, 0.46, 0.38, 0.58]
	var shapes_fw: Array = ["turbo", "apple", "turbo", "turbo", "apple", "turbo"]
	var out: Array = []
	var count: int = mini(6, 8 if is_saltwater else 6)
	# Reference presets (item 93) boost the colony on hex tanks too: spread
	# the founders along every face at many heights rather than six at the
	# face midpoints. Used to ignore the boost entirely on hex.
	var boost: Dictionary = TankFidelityRuntime.reference_snail_boost(_active_preset_id())
	if not boost.is_empty() and not is_saltwater and corners.size() >= 3:
		return _snail_founder_layout_hex_boosted(corners, boost)
	for i in count:
		var p1: Vector3 = corners[i % corners.size()]
		var p2: Vector3 = corners[(i + 1) % corners.size()]
		var edge: Vector3 = p2 - p1
		edge.y = 0.0
		if edge.length_squared() < 1e-6:
			continue
		edge = edge.normalized()
		var inward: Vector3 = Vector3(-edge.z, 0.0, edge.x)
		if inward.dot(-(p1 + p2) * 0.5) < 0.0:
			inward = -inward
		inward = inward.normalized()
		var yf: float = float(y_fracs[i % y_fracs.size()])
		var y: float = lerpf(SUBSTRATE_DEPTH + 0.35, WATER_HEIGHT - 0.28, yf)
		var pos: Vector3 = boundary_point_on_wall(y, inward)
		out.append([pos, inward, String(shapes_fw[i % shapes_fw.size()])])
	if is_saltwater and out.size() < 8:
		var wn: Vector3 = Vector3.UP
		var pos2: Vector3 = boundary_point_on_wall(SUBSTRATE_DEPTH + 0.08, wn)
		out.append([pos2, wn, "nassarius"])
		out.append([pos2, wn, "nassarius"])
	return out


func _dress_snail_kind(snail: Node3D, shape: String) -> void:
	var salt: bool = bool(_active_substrate_profile.get("is_saltwater", false))
	match shape:
		"turbo":
			if salt:
				snail.set("shell_color", Color8(186, 190, 188))
				snail.set("shell_accent_color", Color8(236, 232, 220))
				snail.set("aperture_flare", 0.45)
				snail.set("shell_pattern", 0)
				snail.set("spire_height", 0.72)
			else:
				var roll: float = _rng.randf()
				if roll < 0.4:
					snail.set("shell_color", Color8(212, 170, 48))
					snail.set("shell_accent_color", Color8(18, 16, 14))
					snail.set("shell_pattern", 1)
					snail.set("spire_height", 0.68)
				elif roll < 0.75:
					snail.set("shell_color", Color8(118, 128, 62))
					snail.set("shell_accent_color", Color8(28, 32, 18))
					snail.set("shell_pattern", 3)
					snail.set("spire_height", 0.68)
				else:
					snail.set("shell_color", Color8(232, 196, 36))
					snail.set("shell_accent_color", Color8(16, 14, 12))
					snail.set("shell_spines", 0.62)
					snail.set("shell_pattern", 1)
					snail.set("shell_size", 0.52)
		"apple":
			var forms: Array[Color] = [Color8(214, 168, 46), Color8(236, 228, 206),
				Color8(64, 108, 186), Color8(142, 72, 168)]
			snail.set("shell_color", forms[_rng.randi() % forms.size()])
			snail.set("shell_size", maxf(float(snail.get("shell_size")), 1.05))
			snail.set("aperture_flare", 0.35)
		"ramshorn":
			var coils: Array[Color] = [Color8(186, 36, 32), Color8(214, 120, 150),
				Color8(48, 96, 186)]
			snail.set("shell_color", coils[_rng.randi() % coils.size()])
			snail.set("body_color", Color8(176, 40, 34))
			snail.set("shell_pattern", 0)
		"tower":
			if _rng.randf() < 0.5:
				snail.set("shell_color", Color8(228, 186, 48))
				snail.set("shell_accent_color", Color8(48, 28, 16))
				snail.set("shell_pattern", 1)
			else:
				snail.set("shell_color", Color8(42, 36, 28))
				snail.set("body_color", Color8(220, 140, 36))
				snail.set("shell_pattern", 2)
			snail.set("spire_height", 1.55)
		"trochus":
			snail.set("shell_color", Color8(120, 78, 42))
			snail.set("shell_accent_color", Color8(48, 28, 16))
			snail.set("shell_pattern", 3)
		"limpet":
			snail.set("shell_color", Color8(150, 146, 136))
			snail.set("shell_accent_color", Color8(96, 92, 84))
			snail.set("shell_size", 0.42)
			snail.set("spire_height", 0.55)
			snail.set("shell_pattern", 0)
		"nassarius":
			snail.set("shell_color", Color8(214, 206, 186))
			snail.set("shell_accent_color", Color8(212, 170, 48))
			snail.set("shell_size", 0.38)
			snail.set("shell_pattern", 2)


func _active_preset_id() -> String:
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	return String(cfg.get("tank_preset")) if cfg != null else ""


func _snail_founder_layout_hex_boosted(corners: Array, boost: Dictionary) -> Array:
	var out: Array = []
	var count: int = int(boost.get("glass", 6))
	var ram: bool = float(boost.get("ramshorn_bias", 0.0)) > 0.4
	var shapes: Array = ["ramshorn", "ramshorn", "turbo", "ramshorn", "apple", "ramshorn"] \
		if ram else ["turbo", "apple", "ramshorn", "turbo", "tower", "ramshorn"]
	var n_edges: int = corners.size()
	for i in count:
		var e: int = i % n_edges
		var p1: Vector3 = corners[e]
		var p2: Vector3 = corners[(e + 1) % n_edges]
		var edge: Vector3 = p2 - p1
		edge.y = 0.0
		if edge.length_squared() < 1e-6:
			continue
		var inward: Vector3 = Vector3(-edge.z, 0.0, edge.x).normalized()
		if inward.dot(-(p1 + p2) * 0.5) < 0.0:
			inward = -inward
		# Golden-ratio strides give an even, unpatterned spread along the
		# face and up the glass without a visible grid.
		var t: float = 0.15 + 0.7 * fposmod(float(i) * 0.618034, 1.0)
		var yf: float = fposmod(float(i) * 0.381966 + 0.13, 1.0)
		var y: float = lerpf(SUBSTRATE_DEPTH + 0.35, WATER_HEIGHT - 0.28, yf)
		var q: Vector3 = p1.lerp(p2, t) + inward * 0.3
		var pos: Vector3 = clamp_xyz_in_tank(Vector3(q.x, y, q.z), 0.30, 0.08)
		out.append([pos, inward, String(shapes[i % shapes.size()])])
	return out


func _snail_founder_layout(is_saltwater: bool) -> Array:
	if TANK_SHAPE == "hex":
		return _snail_founder_layout_hex(is_saltwater)
	var wall_dirs: Array = [
		Vector3(-1, 0, 0), Vector3(1, 0, 0),
		Vector3(0, 0, 1), Vector3(0, 0, -1),
	]
	var y_fracs: Array = [0.32, 0.52, 0.28, 0.46, 0.38, 0.58, 0.22, 0.68,
		0.41, 0.55, 0.18, 0.74, 0.35, 0.48, 0.62, 0.25]
	# Distinct species mix (item 94): pond/bladder (turbo/apple), ramshorn, tower.
	var shapes_fw: Array = ["turbo", "apple", "ramshorn", "turbo", "tower", "ramshorn",
		"turbo", "apple", "ramshorn", "turbo", "tower", "ramshorn"]
	var out: Array = []
	var preset_id: String = ""
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg != null:
		preset_id = String(cfg.get("tank_preset"))
	if is_saltwater:
		# A reef cleanup crew: turbo and trochus on the rock and glass,
		# conchs and nassarius in the sand. Never pond snails.
		shapes_fw = ["turbo", "trochus", "conch", "turbo", "limpet", "trochus",
			"turbo", "conch", "trochus", "turbo", "limpet", "trochus"]
	var boost: Dictionary = TankFidelityRuntime.reference_snail_boost(preset_id)
	# An established tank has an established snail colony (REAL_TANK
	# top-10 #9): dozens at every size, not the six founders a brand-new
	# tank starts with. Scaled from the tank's own carrying capacity, so a
	# nano stays a nano. A tank started fresh keeps the small founding group.
	var count: int = 8 if is_saltwater else 6
	if not boost.is_empty() and not is_saltwater:
		count = int(boost.get("glass", count))
	# The founders every tank had before the colony grew: laid out and drawn
	# from _rng exactly as they always were, so nothing placed after them moves.
	_snail_legacy_founders = count
	if _plants_established():
		var cap_n: int = snail_carrying_capacity()
		count = clampi(int(round(cap_n * (0.35 if is_saltwater else 0.45))),
			count, maxi(count, 24 if is_saltwater else 36))
		var ram_bias: float = float(boost.get("ramshorn_bias", 0.0))
		if ram_bias > 0.4:
			shapes_fw = ["ramshorn", "ramshorn", "turbo", "ramshorn", "apple", "ramshorn",
				"tower", "ramshorn", "turbo", "ramshorn", "apple", "ramshorn"]
	for i in count:
		var wn: Vector3 = wall_dirs[i % wall_dirs.size()]
		var shape: String = shapes_fw[i % shapes_fw.size()]
		var yf: float = float(y_fracs[i % y_fracs.size()])
		# Past the first pass round the walls, a share of the colony works the
		# substrate and every founder lands somewhere new along its wall.
		var along: float = 0.0
		var extra: bool = i >= _snail_legacy_founders
		if extra:
			along = _snail_rng.randf_range(-1.0, 1.0)
			yf = clampf(yf + _snail_rng.randf_range(-0.12, 0.12), 0.1, 0.85)
			if not is_saltwater and i % 5 == 3:
				wn = Vector3.UP
		if is_saltwater and i >= 5 and (not extra or i % 2 == 1):
			wn = Vector3.UP
			shape = "nassarius"
			yf = 0.0
		# Mix surface-film upside-down snails (item 97) — every 7th on ceiling film.
		if not is_saltwater and i % 7 == 6:
			wn = Vector3.DOWN
			yf = 0.92
		var y: float = SUBSTRATE_DEPTH + 0.08 if wn.dot(Vector3.UP) > 0.85 \
			else lerpf(SUBSTRATE_DEPTH + 0.35, WATER_HEIGHT - 0.28, yf)
		if wn.dot(Vector3.DOWN) > 0.85:
			y = WATER_HEIGHT - 0.06
		var shared_rng: RandomNumberGenerator = _rng
		if extra:
			_rng = _snail_rng
		var pos: Vector3 = boundary_point_on_wall(y, wn, 0.07, along)
		_rng = shared_rng
		out.append([pos, wn, shape])
	return out


func _configure_snail_node(snail: Node3D, pos: Vector3, wall_n: Vector3,
		shape: String, palette: Array, palette_i: int, morph: Dictionary = {}) -> void:
	snail.position = pos
	snail.set("wall_normal", wall_n)
	snail.set("wall_min", Vector3(-TANK_HALF_W + 0.4, SUBSTRATE_DEPTH + 0.05,
		-TANK_HALF_D + 0.4))
	snail.set("wall_max", Vector3(TANK_HALF_W - 0.4, WATER_HEIGHT - 0.2,
		TANK_HALF_D - 0.4))
	snail.set("shell_color", palette[palette_i % palette.size()])
	# Real size distribution (item 95) — weighted toward small juveniles.
	var size_roll: float = _rng.randf()
	var shell_sz: float = 0.35 if size_roll < 0.45 else (0.65 if size_roll < 0.75 else _rng.randf_range(0.9, 1.35))
	snail.set("shell_size", shell_sz)
	snail.set("generation", 0)
	snail.set("shell_shape", shape)
	snail.set("shell_spines", _rng.randf_range(0.0, 0.45))
	snail.set("toxin_level", _rng.randf_range(0.0, 0.35))
	if not morph.is_empty():
		# A single-morph colony (preset "snail_morph"): one shell form and one
		# body colour at every size. Continuous size spread weighted to
		# juveniles, not three buckets that read as clones; no re-roll into
		# other shells, which would break the colony's look.
		var mshape: String = String(morph.get("shape", shape))
		snail.set("shell_shape", mshape)
		snail.set("shell_size", lerpf(0.28, 1.3, pow(_rng.randf(), 1.7)))
		snail.set("body_color", morph.get("body", Color8(44, 31, 21)))
		snail.set("shell_spines", 0.0)
		snail.set("spire_height", _rng.randf_range(0.7, 1.0))
		snail.set("whorl_count", _rng.randi_range(3, 5))
		snail.set("shell_pattern", _rng.randi() % 2)
		snail.set("operculum", false)
		snail.set("aperture_flare", _rng.randf_range(0.0, 0.15))
		return
	# Founder shell variety: most keep their layout shape, but a quarter roll
	# one of the expanded shells so a starting colony shows the range and can
	# drift further. Spire / whorl / pattern get matching variety.
	var rolled_shape: String = shape
	if _rng.randf() < 0.25:
		# Freshwater shells in a freshwater tank: trochus and conch are marine.
		var pool: Array = ["trochus", "conch", "limpet", "turbo"] \
			if bool(_active_substrate_profile.get("is_saltwater", false)) \
			else ["ramshorn", "tower", "limpet", "turbo"]
		rolled_shape = pool[_rng.randi() % pool.size()]
		snail.set("shell_shape", rolled_shape)
	snail.set("spire_height",
		_rng.randf_range(0.7, 1.6) if rolled_shape == "tower" else _rng.randf_range(0.7, 1.25))
	snail.set("whorl_count",
		_rng.randi_range(5, 8) if rolled_shape == "tower" else _rng.randi_range(3, 6))
	snail.set("shell_pattern", _rng.randi() % 4)
	snail.set("operculum", _rng.randf() < 0.4)
	snail.set("aperture_flare",
		_rng.randf_range(0.4, 0.9) if rolled_shape == "conch" else _rng.randf_range(0.0, 0.3))
	_dress_snail_kind(snail, rolled_shape)


# Detritivore feedback: snails / shrimp / fish that consume a waste particle
# call this with the consumed nutrient_value. The food feeds soil bacteria
# (small biofilm_progress bump) which then ripples through the N-cycle via
# water_chemistry.bacteria. Clamped so a feeding frenzy can't slam biofilm
# to 1.0 in seconds — biofilm growth is still a slow process; the cleanup
# crew just makes it not-quite-so-slow when a tank is well-cycled.
# Instant-mature cold start. Make a freshly-stocked tank read as established
# within the first second: biofilm patina on glass + driftwood, founders that
# already carry a couple of generations of lineage depth, and a spread of ages
# rather than one synchronized cohort. Aesthetic; persists via the normal save.
func _apply_mature_cold_start() -> void:
	biofilm_progress = maxf(biofilm_progress, 0.5)
	if has_method("_apply_biofilm_tints"):
		_apply_biofilm_tints()
	if sim == null:
		return
	_mature_creatures(sim.fish)
	_mature_creatures(sim.shrimp)
	if sim.snails_root != null and is_instance_valid(sim.snails_root):
		_mature_creatures(sim.snails_root.get_children())
	_mature_plants()


# Grow the founding plants up to near-full height so an "established" tank
# actually reads as planted from the first frame. This matters for far more
# than looks: plant biomass is the tank's biofilter, its daytime O2 engine, and
# its fish carrying capacity. A cycled tank that spawned tiny seedlings starved
# its early carrying capacity and could hypoxia-crash (esp. no-aeration scapes
# like Iwagumi) before the carpet grew in. Mixed 70-100% heights keep it natural.
func _mature_plants() -> void:
	if sim == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for p in sim.plants:
		if p == null or not is_instance_valid(p) or not p.has_method("_grow_one"):
			continue
		var maxh: int = int(p.get("max_height")) if p.get("max_height") != null else 1
		var target: int = clampi(int(round(float(maxh) * rng.randf_range(0.7, 1.0))), 1, maxh)
		var guard: int = 0
		while int(p.current_height) < target and guard < 64:
			if not p._grow_one():
				break
			guard += 1


# Bump lineage depth + spread ages on a set of founder creatures. Static + duck-
# typed (works on fish / shrimp / snails) so it can be unit-tested in isolation.
static func _mature_creatures(creatures: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for c in creatures:
		if c == null or not is_instance_valid(c):
			continue
		if c.get("generation") != null:
			c.set("generation", maxi(int(c.get("generation")), 2))
			# Fish/shrimp cache their genome; keep its generation in sync so the
			# Life Library + breeding parent keys reflect the lineage depth.
			var sg: Variant = c.get("_saved_genome")
			if sg is Dictionary:
				(sg as Dictionary)["generation"] = int(c.get("generation"))
		var max_age_v: Variant = c.get("max_age_s")
		if max_age_v != null and c.get("age") != null:
			# Spread across the whole life (fish mature at 0.3, go senescent at
			# 0.85). The old 0.2-0.5 band put every founder in one cohort: they
			# matured together, spawned 24 eggs in the first 30 s, then aged out
			# together a few minutes later - a boom/bust wave on every load.
			c.set("age", rng.randf_range(0.12, 0.8) * float(max_age_v))
		if c.get("breed_cooldown") != null:
			# Stagger first spawning so founders don't all pair on frame one.
			c.set("breed_cooldown", rng.randf_range(0.0, 90.0))


func boost_biofilm(amount: float) -> void:
	biofilm_progress = clampf(biofilm_progress + amount * 0.06, 0.0, 0.7)


# Live count of swarming microfauna. Used by water_chemistry to give a
# tiny extra bacteria multiplier — a dense swarm of paramecia / copepods
# / rotifers indicates an active microbial layer and accelerates
# nitrification past what biofilm_progress alone implies.
func live_microfauna_count() -> int:
	if microfauna_root == null:
		return 0
	return microfauna_root.count()


func microfauna_carrying_capacity() -> int:
	var tiny_scale: float = float(_library_tiny_life_scalars().get("micro", 1.0))
	var base: float = _tank_volume_proxy() * 0.42
	var mulm: float = float(_mulm_voxels.size()) * 0.55
	var bio: float = biofilm_progress * 140.0
	var bloom: float = float(sim.bloom_intensity) * 90.0 if sim != null else 0.0
	var floater_bio: float = 0.0
	for f in _floaters:
		if f is FloatingPlant and (f as FloatingPlant).root_biofilm > 0.3:
			floater_bio += 12.0
	var soft: int = maxi(4, int((base + mulm + bio + bloom + floater_bio) * tiny_scale))
	return _pop_cap("microfauna", soft)


func wriggle_carrying_capacity() -> int:
	if _mulm_voxels.size() < 48:
		return 0
	var tiny_scale: float = float(_library_tiny_life_scalars().get("wriggle", 1.0))
	return int(float(_mulm_voxels.size()) * WRIGGLE_PER_MULM_FRAC * tiny_scale)


func _mulm_carrying_capacity() -> int:
	return maxi(60, int(_tank_volume_proxy() * 3.2))


func _surface_floater_capacity() -> int:
	var area: float = _footprint().usable_surface_area(0.35, WATER_HEIGHT - 0.05)
	# Larger divisor = fewer nominal slots; duckweed clumps are visually wider than
	# 0.26u so count-based coverage was hitting 80% at hundreds of nodes.
	var base: int = maxi(8, int(area / 0.38))
	var shaped: int = WorldFloaterManager.scaled_surface_capacity(base, TANK_SHAPE)
	return _pop_cap("floater", shaped)


# Sample XZ on the substrate disk. edge_bias 0 = uniform area; higher = rim.
func _sample_substrate_xz(margin: float = 0.35, edge_bias: float = -1.0,
		min_lateral_room: float = 0.0) -> Vector2:
	if edge_bias < 0.0:
		edge_bias = _substrate_edge_bias()
	if TANK_SHAPE == "sphere" or TANK_SHAPE == "cylinder":
		var fp := _footprint()
		var rad: float = fp.radius_at_height(SUBSTRATE_DEPTH, margin) * 0.90
		for _attempt in 32:
			var ang: float = _rng.randf() * TAU
			var u: float = _rng.randf()
			var dist: float = lerpf(sqrt(u), u, edge_bias) * rad
			var xz := Vector2(cos(ang) * dist, sin(ang) * dist)
			if not fp.is_inside(xz.x, xz.y, margin, SUBSTRATE_DEPTH):
				continue
			if min_lateral_room > 0.0 \
					and fp.lateral_room(xz.x, xz.y, margin, SUBSTRATE_DEPTH) < min_lateral_room:
				continue
			if _hardscape_cover_density(xz.x, xz.y, 0.42) > 0.55:
				continue
			return xz
		return fp.random_point(margin, _rng)
	for _attempt in 24:
		var xz2: Vector2 = _footprint().random_point(margin, _rng)
		if _hardscape_cover_density(xz2.x, xz2.y, 0.42) > 0.55:
			continue
		return xz2
	return _footprint().random_point(margin, _rng)


func _sample_surface_xz(margin: float = 0.35, edge_bias: float = -1.0) -> Vector2:
	if edge_bias < 0.0:
		edge_bias = _substrate_edge_bias(0.32)
	var y: float = WATER_HEIGHT - 0.05
	if TANK_SHAPE == "sphere" or TANK_SHAPE == "cylinder":
		var fp := _footprint()
		var rad: float = fp.radius_at_height(y, margin) * 0.88
		for _attempt in 32:
			var ang: float = _rng.randf() * TAU
			var u: float = _rng.randf()
			var dist: float = lerpf(sqrt(u), u, edge_bias) * rad
			var xz := Vector2(cos(ang) * dist, sin(ang) * dist)
			if fp.is_inside(xz.x, xz.y, margin, y):
				return xz
		return fp.clamp_inside(0.0, 0.0, margin, y)
	return _sample_substrate_xz(margin, edge_bias)


func _random_inside_tank(margin: float = 0.4) -> Vector3:
	var xz: Vector2 = _footprint().random_point(margin, _rng)
	return Vector3(xz.x, 0.0, xz.y)


func _random_xz_in_band(z_min: float, z_max: float, margin: float = 0.4,
		min_lateral_room: float = 0.0, edge_bias: float = -1.0) -> Vector2:
	if TANK_SHAPE == "sphere" or TANK_SHAPE == "cylinder":
		return _sample_substrate_xz(margin, edge_bias, min_lateral_room)
	return _footprint().random_point_in_band(
		z_min, z_max, margin, _rng, min_lateral_room)


func _spawn_z_band(role: String) -> Vector2:
	# Triangle apex is at +Z — keep dense carpets on the wide base, not the point.
	match TANK_SHAPE:
		"triangle":
			match role:
				"background":
					return Vector2(-TANK_HALF_D * 0.95, -TANK_HALF_D * 0.45)
				"mid":
					return Vector2(-TANK_HALF_D * 0.55, TANK_HALF_D * 0.05)
				"foreground":
					return Vector2(-TANK_HALF_D * 0.88, -TANK_HALF_D * 0.30)
				"scatter":
					return Vector2(-TANK_HALF_D * 0.75, TANK_HALF_D * 0.12)
		"sphere", "cylinder":
			# Full disk — bowl footprint is circular, not a front-to-back strip.
			var rim: float = TANK_HALF_D * 0.82
			return Vector2(-rim, rim)
		_:
			match role:
				"background":
					return Vector2(-TANK_HALF_D * 0.95, -TANK_HALF_D * 0.45)
				"mid":
					return Vector2(-TANK_HALF_D * 0.5, TANK_HALF_D * 1.5)
				"foreground":
					return Vector2(TANK_HALF_D * 0.2, TANK_HALF_D * 0.95)
				"scatter":
					return Vector2(-TANK_HALF_D * 0.8, TANK_HALF_D * 0.5)
	return Vector2(-TANK_HALF_D * 0.5, TANK_HALF_D * 0.5)


func _fit_xz_inside_tank(x: float, z: float, margin: float = 0.25) -> Vector2:
	return _footprint().clamp_inside(x, z, margin)


func _hardscape_cell_key(x: float, z: float) -> String:
	var cx: int = int(floor(x / HARDSCAPE_CELL_SIZE))
	var cz: int = int(floor(z / HARDSCAPE_CELL_SIZE))
	return "%d:%d" % [cx, cz]


func _mark_hardscape_occupancy(center: Vector3, size: Vector3) -> void:
	var radius_x: float = size.x * 0.5 + 0.25
	var radius_z: float = size.z * 0.5 + 0.25
	var x0: float = center.x - radius_x
	var x1: float = center.x + radius_x
	var z0: float = center.z - radius_z
	var z1: float = center.z + radius_z
	var x: float = x0
	while x <= x1:
		var z: float = z0
		while z <= z1:
			if _is_inside_tank(x, z, 0.15):
				_hardscape_occupancy[_hardscape_cell_key(x, z)] = true
			z += HARDSCAPE_CELL_SIZE
		x += HARDSCAPE_CELL_SIZE


func _is_hardscape_occupied(x: float, z: float, clearance: float = 0.6) -> bool:
	var r: float = maxf(0.15, clearance)
	var x0: float = x - r
	var x1: float = x + r
	var z0: float = z - r
	var z1: float = z + r
	var sx: float = HARDSCAPE_CELL_SIZE
	var xq: float = x0
	while xq <= x1:
		var zq: float = z0
		while zq <= z1:
			if _hardscape_occupancy.has(_hardscape_cell_key(xq, zq)):
				return true
			zq += sx
		xq += sx
	return false


var _build_shelter_points: Array = []
var _object_shelter_points: Array = []
var _object_biofilm_points: Array = []
var _object_bubble_points: Array = []
var _object_hammock_points: Array = []
var _object_tannin_count: int = 0


func sync_build_shelter_points(points: Array) -> void:
	_build_shelter_points = points


func sync_object_habitats(shelters: Array, bubbles: Array = [],
		biofilm: Array = [], tannin_count: int = 0, hammocks: Array = []) -> void:
	_object_shelter_points = shelters
	_object_biofilm_points = biofilm
	_object_bubble_points = bubbles
	_object_hammock_points = hammocks
	_object_tannin_count = maxi(0, tannin_count)
	if _object_tannin_count > 0:
		tannins = maxf(tannins, clampf(object_tannin_level() * 0.55, 0.0, 0.45))
	var container: Node3D = get_node_or_null("ObjectBubbleEmitters") as Node3D
	if container == null:
		if bubbles.is_empty():
			return
		container = Node3D.new()
		container.name = "ObjectBubbleEmitters"
		add_child(container)
	for c in container.get_children():
		c.queue_free()
	for a_v in bubbles:
		if not (a_v is Vector3):
			continue
		var a: Vector3 = a_v
		var rise: float = maxf(1.2, WATER_HEIGHT - a.y)
		_emit_rising_bubbles(container, a, Vector3(0.10, 0.04, 0.10), rise, 8, 0.038)


func query_biofilm_site_near(pos: Vector3, radius: float = 4.0) -> Vector3:
	var best_d2: float = radius * radius
	var best: Vector3 = Vector3.ZERO
	for p_v in _object_biofilm_points:
		if not (p_v is Vector3):
			continue
		var p: Vector3 = p_v
		var d2: float = Vector2(p.x - pos.x, p.z - pos.z).length_squared() \
			+ absf(p.y - pos.y) * 0.35
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


func object_tannin_level() -> float:
	return clampf(float(_object_tannin_count) * 0.14, 0.0, 0.85)


func query_bubble_column_near(pos: Vector3, radius: float = 4.0) -> Vector3:
	var best_d2: float = radius * radius
	var best: Vector3 = Vector3.ZERO
	for p_v in _object_bubble_points:
		if not (p_v is Vector3):
			continue
		var p: Vector3 = p_v
		var d2: float = Vector2(p.x - pos.x, p.z - pos.z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


func query_hammock_near(pos: Vector3, radius: float = 4.5) -> Vector3:
	var best_d2: float = radius * radius
	var best: Vector3 = Vector3.ZERO
	for p_v in _object_hammock_points:
		if not (p_v is Vector3):
			continue
		var p: Vector3 = p_v
		var d2: float = Vector2(p.x - pos.x, p.z - pos.z).length_squared() \
			+ absf(p.y - pos.y) * 0.25
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


func query_build_shelter_near(pos: Vector3, radius: float = 3.5) -> Vector3:
	var best_d2: float = radius * radius
	var best: Vector3 = Vector3.ZERO
	for pool in [_build_shelter_points, _object_shelter_points]:
		for p_v in pool:
			if not (p_v is Vector3):
				continue
			var p: Vector3 = p_v
			var d2: float = Vector2(p.x - pos.x, p.z - pos.z).length_squared() \
				+ absf(p.y - pos.y) * 0.35
			if d2 < best_d2:
				best_d2 = d2
				best = p
	return best


func sync_build_bubble_emitters(anchors: Array) -> void:
	var container: Node3D = get_node_or_null("BuildBubbleEmitters") as Node3D
	if container == null:
		container = Node3D.new()
		container.name = "BuildBubbleEmitters"
		add_child(container)
	for c in container.get_children():
		c.queue_free()
	for a_v in anchors:
		if not (a_v is Vector3):
			continue
		var a: Vector3 = a_v
		var rise: float = maxf(1.5, WATER_HEIGHT - a.y)
		_emit_rising_bubbles(container, a, Vector3(0.12, 0.04, 0.12), rise, 10, 0.042)


var _build_territory_sites: Array = []
var _build_glow_container: Node3D = null
var _build_graze_cells: int = 0
var _build_epiphyte_anchors: Array = []
var _build_patina: float = 0.0
var _player_build_grid: RefCounted = null


func register_player_build_grid(grid: RefCounted) -> void:
	_player_build_grid = grid


func clear_terrain_at_build_overlap(g: Vector3i) -> bool:
	if terrain_grid == null:
		return false
	if terrain_grid.get_material(g.x, g.y, g.z) == TerrainVoxelGrid.CellMaterial.EMPTY:
		return false
	terrain_grid.clear_cell(g.x, g.y, g.z)
	return true


func _build_grid_covers_terrain_center(center: Vector3) -> bool:
	if _player_build_grid == null:
		return false
	if _player_build_grid.has_method("covers_substrate_center"):
		return bool(_player_build_grid.covers_substrate_center(center))
	if not _player_build_grid.has_method("world_to_grid"):
		return false
	var g: Vector3i = _player_build_grid.world_to_grid(center)
	if _player_build_grid.has_method("has_cell"):
		return _player_build_grid.has_cell(g)
	return false


func sync_build_territory_sites(points: Array) -> void:
	_build_territory_sites = points


func _refresh_build_patina_tints() -> void:
	if _player_build_grid != null and _player_build_grid.has_method("apply_patina_tint"):
		_player_build_grid.apply_patina_tint()


func sync_build_graze_cells(n: int) -> void:
	_build_graze_cells = maxi(0, n)


func sync_build_epiphyte_anchors(points: Array) -> void:
	_build_epiphyte_anchors = points


func build_patina_factor() -> float:
	return _build_patina


func query_build_territory_near(pos: Vector3, radius: float = 4.0) -> Vector3:
	return query_build_shelter_near(pos, radius)


func sync_build_glow_lights(anchors: Array) -> void:
	if _build_glow_container == null:
		_build_glow_container = Node3D.new()
		_build_glow_container.name = "BuildGlowLights"
		add_child(_build_glow_container)
	for c in _build_glow_container.get_children():
		c.queue_free()
	for a_v in anchors:
		if not (a_v is Vector3):
			continue
		var om := OmniLight3D.new()
		om.light_color = Color(1.0, 0.92, 0.7)
		om.light_energy = 0.35
		om.omni_range = 1.6
		om.position = a_v
		_build_glow_container.add_child(om)


func build_shade_factor(x: float, z: float, y: float) -> float:
	var shade: float = 0.0
	for p_v in _build_shelter_points:
		if not (p_v is Vector3):
			continue
		var p: Vector3 = p_v
		if p.y < y + 0.2:
			continue
		var d2: float = Vector2(p.x - x, p.z - z).length_squared()
		if d2 < 2.25:
			shade = maxf(shade, 0.35)
	return shade


func build_flow_calm_factor(x: float, z: float) -> float:
	if _is_hardscape_occupied(x, z, 0.35):
		return 0.25
	return 1.0


func build_graze_surface_boost() -> float:
	return clampf(float(_build_graze_cells) * 0.00008, 0.0, 0.12)


func query_stagnant_build_pocket(pos: Vector3) -> bool:
	if _build_shelter_points.is_empty():
		return false
	for p_v in _build_shelter_points:
		if not (p_v is Vector3):
			continue
		var p: Vector3 = p_v
		if p.distance_squared_to(pos) < 0.8:
			var blocked: int = 0
			for off in [Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0), Vector3(0, 0, 0.5), Vector3(0, 0, -0.5)]:
				if _is_hardscape_occupied(p.x + off.x, p.z + off.z, 0.2):
					blocked += 1
			return blocked >= 3
	return false


func terrain_smooth_brush(x: float, z: float, radius_cells: int, fill_tool: String = "sand") -> Array:
	if terrain_grid == null:
		return []
	var mat: int = TerrainVoxelGrid.material_from_tool(fill_tool)
	if mat == TerrainVoxelGrid.CellMaterial.EMPTY:
		mat = terrain_grid.surface_material_at(x, z)
	var undos: Array = terrain_grid.dig_brush(x, z, maxi(1, radius_cells - 1))
	undos.append_array(terrain_grid.place_brush(x, z, radius_cells, mat, \
		func(vx, vy, vz, m): return _substrate_voxel_ok(vx, vy, vz, m)))
	terrain_grid.settle_gravity(func(vx, vy, vz, m): return _substrate_voxel_ok(vx, vy, vz, m))
	return undos


func terrain_raise_brush(x: float, z: float, radius_cells: int, tool: String) -> Array:
	if terrain_grid == null or not has_method("terrain_place_brush"):
		return []
	return terrain_place_brush(x, z, radius_cells, tool)


func _sample_clear_xz_in_band(
		z_min: float, z_max: float, margin: float = 0.4,
		clearance: float = 0.6, tries: int = 36,
		lateral_radius: float = 0.0, edge_bias: float = -1.0) -> Vector2:
	for _i in tries:
		var xz: Vector2 = _random_xz_in_band(
			z_min, z_max, margin, lateral_radius, edge_bias)
		if lateral_radius > 0.0 and not _footprint().fits_point_with_radius(
				xz.x, xz.y, lateral_radius, margin):
			continue
		if not _is_hardscape_occupied(xz.x, xz.y, clearance):
			return xz
	for shrink in [lateral_radius * 0.55, lateral_radius * 0.25, 0.0]:
		for _i in tries:
			var xz: Vector2 = _random_xz_in_band(
				z_min, z_max, margin, shrink, edge_bias)
			if shrink > 0.0 and not _footprint().fits_point_with_radius(
					xz.x, xz.y, shrink, margin):
				continue
			if not _is_hardscape_occupied(xz.x, xz.y, clearance):
				return xz
	var fallback: Vector2 = _random_xz_in_band(z_min, z_max, margin, 0.0, edge_bias)
	return _footprint().clamp_inside(fallback.x, fallback.y, margin)


func _pick_ecology_site(is_saltwater: bool, z_min: float, z_max: float,
		margin: float = 0.4, clearance: float = 0.6, edge_bias: float = -1.0) -> Vector2:
	# Candidate scoring so settlement responds to local habitat and to
	# the creature-driven nutrient mosaic, rather than pure RNG.
	var best: Vector2 = _sample_clear_xz_in_band(
		z_min, z_max, margin, clearance, 36, 0.0, edge_bias)
	var best_score: float = -INF
	for _i in 14:
		var c: Vector2 = _sample_clear_xz_in_band(
			z_min, z_max, margin, clearance, 36, 0.0, edge_bias)
		var h: Dictionary = habitat_profile_at(
			Vector3(c.x, column_surface_y(c.x, c.y), c.y))
		var substrate_local: float = float(h.get("substrate_local", 0.5))
		var cover: float = float(h.get("cover", 0.0))
		var edge: float = float(h.get("edge", 0.5))
		var score: float
		if is_saltwater:
			score = cover * 0.55 + (1.0 - absf(edge - 0.35)) * 0.35 + substrate_local * 0.10
		else:
			score = substrate_local * 0.65 + cover * 0.15 + (1.0 - absf(edge - 0.45)) * 0.20
		score += randf_range(-0.04, 0.04)
		if score > best_score:
			best_score = score
			best = c
	return best


func habitat_profile_at(pos: Vector3) -> Dictionary:
	# Local habitat fingerprint used by behavior + evolution systems.
	# Values are normalized to 0..1 so callers can blend them directly.
	var x: float = pos.x
	var z: float = pos.z
	var y: float = pos.y
	var cover: float = _hardscape_cover_density(x, z, 1.0)
	var edge: float = _edge_proximity(x, z)
	var col_h: float = maxf(0.5, WATER_HEIGHT - SUBSTRATE_DEPTH)
	var floor_y: float = column_surface_y(x, z)
	var depth: float = clampf((y - floor_y) / col_h, 0.0, 1.0)
	var substrate_richness: float = 0.5
	if substrate_grid != null:
		var raw: float = substrate_grid.get_at(Vector3(x, floor_y, z))
		substrate_richness = clampf(
			(raw - substrate_grid.NUTRIENT_BASELINE) / 0.5, 0.0, 1.0)
	return {
		"cover": cover,
		"edge": edge,
		"depth": depth,
		"substrate_local": substrate_richness,
	}


func _hardscape_cover_density(x: float, z: float, radius: float) -> float:
	var occupied: float = 0.0
	var samples: float = 0.0
	var step: float = HARDSCAPE_CELL_SIZE
	var x0: float = x - radius
	var x1: float = x + radius
	var z0: float = z - radius
	var z1: float = z + radius
	var sx: float = x0
	while sx <= x1:
		var sz: float = z0
		while sz <= z1:
			if _is_inside_tank(sx, sz, 0.1):
				samples += 1.0
				if _hardscape_occupancy.has(_hardscape_cell_key(sx, sz)):
					occupied += 1.0
			sz += step
		sx += step
	if samples <= 0.0:
		return 0.0
	return clampf(occupied / samples, 0.0, 1.0)


func _edge_proximity(x: float, z: float) -> float:
	# 0 = center/open interior, 1 = right up against the walls.
	var clear: float = 0.0
	var m: float = 0.1
	while m <= 2.2:
		if not _is_inside_tank(x, z, m):
			break
		clear = m
		m += 0.1
	return clampf(1.0 - (clear / 2.2), 0.0, 1.0)


func _setup_caustics() -> void:
	pass # All caustics are now computed in a single opaque shader pass.


func _sphere_substrate_column_floor(x: float, z: float, bowl: Dictionary) -> float:
	var R: float = float(bowl["R"])
	var cy: float = float(bowl["cy"])
	var xz2: float = x * x + z * z
	if xz2 >= R * R:
		return cy
	return maxf(0.0, cy - sqrt(maxf(0.0, R * R - xz2)))


func _sphere_substrate_voxel_ok(x: float, y: float, z: float, margin: float) -> bool:
	# Fill each XZ column from the curved bowl floor up to the opening plane (cy).
	var bowl: Dictionary = _sphere_bowl_params()
	if bowl.is_empty():
		return false
	var R: float = float(bowl["R"]) - margin - 0.14
	var cy: float = float(bowl["cy"])
	var floor_y: float = _sphere_substrate_column_floor(x, z, bowl) - margin * 0.35
	if y < floor_y - TerrainVoxelGrid.CELL_SIZE * 0.45 or y > cy + 0.02:
		return false
	var r_max: float = _bowl_ring_radius(R, cy, y)
	if y < cy - 0.05:
		var dy_below: float = cy - y
		if dy_below > R:
			return false
		r_max = minf(r_max, sqrt(maxf(0.0, R * R - dy_below * dy_below)))
	return x * x + z * z <= r_max * r_max


func _build_substrate() -> void:
	_substrate_container = Node3D.new()
	_substrate_container.name = "Substrate"
	add_child(_substrate_container)

	terrain_grid = TerrainVoxelGrid.new()
	var voxel_size: float = TerrainVoxelGrid.CELL_SIZE
	var ext: Vector2 = _footprint().bounding_half_extents(voxel_size * 0.15)
	var grid_hw: float = TANK_HALF_W
	var grid_hd: float = TANK_HALF_D
	var floor_y: float = 0.0
	var top_y: float = SUBSTRATE_DEPTH
	if TANK_SHAPE == "sphere":
		var bowl: Dictionary = _sphere_bowl_params()
		if not bowl.is_empty():
			var build_rad: float = float(bowl["R"]) - 0.12
			ext = Vector2(build_rad, build_rad)
			grid_hw = build_rad
			grid_hd = build_rad
			top_y = float(bowl["cy"])
			floor_y = top_y - float(bowl["R"]) + 0.08
	elif TANK_SHAPE == "cylinder":
		var grid_r: float = _footprint().effective_radius(0.12)
		ext = Vector2(grid_r, grid_r)
		grid_hw = grid_r
		grid_hd = grid_r
	var default_cap: int = TerrainVoxelGrid.CellMaterial.AQUASOIL
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg != null:
		default_cap = TerrainVoxelGrid.material_from_substrate_type(String(cfg.substrate_type))

	terrain_grid.configure(grid_hw, grid_hd, top_y, ext.x, ext.y, floor_y)
	var bowl_params: Dictionary = _sphere_bowl_params() if TANK_SHAPE == "sphere" else {}
	terrain_grid.populate_initial(
		func(x: float, y: float, z: float, margin: float) -> bool:
			return _substrate_voxel_ok(x, y, z, margin),
		default_cap,
		_rng,
		TANK_SHAPE,
		bowl_params,
	)
	# Apply per-scenario terrain relief: digs divots, places extra
	# substrate piles to suggest hills, all keyed by `terrain_relief`
	# entries on the active tank preset. Hills use `place_brush` which
	# stacks cells above the cap, then settle_gravity packs them.
	_apply_scenario_terrain_relief(default_cap)
	rebuild_substrate_mesh()


# Sculpt the substrate bed based on the active scenario's
# `terrain_relief` entries. Each entry is `{x, z, radius, mode}` where
# x/z are FRACTIONS of half-extents (-1..1), radius is in cells, and
# mode is "dig" (lower the surface) or "raise" (stack cells higher).
func _apply_scenario_terrain_relief(default_cap: int) -> void:
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg == null:
		return
	var preset: Dictionary = cfg.current_tank_preset()
	var relief: Array = preset.get("terrain_relief", [])
	var voxel_ok: Callable = func(x: float, y: float, z: float, margin: float) -> bool:
		return _substrate_voxel_ok(x, y, z, margin)
	if relief.is_empty():
		_apply_default_substrate_grade(default_cap)
		return
	for entry_v in relief:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var fx: float = clampf(float(entry.get("x", 0.0)), -1.0, 1.0)
		var fz: float = clampf(float(entry.get("z", 0.0)), -1.0, 1.0)
		var radius_cells: int = clampi(int(entry.get("radius", 2)), 1, 8)
		var mode: String = String(entry.get("mode", "raise"))
		# Translate fractional coords to world XZ. Half-extents pulled
		# from the live tank — works for box / cube / hex / cylinder
		# / sphere (sphere just shrinks the active radius itself).
		var wx: float = fx * TANK_HALF_W * 0.7
		var wz: float = fz * TANK_HALF_D * 0.7
		if mode == "valley" or mode == "hill" or mode == "terrace" or mode == "island":
			terrain_grid.apply_relief_preset(mode, wx, wz, radius_cells, default_cap, voxel_ok)
		elif mode == "dig":
			terrain_grid.dig_brush(wx, wz, radius_cells)
		else:
			# "raise": stack additional cells on top of the existing
			# column. Real hills should taper, so we do a smaller
			# second pass at the centre.
			terrain_grid.place_brush(wx, wz, radius_cells, default_cap, voxel_ok)
			terrain_grid.place_brush(wx, wz, maxi(1, radius_cells - 2),
				default_cap, voxel_ok)
	# Let any unstable stacked cells settle into a natural slope.
	terrain_grid.settle_gravity(voxel_ok)


# VISUAL_TRUTH_500 #017 — no flat beds when a scenario omits terrain_relief.
func _apply_default_substrate_grade(default_cap: int) -> void:
	if terrain_grid == null:
		return
	var slope_hint: float = float(_active_substrate_profile.get("slope_hint", 0.25))
	var form_detail: int = 2
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg != null:
		form_detail = clampi(int(cfg.form_detail), 0, 2)
	var sculpt_ok: Callable = _terrain_sculpt_ok()
	terrain_grid.apply_back_high_grade(slope_hint, default_cap, form_detail, sculpt_ok)
	terrain_grid.settle_gravity(sculpt_ok)


# A lone cap above a graded bed reads as a brick at the close camera.
# Terrace the exposed grain within its original cell. The crown still
# reaches the planting height, and the full base meets the bed below.
func _append_bed_grain(center: Vector3, transforms: Array[Transform3D]) -> void:
	var cell: Vector3i = terrain_grid.world_to_cell(center)
	if terrain_grid.get_material(cell.x, cell.y + 1, cell.z) != TerrainVoxelGrid.CellMaterial.EMPTY:
		transforms.append(Transform3D(Basis.IDENTITY, center))
		return
	var sides: int = 0
	const SIDES := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.BACK, Vector3i.FORWARD]
	for offset: Vector3i in SIDES:
		var neighbor: Vector3i = cell + offset
		if terrain_grid.get_material(neighbor.x, neighbor.y, neighbor.z) != TerrainVoxelGrid.CellMaterial.EMPTY:
			sides += 1
			if sides >= 2:
				transforms.append(Transform3D(Basis.IDENTITY, center))
				return
	# Derive the shoulders from the cell so rebuilding a bed never consumes
	# the tank's random sequence or changes the grain under a plant.
	var shape: int = hash(cell)
	var h: float = 0.58 + 0.14 * float(shape & 7) / 7.0
	var width: float = 0.62 + 0.21 * float((shape >> 3) & 7) / 7.0
	var depth: float = 0.60 + 0.24 * float((shape >> 6) & 7) / 7.0
	var unit: float = TerrainVoxelGrid.CELL_SIZE
	var lean_x: float = -0.08 if (shape & 512) == 0 else 0.08
	var lean_z: float = -0.07 if (shape & 1024) == 0 else 0.07
	transforms.append(Transform3D(Basis.from_scale(Vector3(1.0, h, 1.0)),
		center + Vector3.DOWN * (0.5 * (1.0 - h) * unit)))
	transforms.append(Transform3D(Basis.from_scale(Vector3(width, 0.78 - h, depth)),
		center + Vector3.UP * ((h - 0.22) * 0.5 * unit)))
	transforms.append(Transform3D(Basis.from_scale(Vector3(width * 0.67, 0.22, depth * 0.66)),
		center + Vector3(lean_x, 0.39, lean_z) * unit))


func rebuild_substrate_mesh() -> void:
	if terrain_grid == null or _substrate_container == null:
		return
	for child in _substrate_container.get_children():
		child.queue_free()
	var voxel_size: float = TerrainVoxelGrid.CELL_SIZE
	var buckets: Dictionary = terrain_grid.build_render_buckets(
		SUBSTRATE_DEPTH,
		2,
		func(x: float, y: float, z: float, margin: float) -> bool:
			return _terrain_cell_ok(x, y, z, margin),
	)
	var box_mesh: BoxMesh = VoxelMat.get_box(Vector3(voxel_size, voxel_size, voxel_size))
	for b_key in buckets:
		var bucket: Dictionary = buckets[b_key]
		var positions: Array = bucket["transforms"]
		if positions.is_empty():
			continue
		var transforms: Array[Transform3D] = []
		for pos_v in positions:
			var center: Vector3 = pos_v as Vector3
			if _build_grid_covers_terrain_center(center):
				continue
			# A raised grade may be opaque gravel. Select by height and
			# exposure independently of the caustic material assignment.
			if center.is_finite() and absf(center.y - SUBSTRATE_DEPTH) <= voxel_size:
				_append_bed_grain(center, transforms)
			else:
				transforms.append(Transform3D(Basis.IDENTITY, center))
		if transforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box_mesh
		mm.instance_count = transforms.size()
		# Hide until every slot is written — default visible=-1 would draw
		# uninitialized (often non-finite) capacity for one frame.
		mm.visible_instance_count = 0
		var written: int = 0
		for i in transforms.size():
			var t: Transform3D = transforms[i]
			# Guard: skip non-finite origins (shouldn't happen with terrain grid
			# arithmetic, but saves a console flood if a cell_center goes bad).
			if not t.is_finite():
				push_warning("rebuild_substrate_mesh: non-finite origin at index %d, skipping." % i)
				continue
			mm.set_instance_transform(written, t)
			written += 1
		if written == 0:
			continue
		mm.visible_instance_count = written
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		# Substrate voxels are small; default MultiMesh AABB can frustum-cull rows.
		mmi.custom_aabb = AABB(
			Vector3(-TANK_HALF_W - 1.0, -0.5, -TANK_HALF_D - 1.0),
			Vector3(TANK_HALF_W * 2.0 + 2.0, WATER_HEIGHT + 1.0, TANK_HALF_D * 2.0 + 2.0),
		)
		var mat: ShaderMaterial
		var mat_id: int = int(bucket.get("material_id", 0))
		if bucket["caustic"]:
			mat = VoxelMat.make_substrate_caustic(bucket["color"], mat_id)
		else:
			mat = VoxelMat.make_substrate_opaque(bucket["color"], mat_id)
		mmi.material_override = mat
		_substrate_container.add_child(mmi)
	if substrate_grid != null:
		terrain_grid.sync_nutrients_to_substrate(substrate_grid)
	_apply_substrate_fidelity_strata()


func _apply_substrate_fidelity_strata() -> void:
	# REAL_TANK_FIDELITY §A — stratified soil/cap cross-section at the glass.
	var age_01: float = 0.35
	if sim != null and sim.has_method("tank_age_days"):
		age_01 = clampf(float(sim.tank_age_days()) / 365.0, 0.0, 1.0)
	elif biofilm_progress > 0.01:
		age_01 = clampf(biofilm_progress * 1.1, 0.15, 0.85)
	var root_d: float = float(_active_substrate_profile.get("root_density", 0.0))
	if plants_root != null:
		var pc: int = plants_root.get_child_count()
		# Saturates gently: a jungle of 200 plants is not 200 roots on the glass.
		root_d = clampf(root_d + (1.0 - exp(-float(pc) / 120.0)) * 0.7, 0.0, 0.85)
	var tunnel: float = float(_active_substrate_profile.get("tunnel_strength", 0.0))
	if sim != null and sim.get("snails") != null:
		var mts: int = 0
		for s in sim.snails:
			if s != null and String(s.get("shell_shape")) == "tower":
				mts += 1
		tunnel = clampf(tunnel + float(mts) * 0.04, 0.0, 1.0)
	var lived: float = clampf(_hardscape_age_days() / 180.0, 0.0, 1.0)
	age_01 = maxf(age_01, lived)
	var params: Dictionary = TankFidelityRuntime.strata_from_profile(
		_active_substrate_profile, 0.0, SUBSTRATE_DEPTH, WATER_HEIGHT, age_01)
	params["root_density"] = root_d
	params["tunnel_strength"] = tunnel
	# Boundary mixing drifts with MTS count (item 14).
	params["boundary_wave"] = float(params.get("boundary_wave", 0.18)) \
		+ tunnel * 0.12
	var mulm: float = 0.0
	if has_method("mulm_coverage_01"):
		mulm = float(call("mulm_coverage_01"))
	elif sim != null and sim.get("waste") != null:
		mulm = clampf(float(sim.waste.size()) / 40.0, 0.0, 1.0)
	params["detritus_amount"] = clampf(
		float(params.get("detritus_amount", 0.25)) + mulm * 0.35, 0.0, 1.0)
	# HOLISTIC #061 — slope_hint from real terrain bed span, not a decorative constant.
	if terrain_grid != null and terrain_grid.has_method("surface_y_at"):
		var y_min: float = INF
		var y_max: float = -INF
		for ix in 5:
			for iz in 4:
				var sx: float = lerpf(-TANK_HALF_W * 0.85, TANK_HALF_W * 0.85, float(ix) / 4.0)
				var sz: float = lerpf(-TANK_HALF_D * 0.85, TANK_HALF_D * 0.85, float(iz) / 3.0)
				var sy: float = float(terrain_grid.surface_y_at(sx, sz))
				y_min = minf(y_min, sy)
				y_max = maxf(y_max, sy)
		if y_max > y_min:
			var bed_h: float = maxf(absf(SUBSTRATE_DEPTH), 0.35)
			params["slope_hint"] = clampf((y_max - y_min) / bed_h, 0.0, 1.35)
			params["bed_top_y"] = y_max
			params["bed_bottom_y"] = minf(float(params.get("bed_bottom_y", 0.0)), y_min)
	TankFidelityRuntime.apply_substrate_strata(params)
	var path_k: float = 1.0 if float(params.get("cap_fraction", 1.0)) < 0.6 else 0.0
	VoxelMat.update_substrate_path(path_k)


func set_substrate_cap_fraction(frac: float) -> void:
	_active_substrate_profile = _active_substrate_profile.duplicate()
	_active_substrate_profile["cap_fraction"] = clampf(frac, 0.08, 0.92)
	_apply_substrate_fidelity_strata()


func carve_cichlid_pit(at: Vector3) -> float:
	if terrain_grid == null or not terrain_grid.has_method("dig_pit"):
		return -1.0
	if not terrain_grid.dig_pit(at.x, at.z, 2):
		return terrain_grid.surface_y_at(at.x, at.z)
	rebuild_substrate_mesh()
	return terrain_grid.surface_y_at(at.x, at.z)


func column_surface_y(x: float, z: float) -> float:
	if terrain_grid != null:
		return terrain_grid.surface_y_at(x, z)
	return SUBSTRATE_DEPTH


func floor_at(x: float, z: float) -> Vector3:
	return Vector3(x, column_surface_y(x, z), z)


func spawn_position_on_floor(x: float, z: float, y_offset: float = 0.0) -> Vector3:
	var margin: float = 0.28
	# Clamp XZ against the substrate disk first. Passing column_surface_y into
	# clamp_inside made dome bowls reject almost every point (the local mound
	# height shrinks the horizontal slice to ~0, collapsing spawns to origin).
	var xz: Vector2 = _footprint().clamp_inside(x, z, margin, SUBSTRATE_DEPTH)
	var floor_y: float = column_surface_y(xz.x, xz.y)
	var pos: Vector3 = Vector3(xz.x, floor_y + y_offset, xz.y)
	# clamp_inside_3d also collapses raised terrain columns on sphere/cylinder
	# bowls to the dome origin — floor spawns only need the XZ footprint check.
	if is_inside_tank_volume(pos.x, pos.y, pos.z, margin):
		return pos
	return clamp_xyz_in_tank(pos, margin, 0.08)


func _terrain_sculpt_ok() -> Callable:
	return func(px: float, py: float, pz: float, margin: float) -> bool:
		return _sculpt_voxel_ok(px, py, pz, margin)


func terrain_place_tool(x: float, z: float, tool: String) -> Dictionary:
	if terrain_grid == null or not TerrainVoxelGrid.tool_is_terrain(tool):
		return {}
	var mat: int = TerrainVoxelGrid.material_from_tool(tool)
	var sculpt_ok: Callable = _terrain_sculpt_ok()
	var undo: Dictionary = terrain_grid.place_at_column(x, z, mat, sculpt_ok)
	if not undo.is_empty() and TerrainVoxelGrid.is_fallable(mat):
		terrain_grid.settle_gravity(sculpt_ok)
	return undo


func terrain_place_brush(x: float, z: float, radius_cells: int, tool: String) -> Array:
	if terrain_grid == null or not TerrainVoxelGrid.tool_is_terrain(tool):
		return []
	var mat: int = TerrainVoxelGrid.material_from_tool(tool)
	var sculpt_ok: Callable = _terrain_sculpt_ok()
	var undos: Array = terrain_grid.place_brush(x, z, radius_cells, mat, sculpt_ok)
	if not undos.is_empty() and TerrainVoxelGrid.is_fallable(mat):
		terrain_grid.settle_gravity(sculpt_ok)
	if not undos.is_empty():
		spawn_substrate_dust(Vector3(x, column_surface_y(x, z), z))
	return undos


func terrain_dig(x: float, z: float) -> Dictionary:
	if terrain_grid == null:
		return {}
	var undo: Dictionary = terrain_grid.dig_at_column(x, z)
	if not undo.is_empty():
		terrain_grid.settle_gravity(_terrain_sculpt_ok())
		spawn_substrate_dust(Vector3(x, column_surface_y(x, z), z))
	return undo


func terrain_dig_brush(x: float, z: float, radius_cells: int) -> Array:
	if terrain_grid == null:
		return []
	var undos: Array = terrain_grid.dig_brush(x, z, radius_cells)
	if not undos.is_empty():
		terrain_grid.settle_gravity(_terrain_sculpt_ok())
		spawn_substrate_dust(Vector3(x, column_surface_y(x, z), z))
	return undos


func terrain_restore_cell(rec: Dictionary) -> void:
	if terrain_grid == null:
		return
	terrain_grid.restore_cell(rec)


func terrain_to_save_dict() -> Dictionary:
	if terrain_grid == null:
		return {}
	return terrain_grid.to_save_dict()


func terrain_apply_save_dict(d: Dictionary) -> bool:
	if terrain_grid == null or d.is_empty():
		return false
	var ok: bool
	if terrain_grid.save_dimensions_match(d):
		ok = terrain_grid.apply_save_dict(d)
	else:
		ok = terrain_grid.overlay_save_dict(d)
	if ok:
		rebuild_substrate_mesh()
		sync_terrain_nutrients()
	return ok


func sync_terrain_nutrients() -> void:
	if terrain_grid == null or substrate_grid == null:
		return
	terrain_grid.sync_nutrients_to_substrate(substrate_grid)
	var peat_n: int = terrain_grid.count_exposed_peat()
	if peat_n > 0:
		tannins = clampf(tannins + float(peat_n) * 0.000002, 0.0, 1.0)


func _build_hardscape(populate: bool = true) -> void:
	var c := Node3D.new()
	c.name = "Hardscape"
	add_child(c)
	_hardscape_occupancy.clear()
	# Empty / guided tanks start with no procedural hardscape - the player
	# sculpts their own. We still create the (empty) Hardscape container so
	# fry-hide behavior and aquascape placement have a parent to attach to.
	if not populate:
		return

	# Read the scenario's hardscape style + density knobs from the active
	# preset. Defaults reproduce the legacy "default" layout (bezier
	# driftwood + Iwagumi stones + pebbles).
	var hs_style: String = "default"
	var hs_driftwood_mult: float = 1.0
	var hs_stones_mult: float = 1.0
	var hs_pebbles_mult: float = 1.0
	var cfg_hs := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg_hs != null:
		var preset_hs: Dictionary = cfg_hs.current_tank_preset()
		hs_style = String(preset_hs.get("hardscape_style", "default"))
	# Wood FORM, not just how much of it. Every tank used to get the same
	# single low arc across the floor, which left the whole middle and upper
	# water column empty - see DriftwoodForm.
	# Precedence: an explicit Settings choice wins, then the preset's own
	# wood_form, then the style default. "auto" means "whatever this tank
	# was designed with", which is what every tank did before the setting
	# existed.
	var hs_wood_form: String = "log"
	var wood_form_detail: int = 2
	var preset_form: String = ""
	if cfg_hs != null:
		wood_form_detail = clampi(int(cfg_hs.get("form_detail")), 0, 2)
		var pw: Dictionary = cfg_hs.current_tank_preset()
		preset_form = String(pw.get("wood_form", ""))
	match hs_style:
		"iwagumi":
			hs_driftwood_mult = 0.0   # no wood — stones tell the story
			hs_stones_mult = 1.0
			hs_pebbles_mult = 1.5
		"blackwater_heavy_wood":
			hs_wood_form = "branch"
			hs_driftwood_mult = 1.6   # thick tangle dominates
			hs_stones_mult = 0.35
			hs_pebbles_mult = 0.3
		"boulder_field":
			hs_driftwood_mult = 0.0   # rock plateaus only
			hs_stones_mult = 1.6
			hs_pebbles_mult = 1.4
		"polyp_jar":
			# Deliberately left as the original single stub: the polyp jar is
			# a tiny sphere whose hardscape is meant to be minimal, and a
			# radiating stump pushes the carpet planting out past where the
			# layout smoke (rightly) expects it.
			hs_driftwood_mult = 0.35  # one short stub
			hs_stones_mult = 0.40
			hs_pebbles_mult = 0.5
		"predator_corners":
			hs_wood_form = "stump"
			hs_driftwood_mult = 0.55  # corners get small piles
			hs_stones_mult = 0.9
			hs_pebbles_mult = 0.4
		"twin_logs":
			hs_wood_form = "log"
			hs_driftwood_mult = 1.25
			hs_stones_mult = 0.55
			hs_pebbles_mult = 0.5
		"jungle_bed":
			# One buried branch and a pebble scatter over the gravel cap.
			# No stone islands: the plants are the scape.
			hs_wood_form = "branch"
			hs_driftwood_mult = 0.7
			hs_stones_mult = 0.0
			hs_pebbles_mult = 1.0
		"live_rock":
			# Reef: stacked aragonite live rock - an arch with a cave under
			# it, a bommie, a back pillar - and rubble. Never driftwood.
			hs_driftwood_mult = 0.0
			hs_stones_mult = 0.0
			hs_pebbles_mult = 0.0
		"cloche_jar":
			# A glass cloche on the gravel and a red-brown pebble scatter.
			# No wood and no stone islands in frame.
			hs_driftwood_mult = 0.0
			hs_stones_mult = 0.0
			hs_pebbles_mult = 1.4
		_:
			pass  # default

	if preset_form != "":
		hs_wood_form = preset_form
	if cfg_hs != null:
		var override: String = String(cfg_hs.get("wood_form"))
		if override != "" and override != "auto":
			hs_wood_form = override
			if override == "none":
				hs_driftwood_mult = 0.0

	var hs_batch := HardscapeBatch.new()
	var add_driftwood_cube: Callable = func(center: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
		var fit: Vector2 = _fit_xz_inside_tank(center.x, center.z, 0.2)
		var p: Vector3 = Vector3(fit.x, center.y, fit.y)
		p.y = clampf(p.y, SUBSTRATE_DEPTH - 0.25, WATER_HEIGHT - 0.35)
		if not is_inside_tank_volume(p.x, p.y, p.z, 0.2):
			return null
		var mi := _add_cube(c, p, size, mat)
		_mark_hardscape_occupancy(p, size)
		return mi
	var add_hardscape_cube: Callable = func(center: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
		var fit: Vector2 = _fit_xz_inside_tank(center.x, center.z, 0.2)
		var p: Vector3 = Vector3(fit.x, center.y, fit.y)
		# Keep hardscape inside the active water volume.
		p.y = clampf(p.y, SUBSTRATE_DEPTH - 0.25, WATER_HEIGHT - 0.35)
		if not is_inside_tank_volume(p.x, p.y, p.z, 0.2):
			return null
		hs_batch.add(c, p, size, mat)
		_mark_hardscape_occupancy(p, size)
		return null

	# 1. Procedural Driftwood Spline (Bezier Curve)
	var bezier: Callable = func(c0: Vector3, c1: Vector3, c2: Vector3, c3: Vector3, t: float) -> Vector3:
		var q0 := c0.lerp(c1, t)
		var q1 := c1.lerp(c2, t)
		var q2 := c2.lerp(c3, t)
		var r0 := q0.lerp(q1, t)
		var r1 := q1.lerp(q2, t)
		return r0.lerp(r1, t)

	var p0 := Vector3(-TANK_HALF_W * 0.8, SUBSTRATE_DEPTH - 0.25, -TANK_HALF_D * 0.4)
	var p1 := Vector3(-TANK_HALF_W * 0.4, SUBSTRATE_DEPTH + 1.25, TANK_HALF_D * 0.2)
	var p2 := Vector3(TANK_HALF_W * 0.1, SUBSTRATE_DEPTH + 1.55, TANK_HALF_D * 0.3)
	var p3 := Vector3(TANK_HALF_W * 0.65, SUBSTRATE_DEPTH + 0.05, -TANK_HALF_D * 0.2)

	var wood_cols: Dictionary = wood_palette()
	var wood_weeks: float = 0.0
	if sim != null and sim.get("tank_age_s") != null:
		wood_weeks = float(sim.tank_age_s) / (WaterChemistry.SIM_DAY_S * 7.0)
	var wood_age: float = clampf(wood_weeks / 3.0, 0.0, 1.0)
	var mat_dark := VoxelMat.make_hardscape((wood_cols["dark"] as Color).darkened(0.10 + wood_age * 0.38), 1, SUBSTRATE_DEPTH)
	var mat_light := VoxelMat.make_hardscape((wood_cols["light"] as Color).darkened(wood_age * 0.32), 1, SUBSTRATE_DEPTH)
	var mat_pale := VoxelMat.make_hardscape(wood_cols["pale"] as Color, 1, SUBSTRATE_DEPTH)
	var mat_bark := VoxelMat.make_hardscape((wood_cols["bark"] as Color).darkened(wood_age * 0.2), 1, SUBSTRATE_DEPTH)
	var mat_knot := VoxelMat.make_hardscape(wood_cols["knot"] as Color, 1, SUBSTRATE_DEPTH)
	var mat_moss := VoxelMat.make_substrate_caustic(Color8(52, 78, 42))
	
	_driftwood_voxels.clear()
	_rock_voxels.clear()

	# Main Trunk — number of steps scales with the driftwood multiplier
	# so scenarios can ship a chunkier tangle (blackwater) or a thin
	# stub (polyp jar) without rewriting the bezier. Iwagumi /
	# boulder_field skip the wood entirely (multiplier=0).
	var build_driftwood: bool = hs_driftwood_mult > 0.001
	# A dedicated RNG seeded from the tank's own seed: stable across reloads,
	# and it does NOT consume from _rng, which would shift every placement
	# made after the hardscape.
	var wood_rng := RandomNumberGenerator.new()
	var seed_src: int = int(sim.tank_seed) if sim != null and sim.get("tank_seed") != null else 12345
	wood_rng.seed = seed_src ^ 0x5EED0D
	var wood_form: int = DriftwoodForm.form_id(hs_wood_form)
	var wood_limbs: Array[Dictionary] = []
	if build_driftwood:
		wood_limbs = DriftwoodForm.limbs(wood_form, wood_rng,
			TANK_HALF_W, TANK_HALF_D, SUBSTRATE_DEPTH, WATER_HEIGHT)
		# VISUAL_DIRECTIONS #17 — slide the whole tangle toward the tank's
		# focal power-point.
		#
		# Biasing the plants alone moved the measured focal offset from 0.062
		# to 0.085 and no further, because hardscape mass scales with the cube
		# of its radius and outweighs everything growing. A TRANSLATION rather
		# than a pull toward a point: the driftwood's form is the thing
		# DriftwoodForm exists to shape, and collapsing it toward a target
		# would flatten the shape to move the average.
		var wood_shift: float = ScapeCompositionScript.power_point_x(
			TANK_HALF_W, _focal_side()) * HARDSCAPE_FOCAL_SHIFT
		if absf(wood_shift) > 0.01:
			for limb in wood_limbs:
				for key in ["p0", "p1", "p2", "p3"]:
					var cp: Vector3 = limb[key]
					cp.x = clampf(cp.x + wood_shift,
						-TANK_HALF_W * 0.86, TANK_HALF_W * 0.86)
					limb[key] = cp
	var base_steps := int(round(80.0 * hs_driftwood_mult)) if build_driftwood else 0
	for limb in wood_limbs:
		var l0: Vector3 = limb["p0"]
		var l1: Vector3 = limb["p1"]
		var l2: Vector3 = limb["p2"]
		var l3: Vector3 = limb["p3"]
		var thick0: float = limb["thick0"]
		var thick1: float = limb["thick1"]
		var steps: int = DriftwoodForm.limb_steps(limb, base_steps)
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			var p: Vector3 = bezier.call(l0, l1, l2, l3, t)
			var size := DriftwoodForm.limb_radius_at(thick0, thick1, t)
			var limb_depth: int = int(limb.get("depth", 0))
			var next_t := minf(t + 0.01, 1.0)
			var prev_t := maxf(t - 0.01, 0.0)
			var tangent: Vector3 = bezier.call(l0, l1, l2, l3, next_t) - bezier.call(l0, l1, l2, l3, prev_t)
			if tangent.length_squared() < 0.0001:
				tangent = Vector3.RIGHT
			tangent = tangent.normalized()
			var normal: Vector3 = tangent.cross(Vector3.UP)
			if normal.length_squared() < 0.01:
				normal = Vector3.BACK
			else:
				normal = normal.normalized()
			var band: float = 0.5 + 0.5 * sin(t * TAU * 3.0)
			var smooth_bark: bool = wood_form == DriftwoodForm.MANZANITA
			var core: Material = mat_light if smooth_bark else (mat_dark if band < 0.62 else mat_light)
			var shell: Material = mat_light if smooth_bark else (mat_bark if band > 0.78 else mat_light)
			var hollow_end: bool = wood_form == DriftwoodForm.LOG and limb_depth == 0 and t > 0.9
			var pale_tip: bool = (wood_form == DriftwoodForm.BRANCH and limb_depth > 0 and t > 0.86) \
				or (wood_form == DriftwoodForm.MANZANITA and t > 0.78)
			if pale_tip:
				size *= 0.72
				shell = mat_pale
				core = mat_pale
			if not smooth_bark and s % 13 == 4:
				core = mat_knot
			var mi_d: MeshInstance3D = add_driftwood_cube.call(p, Vector3(size, size, size), core)
			if mi_d != null:
				_driftwood_voxels.append(mi_d)
			if hollow_end:
				var hole: MeshInstance3D = add_driftwood_cube.call(
					p + tangent * size * 0.2,
					Vector3(size * 0.34, size * 0.34, size * 0.34), mat_knot)
				if hole != null:
					_driftwood_voxels.append(hole)
			elif wood_form == DriftwoodForm.SPIDER and t < 0.08:
				var knot: MeshInstance3D = add_driftwood_cube.call(
					p, Vector3(size * 1.35, size * 1.15, size * 1.35), mat_knot)
				if knot != null:
					_driftwood_voxels.append(knot)
			if s % 19 == 7:
				add_driftwood_cube.call(
					p + Vector3(0.0, size * 0.32, 0.0),
					Vector3(size * 0.34, size * 0.22, size * 0.34), mat_moss)
			if hollow_end:
				continue
			var wood_binormal: Vector3 = DriftwoodForm.section_binormal(tangent, normal)
			for shell_spec in DriftwoodForm.octagonal_section_offsets(
					size, normal, wood_binormal, tangent, wood_form_detail, band,
					smooth_bark):
				var sh_off: Vector3 = shell_spec["offset"]
				var sh_scale: Vector3 = shell_spec["scale"]
				var mi_l: MeshInstance3D = add_driftwood_cube.call(p + sh_off, sh_scale, shell)
				if mi_l != null:
					_driftwood_voxels.append(mi_l)

	# Side Twigs — only when we actually built a main trunk above.
	var twig_configs: Array = []
	if build_driftwood and wood_form == DriftwoodForm.LOG:
		twig_configs = [
			{"t_start": 0.28, "length": 7, "angle_y": -0.65, "angle_z": 0.45, "scale_mult": 0.55},
			{"t_start": 0.52, "length": 6, "angle_y": 0.85, "angle_z": 0.55, "scale_mult": 0.50},
			{"t_start": 0.74, "length": 5, "angle_y": -0.35, "angle_z": 0.65, "scale_mult": 0.45}
		]

	for tc in twig_configs:
		var t_start: float = tc["t_start"]
		var p_start: Vector3 = bezier.call(p0, p1, p2, p3, t_start)
		var size_start: float = lerpf(0.62, 0.25, t_start) * tc["scale_mult"]
		
		# Get tangent and normal to decide branch direction
		var next_t := minf(t_start + 0.01, 1.0)
		var prev_t := maxf(t_start - 0.01, 0.0)
		var tangent: Vector3 = (bezier.call(p0, p1, p2, p3, next_t) - bezier.call(p0, p1, p2, p3, prev_t)).normalized()
		var normal: Vector3 = Vector3(-tangent.z, 0.0, tangent.x).normalized()
		if normal.length_squared() < 0.1:
			normal = Vector3.BACK
		
		var twig_dir: Vector3 = (tangent.rotated(Vector3.UP, tc["angle_y"]) + Vector3.UP * tc["angle_z"]).normalized()
		
		var twig_p: Vector3 = p_start
		var twig_len: int = tc["length"]
		for j in twig_len:
			var jt := float(j) / float(twig_len - 1)
			var size := lerpf(size_start, 0.15, jt)
			
			var step_offset: Vector3 = twig_dir * 0.26
			step_offset += Vector3(sin(float(j) * 1.5) * 0.04, cos(float(j) * 1.2) * 0.03, sin(float(j) * 0.8) * 0.04)
			twig_p += step_offset
			
			var mi_d: MeshInstance3D = add_driftwood_cube.call(
				twig_p, Vector3(size, size, size), mat_dark)
			if mi_d != null:
				_driftwood_voxels.append(mi_d)
			
			if size > 0.22:
				var mi_l: MeshInstance3D = add_driftwood_cube.call(
					twig_p + Vector3(0.0, size * 0.42, 0.0),
					Vector3(size * 0.58, size * 0.58, size * 0.58), mat_light)
				if mi_l != null:
					_driftwood_voxels.append(mi_l)

	# 2. Japanese Iwagumi Rock Clusters
	# Multiplier gates how aggressive the stone work is: boulder_field
	# scales up, polyp_jar/spartan scales down, predator_corners
	# rearranges into two opposing piles handled below.
	var stone_seed: float = 11.0
	if sim != null and sim.get("tank_seed") != null:
		stone_seed = float(sim.tank_seed)
	var stone_family: Dictionary = StoneForm.family_params(int(stone_seed), _stone_kind)
	_stone_strata = stone_family["strata_angle"]
	var kind_def: Dictionary = stone_kind_def(_stone_kind)
	var kind_mats: Array[Material] = stone_kind_materials(kind_def)
	var stone_mat: Material = kind_mats[mini(1, kind_mats.size() - 1)]
	var stone_dark: Material = kind_mats[0]

	var add_rock_voxel: Callable = func(center: Vector3, offset: Vector3, size: Vector3, is_dark: bool, rot: Vector3, detailed: bool = false, shaped_already: bool = false) -> MeshInstance3D:
		var m: Material = stone_vein_material(kind_mats, kind_def, offset, is_dark, detailed)
		var shaped: Vector3 = size if shaped_already else apply_stone_shape(_stone_kind, size)
		if detailed:
			shaped.y *= 1.08
		var b_rot := Basis.from_euler(rot + _stone_strata)
		var rotated_offset := b_rot * offset
		var world_center: Vector3 = center + rotated_offset
		var fit: Vector2 = _fit_xz_inside_tank(world_center.x, world_center.z, 0.2)
		var p: Vector3 = Vector3(fit.x, world_center.y, fit.y)
		# #137 — sit rock into the substrate, not on it.
		p.y = clampf(p.y - 0.12, SUBSTRATE_DEPTH - 0.35, WATER_HEIGHT - 0.35)
		if not is_inside_tank_volume(p.x, p.y, p.z, 0.2):
			return null
		# #135 — sharp broken edges vs weathered: randomize size asymmetry.
		var sz: Vector3 = shaped * Vector3(
			_rng.randf_range(0.92, 1.08),
			_rng.randf_range(0.85, 1.12),
			_rng.randf_range(0.92, 1.08))
		var mi := _add_cube(c, p, sz, m)
		mi.basis = b_rot * Basis.from_euler(Vector3(_rng.randf_range(-0.06, 0.06), _rng.randf_range(-0.06, 0.06), _rng.randf_range(-0.06, 0.06)))
		_mark_hardscape_occupancy(p, sz)
		_rock_voxels.append(mi)
		return mi

	# Style-specific rock arrangements. predator_corners replaces the
	# classic Iwagumi with two opposing corner piles; boulder_field
	# adds six small clusters scattered across the floor (cichlid
	# scenario). polyp_jar / spartan keep the classic but scaled down
	# — handled by the hs_stones_mult check below.
	if hs_style == "predator_corners":
		for side_i in 2:
			var side: float = -1.0 if side_i == 0 else 1.0
			var pc := Vector3(TANK_HALF_W * 0.65 * side, SUBSTRATE_DEPTH, TANK_HALF_D * 0.55 * side)
			var pc_tilt := Vector3(0.15 * side, -0.3, 0.2 * side)
			_place_hardscape_stone(pc, Vector3(1.1, 0.65, 1.1), pc_tilt,
				_hardscape_stone_seed(0x50E1 | side_i), wood_form_detail, add_rock_voxel)
	elif hs_style == "boulder_field":
		var bf_positions: Array = [
			Vector3(-TANK_HALF_W * 0.55, SUBSTRATE_DEPTH, -TANK_HALF_D * 0.30),
			Vector3( TANK_HALF_W * 0.55, SUBSTRATE_DEPTH,  TANK_HALF_D * 0.30),
			Vector3(-TANK_HALF_W * 0.20, SUBSTRATE_DEPTH,  TANK_HALF_D * 0.60),
			Vector3( TANK_HALF_W * 0.20, SUBSTRATE_DEPTH, -TANK_HALF_D * 0.60),
			Vector3(-TANK_HALF_W * 0.70, SUBSTRATE_DEPTH,  TANK_HALF_D * 0.10),
			Vector3( TANK_HALF_W * 0.65, SUBSTRATE_DEPTH, -TANK_HALF_D * 0.05),
		]
		for bf_i in bf_positions.size():
			var bc: Vector3 = bf_positions[bf_i]
			var bt := Vector3(_rng.randf_range(-0.25, 0.25),
				_rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.25, 0.25))
			_place_hardscape_stone(bc, Vector3(0.85, 0.55, 0.85), bt,
				_hardscape_stone_seed(0xB01D | bf_i), wood_form_detail, add_rock_voxel)
	elif hs_style == "live_rock":
		_build_live_rock(c, add_hardscape_cube)
	elif hs_style == "jungle_bed" or hs_style == "cloche_jar":
		_scatter_bed_pebbles(add_hardscape_cube, hs_pebbles_mult)
		if hs_style == "cloche_jar":
			_build_glass_cloche(c)
	elif hs_stones_mult > 0.01:
		_build_iwagumi_clusters(add_rock_voxel, add_hardscape_cube,
			stone_mat, stone_dark, hs_pebbles_mult, wood_form_detail)

	# PERFORMANCE_UNTHROTTLED #79 — batch static pebbles into per-material MultiMesh.
	hs_batch.flush()

	# Publish hardscape contact-AO footprints to the substrate shaders.
	# We pick the 8 lowest hardscape voxels (those nearest the substrate
	# surface) as proxy contact points — driftwood/rock that sits ON the
	# sand. Real AO would project from full mesh footprints; this proxy
	# darkens a soft circle on the substrate beneath each anchor, which
	# is the visible cue the player reads ("the wood is resting on the
	# bed, not floating above it"). Radius scaled by voxel size so a
	# wide rock base AOs over a wider patch than a thin twig.
	_publish_substrate_contact_ao()
	_spawn_starter_objects(c)
	_build_hardscape_occluders(c)
	rebuild_hair_mounds()
	# Publish the filter intake position as the flow-origin so the
	# substrate_caustic ripple-deepening kicks in. sim.filter_intake_pos
	# is set later in the bootstrap flow, so we publish a zero-gain
	# default now and let sim_driver re-publish when it's ready.
	VoxelMat.update_substrate_flow_origin(Vector3.ZERO, 0.0)


# ---- Live rock (REAL_TANK top-10 #10) ---------------------------------------
#
# A reef tank is built on rock, not sand: piled porous aragonite with caves,
# arches and overhangs, crusted in coralline algae, the corals growing ON it.
# The reef used to get the freshwater default - a mossy driftwood log and
# Iwagumi stones - with every coral standing in open sand.
#
# The structure is a set of overlapping blobs, each filled with craggy
# rotated boxes: two piers and the span that bridges them (the gap below is
# the cave), a bommie on the right flank and a tall pillar at the back left.
# Positions are fractions of the tank and sizes scale with it, so a pico cube
# gets a smaller reef rather than a crowded one. Own RNG, tank-seeded.
func _build_live_rock(c: Node3D, add_rubble: Callable) -> void:
	_live_rock_perches.clear()
	var rr := RandomNumberGenerator.new()
	rr.seed = (int(sim.tank_seed) if sim != null and sim.get("tank_seed") != null else 12345) ^ 0x2EEF
	# Weathered live-rock tones dark enough to separate cleanly from #d2c7b0
	# aragonite sand instead of blending into the bed.
	var mats: Array = [
		VoxelMat.make_hardscape(Color8(116, 102, 88), 3, SUBSTRATE_DEPTH),
		VoxelMat.make_hardscape(Color8(92, 80, 70), 3, SUBSTRATE_DEPTH),
		VoxelMat.make_hardscape(Color8(136, 118, 98), 3, SUBSTRATE_DEPTH),
	]
	var hole_mat := VoxelMat.make_hardscape(Color8(18, 14, 16), 3, SUBSTRATE_DEPTH)
	var crust_mat := VoxelMat.make_hardscape(Color8(150, 62, 118), 3, SUBSTRATE_DEPTH)
	var cave_mat := VoxelMat.make_hardscape(Color8(22, 32, 72), 3, SUBSTRATE_DEPTH)
	var col_h: float = maxf(WATER_HEIGHT - SUBSTRATE_DEPTH, 1.0)
	var k: float = clampf(minf(TANK_HALF_W, TANK_HALF_D) / 7.0, 0.5, 1.5)
	# [centre (x frac, height frac above the sand, z frac), radii, boxes]
	var blobs: Array = [
		[Vector3(-0.44, 0.09, -0.30), Vector3(1.0, 1.25, 0.9), 16],
		[Vector3(0.12, 0.07, -0.38), Vector3(0.9, 1.05, 0.85), 14],
		[Vector3(-0.16, 0.29, -0.33), Vector3(2.3, 0.45, 0.85), 18],
		[Vector3(0.56, 0.05, 0.14), Vector3(1.35, 0.95, 1.25), 18],
		[Vector3(0.58, 0.18, 0.10), Vector3(0.75, 0.6, 0.75), 9],
		[Vector3(-0.70, 0.17, -0.66), Vector3(0.75, 1.75, 0.75), 14],
		[Vector3(-0.68, 0.56, -0.62), Vector3(0.55, 2.25, 0.55), 16],
	]
	var tops: Array = []
	var blob_i: int = 0
	for b in blobs:
		var cf: Vector3 = b[0]
		var rad: Vector3 = (b[1] as Vector3) * k
		var centre := Vector3(cf.x * TANK_HALF_W, SUBSTRATE_DEPTH + cf.y * col_h,
			cf.z * TANK_HALF_D)
		for _i in int(b[2]):
			var u := Vector3.ZERO
			for _t in 8:
				u = Vector3(rr.randf_range(-1, 1), rr.randf_range(-1, 1), rr.randf_range(-1, 1))
				if u.length_squared() <= 1.0:
					break
			var p: Vector3 = centre + u * rad * 0.78
			# The long span is an arch: leave the underside open so you can see through.
			if blob_i == 2 and u.y < -0.05:
				continue
			if blob_i == 2 and absf(u.x) < 0.18 and u.y < 0.25:
				continue
			if rr.randf() < 0.14:
				continue
			p.y = maxf(p.y, SUBSTRATE_DEPTH - 0.25)
			var base_sz: float = rr.randf_range(0.45, 0.95) * k
			var sz := Vector3(base_sz * rr.randf_range(0.85, 1.3),
				base_sz * rr.randf_range(0.6, 1.0), base_sz * rr.randf_range(0.85, 1.3))
			var fit: Vector2 = _fit_xz_inside_tank(p.x, p.z, sz.x * 0.6 + 0.2)
			p.x = fit.x
			p.z = fit.y
			if not is_inside_tank_volume(p.x, p.y, p.z, 0.2):
				continue
			var use_mat: Material = mats[rr.randi() % mats.size()]
			if p.y < SUBSTRATE_DEPTH + 0.45 and blob_i == 2:
				use_mat = cave_mat
			elif rr.randf() < 0.16 and p.y > centre.y:
				use_mat = crust_mat
			elif rr.randf() < 0.1:
				use_mat = hole_mat
				sz *= 0.45
			var mi := _add_cube(c, p, sz, use_mat)
			mi.basis = Basis.from_euler(Vector3(rr.randf_range(-0.35, 0.35),
				rr.randf_range(-0.8, 0.8), rr.randf_range(-0.35, 0.35))) \
				* Basis.from_scale(Vector3.ONE)
			_mark_hardscape_occupancy(p, sz)
			_rock_voxels.append(mi)
			tops.append(Vector3(p.x, p.y + sz.y * 0.45, p.z))
		blob_i += 1
	# Rubble round the bases: the broken pieces every rockscape sheds.
	for b in blobs:
		var cf2: Vector3 = b[0]
		if cf2.y > 0.15:
			continue
		var rad2: Vector3 = (b[1] as Vector3) * k
		for _j in 8:
			var ang: float = rr.randf() * TAU
			var rx: float = cf2.x * TANK_HALF_W + cos(ang) * rad2.x * rr.randf_range(0.85, 1.35)
			var rz: float = cf2.z * TANK_HALF_D + sin(ang) * rad2.z * rr.randf_range(0.85, 1.35)
			var rs: float = rr.randf_range(0.1, 0.24) * k
			var chip: Material = hole_mat if rr.randf() < 0.35 else mats[2]
			add_rubble.call(Vector3(rx, column_surface_y(rx, rz) + rs * 0.25, rz),
				Vector3(rs * rr.randf_range(0.7, 1.6), rs * 0.45, rs * rr.randf_range(0.6, 1.3)), chip)
	# Perches: exposed tops, highest first, spaced so two corals never fight
	# for one ledge. A top with another box sitting just above it is covered.
	tops.sort_custom(func(a, b): return a.y > b.y)
	var spacing: float = 1.05 * k
	for t in tops:
		var tv: Vector3 = t
		if tv.y < SUBSTRATE_DEPTH + 0.5:
			continue
		var ok: bool = true
		for q in tops:
			var qv: Vector3 = q
			if qv.y > tv.y + 0.08 and Vector2(qv.x - tv.x, qv.z - tv.z).length() < 0.35 * k:
				ok = false
				break
		if ok:
			for pc in _live_rock_perches:
				if (pc - tv).length() < spacing:
					ok = false
					break
		if ok:
			_live_rock_perches.append(tv)
		if _live_rock_perches.size() >= 14:
			break


# Where coral `idx` of a group settles: every `every`-th one goes up on the
# live rock while ledges last, the rest on the sand at `xz`.
func _coral_base(c: Coral, xz: Vector2, idx: int, every: int) -> Vector3:
	if not _live_rock_perches.is_empty() and idx % every == 0:
		c.perched = true
		return _live_rock_perches.pop_front()
	return spawn_position_on_floor(xz.x, xz.y)


# Preset key `hair_mound_count` (int, absent = 0): that many hair-algae
# mounds (scripts/hair_mound.gd), placed first on nodes in the group
# "hair_mound_host" (a scenario can tag a cloche or a chosen stone; meta
# "mound_radius" overrides the default 0.9), then on the tallest hardscape
# tops at least 2 u apart. Cosmetic and deterministic: rebuilt from the
# preset on every build or load, never saved. Public so a scenario that tags
# a host after the hardscape is built can rebuild.
func rebuild_hair_mounds() -> void:
	if _hair_mounds != null and is_instance_valid(_hair_mounds):
		_hair_mounds.queue_free()
	_hair_mounds = null
	var cfg := AppServices.tank_config()
	var count: int = 0
	if cfg != null and cfg.has_method("current_tank_preset"):
		count = int((cfg.current_tank_preset() as Dictionary).get("hair_mound_count", 0))
	if count <= 0 or not is_inside_tree():
		return
	var centers: Array = []
	var radii: Array = []
	for host_v in get_tree().get_nodes_in_group("hair_mound_host"):
		var host := host_v as Node3D
		if host == null or centers.size() >= count:
			continue
		centers.append(to_local(host.global_position))
		radii.append(float(host.get_meta("mound_radius", 0.9)))
	var tops: Array = []
	for arr in [_rock_voxels, _driftwood_voxels]:
		for mi_v in arr:
			var mi := mi_v as MeshInstance3D
			if mi == null or not is_instance_valid(mi) or not mi.is_inside_tree():
				continue
			var half: float = (mi.mesh as BoxMesh).size.y * 0.5 if mi.mesh is BoxMesh else 0.0
			tops.append(to_local(mi.global_position) + Vector3(0.0, half, 0.0))
	tops.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
	for top_v in tops:
		if centers.size() >= count:
			break
		var top: Vector3 = top_v
		var clear: bool = true
		for c_v in centers:
			var cc: Vector3 = c_v
			if Vector2(cc.x - top.x, cc.z - top.z).length() < 2.0:
				clear = false
				break
		if clear:
			centers.append(top)
			radii.append(0.9)
	if centers.is_empty():
		return
	var first: Vector3 = centers[0]
	var seed_value: int = int(absf(first.x * 7331.0 + first.z * 1777.0)) + count
	_hair_mounds = HairMoundScript.new()
	_hair_mounds.name = "HairMounds"
	add_child(_hair_mounds)
	_hair_mounds.build(centers, radii, seed_value)


func _spawn_starter_objects(parent: Node3D) -> void:
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg == null or not cfg.has_method("current_tank_preset"):
		return
	var preset: Dictionary = cfg.current_tank_preset()
	var specs: Variant = preset.get("starter_objects", null)
	if not (specs is Array) or (specs as Array).is_empty():
		return
	var shelters: Array = []
	var bubbles: Array = []
	var biofilm: Array = []
	var hammocks: Array = []
	var tannin_count: int = 0
	var hw: float = maxf(2.0, TANK_HALF_W)
	var hd: float = maxf(2.0, TANK_HALF_D)
	var starter_idx: int = 0
	for entry_v in (specs as Array):
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var oid: String = String(entry.get("id", ""))
		if oid.is_empty():
			continue
		var xz: Vector2 = entry.get("xz", Vector2.ZERO)
		var yaw: float = float(entry.get("yaw", 0.0))
		var sc: float = clampf(float(entry.get("scale", 1.0)), 0.5, 2.0)
		var sink: float = clampf(float(entry.get("sink", 0.0)), 0.0, 0.5)
		var fp: Vector3 = _ObjectMeshes.footprint(oid) * sc
		var max_x: float = maxf(0.4, hw - fp.x * 0.55 - 0.35)
		var max_z: float = maxf(0.4, hd - fp.z * 0.55 - 0.35)
		var wx: float = clampf(xz.x * hw, -max_x, max_x)
		var wz: float = clampf(xz.y * hd, -max_z, max_z)
		var sy: float = column_surface_y(wx, wz)
		var node: Node3D = _ObjectMeshes.spawn(oid)
		if node.get_child_count() == 0:
			node.free()
			continue
		var pos := Vector3(wx, sy - fp.y * sink, wz)
		node.position = pos
		node.rotation_degrees = Vector3(0.0, yaw, 0.0)
		node.scale = Vector3.ONE * sc
		node.set_meta("aquascape_tool", "object")
		node.set_meta("aquascape_object_id", oid)
		node.set_meta("starter_object", true)
		node.set_meta("starter_object_idx", starter_idx)
		starter_idx += 1
		parent.add_child(node)
		_mark_hardscape_occupancy(pos, fp)
		if _ObjectLib.is_hide_object(oid):
			shelters.append(pos + Vector3(0.0, fp.y * 0.32, 0.0))
		if _ObjectLib.is_bubbler_object(oid):
			bubbles.append(pos + Vector3(0.0, fp.y * 0.85, 0.0))
		if _ObjectLib.is_biofilm_object(oid):
			biofilm.append(pos + Vector3(0.0, fp.y * 0.25, 0.0))
		if _ObjectLib.is_tannin_object(oid):
			tannin_count += 1
		if oid == "betta_hammock":
			hammocks.append(pos + Vector3(0.0, fp.y * 0.72, 0.0))
	sync_object_habitats(shelters, bubbles, biofilm, tannin_count, hammocks)


func _build_hardscape_occluders(parent: Node3D) -> void:
	var candidates: Array = []
	for entry in [
			{"nodes": _rock_voxels, "kind": "rock"},
			{"nodes": _driftwood_voxels, "kind": "wood"},
	]:
		for value in entry.nodes:
			var mi := value as MeshInstance3D
			if mi == null or not is_instance_valid(mi) or not (mi.mesh is BoxMesh):
				continue
			candidates.append({
				"position": mi.position,
				"size": (mi.mesh as BoxMesh).size,
				"opaque": true,
				"moving": false,
				"kind": entry.kind,
			})
	var quality_tier: int = 0
	var cfg := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg != null and cfg.get("shader_cost_tier") != null:
		quality_tier = int(cfg.shader_cost_tier)
	_hardscape_occluder_stats = HardscapeOccludersScript.build(
		parent, candidates, quality_tier)


# VISUAL_TRUTH #061 / #063 — push shadow uniforms into substrate_opaque only
# (floor swap path). Materials are shared from VoxelMat; unique instances
# are reached via the live Substrate container.
func _each_substrate_opaque_material(handler: Callable) -> void:
	if _substrate_container == null:
		return
	var seen: Dictionary = {}
	for child in _substrate_container.get_children():
		if not (child is MeshInstance3D):
			continue
		var mo: Material = (child as MeshInstance3D).material_override
		if mo == null or not (mo is ShaderMaterial):
			continue
		var sm: ShaderMaterial = mo as ShaderMaterial
		var sid: int = sm.get_instance_id()
		if seen.has(sid):
			continue
		seen[sid] = true
		handler.call(sm)


func _sun_shadow_offset_from_phase(phase: float) -> Vector2:
	var arc: float = (phase - 0.25) * TAU
	var elev: float = cos(arc)
	var stretch: float = (1.0 - elev) * 0.42
	return Vector2(sin(arc) * stretch, cos(arc) * stretch * 0.15)


func _fish_blob_dir_len_for(node: Node3D, radius: float) -> Vector4:
	var dir := Vector2.ZERO
	var half_len: float = 0.0
	if node != null:
		var hv: Variant = node.get("heading")
		if hv is Vector3:
			var h: Vector3 = hv as Vector3
			h.y = 0.0
			if h.length_squared() > 1e-6:
				dir = Vector2(h.x, h.z).normalized()
				var scale_v: Variant = node.get("adult_voxel_scale")
				var av: float = 0.18
				if scale_v != null:
					av = float(scale_v)
				half_len = clampf(av * 1.75, 0.08, radius * 1.4)
		if half_len < 0.05 and node is Fish:
			var bf: Vector3 = -(node as Node3D).global_basis.z
			bf.y = 0.0
			if bf.length_squared() > 1e-6:
				dir = Vector2(bf.x, bf.z).normalized()
				half_len = clampf(radius * 0.95, 0.1, 0.52)
	return Vector4(dir.x, dir.y, half_len, 0.0)


func _hardscape_footprint_capsules(mi: MeshInstance3D) -> Array:
	var out: Array = []
	var bm := mi.mesh as BoxMesh
	if bm == null:
		return out
	var sz: Vector3 = bm.size
	var t: Transform3D = mi.global_transform
	var origin: Vector3 = t.origin
	var bx: Vector3 = t.basis.x
	var bz: Vector3 = t.basis.z
	bx.y = 0.0
	bz.y = 0.0
	var hx_world: float = bx.length() * sz.x * 0.5
	var hz_world: float = bz.length() * sz.z * 0.5
	if hx_world < 1e-4 and hz_world < 1e-4:
		return out
	if bx.length_squared() > 1e-6:
		bx = bx.normalized()
	else:
		bx = Vector3.RIGHT
	if bz.length_squared() > 1e-6:
		bz = bz.normalized()
	else:
		bz = Vector3.FORWARD
	var center := Vector2(origin.x, origin.z)

	var along_x: bool = hx_world >= hz_world
	var primary_dir: Vector3 = bx if along_x else bz
	var cross_dir: Vector3 = bz if along_x else bx
	var primary_half: float = hx_world if along_x else hz_world
	var cross_half: float = hz_world if along_x else hx_world
	var primary_r: float = maxf(cross_half * 0.9, 0.06)
	out.append({
		"pos": Vector4(center.x, center.y, 0.0, primary_r),
		"dir": Vector4(primary_dir.x, primary_dir.z, primary_half, 0.0),
	})
	if cross_half > 0.11:
		out.append({
			"pos": Vector4(center.x, center.y, 0.0, maxf(primary_half * 0.26, 0.05)),
			"dir": Vector4(cross_dir.x, cross_dir.z, cross_half * 0.72, 0.0),
		})
	return out


func _push_substrate_opaque_hardscape_footprints(pos: Array, dir_len: Array, live: int) -> void:
	_last_hardscape_footprint_pos = pos
	_last_hardscape_footprint_dir_len = dir_len
	var count: int = clampi(live, 0, _HARDSCAPE_FOOTPRINT_SLOTS)
	_each_substrate_opaque_material(func(mat: ShaderMaterial) -> void:
		mat.set_shader_parameter("hardscape_shadow_pos", pos)
		mat.set_shader_parameter("hardscape_shadow_dir_len", dir_len)
		mat.set_shader_parameter("hardscape_shadow_count", count))


func _push_substrate_opaque_blob_shadows(
		points: Array,
		dir_len: Array,
		dusk: float,
		gain: float,
		sun_offset: Vector2) -> void:
	var packed_pos: Array[Vector4] = []
	var packed_dir: Array[Vector4] = []
	packed_pos.resize(_OPAQUE_BLOB_SHADOW_SLOTS)
	packed_dir.resize(_OPAQUE_BLOB_SHADOW_SLOTS)
	var live: int = 0
	for i in _OPAQUE_BLOB_SHADOW_SLOTS:
		var p: Vector4 = Vector4.ZERO
		var d: Vector4 = Vector4.ZERO
		if i < points.size() and points[i] is Vector4:
			p = points[i] as Vector4
		if i < dir_len.size() and dir_len[i] is Vector4:
			d = dir_len[i] as Vector4
		packed_pos[i] = p
		packed_dir[i] = d
		if p.w > 0.001:
			live = i + 1
	var dusk_k: float = clampf(dusk, 0.0, 1.0)
	var gain_k: float = clampf(gain, 0.0, 1.5)
	_each_substrate_opaque_material(func(mat: ShaderMaterial) -> void:
		mat.set_shader_parameter("blob_shadow_points", packed_pos)
		mat.set_shader_parameter("blob_shadow_dir_len", packed_dir)
		mat.set_shader_parameter("blob_shadow_count", live)
		mat.set_shader_parameter("blob_shadow_gain", gain_k)
		mat.set_shader_parameter("shadow_dusk", dusk_k)
		mat.set_shader_parameter("sun_shadow_offset", sun_offset))


# Pick up to 8 hardscape voxels closest to the substrate surface and
# publish their xz positions + a radius as contact-AO footprints. Called
# at end of _build_hardscape; safe to call again if hardscape changes.
func _publish_substrate_contact_ao() -> void:
	# Score = how close the voxel sits to substrate top; lower is better.
	var pool: Array = []
	for mi in _driftwood_voxels:
		if not is_instance_valid(mi):
			continue
		var p: Vector3 = mi.position
		# Only voxels within 0.4 m of the substrate top count as "contact" —
		# anything higher is mid-trunk wood and shouldn't cast AO down.
		if p.y > SUBSTRATE_DEPTH + 0.40:
			continue
		var bm := mi.mesh as BoxMesh
		var size: float = 0.5
		if bm != null:
			size = (bm.size.x + bm.size.z) * 0.5
		pool.append({"y": p.y, "x": p.x, "z": p.z, "r": clampf(size * 1.05, 0.08, 0.85), "mi": mi})
	for mi in _rock_voxels:
		if not is_instance_valid(mi):
			continue
		var p: Vector3 = mi.position
		if p.y > SUBSTRATE_DEPTH + 0.45:
			continue
		var bm := mi.mesh as BoxMesh
		var size: float = 0.6
		if bm != null:
			size = (bm.size.x + bm.size.z) * 0.5
		pool.append({"y": p.y, "x": p.x, "z": p.z, "r": maxf(size * 1.5, 0.55), "mi": mi})
	pool.sort_custom(func(a, b): return a["y"] < b["y"])
	var pts: Array = []
	var footprint_pos: Array[Vector4] = []
	var footprint_dir: Array[Vector4] = []
	footprint_pos.resize(_HARDSCAPE_FOOTPRINT_SLOTS)
	footprint_dir.resize(_HARDSCAPE_FOOTPRINT_SLOTS)
	for i in _HARDSCAPE_FOOTPRINT_SLOTS:
		footprint_pos[i] = Vector4.ZERO
		footprint_dir[i] = Vector4.ZERO
	var footprint_i: int = 0
	for e in pool:
		var far: bool = true
		for kept in pts:
			var dx: float = float(e["x"]) - float(kept.x)
			var dz: float = float(e["z"]) - float(kept.z)
			if dx * dx + dz * dz < 1.2:
				far = false
				break
		if not far:
			continue
		pts.append(Vector4(e["x"], e["y"], e["z"], e["r"]))
		var src_mi: MeshInstance3D = e.get("mi") as MeshInstance3D
		if src_mi != null and is_instance_valid(src_mi) and footprint_i < _HARDSCAPE_FOOTPRINT_SLOTS:
			for seg in _hardscape_footprint_capsules(src_mi):
				if footprint_i >= _HARDSCAPE_FOOTPRINT_SLOTS:
					break
				footprint_pos[footprint_i] = seg["pos"] as Vector4
				footprint_dir[footprint_i] = seg["dir"] as Vector4
				footprint_i += 1
		if pts.size() >= 12:
			break
	if pts.size() < 12:
		for e in pool:
			var v := Vector4(e["x"], e["y"], e["z"], e["r"])
			if pts.has(v):
				continue
			pts.append(v)
			if pts.size() >= 12:
				break
	_last_contact_ao_points = pts
	VoxelMat.update_substrate_contact_ao(pts)
	_push_substrate_opaque_hardscape_footprints(footprint_pos, footprint_dir, footprint_i)
	if _substrate_container != null and not pts.is_empty():
		SubstrateAoBake.apply_to_container(_substrate_container, pts, SUBSTRATE_DEPTH)


# Original three-island Iwagumi (Oyaishi / Fukuishi / Soishi) + pebble
# accents. Pulled into a helper so style branches can opt out cleanly.
# `add_rock_voxel` and `add_hardscape_cube` are closures captured from
# _build_hardscape; we pass them in rather than redeclaring globally.
# Red-brown gravel-cap pebbles for the jungle styles (reference photos: the
# cap is a mix of rust, brick and umber stones, not grey rock). Batched through
# the hardscape MultiMesh like every other pebble. A dedicated RNG so the
# scatter does not shift placements drawn from _rng afterwards.
func _scatter_bed_pebbles(add_hardscape_cube: Callable, mult: float) -> void:
	var tones: Array[Color] = [
		Color8(132, 64, 44), Color8(104, 56, 42), Color8(152, 94, 64),
		Color8(86, 50, 40), Color8(170, 104, 70),
	]
	var mats: Array[Material] = []
	for t in tones:
		mats.append(VoxelMat.make_substrate_caustic(t))
	var rng := RandomNumberGenerator.new()
	var seed_src: int = int(sim.tank_seed) if sim != null and sim.get("tank_seed") != null else 12345
	rng.seed = seed_src ^ 0x9EBB1E
	var area: float = TANK_HALF_W * TANK_HALF_D * 4.0
	var n: int = clampi(int(round(area * 0.55 * mult)), 8, 64)
	for i in n:
		var xz: Vector2 = Vector2(rng.randf_range(-TANK_HALF_W, TANK_HALF_W) * 0.86,
			rng.randf_range(-TANK_HALF_D, TANK_HALF_D) * 0.86)
		# Pebbles collect toward the front glass, where the photos show them.
		xz.y = lerpf(xz.y, absf(xz.y), 0.45)
		var sz: float = rng.randf_range(0.12, 0.30)
		var y: float = column_surface_y(xz.x, xz.y) - sz * 0.25
		add_hardscape_cube.call(Vector3(xz.x, y, xz.y),
			Vector3(sz, sz * rng.randf_range(0.55, 0.85), sz * rng.randf_range(0.8, 1.2)),
			mats[rng.randi() % mats.size()])


# The keeper's glass apothecary cloche (hex_jungle). Built by GlassCloche;
# this only picks the spot, reserves the ring in the occupancy grid so fish
# and plants route around the glass, and tags the lid as a hair-mound host.
func _build_glass_cloche(parent: Node3D) -> void:
	var room: float = WATER_HEIGHT - SUBSTRATE_DEPTH
	var radius: float = clampf(minf(TANK_HALF_W, TANK_HALF_D) * 0.14, 0.45, 1.1)
	var height: float = clampf(room * 0.22, 1.2, radius * 3.6)
	var fit: Vector2 = _fit_xz_inside_tank(-TANK_HALF_W * 0.34, TANK_HALF_D * 0.28, radius + 0.3)
	var base := Vector3(fit.x, column_surface_y(fit.x, fit.y) - 0.04, fit.y)
	var cloche: Node3D = GlassClocheScript.build(radius, height, WATER_HEIGHT)
	cloche.name = "GlassCloche"
	cloche.position = base
	parent.add_child(cloche)
	var lid_top: Node3D = cloche.get_node_or_null("LidTop")
	if lid_top != null:
		lid_top.add_to_group("hair_mound_host")
		lid_top.set_meta("mound_radius", radius * 0.8)
	var knob := MeshInstance3D.new()
	knob.name = "ClocheKnob"
	knob.mesh = VoxelMat.get_box(Vector3(0.1, 0.08, 0.1))
	knob.material_override = VoxelMat.make(Color8(236, 242, 248))
	knob.position = Vector3(0.0, height * 0.98, 0.0)
	cloche.add_child(knob)
	# Occupancy on the ring only: the jar is hollow, and blocking its whole
	# volume would push the carpet out of a patch it visibly sits on.
	for k in 10:
		var a: float = TAU * float(k) / 10.0
		var p: Vector3 = base + Vector3(cos(a) * radius, height * 0.4, sin(a) * radius)
		_mark_hardscape_occupancy(p, Vector3(0.3, height * 0.8, 0.3))
	if has_method("rebuild_hair_mounds"):
		call_deferred("rebuild_hair_mounds")


func stone_kind_def(kind_id: String) -> Dictionary:
	if STONE_KINDS.has(kind_id):
		return STONE_KINDS[kind_id]
	return STONE_KINDS["grey_ridge"]


func stone_kind_materials(kind: Dictionary) -> Array[Material]:
	var out: Array[Material] = []
	var ramp: Array = kind.get("ramp", [])
	for col in ramp:
		if col is Color:
			out.append(VoxelMat.make_hardscape(col, 2, SUBSTRATE_DEPTH))
	if out.is_empty():
		out.append(VoxelMat.make_hardscape(C_STONE_LIGHT, 2, SUBSTRATE_DEPTH))
	return out


static func apply_stone_shape(kind_id: String, size: Vector3) -> Vector3:
	return _StoneKindLib.apply_shape(kind_id, size)


func stone_vein_material(mats: Array[Material], kind: Dictionary, offset: Vector3,
		is_dark: bool, detailed: bool) -> Material:
	var n: int = mats.size()
	if n == 0:
		return VoxelMat.make_hardscape(C_STONE_LIGHT, 2, SUBSTRATE_DEPTH)
	var idx: int = 0 if is_dark else mini(1, n - 1)
	var vein: String = String(kind.get("vein", "none"))
	var h: float = absf(sin(offset.x * 5.1 + offset.y * 3.4 + offset.z * 2.2))
	match vein:
		"white", "pit":
			if detailed or h > 0.78:
				idx = mini(2, n - 1)
		"edge":
			if detailed or absf(offset.x) + absf(offset.z) > 0.28:
				idx = mini(2, n - 1)
		"pore":
			if h > 0.66:
				idx = mini(2, n - 1)
		"band":
			idx = posmod(int(floor((offset.y + 1.2) * 2.0)), n)
		_:
			idx = 0 if is_dark else mini(1, n - 1)
	return mats[idx]


func set_stone_kind(kind_id: String) -> void:
	if STONE_KINDS.has(kind_id):
		_stone_kind = kind_id


func _hardscape_age_days() -> float:
	if _patina_preview_days >= 0.0:
		return _patina_preview_days
	if _scrub_hold > 0.0:
		return 0.4
	if sim != null and sim.has_method("tank_age_days"):
		return float(sim.tank_age_days())
	if sim != null and sim.get("tank_age_s") != null:
		return float(sim.tank_age_s) / WaterChemistry.SIM_DAY_S
	return 0.0


func preview_patina_days(days: float) -> void:
	_patina_preview_days = maxf(days, 0.0)
	_push_hardscape_age()


func clear_patina_preview() -> void:
	_patina_preview_days = -1.0
	_push_hardscape_age()


func _settle_overgrowth() -> void:
	if has_meta("_overgrowth_settled") or plants_root == null:
		return
	var days: float = _hardscape_age_days()
	if days < 40.0:
		return
	set_meta("_overgrowth_settled", true)
	var extra: float = clampf((days - 40.0) / 200.0, 0.0, 0.12)
	for p in plants_root.get_children():
		if not is_instance_valid(p):
			continue
		if SaveHelpers._flag(p.get("trimmed"), false):
			continue
		p.scale = p.scale * (1.0 + extra)


func note_deep_clean() -> void:
	_clear_mineral_spots()
	_water_fresh_t = maxf(_water_fresh_t, 40.0)
	scrub_hardscape()


func scrub_hardscape() -> void:
	biofilm_progress = 0.0
	_apply_biofilm_tints()
	_scrub_sparkle = 1.0
	_scrub_hold = 6.0
	_push_hardscape_age()


func _push_hardscape_age() -> void:
	var age_01: float = _HardscapeAge.patina_age_01(_hardscape_age_days())
	if _scrub_hold > 0.0:
		age_01 *= 0.2
	VoxelMat.update_hardscape_age(age_01, _scrub_sparkle)


func ramp_opening_lights(seconds: float) -> void:
	if _directional_light == null:
		return
	var goal: float = _directional_light.light_energy
	_directional_light.light_energy = goal * 0.08
	var tw := create_tween()
	tw.tween_property(_directional_light, "light_energy", goal, maxf(seconds, 0.2))


func set_plants_hidden(on: bool) -> void:
	if plants_root != null:
		plants_root.visible = not on


func set_silhouette_view(on: bool) -> void:
	_paint_silhouette(plants_root, on)
	var hs: Node = get_node_or_null("Hardscape")
	_paint_silhouette(hs, on)
	if _water_mesh != null:
		_water_mesh.visible = not on
	if fauna_root != null:
		fauna_root.visible = not on


func _paint_silhouette(n: Node, on: bool) -> void:
	if n == null:
		return
	for c in n.get_children():
		if c is MeshInstance3D:
			var mi: MeshInstance3D = c as MeshInstance3D
			var sm: ShaderMaterial = mi.material_override as ShaderMaterial
			if sm != null:
				if on:
					if not mi.has_meta("_sil_mat"):
						var dup: ShaderMaterial = sm.duplicate() as ShaderMaterial
						dup.set_shader_parameter("albedo", Color(0.02, 0.02, 0.02))
						mi.set_meta("_sil_mat", sm)
						mi.material_override = dup
				elif mi.has_meta("_sil_mat"):
					mi.material_override = mi.get_meta("_sil_mat")
					mi.remove_meta("_sil_mat")
		_paint_silhouette(c, on)


func set_wood_kind(kind_id: String) -> void:
	if WOOD_KINDS.has(kind_id):
		_wood_kind = kind_id


func wood_palette() -> Dictionary:
	return _WoodKindLib.palette(_wood_kind)


func stone_place_color() -> Color:
	var ramp: Array = stone_kind_def(_stone_kind).get("ramp", [])
	if ramp.is_empty() or not (ramp[0] is Color):
		return C_STONE_LIGHT
	return ramp[_rng.randi() % ramp.size()]


func _hardscape_stone_seed(salt: int) -> int:
	var base: int = int(sim.tank_seed) if sim != null and sim.get("tank_seed") != null else 12345
	return base ^ salt


func _place_hardscape_stone(center: Vector3, size: Vector3, tilt: Vector3, seed_val: int,
		form_detail: int, add_rock_voxel: Callable) -> void:
	var bury: float = -0.12 * size.y
	var cluster: Array = StoneForm.generate_cluster(_stone_kind, size, seed_val, form_detail)
	for i in cluster.size():
		var spec: Dictionary = cluster[i]
		var off: Vector3 = spec["offset"] + Vector3(0.0, bury, 0.0)
		var cell_scale: Vector3 = spec["scale"]
		var rot_y: float = float(spec.get("rot_y", 0.0))
		var role: String = String(spec.get("role", "body"))
		var rot := tilt + Vector3(0.0, rot_y, 0.0)
		var bright_role: bool = role in ["vein", "calcite", "rim", "ridge"]
		var is_dark: bool = role in ["pit", "pore"] or (not bright_role and i % 3 == 0)
		var detailed: bool = role != "body" or form_detail >= 2
		add_rock_voxel.call(center, off, cell_scale, is_dark, rot, detailed, true)


func _iwagumi_flow_direction() -> Vector2:
	var anchor_x: float = 0.0
	if _cfg_node != null:
		anchor_x = clampf(float(_cfg_node.aeration_x_frac), -1.0, 1.0) * (TANK_HALF_W - 1.2)
	var intake_z: float = _filter_mount_z(anchor_x)
	var spout_z: float = intake_z + 0.32 + 3.5 * 0.32
	var flow: Dictionary = WorldAtmosphere.substrate_flow_from_jet(
		Vector3(anchor_x, SUBSTRATE_DEPTH + 0.2, intake_z),
		Vector3(anchor_x, WATER_HEIGHT - 0.05, spout_z), 0.5)
	return flow["dir"]


func _iwagumi_base_tilt(flow: Vector2) -> Vector3:
	var lean_x: float = flow.y * 0.26 + 0.08
	var lean_z: float = -flow.x * 0.20
	return _stone_strata + Vector3(lean_x, 0.0, lean_z)


func _iwagumi_scaled_size(oya_size: Vector3, ratio: float) -> Vector3:
	var out: Vector3 = oya_size * ratio
	out.y *= lerpf(0.86, 0.94, ratio)
	return out


func _iwagumi_scatter_suteishi(layout_rng: RandomNumberGenerator,
		center: Vector3, oya_unit: float, lateral: Vector3, upstream: Vector3,
		pebbles_mult: float, add_hardscape_cube: Callable,
		stone_mat: Material, stone_dark: Material) -> void:
	var offsets: Array[Vector3] = [
		center + lateral * oya_unit * 0.62 + Vector3(0.0, -0.08, 0.0),
		center + upstream * oya_unit * 0.55 + lateral * oya_unit * 0.22 + Vector3(0.0, -0.08, 0.0),
		center - lateral * oya_unit * 0.38 + Vector3(0.0, -0.08, 0.0),
	]
	var sizes: Array[float] = [0.45, 0.38, 0.42]
	var pebble_n: int = clampi(int(round(offsets.size() * pebbles_mult)), 0, offsets.size())
	for i in pebble_n:
		var sz: float = sizes[i] * layout_rng.randf_range(0.92, 1.06)
		var mi: MeshInstance3D = add_hardscape_cube.call(
			offsets[i], Vector3(sz, sz, sz),
			stone_dark if (i & 1) == 0 else stone_mat)
		if mi != null:
			mi.rotation = Vector3(
				layout_rng.randf_range(-0.3, 0.3), layout_rng.randf() * TAU,
				layout_rng.randf_range(-0.3, 0.3))


func _iwagumi_place_group(layout_rng: RandomNumberGenerator, flow: Vector2,
		base_tilt: Vector3, side_sign: float, oya_unit: float, group_scale: float,
		salt_base: int, form_detail: int, add_rock_voxel: Callable,
		add_hardscape_cube: Callable, stone_mat: Material, stone_dark: Material,
		pebbles_mult: float, include_oya: bool = true) -> void:
	const FUKU_RATIO: float = 0.692
	const SOEI_RATIO: float = 0.523
	var third_x: float = (TANK_HALF_W / 3.0) * side_sign
	var third_z: float = (TANK_HALF_D / 3.0) * layout_rng.randf_range(-0.42, 0.62)
	var anchor := Vector3(
		third_x * layout_rng.randf_range(0.90, 1.10),
		SUBSTRATE_DEPTH,
		third_z * layout_rng.randf_range(0.88, 1.08))
	var oya_size: Vector3 = _iwagumi_scaled_size(
		Vector3(oya_unit * 1.05, oya_unit * 0.62, oya_unit * 1.05), group_scale)
	var flow_xz := Vector3(flow.x, 0.0, flow.y)
	var flow_len: float = flow_xz.length()
	if flow_len < 0.01:
		flow_xz = Vector3(0.0, 0.0, 1.0)
	else:
		flow_xz /= flow_len
	var upstream: Vector3 = -flow_xz
	var lateral: Vector3 = Vector3(-flow_xz.z, 0.0, flow_xz.x) * side_sign
	if include_oya:
		_place_hardscape_stone(anchor, oya_size, base_tilt,
			_hardscape_stone_seed(salt_base | 0x0A41), form_detail, add_rock_voxel)
	var fuku_center: Vector3 = anchor + upstream * oya_unit * 0.40 + lateral * oya_unit * 0.34
	if not include_oya:
		fuku_center = anchor
	var soei_center: Vector3 = anchor + upstream * oya_unit * 0.18 - lateral * oya_unit * 0.44
	_place_hardscape_stone(fuku_center, _iwagumi_scaled_size(oya_size, FUKU_RATIO),
		base_tilt * 0.90, _hardscape_stone_seed(salt_base | 0xF0C0), form_detail, add_rock_voxel)
	_place_hardscape_stone(soei_center, _iwagumi_scaled_size(oya_size, SOEI_RATIO),
		base_tilt * 0.76, _hardscape_stone_seed(salt_base | 0x5015), form_detail, add_rock_voxel)
	_iwagumi_scatter_suteishi(layout_rng, anchor, oya_unit * group_scale,
		lateral, upstream, pebbles_mult, add_hardscape_cube, stone_mat, stone_dark)


func _build_iwagumi_clusters(add_rock_voxel: Callable,
		add_hardscape_cube: Callable,
		stone_mat: Material, stone_dark: Material, pebbles_mult: float,
		form_detail: int = 2) -> void:
	# VISUAL_TRUTH_500 #185 — seed-deterministic sanmonji-style placement.
	var layout_rng := RandomNumberGenerator.new()
	layout_rng.seed = _hardscape_stone_seed(0x1A6F) & 0xFFFFFFFF
	var flow: Vector2 = _iwagumi_flow_direction()
	var base_tilt: Vector3 = _iwagumi_base_tilt(flow)
	var oya_unit: float = clampf(minf(TANK_HALF_W, TANK_HALF_D) * 0.24, 1.0, 1.5)
	var primary_sign: float = 1.0 if layout_rng.randf() > 0.45 else -1.0
	_iwagumi_place_group(layout_rng, flow, base_tilt, primary_sign, oya_unit, 1.0,
		0x0000, form_detail, add_rock_voxel, add_hardscape_cube,
		stone_mat, stone_dark, pebbles_mult)
	var balance_sign: float = -primary_sign
	_iwagumi_place_group(layout_rng, flow, base_tilt * 0.92, balance_sign,
		oya_unit * 0.88, 0.88, 0x1E00, form_detail, add_rock_voxel,
		add_hardscape_cube, stone_mat, stone_dark, pebbles_mult * 0.75, false)


func _build_water_volume() -> void:
	match TANK_SHAPE:
		"cylinder":
			_build_cylinder_water()
			return
		"sphere":
			_build_sphere_water()
			return
	# Water volume as a polygon prism extruded from the tank footprint. The
	# old version was a fixed BoxMesh which poked through hex/triangle glass
	# walls and visibly broke the illusion of a non-rectangular tank.
	#
	# The mesh is generated from _tank_footprint_corners(): we shrink the
	# polygon by INSET so the water sits snugly inside the glass, then build
	# a closed prism (top cap + bottom cap + side quads) with outward normals.
	const INSET: float = 0.1
	var corners: Array[Vector3] = _tank_footprint_corners()
	var n: int = corners.size()
	if n < 3:
		return
	# Compute polygon centroid; we'll use it to shrink each corner inward.
	var cen: Vector3 = Vector3.ZERO
	for c in corners:
		cen += c
	cen /= float(n)
	var inset_corners: Array[Vector3] = []
	for c in corners:
		var dir: Vector3 = c - cen
		var d: float = dir.length()
		if d > INSET * 1.05:
			dir = dir.normalized() * (d - INSET)
		inset_corners.append(cen + dir)

	var y_bot: float = SUBSTRATE_DEPTH
	var y_top: float = WATER_HEIGHT
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Top cap (triangle fan from centroid, normal +Y so it's visible from
	# above the tank). UV.x is the fan's radial coordinate - 0 at the
	# centroid, 1 on the glass - which water.gdshader uses to gather surface
	# film and trapped bubbles along the walls for any footprint shape.
	for i in n:
		var a: Vector3 = inset_corners[i]
		var b: Vector3 = inset_corners[(i + 1) % n]
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(Vector3(cen.x, y_top, cen.z))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2.RIGHT)
		st.add_vertex(Vector3(a.x, y_top, a.z))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2.RIGHT)
		st.add_vertex(Vector3(b.x, y_top, b.z))
	st.set_uv(Vector2.ZERO)

	# Bottom cap (triangle fan, normal -Y - faces down so it's hidden inside
	# the substrate but still part of the closed volume).
	for i in n:
		var a: Vector3 = inset_corners[i]
		var b: Vector3 = inset_corners[(i + 1) % n]
		st.set_normal(Vector3.DOWN)
		st.add_vertex(Vector3(cen.x, y_bot, cen.z))
		st.set_normal(Vector3.DOWN)
		st.add_vertex(Vector3(b.x, y_bot, b.z))
		st.set_normal(Vector3.DOWN)
		st.add_vertex(Vector3(a.x, y_bot, a.z))

	# Side walls: one quad per edge, outward normal (away from centroid).
	for i in n:
		var a: Vector3 = inset_corners[i]
		var b: Vector3 = inset_corners[(i + 1) % n]
		# Outward normal: vector from centroid to edge midpoint, projected
		# onto the XZ plane. Always points outward regardless of corner
		# winding order so this code is robust across tank shapes.
		var mid: Vector3 = (a + b) * 0.5
		var out_n: Vector3 = Vector3(mid.x - cen.x, 0, mid.z - cen.z).normalized()
		# Two triangles per quad. Wind CCW when viewed from outside.
		st.set_normal(out_n)
		st.add_vertex(Vector3(a.x, y_bot, a.z))
		st.set_normal(out_n)
		st.add_vertex(Vector3(b.x, y_bot, b.z))
		st.set_normal(out_n)
		st.add_vertex(Vector3(b.x, y_top, b.z))
		st.set_normal(out_n)
		st.add_vertex(Vector3(a.x, y_bot, a.z))
		st.set_normal(out_n)
		st.add_vertex(Vector3(b.x, y_top, b.z))
		st.set_normal(out_n)
		st.add_vertex(Vector3(a.x, y_top, a.z))

	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = st.commit()
	_water_material_ref = _water_mat()
	water.material_override = _water_material_ref
	_water_mesh = water
	add_child(water)


func _build_cylinder_water() -> void:
	var rad: float = _footprint().effective_radius(0.12)
	var depth: float = maxf(0.2, WATER_HEIGHT - SUBSTRATE_DEPTH)
	var cyl := CylinderMesh.new()
	cyl.top_radius = rad
	cyl.bottom_radius = rad
	cyl.height = depth
	cyl.radial_segments = 32
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = cyl
	_water_material_ref = _water_mat()
	# CylinderMesh UVs are an atlas, not a radial coordinate (see the prism).
	_water_material_ref.set_shader_parameter("edge_radius", rad)
	water.material_override = _water_material_ref
	_water_mesh = water
	add_child(water)
	water.position = Vector3(0.0, SUBSTRATE_DEPTH + depth * 0.5, 0.0)


func _build_sphere_water() -> void:
	var bowl: Dictionary = _sphere_bowl_params()
	var mesh: ArrayMesh = _build_sphere_bowl_mesh(
		bowl, bowl["y_water"], 0.14, 32, 22, true, false)
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = mesh
	_water_material_ref = _water_mat()
	_water_material_ref.set_shader_parameter("edge_radius",
		_bowl_ring_radius(float(bowl["R"]), float(bowl["cy"]), WATER_HEIGHT))
	water.material_override = _water_material_ref
	_water_mesh = water
	add_child(water)


func _tick_standby_pins(room_lit: float) -> void:
	var night: bool = room_lit < 0.35
	var pulse: float = 0.68 + sin(_room_time_passed * 2.4) * 0.14
	_sync_standby_pin(_filter_standby_led, Color(0.22, 0.82, 0.42), night, pulse)
	_sync_standby_pin(_strip_standby_led, Color(1.0, 0.62, 0.14), night, pulse)
	_sync_standby_pin(_room_wall_strip_led, Color(1.0, 0.62, 0.14), night, pulse)


func _sync_standby_pin(led: MeshInstance3D, glow: Color, night: bool, pulse: float) -> void:
	if led == null or not is_instance_valid(led):
		return
	led.visible = night
	if not night or not (led.material_override is ShaderMaterial):
		return
	var mat: ShaderMaterial = led.material_override as ShaderMaterial
	mat.set_shader_parameter("albedo", Color(glow.r * pulse, glow.g * pulse, glow.b * pulse))


func _resolve_backdrop_mode() -> String:
	var pick: String = "auto"
	if _cfg_node != null:
		pick = String(_cfg_node.get("tank_background"))
	if pick != "" and pick != "auto":
		return pick
	var scenario: String = ""
	if _cfg_node != null:
		scenario = String(_cfg_node.get("tank_preset")).to_lower()
	if scenario.contains("iwagumi"):
		return "frosted"
	if scenario.contains("blackwater") or scenario.contains("tea"):
		return "black"
	if scenario.contains("reef") or scenario.contains("salt") or scenario.contains("marine"):
		return "blue"
	return "clear"


func _build_tank_backdrop() -> void:
	_backdrop_mode = _resolve_backdrop_mode()
	var sheet: Dictionary = TankConfig.backdrop_material_params(_backdrop_mode)
	if sheet.get("skip", true):
		return
	# VISUAL_TRUTH_500 #356 — sheet sits a hair behind the rear glass for parallax.
	var sheet_z: float = -TANK_HALF_D - 0.16
	var sheet_w: float = TANK_HALF_W * 2.05
	var sheet_h: float = TANK_HEIGHT * 0.98
	var sheet_d: float = 0.05
	var backdrop_root := Node3D.new()
	backdrop_root.name = "TankBackdropRoot"
	add_child(backdrop_root)
	var panel := MeshInstance3D.new()
	panel.name = "TankBackdrop"
	panel.mesh = VoxelMat.get_box(Vector3(sheet_w, sheet_h, sheet_d))
	var col: Color = sheet.get("base_color", Color8(12, 12, 14))
	if bool(sheet.get("emissive", false)):
		var emit_col: Color = col
		var emit_scale: float = float(sheet.get("emissive_scale", 1.0))
		if absf(emit_scale - 1.0) > 0.001:
			emit_col = Color(col.r * emit_scale, col.g * emit_scale, col.b * emit_scale, col.a)
		panel.material_override = VoxelMat.make_emissive(emit_col)
	else:
		panel.material_override = VoxelMat.make(col).duplicate()
		var mat: ShaderMaterial = panel.material_override as ShaderMaterial
		if _backdrop_mode == "gradient":
			mat.set_shader_parameter("backdrop_height", TANK_HEIGHT)
		if sheet.has("room_haze_strength"):
			mat.set_shader_parameter("room_haze_strength", float(sheet["room_haze_strength"]))
		if sheet.has("grain_variation"):
			mat.set_shader_parameter("grain_variation", float(sheet["grain_variation"]))
		if sheet.has("palette_value"):
			mat.set_shader_parameter("palette_value", float(sheet["palette_value"]))
	panel.position = Vector3(0.0, TANK_HEIGHT * 0.48, sheet_z)
	backdrop_root.add_child(panel)
	_tank_backdrop = panel
	var edge_mat: ShaderMaterial = VoxelMat.make(col.darkened(0.08))
	var curl_step: float = 0.14
	for side_x in [-1.0, 1.0]:
		for step_i in 4:
			var curl := MeshInstance3D.new()
			curl.name = "TankBackdropCurl"
			var t: float = float(step_i) / 3.0
			curl.mesh = VoxelMat.get_box(Vector3(0.07, sheet_h * (0.18 - t * 0.04), sheet_d * (1.0 + t * 0.55)))
			curl.material_override = edge_mat
			curl.position = Vector3(
				side_x * (sheet_w * 0.5 + 0.03 + t * curl_step),
				panel.position.y,
				sheet_z - t * 0.05)
			curl.rotation.z = side_x * lerpf(0.12, 0.42, t)
			backdrop_root.add_child(curl)
	var top_curl := MeshInstance3D.new()
	top_curl.name = "TankBackdropCurl"
	top_curl.mesh = VoxelMat.get_box(Vector3(sheet_w * 0.92, 0.08, sheet_d * 1.35))
	top_curl.material_override = edge_mat
	top_curl.position = Vector3(0.0, panel.position.y + sheet_h * 0.5 - 0.02, sheet_z - 0.03)
	top_curl.rotation.x = -0.28
	backdrop_root.add_child(top_curl)
	var clip_mat := VoxelMat.make(Color8(42, 44, 48))
	for cx in [-1.0, 1.0]:
		var clip := MeshInstance3D.new()
		clip.name = "TankBackdropClip"
		clip.mesh = VoxelMat.get_box(Vector3(0.1, 0.14, 0.12))
		clip.material_override = clip_mat
		clip.position = Vector3(
			cx * (sheet_w * 0.46),
			panel.position.y + sheet_h * 0.5 + 0.02,
			sheet_z + sheet_d * 0.55)
		backdrop_root.add_child(clip)
		var clip_arm := MeshInstance3D.new()
		clip_arm.name = "TankBackdropClipArm"
		clip_arm.mesh = VoxelMat.get_box(Vector3(0.05, 0.05, 0.1))
		clip_arm.material_override = clip_mat
		clip_arm.position = clip.position + Vector3(0.0, -0.06, 0.06)
		backdrop_root.add_child(clip_arm)
	if bool(sheet.get("hill", false)):
		var hill := MeshInstance3D.new()
		hill.mesh = VoxelMat.get_box(Vector3(TANK_HALF_W * 1.4, TANK_HEIGHT * 0.28, 0.04))
		hill.material_override = VoxelMat.make(Color(0.28, 0.42, 0.32))
		hill.position = Vector3(0.4, TANK_HEIGHT * 0.22, -TANK_HALF_D - 0.08)
		add_child(hill)
	if _vessel_style() != 6.0:
		var ripple := MeshInstance3D.new()
		ripple.name = "CeilingRipple"
		ripple.mesh = VoxelMat.get_box(Vector3(TANK_HALF_W * 1.4, 0.02, TANK_HALF_D * 1.2))
		var ripple_mat := StandardMaterial3D.new()
		ripple_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ripple_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ripple_mat.albedo_color = Color(0.65, 0.78, 0.95, 0.16)
		ripple.material_override = ripple_mat
		ripple.position = Vector3(0.0, TANK_HEIGHT + 0.35, 0.0)
		ripple.visible = false
		add_child(ripple)
		_ceiling_ripple = ripple


func _build_glass() -> void:
	var c := Node3D.new()
	c.name = "Glass"
	add_child(c)
	var glass := _glass_mat()
	match TANK_SHAPE:
		"cylinder":
			_build_cylinder_glass(c, glass)
			return
		"sphere":
			_build_sphere_glass(c, glass)
			return
	# Build a polygon of glass walls around the tank's footprint. The
	# footprint is approximated as N corner points; each adjacent pair is
	# connected by a thin wall mesh.
	var corners: Array[Vector3] = _tank_footprint_corners()
	for i in corners.size():
		var p1: Vector3 = corners[i]
		var p2: Vector3 = corners[(i + 1) % corners.size()]
		_add_wall_between(c, p1, p2, TANK_HEIGHT, glass)
	_add_glass_silicone_seams(c, corners)
	_add_black_base_trim(c, corners)
	_add_open_top_rim(c, corners)
	if TANK_SHAPE == "box" or TANK_SHAPE == "cube":
		if _vessel_style() == 6.0 or TANK_HALF_W >= 6.0:
			_add_braced_rim(c, corners)
	if _scenario_show_thermometer_prop():
		_build_thermometer_prop(c)
	if _hardscape_age_days() >= 14.0:
		_build_algae_magnet_prop(c)
	_build_feeding_ring_prop(c)
	_add_glass_lid(c, corners)


func _add_open_top_rim(parent: Node3D, corners: Array[Vector3]) -> void:
	# REAL_TANK_FIDELITY #159 — open-top rim lip (Tanks A/C have no lid;
	# VISUAL_TRUTH_500 #105 rimless polish / #108 trim kit profiles.
	if corners.size() < 3:
		return
	var profile := _vessel_trim_profile()
	const RIM_H: float = 0.11
	const RIM_D: float = 0.14
	var rimless: bool = profile == "rimless"
	var kit: Dictionary = _vessel_trim_kit_colors(profile)
	for i in corners.size():
		var p1: Vector3 = corners[i]
		var p2: Vector3 = corners[(i + 1) % corners.size()]
		var length: float = p1.distance_to(p2)
		if length < 0.05:
			continue
		var mid: Vector3 = (p1 + p2) * 0.5
		var edge: Vector3 = p2 - p1
		edge.y = 0.0
		var outward: Vector3 = Vector3(edge.z, 0.0, -edge.x).normalized()
		if outward.dot(Vector3(mid.x, 0.0, mid.z)) < 0.0:
			outward = -outward
		mid += outward * 0.04
		var rot_y: float = -atan2(p2.z - p1.z, p2.x - p1.x)
		if not rimless:
			mid.y = TANK_HEIGHT + RIM_H * 0.35
			var lip := MeshInstance3D.new()
			lip.name = "OpenTopRim"
			lip.mesh = VoxelMat.get_box(Vector3(length * 1.01, RIM_H, RIM_D))
			lip.material_override = VoxelMat.make(kit["top_strip"])
			parent.add_child(lip)
			lip.position = mid
			lip.rotation.y = rot_y
		else:
			mid.y = TANK_HEIGHT
		var shine := MeshInstance3D.new()
		shine.name = "RimHighlight"
		if rimless:
			shine.mesh = VoxelMat.get_box(Vector3(length * 1.02, 0.028, RIM_D * 0.55))
			shine.material_override = VoxelMat.make(Color8(236, 244, 252))
			shine.position = mid + Vector3(0.0, 0.03, 0.0)
		else:
			shine.mesh = VoxelMat.get_box(Vector3(length * 1.01, 0.02, RIM_D * 0.72))
			shine.material_override = VoxelMat.make(kit["top_hi"])
			shine.position = mid + Vector3(0.0, RIM_H * 0.55, 0.0)
		parent.add_child(shine)
		shine.rotation.y = rot_y
		if rimless:
			var pane_top := MeshInstance3D.new()
			pane_top.name = "RimPaneTop"
			pane_top.mesh = VoxelMat.get_box(Vector3(length * 1.0, 0.018, 0.09))
			pane_top.material_override = VoxelMat.make(Color8(198, 214, 228))
			parent.add_child(pane_top)
			pane_top.position = mid + Vector3(0.0, -0.01, 0.0)
			pane_top.rotation.y = rot_y


func _add_glass_silicone_seams(parent: Node3D, corners: Array[Vector3]) -> void:
	if corners.size() < 3:
		return
	var seam_mat := VoxelMat.make_silicone(_vessel_silicone_style())
	const SEAM_W: float = 0.045
	const SEAM_D: float = 0.055
	var seam_h: float = TANK_HEIGHT * 0.97
	const HALF_VOX: float = 0.2
	var fillet: bool = _render_form_detail() >= 1
	for i in corners.size():
		var p: Vector3 = corners[i]
		if fillet:
			var inward := Vector3(-p.x, 0.0, -p.z)
			if inward.length_squared() < 0.0001:
				inward = Vector3(-1.0, 0.0, 0.0)
			else:
				inward = inward.normalized()
			var wobble: float = 0.9 + float(i % 3) * 0.05
			var base_w: float = SEAM_W * wobble
			var steps: Array[Vector3] = [
				Vector3(base_w * 0.78, seam_h, base_w * 0.78),
				Vector3(base_w * 0.96, seam_h, base_w * 0.96),
				Vector3(base_w * 1.14, seam_h, base_w * 1.14),
			]
			for s in range(3):
				var seam := MeshInstance3D.new()
				seam.name = "SiliconeSeam"
				seam.mesh = VoxelMat.get_box(steps[s])
				seam.material_override = seam_mat
				var run: float = HALF_VOX * (0.55 + float(s) * 0.65)
				seam.position = Vector3(p.x, seam_h * 0.5, p.z) + inward * run
				parent.add_child(seam)
			var foot := MeshInstance3D.new()
			foot.name = "SiliconeCorner"
			foot.mesh = VoxelMat.get_box(Vector3(base_w * 1.35, 0.22, base_w * 1.28))
			foot.material_override = seam_mat
			foot.position = Vector3(p.x, 0.11, p.z) + inward * HALF_VOX * 0.45
			parent.add_child(foot)
		else:
			var seam := MeshInstance3D.new()
			seam.name = "SiliconeSeam"
			var wobble_legacy: float = 0.82 + float(i % 3) * 0.12
			seam.mesh = VoxelMat.get_box(Vector3(SEAM_W * wobble_legacy, seam_h, SEAM_D * wobble_legacy))
			seam.material_override = seam_mat
			seam.position = Vector3(p.x, seam_h * 0.5, p.z)
			parent.add_child(seam)
			var foot := MeshInstance3D.new()
			foot.name = "SiliconeCorner"
			foot.mesh = VoxelMat.get_box(Vector3(SEAM_W * 1.6, 0.22, SEAM_D * 1.5))
			foot.material_override = seam_mat
			foot.position = Vector3(p.x, 0.11, p.z)
			parent.add_child(foot)
	# Base bead along the floor joint (#26).
	for i in corners.size():
		var p1: Vector3 = corners[i]
		var p2: Vector3 = corners[(i + 1) % corners.size()]
		var length: float = p1.distance_to(p2)
		if length < 0.05:
			continue
		var mid: Vector3 = (p1 + p2) * 0.5
		mid.y = 0.03
		var bead := MeshInstance3D.new()
		bead.name = "SiliconeBase"
		bead.mesh = VoxelMat.get_box(Vector3(length * 0.98, 0.05, 0.05))
		bead.material_override = seam_mat
		parent.add_child(bead)
		bead.global_position = mid
		bead.rotation.y = -atan2(p2.z - p1.z, p2.x - p1.x)


func _add_black_base_trim(parent: Node3D, corners: Array[Vector3]) -> void:
	# REAL_TANK_FIDELITY #27 — hard dark stripe under the substrate (#108 trim kit).
	if corners.size() < 3:
		return
	var profile := _vessel_trim_profile()
	if profile == "rimless":
		return
	var kit: Dictionary = _vessel_trim_kit_colors(profile)
	var trim_mat := VoxelMat.make(kit["base_strip"])
	const TRIM_H: float = 0.14
	for i in corners.size():
		var p1: Vector3 = corners[i]
		var p2: Vector3 = corners[(i + 1) % corners.size()]
		var length: float = p1.distance_to(p2)
		if length < 0.05:
			continue
		var mid: Vector3 = (p1 + p2) * 0.5
		mid.y = TRIM_H * 0.5
		var edge: Vector3 = p2 - p1
		edge.y = 0.0
		var outward: Vector3 = Vector3(edge.z, 0.0, -edge.x).normalized()
		if outward.dot(mid) < 0.0:
			outward = -outward
		mid += outward * 0.06
		var strip := MeshInstance3D.new()
		strip.name = "BaseTrim"
		strip.mesh = VoxelMat.get_box(Vector3(length * 1.02, TRIM_H, 0.12))
		strip.material_override = trim_mat
		parent.add_child(strip)
		strip.global_position = mid
		strip.rotation.y = -atan2(p2.z - p1.z, p2.x - p1.x)
		var lip_hi := MeshInstance3D.new()
		lip_hi.name = "BaseTrimHighlight"
		lip_hi.mesh = VoxelMat.get_box(Vector3(length * 1.02, 0.02, 0.12))
		lip_hi.material_override = VoxelMat.make(kit["base_hi"])
		parent.add_child(lip_hi)
		lip_hi.global_position = mid + Vector3(0.0, TRIM_H * 0.48, 0.0)
		lip_hi.rotation.y = strip.rotation.y


func _rectangular_vessel_footprint() -> bool:
	return TANK_SHAPE == "box" or TANK_SHAPE == "cube"


func _scenario_show_thermometer_prop() -> bool:
	if not _rectangular_vessel_footprint():
		return false
	if _cfg_node == null:
		return true
	var scen: Dictionary = _cfg_node.current_tank_preset()
	if bool(scen.get("no_glass_thermometer", false)):
		return false
	return true


func _add_brace_bar(parent: Node3D, bar_name: String, size: Vector3, pos: Vector3,
		mat: Material) -> void:
	var bar := MeshInstance3D.new()
	bar.name = bar_name
	bar.mesh = VoxelMat.get_box(size)
	bar.material_override = mat
	bar.position = pos
	parent.add_child(bar)


func _add_braced_rim(parent: Node3D, corners: Array[Vector3]) -> void:
	var brace := VoxelMat.make(Color8(12, 12, 14))
	if _vessel_style() == 6.0:
		for i in corners.size():
			var p1: Vector3 = corners[i]
			var p2: Vector3 = corners[(i + 1) % corners.size()]
			var length: float = p1.distance_to(p2)
			if length < 0.05:
				continue
			var mid: Vector3 = (p1 + p2) * 0.5
			mid.y = TANK_HEIGHT - 0.06
			var bar := MeshInstance3D.new()
			bar.name = "BracedRim"
			bar.mesh = VoxelMat.get_box(Vector3(length * 1.02, 0.16, 0.18))
			bar.material_override = brace
			parent.add_child(bar)
			bar.global_position = mid
			bar.rotation.y = -atan2(p2.z - p1.z, p2.x - p1.x)
	if not _rectangular_vessel_footprint() or TANK_HALF_W < 6.0:
		return
	# VISUAL_TRUTH_500 #106 — center cross-brace on wide rectangular lids (≥ 90 cm).
	var brace_y: float = TANK_HEIGHT - 0.06
	var span_w: float = TANK_HALF_W * 2.0 * 0.98
	var span_d: float = TANK_HALF_D * 2.0 * 0.98
	_add_brace_bar(parent, "TopCrossBraceX",
		Vector3(span_w, 0.14, 0.16), Vector3(0.0, brace_y, 0.0), brace)
	_add_brace_bar(parent, "TopCrossBraceZ",
		Vector3(0.16, 0.14, span_d), Vector3(0.0, brace_y, 0.0), brace)
	if TANK_HALF_W >= 7.5:
		var twin_x: float = TANK_HALF_W * 0.34
		for side in [-1.0, 1.0]:
			_add_brace_bar(parent, "TopTwinBrace",
				Vector3(0.16, 0.14, span_d * 0.94),
				Vector3(twin_x * side, brace_y, 0.0), brace)


func _build_thermometer_prop(parent: Node3D) -> void:
	# VISUAL_TRUTH_500 #119 — stick-on glass thermometer at the front-left corner.
	var glass_z: float = TANK_HALF_D - 0.07
	var x: float = -TANK_HALF_W + 0.42
	var base_y: float = SUBSTRATE_DEPTH + 0.55
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.albedo_color = Color(0.78, 0.88, 0.92, 0.42)
	var strip := MeshInstance3D.new()
	strip.name = "GlassThermometerProp"
	strip.mesh = VoxelMat.get_box(Vector3(0.05, 0.82, 0.04))
	strip.material_override = glass
	strip.position = Vector3(x, base_y + 0.38, glass_z)
	parent.add_child(strip)
	var bulb := MeshInstance3D.new()
	bulb.name = "ThermometerBulb"
	bulb.mesh = VoxelMat.get_box(Vector3(0.07, 0.07, 0.05))
	bulb.material_override = VoxelMat.make(Color8(200, 42, 36))
	bulb.position = Vector3(x, base_y + 0.02, glass_z)
	parent.add_child(bulb)
	var tick := MeshInstance3D.new()
	tick.name = "ThermometerScaleMark"
	tick.mesh = VoxelMat.get_box(Vector3(0.08, 0.012, 0.012))
	tick.material_override = VoxelMat.make(Color8(38, 42, 48))
	tick.position = Vector3(x + 0.05, base_y + 0.62, glass_z)
	parent.add_child(tick)


func _build_algae_magnet_prop(parent: Node3D) -> void:
	# VISUAL_TRUTH_500 #123 — magnetic cleaner parked on a front-pane edge (≥ 14 d).
	var glass_z: float = TANK_HALF_D - 0.06
	var x: float = clampf(TANK_HALF_W * 0.38, 0.8, TANK_HALF_W - 0.55)
	var y: float = clampf(WATER_HEIGHT * 0.58, SUBSTRATE_DEPTH + 0.45, WATER_HEIGHT - 0.35)
	var pad := MeshInstance3D.new()
	pad.name = "AlgaeMagnetPad"
	pad.mesh = VoxelMat.get_box(Vector3(0.34, 0.22, 0.06))
	pad.material_override = VoxelMat.make(Color8(24, 28, 30))
	pad.position = Vector3(x, y, glass_z - 0.04)
	parent.add_child(pad)
	var handle := MeshInstance3D.new()
	handle.name = "AlgaeMagnetHandle"
	handle.mesh = VoxelMat.get_box(Vector3(0.38, 0.16, 0.1))
	handle.material_override = VoxelMat.make(Color8(54, 108, 158))
	handle.position = Vector3(x, y, glass_z + 0.08)
	parent.add_child(handle)
	var grip := MeshInstance3D.new()
	grip.name = "AlgaeMagnetGrip"
	grip.mesh = VoxelMat.get_box(Vector3(0.22, 0.06, 0.06))
	grip.material_override = VoxelMat.make(Color8(18, 20, 24))
	grip.position = Vector3(x, y + 0.1, glass_z + 0.09)
	parent.add_child(grip)


func _build_feeding_ring_prop(parent: Node3D) -> void:
	# VISUAL_TRUTH_500 #124 — floating feed ring at the usual front feed zone.
	if TANK_SHAPE == "sphere" or TANK_SHAPE == "cylinder":
		return
	var ring_r: float = clampf(minf(TANK_HALF_W, TANK_HALF_D) * 0.11, 0.22, 0.42)
	var rz: float = clampf(TANK_HALF_D * 0.58, 0.35, TANK_HALF_D - 0.45)
	_feeding_ring_center = Vector3(0.0, WATER_HEIGHT - 0.028, rz)
	var ring_mat := VoxelMat.make(Color8(168, 176, 184))
	var tube: float = 0.045
	var side: float = ring_r * 2.0
	var ring_parts: Array = [
		[Vector3(side, tube, tube), Vector3(0.0, 0.0, -ring_r)],
		[Vector3(side, tube, tube), Vector3(0.0, 0.0, ring_r)],
		[Vector3(tube, tube, side), Vector3(-ring_r, 0.0, 0.0)],
		[Vector3(tube, tube, side), Vector3(ring_r, 0.0, 0.0)],
	]
	for part in ring_parts:
		var piece := MeshInstance3D.new()
		piece.name = "FeedingRing"
		piece.mesh = VoxelMat.get_box(part[0])
		piece.material_override = ring_mat
		piece.position = _feeding_ring_center + part[1]
		parent.add_child(piece)
	var float_hi := MeshInstance3D.new()
	float_hi.name = "FeedingRingFloat"
	float_hi.mesh = VoxelMat.get_box(Vector3(side, 0.02, tube))
	float_hi.material_override = VoxelMat.make(Color8(196, 204, 212))
	float_hi.position = _feeding_ring_center + Vector3(0.0, 0.03, 0.0)
	parent.add_child(float_hi)


func feeding_ring_center() -> Vector3:
	return _feeding_ring_center


func _hood_register_fixture_emit(mat: ShaderMaterial) -> ShaderMaterial:
	if mat != null:
		_hood_fixture_emit_mats.append(mat)
	return mat


func _hood_cavity_y() -> float:
	return TANK_HEIGHT + 0.20


func _hood_add_feed_hatch_frame(parent: Node, center: Vector3, width: float,
		depth: float, mat: Material) -> void:
	var band: float = 0.026
	_add_cube(parent, center + Vector3(0.0, 0.0, -depth * 0.5),
		Vector3(width, band, band), mat).name = "HoodFeedHatch"
	_add_cube(parent, center + Vector3(0.0, 0.0, depth * 0.5),
		Vector3(width, band, band), mat).name = "HoodFeedHatch"
	_add_cube(parent, center + Vector3(-width * 0.5, 0.0, 0.0),
		Vector3(band, band, depth), mat).name = "HoodFeedHatch"
	_add_cube(parent, center + Vector3(width * 0.5, 0.0, 0.0),
		Vector3(band, band, depth), mat).name = "HoodFeedHatch"


func _add_vessel_hood(parent: Node3D) -> void:
	# VISUAL_TRUTH_500 #107 — hinged hood shell with vents, hatch, fixture slot.
	_hood_fixture_emit_mats.clear()
	var hood_root := Node3D.new()
	hood_root.name = "TankHood"
	parent.add_child(hood_root)
	var shell := VoxelMat.make(Color8(22, 24, 28))
	var shell_hi := VoxelMat.make(Color8(38, 42, 48))
	var slot_dark := VoxelMat.make(Color8(10, 11, 14))
	var hatch_trim := VoxelMat.make(Color8(54, 58, 64))
	var span_x: float = TANK_HALF_W * 2.0 * 0.96
	var span_z: float = TANK_HALF_D * 2.0 * 0.96
	var rim_y: float = TANK_HEIGHT + 0.04
	var back_z: float = -TANK_HALF_D * 0.94
	var front_z: float = TANK_HALF_D * 0.82
	var hinge := MeshInstance3D.new()
	hinge.name = "HoodHinge"
	hinge.mesh = VoxelMat.get_box(Vector3(span_x * 0.98, 0.08, 0.12))
	hinge.material_override = shell_hi
	hinge.position = Vector3(0.0, rim_y + 0.14, back_z)
	hood_root.add_child(hinge)
	_add_cube(hood_root, Vector3(0.0, rim_y + 0.22, back_z + 0.06),
		Vector3(span_x * 0.97, 0.26, 0.10), shell).name = "HoodBack"
	_add_cube(hood_root, Vector3(0.0, rim_y + 0.34, back_z * 0.35),
		Vector3(span_x * 0.95, 0.08, span_z * 0.55), shell).name = "HoodDeck"
	_add_cube(hood_root, Vector3(0.0, rim_y + 0.26, front_z * 0.25),
		Vector3(span_x * 0.94, 0.06, span_z * 0.42), shell).name = "HoodDeckFront"
	for side in [-1.0, 1.0]:
		var cheek := MeshInstance3D.new()
		cheek.name = "HoodSide"
		cheek.mesh = VoxelMat.get_box(Vector3(0.10, 0.22, span_z * 0.88))
		cheek.material_override = shell
		cheek.position = Vector3(TANK_HALF_W * 0.93 * side, rim_y + 0.18, 0.0)
		hood_root.add_child(cheek)
	_add_cube(hood_root, Vector3(0.0, rim_y + 0.12, front_z),
		Vector3(span_x * 0.92, 0.18, 0.08), shell).name = "HoodFront"
	const VENT_N: int = 5
	for vi in VENT_N:
		var vtx: float = lerpf(-span_x * 0.38, span_x * 0.38, float(vi) / float(VENT_N - 1))
		_add_cube(hood_root, Vector3(vtx, rim_y + 0.35, back_z + 0.12),
			Vector3(0.06, 0.045, 0.14), slot_dark).name = "HoodVentSlot"
	var hatch_c := Vector3(0.0, rim_y + 0.33, front_z * 0.12)
	var hatch_w: float = span_x * 0.22
	var hatch_d: float = span_z * 0.14
	_hood_add_feed_hatch_frame(hood_root, hatch_c, hatch_w, hatch_d, hatch_trim)
	var recess_z: float = back_z * 0.2
	_add_cube(hood_root, Vector3(0.0, rim_y + 0.08, recess_z),
		Vector3(span_x * 0.72, 0.12, span_z * 0.38), slot_dark).name = "HoodFixtureRecess"
	var emit_panel := _hood_register_fixture_emit(
		VoxelMat.make_emissive(Color(1.48, 1.38, 1.12)))
	_add_cube(hood_root, Vector3(0.0, rim_y + 0.02, recess_z + span_z * 0.06),
		Vector3(span_x * 0.58, 0.04, span_z * 0.22), emit_panel).name = "HoodFixtureSlot"
	var emit_lip := _hood_register_fixture_emit(
		VoxelMat.make_emissive(Color(0.72, 0.66, 0.52)))
	_add_cube(hood_root, Vector3(0.0, rim_y + 0.01, front_z - 0.04),
		Vector3(span_x * 0.50, 0.025, 0.05), emit_lip).name = "HoodEmissionSlot"
	for i in 5:
		var bead := MeshInstance3D.new()
		bead.name = "HoodCondensation"
		bead.mesh = VoxelMat.get_box(Vector3(0.05, 0.03, 0.05))
		bead.material_override = VoxelMat.make(Color8(210, 224, 232))
		bead.position = Vector3(lerpf(-TANK_HALF_W * 0.5, TANK_HALF_W * 0.5, float(i) / 4.0),
			rim_y + 0.10, front_z - 0.02)
		hood_root.add_child(bead)


func _add_glass_lid(parent: Node3D, corners: Array[Vector3]) -> void:
	if _vessel_style() != 6.0 or corners.size() < 3:
		return
	_add_vessel_hood(parent)


func _tank_footprint_corners() -> Array[Vector3]:
	return _footprint().footprint_corners()


func _add_wall_between(parent: Node3D, p1: Vector3, p2: Vector3,
		height: float, mat: Material) -> void:
	var length: float = p1.distance_to(p2)
	if length < 0.01:
		return
	var mid: Vector3 = (p1 + p2) * 0.5
	mid.y = height * 0.5
	var edge: Vector3 = p2 - p1
	edge.y = 0.0
	var edge_len: float = edge.length()
	if edge_len < 0.01:
		return
	edge /= edge_len
	# Center the thin wall on the footprint edge with the inner face on the
	# boundary — a box centered on the edge put half the glass outside the
	# logical tank and read as rim gaps / stray outlines on hex faces.
	var outward: Vector3 = Vector3(edge.z, 0.0, -edge.x)
	if outward.dot(mid) < 0.0:
		outward = -outward
	const WALL_THICK: float = 0.1
	mid += outward * (WALL_THICK * 0.5)
	var wall := MeshInstance3D.new()
	wall.mesh = VoxelMat.get_box(Vector3(length, height, WALL_THICK))
	wall.material_override = mat
	parent.add_child(wall)
	wall.global_position = mid
	# Rotate so the wall's local +X axis lies along (p1 -> p2).
	wall.rotation.y = -atan2(p2.z - p1.z, p2.x - p1.x)


func _sphere_bowl_params() -> Dictionary:
	var fp := _footprint()
	var opening: float = fp.effective_radius(0.06)
	var dy_w: float = maxf(0.05, WATER_HEIGHT - SUBSTRATE_DEPTH)
	var R: float = sqrt(opening * opening + dy_w * dy_w)
	return {
		"R": R,
		"opening": opening,
		"cy": SUBSTRATE_DEPTH,
		"y_sub": SUBSTRATE_DEPTH,
		"y_water": WATER_HEIGHT,
	}


func _bowl_ring_radius(R: float, cy: float, y: float) -> float:
	var dy: float = maxf(0.0, y - cy)
	return sqrt(maxf(0.0, R * R - dy * dy))


func _render_form_detail() -> int:
	if _cfg_node != null:
		return clampi(int(_cfg_node.form_detail), 0, 2)
	return 2


func _glass_bowl_resolution() -> Vector2i:
	var segs: int = 32
	var rings: int = 24
	if _render_form_detail() >= 1:
		segs *= 2
		rings *= 2
	return Vector2i(segs, rings)


func _surface_tool_vertex(st: SurfaceTool, next_i: Array, pos: Vector3) -> int:
	var idx: int = int(next_i[0])
	st.add_vertex(pos)
	next_i[0] = idx + 1
	return idx


func _build_sphere_bowl_mesh(bowl: Dictionary, y_top: float, inset: float,
		segs: int, rings: int, cap_bottom: bool, add_rim: bool) -> ArrayMesh:
	var R: float = float(bowl["R"]) - inset
	var cy: float = float(bowl["cy"])
	var y_bot: float = float(bowl["y_sub"]) + inset * 0.5
	y_top = maxf(y_bot + 0.05, y_top - inset * 0.35)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var next_i: Array = [0]
	var ring_prev: PackedInt32Array = PackedInt32Array()
	for ri in rings + 1:
		var t: float = float(ri) / float(rings)
		var y: float = lerpf(y_bot, y_top, t)
		var rad: float = _bowl_ring_radius(R, cy, y)
		var row: PackedInt32Array = PackedInt32Array()
		row.resize(segs)
		for si in segs:
			var ang: float = (float(si) / float(segs)) * TAU
			var pos := Vector3(cos(ang) * rad, y, sin(ang) * rad)
			row[si] = _surface_tool_vertex(st, next_i, pos)
		if ri > 0:
			for si in segs:
				var si_n: int = (si + 1) % segs
				var i00: int = ring_prev[si]
				var i01: int = ring_prev[si_n]
				var i10: int = row[si]
				var i11: int = row[si_n]
				st.add_index(i00)
				st.add_index(i10)
				st.add_index(i11)
				st.add_index(i00)
				st.add_index(i11)
				st.add_index(i01)
		ring_prev = row
	st.generate_normals()

	if cap_bottom:
		var r_base: float = _bowl_ring_radius(R, cy, y_bot)
		var cen := Vector3(0.0, y_bot, 0.0)
		for si in segs:
			var ang_a: float = (float(si) / float(segs)) * TAU
			var ang_b: float = (float(si + 1) / float(segs)) * TAU
			var pa := Vector3(cos(ang_a) * r_base, y_bot, sin(ang_a) * r_base)
			var pb := Vector3(cos(ang_b) * r_base, y_bot, sin(ang_b) * r_base)
			st.set_normal(Vector3.DOWN)
			st.add_vertex(cen)
			st.set_normal(Vector3.DOWN)
			st.add_vertex(pb)
			st.set_normal(Vector3.DOWN)
			st.add_vertex(pa)

	if add_rim:
		var y_rim: float = float(bowl["y_water"])
		var r_outer: float = _bowl_ring_radius(R + inset * 0.6, cy, y_rim)
		var r_inner: float = maxf(0.05, r_outer - 0.14)
		for si in segs:
			var ang_a: float = (float(si) / float(segs)) * TAU
			var ang_b: float = (float(si + 1) / float(segs)) * TAU
			var pa_o := Vector3(cos(ang_a) * r_outer, y_rim, sin(ang_a) * r_outer)
			var pb_o := Vector3(cos(ang_b) * r_outer, y_rim, sin(ang_b) * r_outer)
			var pa_i := Vector3(cos(ang_a) * r_inner, y_rim, sin(ang_a) * r_inner)
			var pb_i := Vector3(cos(ang_b) * r_inner, y_rim, sin(ang_b) * r_inner)
			st.set_normal(Vector3.UP)
			st.add_vertex(pa_i)
			st.set_normal(Vector3.UP)
			st.add_vertex(pb_o)
			st.set_normal(Vector3.UP)
			st.add_vertex(pa_o)
			st.set_normal(Vector3.UP)
			st.add_vertex(pa_i)
			st.set_normal(Vector3.UP)
			st.add_vertex(pb_i)
			st.set_normal(Vector3.UP)
			st.add_vertex(pb_o)

	return st.commit()


func _build_cylinder_glass(parent: Node3D, mat: Material) -> void:
	var rad: float = _footprint().effective_radius(0.05)
	var segs: int = 32
	if _render_form_detail() >= 1:
		segs = 64
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var next_i: Array = [0]
	var ring_bot: PackedInt32Array = PackedInt32Array()
	var ring_top: PackedInt32Array = PackedInt32Array()
	ring_bot.resize(segs)
	ring_top.resize(segs)
	for si in segs:
		var ang: float = (float(si) / float(segs)) * TAU
		var c: float = cos(ang) * rad
		var s: float = sin(ang) * rad
		ring_bot[si] = _surface_tool_vertex(st, next_i, Vector3(c, 0.0, s))
		ring_top[si] = _surface_tool_vertex(st, next_i, Vector3(c, TANK_HEIGHT, s))
	for si in segs:
		var si_n: int = (si + 1) % segs
		var ib0: int = ring_bot[si]
		var ib1: int = ring_bot[si_n]
		var it0: int = ring_top[si]
		var it1: int = ring_top[si_n]
		st.add_index(ib0)
		st.add_index(it0)
		st.add_index(it1)
		st.add_index(ib0)
		st.add_index(it1)
		st.add_index(ib1)
	st.generate_normals()
	var wall := MeshInstance3D.new()
	wall.mesh = st.commit()
	wall.material_override = mat
	parent.add_child(wall)
	wall.position = Vector3(0.0, 0.0, 0.0)


func _build_sphere_glass(parent: Node3D, mat: Material) -> void:
	var bowl: Dictionary = _sphere_bowl_params()
	var y_lip: float = float(bowl["y_water"]) + 0.07
	var res: Vector2i = _glass_bowl_resolution()
	var mesh: ArrayMesh = _build_sphere_bowl_mesh(
		bowl, y_lip, 0.05, res.x, res.y, false, true)
	var wall := MeshInstance3D.new()
	wall.mesh = mesh
	wall.material_override = mat
	parent.add_child(wall)
	if _render_form_detail() >= 1:
		var R: float = float(bowl["R"])
		var cy: float = float(bowl["cy"])
		var lip_r: float = _bowl_ring_radius(R + 0.02, cy, y_lip)
		var lip_mesh: ArrayMesh = FormMesh.torus_ring(
			lip_r, 0.065, 48 if _render_form_detail() >= 2 else 36, 8)
		var rolled := MeshInstance3D.new()
		rolled.name = "BowlRolledLip"
		rolled.mesh = lip_mesh
		rolled.material_override = mat
		rolled.position = Vector3(0.0, y_lip, 0.0)
		parent.add_child(rolled)


# Remove every Snails container immediately. queue_free() leaves a stale empty
# node in the tree for a frame; get_node("Snails") then binds stats/predator
# AI to the dying container while a new populated one sits beside it (HUD 0,
# tank still full).
func _destroy_snails_container() -> void:
	if sim != null:
		sim.snails_root = null
	var doomed: Array[Node] = []
	for child in get_children():
		if child.name == "Snails":
			doomed.append(child)
	for node in doomed:
		remove_child(node)
		node.free()


func _find_snails_container() -> Node3D:
	var best: Node3D = null
	var best_n: int = -1
	for child in get_children():
		if child.name == "Snails" and is_instance_valid(child):
			var n: int = child.get_child_count()
			if n > best_n:
				best_n = n
				best = child as Node3D
	return best


func _build_snails(populate: bool = true) -> Node3D:
	_destroy_snails_container()
	var c := Node3D.new()
	c.name = "Snails"
	add_child(c)
	# Empty / guided tanks get an empty snail container (the player adds
	# snails via the creature creator during the walkthrough).
	if not populate:
		return c
	# Founders past the original few draw from their own generator, seeded
	# from the tank, so the size of the colony never shifts the plant and
	# hardscape placements that draw from _rng after it (REAL_TANK top-10 #9).
	_snail_rng = RandomNumberGenerator.new()
	_snail_rng.seed = (int(sim.tank_seed) if sim != null and sim.get("tank_seed") != null else 12345) ^ 0x5A11
	var shared_rng: RandomNumberGenerator = _rng
	# Saltwater branches into a marine snail mix (turbo / trochus on the
	# glass, plus nassarius scavengers on the substrate). Freshwater
	# keeps the original purple-leaning founder palette.
	var is_saltwater: bool = not not _active_substrate_profile.get("is_saltwater", false)
	var founder_palette: Array[Color]
	if is_saltwater:
		# Marine palette: pearl whites, sand creams, dark banding.
		founder_palette = [
			Color8(245, 235, 210),   # pearl cream
			Color8(220, 200, 165),   # sand
			Color8(60, 50, 45),      # near-black banding
			Color8(180, 155, 110),   # tan
			Color8(230, 220, 195),   # pale ivory
			Color8(95, 75, 60),      # dark sepia
		]
	else:
		founder_palette = [
			Color8(135, 44, 176),   # classic purple
			Color8(180, 70, 90),    # warm rose
			Color8(80, 100, 180),   # cool blue
			Color8(160, 130, 60),   # amber
			Color8(70, 140, 110),   # teal
			Color8(190, 160, 60),   # ochre
		]
	var morph: Dictionary = {}
	var mystery_n: int = 0
	var cfg_sn := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg_sn != null and not is_saltwater:
		var preset_sn: Dictionary = cfg_sn.current_tank_preset()
		morph = SNAIL_MORPHS.get(String(preset_sn.get("snail_morph", "")), {})
		mystery_n = clampi(int(preset_sn.get("mystery_snails", 0)), 0, 4)
		if not morph.is_empty():
			founder_palette.assign(morph["shells"])
	var positions_and_walls: Array = _snail_founder_layout(is_saltwater)
	for i in positions_and_walls.size():
		var pw = positions_and_walls[i]
		var pos: Vector3 = pw[0]
		var wall_n: Vector3 = pw[1]
		var shape: String = String(pw[2])
		var snail := Node3D.new()
		snail.set_script(load("res://scripts/snail.gd"))
		_rng = _snail_rng if i >= _snail_legacy_founders else shared_rng
		_configure_snail_node(snail, pos, wall_n, shape, founder_palette, i, morph)
		_rng = shared_rng
		c.add_child(snail)
		_build_snail_body(snail)
		if sim != null:
			sim.register_snail(snail)
	# Mystery snails: one or two big gold apple shells near the waterline,
	# the largest thing on the glass (reference photo 3).
	for m in mystery_n:
		var ang: float = TAU * (0.2 + 0.37 * float(m))
		var wn := Vector3(-cos(ang), 0.0, -sin(ang))
		var mpos: Vector3 = boundary_point_on_wall(WATER_HEIGHT - 0.9, wn)
		var ms := Node3D.new()
		ms.set_script(load("res://scripts/snail.gd"))
		_configure_snail_node(ms, mpos, wn, "apple", [MYSTERY_SNAIL["shell"]], 0, MYSTERY_SNAIL)
		ms.set("shell_size", _rng.randf_range(1.5, 1.8))
		ms.set("shell_pattern", 1)
		c.add_child(ms)
		_build_snail_body(ms)
		if sim != null:
			sim.register_snail(ms)
	return c


# Preset "snail_morph" colonies. Red ramshorn (Planorbella duryi, red morph):
# the shell is translucent so the red body shows through - a red shell on a
# red body, a few tones apart, not a red shell on dark flesh.
const SNAIL_MORPHS: Dictionary = {
	"red_ramshorn": {
		"shape": "ramshorn",
		"shells": [Color8(176, 44, 36), Color8(196, 66, 46), Color8(150, 36, 32),
			Color8(208, 88, 62), Color8(164, 52, 44)],
		"body": Color8(186, 58, 48),
	},
}
const MYSTERY_SNAIL: Dictionary = {
	"shape": "apple",
	"shell": Color8(222, 176, 72),
	"body": Color8(92, 84, 76),
}


const SnailShell = preload("res://scripts/snail_shell.gd")
const GlassClocheScript = preload("res://scripts/glass_cloche.gd")


func _build_snail_body(snail: Node3D) -> void:
	# Shell + foot geometry is built by the shared SnailShell module so the
	# live snail and the creature-creator preview render from one source of
	# truth. Eye-stalks are added here (snail.gd animates the named pivot).
	var shell_size: float = float(snail.get("shell_size"))
	var body_v: Variant = snail.get("body_color") if "body_color" in snail else null
	var body_color: Color = body_v if body_v is Color else C_SNAIL_BODY
	var body_mat := _fauna_mat(body_color)
	var shell_shape: String = String(snail.get("shell_shape") if "shell_shape" in snail else "turbo")
	var g: Dictionary = {
		"shell_color": snail.get("shell_color") if snail.get("shell_color") is Color else Color8(135, 44, 176),
		"shell_accent_color": snail.get("shell_accent_color") if "shell_accent_color" in snail else null,
		"body_color": body_color,
		"shell_size": shell_size,
		"shell_shape": shell_shape,
		"spire_height": float(snail.get("spire_height")) if "spire_height" in snail else 1.0,
		"whorl_count": int(snail.get("whorl_count")) if "whorl_count" in snail else 4,
		"aperture_flare": float(snail.get("aperture_flare")) if "aperture_flare" in snail else 0.0,
		"operculum": (snail.get("operculum") if "operculum" in snail else false),
		"shell_pattern": int(snail.get("shell_pattern")) if "shell_pattern" in snail else 0,
		"shell_pattern_scale": float(snail.get("shell_pattern_scale")),
		"shell_pattern_density": float(snail.get("shell_pattern_density")),
		"shell_spines": float(snail.get("shell_spines")) if "shell_spines" in snail else 0.0,
		"toxin_level": float(snail.get("toxin_level")) if "toxin_level" in snail else 0.0,
		"generation": int(snail.get("generation")) if "generation" in snail else 0,
		"form_detail": _render_form_detail(),
	}
	# REAL_TANK_FIDELITY #96 — pond / apple shells read translucent with the
	# body visible inside (Tank A close shots). Keep foot opaque.
	var translucent_shell: bool = shell_shape in ["turbo", "apple", "limpet"]
	# Shell voxels are collected so snail.gd can erode them (apex first) when
	# the water goes soft. Foot geometry is excluded — flesh does not dissolve.
	var shell_voxels: Array = []
	var add_box := func(par: Node3D, pos: Vector3, size: Vector3, col: Color) -> void:
		var is_foot: bool = absf(col.r - body_color.r) < 0.02 \
			and absf(col.g - body_color.g) < 0.02 and absf(col.b - body_color.b) < 0.02
		var made: Node = null
		if translucent_shell and not is_foot:
			var tc := Color(col.r, col.g, col.b, 0.58)
			made = _add_cube(par, pos, size, VoxelMat.make_translucent(tc))
		else:
			made = _add_cube(par, pos, size, _fauna_mat(col))
		if not is_foot and made is MeshInstance3D:
			shell_voxels.append(made)
	# Everything visible hangs off one "Body" pivot, in the model frame (head
	# on +X, shell up on +Y), so snail.gd can blend a surface change on the
	# visuals while the logical snail has already moved (CREATURE_MOTION #26).
	# The shell and the foot get their own pivots: the foot wave squashes the
	# foot alone and a clamp lowers the shell onto it, so the calcite never
	# deforms (#28).
	var body := Node3D.new()
	body.name = "Body"
	snail.add_child(body)
	var shell := Node3D.new()
	shell.name = "Shell"
	body.add_child(shell)
	var foot := Node3D.new()
	foot.name = "Foot"
	body.add_child(foot)
	SnailShell.build(shell, g, add_box, foot)
	if snail.has_method("register_shell_voxels"):
		snail.call("register_shell_voxels", shell_voxels)
	# REAL_TANK_FIDELITY #36 — foot pad pressed flat to the glass when
	# viewing through a pane (Tank A signature).
	var wn: Variant = snail.get("wall_normal") if "wall_normal" in snail else Vector3.UP
	var wall_n: Vector3 = wn if wn is Vector3 else Vector3.UP
	if absf(wall_n.y) < 0.45:
		var pad := MeshInstance3D.new()
		pad.name = "GlassFootPad"
		var pad_s: float = 0.32 * shell_size
		pad.mesh = VoxelMat.get_box(Vector3(pad_s * 1.35, 0.035 * shell_size, pad_s))
		var pad_col := Color(body_color.r, body_color.g, body_color.b, 0.72)
		pad.material_override = VoxelMat.make_translucent(pad_col)
		# At the sole, on the foot pivot, so it spreads with the foot wave.
		# Local -Y faces the glass; the old offset added the WORLD wall normal
		# to a local position, which slid the pad sideways instead.
		pad.position = Vector3(0, 0.01 * shell_size, 0)
		foot.add_child(pad)
	# Eye stalks - wrapped in a named pivot so snail.gd can animate them
	# (slow sway, periodic retraction). Keep size fixed for visibility.
	# Pivot sits at the stalk base so rotation tilts the eyes naturally.
	var eye_stalks := Node3D.new()
	eye_stalks.name = "EyeStalks"
	eye_stalks.position = Vector3(0.10, -0.06 * shell_size, 0)
	body.add_child(eye_stalks)
	var stalk_h: float = 0.16 * shell_size if shell_shape == "apple" else 0.10 * shell_size
	_add_cube(eye_stalks, Vector3(0.0, 0.05 * shell_size, 0.06),
		Vector3(0.03, stalk_h, 0.03), body_mat)
	_add_cube(eye_stalks, Vector3(0.0, 0.05 * shell_size, -0.06),
		Vector3(0.03, stalk_h, 0.03), body_mat)
	var tip_mat: Material = VoxelMat.make(Color8(18, 16, 14))
	_add_cube(eye_stalks, Vector3(0.02, 0.1 * shell_size, 0.06),
		Vector3(0.02, 0.02, 0.02), tip_mat)
	_add_cube(eye_stalks, Vector3(0.02, 0.1 * shell_size, -0.06),
		Vector3(0.02, 0.02, 0.02), tip_mat)
	# Every spawn path adds the snail to the tree BEFORE building it, so its
	# _ready() found no EyeStalks / Operculum and the stalks never animated.
	if snail.has_method("bind_body"):
		snail.call("bind_body")


# ---- Initial population ----

const RESPAWN_FISH_TOTAL: int = 6
const RESPAWN_SHRIMP_COUNT: int = 4


func _respawn_fish_species_keys(stocking: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	for species_name in stocking.keys():
		if species_name == "shrimp" or species_name == "snails":
			continue
		if int(stocking[species_name]) <= 0:
			continue
		var entry: Dictionary = TankConfig.SPECIES_LIBRARY.get(species_name, {})
		if entry.is_empty():
			continue
		keys.append(String(species_name))
	return keys


func _respawn_fish_counts(stocking: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	var species_keys: Array[String] = _respawn_fish_species_keys(stocking)
	if species_keys.is_empty():
		species_keys = ["glassdart"]
	var idx: int = 0
	for _i in RESPAWN_FISH_TOTAL:
		var sp: String = species_keys[idx % species_keys.size()]
		counts[sp] = int(counts.get(sp, 0)) + 1
		idx += 1
	return counts


func _respawn_extinct_fauna() -> void:
	# Called by SimDriver if the auto-respawn toggle is checked and every
	# fauna class has been gone for 5 seconds. Seeds a small starter mix —
	# not a full preset restock.
	var cfg = AppServices.tank_config()
	if cfg == null:
		return
	if sim != null and sim.has_method("fauna_completely_extinct") \
			and not sim.fauna_completely_extinct():
		return

	var stocking: Dictionary = {}
	if cfg.tank_preset == "custom":
		stocking = {
			"glassdart": 1,
			"mudsifter": 1,
			"betta": 1,
			"shrimp": 1,
		}
	else:
		var preset: Dictionary = cfg.current_tank_preset()
		stocking = resolve_stocking_fallbacks(preset)

	if stocking.is_empty():
		stocking = {"glassdart": 1, "mudsifter": 1, "shrimp": 1}

	var fish_counts: Dictionary = _respawn_fish_counts(stocking)
	var phenotype_mult: float = _initial_phenotype_spread()

	for species_name in fish_counts.keys():
		var count: int = int(fish_counts[species_name])
		if count <= 0:
			continue
		var entry: Dictionary = TankConfig.SPECIES_LIBRARY.get(species_name, {})
		if entry.is_empty():
			continue
		var template: Dictionary = entry.get("genome", {})
		for i in count:
			var g: Dictionary = template.duplicate(true)
			g["sex"] = i % 2
			g["max_age_s"] = float(g.get("max_age_s", 240.0)) + randf_range(-30, 30)
			_apply_initial_phenotype_spread(g, phenotype_mult)
			_apply_founding_cohort_spread(g, i, count)
			_spawn_fish_at(g, _sample_fish_spawn_pos(g))

	# Shrimp (arthropods): only when the preset includes them.
	var is_saltwater: bool = not not _active_substrate_profile.get("is_saltwater", false)
	if stocking.has("shrimp") and sim != null and sim.shrimp.is_empty():
		if is_saltwater:
			_spawn_marine_shrimp(false)
		else:
			for i in RESPAWN_SHRIMP_COUNT:
				var xz: Vector2 = _sample_clear_xz_in_band(
					-TANK_HALF_D * 0.85, TANK_HALF_D * 0.85, 0.6, 0.45, 36, 0.0, 0.44)
				var sp := clamp_xyz_in_tank(spawn_position_on_floor(xz.x, xz.y, 0.1), 0.3)
				var s := Shrimp.new()
				fauna_root.add_child(s)
				s.global_position = sp
				s.base_color = Color.from_hsv(randf(), randf_range(0.6, 0.9), randf_range(0.5, 0.9))
				s.max_speed = randf_range(0.4, 0.6)
				s.max_age_s = randf_range(120.0, 180.0) * Fish.LIFESPAN_SCALE
				s.age = randf_range(10.0, 40.0)
				s.maturity = Shrimp.MATURITY_ADULT
				sim.register_shrimp(s)

	sim.snails_root = _build_snails()
	_build_clams()
	_build_trumpet_snails()
	_build_bristle_worms()
	_build_sea_cucumbers()
	if sim.has_method("sync_species_discoveries"):
		sim.sync_species_discoveries()


# Spawn a small starting colony of Malaysian trumpet snails — burrowing
# substrate dwellers that emerge at night. Skipped on saltwater tanks
# (MTS are strictly freshwater).
func _build_trumpet_snails() -> void:
	if _active_substrate_profile.get("is_saltwater", false):
		return
	if sim == null or sim.snails_root == null:
		return
	var count: int = _rng.randi_range(4, 7)
	var cfg_ts := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg_ts != null:
		var boost_ts: Dictionary = TankFidelityRuntime.reference_snail_boost(
			String(cfg_ts.get("tank_preset")))
		if not boost_ts.is_empty():
			count = int(boost_ts.get("trumpet", count))
	for i in count:
		var xz: Vector2 = _sample_substrate_xz(0.45, 0.35)
		var pos: Vector3 = spawn_position_on_floor(xz.x, xz.y, 0.04)
		if not is_inside_tank_volume(pos.x, pos.y, pos.z, 0.25):
			continue
		var ts: Node3D = preload("res://scripts/trumpet_snail.gd").new()
		ts.set("striped", i % 3 == 0)
		ts.set("long_snout", i % 3 == 1)
		sim.snails_root.add_child(ts)
		ts.global_position = pos
		ts.sim = sim
		ts.substrate_top_y = SUBSTRATE_DEPTH
		ts.set("_age", _rng.randf_range(0.0, 120.0))


# Spawn pale secretive bristle worms — substrate detritivores that
# emerge mostly at night. Lower count than trumpet snails since they're
# meant to be a rare reveal.
func _build_bristle_worms() -> void:
	if _active_substrate_profile.get("is_saltwater", false):
		# Saltwater bristle worms ARE real (Eunice / Hermodice), but
		# we ship them as part of the saltwater cleanup crew separately.
		# For now, freshwater-only.
		return
	if wriggle_root == null or sim == null:
		return
	var count: int = _rng.randi_range(2, 4)
	for i in count:
		var xz: Vector2 = _sample_substrate_xz(0.45, 0.35)
		var pos: Vector3 = spawn_position_on_floor(xz.x, xz.y, 0.04)
		if not is_inside_tank_volume(pos.x, pos.y, pos.z, 0.25):
			continue
		var bw: Node3D = preload("res://scripts/bristle_worm.gd").new()
		wriggle_root.add_child(bw)
		bw.global_position = pos
		bw.sim = sim
		bw.substrate_top_y = SUBSTRATE_DEPTH
		bw._age = _rng.randf_range(0.0, 60.0)


# Spawn sea cucumbers — slow-moving saltwater floor-sifters. Skipped on
# freshwater tanks.
func _build_sea_cucumbers() -> void:
	if not _active_substrate_profile.get("is_saltwater", false):
		return
	if fauna_root == null or sim == null:
		return
	var count: int = _rng.randi_range(2, 3)
	for i in count:
		var xz: Vector2 = _sample_substrate_xz(0.45, 0.40)
		var pos: Vector3 = spawn_position_on_floor(xz.x, xz.y, 0.05)
		if not is_inside_tank_volume(pos.x, pos.y, pos.z, 0.30):
			continue
		var sc: Node3D = preload("res://scripts/sea_cucumber.gd").new()
		fauna_root.add_child(sc)
		sc.global_position = pos
		sc.sim = sim
		sc.substrate_top_y = SUBSTRATE_DEPTH
		sc._age = _rng.randf_range(0.0, 180.0)


# Spawn a small starting population of freshwater clams. Sessile filter
# feeders parked on the substrate; sim_driver.tick() drives their
# feeding cycle and lifecycle. Skipped on saltwater tanks (we'd want
# saltwater-specific clam art / behavior to do them justice).
func _build_clams() -> void:
	if clams_root == null or sim == null:
		return
	if _active_substrate_profile.get("is_saltwater", false):
		return
	var layout: Dictionary = _current_plant_layout()
	var island_mode: bool = str(layout.get("mode", "")) == "central_island"
	var count: int = _rng.randi_range(4, 7) if island_mode else _rng.randi_range(3, 6)
	var min_center: float = float(layout.get("clam_min_center_dist", 1.35))
	for i in count:
		var xz: Vector2
		if island_mode:
			xz = _pick_site_min_dist_from_center(min_center, 0.35, 0.50, 0.55)
		else:
			var band: Vector2 = _spawn_z_band("foreground")
			xz = _sample_clear_xz_in_band(
				band.x, band.y, 0.35, 0.55, 24, 0.3, 0.40)
		var pos: Vector3 = spawn_position_on_floor(xz.x, xz.y, 0.05)
		if not is_inside_tank_volume(pos.x, pos.y, pos.z, 0.25):
			continue
		var cl: Node = preload("res://scripts/clam.gd").new()
		clams_root.add_child(cl)
		cl.global_position = pos
		# Subtle per-clam variation so a cluster doesn't look like
		# stamped copies. Shell color ranges over tan / olive / chalk.
		var shell_hue: float = _rng.randf_range(0.06, 0.14)
		var sc: Color = Color.from_hsv(
			shell_hue,
			_rng.randf_range(0.18, 0.36),
			_rng.randf_range(0.55, 0.78))
		var bc: Color = Color.from_hsv(
			_rng.randf_range(0.95, 1.05) * 0.04 + 0.95,
			_rng.randf_range(0.22, 0.45),
			_rng.randf_range(0.74, 0.92))
		cl.set("mussel", i % 2 == 0)
		cl.init_genome({
			"shell_color": sc,
			"body_color": bc,
			"siphon_color": bc.darkened(0.18),
			"shell_size": _rng.randf_range(0.82, 1.18),
			"max_age_s": _rng.randf_range(200.0, 320.0),
			"filter_radius": _rng.randf_range(1.3, 1.9),
		})
		# Stagger ages so the starting clams don't all rest in unison.
		cl.age = _rng.randf_range(0.0, 30.0)
		if cl.age >= cl.BABY_DURATION_S:
			cl.maturity = cl.MATURITY_ADULT
			cl.scale = Vector3.ONE
		sim.register_clam(cl)


const _DEFAULT_PLANT_EXTRAS: Dictionary = {
	"spirals": 6,
	"branch_ferns": 8,
	"hydra": 8,
	"marimo": 3,
	"riccia": 4,
}


func _current_plant_layout() -> Dictionary:
	var preset: Dictionary = {}
	var cfg := AppServices.tank_config()
	if cfg != null:
		preset = cfg.current_tank_preset()
	var raw: Dictionary = preset.get("plant_layout", {})
	var layout: Dictionary = {
		"mode": str(raw.get("mode", "scatter")),
		"extras": {},
	}
	var raw_extras: Dictionary = raw.get("extras", {})
	for k in _DEFAULT_PLANT_EXTRAS:
		layout["extras"][k] = int(raw_extras.get(k, _DEFAULT_PLANT_EXTRAS[k]))
	for k in raw:
		if k != "extras":
			layout[k] = raw[k]
	return layout


func _plant_extra_count(layout: Dictionary, key: String) -> int:
	# Gentle calm-density trim on accent plants so the scape reads less busy.
	# Softer than the main-species scalar so themed layouts keep their character.
	const EXTRA_CALM: float = 0.75
	var raw: int = int(layout.get("extras", {}).get(key, _DEFAULT_PLANT_EXTRAS.get(key, 0)))
	return maxi(0, int(round(float(raw) * EXTRA_CALM)))


func _pick_site_min_dist_from_center(min_dist: float, margin: float = 0.4,
		clearance: float = 0.50, edge_bias: float = 0.55, tries: int = 40) -> Vector2:
	for _i in tries:
		var xz: Vector2 = _sample_substrate_xz(margin, edge_bias, 0.0)
		if xz.length() >= min_dist \
				and not _is_hardscape_occupied(xz.x, xz.y, clearance):
			return xz
	return _pick_site_on_substrate_ring(min_dist, min_dist + 1.8, margin, clearance, tries)


func _pick_site_on_substrate_ring(min_r: float, max_r: float, margin: float = 0.4,
		clearance: float = 0.50, tries: int = 40) -> Vector2:
	var fp := _footprint()
	var rad_cap: float = fp.radius_at_height(SUBSTRATE_DEPTH, margin) * 0.88
	var outer: float = minf(max_r, rad_cap)
	var inner: float = minf(min_r, outer * 0.85)
	for _i in tries:
		var ang: float = _rng.randf() * TAU
		var dist: float = lerpf(inner, outer, _rng.randf())
		var raw := Vector2(cos(ang) * dist, sin(ang) * dist)
		var xz: Vector2 = fp.clamp_inside(raw.x, raw.y, margin, SUBSTRATE_DEPTH)
		if xz.length() >= inner * 0.88 \
				and not _is_hardscape_occupied(xz.x, xz.y, clearance):
			return xz
	return fp.clamp_inside(
		cos(_rng.randf() * TAU) * outer * 0.75,
		sin(_rng.randf() * TAU) * outer * 0.75,
		margin, SUBSTRATE_DEPTH)


func _spawn_xz_at_fraction(fx: float, fz: float, jitter: float = 0.35,
		margin: float = 0.40) -> Vector2:
	var wx: float = fx * TANK_HALF_W * 0.7 + _rng.randf_range(-jitter, jitter)
	var wz: float = fz * TANK_HALF_D * 0.7 + _rng.randf_range(-jitter, jitter)
	return _footprint().clamp_inside(wx, wz, margin, SUBSTRATE_DEPTH)


func _spawn_epiphytes_on_hardscape(_specs: Array, moss_spec: Dictionary,
		fern_spec: Dictionary, moss_n: int, fern_n: int) -> void:
	var moss_hosts: Array[MeshInstance3D] = []
	for wood in _driftwood_voxels:
		if wood != null and is_instance_valid(wood):
			moss_hosts.append(wood)
	for rock in _rock_voxels:
		if rock != null and is_instance_valid(rock) and rock.global_position.y > SUBSTRATE_DEPTH + 0.15:
			moss_hosts.append(rock)
	for i in moss_n:
		if moss_hosts.is_empty():
			break
		var anchor: MeshInstance3D = moss_hosts[_rng.randi_range(0, moss_hosts.size() - 1)]
		if anchor == null or not is_instance_valid(anchor):
			continue
		var off := Vector3(
			_rng.randf_range(-0.15, 0.15),
			_rng.randf_range(0.20, 0.48),
			_rng.randf_range(-0.15, 0.15))
		var moss_pos: Vector3 = anchor.global_position + off
		if not is_inside_tank_volume(moss_pos.x, moss_pos.y, moss_pos.z, 0.2):
			continue
		_spawn_plant(moss_spec, moss_pos, _rng.randi_range(1, 2))
	var epiphyte_hosts: Array[MeshInstance3D] = []
	for v in _rock_voxels:
		if v != null and is_instance_valid(v) and v.global_position.y > SUBSTRATE_DEPTH + 0.1:
			epiphyte_hosts.append(v)
	for v in _driftwood_voxels:
		if v != null and is_instance_valid(v) and v.global_position.y > SUBSTRATE_DEPTH + 0.35:
			epiphyte_hosts.append(v)
	for i in fern_n:
		if epiphyte_hosts.is_empty():
			break
		var host: MeshInstance3D = epiphyte_hosts[_rng.randi_range(
			0, epiphyte_hosts.size() - 1)]
		if host == null or not is_instance_valid(host):
			continue
		var jf_off := Vector3(
			_rng.randf_range(-0.12, 0.12),
			_rng.randf_range(0.30, 0.55),
			_rng.randf_range(-0.12, 0.12))
		var jf_pos: Vector3 = host.global_position + jf_off
		if not is_inside_tank_volume(jf_pos.x, jf_pos.y, jf_pos.z, 0.2):
			continue
		_spawn_plant(fern_spec, jf_pos, _rng.randi_range(1, 2))


# Derived from the tank seed, NOT from _rng: drawing from the shared stream
# would shift every placement made after the first caller, and hardscape and
# plants ask at different points in the build.
func _focal_side() -> int:
	if _focal_side_cache == 0:
		var seed_src: int = 12345
		if sim != null and sim.get("tank_seed") != null:
			seed_src = int(sim.tank_seed)
		_focal_side_cache = 1 if ((seed_src ^ 0xF0CA1) & 1) == 0 else -1
	return _focal_side_cache


func _spawn_plants_for_layout(mode: String, specs: Array, palette: Dictionary,
		layout: Dictionary) -> void:
	var m_valli: float = float(palette.get("valli", 1.0))
	var m_crypt: float = float(palette.get("crypt", 1.0))
	var m_red: float = float(palette.get("red_stem", 1.0))
	var m_carpet: float = float(palette.get("carpet", 1.0))
	var m_moss: float = float(palette.get("moss", 1.0))
	var m_fern: float = float(palette.get("java_fern", 1.0))
	match mode:
		"central_island":
			var island_r: float = float(layout.get("island_radius", 1.35))
			var carpet_n: int = int(layout.get("island_carpet", 5))
			var moss_n: int = int(layout.get("island_moss", 2))
			for _i in carpet_n:
				var ang: float = _rng.randf() * TAU
				var dist: float = sqrt(_rng.randf()) * island_r
				var fit: Vector2 = clamp_plant_site(
					cos(ang) * dist, sin(ang) * dist, 0.30, 0.40)
				_spawn_plant(specs[2], spawn_position_on_floor(fit.x, fit.y),
					_rng.randi_range(2, 4))
			await get_tree().process_frame
			for _i in moss_n:
				var ang2: float = _rng.randf() * TAU
				var dist2: float = sqrt(_rng.randf()) * island_r * 0.85
				var mfit: Vector2 = clamp_plant_site(
					cos(ang2) * dist2, sin(ang2) * dist2, 0.22, 0.38)
				var island_moss_spec: Dictionary = specs[4].duplicate()
				island_moss_spec["is_epiphyte"] = false
				_spawn_plant(island_moss_spec, spawn_position_on_floor(mfit.x, mfit.y),
					_rng.randi_range(1, 2))
			await get_tree().process_frame
		"carpet_only":
			# ADA Iwagumi stone-garden meadow: lush velvety hairgrass drifts
			# sweeping over the left/right dunes while keeping open sand negative space.
			var fg_band: Vector2 = _spawn_z_band("foreground")
			var scatter_band: Vector2 = _spawn_z_band("scatter")
			var fg_carpet: int = maxi(0, int(round(24.0 * m_carpet)))
			for i in fg_carpet:
				var band_z: Vector2 = fg_band if (i % 3 != 0) else scatter_band
				var xz: Vector2 = _sample_clear_xz_in_band(
					band_z.x, band_z.y, 0.36, 0.48, 36, 0.26, 0.22)
				_spawn_stand(specs[2], xz, _rng.randi_range(2, 3), 0.42, 2, 4)
				if i == 8 or i == 16:
					await get_tree().process_frame
		"corner_refuge":
			var corners: Array = [
				Vector2(-0.82, -0.72), Vector2(0.82, 0.72),
			]
			for corner in corners:
				for _j in maxi(0, int(round(6.0 * m_crypt))):
					var xz: Vector2 = _spawn_xz_at_fraction(corner.x, corner.y, 0.55)
					_spawn_plant(specs[1], spawn_position_on_floor(xz.x, xz.y),
						_rng.randi_range(1, 3))
				for _j in maxi(0, int(round(7.0 * m_carpet))):
					var cxz: Vector2 = _spawn_xz_at_fraction(corner.x, corner.y, 0.65)
					_spawn_plant(specs[2], spawn_position_on_floor(cxz.x, cxz.y),
						_rng.randi_range(1, 2))
			await get_tree().process_frame
			var bg_band: Vector2 = _spawn_z_band("background")
			var refuge_count: int = maxi(3, int(round(5.0 * m_valli))) if m_valli > 0.05 else 0
			var refuge_x: float = float(_focal_side()) * 0.68
			for ri in refuge_count:
				var bxz: Vector2 = _spawn_xz_at_fraction(
					refuge_x + _rng.randf_range(-0.14, 0.14),
					_rng.randf_range(-0.78, -0.45), 0.35)
				if ri >= 3:
					bxz = _sample_clear_xz_in_band(
						bg_band.x, bg_band.y, 0.55, 0.70, 24, 0.40, 0.35)
				_spawn_plant(specs[0], spawn_position_on_floor(bxz.x, bxz.y),
					_rng.randi_range(3, 5))
			await get_tree().process_frame
			_spawn_epiphytes_on_hardscape(specs, specs[4], specs[5],
				maxi(0, int(round(6.0 * m_moss * _epiphyte_spawn_scalar()))),
				maxi(0, int(round(4.0 * m_fern * _epiphyte_spawn_scalar()))))
		"plateau_flank":
			for side in [-1.0, 1.0]:
				var fx: float = 0.55 * side
				for _j in maxi(0, int(round(5.0 * m_crypt))):
					var xz: Vector2 = _spawn_xz_at_fraction(fx, _rng.randf_range(-0.25, 0.25), 0.45)
					_spawn_plant(specs[1], spawn_position_on_floor(xz.x, xz.y),
						_rng.randi_range(2, 4))
				for _j in maxi(0, int(round(3.0 * m_red))):
					var rxz: Vector2 = _spawn_xz_at_fraction(fx, _rng.randf_range(-0.15, 0.15), 0.40)
					_spawn_plant(specs[3], spawn_position_on_floor(rxz.x, rxz.y),
						_rng.randi_range(2, 3))
			await get_tree().process_frame
			var trough_band: Vector2 = _spawn_z_band("mid")
			for _j in maxi(0, int(round(6.0 * m_carpet))):
				var cxz: Vector2 = _sample_clear_xz_in_band(
					trough_band.x, trough_band.y, 0.45, 0.55, 24, 0.28, 0.35)
				_spawn_plant(specs[2], spawn_position_on_floor(cxz.x, cxz.y),
					_rng.randi_range(1, 2))
			await get_tree().process_frame
			_spawn_epiphytes_on_hardscape(specs, specs[4], specs[5],
				maxi(0, int(round(4.0 * m_moss * _epiphyte_spawn_scalar()))),
				maxi(0, int(round(8.0 * m_fern * _epiphyte_spawn_scalar()))))
		"ridge_strip":
			var bg_band2: Vector2 = _spawn_z_band("background")
			var passage_clear: bool = SaveHelpers._flag(layout.get("passage_clear", false), false)
			var mass_side: float = float(_focal_side())
			var valli_rows: int = maxi(0, int(round(7.0 * m_valli)))
			for row_i in valli_rows:
				var bxz2: Vector2
				if passage_clear:
					# Deterministic mass-side wall (~4/5 of stems) so focal
					# offset does not jitter around the dense_jungle floor
					# between identical seeds' secondary RNG draws.
					var x_frac: float
					if (row_i % 5) == 4:
						x_frac = -mass_side * _rng.randf_range(0.55, 0.90)
					else:
						x_frac = mass_side * _rng.randf_range(0.32, 0.88)
					var z_frac: float = _rng.randf_range(-0.90, -0.48)
					bxz2 = _spawn_xz_at_fraction(x_frac, z_frac, 0.34)
				else:
					bxz2 = _sample_clear_xz_in_band(
						bg_band2.x, bg_band2.y, 0.55, 0.70, 36, 0.40, 0.40)
				# A row is a stand of blades, not one: one plant per row left
				# the "jungle" as a couple of clumps in open water.
				_spawn_stand(specs[0], bxz2, _rng.randi_range(3, 4), 0.5, 2, 4)
			# "valli_fill": extra clumps across the WHOLE floor, not just the
			# background band. A jungle tank is valli wall to wall, and on a
			# hex the background band is a thin sliver behind the back vertex,
			# so most row attempts are rejected by spacing.
			var fill_n: int = int(layout.get("valli_fill", 0))
			if fill_n > 0:
				var all_band: Vector2 = _spawn_z_band("scatter")
				for _f in fill_n:
					var vxz: Vector2 = _sample_clear_xz_in_band(
						all_band.x, all_band.y, 0.45, 0.60, 36, 0.34, 0.34)
					vxz.x = lerpf(vxz.x, mass_side * TANK_HALF_W * 0.45, 0.28)
					if passage_clear and absf(vxz.x) < TANK_HALF_W * 0.18 \
							and vxz.y > -TANK_HALF_D * 0.15:
						# Keep the front mid passage clear of fill clumps.
						continue
					_spawn_stand(specs[0], vxz, _rng.randi_range(2, 3), 0.55, 2, 4)
			await get_tree().process_frame
			var crypt_n: int = maxi(0, int(round(10.0 * m_crypt)))
			for crypt_i in crypt_n:
				var rxz2: Vector2
				if passage_clear:
					# Supporting midground masses on the focal flank, not a
					# centred bush clogging the swim lane.
					var c_side: float = mass_side if (crypt_i % 4) != 3 else -mass_side
					rxz2 = _spawn_xz_at_fraction(
						c_side * _rng.randf_range(0.18, 0.58),
						_rng.randf_range(-0.25, 0.30), 0.45)
				else:
					rxz2 = _spawn_xz_at_fraction(
						_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.20, 0.35), 0.50)
				_spawn_plant(specs[1], spawn_position_on_floor(rxz2.x, rxz2.y),
					_rng.randi_range(2, 4))
			await get_tree().process_frame
			var fg_band2: Vector2 = _spawn_z_band("foreground")
			for _j in maxi(0, int(round(14.0 * m_carpet))):
				var fxz: Vector2 = _sample_clear_xz_in_band(
					fg_band2.x, fg_band2.y, 0.40, 0.55, 36, 0.30, 0.45)
				_spawn_plant(specs[2], spawn_position_on_floor(fxz.x, fxz.y),
					_rng.randi_range(1, 3))
			await get_tree().process_frame
			_spawn_epiphytes_on_hardscape(specs, specs[4], specs[5],
				maxi(0, int(round(8.0 * m_moss * _epiphyte_spawn_scalar()))),
				maxi(0, int(round(8.0 * m_fern * _epiphyte_spawn_scalar()))))
		"dutch_rows":
			# Classic Dutch competition streets: dense alternating clusters of
			# vivid red stems (Rotala / Ludwigia) and lush feathery green fanwort,
			# terraced behind wavy emerald Cryptocoryne and a bright foreground lawn.
			var fanwort_spec: Dictionary = {
				"name": "fanwort", "max": [12, 19], "rate": 0.20, "sway": 0.22,
				"reaches_surface": true,
				"leaf_form": "feathery", "leaf_length": 4, "max_roots": 4,
				"ramp": [Color8(26, 74, 34), Color8(42, 108, 48), Color8(62, 138, 62),
						 Color8(88, 166, 78), Color8(118, 190, 96), Color8(148, 212, 116)],
			}
			var cols: int = 5
			var stems_per_street: int = maxi(4, int(round(6.0 * maxf(m_red, 0.7))))
			for col in cols:
				# Golden-ratio Dutch street spacing: lush feathery green curtain
				# behind, vivid ruby-copper focal streets slightly forward,
				# preserving an open front swim corridor and off-center focal mass.
				var street_t: float = float(col) / float(maxi(1, cols - 1))
				var fx2: float = lerpf(-TANK_HALF_W * 0.56, TANK_HALF_W * 0.84, street_t)
				var is_red_street: bool = (col % 2 == 1)
				var street_spec: Dictionary = specs[3] if is_red_street else fanwort_spec
				var z_min: float = -TANK_HALF_D * (0.50 if is_red_street else 0.78)
				var z_max: float = -TANK_HALF_D * (0.20 if is_red_street else 0.42)
				for _j in stems_per_street:
					var xj: float = fx2 + _rng.randf_range(-1.05, 1.05)
					var zj: float = _rng.randf_range(z_min, z_max)
					var fit_r: Vector2 = clamp_plant_site(xj, zj, 0.36, 0.38)
					_spawn_plant(street_spec, spawn_position_on_floor(fit_r.x, fit_r.y),
						_rng.randi_range(4, 7))
			await get_tree().process_frame
			var mid_band2: Vector2 = _spawn_z_band("mid")
			var rose_rosette_spec: Dictionary = {
				"name": "flamingo_crypt", "max": [7, 11], "rate": 0.16, "sway": 0.10,
				"leaf_form": "paddle", "leaf_length": 5, "max_roots": 5,
				"wavy_edges": true, "red_potential": 0.90,
				"ramp": [Color8(146, 26, 78), Color8(178, 36, 96), Color8(206, 48, 114),
						 Color8(228, 64, 130), Color8(242, 82, 146), Color8(252, 112, 168)],
			}
			for m_i in maxi(12, int(round(16.0 * maxf(m_crypt, 0.8)))):
				var mxz: Vector2 = _sample_clear_xz_in_band(
					mid_band2.x, mid_band2.y, 0.45, 0.78, 36, 0.45, 0.44)
				var mid_spec: Dictionary = rose_rosette_spec if (m_i % 3 == 0) else specs[1]
				_spawn_plant(mid_spec, spawn_position_on_floor(mxz.x, mxz.y),
					_rng.randi_range(3, 5))
			await get_tree().process_frame
			var fg_band3: Vector2 = _spawn_z_band("foreground")
			for _j in maxi(14, int(round(18.0 * maxf(m_carpet, 0.8)))):
				var fxz2: Vector2 = _sample_clear_xz_in_band(
					fg_band3.x, fg_band3.y, 0.40, 0.65, 36, 0.26, 0.38)
				_spawn_plant(specs[2], spawn_position_on_floor(fxz2.x, fxz2.y),
					_rng.randi_range(2, 4))
		"nano_planted":
			# Jewel-box ADA nano aquascape: asymmetric focal stem corner,
			# midground crypt rosettes, epiphyte-clad hardscape, and sweeping carpet.
			var mass_n: float = float(_focal_side())
			var nano_feathery: Dictionary = specs[3].duplicate()
			nano_feathery["leaf_form"] = "feathery"
			nano_feathery["whorled_leaves"] = true
			nano_feathery["red_potential"] = 0.0
			nano_feathery["reaches_surface"] = true
			nano_feathery["max"] = [20, 28]
			nano_feathery["ramp"] = [
				Color8(24, 68, 28), Color8(38, 96, 40), Color8(58, 128, 54),
				Color8(84, 158, 70), Color8(116, 186, 92), Color8(152, 212, 118),
			]
			for s_i in 9:
				var sf: float = lerpf(0.22, 0.90, float(s_i) / 8.0)
				var sxz: Vector2 = _spawn_xz_at_fraction(
					mass_n * sf,
					lerpf(-0.88, -0.22, fmod(float(s_i) * 0.618, 1.0)), 0.20)
				_spawn_plant(nano_feathery, spawn_position_on_floor(sxz.x, sxz.y),
					_rng.randi_range(16, 23))
			var nano_red: Dictionary = specs[3].duplicate()
			nano_red["reaches_surface"] = true
			nano_red["max"] = [16, 22]
			for r_i in 5:
				var rf: float = lerpf(0.22, 0.72, float(r_i) / 4.0)
				var rxz_n: Vector2 = _spawn_xz_at_fraction(
					mass_n * rf,
					lerpf(-0.74, -0.22, fmod(float(r_i) * 0.618 + 0.3, 1.0)), 0.25)
				_spawn_plant(nano_red, spawn_position_on_floor(rxz_n.x, rxz_n.y),
					_rng.randi_range(11, 17))
			await get_tree().process_frame
			var fg_band4: Vector2 = _spawn_z_band("foreground")
			for _j in maxi(0, int(round(18.0 * m_carpet))):
				var fxz3: Vector2 = _sample_clear_xz_in_band(
					fg_band4.x, fg_band4.y, 0.38, 0.52, 36, 0.28, 0.35)
				_spawn_plant(specs[2], spawn_position_on_floor(fxz3.x, fxz3.y),
					_rng.randi_range(2, 4))
			var mid_band4: Vector2 = _spawn_z_band("mid")
			for _j in maxi(0, int(round(10.0 * m_carpet))):
				var mcxz: Vector2 = _sample_clear_xz_in_band(
					mid_band4.x, mid_band4.y, 0.35, 0.48, 30, 0.28, 0.35)
				_spawn_plant(specs[2], spawn_position_on_floor(mcxz.x, mcxz.y),
					_rng.randi_range(2, 3))
			await get_tree().process_frame
			for _j in maxi(5, int(round(7.0 * maxf(m_crypt, 0.8)))):
				var mxz2: Vector2 = _spawn_xz_at_fraction(
					mass_n * _rng.randf_range(0.28, 0.75),
					_rng.randf_range(-0.30, 0.22), 0.38)
				_spawn_plant(specs[1], spawn_position_on_floor(mxz2.x, mxz2.y),
					_rng.randi_range(2, 4))
			await get_tree().process_frame
			_spawn_epiphytes_on_hardscape(specs, specs[4], specs[5],
				maxi(0, int(round(8.0 * m_moss * _epiphyte_spawn_scalar()))),
				maxi(0, int(round(4.0 * m_fern * _epiphyte_spawn_scalar()))))
		"wood_moss":
			var bg_band3: Vector2 = _spawn_z_band("background")
			for _row in maxi(0, int(round(5.0 * m_valli))):
				var bxz3: Vector2 = _sample_clear_xz_in_band(
					bg_band3.x, bg_band3.y, 0.55, 0.70, 36, 0.40, 0.42)
				_spawn_plant(specs[0], spawn_position_on_floor(bxz3.x, bxz3.y),
					_rng.randi_range(2, 4))
			await get_tree().process_frame
			# Lush asymmetric lower-left crypt + fern base framing the driftwood root.
			for _j in maxi(6, int(round(8.0 * maxf(m_crypt, 0.8)))):
				var wxz: Vector2 = _spawn_xz_at_fraction(-0.42, -0.15, 0.52)
				_spawn_plant(specs[1], spawn_position_on_floor(wxz.x, wxz.y),
					_rng.randi_range(2, 4))
			await get_tree().process_frame
			for _j in maxi(5, int(round(6.0 * maxf(m_carpet, 0.8)))):
				var cxz2: Vector2 = _spawn_xz_at_fraction(-0.18, 0.35, 0.65)
				_spawn_plant(specs[2], spawn_position_on_floor(cxz2.x, cxz2.y),
					_rng.randi_range(1, 3))
			await get_tree().process_frame
			_spawn_epiphytes_on_hardscape(specs, specs[4], specs[5],
				maxi(0, int(round(12.0 * m_moss * _epiphyte_spawn_scalar()))),
				maxi(0, int(round(8.0 * m_fern * _epiphyte_spawn_scalar()))))


func _spawn_freshwater_plant_extras(_specs: Array, layout: Dictionary, open_front: bool = false) -> void:
	# Keep tall accents behind the carpet in the beginner layout, including
	# colonies that expand well beyond the height of their starter cells.
	var front_limit := TANK_HALF_D * (0.10 if open_front else 1.0)
	var spiral_n: int = _plant_extra_count(layout, "spirals")
	var branch_n: int = _plant_extra_count(layout, "branch_ferns")
	var hydra_n: int = _plant_extra_count(layout, "hydra")
	var marimo_n: int = _plant_extra_count(layout, "marimo")
	var riccia_n: int = _plant_extra_count(layout, "riccia")
	var hydra_min_center: float = float(layout.get("hydra_min_center_dist", 0.0))
	var hydra_edge_bias: float = float(layout.get("hydra_edge_bias", -1.0))
	if hydra_edge_bias < 0.0:
		hydra_edge_bias = 0.55 if hydra_min_center > 0.0 else -1.0

	var spiral_ramps: Array = [
		[Color8(40, 70, 30), Color8(60, 100, 45), Color8(85, 130, 60),
		 Color8(110, 160, 78), Color8(140, 190, 100), Color8(180, 220, 140)],
		[Color8(70, 30, 30), Color8(100, 50, 50), Color8(140, 80, 75),
		 Color8(170, 110, 100), Color8(200, 140, 130), Color8(220, 175, 160)],
	]
	for i in spiral_n:
		var sp := SpiralPlant.new()
		plants_root.add_child(sp)
		var scatter_band: Vector2 = _spawn_z_band("scatter")
		var sp_xz: Vector2 = _sample_clear_xz_in_band(
			scatter_band.x, minf(scatter_band.y, front_limit), 0.55, 0.7, 36, 0.55, 0.50)
		sp_xz = clamp_plant_site(sp_xz.x, sp_xz.y, 0.55, 0.5)
		sp.global_position = spawn_position_on_floor(sp_xz.x, sp_xz.y)
		sp.ramp_override = spiral_ramps[i % spiral_ramps.size()]
		sp.water_surface_y = WATER_HEIGHT
		sp.generation = 0
		var wall_slack: float = lateral_room_at(sp_xz.x, sp_xz.y, 0.55)
		sp.max_horizontal_extent = clampf(wall_slack * 0.72, 0.03, 0.12)
		sp.tank_wall_margin = 0.55
		sp.init(_rng.randi_range(3, 5), {
			"max_height": _rng.randi_range(8, 14),
			"growth_rate": 0.16,
			"sway_amplitude": 0.0,
		})
		sim.register_plant(sp)
	if spiral_n > 0:
		await get_tree().process_frame

	var fern_ramp: Array = [
		Color8(20, 50, 28), Color8(34, 78, 42), Color8(52, 110, 60),
		Color8(76, 142, 82), Color8(108, 175, 110), Color8(150, 210, 145),
	]
	for i in branch_n:
		var bp := BranchPlant.new()
		plants_root.add_child(bp)
		var bp_xz: Vector2 = _sample_clear_xz_in_band(
			-TANK_HALF_D * 0.85, minf(TANK_HALF_D * 0.7, front_limit), 0.4, 0.6, 36, 0.40, 0.46)
		bp.global_position = spawn_position_on_floor(bp_xz.x, bp_xz.y)
		bp.ramp_override = fern_ramp
		bp.water_surface_y = WATER_HEIGHT
		bp.generation = 0
		bp.branch_chance = _rng.randf_range(0.3, 0.45)
		bp.branch_interval = _rng.randi_range(2, 4)
		bp.branch_angle_deg = _rng.randf_range(28.0, 45.0)
		bp.init(_rng.randi_range(2, 4), {
			"max_height": _rng.randi_range(8, 13),
			"growth_rate": 0.18,
			"sway_amplitude": 0.18,
		})
		sim.register_plant(bp)
	if branch_n > 0:
		await get_tree().process_frame

	for i in hydra_n:
		var xz: Vector2
		if hydra_min_center > 0.0:
			xz = _pick_site_on_substrate_ring(
				hydra_min_center, hydra_min_center + 2.2, 0.4, 0.45, 48)
		else:
			xz = _pick_ecology_site(
				false, -TANK_HALF_D * 0.8, minf(TANK_HALF_D * 0.8, front_limit), 0.4, 0.45)
		var c := Coral.new()
		plants_root.add_child(c)
		c.global_position = spawn_position_on_floor(xz.x, xz.y)
		c.coral_form = "hydra_fresh" if randf() < 0.55 else "sponge_fresh"
		if c.coral_form == "hydra_fresh":
			c.ramp_override = [
				Color8(35, 68, 44), Color8(52, 98, 60), Color8(74, 130, 81),
				Color8(98, 156, 108), Color8(125, 182, 132), Color8(156, 212, 162),
			]
			c.tip_color = Color8(196, 244, 210)
			c.init(_rng.randi_range(2, 4), {
				"max_height": _rng.randi_range(8, 16),
				"growth_rate": 0.18,
				"sway_amplitude": 0.22,
			})
		else:
			c.ramp_override = [
				Color8(72, 86, 58), Color8(96, 112, 74), Color8(126, 142, 94),
				Color8(154, 170, 118), Color8(184, 198, 148), Color8(216, 224, 182),
			]
			c.tip_color = Color8(228, 236, 204)
			c.init(_rng.randi_range(1, 3), {
				"max_height": _rng.randi_range(7, 13),
				"growth_rate": 0.14,
				"sway_amplitude": 0.06,
			})
		c.water_surface_y = WATER_HEIGHT
		c.generation = 0
		sim.register_plant(c)
	if hydra_n > 0:
		await get_tree().process_frame

	for i in marimo_n:
		var mx: Vector2 = _pick_ecology_site(
			false, -TANK_HALF_D * 0.75, minf(TANK_HALF_D * 0.75, front_limit), 0.5, 0.5)
		var marimo := Coral.new()
		plants_root.add_child(marimo)
		marimo.global_position = spawn_position_on_floor(mx.x, mx.y, 0.04)
		marimo.coral_form = "marimo"
		marimo.ramp_override = [
			Color8(28, 56, 30), Color8(42, 78, 42), Color8(58, 102, 56),
			Color8(76, 124, 70), Color8(96, 148, 85), Color8(118, 172, 100),
		]
		marimo.tip_color = Color8(140, 192, 120)
		marimo.init(_rng.randi_range(18, 30), {
			"max_height": _rng.randi_range(38, 60),
			"growth_rate": 0.05,
			"sway_amplitude": 0.02,
			"nutrient_demand": 0.10,
		})
		marimo.water_surface_y = WATER_HEIGHT
		marimo.generation = 0
		sim.register_plant(marimo)
	if marimo_n > 0:
		await get_tree().process_frame

	for i in riccia_n:
		var rxz: Vector2 = _pick_ecology_site(
			false, -TANK_HALF_D * 0.6, minf(TANK_HALF_D * 0.6, front_limit), 0.35, 0.45)
		var riccia := Coral.new()
		plants_root.add_child(riccia)
		riccia.global_position = spawn_position_on_floor(rxz.x, rxz.y, 0.04)
		riccia.coral_form = "riccia"
		riccia.ramp_override = [
			Color8(58, 110, 42), Color8(82, 140, 58), Color8(110, 168, 78),
			Color8(140, 195, 100), Color8(170, 218, 125), Color8(195, 235, 150),
		]
		riccia.tip_color = Color8(215, 245, 170)
		riccia.init(_rng.randi_range(6, 10), {
			"max_height": _rng.randi_range(14, 22),
			"growth_rate": 0.22,
			"sway_amplitude": 0.04,
			"nutrient_demand": 0.06,
		})
		riccia.water_surface_y = WATER_HEIGHT
		riccia.generation = 0
		sim.register_plant(riccia)


# Bias whole stands before the per-stem fit. A smaller group on the
# opposite flank frames the school while the central gap stays open.
func _community_stand_site(index: int, band: Vector2, margin: float,
		clearance: float, radius: float) -> Vector2:
	var side: float = float(_focal_side()) * (-1.0 if index % 5 == 3 else 1.0)
	var site: Vector2 = Vector2.ZERO
	for _attempt in 12:
		site = _sample_clear_xz_in_band(band.x, band.y, margin, clearance, 12, radius)
		if site.x * side > TANK_HALF_W * 0.32:
			break
	return site


func _spawn_initial_plants() -> void:
	# Walstad jungle: dense, varied. Five species flavors keyed by zone +
	# growth params. Each species has a color ramp + max_height + grow rate.
	#   1. valli  - tall back blades, blue-greens, slow
	#   2. crypt  - midground rosettes, warm greens
	#   3. carpet - foreground, light greens, fast
	#   4. red_stem - red-tinted accent plants, midground
	#   5. moss   - tiny clumps on hardscape
	# Some plants land on the driftwood (epiphytes) too.

	var species_specs: Array[Dictionary] = [
		# Vallisneria runs floor-to-surface then bends and lies ALONG the
		# waterline - the signature of a valli jungle. Its height is derived
		# from the tank's own water column, not this range.
		{"name": "valli",    "max": [14, 22], "rate": 0.18, "sway": 0.22,
		 "reaches_surface": true, "surface_pooling": true,
		 "leaf_form": "ribbon", "leaf_length": 8, "max_roots": 4,
		 "ramp": [Color8(16, 38, 20), Color8(29, 59, 34), Color8(44, 90, 48),
				  Color8(62, 127, 64), Color8(87, 162, 83), Color8(121, 192, 105)]},
		{"name": "crypt",    "max": [9, 14],  "rate": 0.20, "sway": 0.10,
		 "leaf_form": "paddle", "leaf_length": 5, "max_roots": 6,
		 "wavy_edges": true,
		 "ramp": [Color8(22, 52, 26), Color8(36, 76, 36), Color8(56, 106, 48),
				  Color8(84, 138, 62), Color8(116, 168, 82), Color8(152, 198, 108)]},
		{"name": "carpet",   "max": [5, 9],   "rate": 0.30, "sway": 0.04,
		 "leaf_form": "needle", "leaf_length": 3, "max_roots": 3,
		 "ramp": [Color8(40, 90, 35), Color8(60, 122, 52), Color8(82, 152, 70),
				  Color8(110, 180, 92), Color8(145, 205, 118), Color8(180, 225, 145)]},
		# Stem plants reach the surface and break the meniscus, but they do
		# not run along it the way a ribbon blade does.
		# Rotala-like: olive-green lower leaves blushing to rose at the crown.
		# The old ramp ran maroon -> tan, and with new-growth bronze on top
		# every stem read as a brown pole.
		{"name": "red_stem", "max": [11, 18], "rate": 0.18, "sway": 0.16,
		 "reaches_surface": true, "red_potential": 0.95, "whorled_leaves": true,
		 "leaf_form": "lance", "leaf_length": 3, "max_roots": 4,
		 "ramp": [Color8(140, 18, 42), Color8(172, 24, 52), Color8(202, 30, 62),
				  Color8(226, 40, 74), Color8(242, 56, 88), Color8(255, 82, 108)]},
		{"name": "moss",     "max": [2, 4],   "rate": 0.10, "sway": 0.02,
		 "leaf_form": "christmas_moss", "leaf_length": 4, "max_roots": 2,
		 "is_epiphyte": true,
		 "ramp": [Color8(22, 50, 24), Color8(36, 76, 36), Color8(56, 106, 52),
				  Color8(82, 136, 70), Color8(112, 166, 92), Color8(142, 192, 118)]},
		# Java fern: epiphyte attaching to rock and driftwood, taller and
		# more architectural than moss. Lobed emerald fronds emerging from a
		# rhizome — never roots into substrate.
		{"name": "java_fern", "max": [5, 9],  "rate": 0.12, "sway": 0.08,
		 "leaf_form": "lobed", "leaf_length": 5, "max_roots": 2,
		 "is_epiphyte": true,
		 "ramp": [Color8(16, 42, 22), Color8(28, 68, 34), Color8(44, 96, 46),
				  Color8(66, 126, 62), Color8(94, 154, 82), Color8(124, 182, 106)]},
	]

	# Per-scenario plant palette. Each preset can override the density
	# multiplier for each species so themed tanks read differently
	# (Iwagumi gets only carpet, blackwater gets moss-heavy, polyp lab
	# gets a single moss-and-grass tuft, etc.). Missing keys → 1.0.
	var preset: Dictionary = {}
	var cfg_for_palette := AppServices.tank_config()
	if cfg_for_palette != null:
		preset = cfg_for_palette.current_tank_preset()
	# Plant fill follows floor area vs the template's authored size.
	var palette: Dictionary = TankSizing.scaled_palette(preset.get("plant_palette", {}),
		TankSizing.plant_fill_scale(cfg_for_palette))
	var m_valli: float = float(palette.get("valli", 1.0))
	var m_crypt: float = float(palette.get("crypt", 1.0))
	var m_red: float = float(palette.get("red_stem", 1.0))
	var m_carpet: float = float(palette.get("carpet", 1.0))
	var m_moss: float = float(palette.get("moss", 1.0))
	var m_fern: float = float(palette.get("java_fern", 1.0))

	var layout: Dictionary = _current_plant_layout()
	var mode: String = str(layout.get("mode", "scatter"))
	if mode != "scatter":
		await _spawn_plants_for_layout(mode, species_specs, palette, layout)
		await _spawn_freshwater_plant_extras(species_specs, layout)
		return

	# Planted in STANDS, the way a tank is actually planted and the way
	# plants then grow: stems in bunches, crypts in clumps, carpet in patches
	# that runners join up. The old scatter spread single plants evenly and
	# then thinned them by a third so the swaying would read calm - which
	# left a tank of lone poles over bare sand. Grouping is what reads calm;
	# a bunch of thirty leaves sways as one mass.

	# --- Background wall: valli forest in rows ---
	# Beginner Sandbox leaves a continuous foreground for its school.
	# Walstad Jungle shares the preset but needs its dense planting.
	# Keep the existing scatter in small or shaped tanks with less room.
	var community: bool = cfg_for_palette != null and cfg_for_palette.tank_preset == "classic_community" \
		and cfg_for_palette.scenario_template_id == "beginner_sandbox" \
		and TANK_SHAPE == "box" and TANK_HALF_W >= 7.0 and TANK_HALF_D >= 4.0
	var bg_band: Vector2 = _spawn_z_band("background")
	var bg_rows: int = maxi(0, int(round(9.0 * m_valli)))
	for row in bg_rows:
		var xz: Vector2 = _community_stand_site(row, bg_band, 0.55, 0.70, 0.40) \
			if community else _sample_clear_xz_in_band(
				bg_band.x, bg_band.y, 0.55, 0.70, 36, 0.40, 0.40)
		var n_blades: int = _rng.randi_range(3, 5)
		for i in n_blades:
			var px: float = xz.x + _rng.randf_range(-0.55, 0.55)
			var pz: float = xz.y + _rng.randf_range(-0.55, 0.55)
			var fit: Vector2 = clamp_plant_site(px, pz, 0.45, 0.45)
			if not fits_plant_at(fit.x, fit.y, 0.45, 0.45):
				continue
			_spawn_plant(species_specs[0], spawn_position_on_floor(fit.x, fit.y),
				_rng.randi_range(2, 5))
	await get_tree().process_frame

	# --- Stem bunches: the flanks of the midground, in front of the valli,
	# where an aquascaper puts them. Behind the valli wall they vanished.
	var mid_band: Vector2 = _spawn_z_band("mid")
	if community:
		mid_band.y = TANK_HALF_D * 0.14
	var stem_stands: int = maxi(0, int(round(5.0 * m_red)))
	var stem_z := Vector2(bg_band.y, lerpf(mid_band.x, mid_band.y, 0.45))
	for s_i in stem_stands:
		# A clear spot (no hardscape, no other plant) on this stand's flank.
		var xz: Vector2 = Vector2.ZERO
		if community:
			xz = _community_stand_site(s_i, stem_z, 0.55, 0.85, 0.55)
		else:
			var side: float = -1.0 if s_i % 2 == 0 else 1.0
			for _try in 12:
				xz = _sample_clear_xz_in_band(stem_z.x, stem_z.y, 0.55, 0.85, 24, 0.55, 0.45)
				if signf(xz.x) == side and absf(xz.x) > TANK_HALF_W * 0.3:
					break
		# Half the bunches are younger (or freshly trimmed) and stop short of
		# the surface, so the skyline steps the way a real tank's does
		# instead of every stand being a column to the waterline.
		var stem_spec: Dictionary = species_specs[3]
		if _rng.randf() < 0.5:
			stem_spec = stem_spec.duplicate()
			stem_spec["reaches_surface"] = false
			stem_spec["max"] = [9, 14]
		_spawn_stand(stem_spec, xz, _rng.randi_range(6, 9), 0.6, 2, 4)
	await get_tree().process_frame

	# --- Midground crypt clumps ---
	var crypt_clumps: int = maxi(0, int(round(8.0 * m_crypt)))
	for clump in crypt_clumps:
		var xz: Vector2 = _community_stand_site(clump, mid_band, 0.45, 0.70, 0.55) \
			if community else _sample_clear_xz_in_band(
				mid_band.x, mid_band.y, 0.45, 0.70, 36, 0.55, 0.50)
		_spawn_stand(species_specs[1], xz, _rng.randi_range(4, 6), 0.65, 2, 4)
	await get_tree().process_frame

	# --- Foreground carpet patches. Runners join them up over play time. ---
	var fg_band: Vector2 = _spawn_z_band("foreground")
	if community:
		# A low ground cover can reach forward without closing the school’s
		# mid-water route. Space out the patches so runners have room.
		fg_band = Vector2(TANK_HALF_D * 0.16, TANK_HALF_D * 0.72)
		species_specs[2] = species_specs[2].duplicate()
		species_specs[2]["initial_trim"] = 3
	var carpet_patches: int = maxi(0, int(round(7.0 * m_carpet)))
	for patch in carpet_patches:
		var xz: Vector2 = _community_stand_site(patch, fg_band, 0.40, 0.55, 0.30) \
			if community else _sample_clear_xz_in_band(
				fg_band.x, fg_band.y, 0.40, 0.55, 36, 0.30, 0.58)
		_spawn_stand(species_specs[2], xz, _rng.randi_range(9, 13), 1.05, 1, 3)
	await get_tree().process_frame

	# --- Moss on driftwood epiphyte points ---
	var moss_n: int = maxi(0, int(round(10.0 * m_moss * _epiphyte_spawn_scalar())))
	for i in moss_n:
		if _driftwood_voxels.is_empty():
			break
		var anchor: MeshInstance3D = _driftwood_voxels[_rng.randi_range(
			0, _driftwood_voxels.size() - 1)]
		if anchor == null or not is_instance_valid(anchor):
			continue
		var off := Vector3(
			_rng.randf_range(-0.15, 0.15),
			_rng.randf_range(0.20, 0.48),
			_rng.randf_range(-0.15, 0.15))
		var moss_pos: Vector3 = anchor.global_position + off
		if not is_inside_tank_volume(moss_pos.x, moss_pos.y, moss_pos.z, 0.2):
			continue
		_spawn_plant(species_specs[4], moss_pos, _rng.randi_range(1, 2))
	await get_tree().process_frame

	# --- Java fern on rock + driftwood ---
	# Pick from the upper voxels of each hardscape pool so the fern sits
	# visibly on top of the surface rather than embedded in it.
	var epiphyte_hosts: Array[MeshInstance3D] = []
	for v in _rock_voxels:
		if v != null and is_instance_valid(v) and v.global_position.y > SUBSTRATE_DEPTH + 0.1:
			epiphyte_hosts.append(v)
	for v in _driftwood_voxels:
		if v != null and is_instance_valid(v) and v.global_position.y > SUBSTRATE_DEPTH + 0.35:
			epiphyte_hosts.append(v)
	var fern_n: int = maxi(0, int(round(8.0 * m_fern * _epiphyte_spawn_scalar())))
	for i in fern_n:
		if epiphyte_hosts.is_empty():
			break
		var host: MeshInstance3D = epiphyte_hosts[_rng.randi_range(
			0, epiphyte_hosts.size() - 1)]
		if host == null or not is_instance_valid(host):
			continue
		var jf_off := Vector3(
			_rng.randf_range(-0.12, 0.12),
			_rng.randf_range(0.30, 0.55),
			_rng.randf_range(-0.12, 0.12))
		var jf_pos: Vector3 = host.global_position + jf_off
		if not is_inside_tank_volume(jf_pos.x, jf_pos.y, jf_pos.z, 0.2):
			continue
		_spawn_plant(species_specs[5], jf_pos, _rng.randi_range(1, 2))
	await get_tree().process_frame

	await _spawn_freshwater_plant_extras(species_specs, layout, community)


# Reef-tank coral spawn (called instead of _spawn_initial_plants when
# the substrate profile is_saltwater). Lays out a layered reef:
#   background:  staghorn branching forest along the back wall
#   midground:   brain/boulder domes scattered through center
#   foreground:  table corals + feathery soft corals near the front
# Each coral form has its own palette + max_height range so the reef
# reads as a complex multi-species community.
func _spawn_initial_corals() -> void:
	# Coral palettes, each a 6-color ramp (dark base → bright polyp tip).
	# Six base palettes - enough variety that two corals adjacent rarely
	# share an exact ramp.
	var coral_palettes: Array = [
		# 0: orange-pink staghorn (Acropora millepora)
		[Color8(120, 55, 50), Color8(160, 85, 70), Color8(200, 120, 95),
		 Color8(225, 155, 130), Color8(245, 185, 165), Color8(255, 215, 195)],
		# 1: purple staghorn
		[Color8(60, 35, 90), Color8(85, 55, 130), Color8(115, 85, 170),
		 Color8(150, 120, 205), Color8(185, 160, 225), Color8(215, 195, 240)],
		# 2: green-tan brain coral
		[Color8(45, 70, 50), Color8(75, 105, 70), Color8(110, 140, 95),
		 Color8(145, 170, 120), Color8(180, 195, 150), Color8(215, 220, 180)],
		# 3: red-cream brain coral
		[Color8(110, 45, 35), Color8(145, 70, 55), Color8(180, 100, 80),
		 Color8(210, 135, 110), Color8(235, 175, 150), Color8(250, 220, 200)],
		# 4: lavender soft coral
		[Color8(75, 50, 100), Color8(105, 75, 140), Color8(140, 110, 180),
		 Color8(175, 145, 215), Color8(205, 180, 235), Color8(230, 215, 250)],
		# 5: yellow-amber plate coral
		[Color8(105, 75, 30), Color8(140, 105, 45), Color8(180, 140, 60),
		 Color8(210, 175, 85), Color8(235, 210, 130), Color8(250, 235, 180)],
		# 6: green Acropora
		[Color8(30, 70, 45), Color8(45, 100, 60), Color8(65, 135, 80),
		 Color8(95, 170, 100), Color8(140, 205, 125), Color8(190, 235, 160)],
		# 7: brown-cream Acropora with blue polyp tips
		[Color8(80, 60, 40), Color8(115, 90, 60), Color8(150, 125, 90),
		 Color8(180, 160, 125), Color8(140, 175, 215), Color8(120, 190, 245)],
		# 8: cream-tan leather / toadstool soft coral
		[Color8(95, 80, 55), Color8(130, 110, 75), Color8(165, 145, 100),
		 Color8(195, 178, 132), Color8(220, 205, 165), Color8(240, 230, 200)],
		# 9: red gorgonian sea fan
		[Color8(90, 25, 30), Color8(125, 40, 40), Color8(165, 60, 52),
		 Color8(200, 85, 70), Color8(225, 120, 95), Color8(245, 160, 130)],
	]
	# A reef is not one colour. The staghorns drew from two ramps and every
	# soft coral from the lavender one, so under the blue reef lamp the whole
	# tank read violet. Picks reuse the draws the old code made (one randi per
	# staghorn, none per soft coral), so nothing else in the layout shifts.
	var staghorn_ramps: Array = [0, 1, 6, 7]
	var soft_ramps: Array = [4, 8, 9]

	# --- Background: staghorn forest grouped into asymmetric left/right bommies ---
	for row_i in 10:
		var xz: Vector2 = _sample_clear_xz_in_band(
			-TANK_HALF_D * 0.95, -TANK_HALF_D * 0.52, 0.4, 0.55, 36, 0.35, 0.52)
		# Keep an open central swim channel and weight the left bommie as primary focal.
		var side_sign: float = -1.0 if row_i < 7 else 1.0
		xz.x = side_sign * clampf(absf(xz.x), TANK_HALF_W * 0.24, TANK_HALF_W * 0.88)
		var c := Coral.new()
		plants_root.add_child(c)
		c.global_position = _coral_base(c, xz, row_i, 3)
		c.coral_form = "branching" if _rng.randf() < 0.6 else "staghorn_fern"
		var pal: Array = coral_palettes[staghorn_ramps[_rng.randi() % staghorn_ramps.size()]]
		c.ramp_override = pal
		c.tip_color = pal[pal.size() - 1]
		c.water_surface_y = WATER_HEIGHT
		c.generation = 0
		c.init(_rng.randi_range(3, 5), {
			"max_height": _rng.randi_range(14, 22),
			"growth_rate": 0.18,
			"sway_amplitude": 0.04,
		})
		sim.register_plant(c)
	await get_tree().process_frame
 
	# --- Midground: brain coral domes flanking the central swim corridor ---
	for i in 12:
		var xz: Vector2 = _sample_clear_xz_in_band(-0.6, 0.8, 0.4, 0.45, 36, 0.0, 0.40)
		var dome_side: float = -1.0 if i < 8 else 1.0
		xz.x = dome_side * clampf(absf(xz.x), TANK_HALF_W * 0.22, TANK_HALF_W * 0.86)
		var c := Coral.new()
		plants_root.add_child(c)
		c.global_position = _coral_base(c, xz, i, 2)
		c.coral_form = "dome" if _rng.randf() < 0.5 else "brain"
		var pal: Array = coral_palettes[2 + _rng.randi() % 2]  # palettes 2 or 3
		c.ramp_override = pal
		c.tip_color = pal[pal.size() - 1]
		c.water_surface_y = WATER_HEIGHT
		c.generation = 0
		c.init(_rng.randi_range(4, 7), {
			"max_height": _rng.randi_range(16, 26),
			"growth_rate": 0.14,
			"sway_amplitude": 0.0,    # domes don't sway
		})
		sim.register_plant(c)
	await get_tree().process_frame
 
	# --- Soft corals: tall feathery / sea-fan framing the back flanks ---
	for i in 6:
		var xz: Vector2 = _sample_clear_xz_in_band(
			-TANK_HALF_D * 0.92, -TANK_HALF_D * 0.40, 0.5, 0.5, 36, 0.0, 0.44)
		var fan_side: float = -1.0 if i < 4 else 1.0
		xz.x = fan_side * clampf(absf(xz.x), TANK_HALF_W * 0.32, TANK_HALF_W * 0.88)
		var c := Coral.new()
		plants_root.add_child(c)
		c.global_position = _coral_base(c, xz, i, 3)
		c.coral_form = "feathery"
		var soft_pal: Array = coral_palettes[soft_ramps[i % soft_ramps.size()]]
		c.ramp_override = soft_pal
		c.tip_color = soft_pal[5]
		c.water_surface_y = WATER_HEIGHT
		c.generation = 0
		c.init(_rng.randi_range(2, 4), {
			"max_height": _rng.randi_range(13, 20),
			"growth_rate": 0.20,
			"sway_amplitude": 0.22,
		})
		sim.register_plant(c)
	await get_tree().process_frame
 
	# --- Foreground: low table corals framing the front sand corridor ---
	for i in 6:
		var xz: Vector2 = _sample_clear_xz_in_band(
			TANK_HALF_D * 0.25, TANK_HALF_D * 0.88, 0.4, 0.45, 36, 0.30, 0.56)
		var plate_side: float = -1.0 if i < 4 else 1.0
		xz.x = plate_side * clampf(absf(xz.x), TANK_HALF_W * 0.26, TANK_HALF_W * 0.85)
		var c := Coral.new()
		plants_root.add_child(c)
		c.global_position = spawn_position_on_floor(xz.x, xz.y)
		c.coral_form = "plate"
		c.ramp_override = coral_palettes[5]   # yellow-amber
		c.tip_color = coral_palettes[5][5]
		c.water_surface_y = WATER_HEIGHT
		c.generation = 0
		c.init(_rng.randi_range(3, 5), {
			"max_height": _rng.randi_range(12, 18),
			"growth_rate": 0.18,
			"sway_amplitude": 0.0,
		})
		sim.register_plant(c)
	await get_tree().process_frame

	# --- Invertebrate layer: anemones, clams, and sponges ---
	for i in 18:
		var xz: Vector2
		if i == 0:
			xz = Vector2(TANK_HALF_W * 0.22, TANK_HALF_D * 0.10)
		elif i == 1:
			xz = Vector2(-TANK_HALF_W * 0.24, TANK_HALF_D * 0.16)
		else:
			xz = _pick_ecology_site(
				true, -TANK_HALF_D * 0.7, TANK_HALF_D * 0.85, 0.45, 0.45, 0.48)
		var c := Coral.new()
		plants_root.add_child(c)
		c.global_position = spawn_position_on_floor(xz.x, xz.y)
		var form_roll: float = 0.0 if i < 2 else randf()
		if form_roll < 0.45:
			c.coral_form = "anemone"
			if i == 0:
				# Rose bubble-tip anemone right beside the centerpiece arch for clownfish hosting.
				c.ramp_override = [
					Color8(136, 48, 78), Color8(172, 66, 98), Color8(206, 92, 122),
					Color8(232, 126, 150), Color8(246, 166, 182), Color8(255, 206, 214),
				]
			else:
				c.ramp_override = [
					Color8(82, 60, 118), Color8(110, 86, 150), Color8(142, 116, 186),
					Color8(174, 148, 216), Color8(205, 182, 236), Color8(234, 214, 248),
				]
			c.tip_color = Color8(255, 235, 220)
			c.init(_rng.randi_range(3, 5) if i < 2 else _rng.randi_range(2, 4), {
				"max_height": _rng.randi_range(14, 22) if i < 2 else _rng.randi_range(10, 20),
				"growth_rate": 0.18,
				"sway_amplitude": 0.26,
			})
		elif form_roll < 0.75:
			c.coral_form = "sponge"
			c.ramp_override = [
				Color8(146, 106, 68), Color8(170, 126, 84), Color8(194, 148, 102),
				Color8(214, 170, 123), Color8(229, 194, 148), Color8(242, 216, 176),
			]
			c.tip_color = Color8(248, 230, 204)
			c.init(_rng.randi_range(1, 2), {
				"max_height": _rng.randi_range(8, 14),
				"growth_rate": 0.14,
				"sway_amplitude": 0.05,
			})
		else:
			c.coral_form = "clam"
			c.ramp_override = [
				Color8(88, 76, 98), Color8(118, 104, 132), Color8(148, 136, 166),
				Color8(180, 166, 198), Color8(210, 196, 222), Color8(234, 224, 240),
			]
			c.tip_color = Color8(116, 224, 178)
			c.init(_rng.randi_range(1, 2), {
				"max_height": _rng.randi_range(6, 10),
				"growth_rate": 0.12,
				"sway_amplitude": 0.0,
			})
		c.water_surface_y = WATER_HEIGHT
		c.generation = 0
		sim.register_plant(c)
	await get_tree().process_frame
 
 
func _maybe_recruit_coral() -> void:
	# Spawn fresh-larvae-sized coral on open substrate. Form is weighted
	# toward smaller varieties since real recruits start small and dome-shaped.
	if plants_root == null or sim == null:
		return
	var current_coral_count: int = 0
	var existing_corals: Array[Coral] = []
	for p in sim.plants:
		if p is Coral:
			current_coral_count += 1
			existing_corals.append(p as Coral)
	# Random palette - same set the initial spawn uses.
	var palettes: Array = [
		[Color8(120, 55, 50), Color8(160, 85, 70), Color8(200, 120, 95),
		 Color8(225, 155, 130), Color8(245, 185, 165), Color8(255, 215, 195)],
		[Color8(60, 35, 90), Color8(85, 55, 130), Color8(115, 85, 170),
		 Color8(150, 120, 205), Color8(185, 160, 225), Color8(215, 195, 240)],
		[Color8(45, 70, 50), Color8(75, 105, 70), Color8(110, 140, 95),
		 Color8(145, 170, 120), Color8(180, 195, 150), Color8(215, 220, 180)],
		[Color8(110, 45, 35), Color8(145, 70, 55), Color8(180, 100, 80),
		 Color8(210, 135, 110), Color8(235, 175, 150), Color8(250, 220, 200)],
		[Color8(75, 50, 100), Color8(105, 75, 140), Color8(140, 110, 180),
		 Color8(175, 145, 215), Color8(205, 180, 235), Color8(230, 215, 250)],
		[Color8(105, 75, 30), Color8(140, 105, 45), Color8(180, 140, 60),
		 Color8(210, 175, 85), Color8(235, 210, 130), Color8(250, 235, 180)],
	]
	# Recruit in mini-pulses while the reef is still establishing.
	var bloom: float = float(sim.bloom_intensity)
	var recruits: int = 1
	if current_coral_count < 30 and randf() < 0.62 + bloom * 0.25:
		recruits += 1
	if current_coral_count < 18 and randf() < 0.35 + bloom * 0.20:
		recruits += 1
	for i in recruits:
		# Weighted form pick: recruits start small/simple more often, with
		# occasional specialist morphs (anemone/sponge/clam) for diversity.
		var roll: float = randf()
		var form: String = "dome"
		if roll < 0.22:
			form = "dome"
		elif roll < 0.37:
			form = "brain"
		elif roll < 0.56:
			form = "branching"
		elif roll < 0.69:
			form = "staghorn_fern"
		elif roll < 0.82:
			form = "feathery"
		elif roll < 0.90:
			form = "anemone"
		elif roll < 0.96:
			form = "sponge"
		else:
			form = "clam"
		# Pick a substrate position biased by local habitat quality. Most recruits
		# settle near existing reefs to create visible patch expansion fronts.
		var xz: Vector2 = _pick_ecology_site(
			true, -TANK_HALF_D * 0.85, TANK_HALF_D * 0.85, 0.4, 0.5)
		if not existing_corals.is_empty() and randf() < 0.72:
			var anchor: Coral = existing_corals[_rng.randi() % existing_corals.size()]
			if anchor != null and is_instance_valid(anchor):
				var ang: float = randf() * TAU
				var rad: float = randf_range(0.35, 1.35)
				var clustered: Vector2 = _fit_xz_inside_tank(
					anchor.global_position.x + cos(ang) * rad,
					anchor.global_position.z + sin(ang) * rad, 0.35)
				if not _is_hardscape_occupied(clustered.x, clustered.y, 0.45):
					xz = clustered
		var pal: Array = palettes[_rng.randi() % palettes.size()].duplicate(true)
		for j in pal.size():
			pal[j] = pal[j].lerp(Color(randf(), randf(), randf()),
				0.04 + bloom * 0.08)
		var c := Coral.new()
		plants_root.add_child(c)
		c.global_position = spawn_position_on_floor(xz.x, xz.y)
		c.coral_form = form
		c.ramp_override = pal
		c.tip_color = pal[pal.size() - 1].lightened(0.08)
		c.water_surface_y = WATER_HEIGHT
		c.generation = 1 + int(randf() * 2.0)
		c.init(1, {
			"max_height": _rng.randi_range(9, 20),
			"growth_rate": clampf(0.16 + bloom * 0.08 + randf_range(-0.02, 0.05), 0.10, 0.34),
			"sway_amplitude": 0.20 if (form == "feathery" or form == "anemone") else 0.03,
		})
		sim.register_plant(c)


# True when the tank is meant to open already grown in.
func _plants_established() -> bool:
	if _cfg_node == null:
		return false
	return String(_cfg_node.get("cycle_start_mode")) != "fresh"


# One planted group: `count` of a species within `radius` of `center`, denser
# toward the middle, all from one starting height range so a bunch reads as
# planted together. _spawn_plant's own spacing check keeps stems from piling
# onto one spot, so a crowded bunch just comes out a little smaller.
func _spawn_stand(spec: Dictionary, center: Vector2, count: int, radius: float,
		h_min: int, h_max: int) -> void:
	var base_h: int = _rng.randi_range(h_min, h_max)
	for i in count:
		var a: float = _rng.randf() * TAU
		var r: float = radius * sqrt(_rng.randf()) * (0.35 if i == 0 else 1.0)
		var px: float = center.x + cos(a) * r
		var pz: float = center.y + sin(a) * r
		var fit: Vector2 = clamp_plant_site(px, pz, 0.35, 0.30)
		if not fits_plant_at(fit.x, fit.y, 0.30, 0.30):
			continue
		var plant_spec: Dictionary = spec
		# A stem bunch is a dome, not a column: the outer stems lean out and
		# stop short (younger, or trimmed), the centre ones run to the top.
		# Derived from the planting position, so no extra random draws.
		var out_k: float = clampf(r / maxf(radius, 0.01), 0.0, 1.0)
		if String(spec.get("leaf_form", "")) == "lance" and out_k > 0.45:
			plant_spec = spec.duplicate()
			var mx: Array = spec.get("max", [11, 18])
			var short_k: float = lerpf(0.82, 0.52, (out_k - 0.45) / 0.55)
			plant_spec["max"] = [maxi(4, int(float(mx[0]) * short_k)),
				maxi(5, int(float(mx[1]) * short_k))]
			plant_spec["reaches_surface"] = false
			plant_spec["lean_dir"] = Vector2(cos(a), sin(a))
			plant_spec["lean_gain"] = lerpf(1.6, 3.0, out_k)
		_spawn_plant(plant_spec, spawn_position_on_floor(fit.x, fit.y),
			clampi(base_h + _rng.randi_range(-1, 1), 1, h_max + 1))


func _plant_establish_scale() -> float:
	if _cfg_node == null:
		return PlantEstablish.ESTABLISHED_FRAC
	var raw: Variant = _cfg_node.get("plant_establish_scale")
	if raw == null:
		return PlantEstablish.ESTABLISHED_FRAC
	return clampf(float(raw), 0.0, 1.0)


func _plant_youth_scale() -> float:
	if _cfg_node != null and String(_cfg_node.get("cycle_start_mode")) == "fresh":
		var raw: Variant = _cfg_node.get("plant_youth_scale")
		return clampf(float(raw) if raw != null else 0.52, 0.25, 1.0)
	return 1.0


func _spawn_plant(spec: Dictionary, pos: Vector3, initial_height: int) -> void:
	initial_height = maxi(1, int(round(float(initial_height) * _plant_youth_scale())))
	# VISUAL_DIRECTIONS #17 — pull the tall species toward the tank's focal
	# power-point before fitting.
	#
	# Every layout in _spawn_plants_for_layout is symmetric by construction
	# (two opposite corners, a disc on the origin), and a measured capture put
	# the resulting focal offset at 0.062 of half-width: dead centre. Biasing
	# by HEIGHT rather than uniformly is the difference between building a
	# background stand on one side with open foreground on the other, and just
	# sliding the same centred blob sideways — carpets keep their spread.
	var mature_hint: int = 6
	var max_range_hint: Variant = spec.get("max")
	if max_range_hint is Array and (max_range_hint as Array).size() >= 2:
		mature_hint = int((max_range_hint as Array)[1])
	var pull: float = ScapeCompositionScript.focal_pull_for_height(mature_hint)
	if pull > 0.001:
		pos.x = ScapeCompositionScript.bias_toward(
			pos.x, ScapeCompositionScript.power_point_x(TANK_HALF_W, _focal_side()), pull)
	var is_epiphyte: bool = not not spec.get("is_epiphyte", false)
	var reach: float = float(spec.get("leaf_length", 4)) * VOXEL_SIZE * 0.55
	# Epiphytes anchor to driftwood / rock above the substrate — skip the
	# floor-fit and hardscape-collision checks, those guard against ground
	# plants colliding with stones.
	if is_epiphyte:
		# Actually put them ON something. This path (initial scatter and the
		# scenario palettes) only ever skipped the floor checks, so moss and
		# java fern were left sitting on open sand — the one placement rule
		# that defines an epiphyte was applied on the library-spawn path but
		# not here.
		var host: Vector3 = _find_nearest_hardscape_anchor(pos)
		if host != Vector3.ZERO:
			pos = host
		else:
			is_epiphyte = false
			pos = spawn_position_on_floor(pos.x, pos.z)
	else:
		var fit: Vector2 = clamp_plant_site(pos.x, pos.z, reach, 0.28)
		if not fits_plant_at(fit.x, fit.y, reach, 0.28):
			return
		pos.x = fit.x
		pos.z = fit.y
		if pos.y <= SUBSTRATE_DEPTH + 0.15 and _is_hardscape_occupied(pos.x, pos.z, 0.45):
			return
		pos = clamp_xyz_in_tank(pos, 0.3)
		# Reject spawn if it lands inside another plant's footprint —
		# stops the visible vertical pile-up where dense initial scatter
		# planted 5+ stems on the same square inch.
		if plants_root != null:
			var is_ribbon_spec: bool = String(spec.get("leaf_form", "")) == "ribbon"
			var spacing: float = maxf(0.32, reach * (0.36 if is_ribbon_spec else 0.55))
			var sp2: float = spacing * spacing
			for sibling in plants_root.get_children():
				if not is_instance_valid(sibling) or not (sibling is Plant):
					continue
				var op: Plant = sibling
				if op.is_epiphyte:
					continue
				var dx: float = op.global_position.x - pos.x
				var dz: float = op.global_position.z - pos.z
				if dx * dx + dz * dz < sp2:
					return
	var p := Plant.new()
	plants_root.add_child(p)
	p.global_position = pos
	if SaveHelpers._flag(spec.get("player_placed"), false) \
			and not AccessibilityRuntime.reduced_motion_enabled():
		var rest_y: float = p.position.y
		p.position.y = rest_y + 0.18
		p.rotation.z = 0.07
		var sink := p.create_tween()
		sink.tween_property(p, "position:y", rest_y, 0.26)
		var wobble := p.create_tween()
		wobble.tween_property(p, "rotation:z", -0.045, 0.12)
		wobble.tween_property(p, "rotation:z", 0.02, 0.1)
		wobble.tween_property(p, "rotation:z", 0.0, 0.08)
	p.ramp_override = spec["ramp"]
	p.water_surface_y = WATER_HEIGHT
	p.generation = 0
	var max_range: Array = spec["max"]
	var mature_h: int = _rng.randi_range(int(max_range[0]), int(max_range[1]))
	# Species that reach the surface in reality should reach it in whatever
	# tank they are planted in. A fixed voxel count cannot: valli's 22-voxel
	# ceiling is 7.0 units of blade against an 8.25-unit water column, so it
	# finished growing a metre short and the whole surface-layover path was
	# unreachable. See PlantEstablish.surface_height.
	var pools: bool = not not spec.get("surface_pooling", false)
	if SaveHelpers._flag(spec.get("reaches_surface", false), false):
		mature_h = PlantEstablish.surface_height(
			pos.y, WATER_HEIGHT, VOXEL_SIZE, mature_h,
			PlantEstablish.POOL_SURPLUS_VOXELS if pools else 0)
	# An established tank has grown its plants, not just its biofilter.
	# See PlantEstablish - previously valli was planted at 2-5 voxels
	# against a mature height of 14-22, so a cycled tank opened with stubs.
	var est_roll: float = PlantEstablish.roll_for_position(pos.x, pos.z)
	if SaveHelpers._flag(spec.get("reaches_surface", false), false) and _plants_established():
		# A tank that has been running long enough to be "established" has
		# had time for its vallisneria to reach the top, whatever size it
		# is. The generic 72%-of-mature rule only happened to clear the
		# waterline on small tanks.
		initial_height = PlantEstablish.established_surface_height(
			PlantEstablish.surface_reach_voxels(pos.y, WATER_HEIGHT, VOXEL_SIZE),
			mature_h, est_roll)
	else:
		initial_height = PlantEstablish.initial_height(
			initial_height, mature_h, _plants_established(),
			_plant_establish_scale(), est_roll)
		# A freshly trimmed carpet still grows to the species' normal height.
		initial_height = mini(initial_height, int(spec.get("initial_trim", initial_height)))
	p.init(initial_height, {
		"max_height": mature_h,
		"growth_rate": float(spec["rate"]),
		"sway_amplitude": float(spec["sway"]),
		"leaf_form": spec.get("leaf_form", "column"),
		"leaf_length": int(spec.get("leaf_length", 4)),
		"max_roots": int(spec.get("max_roots", 5)),
		"is_epiphyte": is_epiphyte,
		"surface_pooling": pools,
		"wavy_edges": bool(spec.get("wavy_edges", false)),
		"red_potential": float(spec.get("red_potential", 0.0)),
		"whorled_leaves": bool(spec.get("whorled_leaves", false)),
		"lean_dir": spec.get("lean_dir", Vector2.ZERO),
		"lean_gain": float(spec.get("lean_gain", 1.0)),
	})
	sim.register_plant(p)


# Called by Plant.gd when an emergent (above-water) plant casts a seed.
# Apply a curated aquascape template — drops a coordinated planting layout
# matching a real aquascaping style. Called from the settings panel. Each
# template specifies a foreground carpet, midground rosettes, background
# stems, and hardscape epiphytes pulled from RealSpeciesLibrary.
func apply_aquascape_template(template_name: String) -> int:
	if sim == null:
		return 0
	# Predefined recipes — IDs reference RealSpeciesLibrary entries.
	# (count, species_id, zone) zones: "fg" = front strip, "mg" = mid band,
	# "bg" = back row, "epi" = on hardscape.
	var recipes: Dictionary = {
		"nature": [
			[8, "monte_carlo", "fg"],
			[3, "crypt_wendtii_green", "mg"],
			[3, "rotala_rotundifolia", "bg"],
			[2, "anubias_nana", "epi"],
			[1, "java_fern", "epi"],
		],
		"iwagumi": [
			[12, "dwarf_hairgrass", "fg"],
			[1, "blyxa_japonica", "mg"],
		],
		"dutch": [
			[2, "crypt_wendtii_brown", "mg"],
			[4, "rotala_hra", "bg"],
			[3, "ludwigia_super_red", "bg"],
			[2, "alternanthera_reineckii", "mg"],
			[1, "java_fern", "epi"],
		],
		"jungle": [
			[2, "amazon_sword", "bg"],
			[4, "vallisneria_spiralis", "bg"],
			[3, "anubias_barteri", "epi"],
			[5, "dwarf_sag", "fg"],
		],
		"shrimp_tank": [
			[6, "monte_carlo", "fg"],
			[2, "buce_kedagang", "epi"],
			[1, "java_fern_windelov", "epi"],
			[2, "anubias_petite", "epi"],
			[3, "christmas_moss", "epi"],
		],
	}
	if not recipes.has(template_name):
		return 0
	_apply_template_canvas(template_name)
	if template_name == "jungle":
		_jungle_overgrowth()
	var species_dict: Dictionary = RealSpeciesLibrary.by_id()
	var planted: int = 0
	for entry in recipes[template_name]:
		var n: int = int(entry[0])
		var sid: String = String(entry[1])
		# zone: "fg"/"mg"/"bg" plant on substrate; "epi" attaches to hardscape.
		# Dual-habit species (habit_modes includes stem) honour the zone so
		# midground recipes can root Hygrophila pinnatifida as a stem.
		var zone: String = String(entry[2])
		if not species_dict.has(sid):
			continue
		var sp: Dictionary = species_dict[sid]
		var genome: Dictionary = sp.get("genome", {}).duplicate(true)
		genome["organism_type"] = "plant"
		genome["latin_name"] = String(sp.get("latin_name", ""))
		genome["common_name"] = String(sp.get("common_name", ""))
		genome["species_id"] = sid
		genome["category"] = String(sp.get("category", ""))
		if zone == "epi":
			genome["is_epiphyte"] = true
		elif RealSpeciesLibrary.allows_stem_habit(genome):
			genome["is_epiphyte"] = false
		for i in n:
			if spawn_library_entry(genome.duplicate(true), "plant"):
				planted += 1
	return planted


func _jungle_overgrowth() -> void:
	if _cfg_node != null:
		var lamp: float = float(_cfg_node.get("tank_fixture_intensity"))
		_cfg_node.set("tank_fixture_intensity", minf(lamp, 0.42))
	var have: int = 0
	var floaters := get_node_or_null("Floaters")
	if floaters != null:
		have = floaters.get_child_count()
	for _i in maxi(0, 4 - have):
		var spot := Vector3(randf_range(-TANK_HALF_W * 0.5, TANK_HALF_W * 0.5),
			WATER_HEIGHT, randf_range(-TANK_HALF_D * 0.4, TANK_HALF_D * 0.4))
		_add_floater_at(spot, {"morph": "duckweed"})


func _apply_template_canvas(template_name: String) -> void:
	if terrain_grid == null:
		return
	var sculpt_ok: Callable = _terrain_sculpt_ok()
	var half_d: float = TANK_HALF_D if TANK_HALF_D > 0.1 else 2.0
	# Back-slope canvas for every style.
	var z_steps: Array[float] = [-0.55, -0.25, 0.05, 0.35, 0.65]
	for i in z_steps.size():
		var wz: float = z_steps[i] * half_d * 0.75
		var radius: int = clampi(2 + i, 2, 5)
		if z_steps[i] < 0.0:
			terrain_grid.dig_brush(0.0, wz, radius)
		else:
			var tool: String = "aquasoil"
			match template_name:
				"iwagumi":
					tool = "white_sand" if z_steps[i] < 0.2 else "lava_rock"
				"dutch":
					tool = "dark_soil"
				"jungle":
					tool = "peat"
				"shrimp_tank":
					tool = "crushed_coral"
			terrain_grid.place_brush(
				0.0, wz, radius, TerrainVoxelGrid.material_from_tool(tool), sculpt_ok)
	terrain_grid.settle_gravity(sculpt_ok)
	rebuild_substrate_mesh()


# Return a hardscape voxel position close to `near_pos` suitable for epiphyte
# attachment, or Vector3.ZERO if no hardscape is available. Used by both
# spawn_library_entry and _spawn_plant for Anubias/Buce/Java fern/moss.
func _find_nearest_hardscape_anchor(near_pos: Vector3,
		max_distance: float = EpiphyteAttachment.MAX_ATTACHMENT_DISTANCE) -> Vector3:
	var surfaces: Array = []
	for p_v in _build_epiphyte_anchors:
		if p_v is Vector3:
			surfaces.append({"position": p_v, "kind": "wood"})
	for mi in _driftwood_voxels:
		if mi != null and is_instance_valid(mi):
			surfaces.append({"position": mi.global_position, "kind": "wood"})
	for mi in _rock_voxels:
		if mi != null and is_instance_valid(mi):
			surfaces.append({"position": mi.global_position, "kind": "rock"})
	var attachment: Dictionary = EpiphyteAttachment.nearest_valid(near_pos, surfaces, max_distance)
	if attachment.is_empty():
		return Vector3.ZERO
	var offset: float = 0.25 if String(attachment.kind) == "wood" else 0.20
	return (attachment.position as Vector3) + Vector3(0, offset, 0)


func propagate_plant(source: Plant) -> bool:
	if source == null or not is_instance_valid(source) or sim == null:
		return false
	if source.health < 0.55 or source.biomass() < 4:
		return false
	# A full tank simply yields no daughter. Existing plants keep growing
	# (biomass still rises), so the scape still fills in visually — it just
	# stops minting new nodes.
	if plants_at_capacity():
		return false
	# PA-D07 / #362 — vegetative propagate uses clonal σ, not frozen no_mutate.
	var g: Dictionary = source.get_clonal_daughter_config() \
			if source.has_method("get_clonal_daughter_config") \
			else PlantGenome.from_plant(source)
	g["generation"] = source.generation
	g["autonomous_spread"] = true
	if not g.has("repro_mode") or String(g.get("repro_mode", "")) == PlantGenome.REPRO_SEED \
			or String(g.get("repro_mode", "")) == PlantGenome.REPRO_SPORE:
		g["repro_mode"] = PlantGenome.REPRO_PLANTLET if source.has_plantlets \
				else PlantGenome.REPRO_FRAGMENT
	g.erase("no_mutate")
	var ramp: Array = source.ramp_override if source.ramp_override.size() == 6 else []
	var offset: Vector3 = Vector3(randf_range(-0.8, 0.8), 0.0, randf_range(-0.8, 0.8))
	spawn_seedling(source.global_position + offset, ramp, source.generation, g)
	return true


func spawn_seedling(pos: Vector3, ramp: Array, generation: int, seed_config: Dictionary) -> Node:
	if plants_root == null or sim == null:
		return null
	# Autonomous spread (runners, self-seeding carpets) respects the plant
	# ceiling. Deliberate spawns — initial stocking, save-restore, the
	# Creature Creator — deliberately do NOT, so loading a saved tank never
	# silently drops plants the player planted.
	if (SaveHelpers._flag(seed_config.get("autonomous_spread", false), false) or SaveHelpers._flag(seed_config.get("from_seed_bank", false), false)) and plants_at_capacity():
		return null
	var is_saltwater: bool = not not _active_substrate_profile.get("is_saltwater", false)
	var seed_reach: float = float(seed_config.get("leaf_length", 4)) * VOXEL_SIZE * 0.55
	if seed_config.has("max_horizontal_extent"):
		seed_reach = maxf(seed_reach, float(seed_config["max_horizontal_extent"]) + 0.08)
	var fit: Vector2 = clamp_plant_site(pos.x, pos.z, seed_reach, 0.25)
	var sp: Vector3 = spawn_position_on_floor(fit.x, fit.y)
	var epiphyte_attached: bool = false
	if SaveHelpers._flag(seed_config.get("is_epiphyte", false), false):
		var anchor: Vector3 = _find_nearest_hardscape_anchor(pos)
		if anchor != Vector3.ZERO:
			sp = anchor
			epiphyte_attached = true
		else:
			seed_config = seed_config.duplicate(true)
			seed_config["is_epiphyte"] = false
	if not epiphyte_attached and (not fits_plant_at(
			sp.x, sp.z, seed_reach, 0.25) or _is_hardscape_occupied(sp.x, sp.z, 0.45)):
		# Autonomous runner spread self-limits: a crowded target simply yields no
		# daughter, so carpets stop once their zone is full instead of scattering
		# new plants across open substrate (the old behavior that walled the tank).
		if SaveHelpers._flag(seed_config.get("autonomous_spread", false), false):
			return null
		var alt_band: Vector2 = _spawn_z_band("scatter")
		var alt: Vector2 = _pick_ecology_site(
			is_saltwater, alt_band.x, alt_band.y, 0.35, 0.45)
		alt = clamp_plant_site(alt.x, alt.y, seed_reach, 0.25)
		sp = spawn_position_on_floor(alt.x, alt.y)
	# Repair old JSON debug representations and reject missing/non-plant scripts.
	var script: Script = SeedPlantScripts.resolve(seed_config.get("script", null))
	if script == null:
		script = SeedPlantBase
	var p = script.new()
	plants_root.add_child(p)
	p.global_position = sp
	if ramp.size() == 6:
		var evolved_ramp: Array = ramp.duplicate(true)
		var burst_mult: float = 0.04 + minf(0.16, float(generation) * 0.01)
		if sim != null:
			burst_mult += clampf(float(sim.bloom_intensity), 0.0, 1.0) * 0.06
		for i in evolved_ramp.size():
			evolved_ramp[i] = (evolved_ramp[i] as Color).lerp(
				Color(randf(), randf(), randf()), burst_mult)
		p.ramp_override = evolved_ramp
	p.water_surface_y = WATER_HEIGHT
	p.generation = generation

	# Inherit properties from parent. Library / designer set no_mutate so the
	# preset reads exactly. Emergent seedlings go through PlantGenome.mutate
	# (Naturalism #361/#362): sexual σ for seeds; clonal 0.15σ for runners /
	# plantlets / autonomous vegetative rails (not seed-bank germination).
	var child_cfg: Dictionary = PlantGenome.enrich(seed_config.duplicate())
	var mode: String = String(seed_config.get("repro_mode", PlantGenome.REPRO_SEED))
	var autonomous: bool = SaveHelpers._flag(
			seed_config.get("autonomous_spread", false), false)
	var from_bank: bool = SaveHelpers._flag(
			seed_config.get("from_seed_bank", false), false)
	var from_spore: bool = SaveHelpers._flag(
			seed_config.get("from_spore_mist", false), false)
	var no_mutate: bool = SaveHelpers._flag(seed_config.get("no_mutate", false), false)
	var sexual_mode: bool = mode == PlantGenome.REPRO_SEED or mode == PlantGenome.REPRO_SPORE \
			or from_spore
	if not no_mutate:
		if autonomous and not from_bank and not sexual_mode:
			# Clonal rails must not inherit a parent's sexual default.
			# Seed-bank / spore-mist keep REPRO_SEED / REPRO_SPORE σ.
			if mode == PlantGenome.REPRO_PLANTLET or mode == PlantGenome.REPRO_BULBIL \
					or SaveHelpers._flag(seed_config.get("has_plantlets", false), false):
				mode = PlantGenome.REPRO_PLANTLET
			elif mode == PlantGenome.REPRO_RHIZOME:
				mode = PlantGenome.REPRO_RHIZOME
			else:
				mode = PlantGenome.REPRO_FRAGMENT
		if from_spore:
			mode = PlantGenome.REPRO_SPORE
		child_cfg = PlantGenome.mutate(child_cfg, mode)
		child_cfg["generation"] = generation
	# PA-D06 — seed/spore germinants keep guild habit (not generic stems).
	var sexual_juvenile: bool = from_bank or from_spore or (sexual_mode and not no_mutate)
	if sexual_juvenile:
		if from_bank:
			child_cfg["from_seed_bank"] = true
		if from_spore:
			child_cfg["from_spore_mist"] = true
			mode = PlantGenome.REPRO_SPORE
		child_cfg = PlantGenome.prepare_sexual_juvenile(child_cfg, mode)

	var lineage_cell: String = ""
	if sim != null and sim.substrate != null:
		lineage_cell = sim.substrate.cell_key_at(sp)
	if from_bank:
		plant_lineages.record_germination(child_cfg, lineage_cell)
		child_cfg["lineage_cell"] = lineage_cell
	# Subclass geometry must be configured before init lays its first voxels.
	if p is Coral:
		p.coral_form = str(child_cfg.get("coral_form", "dome"))
		if child_cfg.get("tip_color") is Color:
			p.tip_color = child_cfg.tip_color
		elif child_cfg.get("tip_color") is Array:
			p.tip_color = SaveHelpers.array_to_color(child_cfg.tip_color, p.tip_color)
	# Apply specialized traits only on the subclass that owns them.
	# PlantGenome can carry parent keys across script types (a stem seedling
	# inheriting a spiral parent's seed_config), and assigning spiral/branch
	# fields onto a plain Plant throws at runtime.
	if p is BranchPlant:
		if "branch_chance" in child_cfg:
			p.branch_chance = child_cfg["branch_chance"]
		if "branch_interval" in child_cfg:
			p.branch_interval = child_cfg["branch_interval"]
		if "branch_angle_deg" in child_cfg:
			p.branch_angle_deg = child_cfg["branch_angle_deg"]
	if p is SpiralPlant:
		if "radius_step" in child_cfg:
			p.radius_step = float(child_cfg["radius_step"])
		if "height_step" in child_cfg:
			p.height_step = float(child_cfg["height_step"])
		if "radius_cap" in child_cfg:
			p.radius_cap = float(child_cfg["radius_cap"])
		if "max_horizontal_extent" in child_cfg:
			p.max_horizontal_extent = float(child_cfg["max_horizontal_extent"])
		if "tank_wall_margin" in child_cfg:
			p.tank_wall_margin = float(child_cfg["tank_wall_margin"])

	# Initialize the child plant using the parent's genetic traits
	p.init(maxi(1, int(child_cfg.get("spawn_initial_height", 1))), child_cfg)
	if child_cfg.has("generation"):
		p.generation = int(child_cfg["generation"])
	if child_cfg.has("parent_lineage"):
		p.parent_lineage = String(child_cfg["parent_lineage"])
	var pk: Variant = child_cfg.get("parent_keys", [])
	if pk is Array:
		p._parent_keys = pk.duplicate()

	sim.register_plant(p)
	if not SaveHelpers._flag(seed_config.get("autonomous_spread", false), false) \
			and not SaveHelpers._flag(seed_config.get("from_seed_bank", false), false) \
			and not epiphyte_attached:
		_spawn_plant_dust_ring(sp)
	return p


func _initial_phenotype_spread() -> float:
	# How widely the founding cohort's phenotypes are scattered. Pulled from
	# the active TankConfig.tank_preset. 0 = clones, 2.5 = highly diverse.
	var cfg := AppServices.tank_config()
	if cfg == null:
		return 1.0
	var preset: Dictionary = cfg.current_tank_preset()
	return float(preset.get("phenotype_spread", 1.0))


func _spread_around(base: float, spread: float, mult: float) -> float:
	# Helper: pick a value `base ± (spread * mult)`. mult scales with preset.
	return base + _rng.randf_range(-spread, spread) * mult


func _apply_initial_phenotype_spread(genome: Dictionary, mult: float) -> void:
	# Scatter the heritable visible phenotypes AROUND THEIR SPECIES-DEFINED
	# BASELINE rather than overwriting back to 1.0. Previously this function
	# wiped distinguishing skeletal traits the species library carefully set
	# (loach body_elongation 1.45, puffer body_depth_factor 1.55, etc.),
	# which is why every fish looked like a generic tetra.
	#
	# Higher mult = wider initial diversity around each species' baseline.
	# mult=0 means every founder is an EXACT clone of the species template.
	var base_fin: float = float(genome.get("fin_length_factor", 1.0))
	var base_elong: float = float(genome.get("body_elongation", 1.0))
	var base_depth: float = float(genome.get("body_depth_factor", 1.0))
	var base_head: float = float(genome.get("head_proportion", 1.0))
	var base_dorsal: float = float(genome.get("dorsal_height_factor", 1.0))
	var base_fork: float = float(genome.get("tail_fork_depth", 1.0))
	var base_size: float = float(genome.get("adult_voxel_scale", 0.18))
	var base_size_potential: float = float(genome.get("size_potential", 1.0))
	var base_jaw_claw: float = float(genome.get("jaw_claw_size", 0.0))
	if mult <= 0.0:
		# Pure clones - just keep the species template values, no jitter.
		# (The library already supplies all the right numbers.)
		return
	genome["fin_length_factor"] = clampf(
		base_fin + _rng.randf_range(-0.2, 0.2) * mult, 0.6, 1.8)
	genome["body_elongation"] = clampf(
		base_elong + _rng.randf_range(-0.08, 0.08) * mult, 0.55, 1.65)
	genome["body_depth_factor"] = clampf(
		base_depth + _rng.randf_range(-0.15, 0.15) * mult, 0.55, 1.85)
	genome["head_proportion"] = clampf(
		base_head + _rng.randf_range(-0.12, 0.12) * mult, 0.7, 1.4)
	genome["dorsal_height_factor"] = clampf(
		base_dorsal + _rng.randf_range(-0.20, 0.20) * mult, 0.6, 1.8)
	genome["tail_fork_depth"] = clampf(
		base_fork + _rng.randf_range(-0.18, 0.18) * mult, 0.3, 1.5)
	genome["adult_voxel_scale"] = clampf(
		base_size + _rng.randf_range(-0.025, 0.025) * mult, 0.08, 0.36)
	genome["size_potential"] = clampf(
		base_size_potential + _rng.randf_range(-0.18, 0.22) * mult, 0.6, 2.4)
	genome["jaw_claw_size"] = clampf(
		base_jaw_claw + _rng.randf_range(-0.20, 0.28) * mult, 0.0, 1.2)
	# Pattern + dots: only override if the species template didn't specify
	# them (so killifish stay spotted etc.). Use sentinel "has" check.
	if not genome.has("pattern_type"):
		if mult >= 1.5:
			genome["pattern_type"] = _rng.randi_range(0, 3)
		elif mult >= 0.7:
			genome["pattern_type"] = 1 if _rng.randf() < 0.55 else _rng.randi_range(0, 3)
		else:
			genome["pattern_type"] = 1
	if not genome.has("color_dot_count"):
		genome["color_dot_count"] = clampi(int(_rng.randf_range(0, 2.5) * mult), 0, 4)


# A preset's stocking with any species missing from SPECIES_LIBRARY swapped
# for its "stocking_fallback" stand-in (counts merged), so a tank authored
# ahead of a species keeps its crowd instead of spawning a third of it.
# Keys with no library entry and no fallback pass through unchanged and are
# skipped (with a warning) by the spawner, as before.
static func resolve_stocking_fallbacks(preset: Dictionary) -> Dictionary:
	var src: Dictionary = preset.get("stocking", {})
	var fb: Dictionary = preset.get("stocking_fallback", {})
	var out: Dictionary = {}
	for k in src.keys():
		var key: String = String(k)
		if key != "shrimp" and key != "snails" and fb.has(key) \
				and not TankConfig.SPECIES_LIBRARY.has(key) \
				and TankConfig.SPECIES_LIBRARY.has(String(fb[key])):
			key = String(fb[key])
		out[key] = int(out.get(key, 0)) + int(src[k])
	return out


func _current_stocking_dict() -> Dictionary:
	var cfg := AppServices.tank_config()
	if cfg == null:
		return {}
	if cfg.tank_preset == "custom":
		return {
			"glassdart": int(cfg.custom_glassdart_count),
			"mudsifter": int(cfg.custom_mudsifter_count),
			"betta": 1,
			"shrimp": int(cfg.custom_shrimp_count),
		}
	return cfg.current_tank_preset().get("stocking", {})


# Template stocking scales with tank size (TankSizing); hand-set custom
# counts are the player's own numbers and stay exact.
func _stocking_fill_scale() -> float:
	var cfg := AppServices.tank_config()
	if cfg == null or cfg.tank_preset == "custom":
		return 1.0
	return TankSizing.stocking_scale(cfg)


func _stocking_shrimp_count() -> int:
	var stocking: Dictionary = _current_stocking_dict()
	if not stocking.has("shrimp"):
		return 0
	return maxi(0, TankSizing.scale_count(int(stocking["shrimp"]), _stocking_fill_scale()))


func _spawn_initial_fish() -> void:
	# Read the preset's "stocking" dict (species_name -> count) then look up
	# each species' genome template in TankConfig.SPECIES_LIBRARY. New species
	# added to the library appear automatically; no code change here required.
	var cfg := AppServices.tank_config()
	var stocking: Dictionary = {}
	if cfg != null:
		if cfg.tank_preset == "custom":
			# Custom preset honors the legacy hand-set counts on TankConfig.
			# (Custom UI hasn't yet been expanded to all species; users who
			# want the new fish should pick one of the preset mixes.)
			stocking = {
				"glassdart": int(cfg.custom_glassdart_count),
				"mudsifter": int(cfg.custom_mudsifter_count),
				"betta": 1,
			}
		else:
			var preset: Dictionary = cfg.current_tank_preset()
			stocking = resolve_stocking_fallbacks(preset)
	if stocking.is_empty():
		stocking = {"glassdart": 14, "mudsifter": 5, "betta": 1}

	var stock_scale: float = _stocking_fill_scale()
	var phenotype_mult: float = _initial_phenotype_spread()
	# Each fish builds ~30-50 voxel MeshInstance3Ds (more with the new
	# body_shape additions). Spawning all in one frame hammered Metal -
	# we yield every 4 fish so the GPU command buffer can flush.
	var _fish_built: int = 0
	for species_name in stocking.keys():
		# Shrimp + any non-fish key is handled separately.
		if species_name == "shrimp":
			continue
		# Groups scale with the tank against the size the template was
		# authored at (TankSizing); singles and pairs stay as authored.
		var count: int = TankSizing.scale_count(int(stocking[species_name]), stock_scale)
		if count <= 0:
			continue
		var entry: Dictionary = TankConfig.SPECIES_LIBRARY.get(species_name, {})
		if entry.is_empty():
			push_warning("[walstad_loom] unknown species in stocking: " + species_name)
			continue
		var template: Dictionary = entry.get("genome", {})
		for i in count:
			var g: Dictionary = template.duplicate(true)
			g["sex"] = i % 2
			# Jitter lifespan so the cohort doesn't synchronise its die-off.
			g["max_age_s"] = float(g.get("max_age_s", 240.0)) + randf_range(-30, 30)
			# Founding phenotype spread - varies by preset.
			_apply_initial_phenotype_spread(g, phenotype_mult)
			_apply_founding_cohort_spread(g, i, count)
			_spawn_fish_at(g, _sample_fish_spawn_pos(g))
			_fish_built += 1
			if _fish_built % 4 == 0:
				await get_tree().process_frame


var _light_fixture_root: Node3D = null
var _light_fixture_spots: Array[SpotLight3D] = []
var _fixture_emit_mats: Array[ShaderMaterial] = []
var _hood_fixture_emit_mats: Array[ShaderMaterial] = []
var _sphere_fill_light: OmniLight3D = null
var _god_ray_materials: Array[ShaderMaterial] = []
var _fixture_config_key: Array = []
var _fixture_placement_key: Array = []


# Structural light changes rebuild just the small lamp, never the ecosystem.
# Aim drags reuse the current geometry. Presets now change the actual fixture.
func _fixture_key(cfg: Node) -> Array:
	return [cfg.light_fixture, cfg.light_height, cfg.light_size,
		cfg.spot_angle_deg, cfg.spot_attenuation, cfg.spot_tilt_deg, cfg.spot_yaw_deg]


func _refresh_light_fixture_from_config() -> void:
	if _cfg_node == null:
		return
	var key: Array = _fixture_key(_cfg_node)
	if key != _fixture_config_key:
		if is_instance_valid(_light_fixture_root):
			remove_child(_light_fixture_root)
			_light_fixture_root.queue_free()
		_light_fixture_spots.clear()
		if is_instance_valid(_sphere_fill_light):
			remove_child(_sphere_fill_light)
			_sphere_fill_light.queue_free()
		_sphere_fill_light = null
		_build_light_fixture()
	var placement: Array = [_cfg_node.spot_offset_x, _cfg_node.spot_offset_z,
		_cfg_node.spot_aim_x, _cfg_node.spot_aim_z]
	if placement != _fixture_placement_key:
		set_light_placement(float(placement[0]), float(placement[1]),
			float(placement[2]), float(placement[3]))
		_fixture_placement_key = placement


func _build_light_fixture() -> void:
	# Build a visible voxel fixture above the tank with SpotLight3Ds inside.
	# "bar" type: long horizontal box of dark voxels with light-colored
	#   emissive panels underneath. Multiple SpotLights spaced along it.
	# "spotlight" type: single circular pendant with one SpotLight.
	var cfg := AppServices.tank_config()
	var fixture_type: String = "bar"
	var height_above: float = 1.4
	var size_frac: float = 0.75
	# Aimable spot rig (scripts/lighting_rig.gd). Each of these defaults to
	# "inherit", so a fixture keeps its own hand-tuned cone until a lighting
	# preset deliberately overrides it.
	var rig_angle: float = LightingRig.INHERIT
	var rig_atten: float = LightingRig.INHERIT
	var rig_off_x: float = 0.0
	var rig_off_z: float = 0.0
	var rig_tilt: float = 0.0
	var rig_yaw: float = 0.0
	var rig_aim_x: float = LightingRig.AIM_OFF
	var rig_aim_z: float = LightingRig.AIM_OFF
	if cfg != null:
		fixture_type = String(cfg.light_fixture)
		height_above = float(cfg.light_height)
		size_frac = float(cfg.light_size)
		rig_angle = float(cfg.spot_angle_deg)
		rig_atten = float(cfg.spot_attenuation)
		rig_off_x = float(cfg.spot_offset_x)
		rig_off_z = float(cfg.spot_offset_z)
		rig_tilt = float(cfg.spot_tilt_deg)
		rig_yaw = float(cfg.spot_yaw_deg)
		rig_aim_x = float(cfg.spot_aim_x)
		rig_aim_z = float(cfg.spot_aim_z)

	if cfg != null:
		_fixture_config_key = _fixture_key(cfg)
		_fixture_placement_key = [cfg.spot_offset_x, cfg.spot_offset_z, cfg.spot_aim_x, cfg.spot_aim_z]
	_god_ray_materials.clear()
	_fixture_emit_mats.clear()
	var hooded: bool = int(_vessel_style()) == 6

	_light_fixture_root = Node3D.new()
	_light_fixture_root.name = "LightFixture"
	add_child(_light_fixture_root)

	if fixture_type == "gooseneck":
		# REAL_TANK_FIDELITY #152-153 - clip-on rim clamp + flexible arm +
		# hard-edged light pool.
		#
		# The ROOT rides the HEAD, not the clamp. A gooseneck moves by
		# bending its neck while the clamp stays bitten to the rim, so the
		# head is the thing that moves and everything else is rebuilt to
		# reach it. Parenting the root to the clamp instead is what made
		# dragging the lamp carry its clamp out over the open water with
		# the cable trailing off into the room.
		_light_fixture_root.position = _light_head_target(
			fixture_type, height_above, rig_off_x, rig_off_z)
		var head_emit := _register_fixture_emit(
			VoxelMat.make_emissive(Color(1.65, 1.55, 1.35)))
		var clamp_mat := VoxelMat.make(Color8(32, 34, 38))
		# Lamp head, at the root's own origin.
		_add_cube(_light_fixture_root, Vector3.ZERO,
			Vector3(0.42, 0.18, 0.42), clamp_mat)
		_add_cube(_light_fixture_root, Vector3(0.0, -0.12, 0.0),
			Vector3(0.32, 0.05, 0.32), head_emit)
		var spot := SpotLight3D.new()
		spot.name = "LampSpot"
		spot.position = Vector3(0.0, -0.2, 0.0)
		spot.rotation_degrees = Vector3(-78 + rig_tilt, -18 + rig_yaw, 0)
		spot.set_meta(LIGHT_BASE_ROT, spot.rotation_degrees)
		var goose: Dictionary = LightingRig.fixture_beam("gooseneck")
		spot.spot_range = TANK_HEIGHT + height_above + float(goose["spot_range_extra"])
		spot.spot_angle = LightingRig.resolve_angle(rig_angle,
			float(goose["spot_angle"]))
		spot.spot_attenuation = LightingRig.resolve_attenuation(rig_atten,
			float(goose["spot_attenuation"]))
		spot.shadow_enabled = false
		_light_fixture_root.add_child(spot)
		_light_fixture_spots.append(spot)
		_rebuild_gooseneck()
		_reaim_light_spots(rig_aim_x, rig_aim_z)
		if TANK_SHAPE == "sphere":
			_apply_sphere_aquarium_lighting()
		if cfg != null:
			_add_god_ray_beam(_light_fixture_root, spot, spot.spot_angle)
		_merge_hood_fixture_emit_mats()
		return

	if hooded:
		_light_fixture_root.position = Vector3(0.0, _hood_cavity_y(), -TANK_HALF_D * 0.05)
	else:
		_light_fixture_root.position = _light_head_target(
			fixture_type, height_above, rig_off_x, rig_off_z)

	var dark := VoxelMat.make(Color8(28, 28, 32))
	var panel := VoxelMat.make(Color8(255, 248, 228))   # warm panel face
	var panel_emit := _register_fixture_emit(VoxelMat.make_emissive(Color(1.55, 1.42, 1.12)))

	if fixture_type == "spotlight":
		var radius: float = size_frac * TANK_HALF_W * 0.5
		# Center body (square-ish pendant).
		_add_cube(_light_fixture_root, Vector3(0, 0.0, 0),
			Vector3(radius * 1.2, 0.25, radius * 1.2), dark)
		# Light-emitting panel face on the underside.
		_add_cube(_light_fixture_root, Vector3(0, -0.15, 0),
			Vector3(radius * 1.0, 0.04, radius * 1.0), panel_emit)
		# Add a glow ring around the panel.
		for ang_idx in 8:
			var ang: float = (ang_idx / 8.0) * TAU
			_add_cube(_light_fixture_root, Vector3(cos(ang) * radius * 0.7, -0.12, sin(ang) * radius * 0.7),
				Vector3(0.12, 0.04, 0.12), panel)
		# Cord up to the ceiling (just for grounding the eye).
		_add_cube(_light_fixture_root, Vector3(0, 0.4, 0),
			Vector3(0.06, 0.6, 0.06), dark)
		# Single SpotLight pointing down.
		var spot := SpotLight3D.new()
		spot.position = Vector3(0, -0.2, 0)
		spot.rotation_degrees = LightingRig.aim_rotation_deg(rig_tilt, rig_yaw)
		spot.set_meta(LIGHT_BASE_ROT, spot.rotation_degrees)
		var spot_row: Dictionary = LightingRig.fixture_beam("spotlight")
		var sphere: bool = TANK_SHAPE == "sphere"
		spot.spot_range = TANK_HEIGHT + height_above + float(spot_row["spot_range_extra"])
		spot.spot_angle = LightingRig.resolve_angle(rig_angle,
			LightingRig.fixture_default_angle("spotlight", sphere))
		spot.spot_attenuation = LightingRig.resolve_attenuation(rig_atten,
			LightingRig.fixture_default_attenuation("spotlight", sphere))
		spot.shadow_enabled = false
		_light_fixture_root.add_child(spot)
		_light_fixture_spots.append(spot)
		_reaim_light_spots(rig_aim_x, rig_aim_z)

		if cfg != null:
			_add_god_ray_beam(_light_fixture_root, spot, spot.spot_angle)
	else:
		# Bar - long thin housing across the tank width.
		var bar_length: float = size_frac * TANK_HALF_W * 2.0
		var bar_width: float = minf(0.8, TANK_HALF_D * 0.3)
		if hooded:
			bar_length *= 0.82
			bar_width = minf(bar_width, 0.55)
		# Main bar body.
		_add_cube(_light_fixture_root, Vector3(0, 0.0, 0),
			Vector3(bar_length, 0.22, bar_width), dark)
		# End caps (slightly raised).
		_add_cube(_light_fixture_root, Vector3(bar_length * 0.5, 0.05, 0),
			Vector3(0.18, 0.32, bar_width * 1.1), dark)
		_add_cube(_light_fixture_root, Vector3(-bar_length * 0.5, 0.05, 0),
			Vector3(0.18, 0.32, bar_width * 1.1), dark)
		# Emissive panel running along the underside.
		_add_cube(_light_fixture_root, Vector3(0, -0.13, 0),
			Vector3(bar_length * 0.9, 0.05, bar_width * 0.65), panel_emit)
		# Fixture bloom — overbright pixel where beam meets housing.
		_add_cube(_light_fixture_root, Vector3(0, -0.17, 0),
			Vector3(bar_length * 0.12, 0.03, bar_width * 0.2),
			_register_fixture_emit(VoxelMat.make_emissive(Color(1.28, 1.24, 1.05))))
		_add_cube(_light_fixture_root, Vector3(0, -0.2, 0),
			Vector3(bar_length * 0.42, 0.02, bar_width * 0.55),
			_register_fixture_emit(VoxelMat.make_emissive(Color(0.62, 0.58, 0.46))))
		if not hooded:
			# Suspension cords at both ends.
			_add_cube(_light_fixture_root, Vector3(bar_length * 0.35, 0.4, 0),
				Vector3(0.05, 0.6, 0.05), dark)
			_add_cube(_light_fixture_root, Vector3(-bar_length * 0.35, 0.4, 0),
				Vector3(0.05, 0.6, 0.05), dark)
		# Multiple SpotLights spaced along the bar for even illumination.
		var bar_row: Dictionary = LightingRig.fixture_beam("bar")
		var n_spots: int = int(bar_row.get("spot_count", 4))
		for i in n_spots:
			var t: float = float(i + 0.5) / float(n_spots)
			t = clampf(t + (_ray_unit(i + 3) - 0.5) * 0.18, 0.08, 0.92)
			var sx: float = -bar_length * 0.45 + t * bar_length * 0.9
			var spot := SpotLight3D.new()
			spot.position = Vector3(sx, -0.2, 0)
			spot.rotation_degrees = Vector3(-90, 0, 0)
			spot.spot_range = TANK_HEIGHT + height_above + float(bar_row["spot_range_extra"])
			spot.spot_angle = LightingRig.resolve_angle(rig_angle,
				LightingRig.fixture_default_angle("bar", TANK_SHAPE == "sphere"))
			spot.spot_attenuation = LightingRig.resolve_attenuation(rig_atten,
				float(bar_row["spot_attenuation"]))
			spot.shadow_enabled = false
			spot.set_meta(LIGHT_BASE_ROT, spot.rotation_degrees)
			_light_fixture_root.add_child(spot)
			_light_fixture_spots.append(spot)
		# The bar honours the aim too (it used to ignore it at build, so a
		# dragged bar flipped back to straight-down shafts on reload), and
		# its spots re-aim PARALLEL - see _reaim_light_spots.
		_reaim_light_spots(rig_aim_x, rig_aim_z)
		if cfg != null and not _light_fixture_spots.is_empty():
			_add_god_ray_beam(_light_fixture_root,
				_light_fixture_spots[0], _light_fixture_spots[0].spot_angle)

	if TANK_SHAPE == "sphere":
		_apply_sphere_aquarium_lighting()

	_merge_hood_fixture_emit_mats()


func _merge_hood_fixture_emit_mats() -> void:
	for hood_emit in _hood_fixture_emit_mats:
		if hood_emit != null:
			_fixture_emit_mats.append(hood_emit)


func _register_fixture_emit(mat: ShaderMaterial) -> ShaderMaterial:
	if mat != null:
		_fixture_emit_mats.append(mat)
	return mat


func _sync_fixture_housing_glow(active: bool, energy: float, col: Color,
		dl: float, deep_night: float) -> void:
	if _fixture_emit_mats.is_empty():
		return
	var day_read: float = clampf(0.22 + dl * energy * 1.05, 0.0, 1.35)
	var night_read: float = clampf(energy * 1.55, 0.0, 1.45) if active else 0.06
	var brightness: float = lerpf(day_read, night_read, deep_night)
	if not active:
		brightness = 0.05
		if _lamp_afterglow > 0.01:
			brightness = maxf(brightness, 0.62 * _lamp_afterglow / 2.0)
	elif active:
		brightness = maxf(brightness, 1.05)
	if _light_highlight_on:
		# Lift rather than recolour, so a highlighted lamp still reads as
		# that lamp. Floored so hovering an OFF fixture still shows.
		brightness = maxf(brightness * LIGHT_HIGHLIGHT_BOOST, 0.55)
	var base := Color(1.22, 1.16, 0.98)
	var bloom := Color(1.28, 1.24, 1.05)
	for i in _fixture_emit_mats.size():
		var mat: ShaderMaterial = _fixture_emit_mats[i]
		if not is_instance_valid(mat):
			continue
		var src: Color = base if i == 0 else bloom
		var tinted := Color(col.r * src.r, col.g * src.g, col.b * src.b)
		mat.set_shader_parameter("albedo", Color(
			tinted.r * brightness,
			tinted.g * brightness,
			tinted.b * brightness))


# Moonlight + 2 accent point lights. All optional; created lazily the first
# time the user toggles them on. deep_night gates the moonlight ramp so it
# only adds its tint when the sun is actually below the horizon.
func _accent_tint(cfg2: Node, which: int, deep_night: float) -> Color:
	var warm := Color(1.0, 0.72, 0.42)
	var cool := Color(0.55, 0.78, 1.0)
	var tint: Color = warm if which == 1 else cool
	if cfg2 != null:
		tint = cfg2.accent1_color if which == 1 else cfg2.accent2_color
	if cfg2 != null and String(cfg2.lighting_preset) == "aurora" and deep_night > 0.3:
		var drift: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.00015)
		var green := Color(0.45, 0.95, 0.62)
		var violet := Color(0.62, 0.38, 0.95)
		tint = green.lerp(violet, drift if which == 1 else 1.0 - drift)
	return tint


func _stir_full_moon() -> void:
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - int(get_meta("_moon_stir_ms", 0)) < 4000:
		return
	set_meta("_moon_stir_ms", now_ms)
	if sim == null:
		return
	var stirred: int = 0
	for f in sim.fish:
		if stirred >= 3:
			break
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		f._interest_target = Vector3(0.0, WATER_HEIGHT * 0.55, 0.0)
		f._interest_remaining = 2.2
		stirred += 1


func _moon_phase_01() -> float:
	var day: float = Time.get_unix_time_from_system() / 86400.0
	if sim != null and sim.get("tank_age_hours") != null:
		day = float(sim.tank_age_hours) / 24.0
	return fposmod(day / 29.53, 1.0)


func _sync_fluoro_gain(cfg2: Node, fixture_color: Color, deep_night: float) -> void:
	var blue_share: float = clampf(
		fixture_color.b - maxf(fixture_color.r, fixture_color.g), 0.0, 1.0)
	var spectrum: float = 0.5
	var preset: String = ""
	var look_name: String = "pixel"
	if cfg2 != null:
		spectrum = clampf(float(cfg2.light_spectrum), 0.0, 1.0)
		preset = String(cfg2.lighting_preset)
		look_name = String(cfg2.render_look)
	var cool: float = clampf((0.36 - spectrum) / 0.36, 0.0, 1.0)
	var gain: float = maxf(blue_share * 1.7, cool * 0.9)
	if preset == "deep_blue":
		gain = maxf(gain, 1.0)
	if look_name == "lantern":
		gain = maxf(gain, 1.55)
	var moon_energy: float = 0.0
	if is_instance_valid(_moonlight):
		moon_energy = _moonlight.light_energy
	if deep_night > 0.4 and moon_energy > 0.02:
		gain = maxf(gain, 0.28 + moon_energy * 0.35)
	if gain > 0.55:
		gain = minf(gain * 1.15, 1.7)
	RenderingServer.global_shader_parameter_set("iaq_fluoro_gain", gain)


func _tick_lamp_fade(dt: float, on: bool) -> void:
	if on:
		_lamp_cool_t = 0.0
		_lamp_afterglow = 0.0
		_lamp_was_on = true
		return
	if _lamp_was_on:
		_lamp_afterglow = 2.0
		_lamp_was_on = false
	_lamp_cool_t = minf(_lamp_cool_t + dt, 20.0)
	_lamp_afterglow = maxf(_lamp_afterglow - dt, 0.0)


func _update_accent_lights(cfg2: Node, deep_night: float, master_on: bool) -> void:
	# Moonlight — fades in past deep_night > 0.4 so dusk doesn't get a double-source feel.
	var moon_on: bool = master_on and cfg2 != null \
		and bool(cfg2.moonlight_enabled) and deep_night > 0.05
	if moon_on:
		if _moonlight == null:
			_moonlight = DirectionalLight3D.new()
			_moonlight.name = "Moonlight"
			_moonlight.shadow_enabled = false
			add_child(_moonlight)
		_moonlight.visible = true
		var moon_ramp: float = smoothstep(0.05, 0.85, deep_night)
		var phase: float = _moon_phase_01()
		var calendar_on: bool = SaveHelpers._flag(cfg2.get("calendar_enabled"), false)
		var illum: float = WorldAtmosphere.moon_illumination(phase, calendar_on)
		# VISUAL_TRUTH_500 #073 — cool narrow pool; directional stays faint outside it.
		_moonlight.light_color = cfg2.moonlight_color.lerp(Color(0.58, 0.72, 0.98), 0.62)
		_moonlight.rotation = Vector3(deg_to_rad(-62.0), deg_to_rad(-14.0), 0.0)
		_moonlight.light_energy = float(cfg2.moonlight_intensity) * moon_ramp * illum * 0.68
		if calendar_on and WorldAtmosphere.is_full_moon(phase) and sim != null:
			_stir_full_moon()
		var drift: float = Time.get_unix_time_from_system()
		var pool_xz := Vector2(
			sin(drift * 0.018) * TANK_HALF_W * 0.34,
			cos(drift * 0.014) * TANK_HALF_D * 0.28)
		var pool_amt: float = clampf(_moonlight.light_energy * 2.35 + moon_ramp * 0.18, 0.0, 1.0)
		VoxelMat.set_moon_pool(pool_xz, pool_amt)
	elif _moonlight != null:
		_moonlight.visible = false
		VoxelMat.set_moon_pool(Vector2.ZERO, 0.0)

	# Accent point lights — independent, always on (no day/night gate) so the
	# user can use them as plant-tank stage lighting that runs 24/7.
	_apply_accent(_accent1_light, "Accent1",
		Vector3(-TANK_HALF_W * 0.55, SUBSTRATE_DEPTH + (WATER_HEIGHT - SUBSTRATE_DEPTH) * 0.55, TANK_HALF_D * 0.55),
		cfg2 != null and master_on and bool(cfg2.accent1_enabled),
		float(cfg2.accent1_intensity) if cfg2 != null else 0.6,
		_accent_tint(cfg2, 1, deep_night),
		1)
	_apply_accent(_accent2_light, "Accent2",
		Vector3(TANK_HALF_W * 0.55, SUBSTRATE_DEPTH + (WATER_HEIGHT - SUBSTRATE_DEPTH) * 0.55, -TANK_HALF_D * 0.55),
		cfg2 != null and master_on and bool(cfg2.accent2_enabled),
		float(cfg2.accent2_intensity) if cfg2 != null else 0.6,
		_accent_tint(cfg2, 2, deep_night),
		2)
	# REAL_TANK_FIDELITY #164/#165 — warm rear backlight for jungle translucency.
	var bl_on: bool = cfg2 != null and master_on and SaveHelpers._flag(cfg2.get("backlight_enabled"), false)
	if bl_on:
		if _backlight == null or not is_instance_valid(_backlight):
			_backlight = OmniLight3D.new()
			_backlight.name = "TankBacklight"
			_backlight.shadow_enabled = false
			add_child(_backlight)
		_backlight.visible = true
		_backlight.light_color = cfg2.backlight_color if cfg2.get("backlight_color") is Color \
			else Color(1.0, 0.62, 0.28)
		_backlight.light_energy = float(cfg2.get("backlight_intensity")) * 1.15
		_backlight.omni_range = maxf(TANK_HALF_W, TANK_HALF_D) * 2.4 + TANK_HEIGHT * 0.8
		_backlight.omni_attenuation = 1.35
		_backlight.position = Vector3(0.0,
			SUBSTRATE_DEPTH + (WATER_HEIGHT - SUBSTRATE_DEPTH) * 0.55,
			-TANK_HALF_D - 0.85)
	elif _backlight != null and is_instance_valid(_backlight):
		_backlight.visible = false
	_push_backlight_globals(bl_on)
	var moon_dir := Vector3.UP
	var moon_energy: float = 0.0
	if moon_on and is_instance_valid(_moonlight):
		moon_dir = _moonlight.global_basis.z.normalized() if _moonlight.is_inside_tree() \
			else _moonlight.basis.z.normalized()
		moon_energy = _moonlight.light_energy * 0.78
	RenderingServer.global_shader_parameter_set("iaq_moon_light",
		Vector4(moon_dir.x, moon_dir.y, moon_dir.z, moon_energy))
	var moon_src: Color = cfg2.moonlight_color if cfg2 != null else Color.WHITE
	var moon_color: Vector3 = LightingRig.linear_light_rgb(moon_src.lerp(Color(0.55, 0.66, 0.86), 0.58))
	RenderingServer.global_shader_parameter_set("iaq_moon_tint",
		Vector4(moon_color.x, moon_color.y, moon_color.z, 0.0))


# Every tank shader is unshaded, so the OmniLight above lights nothing on its
# own. The shaders read the lamp from two globals instead (contract, shared by
# foliage_light / backlight / water includes):
#   iaq_backlight      = (x, y, z, energy)       energy 0 = off
#   iaq_backlight_tint = (r, g, b, falloff k)    att = energy / (1 + k d^2)
# k is picked from the lamp's range so attenuation reaches 0.5 at half range
# and 0.2 at the far edge - the same reach the OmniLight was given.
func _push_backlight_globals(on: bool) -> void:
	if not on or _backlight == null or not is_instance_valid(_backlight):
		RenderingServer.global_shader_parameter_set("iaq_backlight", Vector4.ZERO)
		return
	var p: Vector3 = _backlight.global_position if _backlight.is_inside_tree() \
		else _backlight.position
	var energy: float = LightingRig.backlight_energy(_backlight.light_energy)
	RenderingServer.global_shader_parameter_set("iaq_backlight",
		Vector4(p.x, p.y, p.z, energy))
	var c: Vector3 = LightingRig.linear_light_rgb(_backlight.light_color)
	RenderingServer.global_shader_parameter_set("iaq_backlight_tint",
		Vector4(c.x, c.y, c.z, LightingRig.backlight_falloff(_backlight.omni_range)))


func _apply_accent(existing: OmniLight3D, light_name: String, pos: Vector3,
		on: bool, intensity: float, color: Color, slot: int) -> void:
	var global_name: String = "iaq_accent%d" % slot
	if not on:
		if existing != null and is_instance_valid(existing):
			existing.visible = false
		RenderingServer.global_shader_parameter_set(global_name, Vector4.ZERO)
		return
	var node: OmniLight3D = existing
	if node == null:
		node = OmniLight3D.new()
		node.name = light_name
		node.position = pos
		node.omni_range = maxf(2.0, maxf(TANK_HALF_W, TANK_HALF_D) * 1.1)
		node.omni_attenuation = 1.2
		node.shadow_enabled = false
		add_child(node)
		if slot == 1:
			_accent1_light = node
		else:
			_accent2_light = node
	node.visible = true
	node.light_color = color
	node.light_energy = intensity * 1.4
	var p: Vector3 = node.global_position if node.is_inside_tree() else node.position
	RenderingServer.global_shader_parameter_set(global_name,
		Vector4(p.x, p.y, p.z, maxf(0.0, intensity)))
	var rgb: Vector3 = LightingRig.linear_light_rgb(color)
	RenderingServer.global_shader_parameter_set(global_name + "_tint",
		Vector4(rgb.x, rgb.y, rgb.z, 4.0 / (node.omni_range * node.omni_range)))


func _apply_sphere_aquarium_lighting() -> void:
	# Fixture builders choose broader bowl defaults before creating the shaft.
	# Preserve explicit cone/attenuation controls: widening the native lights
	# afterwards left their analytic exposure and visible shafts inconsistent.
	# Soft omni fill at mid-water — reads as light bouncing in the curved glass.
	_sphere_fill_light = OmniLight3D.new()
	_sphere_fill_light.name = "SphereFill"
	_sphere_fill_light.position = Vector3(0, SUBSTRATE_DEPTH + (WATER_HEIGHT - SUBSTRATE_DEPTH) * 0.52, 0)
	_sphere_fill_light.omni_range = _footprint().effective_radius(0.2) * 2.2 + WATER_HEIGHT * 0.35
	_sphere_fill_light.omni_attenuation = 1.1
	_sphere_fill_light.shadow_enabled = false
	_sphere_fill_light.light_energy = 0.12
	_sphere_fill_light.light_color = Color(0.92, 0.96, 1.0)
	add_child(_sphere_fill_light)


# Push the live spot into the shader globals that the unshaded voxel and
# foliage shaders read. Without this the lamp lights the water volume but
# not the plants standing in it - see shaders/beam_cone.gdshaderinc.
var _plant_light_cached: bool = false
var _plant_solar_light: float = 1.0
var _plant_fixture_light: float = 0.0
var _plant_light_origin := Vector3.ZERO
var _plant_light_axis := Vector3.ZERO
var _plant_light_dir := Vector3.DOWN
var _plant_light_cone := Vector4.ZERO
var _plant_light_falloff := Vector4.ZERO
var _plant_light_penumbra := Vector2(0.06, 0.18)


func _fixture_falloff(spot: SpotLight3D, axis: Vector3) -> Vector4:
	var reference: float = maxf(TANK_HEIGHT - SUBSTRATE_DEPTH + 1.1, 0.5)
	return Vector4(reference, 0.25, clampf(spot.spot_attenuation, 0.1, 8.0), axis.length())


func _cache_plant_light(dl: float, cfg: Node) -> void:
	_plant_light_cached = true
	_plant_solar_light = 0.0
	_plant_fixture_light = 0.0
	if cfg != null and not bool(cfg.light_master_enabled):
		return
	_plant_solar_light = clampf(dl, 0.0, 1.0)
	if cfg != null:
		_plant_solar_light *= maxf(0.0, float(cfg.global_intensity)) * 2.0 \
			* (1.0 - clampf(float(cfg.room_darkness), 0.0, 1.0))
	var positions: Array = []
	var first: SpotLight3D = null
	for spot in _light_fixture_spots:
		if not is_instance_valid(spot):
			continue
		positions.append(spot.global_position if spot.is_inside_tree() else spot.position)
		if first == null:
			first = spot
	if first == null:
		return
	var segment: Dictionary = LightingRig.beam_segment(positions)
	_plant_light_origin = segment["origin"]
	_plant_light_axis = segment["axis"]
	_plant_light_dir = LightingRig.spot_forward(first)
	var kind: String = "bar"
	if cfg != null:
		kind = String(cfg.light_fixture)
	_plant_light_penumbra = LightingRig.beam_penumbra_vec(kind)
	_plant_light_cone = _shaped_cone(first, 1.0)
	_plant_light_falloff = _fixture_falloff(first, _plant_light_axis)
	_plant_fixture_light = LightingRig.fixture_output(cfg, dl) * 2.0


# Relative incident light, BEFORE the existing water/floater/canopy shading.
# This is a calibrated game-scale exposure, not a measurement in physical PAR.
func irradiance_at(pos: Vector3) -> float:
	if not _plant_light_cached:
		return SimGate.irradiance(sim, 1.0)
	var fixture: float = 0.0
	if _plant_fixture_light > 0.0:
		fixture = _plant_fixture_light * LightingRig.beam_coverage(pos,
			_plant_light_origin, _plant_light_axis, _plant_light_dir,
			_plant_light_cone, _plant_light_falloff,
			_plant_light_penumbra.x, _plant_light_penumbra.y)
	return clampf(maxf(_plant_solar_light, fixture), 0.0, 1.5)


# VISUAL_TRUTH #085 — murky water weakens substrate blob shadows.
func _push_substrate_shadow_clarity() -> void:
	if _water_material_ref == null:
		return
	var turb: float = float(_water_material_ref.get_shader_parameter("turbidity_haze"))
	var aerial: float = float(_water_material_ref.get_shader_parameter("aerial_haze"))
	var bloom_h: float = float(_water_material_ref.get_shader_parameter("bacterial_bloom"))
	var murk: float = clampf(turb + aerial * 0.42 + bloom_h * 0.28, 0.0, 1.0)
	var clarity: float = lerpf(1.0, 0.18, murk)
	VoxelMat.update_substrate_shadow_clarity(clarity)
	_each_substrate_opaque_material(func(mat: ShaderMaterial) -> void:
		mat.set_shader_parameter("shadow_clarity", clarity))


func _sync_moon_night_water(moon_scotopic: float, fixture_active: bool) -> void:
	if _water_material_ref == null:
		return
	if moon_scotopic <= 0.001 or fixture_active:
		return
	var wash: float = clampf(moon_scotopic * 1.18, 0.0, 1.0)
	_water_material_ref.set_shader_parameter("moonlight", wash)
	_water_material_ref.set_shader_parameter("surface_reflection",
		clampf(0.12 + moon_scotopic * 0.22, 0.0, 0.42))


# Glass is a receiving interface, independent of whether caustics changed.
func _sync_glass_lighting(dl: float, fixture: float, deep_night: float,
		master_on: bool, tank_lights_on: bool = true, room_only_day: bool = false) -> void:
	if _glass_material_ref == null:
		return
	var daylight_energy: float = dl
	if _cfg_node != null:
		daylight_energy *= float(_cfg_node.global_intensity) * 2.0 \
			* (1.0 - clampf(float(_cfg_node.room_darkness), 0.0, 1.0))
	var moon: float = _moonlight.light_energy if is_instance_valid(_moonlight) \
		and _moonlight.visible else 0.0
	var tank_fixture_e: float = fixture if tank_lights_on else 0.0
	var light: float = clampf(maxf(daylight_energy, tank_fixture_e * 2.0) + moon * 0.22, 0.0, 1.5) \
		if master_on else 0.0
	var shape_id: float = 1.0 if TANK_SHAPE == "cylinder" else 2.0 if TANK_SHAPE == "sphere" else 0.0
	var glow: float = clampf(deep_night * tank_fixture_e * 2.0, 0.0, 1.5)
	var shape_band: float = (0.45 + dl * 0.35 + glow * 0.55) * light
	var reflection: float = (0.15 + dl * 0.12 + glow * 0.22) * light
	if room_only_day:
		shape_band *= lerpf(0.42, 0.68, clampf(dl, 0.0, 1.0))
		reflection = maxf(reflection, (0.34 + dl * 0.28) * light)
	var sparkle: float = glow * 0.9 * light
	var rim: float = (0.55 + glow * 0.35) * light
	if OS.get_name() == "macOS":
		reflection = maxf(reflection, (0.42 + dl * 0.12) * light)
		rim = maxf(rim, 0.72 * light)
		sparkle = maxf(sparkle, (0.12 + glow * 0.5) * light)
	var caustic: float = 0.0
	if _cfg_node == null or bool(_cfg_node.light_caustics):
		caustic = clampf(maxf(_last_caustic_intensity, 0.0) * 0.22, 0.0, 0.55)
	if not master_on:
		caustic = 0.0
	var user_refl := 1.0
	if _cfg_node != null:
		user_refl = clampf(float(_cfg_node.get("glass_reflection")), 0.0, 1.5)
	reflection *= user_refl
	var low_iron: float = 1.0 if _cfg_node != null and SaveHelpers._flag(_cfg_node.get("crystal_glass"), false) else 0.0
	var tier: float = float(_cfg_node.shader_perf_tier) if _cfg_node != null else 0.0
	var scratch: float = 0.0
	if sim != null:
		var age_days: float = float(sim.tank_age_s) / WaterChemistry.SIM_DAY_S
		if age_days > 45.0:
			scratch = clampf((age_days - 45.0) / 90.0, 0.0, 0.5)
	var overhead: float = 1.0 if _topdown_surface_active() else 0.0
	var yaw: float = 0.0
	var glass_cam := _find_tank_camera()
	if glass_cam != null:
		yaw = glass_cam.global_rotation.y
	var base_screen_refl: float = 0.1 if shape_id < 0.5 else 0.05
	var room_lit: float = 1.0
	var tank_on: float = 1.0 if master_on and tank_lights_on and fixture > 0.05 else 0.0
	if _cfg_node != null:
		room_lit = 1.0 - clampf(float(_cfg_node.room_darkness), 0.0, 1.0)
	# VISUAL_TRUTH #121 — dim room / deep night => stronger screen reflection.
	var room_scene_light: float = clampf(room_lit * dl + tank_on * 0.25, 0.0, 1.25)
	var night_reflect: float = clampf(deep_night * (1.0 - room_lit * 0.75) + (1.0 - room_lit) * 0.42, 0.0, 1.0)
	var screen_refl: float = base_screen_refl \
		* lerpf(0.16, 1.0, night_reflect) \
		* lerpf(1.0, 0.22, clampf(room_scene_light, 0.0, 1.0))
	if room_only_day:
		screen_refl = maxf(screen_refl, lerpf(0.46, 0.82, clampf(dl, 0.0, 1.0)))
	_glass_material_ref.set_shader_parameter("low_iron", low_iron)
	var acrylic: float = 1.0 if _cfg_node != null and SaveHelpers._flag(_cfg_node.get("acrylic_tank"), false) else 0.0
	_glass_material_ref.set_shader_parameter("acrylic", acrylic)
	if _vessel_style() == 6.0:
		_glass_material_ref.set_shader_parameter("condensation", 0.48)
	_glass_material_ref.set_shader_parameter("perf_tier", tier)
	_glass_material_ref.set_shader_parameter("scratch_strength", scratch)
	_glass_material_ref.set_shader_parameter("topdown_glass", overhead)
	_glass_material_ref.set_shader_parameter("camera_yaw", yaw)
	_glass_material_ref.set_shader_parameter("screen_reflection", screen_refl)
	var window_on: float = 0.0
	var keeper_on: float = 0.0
	if _cfg_node != null:
		var preset_name: String = String(_cfg_node.environment_preset)
		if preset_name.contains("window"):
			window_on = 1.0
			var sun := 0.0
			if sim != null:
				var phase: float = fposmod(float(sim.day_phase), 1.0)
				var rise: float = smoothstep(0.04, 0.16, phase)
				var fall: float = 1.0 - smoothstep(0.22, 0.36, phase)
				sun = rise * fall
			_glass_material_ref.set_shader_parameter("window_sun", sun)
		else:
			_glass_material_ref.set_shader_parameter("window_sun", 0.0)
		if SaveHelpers._flag(_cfg_node.get("keeper_reflection"), false):
			keeper_on = 1.0
	var flip: float = clampf(room_lit * (1.0 - tank_on * 0.9), 0.0, 1.0)
	_glass_material_ref.set_shader_parameter("room_lit", room_lit)
	_glass_material_ref.set_shader_parameter("tank_lit", tank_on)
	_glass_material_ref.set_shader_parameter("window_reflect", window_on)
	_glass_material_ref.set_shader_parameter("keeper_reflect", keeper_on)
	_glass_material_ref.set_shader_parameter("room_reflection_flip", flip)
	var changed: bool = absf(shape_id - _last_glass_shape_id) > 0.01 \
		or absf(shape_band - _last_glass_shape_band) > 0.005 \
		or absf(reflection - _last_glass_reflection) > 0.005 \
		or absf(sparkle - _last_glass_sparkle) > 0.005 \
		or absf(rim - _last_glass_rim) > 0.005 \
		or absf(WATER_HEIGHT - _last_glass_water_y) > 0.02 \
		or absf(caustic - _last_glass_caustic_band) > 0.005
	if not changed:
		return
	_last_glass_shape_id = shape_id
	_last_glass_shape_band = shape_band
	_last_glass_reflection = reflection
	_last_glass_sparkle = sparkle
	_last_glass_rim = rim
	_last_glass_water_y = WATER_HEIGHT
	_last_glass_caustic_band = caustic
	_glass_material_ref.set_shader_parameter("tank_shape_id", shape_id)
	_glass_material_ref.set_shader_parameter("shape_band", shape_band)
	_glass_material_ref.set_shader_parameter("reflection_strength", reflection)
	_glass_material_ref.set_shader_parameter("sparkle", sparkle)
	_glass_material_ref.set_shader_parameter("rim_chrome", rim)
	_glass_material_ref.set_shader_parameter("water_surface_y", WATER_HEIGHT)
	_glass_material_ref.set_shader_parameter("caustic_band", caustic)
	# HOLISTIC #055 — prism vs curved face-on veil (shader default is prism-safe).
	var veil: float = 0.05 if shape_id < 0.5 else 0.09
	if overhead > 0.5:
		veil = 0.02
	_glass_material_ref.set_shader_parameter("face_veil", veil)
	_glass_material_ref.set_shader_parameter("corner_ghost",
		0.28 if shape_id < 0.5 else 0.12)


func _sync_light_beam_visibility(on: bool, color: Color = Color.WHITE) -> void:
	if not is_instance_valid(_light_fixture_root):
		return
	for child in _light_fixture_root.get_children():
		if not child.has_meta(BEAM_MOTES_META):
			continue
		child.visible = on
		var motes: GPUParticles3D = child.get_meta(BEAM_MOTES_META)
		if is_instance_valid(motes):
			motes.visible = on
			motes.emitting = on
			if motes.draw_pass_1 != null and motes.draw_pass_1.material is ShaderMaterial:
				var mote_mat: ShaderMaterial = motes.draw_pass_1.material
				mote_mat.set_shader_parameter("bubble_color", Color(color.r, color.g, color.b, 0.38))
				mote_mat.set_shader_parameter("o2_tint", 0.0)
				mote_mat.set_shader_parameter("highlight", 0.12)


var _fixture_shader_color := Color(1.0, 0.95, 0.85)
var _fixture_shader_energy: float = 0.0
var _fixture_shader_darkness: float = 0.0
var _fixture_shader_active: bool = false


# The tank as the room's light source: ambient split between water and room,
# and the glow the lit tank throws onto the desk and wall (LightingRig.tank_light).
func _sync_tank_glow_globals(fixture_color: Color, fixture_energy: float,
		darkness: float, active: bool) -> void:
	var glow: float = 0.0
	if _cfg_node != null:
		glow = float(_cfg_node.tank_glow)
	var hold: float = LightingRig.lamp_hold(active, fixture_energy)
	RenderingServer.global_shader_parameter_set("iaq_tank_box",
		LightingRig.tank_box(TANK_HALF_W, TANK_HALF_D, 0.0, WATER_HEIGHT))
	RenderingServer.global_shader_parameter_set("iaq_tank_light",
		LightingRig.tank_light(glow, hold, darkness))
	var glow_color: Color = fixture_color
	if _cfg_node != null:
		var preset_id: String = String(_cfg_node.get("water_preset"))
		var water_presets: Dictionary = TankConfig.WATER_PRESETS
		if water_presets.has(preset_id):
			var swatch: Variant = (water_presets[preset_id] as Dictionary).get("swatch", glow_color)
			if swatch is Color:
				glow_color = fixture_color.lerp(swatch, 0.55)
	var noon_wash: float = 1.0
	if sim != null and _cfg_node != null \
			and String(_cfg_node.environment_preset) == "sunny_window":
		var phase: float = fposmod(float(sim.day_phase), 1.0)
		if phase > 0.35 and phase < 0.65:
			noon_wash = 0.18
	var flicker: float = 0.94 + 0.06 * sin(_room_time_passed * 3.1)
	RenderingServer.global_shader_parameter_set("iaq_tank_glow",
		LightingRig.tank_glow(glow_color, fixture_energy * noon_wash * flicker, glow, hold))


func _shaped_cone(spot: SpotLight3D, energy: float) -> Vector4:
	var kind: String = "bar"
	var height: float = 1.4
	if _cfg_node != null:
		kind = String(_cfg_node.light_fixture)
		height = float(_cfg_node.light_height)
	return LightingRig.shaped_cone(kind, spot.spot_angle, spot.spot_range, height, energy)


func _sync_beam_cone_globals(fixture_color: Color, fixture_energy: float,
		darkness: float, active: bool) -> void:
	_fixture_shader_color = fixture_color
	_fixture_shader_energy = fixture_energy
	_fixture_shader_darkness = darkness
	_fixture_shader_active = active
	var shaping: float = 1.0
	if _cfg_node != null:
		shaping = float(_cfg_node.light_shaping)
	var tint: Vector4 = LightingRig.cone_tint(fixture_color, darkness, shaping)
	if _cfg_node != null:
		tint.w = maxf(tint.w, clampf(float(_cfg_node.ambient_floor), 0.0, 1.0))
		if not bool(_cfg_node.light_master_enabled):
			tint.w = 0.0
	RenderingServer.global_shader_parameter_set("iaq_beam_tint", tint)
	var spot: SpotLight3D = null
	var positions: Array = []
	for s in _light_fixture_spots:
		if is_instance_valid(s):
			if spot == null:
				spot = s
			positions.append(s.global_position)
	if spot == null or not active or fixture_energy <= 0.001:
		RenderingServer.global_shader_parameter_set(
			"iaq_beam_cone", Vector4(-1.0, -1.0, 30.0, 0.0))
		RenderingServer.global_shader_parameter_set(
			"iaq_beam_axis", Vector4(0.0, 0.0, 0.0, 0.0))
		RenderingServer.global_shader_parameter_set(
			"iaq_beam_penumbra", Vector2(0.06, 0.18))
		RenderingServer.global_shader_parameter_set("iaq_scatter_light", Vector4.ZERO)
		return
	# A bar is a segment, not its leftmost spot (VISUAL_DIRECTIONS #1).
	var seg: Dictionary = LightingRig.beam_segment(positions)
	var axis: Vector3 = seg["axis"]
	RenderingServer.global_shader_parameter_set("iaq_beam_falloff", _fixture_falloff(spot, axis))
	RenderingServer.global_shader_parameter_set(
		"iaq_beam_origin", seg["origin"])
	RenderingServer.global_shader_parameter_set(
		"iaq_beam_axis",
		Vector4(axis.x, axis.y, axis.z, 1.0 if bool(seg["is_line"]) else 0.0))
	var beam_fwd: Vector3 = LightingRig.spot_forward(spot)
	RenderingServer.global_shader_parameter_set("iaq_beam_dir", beam_fwd)
	FishVoxel.set_key_light_dir_world(beam_fwd)
	RenderingServer.global_shader_parameter_set(
		"iaq_beam_cone", _shaped_cone(spot, fixture_energy))
	var beam_kind: String = "bar"
	if _cfg_node != null:
		beam_kind = String(_cfg_node.light_fixture)
	RenderingServer.global_shader_parameter_set(
		"iaq_beam_penumbra", LightingRig.beam_penumbra_vec(beam_kind))
	var scatter: Vector4 = LightingRig.scatter_light(fixture_color, fixture_energy, shaping)
	var bed := Color(0.62, 0.48, 0.30)
	var cap_v: Variant = _active_substrate_profile.get("cap_color", null)
	if cap_v is Array and (cap_v as Array).size() >= 3:
		bed = Color8(int(cap_v[0]), int(cap_v[1]), int(cap_v[2]))
	var bounced := Color(scatter.x, scatter.y, scatter.z).lerp(bed, 0.22)
	RenderingServer.global_shader_parameter_set(
		"iaq_scatter_light", Vector4(bounced.r, bounced.g, bounced.b, scatter.w))


# --- Live light manipulation (see scripts/light_handle.gd) --------------
#
# Rebuilding the whole fixture on every mouse-move would be absurd, so a
# drag moves the existing nodes: the fixture root carries the visible lamp,
# the spots re-aim (in parallel) from its new position, and each existing
# shaft is re-fitted in place (_update_light_beams) - nothing is allocated.
# The drag itself lives in main.gd + light_handle.gd; this side only takes
# offsets and an aim through set_light_placement.

# Hover / grabbed affordance. The lamp is a small dark object in a dark
# room; without a visible response to the cursor there is no way to
# discover that it can be picked up at all.
var _light_highlight_on: bool = false
var _light_hover_ring: MeshInstance3D = null
var _lamp_cool_t: float = 20.0
var _lamp_afterglow: float = 0.0
var _lamp_was_on: bool = false


# Just a flag: _sync_fixture_housing_glow rewrites the emissive albedo every
# frame from the daylight curve, so anything written directly here would be
# clobbered on the next tick. The boost is applied inside that sync instead.
func camera_pitch_01() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 0.35
	return clampf(absf(cam.global_rotation.x) / 0.9, 0.0, 1.0)


func set_light_highlight(on: bool) -> void:
	_light_highlight_on = on
	if _light_fixture_root == null or not is_instance_valid(_light_fixture_root):
		return
	if _light_hover_ring == null or not is_instance_valid(_light_hover_ring):
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.28
		mesh.outer_radius = 0.40
		mesh.rings = 6
		mesh.ring_segments = 16
		var ring := MeshInstance3D.new()
		ring.name = "LightHoverRing"
		ring.mesh = mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.material_override = VoxelMat.make_emissive(Color(1.2, 1.08, 0.72))
		_light_fixture_root.add_child(ring)
		_light_hover_ring = ring
	_light_hover_ring.position = _light_spots_centre_local() + Vector3(0.0, -0.32, 0.0)
	_light_hover_ring.visible = on


const LIGHT_HIGHLIGHT_BOOST: float = 1.85


func light_fixture_head_world() -> Vector3:
	if _light_fixture_root == null or not is_instance_valid(_light_fixture_root):
		return Vector3.INF
	# The CENTRE of the fixture. The first spot is the left end of
	# a bar, so a handle drawn there jumped the bar half its length on grab.
	return _light_fixture_root.global_position + _light_spots_centre_local()


func light_fixture_root_world() -> Vector3:
	if _light_fixture_root == null or not is_instance_valid(_light_fixture_root):
		return Vector3.INF
	return _light_fixture_root.global_position


# Where the light leaves the fixture. Every housing is centred on the root, so
# only the height comes from the spots: a bar scatters its spots along itself to
# make the shafts uneven, and their average sits off to one side.
func _light_spots_centre_local() -> Vector3:
	for s in _light_fixture_spots:
		if is_instance_valid(s):
			return Vector3(0.0, s.position.y, 0.0)
	return Vector3.ZERO


# THE head position for a pair of offsets, used by the build AND the drag.
# They used to disagree (the drag dropped the gooseneck's home offset and
# clamped to a different box), so the lamp jumped on the first touch and
# again on reload.
func _light_head_target(fixture: String, light_height: float,
		off_x: float, off_z: float) -> Vector3:
	var home: Vector2 = LightHandle.fixture_home(fixture)
	var want: Vector3 = LightHandle.head_world(TANK_HALF_W, TANK_HALF_D,
		TANK_HEIGHT, LightHandle.mount_above(fixture, light_height),
		home.x + off_x, home.y + off_z)
	var corners: Array[Vector3] = _tank_footprint_corners()
	var xz: Vector2 = LightHandle.clamp_to_footprint(
		Vector2(want.x, want.z), corners, LightHandle.HEAD_OVERHANG)
	want.x = xz.x
	want.z = xz.y
	if fixture == "gooseneck":
		# Keep the head within reach of the rim it is clamped to. A neck
		# that stretches across the room stops reading as one object.
		var clamp_world: Vector3 = Gooseneck.clamp_point(
			want, corners, LightingRig.fixture_rim_y(TANK_HEIGHT, fixture))
		want = Gooseneck.constrain_head(want, clamp_world,
			Gooseneck.max_reach(TANK_HALF_W, TANK_HALF_D))
	return want


func _light_fixture_kind() -> Array:
	if _cfg_node == null:
		return ["bar", 1.4]
	return [String(_cfg_node.light_fixture), float(_cfg_node.light_height)]


# Where the fixture root would sit for these offsets (for the drag, which
# needs to know how far the lamp REALLY moved after the reach clamp).
func light_head_target(off_x: float, off_z: float) -> Vector3:
	var k: Array = _light_fixture_kind()
	return _light_head_target(String(k[0]), float(k[1]), off_x, off_z)


# Inverse of light_head_target: stored offsets for a wanted root position.
func light_head_offsets_for(root_world: Vector3) -> Vector2:
	var k: Array = _light_fixture_kind()
	var xz: Vector2 = LightHandle.clamp_to_footprint(
		Vector2(root_world.x, root_world.z), _tank_footprint_corners(),
		LightHandle.HEAD_OVERHANG)
	return LightHandle.offsets_relative(xz, TANK_HALF_W, TANK_HALF_D,
		LightHandle.fixture_home(String(k[0])))


# Stored aim for a wanted landing point, kept inside the actual glass.
func light_aim_for(target_world: Vector3) -> Vector2:
	var xz: Vector2 = LightHandle.clamp_to_footprint(
		Vector2(target_world.x, target_world.z), _tank_footprint_corners(),
		LightHandle.AIM_INSET)
	return Vector2(xz.x / maxf(0.001, TANK_HALF_W), xz.y / maxf(0.001, TANK_HALF_D))


# Where the cone lands, in world space - the anchor for the aim handle.
# Rebuild the clamp, neck and cable so they reach the head wherever it is.
# Called on build and on every drag step - it is a handful of small boxes,
# far cheaper than rebuilding the whole fixture.
const GOOSENECK_PART := "GooseneckPart"


func _rebuild_gooseneck() -> void:
	if _light_fixture_root == null or not is_instance_valid(_light_fixture_root):
		return
	for child in _light_fixture_root.get_children():
		if child is MeshInstance3D and child.has_meta(GOOSENECK_PART):
			_light_fixture_root.remove_child(child)
			child.queue_free()
	var corners: Array[Vector3] = _tank_footprint_corners()
	var rim_y: float = LightingRig.fixture_rim_y(TANK_HEIGHT, "gooseneck")
	var head_world: Vector3 = _light_fixture_root.position
	var clamp_world: Vector3 = Gooseneck.clamp_point(head_world, corners, rim_y)
	var outward: Vector3 = Gooseneck.outward_at(clamp_world, corners)
	var clamp_mat := VoxelMat.make(Color8(32, 34, 38))
	var arm_mat := VoxelMat.make(Color8(48, 50, 55))
	var cable_mat := VoxelMat.make(Color8(24, 24, 28))

	# Everything is authored in world space then expressed relative to the
	# root, because the root is the head and the head is what moved.
	var base: Vector3 = head_world

	# The clamp itself, biting over the rim.
	_add_goose_cube(clamp_world - base, Vector3(0.35, 0.18, 0.22), clamp_mat)
	_add_goose_cube(clamp_world - base + Vector3(0.0, -0.12, 0.0)
		+ outward * 0.06, Vector3(0.28, 0.10, 0.14), clamp_mat)

	# Neck: skip the last sample, which is the head itself.
	var arm: Array[Vector3] = Gooseneck.arm_samples(clamp_world, head_world)
	for i in range(arm.size() - 1):
		var t: float = Gooseneck.ARM_THICKNESS
		_add_goose_cube(arm[i] - base, Vector3(t, t, t), arm_mat)

	# Cable over the rim and down the outside of the glass.
	var cable: Array[Vector3] = Gooseneck.cable_samples(
		clamp_world, outward, TANK_HEIGHT * 0.55)
	for p in cable:
		var ct: float = Gooseneck.CABLE_THICKNESS
		_add_goose_cube(p - base, Vector3(ct, ct, ct), cable_mat)


func _add_goose_cube(local_pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMat.get_box(size)
	mi.material_override = mat
	mi.set_meta(GOOSENECK_PART, true)
	_light_fixture_root.add_child(mi)
	mi.position = local_pos


func light_aim_world() -> Vector3:
	if _cfg_node == null:
		return Vector3.INF
	var ax: float = float(_cfg_node.spot_aim_x)
	var az: float = float(_cfg_node.spot_aim_z)
	if LightingRig.has_aim(ax, az):
		return LightingRig.aim_target(
			TANK_HALF_W, TANK_HALF_D, SUBSTRATE_DEPTH, ax, az)
	# No aim set: the ring sits where the beam really lands, so it can be
	# found and grabbed without first swinging the lamp anywhere.
	if not has_movable_light():
		return Vector3.INF
	return LightHandle.ray_plane_xz(light_fixture_head_world(),
		LightingRig.spot_forward(_light_fixture_spots[0]), SUBSTRATE_DEPTH)


func has_movable_light() -> bool:
	return _light_fixture_root != null \
		and is_instance_valid(_light_fixture_root) \
		and not _light_fixture_spots.is_empty()


# Move the lamp. Offsets are fractions of the tank's own half-extent,
# relative to the fixture's home (see LightHandle.fixture_home).
func set_light_head_offset(offset_x: float, offset_z: float) -> void:
	var ax: float = LightingRig.AIM_OFF
	var az: float = LightingRig.AIM_OFF
	if _cfg_node != null:
		ax = float(_cfg_node.spot_aim_x)
		az = float(_cfg_node.spot_aim_z)
	set_light_placement(offset_x, offset_z, ax, az)


func set_light_aim(aim_x: float, aim_z: float) -> void:
	var ox: float = 0.0
	var oz: float = 0.0
	if _cfg_node != null:
		ox = float(_cfg_node.spot_offset_x)
		oz = float(_cfg_node.spot_offset_z)
	set_light_placement(ox, oz, aim_x, aim_z)


# Head + aim in one step: one re-aim and one beam update per drag event.
# AIM_OFF for the aim restores each spot's own built rotation, so cancelling
# a drag that started with no aim puts the fixture back exactly.
func set_light_placement(off_x: float, off_z: float,
		aim_x: float, aim_z: float) -> void:
	if _cfg_node != null:
		_cfg_node.spot_offset_x = off_x
		_cfg_node.spot_offset_z = off_z
		_cfg_node.spot_aim_x = aim_x
		_cfg_node.spot_aim_z = aim_z
	if not has_movable_light():
		return
	var k: Array = _light_fixture_kind()
	_light_fixture_root.position = _light_head_target(
		String(k[0]), float(k[1]), off_x, off_z)
	if String(k[0]) == "gooseneck":
		_rebuild_gooseneck()
	_reaim_light_spots(aim_x, aim_z)
	_update_light_beams()
	# Pointer-driven motion updates the analytic light at the same cadence as
	# the lamp mesh, instead of leaving its light pool behind at 10 Hz.
	_sync_beam_cone_globals(_fixture_shader_color, _fixture_shader_energy,
		_fixture_shader_darkness, _fixture_shader_active)
	if sim != null:
		_cache_plant_light(SimGate.daylight(sim, 1.0), _cfg_node)


const LIGHT_BASE_ROT := "light_base_rot"
const BEAM_SPOT_META := "beam_spot"
const BEAM_MOTES_META := "beam_motes"


# ONE direction for the whole fixture, from its centre. A bar is several
# parallel down-lights; pointing each of them at the same spot converged
# them into one hot pool the moment the bar was touched.
func _reaim_light_spots(aim_x: float, aim_z: float) -> void:
	if _light_fixture_root == null or not is_instance_valid(_light_fixture_root):
		return
	var aimed: bool = LightingRig.has_aim(aim_x, aim_z)
	var sun: Vector3 = _sun_ray_rotation()
	var rot := Vector3(-90.0, 0.0, 0.0)
	if aimed:
		rot = LightingRig.look_rotation_deg(
			_light_fixture_root.position + _light_spots_centre_local(),
			LightingRig.aim_target(TANK_HALF_W, TANK_HALF_D,
				SUBSTRATE_DEPTH, aim_x, aim_z))
		rot.x += sun.x + 90.0
		rot.y += sun.y
	for s in _light_fixture_spots:
		if not is_instance_valid(s):
			continue
		if aimed:
			s.rotation_degrees = rot
		elif s.has_meta(LIGHT_BASE_ROT):
			var base: Vector3 = s.get_meta(LIGHT_BASE_ROT)
			s.rotation_degrees = Vector3(base.x + sun.x + 90.0, base.y + sun.y, base.z)


# Length, direction and end radius of the shaft for one spot. Empty when
# the beam would be too short to draw.
func _beam_geometry(parent: Node3D, spot: SpotLight3D) -> Dictionary:
	var origin: Vector3 = spot.position
	var line_axis := Vector3.ZERO
	if _light_fixture_spots.size() > 1:
		origin = _light_spots_centre_local()
		line_axis = (_light_fixture_spots[-1].position - _light_fixture_spots[0].position) * 0.5
	var spot_y: float = parent.position.y + origin.y
	var aim: Vector3 = LightingRig.spot_forward(spot)
	var kind: String = "bar"
	if _cfg_node != null:
		kind = String(_cfg_node.light_fixture)
	var len_scale: float = float(LightingRig.fixture_beam(kind).get("beam_length_scale", 2.6))
	var dist: float = LightingRig.beam_span(
		spot_y, SUBSTRATE_DEPTH, aim, (spot_y - SUBSTRATE_DEPTH) * len_scale)
	if dist <= 0.1:
		return {}
	return {"aim": aim, "dist": dist, "origin": origin, "line_axis": line_axis,
		"radius": LightingRig.beam_end_radius(dist, spot.spot_angle)}


func _sun_ray_rotation() -> Vector3:
	var yaw: float = 0.5
	var pitch: float = 0.3
	if _cfg_node != null:
		yaw = float(_cfg_node.light_yaw)
		pitch = float(_cfg_node.light_pitch)
	var sunset: float = 0.0
	if not _cached_lighting.is_empty():
		sunset = clampf(float(_cached_lighting.get("sunset_hour", 0.0)), 0.0, 1.2)
	return Vector3(-90.0 + (pitch - 0.3) * 40.0 + sunset * 14.0,
		(yaw - 0.5) * 80.0, 0.0)


func _push_floater_caustic_holes() -> void:
	var packed := PackedVector4Array()
	packed.resize(8)
	var n: int = 0
	for f in _floaters:
		if n >= 8:
			break
		if not is_instance_valid(f) or not (f is FloatingPlant):
			continue
		var fp: FloatingPlant = f
		if fp.turion_buried:
			continue
		var radius: float = clampf(fp.shade_radius, 0.18, 1.6)
		packed[n] = Vector4(fp.global_position.x, fp.global_position.z, radius, 1.0)
		n += 1
	if _caustics_mat != null:
		_caustics_mat.set_shader_parameter("floater_holes", packed)
		_caustics_mat.set_shader_parameter("floater_hole_count", n)
	VoxelMat.update_floater_holes(packed, n)


func _caustic_pattern_phase() -> float:
	if sim != null and sim.get("tank_seed") != null:
		return float(absi(int(sim.tank_seed)) % 997) / 997.0 * TAU
	return 0.0


func _ray_unit(i: int) -> float:
	var v: float = sin(float(i) * 12.9898 + 78.233) * 43758.5453
	return v - floor(v)


# Move the existing shafts IN PLACE. Rebuilding them per mouse event leaked:
# the old shaft was only queue_free'd, so the new one's name collided, came
# back as "@BeamShaft@N", and the next pass's name match missed it - every
# other drag step left a cone and a 32-particle emitter behind. Each shaft
# now carries its spot and its motes as meta; nothing is allocated here.
func _update_light_beams() -> void:
	if _light_fixture_root == null or not is_instance_valid(_light_fixture_root):
		return
	for child in _light_fixture_root.get_children():
		if not (child is MeshInstance3D) or not child.has_meta(BEAM_SPOT_META):
			continue
		var mi := child as MeshInstance3D
		var spot_v: Variant = mi.get_meta(BEAM_SPOT_META)
		if not is_instance_valid(spot_v):
			continue
		var spot := spot_v as SpotLight3D
		var motes: GPUParticles3D = null
		var motes_v: Variant = mi.get_meta(BEAM_MOTES_META, null)
		if is_instance_valid(motes_v):
			motes = motes_v as GPUParticles3D
		var g: Dictionary = _beam_geometry(_light_fixture_root, spot)
		mi.visible = not g.is_empty()
		if motes != null:
			motes.visible = mi.visible
		if g.is_empty():
			continue
		var aim: Vector3 = g["aim"]
		var dist: float = g["dist"]
		var radius: float = g["radius"]
		var mesh := mi.mesh as CylinderMesh
		if mesh != null:
			mesh.height = dist
			mesh.bottom_radius = radius
		mi.position = (g["origin"] as Vector3) + aim * (dist * 0.5)
		mi.basis = LightingRig.beam_basis(aim)
		var line_axis: Vector3 = g["line_axis"]
		mi.extra_cull_margin = line_axis.length()
		(mi.material_override as ShaderMaterial).set_shader_parameter("line_half_axis", mi.basis.inverse() * line_axis)
		if motes != null:
			motes.position = mi.position
			motes.visibility_aabb = AABB(
				Vector3(-radius * 1.2 - line_axis.length(), -dist * 0.55, -radius * 1.2),
				Vector3(radius * 2.4 + line_axis.length() * 2.0, dist * 1.1, radius * 2.4))
			var pm := motes.process_material as ParticleProcessMaterial
			if pm != null:
				pm.emission_box_extents = Vector3(
					radius * 0.75 + line_axis.length(), dist * 0.48, radius * 0.75)


# NB no height_above parameter: the shaft reads the lamp's REAL height off
# the fixture that carries it (parent.position.y), because the nominal
# light_height is wrong for the gooseneck, whose clamp sits on the rim.
func _add_god_ray_beam(parent: Node3D, spot: SpotLight3D, _spot_angle: float) -> void:
	# Length along the AIM direction, not straight down. A raked beam
	# travels further before it lands than a vertical one, and the shaft
	# used to be a vertical cylinder regardless of where the light pointed
	# - so a tilted spot lit one wall while its visible beam went somewhere
	# else entirely.
	# The lamp's REAL height, read from the fixture that carries it. The old
	# form assumed every fixture root sits at TANK_HEIGHT + height_above,
	# which is true for the pendant and the bar but NOT the gooseneck - its
	# clamp sits on the rim at TANK_HEIGHT + 0.05, so with the default
	# light_height of 1.4 the shaft was built from a phantom lamp 1.35 units
	# above the one you can see. That is why the beam did not look like it
	# came from the lamp.
	var geometry: Dictionary = _beam_geometry(parent, spot)
	if geometry.is_empty():
		return
	var aim: Vector3 = geometry["aim"]
	var dist: float = geometry["dist"]
	var line_axis: Vector3 = geometry["line_axis"]
	# Create a CylinderMesh.
	var kind: String = "bar"
	if _cfg_node != null:
		kind = String(_cfg_node.light_fixture)
	var beam_row: Dictionary = LightingRig.fixture_beam(kind)
	var mesh := CylinderMesh.new()
	var ray_w := 1.0
	if line_axis.length() > 0.2:
		ray_w = lerpf(float(beam_row["shaft_line_width_min"]),
			float(beam_row["shaft_line_width_max"]), _ray_unit(3))
	mesh.top_radius = float(beam_row["shaft_top_radius"]) * ray_w
	# Widen bottom radius to match spotlight visual angle.
	mesh.bottom_radius = geometry["radius"]
	mesh.height = dist
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.radial_segments = 16
	mesh.rings = 4

	var mi := MeshInstance3D.new()
	mi.name = "BeamShaft"
	mi.mesh = mesh
	mi.set_meta(BEAM_SPOT_META, spot)
	
	# CylinderMesh runs along local +Y and is centred, so push it half a
	# length along the aim direction and rotate +Y onto that direction.
	mi.position = (geometry["origin"] as Vector3) + aim * (dist * 0.5)
	# Local -Y points along the beam so UV.y = 0 (the bright, sealed end of
	# the shaft) stays at the lamp. See LightingRig.beam_basis.
	mi.basis = LightingRig.beam_basis(aim)
	mi.extra_cull_margin = line_axis.length()
	
	# Load the shader and create a material.
	var shader := load("res://shaders/god_ray.gdshader") as Shader
	if shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		
		# Set initial parameters. beam_color.a is overwritten every frame
		# from the daylight curve in the _process loop; the initial 0 is
		# just so the first frame before the loop runs doesn't flash.
		mat.set_shader_parameter("beam_color", Color(1.0, 0.95, 0.80, 0.0))
		mat.set_shader_parameter("line_half_axis", mi.basis.inverse() * line_axis)
		BakedCaustics.apply_to_material(mat)
		# beam_color.a is driven per-frame from the daylight curve; the
		# per-tank strength + darkness lift ride along with it there.
		mat.set_shader_parameter("speed", 1.2)
		mat.set_shader_parameter("noise_scale", 1.8)
		# Tight top/bottom seal — the asymmetric depth dissipation handles
		# the gradient falloff now, so the explicit edge fade only needs
		# to hide the cylinder cap, not also dim the middle.
		mat.set_shader_parameter("edge_fade", 0.06)
		mat.set_shader_parameter("forward_scatter", 0.55)
		mat.set_shader_parameter("depth_dissipation", 0.72)
		mat.set_shader_parameter("water_surface_y", WATER_HEIGHT)
		# Clip the shaft to the tank. Without this the cone's far end draws
		# straight through the glass - on a hex, whose walls are not
		# axis-aligned, that is a bright straight line across the corner.
		var fp_planes: Array[Vector4] = LightingRig.footprint_plane_vec4s(
			_tank_footprint_corners())
		var plane_n: int = 0
		for v in fp_planes:
			if v != Vector4.ZERO:
				plane_n += 1
		mat.set_shader_parameter("tank_planes", fp_planes)
		mat.set_shader_parameter("tank_plane_count", plane_n)

		# Falloff exponent is overwritten each frame from TankConfig fog
		# anisotropy. Lowered base range (1.0..2.4 from 1.5..4.0) so the
		# beam is visible across more viewing angles, not only side-on.
		var exponent: float = 1.4
		if TankConfig != null:
			exponent = lerp(1.0, 2.4, (TankConfig.fog_anisotropy + 0.9) / 1.8)
		mat.set_shader_parameter("falloff_exponent", exponent)
		
		mi.material_override = mat
		_god_ray_materials.append(mat)

	parent.add_child(mi)

	# Dust motes inside the beam volume. The eye reads "volumetric" mostly
	# from the suspended particulates drifting through the light, not from
	# the shaft surface itself — so a denser, brighter particle system per
	# beam carries most of the visual impact. After the palette quantizer
	# these read as crisp 1-2 pixel sparkles drifting through the shaft.
	var motes := GPUParticles3D.new()
	motes.name = "DustMotes"
	motes.amount = 48 if line_axis.length() > 0.15 else 32
	motes.lifetime = 9.0
	motes.preprocess = motes.lifetime * 0.5
	motes.randomness = 0.45
	motes.local_coords = false
	motes.visibility_aabb = AABB(
		Vector3(-mesh.bottom_radius * 1.2 - line_axis.length(), -dist * 0.55, -mesh.bottom_radius * 1.2),
		Vector3(mesh.bottom_radius * 2.4 + line_axis.length() * 2.0, dist * 1.1, mesh.bottom_radius * 2.4))
	motes.position = mi.position
	var mote_pm := ParticleProcessMaterial.new()
	mote_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	# Emission box covers most of the beam cone's footprint, top-loaded
	# slightly via the directional bias below so motes appear denser near
	# the lamp and disperse as they drift down.
	mote_pm.emission_box_extents = Vector3(
		mesh.bottom_radius * 0.75 + line_axis.length(), dist * 0.48, mesh.bottom_radius * 0.75)
	# Motes drift slowly downward with a gentle lateral wobble — gravity
	# tiny so they sway in the simulated water column instead of falling
	# like terrestrial dust. Initial velocity adds a wisp of horizontal
	# drift; turbulence gives the random-walk look that sells suspended
	# particulates rather than rigid sprites.
	mote_pm.gravity = Vector3(0.0, -0.05, 0.0)
	mote_pm.initial_velocity_min = 0.03
	mote_pm.initial_velocity_max = 0.14
	mote_pm.direction = Vector3(0.0, -1.0, 0.0)
	mote_pm.spread = 40.0
	mote_pm.turbulence_enabled = true
	mote_pm.turbulence_noise_strength = 0.24
	mote_pm.turbulence_noise_speed_random = 0.5
	mote_pm.turbulence_noise_scale = 2.0
	# Larger motes — 0.035..0.075 — render as bright single pixels after
	# the palette quantizer instead of getting sub-pixel-averaged into the
	# beam color. This is the difference between "the beam has texture"
	# and "I can see specks floating in the beam."
	mote_pm.scale_min = 0.035
	mote_pm.scale_max = 0.075
	# Alpha curve holds the bright plateau longer + at higher value so
	# motes are clearly visible. Fade in fast, hold, fade out as they
	# descend below the active beam region.
	var alpha_curve := CurveTexture.new()
	var ac := Curve.new()
	ac.add_point(Vector2(0.0, 0.0))
	ac.add_point(Vector2(0.10, 0.85))
	ac.add_point(Vector2(0.70, 0.80))
	ac.add_point(Vector2(1.0, 0.0))
	alpha_curve.curve = ac
	mote_pm.alpha_curve = alpha_curve
	motes.process_material = mote_pm
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.020
	mote_mesh.height = 0.040
	mote_mesh.radial_segments = 4
	mote_mesh.rings = 2
	# Warm-white scatter color, alpha bumped from 0.34 → 0.60 so individual
	# motes have presence rather than dissolving into the cone's wash.
	mote_mesh.material = VoxelMat.make_bubble(Color(1.0, 0.97, 0.84, 0.60))
	motes.draw_pass_1 = mote_mesh
	parent.add_child(motes)
	mi.set_meta(BEAM_MOTES_META, motes)


# Sample the 8 closest fish to the camera and push their positions +
# silhouette radii into every active god_ray material. Cheap: a partial
# sort over fish[] capped at the slot count, run once per ambient tick.
const _GOD_RAY_OCCLUDER_SLOTS: int = 8
const _BLOB_SHADOW_SLOTS: int = 32
const _PLANT_BLOB_SHADOW_SLOTS: int = 8
const _RIPPLE_POOL_SIZE: int = 48
const _TAP_RIPPLE_POOL_SIZE: int = 12
var _occluder_buf: Array = []
var _occluder_smooth: Array[Vector4] = []
var _blob_buf: Array = []
var _plant_blob_buf: Array = []
const _CANOPY_MAP_W: int = 32
const _CANOPY_MAP_H: int = 16
const _CANOPY_PLANT_CAP: int = 128
const _CANOPY_PLANT_INTERVAL_MS: int = 1100
const _CANOPY_TICK_MS: int = 95
const _CANOPY_SMOOTH_RATE: float = 0.24
var _canopy_density_tex: ImageTexture = null
var _canopy_density_next_ms: int = 0
var _canopy_plants_next_ms: int = 0
var _canopy_density_target: Image = null
var _canopy_density_smooth: Image = null
var _canopy_density_frame: Image = null
var _ripple_pool: Array = []
var _tap_ripple_pool: Array[MeshInstance3D] = []
var _tap_ripple_pool_i: int = 0
var _glass_face_pool: Array[MeshInstance3D] = []
var _glass_face_pool_i: int = 0
var _ripple_pool_i: int = 0
var _active_ripples: int = 0
var _rain_ring_wait: float = 0.0
var _rain_spark_x: float = 0.0
var _still_mote_t: float = 0.0
var _eddy_mote_t: float = 0.8
var _flow_overlay_on: bool = false
var _flow_overlay_t: float = 0.0
var _flow_overlay: MeshInstance3D


func _smooth_god_ray_occluders(target: Array[Vector4]) -> Array[Vector4]:
	const LERP: float = 0.18
	var out: Array[Vector4] = []
	for i in _GOD_RAY_OCCLUDER_SLOTS:
		var tgt: Vector4 = target[i] if i < target.size() else Vector4.ZERO
		var cur: Vector4 = _occluder_smooth[i] if i < _occluder_smooth.size() else Vector4.ZERO
		if tgt.w < 0.001:
			cur = cur.lerp(Vector4.ZERO, LERP)
		else:
			cur = cur.lerp(tgt, LERP)
		out.append(cur)
	_occluder_smooth = out
	return out


func _insert_bounded_fish(buf: Array, fish: Node3D, sort_key: float, max_n: int) -> void:
	var inserted: bool = false
	for i in buf.size():
		if sort_key < float(buf[i][1]):
			buf.insert(i, [fish, sort_key])
			inserted = true
			break
	if not inserted and buf.size() < max_n:
		buf.append([fish, sort_key])
	if buf.size() > max_n:
		buf.resize(max_n)


func _find_tank_camera() -> Camera3D:
	var sv: Node = get_parent()
	while sv != null:
		if sv is SubViewport:
			break
		sv = sv.get_parent()
	if sv != null:
		for c in (sv as SubViewport).get_children():
			if c is Node3D:
				var cn: Camera3D = (c as Node3D).get_node_or_null("Camera3D") as Camera3D
				if cn != null:
					return cn
	return null


func _topdown_surface_active() -> bool:
	if TopdownMotion.pond_active:
		return true
	var tree := get_tree()
	if tree == null or tree.root == null:
		return TopdownMotion.pond_active
	var main_n: Node = tree.root.get_node_or_null("Main")
	return main_n != null and TopdownMotion.is_overhead(main_n)


func _clear_surface_fish() -> void:
	if _water_material_ref == null:
		return
	var blank: Array[Vector4] = []
	blank.resize(8)
	for i in 8:
		blank[i] = Vector4.ZERO
	_water_material_ref.set_shader_parameter("surface_fish", blank)
	_water_material_ref.set_shader_parameter("surface_fish_count", 0)


func _tick_topdown_surface(_sdt: float) -> void:
	if not _topdown_surface_active() or sim == null or _water_material_ref == null:
		_clear_surface_fish()
		return
	var motion_e: float = sim.topdown_motion_energy() if sim.has_method("topdown_motion_energy") else 0.0
	var dl: float = SimGate.daylight(sim, 0.5)
	var calm: float = TopdownMotion.surface_calm_factor(motion_e, dl < 0.22)
	var stress: float = sim.topdown_tank_stress() if sim.has_method("topdown_tank_stress") else 0.0
	var cycle_ok: bool = sim.topdown_cycle_ok() if sim.has_method("topdown_cycle_ok") else true
	_water_material_ref.set_shader_parameter("pond_calm", calm)
	_water_material_ref.set_shader_parameter(
		"pond_health_gloss", TopdownMotion.health_surface_tint(stress, cycle_ok))
	var flash: float = sim.topdown_shadow_flash() if sim.has_method("topdown_shadow_flash") else 0.0
	var gain: float = lerpf(0.84, 1.16, motion_e)
	var beat_p: float = sim.topdown_caustic_beat() if sim.has_method("topdown_caustic_beat") else 0.0
	var wake_n: int = sim.topdown_wake_count() if sim.has_method("topdown_wake_count") else 0
	_water_material_ref.set_shader_parameter("pond_wind", TopdownMotion.pond_wind_strength(calm))
	_water_material_ref.set_shader_parameter(
		"pond_wake_activity", TopdownMotion.wake_interference_strength(wake_n))
	_water_material_ref.set_shader_parameter(
		"surface_reflection", TopdownMotion.pond_mirror_boost(true))
	var spill_colors: Array = []
	var surface_y: float = WATER_HEIGHT
	for f in sim.fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		if absf(f.position.y - surface_y) > 2.2:
			continue
		var bc: Variant = f.get("base_color")
		if bc is Color:
			spill_colors.append(bc)
	var spill: TopdownMotion.ColorSpill = TopdownMotion.aggregate_color_spill(spill_colors)
	_water_material_ref.set_shader_parameter("pond_color_spill", spill.rgb)
	_water_material_ref.set_shader_parameter("pond_color_spill_gain", spill.gain)
	var dimples: Array[Vector4] = []
	dimples.resize(12)
	for i in 12:
		dimples[i] = Vector4.ZERO
	var di: int = 0
	for f in sim.fish:
		if not is_instance_valid(f) or f.get("_dying") == true or di >= 12:
			continue
		var depth: float = surface_y - f.position.y
		if depth < 0.35 or depth > 2.8:
			continue
		var spd: float = float(f.get("speed") if f.get("speed") != null else 0.0)
		var strength: float = clampf((2.8 - depth) / 2.4, 0.0, 1.0) * clampf(spd * 0.35 + 0.25, 0.0, 1.0)
		dimples[di] = Vector4(f.position.x, f.position.z, depth, strength)
		di += 1
	_water_material_ref.set_shader_parameter("pond_dimple_points", dimples)
	_water_material_ref.set_shader_parameter("dimple_count", di)
	var near_fish: Array[Vector4] = []
	near_fish.resize(8)
	for i in 8:
		near_fish[i] = Vector4.ZERO
	var ni: int = 0
	for f2 in sim.fish:
		if not is_instance_valid(f2) or f2.get("_dying") == true or ni >= 8:
			continue
		var under: float = surface_y - f2.position.y
		if under < 0.0 or under > 0.7:
			continue
		var nearness: float = clampf(1.0 - under / 0.7, 0.0, 1.0)
		near_fish[ni] = Vector4(f2.position.x, f2.position.z, under, nearness)
		ni += 1
	_water_material_ref.set_shader_parameter("surface_fish", near_fish)
	_water_material_ref.set_shader_parameter("surface_fish_count", ni)
	VoxelMat.update_substrate_shadow_choreo(gain * 1.2, flash, calm, beat_p)


func _merge_school_shadow(points: Array, bed_y: float) -> Array:
	var merged: Dictionary = _merge_school_shadow_pair(points, [], bed_y)
	return merged["points"] as Array


func _merge_school_shadow_pair(points: Array, dirs: Array, bed_y: float) -> Dictionary:
	var school: Array[Vector4] = []
	var school_dirs: Array[Vector4] = []
	var rest: Array[Vector4] = []
	var rest_dirs: Array[Vector4] = []
	for i in points.size():
		var v: Vector4 = points[i]
		var d: Vector4 = Vector4.ZERO
		if i < dirs.size() and dirs[i] is Vector4:
			d = dirs[i] as Vector4
		if v.w > 0.15 and v.y > bed_y + 0.35:
			school.append(v)
			school_dirs.append(d)
		else:
			rest.append(v)
			rest_dirs.append(d)
	if school.size() < 5:
		return {"points": points, "dirs": dirs}
	var center := Vector2.ZERO
	for s in school:
		center += Vector2(s.x, s.z)
	center /= float(school.size())
	var spread: float = 0.0
	var radius: float = 0.0
	var height: float = 0.0
	for s in school:
		spread = maxf(spread, Vector2(s.x, s.z).distance_to(center))
		radius = maxf(radius, s.w)
		height += s.y
	if spread > 2.4:
		return {"points": points, "dirs": dirs}
	height /= float(school.size())
	rest.append(Vector4(center.x, height, center.y, radius * 1.8 + spread * 0.35))
	rest_dirs.append(Vector4.ZERO)
	while rest.size() < points.size():
		rest.append(Vector4.ZERO)
		rest_dirs.append(Vector4.ZERO)
	if rest.size() > points.size():
		rest.resize(points.size())
		rest_dirs.resize(points.size())
	return {"points": rest, "dirs": rest_dirs}


func _is_bed_dweller(n: Node) -> bool:
	if not (n is Fish):
		return true
	var sp: String = String(n.get("species")).to_lower()
	if sp.contains("cory") or sp.contains("loach") or sp.contains("kuhli") \
			or sp == "mudsifter" or sp.contains("pleco") or sp.contains("oto") \
			or sp.contains("hillstream") or sp.contains("shrimp") or sp.contains("snail") \
			or sp.contains("crab"):
		return true
	var pattern: String = String(n.get("swim_pattern"))
	return pattern == "bottom" or pattern == "forage"


func _stamp_sand_tracks(contact_buf: Array) -> void:
	var next: Array[Vector4] = []
	for t in _sand_tracks:
		var life: float = t.w - 0.02
		if life > 0.04:
			next.append(Vector4(t.x, t.y, t.z, life))
	for entry in contact_buf:
		if not (entry is Array) or (entry as Array).is_empty():
			continue
		var n: Node = (entry as Array)[0]
		if n == null or not is_instance_valid(n) or not (n is Node3D):
			continue
		if not _is_bed_dweller(n):
			continue
		var body: Node3D = n as Node3D
		var xz := Vector2(body.global_position.x, body.global_position.z)
		var last: Vector2 = body.get_meta("_track_xz", Vector2(9999.0, 9999.0))
		if xz.distance_to(last) < 0.22:
			continue
		body.set_meta("_track_xz", xz)
		var rad: float = float(body.get_meta("_contact_shadow_r", 0.16))
		next.append(Vector4(xz.x, xz.y, rad, 1.0))
	while next.size() > 8:
		next.pop_front()
	_sand_tracks = next
	VoxelMat.update_sand_tracks(_sand_tracks)


func _update_fish_lighting_contributors() -> void:
	if sim == null:
		return
	var need_god_rays: bool = not _god_ray_materials.is_empty()
	var need_blobs: bool = true
	if not need_god_rays and not need_blobs:
		return
	var cam: Camera3D = _find_tank_camera()
	var cam_pos: Vector3 = cam.global_position if cam != null else Vector3.ZERO
	var have_cam: bool = cam != null
	var bed_y: float = sim.substrate_top_y
	_update_canopy_density_input()
	_occluder_buf.clear()
	_blob_buf.clear()
	_plant_blob_buf.clear()
	# #181: contact-shadow slots reserved for bed-hugging fauna (fish/shrimp/snails).
	var contact_buf: Array = []
	const CONTACT_SLOTS: int = 10
	for f in sim.fish:
		if not is_instance_valid(f):
			continue
		if f.get("_dying") == true:
			continue
		if have_cam and need_god_rays:
			var d2: float = (f.global_position - cam_pos).length_squared()
			_insert_bounded_fish(_occluder_buf, f, d2, _GOD_RAY_OCCLUDER_SLOTS)
		if need_blobs:
			var h: float = f.global_position.y - bed_y
			if h >= 0.0 and h <= 4.5:
				_insert_bounded_fish(_blob_buf, f, h,
					_BLOB_SHADOW_SLOTS - _PLANT_BLOB_SHADOW_SLOTS - CONTACT_SLOTS)
			if h >= -0.05 and h <= 0.85:
				var rad: float = 0.28
				var advoxv: Variant = f.get("adult_voxel_scale")
				if advoxv != null:
					rad = clampf(float(advoxv) * 2.2, 0.14, 0.48)
				_insert_bounded_fish(contact_buf, f, h, CONTACT_SLOTS)
				# Stash radius on the node meta for packing below.
				f.set_meta("_contact_shadow_r", rad)
	if need_blobs:
		for s in sim.shrimp:
			if not is_instance_valid(s):
				continue
			var sh: float = s.global_position.y - bed_y
			if sh >= -0.05 and sh <= 0.85:
				s.set_meta("_contact_shadow_r", 0.16)
				_insert_bounded_fish(contact_buf, s, sh, CONTACT_SLOTS)
		if sim.snails_root != null and is_instance_valid(sim.snails_root):
			for sn in sim.snails_root.get_children():
				if not is_instance_valid(sn) or not (sn is Node3D):
					continue
				var sn3: Node3D = sn as Node3D
				var snh: float = sn3.global_position.y - bed_y
				if snh >= -0.15 and snh <= 0.9:
					sn3.set_meta("_contact_shadow_r", 0.2)
					_insert_bounded_fish(contact_buf, sn3, snh, CONTACT_SLOTS)
		for p in sim.plants:
			if not is_instance_valid(p) or not p.has_method("canopy_shadow_sphere"):
				continue
			var crown: Vector4 = p.canopy_shadow_sphere()
			var biomass_gain: float = 1.0 + sqrt(maxf(float(p.biomass()), 0.0)) * 0.15
			var proximity: float = Vector2(crown.x - cam_pos.x, crown.z - cam_pos.z).length_squared()
			_insert_bounded_fish(_plant_blob_buf, p, proximity / biomass_gain,
				_PLANT_BLOB_SHADOW_SLOTS)
	if need_god_rays:
		var packed: Array[Vector4] = []
		for i in _GOD_RAY_OCCLUDER_SLOTS:
			if i < _occluder_buf.size():
				var entry: Array = _occluder_buf[i]
				var fish_node: Node3D = entry[0]
				var radius: float = 0.4
				var advoxv: Variant = fish_node.get("adult_voxel_scale")
				if advoxv != null:
					radius = clampf(float(advoxv) * 2.6, 0.25, 0.85)
				packed.append(Vector4(
					fish_node.global_position.x,
					fish_node.global_position.y,
					fish_node.global_position.z,
					radius))
			else:
				packed.append(Vector4.ZERO)
		var smooth_packed: Array[Vector4] = _smooth_god_ray_occluders(packed)
		for mat in _god_ray_materials:
			if mat != null:
				mat.set_shader_parameter("occluders", smooth_packed)
	if need_blobs:
		var blob_packed: Array[Vector4] = []
		var blob_dir_packed: Array[Vector4] = []
		# #181: contact shadows first (tight, bed-pinned), then mid-water fish, then plants.
		for entry in contact_buf:
			if blob_packed.size() >= _BLOB_SHADOW_SLOTS:
				break
			var cn: Node3D = entry[0]
			var cr: float = float(cn.get_meta("_contact_shadow_r", 0.22))
			var cp: Vector4 = MotionStaging.contact_shadow_point(cn, bed_y, cr)
			if cp.w > 0.001:
				blob_packed.append(cp)
				blob_dir_packed.append(_fish_blob_dir_len_for(cn, cr))
		var sunset_k: float = 0.0
		if not _cached_lighting.is_empty():
			sunset_k = clampf(float(_cached_lighting.get("sunset_hour", 0.0)), 0.0, 1.0)
		if sim != null:
			sunset_k = maxf(sunset_k, WorldAtmosphere.shadow_stretch(float(sim.day_phase)))
		var yaw_k: float = 0.5
		var pitch_k: float = 0.3
		if _cfg_node != null:
			yaw_k = float(_cfg_node.light_yaw)
			pitch_k = float(_cfg_node.light_pitch)
		for i in _blob_buf.size():
			if blob_packed.size() >= _BLOB_SHADOW_SLOTS - _PLANT_BLOB_SHADOW_SLOTS:
				break
			var fish_node: Node3D = _blob_buf[i][0]
			# Skip animals already represented as contact shadows.
			var already: bool = false
			for c_entry in contact_buf:
				if c_entry[0] == fish_node:
					already = true
					break
			if already:
				continue
			var radius: float = 0.4
			var advoxv2: Variant = fish_node.get("adult_voxel_scale")
			if advoxv2 != null:
				radius = clampf(float(advoxv2) * 3.4, 0.3, 1.1)
			var reach: float = lerpf(0.35, 1.15, sunset_k)
			radius *= lerpf(1.2, 0.82, sunset_k)
			blob_packed.append(Vector4(
				fish_node.global_position.x + (yaw_k - 0.5) * reach,
				fish_node.global_position.y,
				fish_node.global_position.z + (pitch_k - 0.3) * reach * 0.65,
				radius))
			blob_dir_packed.append(_fish_blob_dir_len_for(fish_node, radius))
		for i in _plant_blob_buf.size():
			if blob_packed.size() >= _BLOB_SHADOW_SLOTS:
				break
			var plant_node: Node = _plant_blob_buf[i][0]
			blob_packed.append(plant_node.canopy_shadow_sphere())
			blob_dir_packed.append(Vector4.ZERO)
		if _topdown_surface_active() and _visuals != null:
			var leaves: Variant = _visuals.get("_floater_mask_pts")
			if leaves is PackedVector4Array:
				var yaw: float = 0.4
				if _cfg_node != null:
					yaw = float(_cfg_node.get("light_yaw"))
				var shade: Vector2 = Vector2(cos(yaw), sin(yaw)) * 0.4
				var leaf_n: int = 0
				for leaf in leaves:
					if leaf_n >= 4 or blob_packed.size() >= _BLOB_SHADOW_SLOTS:
						break
					if leaf.w < 0.5:
						continue
					blob_packed.append(Vector4(
						leaf.x + shade.x, bed_y + 0.02, leaf.y + shade.y, maxf(leaf.z, 0.2)))
					blob_dir_packed.append(Vector4.ZERO)
					leaf_n += 1
		while blob_packed.size() < _BLOB_SHADOW_SLOTS:
			blob_packed.append(Vector4.ZERO)
			blob_dir_packed.append(Vector4.ZERO)
		var school_merge: Dictionary = _merge_school_shadow_pair(blob_packed, blob_dir_packed, bed_y)
		blob_packed = school_merge["points"] as Array
		blob_dir_packed = school_merge["dirs"] as Array
		VoxelMat.update_substrate_blob_shadows(blob_packed, sunset_k)
		var shadow_gain: float = 1.0
		if sim != null and sim.has_method("topdown_motion_energy") and _topdown_surface_active():
			shadow_gain = lerpf(0.84, 1.16, float(sim.topdown_motion_energy()))
		var sun_off: Vector2 = Vector2.ZERO
		if sim != null:
			sun_off = _sun_shadow_offset_from_phase(float(sim.day_phase))
		_push_substrate_opaque_blob_shadows(
			blob_packed, blob_dir_packed, sunset_k, shadow_gain, sun_off)
		_publish_occluder_field(blob_packed)
		_stamp_sand_tracks(contact_buf)


func _ensure_canopy_density_images() -> void:
	if _canopy_density_target != null:
		return
	_canopy_density_target = Image.create(_CANOPY_MAP_W, _CANOPY_MAP_H, false, Image.FORMAT_RF)
	_canopy_density_smooth = Image.create(_CANOPY_MAP_W, _CANOPY_MAP_H, false, Image.FORMAT_RF)
	_canopy_density_frame = Image.create(_CANOPY_MAP_W, _CANOPY_MAP_H, false, Image.FORMAT_RF)
	_canopy_density_target.fill(Color(0, 0, 0))
	_canopy_density_smooth.fill(Color(0, 0, 0))
	_canopy_density_frame.fill(Color(0, 0, 0))


func _rebuild_canopy_plant_target() -> void:
	_ensure_canopy_density_images()
	_canopy_density_target.fill(Color(0, 0, 0))
	if sim == null:
		return
	var span_w: float = maxf(TANK_HALF_W * 2.0, 0.01)
	var span_d: float = maxf(TANK_HALF_D * 2.0, 0.01)
	var used: int = 0
	for plant_v in sim.plants:
		if used >= _CANOPY_PLANT_CAP:
			break
		if not is_instance_valid(plant_v) or not plant_v.has_method("canopy_shadow_sphere"):
			continue
		var crown: Vector4 = plant_v.canopy_shadow_sphere()
		var px: int = clampi(int((crown.x + TANK_HALF_W) / span_w * float(_CANOPY_MAP_W)),
			0, _CANOPY_MAP_W - 1)
		var py: int = clampi(int((crown.z + TANK_HALF_D) / span_d * float(_CANOPY_MAP_H)),
			0, _CANOPY_MAP_H - 1)
		var previous: float = _canopy_density_target.get_pixel(px, py).r
		_canopy_density_target.set_pixel(px, py,
			Color(clampf(previous + crown.w * 0.17, 0.0, 1.0), 0, 0))
		used += 1


func _canopy_sun_elevation() -> float:
	if is_instance_valid(_directional_light):
		var sun_fwd: Vector3 = -_directional_light.global_basis.z.normalized()
		return smoothstep(0.52, 0.90, clampf(-sun_fwd.y, 0.0, 1.0))
	if not _cached_lighting.is_empty():
		var dl: float = float(_cached_lighting.get("dl", 0.0))
		return smoothstep(0.35, 0.85, dl)
	return 0.0


func _tank_has_lid_braces() -> bool:
	return _rectangular_vessel_footprint() and TANK_HALF_W >= 6.0


func _stamp_canopy_line_band(image: Image, coord: float, along_x: bool,
		half_width: float, add: float) -> void:
	if add <= 0.0001:
		return
	for py in _CANOPY_MAP_H:
		for px in _CANOPY_MAP_W:
			var wx: float = lerpf(-TANK_HALF_W, TANK_HALF_W, float(px) / float(_CANOPY_MAP_W - 1))
			var wz: float = lerpf(-TANK_HALF_D, TANK_HALF_D, float(py) / float(_CANOPY_MAP_H - 1))
			var edge: float = absf(wz - coord) if along_x else absf(wx - coord)
			var k: float = 1.0 - smoothstep(half_width * 0.28, half_width, edge)
			if k <= 0.001:
				continue
			var prev: float = image.get_pixel(px, py).r
			image.set_pixel(px, py, Color(clampf(prev + add * k, 0.0, 1.0), 0, 0))


func _stamp_canopy_brace_bands(image: Image) -> void:
	# VISUAL_TRUTH_500 #129 — lid cross-braces join #088's perimeter band at high sun.
	var elev: float = _canopy_sun_elevation()
	if elev <= 0.001 or not _tank_has_lid_braces():
		return
	var k: float = elev
	_stamp_canopy_line_band(image, 0.0, true, 0.20, k * 0.36)
	_stamp_canopy_line_band(image, 0.0, false, 0.20, k * 0.36)
	if TANK_HALF_W >= 7.5:
		var twin_x: float = TANK_HALF_W * 0.34
		_stamp_canopy_line_band(image, twin_x, false, 0.18, k * 0.30)
		_stamp_canopy_line_band(image, -twin_x, false, 0.18, k * 0.30)


func _carve_canopy_floater_disk(image: Image, wx: float, wz: float, radius: float) -> void:
	# VISUAL_TRUTH_500 #070 — holes track live floater drift, not a static mask.
	var r2: float = radius * radius
	for py in _CANOPY_MAP_H:
		for px in _CANOPY_MAP_W:
			var px_wx: float = lerpf(-TANK_HALF_W, TANK_HALF_W, float(px) / float(_CANOPY_MAP_W - 1))
			var px_wz: float = lerpf(-TANK_HALF_D, TANK_HALF_D, float(py) / float(_CANOPY_MAP_H - 1))
			var d2: float = Vector2(px_wx - wx, px_wz - wz).length_squared()
			if d2 > r2:
				continue
			var hole: float = 1.0 - smoothstep(r2 * 0.15, r2, d2)
			var prev: float = image.get_pixel(px, py).r
			image.set_pixel(px, py, Color(prev * (1.0 - hole * 0.88), 0, 0))


func _stamp_canopy_floater_holes(image: Image) -> void:
	for f in _floaters:
		if not is_instance_valid(f) or not (f is FloatingPlant):
			continue
		var fp: FloatingPlant = f
		if fp.turion_buried:
			continue
		var radius: float = clampf(fp.shade_radius, 0.18, 1.6)
		_carve_canopy_floater_disk(image, fp.global_position.x, fp.global_position.z, radius)


func _lerp_canopy_density_smooth() -> void:
	_ensure_canopy_density_images()
	for py in _CANOPY_MAP_H:
		for px in _CANOPY_MAP_W:
			var cur: float = _canopy_density_smooth.get_pixel(px, py).r
			var tgt: float = _canopy_density_target.get_pixel(px, py).r
			_canopy_density_smooth.set_pixel(px, py,
				Color(lerpf(cur, tgt, _CANOPY_SMOOTH_RATE), 0, 0))


func _compose_canopy_density_frame() -> void:
	_ensure_canopy_density_images()
	_lerp_canopy_density_smooth()
	for py in _CANOPY_MAP_H:
		for px in _CANOPY_MAP_W:
			_canopy_density_frame.set_pixel(px, py, _canopy_density_smooth.get_pixel(px, py))
	_stamp_canopy_brace_bands(_canopy_density_frame)
	_stamp_canopy_floater_holes(_canopy_density_frame)


func _update_canopy_density_input() -> void:
	var now_ms: int = Time.get_ticks_msec()
	if now_ms < _canopy_density_next_ms:
		return
	_canopy_density_next_ms = now_ms + _CANOPY_TICK_MS
	# The map is worth building whenever the perf tier allows, not only when
	# volumetric beams exist. It used to be gated on _god_ray_materials because
	# the beams were its only consumer; the substrate is a consumer now, and a
	# tank with the beams switched off still has plants shading its floor.
	var buildable: bool = VoxelMat.shader_perf_tier() < 2
	if buildable:
		if now_ms >= _canopy_plants_next_ms:
			_canopy_plants_next_ms = now_ms + _CANOPY_PLANT_INTERVAL_MS
			_rebuild_canopy_plant_target()
		_compose_canopy_density_frame()
		if _canopy_density_tex == null:
			_canopy_density_tex = ImageTexture.create_from_image(_canopy_density_frame)
		else:
			_canopy_density_tex.update(_canopy_density_frame)
	var beams: bool = buildable and not _god_ray_materials.is_empty()
	var bounds := Vector4(
		-TANK_HALF_W, -TANK_HALF_D, TANK_HALF_W * 2.0, TANK_HALF_D * 2.0)
	for mat in _god_ray_materials:
		if mat == null:
			continue
		mat.set_shader_parameter("canopy_attenuation", 0.52 if beams else 0.0)
		mat.set_shader_parameter("canopy_bounds", bounds)
		if beams:
			mat.set_shader_parameter("canopy_density_tex", _canopy_density_tex)
	# The same map shades the floor the beams land on (VISUAL_DIRECTIONS #4).
	# Weaker than the beam attenuation: a leaf blocks a shaft of light almost
	# completely, but the floor beneath it still catches scattered light from
	# the rest of the tank.
	VoxelMat.update_substrate_canopy(
		_canopy_density_tex, bounds, 0.34 if buildable else 0.0)


# VISUAL_DIRECTIONS #4 — hand the tank's shadow casters to every lit surface,
# not just the substrate.
#
# `blob_packed` is already the merged fish + plant-crown set the substrate
# uses, ordered by height above the bed and camera proximity. Hardscape rides
# along from the contact-AO pass, which only ever reached the sand under the
# wood; with a global field the same footprints darken whatever stands beside
# them too.
func _publish_occluder_field(blob_packed: Array) -> void:
	if VoxelMat.shader_perf_tier() >= 2:
		VoxelMat.disable_occluders()
		return
	var fish_and_crowns: Array = []
	for v in blob_packed:
		if v is Vector4 and (v as Vector4).w > 0.001:
			fish_and_crowns.append(v)
	var merged: Array = VoxelMat.merge_occluders(
		fish_and_crowns, [], _last_contact_ao_points)
	# 0.62 rather than 1.0: these are sphere proxies for voxel bodies, so a
	# full-strength shadow would read as a hard round blob under an angular
	# fish. Enough to ground, not enough to advertise the proxy.
	VoxelMat.publish_occluders(merged, 0.62 if not merged.is_empty() else 0.0)


# VISUAL_DIRECTIONS #16 — spend a care action's feedback in the TANK.
#
# The grammar lives in CareFeedback (pure); this is the hand that spends it on
# the machinery that already exists: the transient particle pool, the glass
# wipe and the substrate disturb. Before this, the strongest feedback any care
# action produced was a flash on the button the player had just pressed.
func play_care_feedback(action: String, magnitude: float,
		origin: Vector3 = Vector3.INF) -> bool:
	var evt: Dictionary = CareFeedbackScript.event_for(action, magnitude)
	if evt.is_empty():
		return false
	var at: Vector3 = origin
	if at == Vector3.INF:
		at = Vector3(0.0, WATER_HEIGHT - 0.25, 0.0)
	if SaveHelpers._flag(evt.get("at_surface", false), false):
		at.y = WATER_HEIGHT - 0.18
	at = clamp_xyz_in_tank(at, 0.35)
	var spread: float = maxf(TANK_HALF_W * 0.35, 0.6)
	for off in CareFeedbackScript.burst_offsets(int(evt.get("bursts", 1)), spread):
		TransientParticlePool.burst(self, String(evt["kind"]),
			clamp_xyz_in_tank(at + off, 0.3))
	var wipe: float = float(evt.get("glass_wipe", 0.0))
	if wipe > 0.01:
		wipe_glass_dust(wipe, at)
	var disturb: float = float(evt.get("substrate_disturb", 0.0))
	if disturb > 0.01:
		disturb_substrate(disturb)
	var care_audio := _tank_audio()
	if care_audio != null and care_audio.has_method("play_care_chime"):
		care_audio.play_care_chime(action)
	return true


func _spawn_floaters() -> void:
	# Floating surface plants. Each is a parametric FloatingPlant (duckweed /
	# frogbit / salvinia / water lettuce) that drifts, photosynthesises, casts
	# shade, and propagates based on light + nutrients + grazing pressure.
	var container := Node3D.new()
	container.name = "Floaters"
	add_child(container)
	var bloom: float = float(sim.bloom_intensity) if sim != null else 0.0
	var count: int = WorldFloaterManager.initial_spawn_count(sim, bloom, TANK_SHAPE)
	var preset_id: String = ""
	var cfg_f := _cfg_node if _cfg_node != null else AppServices.tank_config()
	if cfg_f != null:
		preset_id = String(cfg_f.get("tank_preset"))
	var recipe: Dictionary = TankFidelityRuntime.reference_floater_recipe(preset_id)
	if not recipe.is_empty():
		# REAL_TANK_FIDELITY #56–57 — thick multi-species mat for counter_nano.
		# Curtain morphs hang a quarter to a third of the column, which is
		# what the reference photos show (and what reads as a mat from below).
		var column: float = maxf(0.5, WATER_HEIGHT - SUBSTRATE_DEPTH)
		for morph_key in ["duckweed", "salvinia", "frogbit", "water_lettuce", "water_hyacinth"]:
			var n: int = int(recipe.get(morph_key, 0))
			for _i in n:
				var f_xz: Vector2 = _sample_surface_xz(0.35, 0.30)
				var g: Dictionary = _random_floater_genome()
				g["morph"] = morph_key
				if morph_key == "water_hyacinth":
					g["root_length"] = 0.85
				elif morph_key == "frogbit":
					g["root_length"] = minf(column * randf_range(0.26, 0.34), column - 0.6)
				elif morph_key == "water_lettuce":
					g["root_length"] = minf(column * randf_range(0.22, 0.30), column - 0.6)
				_add_floater_at(
					clamp_xyz_in_tank(Vector3(f_xz.x, floater_surface_y(), f_xz.y), 0.35), g)
		return
	for i in count:
		var f_xz: Vector2 = _sample_surface_xz(0.4, 0.36)
		_add_floater_at(
			clamp_xyz_in_tank(Vector3(f_xz.x, floater_surface_y(), f_xz.y), 0.35),
			_random_floater_genome())


var _floaters: Array = []
var _floater_t: float = 0.0
var surface_drift_vec: Vector3 = Vector3.ZERO
var _gust_timer: float = 0.0
var _gust_next_s: float = 35.0
var _gust_wave_origin: Vector3 = Vector3.ZERO
var _gust_wave_radius: float = 0.0
var _gust_wave_age: float = 3.0
var _gust_wave_dir: Vector3 = Vector3.RIGHT
var _gust_wave_strength: float = 0.0
var _duckweed_accum: float = 0.0
var _floater_vel: Dictionary = {}  # instance_id -> Vector3 xz velocity
var _floater_grid: Dictionary = {}   # Vector2i cell -> Array[FloatingPlant]
var _floater_by_id: Dictionary = {}  # id -> FloatingPlant (tether lookup)
const _FLOATER_CELL: float = 1.2
const _FLOATER_SURFACE_MARGIN: float = 0.35
const _FLOATER_BOUNCE_DAMP: float = 0.74
const _FLOATER_DRAG: float = 0.91
# Surface coverage reference for floaters — scales with tank surface area.
const FLOATER_GROWTH_INTERVAL: float = 3.0
var _lily_pads: Array = []
var _lily_pad_t: float = 0.0
var _math_plants: Array = []
var _surface_ecology_adapters: Dictionary = {}
var _surface_plant_biomass: float = 0.0


# Spawn the three new mathematical plant types:
#   - 2-3 nautilus log-spirals (Bernoulli's spira mirabilis curl)
#   - 2-4 cattail / reed clusters (vertical with seed head)
#   - 6-10 fractal moss patches (recursive L-system clusters)
# All shape-validated for non-rectangular tanks. New plant species are
# self-contained Node3Ds with their own tick(); they're stored in
# _math_plants so _process can drive their animation each frame.
#
# Preset key `surface_extras` gates these and the lily pads per tank:
#   absent            today's random counts (every freshwater preset)
#   false             none of them
#   { "lily_pads": n, "nautilus": n, "cattails": n, "fractal_moss": n }
#                     each sub-key an int count or a [min, max] range; a
#                     missing sub-key keeps its random default.
# A monoculture valli jungle has no lily pads, reeds or spiral plants in it;
# a reference photo of one never does. Saved extras restore as saved.
func _surface_extra_count(kind: String, lo: int, hi: int) -> int:
	var cfg := AppServices.tank_config()
	var spec: Variant = null
	var preset: Dictionary = {}
	if cfg != null and cfg.has_method("current_tank_preset"):
		preset = cfg.current_tank_preset() as Dictionary
		spec = preset.get("surface_extras", null)
	if spec is bool and not bool(spec):
		return 0
	if spec is Dictionary and (spec as Dictionary).has(kind):
		var v: Variant = (spec as Dictionary)[kind]
		if v is Array and (v as Array).size() == 2:
			return _rng.randi_range(int((v as Array)[0]), int((v as Array)[1]))
		return maxi(int(v), 0)
	if spec == null:
		var hs_style: String = String(preset.get("hardscape_style", ""))
		var t_shape: String = String(cfg.get("tank_shape")) if cfg != null else ""
		if hs_style == "live_rock" or (t_shape == "sphere" and kind != "fractal_moss"):
			return 0
	return _rng.randi_range(lo, hi)


func _spawn_math_plants() -> void:
	var container := Node3D.new()
	container.name = "MathPlants"
	add_child(container)
	var green_ramp: Array = [
		Color8(20, 60, 30), Color8(40, 95, 50), Color8(60, 130, 70),
		Color8(90, 170, 95), Color8(140, 210, 130),
	]
	var red_ramp: Array = [
		Color8(70, 30, 30), Color8(110, 50, 50), Color8(160, 80, 80),
		Color8(200, 120, 120), Color8(230, 170, 165),
	]

	# Nautilus spirals.
	var nautilus_script := load("res://scripts/nautilus_plant.gd")
	for i in _surface_extra_count("nautilus", 2, 3):
		var xz: Vector2 = _random_xz_in_band(-TANK_HALF_D * 0.8, TANK_HALF_D * 0.5, 0.6)
		var p = nautilus_script.new()
		container.add_child(p)
		var ramp_choice: Array = green_ramp if randf() < 0.7 else red_ramp
		p.a = _rng.randf_range(0.03, 0.05)
		p.b = _rng.randf_range(0.09, 0.13)
		p.total_turns = _rng.randf_range(3.0, 3.8)
		p.y_per_turn = _rng.randf_range(0.6, 0.85)
		p.init_at(clamp_xyz_in_tank(spawn_position_on_floor(xz.x, xz.y, 0.1), 0.35), ramp_choice)
		p.set_meta("math_kind", "nautilus")
		_math_plants.append(p)

	# Cattail reeds.
	var cattail_script := load("res://scripts/cattail_plant.gd")
	for i in _surface_extra_count("cattails", 2, 4):
		# Reeds prefer the back band (background-plant style).
		var xz: Vector2 = _random_xz_in_band(-TANK_HALF_D * 0.95, -TANK_HALF_D * 0.4, 0.5)
		var p = cattail_script.new()
		container.add_child(p)
		p.height_voxels = _rng.randi_range(18, 26)
		p.lean_amplitude = _rng.randf_range(0.4, 0.8)
		p.head_voxels = _rng.randi_range(4, 6)
		p.water_surface_y = WATER_HEIGHT
		p.init_at(clamp_xyz_in_tank(spawn_position_on_floor(xz.x, xz.y, 0.05), 0.35),
			Color8(110, 145, 75),
			Color8(110, 78, 48),
			Color8(95, 140, 75))
		p.set_meta("math_kind", "cattail")
		_math_plants.append(p)

	# Fractal moss patches.
	var moss_script := load("res://scripts/fractal_moss.gd")
	var moss_ramp: Array = [
		Color8(25, 65, 40), Color8(45, 95, 55), Color8(75, 130, 70),
		Color8(110, 170, 95), Color8(150, 200, 125),
	]
	for i in _surface_extra_count("fractal_moss", 6, 10):
		var xz: Vector2 = _random_xz_in_band(
			-TANK_HALF_D * 0.85, TANK_HALF_D * 0.85, 0.4)
		var p = moss_script.new()
		container.add_child(p)
		p.depth = _rng.randi_range(2, 3)
		p.children = _rng.randi_range(3, 5)
		# Moss settles on the substrate OR on existing logs at random
		# heights - we anchor to substrate here; future "moss on log"
		# pass could parent these to a hardscape log instead.
		var y_jitter: float = randf_range(0.1, 0.6)
		p.init_at(clamp_xyz_in_tank(spawn_position_on_floor(xz.x, xz.y, y_jitter), 0.35), moss_ramp)
		p.set_meta("math_kind", "moss")
		_math_plants.append(p)


# Spawn a small bed of lily pads (Nymphaea) - mathematical radial plants
# arranged via Vogel's spiral on the water surface. Each has its own stem
# down to the substrate. 3-5 pads scattered, shape-validated for hex /
# triangle tanks. See lily_pad.gd for the math.
func _spawn_lily_pads() -> void:
	var container := Node3D.new()
	container.name = "LilyPads"
	add_child(container)
	var n: int = _surface_extra_count("lily_pads", 3, 5)
	for i in n:
		var xz: Vector2 = _random_xz_in_band(
			-TANK_HALF_D * 0.7, TANK_HALF_D * 0.7, 1.0)
		# Skip if too close to an existing pad - lily pads have territorial
		# spread, they don't stack.
		var too_close: bool = false
		for existing in _lily_pads:
			if not is_instance_valid(existing):
				continue
			var dx: float = existing.global_position.x - xz.x
			var dz: float = existing.global_position.z - xz.y
			if dx * dx + dz * dz < 4.0:
				too_close = true
				break
		if too_close:
			continue
		var pad_script := load("res://scripts/lily_pad.gd")
		if pad_script == null:
			continue
		var pad = pad_script.new()
		container.add_child(pad)
		pad.global_position = Vector3(xz.x, WATER_HEIGHT - 0.1, xz.y)
		pad.pad_radius = _rng.randf_range(0.75, 1.15)
		pad.pad_voxels = _rng.randi_range(20, 34)
		pad.init_at(pad.global_position, SUBSTRATE_DEPTH)
		_lily_pads.append(pad)


# Spawn a single floating-plant clump from a genome dict at a world-space
# position. Used by initial stocking, propagation, save-restore, and the
# Creature Creator. Registered into _floaters so it drifts + propagates.
func _add_floater_at(pos: Vector3, genome: Dictionary = {}) -> FloatingPlant:
	var container := get_node_or_null("Floaters")
	if container == null:
		container = Node3D.new()
		container.name = "Floaters"
		add_child(container)
	var g: Dictionary = FloaterGenome.enrich(genome if not genome.is_empty() else _random_floater_genome())
	var fp := FloatingPlant.new()
	container.add_child(fp)
	fp.position = pos
	fp.init_genome(g)
	fp.set_meta("phase", randf() * TAU)
	if g.has("id"):
		fp.id = String(g.id)
	if g.has("linked_parent_id"):
		fp.linked_parent_id = String(g.linked_parent_id)
		fp.tether_timer = float(g.get("tether_timer", 0.0))
	if g.has("rot_y"):
		fp.rotation.y = float(g.rot_y)
	if g.has("chain_siblings"):
		fp.chain_siblings = int(g.chain_siblings)
	_floaters.append(fp)
	_floater_vel[fp.get_instance_id()] = Vector3.ZERO
	return fp


# Public entry point for the Creature Creator: drop a custom floating plant
# at a random surface spot. Creates the Floaters container if it's missing
# (e.g. on an empty / guided tank).
func spawn_floating_plant(genome: Dictionary) -> bool:
	# Player placement — allow packing the surface fairly tight; natural
	# propagation uses a lower threshold in _floater_growth_step().
	if floater_coverage() > 0.92:
		return false
	var xz: Vector2 = _sample_surface_xz(0.4, 0.34)
	_add_floater_at(
		clamp_xyz_in_tank(Vector3(xz.x, floater_surface_y(), xz.y), 0.35),
		genome.duplicate(true))
	return true


func spawn_coral_from_genome(genome: Dictionary) -> bool:
	if plants_root == null or sim == null:
		return false
	var reach: float = 0.45
	var xz: Vector2 = _sample_substrate_xz(0.35, 0.50, reach)
	var fit: Vector2 = clamp_plant_site(xz.x, xz.y, reach, 0.28)
	if not fits_plant_at(fit.x, fit.y, reach, 0.28):
		return false
	if _is_hardscape_occupied(fit.x, fit.y, 0.45):
		return false
	var pos: Vector3 = clamp_xyz_in_tank(spawn_position_on_floor(fit.x, fit.y), 0.3)
	var c := Coral.new()
	plants_root.add_child(c)
	c.global_position = pos
	c.coral_form = String(genome.get("coral_form", "dome"))
	c.tip_color = genome.get("tip_color", Color8(255, 245, 215))
	if genome.get("ramp_override") is Array and (genome["ramp_override"] as Array).size() == 6:
		c.ramp_override = (genome["ramp_override"] as Array).duplicate()
	c.water_surface_y = WATER_HEIGHT
	c.generation = int(genome.get("generation", 0))
	c.init(1, {
		"max_height": int(genome.get("max_height", 12)),
		"growth_rate": float(genome.get("growth_rate", 0.18)),
		"sway_amplitude": float(genome.get("sway_amplitude", 0.08)),
	})
	sim.register_plant(c)
	return true


func _random_floater_genome() -> Dictionary:
	var roll: float = randf()
	var morph: String = "duckweed"
	if roll < 0.14:
		morph = "frogbit"
	elif roll < 0.24:
		morph = "salvinia"
	elif roll < 0.30:
		morph = "water_lettuce"
	elif roll < 0.34:
		morph = "red_root"
	elif roll < 0.38:
		morph = "azolla"
	elif roll < 0.41:
		morph = "water_hyacinth"
	elif roll < 0.44:
		morph = "water_spangle"
	var hue: float = _rng.randf_range(0.22, 0.36)
	var base_c: Color = Color.from_hsv(hue, _rng.randf_range(0.45, 0.72), _rng.randf_range(0.40, 0.60))
	var tip_c: Color = Color.from_hsv(fposmod(hue - 0.03, 1.0), _rng.randf_range(0.40, 0.65), _rng.randf_range(0.62, 0.85))
	var leaf_size: float = 0.2
	var leaf_count: int = 3
	match morph:
		"frogbit":
			leaf_size = _rng.randf_range(0.34, 0.46)
			leaf_count = _rng.randi_range(5, 7)
		"salvinia", "water_spangle":
			leaf_size = _rng.randf_range(0.24, 0.32)
			leaf_count = _rng.randi_range(4, 6)
		"water_lettuce", "water_hyacinth":
			leaf_size = _rng.randf_range(0.34, 0.44)
			leaf_count = _rng.randi_range(6, 8)
		"azolla":
			leaf_size = _rng.randf_range(0.14, 0.20)
			leaf_count = _rng.randi_range(3, 5)
		"red_root":
			leaf_size = _rng.randf_range(0.22, 0.30)
			leaf_count = _rng.randi_range(2, 4)
		_:
			leaf_size = _rng.randf_range(0.16, 0.22)
			leaf_count = _rng.randi_range(1, 3)
	return FloaterGenome.enrich({
		"morph": morph,
		"leaf_size": leaf_size * randf_range(0.85, 1.15),
		"leaf_count": leaf_count,
		"root_length": _rng.randf_range(0.25, 0.6),
		"base_color": base_c,
		"tip_color": tip_c,
		"spread_rate": _rng.randf_range(0.8, 1.2),
	})


func _mutate_floater_genome(g: Dictionary) -> Dictionary:
	var gen: int = int(g.get("generation", 0)) + 1
	var out: Dictionary = FloaterGenome.duplicate_mutate(g, gen)
	out["base_color"] = FloatingPlant._to_color(g.get("base_color", Color8(70, 130, 60))).lerp(
		Color(randf(), randf() * 0.6 + 0.3, randf() * 0.5), 0.07)
	out["tip_color"] = FloatingPlant._to_color(g.get("tip_color", Color8(120, 180, 90))).lerp(
		Color(randf(), randf() * 0.7 + 0.3, randf() * 0.5), 0.07)
	out["parent_lineage"] = String(g.get("plant_name", g.get("morph", "floater")))
	return out


# Vector2i keys: query_floaters_in_radius probes a 7x7 block of cells per call
# and the environment field calls it for every 1 m cell 4x a second, so the old
# "%d_%d" String keys cost ~10k string formats per field rebuild.
func _floater_cell_key(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / _FLOATER_CELL)), int(floor(z / _FLOATER_CELL)))


func _rebuild_floater_grid() -> void:
	_floater_grid.clear()
	_floater_by_id.clear()
	for f in _floaters:
		if not is_instance_valid(f) or not (f is FloatingPlant):
			continue
		var fp: FloatingPlant = f
		if fp.id != "":
			_floater_by_id[fp.id] = fp
		var key: Vector2i = _floater_cell_key(fp.position.x, fp.position.z)
		if not _floater_grid.has(key):
			_floater_grid[key] = []
		(_floater_grid[key] as Array).append(fp)


func _is_active_floater(fp: FloatingPlant) -> bool:
	return is_instance_valid(fp) and fp.is_surface_active()


func query_floaters_in_radius(pos: Vector3, radius: float, active_only: bool = false) -> Array:
	var out: Array = []
	var r_cells: int = int(ceil(radius / _FLOATER_CELL)) + 1
	var cx: int = int(floor(pos.x / _FLOATER_CELL))
	var cz: int = int(floor(pos.z / _FLOATER_CELL))
	var r2: float = radius * radius
	for dx in range(-r_cells, r_cells + 1):
		for dz in range(-r_cells, r_cells + 1):
			var key := Vector2i(cx + dx, cz + dz)
			if not _floater_grid.has(key):
				continue
			for fp in _floater_grid[key]:
				if not is_instance_valid(fp):
					continue
				if active_only and fp is FloatingPlant and not _is_active_floater(fp):
					continue
				var d2: float = (fp.position - pos).length_squared()
				if d2 <= r2:
					out.append(fp)
	return out


# Nudge a budding spawn away from neighbors so daughters don't stack on parents.
func _floater_spawn_position(anchor: Vector3, offset: Vector3) -> Vector3:
	var pos: Vector3 = anchor + offset
	pos.y = floater_surface_y()
	var base_r: float = maxf(0.22, offset.length())
	for attempt in 6:
		var crowded: bool = false
		for nb in query_floaters_in_radius(pos, 0.3, true):
			var other: FloatingPlant = nb
			var sep: Vector3 = pos - other.position
			sep.y = 0.0
			if sep.length_squared() < 0.09:
				crowded = true
				break
		if not crowded:
			break
		var ang: float = randf() * TAU
		var r: float = base_r + 0.16 + float(attempt) * 0.14
		pos = anchor + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		pos.y = floater_surface_y()
	return clamp_xyz_in_tank(pos, 0.35)


# Disturbed-mat scatter (#40): outward impulse on feed drop / large ripple.
func scatter_floaters_at(pos: Vector3, radius: float, strength: float = 1.0) -> void:
	for fp in query_floaters_in_radius(pos, radius):
		if not (fp is FloatingPlant):
			continue
		var away: Vector3 = (fp as FloatingPlant).position - pos
		away.y = 0.0
		if away.length_squared() < 1e-4:
			away = Vector3(randf() - 0.5, 0, randf() - 0.5)
		var iid: int = fp.get_instance_id()
		_floater_vel[iid] = _floater_vel.get(iid, Vector3.ZERO) + away.normalized() * strength * 0.35


# Per-clump growth orchestration (Floaters v2). Replaces aggregate dieback.
func _sanitize_floater_positions() -> void:
	var surface_y: float = floater_surface_y()
	for f in _floaters:
		if not is_instance_valid(f) or not (f is FloatingPlant):
			continue
		_sanitize_floater_node(f as FloatingPlant, surface_y)


func _sanitize_floater_node(fp: FloatingPlant, surface_y: float) -> void:
	fp.ensure_finite_transform()
	var iid: int = fp.get_instance_id()
	if not is_finite(fp.position.x) or not is_finite(fp.position.y) or not is_finite(fp.position.z):
		var xz: Vector2 = _sample_surface_xz(0.35, 0.34)
		fp.position = Vector3(xz.x, surface_y, xz.y)
		_floater_vel.erase(iid)
	var margin: float = _floater_glass_margin(fp)
	var clamped: Vector2 = clamp_xz_in_tank(fp.position.x, fp.position.z, margin, surface_y)
	fp.position.x = clamped.x
	fp.position.z = clamped.y
	fp.position.y = surface_y - fp.surface_sink()
	var vel: Variant = _floater_vel.get(iid, Vector3.ZERO)
	if vel is Vector3 and not (vel as Vector3).is_finite():
		_floater_vel[iid] = Vector3.ZERO
	fp.ensure_finite_transform()


func _floater_growth_step() -> void:
	_sanitize_floater_positions()
	var live: Array = []
	for f in _floaters:
		if is_instance_valid(f):
			live.append(f)
	_floaters = live
	if live.is_empty():
		return
	for fp_flags in live:
		if fp_flags is FloatingPlant and not fp_flags.get_meta("render_flags", false):
			(fp_flags as FloatingPlant).apply_render_flags()
			fp_flags.set_meta("render_flags", true)
			(fp_flags as FloatingPlant).ensure_finite_transform()
	var cap: int = WorldFloaterManager.duckweed_cap(sim, _surface_floater_capacity())
	var active_n: int = 0
	for fp0 in live:
		if fp0 is FloatingPlant and _is_active_floater(fp0):
			active_n += 1
	var coverage: float = clampf(float(active_n) / float(maxi(1, cap)), 0.0, 1.0)
	var compact: float = clampf((coverage - 0.5) / 0.5, 0.0, 1.0)
	var dt_step: float = FLOATER_GROWTH_INTERVAL
	var to_remove: Array = []
	var spawn_queue: Array = []
	# Over-cap mats: drop dormant turions immediately instead of letting hundreds
	# of invisible nodes accumulate (mesh + tick cost with no visual payoff).
	if live.size() > cap:
		for fp_purge in live:
			if fp_purge is FloatingPlant and (fp_purge as FloatingPlant).turion_buried:
				to_remove.append(fp_purge)
	_rebuild_floater_grid()
	for fp in live:
		if not (fp is FloatingPlant):
			continue
		var floater: FloatingPlant = fp
		if floater.turion_buried:
			floater.turion_age_s += dt_step
			if floater.turion_age_s > 90.0 or floater.should_remove():
				to_remove.append(floater)
			continue
		# Neighbor density for self-shade + edge bronze (#16, #50)
		var neighbors: Array = query_floaters_in_radius(
			floater.position, floater.effective_shade_radius(), true)
		floater.set_neighbor_density(clampf(float(neighbors.size()) / 6.0, 0.0, 1.0))
		floater.tick(dt_step, self, sim)
		if floater.should_remove():
			to_remove.append(floater)
			continue
		if floater.has_pending_bud():
			var bud: Dictionary = floater.consume_pending_bud()
			var bud_offset: Vector3 = bud.get("offset", Vector3(0.5, 0, 0.5))
			if compact > 0.0:
				# Crowded mats should spread outward, not spawn on top of parents.
				bud_offset *= lerpf(1.0, 1.55, compact)
			var child_g: Dictionary = _mutate_floater_genome(bud.get("genome", floater.get_genome()))
			child_g["linked_parent_id"] = String(bud.get("parent_id", floater.id))
			child_g["chain_siblings"] = int(bud.get("chain", 0))
			child_g["tether_timer"] = 0.0
			spawn_queue.append({
				"pos": _floater_spawn_position(floater.position, bud_offset),
				"genome": child_g,
				"tether_offset": bud_offset,
			})
	# Nutrient bloom burst (#15) — duckweed morph spreads faster at high nutrients
	if sim != null and float(sim.get("bloom_intensity")) > 0.82:
		for fp2 in live:
			if fp2 is FloatingPlant and (fp2 as FloatingPlant).morph == "duckweed":
				(fp2 as FloatingPlant).vitality = minf(1.0, (fp2 as FloatingPlant).vitality + 0.008)
	# Evapotranspiration haze (#29)
	if coverage > 0.65 and randf() < 0.08:
		_maybe_add_mineral_spot()
	# Thin overcrowded mats before spawning more (legacy saves, bloom bursts).
	if active_n > cap:
		var thin: Array = []
		for fp_thin in live:
			if fp_thin is FloatingPlant and _is_active_floater(fp_thin) \
					and not to_remove.has(fp_thin):
				thin.append(fp_thin)
		thin.sort_custom(func(a, b): return (a as FloatingPlant).vitality < (b as FloatingPlant).vitality)
		var excess: int = mini(thin.size(), active_n - cap)
		for ti in excess:
			var doomed: FloatingPlant = thin[ti]
			doomed.vitality = 0.0
			to_remove.append(doomed)
		coverage = clampf(float(active_n - excess) / float(maxi(1, cap)), 0.0, 1.0)
	# Spawn children under cap
	var n: int = active_n
	for victim in to_remove:
		if victim is FloatingPlant and _is_active_floater(victim):
			n -= 1
	var spawn_cap_coverage: float = WorldFloaterManager.PROPAGATION_COVERAGE_MAX
	for sq in spawn_queue:
		if n >= cap or coverage > spawn_cap_coverage:
			break
		var sp: Vector3 = sq.pos
		sp.y = floater_surface_y()
		if _is_inside_tank(sp.x, sp.z, 0.4):
			var child_fp: FloatingPlant = _add_floater_at(sp, sq.genome)
			if sq.has("tether_offset"):
				child_fp.set_meta("tether_offset", sq.tether_offset)
			n += 1
			coverage = clampf(float(n) / float(maxi(1, cap)), 0.0, 1.0)
	for victim in to_remove:
		if victim is FloatingPlant:
			var vid: String = (victim as FloatingPlant).id
			if vid != "":
				_floater_by_id.erase(vid)
		_floaters.erase(victim)
		_floater_vel.erase(victim.get_instance_id())
		victim.queue_free()


# Live surface-active floater count + coverage (turion-buried clumps excluded).
func floater_count() -> int:
	var n: int = 0
	for f in _floaters:
		if f is FloatingPlant and _is_active_floater(f):
			n += 1
	return n


func floater_total() -> int:
	var n: int = 0
	for f in _floaters:
		if is_instance_valid(f):
			n += 1
	return n


func floater_coverage() -> float:
	var cap: int = WorldFloaterManager.duckweed_cap(sim, _surface_floater_capacity())
	if cap <= 0:
		return 0.0
	return clampf(float(floater_count()) / float(cap), 0.0, 1.0)


func light_penetration_at(world_pos: Vector3) -> float:
	if _env_field_ready:
		var cell := _env_cell(world_pos)
		if _env_light.has(cell):
			return float(_env_light[cell])
	return _light_penetration_uncached(world_pos)


func effective_warmth_at(world_pos: Vector3) -> float:
	if _env_field_ready:
		var cell := _env_cell(world_pos)
		if _env_warmth.has(cell):
			return float(_env_warmth[cell])
	return _warmth_uncached(world_pos)


func _env_cell(world_pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / ENV_FIELD_CELL)),
		int(floor(world_pos.z / ENV_FIELD_CELL)))


func _refresh_environment_field(sdt: float) -> void:
	_env_field_t += sdt
	if _env_field_t < ENV_FIELD_REBUILD_S and _env_field_ready:
		return
	_rebuild_environment_field()


func _rebuild_environment_field() -> void:
	_env_field_t = 0.0
	_env_field_ready = true
	_env_light.clear()
	_env_warmth.clear()
	var dl: float = SimGate.daylight(sim, 1.0)
	var heater_on: bool = true
	if _cfg_node != null and _cfg_node.get("heater_enabled") != null:
		heater_on = not not _cfg_node.heater_enabled
	var sample_y: float = WATER_HEIGHT * 0.42
	# Tank-wide inputs are constant for the whole rebuild: resolve them once
	# instead of per cell (floater_coverage() walks every floater; the warmth
	# inputs re-read TankConfig + the environment profile).
	var coverage: float = floater_coverage()
	var bloom: float = float(sim.bloom_intensity) if sim != null else 0.0
	var light_warmth: float = WorldWaterVisuals.light_warmth_of(_cfg_node)
	var room_warmth: float = WorldWaterVisuals.room_warmth_of(_cfg_node)
	var x0: int = int(floor(-TANK_HALF_W / ENV_FIELD_CELL))
	var x1: int = int(ceil(TANK_HALF_W / ENV_FIELD_CELL))
	var z0: int = int(floor(-TANK_HALF_D / ENV_FIELD_CELL))
	var z1: int = int(ceil(TANK_HALF_D / ENV_FIELD_CELL))
	for ix in range(x0, x1 + 1):
		for iz in range(z0, z1 + 1):
			var wx: float = (float(ix) + 0.5) * ENV_FIELD_CELL
			var wz: float = (float(iz) + 0.5) * ENV_FIELD_CELL
			if not _is_inside_tank(wx, wz, 0.25):
				continue
			var cell := Vector2i(ix, iz)
			var pos := Vector3(wx, sample_y, wz)
			_env_light[cell] = _light_penetration_with(pos, coverage, bloom)
			_env_warmth[cell] = WorldWaterVisuals.warmth_from(
				pos, light_warmth, room_warmth, _heater_world_pos, dl, heater_on)


func _light_penetration_uncached(world_pos: Vector3) -> float:
	var bloom: float = float(sim.bloom_intensity) if sim != null else 0.0
	return _light_penetration_with(world_pos, floater_coverage(), bloom)


func _light_penetration_with(world_pos: Vector3, coverage: float, bloom: float) -> float:
	var nearby: Array = query_floaters_in_radius(
		world_pos, WorldWaterVisuals.LOCAL_SHADE_RADIUS, true)
	var local_shade: float = WorldWaterVisuals.local_floater_shade_at(world_pos, nearby)
	local_shade = maxf(local_shade, _lily_pad_shade_at(world_pos))
	return WorldWaterVisuals.light_penetration(
		local_shade, coverage, bloom, tannins)


func _warmth_uncached(world_pos: Vector3) -> float:
	var dl: float = SimGate.daylight(sim, 1.0)
	var heater_on: bool = true
	if _cfg_node != null and _cfg_node.get("heater_enabled") != null:
		heater_on = not not _cfg_node.heater_enabled
	return WorldWaterVisuals.effective_warmth_at(
		world_pos, sim, _cfg_node, _heater_world_pos, dl, heater_on)


func _ensure_pearling_pool() -> void:
	if _pearling_pool_root == null:
		_pearling_pool_root = Node3D.new()
		_pearling_pool_root.name = "PearlingPool"
		add_child(_pearling_pool_root)
	while _pearling_pool.size() < PEARLING_POOL_SIZE:
		var p := GPUParticles3D.new()
		p.emitting = false
		p.amount = 6
		p.lifetime = 4.0
		p.local_coords = false
		p.visible = false
		p.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 8, 4))
		_pearling_pool_root.add_child(p)
		_pearling_pool.append(p)


func _pearling_owner_of(emitter: GPUParticles3D) -> Variant:
	if emitter.has_meta(&"pearling_owner"):
		return emitter.get_meta(&"pearling_owner")
	return null


func claim_pearling_emitter(plant: Node3D) -> GPUParticles3D:
	if plant == null:
		return null
	_ensure_pearling_pool()
	for e in _pearling_pool:
		if _pearling_owner_of(e) == plant:
			e.visible = true
			return e
	for e in _pearling_pool:
		var pool_owner: Variant = _pearling_owner_of(e)
		if pool_owner == null or not is_instance_valid(pool_owner):
			e.set_meta(&"pearling_owner", plant)
			e.visible = true
			if e.get_parent() != plant:
				e.reparent(plant)
			return e
	var cam := get_viewport().get_camera_3d()
	var plant_d: float = plant.global_position.distance_squared_to(cam.global_position) if cam != null else 0.0
	var farthest: GPUParticles3D = null
	var farthest_d: float = plant_d
	for e in _pearling_pool:
		var owner_v: Variant = _pearling_owner_of(e)
		if not (owner_v is Node3D):
			continue
		var pool_owner_node := owner_v as Node3D
		var d: float = pool_owner_node.global_position.distance_squared_to(cam.global_position) if cam != null else 0.0
		if d > farthest_d:
			farthest_d = d
			farthest = e
	if farthest != null:
		var old: Variant = _pearling_owner_of(farthest)
		if old is Node3D and (old as Node3D).has_method("release_pearling_emitter"):
			pass
		farthest.emitting = false
		farthest.set_meta(&"pearling_owner", plant)
		farthest.visible = true
		if farthest.get_parent() != plant:
			farthest.reparent(plant)
		return farthest
	return null


func release_pearling_emitter(plant: Node3D) -> void:
	if plant == null:
		return
	for e in _pearling_pool:
		if _pearling_owner_of(e) == plant:
			e.emitting = false
			e.visible = false
			e.remove_meta(&"pearling_owner")
			if _pearling_pool_root != null and e.get_parent() != _pearling_pool_root:
				e.reparent(_pearling_pool_root)
			break


func surface_warmth_at(world_pos: Vector3) -> float:
	var dl: float = SimGate.daylight(sim, 1.0)
	var heater_on: bool = true
	if _cfg_node != null and _cfg_node.get("heater_enabled") != null:
		heater_on = not not _cfg_node.heater_enabled
	return WorldWaterVisuals.surface_warmth_at(
		world_pos, _cfg_node, _heater_world_pos, dl, heater_on)


func _epiphyte_spawn_scalar() -> float:
	var base: float = biofilm_progress
	if base < 0.08 and _cfg_node != null:
		var mode: String = String(_cfg_node.get("cycle_start_mode") if _cfg_node.get("cycle_start_mode") != null else "fresh")
		base = 0.42 if mode == "established" else 0.14
	return clampf(base / 0.42, 0.10, 1.0)


# ---- Ambient world save / restore (save v4) ----

func ambient_to_save() -> Dictionary:
	var minerals: Array = []
	for spot in _mineral_spots:
		if is_instance_valid(spot):
			minerals.append(SaveHelpers.vec3_to_array(spot.position))
	var lilies: Array = []
	for lp in _lily_pads:
		if not is_instance_valid(lp):
			continue
		lilies.append({
			"pos": SaveHelpers.vec3_to_array(lp.global_position),
			"pad_radius": float(lp.pad_radius) if lp.get("pad_radius") != null else 0.95,
			"pad_voxels": int(lp.pad_voxels) if lp.get("pad_voxels") != null else 28,
			"stem_y": float(lp.stem_y) if lp.get("stem_y") != null else 1.6,
		})
	var math_out: Array = []
	for mp in _math_plants:
		if not is_instance_valid(mp):
			continue
		var entry: Dictionary = {
			"pos": SaveHelpers.vec3_to_array(mp.global_position),
			"kind": String(mp.get_meta("math_kind", "")),
		}
		if mp.get("a") != null:
			entry["a"] = float(mp.a)
			entry["b"] = float(mp.b)
			entry["total_turns"] = float(mp.total_turns)
			entry["y_per_turn"] = float(mp.y_per_turn)
		if mp.get("height_voxels") != null:
			entry["height_voxels"] = int(mp.height_voxels)
			entry["head_voxels"] = int(mp.head_voxels)
		if mp.get("depth") != null:
			entry["depth"] = int(mp.depth)
			entry["children"] = int(mp.children)
		math_out.append(entry)
	return {
		"tannins": tannins,
		"biofilm_progress": biofilm_progress,
		"mineral_spots": minerals,
		"lily_pads": lilies,
		"math_plants": math_out,
		"plant_lineages": plant_lineages.to_save_dict(),
	}


func flush_chemistry_visuals() -> void:
	# REFINEMENT_II #93 — water/light visuals match chemistry immediately after load.
	if sim == null:
		return
	var fresh: Dictionary = WorldAtmosphere.day_night_lighting(sim, _cfg_node)
	_cached_lighting = fresh
	var bloom: float = float(sim.bloom_intensity)
	var wc = sim.water_chemistry if sim.get("water_chemistry") != null else null
	var atm: Dictionary = _cached_lighting.get("atmosphere", {})
	var pair: Array = WorldAtmosphere.clean_water_colors(_cfg_node, C_WATER_SHALLOW, C_WATER_DEEP)
	var shallow_c: Color = pair[0]
	var deep_c: Color = pair[1]
	var wc_fresh: Dictionary = WorldAtmosphere.water_column_bundle(
		tannins, bloom, floater_coverage(), wc,
		shallow_c, deep_c, float(atm.get("tannin_affinity", 0.0)))
	_cached_water_column = wc_fresh
	# Nudge the 10 Hz cosmetic tick on the next _process frame (light/sky/etc.).
	_ambient_accum = AMBIENT_VISUAL_INTERVAL
	if _water_material_ref != null and not _cached_water_column.is_empty():
		var ln_w: Dictionary = _cached_lighting
		var column: Dictionary = _cached_water_column
		var atm2: Dictionary = ln_w.get("atmosphere", {})
		var ice: float = WorldAtmosphere.ice_lens_uniform(ln_w, atm2)
		WorldAtmosphere.apply_water_shader(_water_material_ref, column, ln_w, ice)
		WorldAtmosphere.apply_water_preset_bias(_water_material_ref, _cfg_node, column)
		WorldAtmosphere.apply_tank_depth_bias(_water_material_ref, _cfg_node)
		_water_material_ref.set_shader_parameter("vessel_style", _vessel_style())
		_apply_water_clarity()
		_apply_water_sparkle()
		_apply_water_fresh()


func restore_ambient(d: Variant) -> void:
	if _active_substrate_profile.get("is_saltwater", false):
		return
	var had_data: bool = d is Dictionary and not (d as Dictionary).is_empty()
	if had_data:
		var amb: Dictionary = d
		tannins = clampf(float(amb.get("tannins", tannins)), 0.0, 1.0)
		biofilm_progress = clampf(float(amb.get("biofilm_progress", biofilm_progress)), 0.0, 0.7)
		_clear_mineral_spots()
		for pos_a in amb.get("mineral_spots", []):
			if pos_a is Array:
				_add_mineral_spot_at(SaveHelpers.array_to_vec3(pos_a, Vector3.ZERO))
		_restore_lily_pads_from_save(amb.get("lily_pads", []))
		_restore_math_plants_from_save(amb.get("math_plants", []))
		var lineage_v: Variant = amb.get("plant_lineages", {})
		if lineage_v is Dictionary:
			plant_lineages.from_save_dict(lineage_v)
		_apply_biofilm_tints()
	elif _lily_pads.is_empty() and _math_plants.is_empty():
		_spawn_lily_pads()
		_spawn_math_plants()


func backfill_legacy_ambient(tank_age_s: float) -> void:
	if _active_substrate_profile.get("is_saltwater", false):
		return
	if tank_age_s < WaterChemistry.SIM_DAY_S * 3.0:
		return
	if not _driftwood_voxels.is_empty() or tannins > 0.02:
		var age_days: float = tank_age_s / WaterChemistry.SIM_DAY_S
		tannins = maxf(tannins, clampf(age_days / 30.0, 0.12, 0.42))
	biofilm_progress = maxf(biofilm_progress,
		clampf(tank_age_s / (WaterChemistry.SIM_DAY_S * 14.0) * 0.52, 0.15, 0.55))
	_apply_biofilm_tints()


func _clear_mineral_spots() -> void:
	for spot in _mineral_spots:
		if is_instance_valid(spot):
			spot.queue_free()
	_mineral_spots.clear()


func wipe_mineral_spots_near(pos: Vector3, radius: float = 0.48) -> int:
	var removed: int = 0
	var r2: float = radius * radius
	for i in range(_mineral_spots.size() - 1, -1, -1):
		var spot: MeshInstance3D = _mineral_spots[i]
		if not is_instance_valid(spot):
			_mineral_spots.remove_at(i)
			continue
		if spot.global_position.distance_squared_to(pos) < r2:
			spot.queue_free()
			_mineral_spots.remove_at(i)
			removed += 1
	return removed


func _add_mineral_spot_at(pos: Vector3) -> void:
	if _mineral_spots.size() >= MINERAL_SPOT_CAP:
		return
	var glass_root := get_node_or_null("Glass")
	if glass_root == null:
		return
	var spot := MeshInstance3D.new()
	spot.mesh = VoxelMat.get_box(Vector3(0.10, 0.06, 0.10))
	spot.material_override = VoxelMat.make(Color8(225, 230, 235))
	spot.position = pos
	glass_root.add_child(spot)
	_mineral_spots.append(spot)


func _restore_lily_pads_from_save(arr: Variant) -> void:
	if not (arr is Array) or (arr as Array).is_empty():
		return
	var container := get_node_or_null("LilyPads")
	if container == null:
		container = Node3D.new()
		container.name = "LilyPads"
		add_child(container)
	var pad_script := load("res://scripts/lily_pad.gd")
	for e in arr:
		if not (e is Dictionary):
			continue
		var d: Dictionary = e
		var pad = pad_script.new()
		container.add_child(pad)
		pad.pad_radius = float(d.get("pad_radius", 0.95))
		pad.pad_voxels = int(d.get("pad_voxels", 28))
		var pos: Vector3 = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
		pad.global_position = clamp_xyz_in_tank(pos, 0.35)
		pad.init_at(pad.global_position, float(d.get("stem_y", SUBSTRATE_DEPTH)))
		_lily_pads.append(pad)


func _restore_math_plants_from_save(arr: Variant) -> void:
	if not (arr is Array) or (arr as Array).is_empty():
		return
	var container := get_node_or_null("MathPlants")
	if container == null:
		container = Node3D.new()
		container.name = "MathPlants"
		add_child(container)
	for e in arr:
		if not (e is Dictionary):
			continue
		var d: Dictionary = e
		var kind: String = String(d.get("kind", ""))
		var pos: Vector3 = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
		pos = clamp_xyz_in_tank(pos, 0.35)
		if kind == "nautilus":
			var p = load("res://scripts/nautilus_plant.gd").new()
			container.add_child(p)
			p.a = float(d.get("a", 0.04))
			p.b = float(d.get("b", 0.11))
			p.total_turns = float(d.get("total_turns", 3.4))
			p.y_per_turn = float(d.get("y_per_turn", 0.72))
			p.set_meta("math_kind", "nautilus")
			var ramp: Array = [
				Color8(20, 60, 30), Color8(40, 95, 50), Color8(60, 130, 70),
				Color8(90, 170, 95), Color8(140, 210, 130),
			]
			p.init_at(pos, ramp)
			_math_plants.append(p)
		elif kind == "cattail":
			var p = load("res://scripts/cattail_plant.gd").new()
			container.add_child(p)
			p.height_voxels = int(d.get("height_voxels", 22))
			p.head_voxels = int(d.get("head_voxels", 5))
			p.water_surface_y = WATER_HEIGHT
			p.set_meta("math_kind", "cattail")
			p.init_at(pos, Color8(110, 145, 75), Color8(110, 78, 48), Color8(95, 140, 75))
			_math_plants.append(p)
		elif kind == "moss":
			var p = load("res://scripts/fractal_moss.gd").new()
			container.add_child(p)
			p.depth = int(d.get("depth", 2))
			p.children = int(d.get("children", 4))
			p.set_meta("math_kind", "moss")
			var moss_ramp: Array = [
				Color8(25, 65, 40), Color8(45, 95, 55), Color8(75, 130, 70),
				Color8(110, 170, 95), Color8(150, 200, 125),
			]
			p.init_at(pos, moss_ramp)
			_math_plants.append(p)


# ---- Floater save / restore (called by SimDriver save_state / load_state) ----

func floaters_to_save() -> Array:
	var out: Array = []
	for f in _floaters:
		if is_instance_valid(f) and f is FloatingPlant:
			out.append((f as FloatingPlant).to_state())
	return out


func restore_floaters(arr: Variant) -> void:
	# Pre-feature saves have no floater data — fall back to a default spawn so
	# old tanks don't suddenly lose their surface plants.
	if arr == null or not (arr is Array) or (arr as Array).is_empty():
		if _floaters.is_empty():
			_spawn_floaters()
		return
	for e in arr:
		if not (e is Dictionary):
			continue
		var d: Dictionary = FloaterGenome.enrich(e)
		var pos: Vector3 = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
		if pos.length_squared() < 1e-4:
			var xz: Vector2 = _sample_surface_xz(0.35, 0.34)
			pos = Vector3(xz.x, floater_surface_y(), xz.y)
		elif absf(pos.y - WATER_HEIGHT) < 0.25:
			pos.y = floater_surface_y()
		var fp: FloatingPlant = _add_floater_at(pos, d)
		if d.has("vitality"):
			fp.vitality = clampf(float(d.vitality), 0.0, 1.0)
		if d.has("id"):
			fp.id = String(d.id)
		if d.has("bud_stage"):
			fp.bud_stage = int(d.bud_stage)
		if d.has("flower_stage"):
			fp.flower_stage = int(d.flower_stage)
		if d.has("turion_buried"):
			fp.turion_buried = bool(d.turion_buried)
		if d.has("root_biofilm"):
			fp.root_biofilm = clampf(float(d.root_biofilm), 0.0, 1.0)
		if d.has("root_length_current"):
			fp.root_length_current = float(d.root_length_current)
		if d.has("age_s"):
			fp.age_s = float(d.age_s)


func spawn_moment_ring(pos: Vector3) -> void:
	var soft: bool = AccessibilityRuntime.avoid_flashes()
	var mote_color: Color = Color(0.62, 0.58, 0.5) if soft else Color(0.95, 0.92, 0.78)
	var rise: float = 0.04 if soft else 0.2
	var life: float = 2.2 if soft else 1.1
	for i in 8:
		var mote := MeshInstance3D.new()
		mote.mesh = VoxelMat.get_box(Vector3(0.04, 0.04, 0.04))
		mote.material_override = VoxelMat.make(mote_color)
		add_child(mote)
		var ang: float = float(i) / 8.0 * TAU
		mote.global_position = pos + Vector3(cos(ang) * 0.18, 0.05, sin(ang) * 0.18)
		var tw := mote.create_tween()
		tw.tween_property(mote, "position", mote.position + Vector3(cos(ang) * 0.35, rise, sin(ang) * 0.35), life)
		tw.tween_callback(mote.queue_free)


var _memorials_restored: bool = false


func place_memorial(for_fish: String, pos: Vector3) -> void:
	if for_fish == "":
		return
	var floor_y: float = column_surface_y(pos.x, pos.z)
	var pebble := MeshInstance3D.new()
	pebble.name = "Memorial"
	pebble.mesh = VoxelMat.get_box(Vector3(0.16, 0.09, 0.13))
	pebble.material_override = VoxelMat.make(Color(0.46, 0.43, 0.38))
	pebble.position = Vector3(pos.x, floor_y + 0.05, pos.z)
	pebble.set_meta("for_fish", for_fish)
	add_child(pebble)
	_store_memorial(for_fish, pebble.position)


func _store_memorial(for_fish: String, at: Vector3) -> void:
	if _cfg_node == null:
		return
	var raw: String = String(_cfg_node.get("memorial_stones"))
	var piece: String = "%s@%.2f,%.2f,%.2f" % [for_fish, at.x, at.y, at.z]
	_cfg_node.set("memorial_stones", piece if raw == "" else raw + ";" + piece)


func _restore_memorials() -> void:
	if _memorials_restored or _cfg_node == null:
		return
	_memorials_restored = true
	var raw: String = String(_cfg_node.get("memorial_stones"))
	if raw == "":
		return
	for piece in raw.split(";", false):
		var bits: PackedStringArray = String(piece).split("@", false)
		if bits.size() < 2:
			continue
		var nums: PackedStringArray = bits[1].split(",", false)
		if nums.size() < 3:
			continue
		var pebble := MeshInstance3D.new()
		pebble.name = "Memorial"
		pebble.mesh = VoxelMat.get_box(Vector3(0.16, 0.09, 0.13))
		pebble.material_override = VoxelMat.make(Color(0.46, 0.43, 0.38))
		pebble.position = Vector3(float(nums[0]), float(nums[1]), float(nums[2]))
		pebble.set_meta("for_fish", bits[0])
		add_child(pebble)


func spawn_night_visitor() -> void:
	var mote := MeshInstance3D.new()
	mote.mesh = VoxelMat.get_box(Vector3(0.05, 0.04, 0.08))
	mote.material_override = VoxelMat.make(Color(0.95, 0.86, 0.35))
	add_child(mote)
	var y: float = WATER_HEIGHT + 0.8
	mote.position = Vector3(-TANK_HALF_W - 0.4, y, 0.2)
	var tw := mote.create_tween()
	tw.tween_property(mote, "position", Vector3(TANK_HALF_W + 0.6, y + 0.3, -0.4), 6.0)
	tw.tween_callback(mote.queue_free)


func clear_a_little() -> void:
	_water_fresh_t = maxf(_water_fresh_t, 18.0)


func spawn_jump_splash(pos: Vector3) -> void:
	var surf := Vector3(pos.x, WATER_HEIGHT - 0.02, pos.z)
	var splash_audio := _tank_audio()
	if splash_audio != null and splash_audio.has_method("play_splash_sfx"):
		splash_audio.play_splash_sfx(surf)
	if _visuals != null and _visuals.has_method("spawn_splash_column"):
		_visuals.spawn_splash_column(surf)
	if _visuals != null and _visuals.has_method("spawn_splash_crown"):
		_visuals.spawn_splash_crown(surf)
	spawn_burst_ripple(surf, 0.75)
	spawn_burst_ripple(surf, 1.1)
	spawn_burst_ripple(surf, 1.45)


func spawn_tail_wake(pos: Vector3, back: Vector3) -> void:
	if back.length_squared() < 0.0001:
		back = Vector3(0.0, 0.0, 1.0)
	else:
		back = back.normalized()
	for i in 4:
		if _flow_lane_motes.size() >= FLOW_LANE_MOTE_CAP:
			break
		var mote := MeshInstance3D.new()
		mote.mesh = VoxelMat.get_box(Vector3(0.03, 0.03, 0.045))
		mote.material_override = VoxelMat.make_bubble(Color(0.75, 0.88, 0.95, 0.3))
		add_child(mote)
		mote.global_position = pos + back * (0.1 * float(i + 1))
		_flow_lane_motes.append({
			"node": mote,
			"life": 0.28 + 0.1 * float(i),
			"kind": "wake",
		})


func aerator_column() -> Vector3:
	var at: Variant = _flow_equipment.get("pos", null)
	if at is Vector3:
		return at
	return Vector3(999.0, 999.0, 999.0)


func outflow_point() -> Vector3:
	var outlet_v: Variant = _flow_equipment.get("outlet", null)
	if outlet_v is Vector3:
		return outlet_v
	return Vector3(999.0, 999.0, 999.0)


func _note_surface_food() -> void:
	if _water_material_ref == null or sim == null:
		return
	var crumbs: Array[Vector4] = []
	crumbs.resize(6)
	for i in 6:
		crumbs[i] = Vector4.ZERO
	var n: int = 0
	for bit in sim.waste:
		if n >= 6 or bit == null:
			break
		if int(bit.get("kind")) != 3:
			continue
		if absf(bit.position.y - WATER_HEIGHT) > 0.45:
			continue
		crumbs[n] = Vector4(bit.position.x, bit.position.z, 0.12, 1.0)
		n += 1
	_water_material_ref.set_shader_parameter("surface_food", crumbs)
	_water_material_ref.set_shader_parameter("surface_food_count", n)


func _note_surface_flow() -> void:
	if _flow_field == null:
		return
	var audio: Node = _tank_audio()
	if audio == null or not audio.has_method("set_surface_flow"):
		return
	var spots: Array[Vector3] = [
		Vector3(0.0, WATER_HEIGHT, 0.0),
		Vector3(TANK_HALF_W * 0.4, WATER_HEIGHT, 0.0),
		Vector3(-TANK_HALF_D * 0.3, WATER_HEIGHT, TANK_HALF_D * 0.2),
	]
	var speed: float = 0.0
	for spot in spots:
		speed += _flow_field.sample(spot).length()
	audio.set_surface_flow(clampf(speed / float(spots.size()), 0.0, 1.0))


func min_pixel_world() -> float:
	var px: float = 512.0
	if _cfg_node != null:
		var rw: float = float(_cfg_node.get("render_width"))
		if rw > 1.0:
			px = rw
	return (TANK_HALF_W * 2.0) / px


func spawn_burst_ripple(pos: Vector3, intensity: float = 1.0) -> void:
	if _active_ripples >= _RIPPLE_POOL_SIZE + 6:
		return
	_nudge_lily_pads_near(pos, 1.2 + intensity * 0.35)
	# Intensity scales the final ring size + alpha so different event types
	# can fire visually distinct ripples without each caller building its
	# own MeshInstance3D. Predation strikes near surface → 1.4; fish
	# breach → 1.0; food drop → 1.2; bubble pop on surface → 0.55.
	intensity = clampf(intensity, 0.25, 2.0)
	if _visuals != null:
		_visuals.spawn_pop_spray(pos)
	var ring: MeshInstance3D = _acquire_ripple_ring()
	_active_ripples += 1
	ring.visible = true
	ring.scale = Vector3.ONE
	ring.position = Vector3(pos.x, WATER_HEIGHT - 0.04, pos.z)
	var ring_size: float = 4.0 * intensity
	var final_scale: Vector3 = Vector3(ring_size, 0.6, ring_size)
	final_scale.y = maxf(final_scale.y, min_pixel_world() / 0.04)
	var duration: float = 0.75 * sqrt(intensity)
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", final_scale, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Material albedo fade — duplicate first so we don't tint the shared
	# cached material for every other ripple in the tank.
	var fade_mat: ShaderMaterial = ring.material_override.duplicate() as ShaderMaterial
	ring.material_override = fade_mat
	# Initial alpha scales with intensity so a small bubble-pop ripple is
	# fainter than a fish breach.
	var start_c := Color8(225, 240, 245)
	start_c.a = clampf(intensity * 0.55, 0.22, 0.72)
	fade_mat.set_shader_parameter("albedo", Color(start_c.r, start_c.g, start_c.b, 0.0))
	var peak_c := start_c
	var faded := start_c
	faded.a = 0.0
	var fade_in: float = minf(0.14, duration * 0.22)
	tw.tween_method(_set_ripple_albedo.bind(fade_mat),
		Color(start_c.r, start_c.g, start_c.b, 0.0), peak_c, fade_in) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_ripple_albedo.bind(fade_mat),
		peak_c, faded, duration - fade_in) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		ring.visible = false
		_active_ripples = maxi(0, _active_ripples - 1))


func _acquire_ripple_ring() -> MeshInstance3D:
	if _ripple_pool.is_empty():
		for _i in _RIPPLE_POOL_SIZE:
			var ring := MeshInstance3D.new()
			ring.mesh = VoxelMat.get_box(Vector3(0.45, 0.04, 0.45))
			ring.material_override = VoxelMat.make(Color8(225, 240, 245))
			ring.visible = false
			add_child(ring)
			_ripple_pool.append(ring)
	var ring_node: MeshInstance3D = _ripple_pool[_ripple_pool_i % _ripple_pool.size()]
	_ripple_pool_i += 1
	return ring_node


# Glass tap — concentric meniscus rings expanding from the strike point.
func spawn_glass_tap_ripples(pos: Vector3) -> void:
	if fidelity != null:
		fidelity.note_fingerprint(0.045)
	spawn_burst_ripple(pos, 1.75)
	_spawn_tap_ripple_ring(pos, 0.10, 0.95, 2.4)
	_spawn_tap_ripple_ring(pos, 0.26, 0.78, 3.8)
	_spawn_tap_ripple_ring(pos, 0.44, 0.58, 5.2)
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var ring := pos + Vector3(cos(ang), 0.0, sin(ang)) * 0.35
		stamp_pigment(ring, 0.16, Color(0.9, 0.88, 0.8), -0.12)
	_spawn_glass_face_ring(pos, false)


func _push_surface_dimple(x: float, z: float, strength: float, lift: bool = false) -> void:
	_surface_dimples.append({
		"x": x, "z": z, "s": strength, "life": 1.0, "lift": lift,
	})
	while _surface_dimples.size() > 12:
		_surface_dimples.pop_front()


# Public entry for killifish / surface-fin flicks (#314).
func spawn_surface_dimple(pos: Vector3, strength: float = 0.55) -> void:
	_push_surface_dimple(pos.x, pos.z, clampf(strength, 0.08, 1.4))


func _tick_surface_dimples(dt: float) -> void:
	if _surface_dimples.is_empty():
		return
	var i: int = _surface_dimples.size() - 1
	while i >= 0:
		var e: Dictionary = _surface_dimples[i]
		e["life"] = float(e["life"]) - dt * 0.55
		e["s"] = float(e["s"]) * (1.0 - dt * 0.35)
		if float(e["life"]) <= 0.0 or float(e["s"]) < 0.04:
			_surface_dimples.remove_at(i)
		else:
			_surface_dimples[i] = e
		i -= 1


func _apply_surface_dimples_to_water() -> void:
	if _water_material_ref == null:
		return
	var dimples: Array[Vector4] = []
	dimples.resize(12)
	for i in 12:
		dimples[i] = Vector4.ZERO
	var di: int = 0
	for e in _surface_dimples:
		if di >= 12:
			break
		var lift_z := -1.15 if bool(e.get("lift", false)) else 0.8
		dimples[di] = Vector4(float(e["x"]), float(e["z"]), lift_z, float(e["s"]))
		di += 1
	_water_material_ref.set_shader_parameter("pond_dimple_points", dimples)
	_water_material_ref.set_shader_parameter("dimple_count", di)
	_water_material_ref.set_shader_parameter("tank_half_depth", TANK_HALF_D)
	_water_material_ref.set_shader_parameter("tank_half_width", TANK_HALF_W)
	_push_floor_bounce_tint()


func _push_floor_bounce_tint() -> void:
	if _water_material_ref == null:
		return
	var tint := Vector3(1.08, 1.03, 0.94)
	var cap_v: Variant = _active_substrate_profile.get("cap_color", null)
	if cap_v is Array and (cap_v as Array).size() >= 3:
		var cap := Color8(int(cap_v[0]), int(cap_v[1]), int(cap_v[2]))
		var luma := cap.r * 0.299 + cap.g * 0.587 + cap.b * 0.114
		var gain := lerpf(0.78, 1.12, clampf(luma, 0.0, 1.0))
		tint = Vector3(cap.r, cap.g, cap.b) / maxf(luma, 0.08) * gain
	_water_material_ref.set_shader_parameter("floor_bounce_tint", tint)


var _water_fresh_t: float = 0.0
var _food_film: float = 0.0
var _film_break_t: float = 0.0
var _film_break_xz: Vector2 = Vector2(999.0, 999.0)
var _bubble_pop_t: float = 0.0


func _on_surface_gulp(ev: Dictionary) -> void:
	var p: Variant = ev.get("position", null)
	if p is Vector3:
		var at: Vector3 = p
		_film_break_xz = Vector2(at.x, at.z)
		_film_break_t = 1.0
		var gulp_audio := _tank_audio()
		if gulp_audio != null and gulp_audio.has_method("play_surface_plip"):
			gulp_audio.play_surface_plip(at)


func _water_wave_user_scale() -> float:
	if _cfg_node == null:
		return 1.0
	return clampf(float(_cfg_node.get("water_wave_scale")), 0.0, 2.0)


func _water_sparkle_user_scale() -> float:
	if _cfg_node == null:
		return 1.0
	return clampf(float(_cfg_node.get("water_sparkle_scale")), 0.0, 2.0)


func _apply_water_sparkle() -> void:
	if _water_material_ref == null:
		return
	var sparkle := _water_sparkle_user_scale()
	if absf(sparkle - 1.0) < 0.001:
		return
	var spec: float = float(_water_material_ref.get_shader_parameter("surface_spec_gain"))
	_water_material_ref.set_shader_parameter("surface_spec_gain", spec * sparkle)


# VISUAL_TRUTH #045 — side veil tracks clarity and disturbance, not a fixed 0.42.
func _water_side_veil_amount() -> float:
	const BASE := 0.42
	const CLEAR_MIN := 0.20
	const MURK_MAX := 0.52
	var clear_bias := 0.0
	if sim != null:
		var age_days: float = float(sim.tank_age_s) / WaterChemistry.SIM_DAY_S
		clear_bias += clampf(age_days / 50.0, 0.0, 0.18)
	if not _cached_water_column.is_empty():
		var trans: float = float(_cached_water_column.get("transmittance", 0.55))
		clear_bias += clampf((trans - 0.4) * 0.35, 0.0, 0.16)
		var bact: float = float(_cached_water_column.get("bacterial_bloom", 0.0))
		clear_bias -= bact * 0.14
	if sim != null and sim.filter_intake_pos != Vector3.ZERO:
		clear_bias += 0.1
	var murk := 0.0
	if fidelity != null:
		murk += clampf(fidelity.turbidity_spike * 0.55, 0.0, 0.22)
	murk += clampf(_water_fresh_t / 60.0, 0.0, 1.0) * 0.14
	return clampf(BASE - clear_bias + murk, CLEAR_MIN, MURK_MAX)


func _apply_water_clarity() -> void:
	if _water_material_ref == null or _cfg_node == null:
		return
	var bias := clampf(float(_cfg_node.get("water_clarity_bias")), -1.0, 1.0)
	if absf(bias) < 0.001:
		return
	var haze_scale := clampf(1.0 + bias * 0.55, 0.15, 1.8)
	for key in ["turbidity_haze", "aerial_haze", "depth_fog"]:
		var cur: float = float(_water_material_ref.get_shader_parameter(key))
		_water_material_ref.set_shader_parameter(key, clampf(cur * haze_scale, 0.0, 1.0))


func note_surface_feeding() -> void:
	_food_film = minf(0.55, _food_film + 0.22)
	_food_tin_open = 1.0


func spawn_food_crumbs(at: Vector3) -> void:
	for i in 3:
		var crumb := GPUParticles3D.new()
		crumb.amount = 1
		crumb.lifetime = 2.2
		crumb.one_shot = true
		crumb.position = at + Vector3(float(i - 1) * 0.06, 0.02, 0.0)
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(float(i - 1), -0.2, 0.2)
		pm.initial_velocity_min = 0.05
		pm.initial_velocity_max = 0.18
		pm.gravity = Vector3(0, -0.15, 0)
		crumb.process_material = pm
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.03, 0.02, 0.03)
		mesh.material = VoxelMat.make(Color8(180, 150, 70))
		crumb.draw_pass_1 = mesh
		add_child(crumb)
		crumb.emitting = true
		get_tree().create_timer(2.4).timeout.connect(crumb.queue_free)


func note_water_change() -> void:
	_water_fresh_t = 60.0
	_spawn_change_bubbles()
	var pour_audio := _tank_audio()
	if pour_audio != null and pour_audio.has_method("play_pour_sfx"):
		pour_audio.play_pour_sfx()


func _room_has_window() -> bool:
	if _cfg_node == null or not _cfg_node.has_method("current_environment_profile"):
		return false
	return bool(_cfg_node.current_environment_profile().get("include_window", false))


func _weather_ray_scale() -> float:
	if not _room_has_window():
		return 1.0
	return clampf(float(_room_window_state.get("weather_rays", 1.0)), 0.0, 1.15)


func _tank_audio() -> Node:
	var parent := get_parent()
	if parent == null:
		return null
	return parent.get_node_or_null("AmbientAudio")


func _spawn_change_bubbles() -> void:
	var glass_z: float = TANK_HALF_D - 0.2
	var foam := GPUParticles3D.new()
	foam.name = "ChangeFoam"
	foam.amount = 8
	foam.lifetime = 2.4
	foam.one_shot = true
	foam.explosiveness = 0.15
	foam.position = Vector3(0.0, WATER_HEIGHT - 0.06, glass_z)
	var foam_pm := ParticleProcessMaterial.new()
	foam_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	foam_pm.emission_box_extents = Vector3(0.8, 0.02, 0.04)
	foam_pm.direction = Vector3(0, 1, 0)
	foam_pm.gravity = Vector3.ZERO
	foam_pm.initial_velocity_min = 0.0
	foam_pm.initial_velocity_max = 0.04
	foam.process_material = foam_pm
	var foam_mesh := SphereMesh.new()
	foam_mesh.radius = 0.02
	foam_mesh.height = 0.04
	foam_mesh.radial_segments = 4
	foam_mesh.rings = 1
	foam_mesh.material = VoxelMat.make_bubble(Color(0.9, 0.95, 0.98, 0.4))
	foam.draw_pass_1 = foam_mesh
	add_child(foam)
	foam.emitting = true
	var stuck := GPUParticles3D.new()
	stuck.name = "StuckBubbles"
	stuck.amount = 5
	stuck.lifetime = 5.0
	stuck.one_shot = true
	stuck.explosiveness = 0.0
	stuck.position = Vector3(-TANK_HALF_W * 0.3, WATER_HEIGHT * 0.45, glass_z)
	var stuck_pm := ParticleProcessMaterial.new()
	stuck_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	stuck_pm.emission_box_extents = Vector3(0.15, 0.35, 0.02)
	stuck_pm.direction = Vector3(0, 1, 0)
	stuck_pm.gravity = Vector3(0, 0.12, 0)
	stuck_pm.initial_velocity_min = 0.0
	stuck_pm.initial_velocity_max = 0.01
	stuck.process_material = stuck_pm
	stuck.draw_pass_1 = foam_mesh
	add_child(stuck)
	stuck.emitting = true
	if sim != null and sim.get("plants") != null and not sim.plants.is_empty():
		var plant: Node = sim.plants[0]
		if plant is Node3D:
			var leaf := GPUParticles3D.new()
			leaf.name = "LeafBubbles"
			leaf.amount = 4
			leaf.lifetime = 3.2
			leaf.one_shot = true
			leaf.position = (plant as Node3D).global_position + Vector3(0, 0.15, 0)
			var leaf_pm := ParticleProcessMaterial.new()
			leaf_pm.direction = Vector3(0, 1, 0)
			leaf_pm.gravity = Vector3(0, 0.35, 0)
			leaf_pm.initial_velocity_min = 0.0
			leaf_pm.initial_velocity_max = 0.02
			leaf_pm.spread = 18.0
			leaf.process_material = leaf_pm
			leaf.draw_pass_1 = foam_mesh
			add_child(leaf)
			leaf.emitting = true
			get_tree().create_timer(3.6).timeout.connect(leaf.queue_free)
	get_tree().create_timer(5.2).timeout.connect(func() -> void:
		if is_instance_valid(foam):
			foam.queue_free()
		if is_instance_valid(stuck):
			stuck.queue_free()
	)


func _apply_water_fresh() -> void:
	if _water_fresh_t > 0.0:
		_water_fresh_t = maxf(0.0, _water_fresh_t - 0.1)
	if _water_material_ref == null or _water_fresh_t <= 0.0:
		return
	var k := clampf(_water_fresh_t / 60.0, 0.0, 1.0)
	var turb: float = float(_water_material_ref.get_shader_parameter("turbidity_haze"))
	_water_material_ref.set_shader_parameter("turbidity_haze", turb * (1.0 - 0.62 * k))
	var spec: float = float(_water_material_ref.get_shader_parameter("surface_spec_gain"))
	_water_material_ref.set_shader_parameter("surface_spec_gain", spec * (1.0 + 0.4 * k))


func spawn_feeding_boil(pos: Vector3) -> void:
	var surf_y: float = WATER_HEIGHT - 0.025
	var center := Vector3(pos.x, surf_y, pos.z)
	_push_surface_dimple(pos.x, pos.z, 1.35, true)
	TransientParticlePool.burst(self, "splash", center)
	for i in 10:
		var ang: float = float(i) / 10.0 * TAU + randf_range(-0.25, 0.25)
		var rad: float = randf_range(0.12, 0.62)
		var off := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		spawn_burst_ripple(center + off, randf_range(1.05, 1.75))
		_push_surface_dimple(center.x + off.x, center.z + off.z, randf_range(0.35, 0.95))
	spawn_glass_tap_ripples(center)
	stamp_pigment(center, 0.85, Color(0.72, 0.46, 0.16), 0.4, -1.0)
	for f in _floaters:
		if not is_instance_valid(f) or not (f is FloatingPlant):
			continue
		var fp: FloatingPlant = f
		if fp.position.distance_squared_to(pos) < 9.0:
			var away: Vector3 = fp.position - pos
			away.y = 0.0
			if away.length_squared() > 0.02:
				fp.position += away.normalized() * randf_range(0.25, 0.65)


func _nearest_glass_face(pos: Vector3) -> Dictionary:
	var best_d: float = 1.0e9
	var axis: String = "z"
	var coord: float = TANK_HALF_D
	var faces: Array = [
		["x", TANK_HALF_W, absf(pos.x - TANK_HALF_W)],
		["x", -TANK_HALF_W, absf(pos.x + TANK_HALF_W)],
		["z", TANK_HALF_D, absf(pos.z - TANK_HALF_D)],
		["z", -TANK_HALF_D, absf(pos.z + TANK_HALF_D)],
	]
	for face in faces:
		var gap: float = float(face[2])
		if gap < best_d:
			best_d = gap
			axis = String(face[0])
			coord = float(face[1])
	return {"axis": axis, "coord": coord}


func _glass_face_point(pos: Vector3, face: Dictionary) -> Vector3:
	var point: Vector3 = pos
	var inward: float = 0.05
	if String(face["axis"]) == "x":
		var wall_x: float = float(face["coord"])
		point.x = wall_x - signf(wall_x) * inward
	else:
		var wall_z: float = float(face["coord"])
		point.z = wall_z - signf(wall_z) * inward
	point.y = clampf(point.y, SUBSTRATE_DEPTH + 0.35, WATER_HEIGHT - 0.15)
	return point


func _mirror_off_glass_frame(center: Vector3, face: Dictionary) -> Vector3:
	var mirrored: Vector3 = center
	var side_gap: float
	var side_edge: float
	if String(face["axis"]) == "z":
		if absf(center.x + TANK_HALF_W) < absf(TANK_HALF_W - center.x):
			side_gap = absf(center.x + TANK_HALF_W)
			side_edge = -TANK_HALF_W
		else:
			side_gap = absf(TANK_HALF_W - center.x)
			side_edge = TANK_HALF_W
	else:
		if absf(center.z + TANK_HALF_D) < absf(TANK_HALF_D - center.z):
			side_gap = absf(center.z + TANK_HALF_D)
			side_edge = -TANK_HALF_D
		else:
			side_gap = absf(TANK_HALF_D - center.z)
			side_edge = TANK_HALF_D
	var top_gap: float = absf(WATER_HEIGHT - center.y)
	var bed_y: float = SUBSTRATE_DEPTH + 0.15
	var bed_gap: float = absf(center.y - bed_y)
	if top_gap <= side_gap and top_gap <= bed_gap:
		mirrored.y = WATER_HEIGHT + top_gap
	elif bed_gap <= side_gap:
		mirrored.y = bed_y - bed_gap
	elif String(face["axis"]) == "z":
		mirrored.x = side_edge + (side_edge - center.x)
	else:
		mirrored.z = side_edge + (side_edge - center.z)
	return mirrored


func _spawn_glass_face_ring(pos: Vector3, reflected: bool) -> void:
	var face: Dictionary = _nearest_glass_face(pos)
	var center: Vector3 = pos if reflected else _glass_face_point(pos, face)
	var ring: MeshInstance3D = _acquire_glass_face_ring()
	if ring.has_meta("glass_tw"):
		var old: Variant = ring.get_meta("glass_tw")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	ring.visible = true
	if String(face["axis"]) == "x":
		ring.rotation = Vector3(0.0, PI * 0.5, 0.0)
	else:
		ring.rotation = Vector3.ZERO
	ring.position = center
	ring.scale = Vector3(0.16, 0.16, 1.0)
	var base_col: Color = _ripple_tint(0.72 if reflected else 0.9)
	var mat: ShaderMaterial = ring.material_override as ShaderMaterial
	if mat == null:
		mat = VoxelMat.make_surface_ripple(base_col).duplicate() as ShaderMaterial
		ring.material_override = mat
	mat.set_shader_parameter("ripple_color", base_col)
	mat.set_shader_parameter("ring_strength", 0.8)
	var end_size: float = 1.35 if reflected else 2.4
	var tw: Tween = create_tween()
	ring.set_meta("glass_tw", tw)
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(end_size, end_size, 1.0), 0.85) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var faded: Color = base_col
	faded.a = 0.0
	tw.tween_method(_set_surface_ripple_color.bind(mat), base_col, faded, 0.85) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		ring.visible = false)
	if not reflected:
		var bounce: Vector3 = _mirror_off_glass_frame(center, face)
		_spawn_glass_face_ring(bounce, true)


func _acquire_glass_face_ring() -> MeshInstance3D:
	if _glass_face_pool.is_empty():
		for _i in 8:
			var pane := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(1.0, 1.0)
			qm.orientation = PlaneMesh.FACE_Z
			pane.mesh = qm
			pane.visible = false
			add_child(pane)
			_glass_face_pool.append(pane)
	var pane_node: MeshInstance3D = _glass_face_pool[_glass_face_pool_i % _glass_face_pool.size()]
	_glass_face_pool_i += 1
	return pane_node


func _spawn_tap_ripple_ring(pos: Vector3, delay: float, alpha: float, end_size: float) -> void:
	var ring: MeshInstance3D = _acquire_tap_ripple_ring()
	ring.visible = true
	var base_col := _ripple_tint(alpha)
	var mat: ShaderMaterial = ring.material_override as ShaderMaterial
	if mat == null:
		mat = VoxelMat.make_surface_ripple(base_col).duplicate() as ShaderMaterial
		ring.material_override = mat
	mat.set_shader_parameter("ripple_color", base_col)
	mat.set_shader_parameter("ring_strength", 0.88)
	ring.position = Vector3(pos.x, WATER_HEIGHT - 0.025, pos.z)
	ring.scale = Vector3(0.3, 1.0, 0.3)
	ring.rotation = Vector3.ZERO
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(end_size, 1.0, end_size), 0.95) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var faded := base_col
	faded.a = 0.0
	tw.tween_method(_set_surface_ripple_color.bind(mat), base_col, faded, 0.95) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		ring.visible = false)


func _acquire_tap_ripple_ring() -> MeshInstance3D:
	if _tap_ripple_pool.is_empty():
		for _i in _TAP_RIPPLE_POOL_SIZE:
			var ring := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(1.0, 1.0)
			qm.orientation = PlaneMesh.FACE_Y
			ring.mesh = qm
			ring.visible = false
			add_child(ring)
			_tap_ripple_pool.append(ring)
	var ring_node: MeshInstance3D = _tap_ripple_pool[_tap_ripple_pool_i % _tap_ripple_pool.size()]
	_tap_ripple_pool_i += 1
	return ring_node


func _ripple_tint(alpha: float) -> Color:
	var night := float(_cached_lighting.get("deep_night", 0.0))
	var day := Color(0.90, 0.96, 1.0, alpha)
	var moon := Color(0.62, 0.74, 0.95, alpha)
	if _cfg_node != null:
		var mc: Variant = _cfg_node.get("moonlight_color")
		if mc is Color:
			moon = mc
			moon.a = alpha
	return day.lerp(moon, clampf(night, 0.0, 1.0))


func _set_surface_ripple_color(c: Color, mat: ShaderMaterial) -> void:
	if mat != null and is_instance_valid(mat):
		mat.set_shader_parameter("ripple_color", c)


# tween_method passes the interpolated Color first; .bind(mat) appends it.
func _set_ripple_albedo(c: Color, mat: ShaderMaterial) -> void:
	if mat == null or not is_instance_valid(mat):
		return
	mat.set_shader_parameter("albedo", c)


func _spawn_water_ambience() -> void:
	_spawn_surface_ripples()
	_spawn_ambient_bubbles()


func _spawn_surface_ripples() -> void:
	# Sparse ripples on the meniscus — flat shader quads that expand and fade.
	var p := GPUParticles3D.new()
	p.name = "SurfaceRipples"
	p.amount = 18
	p.lifetime = 2.4
	p.preprocess = 1.2
	p.local_coords = false
	p.position = Vector3(0, WATER_HEIGHT - 0.05, 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 0)
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.0
	pm.gravity = Vector3(0, 0, 0)
	pm.spread = 0.0
	pm.scale_min = 0.35
	pm.scale_max = 1.35
	configure_meniscus_emission(pm, 0.02)
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.15))
	scale_curve.add_point(Vector2(0.35, 1.0))
	scale_curve.add_point(Vector2(1.0, 1.45))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve
	pm.scale_curve = scale_tex
	var alpha_curve := Curve.new()
	alpha_curve.add_point(Vector2(0.0, 0.0))
	alpha_curve.add_point(Vector2(0.12, 0.55))
	alpha_curve.add_point(Vector2(0.65, 0.35))
	alpha_curve.add_point(Vector2(1.0, 0.0))
	var alpha_tex := CurveTexture.new()
	alpha_tex.curve = alpha_curve
	pm.alpha_curve = alpha_tex
	p.process_material = pm
	var bm := QuadMesh.new()
	bm.size = Vector2(0.55, 0.55)
	bm.orientation = PlaneMesh.FACE_Y
	bm.material = VoxelMat.make_surface_ripple()
	p.draw_pass_1 = bm
	add_child(p)


func _spawn_ambient_bubbles() -> void:
	# Suspended micro-bubbles — one cheap emitter for the whole column.
	var p := GPUParticles3D.new()
	p.name = "AmbientBubbles"
	p.amount = 14
	p.lifetime = 9.0
	p.preprocess = 4.5
	p.local_coords = false
	var col_h: float = maxf(0.5, WATER_HEIGHT - SUBSTRATE_DEPTH)
	p.position = Vector3(0.0, SUBSTRATE_DEPTH + col_h * 0.5, 0.0)
	var pm := _make_bubble_process_material(
		Vector3(0, 1, 0), 0.12, 0.28, 0.22, 0.55, 14.0)
	configure_column_emission(pm, col_h * 0.45, 0.65)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.35
	pm.turbulence_noise_scale = 2.4
	pm.turbulence_influence_min = 0.12
	pm.turbulence_influence_max = 0.55
	pm.turbulence_influence_over_life = _bubble_turbulence_curve()
	p.process_material = pm
	var bm := SphereMesh.new()
	bm.radius = 0.035
	bm.height = 0.07
	bm.radial_segments = 5
	bm.rings = 3
	bm.material = VoxelMat.make_bubble(Color(0.82, 0.94, 0.98, 0.28))
	p.draw_pass_1 = bm
	# Medium tier — 2×2 after quantize (#134).
	var bm_med := SphereMesh.new()
	bm_med.radius = 0.055
	bm_med.height = 0.11
	bm_med.radial_segments = 4
	bm_med.rings = 2
	bm_med.material = VoxelMat.make_bubble(Color(0.86, 0.96, 1.0, 0.22), 1.18)
	p.draw_passes = 2
	p.draw_pass_2 = bm_med
	add_child(p)


func _make_bubble_process_material(direction: Vector3, vel_min: float, vel_max: float,
		gravity_y: float, spread: float, turbulence_strength: float = 0.0) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.direction = direction.normalized()
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.gravity = Vector3(0, gravity_y, 0)
	pm.spread = spread
	pm.scale_min = 0.55
	pm.scale_max = 1.25
	pm.damping_min = 0.08
	pm.damping_max = 0.22
	pm.linear_accel_min = 0.05
	pm.linear_accel_max = 0.18
	# Style-guide ±1px lateral wobble (#135).
	pm.orbit_velocity_min = 0.10
	pm.orbit_velocity_max = 0.36
	if turbulence_strength > 0.0:
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = turbulence_strength
		pm.turbulence_noise_scale = 3.2
		pm.turbulence_influence_min = 0.18
		pm.turbulence_influence_max = 0.85
		pm.turbulence_influence_over_life = _bubble_turbulence_curve()
	else:
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 6.0
		pm.turbulence_noise_scale = 2.6
		pm.turbulence_influence_min = 0.06
		pm.turbulence_influence_max = 0.20
		pm.turbulence_influence_over_life = _bubble_turbulence_curve()
	var merge_curve := Curve.new()
	merge_curve.add_point(Vector2(0.0, 0.75))
	merge_curve.add_point(Vector2(0.55, 1.05))
	merge_curve.add_point(Vector2(1.0, 1.35))
	var merge_tex := CurveTexture.new()
	merge_tex.curve = merge_curve
	pm.scale_curve = merge_tex
	return pm


func _bubble_turbulence_curve() -> CurveTexture:
	var infl := Curve.new()
	infl.add_point(Vector2(0.0, 0.08))
	infl.add_point(Vector2(0.5, 1.0))
	infl.add_point(Vector2(1.0, 0.1))
	var tex := CurveTexture.new()
	tex.curve = infl
	return tex


# Top-level aeration dispatcher. Looks at TankConfig and builds the chosen
# fixture (disk / stick / filter / none) as a child node tree containing the
# visible equipment voxels plus the GPU particle emitters for the bubble
# stream + surface pops. Stores the resulting air injection rate on the
# SimDriver so dissolved-O2 simulation can respond.
func _spawn_aeration_system() -> void:
	_flow_equipment = {}
	_filter_outflow_foam = null
	var container := Node3D.new()
	container.name = "Aeration"
	add_child(container)

	var cfg := AppServices.tank_config()
	var fixture: String = "disk"
	var strength: float = 0.6
	var x_frac: float = 0.0
	if cfg != null:
		fixture = String(cfg.aeration_type)
		strength = float(cfg.aeration_strength)
		x_frac = float(cfg.aeration_x_frac)
	# Anchor lateral position to tank width, keeping a margin from glass.
	var anchor_x: float = clampf(x_frac, -1.0, 1.0) * (TANK_HALF_W - 1.2)

	# Visual flow strength for bubble emitters; sim rates come from sync below.
	var profile: Dictionary = {"air_rate": 0.0, "flow_rate": 0.0}
	if cfg != null:
		profile = cfg.current_aeration_profile()
	var flow_rate: float = float(profile.get("flow_rate", 0.0)) * strength

	match fixture:
		"disk":
			_build_disk_aerator(container, anchor_x, flow_rate)
		"stick":
			_build_stick_aerator(container, anchor_x, flow_rate)
		"filter":
			_build_filter_aerator(container, anchor_x, flow_rate)
		"none":
			pass
		_:
			_build_disk_aerator(container, anchor_x, flow_rate)

	# Push computed rates onto SimDriver (TankConfig is source of truth).
	if sim != null and sim.has_method("sync_aeration_from_config"):
		sim.sync_aeration_from_config(not _loading_from_save)
	elif sim != null:
		var rates: Dictionary = SimDriver.compute_aeration_rates(cfg)
		sim.set("aeration_air_rate", float(rates.get("air_rate", 0.0)))
		sim.set("aeration_flow_rate", float(rates.get("flow_rate", 0.0)))
		sim.set("aeration_fixture", String(rates.get("fixture", "disk")))
	_init_flow_field()
	# REFINEMENT_II #47 — pellet drift needs a target even on disk/stick fixtures.
	if sim != null and sim.filter_intake_pos == Vector3.ZERO:
		if _filter_flow_origin != Vector3.ZERO:
			sim.filter_intake_pos = _filter_flow_origin
		elif _filter_jet_pos != Vector3.ZERO:
			sim.filter_intake_pos = _filter_jet_pos


func _configure_substrate_flow(origin: Vector3, jet: Vector3, flow_rate: float) -> void:
	_filter_flow_origin = origin
	_filter_jet_pos = jet
	var flow: Dictionary = WorldAtmosphere.substrate_flow_from_jet(origin, jet, flow_rate)
	_substrate_ripple_dir = flow["dir"]
	_substrate_ripple_strength = flow["strength"]
	if bool(_active_substrate_profile.get("is_saltwater", false)):
		_substrate_ripple_strength = maxf(_substrate_ripple_strength, 0.36)
	VoxelMat.update_substrate_flow_origin(origin, clampf(flow_rate * 0.75, 0.25, 0.55))


func begin_seed_drift(start: Vector3, genome: Dictionary,
		dormancy: Dictionary = {}, surface_only: bool = false,
		quantity: float = 0.35) -> bool:
	# Seeds exist in the bank only after their bounded visible mote settles.
	# PA-D05 — spore genomes take the hardscape mist rail instead (#406).
	if _genome_wants_spore_mist(genome):
		return begin_spore_drift(start, genome, quantity)
	var live_seeds: int = 0
	for entry_v in _flow_lane_motes:
		if entry_v is Dictionary and String(entry_v.get("kind", "")) == "seed":
			live_seeds += 1
	if live_seeds >= 24:
		return false
	var mote := MeshInstance3D.new()
	mote.mesh = VoxelMat.get_box(Vector3(0.05, 0.05, 0.05))
	mote.material_override = VoxelMat.make_foliage(Color8(120, 90, 45))
	add_child(mote)
	mote.global_position = start
	var state: Dictionary = SeedMoteDynamics.make_state(
		start, genome, dormancy, randf_range(3.5, 6.5), surface_only, quantity)
	_flow_lane_motes.append({
		"node": mote,
		"state": state,
		"kind": "seed",
	})
	return true


# PA-D05 / NATURALISM #406/#431 packet — faint spore mist; lodge on hardscape
# only (never substrate seed-bank). Shared moss + fern sexual tell.
func begin_spore_drift(start: Vector3, genome: Dictionary,
		quantity: float = 0.18) -> bool:
	var live_spores: int = 0
	for entry_v in _flow_lane_motes:
		if entry_v is Dictionary and String(entry_v.get("kind", "")) == "spore":
			live_spores += 1
	if live_spores >= 18:
		return false
	var g: Dictionary = genome.duplicate(true)
	g["repro_mode"] = PlantGenome.REPRO_SPORE
	g["is_epiphyte"] = true
	g["from_spore_mist"] = true
	g["autonomous_spread"] = true
	var mote := MeshInstance3D.new()
	# Smaller / paler than seed motes — mist, not chunky seeds.
	mote.mesh = VoxelMat.get_box(Vector3(0.028, 0.028, 0.028))
	mote.material_override = VoxelMat.make_foliage(Color8(168, 188, 150))
	add_child(mote)
	mote.global_position = start
	var state: Dictionary = SeedMoteDynamics.make_spore_state(
		start, g, randf_range(4.5, 7.0), quantity)
	_flow_lane_motes.append({
		"node": mote,
		"state": state,
		"kind": "spore",
	})
	return true


func _genome_wants_spore_mist(genome: Dictionary) -> bool:
	if genome.is_empty():
		return false
	if String(genome.get("repro_mode", "")) == PlantGenome.REPRO_SPORE:
		return true
	var sid: String = String(genome.get("species_id", ""))
	var cat: String = String(genome.get("category", ""))
	return PlantGenome.is_spore_guild(sid, cat)


func _fit_seed_xz(x: float, z: float) -> Vector2:
	return _fit_xz_inside_tank(x, z, 0.25)


func _tick_seed_mote_entry(e: Dictionary, idx: int, dt: float) -> void:
	var n: MeshInstance3D = e.get("node") as MeshInstance3D
	var state: Dictionary = e.get("state", {})
	if n == null or not is_instance_valid(n) or state.is_empty():
		if n != null and is_instance_valid(n):
			n.queue_free()
		_flow_lane_motes.remove_at(idx)
		return
	var flow_v: Vector3 = sample_flow(state.get("position", n.global_position))
	var settled: bool = SeedMoteDynamics.integrate(
		state, dt, flow_v, SUBSTRATE_DEPTH + 0.08, WATER_HEIGHT, _fit_seed_xz)
	n.global_position = state.position
	n.rotate_y(dt * 1.15)
	var catch: float = 0.92 + 0.16 * sin(float(state.get("life", 1.0)) * 7.0)
	n.scale = Vector3.ONE * catch
	if settled:
		var shoreline_ok: bool = not SaveHelpers._flag(state.get("surface_only", false), false) \
			or _valid_shoreline_seed_cell(state.position)
		if substrate_grid != null and shoreline_ok:
			substrate_grid.add_seed_lot_at(
				state.position, state.get("genome", {}),
				float(state.get("quantity", 0.35)),
				state.get("dormancy", {}))
		n.queue_free()
		_flow_lane_motes.remove_at(idx)


# PA-D05 — spore mist settles onto hardscape; bare sand refuses (#662).
func _tick_spore_mote_entry(e: Dictionary, idx: int, dt: float) -> void:
	var n: MeshInstance3D = e.get("node") as MeshInstance3D
	var state: Dictionary = e.get("state", {})
	if n == null or not is_instance_valid(n) or state.is_empty():
		if n != null and is_instance_valid(n):
			n.queue_free()
		_flow_lane_motes.remove_at(idx)
		return
	var flow_v: Vector3 = sample_flow(state.get("position", n.global_position))
	var settled: bool = SeedMoteDynamics.integrate(
		state, dt, flow_v, SUBSTRATE_DEPTH + 0.08, WATER_HEIGHT, _fit_seed_xz)
	n.global_position = state.position
	n.rotate_y(dt * 1.55)
	var life_f: float = float(state.get("life", 1.0))
	var catch: float = 0.72 + 0.22 * sin(life_f * 9.0)
	n.scale = Vector3.ONE * catch
	if settled:
		_lodge_settled_spore(state.get("position", n.global_position),
			state.get("genome", {}))
		n.queue_free()
		_flow_lane_motes.remove_at(idx)


func _lodge_settled_spore(world_pos: Vector3, genome: Dictionary) -> bool:
	if plants_at_capacity():
		return false
	var anchor: Vector3 = _find_nearest_hardscape_anchor(world_pos, 3.2)
	if anchor == Vector3.ZERO:
		# NATURALISM #662 — epiphyte/spore propagules refuse bare substrate.
		return false
	var cfg: Dictionary = genome.duplicate(true)
	cfg["is_epiphyte"] = true
	cfg["repro_mode"] = PlantGenome.REPRO_SPORE
	cfg["from_spore_mist"] = true
	cfg["autonomous_spread"] = true
	cfg["from_seed_bank"] = false
	var ramp: Array = []
	if cfg.has("ramp_override") and cfg.ramp_override is Array:
		ramp = cfg.ramp_override
	var child: Node = spawn_seedling(
		anchor, ramp, int(cfg.get("generation", 1)), cfg)
	return child != null


func _tick_seed_drifts(dt: float) -> void:
	if _flow_lane_motes.is_empty():
		return
	var i: int = _flow_lane_motes.size() - 1
	while i >= 0:
		var e: Dictionary = _flow_lane_motes[i]
		var kind: String = String(e.get("kind", ""))
		if kind == "seed":
			_tick_seed_mote_entry(e, i, dt)
		elif kind == "spore":
			_tick_spore_mote_entry(e, i, dt)
		i -= 1


func begin_cattail_puff(start: Vector3) -> bool:
	return begin_seed_drift(start, {
		"species_id": "cattail",
		"common_name": "Cattail",
		"generation": 1,
		"parent_lineage": "Cattail stand",
		"repro_mode": PlantGenome.REPRO_SEED,
	}, {"type": PlantGenome.DORMANCY_NONE}, true, 0.18)


func _valid_shoreline_seed_cell(pos: Vector3) -> bool:
	if not _is_inside_tank(pos.x, pos.z, 0.2):
		return false
	# Cattails establish only in the shallow outer quarter of the footprint.
	return _edge_proximity(pos.x, pos.z) >= 0.68 \
		and not _is_hardscape_occupied(pos.x, pos.z, 0.28) \
		and not plants_at_capacity()


func set_flow_overlay(on: bool) -> void:
	_flow_overlay_on = on
	if not on:
		if _flow_overlay != null:
			_flow_overlay.visible = false
		return
	_rebuild_flow_overlay()


func _tick_flow_overlay(dt: float) -> void:
	if not _flow_overlay_on:
		return
	_flow_overlay_t += dt
	if _flow_overlay_t < 0.45:
		return
	_flow_overlay_t = 0.0
	_rebuild_flow_overlay()


func _rebuild_flow_overlay() -> void:
	if _flow_field == null:
		return
	if _flow_overlay == null:
		_flow_overlay = MeshInstance3D.new()
		_flow_overlay.name = "FlowOverlay"
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.55, 0.92, 1.0, 0.85)
		_flow_overlay.material_override = mat
		add_child(_flow_overlay)
	var arrows := ImmediateMesh.new()
	arrows.surface_begin(Mesh.PRIMITIVE_LINES)
	var y: float = lerpf(SUBSTRATE_DEPTH, WATER_HEIGHT, 0.45)
	var drawn: int = 0
	var x: float = -TANK_HALF_W + 0.8
	while x < TANK_HALF_W - 0.4:
		var z: float = -TANK_HALF_D + 0.5
		while z < TANK_HALF_D - 0.3:
			var sample_at := Vector3(x, y, z)
			var vel: Vector3 = sample_flow(sample_at)
			if vel.length() > 0.05:
				var tip: Vector3 = sample_at + vel.normalized() * minf(vel.length() * 1.5, 0.75)
				arrows.surface_add_vertex(sample_at)
				arrows.surface_add_vertex(tip)
				drawn += 1
			z += 1.6
		x += 1.6
	if drawn == 0:
		arrows.surface_add_vertex(Vector3.ZERO)
		arrows.surface_add_vertex(Vector3(0.0, 0.01, 0.0))
	arrows.surface_end()
	_flow_overlay.mesh = arrows
	_flow_overlay.visible = true


func _tick_flow_lane_motes(dt: float) -> void:
	# LIVING_MOTION #72 — micro-tracers ride the filter jet so current is visible.
	if _filter_jet_pos != Vector3.ZERO:
		_flow_lane_mote_t += dt
		if _flow_lane_mote_t >= 0.38:
			_flow_lane_mote_t = 0.0
			_spawn_flow_lane_mote()
	_still_mote_t += dt
	if _still_mote_t >= 1.4:
		_still_mote_t = 0.0
		_spawn_still_mote()
	_eddy_mote_t += dt
	if _eddy_mote_t >= 2.8:
		_eddy_mote_t = 0.0
		_spawn_eddy_motes()
	var i: int = _flow_lane_motes.size() - 1
	while i >= 0:
		var e: Dictionary = _flow_lane_motes[i]
		var mote_kind: String = String(e.get("kind", ""))
		if mote_kind == "seed":
			_tick_seed_mote_entry(e, i, dt)
			i -= 1
			continue
		if mote_kind == "spore":
			_tick_spore_mote_entry(e, i, dt)
			i -= 1
			continue
		var life: float = float(e.get("life", 0.0)) - dt
		if mote_kind == "wake":
			e["life"] = life
			var wake_node: MeshInstance3D = e.get("node") as MeshInstance3D
			if life <= 0.0 or wake_node == null or not is_instance_valid(wake_node):
				if wake_node != null and is_instance_valid(wake_node):
					wake_node.queue_free()
				_flow_lane_motes.remove_at(i)
			else:
				wake_node.scale = Vector3.ONE * clampf(life, 0.2, 1.0)
				_flow_lane_motes[i] = e
			i -= 1
			continue
		if mote_kind == "still" or mote_kind == "eddy":
			e["life"] = life
			var quiet: MeshInstance3D = e.get("node") as MeshInstance3D
			if life <= 0.0 or quiet == null or not is_instance_valid(quiet):
				if quiet != null and is_instance_valid(quiet):
					quiet.queue_free()
				_flow_lane_motes.remove_at(i)
			else:
				if mote_kind == "still":
					var sink: Vector3 = quiet.global_position
					sink.y = maxf(sink.y - dt * 0.06, SUBSTRATE_DEPTH + 0.08)
					quiet.global_position = sink
				else:
					var ang: float = float(e.get("ang", 0.0)) + dt * 0.55
					e["ang"] = ang
					var center: Vector3 = e.get("center", quiet.global_position)
					var radius: float = float(e.get("radius", 0.22))
					quiet.global_position = center + Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
				_flow_lane_motes[i] = e
			i -= 1
			continue
		if mote_kind != "lane":
			i -= 1
			continue
		e["life"] = life
		var n: MeshInstance3D = e.get("node") as MeshInstance3D
		if life <= 0.0 or n == null or not is_instance_valid(n):
			if n != null and is_instance_valid(n):
				n.queue_free()
			_flow_lane_motes.remove_at(i)
			i -= 1
			continue
		var flow_v: Vector3 = sample_flow(n.global_position)
		n.global_position += flow_v * dt * 1.35 + Vector3(0.0, 0.05, 0.0) * dt
		i -= 1


func _spawn_still_mote() -> void:
	if _flow_field == null or _flow_lane_motes.size() >= FLOW_LANE_MOTE_CAP:
		return
	var quietest: Vector3 = Vector3.ZERO
	var quiet_spd: float = 99.0
	for _try in 6:
		var trial := Vector3(
			randf_range(-TANK_HALF_W * 0.7, TANK_HALF_W * 0.7),
			randf_range(SUBSTRATE_DEPTH + 0.4, WATER_HEIGHT * 0.7),
			randf_range(-TANK_HALF_D * 0.7, TANK_HALF_D * 0.7))
		var spd: float = sample_flow(trial).length()
		if spd < quiet_spd:
			quiet_spd = spd
			quietest = trial
	if quiet_spd > 0.12:
		return
	var mote := MeshInstance3D.new()
	mote.mesh = VoxelMat.get_box(Vector3(0.05, 0.03, 0.05))
	mote.material_override = VoxelMat.make(Color(0.72, 0.74, 0.68, 0.45))
	add_child(mote)
	mote.global_position = quietest
	_flow_lane_motes.append({"node": mote, "life": 6.0, "kind": "still"})


func _spawn_eddy_motes() -> void:
	if _flow_field == null or _flow_lane_motes.size() + 3 >= FLOW_LANE_MOTE_CAP:
		return
	var busiest: Vector3 = Vector3.ZERO
	var busy: float = 0.0
	for _try in 6:
		var trial := Vector3(
			randf_range(-TANK_HALF_W * 0.6, TANK_HALF_W * 0.6),
			randf_range(SUBSTRATE_DEPTH + 0.5, WATER_HEIGHT * 0.6),
			randf_range(-TANK_HALF_D * 0.6, TANK_HALF_D * 0.6))
		var turb: float = flow_turbulence_at(trial)
		if turb > busy:
			busy = turb
			busiest = trial
	if busy < 0.15:
		return
	for k in 3:
		var mote := MeshInstance3D.new()
		mote.mesh = VoxelMat.get_box(Vector3(0.035, 0.035, 0.035))
		mote.material_override = VoxelMat.make_bubble(Color(0.78, 0.9, 0.96, 0.4))
		add_child(mote)
		var ang: float = float(k) * TAU / 3.0
		mote.global_position = busiest + Vector3(cos(ang) * 0.22, 0.0, sin(ang) * 0.22)
		_flow_lane_motes.append({
			"node": mote, "life": 4.5, "kind": "eddy",
			"center": busiest, "ang": ang, "radius": 0.22,
		})


func _spawn_flow_lane_mote() -> void:
	if _flow_lane_motes.size() >= FLOW_LANE_MOTE_CAP:
		return
	var lane_count: int = 0
	for e in _flow_lane_motes:
		if e is Dictionary and e.get("kind", "") == "lane":
			lane_count += 1
	if lane_count >= 8:
		return
	var mote := MeshInstance3D.new()
	mote.mesh = VoxelMat.get_box(Vector3(0.04, 0.04, 0.04))
	mote.material_override = VoxelMat.make_bubble(Color(0.82, 0.94, 0.98, 0.35))
	add_child(mote)
	var best: Vector3 = _filter_jet_pos
	var best_spd := -1.0
	for i in 8:
		var trial: Vector3 = _filter_jet_pos
		if _filter_flow_origin != Vector3.ZERO:
			trial = _filter_flow_origin.lerp(_filter_jet_pos, randf())
		trial += Vector3(randf_range(-0.35, 0.35), randf_range(-0.2, 0.2), randf_range(-0.35, 0.35))
		var spd: float = sample_flow(trial).length()
		if spd > best_spd:
			best = trial
			best_spd = spd
	best.y = clampf(best.y, SUBSTRATE_DEPTH + 0.2, WATER_HEIGHT - 0.35)
	mote.global_position = best
	_flow_lane_motes.append({
		"node": mote,
		"life": randf_range(1.6, 2.8),
		"kind": "lane",
	})


# --- Bubble disk ---
# Round porous air-stone sitting on the substrate. Dense column of fine
# bubbles rises straight up to the surface. The disk itself is 5 dark gray
# voxels arranged in a + pattern with a thin air-line snaking back to the
# back wall.
func _build_disk_aerator(parent: Node, anchor_x: float, flow_rate: float) -> void:
	var sz: float = -TANK_HALF_D * 0.65        # tuck close to back wall
	if not _is_inside_tank(anchor_x, sz, 0.5):
		# Tank shape too narrow at the back - bring it forward.
		sz = -TANK_HALF_D * 0.3
		if not _is_inside_tank(anchor_x, sz, 0.5):
			sz = 0.0
	var disk_y: float = SUBSTRATE_DEPTH + 0.06
	# Disk body: cross pattern of dark voxels with a paler centre.
	var wooden: bool = false
	if _cfg_node != null and String(_cfg_node.environment_preset) in ["forest_window", "blackwater_den"]:
		wooden = true
	var disk_color: Color = Color8(92, 64, 38) if wooden else Color8(46, 48, 52)
	var disk_center: Color = Color8(120, 86, 52) if wooden else Color8(70, 72, 76)
	var offs := [Vector3.ZERO, Vector3(0.3, 0, 0), Vector3(-0.3, 0, 0),
				 Vector3(0, 0, 0.3), Vector3(0, 0, -0.3)]
	for i in offs.size():
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.32, 0.1, 0.32)
		mi.mesh = bm
		mi.material_override = VoxelMat.make(disk_center if i == 0 else disk_color)
		mi.position = Vector3(anchor_x + (offs[i] as Vector3).x, disk_y,
			sz + (offs[i] as Vector3).z)
		parent.add_child(mi)
	# Air line: a thin trail of small dark voxels from the disk to the back
	# upper-right of the tank, suggesting the tube going up to a pump.
	_build_airstone_airline(parent, Vector3(anchor_x, disk_y + 0.1, sz), anchor_x)
	# Bubble emitter: dense column emitting straight up from the disk surface.
	var rise_dist: float = WATER_HEIGHT - disk_y
	var bubble_n: int = 28 if wooden else 18
	var bubble_r: float = 0.032 if wooden else 0.06
	_emit_rising_bubbles(parent, Vector3(anchor_x, disk_y + 0.08, sz),
		Vector3(0.22, 0.02, 0.22), rise_dist, bubble_n, bubble_r)
	_build_sponge_filtration_rig(parent, Vector3(anchor_x, disk_y, sz), flow_rate)
	# Surface pop ripples at the meniscus directly above the disk.
	_spawn_surface_pop_emitter(parent, Vector3(anchor_x, WATER_HEIGHT - 0.05, sz),
		clampf(rise_dist / 1.3, 2.5, 6.0), 18)
	var surface_jet := Vector3(anchor_x, WATER_HEIGHT - 0.05, sz + 0.35)
	_configure_substrate_flow(Vector3(anchor_x, disk_y, sz), surface_jet, flow_rate)
	_flow_equipment = {"kind": "disk", "pos": Vector3(anchor_x, disk_y + 0.1, sz)}


# --- Bubble stick (wand) ---
# Long thin air-stone bar lying flat along the back wall. Wide, even bubble
# curtain. Visually about 60% of tank width.
func _build_stick_aerator(parent: Node, anchor_x: float, flow_rate: float) -> void:
	var sz: float = -TANK_HALF_D * 0.78
	# Make sure both ends of the bar are inside the tank for hex/triangle.
	var half_bar: float = TANK_HALF_W * 0.45
	var left_x: float = clampf(anchor_x - half_bar, -TANK_HALF_W + 1.0, TANK_HALF_W - 1.0)
	var right_x: float = clampf(anchor_x + half_bar, -TANK_HALF_W + 1.0, TANK_HALF_W - 1.0)
	if not _is_inside_tank(left_x, sz, 0.4) or not _is_inside_tank(right_x, sz, 0.4):
		sz = -TANK_HALF_D * 0.3
		if not _is_inside_tank(left_x, sz, 0.4):
			left_x = -TANK_HALF_W * 0.6
			right_x = TANK_HALF_W * 0.6
	var bar_y: float = SUBSTRATE_DEPTH + 0.06
	# Build the bar as a series of small dark voxels with bright caps at the
	# ends (where the air line connects).
	var n_segments: int = int((right_x - left_x) / 0.32) + 1
	for i in n_segments:
		var t: float = float(i) / float(maxi(1, n_segments - 1))
		var x: float = lerpf(left_x, right_x, t)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 0.18, 0.18)
		mi.mesh = bm
		var is_cap: bool = (i == 0 or i == n_segments - 1)
		mi.material_override = VoxelMat.make(
			Color8(80, 80, 88) if is_cap else Color8(40, 40, 48))
		mi.position = Vector3(x, bar_y, sz)
		parent.add_child(mi)
	# Air line from one cap of the bar up the back wall.
	_build_airstone_airline(parent, Vector3(right_x, bar_y + 0.1, sz), right_x)
	# Bubble curtain: BOX emission shape stretched along X covers the whole bar.
	var center_x: float = (left_x + right_x) * 0.5
	var span: float = (right_x - left_x) * 0.5
	var rise_dist: float = WATER_HEIGHT - bar_y
	_emit_rising_bubbles(parent, Vector3(center_x, bar_y + 0.12, sz),
		Vector3(span, 0.02, 0.08), rise_dist, 28, 0.05)
	_build_sponge_filtration_rig(parent, Vector3(center_x, bar_y, sz), flow_rate)
	# Surface pops along the bar.
	_spawn_surface_pop_emitter(parent, Vector3(center_x, WATER_HEIGHT - 0.05, sz),
		clampf(rise_dist / 1.3, 2.5, 6.0), 24)
	_configure_substrate_flow(
		Vector3(center_x, bar_y, sz),
		Vector3(center_x, WATER_HEIGHT - 0.05, sz + 0.5), flow_rate)
	_flow_equipment = {"kind": "stick", "pos": Vector3(center_x, bar_y + 0.12, sz),
		"half": span}


# --- Filter (hang-on-back) ---
# Rim-mounted housing, intake tube into the water, return waterfall lip at
# the meniscus — outlet origin feeds surface wedge (#031) and foam (#032).
func _build_filter_aerator(parent: Node, anchor_x: float, flow_rate: float) -> void:
	if _filtration_visual_kind() == "canister":
		_build_canister_filtration(parent, anchor_x, flow_rate)
	else:
		_build_hob_filtration(parent, anchor_x, flow_rate)


func _filtration_visual_kind() -> String:
	if _cfg_node == null:
		return "none"
	match String(_cfg_node.aeration_type):
		"disk", "stick":
			return "sponge"
		"filter":
			if SaveHelpers._flag(_cfg_node.get("lily_pipes"), false):
				return "canister"
			return "hob"
		_:
			return "none"


func _filter_mount_z(anchor_x: float) -> float:
	var sz: float = -TANK_HALF_D * 0.82
	if not _is_inside_tank(anchor_x, sz, 0.4):
		sz = -TANK_HALF_D * 0.3
	return sz


func _attach_filter_standby_led(parent: Node, anchor_x: float, top_y: float, sz: float) -> void:
	var led := MeshInstance3D.new()
	led.name = "FilterStandbyLed"
	led.mesh = VoxelMat.get_box(Vector3(0.055, 0.055, 0.055))
	led.material_override = VoxelMat.make_emissive(Color(0.22, 0.78, 0.38))
	led.position = Vector3(anchor_x + 0.22, top_y - 0.08, sz + 0.12)
	led.visible = false
	parent.add_child(led)
	_filter_standby_led = led


func _spawn_filter_intake_strainer(parent: Node, anchor_x: float, sz: float, trim: Color) \
		-> MeshInstance3D:
	var base_y: float = SUBSTRATE_DEPTH + 0.2
	var intake := MeshInstance3D.new()
	intake.name = "FilterIntakeStrainer"
	intake.mesh = VoxelMat.get_box(Vector3(0.55, 0.32, 0.45))
	var grimy: Color = trim.lerp(Color8(48, 78, 42), 0.55)
	intake.material_override = VoxelMat.make(grimy)
	intake.position = Vector3(anchor_x, base_y - 0.05, sz)
	parent.add_child(intake)
	for fi in 3:
		var fuzz := MeshInstance3D.new()
		fuzz.name = "FilterIntakeFuzz"
		fuzz.mesh = VoxelMat.get_box(Vector3(0.12, 0.08, 0.12))
		fuzz.material_override = VoxelMat.make(Color8(55, 92, 48))
		fuzz.position = intake.position + Vector3(
			randf_range(-0.18, 0.18), 0.12, randf_range(-0.1, 0.15))
		parent.add_child(fuzz)
	if sim != null:
		sim.filter_intake_pos = intake.position
	_emit_filter_intake_stream(parent, intake.position)
	_emit_filter_intake_motes(parent, intake.position)
	return intake


func _build_hob_filtration(parent: Node, anchor_x: float, flow_rate: float) -> void:
	var sz: float = _filter_mount_z(anchor_x)
	var gear_col: Color = Color8(46, 48, 52)
	var trim: Color = gear_col
	var glass_rim_z: float = -TANK_HALF_D + 0.12
	var housing_y: float = WATER_HEIGHT + 0.24
	# VISUAL_TRUTH_500 #116 — housing straddles the rear rim (outside + inside lip).
	var housing := MeshInstance3D.new()
	housing.name = "HobFilterHousing"
	housing.mesh = VoxelMat.get_box(Vector3(0.62, 0.48, 0.34))
	housing.material_override = VoxelMat.make(Color8(34, 36, 40))
	housing.position = Vector3(anchor_x, housing_y, glass_rim_z - 0.06)
	parent.add_child(housing)
	var housing_lid := MeshInstance3D.new()
	housing_lid.name = "HobFilterLid"
	housing_lid.mesh = VoxelMat.get_box(Vector3(0.54, 0.08, 0.28))
	housing_lid.material_override = _gear_material(gear_col, false)
	housing_lid.position = housing.position + Vector3(0.0, 0.26, 0.02)
	parent.add_child(housing_lid)
	_attach_filter_standby_led(parent, anchor_x, housing_y + 0.22, glass_rim_z)
	var intake := _spawn_filter_intake_strainer(parent, anchor_x, sz, trim)
	_build_hob_filter_intake_tube(parent, anchor_x, sz, glass_rim_z, intake.position, gear_col)
	var return_origin: Vector3 = _build_hob_waterfall_lip(parent, anchor_x, glass_rim_z, gear_col)
	_register_filter_waterfall_return(
		parent, return_origin, Vector2(0.0, 1.0), flow_rate, intake.position)


func _build_hob_filter_intake_tube(parent: Node, anchor_x: float, sz: float, rim_z: float,
		intake_pos: Vector3, gear_col: Color) -> void:
	var tube_mat: Material = _gear_material(gear_col, false)
	var tube_top: float = WATER_HEIGHT + 0.02
	var tube_bottom: float = intake_pos.y + 0.16
	var n_seg: int = int((tube_top - tube_bottom) / 0.36) + 1
	for i in n_seg:
		var t: float = float(i) / float(maxi(1, n_seg - 1))
		var y: float = lerpf(tube_bottom, tube_top, t)
		var z: float = lerpf(sz, rim_z - 0.04, t)
		var seg := MeshInstance3D.new()
		seg.name = "HobFilterIntakeTube"
		seg.mesh = VoxelMat.get_box(Vector3(0.22, 0.34, 0.22))
		seg.material_override = tube_mat
		seg.position = Vector3(anchor_x - 0.06, y, z)
		parent.add_child(seg)
	var port := MeshInstance3D.new()
	port.name = "HobFilterIntakePort"
	port.mesh = VoxelMat.get_box(Vector3(0.26, 0.12, 0.24))
	port.material_override = tube_mat
	port.position = Vector3(anchor_x - 0.06, tube_top + 0.06, rim_z - 0.02)
	parent.add_child(port)


func _build_hob_waterfall_lip(parent: Node, anchor_x: float, rim_z: float,
		gear_col: Color) -> Vector3:
	var lip_z: float = rim_z + 0.12
	var surface_y: float = WATER_HEIGHT - 0.02
	var lip_mat: Material = VoxelMat.make(gear_col)
	var trough := MeshInstance3D.new()
	trough.name = "HobFilterReturnTrough"
	trough.mesh = VoxelMat.get_box(Vector3(0.52, 0.10, 0.22))
	trough.material_override = lip_mat
	trough.position = Vector3(anchor_x, WATER_HEIGHT + 0.06, lip_z)
	parent.add_child(trough)
	var spill := MeshInstance3D.new()
	spill.name = "HobFilterWaterfallLip"
	spill.mesh = VoxelMat.get_box(Vector3(0.48, 0.14, 0.12))
	spill.material_override = VoxelMat.make(Color8(58, 62, 68))
	spill.position = Vector3(anchor_x, WATER_HEIGHT - 0.04, lip_z + 0.14)
	parent.add_child(spill)
	var cascade := MeshInstance3D.new()
	cascade.name = "HobFilterWaterfallSheet"
	cascade.mesh = VoxelMat.get_box(Vector3(0.42, 0.22, 0.06))
	var sheet := StandardMaterial3D.new()
	sheet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sheet.albedo_color = Color(0.72, 0.88, 0.96, 0.28)
	cascade.material_override = sheet
	cascade.position = Vector3(anchor_x, WATER_HEIGHT - 0.14, lip_z + 0.18)
	parent.add_child(cascade)
	return Vector3(anchor_x, surface_y, lip_z + 0.16)


func _register_filter_waterfall_return(parent: Node, origin: Vector3, flow_dir: Vector2,
		flow_rate: float, intake_pos: Vector3) -> void:
	_configure_substrate_flow(intake_pos, origin, flow_rate)
	var dir3: Vector3 = Vector3(flow_dir.x, -0.32, flow_dir.y)
	if dir3.length_squared() > 1e-6:
		dir3 = dir3.normalized()
	else:
		dir3 = Vector3(0.0, -0.32, 1.0)
	_flow_equipment = {"kind": "filter", "outlet": origin, "dir": dir3, "intake": intake_pos}
	_emit_filter_outflow(parent, origin + Vector3(0.0, 0.04, 0.05))
	_filter_outflow_foam = SurfaceWakeFx.build_outflow_foam_strip(parent, origin, flow_dir)
	_spawn_hob_waterfall_ripple_patch(parent, origin)


func _spawn_hob_waterfall_ripple_patch(parent: Node, origin: Vector3) -> void:
	const HALF_W: float = 0.24
	for fan in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		var off_x: float = fan * HALF_W
		_spawn_surface_pop_emitter(parent, origin + Vector3(off_x, 0.0, 0.10), 1.6, 10)


func _filter_return_agitation() -> float:
	var rate: float = 0.45
	if sim != null and sim.get("aeration_flow_rate") != null:
		rate = float(sim.aeration_flow_rate)
	var strength: float = 1.0
	if _cfg_node != null:
		strength = float(_cfg_node.aeration_strength)
	return clampf(rate * strength * 1.35, 0.0, 1.0)


func _tick_filter_outflow_foam(dt: float) -> void:
	if _filter_outflow_foam == null or not is_instance_valid(_filter_outflow_foam):
		return
	SurfaceWakeFx.tick_outflow_foam(_filter_outflow_foam, dt, _filter_return_agitation())


func _build_lily_pipe_tube(parent: Node, waypoints: Array, name_prefix: String) -> void:
	var glass_mat := _lily_glass_material()
	var pts: Array[Vector3] = []
	for wp in waypoints:
		if wp is Vector3:
			pts.append(wp)
	if pts.size() < 2:
		return
	var path: Array[Vector3] = _chain_sag_path(pts, 0.62)
	for p in path:
		var mi := MeshInstance3D.new()
		mi.name = name_prefix
		mi.mesh = VoxelMat.get_box(Vector3(0.07, 0.07, 0.07))
		mi.material_override = glass_mat
		mi.position = p
		parent.add_child(mi)


func _build_canister_filtration(parent: Node, anchor_x: float, flow_rate: float) -> void:
	var sz: float = _filter_mount_z(anchor_x)
	var trim: Color = Color(0.78, 0.86, 0.82, 0.45)
	var intake_x: float = anchor_x - clampf(TANK_HALF_W * 0.42, 0.8, 2.4)
	var out_x: float = anchor_x + clampf(TANK_HALF_W * 0.38, 0.7, 2.1)
	var top_y: float = WATER_HEIGHT + 0.28
	_attach_filter_standby_led(parent, out_x, top_y, sz)
	var intake := _spawn_filter_intake_strainer(parent, intake_x, sz, trim)
	var glass_rim_z: float = -TANK_HALF_D + 0.12
	# VISUAL_TRUTH_500 #376 — curved glass inflow / outflow lily pipes.
	_build_lily_pipe_tube(parent, [
		Vector3(intake_x, intake.position.y, sz),
		Vector3(intake_x, WATER_HEIGHT - 0.35, sz - 0.08),
		Vector3(intake_x, WATER_HEIGHT + 0.10, glass_rim_z),
		Vector3(intake_x, WATER_HEIGHT + 0.24, glass_rim_z + 0.22),
		Vector3(intake_x + 0.18, WATER_HEIGHT + 0.18, glass_rim_z + 0.42),
	], "LilyInflow")
	_build_lily_pipe_tube(parent, [
		Vector3(out_x, WATER_HEIGHT + 0.22, glass_rim_z + 0.18),
		Vector3(out_x, WATER_HEIGHT + 0.08, glass_rim_z + 0.42),
		Vector3(out_x, WATER_HEIGHT - 0.12, glass_rim_z + 0.55),
		Vector3(out_x, WATER_HEIGHT - 0.35, sz + 0.42),
		Vector3(out_x, WATER_HEIGHT - 0.42, sz + 0.82),
	], "LilyOutflow")
	var lily_out: Vector3 = Vector3(out_x, WATER_HEIGHT - 0.42, sz + 0.82)
	_configure_substrate_flow(intake.position, lily_out, flow_rate)
	_flow_equipment = {"kind": "filter", "outlet": lily_out + Vector3(0.0, -0.1, 0.12),
		"dir": Vector3(0.0, -0.22, 0.95), "intake": intake.position}
	_emit_filter_outflow(parent, lily_out)
	_spawn_surface_pop_emitter(parent,
		Vector3(lily_out.x, WATER_HEIGHT - 0.05, lily_out.z + 0.18), 1.5, 10)


func _build_sponge_filtration_rig(parent: Node, stone_pos: Vector3, _flow_rate: float) -> void:
	if _filtration_visual_kind() != "sponge":
		return
	var sponge := MeshInstance3D.new()
	sponge.name = "SpongeFilter"
	sponge.mesh = VoxelMat.get_box(Vector3(0.46, 0.58, 0.46))
	sponge.material_override = VoxelMat.make(Color8(78, 96, 62))
	sponge.position = stone_pos + Vector3(0.0, 0.22, 0.0)
	parent.add_child(sponge)
	var lift_x: float = stone_pos.x + 0.22
	var lift_bottom: float = stone_pos.y + 0.42
	var lift_top: float = WATER_HEIGHT - 0.18
	var n_lift: int = int((lift_top - lift_bottom) / 0.38) + 1
	for li in n_lift:
		var t: float = float(li) / float(maxi(1, n_lift - 1))
		var seg := MeshInstance3D.new()
		seg.name = "SpongeLiftTube"
		seg.mesh = VoxelMat.get_box(Vector3(0.12, 0.36, 0.12))
		seg.material_override = VoxelMat.make(Color8(52, 56, 60))
		seg.position = Vector3(lift_x, lerpf(lift_bottom, lift_top, t), stone_pos.z)
		parent.add_child(seg)
	var stone := MeshInstance3D.new()
	stone.name = "SpongeAirStone"
	stone.mesh = VoxelMat.get_box(Vector3(0.28, 0.10, 0.28))
	stone.material_override = VoxelMat.make(Color8(70, 72, 76))
	stone.position = stone_pos + Vector3(0.0, 0.06, 0.0)
	parent.add_child(stone)


const _SAG_TUBE_STEP: float = 0.18


func _catenary_span_samples(a: Vector3, b: Vector3, droop: float, count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n: int = maxi(2, count)
	var drop: float = clampf(droop, 0.05, 0.62)
	var lateral := Vector3(b.z - a.z, 0.0, -(b.x - a.x))
	if lateral.length_squared() > 0.0001:
		lateral = lateral.normalized()
	else:
		lateral = Vector3(1.0, 0.0, 0.0)
	for i in n:
		var t: float = float(i) / float(n - 1)
		var p: Vector3 = a.lerp(b, t)
		p.y -= drop * 4.0 * t * (1.0 - t)
		p += lateral * (drop * 0.28 * sin(t * PI))
		out.append(p)
	return out


func _chain_sag_path(waypoints: Array, droop_scale: float = 1.0) -> Array[Vector3]:
	var path: Array[Vector3] = []
	for seg in range(waypoints.size() - 1):
		var a: Vector3 = waypoints[seg]
		var b: Vector3 = waypoints[seg + 1]
		var span: float = a.distance_to(b)
		var segs: int = int(span / _SAG_TUBE_STEP) + 3
		var droop: float = clampf(span * 0.11 * droop_scale, 0.06, 0.44)
		var chunk: Array[Vector3] = _catenary_span_samples(a, b, droop, segs)
		var start_i: int = 0 if path.is_empty() else 1
		for j in range(start_i, chunk.size()):
			path.append(chunk[j])
	return path


func _spawn_sag_tube_path(parent: Node, points: Array[Vector3], tube_mat: ShaderMaterial,
		thickness: float, name_prefix: String) -> void:
	for p_v in points:
		var pos: Vector3 = p_v
		var at_wl: bool = absf(pos.y - WATER_HEIGHT) < 0.18
		if at_wl:
			pos.x += 0.05
			pos.z += 0.03
		var mi := MeshInstance3D.new()
		mi.name = name_prefix
		var sz: Vector3 = Vector3(thickness, thickness, thickness)
		if at_wl:
			sz = Vector3(thickness * 1.1, thickness * 0.82, thickness * 1.1)
		mi.mesh = VoxelMat.get_box(sz)
		mi.material_override = tube_mat if not at_wl \
			else VoxelMat.make(Color8(70, 95, 88).lerp(Color8(28, 32, 36), 0.35))
		mi.position = pos
		parent.add_child(mi)


func _airline_tube_material() -> ShaderMaterial:
	var tube_mat := VoxelMat.make(Color8(28, 32, 36))
	if biofilm_progress > 0.35:
		tube_mat = VoxelMat.make(Color8(42, 58, 48).lerp(Color8(28, 32, 36), 0.45))
	return tube_mat


func _spawn_airstone_pump_prop(parent: Node, pump_pos: Vector3) -> void:
	var body_mat := VoxelMat.make(Color8(36, 38, 42))
	var base := MeshInstance3D.new()
	base.name = "AirPumpProp"
	base.mesh = VoxelMat.get_box(Vector3(0.42, 0.28, 0.32))
	base.material_override = body_mat
	base.position = pump_pos + Vector3(0.0, 0.14, 0.0)
	parent.add_child(base)
	var knob := MeshInstance3D.new()
	knob.name = "AirPumpPropKnob"
	knob.mesh = VoxelMat.get_box(Vector3(0.16, 0.12, 0.16))
	knob.material_override = VoxelMat.make(Color8(58, 60, 64))
	knob.position = pump_pos + Vector3(0.18, 0.26, 0.0)
	parent.add_child(knob)
	var outlet := MeshInstance3D.new()
	outlet.name = "AirPumpPropOutlet"
	outlet.mesh = VoxelMat.get_box(Vector3(0.08, 0.08, 0.08))
	outlet.material_override = VoxelMat.make(Color8(52, 54, 58))
	outlet.position = pump_pos + Vector3(-0.14, 0.24, 0.12)
	parent.add_child(outlet)


# VISUAL_TRUTH_500 #117 — room pump → rim → stone catenary airline.
func _build_airstone_airline(parent: Node, stone: Vector3, line_x: float) -> void:
	var rim_y: float = TANK_HEIGHT + 0.16
	var glass_z: float = -TANK_HALF_D + 0.14
	var pump_pos := Vector3(line_x + 0.82, -0.38, -TANK_HALF_D - 0.66)
	var waypoints: Array[Vector3] = [
		stone,
		Vector3(line_x, stone.y + 0.32, stone.z),
		Vector3(line_x, WATER_HEIGHT + 0.16, stone.z),
		Vector3(line_x, rim_y - 0.04, stone.z),
		Vector3(line_x + 0.06, rim_y + 0.08, glass_z),
		Vector3(line_x + 0.1, rim_y - 0.32, glass_z - 0.18),
		pump_pos + Vector3(0.0, 0.24, 0.0),
		pump_pos + Vector3(-0.12, 0.18, 0.06),
	]
	var path: Array[Vector3] = _chain_sag_path(waypoints, 1.0)
	_spawn_sag_tube_path(parent, path, _airline_tube_material(), 0.09, "AirlineSag")
	var cup_col: Color = Color8(55, 40, 38).lerp(Color8(120, 95, 55),
		clampf(biofilm_progress * 0.7, 0.0, 0.65))
	var cup_mat := VoxelMat.make(cup_col)
	for cup_y in [stone.y + 0.55, WATER_HEIGHT + 0.42, rim_y - 0.55]:
		var cup := MeshInstance3D.new()
		cup.name = "AirlineSuctionCup"
		cup.mesh = VoxelMat.get_box(Vector3(0.14, 0.08, 0.14))
		cup.material_override = cup_mat
		cup.position = Vector3(line_x + 0.04, cup_y, stone.z if cup_y < rim_y else glass_z - 0.08)
		parent.add_child(cup)
	_spawn_airstone_pump_prop(parent, pump_pos)


func spawn_cut_stem_stream(pos: Vector3) -> void:
	var kept: Array[GPUParticles3D] = []
	for stream in _cut_streams:
		if is_instance_valid(stream):
			kept.append(stream)
	_cut_streams = kept
	if _cut_streams.size() >= 3:
		return
	var stream := GPUParticles3D.new()
	stream.amount = 24
	stream.lifetime = 0.9
	stream.local_coords = false
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/flow_bubbles.gdshader") as Shader
	mat.set_shader_parameter("emission_center", pos)
	mat.set_shader_parameter("emission_extents", Vector3(0.03, 0.02, 0.03))
	mat.set_shader_parameter("surface_y", WATER_HEIGHT - 0.04)
	mat.set_shader_parameter("rise_speed", 1.85)
	mat.set_shader_parameter("scale_min", 0.2)
	mat.set_shader_parameter("scale_max", 0.38)
	mat.set_shader_parameter("wobble", 0.05)
	stream.process_material = mat
	stream.visibility_aabb = AABB(pos + Vector3(-0.6, -0.2, -0.6), Vector3(1.2, 3.0, 1.2))
	var bit := SphereMesh.new()
	bit.radius = 0.012
	bit.height = 0.024
	bit.radial_segments = 4
	bit.rings = 1
	bit.material = VoxelMat.make_bubble(Color(0.9, 0.97, 0.95, 0.4))
	stream.draw_pass_1 = bit
	add_child(stream)
	_cut_streams.append(stream)
	var tw: Tween = create_tween()
	tw.tween_interval(60.0)
	tw.tween_callback(stream.queue_free)


# Shared bubble emitter helper. Creates a GPUParticles3D rising straight up
# from `base_pos` with emission box `extents` (half-extents on X/Y/Z).
func _emit_rising_bubbles(parent: Node, base_pos: Vector3, extents: Vector3,
		rise_distance: float, amount: int, bubble_radius: float) -> void:
	bubble_radius = maxf(bubble_radius, min_pixel_world())
	var fine_r: float = minf(bubble_radius, 0.034)
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = clampf(rise_distance / 1.1, 2.8, 7.0)
	p.preprocess = p.lifetime * 0.5
	p.local_coords = false
	p.position = base_pos
	# Each bubble rises at its terminal speed through the water current
	# (flow_bubbles.gdshader), so the column leans and fans with the
	# circulation the stone itself is driving.
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/flow_bubbles.gdshader") as Shader
	pm.set_shader_parameter("emission_center", base_pos)
	pm.set_shader_parameter("emission_extents", extents)
	pm.set_shader_parameter("surface_y", WATER_HEIGHT - 0.04)
	pm.set_shader_parameter("rise_speed", clampf(rise_distance / p.lifetime * 1.15, 0.8, 1.6))
	# VISUAL_TRUTH #339 — mostly fine millimetre pops, rare coarse spheres.
	pm.set_shader_parameter("scale_min", 0.44)
	pm.set_shader_parameter("scale_max", 1.22)
	pm.set_shader_parameter("wobble", 0.2)
	p.process_material = pm
	p.position = Vector3.ZERO
	p.visibility_aabb = AABB(Vector3(base_pos.x - 3.0, base_pos.y - 0.5, base_pos.z - 3.0),
		Vector3(6.0, rise_distance + 1.0, 6.0))
	var bm := SphereMesh.new()
	bm.radius = fine_r
	bm.height = fine_r * 2.0
	bm.radial_segments = 5
	bm.rings = 3
	bm.material = VoxelMat.make_bubble(Color(0.92, 0.98, 1.05, 0.48), 1.22)
	if bm.material is ShaderMaterial:
		(bm.material as ShaderMaterial).set_shader_parameter("bubble_radius", fine_r)
		if fine_r >= 0.03:
			(bm.material as ShaderMaterial).set_shader_parameter("shadow_strength", 0.42)
	p.draw_pass_1 = bm
	if fine_r >= 0.03:
		var shade := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.28, 0.28)
		qm.orientation = PlaneMesh.FACE_Y
		shade.mesh = qm
		var sm := StandardMaterial3D.new()
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = Color(0.04, 0.07, 0.09, 0.22)
		shade.material_override = sm
		shade.position = Vector3(base_pos.x, SUBSTRATE_DEPTH + 0.03, base_pos.z)
		parent.add_child(shade)
	# Medium/large bubble tier (#134) — second pass reads 2×2–3×3 after quantize.
	if rise_distance > 4.2:
		pm.set_shader_parameter("rise_grow", 1.0)
	pm.set_shader_parameter("can_merge", 1.0)
	var bm2 := SphereMesh.new()
	var coarse_r: float = maxf(bubble_radius, fine_r * 1.95)
	bm2.radius = coarse_r
	bm2.height = coarse_r * 3.7
	bm2.radial_segments = 4
	bm2.rings = 2
	bm2.material = VoxelMat.make_bubble(Color(0.94, 0.99, 1.06, 0.36), 1.26)
	(bm2.material as ShaderMaterial).set_shader_parameter("bubble_radius", coarse_r)
	(bm2.material as ShaderMaterial).set_shader_parameter("shadow_strength", 0.5)
	p.draw_passes = 2
	p.draw_pass_2 = bm2
	parent.add_child(p)
	var coarse_n: int = maxi(2, int(round(float(amount) * 0.11)))
	var coarse := GPUParticles3D.new()
	coarse.amount = coarse_n
	coarse.lifetime = p.lifetime
	coarse.preprocess = p.preprocess
	coarse.local_coords = false
	coarse.position = base_pos
	var cpm := ShaderMaterial.new()
	cpm.shader = pm.shader
	cpm.set_shader_parameter("emission_center", base_pos)
	cpm.set_shader_parameter("emission_extents", extents * 0.82)
	cpm.set_shader_parameter("surface_y", WATER_HEIGHT - 0.04)
	cpm.set_shader_parameter("rise_speed", clampf(rise_distance / coarse.lifetime * 1.05, 0.95, 1.75))
	cpm.set_shader_parameter("scale_min", 1.05)
	cpm.set_shader_parameter("scale_max", 1.62)
	cpm.set_shader_parameter("wobble", 0.32)
	cpm.set_shader_parameter("can_merge", 0.0)
	coarse.process_material = cpm
	coarse.position = Vector3.ZERO
	coarse.visibility_aabb = p.visibility_aabb
	var cbm := SphereMesh.new()
	cbm.radius = coarse_r
	cbm.height = coarse_r * 2.0
	cbm.radial_segments = 4
	cbm.rings = 2
	cbm.material = VoxelMat.make_bubble(Color(0.94, 0.99, 1.06, 0.34), 1.28)
	(cbm.material as ShaderMaterial).set_shader_parameter("bubble_radius", coarse_r)
	(cbm.material as ShaderMaterial).set_shader_parameter("shadow_strength", 0.52)
	coarse.draw_pass_1 = cbm
	parent.add_child(coarse)
	_arm_bubble_column(base_pos)


# Continuous bubble column from the filter intake. Fine micro-bubbles
# rising in a slow vertical column with a small downstream curl so the
# stream visibly bends as it ascends — sells "current pulled into the
# strainer and re-released as micro-bubbles." Distinct from the heavier
# substrate gas_escape emitter, which originates lower down and uses
# bigger bubbles.
func _arm_bubble_column(base_pos: Vector3) -> void:
	_bubble_column_pos = base_pos
	_bubble_column_on = true
	_bubble_column_t = 1.0
	_stamp_bubble_column()


func _tick_bubble_column(dt: float) -> void:
	if not _bubble_column_on:
		return
	_bubble_column_t -= dt
	if _bubble_column_t > 0.0:
		return
	_bubble_column_t = 1.0
	_stamp_bubble_column()


func _stamp_bubble_column() -> void:
	stamp_pigment(_bubble_column_pos, 0.18, Color(0.86, 0.93, 0.98), -0.12, 1.0)


func _arm_filter_jet(spout_end: Vector3) -> void:
	_pigment_jet_pos = spout_end
	_filter_jet_on = true
	_filter_jet_t = 1.0
	_stamp_filter_jet()


func _tick_filter_jet(dt: float) -> void:
	if not _filter_jet_on:
		return
	_filter_jet_t -= dt
	if _filter_jet_t > 0.0:
		return
	_filter_jet_t = 1.0
	_stamp_filter_jet()


func _stamp_filter_jet() -> void:
	stamp_pigment(_pigment_jet_pos, 0.22, Color(0.55, 0.72, 0.82), 0.05)


func _gear_material(col: Color, glassy: bool) -> Material:
	if not glassy:
		return VoxelMat.make(col)
	return _lily_glass_material(col)


func _lily_glass_material(tint: Color = Color(0.82, 0.92, 0.88, 0.26)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = tint
	m.roughness = 0.06
	m.metallic = 0.0
	return m


func _emit_filter_intake_motes(parent: Node, intake_pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 14
	p.lifetime = 2.2
	p.local_coords = false
	p.position = intake_pos + Vector3(0.0, 0.85, 0.15)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, -1.0, -0.15)
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.32
	pm.gravity = Vector3(0.0, -0.2, 0.0)
	pm.spread = 18.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.45, 0.2, 0.28)
	p.process_material = pm
	var bm := BoxMesh.new()
	bm.size = Vector3(0.04, 0.04, 0.04)
	bm.material = VoxelMat.make(Color(0.62, 0.66, 0.6, 0.45))
	p.draw_pass_1 = bm
	parent.add_child(p)


func _add_thermometer(parent: Node3D, x: float, z: float) -> void:
	var tube := MeshInstance3D.new()
	tube.name = "Thermometer"
	tube.mesh = VoxelMat.get_box(Vector3(0.06, 1.15, 0.06))
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.albedo_color = Color(0.75, 0.86, 0.9, 0.35)
	tube.material_override = glass
	var base_y: float = SUBSTRATE_DEPTH + 0.85
	tube.position = Vector3(x, base_y, z)
	parent.add_child(tube)
	var fluid := MeshInstance3D.new()
	fluid.name = "ThermoFluid"
	fluid.mesh = VoxelMat.get_box(Vector3(0.025, 0.7, 0.025))
	fluid.material_override = VoxelMat.make(Color8(196, 48, 42))
	fluid.position = Vector3(x, base_y - 0.12, z)
	fluid.set_meta("base_y", fluid.position.y)
	parent.add_child(fluid)
	_thermo_fluid = fluid


func _add_co2_checker(parent: Node3D, x: float, z: float) -> void:
	if _cfg_node == null or float(_cfg_node.get("co2_level")) < 0.05:
		return
	var co2: float = clampf(float(_cfg_node.get("co2_level")), 0.0, 1.0)
	var body := MeshInstance3D.new()
	body.name = "Co2Diffuser"
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.albedo_color = Color(0.8, 0.9, 0.92, 0.3)
	body.mesh = VoxelMat.get_box(Vector3(0.16, 0.42, 0.16))
	body.material_override = glass
	body.position = Vector3(x, SUBSTRATE_DEPTH + 0.4, z)
	parent.add_child(body)
	var drop := MeshInstance3D.new()
	drop.name = "DropChecker"
	drop.mesh = VoxelMat.get_box(Vector3(0.12, 0.12, 0.12))
	var drop_col: Color = Color8(72, 150, 78)
	if co2 < 0.25:
		drop_col = Color8(214, 186, 64)
	elif co2 > 0.7:
		drop_col = Color8(64, 110, 186)
	drop.material_override = VoxelMat.make(drop_col)
	drop.position = body.position + Vector3(0.0, 0.38, 0.0)
	parent.add_child(drop)
	var mist := GPUParticles3D.new()
	mist.amount = 22
	mist.lifetime = 2.6
	mist.local_coords = false
	var origin: Vector3 = body.position + Vector3(0.0, 0.16, 0.0)
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/flow_bubbles.gdshader") as Shader
	pm.set_shader_parameter("emission_center", origin)
	pm.set_shader_parameter("emission_extents", Vector3(0.05, 0.03, 0.05))
	pm.set_shader_parameter("surface_y", WATER_HEIGHT - 0.04)
	pm.set_shader_parameter("rise_speed", 0.32)
	pm.set_shader_parameter("scale_min", 0.28)
	pm.set_shader_parameter("scale_max", 0.55)
	pm.set_shader_parameter("wobble", 0.06)
	mist.process_material = pm
	mist.visibility_aabb = AABB(origin + Vector3(-1.2, -0.2, -1.2), Vector3(2.4, WATER_HEIGHT, 2.4))
	var bit := SphereMesh.new()
	bit.radius = 0.015
	bit.height = 0.03
	bit.radial_segments = 4
	bit.rings = 1
	bit.material = VoxelMat.make_bubble(Color(0.9, 0.96, 0.9, 0.22))
	mist.draw_pass_1 = bit
	parent.add_child(mist)


func _emit_filter_intake_stream(parent: Node, intake_pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 22
	p.lifetime = clampf((WATER_HEIGHT - intake_pos.y) / 0.5, 3.0, 7.0)
	p.preprocess = p.lifetime * 0.4
	p.local_coords = false
	# Origin sits just above the strainer voxel — bubbles emerge from the
	# grate face.
	p.position = intake_pos + Vector3(0, 0.10, 0.02)
	var pm := _make_bubble_process_material(
		Vector3(0.0, 1.0, 0.0), 0.34, 0.62, 0.6, 5.0, 14.0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	# Narrow rectangular emission patch matching the strainer face — wider
	# in X than Z so the stream reads as a thin sheet, not a point.
	pm.emission_box_extents = Vector3(0.20, 0.04, 0.05)
	# Side drift bends the column toward the front of the tank as it
	# rises (downstream of the spout outflow). Sized small so the curl is
	# subtle, not wind-blown.
	pm.gravity = Vector3(0.0, 0.65, 0.20)
	# Visibility AABB grows from intake to surface so the engine doesn't
	# cull mid-rise.
	p.visibility_aabb = AABB(
		Vector3(-0.5, 0.0, -0.3),
		Vector3(1.0, WATER_HEIGHT - intake_pos.y + 0.2, 0.8))
	p.process_material = pm
	var bm := SphereMesh.new()
	bm.radius = 0.045
	bm.height = 0.09
	bm.radial_segments = 4
	bm.rings = 2
	bm.material = VoxelMat.make_bubble(Color(0.94, 0.99, 1.06, 0.35), 1.20)
	p.draw_pass_1 = bm
	parent.add_child(p)


# Filter outflow: a horizontal-ish jet of bubbles + flow streaks coming out
# of the spout. Bubbles have less buoyancy and more forward velocity so the
# stream curves down into the tank before rising again.
func _emit_filter_outflow(parent: Node, spout_end: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 16
	p.lifetime = 2.4
	p.preprocess = 0.6
	p.local_coords = false
	p.position = spout_end
	var pm := _make_bubble_process_material(
		Vector3(0, -0.2, 1), 0.85, 1.35, 0.75, 14.0, 12.0)
	if _flow_field != null:
		var jet_flow: Vector3 = sample_flow(spout_end)
		if jet_flow.length_squared() > 1e-4:
			var jet_dir: Vector3 = Vector3(jet_flow.x, -0.15, jet_flow.z).normalized()
			pm = _make_bubble_process_material(
				jet_dir, 0.85, 1.35, 0.55, 14.0, 14.0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.05, 0.08, 0.02)
	p.process_material = pm
	var bm := SphereMesh.new()
	bm.radius = 0.07
	bm.height = 0.14
	bm.radial_segments = 5
	bm.rings = 3
	bm.material = VoxelMat.make_bubble(Color(0.88, 0.96, 1.04, 0.44), 1.18)
	p.draw_pass_1 = bm
	parent.add_child(p)
	_arm_filter_jet(spout_end)


# Spawn a tiny ring-of-flat-voxels particle emitter at the surface position.
# Roughly aligns with where the corresponding bubble stream's bubbles will
# pop. Visible as little expanding pale squares that fade out, suggesting
# a ring spreading from the pop.
func _spawn_surface_pop_emitter(parent: Node, pos: Vector3, bubble_lifetime: float,
		bubble_amount: int) -> void:
	var ring := GPUParticles3D.new()
	ring.amount = bubble_amount
	ring.lifetime = 0.55
	ring.local_coords = false
	# Stagger emission to match bubble cadence approximately.
	ring.speed_scale = 1.0
	ring.explosiveness = 0.0
	ring.position = pos
	# Sync the emission rate to the bubble lifetime so we get ~one pop per
	# bubble. amount / lifetime = emission rate.
	ring.lifetime = 0.55
	# Use a delay matching the bubble's transit time so pops happen after a
	# bubble would have actually arrived.
	ring.preprocess = bubble_lifetime
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.ZERO
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.0
	pm.gravity = Vector3.ZERO
	pm.spread = 0.0
	pm.scale_min = 0.4
	pm.scale_max = 1.0
	# Each pop scales up over its lifetime - looks like a spreading ring.
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.2))
	scale_curve.add_point(Vector2(0.4, 1.0))
	scale_curve.add_point(Vector2(1.0, 1.4))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve
	pm.scale_curve = scale_tex
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.05, 0.0, 0.05)
	# Fade out via color ramp at end of lifetime.
	var alpha_curve := Curve.new()
	alpha_curve.add_point(Vector2(0.0, 1.0))
	alpha_curve.add_point(Vector2(0.7, 0.7))
	alpha_curve.add_point(Vector2(1.0, 0.0))
	var grad := Gradient.new()
	grad.set_color(0, Color(0.95, 0.99, 1.0, 1.0))
	grad.set_color(1, Color(0.95, 0.99, 1.0, 0.0))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	pm.color_ramp = grad_tex
	ring.process_material = pm
	var rm := QuadMesh.new()
	rm.size = Vector2(0.55, 0.55)
	rm.orientation = PlaneMesh.FACE_Y
	rm.material = VoxelMat.make_surface_ripple(Color(0.92, 0.97, 1.0, 0.62))
	ring.draw_pass_1 = rm
	parent.add_child(ring)
	var drops := GPUParticles3D.new()
	drops.amount = 3
	drops.lifetime = 0.45
	drops.one_shot = false
	drops.explosiveness = 0.85
	drops.position = pos
	drops.local_coords = false
	var drop_pm := ParticleProcessMaterial.new()
	drop_pm.direction = Vector3(0, 1, 0)
	drop_pm.spread = 28.0
	drop_pm.initial_velocity_min = 0.35
	drop_pm.initial_velocity_max = 0.7
	drop_pm.gravity = Vector3(0, -1.6, 0)
	drops.process_material = drop_pm
	var drop_mesh := SphereMesh.new()
	drop_mesh.radius = 0.015
	drop_mesh.height = 0.03
	drop_mesh.radial_segments = 4
	drop_mesh.rings = 1
	drop_mesh.material = VoxelMat.make_bubble(Color(0.94, 0.98, 1.0, 0.5))
	drops.draw_pass_1 = drop_mesh
	parent.add_child(drops)


# Add a single mineral spot at a random spot near the waterline on a
# random wall. Real tanks develop these calcium / hard-water spots as
# splash and evaporation deposit minerals. We just sprinkle pale voxels
# at the meniscus over time so the glass visibly "ages."
func _maybe_add_mineral_spot() -> void:
	if _mineral_spots.size() >= MINERAL_SPOT_CAP:
		return
	var glass_root := get_node_or_null("Glass")
	if glass_root == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pos: Vector3 = WorldAtmosphere.pick_glass_mineral_position(
		_footprint(), WATER_HEIGHT, TANK_HALF_W, TANK_HALF_D, rng)
	if pos == Vector3.ZERO:
		return
	var spot := MeshInstance3D.new()
	spot.mesh = VoxelMat.get_box(Vector3(0.10, 0.06, 0.10))
	spot.material_override = VoxelMat.make(Color8(225, 230, 235))
	spot.position = pos
	glass_root.add_child(spot)
	_mineral_spots.append(spot)


# ---- Heater ----
# Builds a small red voxel heater rod tucked at the back-right corner of
# the tank with a faint warm OmniLight. Reads as "this tank is running"
# — every glass-aquarium photo you see has a heater in it. Always built;
# no preset switch (a heater is universal kit). Position is chosen so
# the heater clears typical plant placement zones.
func _build_heater() -> void:
	var c := Node3D.new()
	c.name = "Heater"
	add_child(c)
	var heater_x: float = TANK_HALF_W - 0.6
	var heater_z: float = -TANK_HALF_D + 0.6
	var heater_base_y: float = SUBSTRATE_DEPTH + 0.2
	# REAL_TANK_FIDELITY #158 — slightly crooked mount.
	c.rotation_degrees = Vector3(0.0, 0.0, _rng.randf_range(-3.5, 3.5))
	# Rod itself — thin black-glass column with a dull red core showing
	# through. We approximate with two stacked voxel boxes (outer dark,
	# inner red) since transparency in the voxel shader is heavy.
	var rod_h: float = 1.8
	var outer_mat: ShaderMaterial = VoxelMat.make(Color8(46, 48, 52))
	# #157 — lower half biofilmed / grimy.
	var grimy_mat: ShaderMaterial = VoxelMat.make(Color8(48, 62, 42))
	var rod := MeshInstance3D.new()
	rod.mesh = VoxelMat.get_box(Vector3(0.22, rod_h * 0.55, 0.22))
	rod.material_override = outer_mat
	rod.position = Vector3(heater_x, heater_base_y + rod_h * 0.72, heater_z)
	c.add_child(rod)
	var rod_low := MeshInstance3D.new()
	rod_low.mesh = VoxelMat.get_box(Vector3(0.24, rod_h * 0.45, 0.24))
	rod_low.material_override = grimy_mat
	rod_low.position = Vector3(heater_x, heater_base_y + rod_h * 0.22, heater_z)
	c.add_child(rod_low)
	# Visible red filament strip running up the middle.
	var core_mat: ShaderMaterial = VoxelMat.make(Color8(220, 70, 40))
	var core := MeshInstance3D.new()
	core.mesh = VoxelMat.get_box(Vector3(0.06, rod_h * 0.85, 0.06))
	core.material_override = core_mat
	core.position = Vector3(heater_x, heater_base_y + rod_h * 0.5, heater_z)
	c.add_child(core)
	# Top cap with the suction-cup mount marker.
	var cap := MeshInstance3D.new()
	cap.mesh = VoxelMat.get_box(Vector3(0.3, 0.12, 0.3))
	cap.material_override = outer_mat
	cap.position = Vector3(heater_x, heater_base_y + rod_h + 0.06, heater_z)
	c.add_child(cap)
	# VISUAL_TRUTH_500 #118 — rubber cups pressed on the rear pane.
	var cup_mat := VoxelMat.make(Color8(18, 20, 22))
	var glass_z: float = -TANK_HALF_D + 0.05
	for cup_i in 2:
		var cup_y: float = heater_base_y + rod_h * (0.32 + float(cup_i) * 0.38)
		var cup := MeshInstance3D.new()
		cup.name = "HeaterSuctionCup"
		cup.mesh = VoxelMat.get_box(Vector3(0.32, 0.07, 0.1))
		cup.material_override = cup_mat
		cup.position = Vector3(heater_x, cup_y, glass_z)
		c.add_child(cup)
		var cup_lip := MeshInstance3D.new()
		cup_lip.name = "HeaterSuctionLip"
		cup_lip.mesh = VoxelMat.get_box(Vector3(0.26, 0.04, 0.06))
		cup_lip.material_override = VoxelMat.make(Color8(10, 10, 12))
		cup_lip.position = Vector3(heater_x, cup_y, glass_z - 0.05)
		c.add_child(cup_lip)
	# VISUAL_TRUTH_500 #374 — pilot dot near the heater crown (state in _process).
	var led := MeshInstance3D.new()
	led.name = "HeaterPilotLed"
	led.mesh = VoxelMat.get_box(Vector3(0.055, 0.055, 0.055))
	led.material_override = VoxelMat.make_emissive(Color(1.0, 0.38, 0.10))
	led.position = Vector3(heater_x + 0.11, heater_base_y + rod_h * 0.94, heater_z + 0.1)
	c.add_child(led)
	_heater_led = led
	_add_thermometer(c, heater_x - 0.55, heater_z)
	_add_co2_checker(c, heater_x - 1.1, heater_z)
	# Cable up the back glass and off-frame (#155 / #161 / #118 rim exit).
	var cable_mat := VoxelMat.make(Color8(28, 28, 32))
	var rim_y: float = TANK_HEIGHT + 0.14
	var cord_x: float = heater_x + 0.06
	for i in 6:
		var t: float = float(i) / 5.0
		_add_cube(c, Vector3(
			cord_x,
			heater_base_y + rod_h + 0.16 + t * (rim_y - heater_base_y - rod_h - 0.1),
			lerpf(heater_z - 0.06, glass_z + 0.04, t)), Vector3(0.05, 0.05, 0.05), cable_mat)
	var over_rim := MeshInstance3D.new()
	over_rim.name = "HeaterCordOverRim"
	over_rim.mesh = VoxelMat.get_box(Vector3(0.05, 0.05, 0.42))
	over_rim.material_override = cable_mat
	over_rim.position = Vector3(cord_x, rim_y + 0.04, glass_z + 0.12)
	c.add_child(over_rim)
	var cord_drop := MeshInstance3D.new()
	cord_drop.name = "HeaterCordDrop"
	cord_drop.mesh = VoxelMat.get_box(Vector3(0.05, 0.34, 0.05))
	cord_drop.material_override = cable_mat
	cord_drop.position = Vector3(cord_x, rim_y - 0.08, glass_z + 0.28)
	c.add_child(cord_drop)
	for i in 5:
		var t: float = float(i) / 4.0
		_add_cube(c, Vector3(
			cord_x,
			rim_y - 0.28 - t * 0.55,
			glass_z + 0.28 + t * 0.12), Vector3(0.05, 0.05, 0.05), cable_mat)
	# Power strip / cable run behind the tank (#161).
	var strip := MeshInstance3D.new()
	strip.name = "PowerStrip"
	strip.mesh = VoxelMat.get_box(Vector3(1.4, 0.18, 0.35))
	strip.material_override = VoxelMat.make(Color8(36, 36, 40))
	strip.position = Vector3(heater_x - 0.8, -0.35, -TANK_HALF_D - 0.55)
	c.add_child(strip)
	# VISUAL_TRUTH_500 #373 — wall power-strip amber standby pin.
	var strip_led := MeshInstance3D.new()
	strip_led.name = "PowerStripStandbyLed"
	strip_led.mesh = VoxelMat.get_box(Vector3(0.045, 0.045, 0.045))
	strip_led.material_override = VoxelMat.make_emissive(Color(1.0, 0.58, 0.12))
	strip_led.position = Vector3(heater_x - 0.8 + 0.58, -0.28, -TANK_HALF_D - 0.48)
	strip_led.visible = false
	c.add_child(strip_led)
	_strip_standby_led = strip_led
	# Subtle warm glow. Tiny range so it doesn't bleed into the rest of
	# the tank — just a hint of heat near the rod.
	var glow := OmniLight3D.new()
	glow.light_color = Color8(255, 120, 60)
	glow.light_energy = 0.6
	glow.omni_range = 1.4
	glow.omni_attenuation = 2.4
	glow.position = Vector3(heater_x, heater_base_y + rod_h * 0.5, heater_z)
	c.add_child(glow)
	_heater_glow = glow
	_heater_world_pos = Vector3(heater_x, heater_base_y + rod_h * 0.5, heater_z)


# ---- Room environment ----
#
# Builds optional geometry around the tank — wooden desk surface, back
# wall, lamp, books, plant — based on TankConfig.environment_preset.
# The default "void" preset is a no-op (preserves the classic isolated-
# tank look). Other presets read their color palette from
# TankConfig.ENVIRONMENT_PRESETS so swapping in new themes is just a
# data change. Everything voxelizes through the same palette quantizer
# as the tank so the room feels of-a-piece, not pasted on.

# Desaturate + darken room props so the tank remains the light source (#17).
# Room surface value ladder — see _build_room_environment. Each step must
# clear a palette bucket or the surfaces merge after quantisation.
const ROOM_VALUE_DESK: float = 0.16
const ROOM_VALUE_WALL: float = 0.44
const ROOM_VALUE_CABINET: float = 0.52
const ROOM_VALUE_KICK: float = 0.74
const ROOM_VALUE_FLOOR: float = 0.80


func _dress_room_look(room: Node3D, preset_name: String, desk_y: float,
		desk_half_w: float, desk_half_d: float, wall_z: float, light_color: Color) -> void:
	if preset_name == "bedroom_desk":
		_add_light_pool(room, Vector3(-desk_half_w + 2.2, desk_y + 0.04, -desk_half_d + 2.2),
			Color(light_color.r, light_color.g * 0.82, light_color.b * 0.55, 0.22), 2.4)
	elif preset_name == "dark_cabinet":
		var rim := MeshInstance3D.new()
		rim.name = "CabinetRim"
		rim.mesh = VoxelMat.get_box(Vector3(desk_half_w * 1.8, 0.04, 0.06))
		rim.material_override = VoxelMat.make_emissive(Color(0.55, 0.62, 0.7))
		rim.position = Vector3(0.0, desk_y + 0.08, desk_half_d * 0.15)
		room.add_child(rim)
	elif preset_name == "forest_window":
		for i in 6:
			var dap := MeshInstance3D.new()
			dap.mesh = VoxelMat.get_box(Vector3(0.7, 0.9, 0.04))
			var leaf := StandardMaterial3D.new()
			leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			leaf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			leaf.albedo_color = Color(0.35, 0.55, 0.28, 0.22)
			dap.material_override = leaf
			dap.position = Vector3(lerpf(-4.0, 4.0, float(i) / 5.0), desk_y + 3.0 + float(i % 2), wall_z + 0.15)
			room.add_child(dap)
	elif preset_name == "blackwater_den":
		_add_light_pool(room, Vector3(-desk_half_w + 2.2, desk_y + 0.05, -desk_half_d + 2.0),
			Color(0.85, 0.48, 0.18, 0.26), 2.2)
	elif preset_name == "green_corner":
		for i in 3:
			var leaf_box := MeshInstance3D.new()
			leaf_box.mesh = VoxelMat.get_box(Vector3(1.4, 0.35, 0.9))
			var soft := StandardMaterial3D.new()
			soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			soft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			soft.albedo_color = Color(0.2, 0.38, 0.16, 0.45)
			leaf_box.material_override = soft
			leaf_box.position = Vector3(-2.2 + float(i) * 1.6, desk_y + 0.4, desk_half_d - 0.2)
			leaf_box.rotation.y = 0.4 * float(i)
			room.add_child(leaf_box)
	elif preset_name == "studio":
		var top := OmniLight3D.new()
		top.light_color = Color(0.9, 0.92, 0.95)
		top.light_energy = 0.45
		top.omni_range = 14.0
		top.position = Vector3(0.0, desk_y + 8.0, 0.0)
		room.add_child(top)
	elif preset_name == "shop_shelf":
		for row in 2:
			for col in 4:
				var other := MeshInstance3D.new()
				other.mesh = VoxelMat.get_box(Vector3(1.3, 1.0, 0.7))
				var dim := StandardMaterial3D.new()
				dim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				dim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				dim.albedo_color = Color(0.25, 0.4, 0.48, 0.35)
				other.material_override = dim
				other.position = Vector3(-4.5 + float(col) * 2.4, desk_y + 1.4 + float(row) * 1.5, wall_z + 0.6)
				room.add_child(other)


func _add_light_pool(room: Node3D, at: Vector3, col: Color, span: float) -> MeshInstance3D:
	var pool := MeshInstance3D.new()
	pool.name = "LightPool"
	pool.mesh = VoxelMat.get_box(Vector3(span, 0.02, span * 0.7))
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	pool.material_override = mat
	pool.position = at
	room.add_child(pool)
	return pool


func _make_room_sun_patch_material(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = col
	return mat


func _build_room_sun_patches(parent: Node3D, wall_z: float, desk_y: float,
		desk_half_d: float, light_color: Color) -> void:
	# VISUAL_TRUTH_500 #097 — sun patch slides across floor + wall with day phase.
	var warm := Color(light_color.r, light_color.g * 0.94, light_color.b * 0.82, 0.24)
	var floor_patch := MeshInstance3D.new()
	floor_patch.name = "RoomSunPatchFloor"
	var floor_quad := QuadMesh.new()
	floor_quad.size = Vector2(3.6, 2.8)
	floor_patch.mesh = floor_quad
	floor_patch.material_override = _make_room_sun_patch_material(warm)
	floor_patch.rotation.x = -PI * 0.5
	var floor_base := Vector3(0.0, desk_y + 0.05, wall_z + desk_half_d * 0.34)
	floor_patch.position = floor_base
	floor_patch.set_meta("base_pos", floor_base)
	parent.add_child(floor_patch)
	_sun_patch = floor_patch
	var wall_patch := MeshInstance3D.new()
	wall_patch.name = "RoomSunPatchWall"
	var wall_quad := QuadMesh.new()
	wall_quad.size = Vector2(2.6, 3.0)
	wall_patch.mesh = wall_quad
	wall_patch.material_override = _make_room_sun_patch_material(
		Color(warm.r, warm.g, warm.b, 0.16))
	var wall_base := Vector3(0.0, desk_y + 4.15, wall_z + 0.22)
	wall_patch.position = wall_base
	wall_patch.rotation.y = PI
	wall_patch.set_meta("base_pos", wall_base)
	parent.add_child(wall_patch)
	_room_sun_patch_wall = wall_patch


func _tick_room_sun_patches(dl: float, sun_phase: float, sunset_w: float) -> void:
	var daytime: bool = dl > 0.32 and sun_phase > 0.09 and sun_phase < 0.88
	var slide: float = lerpf(-1.0, 1.0, sun_phase)
	var bright: float = clampf(dl * 0.9 - sunset_w * 0.3, 0.0, 1.0)
	if _sun_patch != null and is_instance_valid(_sun_patch):
		_sun_patch.visible = daytime
		if daytime:
			var floor_base: Vector3 = _sun_patch.get_meta("base_pos", _sun_patch.position)
			_sun_patch.position = floor_base + Vector3(slide * 4.8, 0.0, slide * 0.42)
			if _sun_patch.material_override is StandardMaterial3D:
				var fm: StandardMaterial3D = _sun_patch.material_override as StandardMaterial3D
				fm.albedo_color.a = 0.06 + bright * 0.24
			if _glass_material_ref != null:
				var touch: float = 1.0 - clampf(absf(_sun_patch.position.x) / 4.5, 0.0, 1.0)
				_glass_material_ref.set_shader_parameter(
					"caustic_band", lerpf(0.08, 0.42, touch))
	if _room_sun_patch_wall != null and is_instance_valid(_room_sun_patch_wall):
		_room_sun_patch_wall.visible = daytime
		if daytime:
			var wall_base: Vector3 = _room_sun_patch_wall.get_meta(
				"base_pos", _room_sun_patch_wall.position)
			_room_sun_patch_wall.position = wall_base + Vector3(slide * 1.6, slide * 0.62, 0.0)
			if _room_sun_patch_wall.material_override is StandardMaterial3D:
				var wm: StandardMaterial3D = _room_sun_patch_wall.material_override \
						as StandardMaterial3D
				wm.albedo_color.a = 0.04 + bright * 0.16


func _build_room_window_shaft_dust(parent: Node3D, wall_z: float, sky_y: float) -> void:
	# VISUAL_TRUTH_500 #377 — motes only in the window light shaft (room-side).
	var dust := GPUParticles3D.new()
	dust.name = "WindowShaftDust"
	dust.amount = _ROOM_SHAFT_DUST_AMOUNT
	dust.lifetime = 11.0
	dust.preprocess = dust.lifetime * 0.45
	dust.randomness = 0.42
	dust.local_coords = false
	var half_w: float = _ROOM_WINDOW_SKY_W * 0.44
	var half_h: float = _ROOM_WINDOW_SKY_H * 0.48
	dust.position = Vector3(0.0, sky_y, wall_z + 0.58)
	dust.visibility_aabb = AABB(
		Vector3(-half_w - 0.15, sky_y - half_h, wall_z + 0.05),
		Vector3(half_w * 2.0 + 0.3, half_h * 2.0, 1.2))
	var shaft_pm := ParticleProcessMaterial.new()
	shaft_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	shaft_pm.emission_box_extents = Vector3(half_w, half_h, 0.48)
	shaft_pm.gravity = Vector3(0.0, -0.012, 0.0)
	shaft_pm.initial_velocity_min = 0.008
	shaft_pm.initial_velocity_max = 0.04
	shaft_pm.direction = Vector3(0.02, -0.2, 0.08).normalized()
	shaft_pm.spread = 28.0
	shaft_pm.turbulence_enabled = true
	shaft_pm.turbulence_noise_strength = 0.05
	shaft_pm.turbulence_noise_speed_random = 0.35
	shaft_pm.turbulence_noise_scale = 1.1
	shaft_pm.scale_min = 0.02
	shaft_pm.scale_max = 0.048
	var shaft_alpha := CurveTexture.new()
	var sac := Curve.new()
	sac.add_point(Vector2(0.0, 0.0))
	sac.add_point(Vector2(0.12, 0.38))
	sac.add_point(Vector2(0.8, 0.32))
	sac.add_point(Vector2(1.0, 0.0))
	shaft_alpha.curve = sac
	shaft_pm.alpha_curve = shaft_alpha
	dust.process_material = shaft_pm
	var dust_mesh := SphereMesh.new()
	dust_mesh.radius = 0.014
	dust_mesh.height = 0.028
	dust_mesh.radial_segments = 4
	dust_mesh.rings = 2
	dust_mesh.material = VoxelMat.make_bubble(Color(0.98, 0.94, 0.84, 0.34))
	dust.draw_pass_1 = dust_mesh
	dust.emitting = not AccessibilityRuntime.reduced_motion_enabled()
	parent.add_child(dust)
	_room_window_dust = dust


func _room_calm_color(c: Color, darken: float, desat: float) -> Color:
	var out: Color = c.darkened(clampf(darken, 0.0, 0.9))
	var luma: float = out.r * 0.299 + out.g * 0.587 + out.b * 0.114
	return out.lerp(Color(luma, luma, luma), clampf(desat, 0.0, 1.0))


func _build_room_environment() -> void:
	_room_fill_color = Color(0, 0, 0)
	var cfg := AppServices.tank_config()
	if cfg == null:
		return
	var preset_name: String = String(cfg.environment_preset)
	if preset_name == "void" or preset_name == "":
		return
	var preset: Dictionary = cfg.current_environment_profile()
	if preset.is_empty() or preset.get("label") == "Void (no room)":
		return

	var room := Node3D.new()
	room.name = "RoomEnvironment"
	room.rotation.y = 0.055
	add_child(room)

	# Resolve colors. Each preset stores RGB int arrays we convert to Color8.
	var desk_rgb: Array = preset.get("desk_color", [120, 90, 60])
	var wall_rgb: Array = preset.get("wall_color", [200, 190, 175])
	var accent_rgb: Array = preset.get("accent_color", [220, 165, 90])
	var light_rgb: Array = preset.get("light_color", [255, 235, 200])
	var desk_color: Color = Color8(desk_rgb[0], desk_rgb[1], desk_rgb[2])
	var wall_color: Color = Color8(wall_rgb[0], wall_rgb[1], wall_rgb[2])
	var accent_color: Color = Color8(accent_rgb[0], accent_rgb[1], accent_rgb[2])
	var light_color: Color = Color8(light_rgb[0], light_rgb[1], light_rgb[2])
	_room_fill_color = light_color
	# Desaturate + darken the room so the tank stays the light source (#17, #18).
	# ROOM VALUE LADDER.
	#
	# The room rendered as one flat beige — wall, desk, cabinet and floor all
	# indistinguishable — which is what made the tank look like it was
	# floating in a void even after the stand was built. The cause is not
	# that the colours were identical; it is that they were CLOSE, and the
	# palette-quantize pass snaps near values into the same palette entry.
	# Below one palette step apart, two surfaces render as the same colour no
	# matter what you set.
	#
	# So the surfaces are spaced deliberately, brightest to darkest, in the
	# order an interior actually reads: the desk top catches the tank's own
	# light, the wall sits behind it, the cabinet is a vertical face in
	# shadow, and the floor is darkest. Keep these gaps wide or the ladder
	# collapses back into beige.
	desk_color = _room_calm_color(desk_color, ROOM_VALUE_DESK + 0.06, 0.40)
	wall_color = _room_calm_color(wall_color, ROOM_VALUE_WALL + 0.08, 0.56)
	accent_color = _room_calm_color(accent_color, 0.36, 0.44)
	# Cache four shades of the desk colour so the surface reads as
	# organic wood grain instead of a 2-tone checkerboard. Hash-noise
	# below picks one of these per cell so the pattern looks irregular.
	# Use VoxelMat.make_room so the desk + wall fade toward the warm
	# haze colour with view distance — pushes the room geometry back
	# behind the tank visually.
	# Distant room surfaces recede toward the room's own shadow with a trace of
	# lamp warmth — NOT toward the lamp itself, which is what erased the value
	# ladder above. See WorldRoomBuilder.haze_target (VISUAL_DIRECTIONS #2).
	var haze_tint: Color = WorldRoomBuilder.haze_target(light_color, desk_color)
	_room_haze_base = haze_tint
	var desk_mat: ShaderMaterial = VoxelMat.make_room(desk_color, 0.55, haze_tint)
	var desk_dark_mat: ShaderMaterial = VoxelMat.make_room(desk_color.darkened(0.18), 0.55, haze_tint)
	var desk_mid_mat: ShaderMaterial = VoxelMat.make_room(desk_color.darkened(0.08), 0.55, haze_tint)
	var desk_light_mat: ShaderMaterial = VoxelMat.make_room(desk_color.lightened(0.10), 0.55, haze_tint)
	# HOLISTIC #072 — quieter wall haze than desk so the tank keeps first glance.
	var wall_mat: ShaderMaterial = VoxelMat.make_room(wall_color, 0.52, haze_tint)
	var accent_mat: ShaderMaterial = VoxelMat.make_room(accent_color, 0.50, haze_tint)

	# Desk surface. Three-ish-voxel-thick wooden slab the tank sits on,
	# extending out from the tank footprint on all sides so the bottom of
	# the glass reads as resting on a real surface, not levitating.
	var desk_y: float = -0.6
	var desk_half_w: float = TANK_HALF_W + 5.0
	var desk_half_d: float = TANK_HALF_D + 4.0
	var desk_thickness: float = 1.2
	# Build the desk as a 2D grid of "plank" voxels. Material per voxel is
	# picked by a hash of (ix, iz) running through four shade bands —
	# light, default, mid, dark — so the surface looks like irregular
	# wood grain instead of the previous rigid alternating checkerboard
	# (which read as a wallpaper or pink lattice in warmer presets).
	# Static room tiles share one draw per material; animated props stay independent.
	var room_batch := HardscapeBatch.new()
	var plank_size: float = 1.25
	var nx: int = int(desk_half_w * 2.0 / plank_size) + 1
	var nz: int = int(desk_half_d * 2.0 / plank_size) + 1
	for ix in nx:
		for iz in nz:
			var px: float = -desk_half_w + (float(ix) + 0.5) * plank_size
			var pz: float = -desk_half_d + (float(iz) + 0.5) * plank_size
			# Hash-noise: cheap deterministic per-cell value in [0..1].
			var h: float = fposmod(
				sin(float(ix) * 12.9898 + float(iz) * 78.233) * 43758.5453, 1.0)
			var mat: Material
			if h < 0.18:
				mat = desk_dark_mat
			elif h < 0.46:
				mat = desk_mid_mat
			elif h < 0.78:
				mat = desk_mat
			else:
				mat = desk_light_mat
			var plank_mesh: BoxMesh = VoxelMat.get_box(Vector3(plank_size * 0.96,
				desk_thickness, plank_size * 0.96)) as BoxMesh
			room_batch.add(room, Vector3(px, desk_y - desk_thickness * 0.5, pz),
				plank_mesh.size, mat)
	# Front lip of the desk: a slightly raised edge to suggest a real
	# table edge in front of the camera.
	for ix in nx:
		var px2: float = -desk_half_w + (float(ix) + 0.5) * plank_size
		var lip_mesh: BoxMesh = VoxelMat.get_box(Vector3(plank_size * 0.96, 0.12, 0.2)) as BoxMesh
		room_batch.add(room, Vector3(px2, desk_y + 0.02, desk_half_d - 0.1),
			lip_mesh.size, desk_dark_mat)

	# The tank stood on a floating slab: a 1.2-thick desk surface with
	# nothing beneath it and no floor, so the whole thing read as levitating
	# in a void (tank realism pass). A real aquarium sits on a stand.
	_build_tank_stand(room, desk_y, desk_half_w, desk_half_d,
		desk_color, haze_tint)
	_build_under_stand_rug(room, desk_color, haze_tint)
	var stand_root: Node3D = room.get_node_or_null("TankStand") as Node3D
	if stand_root != null and _environment_wants_keeper_clutter(preset_name, preset):
		_build_keeper_clutter_props(room, stand_root, desk_y, haze_tint)

	_build_room_floor_caustic(room, desk_y, desk_half_w, desk_half_d)

	# REAL_TANK_FIDELITY #179–181 — bathroom mirror + white mat for counter_mirror.
	if preset_name == "counter_mirror":
		_build_counter_mirror_props(room, desk_y, desk_half_w, desk_half_d, wall_mat, haze_tint)

	# Foreground occluder — desk lip silhouette in the bottom band (#13).
	var occ := MeshInstance3D.new()
	occ.name = "ForegroundOccluder"
	occ.mesh = VoxelMat.get_box(Vector3(desk_half_w * 2.1, 0.65, 0.32))
	occ.material_override = VoxelMat.make(Color(0.015, 0.012, 0.018))
	occ.position = Vector3(0.0, desk_y - 0.08, desk_half_d + 0.12)
	room.add_child(occ)

	# Back wall. Stands behind the tank, extending up past the camera's
	# pitch range. Built as a flat grid of voxels for the same palette
	# coherence as the desk.
	var wall_z: float = -desk_half_d - 0.4
	var wall_half_w: float = desk_half_w + 1.0
	var wall_height: float = 16.0
	var wall_y_min: float = desk_y - 1.0
	var brick_h: float = 1.0
	var brick_w: float = 1.5
	var rows: int = int(wall_height / brick_h) + 1
	var cols: int = int(wall_half_w * 2.0 / brick_w) + 1
	
	# Wall cutout coordinates for window
	var include_window: bool = not not preset.get("include_window", false)
	var window_w_half: float = 3.5
	var window_h_half: float = 2.5
	var window_center_y: float = desk_y + 4.5
	
	# Wall shade variation. The previous (r*3 + col) % 5 pattern produced
	# visible diagonal stripes; we replace it with hash-noise + a
	# subtle vertical lightness gradient (darker near the floor, lighter
	# near the ceiling — simulates indirect light spilling down from a
	# room light above). The wall now reads as an actual painted surface.
	var wall_dim_mat: ShaderMaterial = VoxelMat.make_room(wall_color.darkened(0.10), 0.65, haze_tint)
	var wall_light_mat: ShaderMaterial = VoxelMat.make_room(wall_color.lightened(0.07), 0.65, haze_tint)
	for r in rows:
		for col in cols:
			var bx: float = -wall_half_w + (float(col) + 0.5) * brick_w
			var by: float = wall_y_min + (float(r) + 0.5) * brick_h

			if include_window:
				var brick_left: float = bx - brick_w * 0.5
				var brick_right: float = bx + brick_w * 0.5
				var brick_bottom: float = by - brick_h * 0.5
				var brick_top: float = by + brick_h * 0.5
				# If brick overlaps window rectangle, skip spawning it
				if brick_right > -window_w_half and brick_left < window_w_half and \
				   brick_top > (window_center_y - window_h_half) and brick_bottom < (window_center_y + window_h_half):
					continue
			# Hash-noise + vertical lightness gradient. h ∈ [0..1] picks
			# a shade; vfac (0 at floor, 1 at ceiling) biases brighter
			# voxels toward the top of the wall.
			var h: float = fposmod(
				sin(float(col) * 17.317 + float(r) * 39.713) * 12961.7, 1.0)
			var vfac: float = clampf(float(r) / float(maxi(1, rows - 1)), 0.0, 1.0)
			var biased: float = clampf(h + (vfac - 0.5) * 0.20, 0.0, 1.0)
			var bmat: Material
			if biased < 0.08:
				bmat = accent_mat       # rare warm accent brick
			elif biased < 0.40:
				bmat = wall_dim_mat
			elif biased < 0.82:
				bmat = wall_mat
			else:
				bmat = wall_light_mat
			var brick_mesh: BoxMesh = VoxelMat.get_box(Vector3(brick_w * 0.96, brick_h * 0.96, 0.4)) as BoxMesh
			room_batch.add(room, Vector3(bx, by, wall_z), brick_mesh.size, bmat)
	room_batch.flush()

	# VISUAL_TRUTH_500 #370 — skirting at the rear wall / floor junction.
	var stand_h_skirt: float = TankSpec.units_for_inches(30.0)
	var floor_top_y: float = desk_y - 1.2 - stand_h_skirt - 0.2
	var skirt_h: float = 0.20
	var skirt_mat: ShaderMaterial = VoxelMat.make_room(
		wall_color.darkened(0.20).lerp(accent_color, 0.08), 0.48, haze_tint)
	var skirting := MeshInstance3D.new()
	skirting.name = "RoomSkirting"
	skirting.mesh = VoxelMat.get_box(Vector3(wall_half_w * 2.02, skirt_h, 0.12))
	skirting.material_override = skirt_mat
	skirting.position = Vector3(0.0, floor_top_y + skirt_h * 0.5, wall_z + 0.26)
	room.add_child(skirting)
	var skirt_cap := MeshInstance3D.new()
	skirt_cap.name = "RoomSkirtingCap"
	skirt_cap.mesh = VoxelMat.get_box(Vector3(wall_half_w * 2.02, 0.04, 0.14))
	skirt_cap.material_override = VoxelMat.make_room(wall_color.darkened(0.12), 0.50, haze_tint)
	skirt_cap.position = Vector3(0.0, floor_top_y + skirt_h + 0.02, wall_z + 0.27)
	room.add_child(skirt_cap)

	if _environment_wants_wall_socket(preset_name, preset):
		_build_room_wall_socket_prop(room, wall_z, floor_top_y, desk_half_w, haze_tint)
	if _environment_wants_fish_print(preset_name, preset):
		_build_room_fish_print_prop(room, wall_z, desk_y, wall_color, accent_color, haze_tint)
	if _environment_wants_den_wall_shelf(preset_name, preset):
		_build_den_wall_shelf_prop(room, wall_z, desk_y, desk_half_w, haze_tint)
	if _environment_wants_desk_seat(preset_name, preset) and stand_root != null:
		_build_desk_seat_prop(room, stand_root, desk_y, desk_half_w, desk_half_d, haze_tint)

	# VISUAL_TRUTH_500 #367 — upward fixture scallop on the back wall.
	var scallop_w: float = TANK_HALF_W * 2.1 + 1.4
	var scallop_h: float = TANK_HEIGHT * 1.25
	var scallop_quad := QuadMesh.new()
	scallop_quad.size = Vector2(scallop_w, scallop_h)
	var scallop_grad := Gradient.new()
	scallop_grad.set_color(0, Color(1.0, 0.92, 0.76, 0.34))
	scallop_grad.set_color(1, Color(1.0, 0.92, 0.76, 0.0))
	var scallop_tex := GradientTexture2D.new()
	scallop_tex.width = 8
	scallop_tex.height = 128
	scallop_tex.fill_from = Vector2(0.5, 1.0)
	scallop_tex.fill_to = Vector2(0.5, 0.0)
	scallop_tex.gradient = scallop_grad
	var scallop_mat := StandardMaterial3D.new()
	scallop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	scallop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	scallop_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	scallop_mat.albedo_texture = scallop_tex
	scallop_mat.albedo_color = Color(1.0, 0.94, 0.82, 0.18)
	var wall_scallop := MeshInstance3D.new()
	wall_scallop.name = "TankWallScallop"
	wall_scallop.mesh = scallop_quad
	wall_scallop.material_override = scallop_mat
	wall_scallop.position = Vector3(0.0, desk_y + TANK_HEIGHT * 0.82, wall_z + 0.24)
	wall_scallop.rotation.y = PI
	room.add_child(wall_scallop)
	_room_wall_scallop = wall_scallop
	_room_wall_scallop_mat = scallop_mat

	# Build window frame/sky if active
	if include_window:
		_build_room_window(room, wall_z, wall_mat, desk_dark_mat, preset)
		var sky_y_win: float = float(_room_window_state.get("sky_y", desk_y + 4.5))
		_build_room_sun_patches(room, wall_z, desk_y, desk_half_d, light_color)
		_build_room_window_shaft_dust(room, wall_z, sky_y_win)

	# Soft warm room light from the side — simulates a window or lamp.
	var room_light := OmniLight3D.new()
	room_light.name = "RoomSideFill"
	room_light.light_color = light_color
	room_light.light_energy = 0.08
	room_light.omni_range = 36.0
	room_light.omni_attenuation = 1.6
	room_light.position = Vector3(desk_half_w + 2.0, desk_y + 6.0, wall_z + 4.0)
	room.add_child(room_light)
	_room_side_light = room_light

	# Tank-cast warm light — desk spill synced to fixture color in _process.
	var tank_spill := OmniLight3D.new()
	tank_spill.name = "TankSpill"
	tank_spill.light_color = Color(1.0, 0.92, 0.78)
	tank_spill.light_energy = 0.65
	tank_spill.omni_range = maxf(TANK_HALF_W, TANK_HALF_D) * 2.8 + 4.0
	tank_spill.omni_attenuation = 1.25
	tank_spill.shadow_enabled = false
	tank_spill.position = Vector3(0.0, desk_y + 0.05, 0.0)
	room.add_child(tank_spill)
	_room_tank_spill = tank_spill

	# Back-wall bounce — picks up reef blue / planted pink at night.
	var wall_bounce := OmniLight3D.new()
	wall_bounce.name = "TankWallBounce"
	wall_bounce.light_color = light_color
	wall_bounce.light_energy = 0.18
	wall_bounce.omni_range = desk_half_w * 1.6
	wall_bounce.omni_attenuation = 1.6
	wall_bounce.shadow_enabled = false
	wall_bounce.position = Vector3(0.0, desk_y + 4.5, wall_z + 1.2)
	room.add_child(wall_bounce)
	_room_wall_bounce = wall_bounce

	# Contact shadow under the tank stand — grounds the aquarium (#29).
	var contact := MeshInstance3D.new()
	contact.name = "TankContactShadow"
	contact.mesh = VoxelMat.get_box(Vector3(TANK_HALF_W * 2.05, 0.04, TANK_HALF_D * 2.05))
	contact.material_override = VoxelMat.make_room(Color(0.04, 0.03, 0.03), 0.35, haze_tint)
	contact.position = Vector3(0.0, desk_y + 0.02, 0.0)
	room.add_child(contact)

	# Front desk rim — visible pool of fixture color on the surface at night.
	var desk_rim := SpotLight3D.new()
	desk_rim.name = "TankDeskRim"
	desk_rim.spot_range = maxf(TANK_HALF_W, TANK_HALF_D) * 2.2 + 3.0
	desk_rim.spot_angle = 68.0
	desk_rim.spot_attenuation = 1.2
	desk_rim.light_energy = 0.0
	desk_rim.shadow_enabled = false
	desk_rim.position = Vector3(0.0, desk_y + 0.15, TANK_HALF_D * 0.25)
	desk_rim.rotation_degrees = Vector3(-82.0, 0.0, 0.0)
	room.add_child(desk_rim)
	_room_desk_rim = desk_rim

	# Soft wash on the wall around the window from the tank at night.
	var window_glow := OmniLight3D.new()
	window_glow.name = "TankWindowGlow"
	window_glow.light_energy = 0.0
	window_glow.omni_range = desk_half_w * 1.2
	window_glow.omni_attenuation = 1.9
	window_glow.shadow_enabled = false
	window_glow.position = Vector3(0.0, desk_y + 4.2, wall_z + 0.6)
	room.add_child(window_glow)
	_room_window_glow = window_glow

	# Lamp (preset-controlled). Tall thin stand + a glowing shade on the
	# left side of the desk, just outside the tank's footprint.
	if preset.get("include_lamp", false):
		_build_room_lamp(room, Vector3(-desk_half_w + 2.0, desk_y, -desk_half_d + 1.6),
			accent_color, light_color)
	_dress_room_look(room, preset_name, desk_y, desk_half_w, desk_half_d, wall_z, light_color)

	# Book stack on the right side of the desk.
	if preset.get("include_books", false):
		_build_room_books(room, Vector3(desk_half_w - 2.4, desk_y + 0.05,
			-desk_half_d + 1.4))

	# Small house plant in front of the wall, to one side.
	if preset.get("include_plant", false):
		_build_room_plant(room, Vector3(-desk_half_w + 2.0, desk_y + 0.05,
			-desk_half_d + 2.6))

	# Cozy Steaming Coffee/Tea Mug
	if preset.get("include_mug", false):
		_build_room_mug(room, Vector3(desk_half_w - 3.4, desk_y, -desk_half_d + 1.8), accent_color)
	_build_food_tin(room, Vector3(desk_half_w - 1.6, desk_y, desk_half_d * 0.35))
	_build_desk_tools(room, Vector3(-desk_half_w + 0.4, desk_y, desk_half_d * 0.2))
	_build_seasonal_prop(room, Vector3(desk_half_w - 2.2, desk_y + 0.2, desk_half_d * 0.45))

	# Vintage Alarm Clock (Functioning)
	if preset.get("include_clock", false):
		_build_room_clock(room, Vector3(desk_half_w - 1.2, desk_y, -desk_half_d + 1.8), accent_color)

	# Interactive Record Player
	if preset.get("include_record_player", false):
		_build_room_record_player(room, Vector3(-desk_half_w + 4.2, desk_y, -desk_half_d + 1.8))

	# Dynamic Lava Lamp
	if preset.get("include_lava_lamp", false):
		_build_room_lava_lamp(room, Vector3(-desk_half_w + 2.0, desk_y, -desk_half_d + 1.6),
			Color8(160, 160, 165), accent_color)
	var stand_for_cable: Node3D = room.get_node_or_null("TankStand") as Node3D
	if stand_for_cable != null:
		_build_fixture_power_cable_drop(room, stand_for_cable)


func _build_counter_mirror_props(parent: Node3D, desk_y: float,
		desk_half_w: float, desk_half_d: float, _wall_mat: Material,
		haze_tint: Color) -> void:
	# REAL_TANK_FIDELITY #179–181 — mirror behind the tank + white mat under it.
	var mirror_mat := VoxelMat.make_emissive(Color(0.28, 0.32, 0.36))
	var frame_mat := VoxelMat.make_room(Color8(90, 88, 84), 0.55, haze_tint)
	var wall_z: float = -desk_half_d + 0.4
	# Mirror pane — reflects tank glow by being slightly emissive.
	var pane := MeshInstance3D.new()
	pane.name = "BathroomMirror"
	pane.mesh = VoxelMat.get_box(Vector3(TANK_HALF_W * 2.4 + 1.2, TANK_HEIGHT * 1.35, 0.06))
	pane.material_override = mirror_mat
	pane.position = Vector3(0.15, desk_y + TANK_HEIGHT * 0.55, wall_z - 0.08)
	parent.add_child(pane)
	# Frame.
	_add_cube(parent, pane.position + Vector3(0, TANK_HEIGHT * 0.72, 0),
		Vector3(TANK_HALF_W * 2.5 + 1.4, 0.12, 0.1), frame_mat)
	_add_cube(parent, pane.position + Vector3(0, -TANK_HEIGHT * 0.72, 0),
		Vector3(TANK_HALF_W * 2.5 + 1.4, 0.12, 0.1), frame_mat)
	# White mat under the tank, slightly off-square (#181).
	var mat_col := VoxelMat.make_room(Color8(236, 234, 228), 0.4, haze_tint)
	var mat_mi := MeshInstance3D.new()
	mat_mi.name = "CounterMat"
	mat_mi.mesh = VoxelMat.get_box(Vector3(TANK_HALF_W * 2.0 + 1.8, 0.04, TANK_HALF_D * 2.0 + 1.4))
	mat_mi.material_override = mat_col
	mat_mi.position = Vector3(0.12, desk_y + 0.03, 0.08)
	mat_mi.rotation.y = 0.04
	parent.add_child(mat_mi)
	# Tweezers on the mat (#160).
	var tweezer := VoxelMat.make(Color8(160, 165, 170))
	_add_cube(parent, Vector3(TANK_HALF_W * 0.55, desk_y + 0.08, TANK_HALF_D * 0.7),
		Vector3(0.06, 0.06, 0.85), tweezer)
	_add_cube(parent, Vector3(TANK_HALF_W * 0.55 + 0.08, desk_y + 0.08, TANK_HALF_D * 0.7),
		Vector3(0.06, 0.06, 0.85), tweezer)
	# REAL_TANK_FIDELITY #185 — cropped props: towel ring + partial wall slice,
	# not a fully framed bathroom set.
	var chrome := VoxelMat.make_room(Color8(170, 175, 180), 0.45, haze_tint)
	_add_cube(parent, Vector3(-desk_half_w * 0.55, desk_y + TANK_HEIGHT * 0.85, wall_z + 0.25),
		Vector3(0.08, 0.55, 0.08), chrome)
	_add_cube(parent, Vector3(-desk_half_w * 0.55, desk_y + TANK_HEIGHT * 0.55, wall_z + 0.25),
		Vector3(0.42, 0.08, 0.08), chrome)
	# Partial towel hanging off-frame.
	var towel := VoxelMat.make_room(Color8(210, 205, 198), 0.5, haze_tint)
	_add_cube(parent, Vector3(-desk_half_w * 0.55 - 0.05, desk_y + TANK_HEIGHT * 0.25, wall_z + 0.35),
		Vector3(0.35, 0.7, 0.12), towel)
	# Cropped counter edge — a short return that disappears out of frame.
	_add_cube(parent, Vector3(desk_half_w * 0.95, desk_y + 0.02, desk_half_d * 0.35),
		Vector3(0.55, 0.08, 1.2), VoxelMat.make_room(Color8(228, 226, 220), 0.4, haze_tint))


# Cabinet + floor beneath the desk surface (tank realism pass).
#
# THE SCALE TRICK. A stand is furniture for a HUMAN, so it is ~30 inches tall
# whatever tank goes on it — a nano and a 120 gallon sit at the same height.
# Holding it constant while the tank above varies is precisely what makes
# tank size read: the viewer gets a fixed reference to measure against. Scale
# the stand with the tank and every tank looks identical.
#
# Proportions follow real aquarium cabinets: the body is inset so the surface
# overhangs it, and a recessed toe-kick keeps it from reading as a monolith.
func _build_tank_stand(parent: Node3D, desk_y: float, desk_half_w: float,
		desk_half_d: float, desk_color: Color, haze_tint: Color) -> void:
	# The cabinet builds its OWN materials rather than reusing the desk's.
	# Sharing them made the stand the same tone as the surface, the wall and
	# the floor — it read as a pale plinth, and the doors were invisible.
	# Real stands are darker than the top they carry; the contrast is what
	# separates the mass and sells it as furniture.
	# Room materials are deliberately flattened (palette_global_scale 0.35,
	# haze blending) so the room never out-competes the tank. Good direction,
	# but it ate the stand's separation — cabinet, desk, wall and floor all
	# landed on one beige. Differentiate by VALUE, and use a low haze: the
	# cabinet is the nearest thing to camera, so it should hold its own tone
	# rather than fading into the back wall.
	var stand_color: Color = desk_color.darkened(ROOM_VALUE_CABINET)
	var env_name: String = ""
	if _cfg_node != null:
		env_name = String(_cfg_node.environment_preset)
	if env_name in ["dark_cabinet", "counter_mirror"]:
		stand_color = Color(0.42, 0.44, 0.46)
	elif env_name in ["sunny_window", "forest_window", "green_corner"]:
		stand_color = desk_color.lightened(0.12).lerp(Color(0.72, 0.74, 0.7), 0.45)
	var body_mat: ShaderMaterial = VoxelMat.make_room(stand_color, 0.18, haze_tint)
	var door_mat: ShaderMaterial = VoxelMat.make_room(
		desk_color.darkened(ROOM_VALUE_CABINET - 0.14), 0.18, haze_tint)
	var dark_mat: ShaderMaterial = VoxelMat.make_room(
		desk_color.darkened(ROOM_VALUE_KICK), 0.14, haze_tint)
	var stand_h: float = TankSpec.units_for_inches(30.0)
	var top_y: float = desk_y - 1.2
	var floor_y: float = top_y - stand_h

	# Overhang: real cabinet tops proud the body by an inch or two, not a
	# foot. Too much and the surface looks unsupported.
	var inset: float = 0.55
	var body_hw: float = maxf(1.0, desk_half_w - inset)
	var body_hd: float = maxf(0.8, desk_half_d - inset * 0.7)
	var kick_h: float = minf(0.9, stand_h * 0.14)
	var body_h: float = stand_h - kick_h
	var body_y: float = top_y - body_h * 0.5

	var stand_root := Node3D.new()
	stand_root.name = "TankStand"
	stand_root.set_meta("body_hw", body_hw)
	stand_root.set_meta("body_hd", body_hd)
	stand_root.set_meta("top_y", top_y)
	stand_root.set_meta("floor_y", floor_y)
	parent.add_child(stand_root)

	var body := MeshInstance3D.new()
	body.name = "StandBody"
	body.mesh = VoxelMat.get_box(Vector3(body_hw * 2.0, body_h, body_hd * 2.0))
	body.material_override = body_mat
	body.position = Vector3(0.0, body_y, 0.0)
	stand_root.add_child(body)
	var glow := MeshInstance3D.new()
	glow.name = "StandGlow"
	glow.mesh = VoxelMat.get_box(Vector3(TANK_HALF_W * 1.7, 0.02, TANK_HALF_D * 1.7))
	var glow_mat := StandardMaterial3D.new()
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = Color(haze_tint.r, haze_tint.g, haze_tint.b, 0.16)
	glow.material_override = glow_mat
	glow.position = Vector3(0.0, top_y + 0.02, 0.0)
	stand_root.add_child(glow)
	var shade := MeshInstance3D.new()
	shade.name = "StandShadow"
	shade.mesh = VoxelMat.get_box(Vector3(TANK_HALF_W * 1.9, 0.015, TANK_HALF_D * 1.9))
	var shade_mat := StandardMaterial3D.new()
	shade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade_mat.albedo_color = Color(0.02, 0.02, 0.03, 0.28)
	shade.material_override = shade_mat
	shade.position = Vector3(0.0, top_y + 0.008, 0.0)
	stand_root.add_child(shade)
	var floor_shade := MeshInstance3D.new()
	floor_shade.name = "FloorShadow"
	floor_shade.mesh = VoxelMat.get_box(Vector3(body_hw * 2.3, 0.012, body_hd * 2.3))
	var floor_mat := shade_mat.duplicate() as StandardMaterial3D
	floor_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.18)
	floor_shade.material_override = floor_mat
	floor_shade.position = Vector3(0.0, floor_y + 0.01, 0.04)
	stand_root.add_child(floor_shade)
	var cable := MeshInstance3D.new()
	cable.name = "EquipmentCable"
	cable.mesh = VoxelMat.get_box(Vector3(0.035, stand_h * 0.72, 0.035))
	cable.material_override = VoxelMat.make(Color8(22, 22, 24))
	cable.position = Vector3(body_hw * 0.72, floor_y + stand_h * 0.42, -body_hd * 0.92)
	stand_root.add_child(cable)

	# VISUAL_TRUTH_500 #359 — recessed toe-kick (body proud, kick set back).
	var kick_recess: float = 0.22
	var kick := MeshInstance3D.new()
	kick.name = "StandToeKick"
	kick.mesh = VoxelMat.get_box(Vector3(
		maxf(0.5, body_hw - 0.42) * 2.0, kick_h, maxf(0.4, body_hd - 0.48) * 2.0))
	kick.material_override = dark_mat
	kick.position = Vector3(0.0, floor_y + kick_h * 0.5, -kick_recess)
	stand_root.add_child(kick)
	var kick_shadow := MeshInstance3D.new()
	kick_shadow.name = "StandKickShadow"
	kick_shadow.mesh = VoxelMat.get_box(Vector3(body_hw * 2.02, 0.05, 0.08))
	kick_shadow.material_override = VoxelMat.make(Color8(14, 12, 11))
	kick_shadow.position = Vector3(0.0, floor_y + kick_h + 0.02, body_hd - 0.06)
	stand_root.add_child(kick_shadow)

	# Recessed doors, seam lines, and bar pulls — box → furniture (#359).
	var seam_mat: ShaderMaterial = VoxelMat.make(Color8(24, 22, 20))
	var pull_mat: ShaderMaterial = VoxelMat.make(Color8(42, 44, 46))
	var door_z: float = body_hd - 0.05
	var door_h: float = body_h * 0.78
	var door_w: float = body_hw * 0.92
	var door_thickness: float = 0.05
	var center_seam := MeshInstance3D.new()
	center_seam.name = "StandDoorCenterSeam"
	center_seam.mesh = VoxelMat.get_box(Vector3(0.035, door_h * 0.94, door_thickness + 0.02))
	center_seam.material_override = seam_mat
	center_seam.position = Vector3(0.0, body_y, door_z + 0.01)
	stand_root.add_child(center_seam)
	var door_ajar: bool = _environment_wants_door_ajar(env_name)
	if door_ajar:
		_build_stand_cabinet_interior(stand_root, body_y, body_h, body_hw, body_hd, door_z)
	for side in [-1.0, 1.0]:
		var ajar: bool = door_ajar and side > 0.0
		var door_px: float = side * door_w * 0.255
		var door_pz: float = door_z
		var door_rot: float = 0.0
		if ajar:
			door_px += door_w * 0.20
			door_pz += 0.16
			door_rot = -0.38
		var door := MeshInstance3D.new()
		door.name = "StandDoorAjar" if ajar else "StandDoor"
		door.mesh = VoxelMat.get_box(Vector3(door_w * 0.47, door_h, door_thickness))
		door.material_override = door_mat
		door.position = Vector3(door_px, body_y, door_pz)
		door.rotation.y = door_rot
		stand_root.add_child(door)
		var door_top := MeshInstance3D.new()
		door_top.name = "StandDoorTopSeam"
		door_top.mesh = VoxelMat.get_box(Vector3(door_w * 0.44, 0.03, door_thickness + 0.015))
		door_top.material_override = seam_mat
		door_top.position = Vector3(door_px, body_y + door_h * 0.47, door_pz + 0.012)
		door_top.rotation.y = door_rot
		stand_root.add_child(door_top)
		var door_bottom := MeshInstance3D.new()
		door_bottom.name = "StandDoorBottomSeam"
		door_bottom.mesh = VoxelMat.get_box(Vector3(door_w * 0.44, 0.03, door_thickness + 0.015))
		door_bottom.material_override = seam_mat
		door_bottom.position = Vector3(door_px, body_y - door_h * 0.47, door_pz + 0.012)
		door_bottom.rotation.y = door_rot
		stand_root.add_child(door_bottom)
		var outer_x: float = side * door_w * 0.48
		if ajar:
			outer_x += door_w * 0.20
		var door_outer := MeshInstance3D.new()
		door_outer.name = "StandDoorOuterSeam"
		door_outer.mesh = VoxelMat.get_box(Vector3(0.03, door_h * 0.90, door_thickness + 0.015))
		door_outer.material_override = seam_mat
		door_outer.position = Vector3(outer_x, body_y, door_pz + 0.012)
		door_outer.rotation.y = door_rot
		stand_root.add_child(door_outer)
		var pull := MeshInstance3D.new()
		pull.name = "StandDoorPull"
		pull.mesh = VoxelMat.get_box(Vector3(0.12, 0.035, 0.07))
		pull.material_override = pull_mat
		pull.position = Vector3(outer_x - side * 0.14, body_y + door_h * 0.05, door_pz + door_thickness * 0.55)
		pull.rotation.y = door_rot
		stand_root.add_child(pull)
		var pull_stem := MeshInstance3D.new()
		pull_stem.name = "StandDoorPullStem"
		pull_stem.mesh = VoxelMat.get_box(Vector3(0.04, 0.04, 0.05))
		pull_stem.material_override = pull_mat
		pull_stem.position = Vector3(outer_x - side * 0.08, body_y + door_h * 0.05, door_pz + door_thickness * 0.45)
		pull_stem.rotation.y = door_rot
		stand_root.add_child(pull_stem)

	# Floor. Without it the stand ends in nothing and the grounding is lost.
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "RoomFloor"
	floor_mi.mesh = VoxelMat.get_box(Vector3(
		desk_half_w * 4.0, 0.4, desk_half_d * 5.0))
	# Notably darker than the cabinet, or the stand dissolves into the floor.
	# Cooler and darker than the cabinet: a warm cabinet against a cool floor
	# separates by hue as well as value, which survives the palette squeeze
	# better than value alone.
	# Darkest, and cooled toward blue: separating by HUE as well as value
	# survives the palette squeeze better than value alone, and a cool floor
	# under warm furniture is what a lamplit room actually looks like.
	floor_mi.material_override = VoxelMat.make_room(
		desk_color.darkened(ROOM_VALUE_FLOOR).lerp(Color(0.09, 0.10, 0.14), 0.66),
		0.35, haze_tint)
	floor_mi.position = Vector3(0.0, floor_y - 0.2, desk_half_d * 0.9)
	stand_root.add_child(floor_mi)

	# VISUAL_TRUTH_500 #363–365 — keeper hardware on / beside the cabinet.
	if _scenario_show_co2_hardware_prop():
		_build_co2_cylinder_prop(stand_root)
	if _scenario_planted_tech_level() >= 1:
		_build_dosing_row_prop(stand_root)
	if _scenario_show_test_kit_prop():
		_build_test_kit_prop(stand_root)


func _stand_metrics(stand_root: Node3D) -> Dictionary:
	return {
		"body_hw": float(stand_root.get_meta("body_hw", 1.0)),
		"body_hd": float(stand_root.get_meta("body_hd", 0.8)),
		"top_y": float(stand_root.get_meta("top_y", -1.8)),
		"floor_y": float(stand_root.get_meta("floor_y", -4.0)),
	}


func _scenario_planted_tech_level() -> int:
	if _cfg_node == null:
		return 1
	var level: int = 0
	var scen: Dictionary = _cfg_node.current_tank_preset()
	var palette: Dictionary = scen.get("plant_palette", {})
	if not palette.is_empty():
		var density: float = 0.0
		for key in palette.keys():
			density += float(palette[key])
		if density >= 2.5:
			level = 1
		if density >= 5.0:
			level = 2
	var layout: Dictionary = _current_plant_layout()
	var mode: String = String(layout.get("mode", ""))
	if mode in ["dutch_rows", "ridge_strip", "nano_planted"]:
		level = maxi(level, 2)
	elif mode != "scatter" and mode != "":
		level = maxi(level, 1)
	var co2: float = clampf(float(_cfg_node.get("co2_level")), 0.0, 1.0)
	if co2 >= 0.05:
		level = maxi(level, 2)
	if co2 >= 0.45:
		level = 3
	var lighting: String = String(_cfg_node.get("lighting_preset"))
	if lighting == "planted" and level >= 1:
		level = maxi(level, 2)
	return clampi(level, 0, 3)


func _scenario_show_co2_hardware_prop() -> bool:
	if _cfg_node == null:
		return false
	var co2: float = float(_cfg_node.get("co2_level"))
	if co2 < 0.05:
		return false
	var tech: int = _scenario_planted_tech_level()
	return tech >= 2 or co2 >= 0.28


func _scenario_show_test_kit_prop() -> bool:
	if _cfg_node == null:
		return true
	if _scenario_planted_tech_level() >= 1:
		return true
	var lighting: String = String(_cfg_node.get("lighting_preset"))
	return lighting == "planted"


func _environment_wants_stand_rug(preset_name: String) -> bool:
	if preset_name == "" or preset_name == "void":
		return false
	# Shop, studio, and display presets skip the home-floor rug.
	return preset_name not in [
		"studio", "shop_shelf", "dark_cabinet", "counter_mirror", "night_window",
	]


func _build_co2_cylinder_prop(stand_root: Node3D) -> void:
	# VISUAL_TRUTH_500 #363 — pressurized CO2 cylinder + brass regulator beside stand.
	var m: Dictionary = _stand_metrics(stand_root)
	var body_hw: float = m["body_hw"]
	var body_hd: float = m["body_hd"]
	var floor_y: float = m["floor_y"]
	var cyl_h: float = 2.05
	var cyl_r: float = 0.22
	var x: float = body_hw + cyl_r + 0.38
	var z: float = body_hd * 0.52
	var steel := VoxelMat.make(Color8(148, 152, 158))
	var brass := VoxelMat.make(Color8(168, 132, 72))
	var bottle := MeshInstance3D.new()
	bottle.name = "Co2CylinderProp"
	bottle.mesh = VoxelMat.get_box(Vector3(cyl_r * 2.0, cyl_h, cyl_r * 2.0))
	bottle.material_override = steel
	bottle.position = Vector3(x, floor_y + cyl_h * 0.5 + 0.04, z)
	stand_root.add_child(bottle)
	var band := MeshInstance3D.new()
	band.name = "Co2CylinderBand"
	band.mesh = VoxelMat.get_box(Vector3(cyl_r * 2.12, 0.06, cyl_r * 2.12))
	band.material_override = VoxelMat.make(Color8(42, 44, 48))
	band.position = bottle.position + Vector3(0.0, cyl_h * 0.34, 0.0)
	stand_root.add_child(band)
	var reg := MeshInstance3D.new()
	reg.name = "Co2RegulatorProp"
	reg.mesh = VoxelMat.get_box(Vector3(0.28, 0.18, 0.22))
	reg.material_override = brass
	reg.position = bottle.position + Vector3(0.0, cyl_h * 0.5 + 0.08, 0.02)
	stand_root.add_child(reg)
	var knob := MeshInstance3D.new()
	knob.name = "Co2RegulatorKnob"
	knob.mesh = VoxelMat.get_box(Vector3(0.1, 0.1, 0.08))
	knob.material_override = brass
	knob.position = reg.position + Vector3(0.14, 0.0, 0.0)
	stand_root.add_child(knob)
	var line := MeshInstance3D.new()
	line.name = "Co2FeedLine"
	line.mesh = VoxelMat.get_box(Vector3(0.03, 0.03, 0.42))
	line.material_override = VoxelMat.make(Color8(28, 30, 34))
	line.position = reg.position + Vector3(-0.08, -0.04, -0.28)
	stand_root.add_child(line)


func _build_dosing_row_prop(stand_root: Node3D) -> void:
	# VISUAL_TRUTH_500 #364 — fert/dosing bottles along the stand top edge.
	var m: Dictionary = _stand_metrics(stand_root)
	var body_hw: float = m["body_hw"]
	var body_hd: float = m["body_hd"]
	var top_y: float = m["top_y"]
	var tech: int = _scenario_planted_tech_level()
	var bottle_count: int = clampi(2 + (1 if tech >= 3 else 0), 2, 3)
	var row_z: float = body_hd * 0.68
	var span: float = minf(body_hw * 1.1, TANK_HALF_W * 0.95)
	var bottle_h: float = 0.34
	var bottle_r: float = 0.07
	var tints: Array = [
		Color8(72, 118, 82),
		Color8(108, 78, 138),
		Color8(148, 118, 58),
	]
	for i in bottle_count:
		var t: float = float(i) / maxf(1.0, float(bottle_count - 1))
		var px: float = lerpf(-span * 0.5, span * 0.5, t)
		var glass := MeshInstance3D.new()
		glass.name = "DosingBottleProp"
		glass.mesh = VoxelMat.get_box(Vector3(bottle_r * 2.0, bottle_h, bottle_r * 2.0))
		glass.material_override = VoxelMat.make(tints[i % tints.size()])
		glass.position = Vector3(px, top_y + bottle_h * 0.5 + 0.02, row_z)
		stand_root.add_child(glass)
		var cap := MeshInstance3D.new()
		cap.name = "DosingBottleCap"
		cap.mesh = VoxelMat.get_box(Vector3(bottle_r * 1.35, 0.05, bottle_r * 1.35))
		cap.material_override = VoxelMat.make(Color8(34, 36, 40))
		cap.position = glass.position + Vector3(0.0, bottle_h * 0.5 + 0.02, 0.0)
		stand_root.add_child(cap)


func _build_test_kit_prop(stand_root: Node3D) -> void:
	# VISUAL_TRUTH_500 #365 — drop checker kit box + tinted vials beside the stand.
	var m: Dictionary = _stand_metrics(stand_root)
	var body_hw: float = m["body_hw"]
	var body_hd: float = m["body_hd"]
	var floor_y: float = m["floor_y"]
	var x: float = -(body_hw + 0.42)
	var z: float = body_hd * 0.48
	var box := MeshInstance3D.new()
	box.name = "TestKitBoxProp"
	box.mesh = VoxelMat.get_box(Vector3(0.42, 0.16, 0.28))
	box.material_override = VoxelMat.make(Color8(212, 202, 178))
	box.position = Vector3(x, floor_y + 0.12, z)
	stand_root.add_child(box)
	var label := MeshInstance3D.new()
	label.name = "TestKitLabelStripe"
	label.mesh = VoxelMat.get_box(Vector3(0.38, 0.04, 0.02))
	label.material_override = VoxelMat.make(Color8(58, 92, 132))
	label.position = box.position + Vector3(0.0, 0.04, 0.15)
	stand_root.add_child(label)
	for i in 2:
		var vial := MeshInstance3D.new()
		vial.name = "TestKitVialProp"
		vial.mesh = VoxelMat.get_box(Vector3(0.05, 0.22, 0.05))
		var tint: Color = Color8(186, 138, 48) if i == 0 else Color8(58, 98, 168)
		vial.material_override = VoxelMat.make(tint)
		vial.position = box.position + Vector3(-0.12 + float(i) * 0.24, 0.2, 0.22)
		stand_root.add_child(vial)


func _preset_room_flag(preset: Dictionary, key: String, default_on: bool) -> bool:
	if preset.has(key):
		return bool(preset[key])
	return default_on


func _environment_wants_door_ajar(preset_name: String) -> bool:
	if preset_name == "" or preset_name == "void":
		return false
	return preset_name not in ["studio", "shop_shelf", "counter_mirror"]


func _environment_wants_keeper_clutter(preset_name: String, preset: Dictionary) -> bool:
	var default_on: bool = preset_name in [
		"bedroom_desk", "sunny_window", "blackwater_den", "forest_window",
		"green_corner", "night_window",
	]
	return _preset_room_flag(preset, "include_keeper_clutter", default_on)


func _environment_wants_wall_socket(preset_name: String, preset: Dictionary) -> bool:
	if preset_name == "" or preset_name == "void":
		return false
	var default_on: bool = preset_name not in ["studio", "shop_shelf"]
	return _preset_room_flag(preset, "include_wall_socket", default_on)


func _environment_wants_fish_print(preset_name: String, preset: Dictionary) -> bool:
	return _preset_room_flag(preset, "include_fish_print", preset_name == "bedroom_desk")


func _environment_wants_den_wall_shelf(preset_name: String, preset: Dictionary) -> bool:
	var default_on: bool = preset_name in ["blackwater_den", "forest_window", "green_corner"]
	return _preset_room_flag(preset, "include_den_wall_shelf", default_on)


func _environment_wants_desk_seat(preset_name: String, preset: Dictionary) -> bool:
	var default_on: bool = preset_name in ["bedroom_desk", "sunny_window", "forest_window"]
	return _preset_room_flag(preset, "include_desk_seat", default_on)


func _build_stand_cabinet_interior(stand_root: Node3D, body_y: float, body_h: float,
		body_hw: float, body_hd: float, door_z: float) -> void:
	# VISUAL_TRUTH_500 #361 — dark cabinet cavity with equipment silhouettes.
	var cavity := MeshInstance3D.new()
	cavity.name = "StandCabinetInterior"
	cavity.mesh = VoxelMat.get_box(Vector3(body_hw * 1.42, body_h * 0.86, body_hd * 1.2))
	cavity.material_override = VoxelMat.make(Color8(16, 15, 18))
	cavity.position = Vector3(0.0, body_y, door_z - body_hd * 0.42)
	stand_root.add_child(cavity)
	var canister := MeshInstance3D.new()
	canister.name = "StandCabinetCanisterSilhouette"
	canister.mesh = VoxelMat.get_box(Vector3(0.38, 0.52, 0.34))
	canister.material_override = VoxelMat.make(Color8(28, 32, 36))
	canister.position = Vector3(-body_hw * 0.22, body_y - body_h * 0.08, door_z - body_hd * 0.28)
	stand_root.add_child(canister)
	var canister_lid := MeshInstance3D.new()
	canister_lid.name = "StandCabinetCanisterLid"
	canister_lid.mesh = VoxelMat.get_box(Vector3(0.34, 0.06, 0.30))
	canister_lid.material_override = VoxelMat.make(Color8(42, 46, 50))
	canister_lid.position = canister.position + Vector3(0.0, 0.28, 0.0)
	stand_root.add_child(canister_lid)
	for i in 2:
		var bottle := MeshInstance3D.new()
		bottle.name = "StandCabinetBottleSilhouette"
		bottle.mesh = VoxelMat.get_box(Vector3(0.11, 0.26, 0.11))
		bottle.material_override = VoxelMat.make(Color8(36, 44, 52))
		bottle.position = Vector3(
			body_hw * 0.18 + float(i) * 0.18,
			body_y - body_h * 0.22,
			door_z - body_hd * 0.22)
		stand_root.add_child(bottle)


func _build_keeper_clutter_props(room_root: Node3D, stand_root: Node3D, desk_y: float,
		haze_tint: Color) -> void:
	# VISUAL_TRUTH_500 #362 — net, bucket, folded towel (home presets).
	var m: Dictionary = _stand_metrics(stand_root)
	var body_hw: float = m["body_hw"]
	var body_hd: float = m["body_hd"]
	var floor_y: float = m["floor_y"]
	var top_y: float = m["top_y"]
	var cloth_mat: ShaderMaterial = VoxelMat.make_room(Color8(176, 182, 188), 0.28, haze_tint)
	var net_mat: ShaderMaterial = VoxelMat.make_room(Color8(148, 158, 166), 0.26, haze_tint)
	var rim_y: float = desk_y + TANK_HEIGHT * 0.52
	var net := MeshInstance3D.new()
	net.name = "KeeperHangNet"
	net.mesh = VoxelMat.get_box(Vector3(0.05, 0.62, 0.28))
	net.material_override = net_mat
	net.position = Vector3(TANK_HALF_W + 0.42, rim_y - 0.18, TANK_HALF_D * 0.55)
	net.rotation.y = -0.12
	room_root.add_child(net)
	var net_hook := MeshInstance3D.new()
	net_hook.name = "KeeperHangNetHook"
	net_hook.mesh = VoxelMat.get_box(Vector3(0.08, 0.04, 0.08))
	net_hook.material_override = VoxelMat.make(Color8(54, 56, 60))
	net_hook.position = net.position + Vector3(-0.06, 0.32, -0.04)
	room_root.add_child(net_hook)
	var bucket := MeshInstance3D.new()
	bucket.name = "KeeperBucket"
	bucket.mesh = VoxelMat.get_box(Vector3(0.38, 0.34, 0.38))
	bucket.material_override = VoxelMat.make(Color8(112, 122, 132))
	bucket.position = Vector3(body_hw + 0.48, floor_y + 0.2, body_hd * 0.75)
	stand_root.add_child(bucket)
	var bucket_rim := MeshInstance3D.new()
	bucket_rim.name = "KeeperBucketRim"
	bucket_rim.mesh = VoxelMat.get_box(Vector3(0.42, 0.05, 0.42))
	bucket_rim.material_override = VoxelMat.make(Color8(88, 96, 104))
	bucket_rim.position = bucket.position + Vector3(0.0, 0.18, 0.0)
	stand_root.add_child(bucket_rim)
	var towel := MeshInstance3D.new()
	towel.name = "KeeperRimTowel"
	towel.mesh = VoxelMat.get_box(Vector3(0.42, 0.06, 0.28))
	towel.material_override = cloth_mat
	towel.position = Vector3(TANK_HALF_W * 0.82, top_y + 0.06, TANK_HALF_D + 0.18)
	towel.rotation.y = 0.22
	room_root.add_child(towel)
	var towel_fold := MeshInstance3D.new()
	towel_fold.name = "KeeperRimTowelFold"
	towel_fold.mesh = VoxelMat.get_box(Vector3(0.22, 0.05, 0.18))
	towel_fold.material_override = cloth_mat
	towel_fold.position = towel.position + Vector3(0.08, 0.04, -0.06)
	towel_fold.rotation.y = 0.35
	room_root.add_child(towel_fold)


func _build_room_wall_socket_prop(room_root: Node3D, wall_z: float, floor_top_y: float,
		desk_half_w: float, haze_tint: Color) -> void:
	# VISUAL_TRUTH_500 #366 — wall outlet strip + timer; cable runs converge here.
	var socket_x: float = desk_half_w - 1.35
	var socket_y: float = floor_top_y + 1.05
	var socket_z: float = wall_z + 0.22
	var strip_mat: ShaderMaterial = VoxelMat.make_room(Color8(32, 34, 38), 0.22, haze_tint)
	var strip := MeshInstance3D.new()
	strip.name = "RoomWallPowerStrip"
	strip.mesh = VoxelMat.get_box(Vector3(1.05, 0.14, 0.10))
	strip.material_override = strip_mat
	strip.position = Vector3(socket_x, socket_y, socket_z)
	room_root.add_child(strip)
	for i in 4:
		var outlet := MeshInstance3D.new()
		outlet.name = "RoomWallPowerOutlet"
		outlet.mesh = VoxelMat.get_box(Vector3(0.12, 0.08, 0.04))
		outlet.material_override = VoxelMat.make(Color8(48, 50, 54))
		outlet.position = strip.position + Vector3(-0.36 + float(i) * 0.24, 0.0, 0.06)
		room_root.add_child(outlet)
	var timer := MeshInstance3D.new()
	timer.name = "RoomWallOutletTimer"
	timer.mesh = VoxelMat.get_box(Vector3(0.22, 0.26, 0.12))
	timer.material_override = VoxelMat.make_room(Color8(58, 60, 64), 0.20, haze_tint)
	timer.position = Vector3(socket_x + 0.72, socket_y + 0.22, socket_z + 0.04)
	room_root.add_child(timer)
	var dial := MeshInstance3D.new()
	dial.name = "RoomWallOutletTimerDial"
	dial.mesh = VoxelMat.get_box(Vector3(0.14, 0.14, 0.03))
	dial.material_override = VoxelMat.make(Color8(198, 188, 152))
	dial.position = timer.position + Vector3(0.0, 0.02, 0.07)
	room_root.add_child(dial)
	var led := MeshInstance3D.new()
	led.name = "RoomWallPowerStripLed"
	led.mesh = VoxelMat.get_box(Vector3(0.045, 0.045, 0.045))
	led.material_override = VoxelMat.make_emissive(Color(1.0, 0.58, 0.12))
	led.position = strip.position + Vector3(0.44, 0.06, 0.07)
	led.visible = false
	room_root.add_child(led)
	_room_wall_strip_led = led
	var cable_mat: ShaderMaterial = VoxelMat.make(Color8(24, 26, 28))
	for drop in 3:
		var cord := MeshInstance3D.new()
		cord.name = "RoomWallSocketCableDrop"
		cord.mesh = VoxelMat.get_box(Vector3(0.035, 0.55 + float(drop) * 0.12, 0.035))
		cord.material_override = cable_mat
		cord.position = strip.position + Vector3(-0.22 + float(drop) * 0.22, 0.32, 0.02)
		room_root.add_child(cord)


func _build_room_fish_print_prop(room_root: Node3D, wall_z: float, desk_y: float,
		wall_color: Color, accent_color: Color, haze_tint: Color) -> void:
	# VISUAL_TRUTH_500 #371 — small framed fish print (bedroom nod).
	var frame_mat: ShaderMaterial = VoxelMat.make_room(wall_color.darkened(0.22), 0.48, haze_tint)
	var print_x: float = -TANK_HALF_W * 0.55
	var print_y: float = desk_y + 5.2
	var print_z: float = wall_z + 0.24
	var frame := MeshInstance3D.new()
	frame.name = "RoomFishPrintFrame"
	frame.mesh = VoxelMat.get_box(Vector3(1.05, 0.78, 0.06))
	frame.material_override = frame_mat
	frame.position = Vector3(print_x, print_y, print_z)
	room_root.add_child(frame)
	var matting := MeshInstance3D.new()
	matting.name = "RoomFishPrintMat"
	matting.mesh = VoxelMat.get_box(Vector3(0.82, 0.58, 0.04))
	matting.material_override = VoxelMat.make_room(wall_color.lightened(0.06), 0.46, haze_tint)
	matting.position = frame.position + Vector3(0.0, 0.0, 0.04)
	room_root.add_child(matting)
	var fish := MeshInstance3D.new()
	fish.name = "RoomFishPrintSilhouette"
	fish.mesh = VoxelMat.get_box(Vector3(0.52, 0.22, 0.03))
	fish.material_override = VoxelMat.make_room(accent_color.darkened(0.12), 0.40, haze_tint)
	fish.position = matting.position + Vector3(0.0, 0.02, 0.03)
	room_root.add_child(fish)
	var tail := MeshInstance3D.new()
	tail.name = "RoomFishPrintTail"
	tail.mesh = VoxelMat.get_box(Vector3(0.16, 0.14, 0.03))
	tail.material_override = fish.material_override
	tail.position = fish.position + Vector3(-0.32, 0.0, 0.0)
	room_root.add_child(tail)


func _build_den_wall_shelf_prop(room_root: Node3D, wall_z: float, desk_y: float,
		desk_half_w: float, haze_tint: Color) -> void:
	# VISUAL_TRUTH_500 #372 — spare jars + food tins above the tank.
	var shelf_y: float = desk_y + TANK_HEIGHT + 1.15
	var shelf_z: float = wall_z + 0.26
	var shelf_mat: ShaderMaterial = VoxelMat.make_room(Color8(92, 78, 62), 0.42, haze_tint)
	var board := MeshInstance3D.new()
	board.name = "DenWallShelf"
	board.mesh = VoxelMat.get_box(Vector3(desk_half_w * 0.72, 0.10, 0.32))
	board.material_override = shelf_mat
	board.position = Vector3(-desk_half_w * 0.18, shelf_y, shelf_z)
	room_root.add_child(board)
	var bracket_l := MeshInstance3D.new()
	bracket_l.name = "DenWallShelfBracket"
	bracket_l.mesh = VoxelMat.get_box(Vector3(0.08, 0.28, 0.08))
	bracket_l.material_override = VoxelMat.make(Color8(68, 62, 54))
	bracket_l.position = board.position + Vector3(-desk_half_w * 0.32, -0.16, 0.0)
	room_root.add_child(bracket_l)
	var bracket_r := bracket_l.duplicate() as MeshInstance3D
	bracket_r.position = board.position + Vector3(desk_half_w * 0.22, -0.16, 0.0)
	room_root.add_child(bracket_r)
	var jar_tints: Array = [Color8(148, 162, 138), Color8(168, 148, 118), Color8(132, 152, 168)]
	for i in 3:
		var jar := MeshInstance3D.new()
		jar.name = "DenWallShelfJar"
		jar.mesh = VoxelMat.get_box(Vector3(0.18, 0.24, 0.18))
		jar.material_override = VoxelMat.make_room(jar_tints[i % jar_tints.size()], 0.38, haze_tint)
		jar.position = board.position + Vector3(-0.42 + float(i) * 0.38, 0.18, 0.02)
		room_root.add_child(jar)
		var lid := MeshInstance3D.new()
		lid.name = "DenWallShelfJarLid"
		lid.mesh = VoxelMat.get_box(Vector3(0.2, 0.05, 0.2))
		lid.material_override = VoxelMat.make(Color8(72, 74, 78))
		lid.position = jar.position + Vector3(0.0, 0.14, 0.0)
		room_root.add_child(lid)
	var tin := MeshInstance3D.new()
	tin.name = "DenWallShelfFoodTin"
	tin.mesh = VoxelMat.get_box(Vector3(0.24, 0.16, 0.24))
	tin.material_override = VoxelMat.make_room(Color8(88, 118, 84), 0.36, haze_tint)
	tin.position = board.position + Vector3(0.52, 0.14, 0.04)
	room_root.add_child(tin)


func _build_desk_seat_prop(room_root: Node3D, stand_root: Node3D, _desk_y: float,
		desk_half_w: float, desk_half_d: float, haze_tint: Color) -> void:
	# VISUAL_TRUTH_500 #378 — stool silhouette beside the desk.
	var m: Dictionary = _stand_metrics(stand_root)
	var floor_y: float = m["floor_y"]
	var seat_mat: ShaderMaterial = VoxelMat.make_room(Color8(108, 102, 96), 0.34, haze_tint)
	var leg_mat: ShaderMaterial = VoxelMat.make_room(Color8(62, 60, 58), 0.30, haze_tint)
	var seat_x: float = desk_half_w - 1.1
	var seat_z: float = desk_half_d - 0.35
	var seat := MeshInstance3D.new()
	seat.name = "DeskKeeperStool"
	seat.mesh = VoxelMat.get_box(Vector3(0.62, 0.08, 0.62))
	seat.material_override = seat_mat
	seat.position = Vector3(seat_x, floor_y + 1.45, seat_z)
	room_root.add_child(seat)
	for lx in [-1.0, 1.0]:
		for lz in [-1.0, 1.0]:
			var leg := MeshInstance3D.new()
			leg.name = "DeskKeeperStoolLeg"
			leg.mesh = VoxelMat.get_box(Vector3(0.07, 1.38, 0.07))
			leg.material_override = leg_mat
			leg.position = seat.position + Vector3(lx * 0.24, -0.72, lz * 0.24)
			room_root.add_child(leg)


func _build_under_stand_rug(room_root: Node3D, desk_color: Color,
		haze_tint: Color) -> void:
	# VISUAL_TRUTH_500 #369 — muted palette rug under the stand footprint.
	if _cfg_node == null:
		return
	var preset_name: String = String(_cfg_node.environment_preset)
	if not _environment_wants_stand_rug(preset_name):
		return
	var stand_root: Node3D = room_root.get_node_or_null("TankStand") as Node3D
	if stand_root == null:
		return
	var m: Dictionary = _stand_metrics(stand_root)
	var body_hw: float = m["body_hw"]
	var body_hd: float = m["body_hd"]
	var floor_y: float = m["floor_y"]
	var rug_tone: Color = desk_color.darkened(0.22).lerp(Color(0.28, 0.26, 0.32), 0.35)
	var rug_mat: ShaderMaterial = VoxelMat.make_room(rug_tone, 0.32, haze_tint)
	var rug := MeshInstance3D.new()
	rug.name = "UnderStandRug"
	rug.mesh = VoxelMat.get_box(Vector3(body_hw * 2.05, 0.018, body_hd * 2.05))
	rug.material_override = rug_mat
	rug.position = Vector3(0.0, floor_y + 0.028, 0.02)
	room_root.add_child(rug)


func _build_room_floor_caustic(parent: Node3D, desk_y: float,
		_desk_half_w: float, desk_half_d: float) -> void:
	# Simple caustic pool on the desk in front of the tank (#78).
	var shader := load("res://shaders/caustics.gdshader") as Shader
	if shader == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("caustic_intensity", 0.0)
	mat.set_shader_parameter("aquatic_detail", maxi(_aquatic_shader_detail, 0))
	mat.set_shader_parameter("caustic_scale", 0.85)
	mat.set_shader_parameter("light_color", Color(1.0, 0.94, 0.82))
	_room_floor_caustic_mat = mat
	var patch := MeshInstance3D.new()
	patch.name = "TankFloorCaustics"
	var pw: float = clampf(TANK_HALF_W * 1.6, 4.0, 14.0)
	var pd: float = clampf(TANK_HALF_D * 0.85, 2.0, 6.0)
	patch.mesh = VoxelMat.get_box(Vector3(pw, 0.02, pd))
	patch.material_override = mat
	patch.position = Vector3(0.0, desk_y + 0.04, desk_half_d * 0.42)
	patch.visible = false
	parent.add_child(patch)
	_room_floor_caustic = patch


func _build_room_window(parent: Node3D, wall_z: float, _wall_mat: Material,
		frame_mat: Material, preset: Dictionary) -> void:
	var desk_y: float = -0.6
	_room_window_state = WorldRoomBuilder.build_window(
		parent, wall_z, desk_y, preset, frame_mat)
	_room_sky_mat = _room_window_state.get("sky_mat", null)
	_room_stars.clear()
	for s in _room_window_state.get("stars", []):
		if s is MeshInstance3D:
			_room_stars.append(s)
	var sky_y: float = float(_room_window_state.get("sky_y", desk_y + 4.5))
	_apply_room_window_parallax(parent, wall_z, sky_y)
	_build_room_window_curtain(parent, wall_z, sky_y, preset, frame_mat)


const _ROOM_WINDOW_SKY_W: float = 7.0
const _ROOM_WINDOW_SKY_H: float = 5.0
const _ROOM_SHAFT_DUST_AMOUNT: int = 10


func _apply_room_window_parallax(parent: Node3D, wall_z: float, sky_y: float) -> void:
	# VISUAL_TRUTH_500 #368 — frame forward, outside plane deeper (two depths).
	var sky_z: float = wall_z - 0.38
	var frame_z: float = wall_z + 0.14
	var stack: Array[Node] = [parent]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
			if not child is MeshInstance3D:
				continue
			var mi := child as MeshInstance3D
			var label: String = String(mi.name)
			if label in ["WindowSky", "WindowSkyTop"] or label.begins_with("Parallax"):
				mi.position.z = sky_z if label != "WindowSkyTop" else sky_z + 0.05
				continue
			if label in ["WindowFog", "WindowMoon", "WindowRain", "WindowSnow", "RainBead"]:
				mi.position.z = sky_z + 0.12
				continue
			if mi.position.y > sky_y - _ROOM_WINDOW_SKY_H * 0.55 \
					and mi.position.y < sky_y + _ROOM_WINDOW_SKY_H * 0.62 \
					and absf(mi.position.x) < _ROOM_WINDOW_SKY_W * 0.65 \
					and absf(mi.position.z - wall_z) < 0.12:
				mi.position.z = frame_z


func _build_room_window_curtain(parent: Node3D, wall_z: float, sky_y: float,
		preset: Dictionary, frame_mat: Material) -> void:
	# VISUAL_TRUTH_500 #379 — slow breathing curtain edge at the window.
	var wall_rgb: Array = preset.get("wall_color", [200, 190, 175])
	var light_rgb: Array = preset.get("light_color", [255, 235, 200])
	var wall_col := Color8(wall_rgb[0], wall_rgb[1], wall_rgb[2])
	var light_col := Color8(light_rgb[0], light_rgb[1], light_rgb[2])
	var cloth := VoxelMat.make_room(
		wall_col.darkened(0.18), 0.42, WorldRoomBuilder.haze_target(light_col, wall_col))
	var sway := Node3D.new()
	sway.name = "WindowCurtainSway"
	sway.position = Vector3(-_ROOM_WINDOW_SKY_W * 0.42, sky_y, wall_z + 0.16)
	parent.add_child(sway)
	_room_curtain_sway = sway
	var panel := MeshInstance3D.new()
	panel.name = "WindowCurtainPanel"
	panel.mesh = VoxelMat.get_box(Vector3(0.42, _ROOM_WINDOW_SKY_H * 0.92, 0.06))
	panel.material_override = cloth
	panel.position = Vector3(0.0, 0.0, 0.0)
	sway.add_child(panel)
	var hem := MeshInstance3D.new()
	hem.name = "WindowCurtainHem"
	hem.mesh = VoxelMat.get_box(Vector3(0.46, 0.08, 0.08))
	hem.material_override = cloth
	hem.position = Vector3(0.02, -_ROOM_WINDOW_SKY_H * 0.44, 0.02)
	sway.add_child(hem)
	var rod := MeshInstance3D.new()
	rod.name = "WindowCurtainRod"
	rod.mesh = VoxelMat.get_box(Vector3(0.08, 0.08, _ROOM_WINDOW_SKY_W * 0.55))
	rod.material_override = frame_mat
	rod.position = Vector3(_ROOM_WINDOW_SKY_W * 0.14, _ROOM_WINDOW_SKY_H * 0.48, 0.02)
	sway.add_child(rod)


func _build_fixture_power_cable_drop(room_root: Node3D, stand_root: Node3D) -> void:
	# VISUAL_TRUTH_500 #120 — sagging power cord behind the tank to the stand.
	if _light_fixture_root == null or not is_instance_valid(_light_fixture_root):
		return
	if _cfg_node != null and String(_cfg_node.light_fixture) == "gooseneck":
		return
	var m: Dictionary = _stand_metrics(stand_root)
	var body_hw: float = m["body_hw"]
	var body_hd: float = m["body_hd"]
	var top_y: float = m["top_y"]
	var plug := Vector3(body_hw * 0.68, top_y - 0.22, -body_hd * 0.92)
	var head: Vector3 = _light_fixture_root.global_position
	var start := Vector3(head.x, head.y - 0.18, -TANK_HALF_D - 0.05)
	if _cfg_node != null and String(_cfg_node.light_fixture) == "bar":
		start.x += TANK_HALF_W * 0.38
	var waypoints: Array[Vector3] = [
		start,
		Vector3(start.x, TANK_HEIGHT + 0.05, -TANK_HALF_D - 0.06),
		Vector3(lerpf(start.x, plug.x, 0.45), plug.y + 0.62, -TANK_HALF_D - 0.16),
		plug,
	]
	var path: Array[Vector3] = _chain_sag_path(waypoints, 1.18)
	var cable_root := Node3D.new()
	cable_root.name = "FixturePowerCable"
	room_root.add_child(cable_root)
	var cable_mat: ShaderMaterial = VoxelMat.make(Color8(22, 22, 24))
	for p in path:
		var seg := MeshInstance3D.new()
		seg.name = "FixturePowerCableSeg"
		seg.mesh = VoxelMat.get_box(Vector3(0.036, 0.036, 0.036))
		seg.material_override = cable_mat
		seg.position = p
		cable_root.add_child(seg)


func _build_room_mug(parent: Node3D, base_pos: Vector3, ceramic_color: Color) -> void:
	var mug_mat := VoxelMat.make(ceramic_color)
	
	# Mug Body
	var body := MeshInstance3D.new()
	body.mesh = VoxelMat.get_box(Vector3(0.35, 0.4, 0.35))
	body.material_override = mug_mat
	body.position = base_pos + Vector3(0.0, 0.2, 0.0)
	parent.add_child(body)
	
	# Mug Handle
	var handle := MeshInstance3D.new()
	handle.mesh = VoxelMat.get_box(Vector3(0.1, 0.22, 0.08))
	handle.material_override = mug_mat
	handle.position = base_pos + Vector3(0.2, 0.2, 0.0)
	parent.add_child(handle)
	
	# Coffee Liquid
	var liquid := MeshInstance3D.new()
	liquid.mesh = VoxelMat.get_box(Vector3(0.28, 0.02, 0.28))
	liquid.material_override = VoxelMat.make(Color8(65, 40, 25)) # coffee brown
	liquid.position = base_pos + Vector3(0.0, 0.38, 0.0)
	parent.add_child(liquid)
	
	# Steam Particles: GPUParticles3D
	var steam := GPUParticles3D.new()
	steam.amount = 5
	steam.lifetime = 1.8
	steam.preprocess = 0.9
	steam.local_coords = false
	steam.position = base_pos + Vector3(0.0, 0.4, 0.0)
	
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.08, 1.0, 0.0).normalized()
	pm.initial_velocity_min = 0.18
	pm.initial_velocity_max = 0.3
	pm.gravity = Vector3(0, 0.08, 0)
	pm.spread = 10.0
	pm.scale_min = 0.8
	pm.scale_max = 1.3
	steam.process_material = pm
	
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 0.05)
	bm.material = VoxelMat.make(Color8(230, 230, 230))
	steam.draw_pass_1 = bm
	parent.add_child(steam)
	_room_mug_steam = steam


func _push_biolum_motes() -> void:
	if _visuals == null or not _visuals.has_method("set_biolum_mote_lights"):
		return
	var pts: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	var n: int = 0
	if sim != null:
		for f in sim.fish:
			if n >= 4:
				break
			if f == null or not is_instance_valid(f):
				continue
			var glow: float = float(f.get("_biolum_live"))
			if glow < 0.08:
				continue
			var at: Vector3 = (f as Node3D).global_position
			pts[n] = Vector4(at.x, at.y, at.z, clampf(glow, 0.0, 1.5))
			n += 1
	_visuals.call("set_biolum_mote_lights", pts)


func _build_room_clock(parent: Node3D, base_pos: Vector3, clock_color: Color) -> void:
	var body_mat := VoxelMat.make(clock_color)
	var metal_mat := VoxelMat.make(Color8(165, 165, 170))
	var face_mat := VoxelMat.make_emissive(Color(1.05, 1.02, 0.92))
	var hand_mat := VoxelMat.make(Color8(30, 30, 32))
	
	# Stand Support
	var stand := MeshInstance3D.new()
	stand.mesh = VoxelMat.get_box(Vector3(0.3, 0.05, 0.2))
	stand.material_override = metal_mat
	stand.position = base_pos + Vector3(0, 0.025, 0)
	parent.add_child(stand)
	
	# Clock Body
	var body := MeshInstance3D.new()
	body.mesh = VoxelMat.get_box(Vector3(0.46, 0.46, 0.16))
	body.material_override = body_mat
	body.position = base_pos + Vector3(0, 0.28, 0)
	parent.add_child(body)
	
	# Twin Bells
	var bell_l := MeshInstance3D.new()
	bell_l.mesh = VoxelMat.get_box(Vector3(0.12, 0.12, 0.12))
	bell_l.material_override = metal_mat
	bell_l.position = base_pos + Vector3(-0.16, 0.54, 0)
	parent.add_child(bell_l)
	
	var bell_r := MeshInstance3D.new()
	bell_r.mesh = VoxelMat.get_box(Vector3(0.12, 0.12, 0.12))
	bell_r.material_override = metal_mat
	bell_r.position = base_pos + Vector3(0.16, 0.54, 0)
	parent.add_child(bell_r)
	
	# Face Plate
	var face := MeshInstance3D.new()
	face.mesh = VoxelMat.get_box(Vector3(0.38, 0.38, 0.02))
	face.material_override = face_mat
	face.position = base_pos + Vector3(0, 0.28, 0.09)
	parent.add_child(face)
	
	# Hour Hand Pivot
	_room_clock_hour_pivot = Node3D.new()
	_room_clock_hour_pivot.position = base_pos + Vector3(0, 0.28, 0.102)
	parent.add_child(_room_clock_hour_pivot)
	
	var hr_mesh := MeshInstance3D.new()
	hr_mesh.mesh = VoxelMat.get_box(Vector3(0.04, 0.12, 0.015))
	hr_mesh.material_override = hand_mat
	hr_mesh.position = Vector3(0, 0.06, 0)
	_room_clock_hour_pivot.add_child(hr_mesh)
	
	# Minute Hand Pivot
	_room_clock_min_pivot = Node3D.new()
	_room_clock_min_pivot.position = base_pos + Vector3(0, 0.28, 0.104)
	parent.add_child(_room_clock_min_pivot)
	
	var min_mesh := MeshInstance3D.new()
	min_mesh.mesh = VoxelMat.get_box(Vector3(0.03, 0.17, 0.015))
	min_mesh.material_override = hand_mat
	min_mesh.position = Vector3(0, 0.085, 0)
	_room_clock_min_pivot.add_child(min_mesh)


func _build_room_record_player(parent: Node3D, base_pos: Vector3) -> void:
	var wood_mat := VoxelMat.make(Color8(95, 60, 45))
	var platter_mat := VoxelMat.make(Color8(160, 160, 165))
	var vinyl_mat := VoxelMat.make(Color8(28, 28, 30))
	var label_mat := VoxelMat.make(Color8(210, 175, 55))
	var arm_mat := VoxelMat.make(Color8(120, 120, 125))
	
	# Base cabinet
	var base := MeshInstance3D.new()
	base.mesh = VoxelMat.get_box(Vector3(0.75, 0.18, 0.75))
	base.material_override = wood_mat
	base.position = base_pos + Vector3(0.0, 0.09, 0.0)
	parent.add_child(base)
	
	# Platter
	var platter := MeshInstance3D.new()
	platter.mesh = VoxelMat.get_box(Vector3(0.60, 0.03, 0.60))
	platter.material_override = platter_mat
	platter.position = base_pos + Vector3(0.0, 0.195, 0.0)
	parent.add_child(platter)
	
	# Vinyl Record
	_room_record_disc = MeshInstance3D.new()
	_room_record_disc.mesh = VoxelMat.get_box(Vector3(0.55, 0.02, 0.55))
	_room_record_disc.material_override = vinyl_mat
	_room_record_disc.position = base_pos + Vector3(0.0, 0.22, 0.0)
	parent.add_child(_room_record_disc)
	
	# Spindle/Center Label
	var label := MeshInstance3D.new()
	label.mesh = VoxelMat.get_box(Vector3(0.16, 0.005, 0.16))
	label.material_override = label_mat
	label.position = Vector3(0, 0.011, 0)
	_room_record_disc.add_child(label)
	
	# Tone Arm
	var arm_base := MeshInstance3D.new()
	arm_base.mesh = VoxelMat.get_box(Vector3(0.08, 0.15, 0.08))
	arm_base.material_override = arm_mat
	arm_base.position = base_pos + Vector3(0.24, 0.255, -0.24)
	parent.add_child(arm_base)
	
	var arm_bar := MeshInstance3D.new()
	arm_bar.mesh = VoxelMat.get_box(Vector3(0.04, 0.04, 0.35))
	arm_bar.material_override = arm_mat
	arm_bar.position = base_pos + Vector3(0.18, 0.315, -0.1)
	arm_bar.rotation.y = -0.3
	parent.add_child(arm_bar)


func _build_room_lava_lamp(parent: Node3D, base_pos: Vector3,
		metal_color: Color, neon_color: Color) -> void:
	var metal_mat := VoxelMat.make(metal_color)
	var neon_mat := VoxelMat.make_emissive(neon_color.lightened(0.2))
	
	# Base cap
	var base_cap := MeshInstance3D.new()
	base_cap.mesh = VoxelMat.get_box(Vector3(0.35, 0.24, 0.35))
	base_cap.material_override = metal_mat
	base_cap.position = base_pos + Vector3(0, 0.12, 0)
	parent.add_child(base_cap)
	
	# Top cap
	var top_cap := MeshInstance3D.new()
	top_cap.mesh = VoxelMat.get_box(Vector3(0.24, 0.12, 0.24))
	top_cap.material_override = metal_mat
	top_cap.position = base_pos + Vector3(0, 0.85, 0)
	parent.add_child(top_cap)
	
	# Corner structural rods
	var rod_positions := [
		Vector3(-0.14, 0.51, -0.14),
		Vector3(0.14, 0.51, -0.14),
		Vector3(-0.14, 0.51, 0.14),
		Vector3(0.14, 0.51, 0.14),
	]
	var rod_mat := VoxelMat.make(Color8(120, 120, 125))
	for r_pos in rod_positions:
		var rod := MeshInstance3D.new()
		rod.mesh = VoxelMat.get_box(Vector3(0.03, 0.58, 0.03))
		rod.material_override = rod_mat
		rod.position = base_pos + r_pos
		parent.add_child(rod)
		
	# Static wax pools
	var bottom_pool := MeshInstance3D.new()
	bottom_pool.mesh = VoxelMat.get_box(Vector3(0.24, 0.06, 0.24))
	bottom_pool.material_override = neon_mat
	bottom_pool.position = base_pos + Vector3(0, 0.25, 0)
	parent.add_child(bottom_pool)
	
	var top_pool := MeshInstance3D.new()
	top_pool.mesh = VoxelMat.get_box(Vector3(0.20, 0.06, 0.20))
	top_pool.material_override = neon_mat
	top_pool.position = base_pos + Vector3(0, 0.76, 0)
	parent.add_child(top_pool)
	
	# Floating Blobs
	_room_lava_lamp_blobs.clear()
	
	var blob1 := MeshInstance3D.new()
	blob1.mesh = VoxelMat.get_box(Vector3(0.16, 0.18, 0.16))
	blob1.material_override = neon_mat
	blob1.position = base_pos + Vector3(0, 0.35, 0)
	parent.add_child(blob1)
	_room_lava_lamp_blobs.append(blob1)
	
	var blob2 := MeshInstance3D.new()
	blob2.mesh = VoxelMat.get_box(Vector3(0.14, 0.15, 0.14))
	blob2.material_override = neon_mat
	blob2.position = base_pos + Vector3(0, 0.65, 0)
	parent.add_child(blob2)
	_room_lava_lamp_blobs.append(blob2)
	
	# OmniLight3D
	_room_lava_lamp_light = OmniLight3D.new()
	_room_lava_lamp_light.light_color = neon_color
	_room_lava_lamp_light.light_energy = 0.25
	_room_lava_lamp_light.omni_range = 6.0
	_room_lava_lamp_light.omni_attenuation = 2.0
	_room_lava_lamp_light.position = base_pos + Vector3(0, 0.5, 0)
	parent.add_child(_room_lava_lamp_light)


func _build_room_lamp(parent: Node3D, base_pos: Vector3,
		accent: Color, light_col: Color) -> void:
	# Mid-gray metal — near-black stems vanish into palette dither at 512–1024
	# internal res and look like a floating shade with a missing neck.
	var stand_mat: ShaderMaterial = VoxelMat.make(Color8(92, 86, 80))
	# Warm parchment shade — lean toward the lamp light so it reads lit, not
	# a black slab after night-palette quantize.
	var shade_col: Color = accent.lightened(0.28).lerp(Color(1.0, 0.86, 0.58), 0.42)
	shade_col = shade_col.lerp(light_col, 0.22)
	var shade_mat: ShaderMaterial = VoxelMat.make(shade_col)
	var glow_mat: ShaderMaterial = VoxelMat.make(Color(
		clampf(light_col.r * 1.15, 0.0, 1.0),
		clampf(light_col.g * 1.05, 0.0, 1.0),
		clampf(light_col.b * 0.85, 0.0, 1.0)))
	# Base disc.
	var base := MeshInstance3D.new()
	base.mesh = VoxelMat.get_box(Vector3(0.72, 0.14, 0.72))
	base.material_override = stand_mat
	base.position = base_pos + Vector3(0, 0.07, 0)
	parent.add_child(base)
	# Stem — thick enough to survive pixel quantize + dither.
	var stem := MeshInstance3D.new()
	stem.mesh = VoxelMat.get_box(Vector3(0.28, 2.2, 0.28))
	stem.material_override = stand_mat
	stem.position = base_pos + Vector3(0, 1.2, 0)
	parent.add_child(stem)
	# Shade (slightly conical via two stacked boxes — voxel-aesthetic friendly).
	var shade_bottom := MeshInstance3D.new()
	shade_bottom.mesh = VoxelMat.get_box(Vector3(0.95, 0.35, 0.95))
	shade_bottom.material_override = shade_mat
	shade_bottom.position = base_pos + Vector3(0, 2.45, 0)
	parent.add_child(shade_bottom)
	var shade_top := MeshInstance3D.new()
	shade_top.mesh = VoxelMat.get_box(Vector3(0.7, 0.25, 0.7))
	shade_top.material_override = shade_mat
	shade_top.position = base_pos + Vector3(0, 2.78, 0)
	parent.add_child(shade_top)
	# Inner glow plug — sells "bulb on" without relying on OmniLight shading.
	var glow := MeshInstance3D.new()
	glow.mesh = VoxelMat.get_box(Vector3(0.42, 0.18, 0.42))
	glow.material_override = glow_mat
	glow.position = base_pos + Vector3(0, 2.52, 0)
	parent.add_child(glow)
	# Warm pool under the shade.
	var lamp_light := OmniLight3D.new()
	lamp_light.light_color = light_col
	lamp_light.light_energy = 0.25
	lamp_light.omni_range = 8.0
	lamp_light.omni_attenuation = 2.4
	lamp_light.shadow_enabled = false
	lamp_light.position = base_pos + Vector3(0, 2.55, 0)
	parent.add_child(lamp_light)
	_room_lamp_light = lamp_light
	_room_lamp_glow = glow
	var pick := Area3D.new()
	pick.name = "RoomLampClick"
	pick.input_ray_pickable = true
	var pick_shape := CollisionShape3D.new()
	var pick_box := BoxShape3D.new()
	pick_box.size = Vector3(1.1, 0.7, 1.1)
	pick_shape.shape = pick_box
	pick_shape.position = base_pos + Vector3(0, 2.5, 0)
	pick.add_child(pick_shape)
	pick.input_event.connect(func(_cam: Node, event: InputEvent, _pos: Vector3, _normal: Vector3, _idx: int):
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_toggle_room_lamp())
	parent.add_child(pick)


func _toggle_room_lamp() -> void:
	_room_lamp_on = not _room_lamp_on
	if _room_lamp_light != null:
		_room_lamp_light.light_energy = 0.25 if _room_lamp_on else 0.0
	if _room_lamp_glow != null:
		_room_lamp_glow.visible = _room_lamp_on
	var lamp_audio := _tank_audio()
	if lamp_audio != null and lamp_audio.has_method("play_lamp_click"):
		lamp_audio.play_lamp_click()


func _clock_in_frame() -> bool:
	if _room_clock_hour_pivot == null:
		return false
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return false
	var at: Vector3 = _room_clock_hour_pivot.global_position
	if cam.is_position_behind(at):
		return false
	var pt: Vector2 = cam.unproject_position(at)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	return pt.x > 0.0 and pt.y > 0.0 and pt.x < vp.x and pt.y < vp.y


func _note_room_tone(sim_node: Node) -> void:
	var audio := _tank_audio()
	if audio == null or not audio.has_method("note_room") or _cfg_node == null:
		return
	var preset_id: String = String(_cfg_node.get("environment_preset"))
	var profile: Dictionary = {}
	if _cfg_node.has_method("current_environment_profile"):
		profile = _cfg_node.current_environment_profile()
	var weather: String = String(profile.get("window_weather", "clear"))
	if weather == "auto":
		weather = String(_room_window_state.get("weather", "clear"))
	var phase: float = 0.25
	if sim_node != null and sim_node.get("day_phase") != null:
		phase = fposmod(float(sim_node.day_phase), 1.0)
	var fixture_on: bool = SaveHelpers._flag(_cfg_node.get("tank_lights_on"), false)
	var lighting_id: String = String(_cfg_node.get("lighting_preset"))
	audio.note_room(
		preset_id,
		_clock_in_frame(),
		_room_record_speed,
		fixture_on,
		weather == "storm" or lighting_id.contains("storm"),
		bool(profile.get("include_window", false)),
		phase,
		SaveHelpers._flag(_cfg_node.get("room_tone_enabled"), false))


func _build_food_tin(parent: Node3D, at: Vector3) -> void:
	var tin := MeshInstance3D.new()
	tin.name = "FoodTin"
	tin.mesh = VoxelMat.get_box(Vector3(0.28, 0.22, 0.28))
	tin.material_override = VoxelMat.make(Color8(70, 110, 78))
	tin.position = at + Vector3(0.0, 0.11, 0.0)
	parent.add_child(tin)
	var lid := MeshInstance3D.new()
	lid.name = "FoodTinLid"
	lid.mesh = VoxelMat.get_box(Vector3(0.3, 0.04, 0.3))
	lid.material_override = VoxelMat.make(Color8(210, 196, 120))
	lid.position = at + Vector3(0.0, 0.24, 0.0)
	parent.add_child(lid)
	_food_tin_lid = lid


func _build_desk_tools(parent: Node3D, at: Vector3) -> void:
	var net := MeshInstance3D.new()
	net.name = "AquariumNet"
	net.mesh = VoxelMat.get_box(Vector3(0.04, 0.7, 0.22))
	net.material_override = VoxelMat.make(Color8(180, 190, 196))
	net.position = at + Vector3(0.0, 0.4, 0.0)
	parent.add_child(net)
	var scissors := MeshInstance3D.new()
	scissors.name = "AquariumScissors"
	scissors.mesh = VoxelMat.get_box(Vector3(0.05, 0.55, 0.08))
	scissors.material_override = VoxelMat.make(Color8(150, 156, 162))
	scissors.position = at + Vector3(0.16, 0.32, 0.0)
	parent.add_child(scissors)


func _build_seasonal_prop(parent: Node3D, at: Vector3) -> void:
	var month: int = int(Time.get_datetime_dict_from_system().get("month", 1))
	var prop := MeshInstance3D.new()
	prop.name = "SeasonalProp"
	var col := Color8(210, 120, 150)
	prop.mesh = VoxelMat.get_box(Vector3(0.28, 0.28, 0.28))
	if month == 10:
		col = Color8(214, 112, 32)
		prop.mesh = VoxelMat.get_box(Vector3(0.36, 0.32, 0.36))
	elif month == 12:
		col = Color8(170, 48, 52)
		prop.mesh = VoxelMat.get_box(Vector3(0.32, 0.28, 0.32))
	elif month >= 3 and month <= 5:
		col = Color8(230, 170, 190)
	prop.material_override = VoxelMat.make(col)
	prop.position = at
	parent.add_child(prop)


func _build_room_books(parent: Node3D, base_pos: Vector3) -> void:
	# A short stack of 3-4 voxel "books," each a different palette color.
	var colors := [
		Color8(140, 70, 80),   # dusty red
		Color8(80, 100, 130),  # blue-gray
		Color8(180, 140, 80),  # tan
		Color8(70, 90, 70),    # forest green
	]
	var n: int = randi_range(3, 4)
	var y: float = base_pos.y
	for i in n:
		var col: Color = colors[i % colors.size()]
		var w: float = randf_range(0.7, 1.0)
		var h: float = randf_range(0.28, 0.4)
		var d: float = randf_range(0.55, 0.7)
		var b := MeshInstance3D.new()
		b.mesh = VoxelMat.get_box(Vector3(w, h, d))
		b.material_override = VoxelMat.make(col)
		# Slight per-book offset so the stack isn't a ruler-straight column.
		b.position = base_pos + Vector3(randf_range(-0.04, 0.04),
			y - base_pos.y + h * 0.5, randf_range(-0.06, 0.06))
		b.rotation.y = randf_range(-0.06, 0.06)
		parent.add_child(b)
		if i == 0:
			var title := Label3D.new()
			title.text = "walstad loom"
			title.font_size = 28
			title.modulate = Color(0.93, 0.88, 0.76)
			title.pixel_size = 0.002
			title.position = Vector3(0.0, 0.0, d * 0.52)
			b.add_child(title)
		y += h


func _build_room_plant(parent: Node3D, base_pos: Vector3) -> void:
	# A small terracotta pot with a clump of dark-green voxel leaves on top.
	var pot_mat: ShaderMaterial = VoxelMat.make(Color8(170, 90, 65))
	var pot := MeshInstance3D.new()
	pot.mesh = VoxelMat.get_box(Vector3(0.85, 0.6, 0.85))
	pot.material_override = pot_mat
	pot.position = base_pos + Vector3(0, 0.3, 0)
	parent.add_child(pot)
	# Soil top — thin dark band at the rim.
	var soil := MeshInstance3D.new()
	soil.mesh = VoxelMat.get_box(Vector3(0.7, 0.08, 0.7))
	soil.material_override = VoxelMat.make(Color8(40, 30, 24))
	soil.position = base_pos + Vector3(0, 0.62, 0)
	parent.add_child(soil)
	var fan := Node3D.new()
	fan.name = "HousePlantSway"
	parent.add_child(fan)
	_room_plant_sway = fan
	# Leaves — half a dozen short voxel clusters in a fan.
	var leaf_mats := [
		VoxelMat.make(Color8(64, 110, 60)),
		VoxelMat.make(Color8(48, 90, 50)),
		VoxelMat.make(Color8(80, 130, 72)),
	]
	for i in 7:
		var ang: float = float(i) / 7.0 * TAU
		var lean_x: float = cos(ang) * 0.18
		var lean_z: float = sin(ang) * 0.18
		var height: float = randf_range(0.5, 0.95)
		var leaf := MeshInstance3D.new()
		leaf.mesh = VoxelMat.get_box(Vector3(0.18, height, 0.12))
		leaf.material_override = leaf_mats[i % leaf_mats.size()]
		leaf.position = base_pos + Vector3(lean_x, 0.65 + height * 0.5, lean_z)
		leaf.rotation = Vector3(cos(ang) * 0.4, ang, sin(ang) * 0.4)
		fan.add_child(leaf)


func _spawn_leaf_litter() -> void:
	if _cfg_node == null:
		return
	var id: String = String(_cfg_node.get("water_preset")).to_lower()
	if id.is_empty():
		id = String(_cfg_node.get("tank_preset")).to_lower()
	var dark_water: bool = id.contains("peat") or id.contains("tea") \
		or id.contains("black") or id.contains("tannin")
	if not dark_water:
		return
	var age: float = clampf(_hardscape_age_days() / 40.0, 0.0, 1.0)
	var tint: Color = Color(0.46, 0.32, 0.16).lerp(Color(0.14, 0.09, 0.05), age)
	var curl: float = lerpf(0.12, 0.75, age)
	var litter := Node3D.new()
	litter.name = "LeafLitter"
	add_child(litter)
	var count: int = 6 + int(age * 6.0)
	for _i in count:
		var leaf := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(randf_range(0.26, 0.52), randf_range(0.1, 0.2))
		qm.orientation = PlaneMesh.FACE_Y
		leaf.mesh = qm
		leaf.material_override = VoxelMat.make(tint.darkened(randf_range(0.0, 0.18)))
		var xz: Vector2 = _sample_substrate_xz(0.2, 0.4)
		leaf.position = Vector3(xz.x, column_surface_y(xz.x, xz.y) + 0.02, xz.y)
		leaf.rotation = Vector3(randf_range(-curl, curl), randf() * TAU, randf_range(-curl * 0.35, curl * 0.35))
		litter.add_child(leaf)


func _spawn_mulm_layer() -> void:
	# Mulm = soft dark detritus on the substrate surface. Grows as waste settles.
	var container := Node3D.new()
	container.name = "Mulm"
	add_child(container)
	var initial_n: int = 55 if TANK_SHAPE == "sphere" else 40
	for i in initial_n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.22, 0.035, 0.16)
		mi.mesh = bm
		var m_xz: Vector2 = _sample_substrate_xz(0.2, 0.44)
		mi.position = Vector3(m_xz.x, column_surface_y(m_xz.x, m_xz.y) + 0.03, m_xz.y)
		var fluff: Color = Color8(72, 54, 34) if i % 2 == 0 else Color8(54, 42, 28)
		mi.material_override = VoxelMat.make(fluff)
		container.add_child(mi)
		_mulm_voxels.append(mi)
	_film_root = Node3D.new()
	_film_root.name = "SubstrateFilm"
	add_child(_film_root)
	for i in 18:
		_spawn_substrate_film_voxel()


# Apply a deterministic biofilm tint pattern across the driftwood voxels.
# Uses each voxel's index hash modulo a denominator that shrinks with
# biofilm_progress — at 0 nothing is tinted; at 0.65 roughly two-thirds
# of voxels carry the cream/white biofilm tint. Deterministic so the
# pattern doesn't shimmer between updates (a voxel that's tinted at
# 0.40 stays tinted at 0.65).
#
# We can't use instance_shader_parameter — that allocates a per-instance
# slot in the global-shader-params buffer, and with thousands of voxels
# the buffer overflows. Instead duplicate the material per tinted voxel.
# Biofilm only touches ~30-50 driftwood voxels max, so the per-tinted-
# voxel material cost is negligible.
func _apply_biofilm_tints() -> void:
	if _driftwood_voxels.is_empty():
		return
	var cream: Color = Color(1.55, 1.52, 1.42)
	# Green/black algae tone for the substrate-joint band. Real driftwood
	# carries a stripe of moss + algae where it meets the gravel — the
	# wood stays damp there, light scrapes the bottom, and grazers can't
	# reach it as easily. Cream biofilm dominates higher up.
	var algae_tint: Color = Color(0.55, 0.86, 0.52)
	# Higher progress → smaller denominator → more voxels tinted.
	# At progress=0.0, denom≈20 → ~5% tinted.
	# At progress=0.65, denom≈2 → ~half tinted.
	var denom: int = maxi(1, int(round(20.0 - biofilm_progress * 28.0)))
	# Joint band: voxels within JOINT_BAND of substrate top get the green
	# algae bias. Outside it, normal cream biofilm distribution.
	const JOINT_BAND: float = 0.6
	for i in _driftwood_voxels.size():
		var vx: MeshInstance3D = _driftwood_voxels[i]
		if not is_instance_valid(vx):
			continue
		var dy: float = vx.global_position.y - SUBSTRATE_DEPTH
		var in_joint: bool = dy < JOINT_BAND
		# Inside the joint band, double the tint density (smaller denom)
		# so the dark green stripe reads as dense moss/algae.
		var local_denom: int = maxi(1, int(denom / 2.0)) if in_joint else denom
		var tinted: bool = (hash(i * 73 + 13) % local_denom) == 0
		if tinted:
			var t_progress: float = clampf(biofilm_progress / 0.65, 0.0, 1.0)
			var t: Color
			if in_joint:
				# Lerp from base (no tint) toward algae color. Strength is
				# proportional to how close to the substrate the voxel sits
				# AND to overall biofilm progress.
				var band_w: float = 1.0 - clampf(dy / JOINT_BAND, 0.0, 1.0)
				t = Color(1, 1, 1).lerp(algae_tint, t_progress * (0.55 + 0.45 * band_w))
			else:
				t = Color(1, 1, 1).lerp(cream, t_progress)
			_apply_driftwood_biofilm(vx, t)
		else:
			_clear_driftwood_biofilm(vx)


func _apply_driftwood_wet_lines() -> void:
	for vx in _driftwood_voxels:
		if not is_instance_valid(vx):
			continue
		var y: float = vx.global_position.y
		if absf(y - WATER_HEIGHT) > 0.38:
			continue
		var sm: ShaderMaterial = vx.material_override as ShaderMaterial
		if sm == null:
			continue
		var orig: Color
		if vx.has_meta("base_albedo"):
			var stored: Variant = vx.get_meta("base_albedo")
			orig = stored as Color if stored is Color else Color.WHITE
		else:
			orig = VoxelMat.read_albedo(sm)
			vx.set_meta("base_albedo", orig)
		var wet: float = 1.0 - smoothstep(0.0, 0.35, absf(y - WATER_HEIGHT))
		sm.set_shader_parameter("albedo", orig.lerp(orig.darkened(0.22), wet * 0.65))


func _apply_driftwood_biofilm(vx: MeshInstance3D, tint: Color) -> void:
	var sm: ShaderMaterial = vx.material_override as ShaderMaterial
	if sm == null:
		return
	var orig: Color
	if vx.has_meta("base_albedo"):
		var stored: Variant = vx.get_meta("base_albedo")
		orig = stored as Color if stored is Color else Color.WHITE
	else:
		orig = VoxelMat.read_albedo(sm)
		vx.set_meta("base_albedo", orig)
	if not vx.has_meta("tint_mat"):
		vx.material_override = sm.duplicate() as ShaderMaterial
		vx.set_meta("tint_mat", true)
	(vx.material_override as ShaderMaterial).set_shader_parameter(
		"albedo", orig * tint)


func _clear_driftwood_biofilm(vx: MeshInstance3D) -> void:
	if not vx.has_meta("tint_mat"):
		return
	var stored: Variant = vx.get_meta("base_albedo")
	var orig: Color = stored as Color if stored is Color else Color.WHITE
	vx.material_override = VoxelMat.make_substrate_caustic(orig)
	vx.remove_meta("tint_mat")


# Spawn a brief dust burst at `pos` — 4-5 tiny dark voxels that puff up
# and outward, fading via Tween over ~1.4 seconds. Called from fish.gd
# when a shuffle-pattern fish (cory, mudsifter) starts a sift, layered
# on top of the persistent mulm voxel that already drops there. Sells
# the "kicked up the substrate" moment that the static voxel alone can't.
func _init_flow_field() -> void:
	if _flow_field == null:
		_flow_field = TankFlowFieldScript.new()
	# The grid spans glass floor to surface; the substrate (and its slope),
	# hardscape and anything outside a curved tank are solid cells.
	# Phones and low tiers get a coarser grid: the circulation survives, the
	# small eddies go, and the worker stays a few % of a core.
	var max_cells: int = TankFlowFieldScript.WaterCurrentScript.DEFAULT_MAX_CELLS
	var tier: String = String(_cfg_node.get("device_tier")) if _cfg_node != null else ""
	if OS.has_feature("mobile") or tier == "low" or tier == "potato":
		max_cells = 1100
	_flow_field.setup(TANK_HALF_W, TANK_HALF_D, 0.0, WATER_HEIGHT,
		Callable(self, "_flow_cell_solid"), max_cells)
	_flow_field.set_sources(_flow_sources())
	_refresh_flow_scene()
	# Open the tank with its circulation established: ~20 s of water time in
	# coarse steps, a few tens of ms once at build.
	_flow_field.prewarm(12.0, 0.3)
	_flow_tex_serial = -1
	_publish_flow_texture()
	if _surface_field == null:
		_surface_field = SurfaceFieldScript.new(TANK_HALF_W, TANK_HALF_D)
	_surface_field_time_s = 0.0
	_publish_surface_texture()


# Water is not where the substrate, the glass or a curved wall is.
func _flow_cell_solid(c: Vector3) -> bool:
	if not is_inside_tank_volume(c.x, c.y, c.z, 0.05):
		return true
	return c.y < column_surface_y(c.x, c.z)


# Equipment -> fluid sources, in the units the sim already uses for the same
# equipment (aeration_air_rate / aeration_flow_rate), so what bubbles and
# oxygenates is also what moves the water.
func _flow_sources() -> Array:
	var out: Array = []
	var air: float = 0.6
	var flow: float = 0.15
	if sim != null:
		air = float(sim.aeration_air_rate)
		flow = float(sim.aeration_flow_rate)
	var kind: String = String(_flow_equipment.get("kind", ""))
	match kind:
		"disk":
			# A bubble plume: buoyancy concentrated over the stone.
			out.append({"kind": "plume", "pos": _flow_equipment["pos"],
				"buoyancy": 1.2 + air * 2.6, "radius": 0.32})
		"stick":
			# A curtain: the same air spread along the bar.
			var c: Vector3 = _flow_equipment["pos"]
			var half: float = float(_flow_equipment.get("half", 2.0))
			var n: int = clampi(int(round(half / 0.9)) + 1, 2, 6)
			for i in n:
				var t: float = (float(i) / float(n - 1)) * 2.0 - 1.0
				out.append({"kind": "plume", "pos": c + Vector3(t * half, 0.0, 0.0),
					"buoyancy": (1.0 + air * 2.2) / sqrt(float(n)), "radius": 0.3})
		"filter":
			# Hang-on-back: volume leaves at the intake and returns at the lip.
			# ~1 unit^3/s at full flow is a 200 gph filter on a 48 in tank.
			var q: float = 0.25 + flow * 0.75
			out.append({"kind": "filter", "outlet": _flow_equipment["outlet"],
				"dir": _flow_equipment["dir"], "speed": clampf(0.9 + flow * 1.5, 0.6, 2.6),
				"intake": _flow_equipment["intake"], "flow": q, "width": 2.0})
	# The heater drives a slow convection cell of its own, even in a tank
	# with no air or filter at all.
	if _cfg_node != null and bool(_cfg_node.heater_enabled) and _heater_world_pos != Vector3.ZERO:
		out.append({"kind": "plume", "pos": _heater_world_pos, "buoyancy": 0.22,
			"radius": 0.3, "thermal": true})
	return out


# Rebuild what the water flows round: hardscape voxels become solid cells, and
# plants become porosity - a valli thicket is not a wall, but the current dies
# inside it and goes round.
func _refresh_flow_scene() -> void:
	if _flow_field == null:
		return
	var dims: Vector3i = _flow_field.grid_dims()
	var n: int = dims.x * dims.y * dims.z
	if n <= 0:
		return
	var cell: float = _flow_field.grid_cell()
	var org: Vector3 = _flow_field.grid_origin()
	var mask := PackedByteArray()
	mask.resize(n)
	for z in dims.z:
		for y in dims.y:
			for x in dims.x:
				var c: Vector3 = _flow_field.cell_center(x, y, z)
				mask[x + dims.x * (y + dims.y * z)] = 1 if _flow_cell_solid(c) else 0
	# A hardscape voxel blocks a cell when it covers its centre.
	for arr in [_driftwood_voxels, _rock_voxels]:
		for mi_v in arr:
			var mi := mi_v as MeshInstance3D
			if mi == null or not is_instance_valid(mi) or not mi.is_inside_tree():
				continue
			var bm := mi.mesh as BoxMesh
			var half_ext: Vector3 = (bm.size if bm != null else Vector3.ONE * 0.4) * 0.5
			var p: Vector3 = mi.global_position
			var lo: Vector3i = Vector3i(((p - half_ext - org) / cell).floor())
			var hi: Vector3i = Vector3i(((p + half_ext - org) / cell).floor())
			for z in range(maxi(lo.z, 0), mini(hi.z, dims.z - 1) + 1):
				for y in range(maxi(lo.y, 0), mini(hi.y, dims.y - 1) + 1):
					for x in range(maxi(lo.x, 0), mini(hi.x, dims.x - 1) + 1):
						var c2: Vector3 = _flow_field.cell_center(x, y, z)
						var d: Vector3 = (c2 - p).abs()
						if d.x <= half_ext.x + cell * 0.25 and d.y <= half_ext.y + cell * 0.25 \
								and d.z <= half_ext.z + cell * 0.25:
							mask[x + dims.x * (y + dims.y * z)] = 1
	_flow_field.set_solid_mask(mask)
	# Plant beds.
	var por := PackedFloat32Array()
	por.resize(n)
	por.fill(0.0)
	if plants_root != null:
		for child in plants_root.get_children():
			var pl := child as Plant
			if pl == null or not is_instance_valid(pl):
				continue
			var base: Vector3 = pl.global_position
			var top: float = base.y + float(pl.current_height) * VOXEL_SIZE
			var x: int = int((base.x - org.x) / cell)
			var z: int = int((base.z - org.z) / cell)
			if x < 0 or z < 0 or x >= dims.x or z >= dims.z:
				continue
			var y0: int = clampi(int((base.y - org.y) / cell), 0, dims.y - 1)
			var y1: int = clampi(int((top - org.y) / cell), 0, dims.y - 1)
			for y in range(y0, y1 + 1):
				var i: int = x + dims.x * (y + dims.y * z)
				por[i] = minf(por[i] + 0.22, 1.0)
	_flow_field.set_porosity(por)
	_flow_field.set_sources(_flow_sources())


# The field as a global sampler3D for every shader that wants the water's
# motion at its own world position (plants, motes, bubbles, the surface).
func _publish_flow_texture() -> void:
	if _flow_field == null:
		return
	var serial: int = _flow_field.snapshot_serial()
	if serial == _flow_tex_serial:
		return
	_flow_tex_serial = serial
	var tex: ImageTexture3D = _flow_field.texture()
	if tex == null:
		return
	var dims: Vector3i = _flow_field.grid_dims()
	var org: Vector3 = _flow_field.grid_origin()
	var cell: float = _flow_field.grid_cell()
	if tex != _flow_tex_bound:
		_flow_tex_bound = tex
		RenderingServer.global_shader_parameter_set("iaq_flow_tex", tex)
	RenderingServer.global_shader_parameter_set("iaq_flow_box",
		Vector4(org.x, org.y, org.z, cell))
	RenderingServer.global_shader_parameter_set("iaq_flow_dims",
		Vector4(float(dims.x), float(dims.y), float(dims.z), 1.0))


func _publish_surface_texture() -> void:
	if _surface_field == null:
		return
	var tier: int = VoxelMat.shader_perf_tier()
	if tier >= 2 and _surface_tex_bound != null:
		return
	if tier >= 1 and _surface_tex_bound != null:
		_surface_step_skip = (_surface_step_skip + 1) % 2
		if _surface_step_skip != 0:
			return
	var outlet := Vector2(999.0, 999.0)
	var outflow_strength := 0.0
	var outlet_v: Variant = _flow_equipment.get("outlet", null)
	if outlet_v is Vector3:
		var spout: Vector3 = outlet_v
		outlet = Vector2(spout.x, spout.z)
		outflow_strength = 1.0
	_surface_field.step_async(_surface_field_time_s, outlet, outflow_strength, floater_coverage())
	var stex: ImageTexture = _surface_field.texture()
	if stex != _surface_tex_bound:
		_surface_tex_bound = stex
		RenderingServer.global_shader_parameter_set("iaq_surface_tex", stex)


func sample_flow(pos: Vector3) -> Vector3:
	if _flow_field == null:
		return Vector3.ZERO
	return _flow_field.sample(pos)


func deposit_flow_burst(origin: Vector3, vel: Vector3, strength: float) -> void:
	if _flow_field == null:
		return
	_flow_field.deposit(origin, vel, strength)
	for i in 3:
		_flow_field.deposit(origin + Vector3(0.0, float(i) * 0.35, 0.0), vel * 0.6, strength * 0.55)


func tick_flow_convection(dt: float) -> void:
	if _flow_field == null or sim == null:
		return
	var dl: float = SimGate.daylight(sim, 0.5)
	_flow_field.tick_convection(dt, dl)


func foliage_flow_vec() -> Vector3:
	if _flow_field == null:
		return Vector3.ZERO
	# Same sample the lane motes ride, taken at the outflow, so the plants
	# lean the way the current is going there.
	var probe: Vector3 = Vector3(0.0, WATER_HEIGHT * 0.55, 0.0)
	if _filter_jet_pos != Vector3.ZERO:
		probe = _filter_jet_pos
	return sample_flow(probe)


func deposit_wake(pos: Vector3, vel: Vector3, body_size: float) -> void:
	if _flow_field == null or vel.length_squared() < 1e-6:
		return
	_flow_field.deposit_wake(pos, vel, body_size)


func flow_turbulence_at(pos: Vector3) -> float:
	if _flow_field == null:
		return 0.0
	return _flow_field.turbulence_at(pos)


func flow_strength_at(pos: Vector3) -> float:
	if _flow_field == null:
		return 0.0
	return _flow_field.strength_at(pos)


func draft_in_wake(pos: Vector3, heading: Vector3) -> float:
	if _flow_field == null:
		return 0.0
	return _flow_field.draft_bonus(pos, heading)


func wake_push_at(pos: Vector3) -> Vector3:
	if _flow_field == null:
		return Vector3.ZERO
	return _flow_field.wake_push_at(pos)


func brush_plants_near(pos: Vector3, dir: Vector3, speed: float, radius: float = 0.72) -> void:
	if sim == null:
		return
	if dir.length_squared() < 1e-6 or speed < 0.08:
		return
	dir = dir.normalized()
	for bp in sim.query_plants_in_radius(pos, radius):
		if is_instance_valid(bp) and bp.has_method("brush"):
			var bd: float = bp._world_pos.distance_to(pos)
			bp.brush(dir, (1.0 - bd / radius) * speed * 0.12)


func spawn_creature_substrate_dust(pos: Vector3, intensity: float = 1.0) -> void:
	spawn_substrate_dust(pos)
	if intensity > 1.25 and randf() < 0.45:
		spawn_substrate_dust(pos + Vector3(randf_range(-0.12, 0.12), 0.0, randf_range(-0.12, 0.12)))


var _pigment_field: Node = null
var _school_ribbon_t: float = 0.0
var _bubble_column_pos: Vector3 = Vector3(999.0, 999.0, 999.0)
var _bubble_column_t: float = 0.0
var _bubble_column_on: bool = false
var _pigment_jet_pos: Vector3 = Vector3(999.0, 999.0, 999.0)
var _filter_jet_t: float = 0.0
var _filter_jet_on: bool = false


func bind_pigment_field(field: Node) -> void:
	_pigment_field = field if is_instance_valid(field) else null


func stamp_pigment(pos: Vector3, radius: float, color: Color, strength: float, rise: float = 0.0) -> void:
	if _pigment_field == null or not is_instance_valid(_pigment_field):
		return
	if not _pigment_field.has_method("stamp"):
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	_pigment_field.call("stamp", pos, radius, color, strength, rise, cam)


# One ribbon per shoal each second, at the group's centre, in the average body colour.
func _stamp_school_ribbons(dt: float) -> void:
	if _pigment_field == null or not is_instance_valid(_pigment_field) or sim == null:
		return
	_school_ribbon_t -= dt
	if _school_ribbon_t > 0.0:
		return
	_school_ribbon_t = 1.0
	var groups: Dictionary = {}
	for f in sim.fish:
		if f == null or not is_instance_valid(f):
			continue
		var pattern := String(f.get("swim_pattern"))
		if pattern != "school" and pattern != "shoal":
			continue
		if int(f.get("_boids_neighbor_count")) < 1:
			continue
		var species := String(f.get("species"))
		if not groups.has(species):
			groups[species] = []
		(groups[species] as Array).append(f)
	for species in groups:
		var members: Array = groups[species]
		if members.size() < 2:
			continue
		var sum := Vector3.ZERO
		var red := 0.0
		var green := 0.0
		var blue := 0.0
		var n := 0
		for m in members:
			var fish := m as Node3D
			if fish == null:
				continue
			sum += fish.global_position
			var body: Color = fish.get("base_color")
			red += body.r
			green += body.g
			blue += body.b
			n += 1
		if n < 2:
			continue
		var avg := Color(red / float(n), green / float(n), blue / float(n))
		stamp_pigment(sum / float(n), 0.5, avg, 0.12)


func spawn_surface_wake(pos: Vector3, speed: float) -> void:
	if speed < 0.62:
		return
	spawn_burst_ripple(pos, clampf(speed * 0.22, 0.28, 0.65))


func spawn_surface_wake_ex(pos: Vector3, speed: float, yaw_rate: float, move_heading: Vector3) -> void:
	if speed < 0.55:
		return
	var intensity: float = TopdownMotion.wake_intensity(speed, yaw_rate, absf(yaw_rate) > 0.65)
	intensity = clampf(intensity * 0.55, 0.28, 0.72)
	spawn_burst_ripple(pos, intensity)
	if move_heading.length_squared() > 1e-4 and speed > 0.75:
		var heading := move_heading.normalized()
		var back: Vector3 = pos - heading * 0.35
		back.y = pos.y
		spawn_burst_ripple(back, intensity * 0.38)
		var side := Vector3(-heading.z, 0.0, heading.x)
		if side.length_squared() > 1e-6:
			side = side.normalized()
			var spread := clampf(speed * 0.18, 0.12, 0.45)
			var left := pos + side * spread
			var right := pos - side * spread
			left.y = pos.y
			right.y = pos.y
			spawn_burst_ripple(left, intensity * 0.42)
			spawn_burst_ripple(right, intensity * 0.42)


func _settle_dust_on_leaves(pos: Vector3) -> void:
	if sim == null:
		return
	var noted: int = 0
	for plant in sim.plants:
		if noted >= 3:
			break
		if plant == null or not is_instance_valid(plant) or not (plant is Node3D):
			continue
		if (plant as Node3D).global_position.distance_squared_to(pos) > 4.0:
			continue
		if plant.has_method("note_dust_settle"):
			plant.call("note_dust_settle")
			noted += 1


func _kick_bristle_worms_near(pos: Vector3) -> void:
	# Bristle worms live under wriggle_root (_build_bristle_worms), not under
	# World itself; searching World's own children never found one, so a
	# digging fish never disturbed them (CREATURE_MOTION #34).
	if wriggle_root == null or not is_instance_valid(wriggle_root):
		return
	for c in wriggle_root.get_children():
		if not is_instance_valid(c) or not (c is BristleWorm):
			continue
		var bw: BristleWorm = c as BristleWorm
		if bw.global_position.distance_squared_to(pos) < 2.8:
			bw._emerged_t = maxf(bw._emerged_t, 0.65)
			bw._phase += 1.2


func spawn_substrate_dust(pos: Vector3) -> void:
	var mat_id: int = TerrainVoxelGrid.CellMaterial.AQUASOIL
	if terrain_grid != null:
		mat_id = terrain_grid.surface_material_at(pos.x, pos.z)
	var ramp: Array = TerrainVoxelGrid.DISPLAY_RAMP.get(mat_id, TerrainVoxelGrid.DISPLAY_RAMP[TerrainVoxelGrid.CellMaterial.AQUASOIL])
	if not ramp.is_empty():
		stamp_pigment(pos, 0.62, ramp[0], 0.06, -0.4)
	var dust_col := Color8(42, 30, 22)
	if mat_id == TerrainVoxelGrid.CellMaterial.SAND \
			or mat_id == TerrainVoxelGrid.CellMaterial.WHITE_SAND \
			or mat_id == TerrainVoxelGrid.CellMaterial.CRUSHED_CORAL:
		dust_col = Color8(214, 196, 156)
	elif mat_id == TerrainVoxelGrid.CellMaterial.GRAVEL \
			or mat_id == TerrainVoxelGrid.CellMaterial.LAVA_ROCK:
		dust_col = Color8(132, 118, 98)
	if _cfg_node != null and SaveHelpers._flag(_cfg_node.get("tank_lights_on"), false):
		dust_col = dust_col.lightened(0.28)
	if sim != null:
		var phase: float = fposmod(float(sim.day_phase), 1.0)
		if quiet_magic_enabled() and (phase < 0.06 or phase > 0.96):
			dust_col = dust_col.lerp(Color8(255, 196, 110), 0.55)
	spawn_dig_cloud(pos, dust_col, mat_id)
	_kick_bristle_worms_near(pos)


# VISUAL_TRUTH #347 — brief substrate puff carried by the local flow column.
func spawn_dig_cloud(world_pos: Vector3, substrate_color: Color,
		substrate_mat: int = TerrainVoxelGrid.CellMaterial.AQUASOIL) -> void:
	var container := get_node_or_null("Mulm")
	if container == null:
		return
	# Cap per-burst at 5 voxels and global concurrent dust at ~30 to keep
	# the scene clean during a school of cory all sifting at once.
	if container.get_child_count() > 175:
		return
	var rise_h: float = 0.38
	var up_t: float = 0.7
	var down_t: float = 1.45
	var speck: float = 0.07
	if substrate_mat == TerrainVoxelGrid.CellMaterial.SAND \
			or substrate_mat == TerrainVoxelGrid.CellMaterial.WHITE_SAND \
			or substrate_mat == TerrainVoxelGrid.CellMaterial.CRUSHED_CORAL:
		rise_h = 0.12
		up_t = 0.28
		down_t = 0.38
		speck = 0.055
	elif substrate_mat == TerrainVoxelGrid.CellMaterial.GRAVEL \
			or substrate_mat == TerrainVoxelGrid.CellMaterial.LAVA_ROCK:
		rise_h = 0.16
		up_t = 0.32
		down_t = 0.5
		speck = 0.06
	var n: int = randi_range(2, 3) if rise_h < 0.2 else randi_range(3, 5)
	for _unused in n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(speck, speck, speck)
		mi.mesh = bm
		mi.material_override = VoxelMat.make(substrate_color)
		# Random spread around the dig point. Slight upward bias so the
		# burst reads as "puffing up" not "spilling sideways."
		var spread := Vector3(
			randf_range(-0.18, 0.18),
			randf_range(0.02, 0.10),
			randf_range(-0.18, 0.18),
		)
		mi.position = clamp_xyz_in_tank(world_pos + spread, 0.25, 0.06)
		container.add_child(mi)
		var home_y: float = mi.position.y
		var flow_v: Vector3 = sample_flow(mi.position)
		var rise: Vector3 = mi.position + Vector3(
			spread.x * 1.5 + flow_v.x * down_t * 0.45,
			rise_h,
			spread.z * 1.5 + flow_v.z * down_t * 0.45)
		var tw: Tween = create_tween()
		tw.tween_property(mi, "position", rise, up_t) \
			.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		var settle_at := Vector3(rise.x, home_y, rise.z)
		tw.tween_property(mi, "position", settle_at, down_t) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)
	if rise_h > 0.3:
		_settle_dust_on_leaves(world_pos)


func _spawn_plant_dust_ring(pos: Vector3) -> void:
	for i in 5:
		var ang: float = float(i) / 5.0 * TAU
		spawn_substrate_dust(pos + Vector3(cos(ang) * 0.16, 0.02, sin(ang) * 0.16))


func quiet_magic_enabled() -> bool:
	if AccessibilityRuntime.reduced_motion_enabled():
		return false
	if _cfg_node != null and not SaveHelpers._flag(_cfg_node.get("quiet_magic"), false):
		return false
	return true


func _tank_looks_healthy() -> bool:
	if sim == null or sim.water_chemistry == null:
		return false
	if float(sim.water_chemistry.ammonia) > 0.2:
		return false
	if float(sim.water_chemistry.nitrite) > 0.15:
		return false
	return plants_root != null and plants_root.get_child_count() >= 2


func _maybe_glimmer(sunset: float) -> void:
	if sunset < 0.28 or not quiet_magic_enabled() or not _tank_looks_healthy():
		return
	var now: float = Time.get_unix_time_from_system()
	if now - float(get_meta("_glimmer_last_unix", 0.0)) < 3600.0:
		return
	if get_node_or_null("Glimmer") != null:
		return
	set_meta("_glimmer_last_unix", now)
	spawn_glimmer()


func spawn_glimmer() -> void:
	var root := Node3D.new()
	root.name = "Glimmer"
	add_child(root)
	var count: int = randi_range(20, 30)
	for i in count:
		var mote := MeshInstance3D.new()
		mote.mesh = VoxelMat.get_box(Vector3(0.035, 0.035, 0.035))
		var warm := Color8(255, 186, 96)
		mote.material_override = VoxelMat.make(warm).duplicate()
		var pt: Vector3 = _sample_point_in_tank(SUBSTRATE_DEPTH + 0.4, WATER_HEIGHT - 0.5, 0.4)
		mote.position = clamp_xyz_in_tank(pt, 0.35, 0.08)
		root.add_child(mote)
		var lift := Vector3(randf_range(-0.15, 0.15), randf_range(0.7, 1.4), randf_range(-0.15, 0.15))
		var tw := create_tween().set_parallel(true)
		tw.tween_property(mote, "position", mote.position + lift, 20.0)
		var mat: ShaderMaterial = mote.material_override as ShaderMaterial
		if mat != null:
			var end := Color(warm.r, warm.g, warm.b, 0.0)
			tw.tween_property(mat, "shader_parameter/albedo", end, 20.0)
	get_tree().create_timer(21.0).timeout.connect(root.queue_free)


func spawn_scale_glitter(pos: Vector3) -> void:
	if not quiet_magic_enabled():
		return
	for i in randi_range(2, 3):
		var mote := MeshInstance3D.new()
		mote.mesh = VoxelMat.get_box(Vector3(0.02, 0.02, 0.02))
		var col := Color8(245, 248, 255)
		mote.material_override = VoxelMat.make(col)
		mote.position = pos + Vector3(randf_range(-0.06, 0.06), randf_range(-0.02, 0.04), randf_range(-0.06, 0.06))
		add_child(mote)
		var tw := create_tween()
		tw.tween_property(mote, "position", mote.position + Vector3(0, 0.08, 0), 0.55)
		tw.tween_callback(mote.queue_free)


func spawn_birth_shimmer(pos: Vector3) -> void:
	if not quiet_magic_enabled():
		return
	for i in 8:
		var mote := MeshInstance3D.new()
		mote.mesh = VoxelMat.get_box(Vector3(0.025, 0.025, 0.025))
		var col := Color8(255, 236, 190)
		mote.material_override = VoxelMat.make(col)
		var ang: float = float(i) / 8.0 * TAU
		mote.position = pos + Vector3(cos(ang) * 0.08, 0.02, sin(ang) * 0.08)
		add_child(mote)
		var tw := create_tween()
		tw.tween_property(mote, "position",
			pos + Vector3(cos(ang) * 0.28, 0.06, sin(ang) * 0.28), 0.8)
		tw.tween_callback(mote.queue_free)


func spawn_floating_petal(pos: Vector3) -> void:
	if not quiet_magic_enabled():
		return
	var petal := MeshInstance3D.new()
	petal.mesh = VoxelMat.get_box(Vector3(0.06, 0.012, 0.04))
	petal.material_override = VoxelMat.make(Color8(232, 150, 168))
	var surface := Vector3(pos.x, WATER_HEIGHT - 0.04, pos.z)
	petal.position = clamp_xyz_in_tank(surface, 0.3, 0.02)
	add_child(petal)
	var drift := petal.position + Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.25, 0.25))
	var tw := create_tween()
	tw.tween_property(petal, "position", clamp_xyz_in_tank(drift, 0.3, 0.02), 8.0)
	tw.tween_callback(petal.queue_free)


func _tick_calendar_decor() -> void:
	if _cfg_node == null or not SaveHelpers._flag(_cfg_node.get("calendar_enabled"), false):
		return
	var season: Dictionary = WorldAtmosphere.seasonal_light_for(_cfg_node)
	var season_name: String = String(season.get("name", ""))
	var blackwater: bool = String(_cfg_node.get("environment_preset")) == "blackwater_den"
	if season_name == "autumn" and blackwater and randf() < 0.2:
		var leaf := MeshInstance3D.new()
		leaf.mesh = VoxelMat.get_box(Vector3(0.08, 0.02, 0.05))
		leaf.material_override = VoxelMat.make(Color(0.72, 0.38, 0.16))
		leaf.position = Vector3(randf_range(-TANK_HALF_W, TANK_HALF_W), WATER_HEIGHT + 0.4, randf_range(-0.4, 0.4))
		add_child(leaf)
		var tw := leaf.create_tween()
		tw.tween_property(leaf, "position", leaf.position + Vector3(0.2, -0.8, 0.1), 6.0)
		tw.tween_callback(leaf.queue_free)
	if season_name == "winter" and SaveHelpers._flag(_cfg_node.get("winter_lights"), false) and not has_meta("_winter_lights"):
		set_meta("_winter_lights", true)
		for i in 5:
			var bulb := MeshInstance3D.new()
			bulb.mesh = VoxelMat.get_box(Vector3(0.05, 0.05, 0.05))
			bulb.material_override = VoxelMat.make(Color(1.0, 0.78, 0.35))
			bulb.position = Vector3(lerpf(-1.2, 1.2, float(i) / 4.0), WATER_HEIGHT + 0.9, -TANK_HALF_D * 0.2)
			add_child(bulb)


func _maybe_anniversary() -> void:
	if _cfg_node != null and not SaveHelpers._flag(_cfg_node.get("calendar_enabled"), false):
		return
	if not quiet_magic_enabled() or sim == null or has_meta("_anniversary_shown"):
		return
	var days: float = float(sim.tank_age_s) / WaterChemistry.SIM_DAY_S
	if days < 100.0 or days >= 101.0:
		return
	set_meta("_anniversary_shown", true)
	if sim.has_method("log_story_event"):
		sim.log_story_event("The tank is a hundred days old.")
	var start := Vector3(-TANK_HALF_W * 0.7, WATER_HEIGHT * 0.45, 0.0)
	var mote := MeshInstance3D.new()
	mote.mesh = VoxelMat.get_box(Vector3(0.04, 0.04, 0.04))
	mote.material_override = VoxelMat.make(Color8(255, 214, 140))
	mote.position = start
	add_child(mote)
	var tw := create_tween()
	tw.tween_property(mote, "position", Vector3(TANK_HALF_W * 0.7, start.y, 0.0), 14.0)
	tw.tween_callback(mote.queue_free)


# Called by sim_driver when a waste particle settles. Mulm depth scales with
# tank volume instead of a fixed voxel count.
func add_mulm_voxel(pos: Vector3) -> void:
	if _mulm_voxels.size() >= _mulm_carrying_capacity():
		return
	var container := get_node_or_null("Mulm")
	if container == null:
		return
	# Detritus settling (#12): nudge toward the lower of nearby spots so mulm
	# pools in dug hollows / leaf-litter beds the way real detritus collects in
	# the low points of the bed instead of spreading evenly.
	var corner := Vector3(
		signf(pos.x if absf(pos.x) > 0.05 else 1.0) * TANK_HALF_W * 0.72,
		pos.y,
		signf(pos.z if absf(pos.z) > 0.05 else 1.0) * TANK_HALF_D * 0.72)
	pos = pos.lerp(corner, 0.28)
	var best_y: float = column_surface_y(pos.x, pos.z)
	for off in [Vector3(0.7, 0, 0), Vector3(-0.7, 0, 0), Vector3(0, 0, 0.7), Vector3(0, 0, -0.7)]:
		var sy: float = column_surface_y(pos.x + off.x, pos.z + off.z)
		if sy < best_y - 0.05:
			best_y = sy
			pos = Vector3(pos.x + off.x, pos.y, pos.z + off.z)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.035, 0.16)
	mi.mesh = bm
	var clamped: Vector3 = clamp_xyz_in_tank(
		Vector3(pos.x, column_surface_y(pos.x, pos.z) + 0.05, pos.z), 0.25, 0.08)
	mi.position = clamped
	var corner_dark: float = 0.0
	if not is_inside_tank(clamped.x, clamped.z, 1.2, clamped.y):
		corner_dark = 0.15
	var flow_shade: float = clampf(absf(clamped.x) / maxf(TANK_HALF_W, 0.1), 0.0, 1.0) * 0.08
	var mulm_col := (Color8(72, 54, 34) if randi() % 2 == 0 else Color8(54, 42, 28)).darkened(corner_dark + flow_shade)
	mi.material_override = VoxelMat.make(mulm_col)
	container.add_child(mi)
	_mulm_voxels.append(mi)
	if substrate_grid != null:
		substrate_grid.add_at(
			Vector3(clamped.x, SUBSTRATE_DEPTH, clamped.z), 0.0035)


func add_root_tab(pos: Vector3) -> void:
	# Root tab (#14): a slow-release fertilizer pellet pushed into the bed gives
	# a local nutrient bump so sand / inert-gravel tanks can keep root-feeders
	# alive instead of slowly losing them.
	if substrate_grid == null:
		return
	substrate_grid.add_root_tab_at(Vector3(pos.x, SUBSTRATE_DEPTH, pos.z), 1.4)
	if has_method("spawn_substrate_dust"):
		spawn_substrate_dust(Vector3(pos.x, column_surface_y(pos.x, pos.z), pos.z))


func tint_substrate_cell(x: float, z: float, _color: Color, strength: float) -> void:
	if substrate_grid == null or strength <= 0.001:
		return
	substrate_grid.add_at(Vector3(x, SUBSTRATE_DEPTH, z), 0.001 * strength)


func apply_particle_budget(amount_scale: float) -> void:
	if _visuals != null and _visuals.has_method("apply_ambient_scale"):
		_visuals.apply_ambient_scale(amount_scale)


func begin_screenshot_boost(duration: float = 3.0) -> void:
	if _visuals != null:
		_visuals.begin_screenshot_boost(duration)


func get_water_surface_y() -> float:
	return WATER_HEIGHT


func _film_carrying_capacity() -> int:
	var bloom: float = float(sim.bloom_intensity) if sim != null else 0.0
	var nutrients: float = 0.0
	if substrate_grid != null:
		nutrients = clampf(substrate_grid.total_above_baseline() / 8.0, 0.0, 1.0)
	elif sim != null and sim.substrate != null:
		nutrients = clampf(sim.substrate.total_above_baseline() / 8.0, 0.0, 1.0)
	return maxi(8, int(
		biofilm_progress * 90.0 + bloom * 70.0 + float(_mulm_voxels.size()) * 0.35
		+ nutrients * 45.0 + _tank_volume_proxy() * 0.15))


func _spawn_substrate_film_voxel() -> void:
	if _film_root == null:
		return
	var xz: Vector2 = _sample_substrate_xz(0.22, 0.46)
	if _is_hardscape_occupied(xz.x, xz.y, 0.35):
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.04, 0.22)
	mi.mesh = bm
	mi.position = Vector3(xz.x, column_surface_y(xz.x, xz.y) + 0.08, xz.y)
	var bloom: float = float(sim.bloom_intensity) if sim != null else 0.0
	var col := Color(0.45, 0.62, 0.38, 0.28)
	col = col.lerp(Color(0.62, 0.74, 0.42, 0.36), clampf(bloom, 0.0, 1.0))
	mi.material_override = VoxelMat.make_translucent(col)
	_film_root.add_child(mi)
	_film_voxels.append(mi)


func _maintain_substrate_film(sdt: float) -> void:
	_film_maintain_t = maxf(0.0, _film_maintain_t - sdt)
	if _film_maintain_t > 0.0:
		return
	_film_maintain_t = 1.4
	var target: int = _film_carrying_capacity()
	# Prune excess when the tank clears (post-crash or heavy grazing).
	while _film_voxels.size() > target + 6:
		var old: MeshInstance3D = _film_voxels.pop_back()
		if is_instance_valid(old):
			old.queue_free()
	var deficit: int = target - _film_voxels.size()
	var to_spawn: int = mini(deficit, 4)
	for i in to_spawn:
		_spawn_substrate_film_voxel()


func _maybe_walstad_understory() -> void:
	# Slow carpet + moss recruitment on open substrate — especially bowl rims.
	if plants_root == null or sim == null:
		return
	var plant_n: int = sim.plants.size()
	var density_target: int = maxi(24, int(_tank_volume_proxy() * 0.55))
	if plant_n >= density_target * 2:
		return
	var need_fill: bool = plant_n < int(density_target * 0.72)
	if not need_fill and randf() > 0.35:
		return
	var carpet_ramp: Array = [
		Color8(40, 90, 35), Color8(60, 122, 52), Color8(82, 152, 70),
		Color8(110, 180, 92), Color8(145, 205, 118), Color8(180, 225, 145),
	]
	var cfg: Dictionary = {
		"max_height": _rng.randi_range(3, 7),
		"growth_rate": randf_range(0.24, 0.38),
		"sway_amplitude": 0.05,
		"leaf_form": "needle",
		"leaf_length": 3,
		"max_roots": 3,
	}
	var n_spawn: int = 1 if need_fill else 1
	if TANK_SHAPE == "sphere":
		n_spawn = _rng.randi_range(1, 3)
	for i in n_spawn:
		var xz: Vector2 = _sample_substrate_xz(0.28, 0.52, 0.22)
		if _is_hardscape_occupied(xz.x, xz.y, 0.4):
			continue
		spawn_seedling(
			spawn_position_on_floor(xz.x, xz.y),
			carpet_ramp, _rng.randi_range(1, 4), cfg)


# ---- Microfauna swarm ------------------------------------------------------
# Seeds the tank with N tiny drifting copepod / daphnia-like entities. Called
# once at end of _ready to fill the swarm immediately; _process then keeps
# it topped up via _maintain_microfauna() as individuals age out or get
# pulled into the filter intake.
func _spawn_initial_microfauna(count: int) -> void:
	# The MicrofaunaSwarm self-populates toward its target (fast cold-start fill,
	# then a trickle), so we just seed a visible base + set the target capacity.
	if microfauna_root == null:
		return
	microfauna_root.set_target(count)
	microfauna_root.seed(mini(count, 16))


# Wriggle worms — proportional to current mulm carpet. As mulm accumulates,
# more worms appear. As mulm caps out, the worm count caps too. Aged-out
# worms (via _process in the WriggleWorm script) are auto-replaced here.
func _spawn_one_wriggle() -> void:
	if wriggle_root == null:
		return
	if _mulm_voxels.is_empty():
		return
	# Pick a random existing mulm voxel and place the worm near it.
	var idx: int = randi() % _mulm_voxels.size()
	var anchor: Node3D = _mulm_voxels[idx]
	if not is_instance_valid(anchor):
		return
	var p: Vector3 = anchor.position
	# Small offset so the worm doesn't sit dead-center on the mulm voxel.
	p.x += randf_range(-0.12, 0.12)
	p.z += randf_range(-0.12, 0.12)
	var w := WriggleWorm.new()
	wriggle_root.add_child(w)
	w.sim = sim
	w.substrate_top_y = SUBSTRATE_DEPTH
	w.position = clamp_xyz_in_tank(p, 0.25)


func _library_tiny_life_scalars() -> Dictionary:
	# Tie tiny-life carrying capacity to discovered library traits so
	# microfauna/worm density co-evolves with the current ecosystem's
	# structural complexity.
	if _tiny_life_scalar_ttl > 0.0:
		return _tiny_life_scalar_cache
	_tiny_life_scalar_ttl = 3.0
	var lib := AppServices.species_library()
	if lib == null or not lib.has_method("analyze_organism"):
		_tiny_life_scalar_cache = {"micro": 1.0, "wriggle": 1.0}
		return _tiny_life_scalar_cache
	var fish_a: Dictionary = lib.analyze_organism("fish", true)
	var plant_a: Dictionary = lib.analyze_organism("plant", true)
	var snail_a: Dictionary = lib.analyze_organism("snail", true)
	var pred_p: float = 0.0
	if int(fish_a.get("entry_count", 0)) > 0:
		pred_p = clampf(
			(float(fish_a.get("snail_predator_ratio", 0.0))
				+ float(fish_a.get("shrimp_predator_ratio", 0.0))) * 0.5,
			0.0, 1.0)
	var habitat: float = 0.0
	if int(plant_a.get("entry_count", 0)) > 0:
		var root_score: float = clampf(float(plant_a.get("avg_max_roots", 6.0)) / 12.0, 0.0, 1.0)
		var frond_score: float = clampf(float(plant_a.get("avg_leaf_length", 4.0)) / 10.0, 0.0, 1.0)
		habitat = (root_score + frond_score) * 0.5
	var grazer_complexity: float = 0.0
	if int(snail_a.get("entry_count", 0)) > 0:
		grazer_complexity = clampf(float(snail_a.get("avg_spines", 0.0)) * 0.6
			+ float(snail_a.get("avg_toxin", 0.0)) * 0.4, 0.0, 1.0)
	_tiny_life_scalar_cache = {
		"micro": clampf(0.85 + habitat * 0.28 - pred_p * 0.18, 0.65, 1.35),
		"wriggle": clampf(0.86 + habitat * 0.16 + grazer_complexity * 0.12, 0.65, 1.45),
	}
	return _tiny_life_scalar_cache


# Per-tick maintenance: refills both populations back to their targets. Cheap
# — counts a child list once per refill window, doesn't iterate per entity.
func _maintain_microfauna(sdt: float) -> void:
	_tiny_life_scalar_ttl = maxf(0.0, _tiny_life_scalar_ttl - sdt)
	# The MicrofaunaSwarm refills + manages its own presence in its tick; we just
	# feed it the current target capacity (tank volume / mulm / biofilm / bloom).
	if microfauna_root != null:
		microfauna_root.set_target(microfauna_carrying_capacity())
	_tick_glass_pests(sdt)


var _planaria: Array[MeshInstance3D] = []
var _scuds: Array[MeshInstance3D] = []
var _pest_wait: float = 1.5


func _tick_glass_pests(dt: float) -> void:
	_pest_wait -= dt
	if _pest_wait <= 0.0:
		_pest_wait = 2.5
		_ensure_planaria()
		_ensure_scuds()
	_slide_planaria(dt)
	_dart_scuds(dt)


func _ensure_planaria() -> void:
	var want: int = 2 if _mulm_voxels.size() > 70 or _hardscape_age_days() > 21.0 else 0
	_planaria = _live_meshes(_planaria)
	while _planaria.size() > want:
		var gone: MeshInstance3D = _planaria.pop_back()
		if is_instance_valid(gone):
			gone.queue_free()
	while _planaria.size() < want:
		var worm := MeshInstance3D.new()
		worm.mesh = VoxelMat.get_box(Vector3(0.22, 0.04, 0.1))
		worm.material_override = VoxelMat.make(Color(0.78, 0.74, 0.66))
		var eye_l := MeshInstance3D.new()
		eye_l.mesh = VoxelMat.get_box(Vector3(0.03, 0.03, 0.03))
		eye_l.material_override = VoxelMat.make(Color(0.12, 0.1, 0.08))
		eye_l.position = Vector3(-0.05, 0.02, 0.04)
		worm.add_child(eye_l)
		var eye_r := eye_l.duplicate()
		eye_r.position.x = 0.05
		worm.add_child(eye_r)
		worm.position = Vector3(randf_range(-TANK_HALF_W * 0.6, TANK_HALF_W * 0.6),
			randf_range(SUBSTRATE_DEPTH + 0.8, WATER_HEIGHT * 0.7), TANK_HALF_D - 0.08)
		worm.set_meta("crawl", randf_range(-0.08, 0.08))
		add_child(worm)
		_planaria.append(worm)


func _slide_planaria(dt: float) -> void:
	for worm in _planaria:
		if not is_instance_valid(worm):
			continue
		var crawl: float = float(worm.get_meta("crawl", 0.04))
		worm.position.x += crawl * dt
		if absf(worm.position.x) > TANK_HALF_W * 0.7:
			crawl = -crawl
			worm.set_meta("crawl", crawl)
		worm.rotation.y = 0.15 * sin(Time.get_ticks_msec() * 0.001 + worm.position.x)


func _ensure_scuds() -> void:
	var planted: bool = sim != null and sim.plants.size() > 0
	var want: int = 3 if planted else 0
	_scuds = _live_meshes(_scuds)
	while _scuds.size() > want:
		var gone: MeshInstance3D = _scuds.pop_back()
		if is_instance_valid(gone):
			gone.queue_free()
	while _scuds.size() < want:
		var scud := MeshInstance3D.new()
		scud.mesh = VoxelMat.get_box(Vector3(0.08, 0.035, 0.05))
		scud.material_override = VoxelMat.make(Color(0.55, 0.48, 0.32))
		var tail := MeshInstance3D.new()
		tail.mesh = VoxelMat.get_box(Vector3(0.04, 0.02, 0.03))
		tail.material_override = VoxelMat.make(Color(0.42, 0.36, 0.24))
		tail.position = Vector3(-0.05, 0.01, 0.0)
		tail.rotation.z = 0.6
		scud.add_child(tail)
		var plant: Node = sim.plants[randi() % sim.plants.size()]
		var at: Vector3 = (plant as Node3D).global_position if plant is Node3D else Vector3.ZERO
		scud.position = at + Vector3(randf_range(-0.4, 0.4), randf_range(0.2, 0.8), randf_range(-0.3, 0.3))
		scud.set_meta("dart", randf_range(0.4, 1.4))
		add_child(scud)
		_scuds.append(scud)


func _dart_scuds(dt: float) -> void:
	for scud in _scuds:
		if not is_instance_valid(scud):
			continue
		var wait: float = float(scud.get_meta("dart", 1.0)) - dt
		scud.position.x += sin(Time.get_ticks_msec() * 0.002 + scud.position.z) * dt * 0.02
		if wait > 0.0:
			scud.set_meta("dart", wait)
			continue
		scud.set_meta("dart", randf_range(0.6, 1.8))
		scud.position += Vector3(randf_range(-0.35, 0.35), randf_range(-0.1, 0.15), randf_range(-0.25, 0.25))
		scud.position.x = clampf(scud.position.x, -TANK_HALF_W, TANK_HALF_W)
		scud.position.y = clampf(scud.position.y, SUBSTRATE_DEPTH + 0.15, WATER_HEIGHT - 0.2)
		scud.position.z = clampf(scud.position.z, -TANK_HALF_D, TANK_HALF_D)


func _live_meshes(items: Array[MeshInstance3D]) -> Array[MeshInstance3D]:
	var kept: Array[MeshInstance3D] = []
	for item in items:
		if is_instance_valid(item):
			kept.append(item)
	return kept


func _maintain_wriggle_worms(sdt: float) -> void:
	_wriggle_refill_t = maxf(0.0, _wriggle_refill_t - sdt)
	if _wriggle_refill_t > 0.0:
		return
	_wriggle_refill_t = 1.6
	if wriggle_root == null:
		return
	# Target tracks mulm carpet density — sparse mulm means few worms.
	var target: int = wriggle_carrying_capacity()
	var have: int = wriggle_root.get_child_count()
	var to_spawn: int = mini(target - have, 2)
	for i in to_spawn:
		_spawn_one_wriggle()


# Tubifex patch maintenance. Patches spawn when ammonia / nitrite are
# elevated (poor cycling) and despawn as soon as chemistry clears. Read
# the visual cue: red patches on the substrate = your tank has unprocessed
# nitrogen. Each patch is a small bundle of writhing red worms.
const _TUBIFEX_TARGET_MAX: int = 8
const _TUBIFEX_NH3_TRIGGER: float = 0.40
const _TUBIFEX_NO2_TRIGGER: float = 0.55


func _maintain_tubifex_patches(sdt: float) -> void:
	_tubifex_check_t = maxf(0.0, _tubifex_check_t - sdt)
	if _tubifex_check_t > 0.0:
		return
	_tubifex_check_t = randf_range(3.5, 5.5)
	if tubifex_root == null or sim == null:
		return
	# Reap dead patches from natural aging or fish grazing.
	var to_free: Array = []
	for c in tubifex_root.get_children():
		if c is TubifexPatch and (c as TubifexPatch).is_dead():
			to_free.append(c)
	for c in to_free:
		c.queue_free()
	# Read chemistry — patches only thrive in dirty water.
	var nh3: float = 0.0
	var no2: float = 0.0
	if sim.water_chemistry != null:
		nh3 = float(sim.water_chemistry.ammonia)
		no2 = float(sim.water_chemistry.nitrite)
	var pressure: float = 0.0
	if nh3 > _TUBIFEX_NH3_TRIGGER:
		pressure += (nh3 - _TUBIFEX_NH3_TRIGGER) * 1.8
	if no2 > _TUBIFEX_NO2_TRIGGER:
		pressure += (no2 - _TUBIFEX_NO2_TRIGGER) * 1.4
	pressure = clampf(pressure, 0.0, 1.6)
	var target: int = clampi(int(round(pressure * _TUBIFEX_TARGET_MAX)),
		0, _TUBIFEX_TARGET_MAX)
	# Decay any surplus toward target by marking older patches dead.
	# Reverse iteration so the visibly-oldest (first-spawned) dies first.
	var have: int = tubifex_root.get_child_count()
	if have > target:
		var kill_n: int = mini(have - target, 2)
		var children: Array = tubifex_root.get_children()
		for i in kill_n:
			var p = children[i] if i < children.size() else null
			if p is TubifexPatch:
				(p as TubifexPatch).mark_dead()
	elif have < target:
		# Spawn one patch per cycle so the population grows visibly,
		# not all-at-once.
		var p2 := TubifexPatch.new()
		p2.sim = sim
		var xz: Vector2 = _sample_substrate_xz(0.45, 0.4)
		p2.global_position = spawn_position_on_floor(xz.x, xz.y, 0.05)
		p2.substrate_top_y = SUBSTRATE_DEPTH
		tubifex_root.add_child(p2)


# Mycelium patch maintenance. Patches don't self-spawn (they're emitted
# from death events via spawn_mycelium_patch); the maintenance loop's
# only job is reaping aged-out / fully-grazed patches.
func _maintain_mycelium_patches(sdt: float) -> void:
	_mycelium_check_t = maxf(0.0, _mycelium_check_t - sdt)
	if _mycelium_check_t > 0.0:
		return
	_mycelium_check_t = 6.5
	if mycelium_root == null:
		return
	for c in mycelium_root.get_children():
		if c is MyceliumPatch and (c as MyceliumPatch).is_dead():
			c.queue_free()


# Biofilm patch maintenance. Patches grow on driftwood + rock voxels
# over time, peaking once the tank has matured (~5 sim-minutes), then
# get grazed down by snails / shrimp. Target count tracks the
# `biofilm_progress` value the driftwood-aging system already runs so
# the visible patches line up with the wood's biofilm tint.
const _BIOFILM_TARGET_MAX: int = 14


func _maintain_biofilm_patches(sdt: float) -> void:
	_biofilm_check_t = maxf(0.0, _biofilm_check_t - sdt)
	if _biofilm_check_t > 0.0:
		return
	_biofilm_check_t = randf_range(4.5, 6.5)
	if biofilm_root == null:
		return
	# Reap dead / fully-grazed patches.
	for c in biofilm_root.get_children():
		if c is BiofilmPatch and (c as BiofilmPatch).is_dead():
			c.queue_free()
	# Grow toward target. biofilm_progress is 0..0.65 from the
	# driftwood-aging system; we scale that to a target patch count.
	var target: int = clampi(int(round(
		biofilm_progress / 0.65 * float(_BIOFILM_TARGET_MAX))),
		0, _BIOFILM_TARGET_MAX)
	var have: int = biofilm_root.get_child_count()
	if have < target:
		_spawn_one_biofilm_patch()


func _spawn_one_biofilm_patch() -> void:
	if biofilm_root == null:
		return
	# Pick a host voxel from driftwood OR rock. Driftwood gets ~70 %
	# of patches because real biofilm prefers wood (more organic
	# substrate to colonize).
	var hosts: Array = []
	if randf() < 0.7 and not _driftwood_voxels.is_empty():
		hosts = _driftwood_voxels
	elif not _rock_voxels.is_empty():
		hosts = _rock_voxels
	elif not _driftwood_voxels.is_empty():
		hosts = _driftwood_voxels
	if hosts.is_empty():
		return
	var host: MeshInstance3D = hosts[randi() % hosts.size()]
	if host == null or not is_instance_valid(host):
		return
	# Place the patch on top of the host voxel with a small jitter.
	var p := BiofilmPatch.new()
	p.sim = sim
	biofilm_root.add_child(p)
	p.global_position = host.global_position + Vector3(
		randf_range(-0.08, 0.08),
		host.scale.y * 0.18 + 0.04,
		randf_range(-0.08, 0.08))


# Spawn a mycelium patch at the given world position. Called by fish /
# shrimp / snail death finalizers when a body dissolves on the
# substrate. Returns the new patch (or null if no container).
func spawn_mycelium_patch(at: Vector3) -> Node3D:
	if mycelium_root == null:
		return null
	# Cap so a mass extinction doesn't carpet the floor.
	if mycelium_root.get_child_count() >= 12:
		return null
	# Only ~55% of deaths produce a visible mycelium patch — most
	# decompose cleanly via the shrimp / snail / waste loop.
	if randf() > 0.55:
		return null
	var p := MyceliumPatch.new()
	p.sim = sim
	mycelium_root.add_child(p)
	p.global_position = at
	# Decomposer bloom (#48): a decomposing body enriches the bed and briefly
	# spikes ammonia as bacteria break it down — death visibly feeds the soil
	# and the nitrogen cycle, closing the loop.
	if substrate_grid != null:
		substrate_grid.add_at(Vector3(at.x, SUBSTRATE_DEPTH, at.z), 0.12)
	if sim != null and sim.water_chemistry != null:
		sim.water_chemistry.ammonia = clampf(
			float(sim.water_chemistry.ammonia) + 0.02, 0.0, 2.0)
	return p


# Public entry point for the Adopt panel. Picks a sensible spawn
# position near the top-center (so the new arrival drops in visibly), then
# delegates to the private spawn helper. The adopt_panel.gd panel calls
# this; nothing else does.
var last_spawn_failure: String = ""


func spawn_library_entry(genome: Dictionary, organism_type: String = "") -> bool:
	last_spawn_failure = ""
	if sim == null or fauna_root == null:
		return false
	var otype: String = organism_type
	if otype == "":
		otype = String(genome.get("organism_type", "fish"))
	match otype:
		"fish":
			var g_copy: Dictionary = genome.duplicate(true)
			if TANK_SHAPE == "sphere":
				g_copy["preferred_y_frac"] = randf_range(0.08, 0.92)
			_spawn_fish_at(g_copy, _sample_fish_spawn_pos(g_copy))
			return true
		"shrimp":
			var sh_xz: Vector2 = _sample_substrate_xz(0.45, 0.35)
			_spawn_shrimp_at(genome.duplicate(true), spawn_position_on_floor(sh_xz.x, sh_xz.y, 0.15))
			return true
		"snail":
			var sn_xz: Vector2 = _sample_substrate_xz(0.45, 0.38)
			_spawn_snail_at(genome.duplicate(true), spawn_position_on_floor(sn_xz.x, sn_xz.y, 0.12))
			return true
		"coral":
			return spawn_coral_from_genome(genome.duplicate(true))
		"clam":
			# Drop a custom-designed clam from the creature creator onto
			# the substrate. Reuses the existing clams_root + sim.register_clam
			# path so save/load + tick wiring work transparently.
			if clams_root == null or sim == null:
				return false
			var cxz: Vector2 = _sample_substrate_xz(0.45, 0.40)
			var cpos: Vector3 = spawn_position_on_floor(cxz.x, cxz.y, 0.05)
			if not is_inside_tank_volume(cpos.x, cpos.y, cpos.z, 0.25):
				return false
			var cl_script: Script = load("res://scripts/clam.gd")
			if cl_script == null:
				return false
			var cl: Node = cl_script.new()
			clams_root.add_child(cl)
			cl.global_position = cpos
			cl.init_genome(genome.duplicate(true))
			# Spawn as an adult so the player sees their design immediately.
			cl.maturity = 1
			cl.scale = Vector3.ONE
			sim.register_clam(cl)
			return true
		"plant":
			if genome.get("floating", false):
				return spawn_floating_plant(genome)
			var p_xz: Vector2 = _sample_substrate_xz(0.35, 0.46, 0.45)
			# Forward the entire genome dict as the seed config so all new
			# trait fields (variegation, quilted, wavy_edges, iridescence,
			# red_potential, co2_demand, melt_susceptibility, has_plantlets,
			# is_carpet, whorled_leaves, leaf_size_mult, underside_tone,
			# latin_name, common_name, species_id, is_epiphyte) reach
			# plant.init() without needing per-field plumbing.
			var cfg: Dictionary = PlantGenome.enrich(genome.duplicate(true))
			cfg["generation"] = int(genome.get("generation", 0)) + 1
			if not cfg.has("parent_lineage"):
				cfg["parent_lineage"] = String(genome.get("plant_name", "Library stock"))
			# Library spawns are exact presets — no mutation jitter.
			cfg["no_mutate"] = true
			# Manual placement can use any host in the tank. A random substrate
			# site farther than the propagation radius is not a missing host.
			var spawn_pos: Vector3 = spawn_position_on_floor(p_xz.x, p_xz.y)
			if bool(cfg.get("is_epiphyte", false)):
				# Dual-habit species only attach when a host is near the
				# sampled site; otherwise they root as stems on substrate.
				var dual_stem: bool = RealSpeciesLibrary.allows_stem_habit(cfg)
				var search_r: float = EpiphyteAttachment.MAX_ATTACHMENT_DISTANCE \
					if dual_stem else INF
				var anchor: Vector3 = _find_nearest_hardscape_anchor(spawn_pos, search_r)
				if anchor == Vector3.ZERO:
					if dual_stem:
						cfg["is_epiphyte"] = false
					else:
						last_spawn_failure = tr("Add rock or driftwood before placing this epiphyte.")
						return false
				else:
					spawn_pos = anchor
			var max_h: int = int(cfg.get("max_height", cfg.get("max_h", 12)))
			var col: float = maxf(0.5, WATER_HEIGHT - SUBSTRATE_DEPTH - 0.5)
			cfg["spawn_initial_height"] = maxi(1, mini(max_h,
				int(col / maxf(Plant.VOXEL_SIZE * 1.1, 0.1))))
			spawn_seedling(spawn_pos,
				genome.get("ramp_override", []), int(cfg["generation"]), cfg)
			return true
		_:
			return false


func spawn_adopted_fish(genome: Dictionary) -> void:
	var g: Dictionary = genome.duplicate(true)
	if TANK_SHAPE == "sphere":
		g["preferred_y_frac"] = randf_range(0.1, 0.9)
	_spawn_fish_at(g, _sample_fish_spawn_pos(g))



func _spawn_fish_at(genome: Dictionary, pos: Vector3) -> void:
	var f := Fish.new()
	# Spread initial ages so the founding generation doesn't all die at once.
	# Some are juvenile-fresh, some are nearly senescent. This creates rolling
	# generations from frame zero rather than synchronised crashes.
	var lifespan: float = genome.get("max_age_s", 240.0)
	f.age = randf_range(0.15, 0.65) * lifespan
	# Apex species (e.g. betta) can grow bigger than schooling species but
	# not tank-monster huge.
	if genome.get("species", "") == "betta":
		f.max_growth = 2.0
	# Remap preferred_y + home_y_radius to the actual water column.
	# Species library values were calibrated for the default 5-unit
	# column; in a tall reef tank without this remap every fish would
	# pin to the bottom 1-2 units. Mutates the genome in place so the
	# subsequent init_genome() reads the corrected values.
	_apply_water_column_scale(genome)
	_apply_shape_aware_preferred_y(genome, pos.x, pos.z)
	fauna_root.add_child(f)
	# Size-aware spawn margin. The old fixed 0.35 left big fish (custom
	# library creatures, apex species at growth 2.0) clipping into the
	# glass on spawn because their voxel bodies extend well past the
	# centre. body_margin ≈ half-body-length; a typical fish is ~12
	# voxels long, so 6 × voxel_scale × max_growth covers the
	# silhouette plus a small safety pad.
	var voxel_scale: float = float(genome.get("adult_voxel_scale", 0.18))
	var max_g: float = float(genome.get("max_growth", f.max_growth))
	var body_margin: float = clampf(voxel_scale * 7.5 * max_g, 0.45, 1.6)
	f.global_position = clamp_xyz_in_tank(pos, body_margin)
	# If the position is still uncomfortably close to a wall AND we have
	# the lateral-boundary helper, nudge inward along the inward normal
	# so the body has clearance to swim before the brain can react.
	if has_method("tank_lateral_boundary_info"):
		var info: Dictionary = tank_lateral_boundary_info(f.global_position, 0.0)
		var clearance: float = float(info.get("clearance", 99.0))
		var inward: Vector3 = info.get("inward", Vector3.ZERO)
		if clearance < body_margin and inward.length_squared() > 0.1:
			f.global_position += inward.normalized() * (body_margin - clearance + 0.05)
			f.global_position = clamp_xyz_in_tank(f.global_position, body_margin * 0.9)
		# Bias the random initial heading away from the nearest wall.
		# Fish._ready picks a random theta which could face them straight
		# at a wall — combined with a near-wall spawn position, they'd
		# embed in the glass before the brain's first tick could react.
		# Forcing the X/Z heading to point inward at spawn fixes that.
		if inward.length_squared() > 0.1:
			var current_heading: Vector3 = f.get("heading") if "heading" in f else Vector3.ZERO
			if current_heading.length_squared() < 0.01 \
					or current_heading.dot(inward) < -0.15:
				# Random angle within ±70° of inward to avoid every fish
				# at the same wall facing the exact same direction.
				var inward_xz: Vector3 = Vector3(inward.x, 0.0, inward.z).normalized()
				if inward_xz.length_squared() < 0.5:
					inward_xz = Vector3.FORWARD
				var twist: float = randf_range(-PI * 0.4, PI * 0.4)
				var biased: Vector3 = inward_xz.rotated(Vector3.UP, twist)
				f.set_spawn_heading(biased)
	f.init_genome(genome)
	sim.register_fish(f)
	var mc := AppServices.music_context()
	if mc != null and mc.has_method("on_life_event"):
		mc.on_life_event(f.get_instance_id())


func _spawn_shrimp_at(genome: Dictionary, pos: Vector3) -> void:
	var g: Dictionary = genome.duplicate(true)
	if not g.has("organism_type"):
		g["organism_type"] = "shrimp"
	if not g.has("substrate_top_y"):
		g["substrate_top_y"] = SUBSTRATE_DEPTH
	var sh := Shrimp.new()
	sh.age = float(g.get("max_age_s", 360.0)) * randf_range(0.05, 0.35)
	fauna_root.add_child(sh)
	sh.global_position = clamp_xyz_in_tank(pos, 0.3)
	sh.init_genome(g)
	sim.register_shrimp(sh)


func _spawn_snail_at(genome: Dictionary, pos: Vector3) -> void:
	var sn_root: Node = null
	if sim != null:
		if sim.has_method("ensure_snails_root"):
			sn_root = sim.ensure_snails_root()
		elif sim.snails_root != null and is_instance_valid(sim.snails_root):
			sn_root = sim.snails_root
	if sn_root == null:
		sn_root = _find_snails_container()
	if sn_root == null:
		sim.snails_root = _build_snails()
		sn_root = sim.snails_root
	var sn := Node3D.new()
	sn.set_script(load("res://scripts/snail.gd"))
	var wall_n: Vector3 = Vector3.UP
	var spawn_pos: Vector3 = clamp_xyz_in_tank(pos, 0.32, 0.08)
	if spawn_pos.y > SUBSTRATE_DEPTH + 0.25:
		wall_n = Vector3(0, 0, 1)
		spawn_pos = boundary_point_on_wall(spawn_pos.y, wall_n)
	# Library genomes store colors as [r,g,b,a] arrays (SaveHelpers.color_to_array).
	# Convert back to Color before handing to _configure_snail_node — passing an
	# Array directly would crash the typed `shell_color: Color` field on the
	# snail node ("Trying to assign value of type 'Array' to ... 'Color'").
	var sc_raw: Variant = genome.get("shell_color", Color8(135, 44, 176))
	var shell_c: Color
	if sc_raw is Color:
		shell_c = sc_raw
	elif sc_raw is Array:
		shell_c = SaveHelpers.array_to_color(sc_raw, Color8(135, 44, 176))
	else:
		shell_c = Color8(135, 44, 176)
	_configure_snail_node(sn, spawn_pos, wall_n,
		String(genome.get("shell_shape", "turbo")),
		[shell_c], 0)
	if sn.has_method("apply_genome_metadata"):
		sn.apply_genome_metadata(genome)
	sn_root.add_child(sn)
	_build_snail_body(sn)
	sim.register_snail(sn)


# Reference dimensions the species library was originally tuned against
# (default tank: half-height 8, substrate at ~1.6, water surface at ~6.5,
# water column ~5 units). Any preferred_y / home_y_radius in the library
# is interpreted as if it sits in this column, then re-projected onto
# the actual tank's column.
const _FishDepthBands = preload("res://scripts/fish_depth_bands.gd")
const _REF_SUBSTRATE_Y: float = 1.6
const _REF_COLUMN_HEIGHT: float = 5.0


func _apply_water_column_scale(genome: Dictionary) -> void:
	# Actual water column for this tank (SUBSTRATE_DEPTH .. WATER_HEIGHT).
	# Holistic #081: one definition via FishDepthBands.y_from_frac / frac_from_y.
	var col: float = maxf(1.0, WATER_HEIGHT - SUBSTRATE_DEPTH)

	# Vertical anchor:
	#   preferred_y_frac (0..1) - new key, takes priority. Mixed-morph
	#     reef fish use this to spread across the column. Saves retain it.
	#   preferred_y - legacy absolute Y. Remap as a fraction of the
	#     reference column, then project onto the actual column.
	#   species band (FishDepthBands) - where the species lives when the
	#     genome names no per-fish fraction; the fish lands somewhere inside it.
	var frac: float
	var banded: bool = _FishDepthBands.has_band(genome)
	if genome.has("preferred_y_frac"):
		frac = clampf(float(genome["preferred_y_frac"]), 0.05, 0.95)
	elif banded:
		frac = clampf(_FishDepthBands.centre_frac(genome, _REF_SUBSTRATE_Y, _REF_COLUMN_HEIGHT)
			+ randf_range(-0.6, 0.6) * _FishDepthBands.band_for(genome).y, 0.05, 0.95)
	else:
		var legacy: float = float(genome.get("preferred_y", 3.5))
		frac = clampf((legacy - _REF_SUBSTRATE_Y) / _REF_COLUMN_HEIGHT, 0.05, 0.95)
	genome["preferred_y_frac"] = frac
	# Nominal column Y — refined per-spawn in _apply_shape_aware_preferred_y.
	genome["preferred_y"] = _FishDepthBands.y_from_frac(frac, SUBSTRATE_DEPTH, WATER_HEIGHT)

	# Vertical territory radius:
	#   The library's home_y_radius was 16-25% of the reference column.
	#   Scale by the same factor so taller tanks get larger territories.
	var col_ratio: float = col / _REF_COLUMN_HEIGHT
	if genome.has("home_y_radius"):
		genome["home_y_radius"] = float(genome["home_y_radius"]) * col_ratio
	# A banded species holds its layer: the radius follows the band width.
	elif banded:
		genome["home_y_radius"] = _FishDepthBands.home_y_radius(genome, col)
	# If not set, fish.gd defaults to 0.8 - scale that too via an explicit set.
	else:
		genome["home_y_radius"] = 0.8 * col_ratio
	# Dome bowls taper inward with height — give fish wider vertical roam.
	if TANK_SHAPE == "sphere":
		genome["home_y_radius"] = float(genome.get("home_y_radius", 0.8)) * 1.65
		genome["home_radius"] = float(genome.get("home_radius", 2.5)) * 0.9


func _apply_shape_aware_preferred_y(genome: Dictionary, x: float, z: float) -> void:
	var frac: float = clampf(float(genome.get("preferred_y_frac", 0.5)), 0.05, 0.95)
	var floor_y: float = column_surface_y(x, z)
	genome["preferred_y"] = preferred_y_at(x, z, frac, floor_y)
	var local_col: float = _footprint().local_column_height(x, z, 0.35, floor_y)
	var global_col: float = maxf(1.0, WATER_HEIGHT - SUBSTRATE_DEPTH)
	var local_ratio: float = clampf(local_col / global_col, 0.55, 1.35)
	if genome.has("home_y_radius"):
		genome["home_y_radius"] = float(genome["home_y_radius"]) * local_ratio


func _spawn_initial_shrimp() -> void:
	# Neocaridina-style shrimp. Two color morphs for visual interest.
	var red_genome: Dictionary = {
		"organism_type": "shrimp",
		"species": "shrimp",
		"base_color": Color8(195, 65, 55),    # cherry red
		"accent_color": Color8(245, 220, 200),
		"adult_voxel_scale": 0.11,
		"max_age_s": 360.0,
		"max_speed": 0.85,
		"substrate_top_y": SUBSTRATE_DEPTH,
		"defense_spines": 0.20,
		"toxin_level": 0.15,
		"claw_size": 0.30,
		"body_length_factor": 1.05,
	}
	var amber_genome: Dictionary = {
		"organism_type": "shrimp",
		"species": "shrimp",
		"base_color": Color8(195, 145, 70),   # amber/honey
		"accent_color": Color8(245, 220, 200),
		"adult_voxel_scale": 0.11,
		"max_age_s": 360.0,
		"max_speed": 0.85,
		"substrate_top_y": SUBSTRATE_DEPTH,
		"defense_spines": 0.12,
		"toxin_level": 0.22,
		"claw_size": 0.22,
		"body_length_factor": 0.96,
	}
	# Number from TankConfig preset stocking dict.
	var shrimp_n: int = _stocking_shrimp_count()
	if shrimp_n <= 0:
		return
	var phenotype_mult: float = _initial_phenotype_spread()
	# Roughly 2/3 reds + 1/3 ambers. Start as adults so breeding kicks in soon.
	var red_n: int = int(shrimp_n * 2.0 / 3.0)
	# Flag ~1 in 6 shrimp as freshwater amano-style cleaners so the
	# default tank visibly demonstrates the cleaning symbiosis behavior
	# tier. Cleaners hunt high-stress fish; non-cleaner cherries scavenge
	# detritus. Guaranteed at least one if the colony is large enough.
	# Cast to float for the divide, floor back to int — silences the
	# integer-division precision warning while keeping the intent.
	var cleaner_target: int = maxi(1, int(floor(float(shrimp_n) / 6.0))) if shrimp_n >= 4 else 0
	var cleaner_picked: int = 0
	for i in shrimp_n:
		var g: Dictionary = red_genome.duplicate() if i < red_n else amber_genome.duplicate()
		g["sex"] = i % 2
		g["max_age_s"] += randf_range(-30, 30)
		g["defense_spines"] = clampf(float(g.get("defense_spines", 0.0)) + randf_range(-0.10, 0.16), 0.0, 1.0)
		g["toxin_level"] = clampf(float(g.get("toxin_level", 0.0)) + randf_range(-0.10, 0.14), 0.0, 1.0)
		g["claw_size"] = clampf(
			float(g.get("claw_size", 0.25)) + randf_range(-0.18, 0.24) * phenotype_mult,
			0.0, 1.2)
		g["body_length_factor"] = clampf(
			float(g.get("body_length_factor", 1.0)) + randf_range(-0.20, 0.24) * phenotype_mult,
			0.75, 1.7)
		g["adult_voxel_scale"] = clampf(
			float(g.get("adult_voxel_scale", 0.11)) + randf_range(-0.02, 0.03) * phenotype_mult,
			0.07, 0.24)
		# Founder morph variety: most stay classic neocaridina (caridean), but a
		# minority roll the distinctive freshwater body plans so a colony shows
		# off the expanded architecture and can drift further over generations.
		g["rostrum_length"] = clampf(0.3 + randf_range(-0.15, 0.45) * phenotype_mult, 0.0, 1.5)
		if randf() < 0.35:
			g["pattern_type"] = randi() % 4
		var morph_roll: float = randf()
		if morph_roll < 0.08:
			# Bamboo / wood shrimp — big filter-feeder with fan hands.
			g["filter_fans"] = true
			g["adult_voxel_scale"] = clampf(float(g.get("adult_voxel_scale", 0.11)) * 1.5, 0.07, 0.3)
			g["body_length_factor"] = clampf(float(g.get("body_length_factor", 1.0)) + 0.3, 0.75, 1.7)
			g["base_color"] = Color8(150, 110, 80)
		elif morph_roll < 0.13:
			# Crayfish — long straight body + big claws.
			g["body_shape"] = "lobster"
			g["claw_size"] = clampf(float(g.get("claw_size", 0.3)) + 0.5, 0.0, 1.2)
			g["adult_voxel_scale"] = clampf(float(g.get("adult_voxel_scale", 0.11)) * 1.4, 0.07, 0.3)
			g["base_color"] = Color8(90, 110, 70)
		elif morph_roll < 0.16:
			# Freshwater fiddler-style crab — one oversize claw.
			g["body_shape"] = "crab"
			g["claw_size"] = clampf(float(g.get("claw_size", 0.3)) + 0.4, 0.0, 1.2)
			g["claw_asymmetry"] = randf_range(0.5, 0.9)
			g["accent_color"] = Color8(220, 150, 48)
		elif morph_roll < 0.28:
			g["base_color"] = Color8(28, 72, 176)
			g["accent_color"] = Color8(12, 36, 110)
			g["pattern_type"] = 2
		elif morph_roll < 0.40:
			g["base_color"] = Color8(236, 198, 48)
			g["accent_color"] = Color8(255, 236, 186)
			g["pattern_type"] = 3
		elif morph_roll < 0.52:
			g["base_color"] = Color8(200, 36, 32)
			g["accent_color"] = Color8(246, 246, 242)
			g["pattern_type"] = 1
			g["pattern_intensity"] = 0.92
		elif morph_roll < 0.62:
			g["base_color"] = Color8(214, 218, 208)
			g["accent_color"] = Color8(36, 44, 34)
			g["pattern_type"] = 3
			g["pattern_intensity"] = 0.12
		# Promote a handful to cleaner duty. Spread across the cohort so
		# they don't cluster — every (shrimp_n / cleaner_target)-th index
		# gets the flag.
		if cleaner_target > 0 and cleaner_picked < cleaner_target \
				and (i % maxi(1, int(floor(float(shrimp_n) / float(cleaner_target))))) == 0:
			g["is_cleaner"] = true
			# Cleaner cherries are slightly larger + paler than the
			# scavengers so the player can read them at a glance.
			g["base_color"] = Color8(220, 180, 200)
			g["accent_color"] = Color8(245, 235, 220)
			g["claw_size"] = clampf(float(g.get("claw_size", 0.30)) + 0.18, 0.0, 1.2)
			g["body_length_factor"] = clampf(
				float(g.get("body_length_factor", 1.05)) + 0.10, 0.75, 1.7)
			cleaner_picked += 1
		var sh := Shrimp.new()
		# Spread initial ages so we don't get a synchronised die-off.
		sh.age = g["max_age_s"] * randf_range(0.15, 0.6)
		fauna_root.add_child(sh)
		var sh_xz: Vector2 = _random_xz_in_band(-TANK_HALF_D * 0.7, TANK_HALF_D * 0.7, 0.4)
		sh.global_position = spawn_position_on_floor(sh_xz.x, sh_xz.y, 0.15)
		sh.init_genome(g)
		sim.register_shrimp(sh)
		# Yield every 4 shrimp - each builds ~15 voxels + an egg cluster.
		if (i + 1) % 4 == 0:
			await get_tree().process_frame


func _spawn_marine_shrimp(yield_during: bool = true) -> void:
	# Skunk cleaner shrimp (Lysmata amboinensis) - bright red carapace
	# with a stark white spine stripe and oversize white antennae.
	# Cleaning-station behavior tier in shrimp.gd handles the gameplay.
	var cleaner_genome: Dictionary = {
		"organism_type": "shrimp",
		"species": "shrimp",
		"base_color": Color8(195, 50, 45),       # deep tomato red
		"accent_color": Color8(248, 248, 246),
		"pattern_type": 3,
		"antenna_length_factor": 2.2,
		"adult_voxel_scale": 0.13,                # slightly bigger than cherry
		"max_age_s": 400.0,
		"max_speed": 0.90,
		"substrate_top_y": SUBSTRATE_DEPTH,
		"is_cleaner": true,
		"defense_spines": 0.34,
		"toxin_level": 0.12,
		"claw_size": 0.38,
		"body_length_factor": 1.18,
	}
	var n: int = 6                                  # small cleaning crew
	for i in n:
		var g: Dictionary = cleaner_genome.duplicate()
		g["sex"] = i % 2
		g["max_age_s"] += randf_range(-30, 30)
		g["defense_spines"] = clampf(float(g.get("defense_spines", 0.0)) + randf_range(-0.08, 0.12), 0.0, 1.0)
		g["toxin_level"] = clampf(float(g.get("toxin_level", 0.0)) + randf_range(-0.08, 0.10), 0.0, 1.0)
		g["claw_size"] = clampf(float(g.get("claw_size", 0.38)) + randf_range(-0.10, 0.14), 0.0, 1.2)
		g["body_length_factor"] = clampf(float(g.get("body_length_factor", 1.18)) + randf_range(-0.14, 0.16), 0.75, 1.7)
		# Marine variety: most of the crew stay skunk cleaners (with long
		# antennae + rostrum genes set so they can drift), but a couple roll
		# into bolder reef morphs — a mantis shrimp or a small reef crab.
		var mvar: float = randf()
		if mvar < 0.12:
			g["body_shape"] = "mantis"
			g["is_cleaner"] = false
			g["base_color"] = Color8(60, 180, 120)
			g["accent_color"] = Color8(240, 120, 60)
			g["claw_size"] = clampf(float(g.get("claw_size", 0.38)) + 0.3, 0.0, 1.2)
			g["body_length_factor"] = clampf(float(g.get("body_length_factor", 1.18)) + 0.25, 0.75, 1.7)
			g["pattern_type"] = 2
		elif mvar < 0.20:
			g["body_shape"] = "crab"
			g["is_cleaner"] = false
			g["base_color"] = Color8(200, 90, 70)
			g["claw_size"] = clampf(float(g.get("claw_size", 0.38)) + 0.35, 0.0, 1.2)
			g["claw_asymmetry"] = randf_range(0.3, 0.8)
		else:
			g["antenna_length_factor"] = randf_range(1.4, 2.1)
			g["rostrum_length"] = randf_range(0.4, 0.9)
		var sh := Shrimp.new()
		sh.age = g["max_age_s"] * randf_range(0.15, 0.6)
		fauna_root.add_child(sh)
		var sh_xz: Vector2 = _random_xz_in_band(
			-TANK_HALF_D * 0.7, TANK_HALF_D * 0.7, 0.4)
		sh.global_position = spawn_position_on_floor(sh_xz.x, sh_xz.y, 0.15)
		sh.init_genome(g)
		sim.register_shrimp(sh)
		if yield_during and (i + 1) % 3 == 0:
			await get_tree().process_frame


func _seed_nutrient_hotspots() -> void:
	# Uneven fertility so plants patch and spread like a real soil cap.
	var n_spots: int = 8 if TANK_SHAPE == "sphere" else 5
	for i in n_spots:
		var edge: float = 0.48 if TANK_SHAPE == "sphere" else 0.0
		var hs_xz: Vector2 = _sample_substrate_xz(0.35, edge)
		substrate_grid.add_at(Vector3(hs_xz.x, SUBSTRATE_DEPTH, hs_xz.y), randf_range(1.2, 2.0))


# ---- Narrow public World APIs (Item 35) ----

func vessel_style() -> float:
	return _vessel_style()


func focal_side() -> int:
	return _focal_side()


func hardscape_age_days() -> float:
	return _hardscape_age_days()


func pop_cap(kind: String, soft: int) -> int:
	return _pop_cap(kind, soft)


func tick_topdown_surface(sdt: float) -> void:
	_tick_topdown_surface(sdt)


func respawn_extinct_fauna() -> void:
	_respawn_extinct_fauna()
