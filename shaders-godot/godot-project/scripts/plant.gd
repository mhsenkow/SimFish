# A single growing plant (one stem/blade).
#
# Each plant owns a chain of voxels stacked vertically. It grows over time when
# given access to nutrients from the substrate grid below it. Fish can nibble
# the top of the plant, removing voxels and gaining food. If a plant is reduced
# to 0 voxels, it dies (queues itself for removal).
#
# === Realism systems ===
#   Leaf shapes    — multi-voxel leaves per form type (paddle/ribbon/lance/needle)
#   Root system    — visible root voxels anchoring into substrate
#   Nutrient health — deficiency symptoms (yellowing, pinholes, melting)
#   Pearling       — O2 bubbles on healthy leaves in bright light
#   Flowering      — bud → open → seed pod → seed release lifecycle
#   Canopy cycle   — emergent stems stop at water surface, flower, seed,
#                    senesce (monocarpic) or reflower (perennial)
#   Decay          — gradual browning, leaf detachment, crypt melt
#   Flow response  — asymmetric bending, leaf flutter

extends Node3D
class_name Plant

const PLANT_RAMP: Array[Color] = [
	Color8(18, 40, 38),
	Color8(26, 56, 42),
	Color8(40, 84, 46),
	Color8(62, 118, 48),
	Color8(96, 154, 52),
	Color8(150, 184, 68),
]
const VOXEL_SIZE: float = 0.32
# Sit the bloom on the tip face so the pedicel nests inside the last stem
# voxel. A shallower nest left a visible air gap and read as a floating cube.
const FLOWER_TIP_NEST: float = VOXEL_SIZE * 0.46

# Stress palette for nutrient deficiency (yellowing / browning).
const STRESS_RAMP: Array[Color] = [
	Color8(140, 160, 60),   # slight chlorosis
	Color8(180, 170, 50),   # yellow
	Color8(190, 150, 70),   # yellow-brown
	Color8(160, 110, 60),   # brown
	Color8(120, 80, 45),    # dead brown
]

# Optional per-species ramp override. World assigns this before init() so each
# species reads a different color band.
var ramp_override: Array = []

# Per-plant params (set on spawn).
var max_height: int = 22
var growth_rate: float = 0.18  # voxels per second at saturated nutrients
var nutrient_demand: float = 0.05  # nutrients consumed per voxel grown
var sway_amplitude: float = 0.25

# Leaf form type: determines which LeafShapes builder is used.
# "column"     = legacy 1-voxel stacking (backward compat)
# "paddle"     = rosette leaves (Crypts, Swords)
# "ribbon"     = blade leaves (Vallisneria)
# "lance"      = stem plant paired leaves (Ludwigia, Rotala)
# "needle"     = carpet grasses (Eleocharis)
# "spade"      = broad rounded spade (Anubias barteri)
# "cordate"    = heart shape (Red Root Floater)
# "pinnate"    = fern-divided (Hygrophila pinnatifida, Bolbitis)
# "starburst"  = radial rosette (Eriocaulon, Blyxa)
# "four_leaf"  = Marsilea clover
# "fingered"   = branched-tip lance (Java Fern Windelov, Trident)
# "downy"      = short-internode 4-whorl stem cushion (Pogostemon helferi)
# "round"      = circular pad (lily pads)
# "lotus"      = mid-column red-brown arrow pads (tiger lotus)
# "lobed"      = irregular Java Fern broad blades
var leaf_form: String = "column"
# How many voxels make up each leaf structure.
var leaf_length: int = 4
# Uniform scale modifier for leaf builders (1.0 = default; <1 smaller, >1 bigger).
# Lets a Bucephalandra mini and a Bucephalandra brownie share leaf_form but
# read as different scales.
var leaf_size_mult: float = 1.0

# ---- Textural modifiers (read by leaf builders) ----
# variegation: per-voxel chance of rendering white/cream (Anubias Stardust,
#   Pinto, variegated mosses). 0..1.
# quilted: small per-voxel vertical jitter — reads as hammered/bullate texture
#   (Anubias coffeefolia, Crypt balansae).
# wavy_edges: sine-offset along leaf width (Crypt wendtii ruffled, Buce
#   wavy green).
# iridescence: shader param 0..1 — view-angle-dependent blue/purple sheen
#   for Bucephalandra. Threaded through to foliage_mm shader via material.
# underside_tone: optional Color rendered at the leaf-tip extreme — used as
#   a venation / under-leaf tint slot. Null = ignored.
var variegation: float = 0.0
var quilted: bool = false
var wavy_edges: bool = false
var iridescence: float = 0.0
var underside_tone: Variant = null

# ---- Behavioral traits (driven by new mechanics layered on top) ----
# red_potential: 0..1, how much a plant shifts toward red/purple under
#   strong light + low nitrogen. Rotala H'ra ~1.0, Anubias ~0.0.
# co2_demand: 0..1, plant's preferred CO2 level. Higher demand = penalty
#   to growth + color when the tank's CO2 dosing is low; reward when high.
# melt_susceptibility: 0..1, Crypt-melt likelihood per chemistry crash.
# has_plantlets: when true, mature leaves randomly spawn baby plantlets
#   (Java fern + Echinodorus signature).
# is_carpet: true for carpet species — multi-runner spread + flat habit.
# whorled_leaves: stem-plant leaves emerge in whorls/pairs (Rotala) vs
#   single-side alternate (Ludwigia).
var red_potential: float = 0.0
var co2_demand: float = 0.3
var melt_susceptibility: float = 0.0
var has_plantlets: bool = false
var is_carpet: bool = false
var whorled_leaves: bool = false

# ---- Plants v2 genome traits ----
var palatability: float = 0.65
var leaf_thickness: float = 0.5
var temp_opt: float = 0.55
var allelopathy_strength: float = 0.0
var allelopathy_family: String = ""
var allelopathy_resistance: float = 0.0
var emersed_leaf_form: String = ""
var dormancy_type: String = PlantGenome.DORMANCY_NONE
var repro_mode: String = PlantGenome.REPRO_SEED
var asymmetry_seed: int = 0
# Leaf arrangement around the stem — see _phyllotaxis_yaw(). Left empty in the
# genome means "derive from the other traits" (whorled_leaves -> whorled,
# otherwise the golden-angle spiral that most stem plants use).
var phyllotaxis: String = ""
var whorl_count: int = 3
var ls_angle: float = 35.0
var ls_ratio: float = 0.72
var ls_depth: int = 2
var etiolation_sensitivity: float = 0.0
var auxin_dominance: float = 0.0
# Architecture substrate (PA-A01/A02). Zero-effect until habit / spacing /
# branching consumers read them; enrich() derives growth_habit when empty.
var growth_habit: String = ""
var sympodial: bool = false
var internode_len: float = 1.0
var branch_prob: float = 0.0
var twist_per_node: float = 0.0
# PA-C05 / A25 — species gains on shipped tropism desire (1.0 = unchanged).
var tropism_up_w: float = 1.0
var tropism_light_w: float = 1.0
var tropism_flow_w: float = 1.0
# I47 / A19 — Walstad succession roles (seed-bank bias). Enrich fills from
# guild when library leaves the -1 sentinel.
var succession_stage: float = 0.5
var disturbance_affinity: float = 0.5
# PA-B08 — Vallisneria corkscrew amplitude; -1 keeps form default.
var blade_twist_turns: float = -1.0
# PA-B08 — runner burial policy (none/surface/buried/peer_link).
var stolon_habit: String = ""
# PA-B09 / A09 — moss|fern hard class ("" until enrich). Never uses PlantSkeleton.
var architecture_class: String = ""
var moss_habit: String = ""
var vascular_transport_rate: float = 0.0
var growth_curve_establishment: float = 1.0
var growth_curve_acceleration: float = 0.0
var growth_curve_plateau: float = 1.0
var juvenile_leaf_form: String = ""
var adult_leaf_form: String = ""
var heteroblasty_node: int = 0
var _heteroblasty_adult: bool = false
# Marsilea leaflet plasticity (I08.1 / I28). 0 = default clover (4 lobes).
var leaflet_count: int = 0
var juvenile_leaflet_count: int = 0
var emersed_leaflet_count: int = 0
var reiteration_loss_threshold: float = 0.0
var reiteration_capacity: int = 0
var _reiterations_used: int = 0
var _reiteration_pending_node: int = -1
var _damage_episode_active: bool = false
var _peak_biomass: int = 0
var root_foraging: float = 0.0
var bulb_photoperiod_min: float = -1.0
var bulb_photoperiod_max: float = -1.0
var bulb_temp_min: float = -1.0
var bulb_temp_max: float = -1.0
var bulb_max_dormancy_s: float = 0.0
var _internode_extension_y: float = 0.0
var _auxin_by_node: PackedFloat32Array = PackedFloat32Array()
var _auxin_rebuild_count: int = 0
# PA-B01 — count of sympodial article handoffs (smoke / diagnostics).
var _sympodial_handoff_count: int = 0
# Local auxin at or above this fraction of dominance keeps a bud dormant.
const AUXIN_LATERAL_GATE_FRAC: float = 0.22
const AUXIN_LATERAL_GATE_MIN: float = 0.12
var _root_reserve: float = 0.0
var _shoot_reserve: float = 0.0
const RESOURCE_RESERVOIR_CAP: float = 0.6
var _submersed_leaf_form: String = ""
var _submersed_leaflet_count: int = 0
var plant_age_s: float = 0.0
var _starch: float = 0.35
var _light_avg: float = 0.5
var _grazing_pressure: float = 0.0
var _lifetime_grazing_pressure: float = 0.0
var _heritable_palatability: float = 0.65
var _pollen_ready: bool = false
var _pollination_cooldown_s: float = 0.0
const POLLINATION_RADIUS: float = 3.0
const POLLINATION_COOLDOWN_S: float = 45.0
const MAX_POLLINATION_CANDIDATES: int = 16
var _heterophylly_applied: bool = false
# Circumnutation (#5): growing tips trace a slow circle over minutes. Seeded
# per-plant so a bed of stems doesn't nod in lockstep.
var _circumnutation_phase: float = randf() * TAU
var _flow_stress_timer: float = 0.0
var _flow_height_fraction: float = 0.0
var _dormant_timer: float = 0.0
var _bulb_buried: bool = false
var _leaf_states: Array = []  # parallel to _leaf_groups: Dictionary per leaf
var _visual_tick_t: float = 0.0
const AGE_SENESCENCE_S: float = 180.0
const TRANSPLANT_MELT_AGE_S: float = 30.0

# Naturalism #41 — per-leaf lifecycle. Bud → expand → mature → senesce → shed.
# Ages are sim-seconds; real aquatic leaves last days–weeks, compressed here so
# a watching player sees turnover within a session.
enum LeafPhase { BUD, EXPANDING, MATURE, SENESCENT, SHED }
const LEAF_EXPAND_S: float = 8.0
const LEAF_MATURE_S: float = 95.0
const LEAF_SENESCE_S: float = 28.0
const _SENESCE_TIP_COLOR: Color = Color(0.55, 0.48, 0.22)

# Naturalism #1 — persistent desire direction for new voxel placement.
# Combines phototropism (lamp), gravitropism (up), and flow lean. Refreshed
# a few times a second; placement samples the xz of this vector.
var _tropism: Vector3 = Vector3.UP
var _tropism_refresh_t: float = 0.0
const TROPISM_REFRESH_S: float = 0.45

# Articulated stem chain (PlantSkeleton) for base-Plant stem species: node
# placement, apical dominance, surface trailing, phototropic bow and the
# GPU chain-sway parameters. Rosettes/ribbons/carpets keep the legacy path.
var skeleton: PlantSkeleton = PlantSkeleton.new()
var _is_stem_skeleton: bool = false
# World-space chain motion (sway/flow lean/brush) - stems and strap blades.
var _chain_motion: bool = false
# Basal rosette (crypts / swords): leaves radiate from one crown.
var _is_rosette: bool = false
var _pending_axillary: Array[int] = []
# Stem handles that are NOT on the vertical main axis (trailing internodes,
# side shoots). Keyed by handle so skeleton sync can ignore them.
var _aux_handles: Dictionary = {}
var _trail_handles: Array = []
var _trail_progress: float = 0.0
var _flow_lean: Vector2 = Vector2.ZERO
var _chain_bend_pushed: Vector2 = Vector2(INF, INF)
var _skeleton_motion_ticks: int = 0
var _rosette_runner_armed: bool = false
const YOUTH_TINT_S: float = 26.0

# Latin + common name (set by real-species library, "" for emergent plants
# which fall back to plant_name's auto-generated handle).
var latin_name: String = ""
var common_name: String = ""
# Real-species library key (matches RealSpeciesLibrary entry id), or "" when
# the plant was emergent / hand-tuned.
var species_id: String = ""

# ---- Perf: cached substrate boost ----
# Computed once at init from TankConfig.substrate_type. Substrate doesn't
# change without scene reload so polling it every tick × 100 plants × 10 Hz
# was 1000 wasted lookups/sec. 1.0 = neutral, 1.20 = aquasoil boost for
# heavy feeders, 0.80 = sand penalty.
var _substrate_boost: float = 1.0
# Throttle the crypt-melt chemistry check — water chemistry doesn't crash
# in a single tick, checking once every 5 sec is plenty.
var _melt_check_t: float = 0.0
const MELT_CHECK_PERIOD: float = 5.0

# ---- Emersed → submersed transition ----
# Real aquarium plants ship in their EMERSED (above-water) form — bigger,
# glossier, slightly warmer-colored leaves. Once submerged they spend the
# first ~minute of game time melting their emersed leaves off and growing
# their submersed form. We approximate by: applying a +15% leaf_size_mult
# and a warmer-ramp shift while _emersed_remaining > 0, then linearly
# fading back to genome values as the timer drains.
const EMERSED_DURATION_S: float = 60.0
var _emersed_remaining: float = EMERSED_DURATION_S

var current_height: int = 0
var growth_progress: float = 0.0
var _growth_load_hold_s: float = 0.0
# Stable handles for structural stem voxels. They retain the old individually
# addressable semantics without retaining one MeshInstance3D per segment.
var voxels: Array[VoxelBatch.Handle] = []
var has_flower: bool = false
var has_emerged: bool = false   # true once tip has reached the water surface
var bloom_voxels: Array[MeshInstance3D] = []
var seed_timer: float = 0.0
# PA-D05 / #406 — spore mist cooldown for moss + fertile ferns.
var _spore_mist_cooldown: float = 0.0
const SPORE_MIST_MIN_AGE_S: float = 90.0
const SPORE_MIST_COOLDOWN_S: float = 48.0
const MOSS_TRIM_DENSIFY_BOOST: float = 2.7

# Epiphyte: plant anchors to a host (driftwood, rock) rather than the
# substrate. Skips root growth, doesn't draw nutrients from the substrate
# grid, and gets a modest fixed nutrient_mult (water-column micros). Set
# by world.gd at spawn for moss / java fern style species.
var is_epiphyte: bool = false
const EPIPHYTE_NUTRIENT_MULT: float = 0.55

# Trim-response branching: when fish nibble a stem voxel, we record the
# cut height. The next growth tick sprouts a small side shoot from that
# node — real plant response to grazing (apical dominance lost → lateral
# buds activate). Cleared once the side shoot is placed so each cut
# produces one branch, not an endless cascade.
var _pending_trim_nodes: Array[int] = []
const MAX_PENDING_TRIM_NODES: int = 4
var _trim_recoil_t: float = 0.0
var _trim_regrowth_boost: float = 0.0

# Canopy life cycle: vegetative growth stops at the water surface, then
# flower/seed/senescence closes the Walstad nutrient loop.
enum LifePhase { VEGETATIVE, CANOPY, SENESCENT, DORMANT_BULB }
var life_phase: int = LifePhase.VEGETATIVE
var emergent_growth: bool = true   # tall stems/corals stop at water_surface_y
# Ribbon blades (vallisneria, cattail) do not stop at the waterline - they
# bend there and keep running along the surface. _apply_canopy_layover has
# always known how to draw that; what stopped it happening is that entering
# the canopy froze max_height at whatever height the tip had reached, so
# there was never any surplus blade to lay down. A pooling plant enters the
# canopy (for the bend, the meniscus break, flowering) but keeps growing to
# the max_height it was given.
var surface_pooling: bool = false
var uses_flowering: bool = true    # corals override to false (planula instead)
var monocarpic: bool = false       # die after one reproductive cycle
var _canopy_timer: float = 0.0
## Infinite meniscus bob — must be killed before stem voxels are freed, or Godot
## reports "Infinite loop detected" when the PropertyTweener target vanishes.
var _canopy_bob_tween: Tween = null
var _canopy_bob_amp: float = 0.0
var _seeds_cast_this_cycle: int = 0
const MAX_SEEDS_PER_CYCLE: int = 3
const SEED_SITE_NUTRIENT_MIN: float = 0.08  # above SubstrateGrid baseline
const SURFACE_MARGIN: float = 0.15
@warning_ignore("unused_private_class_variable")
var _flower_voxel: MeshInstance3D = null
var _phase: float = 0.0
var _t: float = 0.0
var _world_pos: Vector3 = Vector3.ZERO
# Transient bend (radians) from a fish brushing past; springs back in tick().
var _brush_bend: Vector2 = Vector2.ZERO
var _brush_bend_vel: Vector2 = Vector2.ZERO
# Last-tick growth diagnostics — surfaced by tap-a-plant inspector (#21).
var _growth_diag: Dictionary = {}
var _stem_limit_history: PackedByteArray = PackedByteArray()
const LIMIT_FACTOR_NAMES: Array[String] = [
	"balanced", "light", "nutrient", "co2", "starch", "temperature", "transport",
]
var _gust_tilt: Vector2 = Vector2.ZERO
var _mood_pulse_t: float = 0.0
var _height_ghost_y: float = -1.0
var _trim_scars: Array = []
var _height_ghost_timer: float = 0.0
var _height_ghost_marker: MeshInstance3D = null
var _root_bubble_t: float = 0.0
var _detritus_fleck_nodes: Array[MeshInstance3D] = []
const GROWTH_FLOOR: float = 0.022
const MIN_HEALTH_FOR_FLOOR: float = 0.4


# Called by a passing fish to deflect the plant. world_dir is the fish's
# horizontal travel direction; amount scales with its speed/size.
func brush(world_dir: Vector3, amount: float) -> void:
	if amount <= 0.0 or not world_dir.is_finite():
		return
	wake_plant("contact")
	var add := Vector2(world_dir.x, world_dir.z).limit_length(1.0) * clampf(amount, 0.0, 0.72)
	_brush_bend = (_brush_bend + add).limit_length(0.55)
	if amount > 0.22 and _health_smooth > 0.55 and randf() < 0.35:
		_release_brush_bubbles()
# Surface for "emerged"/seeding check. Set by world.gd from WATER_HEIGHT
# at spawn so plant.gd doesn't need to know world geometry constants.
var water_surface_y: float = 6.5
var generation: int = 0
var plant_name: String = ""
var parent_lineage: String = "Founders"
var _parent_keys: Array = []

# ---- Root system ----
var root_voxels: Array[VoxelBatch.Handle] = []
var _root_batch: VoxelBatch = null
var _root_count: int = 0
var _max_roots: int = 5
var _root_growth_counter: int = 0  # grows one root per N stem voxels

# ---- Health & nutrient response ----
var health: float = 1.0  # 1.0 = thriving, 0.0 = dying
var _health_smooth: float = 1.0  # low-pass filtered for visual changes
var _starvation_timer: float = 0.0

# ---- Shade competition ----
# Refreshed every few seconds (not per-tick — the answer changes slowly
# and a per-tick neighbor scan would be O(plants²) hot path). Cached
# value is multiplied into nutrient_mult so a shaded plant grows slower
# without needing a separate growth_rate field. 1.0 = full sun, <1.0 =
# shaded by a taller neighbor within SHADE_RADIUS.
var _shade_mult: float = 1.0
var _shade_check_t: float = 0.0
var _floater_shade_melt_t: float = 0.0
const SHADE_RADIUS: float = 1.4
const SHADE_HEIGHT_DELTA: int = 2  # neighbor must be at least this much taller
const SHADE_PENALTY: float = 0.55  # multiplier on nutrient_mult when shaded

# ---- Deficiency tinting ----
# Refreshed every 2.5-4 s. Grounded in the root cell's pore-water channels.
var _deficiency_check_t: float = 0.0
var _deficiency_active: String = ""  # "", "co2", "iron", "nitrogen", "potassium"
var _pinhole_handles: Array = []
var _recovery_flush: bool = false
# Crypt heart recovery (PA-C04 / A03.4): after severe trim or melt exit,
# force ovate/juvenile leaf form for a short flush before adult form resumes.
var _recovery_leaf_form: String = ""
var _recovery_leaves_remaining: int = 0
const CRYPTO_RECOVERY_LEAF_COUNT: int = 3
var _co2_upright: float = 0.0
var _tab_halo_done: bool = false
var _root_iron_available: float = SubstrateGrid.IRON_LEGACY_DEFAULT
var _root_co2_available: float = SubstrateGrid.CO2_LEGACY_DEFAULT
var _has_pinholes: bool = false

# ---- Flowering lifecycle ----
enum FlowerStage { NONE, BUD, OPENING, MATURE, SEED_POD, RELEASING }
var flower_stage: int = FlowerStage.NONE
var _flower_timer: float = 0.0
var _flower_open_frac: float = 0.0
var _flower_node: Node3D = null
var _flower_silhouette: String = "default"
var _flower_petal_color: Color = Color.WHITE
var _flower_center_color: Color = Color.YELLOW

# ---- Decay state ----
var is_dying: bool = false
var _decay_timer: float = 0.0
var _melt_active: bool = false  # crypt melt in progress
var _melt_regrow_timer: float = 0.0
var _melt_shed_t: float = 0.0
var _melt_shed_complete: bool = false
var _melt_pose_cache: Array = []
var _melt_visual_applied: float = -1.0
var _melt_cycled: bool = false  # one-shot detritus+ammonia shed per melt (#57)
var _pre_melt_height: int = 0
# Crypt melt scheduling — when chemistry crashes / replant happens, the
# susceptible plant enters MELTING phase: leaves drop over MELT_SHED_S,
# then regrow over MELT_REGROW_S. Once per real-world crash event, gated
# on melt_susceptibility (set per species in real_species_library.gd).
const MELT_SHED_S: float = 30.0
const MELT_REGROW_S: float = 240.0
const MELT_TRIGGER_AMMONIA: float = 1.2
const MELT_TRIGGER_STRESS: float = 0.9
# Set true after the plant has finished its first melt — we don't melt
# twice from the same chemistry event, only re-trigger after a clear period.
var _last_melt_unix: int = 0
const MELT_REARM_S: int = 300
static var _melt_cluster_times: Array = []
static var _melt_wave_headline_unix: int = 0

# ---- Pearling particles ----
var _pearling_particles: GPUParticles3D = null
var _pearl_hold_left: float = 0.0
var _pearl_sfx_cd: float = 0.0
var _pearling_active: bool = false
var _pearling_eligible: bool = false
var _pearling_opacity: float = 0.18
var _pearling_strength: float = 1.0
var _pearling_host: VoxelBatch.Handle = null
var _pearling_host_restore: Color = Color.WHITE
var _pearling_detach_t: float = 0.0
var _pearling_highlight_t: float = 0.0
var _pearl_hold_dot: MeshInstance3D = null
static var _shared_pearling_material: ParticleProcessMaterial = null
static var _shared_pearling_mesh: SphereMesh = null
static var _shared_pearling_mesh_medium: SphereMesh = null
static var _shared_pearl_hold_mesh: SphereMesh = null


static func shutdown_static_caches() -> void:
	_shared_pearling_material = null
	_shared_pearling_mesh = null
	_shared_pearling_mesh_medium = null
	_shared_pearl_hold_mesh = null

# ---- Leaf structure tracking ----
# Leaf voxels render through a single per-plant MultiMesh (one draw call for all
# of a plant's leaves) instead of one MeshInstance3D node each. _leaf_groups
# holds, per leaf/accessory, the list of VoxelBatch handles that make it up, so
# a whole leaf can be shed/decayed as a unit. _leaf_ages stays parallel.
var _foliage_batch: VoxelBatch = null
var _foliage_mat: ShaderMaterial = null
var _stem_batch: VoxelBatch = null
var _stem_mat: ShaderMaterial = null
var _senescence_batch: VoxelBatch = null
var _senescence_mat: ShaderMaterial = null
var _blush_last_sss: float = -1.0
var _blush_last_vibrancy: float = -1.0
const PLANT_LOD_BASE_RANGE: float = 52.0
const PLANT_LOD_HEIGHT_BONUS_MAX: float = 12.0
const PLANT_LOD_FADE_MARGIN: float = 4.0
var _leaf_groups: Array = []        # Array[Array[VoxelBatch.Handle]]
var _leaf_ages: Array[float] = []  # birth time per leaf for aging
var _crown_density_cells: Dictionary = {}
const CROWN_DENSITY_CELL_CAP: int = 512
const LEAF_BAKE_DEFER_THRESHOLD: int = 16
const LEAF_BAKE_CHUNK_SIZE: int = 12
const STATIC_SLEEP_AFTER_S: float = 5.0
const STATIC_SLEEP_CHEMISTRY_S: float = 2.0
var _static_sleeping: bool = false
var _static_sleep_stable_s: float = 0.0
var _static_sleep_accum_s: float = 0.0
var _static_sleep_dirty: bool = true
var _static_sleep_env_signature: int = 0
var _leaf_lod_reduced: bool = false
var _leaf_lod_hidden: Array[VoxelBatch.Handle] = []
# Last wilt level we wrote into the leaf-tip handles. Tracked so the
# per-tick wilt pass only touches the multimesh when health has moved
# noticeably — repaint cost stays near-zero when nothing's changing.
var _wilt_applied: float = 0.0
# Subclasses (SpiralPlant) still use a node-based leaf model and reference this;
# base Plant leaves go through _leaf_groups / the foliage MultiMesh instead.
var _leaf_nodes: Array[Node3D] = []


func _exit_tree() -> void:
	if _root_batch != null:
		_root_batch.dispose()
		_root_batch = null
	if _foliage_batch != null:
		_foliage_batch.dispose()
		_foliage_batch = null
	if _stem_batch != null:
		_stem_batch.dispose()
		_stem_batch = null
	if _runner_batch != null:
		_runner_batch.dispose()
		_runner_batch = null
	if _senescence_batch != null:
		_senescence_batch.dispose()
		_senescence_batch = null


# ---- Runner propagation ----
# Vegetative spread (stolons). Ribbon-form plants (Vallisneria) periodically
# send out a horizontal runner along the substrate; the runner grows over a
# few seconds as a thin chain of voxels, then spawns a daughter plant at
# its tip. Real Walstad mechanism for low-light ribbon plants - they
# colonize floor space without needing to flower.
var _runner_target: Vector3 = Vector3.ZERO
var _runner_origin: Vector3 = Vector3.ZERO  # plant-local start of the chain
var _runner_active: bool = false
var _runner_progress: float = 0.0           # episode beat (maps onto arch segs)
var _runner_handles: Array = []             # VoxelBatch.Handle stolon segments
var _runner_cooldown: float = 0.0            # ticks down to 0 then a runner can start
# PA-B06 — batched arched runners (A47: no MeshInstance3D per segment).
var _runner_batch: VoxelBatch = null
var _runner_mat: ShaderMaterial = null
var _runner_segment_descs: Array = []
var _runner_tip_descs: Array = []
# VISUAL_TRUTH #273 — crown-to-crown links share `_runner_batch`.
var _carpet_stolon_handles: Array = []
var _carpet_stolon_peers: Array[int] = []
const RUNNER_VOXEL_COUNT: int = 6
const RUNNER_SEGMENT_TIME: float = 0.6        # seconds per voxel placed
const RUNNER_COOLDOWN_MIN: float = 120.0
const RUNNER_COOLDOWN_MAX: float = 240.0
const RUNNER_DISTANCE_MIN: float = 1.4
const RUNNER_DISTANCE_MAX: float = 2.1

# VISUAL_TRUTH #298 — rare fern plantlet detach + slow flow drift (reduced-motion gated).
var _plantlet_drift_motes: Array = []
var _plantlet_drift_cooldown: float = 0.0
const PLANTLET_DRIFT_COOLDOWN_MIN_S: float = 200.0
const PLANTLET_DRIFT_COOLDOWN_MAX_S: float = 380.0
const PLANTLET_DRIFT_MAX_S: float = 28.0
# PA-D04 / NATURALISM #649/#650 — age-gated sori → tip plantlets on old fronds.
const FERN_SORI_AGE_S: float = 48.0
const FERN_PLANTLET_AGE_S: float = 72.0
const FERN_SORI_DOTS: int = 3


func get_plant_genome() -> Dictionary:
	_ensure_plant_named()
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var g: Dictionary = PlantGenome.from_plant(self)
	g["organism_type"] = "plant"
	g["species"] = _save_kind()
	g["ramp_override"] = ramp.duplicate()
	return g


func _ensure_plant_named() -> void:
	if plant_name != "":
		return
	var forms: Dictionary = {
		"column": "Stem",
		"paddle": "Rosette",
		"ribbon": "Blade",
		"lance": "Sprig",
		"needle": "Carpet",
	}
	var base: String = forms.get(leaf_form, "Plant")
	plant_name = "%s %d" % [base, randi() % 900 + 100]


func init(initial_height: int = 1, params: Dictionary = {}) -> void:
	var enriched: Dictionary = PlantGenome.enrich(params)
	PlantGenome.apply_to_plant(self, enriched)
	_heritable_palatability = palatability
	if params.has("ramp_override") and params.ramp_override is Array:
		ramp_override = params.ramp_override
	_submersed_leaf_form = leaf_form
	_submersed_leaflet_count = leaflet_count
	if emersed_leaf_form == "":
		emersed_leaf_form = leaf_form
	if asymmetry_seed == 0:
		asymmetry_seed = randi()
	_resolve_phyllotaxis()
	# PA-B03 / A37.1: resolve rosette before skeleton so lance crypts/swords
	# never steal the stem path. Form fallback kept one release for paddles.
	_is_rosette = _resolve_is_rosette()
	_is_stem_skeleton = _compute_uses_stem_skeleton()
	_chain_motion = _is_stem_skeleton or (_save_kind() == "plant" and leaf_form == "ribbon"
		and not _is_rosette)
	_refresh_tropism()
	# Cache substrate boost computed below — read TankConfig ONCE here so
	# the per-tick path can skip the autoload lookup × 100 plants × 10 Hz.
	_substrate_boost = _compute_substrate_boost()
	var pk: Variant = params.get("parent_keys", [])
	if pk is Array:
		_parent_keys = (pk as Array).duplicate()
	# Naturalism #441 — register into the world's lineage book when present.
	var lineage_registry: PlantLineageRegistry = _resolve_lineage_registry()
	if lineage_registry != null:
		lineage_registry.register_genome(
			PlantGenome.from_plant(self), get_instance_id())
		if bool(params.get("from_seed_bank", false)):
			lineage_registry.record_establishment(
				get_instance_id(), String(params.get("lineage_cell", "")))
	if params.has("emergent_growth"):
		emergent_growth = not not params["emergent_growth"]
	if params.has("surface_pooling"):
		surface_pooling = not not params["surface_pooling"]
	if params.has("monocarpic"):
		monocarpic = not not params["monocarpic"]
	if params.has("uses_flowering"):
		uses_flowering = not not params["uses_flowering"]
	else:
		_apply_default_growth_strategy()
	# NATURALISM #546 / PA-D04 — spore guild never flowers, even if leaf_form
	# defaults (lance/pinnate/fingered/lobed) would have armed tip blooms.
	if PlantGenome.is_spore_guild(species_id) \
			or architecture_class == PlantGenome.ARCH_MOSS \
			or architecture_class == PlantGenome.ARCH_FERN:
		uses_flowering = false
		emergent_growth = false
	if params.has("is_epiphyte"):
		is_epiphyte = not not params["is_epiphyte"]
	if params.has("lean_dir"):
		var ld: Variant = params["lean_dir"]
		if ld is Vector2:
			lean_override = ld
		elif ld is Array and (ld as Array).size() >= 2:
			lean_override = Vector2(float(ld[0]), float(ld[1]))
	if params.has("lean_gain"):
		lean_gain = clampf(float(params["lean_gain"]), 0.0, 4.0)
	# Transplant shock (#8): young plants melt briefly after spawn.
	if plant_age_s < TRANSPLANT_MELT_AGE_S and melt_susceptibility > 0.2:
		_arm_crypt_melt()
	_ensure_plant_named()
	# Epiphytes don't grow roots into substrate — they cling to a host.
	# Subclasses (Coral) also no-op _build_initial_roots, so this composes
	# cleanly without subclass-specific knowledge.
	if not is_epiphyte:
		_build_initial_roots()
	else:
		_apply_epiphyte_socket_placement(params)
		# PA-B09 — moss seats on pad grip voxels, not a vascular rhizome trunk.
		if not is_moss_architecture():
			_build_holdfast_anchor()
	if has_plantlets and (_is_java_fern_species() or _is_bolbitis_species()):
		_plantlet_drift_cooldown = randf_range(
			PLANTLET_DRIFT_COOLDOWN_MIN_S * 0.35, PLANTLET_DRIFT_COOLDOWN_MAX_S * 0.55)
	# Ribbon blades are re-laid on every growth step; replaying a whole
	# saved height would lay them `initial_height` times, so the replay only
	# books the blades and they are built once at the end.
	_ribbon_bulk = true
	for i in initial_height:
		_grow_one()
	_ribbon_bulk = false
	if _uses_ribbon_blades():
		_rebuild_ribbon_blades(current_height)
	if is_carpet and _carpet_stolon_runner_species():
		var link_ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
		_refresh_carpet_stolon_links(link_ramp)
	_warm_start_growth_vitals()
	_apply_sway_personality()
	_apply_rooted_visibility_ranges()
	if is_epiphyte and _moss_growth_front_applies():
		_conform_moss_pad_to_anchor(_epiphyte_anchor_normal, _epiphyte_anchor_curvature)


func _resolve_lineage_registry() -> PlantLineageRegistry:
	# Plants normally live at World/Plants/Plant, but save/load and tests may
	# insert additional containers. Walk ownership rather than assuming the
	# immediate parent is World.
	var cursor: Node = self
	while cursor != null:
		var candidate: Variant = cursor.get("plant_lineages")
		if candidate is PlantLineageRegistry:
			return candidate as PlantLineageRegistry
		cursor = cursor.get_parent()
	return null


# Fill in the leaf arrangement when the genome does not state one. Derived
# from traits the species data already carries, so no existing plant entry has
# to be edited to get a correct-looking rosette.
func _resolve_phyllotaxis() -> void:
	whorl_count = clampi(whorl_count, 2, 6)
	if phyllotaxis != "":
		phyllotaxis = _canonical_phyllotaxis(phyllotaxis)
		return
	if whorled_leaves:
		# Opposite pairs when whorl_count == 2; true radial whorls for 3+.
		phyllotaxis = PHYLLO_WHORLED if whorl_count >= 3 else PHYLLO_DECUSSATE
		return
	match leaf_form:
		"ribbon":
			# Vallisneria and friends fan from the crown in two ranks.
			phyllotaxis = PHYLLO_DISTICHOUS
		"needle", "pinnate", "feathery":
			phyllotaxis = PHYLLO_WHORLED
			whorl_count = 4
		"round", "lotus", "four_leaf", "starburst":
			# Rosettes and pads: even radial spacing beats a spiral here.
			phyllotaxis = PHYLLO_WHORLED
			whorl_count = 5
		"downy":
			# Pogostemon helferi: whorls of 4 on a stub stem, not spiral.
			phyllotaxis = PHYLLO_WHORLED
			whorl_count = 4
		"lance", "fingered", "column", "oval", "cordate":
			phyllotaxis = PHYLLO_SPIRAL
		_:
			phyllotaxis = PHYLLO_SPIRAL


# Pull TankConfig.substrate_type once and translate it into the per-plant
# nutrient multiplier. Heavy root feeders (max_height >= 12, non-carpet)
# get +20% in aquasoil / eco_complete and −20% in sand / inert gravel;
# epiphytes are unaffected; small plants don't care.
func _compute_substrate_boost() -> float:
	if is_epiphyte:
		return 1.0
	if max_height < 12 or is_carpet:
		return 1.0
	var cfg: Node = AppServices.tank_config()
	if cfg == null:
		return 1.0
	var st_v: Variant = cfg.get("substrate_type")
	if st_v == null:
		return 1.0
	match String(st_v):
		"aquasoil", "eco_complete":
			return 1.20
		"sand", "inert_gravel":
			return 0.80
		_:
			return 1.0


# ---- Save / load ----

# Subclass identifier — the loader uses this to instantiate the right script.
# Subclasses override; base Plant returns "plant".
func _save_kind() -> String:
	return "plant"


# Stable cross-session id (see fish.gd). Plants are referenced by
# fish.target_plant during nibble cycles but we don't currently restore that
# ref — kept here for future-proofing and consistency.
var id: String = ""


func to_save_dict() -> Dictionary:
	return {
		"subclass": _save_kind(),
		"id": id,
		"pos": SaveHelpers.vec3_to_array(global_position),
		"init_params": {
			"max_height": max_height,
			"growth_rate": growth_rate,
			"nutrient_demand": nutrient_demand,
			"sway_amplitude": sway_amplitude,
			"leaf_form": leaf_form,
			"leaf_length": leaf_length,
			"leaf_size_mult": leaf_size_mult,
			"max_roots": _max_roots,
			"is_epiphyte": is_epiphyte,
			"lean_dir": [lean_override.x, lean_override.y],
			"lean_gain": lean_gain,
			"variegation": variegation,
			"quilted": quilted,
			"wavy_edges": wavy_edges,
			"iridescence": iridescence,
			# Underside tone is optional — empty array means "no override".
			# Using [] instead of null avoids a ternary-type-mismatch warning
			# (Array vs Variant null can't unify under static typing).
			"underside_tone": (SaveHelpers.color_to_array(underside_tone) if underside_tone is Color else []),
			"red_potential": red_potential,
			"co2_demand": co2_demand,
			"melt_susceptibility": melt_susceptibility,
			"has_plantlets": has_plantlets,
			"is_carpet": is_carpet,
			"whorled_leaves": whorled_leaves,
			"latin_name": latin_name,
			"common_name": common_name,
			"species_id": species_id,
			"architecture_class": architecture_class,
			"moss_habit": moss_habit,
			"palatability": palatability,
			"leaf_thickness": leaf_thickness,
			"temp_opt": temp_opt,
			"allelopathy_strength": allelopathy_strength,
			"allelopathy_family": allelopathy_family,
			"allelopathy_resistance": allelopathy_resistance,
			"emersed_leaf_form": emersed_leaf_form,
			"dormancy_type": dormancy_type,
			"repro_mode": repro_mode,
			"asymmetry_seed": asymmetry_seed,
			"ls_angle": ls_angle,
			"ls_ratio": ls_ratio,
			"ls_depth": ls_depth,
			"etiolation_sensitivity": etiolation_sensitivity,
			"auxin_dominance": auxin_dominance,
			"growth_habit": growth_habit,
			"sympodial": sympodial,
			"internode_len": internode_len,
			"branch_prob": branch_prob,
			"twist_per_node": twist_per_node,
			"blade_twist_turns": blade_twist_turns,
			"stolon_habit": stolon_habit,
			"tropism_up_w": tropism_up_w,
			"tropism_light_w": tropism_light_w,
			"tropism_flow_w": tropism_flow_w,
			"succession_stage": succession_stage,
			"disturbance_affinity": disturbance_affinity,
			"vascular_transport_rate": vascular_transport_rate,
			"growth_curve_establishment": growth_curve_establishment,
			"growth_curve_acceleration": growth_curve_acceleration,
			"growth_curve_plateau": growth_curve_plateau,
			"juvenile_leaf_form": juvenile_leaf_form,
			"adult_leaf_form": adult_leaf_form,
			"heteroblasty_node": heteroblasty_node,
			"leaflet_count": leaflet_count,
			"juvenile_leaflet_count": juvenile_leaflet_count,
			"emersed_leaflet_count": emersed_leaflet_count,
			"reiteration_loss_threshold": reiteration_loss_threshold,
			"reiteration_capacity": reiteration_capacity,
			"root_foraging": root_foraging,
			"bulb_photoperiod_min": bulb_photoperiod_min,
			"bulb_photoperiod_max": bulb_photoperiod_max,
			"bulb_temp_min": bulb_temp_min,
			"bulb_temp_max": bulb_temp_max,
			"bulb_max_dormancy_s": bulb_max_dormancy_s,
		},
		"ramp_override": SaveHelpers.colors_to_array(ramp_override),
		"water_surface_y": water_surface_y,
		"current_height": current_height,
		"growth_progress": growth_progress,
		"has_flower": has_flower,
		"has_emerged": has_emerged,
		"seed_timer": seed_timer,
		"life_phase": int(life_phase),
		"emergent_growth": emergent_growth,
		"surface_pooling": surface_pooling,
		"uses_flowering": uses_flowering,
		"monocarpic": monocarpic,
		"_canopy_timer": _canopy_timer,
		"_seeds_cast_this_cycle": _seeds_cast_this_cycle,
		"health": health,
		"_health_smooth": _health_smooth,
		"flower_stage": int(flower_stage),
		"_flower_timer": _flower_timer,
		"_flower_open_frac": _flower_open_frac,
		"_flower_petal_color": SaveHelpers.color_to_array(_flower_petal_color),
		"_flower_center_color": SaveHelpers.color_to_array(_flower_center_color),
		"is_dying": is_dying,
		"generation": generation,
		"plant_age_s": plant_age_s,
		"_starch": _starch,
		"_grazing_pressure": _grazing_pressure,
		"_lifetime_grazing_pressure": _lifetime_grazing_pressure,
		"_heritable_palatability": _heritable_palatability,
		"_pollination_cooldown_s": _pollination_cooldown_s,
		"_submersed_leaf_form": _submersed_leaf_form,
		"_submersed_leaflet_count": _submersed_leaflet_count,
		"_heterophylly_applied": _heterophylly_applied,
		"_bulb_buried": _bulb_buried,
		"_dormant_timer": _dormant_timer,
		"_light_avg": _light_avg,
		"_leaf_light_doses": _leaf_light_doses_snapshot(),
		"_stem_limit_history": _stem_history_snapshot(),
		"_internode_extension_y": _internode_extension_y,
		"_root_reserve": _root_reserve,
		"_shoot_reserve": _shoot_reserve,
		"_heteroblasty_adult": _heteroblasty_adult,
		"_reiterations_used": _reiterations_used,
		"_damage_episode_active": _damage_episode_active,
		"_peak_biomass": _peak_biomass,
		"_recovery_leaf_form": _recovery_leaf_form,
		"_recovery_leaves_remaining": _recovery_leaves_remaining,
		"_rhizome_segments": _rhizome_segments,
		"_rhizome_curl": _rhizome_curl(),
		"_rhizome_eye_state": Array(_rhizome_eye_state),
		"_rhizome_branches": _rhizome_branches_to_save(),
		"_rhizome_eye_timer": _rhizome_eye_timer,
		"skeleton": skeleton.to_dict() if _is_stem_skeleton else {},
	}


# Restore the plant's full state. Caller (SimDriver.load_state) has already
# add_child'd this node and set its global_position, so we don't touch position
# here — we use the saved position to verify but the node is already placed.
func apply_save_dict(d: Dictionary) -> void:
	id = String(d.get("id", id))
	# ramp_override must be set BEFORE init() because the voxel-color path
	# reads from it as each voxel is built.
	ramp_override = SaveHelpers.array_to_colors(d.get("ramp_override", []))
	water_surface_y = float(d.get("water_surface_y", water_surface_y))
	# Rebuild voxels at the saved height in one shot.
	var params: Dictionary = d.get("init_params", {})
	var h: int = int(d.get("current_height", 1))
	# Saved node positions replay while init() regrows the stem, so a
	# reloaded plant keeps its grown curve. Pre-skeleton saves have no key:
	# load_dict() resets and the chain is regrown fresh (the migration).
	skeleton.load_dict(d.get("skeleton", null))
	init(h, params)
	_restore_skeleton_extras(d.get("skeleton", null))
	# Patch dynamic state AFTER init so init() doesn't clobber it.
	growth_progress = float(d.get("growth_progress", 0.0))
	has_flower = not not d.get("has_flower", false)
	has_emerged = not not d.get("has_emerged", false)
	seed_timer = float(d.get("seed_timer", 0.0))
	life_phase = int(d.get("life_phase", LifePhase.VEGETATIVE if not has_emerged else LifePhase.CANOPY))
	emergent_growth = not not d.get("emergent_growth", emergent_growth)
	surface_pooling = not not d.get("surface_pooling", surface_pooling)
	uses_flowering = not not d.get("uses_flowering", uses_flowering)
	monocarpic = not not d.get("monocarpic", monocarpic)
	_canopy_timer = float(d.get("_canopy_timer", 0.0))
	_seeds_cast_this_cycle = int(d.get("_seeds_cast_this_cycle", 0))
	health = float(d.get("health", 1.0))
	_health_smooth = float(d.get("_health_smooth", health))
	flower_stage = int(d.get("flower_stage", 0)) as FlowerStage
	_flower_timer = float(d.get("_flower_timer", 0.0))
	_flower_open_frac = float(d.get("_flower_open_frac", 0.0))
	_flower_petal_color = SaveHelpers.array_to_color(d.get("_flower_petal_color", []), _flower_petal_color)
	_flower_center_color = SaveHelpers.array_to_color(d.get("_flower_center_color", []), _flower_center_color)
	is_dying = not not d.get("is_dying", false)
	generation = int(d.get("generation", 0))
	plant_age_s = float(d.get("plant_age_s", plant_age_s))
	_starch = float(d.get("_starch", _starch))
	_grazing_pressure = float(d.get("_grazing_pressure", _grazing_pressure))
	_lifetime_grazing_pressure = clampf(
		float(d.get("_lifetime_grazing_pressure", 0.0)), 0.0, 1.0)
	_heritable_palatability = clampf(
		float(d.get("_heritable_palatability", palatability)), 0.05, 1.0)
	_pollination_cooldown_s = maxf(
		0.0, float(d.get("_pollination_cooldown_s", 0.0)))
	_submersed_leaf_form = String(d.get("_submersed_leaf_form", _submersed_leaf_form))
	_submersed_leaflet_count = int(d.get(
		"_submersed_leaflet_count", _submersed_leaflet_count))
	_heterophylly_applied = not not d.get("_heterophylly_applied", false)
	_bulb_buried = not not d.get("_bulb_buried", false)
	_dormant_timer = float(d.get("_dormant_timer", 0.0))
	_light_avg = float(d.get("_light_avg", _light_avg))
	_restore_leaf_light_doses(d.get("_leaf_light_doses", []))
	var saved_limits: Array = d.get("_stem_limit_history", [])
	if not saved_limits.is_empty():
		_stem_limit_history.resize(mini(saved_limits.size(), voxels.size()))
		for i in _stem_limit_history.size():
			var code: int = clampi(int(saved_limits[i]), 0, LIMIT_FACTOR_NAMES.size() - 1)
			_stem_limit_history[i] = code
			voxels[i].growth_limit_code = code
	# Negative = light-compacted internodes (stem skeleton plasticity).
	_internode_extension_y = maxf(-float(current_height) * VOXEL_SIZE * 0.12,
		float(d.get("_internode_extension_y", 0.0)))
	_root_reserve = clampf(float(d.get("_root_reserve", 0.0)), 0.0, RESOURCE_RESERVOIR_CAP)
	_shoot_reserve = clampf(float(d.get("_shoot_reserve", 0.0)), 0.0, RESOURCE_RESERVOIR_CAP)
	_heteroblasty_adult = bool(d.get(
		"_heteroblasty_adult", heteroblasty_node > 0 and current_height >= heteroblasty_node))
	_reiterations_used = clampi(int(d.get("_reiterations_used", 0)), 0, reiteration_capacity)
	_damage_episode_active = bool(d.get("_damage_episode_active", false))
	_recovery_leaf_form = String(d.get("_recovery_leaf_form", ""))
	_recovery_leaves_remaining = maxi(0, int(d.get("_recovery_leaves_remaining", 0)))
	_peak_biomass = maxi(int(d.get("_peak_biomass", current_height)), current_height)
	# Rhizome meristem keys (PA-A03) — curl override + segment census so a
	# cold reload keeps the runner's identity even when geometry rebuilds.
	if d.has("_rhizome_curl"):
		_rhizome_curl_saved = float(d.get("_rhizome_curl", NAN))
	if d.has("_rhizome_segments") and is_epiphyte:
		_rhizome_segments = maxi(int(d.get("_rhizome_segments", _rhizome_segments)), 0)
	if is_epiphyte:
		_rhizome_eye_timer = maxf(0.0, float(d.get("_rhizome_eye_timer", _rhizome_eye_timer)))
		_restore_rhizome_eyes(d.get("_rhizome_eye_state", []))
		_restore_rhizome_branches(d.get("_rhizome_branches", []))
	# Loaded plants are established — no emersed-form display. Setting to
	# 0 skips the size/color boost we apply to brand-new spawns.
	_emersed_remaining = 0.0
	_growth_load_hold_s = 0.35
	_reconcile_life_phase_from_geometry()
	_restore_flower_geometry()


func _reconcile_life_phase_from_geometry() -> void:
	var top_y: float = global_position.y + float(current_height) * VOXEL_SIZE * 0.95
	if top_y > water_surface_y - 0.25:
		if life_phase < LifePhase.CANOPY:
			life_phase = LifePhase.CANOPY
			has_emerged = true
	elif life_phase >= LifePhase.CANOPY and top_y < water_surface_y - 0.6:
		life_phase = LifePhase.VEGETATIVE
		has_emerged = false


func _ready() -> void:
	_phase = float(get_instance_id() % 1000) * 0.013
	_world_pos = global_position
	# Pearling is lazy + shared — about 1/5 plants are eligible to allocate
	# a GPUParticles3D. Raised from 1/8 because the visible pearling stream
	# is one of the strongest "this tank is alive and oxygenating" cues, and
	# the global pearling_slot throttle in sim_driver keeps total particle
	# budget bounded regardless of how many plants are eligible.
	_pearling_eligible = (get_instance_id() % 5) == 0
	_pearling_opacity = randf_range(0.12, 0.28)
	_pearling_strength = randf_range(0.45, 1.0)
	_warm_start_growth_vitals()
	_apply_sway_personality()


func _warm_start_growth_vitals() -> void:
	_starch = maxf(_starch, 0.4)
	var sim_v: Node = _find_sim()
	if sim_v == null:
		return
	var w: Node = _world_node(sim_v)
	if w == null or not w.has_method("light_penetration_at"):
		return
	var dl: float = _photosynthetic_exposure(sim_v, 0.5)
	var lp: float = float(w.light_penetration_at(_world_pos if _world_pos != Vector3.ZERO else global_position))
	_light_avg = maxf(_light_avg, lp * dl * 0.85)


func _softmin2(a: float, b: float, k: float = 0.12) -> float:
	var ea: float = exp(-clampf(a, 0.0, 1.0) / k)
	var eb: float = exp(-clampf(b, 0.0, 1.0) / k)
	return -k * log(ea + eb)


func _softmin_chain(factors: Array, k: float = 0.10) -> float:
	if factors.is_empty():
		return 1.0
	var acc: float = clampf(float(factors[0]), 0.0, 1.0)
	for i in range(1, factors.size()):
		acc = _softmin2(acc, clampf(float(factors[i]), 0.0, 1.0), k)
	return acc


func _shade_light_stack(light_pen: float) -> float:
	var shade_light: float = light_pen * _shade_mult
	if _floater_shade_melt_t > 8.0:
		shade_light *= lerpf(1.0, 0.62, clampf((_floater_shade_melt_t - 8.0) / 12.0, 0.0, 1.0))
	return clampf(shade_light, 0.22, 1.0)


func _compute_growth_rate(growth_nutrient: float, light_pen: float, sim_v: Node) -> Dictionary:
	# IMPROVEMENT #0 / PA-E01: every limiter that feeds effective_rate is named
	# here so debug_growth_logging + tap inspector can print a factor breakdown.
	var shade_light: float = _shade_light_stack(light_pen)
	var f_etiolation: float = clampf(_light_avg / 0.48, 0.18, 1.0)
	var f_light: float = f_etiolation * shade_light
	var f_nutrient: float = clampf(0.35 + 0.65 * growth_nutrient, 0.0, 1.0)
	var f_co2: float = 1.0
	if not is_epiphyte and co2_demand > 0.3 and sim_v != null \
			and sim_v.has_method("dissolved_co2_level"):
		var co2v: float = float(sim_v.dissolved_co2_level())
		f_co2 = clampf(co2v / (co2v + co2_demand * 0.5), 0.2, 1.0)
	var f_starch: float = lerpf(0.55, 1.0, clampf(_starch / 0.2, 0.0, 1.0))
	var f_transport: float = 1.0
	if vascular_transport_rate > 0.0:
		f_transport = clampf(_shoot_reserve / maxf(nutrient_demand, 0.001), 0.12, 1.0)
	var f_temp: float = 1.0
	if sim_v != null:
		var w_temp: Node = _world_node(sim_v)
		if w_temp != null:
			var warmth: float = PlantEcology.warmth_at(w_temp, _world_pos, temp_opt)
			f_temp = PlantEcology.temp_response(warmth, temp_opt)
	var softmin_core: float = _softmin_chain([
		f_nutrient, f_light, f_co2, f_starch, f_temp, f_transport])
	var curve_mult: float = _species_growth_curve_multiplier()
	var succession_mult: float = 1.0
	if sim_v != null and sim_v.has_method("sim_day"):
		var mature: float = clampf(float(sim_v.sim_day()) / 30.0, 0.0, 1.0)
		if growth_rate > 0.20 and not is_epiphyte and not is_carpet:
			succession_mult = lerpf(1.25, 0.80, mature)
		elif is_epiphyte or is_carpet or growth_rate < 0.12:
			succession_mult = lerpf(0.80, 1.20, mature)
	var effective_rate: float = growth_rate * softmin_core * curve_mult * succession_mult
	if health > MIN_HEALTH_FOR_FLOOR:
		effective_rate = maxf(effective_rate, GROWTH_FLOOR)
	var limiting: String = "balanced"
	var mins: Dictionary = {
		"light": f_light, "nutrient": f_nutrient, "co2": f_co2,
		"starch": f_starch, "temperature": f_temp,
		"transport": f_transport,
	}
	var worst: float = 2.0
	for key in mins:
		var v: float = float(mins[key])
		if v < worst:
			worst = v
			limiting = key
	var diag: Dictionary = {
		"effective_rate": effective_rate,
		"seconds_per_voxel": 1.0 / maxf(effective_rate, 1e-6),
		"growth_rate": growth_rate,
		"nutrient_mult": growth_nutrient,
		"f_nutrient": f_nutrient,
		"f_light": f_light,
		"lim_light": f_light,
		"f_etiolation": f_etiolation,
		"f_co2": f_co2,
		"lim_co2": f_co2,
		"f_starch": f_starch,
		"f_temp": f_temp,
		"f_transport": f_transport,
		"softmin_core": softmin_core,
		"growth_curve_mult": curve_mult,
		"succession_mult": succession_mult,
		"limiting_factor": limiting,
		"shade_light": shade_light,
		"growth_progress": growth_progress,
		"health": health,
	}
	_growth_diag = diag
	return diag


func _species_growth_curve_multiplier() -> float:
	if growth_curve_acceleration <= 0.0:
		return 1.0
	var maturity: float = clampf(float(current_height) / float(maxi(1, max_height)), 0.0, 1.0)
	var sigmoid: float = 1.0 / (1.0 + exp(-growth_curve_acceleration * (maturity - 0.5)))
	return lerpf(growth_curve_establishment, growth_curve_plateau, sigmoid)


func get_growth_inspector() -> Dictionary:
	var label: String = common_name if common_name != "" else plant_name
	var lim: String = String(_growth_diag.get("limiting_factor", "balanced"))
	var lim_text: String = lim
	match lim:
		"light": lim_text = "light-limited"
		"nutrient": lim_text = "needs richer substrate"
		"co2": lim_text = "CO₂-starved"
		"starch": lim_text = "building reserves"
		"temperature": lim_text = "temperature-stressed"
		"transport": lim_text = "vascular capacity limited"
	return {
		"species": label,
		"health": health,
		"growth_pct": growth_progress * 100.0,
		"limiting_factor": lim,
		"limiting_text": lim_text,
		"diag": _growth_diag.duplicate(),
		"stem_history": get_stem_growth_history(),
	}


func get_stem_growth_history() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in voxels.size():
		var code: int = voxels[i].growth_limit_code
		out.append({
			"height": voxels[i].local_pos.y,
			"code": code,
			"factor": LIMIT_FACTOR_NAMES[clampi(code, 0, LIMIT_FACTOR_NAMES.size() - 1)],
		})
	return out


func _stem_history_snapshot() -> Array:
	var out: Array = []
	for handle in voxels:
		out.append(handle.growth_limit_code)
	return out


func _current_limit_code() -> int:
	var factor: String = String(_growth_diag.get("limiting_factor", "balanced"))
	var index: int = LIMIT_FACTOR_NAMES.find(factor)
	return index if index >= 0 else 0


func _apply_sway_personality() -> void:
	# Per-habit motion so the tank isn't one uniform mass (#29 / #32 / #33).
	# Swords stay almost stiff; stems bend mid-column; carpets shimmer; ribbons
	# tip-weight without thrashing.
	var amp: float = sway_amplitude
	var flutter: float = 0.028
	var tip_mult: float = 1.55
	var flutter_speed: float = 2.4
	var sway_speed: float = 1.55
	match leaf_form:
		"paddle", "spade", "lobed", "oval":
			# Swords / crypts — almost stiff.
			amp = minf(amp, 0.08)
			flutter = 0.012
			tip_mult = 1.15
			sway_speed = 1.1
		"lance", "pinnate", "fingered":
			# Stem plants — flexible mid-column, soft tip.
			amp = clampf(amp, 0.12, 0.20)
			flutter = 0.022
			tip_mult = 1.65
			sway_speed = 1.35
		"ribbon":
			# Vallisneria — clear tip-weighted curve, no whip.
			amp = maxf(amp, 0.18)
			flutter = 0.018
			tip_mult = 2.05 if max_height >= 10 else 1.75
			sway_speed = 1.25
		"needle", "downy":
			# Fine leaves — lawn shimmer (#33).
			amp = minf(maxf(amp, 0.06), 0.10)
			flutter = 0.055
			flutter_speed = 4.2
			tip_mult = 1.25
			sway_speed = 2.0
		"column":
			amp = minf(amp, 0.09)
			flutter = 0.016
			tip_mult = 1.35
		"round", "four_leaf", "starburst":
			amp = minf(amp, 0.07)
			flutter = 0.014
			tip_mult = 1.1
	if is_carpet:
		var carpet_habit_sway: float = 0.7
		if _carpet_creep_species():
			carpet_habit_sway = _carpet_habit()
		# Met CO₂: tight low shimmer. Unmet: taller flutter (leggy broccoli).
		amp = minf(maxf(amp, 0.05), lerpf(0.12, 0.07, carpet_habit_sway))
		flutter = lerpf(0.045, 0.065, carpet_habit_sway)
		flutter_speed = lerpf(3.8, 4.8, carpet_habit_sway)
		tip_mult = lerpf(1.25, 1.05, carpet_habit_sway)
		sway_speed = lerpf(1.7, 2.3, carpet_habit_sway)
	if is_epiphyte:
		# Cling to host — leaf flutter, almost no root lean.
		amp = minf(amp, 0.06)
		flutter = maxf(flutter, 0.04)
		flutter_speed = maxf(flutter_speed, 3.4)
		tip_mult = minf(tip_mult, 1.2)
		sway_speed = 1.4
	var height_w: float = lerpf(0.85, 1.18, float(current_height) / float(maxi(max_height, 1)))
	if life_phase == LifePhase.SENESCENT or is_dying:
		amp *= 0.55
		flutter *= 0.7
		height_w *= 0.72
	# Tip bloom present — the flower is a rigid child of the stem tip.
	# Kill Multimesh tip travel so GPU foliage cannot slide out from under it.
	if has_flower and flower_stage != FlowerStage.NONE:
		amp *= 0.48
		tip_mult *= 0.22
		flutter *= 0.40
	tip_mult *= height_w
	# Global calm: alive but smooth — lazy current, not thrash.
	const CALM_AMP: float = 0.62
	const CALM_FLUTTER: float = 0.55
	const CALM_TIP: float = 0.78
	const CALM_SPEED: float = 0.72
	# Stem skeleton: the shared world-space chain carries the big motion so
	# stem and leaves travel together; the per-voxel local sway is trimmed
	# to leaf-level life on top of it.
	var flowering: bool = has_flower and flower_stage != FlowerStage.NONE
	var chain_amp: float = 0.0
	var chain_speed: float = 0.8
	var chain_lag: float = 2.0
	if _chain_motion:
		var stem_h: float = maxf(_chain_height(), VOXEL_SIZE)
		var cp: Dictionary = PlantSkeleton.chain_sway(stem_h, _stem_stiffness(), Vector3.ZERO, amp)
		if not flowering:
			chain_amp = clampf(amp * CALM_AMP * stem_h * 0.16 * float(cp["amp_scale"]), 0.0, 0.45)
		chain_speed = sway_speed * CALM_SPEED * 0.7 * float(cp["speed_scale"])
		chain_lag = float(cp["lag"])
		amp *= 0.7
		# Ribbon blades twist, so each segment's local axes point a different
		# way and the per-instance local sway shears the chain apart into
		# stacked slats. The world-space chain wave carries their motion.
		if _uses_ribbon_blades():
			amp *= 0.15
			flutter *= 0.3
	_chain_bend_pushed = Vector2(INF, INF)
	if _foliage_mat != null:
		_foliage_mat.set_shader_parameter("sway_amplitude", amp * CALM_AMP)
		_foliage_mat.set_shader_parameter("flutter_amplitude", flutter * CALM_FLUTTER)
		_foliage_mat.set_shader_parameter("tip_sway_mult", tip_mult * CALM_TIP)
		_foliage_mat.set_shader_parameter("sway_speed", sway_speed / height_w * CALM_SPEED)
		_foliage_mat.set_shader_parameter("flutter_speed", flutter_speed)
		# Leaves retain ambient shader life, but a flower-bearing plant cannot
		# have its foliage gust front visually outrun the rigid structural tip.
		_foliage_mat.set_shader_parameter(
			"gust_response", 0.16 if has_flower and flower_stage != FlowerStage.NONE else 1.0)
		_foliage_mat.set_shader_parameter("sss_strength", 0.42)
		var hue_nudge: float = fposmod(float(get_instance_id()) * 0.017, 1.0) * 0.08 - 0.04
		_foliage_mat.set_shader_parameter("palette_hue_shift", hue_nudge)
		_foliage_mat.set_shader_parameter("chain_sway_amp", chain_amp)
		_foliage_mat.set_shader_parameter("chain_speed", chain_speed)
		_foliage_mat.set_shader_parameter("chain_lag", chain_lag)
	if _stem_mat != null:
		# Stem voxels now use the same anchored bend field as leaves. This makes
		# a tall plant read as a chain of yielding internodes instead of a rigid
		# green tower with independently wobbling leaves. Flowers remain locked
		# because their CPU anchor cannot follow a GPU-deformed stem.
		var stem_amp: float = 0.0
		if not flowering:
			if leaf_form in ["lance", "pinnate", "fingered"]:
				stem_amp = amp * 0.42
			elif leaf_form == "column":
				stem_amp = amp * 0.28
			elif not is_epiphyte and not is_carpet:
				stem_amp = amp * 0.16
		_stem_mat.set_shader_parameter("sway_amplitude", stem_amp * CALM_AMP)
		_stem_mat.set_shader_parameter("flutter_amplitude", 0.0)
		_stem_mat.set_shader_parameter("tip_sway_mult", 1.0)
		_stem_mat.set_shader_parameter("sway_speed", sway_speed / height_w * CALM_SPEED)
		_stem_mat.set_shader_parameter(
			"gust_response", 0.0 if has_flower and flower_stage != FlowerStage.NONE else 1.0)
		_stem_mat.set_shader_parameter("chain_sway_amp", chain_amp)
		_stem_mat.set_shader_parameter("chain_speed", chain_speed)
		_stem_mat.set_shader_parameter("chain_lag", chain_lag)


func _visual_youth_scale() -> float:
	var cfg: Node = AppServices.tank_config()
	var youth: float = 1.0
	if cfg != null and String(cfg.get("cycle_start_mode")) == "fresh":
		youth = clampf(float(cfg.get("plant_youth_scale")), 0.25, 1.0)
	var maturity: float = clampf(float(current_height) / float(maxi(1, max_height)), 0.0, 1.0)
	return lerpf(youth * 0.72, 1.0, pow(maturity, 0.55))


func _release_brush_bubbles() -> void:
	var burst := GPUParticles3D.new()
	burst.amount = 4
	burst.lifetime = 0.8
	burst.one_shot = true
	burst.position = Vector3(0, _get_stem_top(), 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.55
	pm.gravity = Vector3(0, 0.4, 0)
	pm.spread = 30.0
	burst.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = 0.015
	mesh.height = 0.03
	mesh.radial_segments = 4
	mesh.rings = 1
	mesh.material = VoxelMat.make_bubble(Color(0.95, 0.98, 1.0, 0.45))
	burst.draw_pass_1 = mesh
	add_child(burst)
	burst.emitting = true
	get_tree().create_timer(1.0).timeout.connect(burst.queue_free)


func _spawn_growth_sparkle() -> void:
	var top_y: float = _get_stem_top() + VOXEL_SIZE * 0.2
	for i in 3:
		var spark := MeshInstance3D.new()
		spark.mesh = VoxelMat.get_box(Vector3(0.035, 0.035, 0.035))
		var col := Color8(180, 240, 150, 0.9)
		spark.material_override = VoxelMat.make_foliage(col)
		var ang: float = float(i) * TAU / 3.0
		spark.position = Vector3(cos(ang) * 0.04, top_y, sin(ang) * 0.04)
		add_child(spark)
		_rise_growth_spark(spark, col, Vector3(cos(ang) * 0.03, 0.14 + float(i) * 0.02, sin(ang) * 0.03))


func _rise_growth_spark(spark: MeshInstance3D, col: Color, lift: Vector3) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(spark, "position", spark.position + lift, 0.5)
	var mat: ShaderMaterial = spark.material_override as ShaderMaterial
	if mat != null:
		var end := Color(col.r, col.g, col.b, 0.0)
		tw.tween_method(func(c: Color): mat.set_shader_parameter("albedo", c), col, end, 0.5)
	tw.chain().tween_callback(spark.queue_free)


func _tick_plant_mood(dt: float) -> void:
	if is_dying or _melt_active:
		return
	_mood_pulse_t += dt
	if health > 0.82 and _mood_pulse_t > randf_range(18.0, 32.0):
		_mood_pulse_t = 0.0
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector3.ONE * 1.03, 0.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "scale", Vector3.ONE, 1.2) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	elif health < 0.35:
		rotation.x = lerpf(rotation.x, 0.08, dt * 0.6)
	if _foliage_mat != null:
		var mood: float = clampf((health - 0.35) / 0.5, 0.0, 1.0)
		_foliage_mat.set_shader_parameter("palette_saturation", lerpf(0.72, 1.12, mood))


func apply_gust_tilt(vec: Vector2, strength: float) -> void:
	wake_plant("environment")
	var bloom_weight: float = 1.0
	if has_flower and flower_stage != FlowerStage.NONE:
		bloom_weight = 0.48 if flower_stage == FlowerStage.BUD else 0.28
	_gust_tilt = (_gust_tilt + vec * strength * bloom_weight).limit_length(
		0.055 if bloom_weight < 1.0 else 0.12)


func _update_height_ghost_marker() -> void:
	if _height_ghost_y < 0.0:
		return
	if _height_ghost_marker == null:
		_height_ghost_marker = MeshInstance3D.new()
		_height_ghost_marker.mesh = VoxelMat.get_box(Vector3(0.1, 0.018, 0.1))
		var ghost_col: Color = Color(0.42, 0.58, 0.36, 0.16)
		if ramp_override.size() > 3 and ramp_override[3] is Color:
			ghost_col = ramp_override[3]
			ghost_col.a = 0.14
		_height_ghost_marker.material_override = VoxelMat.make_translucent(ghost_col)
		add_child(_height_ghost_marker)
	_height_ghost_marker.position = Vector3(0, _height_ghost_y - global_position.y, 0)


func _build_initial_roots() -> void:
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var root_ramp: Array = [ramp[0].darkened(0.3), ramp[0].darkened(0.15)]
	var initial_roots: int = _rng_range(2, mini(3, _max_roots))
	for i in initial_roots:
		_add_root(root_ramp)
	if bulb_max_dormancy_s > 0.0:
		var bulb := MeshInstance3D.new()
		bulb.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.7, VOXEL_SIZE * 0.42, VOXEL_SIZE * 0.7))
		bulb.material_override = VoxelMat.make_foliage(Color(0.62, 0.48, 0.28))
		bulb.position = Vector3(0.0, VOXEL_SIZE * 0.12, 0.0)
		add_child(bulb)


# Epiphyte holdfast / rhizome: real anubias, buce, java fern, bolbitis
# grow as a horizontal rhizome along a wood/rock surface with leaves
# emerging perpendicular every ~voxel and pale white-cream root hairs
# anchoring the rhizome to the host. We build the rhizome as a short
# voxel trunk extending along the X axis at base, with the root hairs
# tucked under it. The leaf-spawn path in _grow_shaped_leaf reads
# _rhizome_attach_points to position leaves along the trunk instead of
# stacking them on a single column.
var _rhizome_attach_points: PackedVector3Array = PackedVector3Array()
# PA-B05 / I26.c — foliage occupancy per attach node (parallel to points).
var _rhizome_node_leaf_count: PackedInt32Array = PackedInt32Array()
# Birth attach index per foliage leaf (monotonic; leaves never relocate).
var _rhizome_leaf_attach_indices: PackedInt32Array = PackedInt32Array()
var _rhizome_voxels: Array[VoxelBatch.Handle] = []
# Trunk boxes only (excludes scale cells) — PA-B04 morph asserts / reuse.
var _rhizome_trunk_voxels: Array[VoxelBatch.Handle] = []
# Direction the rhizome creeps along its host, and how far it has got. An
# epiphyte does not gain height like a stem plant — it travels. Keeping the
# heading lets growth extend the same runner instead of rebuilding it.
var _rhizome_dir: Vector3 = Vector3.RIGHT
var _rhizome_segments: int = 0
# Saved curl override (radians/seg). NAN = derive from asymmetry_seed.
var _rhizome_curl_saved: float = NAN
# Hard ceiling across guilds; per-guild caps live in `_rhizome_profile()`.
const RHIZOME_MAX_SEGMENTS: int = 18
const RHIZOME_STEP: float = VOXEL_SIZE * 0.55
# NATURALISM #666 — leaf lift along host normal so crowns clear the rock.
const RHIZOME_CROWN_CLEARANCE: float = VOXEL_SIZE * 0.42
# PA-D03 / NATURALISM #647 — lateral eyes → side branches → daughters.
enum RhizomeEye { DORMANT = 0, WAKING = 1, BRANCH_APEX = 2, SEPARATED = 3 }
const RHIZOME_EYE_WAKE_MIN_NODES: int = 4
const RHIZOME_DAUGHTER_MIN_LEAVES: int = 3
const RHIZOME_DAUGHTER_MIN_SEGMENTS: int = 2
const RHIZOME_MAX_BRANCHES: int = 2
const RHIZOME_BRANCH_MAX_SEGMENTS: int = 5
var _rhizome_eye_state: PackedInt32Array = PackedInt32Array()
var _rhizome_branches: Array = []
var _rhizome_eye_timer: float = 0.0
# VISUAL_TRUTH #297 — moss/epiphyte pads seated on wood anchor sockets.
var _epiphyte_grip_applied: bool = false
var _epiphyte_anchor_normal: Vector3 = Vector3.UP
var _epiphyte_anchor_curvature: float = 0.0

# Root/rhizome geometry is static in plant-local space. Preserve its shape,
# color and growth records while sharing one draw instead of one per hair.
func _bake_root_voxel(template: MeshInstance3D) -> VoxelBatch.Handle:
	if _root_batch == null:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/foliage_mm.gdshader") as Shader
		mat.set_shader_parameter("sway_amplitude", 0.0)
		mat.set_shader_parameter("flutter_amplitude", 0.0)
		mat.set_shader_parameter("gust_response", 0.0)
		VoxelMat.register_foliage_mm(mat)
		_root_batch = VoxelBatch.new(self, mat, 64, true)
		_root_batch.mmi.name = "RootBatch"
		_apply_visibility_range_to(_root_batch.mmi)
	var xform: Transform3D = template.transform
	xform.basis = xform.basis * Basis.from_scale((template.mesh as BoxMesh).size)
	var color: Color = VoxelMat.fauna_color_from_material(template.material_override)
	var handle: VoxelBatch.Handle = _root_batch.add(xform, color)
	handle.set_custom_data(Color(0.4, 0.0, 0.0, 0.0))
	_root_batch.flush()
	template.free()
	return handle


func _build_holdfast_anchor() -> void:
	if is_moss_architecture():
		return
	# PA-B04 / A26 I26.a — spawn path uses the same segment builder as growth,
	# with curl + yaw applied to initial segs so build ≠ a straight unrotated bar.
	var profile: Dictionary = _rhizome_profile()
	var step: float = float(profile.get("step", RHIZOME_STEP))
	var max_seg: int = clampi(int(profile.get("max_segments", RHIZOME_MAX_SEGMENTS)),
		1, RHIZOME_MAX_SEGMENTS)
	# Rhizome length scales with max_height — petite anubias get 3-4 segments,
	# full-size barteri get 6-7. Cap by guild so it doesn't outrun the host.
	var rhizome_len: int = clampi(int(float(max_height) / 3.0) + 2, 3, mini(7, max_seg))
	var dir_angle: float = randf() * TAU
	_rhizome_dir = _rhizome_project_onto_surface(
		Vector3(cos(dir_angle), 0.0, sin(dir_angle)))
	_rhizome_attach_points.clear()
	_rhizome_node_leaf_count.clear()
	_rhizome_leaf_attach_indices.clear()
	_rhizome_eye_state.clear()
	_rhizome_branches.clear()
	_rhizome_eye_timer = 0.0
	_rhizome_voxels.clear()
	_rhizome_trunk_voxels.clear()
	_rhizome_segments = 0
	for _i in rhizome_len:
		if _rhizome_segments > 0:
			var bend: float = _rhizome_curl() + _node_jitter(_rhizome_segments, 0.10)
			_rhizome_advance_crawl_dir(bend)
		var seg_pos: Vector3 = _clamp_growth_offset(
			_rhizome_dir * float(_rhizome_segments) * step)
		_add_rhizome_segment(seg_pos, _rhizome_dir, true)
		_rhizome_segments += 1
	_root_count = root_voxels.size()


func _apply_epiphyte_socket_placement(params: Dictionary) -> void:
	var anchor_pos: Vector3 = global_position
	if params.has("anchor_pos"):
		var pos_v: Variant = params["anchor_pos"]
		if pos_v is Vector3:
			anchor_pos = pos_v
	var anchor_normal: Vector3 = Vector3.ZERO
	if params.has("anchor_normal"):
		var norm_v: Variant = params["anchor_normal"]
		if norm_v is Vector3:
			anchor_normal = norm_v
		elif norm_v is Array and (norm_v as Array).size() >= 3:
			var na: Array = norm_v
			anchor_normal = Vector3(float(na[0]), float(na[1]), float(na[2]))
	if anchor_normal.length_squared() < 1e-6:
		anchor_normal = _default_epiphyte_host_normal()
	var curvature: float = 0.0
	if params.has("anchor_curvature"):
		curvature = float(params["anchor_curvature"])
	else:
		curvature = _epiphyte_socket_curvature_from_seed()
	apply_epiphyte_anchor_grip(anchor_pos, anchor_normal, curvature)


func _default_epiphyte_host_normal() -> Vector3:
	var outward: Vector3 = Vector3(global_position.x, 0.0, global_position.z)
	if outward.length_squared() < 1e-4:
		outward = Vector3.FORWARD
	else:
		outward = outward.normalized()
	return (outward * 0.82 + Vector3.UP * 0.38).normalized()


func _epiphyte_socket_curvature_from_seed() -> float:
	var h: int = (asymmetry_seed ^ 0x6C62272E) & 0x7FFFFFFF
	return lerpf(-0.32, 0.32, float(h % 1000) / 1000.0)


# VISUAL_TRUTH #297 — conform epiphyte/moss pads to anchor curvature; half-voxel root grip.
func apply_epiphyte_anchor_grip(anchor_pos: Vector3, anchor_normal: Vector3,
		curvature: float) -> void:
	if not is_epiphyte:
		return
	var n: Vector3 = anchor_normal
	if n.length_squared() < 1e-6:
		n = Vector3.UP
	else:
		n = n.normalized()
	var ref: Vector3 = Vector3.UP
	if absf(n.dot(ref)) > 0.92:
		ref = Vector3.FORWARD
	var tangent: Vector3 = ref.cross(n).normalized()
	if tangent.length_squared() < 1e-6:
		tangent = Vector3.RIGHT
	var bitangent: Vector3 = n.cross(tangent).normalized()
	var grip_basis: Basis = Basis(tangent, n, bitangent)
	var bend: float = clampf(curvature, -0.55, 0.55)
	if absf(bend) > 1e-5:
		grip_basis = grip_basis.rotated(tangent, bend)
	var seat: Vector3 = anchor_pos - n * (VOXEL_SIZE * 0.24)
	global_transform = Transform3D(grip_basis, seat)
	_epiphyte_anchor_normal = n
	_epiphyte_anchor_curvature = bend
	if _epiphyte_grip_applied:
		_conform_moss_pad_to_anchor(n, bend)
		return
	_epiphyte_grip_applied = true
	_add_epiphyte_anchor_grip_voxels(n, tangent, bend)
	_conform_moss_pad_to_anchor(n, bend)


func _add_epiphyte_anchor_grip_voxels(host_normal: Vector3, tangent: Vector3,
		curvature: float) -> void:
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var grip_col: Color = Color(0.86, 0.84, 0.74)
	if ramp.size() > 1:
		grip_col = (ramp[0] as Color).lerp(Color(0.86, 0.84, 0.74), 0.45)
	if _moss_growth_front_applies():
		grip_col = (ramp[1] as Color).darkened(0.18)
	var into_host: Vector3 = -host_normal.normalized() * VOXEL_SIZE * 0.5
	var pad := MeshInstance3D.new()
	pad.mesh = VoxelMat.get_box(Vector3(
		VOXEL_SIZE * 0.86, VOXEL_SIZE * 0.24, VOXEL_SIZE * 0.86))
	pad.material_override = VoxelMat.make_foliage(grip_col)
	pad.position = into_host * 0.42 + tangent * curvature * VOXEL_SIZE * 0.18
	root_voxels.append(_bake_root_voxel(pad))
	for side in [-1.0, 1.0]:
		var wrap_node := MeshInstance3D.new()
		wrap_node.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.20, VOXEL_SIZE * 0.16, VOXEL_SIZE * 0.20))
		wrap_node.material_override = VoxelMat.make_foliage(grip_col.darkened(0.12))
		wrap_node.position = into_host \
			+ tangent * side * VOXEL_SIZE * 0.26 \
			+ host_normal.cross(tangent).normalized() * curvature * VOXEL_SIZE * 0.10
		root_voxels.append(_bake_root_voxel(wrap_node))
	_root_count = root_voxels.size()


func _conform_moss_pad_to_anchor(host_normal: Vector3, curvature: float) -> void:
	if not _moss_growth_front_applies() or voxels.is_empty():
		return
	var n: int = mini(2, voxels.size())
	for i in n:
		var h: VoxelBatch.Handle = voxels[i]
		if h == null or not h.alive:
			continue
		var xf: Transform3D = h.transform
		var along: float = float(i) * VOXEL_SIZE * 0.08 * curvature
		xf.origin += -host_normal * (VOXEL_SIZE * 0.10 * float(n - i)) \
			+ xf.basis.x * along
		var squash: Vector3 = xf.basis.get_scale()
		squash.y = maxf(VOXEL_SIZE * 0.42, squash.y * 0.78)
		xf.basis = xf.basis.orthonormalized() * Basis.from_scale(squash)
		h.set_transform(xf)
	if _stem_batch != null:
		_stem_batch.flush()


func _fern_plantlet_drift_eligible() -> bool:
	return has_plantlets and (_is_java_fern_species() or _is_bolbitis_species())


# VISUAL_TRUTH #298 — mature fern plantlets detach rarely and drift with flow.
func tick_fern_plantlet_drift(dt: float, flow_vel: Vector3) -> void:
	if AccessibilityRuntime.reduced_motion_enabled():
		return
	if not _fern_plantlet_drift_eligible():
		_plantlet_drift_motes.clear()
		return
	_tick_plantlet_drift_motes(dt, flow_vel)
	if current_height < 4 or growth_progress < 0.45 or health < 0.5 or is_dying:
		return
	_plantlet_drift_cooldown -= dt
	if _plantlet_drift_cooldown > 0.0:
		return
	_plantlet_drift_cooldown = randf_range(
		PLANTLET_DRIFT_COOLDOWN_MIN_S, PLANTLET_DRIFT_COOLDOWN_MAX_S)
	if _plantlet_drift_motes.size() >= 2:
		return
	if randf() > 0.28:
		return
	_detach_fern_plantlet(flow_vel)


func _tick_plantlet_drift_motes(dt: float, flow_vel: Vector3) -> void:
	var world: Node = _footprint_world()
	var floor_y: float = 0.12
	if world != null and world.get("SUBSTRATE_DEPTH") != null:
		floor_y = float(world.get("SUBSTRATE_DEPTH")) + 0.10
	var glide: Vector3 = flow_vel * 0.14 + Vector3(0.0, -0.035, 0.0)
	for i in range(_plantlet_drift_motes.size() - 1, -1, -1):
		var st: Dictionary = _plantlet_drift_motes[i]
		var node: Node3D = st.get("node") as Node3D
		if node == null or not is_instance_valid(node):
			_plantlet_drift_motes.remove_at(i)
			continue
		st.life = float(st.get("life", 0.0)) + dt
		var pos: Vector3 = node.global_position + glide * dt
		pos.y = maxf(pos.y, floor_y)
		node.global_position = pos
		node.rotate_y(dt * 0.35)
		var settle: bool = st.life >= PLANTLET_DRIFT_MAX_S \
			or pos.y <= floor_y + 0.02 \
			or (st.life > 6.0 and glide.length_squared() < 0.0004)
		if settle:
			_lodge_drifted_fern_plantlet(pos)
			node.queue_free()
			_plantlet_drift_motes.remove_at(i)


func _fern_plantlet_source_leaf_index() -> int:
	# Prefer oldest frond that grew a tip plantlet and has not detached yet.
	for i in _leaf_states.size():
		var st: Dictionary = _leaf_states[i]
		if bool(st.get("fern_plantlet", false)) and not bool(st.get("fern_detached", false)):
			return i
	return -1


func _leaf_group_tip_local(leaf_idx: int) -> Vector3:
	if leaf_idx < 0 or leaf_idx >= _leaf_groups.size():
		return Vector3(0.0, _get_stem_top() * 0.82, 0.0)
	var best: Vector3 = Vector3.ZERO
	var best_score: float = -INF
	var found: bool = false
	for hv in _leaf_groups[leaf_idx]:
		var h: VoxelBatch.Handle = hv as VoxelBatch.Handle
		if h == null or not h.alive:
			continue
		var p: Vector3 = h.local_pos
		var score: float = p.length_squared() + p.y * 0.35
		if score > best_score:
			best_score = score
			best = p
			found = true
	if found:
		return best
	return Vector3(0.0, _get_stem_top() * 0.82, 0.0)


func _detach_fern_plantlet(flow_vel: Vector3) -> void:
	var world: Node = _footprint_world()
	if world == null:
		return
	var leaf_idx: int = _fern_plantlet_source_leaf_index()
	if leaf_idx < 0:
		return
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var bud_col: Color = Color(0.38, 0.64, 0.34)
	if ramp.size() > 2:
		bud_col = (ramp[2] as Color).lightened(0.12)
	# PA-D04 / #649 — detach from the old frond tip, not stem-top offset.
	var start: Vector3 = to_global(_leaf_group_tip_local(leaf_idx))
	var mote := MeshInstance3D.new()
	mote.mesh = VoxelMat.get_box(Vector3(
		VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.12, VOXEL_SIZE * 0.14))
	mote.material_override = VoxelMat.make_foliage(bud_col)
	world.add_child(mote)
	mote.global_position = start + flow_vel * 0.04
	_plantlet_drift_motes.append({
		"node": mote,
		"life": 0.0,
	})
	if leaf_idx < _leaf_states.size():
		_leaf_states[leaf_idx]["fern_detached"] = true


func _lodge_drifted_fern_plantlet(world_pos: Vector3) -> void:
	var sim_d: Node = _find_sim()
	if sim_d == null:
		return
	var w: Node = _world_node(sim_d)
	if w == null or not w.has_method("spawn_seedling"):
		return
	# NATURALISM #662 — fern plantlets prefer hardscape; refuse bare sand when
	# a host exists (or when the world can answer the anchor query).
	var lodge_pos: Vector3 = world_pos
	if w.has_method("_find_nearest_hardscape_anchor"):
		var anchor: Vector3 = w.call("_find_nearest_hardscape_anchor", world_pos, 3.0)
		if anchor is Vector3 and (anchor as Vector3) != Vector3.ZERO:
			lodge_pos = anchor as Vector3
		else:
			return
	if w.has_method("fits_plant_at") \
			and not w.fits_plant_at(lodge_pos.x, lodge_pos.z, VOXEL_SIZE * 1.2, 0.25):
		return
	# PA-D07 / NATURALISM #362 — clonal plantlet σ at spawn, not sexual get_seed_config.
	var cfg: Dictionary = get_clonal_daughter_config()
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	w.spawn_seedling(lodge_pos, ramp, generation + 1, cfg)


# This individual's persistent rhizome curl, radians per segment. Always at
# least RHIZOME_CURL_MIN so the runner arcs across its host rather than
# occasionally drawing a straight line.
const RHIZOME_CURL_MIN: float = 0.07
const RHIZOME_CURL_MAX: float = 0.19


func _rhizome_curl() -> float:
	if not is_nan(_rhizome_curl_saved):
		return _rhizome_curl_saved
	var h: int = (asymmetry_seed ^ 0x5F3759DF) & 0x7FFFFFFF
	var mag: float = lerpf(RHIZOME_CURL_MIN, RHIZOME_CURL_MAX,
		float(h % 1000) / 1000.0)
	return mag if (h & 1) == 0 else -mag


# Extend the rhizome one segment further along the host. Called from growth
# instead of adding stem height: a rhizome plant answers good conditions by
# creeping further across its wood or rock, which is what makes an old
# anubias sprawl over a branch instead of standing taller. The heading drifts
# slightly each step so the runner curves with the surface rather than
# marching in a straight line.
func _extend_rhizome() -> bool:
	if is_moss_architecture():
		return false
	var profile: Dictionary = _rhizome_profile()
	var max_seg: int = clampi(int(profile.get("max_segments", RHIZOME_MAX_SEGMENTS)),
		1, RHIZOME_MAX_SEGMENTS)
	if _rhizome_segments >= max_seg:
		return false
	var step: float = float(profile.get("step", RHIZOME_STEP))
	# Curve the runner. A symmetric jitter alone can land on ~0 for a given
	# seed, which produces a rhizome marching in a dead-straight line — the
	# exact machined look this is meant to avoid. So each plant gets a
	# persistent curl (direction and magnitude from its seed, with a floor)
	# and the jitter only wobbles around it. Deterministic per plant, so a
	# reload retraces the same path.
	var bend: float = _rhizome_curl() + _node_jitter(_rhizome_segments, 0.10)
	# PA-B05 / I26.d — curl around the host normal so crawl stays surface-tangent.
	_rhizome_advance_crawl_dir(bend)
	var seg_pos: Vector3 = _clamp_growth_offset(
		_rhizome_dir * float(_rhizome_segments) * step)
	_add_rhizome_segment(seg_pos, _rhizome_dir, false)
	_rhizome_segments += 1
	_root_count = root_voxels.size()
	return true


# PA-B05 / I26.d — host normal in plant-local space. After socket grip, local Y
# seats on the host; without grip, the stored world normal is already local.
func _rhizome_surface_normal_local() -> Vector3:
	if _epiphyte_grip_applied:
		return Vector3.UP
	var n: Vector3 = _epiphyte_anchor_normal
	if n.length_squared() < 1e-8:
		return Vector3.UP
	return n.normalized()


func _rhizome_project_onto_surface(dir: Vector3) -> Vector3:
	var n: Vector3 = _rhizome_surface_normal_local()
	var d: Vector3 = dir - n * dir.dot(n)
	if d.length_squared() < 1e-8:
		var ref: Vector3 = Vector3.RIGHT
		if absf(n.dot(ref)) > 0.92:
			ref = Vector3.FORWARD
		d = n.cross(ref)
	return d.normalized()


func _rhizome_advance_crawl_dir(bend: float) -> void:
	var n: Vector3 = _rhizome_surface_normal_local()
	var d: Vector3 = _rhizome_project_onto_surface(_rhizome_dir)
	d = d.rotated(n, bend)
	_rhizome_dir = _rhizome_project_onto_surface(d)


func _rhizome_leaf_cap_per_node() -> int:
	return maxi(1, int(_rhizome_profile().get("leaf_cap_per_node", 1)))


# PA-B05 / I26.c — tip-biased attach: newest foliage claims the apex; if the
# apex is at its guild cap, creep one segment first so leaves never modulo-
# restack old nodes. Indices stay non-decreasing; occupancy respects caps
# until the runner hits its span limit (rare tip crowding after that).
func _claim_rhizome_attach_index() -> int:
	if _rhizome_attach_points.is_empty():
		return -1
	while _rhizome_node_leaf_count.size() < _rhizome_attach_points.size():
		_rhizome_node_leaf_count.append(0)
	var cap: int = _rhizome_leaf_cap_per_node()
	var idx: int = _rhizome_attach_points.size() - 1
	if int(_rhizome_node_leaf_count[idx]) >= cap:
		# Fresh apex for the next leaf (NATURALISM #646 path writing).
		if _extend_rhizome():
			idx = _rhizome_attach_points.size() - 1
			# Claim-driven creep counts as the periodic travel tick.
			_root_growth_counter = 0
		else:
			# Span capped — keep the newest leaf on the apex (may exceed cap).
			idx = _rhizome_attach_points.size() - 1
	_rhizome_node_leaf_count[idx] = int(_rhizome_node_leaf_count[idx]) + 1
	_rhizome_leaf_attach_indices.append(idx)
	return idx


func _rhizome_leaf_attach_pose(photo_offset: Vector2) -> Vector3:
	var idx: int = _claim_rhizome_attach_index()
	if idx < 0:
		return Vector3(photo_offset.x * 0.4, RHIZOME_CROWN_CLEARANCE, photo_offset.y * 0.4)
	var attach: Vector3 = _rhizome_attach_points[idx]
	var n: Vector3 = _rhizome_surface_normal_local()
	# Tangential jitter in the host plane — keeps photo_offset off the normal
	# so crown clearance (#666) is not cancelled by lateral noise.
	var ref: Vector3 = Vector3.RIGHT
	if absf(n.dot(ref)) > 0.92:
		ref = Vector3.FORWARD
	var tangent: Vector3 = n.cross(ref).normalized()
	var bitangent: Vector3 = n.cross(tangent).normalized()
	return attach + n * RHIZOME_CROWN_CLEARANCE \
		+ tangent * photo_offset.x * 0.4 \
		+ bitangent * photo_offset.y * 0.4


# PA-B04 / A26 I26.a — single segment morph for spawn and growth.
func _add_rhizome_segment(seg_pos: Vector3, dir: Vector3,
		with_holdfast_pad: bool = false) -> void:
	var profile: Dictionary = _rhizome_profile()
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var rhizome_color: Color = _rhizome_trunk_color(ramp)
	var hair_color: Color = Color(0.86, 0.84, 0.74)
	var trunk_size: Vector3 = profile.get("trunk_size",
		Vector3(VOXEL_SIZE * 0.52, VOXEL_SIZE * 0.40, VOXEL_SIZE * 0.80)) as Vector3
	var heading: Vector3 = dir
	if heading.length_squared() < 1e-8:
		heading = Vector3.RIGHT
	else:
		heading = heading.normalized()
	var seg := MeshInstance3D.new()
	seg.mesh = VoxelMat.get_box(trunk_size)
	seg.material_override = VoxelMat.make_foliage(rhizome_color)
	seg.position = seg_pos
	# Box elongate on local Z; yaw so Z faces the crawl heading.
	seg.rotation.y = atan2(heading.x, heading.z)
	var seg_handle: VoxelBatch.Handle = _bake_root_voxel(seg)
	_rhizome_voxels.append(seg_handle)
	_rhizome_trunk_voxels.append(seg_handle)
	_rhizome_attach_points.append(seg_pos)
	_rhizome_node_leaf_count.append(0)
	_rhizome_eye_state.append(RhizomeEye.DORMANT)
	if bool(profile.get("scale_cells", false)):
		_add_anubias_rhizome_scale_cells(seg_pos, heading, rhizome_color)
	# Surface-tangent hair splay (PA-B05): cross lives in the host plane;
	# cling runs into the host along -normal rather than world -Y.
	var host_n: Vector3 = _rhizome_surface_normal_local()
	var cross: Vector3 = host_n.cross(heading)
	if cross.length_squared() < 1e-8:
		cross = Vector3.RIGHT
	else:
		cross = cross.normalized()
	var hair_rows: int = maxi(1, int(profile.get("hair_rows", 2)))
	var hair_spread: float = float(profile.get("hair_spread", 0.26))
	var hair_thick: float = clampf(float(profile.get("hair_thick", 1.0)), 0.55, 1.25)
	var hair_row_gap: float = float(profile.get("hair_row_gap", 0.14))
	# Buce: whiter cling hairs (rheophyte root mat); Anubias slightly creamier.
	var cling_col: Color = hair_color.lerp(Color(0.54, 0.48, 0.36),
		0.22 if str(profile.get("guild", "")) == "buce" else 0.35)
	for side in [-1.0, 1.0]:
		for seg_r in hair_rows:
			var hair := MeshInstance3D.new()
			var r_thick: float = VOXEL_SIZE * (0.09 if seg_r == 0 else 0.065) * hair_thick
			hair.mesh = VoxelMat.get_box(Vector3(
				r_thick,
				VOXEL_SIZE * (0.20 + 0.04 * float(hair_rows - 1 - seg_r)),
				r_thick))
			hair.material_override = VoxelMat.make_foliage(
				cling_col.lightened(0.08 * float(seg_r)))
			hair.position = seg_pos \
				+ cross * side * VOXEL_SIZE * (hair_spread + float(seg_r) * hair_row_gap) \
				- host_n * VOXEL_SIZE * (0.16 + float(seg_r) * 0.20)
			hair.rotation.z = -side * (0.42 if seg_r == 0 else 0.18)
			root_voxels.append(_bake_root_voxel(hair))
	if with_holdfast_pad:
		# Spawn-only underside stub + claws (socket grip pad is separate).
		# I43: buce pad_scale > 1 reads as a denser cling mat vs Anubias.
		var pad_s: float = clampf(float(profile.get("pad_scale", 1.0)), 0.7, 1.8)
		var anchor := MeshInstance3D.new()
		anchor.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.16 * pad_s, VOXEL_SIZE * 0.12 * pad_s, VOXEL_SIZE * 0.16 * pad_s))
		anchor.material_override = VoxelMat.make_foliage(hair_color.darkened(0.20))
		anchor.position = seg_pos - host_n * VOXEL_SIZE * (0.30 * pad_s)
		root_voxels.append(_bake_root_voxel(anchor))
		for grip in [-1.0, 1.0]:
			var claw := MeshInstance3D.new()
			claw.mesh = VoxelMat.get_box(Vector3(
				VOXEL_SIZE * 0.1 * pad_s, VOXEL_SIZE * 0.16 * pad_s, VOXEL_SIZE * 0.1 * pad_s))
			claw.material_override = VoxelMat.make_foliage(hair_color.darkened(0.28))
			claw.position = seg_pos + cross * grip * VOXEL_SIZE * (0.16 * pad_s) \
				- host_n * VOXEL_SIZE * (0.42 * pad_s)
			root_voxels.append(_bake_root_voxel(claw))
		# Extra mid-pad flake for dense buce mats — still one shared builder.
		if pad_s > 1.15:
			var mat_flake := MeshInstance3D.new()
			mat_flake.mesh = VoxelMat.get_box(Vector3(
				VOXEL_SIZE * 0.22 * pad_s, VOXEL_SIZE * 0.06, VOXEL_SIZE * 0.14 * pad_s))
			mat_flake.material_override = VoxelMat.make_foliage(hair_color.darkened(0.12))
			mat_flake.position = seg_pos - host_n * VOXEL_SIZE * (0.22 * pad_s) \
				+ heading * VOXEL_SIZE * 0.06
			root_voxels.append(_bake_root_voxel(mat_flake))


func _add_root(root_ramp: Array) -> void:
	if _root_count >= _max_roots:
		return
	# Distribute angles around the full circle. As _root_count grows past
	# the original cap of 5, subsequent roots fan out into the gaps via
	# the golden-angle stride so they don't stack on the radial axes the
	# first few roots already claimed. This is the visible "established
	# plant has a denser root mat" effect.
	var angle: float
	angle = PI if _root_count == 0 else _nutrient_seeking_root_angle()
	angle += randf_range(-0.25, 0.25)
	# Lateral spread: later-grown roots reach further from the stem,
	# giving the mature plant a wider root halo just under the substrate
	# instead of all roots stacking under the trunk.
	var lateral_bias: float = 1.0 + clampf(float(_root_count) / 8.0, 0.0, 0.8)
	var depth: int = _rng_range(2, 4)
	var root_color: Color = root_ramp[0] if root_ramp.size() > 0 else Color8(60, 45, 30)
	var root_light: Color = root_ramp[1] if root_ramp.size() > 1 else Color8(80, 60, 40)
	root_color = root_color.lerp(_substrate_stain(root_color), 0.4)
	for j in depth:
		var t: float = float(j) / float(depth)
		var spread: float = t * VOXEL_SIZE * 1.2 * lateral_bias
		var mi := MeshInstance3D.new()
		var taper: float = 1.0 - t * 0.4
		mi.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.22 * taper,
			VOXEL_SIZE * 0.55,
			VOXEL_SIZE * 0.22 * taper,
		))
		var painted: Color = root_color.lerp(root_light, t * 0.3)
		if j == depth - 1:
			painted = Color(0.93, 0.91, 0.84)
		mi.material_override = VoxelMat.make_foliage(painted)
		mi.position = Vector3(
			cos(angle) * spread,
			-float(j) * VOXEL_SIZE * 0.5,
			sin(angle) * spread,
		)
		var mi_handle: VoxelBatch.Handle = _bake_root_voxel(mi)
		root_voxels.append(mi_handle)
		# Root-hair fuzz — 2 pale horizontal sub-voxels at the anchor tip.
		if j == depth - 1:
			var cross_x: float = cos(angle + PI * 0.5)
			var cross_z: float = sin(angle + PI * 0.5)
			for side in [-1.0, 1.0]:
				var hair := MeshInstance3D.new()
				hair.mesh = VoxelMat.get_box(Vector3(
					VOXEL_SIZE * 0.12, VOXEL_SIZE * 0.07, VOXEL_SIZE * 0.12))
				hair.material_override = VoxelMat.make_foliage(root_light.lightened(0.12))
				hair.position = mi_handle.local_pos + Vector3(
					cross_x * side * VOXEL_SIZE * 0.14,
					-VOXEL_SIZE * 0.06,
					cross_z * side * VOXEL_SIZE * 0.14,
				)
				var hair_handle: VoxelBatch.Handle = _bake_root_voxel(hair)
				root_voxels.append(hair_handle)
	_root_count += 1
	if root_foraging > 0.0 and _nutrient_richer_than_home(angle):
		_add_rootlet(angle + 0.22, root_color)


func _substrate_stain(fallback: Color) -> Color:
	var cfg: Node = AppServices.tank_config()
	if cfg == null or not cfg.has_method("current_substrate_profile"):
		return fallback
	var colors: Array = cfg.current_substrate_profile().get("colors", [])
	if colors.is_empty() or not (colors[0] is Color):
		return fallback
	var bed: Color = colors[0]
	if bed.v > 0.42:
		return fallback
	return bed


func _nutrient_richer_than_home(angle: float) -> bool:
	var sim: Node = _find_sim()
	if sim == null or sim.get("substrate") == null:
		return false
	var substrate: SubstrateGrid = sim.substrate
	var home: float = substrate.get_at(_world_pos)
	var probe: Vector3 = _world_pos + Vector3(cos(angle), 0.0, sin(angle)) * substrate.cell_size
	return substrate.get_at(probe) > home * 1.12


func _add_rootlet(angle: float, root_color: Color) -> void:
	for j in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.4, VOXEL_SIZE * 0.14))
		mi.material_override = VoxelMat.make_foliage(root_color if j == 0 else Color(0.93, 0.91, 0.84))
		mi.position = Vector3(cos(angle) * VOXEL_SIZE * float(j) * 0.4, -float(j) * VOXEL_SIZE * 0.35, sin(angle) * VOXEL_SIZE * float(j) * 0.4)
		root_voxels.append(_bake_root_voxel(mi))


func _add_aerial_root(at: Vector3) -> void:
	_add_stem_node_root_nub(at, 0.0)


func _nutrient_seeking_root_angle(substrate_override: SubstrateGrid = null) -> float:
	var fallback: float = float(_root_count) / 5.0 * TAU \
		if _root_count < 5 else float(_root_count) * 2.39996
	if root_foraging <= 0.0:
		return fallback
	var substrate: SubstrateGrid = substrate_override
	if substrate == null:
		var sim: Node = _find_sim()
		if sim == null or sim.get("substrate") == null:
			return fallback
		substrate = sim.substrate
	var center: float = substrate.get_at(_world_pos)
	var best_value: float = center
	var best_angle: float = fallback
	for i in 8:
		var angle: float = float(i) / 8.0 * TAU
		var probe: Vector3 = _world_pos + Vector3(cos(angle), 0.0, sin(angle)) * substrate.cell_size
		var value: float = substrate.get_at(probe)
		if value > best_value:
			best_value = value
			best_angle = angle
	if best_value - center < 0.015:
		return fallback
	return lerp_angle(fallback, best_angle, root_foraging)


func _ensure_shared_pearling_assets() -> void:
	if _shared_pearling_material != null and _shared_pearling_mesh != null \
			and _shared_pearling_mesh_medium != null:
		return
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	# Slower initial velocity so bubbles linger on leaves before ascending —
	# the giveaway of real planted-tank pearling is the brief "stuck on the
	# leaf" moment before the bubble breaks free. Combined with a wider
	# spread so a few bubbles drift sideways and bounce off neighbouring
	# voxels rather than all rocketing straight up.
	pm.initial_velocity_min = 0.06
	pm.initial_velocity_max = 0.22
	pm.gravity = Vector3(0, 0.10, 0)
	pm.spread = 22.0
	# Gentle turbulence so rising bubbles waver and weave instead of tracking
	# perfectly straight lines — the believable "wobble" of real pearling.
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.18
	pm.turbulence_noise_scale = 1.6
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.18
	# ±1px lateral wobble as bubbles rise (style guide §4, #135).
	pm.orbit_velocity_min = 0.14
	pm.orbit_velocity_max = 0.42
	# Tiny bubbles so the palette quantizer locks them into single sharp
	# pixel specks rather than soft blobs. After quantization a 0.06 scale
	# bubble at typical camera distance reads as a 1-2 pixel highlight —
	# exactly the classic pixel-art pearling look.
	# Style-guide bubble ladder: micro (pass 1) + medium (pass 2 when pearling hard).
	pm.scale_min = 0.06
	pm.scale_max = 0.12
	# Wider emission column so bubbles appear along the whole canopy rather
	# than only at the topmost tip. _setup_pearling positions the emitter
	# at the stem top; the sphere radius extends down into the foliage.
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.32
	var alpha_curve := CurveTexture.new()
	var curve := Curve.new()
	# Hold the "stuck on leaf" frame longer (high alpha plateau between 0.15
	# and 0.8 of lifetime) before the bubble fades as it ascends past the
	# canopy. Two distinct breath-out beats per emit cycle.
	curve.add_point(Vector2(0.0, 0.0))
	curve.add_point(Vector2(0.12, 0.55))
	curve.add_point(Vector2(0.55, 0.42))
	curve.add_point(Vector2(0.85, 0.22))
	curve.add_point(Vector2(1.0, 0.0))
	alpha_curve.curve = curve
	pm.alpha_curve = alpha_curve
	_shared_pearling_material = pm
	var bubble_mesh := SphereMesh.new()
	bubble_mesh.radius = 0.012
	bubble_mesh.height = 0.024
	bubble_mesh.radial_segments = 4
	bubble_mesh.rings = 2
	bubble_mesh.material = VoxelMat.make_bubble(
		Color(1.06, 1.12, 1.18, 0.30), 1.28)
	bubble_mesh.material.set_shader_parameter("o2_tint", 0.9)
	_shared_pearling_mesh = bubble_mesh
	var medium_mesh := SphereMesh.new()
	medium_mesh.radius = 0.032
	medium_mesh.height = 0.064
	medium_mesh.radial_segments = 4
	medium_mesh.rings = 2
	medium_mesh.material = VoxelMat.make_bubble(
		Color(1.08, 1.14, 1.20, 0.26), 1.32)
	medium_mesh.material.set_shader_parameter("o2_tint", 0.9)
	_shared_pearling_mesh_medium = medium_mesh


func _configure_pearling_emitter(particles: GPUParticles3D) -> void:
	_ensure_shared_pearling_assets()
	# Duplicate once per emitter so per-plant flow direction, gravity, and
	# scale ladder updates never clobber other pearling plants.
	if particles.process_material == null or particles.process_material == _shared_pearling_material:
		particles.process_material = _shared_pearling_material.duplicate()
	var bubble_mesh: SphereMesh = _shared_pearling_mesh.duplicate()
	var bubble_mat: ShaderMaterial = bubble_mesh.material.duplicate()
	bubble_mat.set_shader_parameter("bubble_color", Color(
		randf_range(0.88, 0.96), randf_range(0.93, 0.99), 1.0, _pearling_opacity))
	bubble_mesh.material = bubble_mat
	particles.draw_pass_1 = bubble_mesh
	particles.draw_passes = 1


func _setup_pearling() -> void:
	# Pearling = O2 micro-bubbles clinging to leaves in bright light.
	if _pearling_particles != null or not _pearling_eligible:
		return
	var sim_driver: Node = _find_sim()
	var w: Node = _world_node(sim_driver)
	if w != null and w.has_method("claim_pearling_emitter"):
		_pearling_particles = w.claim_pearling_emitter(self)
		if _pearling_particles == null:
			return
		_configure_pearling_emitter(_pearling_particles)
		return


func _apply_default_growth_strategy() -> void:
	# Habit-aware flowering: carpets / fine needles / plain columns stay leafy;
	# emergents, crypts/paddles, and ribbons that reach the surface may bloom.
	match leaf_form:
		"paddle", "spade", "lobed", "oval":
			# Crypts / swords — rare spathe blooms, not tip daisies.
			emergent_growth = false
			uses_flowering = true
		"needle", "downy":
			emergent_growth = false
			uses_flowering = false
		"column":
			emergent_growth = true
			uses_flowering = false
		"ribbon":
			emergent_growth = true
			uses_flowering = true
		"lance", "pinnate", "fingered":
			emergent_growth = true
			# Stem plants flower as a rare canopy event, not a permanent hat.
			uses_flowering = true
		_:
			emergent_growth = true
	if is_carpet:
		uses_flowering = false
		emergent_growth = false
	if PlantGenome.is_spore_guild(species_id):
		uses_flowering = false
	if species_id.contains("cattail"):
		uses_flowering = true
		emergent_growth = true


# Snap the complete bloom onto the live top stem transform. The handle's basis
# includes canopy layover, while its scale belongs to the stem voxel and must
# not leak into the flower.
func _stabilize_flower_against_lean(dt: float = 0.0) -> void:
	if _flower_node == null or not is_instance_valid(_flower_node):
		return
	if flower_stage == FlowerStage.NONE:
		return
	var tip := _live_top_stem_handle()
	if tip == null:
		_flower_node.position = _tip_bloom_local_pos()
		return
	var tip_basis: Basis = tip.transform.basis.orthonormalized()
	var anchor: Vector3 = tip.transform.origin + tip_basis.y * FLOWER_TIP_NEST
	anchor += _chain_offset_local(anchor.y)
	var upright: Basis = tip_basis.slerp(Basis.IDENTITY, 0.82)
	_flower_node.transform = FlowerMotion.step(
		_flower_node.transform, Transform3D(upright, anchor), dt,
		dt <= 0.0)


func _live_top_stem_handle() -> VoxelBatch.Handle:
	for i in range(voxels.size() - 1, -1, -1):
		var tip: VoxelBatch.Handle = voxels[i]
		if tip != null and tip.alive:
			return tip
	return null


# Local position of the growing tip — last stem voxel when present, else the
# lean-aware height used by growth. Nest slightly into the tip so the bloom
# reads as attached, not hovering above a thin green line.
func _tip_bloom_local_pos() -> Vector3:
	var tip := _live_top_stem_handle()
	if tip != null:
		var tip_up: Vector3 = tip.transform.basis.orthonormalized().y
		return tip.transform.origin + tip_up * FLOWER_TIP_NEST
	var rel: float = 1.0
	var lean: Vector2 = _stem_lean_offset(rel)
	return Vector3(lean.x, _get_stem_top() - VOXEL_SIZE * 0.05, lean.y)


func _at_surface_cap() -> bool:
	return top_world_y() >= water_surface_y - SURFACE_MARGIN


func _enter_canopy() -> void:
	if life_phase == LifePhase.CANOPY:
		return
	life_phase = LifePhase.CANOPY
	has_emerged = true
	# Freezing max_height here is what stopped surface pooling from ever
	# happening: the blade reached the waterline and immediately stopped,
	# so the layover had nothing but the vertical stem to bend.
	if not surface_pooling:
		max_height = current_height
	_canopy_timer = 0.0
	# Heterophylly (#1 / I08.2): swap emersed leaf form and/or leaflet count.
	# Marsilea keeps leaf_form "four_leaf" both sides — lobes carry the morph.
	var form_swap: bool = emersed_leaf_form != "" \
			and emersed_leaf_form != _submersed_leaf_form
	var lobe_swap: bool = emersed_leaflet_count > 0 \
			and emersed_leaflet_count != _submersed_leaflet_count
	if not _heterophylly_applied and (form_swap or lobe_swap):
		if form_swap:
			leaf_form = emersed_leaf_form
		if emersed_leaflet_count > 0:
			leaflet_count = emersed_leaflet_count
		leaf_thickness = minf(leaf_thickness + 0.22, 1.0)
		_heterophylly_applied = true
		if _foliage_mat != null:
			_foliage_mat.set_shader_parameter("wet_sheen_strength", 0.72)
			_foliage_mat.set_shader_parameter("palette_value", 0.78)
	_canopy_bob_amp = 0.045
	_spawn_meniscus_break()
	if uses_flowering and flower_stage == FlowerStage.NONE:
		_begin_flowering()
	elif not uses_flowering and has_method("_spawn_canopy_propagule"):
		call("_spawn_canopy_propagule")
	_apply_canopy_layover()


func _stop_canopy_bob() -> void:
	if _canopy_bob_amp < 0.001:
		return
	if _canopy_bob_tween != null and is_instance_valid(_canopy_bob_tween):
		_canopy_bob_tween.kill()
	var from_amp: float = _canopy_bob_amp
	_canopy_bob_tween = create_tween()
	_canopy_bob_tween.tween_method(func(v: float) -> void:
		_canopy_bob_amp = v, from_amp, 0.0, 0.7)


# How many voxels get pinned to the water plane when a plant reaches the
# surface. The ribbon count is the length of the surface run, and it is the
# SAME number PlantEstablish uses to size the surplus blade - if the two
# ever disagree, a pooling plant either tears (too little surplus laid) or
# pokes a stub above the waterline (too much surplus unlaid).
const CANOPY_LAY_RIBBON: int = 14
const CANOPY_LAY_OTHER: int = 3


func _apply_canopy_layover() -> void:
	# REAL_TANK_FIDELITY #113 — valli / ribbon blades that reach the surface
	# bend at the waterline and lie along it for a long run, instead of a
	# short tip lean. Other emergents keep the lighter meniscus layover.
	# Ribbon blades lay their own surface run (_ribbon_blade_segments).
	if voxels.is_empty() or _uses_ribbon_blades():
		return
	_stop_canopy_bob()
	var surface_local_y: float = water_surface_y - global_position.y
	var ribbon: bool = leaf_form == "ribbon" or species_id.contains("valli") \
		or species_id.contains("vallisneria") or species_id.contains("cattail")
	var lay_n: int = mini(voxels.size(),
		CANOPY_LAY_RIBBON if ribbon else CANOPY_LAY_OTHER)
	var lie_dir: float = 1.0 if fmod(absf(global_position.x * 12.7 + global_position.z * 3.1), 1.0) > 0.5 else -1.0
	for i in lay_n:
		var vi: int = voxels.size() - 1 - i
		var v: VoxelBatch.Handle = voxels[vi]
		if v == null or not v.alive:
			continue
		if not ribbon and v.local_pos.y < surface_local_y - VOXEL_SIZE * 0.45:
			continue
		var t: float = float(i) / float(maxi(1, lay_n - 1))
		var lean: float
		var along: float
		if ribbon:
			# Bend to nearly horizontal, then slide along the surface.
			lean = lerpf(0.35, 1.45, t)
			along = VOXEL_SIZE * lerpf(0.15, 2.8, t * t)
		else:
			lean = lerpf(0.22, 0.68, t)
			along = VOXEL_SIZE * lerpf(0.06, 0.14, t)
		var xform: Transform3D = v.transform
		xform.basis = Basis(Vector3.RIGHT, -lean * lie_dir) * xform.basis
		var target_y: float = surface_local_y + VOXEL_SIZE * lerpf(0.02, 0.10, t) if ribbon \
			else v.local_pos.y + VOXEL_SIZE * lerpf(0.06, 0.14, t)
		xform.origin.y = target_y
		if ribbon:
			xform.origin.x += along * lie_dir
			xform.basis = Basis(Vector3.FORWARD, lerpf(0.0, 0.35, t) * lie_dir) * xform.basis
		v.set_transform(xform)
	if not _leaf_groups.is_empty():
		var trail: Array = _leaf_groups[_leaf_groups.size() - 1]
		for li in trail.size():
			var leaf_h: VoxelBatch.Handle = trail[li]
			if leaf_h == null or not leaf_h.alive:
				continue
			var lt: float = float(li) / float(maxi(1, trail.size() - 1))
			var leaf_xform: Transform3D = leaf_h.transform
			leaf_xform.origin.y = surface_local_y + VOXEL_SIZE * 0.04
			leaf_xform.origin.x += lie_dir * VOXEL_SIZE * lt * (1.6 if ribbon else 0.45)
			leaf_xform.basis = Basis(Vector3.RIGHT, -0.9 * lie_dir) * leaf_xform.basis
			leaf_h.set_transform(leaf_xform)
	if _stem_batch != null:
		_stem_batch.flush()


func _spawn_meniscus_break() -> void:
	# 1–2 emergent stem voxels above the meniscus — wet sheen read.
	if not emergent_growth:
		return
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var surface_local_y: float = water_surface_y - global_position.y
	var stem_top: float = _get_stem_top()
	if stem_top >= surface_local_y + VOXEL_SIZE * 1.6:
		return
	var break_count: int = 2 + (1 if randf() < 0.35 else 0)
	# Ribbon blades break the surface themselves and lie along it; the
	# separate break cubes floated unattached above the crown. The growth is
	# still booked so biomass is what it always was.
	if _uses_ribbon_blades():
		current_height += break_count
		return
	var wet_col: Color = (ramp[4] if ramp.size() > 4 else ramp[-1] as Color).lightened(0.16)
	for i in break_count:
		var y: float = maxf(stem_top, surface_local_y - VOXEL_SIZE * 0.12) \
			+ float(i + 1) * VOXEL_SIZE * 0.82
		var mi := MeshInstance3D.new()
		mi.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * (0.88 if i < break_count - 1 else 0.96),
			VOXEL_SIZE * (0.88 if i < break_count - 1 else 1.05),
			VOXEL_SIZE * (0.88 if i < break_count - 1 else 0.96)))
		mi.material_override = VoxelMat.make_foliage(wet_col)
		if i == break_count - 1:
			var rim: ShaderMaterial = (mi.material_override as ShaderMaterial).duplicate()
			rim.set_shader_parameter("color_vibrancy", 1.42)
			mi.material_override = rim
		mi.position = Vector3(
			randf_range(-VOXEL_SIZE * 0.06, VOXEL_SIZE * 0.06),
			y,
			randf_range(-VOXEL_SIZE * 0.06, VOXEL_SIZE * 0.06),
		)
		_register_stem_voxel(mi)
		current_height += 1
	var ring := MeshInstance3D.new()
	ring.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.7, 0.01, VOXEL_SIZE * 0.7))
	ring.material_override = VoxelMat.make_translucent(Color(0.86, 0.92, 0.94, 0.32))
	ring.position = Vector3(0.0, surface_local_y, 0.0)
	add_child(ring)


func _enter_senescence() -> void:
	if life_phase == LifePhase.SENESCENT or is_dying:
		return
	if dormancy_type != PlantGenome.DORMANCY_NONE:
		_enter_dormant_bulb()
		return
	life_phase = LifePhase.SENESCENT
	sway_amplitude *= 0.42
	_apply_sway_personality()
	if _pearling_active and _pearling_particles != null:
		_pearling_active = false
		_pearling_particles.emitting = false
		if _pearling_particles.draw_passes > 1:
			_pearling_particles.draw_passes = 1
	_begin_dying()


func _finish_reproduction_cycle() -> void:
	if monocarpic:
		_enter_senescence()
	else:
		has_flower = false
		flower_stage = FlowerStage.NONE
		_canopy_timer = 0.0
		_seeds_cast_this_cycle = 0


func _grow_one() -> bool:
	if current_height >= max_height:
		return false
	if emergent_growth and _at_surface_cap():
		return false
	if is_dying or _melt_active:
		return false

	var rel: float = float(current_height) / float(maxi(1, max_height - 1))
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var age_frac: float = 0.0  # new growth = age 0
	# Etiolation is applied only to tissue placed from this point onward.
	# Existing handles are never transformed, so a light change cannot teleport
	# a mature stem. Old genomes have sensitivity=0 and retain exact spacing.
	var etiolation: float = _current_etiolation()
	var base_leaf_scale: float = leaf_size_mult
	var base_leaf_form: String = leaf_form
	if heteroblasty_node > 0:
		_heteroblasty_adult = _heteroblasty_adult or current_height >= heteroblasty_node
		var stage_form: String = adult_leaf_form if _heteroblasty_adult else juvenile_leaf_form
		if stage_form != "":
			leaf_form = stage_form
	# Crypt heart recovery flush overrides heteroblasty for N new leaves.
	if _recovery_leaves_remaining > 0 and _recovery_leaf_form != "":
		leaf_form = _recovery_leaf_form
	leaf_size_mult *= lerpf(1.0, 0.62, etiolation)

	# Apply health-based color shift.
	var effective_ramp: Array = ramp
	if _health_smooth < 0.7:
		effective_ramp = _build_stressed_ramp(ramp)
	# Red intensification — plants with red_potential > 0 shift their bright
	# half of the ramp toward red/orange/magenta as light + CO2 + low-N drive
	# anthocyanin synthesis in real life. The visible result is the
	# "advanced planted tank" look: Rotala H'ra tips going orange, Ludwigia
	# Super Red staying solid red, Alternanthera reineckii blushing pink.
	if red_potential > 0.0:
		effective_ramp = _red_boosted_ramp(effective_ramp)
	if _recovery_flush:
		_recovery_flush = false
		var flushed: Array = []
		for ri in effective_ramp.size():
			var rc: Color = effective_ramp[ri]
			if ri >= effective_ramp.size() - 2:
				rc = rc.lightened(0.22)
				rc.s = minf(rc.s * 1.12, 1.0)
			flushed.append(rc)
		effective_ramp = flushed

	# Tropism vector field (#1): light + up + flow → lateral placement lean.
	var photo_offset: Vector2 = _tropism_lateral_offset()

	# Trim response: if a recent nibble cut the top off, this growth tick
	# spawns a side shoot from the cut node instead of resuming vertical
	# growth. The lateral cluster reads as the plant pushing a branch
	# where its apical bud was lost. current_height is NOT incremented —
	# we let the main stem resume from the next tick.
	if _reiteration_pending_node >= 0:
		_grow_side_shoot_at(effective_ramp, _reiteration_pending_node, photo_offset)
		_reiteration_pending_node = -1
		leaf_size_mult = base_leaf_scale
		leaf_form = base_leaf_form
		return true
	if not _pending_trim_nodes.is_empty():
		var cut_y: int = _pending_trim_nodes.pop_front()
		# Stem-skeleton plants already queued the real axillary buds under
		# the cut (_sync_skeleton_after_loss); those grow below instead of a
		# second, position-less legacy shoot.
		if not (_is_stem_skeleton and not _pending_axillary.is_empty()):
			_grow_side_shoot_at(effective_ramp, cut_y, photo_offset)
			leaf_size_mult = base_leaf_scale
			leaf_form = base_leaf_form
			return true
	# Released axillary buds (apical dominance lifted by a cut, the surface,
	# or rich nutrients) spend this growth step as a side shoot.
	if not _pending_axillary.is_empty():
		var bud_node: int = _pending_axillary.pop_front()
		if bud_node < skeleton.node_count():
			_grow_axillary_shoot(effective_ramp, bud_node)
		leaf_size_mult = base_leaf_scale
		leaf_form = base_leaf_form
		return true
	# Stem skeleton: the chain decides where this node sits laterally.
	if _is_stem_skeleton:
		photo_offset = _place_skeleton_node(rel)

	match leaf_form:
		"paddle":
			_grow_paddle_leaf(effective_ramp, age_frac, rel, photo_offset)
		"ribbon":
			_grow_ribbon_leaf(effective_ramp, age_frac, rel, photo_offset)
		"lance":
			_grow_lance_pair(effective_ramp, age_frac, rel, photo_offset)
		"needle":
			_grow_needle_leaf(effective_ramp, age_frac, rel, photo_offset)
		"spade":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "spade")
		"cordate":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "cordate")
		"pinnate":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "pinnate")
		"starburst":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "starburst")
		"four_leaf":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "four_leaf")
		"fingered":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "fingered")
		"downy":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "downy")
		"round":
			if _is_lotus_species():
				_grow_lotus_leaf(effective_ramp, age_frac, rel, photo_offset)
			else:
				_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "round")
		"lotus":
			_grow_lotus_leaf(effective_ramp, age_frac, rel, photo_offset)
		"oval":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "oval")
		"lobed":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, "lobed")
		"java_moss", "christmas_moss", "weeping_moss", "flame_moss", "feathery":
			_grow_shaped_leaf(effective_ramp, age_frac, rel, photo_offset, leaf_form)
		_:
			_grow_column_voxel(effective_ramp, rel, photo_offset)
	if _moss_growth_front_applies():
		_apply_moss_frond_growth_front()
	if _recovery_leaves_remaining > 0:
		_recovery_leaves_remaining -= 1
		if _recovery_leaves_remaining <= 0:
			_recovery_leaf_form = ""
	leaf_size_mult = base_leaf_scale
	leaf_form = base_leaf_form
	# Morphological elaboration from lineage + health:
	# mature, thriving lineages occasionally add accessory modules
	# (side fronds / branchlets / nodules) so architecture complexity
	# becomes visibly heritable over short runs.
	if generation >= 2 and _health_smooth > 0.58:
		var evo_chance: float = clampf(0.07 + float(generation) * 0.015, 0.07, 0.24)
		if randf() < evo_chance:
			_add_evolutionary_accessory(effective_ramp, rel, photo_offset)

	if _stem_node_roots_apply(rel):
		var lean_nr: Vector2 = _stem_lean_offset(rel)
		_add_stem_node_root_nub(Vector3(
			lean_nr.x,
			float(current_height) * VOXEL_SIZE * 0.82 + _internode_extension_y,
			lean_nr.y),
			_phyllotaxis_base_yaw(current_height))
	if is_carpet:
		_refresh_carpet_stolon_links(effective_ramp)
	current_height += 1
	_peak_biomass = maxi(_peak_biomass, biomass())
	if _damage_episode_active and biomass() >= int(float(_peak_biomass) * 0.9):
		_damage_episode_active = false
	# PA-B03 / A37.2 — rosette crowns are zero-internode; height is leaf count.
	# PA-C01 / NATURALISM #3/#31 — heritable internode_len × light plasticity.
	# Applied after placement so already-baked tissue never teleports (same
	# contract as etiolation). Default gene 1.0 is a no-op on spacing.
	if not _is_rosette:
		var gene: float = _internode_gene()
		_internode_extension_y += VOXEL_SIZE * (
			_internode_form_factor() * (gene - 1.0) + 0.65 * etiolation * gene)
		# PA-C03 / NATURALISM #16 — taller-neighbor shade races for height.
		# Form plasticity only; rate still takes shade once via soft-min
		# f_light (PA-A07 Cause B — do not tax growth_nutrient here).
		_internode_extension_y += _overtop_internode_delta()
	if _is_stem_skeleton and not skeleton.has_replay():
		_internode_extension_y = maxf(_internode_extension_y + _light_internode_delta(),
			-float(current_height) * VOXEL_SIZE * 0.12)
		_finish_stem_internode_dominance()
	_rebuild_auxin_profile(skeleton.apex_present if _is_stem_skeleton else true)
	_cast_root_shadow()

	# Root growth: add a root every 3-4 stem voxels. As the plant matures
	# (current_height climbs), bump the root cap so the root mat keeps
	# spreading laterally — established planted-tank specimens visibly
	# carpet the substrate under their stem with roots, not just have
	# a tight bundle directly below.
	_root_growth_counter += 1
	# Epiphytes spend growth travelling, not rooting: every third node the
	# rhizome creeps one more segment across its host, so a mature anubias
	# sprawls along the branch it was tied to instead of piling leaves on one
	# spot. Once the runner hits its span it goes back to thickening up.
	if is_epiphyte:
		# Moss pads colonize via tip fronts, not vascular rhizome crawl (PA-B09).
		if is_moss_architecture():
			return true
		if _root_growth_counter >= 3:
			_root_growth_counter = 0
			_extend_rhizome()
		return true
	# Lift the cap to 5 + ceil(height/4), maxing at 12. So a 4-voxel
	# sapling has the original 5-root cap; a 28-voxel sword can grow up
	# to 12 root columns spreading well past the stem.
	_max_roots = clampi(5 + int(ceil(float(current_height) / 4.0)), 5, 12)
	if _root_growth_counter >= 3 and _root_count < _max_roots:
		_root_growth_counter = 0
		var root_ramp: Array = [ramp[0].darkened(0.3), ramp[0].darkened(0.15)]
		_add_root(root_ramp)

	return true


func _grow_column_voxel(ramp: Array, rel: float, photo_offset: Vector2) -> void:
	# The plainest growth form — moss, and the fallback for any leaf form that
	# bails. It used to be a perfectly straight stack of identical cubes all
	# bowing along +X, which is the most obviously procedural thing in the
	# tank. Three cheap corrections: taper toward the tip, wander a little,
	# and lean the way this individual leans.
	var ramp_idx: int = clampi(int(rel * 5.0), 0, 5)
	var color: Color = _micro_vary_color(ramp[ramp_idx] as Color, current_height)
	var etio: float = _current_etiolation()
	if etio > 0.05:
		color = color.lightened(0.32 * etio)
		color.s *= lerpf(1.0, 0.5, etio)
	if _moss_growth_front_applies() and current_height >= maxi(1, max_height - 1):
		var tip_k: float = clampf(growth_progress, 0.0, 1.0)
		color = color.lightened(0.06 + 0.44 * tip_k)
	var mi := MeshInstance3D.new()
	# Quantised to 4 steps so VoxelMat's box cache stays small — a continuous
	# taper would mint a new mesh per node.
	var taper_step: int = clampi(int(rel * 4.0), 0, 3)
	var thickness: float = VOXEL_SIZE * (1.0 - 0.11 * float(taper_step))
	mi.mesh = VoxelMat.get_box(Vector3(thickness, VOXEL_SIZE, thickness))
	mi.material_override = VoxelMat.make_foliage(color)
	var lean: Vector2 = _stem_lean_offset(rel)
	var wander: float = VOXEL_SIZE * 0.16
	mi.position = _clamp_growth_offset(Vector3(
		lean.x + photo_offset.x + _node_jitter(current_height, wander),
		# Y spacing stays exactly one voxel: _recalc_height() reads the column
		# index straight back out of local_y / VOXEL_SIZE.
		current_height * VOXEL_SIZE + _internode_extension_y + VOXEL_SIZE * 0.5,
		lean.y + photo_offset.y + _node_jitter(current_height + 7919, wander),
	))
	_register_stem_voxel(mi)


func _current_etiolation() -> float:
	if etiolation_sensitivity <= 0.0:
		return 0.0
	var low_light: float = clampf((0.48 - _light_avg) / 0.38, 0.0, 1.0)
	return low_light * etiolation_sensitivity


# Marsilea / four_leaf lobe count (I08.1). 0 genome = classic 4-clover.
# Submerged 1–2 with light bias; juvenile override; canopy uses emersed count.
func _effective_leaflet_count() -> int:
	if _heterophylly_applied and emersed_leaflet_count > 0:
		return clampi(emersed_leaflet_count, 1, LeafShapes.TEMPLATE_MAX_LOBES)
	if heteroblasty_node > 0 and not _heteroblasty_adult \
			and juvenile_leaflet_count > 0:
		return clampi(juvenile_leaflet_count, 1, LeafShapes.TEMPLATE_MAX_LOBES)
	if leaflet_count <= 0:
		return LeafShapes.TEMPLATE_MAX_LOBES
	var base: int = clampi(leaflet_count, 1, LeafShapes.TEMPLATE_MAX_LOBES)
	# Optional light-biased draw for submerged 1–2 lobe carpets.
	if base <= 2 and not _heterophylly_applied:
		return 2 if _light_avg >= 0.45 else 1
	return base


func _rebuild_auxin_profile(apex_present: bool = true) -> void:
	# Called only when architecture changes; never from tick().
	_auxin_by_node.resize(current_height)
	for i in current_height:
		var distance: int = current_height - 1 - i
		_auxin_by_node[i] = auxin_dominance * exp(-float(distance) * 0.55) \
			if apex_present else 0.0
	_auxin_rebuild_count += 1


func auxin_at_node(node_index: int) -> float:
	if node_index < 0 or node_index >= _auxin_by_node.size():
		return 0.0
	return _auxin_by_node[node_index]


# PA-B01 / NATURALISM #4 — opt-in polar-auxin gate. Dominance 0 keeps the
# legacy distance-zone behaviour (skeleton floor) without per-node lockout.
func _lateral_auxin_gate() -> float:
	if auxin_dominance <= 0.0:
		return 0.0
	return maxf(AUXIN_LATERAL_GATE_MIN, auxin_dominance * AUXIN_LATERAL_GATE_FRAC)


func _auxin_suppresses_lateral(node_idx: int) -> bool:
	var gate: float = _lateral_auxin_gate()
	if gate <= 0.0:
		return false
	return auxin_at_node(node_idx) >= gate


# After an internode: monopodial restores the tip and may release a distant
# bud; sympodial ends the article and hands leadership to a sub-apical
# renewal bud (NATURALISM #2). Stem path only — BranchPlant stays out of
# Rotala/Ludwigia (packets A04 / A38).
func _finish_stem_internode_dominance() -> void:
	if sympodial:
		_begin_sympodial_handoff()
	else:
		skeleton.restore_apex()
		_maybe_release_axillary_bud(randf())


func _begin_sympodial_handoff() -> void:
	var tip: int = skeleton.last_vertical_index()
	# Spend this article's tip so auxin collapses, then liberate the
	# renewal bud. Apex is restored so the next internode can start a
	# new article; the queued lateral is the handoff shoot.
	skeleton.apex_present = false
	_rebuild_auxin_profile(false)
	if tip >= 2 and _pending_axillary.size() < MAX_PENDING_TRIM_NODES:
		var renewal: int = tip - 1
		if skeleton.release_bud_at(renewal):
			_pending_axillary.append(renewal)
			_sympodial_handoff_count += 1
	skeleton.restore_apex()


# Naturalism #761 — per-voxel hue/value jitter keyed off asymmetry_seed.
# Kept tiny (± one palette-ish step) so clumps read organic, not noisy.
func _micro_vary_color(base: Color, voxel_key: int) -> Color:
	var h: int = (asymmetry_seed ^ (voxel_key * 2654435761) ^ 0x9E3779B9) & 0x7FFFFFFF
	var dh: float = (float(h % 2000) / 1000.0 - 1.0) * 0.03
	var dv: float = (float(int(float(h) / 2000.0) % 2000) / 1000.0 - 1.0) * 0.03
	var c: Color = base
	c.h = wrapf(c.h + dh, 0.0, 1.0)
	c.v = clampf(c.v + dv, 0.05, 1.0)
	return c


# Lateral shoot pushed from a cut node after a fish nibbles the apex.
# Spawns 2-3 angled voxels off to one side at the cut height, plus a
# tip leaf cluster baked into the foliage MultiMesh so the side shoot
# is visibly alive (not just a stub). Doesn't change current_height —
# the main stem regrows on subsequent ticks.
func _grow_side_shoot_at(ramp: Array, cut_y: int, photo_offset: Vector2,
		node_idx: int = -1) -> void:
	if node_idx >= 0 and node_idx < skeleton.node_count():
		_grow_axillary_shoot(ramp, node_idx)
		return
	var theta: float = randf() * TAU
	var dx: float = cos(theta)
	var dz: float = sin(theta)
	var ramp_idx: int = clampi(maxi(2, int(cut_y / 3.0)), 0, ramp.size() - 1)
	var stem_color: Color = ramp[ramp_idx].lightened(0.24)
	var shoot_len: int = 2 + (1 if randf() < 0.5 else 0)
	var base_y: float = float(cut_y) * VOXEL_SIZE
	for j in shoot_len:
		var t: float = float(j) / float(maxi(1, shoot_len))
		var mi := MeshInstance3D.new()
		var thickness: float = lerpf(0.38, 0.26, t)
		mi.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * thickness,
			VOXEL_SIZE * 0.65,
			VOXEL_SIZE * thickness))
		mi.material_override = VoxelMat.make_foliage(stem_color)
		var reach: float = VOXEL_SIZE * 0.5 * float(j + 1)
		mi.position = _clamp_growth_offset(Vector3(
			photo_offset.x + dx * reach,
			base_y + VOXEL_SIZE * 0.3 * float(j + 1),
			photo_offset.y + dz * reach))
		_register_stem_voxel(mi)
	# Tip cluster — a couple of leaf voxels baked into the foliage batch
	# so the side shoot reads as a sprouting twig with new growth.
	var tip_node := Node3D.new()
	tip_node.position = _clamp_growth_offset(Vector3(
		photo_offset.x + dx * VOXEL_SIZE * 0.5 * float(shoot_len + 1),
		base_y + VOXEL_SIZE * 0.3 * float(shoot_len + 1),
		photo_offset.y + dz * VOXEL_SIZE * 0.5 * float(shoot_len + 1)))
	tip_node.rotation.y = theta
	var leaf_color: Color = ramp[clampi(ramp.size() - 2, 0, ramp.size() - 1)].lightened(0.3)
	var tip_voxels: Array = []
	for k in 3:
		var lv := MeshInstance3D.new()
		lv.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.32, VOXEL_SIZE * 0.22, VOXEL_SIZE * 0.32))
		lv.material_override = VoxelMat.make_foliage(leaf_color.lightened(0.04 * float(k)))
		lv.position = Vector3(
			VOXEL_SIZE * 0.18 * float(k),
			VOXEL_SIZE * 0.18 * float(k),
			0.0)
		tip_voxels.append(lv)
	_leaf_groups.append(_bake_leaf(tip_node, tip_voxels))
	_leaf_ages.append(_t)
	_register_leaf_age(_t)
	tip_node.free()


# Animate a freshly-spawned leaf node from a curled-up start (small scale,
# tilted forward like a rolled-up shoot) into its full open pose. Real
# aquatic plants unfurl new leaves over a day or two; we compress that to
# ~1.6 sim seconds so the player visibly sees fresh growth "opening." Uses
# a Tween so each leaf manages its own animation lifecycle — no per-frame
# bookkeeping in tick().
func _animate_leaf_unfurl(leaf_node: Node3D) -> void:
	if leaf_node == null:
		return
	var final_scale: Vector3 = leaf_node.scale
	leaf_node.scale = Vector3(0.15, 0.25, 0.15)
	# Tiny initial forward pitch — the rolled-up shoot pose. Pivot is at
	# the leaf base since LeafShapes builds the leaf extending outward
	# from there, so a pitch tilts it inward toward the stem and reads as
	# "still rolled."
	var orig_rot: Vector3 = leaf_node.rotation
	leaf_node.rotation = orig_rot + Vector3(deg_to_rad(-35.0), 0.0, 0.0)
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(leaf_node, "scale", final_scale, 1.6) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(leaf_node, "rotation", orig_rot, 1.4) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# Lazily create the per-plant foliage MultiMesh batch (one draw call for all of
# this plant's leaf voxels). The foliage_mm shader keeps the GPU current-sway.
func _ensure_foliage_batch() -> VoxelBatch:
	if _foliage_batch == null:
		if _foliage_mat == null:
			_foliage_mat = ShaderMaterial.new()
			_foliage_mat.shader = load("res://shaders/foliage_mm.gdshader") as Shader
			_foliage_mat.set_shader_parameter("sway_phase_offset", _phase)
			_foliage_mat.set_shader_parameter("red_potential", red_potential)
			VoxelMat.register_foliage_mm(_foliage_mat)
			var broad_leaf: bool = leaf_form in [
				"paddle", "oval", "round", "lotus", "spade", "cordate", "lobed", "fingered",
			]
			_foliage_mat.set_shader_parameter("caustic_leaf", 1.0 if broad_leaf else 0.12)
			if leaf_thickness > 0.62 or leaf_form in ["paddle", "oval", "spade", "cordate"]:
				_foliage_mat.set_shader_parameter("edge_bias", 0.75)
			elif leaf_form in ["needle", "ribbon", "lance", "downy", "feathery",
					"christmas_moss", "weeping_moss", "flame_moss"]:
				_foliage_mat.set_shader_parameter("edge_bias", -0.7)
			if iridescence > 0.01:
				_foliage_mat.set_shader_parameter("iridescence", iridescence)
			var vein_k: float = 0.0
			if leaf_form in ["paddle", "lance", "spade", "lobed", "cordate", "oval"]:
				vein_k = 0.58 if leaf_form in ["paddle", "lance", "spade"] else 0.44
			_foliage_mat.set_shader_parameter("leaf_axis_veins", vein_k)
			var two_faced: Dictionary = _two_faced_leaf_tints()
			if not two_faced.is_empty():
				var under_col: Color = two_faced["under"]
				_foliage_mat.set_shader_parameter("underside_tint", Vector3(under_col.r, under_col.g, under_col.b))
				_foliage_mat.set_shader_parameter("underside_amount", 0.92)
			elif underside_tone is Color:
				var under_col: Color = underside_tone
				_foliage_mat.set_shader_parameter("underside_tint", Vector3(under_col.r, under_col.g, under_col.b))
				_foliage_mat.set_shader_parameter("underside_amount", 0.82)
		_apply_sway_personality()
		# RGBA custom data is the bounded per-leaf visual channel. R starts with
		# geometric thickness; later channels remain available without materials.
		# Ribbon crowns: every blade is its own organ (desynchronised sway) and
		# carries margin / midrib shading so overlapping blades separate.
		if _uses_ribbon_blades():
			_foliage_mat.set_shader_parameter("chain_desync", 1.0)
			_foliage_mat.set_shader_parameter("blade_shade", 0.75)
		_foliage_batch = VoxelBatch.new(self, _foliage_mat,
			384 if _uses_ribbon_blades() else 256, true)
		_apply_visibility_range_to(_foliage_batch.mmi)
	return _foliage_batch


# Curl relative to the midrib so translating or turning a blade never pulls
# its stalk away from the stem. Scale each box locally after composition.
func _curled_leaf_frame(frame: Transform3D) -> Transform3D:
	if leaf_form in ["paddle", "spade", "oval", "cordate"]:
		var curl_sign: float = 1.0 if asymmetry_seed % 2 == 0 else -1.0
		frame.basis = frame.basis.rotated(frame.basis.y.normalized(), curl_sign * 0.12)
	return frame


# Bake a freshly-built leaf into the foliage MultiMesh. LeafShapes returns
# MeshInstance3D *templates* (positioned relative to leaf_node, never added to
# the tree); we read each one's transform, box size and color, fold in
# leaf_node's orientation, push it into the batch as an instance, then free the
# template. Returns the list of handles so the leaf can be shed as a unit. The
# leaf_node itself is a transient transform holder — the caller frees it.
func _bake_leaf(leaf_node: Node3D, leaf_voxels: Array) -> Array:
	var batch := _ensure_foliage_batch()
	var leaf_xform: Transform3D = _curled_leaf_frame(leaf_node.transform)
	var group: Array = []
	var leaf_phase: float = _stable_leaf_phase(leaf_xform.origin, _leaf_groups.size())
	var thin: float = _shade_thin_mult()
	var voxel_i: int = 0
	for v in leaf_voxels:
		var mi: MeshInstance3D = v as MeshInstance3D
		if mi == null:
			continue
		var size := Vector3(VOXEL_SIZE, VOXEL_SIZE, VOXEL_SIZE)
		var bm := mi.mesh as BoxMesh
		if bm != null:
			size = bm.size
		var col: Color = mi.get_meta("foliage_base_color", Color(1, 1, 1, 1))
		if not mi.has_meta("foliage_base_color"):
			var sm := mi.material_override as ShaderMaterial
			if sm != null:
				var a = sm.get_shader_parameter("albedo")
				if a != null:
					col = a
		var inst_xform: Transform3D = leaf_xform * mi.transform
		var scaled := inst_xform.scaled_local(size)
		var baked_color: Color = _apply_baked_self_occlusion(
			_voxel_depth_jitter(col, inst_xform.origin), inst_xform.origin)
		var handle: VoxelBatch.Handle = batch.add(scaled, baked_color)
		var init_light_dose: float = clampf(
			inst_xform.origin.y / maxf(float(max_height) * VOXEL_SIZE, 1.0), 0.15, 0.85)
		handle.set_custom_data(Color(
			_leaf_thickness(size, voxel_i, leaf_voxels.size()) * thin, leaf_phase,
			init_light_dose, _leaf_flex_weight(inst_xform.origin.y)))
		group.append(handle)
		voxel_i += 1
		mi.queue_free()
	batch.flush()
	return group


# Bake a leaf from a LeafShapes data-only template (PLANT_SYSTEMS_50 #23).
# Identical output to _bake_leaf minus the throwaway MeshInstance3D, BoxMesh
# lookup and ShaderMaterial round-trip per voxel: the shared template carries
# the local transform and box size, and the base color resolves here so this
# plant's live ramp, leaf age and per-leaf variegation roll stay out of the
# cache.
func _bake_leaf_template(leaf_xform: Transform3D, template: Array,
		ramp: Array, age_frac: float, mods: Dictionary) -> Array:
	leaf_xform = _curled_leaf_frame(leaf_xform)
	var batch := _ensure_foliage_batch()
	var group: Array = []
	var leaf_phase: float = _stable_leaf_phase(leaf_xform.origin, _leaf_groups.size())
	var defer_upload: bool = template.size() >= LEAF_BAKE_DEFER_THRESHOLD
	var thin: float = _shade_thin_mult()
	var voxel_i: int = 0
	for v in template:
		if _leaf_has_holes() and voxel_i % 5 == 2 and voxel_i > 1 \
				and voxel_i + 2 < template.size():
			voxel_i += 1
			continue
		var lv: LeafShapes.LeafVoxel = v
		var inst_xform: Transform3D = leaf_xform * lv.xform
		var scaled := inst_xform.scaled_local(lv.size)
		var color: Color = _voxel_depth_jitter(
			lv.base_color(ramp, age_frac, mods), inst_xform.origin)
		if mods.get("two_faced", false):
			color = _two_faced_voxel_color(color, lv, mods)
		if mods.get("emersed_waxy", false):
			color = color.lightened(0.11)
			color.s = minf(color.s * 0.78, 1.0)
		color = _apply_baked_self_occlusion(color, inst_xform.origin)
		var handle: VoxelBatch.Handle = batch.add_deferred(scaled, color) if defer_upload \
			else batch.add(scaled, color)
		var init_light_dose: float = clampf(
			inst_xform.origin.y / maxf(float(max_height) * VOXEL_SIZE, 1.0), 0.15, 0.85)
		handle.set_custom_data(Color(
			_leaf_thickness(lv.size, voxel_i, template.size()) * thin, leaf_phase,
			init_light_dose, _leaf_flex_weight(inst_xform.origin.y)))
		group.append(handle)
		voxel_i += 1
	if defer_upload:
		# The growth step that admitted this leaf pays for its first bounded
		# chunk. Remaining chunks consume later tank-wide growth slots.
		batch.process_deferred_writes(LEAF_BAKE_CHUNK_SIZE)
	else:
		batch.flush()
	return group


func _leaf_has_holes() -> bool:
	var hole_id: String = species_id.to_lower()
	return hole_id.contains("lace") or hole_id.contains("fenestra") \
		or hole_id.contains("madagasc") or hole_id.begins_with("aponogeton")


func _leaf_thickness(size: Vector3, voxel_i: int, voxel_count: int) -> float:
	# Geometry provides the baseline; the middle of a leaf/petiole receives a
	# small deterministic boost so its fake transmission cannot look paper-thin.
	var sorted_dims: Array[float] = [absf(size.x), absf(size.y), absf(size.z)]
	sorted_dims.sort()
	var geometric: float = clampf(sorted_dims[0] / maxf(VOXEL_SIZE * 0.55, 0.001), 0.0, 1.0)
	var center: float = 1.0 - absf((float(voxel_i) + 0.5) / maxf(float(voxel_count), 1.0) * 2.0 - 1.0)
	return clampf(maxf(geometric, center * 0.62), 0.0, 1.0)


func _leaf_flex_weight(local_y: float) -> float:
	# This is stored once in MultiMesh custom data, not recalculated per frame.
	# Ribbon blades use leaf_length while stem plants use max_height, so both
	# begin firmly rooted and get progressively more compliant toward the tip.
	var span: float = maxf(float(maxi(max_height, leaf_length)) * VOXEL_SIZE,
		VOXEL_SIZE * 2.0)
	return clampf((local_y + VOXEL_SIZE * 0.45) / span, 0.0, 1.0)


func _stable_leaf_phase(origin: Vector3, leaf_index: int) -> float:
	# Pure hash of persistent geometry/order: stable across frames and save
	# rebuilds, with one phase shared by all voxels belonging to a leaf.
	var seed_value: float = origin.x * 12.9898 + origin.y * 37.719 \
		+ origin.z * 19.913 + float(leaf_index) * 7.123 + float(asymmetry_seed) * 0.001
	return fposmod(sin(seed_value) * 43758.5453, 1.0)


func _apply_baked_self_occlusion(color: Color, origin: Vector3) -> Color:
	var cell := Vector3i(
		floori(origin.x / 0.36), floori(origin.y / 0.36), floori(origin.z / 0.36))
	var local_density: int = 0
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				local_density += int(_crown_density_cells.get(
					cell + Vector3i(dx, dy, dz), 0))
	var own: int = int(_crown_density_cells.get(cell, 0))
	var shade: float = 1.0
	if own >= 2:
		shade = lerpf(1.0, 0.72, clampf(float(local_density) / 12.0, 0.0, 1.0))
	var span: float = maxf(float(maxi(max_height, 4)) * VOXEL_SIZE, VOXEL_SIZE * 2.0)
	var low: float = 1.0 - clampf(origin.y / span, 0.0, 1.0)
	shade *= lerpf(1.0, 0.58, low)
	if _crown_density_cells.has(cell):
		_crown_density_cells[cell] = mini(int(_crown_density_cells[cell]) + 1, 6)
	elif _crown_density_cells.size() < CROWN_DENSITY_CELL_CAP:
		_crown_density_cells[cell] = 1
	return Color(color.r * shade, color.g * shade, minf(color.b * shade * lerpf(1.0, 1.12, low), 1.0), color.a)


func _process_leaf_bake_queue() -> void:
	if _foliage_batch == null or not _foliage_batch.has_deferred_writes():
		return
	if _try_consume_growth_budget():
		_foliage_batch.process_deferred_writes(LEAF_BAKE_CHUNK_SIZE)


# Per-voxel value jitter (#101) — depth within a plant mass.
func _voxel_depth_jitter(col: Color, origin: Vector3) -> Color:
	var h: float = fmod(sin(origin.x * 12.9898 + origin.y * 37.233
			+ origin.z * 78.233) * 43758.5453, 1.0)
	if h < 0.0:
		h += 1.0
	var val_mult: float = 0.86 + h * 0.22
	return Color(col.r * val_mult, col.g * val_mult, col.b * val_mult, col.a)


func _grow_paddle_leaf(ramp: Array, age_frac: float, rel: float,
		photo_offset: Vector2) -> void:
	# leaf_node is a transient transform holder (never added to the tree); its
	# orientation is baked into the foliage MultiMesh by _bake_leaf.
	var leaf_node := Node3D.new()
	# PA-B05 — Anubias / paddle epis claim the rhizome apex (not stem stack).
	if is_epiphyte and _rhizome_attach_points.size() > 0:
		leaf_node.position = _rhizome_leaf_attach_pose(photo_offset)
	else:
		# Position along the stem with phototropism, leaning the way this
		# individual leans rather than always along +X.
		var lean: Vector2 = _stem_lean_offset(rel)
		leaf_node.position = _clamp_growth_offset(Vector3(
			lean.x + photo_offset.x,
			current_height * VOXEL_SIZE * 0.9 + _internode_extension_y + VOXEL_SIZE * 0.5,
			lean.y + photo_offset.y,
		))
	# Set around the stem by the species' divergence angle, not a flip-flop.
	var leaf_yaw: float = _rosette_leaf_yaw(current_height, 0.10) if _is_rosette \
		else _leaf_yaw(current_height, 0.10)
	leaf_node.rotation.y = leaf_yaw
	leaf_node.rotation.x = _shade_pitch()
	# Build the paddle leaf. Shade leaves run larger; mid-stem leaves are the
	# biggest on the plant.
	var span: float = _shade_size_mult() * _node_size_gradient(rel)
	if _is_rosette and not is_epiphyte:
		leaf_node.position = _rosette_crown_pos()
		leaf_node.rotation.x = _rosette_pitch()
		span = _shade_size_mult() * _rosette_leaf_scale()
	span *= _emersed_scale_factor(leaf_node.position.y)
	var leaf_ramp: Array = _emersed_waxy_ramp(ramp, leaf_node.position.y)
	var template: Array = LeafShapes.get_leaf_template("paddle", {
		"length": clampi(int(round(float(leaf_length) * span)), 2, 6),
		"width": 2, "flatten": 0.5, "quilted": quilted, "wavy": wavy_edges,
	})
	_leaf_groups.append(_bake_leaf_template(
		leaf_node.transform, template, leaf_ramp, age_frac,
		_leaf_mods_emersed(leaf_node.position.y, _leaf_mods())))
	_leaf_ages.append(_t)
	_register_leaf_age(_t)
	leaf_node.free()


func _grow_ribbon_leaf(ramp: Array, age_frac: float, _rel: float,
		photo_offset: Vector2) -> void:
	if _uses_ribbon_blades():
		_grow_ribbon_blades(ramp)
		return
	var leaf_node := Node3D.new()
	leaf_node.position = _clamp_growth_offset(Vector3(
		photo_offset.x + randf_range(-0.1, 0.1),
		VOXEL_SIZE * 0.3,
		photo_offset.y + randf_range(-0.1, 0.1),
	))
	# Each blade emerges from the base and goes up. For ribbon plants,
	# current_height tracks number of blades, not individual voxels.
	var blade_len: int = clampi(leaf_length + _rng_range(-1, 2), 4, 14)
	# The S-curve seed quantizes to one of LeafShapes' sway buckets so a bed
	# of Vallisneria shares templates instead of minting one per blade.
	var sway_seed: float = randf() * TAU
	var template: Array = LeafShapes.get_leaf_template("ribbon", {
		"length": blade_len, "sway_seed": sway_seed, "wavy": wavy_edges,
	})
	_leaf_groups.append(_bake_leaf_template(
		leaf_node.transform, template, ramp, age_frac, _leaf_mods()))
	_leaf_ages.append(_t)
	_register_leaf_age(_t)
	leaf_node.free()


# ---- Vallisneria ribbon blades ----------------------------------------------
#
# THE PROBLEM. A ribbon plant used to add one short (4-14 voxel) template
# blade at the crown per growth step, while current_height - which is what
# surface reach, top_world_y and biomass all read - counted those steps as if
# they were a column. So a "surface-reaching" valli was 43 two-metre stubs
# in a clump at the floor, plus the 2-3 meniscus-break cubes that
# _enter_canopy then floated at the waterline above it: nothing connected
# the crown to the surface.
#
# NOW. A crown holds a handful of long blades (ribbon_blade_count) and a
# growth step LENGTHENS them: the longest blade's length tracks
# current_height exactly as a column plant's height does, so a plant that
# the ecology says has reached the surface visibly has. Near the surface the
# blades get extra length (RIBBON_TRAIL_K) that bends over and lies along
# the water in the direction of the current - the floating canopy. That
# extra is geometry only: biomass, uptake and the growth cap still read
# current_height, unchanged.
#
# Each blade is a chain of flat boxes (one MultiMesh instance per segment):
# a narrow strap (under a voxel wide even on a full-size plant - real valli
# is 4-10 mm across and a metre long) that stays near-parallel, twists slowly
# along its length and flattens out once it lies on the surface, darker at
# the crown and lighter toward the lit tip. A crown is many blades standing
# nearly straight up from one to three rosettes along a runner line; a few
# of the shorter ones arch over in mid-water. Every blade carries its own
# colour (family, age, tone) so neighbours cross palette rungs and the
# outline pass can separate them - a stand of identical blades quantizes to
# one flat green curtain.
# Blades are re-laid in place (handles reused) only when the plant grows,
# never per frame; motion is the foliage shader's chain sway.
#
# Save compatibility: nothing new is saved. A blade's shape derives from the
# plant's asymmetry_seed and the order the blades were booked, both of which
# the init() replay reproduces, so old saves simply regrow the new form.
const RIBBON_SEG_LEN: float = VOXEL_SIZE * 1.25
const RIBBON_MAX_SEGS: int = 60
const RIBBON_MAX_BLADES: int = 14
# Sub-rosettes along the runner line, and their spacing.
const RIBBON_MAX_ROSETTES: int = 3
const RIBBON_ROSETTE_STEP: float = VOXEL_SIZE * 1.6
# Extra blade length, as a share of the water column, that trails along the
# surface once the plant has reached it.
const RIBBON_TRAIL_K: float = 0.35
const RIBBON_MAX_TRAIL: float = 6.0
const RIBBON_THICKNESS: float = VOXEL_SIZE * 0.30
const RIBBON_BEND_RADIUS: float = 0.55
# New blades emerge short and reach full length over this many growth steps.
const RIBBON_EXPAND_STEPS: float = 6.0
var _ribbon_bulk: bool = false
var _ribbon_blade_serial: int = 0


func _uses_ribbon_blades() -> bool:
	return leaf_form == "ribbon" and _save_kind() == "plant"


# Blades per crown at a given height: a seedling has a few, a mature valli
# stand ten or more.
static func ribbon_blade_count(h: int) -> int:
	if h <= 0:
		return 0
	return mini(h, clampi(int(3.0 + sqrt(float(h)) * 1.5), 1, RIBBON_MAX_BLADES))


# Stable per-blade random in 0..1 (no RNG draw, so a replay reproduces it).
func _ribbon_hash(serial: int, salt: int) -> float:
	var v: float = sin(float(serial) * 12.9898 + float(salt) * 78.233
		+ float(asymmetry_seed % 100003) * 0.0131) * 43758.5453
	return v - floor(v)


# Water column above the crown, in voxel rows.
func _ribbon_reach_rows() -> float:
	return maxf((water_surface_y - global_position.y) / VOXEL_SIZE, 1.0)


# Blade length in voxel rows. `frac` is the blade's share of the longest.
func _ribbon_blade_rows(h: int, frac: float) -> float:
	var core: float = maxf(float(clampi(leaf_length, 3, 14)), float(h))
	var reach: float = _ribbon_reach_rows()
	var pool: float = smoothstep(reach * 0.6, reach, core) \
		* minf(reach * RIBBON_TRAIL_K, RIBBON_MAX_TRAIL / VOXEL_SIZE)
	return (core + pool) * frac


func _grow_ribbon_blades(ramp: Array) -> void:
	var h_next: int = current_height + 1
	var target: int = ribbon_blade_count(h_next)
	var have: int = 0
	for st in _leaf_states:
		if (st as Dictionary).has("rb_seed"):
			have += 1
	# Book new blades; a shed blade is replaced the same way. Only possible
	# while the parallel leaf arrays line up (they always do in practice).
	while have < target and _leaf_states.size() == _leaf_groups.size():
		_leaf_groups.append([])
		_leaf_ages.append(_t)
		_register_leaf_age(_t)
		var booked: Dictionary = _leaf_states[_leaf_states.size() - 1]
		booked["rb_seed"] = _ribbon_blade_serial
		booked["rb_birth_h"] = h_next
		_ribbon_blade_serial += 1
		have += 1
	if not _ribbon_bulk:
		_rebuild_ribbon_blades(h_next, ramp)


# Direction the blades trail once they reach the surface: along the local
# current where there is one, else a stable per-plant heading. Quantised to
# eight headings so a flicker in the flow field cannot swing the canopy.
func _ribbon_trail_dir() -> Vector2:
	var flow: Vector3 = Vector3.ZERO
	if is_inside_tree():
		flow = _local_flow_at(Vector3(global_position.x, water_surface_y - 0.3,
			global_position.z))
	var d := Vector2(flow.x, flow.z)
	if d.length() < 0.02:
		var a: float = _ribbon_hash(-7, 3) * TAU
		d = Vector2(cos(a), sin(a))
	var ang: float = snappedf(d.angle(), TAU / 8.0)
	return Vector2.from_angle(ang)


# Keep a blade's surface run inside the glass: try the wanted heading, then
# fan outward from it until the run's far end no longer needs clamping.
func _ribbon_fit_trail(dir: Vector2, start: Vector3, run: float) -> Vector2:
	if run <= 0.05 or not is_inside_tree():
		return dir
	var w: Node = _footprint_world()
	if w == null or not w.has_method("clamp_xz_in_tank"):
		return dir
	var best: Vector2 = dir
	var best_err: float = INF
	for k in [0, 1, -1, 2, -2, 3, -3, 4]:
		var cand: Vector2 = dir.rotated(float(k) * PI * 0.25)
		var end: Vector3 = global_position + start + Vector3(cand.x, 0.0, cand.y) * run
		var c: Vector2 = w.clamp_xz_in_tank(end.x, end.z, 0.3)
		var err: float = c.distance_to(Vector2(end.x, end.z))
		if err < 0.05:
			return cand
		if err < best_err:
			best_err = err
			best = cand
	return best


# One blade as [transform (size baked into the basis), color, custom data]
# per segment, in plant-local space, base first. Pure given the plant's
# seed, height, water level and the trail heading.
func _ribbon_blade_segments(serial: int, birth_h: int, h: int,
		trail_dir: Vector2, ramp: Array) -> Array:
	var sag_fan: bool = _is_dwarf_sag()
	var crinum_spiral: bool = _is_crinum()
	var frac: float = 1.0 if serial == 0 else lerpf(0.35, 1.0, _ribbon_hash(serial, 1))
	if sag_fan:
		frac *= lerpf(0.62, 1.0, _ribbon_hash(serial, 23))
	var maturity: float = clampf(float(h - birth_h + 1) / RIBBON_EXPAND_STEPS, 0.3, 1.0)
	var rows: float = _ribbon_blade_rows(h, frac) * maturity
	if crinum_spiral:
		rows *= lerpf(1.15, 1.55, clampf(float(h) / float(maxi(max_height, 6)), 0.0, 1.0))
	var total_len: float = rows * VOXEL_SIZE
	var n: int = clampi(ceili(total_len / RIBBON_SEG_LEN), 2, RIBBON_MAX_SEGS)
	var seg: float = total_len / float(n)
	# Two ranks (distichous) with some scatter.
	var fan_bucket: float = (_ribbon_hash(serial, 8) - 0.5) * 1.2
	var yaw: float = (PI if serial % 2 == 1 else 0.0) + float(asymmetry_seed % 628) * 0.01 \
		+ (_ribbon_hash(serial, 2) - 0.5) * 1.3
	if sag_fan:
		var slot_count: int = maxi(3, ribbon_blade_count(maxi(h, 1)))
		yaw = float(serial % slot_count) / float(slot_count) * TAU * 0.62 \
			+ float(asymmetry_seed % 628) * 0.01 + fan_bucket * 0.35
	var out_dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var side_dir: Vector3 = out_dir.cross(Vector3.UP)
	# Which rosette along the runner line: a blade can only join a rosette
	# that existed when it was booked, so a blade never jumps as the plant
	# grows.
	var ros_avail: int = clampi(1 + int(float(birth_h) / 10.0), 1, RIBBON_MAX_ROSETTES)
	var ros: int = 0 if serial == 0 else mini(int(_ribbon_hash(serial, 13) * float(ros_avail)),
		ros_avail - 1)
	var runner_a: float = _ribbon_hash(-3, 14) * TAU
	var runner := Vector3(cos(runner_a), 0.0, sin(runner_a))
	var rosette_step: float = RIBBON_ROSETTE_STEP * (1.55 if sag_fan else 1.0)
	var ros_off: float = [0.0, 1.0, -0.9][ros] * rosette_step
	var crown: Vector3 = _clamp_growth_offset(runner * ros_off
		+ out_dir * VOXEL_SIZE * lerpf(0.05, 0.3, _ribbon_hash(serial, 3))
		+ Vector3(0.0, VOXEL_SIZE * 0.1, 0.0))
	# A barely-there lean: valli stands straight up in still water.
	var lean: float = lerpf(0.0, 0.05, _ribbon_hash(serial, 10))
	# Tone steps by the golden ratio, not a hash: successive blades are
	# guaranteed to land far apart, so neighbours cross palette rungs.
	var tone: float = lerpf(0.72, 1.2, fposmod(float(serial) * 0.618034 + _ribbon_hash(0, 11), 1.0))
	# Some of the shorter blades arch over in mid-water instead of reaching.
	var arch: bool = serial != 0 and frac < 0.75 and _ribbon_hash(serial, 17) < 0.3
	# Holistic #142 — tip termination varies by style, bend, and age; stable
	# per blade (hash of serial). Length of the full strap stays on the
	# existing frac/maturity path so surface layover and dwarf scale hold.
	var tip_h: float = _ribbon_hash(serial, 16)
	# Spread tip styles more evenly: rounded / blunt / torn / tapered-whip.
	var tip_style: int = 0 if tip_h < 0.28 else (1 if tip_h < 0.52 else (2 if tip_h < 0.78 else 3))
	var tip_bend: float = lerpf(0.08, 0.42, _ribbon_hash(serial, 20))
	# Age rank among the booked blades: 0 = newest, 1 = oldest.
	var age: float = clampf(float(_ribbon_blade_serial - 1 - serial) / 12.0, 0.0, 1.0)
	var tip_age_droop: float = age * lerpf(0.12, 0.5, _ribbon_hash(serial, 21))
	var family: float = _ribbon_hash(serial * 17 + 5, 18)
	var surface_y: float = water_surface_y - global_position.y - 0.12
	var reach_len: float = maxf(surface_y - crown.y, 0.0)
	var base_w: float = VOXEL_SIZE * lerpf(0.45, 1.0, clampf((rows - 4.0) / 14.0, 0.0, 1.0)) \
		* clampf(leaf_size_mult, 0.8, 1.2) * 0.9 * lerpf(0.88, 1.12, _ribbon_hash(serial, 15))
	# VISUAL_TRUTH #277 / PA-B08 — species twist (spiralis corkscrew vs flatter
	# nana); crinum keeps the strong spiral when the genome is unset.
	var twist_turns: float = blade_twist_turns
	if twist_turns < 0.0:
		twist_turns = 1.65 if crinum_spiral else 0.35
	var twist_phase: float = _ribbon_hash(serial, 5) * TAU
	var wob_amp: float = lerpf(0.05, 0.16, _ribbon_hash(serial, 6)) * (1.4 if wavy_edges else 1.0)
	var wob_phase: float = _ribbon_hash(serial, 7) * TAU
	var leaf_phase: float = _ribbon_hash(serial, 9)
	var fan: float = (_ribbon_hash(serial, 8) - 0.5) * 1.2
	var tdir2: Vector2 = _ribbon_fit_trail(trail_dir.rotated(fan), crown + Vector3(0.0, reach_len, 0.0),
		maxf(total_len - reach_len, 0.0))
	var tdir := Vector3(tdir2.x, 0.0, tdir2.y)
	var thin: float = _shade_thin_mult()
	var mods: Dictionary = _leaf_mods()
	var out: Array = []
	var p: Vector3 = crown
	# Leaves the crown barely splayed; buoyancy stands it straight up.
	var d: Vector3 = (Vector3.UP + out_dir * 0.28).normalized()
	var surfacing: bool = false
	var along: float = 0.0
	for i in n:
		var t: float = (float(i) + 0.5) / float(n)
		var desired: Vector3
		var max_turn: float
		if arch and not surfacing and along > total_len * 0.55:
			desired = (out_dir + Vector3.DOWN * 0.3).normalized()
			max_turn = seg / 0.8
		elif sag_fan and not surfacing and along < total_len * 0.7:
			# VISUAL_TRUTH #276 — recurved dwarf-sag fans arch back from each crown.
			var recurv: float = sin(along * 1.5 + wob_phase) * lerpf(0.18, 0.36, frac)
			desired = (Vector3.UP * 0.5 - out_dir * 0.42 + side_dir * recurv).normalized()
			max_turn = seg * 0.55
		elif not surfacing and p.y < surface_y - RIBBON_BEND_RADIUS:
			var wob: float = sin(along * 0.9 + wob_phase) * wob_amp
			desired = (Vector3.UP + out_dir * lean + side_dir * wob).normalized()
			max_turn = seg * 0.45
			# Tip character only in the last ~15% so layover length is preserved.
			if t > 0.88:
				desired = (desired + out_dir * tip_bend * 0.18
					+ Vector3.DOWN * tip_age_droop * 0.2).normalized()
				max_turn = seg * lerpf(0.45, 0.7, tip_bend)
		else:
			surfacing = true
			var meander: float = sin(along * 0.7 + wob_phase) * 0.22
			desired = tdir.rotated(Vector3.UP, meander)
			max_turn = seg / RIBBON_BEND_RADIUS
			if t > 0.88:
				desired = (desired + Vector3.DOWN * tip_age_droop * 0.08
					+ side_dir * (tip_bend - 0.25) * 0.1).normalized()
		var ang: float = d.angle_to(desired)
		if ang > 0.0001:
			d = d.slerp(desired, minf(1.0, max_turn / ang)).normalized()
		var p2: Vector3 = p + d * seg
		p2.y = clampf(p2.y, crown.y + VOXEL_SIZE, surface_y)
		var dir: Vector3 = p2 - p
		if dir.length_squared() < 1e-6:
			dir = d
		dir = dir.normalized()
		along += seg
		# Width axis: twisting slowly while it rises, flat on the surface.
		var flat_w: float = clampf(1.0 - dir.y * 1.6, 0.0, 1.0) if surfacing else 0.0
		var tw: float = twist_turns * TAU * minf(along / maxf(reach_len, 0.5), 1.0) + twist_phase
		var w_rise: Vector3 = side_dir * cos(tw) + out_dir * sin(tw)
		var w_flat: Vector3 = Vector3.UP.cross(dir)
		if w_flat.length_squared() < 1e-6:
			w_flat = side_dir
		w_flat = w_flat.normalized()
		if w_flat.dot(w_rise) < 0.0:
			w_flat = -w_flat
		var wv: Vector3 = w_rise.lerp(w_flat, flat_w)
		wv -= dir * wv.dot(dir)
		if wv.length_squared() < 1e-6:
			wv = dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT)
		wv = wv.normalized()
		var zv: Vector3 = wv.cross(dir).normalized()
		# Near-parallel strap; the sheath at the crown is a touch narrower.
		var width: float = base_w * lerpf(1.0, 0.85, t)
		var tip_shift: float = 0.0
		if i == n - 1:
			width *= [0.45, 0.85, 0.55, 0.32][tip_style]
			tip_shift = [0.0, 0.05, 0.3, -0.12][tip_style]
			# Older tips thin a bit more — still one attached segment.
			width *= lerpf(1.0, 0.78, tip_age_droop)
		elif i == n - 2:
			width *= [0.8, 0.95, 0.7, 0.62][tip_style]
			tip_shift = [0.0, 0.0, -0.2, 0.08][tip_style]
		elif i == 0:
			width *= 0.9
		var size := Vector3(width, seg * 1.18, RIBBON_THICKNESS)
		var seg_basis := Basis(wv * size.x, dir * size.y, zv * size.z)
		var xf := Transform3D(seg_basis, (p + p2) * 0.5 + wv * width * tip_shift)
		# Dark at the crown, lighter toward the lit tip and where it floats.
		var ramp_t: float = lerpf(0.2, 0.93, pow(t, 0.8)) + flat_w * 0.06
		var col: Color = _ribbon_ramp_color(ramp, ramp_t)
		if t < 0.1:
			col = col.darkened(0.12 * (1.0 - t / 0.1))
		col = LeafShapes._modify_color(col, t, float(mods.get("variegation", 0.0)),
			mods.get("tone_under", null), float(mods.get("iridescence", 0.0)))
		# One tone per blade (plus a whisper per segment) so a blade reads as
		# one continuous ribbon rather than a stack of differently lit slats.
		var seg_tone: float = tone * (0.97 + 0.06 * _ribbon_hash(serial * 131 + i, 12))
		col = VoxelMat.boost_foliage_color(col)
		col = _ribbon_blade_identity(col, t, family, age)
		col = Color(col.r * seg_tone, col.g * seg_tone, col.b * seg_tone,
			1.0 - _ribbon_fuzz(age, t))
		var custom := Color(_leaf_thickness(size, i, n) * thin, leaf_phase, 0.0,
			_leaf_flex_weight(xf.origin.y))
		out.append([xf, col, custom])
		p = p2
	return out


# A blade's own colour, AFTER the foliage saturation boost (which would
# otherwise pull every family back onto the same green rung). `family` picks
# base / yellow-green / olive / khaki / bronze-tipped; `age` 0..1 turns old
# blades olive and dull, and the newest blade's tip lime.
static func _ribbon_blade_identity(col: Color, t: float, family: float, age: float) -> Color:
	var lum: float = col.r * 0.3 + col.g * 0.59 + col.b * 0.11
	if family >= 0.88:
		col = col.lerp(Color(lum * 1.25, lum * 0.95, lum * 0.55),
			smoothstep(0.6, 1.0, t) * 0.6)
	elif family >= 0.75:
		col = col.lerp(Color(lum * 1.1, lum * 1.02, lum * 0.72), 0.4)
	elif family >= 0.6:
		col = Color(col.r * 1.05, col.g * 0.86, col.b * 0.62)
	elif family >= 0.4:
		col = Color(col.r * 1.18 + 0.03, col.g * 1.06, col.b * 0.78)
	# Old blades: olive, desaturated, and senescing from the tip down.
	col = col.lerp(Color(lum * 1.05, lum, lum * 0.7), 0.32 * age)
	# Only the very tip: the surface run is the lit canopy and must stay green.
	if age > 0.75:
		col = col.lerp(Color(0.62, 0.52, 0.24), smoothstep(0.93, 1.0, t) * (age - 0.75) * 2.4)
	# The newest blade: a lime tip.
	if age < 0.15:
		col = col.lerp(Color(0.55, 0.80, 0.22), smoothstep(0.6, 1.0, t) * 0.35 * (1.0 - age / 0.15))
	return Color(col.r, col.g, col.b, 1.0)


# Aufwuchs load baked at build time (foliage_mm reads it as 1 - COLOR.a):
# old blades carry the film, heaviest toward the tip.
static func _ribbon_fuzz(age: float, t: float) -> float:
	return clampf((age - 0.55) * 0.8, 0.0, 0.3) * lerpf(0.6, 1.0, t)


static func _ribbon_ramp_color(ramp: Array, t: float) -> Color:
	if ramp.size() < 2:
		return Color8(60, 130, 70)
	var f: float = clampf(t, 0.0, 1.0) * float(ramp.size() - 1)
	var lo: int = clampi(int(f), 0, ramp.size() - 2)
	return (ramp[lo] as Color).lerp(ramp[lo + 1] as Color, f - float(lo))


# Re-lay every booked blade for height `h`, reusing each blade's existing
# handles in place (so leaf state, damage holes and the batch slot stay put)
# and only adding or hiding the difference in segment count.
func _rebuild_ribbon_blades(h: int, ramp: Array = []) -> void:
	if ramp.size() < 2:
		ramp = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var trail_dir: Vector2 = _ribbon_trail_dir()
	var touched: Array[VoxelBatch] = []
	for i in mini(_leaf_groups.size(), _leaf_states.size()):
		var st: Dictionary = _leaf_states[i]
		if not st.has("rb_seed"):
			continue
		var segs: Array = _ribbon_blade_segments(int(st["rb_seed"]),
			int(st.get("rb_birth_h", 0)), h, trail_dir, ramp)
		var grp: Array = _leaf_groups[i]
		var batch: VoxelBatch = null
		for hv in grp:
			if hv != null and (hv as VoxelBatch.Handle).alive:
				batch = (hv as VoxelBatch.Handle).batch
				break
		if batch == null:
			batch = _ensure_senescence_batch() if bool(st.get("senescence_migrated", false)) \
				else _ensure_foliage_batch()
		var rebuilt: Array = []
		var k: int = 0
		for s in segs:
			var xf: Transform3D = s[0]
			var col: Color = s[1]
			var handle: VoxelBatch.Handle = null
			while k < grp.size():
				var cand: VoxelBatch.Handle = grp[k]
				k += 1
				if cand != null and cand.alive:
					handle = cand
					break
			if handle != null:
				handle.base_color = col
				handle.set_transform(xf)
				handle.set_color(col)
			else:
				handle = batch.add(xf, col)
			handle.set_custom_data(s[2])
			rebuilt.append(handle)
		while k < grp.size():
			var spare: VoxelBatch.Handle = grp[k]
			k += 1
			if spare != null and spare.alive:
				spare.hide()
		_leaf_groups[i] = rebuilt
		# Recolouring reset the youth / senescence paint; let those re-apply.
		st["youth_paint"] = -1.0
		st["senesce_paint"] = 0.0
		st["dose_visual"] = -1.0
		st["hair_paint"] = 0.0
		if not touched.has(batch):
			touched.append(batch)
	for b in touched:
		b.flush()


func _species_sid() -> String:
	return species_id.to_lower()


func _is_java_fern_species() -> bool:
	var sid: String = _species_sid()
	return sid.contains("java_fern") or sid.contains("microsorum")


func _is_bolbitis_species() -> bool:
	return _species_sid().contains("bolbitis")


func _is_anubias_species() -> bool:
	return _species_sid().contains("anubias")


func _carpet_stolon_runner_species() -> bool:
	var sid: String = _species_sid()
	return sid.contains("monte_carlo") or sid.contains("glosso") \
		or sid.contains("hc_cuba") or sid.contains("hairgrass")


# PA-B07 / A06 — creeping-herb carpets (MC / HC / glosso). Hairgrass stays needle.
func _carpet_creep_species() -> bool:
	if not is_carpet:
		return false
	var sid: String = _species_sid()
	return sid.contains("monte_carlo") or sid.contains("hc_cuba") \
		or sid.contains("glosso")


func _carpet_round_creep_species() -> bool:
	if not is_carpet:
		return false
	var sid: String = _species_sid()
	return sid.contains("monte_carlo") or sid.contains("hc_cuba")


# CO₂ → habit form ∈ [0,1]: 1 = prostrate / tight mat, 0 = upright “broccoli”.
# HC/glosso steep; Monte Carlo shallow (stays compact at mid CO₂).
func _carpet_habit() -> float:
	var met: float = _co2_upright
	var sim: Node = _find_sim()
	if sim != null and sim.has_method("co2_level"):
		var co2_now: float = float(sim.co2_level())
		met = clampf((co2_now - co2_demand * 0.3) / maxf(co2_demand, 0.001), 0.0, 1.0)
		_co2_upright = met
	return _carpet_habit_from_met(met)


func _carpet_habit_from_met(met: float) -> float:
	var m: float = clampf(met, 0.0, 1.0)
	var sid: String = _species_sid()
	if sid.contains("monte_carlo"):
		return clampf(0.42 + m * 0.52, 0.0, 1.0)
	if sid.contains("hc_cuba"):
		return clampf(pow(m, 2.35), 0.0, 1.0)
	if sid.contains("glosso"):
		return clampf(pow(m, 1.95), 0.0, 1.0)
	return m


func _carpet_creep_node_pose(photo_offset: Vector2) -> Dictionary:
	var habit: float = _carpet_habit()
	var phase: float = _phyllotaxis_phase()
	var creep_yaw: float = phase + float(current_height) * 0.95
	# High CO₂ shortens internodes (packed mat); unmet stretches them.
	var step: float = VOXEL_SIZE * lerpf(0.62, 0.30, habit)
	var lateral := Vector2(cos(creep_yaw), sin(creep_yaw)) \
		* step * float(maxi(current_height, 0))
	# max_height = mat thickness / mound, not a vertical column.
	var mound: float = VOXEL_SIZE * lerpf(0.05, 0.11, habit) \
		* (float(current_height) / float(maxi(max_height, 1)))
	var upright: float = VOXEL_SIZE * lerpf(0.58, 0.04, habit) \
		* (0.55 + float(current_height) * 0.55)
	return {
		"pos": Vector3(
			photo_offset.x + lateral.x,
			mound + upright,
			photo_offset.y + lateral.y),
		"yaw": creep_yaw,
		"habit": habit,
	}


# Carpet-stolon adventitious roots — lifts the #289 carpet ban only on this path.
func _add_carpet_stolon_node_root_nub(at: Vector3, yaw: float) -> void:
	var outward := Vector3(cos(yaw), 0.0, sin(yaw))
	var hair_color: Color = Color(0.84, 0.82, 0.72)
	for j in 3:
		var t: float = float(j) / 2.0
		var mi := MeshInstance3D.new()
		var w: float = VOXEL_SIZE * lerpf(0.055, 0.038, t)
		mi.mesh = VoxelMat.get_box(Vector3(w, VOXEL_SIZE * 0.18, w))
		mi.material_override = VoxelMat.make_foliage(hair_color.darkened(float(j) * 0.05))
		mi.position = at + outward * VOXEL_SIZE * (0.06 + float(j) * 0.07) \
			+ Vector3(0.0, -VOXEL_SIZE * (0.10 + float(j) * 0.16), 0.0)
		mi.rotation = Vector3(outward.z * (0.42 - t * 0.20), 0.0, -outward.x * (0.42 - t * 0.20))
		root_voxels.append(_bake_root_voxel(mi))


# VISUAL_TRUTH #281 — stems crossing the waterline get emersed foliage.
func _is_emersed_node(node_y: float, water_y: float) -> bool:
	return node_y > water_y - 0.05


func _emersed_scale_factor(local_y: float) -> float:
	if _is_emersed_node(global_position.y + local_y, water_surface_y):
		return 0.68
	return 1.0


func _emersed_waxy_ramp(base: Array, local_y: float) -> Array:
	if _emersed_scale_factor(local_y) >= 1.0:
		return base
	var out: Array = []
	for c in base:
		var w: Color = c as Color
		w = w.lightened(0.09)
		w.s = minf(w.s * 0.80, 1.0)
		out.append(w)
	return out


func _leaf_mods_emersed(local_y: float, mods: Dictionary) -> Dictionary:
	var out: Dictionary = mods.duplicate()
	if _emersed_scale_factor(local_y) < 1.0:
		out["emersed_waxy"] = true
	return out


# PA-B04 / A26 I26.b — epiphyte rhizome guild identity.
func _rhizome_guild() -> String:
	if _is_bucephalandra():
		return "buce"
	if _is_java_fern_species() or _is_bolbitis_species():
		return "fern"
	# Anubias + generic epi share the thick-trunk morph.
	return "anubias"


# Guild morph knobs: trunk/hair/scale/cap/step (+ foreshadow fields for later
# burial / pace / branch tickets). Build and extend both read this dict.
# I43 — buce also carries hair_thick / hair_row_gap / pad_scale so the shared
# segment builder can read denser cling without a second morph path.
func _rhizome_profile() -> Dictionary:
	match _rhizome_guild():
		"buce":
			return {
				"guild": "buce",
				# Compressed creeping pad vs Anubias's chunky rhizome.
				"trunk_size": Vector3(
					VOXEL_SIZE * 0.40, VOXEL_SIZE * 0.28, VOXEL_SIZE * 0.60),
				"hair_rows": 3,
				"hair_spread": 0.20,
				"hair_thick": 0.78,
				"hair_row_gap": 0.10,
				"pad_scale": 1.38,
				"scale_cells": false,
				"max_segments": 16,
				"step": VOXEL_SIZE * 0.48,
				"leaf_cap_per_node": 1,
				"branch_chance": 0.08,
				"burial_intolerance": 0.85,
				"leaf_cooldown_s": 18.0,
			}
		"fern":
			var bol: bool = _is_bolbitis_species()
			return {
				"guild": "fern",
				"trunk_size": Vector3(
					VOXEL_SIZE * (0.30 if bol else 0.36),
					VOXEL_SIZE * (0.22 if bol else 0.26),
					VOXEL_SIZE * (0.70 if bol else 0.74)),
				"hair_rows": 1 if bol else 2,
				"hair_spread": 0.24,
				"hair_thick": 0.92,
				"hair_row_gap": 0.14,
				"pad_scale": 0.95,
				"scale_cells": not bol,
				"max_segments": 18,
				"step": VOXEL_SIZE * 0.50,
				# Fern tip denser: two frond slots at the apex before creep.
				"leaf_cap_per_node": 2,
				"branch_chance": 0.04,
				"burial_intolerance": 0.9,
				"leaf_cooldown_s": 22.0,
			}
		_:
			return {
				"guild": "anubias",
				"trunk_size": Vector3(
					VOXEL_SIZE * 0.52, VOXEL_SIZE * 0.40, VOXEL_SIZE * 0.80),
				"hair_rows": 2,
				"hair_spread": 0.26,
				"hair_thick": 1.0,
				"hair_row_gap": 0.14,
				"pad_scale": 1.0,
				"scale_cells": true,
				"max_segments": 14,
				"step": VOXEL_SIZE * 0.55,
				"leaf_cap_per_node": 1,
				"branch_chance": 0.12,
				"burial_intolerance": 1.0,
				"leaf_cooldown_s": 24.0,
			}


func _rhizome_trunk_color(ramp: Array) -> Color:
	match _rhizome_guild():
		"fern":
			if _is_bolbitis_species():
				return Color(0.10, 0.09, 0.07)
			return Color(0.06, 0.07, 0.08)
		"buce":
			if ramp.size() > 0:
				return (ramp[0] as Color).lerp(Color(0.42, 0.36, 0.22), 0.55).lightened(0.06)
			return Color(0.45, 0.40, 0.28)
		_:
			if ramp.size() > 0:
				return (ramp[0] as Color).lerp(Color(0.14, 0.11, 0.08), 0.78).darkened(0.22)
			return Color(0.18, 0.14, 0.10)


func _add_anubias_rhizome_scale_cells(seg_pos: Vector3, dir: Vector3, body_col: Color) -> void:
	var host_n: Vector3 = _rhizome_surface_normal_local()
	var cross: Vector3 = host_n.cross(dir)
	if cross.length_squared() < 1e-8:
		cross = Vector3.RIGHT
	else:
		cross = cross.normalized()
	var scale_col: Color = body_col.lightened(0.18)
	for side in [-1.0, 1.0]:
		var scale_mi := MeshInstance3D.new()
		scale_mi.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.22, VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.18))
		scale_mi.material_override = VoxelMat.make_foliage(scale_col)
		scale_mi.position = seg_pos + cross * side * VOXEL_SIZE * 0.22 \
			+ host_n * VOXEL_SIZE * 0.06
		_rhizome_voxels.append(_bake_root_voxel(scale_mi))


# ---- PA-D03 / NATURALISM #647 — rhizome eyes, forks, division -----------------

func _rhizome_division_eligible() -> bool:
	if not is_epiphyte or is_moss_architecture():
		return false
	if is_dying or health < 0.5:
		return false
	return _rhizome_attach_points.size() >= RHIZOME_EYE_WAKE_MIN_NODES


func _rhizome_active_branch_count() -> int:
	var n: int = 0
	for br in _rhizome_branches:
		if int((br as Dictionary).get("eye_state", RhizomeEye.SEPARATED)) \
				!= RhizomeEye.SEPARATED:
			n += 1
	return n


func _sync_rhizome_eye_array() -> void:
	while _rhizome_eye_state.size() < _rhizome_attach_points.size():
		_rhizome_eye_state.append(RhizomeEye.DORMANT)
	if _rhizome_eye_state.size() > _rhizome_attach_points.size():
		_rhizome_eye_state.resize(_rhizome_attach_points.size())


# Wake a dormant lateral eye into a side branch with its own apex.
# Pass node_idx < 0 to pick a mid-runner dormant node. Returns branch index or -1.
func wake_rhizome_eye(node_idx: int = -1) -> int:
	if not _rhizome_division_eligible():
		return -1
	_sync_rhizome_eye_array()
	if _rhizome_active_branch_count() >= RHIZOME_MAX_BRANCHES:
		return -1
	var origin: int = node_idx
	if origin < 0:
		origin = _pick_dormant_rhizome_eye()
	if origin < 1 or origin >= _rhizome_attach_points.size() - 1:
		return -1
	if int(_rhizome_eye_state[origin]) != RhizomeEye.DORMANT \
			and int(_rhizome_eye_state[origin]) != RhizomeEye.WAKING:
		return -1
	var host_n: Vector3 = _rhizome_surface_normal_local()
	var side: Vector3 = host_n.cross(_rhizome_dir)
	if side.length_squared() < 1e-8:
		side = Vector3.FORWARD if absf(_rhizome_dir.dot(Vector3.FORWARD)) < 0.9 \
				else Vector3.RIGHT
	side = _rhizome_project_onto_surface(side.normalized())
	# Alternate fork handedness from seed so a reload keeps the same lean.
	if ((_asymmetry_seed_u() + origin) & 1) == 1:
		side = -side
	var origin_pos: Vector3 = _rhizome_attach_points[origin]
	var profile: Dictionary = _rhizome_profile()
	var step: float = float(profile.get("step", RHIZOME_STEP))
	var tip: Vector3 = _clamp_growth_offset(origin_pos + side * step)
	_add_rhizome_branch_segment_at(tip, side)
	_rhizome_eye_state[origin] = RhizomeEye.BRANCH_APEX
	var br: Dictionary = {
		"origin": origin,
		"dir": side,
		"segments": 1,
		"attach_points": PackedVector3Array([tip]),
		"leaf_count": 1,  # first node carries one foliage leaf opportunity
		"eye_state": RhizomeEye.BRANCH_APEX,
	}
	_rhizome_branches.append(br)
	return _rhizome_branches.size() - 1


func _asymmetry_seed_u() -> int:
	return absi(asymmetry_seed)


func _pick_dormant_rhizome_eye() -> int:
	_sync_rhizome_eye_array()
	var candidates: Array[int] = []
	# Prefer mid-runner nodes — never the holdfast pad or current apex.
	var lo: int = 1
	var hi: int = _rhizome_attach_points.size() - 2
	for i in range(lo, maxi(lo, hi + 1)):
		if int(_rhizome_eye_state[i]) == RhizomeEye.DORMANT:
			candidates.append(i)
	if candidates.is_empty():
		return -1
	return candidates[(_asymmetry_seed_u() + _rhizome_branches.size()) % candidates.size()]


func _extend_rhizome_branch(branch_idx: int) -> bool:
	if branch_idx < 0 or branch_idx >= _rhizome_branches.size():
		return false
	var br: Dictionary = _rhizome_branches[branch_idx]
	if int(br.get("eye_state", RhizomeEye.SEPARATED)) == RhizomeEye.SEPARATED:
		return false
	var segs: int = int(br.get("segments", 0))
	if segs >= RHIZOME_BRANCH_MAX_SEGMENTS:
		return false
	var pts: PackedVector3Array = br.get("attach_points", PackedVector3Array()) as PackedVector3Array
	if pts.is_empty():
		return false
	var profile: Dictionary = _rhizome_profile()
	var step: float = float(profile.get("step", RHIZOME_STEP))
	var dir: Vector3 = br.get("dir", _rhizome_dir) as Vector3
	var bend: float = _rhizome_curl() * 0.55 + _node_jitter(segs + 17, 0.08)
	var host_n: Vector3 = _rhizome_surface_normal_local()
	dir = _rhizome_project_onto_surface(dir)
	dir = _rhizome_project_onto_surface(dir.rotated(host_n, bend))
	var tip: Vector3 = _clamp_growth_offset(pts[pts.size() - 1] + dir * step)
	_add_rhizome_branch_segment_at(tip, dir)
	pts.append(tip)
	br["attach_points"] = pts
	br["dir"] = dir
	br["segments"] = segs + 1
	# One leaf per new node (Anubias / epi rhizome honesty).
	br["leaf_count"] = int(br.get("leaf_count", 0)) + 1
	_rhizome_branches[branch_idx] = br
	return true


func _add_rhizome_branch_segment_at(seg_pos: Vector3, dir: Vector3) -> void:
	# Side-shoot trunk + cling hairs share the main segment morph, but do NOT
	# append to the primary attach/eye arrays (forks stay on the branch list).
	var profile: Dictionary = _rhizome_profile()
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var rhizome_color: Color = _rhizome_trunk_color(ramp)
	var hair_color: Color = Color(0.86, 0.84, 0.74)
	var trunk_size: Vector3 = profile.get("trunk_size",
		Vector3(VOXEL_SIZE * 0.52, VOXEL_SIZE * 0.40, VOXEL_SIZE * 0.80)) as Vector3
	var heading: Vector3 = dir.normalized() if dir.length_squared() > 1e-8 else Vector3.RIGHT
	var seg := MeshInstance3D.new()
	seg.mesh = VoxelMat.get_box(trunk_size * Vector3(0.92, 0.92, 0.92))
	seg.material_override = VoxelMat.make_foliage(rhizome_color.lightened(0.04))
	seg.position = seg_pos
	seg.rotation.y = atan2(heading.x, heading.z)
	var seg_handle: VoxelBatch.Handle = _bake_root_voxel(seg)
	_rhizome_voxels.append(seg_handle)
	_rhizome_trunk_voxels.append(seg_handle)
	if bool(profile.get("scale_cells", false)):
		_add_anubias_rhizome_scale_cells(seg_pos, heading, rhizome_color)
	var host_n: Vector3 = _rhizome_surface_normal_local()
	var cross: Vector3 = host_n.cross(heading)
	if cross.length_squared() < 1e-8:
		cross = Vector3.RIGHT
	else:
		cross = cross.normalized()
	var hair_thick: float = clampf(float(profile.get("hair_thick", 1.0)), 0.55, 1.25)
	var cling_col: Color = hair_color.lerp(Color(0.54, 0.48, 0.36),
		0.22 if str(profile.get("guild", "")) == "buce" else 0.35)
	for side_s in [-1.0, 1.0]:
		var hair := MeshInstance3D.new()
		var ht: float = VOXEL_SIZE * 0.07 * hair_thick
		hair.mesh = VoxelMat.get_box(Vector3(ht, VOXEL_SIZE * 0.18, ht))
		hair.material_override = VoxelMat.make_foliage(cling_col)
		hair.position = seg_pos + cross * side_s * VOXEL_SIZE \
			* float(profile.get("hair_spread", 0.22)) \
			- host_n * VOXEL_SIZE * 0.18
		hair.rotation.z = -side_s * 0.35
		root_voxels.append(_bake_root_voxel(hair))
	_root_count = root_voxels.size()


func _tick_rhizome_division(dt: float) -> void:
	if not is_epiphyte or is_moss_architecture():
		return
	# Advance existing forks first so a mature eye can separate this tick.
	for bi in range(_rhizome_branches.size()):
		var br: Dictionary = _rhizome_branches[bi]
		if int(br.get("eye_state", RhizomeEye.SEPARATED)) == RhizomeEye.SEPARATED:
			continue
		# Slow side-creep: ~one segment every few seconds of eligible tick.
		if randf() < clampf(dt * 0.22, 0.0, 0.55):
			_extend_rhizome_branch(bi)
		_try_separate_rhizome_daughter(bi)
	if not _rhizome_division_eligible():
		return
	_rhizome_eye_timer = maxf(0.0, _rhizome_eye_timer - dt)
	if _rhizome_eye_timer > 0.0:
		return
	_rhizome_eye_timer = randf_range(48.0, 96.0)
	if _rhizome_active_branch_count() >= RHIZOME_MAX_BRANCHES:
		return
	var chance: float = float(_rhizome_profile().get("branch_chance", 0.1))
	# Anubias guild leans into forks; ferns / buce stay rarer.
	if _rhizome_guild() == "anubias":
		chance = maxf(chance, 0.12)
	if randf() > chance:
		return
	wake_rhizome_eye(-1)


func _try_separate_rhizome_daughter(branch_idx: int) -> Node:
	if branch_idx < 0 or branch_idx >= _rhizome_branches.size():
		return null
	var br: Dictionary = _rhizome_branches[branch_idx]
	if int(br.get("eye_state", RhizomeEye.SEPARATED)) == RhizomeEye.SEPARATED:
		return null
	if int(br.get("leaf_count", 0)) < RHIZOME_DAUGHTER_MIN_LEAVES:
		return null
	if int(br.get("segments", 0)) < RHIZOME_DAUGHTER_MIN_SEGMENTS:
		return null
	return _spawn_rhizome_daughter(branch_idx, false)


# Player / tool path (#647 / #500): split at a fork node into two plants.
# Forces separation even when the side shoot is still young.
func split_rhizome_at(node_idx: int) -> Node:
	if not is_epiphyte or is_moss_architecture():
		return null
	_sync_rhizome_eye_array()
	if node_idx < 1 or node_idx >= _rhizome_attach_points.size():
		return null
	var bi: int = _find_rhizome_branch_at(node_idx)
	if bi < 0:
		bi = wake_rhizome_eye(node_idx)
	if bi < 0:
		# Apex / occupied eye — still allow a division child from that node.
		return _spawn_rhizome_daughter_at_node(node_idx)
	var br: Dictionary = _rhizome_branches[bi]
	# Player ritual: ensure min maturity credits so the API always separates.
	br["leaf_count"] = maxi(int(br.get("leaf_count", 0)), RHIZOME_DAUGHTER_MIN_LEAVES)
	br["segments"] = maxi(int(br.get("segments", 0)), RHIZOME_DAUGHTER_MIN_SEGMENTS)
	_rhizome_branches[bi] = br
	return _spawn_rhizome_daughter(bi, true)


func _find_rhizome_branch_at(origin: int) -> int:
	for i in range(_rhizome_branches.size()):
		var br: Dictionary = _rhizome_branches[i]
		if int(br.get("origin", -1)) == origin \
				and int(br.get("eye_state", RhizomeEye.SEPARATED)) != RhizomeEye.SEPARATED:
			return i
	return -1


func _spawn_rhizome_daughter(branch_idx: int, player_split: bool) -> Node:
	var br: Dictionary = _rhizome_branches[branch_idx]
	var pts: PackedVector3Array = br.get("attach_points", PackedVector3Array()) as PackedVector3Array
	var local_tip: Vector3 = pts[pts.size() - 1] if not pts.is_empty() \
			else _rhizome_attach_points[clampi(int(br.get("origin", 0)),
				0, maxi(0, _rhizome_attach_points.size() - 1))]
	var daughter: Node = _emit_rhizome_division_seedling(local_tip, player_split)
	if daughter == null:
		return null
	br["eye_state"] = RhizomeEye.SEPARATED
	_rhizome_branches[branch_idx] = br
	var origin: int = int(br.get("origin", -1))
	_sync_rhizome_eye_array()
	if origin >= 0 and origin < _rhizome_eye_state.size():
		_rhizome_eye_state[origin] = RhizomeEye.SEPARATED
	return daughter


func _spawn_rhizome_daughter_at_node(node_idx: int) -> Node:
	var local_pos: Vector3 = _rhizome_attach_points[node_idx]
	var daughter: Node = _emit_rhizome_division_seedling(local_pos, true)
	if daughter == null:
		return null
	_sync_rhizome_eye_array()
	if node_idx < _rhizome_eye_state.size():
		_rhizome_eye_state[node_idx] = RhizomeEye.SEPARATED
	return daughter


func _emit_rhizome_division_seedling(local_tip: Vector3, player_split: bool) -> Node:
	var sim_d: Node = _find_sim()
	var w: Node = _world_node(sim_d)
	if w == null or not w.has_method("spawn_seedling"):
		return null
	if not player_split and SimGate.plants_at_capacity(w):
		return null
	var cfg: Dictionary = get_clonal_daughter_config()
	cfg["repro_mode"] = PlantGenome.REPRO_RHIZOME
	cfg["is_epiphyte"] = true
	cfg["growth_habit"] = PlantGenome.HABIT_EPIPHYTE
	if species_id != "":
		cfg["species_id"] = species_id
	cfg["generation"] = generation + 1
	cfg["spawn_initial_height"] = maxi(2, mini(4, int(current_height / 2.0)))
	if player_split:
		# Deliberate hobby split — do not soft-fail on the plant ceiling.
		cfg.erase("autonomous_spread")
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var world_pos: Vector3 = to_global(local_tip)
	# Nudge off the parent crown so the daughter seats on nearby hardscape.
	var side: Vector3 = _rhizome_project_onto_surface(
		_rhizome_dir.cross(_rhizome_surface_normal_local()))
	if side.length_squared() < 1e-8:
		side = Vector3.RIGHT
	world_pos += side.normalized() * VOXEL_SIZE * 1.4
	var daughter: Variant = w.spawn_seedling(world_pos, ramp, generation + 1, cfg)
	if is_instance_valid(daughter) and daughter is Node:
		var lineage_registry: PlantLineageRegistry = _resolve_lineage_registry()
		if lineage_registry != null:
			lineage_registry.register_clone_edge(
				get_instance_id(), (daughter as Node).get_instance_id())
		return daughter as Node
	return null


func _rhizome_branches_to_save() -> Array:
	var out: Array = []
	for br in _rhizome_branches:
		var d: Dictionary = br as Dictionary
		var dir: Vector3 = d.get("dir", Vector3.RIGHT) as Vector3
		var pts: PackedVector3Array = d.get("attach_points", PackedVector3Array()) as PackedVector3Array
		var pts_save: Array = []
		for p in pts:
			pts_save.append(SaveHelpers.vec3_to_array(p))
		out.append({
			"origin": int(d.get("origin", 0)),
			"dir": SaveHelpers.vec3_to_array(dir),
			"segments": int(d.get("segments", 0)),
			"leaf_count": int(d.get("leaf_count", 0)),
			"eye_state": int(d.get("eye_state", RhizomeEye.DORMANT)),
			"attach_points": pts_save,
		})
	return out


func _restore_rhizome_eyes(saved: Variant) -> void:
	_sync_rhizome_eye_array()
	if saved is Array:
		var arr: Array = saved as Array
		for i in mini(arr.size(), _rhizome_eye_state.size()):
			_rhizome_eye_state[i] = clampi(int(arr[i]),
				RhizomeEye.DORMANT, RhizomeEye.SEPARATED)


func _restore_rhizome_branches(saved: Variant) -> void:
	_rhizome_branches.clear()
	if not (saved is Array):
		return
	for item in saved as Array:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		var origin: int = int(d.get("origin", 1))
		var dir: Vector3 = SaveHelpers.array_to_vec3(d.get("dir", [1, 0, 0]))
		dir = _rhizome_project_onto_surface(dir)
		var pts := PackedVector3Array()
		var raw_pts: Variant = d.get("attach_points", [])
		if raw_pts is Array:
			for p in raw_pts as Array:
				pts.append(SaveHelpers.array_to_vec3(p))
		var want_segs: int = maxi(1, int(d.get("segments", pts.size())))
		var eye: int = clampi(int(d.get("eye_state", RhizomeEye.BRANCH_APEX)),
			RhizomeEye.DORMANT, RhizomeEye.SEPARATED)
		# Rebuild missing geometry from origin so reload restores a visible fork.
		if pts.is_empty() and origin >= 0 and origin < _rhizome_attach_points.size():
			var profile: Dictionary = _rhizome_profile()
			var step: float = float(profile.get("step", RHIZOME_STEP))
			var cursor: Vector3 = _rhizome_attach_points[origin]
			for _s in want_segs:
				cursor = _clamp_growth_offset(cursor + dir * step)
				_add_rhizome_branch_segment_at(cursor, dir)
				pts.append(cursor)
		elif not pts.is_empty():
			# Re-bake voxels along saved tips (init cleared geometry).
			for i in pts.size():
				_add_rhizome_branch_segment_at(pts[i], dir)
		_sync_rhizome_eye_array()
		if origin >= 0 and origin < _rhizome_eye_state.size() and eye != RhizomeEye.DORMANT:
			_rhizome_eye_state[origin] = eye
		_rhizome_branches.append({
			"origin": origin,
			"dir": dir,
			"segments": maxi(want_segs, pts.size()),
			"attach_points": pts,
			"leaf_count": maxi(int(d.get("leaf_count", pts.size())), pts.size()),
			"eye_state": eye,
		})


func _java_fern_bifurcated_tip_extras(base: Array) -> Array:
	var extra: Array = []
	var best_t: float = -1.0
	var tip_lv: LeafShapes.LeafVoxel = null
	for v in base:
		var lv: LeafShapes.LeafVoxel = v
		if lv.shade_t > best_t:
			best_t = lv.shade_t
			tip_lv = lv
	if tip_lv == null:
		return extra
	var forward: Vector3 = tip_lv.xform.basis.x.normalized()
	var up: Vector3 = tip_lv.xform.basis.y.normalized()
	for side in [-1.0, 1.0]:
		var fork := LeafShapes.LeafVoxel.new(
			tip_lv.xform.origin + forward * VOXEL_SIZE * 0.34 \
				+ up * VOXEL_SIZE * 0.14 + tip_lv.xform.basis.z * side * VOXEL_SIZE * 0.16,
			Vector3(VOXEL_SIZE * 0.18, VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.20),
			1.0, false)
		fork.xform.basis = tip_lv.xform.basis
		extra.append(fork)
	return extra


func _template_java_fern_frond(pair_index: int, rise: int) -> Array:
	var merged: Array = LeafShapes.get_leaf_template("lance", {
		"pair_index": pair_index,
		"rise": rise,
		"blade_side": -1,
	})
	merged.append_array(_java_fern_bifurcated_tip_extras(merged))
	return merged


# Legacy bake-time plantlet buds. PA-D04 moves nursery to age-gated
# `_tick_fern_frond_nursery` so only old fronds show sori → tip plantlets.
func _append_java_fern_plantlet_buds(_group: Array, _leaf_xform: Transform3D, _ramp: Array) -> void:
	pass


# PA-D04 / NATURALISM #649/#650 — sori on mature fronds, then tip plantlets.
func _tick_fern_frond_nursery() -> void:
	if not _is_java_fern_species() or not has_plantlets:
		return
	if _leaf_states.is_empty() or _leaf_groups.is_empty():
		return
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	for i in mini(_leaf_states.size(), _leaf_groups.size()):
		var st: Dictionary = _leaf_states[i]
		var age_s: float = float(st.get("age_s", 0.0))
		if age_s >= FERN_SORI_AGE_S and not bool(st.get("fern_sori", false)):
			_append_fern_sori_dots(i, ramp)
			st["fern_sori"] = true
		if age_s >= FERN_PLANTLET_AGE_S and bool(st.get("fern_sori", false)) \
				and not bool(st.get("fern_nursery_done", false)) \
				and not bool(st.get("fern_detached", false)):
			st["fern_nursery_done"] = true
			# Sparse: not every mature frond raises a baby.
			if ((asymmetry_seed ^ i) % 3) == 0:
				_append_fern_tip_plantlet(i, ramp)
				st["fern_plantlet"] = true


func _append_fern_sori_dots(leaf_idx: int, _ramp: Array) -> void:
	if leaf_idx < 0 or leaf_idx >= _leaf_groups.size():
		return
	var tip: Vector3 = _leaf_group_tip_local(leaf_idx)
	var batch := _ensure_foliage_batch()
	var sori_col := Color(0.14, 0.10, 0.08)
	var group: Array = _leaf_groups[leaf_idx]
	# Abaxial dark dots near the tip (#650).
	for d in FERN_SORI_DOTS:
		var along: float = float(d) * VOXEL_SIZE * 0.22
		var side: float = (1.0 if (d % 2) == 0 else -1.0) * VOXEL_SIZE * 0.12
		var xf := Transform3D(
			Basis.from_scale(Vector3(VOXEL_SIZE * 0.08, VOXEL_SIZE * 0.06, VOXEL_SIZE * 0.08)),
			tip + Vector3(-along * 0.35, -VOXEL_SIZE * 0.10, side))
		var handle: VoxelBatch.Handle = batch.add(xf, sori_col)
		handle.set_custom_data(Color(0.55, 0.0, 0.0, 0.0))
		group.append(handle)
	batch.flush()


func _append_fern_tip_plantlet(leaf_idx: int, ramp: Array) -> void:
	if leaf_idx < 0 or leaf_idx >= _leaf_groups.size():
		return
	var tip: Vector3 = _leaf_group_tip_local(leaf_idx)
	var batch := _ensure_foliage_batch()
	var bud_col: Color = Color(0.38, 0.64, 0.34)
	if ramp.size() > 2:
		bud_col = (ramp[2] as Color).lightened(0.18)
	var xf := Transform3D(
		Basis.from_scale(Vector3(VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.12, VOXEL_SIZE * 0.14)),
		tip + Vector3(VOXEL_SIZE * 0.18, VOXEL_SIZE * 0.10, 0.0))
	var handle: VoxelBatch.Handle = batch.add(xf, bud_col)
	handle.set_custom_data(Color(0.42, 0.0, 0.0, 0.0))
	(_leaf_groups[leaf_idx] as Array).append(handle)
	batch.flush()


# VISUAL_TRUTH #265 — anubias heart-blade stamp (cordate oval hybrid).
func _template_anubias_heart_leaf(leaf_scale: float) -> Array:
	var out: Array = []
	var ls: float = clampf(leaf_scale, 0.55, 1.5)
	var pattern: Array = [
		[0, 1, 1, 0],
		[1, 1, 1, 1],
		[1, 1, 1, 1],
		[0, 0, 1, 0],
	]
	for row in pattern.size():
		var row_width: int = 0
		for cell in pattern[row]:
			if int(cell) != 0:
				row_width += 1
		var start_dx: int = -int(floor(float(row_width) * 0.5))
		var placed: int = 0
		for col in pattern[row].size():
			if pattern[row][col] == 0:
				continue
			var dx: int = start_dx + placed
			placed += 1
			var t: float = float(row) / float(maxi(1, pattern.size() - 1))
			var indent: float = 0.0
			if row == 0:
				indent = absf(float(dx)) * VOXEL_SIZE * 0.10
			var sz := Vector3(
				VOXEL_SIZE * 0.74 * ls,
				VOXEL_SIZE * 0.62 * ls,
				VOXEL_SIZE * 0.28 * ls,
			)
			if row >= pattern.size() - 1:
				sz.x *= 0.72
				sz.z *= 0.78
			if row == pattern.size() - 1 and dx == 0:
				sz = LeafShapes._petiole_size(sz)
			out.append(LeafShapes.LeafVoxel.new(
				Vector3(
					float(dx) * VOXEL_SIZE * 0.54 * ls + indent,
					float(row) * VOXEL_SIZE * 0.56 * ls,
					VOXEL_SIZE * 0.08 * absf(float(dx)),
				),
				sz, t, dx == 0 and row > 0 and row < pattern.size() - 1, false))
	return out


func _add_anubias_thick_petiole(at: Vector3, ramp: Array) -> void:
	var blade: Color = ramp[mini(2, ramp.size() - 1)] if ramp.size() > 0 else Color8(40, 80, 44)
	var stalk: Color = blade.lightened(0.08).lerp(Color(0.50, 0.38, 0.22), 0.62)
	for seg_i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * lerpf(0.11, 0.08, float(seg_i) / 2.0),
			VOXEL_SIZE * 0.13,
			VOXEL_SIZE * lerpf(0.11, 0.08, float(seg_i) / 2.0),
		))
		mi.material_override = VoxelMat.make_foliage(stalk.darkened(float(seg_i) * 0.04))
		mi.position = at + Vector3(0.0, -VOXEL_SIZE * 0.11 * float(seg_i + 1), 0.0)
		_register_stem_voxel(mi)


func _ensure_runner_batch() -> VoxelBatch:
	if _runner_batch == null:
		if _runner_mat == null:
			_runner_mat = ShaderMaterial.new()
			_runner_mat.shader = load("res://shaders/foliage_mm.gdshader") as Shader
			_runner_mat.set_shader_parameter("sway_phase_offset", _phase)
			_runner_mat.set_shader_parameter("caustic_leaf", 0.0)
			VoxelMat.register_foliage_mm(_runner_mat)
		_runner_batch = VoxelBatch.new(self, _runner_mat, 48)
		_runner_batch.set_bounds_margin(Vector3(0.55, 0.35, 0.55))
		_apply_visibility_range_to(_runner_batch.mmi)
	return _runner_batch


func _bake_runner_desc(desc: Dictionary) -> VoxelBatch.Handle:
	var batch := _ensure_runner_batch()
	var xform: Transform3D = desc["xform"]
	var col: Color = desc["color"] as Color
	var handle: VoxelBatch.Handle = batch.add(xform, col)
	handle.set_custom_data(Color(1.0, fposmod(_phase / TAU, 1.0), 0.0, 0.35))
	return handle


func _runner_color_from_ramp(ramp: Array) -> Color:
	if ramp.size() > 1:
		return (ramp[1] as Color).darkened(0.06)
	if ramp.size() > 0:
		return (ramp[0] as Color).darkened(0.04)
	return Color8(48, 72, 38)


func _prepare_runner_descriptors(include_tips: bool) -> void:
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var col: Color = _runner_color_from_ramp(ramp)
	var buried: bool = _stolon_is_buried()
	if buried:
		col = col.darkened(0.18).lightened(0.06)
		include_tips = false
	# Buried stolons arch a bit higher toward the gravel line (PA-B08 amp).
	var arch_scale: float = 1.45 if buried else 1.0
	var descs: Array = LeafShapes.describe_runner(
		_runner_origin, _runner_target, col, include_tips, arch_scale)
	_runner_segment_descs.clear()
	_runner_tip_descs.clear()
	for d in descs:
		if bool(d.get("is_tip", false)):
			_runner_tip_descs.append(d)
		else:
			_runner_segment_descs.append(d)
	# PA-B08 — dwarf sag tip corm: swell the last buried segment.
	if buried and _is_dwarf_sag() and not _runner_segment_descs.is_empty():
		var last: Dictionary = _runner_segment_descs[_runner_segment_descs.size() - 1]
		var xf: Transform3D = last["xform"]
		var corm_size := Vector3(VOXEL_SIZE * 0.58, VOXEL_SIZE * 0.40, VOXEL_SIZE * 0.58)
		var yaw: float = atan2(_runner_target.x - _runner_origin.x,
			_runner_target.z - _runner_origin.z)
		last["xform"] = Transform3D(Basis(Vector3.UP, yaw).scaled(corm_size), xf.origin)
		last["color"] = (last["color"] as Color).lightened(0.12)
		_runner_segment_descs[_runner_segment_descs.size() - 1] = last


func _add_carpet_stolon_runner(peer_world: Vector3, ramp: Array) -> void:
	var end_local: Vector3 = peer_world - global_position
	end_local.y = lerpf(VOXEL_SIZE * 0.05, end_local.y, 0.14)
	var start_local := Vector3(0.0, VOXEL_SIZE * 0.06, 0.0)
	var dist: float = start_local.distance_to(end_local)
	if dist < VOXEL_SIZE * 0.55 or dist > VOXEL_SIZE * 6.5:
		return
	var runner_col: Color = _runner_color_from_ramp(ramp)
	var descs: Array = LeafShapes.describe_runner(start_local, end_local, runner_col, false)
	# Cap peer-link density (A47 carpet lattice budget).
	var max_segs: int = mini(descs.size(), 7)
	for i in max_segs:
		var handle: VoxelBatch.Handle = _bake_runner_desc(descs[i])
		_carpet_stolon_handles.append(handle)
	if _runner_batch != null:
		_runner_batch.flush()


func _refresh_carpet_stolon_links(ramp: Array) -> void:
	if not _carpet_stolon_runner_species() or current_height < 1:
		return
	var sim_driver: Node = _find_sim()
	if sim_driver == null:
		return
	for candidate in SimGate.query_plants_in_radius(sim_driver, _world_pos, 1.75):
		if not is_instance_valid(candidate) or candidate == self:
			continue
		if not (candidate is Plant):
			continue
		var peer: Plant = candidate
		if peer.species_id != species_id:
			continue
		if not peer._carpet_stolon_runner_species():
			continue
		var peer_id: int = peer.get_instance_id()
		if peer_id in _carpet_stolon_peers:
			continue
		if get_instance_id() > peer_id:
			continue
		_add_carpet_stolon_runner(peer.global_position, ramp)
		_carpet_stolon_peers.append(peer_id)


func _is_bucephalandra() -> bool:
	var sid: String = _species_sid()
	return sid.contains("buce") or sid.contains("bucephalandra")


func _is_dwarf_sag() -> bool:
	var sid: String = _species_sid()
	return sid.contains("sagittaria") or sid.contains("dwarf_sag") \
		or sid.begins_with("sag_")


# A07.4 — Eleocharis lawn: terete culms from one crown (not stacked needle fans).
func _is_hairgrass_culm() -> bool:
	if leaf_form != "needle":
		return false
	var sid: String = _species_sid()
	return sid.contains("hairgrass") or sid.contains("eleocharis")


func _is_crinum() -> bool:
	return _species_sid().contains("crinum")


func _stem_leaf_serration_applies(rel: float) -> bool:
	if leaf_form != "lance":
		return false
	var sid: String = _species_sid()
	if not (sid.contains("hygro") or sid.contains("limnophila") or sid.contains("bacopa")):
		return false
	return rel >= 0.18 and float(leaf_length) >= 3.0


# VISUAL_TRUTH #266 — compact wavy buce blade (small oval-lance hybrid).
func _template_buce_leaf() -> Array:
	var out: Array = []
	var leaf_scale: float = clampf(leaf_size_mult, 0.45, 1.0) * 0.82
	var pattern: Array = [
		[0, 1, 0],
		[1, 1, 1],
		[0, 1, 0],
	]
	for row in pattern.size():
		var row_width: int = 0
		for cell in pattern[row]:
			if int(cell) != 0:
				row_width += 1
		var start_dx: int = -int(floor(float(row_width) * 0.5))
		var placed: int = 0
		for col in pattern[row].size():
			if pattern[row][col] == 0:
				continue
			var dx: int = start_dx + placed
			placed += 1
			var t: float = float(row) / float(maxi(1, pattern.size() - 1))
			var wave_x: float = 0.0
			if wavy_edges:
				wave_x = sin(float(row) * 1.35 + float(dx) * 0.85) * VOXEL_SIZE * 0.16
				if absi(dx) == 1:
					wave_x += LeafShapes._ruffle_margin_offset(dx, row) * 0.45
			var sz := Vector3(
				VOXEL_SIZE * 0.56 * leaf_scale,
				VOXEL_SIZE * 0.48 * leaf_scale,
				VOXEL_SIZE * 0.22 * leaf_scale,
			)
			if row == 0:
				sz = LeafShapes._petiole_size(sz)
			out.append(LeafShapes.LeafVoxel.new(
				Vector3(
					float(dx) * VOXEL_SIZE * 0.48 * leaf_scale + wave_x,
					float(row) * VOXEL_SIZE * 0.52 * leaf_scale,
					VOXEL_SIZE * 0.06 * absf(float(dx)),
				),
				sz, t, dx == 0 and row > 0 and row < pattern.size() - 1))
	return out


func _bake_buce_leaf(leaf_xform: Transform3D, ramp: Array, age_frac: float,
		mods: Dictionary) -> Array:
	var group: Array = _bake_leaf_template(
		leaf_xform, _template_buce_leaf(), ramp, age_frac, mods)
	var batch := _ensure_foliage_batch()
	var fleck_seed: float = float(asymmetry_seed % 10007) + leaf_xform.origin.length() * 17.0
	var fleck_col: Color = Color(0.93, 0.95, 0.88)
	for i in 3:
		var h: float = fposmod(sin(fleck_seed + float(i) * 13.17) * 43758.5453, 1.0)
		if h < 0.42:
			continue
		var ang: float = h * TAU
		var local := Vector3(
			cos(ang) * VOXEL_SIZE * 0.22,
			VOXEL_SIZE * (0.18 + float(i) * 0.16),
			sin(ang) * VOXEL_SIZE * 0.12,
		)
		var inst: Transform3D = leaf_xform * Transform3D(
			Basis.from_scale(Vector3(VOXEL_SIZE * 0.09, VOXEL_SIZE * 0.07, VOXEL_SIZE * 0.06)),
			local)
		var handle: VoxelBatch.Handle = batch.add(inst, fleck_col)
		handle.set_custom_data(Color(0.35, 0.0, 0.0, 0.0))
		group.append(handle)
	batch.flush()
	return group


# VISUAL_TRUTH #270 — alternating edge-notch teeth on wide stem leaves.
func _serrated_lance_template(pair_index: int, rise: int) -> Array:
	var base: Array = LeafShapes.get_leaf_template("lance", {
		"pair_index": pair_index, "rise": rise, "blade_side": -1,
	})
	var extra: Array = []
	var tooth: int = 0
	for v in base:
		var lv: LeafShapes.LeafVoxel = v
		if not lv.modulated or lv.shade_t < 0.28 or lv.shade_t > 0.78:
			continue
		var wide: Vector3 = lv.size
		if wide.x * wide.z < VOXEL_SIZE * VOXEL_SIZE * 0.08:
			continue
		var outward: Vector3 = lv.xform.basis.x
		if outward.length_squared() < 0.02:
			outward = Vector3.RIGHT
		outward = outward.normalized()
		tooth += 1
		if tooth % 2 == 0:
			continue
		var notch_pos: Vector3 = lv.xform.origin + outward * VOXEL_SIZE * 0.34
		if tooth % 4 == 1:
			var prong := LeafShapes.LeafVoxel.new(
				notch_pos + outward * VOXEL_SIZE * 0.1,
				Vector3(VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.17, VOXEL_SIZE * 0.24),
				lv.shade_t, false)
			prong.xform.basis = lv.xform.basis
			extra.append(prong)
		else:
			var bite := LeafShapes.LeafVoxel.new(
				notch_pos - outward * VOXEL_SIZE * 0.06,
				Vector3(VOXEL_SIZE * 0.1, VOXEL_SIZE * 0.12, VOXEL_SIZE * 0.12),
				lv.shade_t, false)
			bite.xform.basis = lv.xform.basis
			extra.append(bite)
	var merged: Array = base.duplicate()
	merged.append_array(extra)
	return merged


# VISUAL_TRUTH #289 — mature lower-node aerial root nubs (static, stem-only).
func _stem_node_roots_apply(rel: float) -> bool:
	if is_epiphyte or is_carpet:
		return false
	if growth_progress < 0.7:
		return false
	if rel > 0.48:
		return false
	if leaf_form not in ["lance", "pinnate", "fingered"] and not _is_stem_skeleton:
		return false
	return current_height > 2 and current_height % 3 == 1


func _add_stem_node_root_nub(at: Vector3, yaw: float) -> void:
	var outward := Vector3(cos(yaw), 0.0, sin(yaw))
	var hair_color: Color = Color(0.86, 0.84, 0.75)
	for j in 3:
		var t: float = float(j) / 2.0
		var mi := MeshInstance3D.new()
		var w: float = VOXEL_SIZE * lerpf(0.068, 0.048, t)
		mi.mesh = VoxelMat.get_box(Vector3(w, VOXEL_SIZE * 0.22, w))
		mi.material_override = VoxelMat.make_foliage(hair_color.darkened(float(j) * 0.06))
		mi.position = at + outward * VOXEL_SIZE * (0.14 + float(j) * 0.10) \
			+ Vector3(0.0, -VOXEL_SIZE * (0.08 + float(j) * 0.18), 0.0)
		mi.rotation = Vector3(outward.z * (0.35 - t * 0.22), 0.0, -outward.x * (0.35 - t * 0.22))
		root_voxels.append(_bake_root_voxel(mi))


func _grow_lance_pair(ramp: Array, age_frac: float, rel: float,
		photo_offset: Vector2) -> void:
	# PA-B03 / A37.2: lance crypts/swords are basal crowns — no stacked stem
	# skeleton voxels. Stem plants keep the thin internode thread below.
	# PA-B05: Java fern / lance epis attach at the rhizome apex.
	var stem_pos: Vector3
	if is_epiphyte and _rhizome_attach_points.size() > 0:
		stem_pos = _rhizome_leaf_attach_pose(photo_offset)
	elif _is_rosette:
		stem_pos = _rosette_crown_pos()
	else:
		var stem_mi := MeshInstance3D.new()
		stem_mi.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.28, VOXEL_SIZE * 0.9, VOXEL_SIZE * 0.28))
		var stem_color: Color = Color8(40, 70, 30)
		if ramp.size() > 2:
			stem_color = (ramp[1] as Color).lerp(ramp[2] as Color, 0.35)
		stem_mi.material_override = VoxelMat.make_foliage(_stem_tone(stem_color))
		var lean_l: Vector2 = _stem_lean_offset(rel)
		stem_mi.position = _clamp_growth_offset(Vector3(
			lean_l.x + photo_offset.x,
			current_height * VOXEL_SIZE * 0.85 + _internode_extension_y + VOXEL_SIZE * 0.5,
			lean_l.y + photo_offset.y,
		))
		stem_pos = stem_mi.position
		_add_petiole(stem_pos + Vector3(0.0, VOXEL_SIZE * 0.28, 0.0), ramp)
		_register_stem_voxel(stem_mi)
	# VISUAL_TRUTH #267 / #268 — phyllotaxis + apex clustering per species.
	# Rosettes use golden-angle crown yaw / pitch instead of stem slots.
	var rise: int = 0 if rel < 0.4 else (1 if rel < 0.78 else 2)
	var slot_count: int = 1 if _is_rosette else _stem_leaf_slot_count(rel)
	var em_k: float = _emersed_scale_factor(stem_pos.y)
	var leaf_scale: float = clampf(
		_shade_size_mult()
		* (_rosette_leaf_scale() if _is_rosette else _node_size_gradient(rel))
		* em_k, 0.7, 1.3)
	var leaf_ramp: Array = _emersed_waxy_ramp(ramp, stem_pos.y)
	for slot in slot_count:
		var leaf_node := Node3D.new()
		leaf_node.position = stem_pos
		leaf_node.scale = Vector3.ONE * leaf_scale
		if _is_rosette:
			leaf_node.rotation.y = _rosette_leaf_yaw(current_height)
			leaf_node.rotation.x = _rosette_pitch()
		else:
			leaf_node.rotation.y = _stem_leaf_yaw_at_slot(current_height, slot, slot_count)
			leaf_node.rotation.x = _shade_pitch()
		var mods: Dictionary = _leaf_mods_emersed(stem_pos.y, _leaf_mods())
		if _is_bucephalandra():
			_leaf_groups.append(_bake_buce_leaf(
				leaf_node.transform, leaf_ramp, age_frac, mods))
		else:
			var template: Array
			if _is_java_fern_species():
				template = _template_java_fern_frond(current_height, rise)
			elif _stem_leaf_serration_applies(rel):
				template = _serrated_lance_template(current_height, rise)
			else:
				template = LeafShapes.get_leaf_template("lance", {
					"pair_index": current_height,
					"rise": rise,
					"blade_side": -1,
				})
			var grp: Array = _bake_leaf_template(
				leaf_node.transform, template, leaf_ramp, age_frac, mods)
			_append_java_fern_plantlet_buds(grp, leaf_node.transform, leaf_ramp)
			_leaf_groups.append(grp)
		_leaf_ages.append(_t)
		_register_leaf_age(_t)
		leaf_node.free()


func _grow_needle_leaf(ramp: Array, age_frac: float, _rel: float,
		photo_offset: Vector2) -> void:
	# A07.4 — dwarf hairgrass books discrete terete culms at the crown
	# (ribbon-style count↑ with height). Other needle taxa keep the fan tuft.
	if _uses_hairgrass_culms():
		_grow_hairgrass_culms(ramp, age_frac, photo_offset)
		return
	# W1-005 / QUEUE P10 — guild gate: rosette crypt tuft vs whorled stem vs scatter.
	if _is_rosette or species_id.to_lower().begins_with("crypt"):
		_grow_needle_rosette_tuft(ramp, age_frac, photo_offset)
		return
	if _is_stem_skeleton or whorled_leaves:
		_grow_needle_whorl(ramp, age_frac, photo_offset)
		return
	# Carpet / generic needle scatter (non-hairgrass mats).
	var leaf_node := Node3D.new()
	var spread: float = VOXEL_SIZE * 0.40
	leaf_node.position = _clamp_growth_offset(Vector3(
		photo_offset.x + randf_range(-spread, spread),
		VOXEL_SIZE * 0.2,
		photo_offset.y + randf_range(-spread, spread),
	))
	leaf_node.rotation.y = randf() * TAU
	var em_k: float = _emersed_scale_factor(leaf_node.position.y)
	leaf_node.scale = Vector3.ONE * em_k
	var needle_len: int = clampi(leaf_length, 2, 6)
	var template: Array = LeafShapes.get_leaf_template("needle", {
		"length": needle_len,
		"culms": 7,
	})
	_leaf_groups.append(_bake_leaf_template(
		leaf_node.transform, template,
		_emersed_waxy_ramp(ramp, leaf_node.position.y), age_frac,
		_leaf_mods_emersed(leaf_node.position.y, {})))
	_leaf_ages.append(_t)
	_register_leaf_age(_t)
	leaf_node.free()


func _grow_needle_rosette_tuft(ramp: Array, age_frac: float,
		photo_offset: Vector2) -> void:
	# crypt_parva / needle rosettes — 1–2 subulate blades at the crown, not lawn scatter.
	var serial: int = _leaf_groups.size()
	var blades: int = 1 if leaf_length <= 2 else 2
	var crown: Vector3 = _rosette_crown_pos()
	for b in blades:
		var yaw: float = _rosette_leaf_yaw(serial * blades + b, 0.08)
		var leaf_node := Node3D.new()
		leaf_node.position = _clamp_growth_offset(Vector3(
			crown.x + photo_offset.x + cos(yaw) * VOXEL_SIZE * 0.08,
			crown.y + VOXEL_SIZE * 0.12,
			crown.z + photo_offset.y + sin(yaw) * VOXEL_SIZE * 0.08,
		))
		leaf_node.rotation.y = yaw
		leaf_node.rotation.x = 0.12
		var em_k: float = _emersed_scale_factor(leaf_node.position.y)
		leaf_node.scale = Vector3.ONE * em_k
		var template: Array = LeafShapes.get_leaf_template("needle", {
			"length": clampi(leaf_length, 2, 5),
			"culms": 1,
		})
		_leaf_groups.append(_bake_leaf_template(
			leaf_node.transform, template,
			_emersed_waxy_ramp(ramp, leaf_node.position.y), age_frac,
			_leaf_mods_emersed(leaf_node.position.y, {})))
		_leaf_ages.append(_t)
		_register_leaf_age(_t)
		leaf_node.free()


func _grow_needle_whorl(ramp: Array, age_frac: float,
		photo_offset: Vector2) -> void:
	# elodea-style: whorl_count short needles at the current stem node.
	# photo_offset already carries skeleton lateral placement when stem-skeleton.
	var n: int = maxi(whorl_count, 3)
	var stem_y: float = float(current_height) * VOXEL_SIZE * 0.85
	for i in n:
		var yaw: float = TAU * float(i) / float(n)
		var leaf_node := Node3D.new()
		leaf_node.position = _clamp_growth_offset(Vector3(
			photo_offset.x + cos(yaw) * VOXEL_SIZE * 0.12,
			stem_y + VOXEL_SIZE * 0.05,
			photo_offset.y + sin(yaw) * VOXEL_SIZE * 0.12,
		))
		leaf_node.rotation.y = yaw
		leaf_node.rotation.x = 0.35
		var em_k: float = _emersed_scale_factor(leaf_node.position.y)
		leaf_node.scale = Vector3.ONE * em_k
		var template: Array = LeafShapes.get_leaf_template("needle", {
			"length": clampi(leaf_length, 2, 4),
			"culms": 1,
		})
		_leaf_groups.append(_bake_leaf_template(
			leaf_node.transform, template,
			_emersed_waxy_ramp(ramp, leaf_node.position.y), age_frac,
			_leaf_mods_emersed(leaf_node.position.y, {})))
		_leaf_ages.append(_t)
		_register_leaf_age(_t)
		leaf_node.free()


# ---- Hairgrass culm crown (A07.4 / PA implement #39) ------------------------
# Eleocharis: each green “blade” is a photosynthetic culm from a basal sheath
# at one rhizome node. Growth books more culms (count tracks height); length
# tracks leaf_length + maturity. Keeps buried stolons + VT #273 peer links.
const HAIRGRASS_MAX_CULMS: int = 14
const HAIRGRASS_CULMS_PER_STEP: int = 2


func _uses_hairgrass_culms() -> bool:
	return _is_hairgrass_culm()


static func hairgrass_culm_count(h: int) -> int:
	if h <= 0:
		return 0
	# Seedling opens a small tuft; each height step adds culms up to the cap.
	return mini(HAIRGRASS_MAX_CULMS,
		clampi(3 + (h - 1) * HAIRGRASS_CULMS_PER_STEP, 3, HAIRGRASS_MAX_CULMS))


func _grow_hairgrass_culms(ramp: Array, age_frac: float,
		photo_offset: Vector2) -> void:
	var h_next: int = current_height + 1
	var target: int = hairgrass_culm_count(h_next)
	var have: int = 0
	for st in _leaf_states:
		if (st as Dictionary).has("hg_culm"):
			have += 1
	var habit: float = _carpet_habit() if is_carpet else 0.5
	# High CO₂ packs the crown tighter (lawn), unmet CO₂ loosens it slightly.
	var crown_r: float = VOXEL_SIZE * lerpf(0.14, 0.05, habit)
	while have < target and _leaf_states.size() == _leaf_groups.size():
		var serial: int = have
		var yaw: float = _rosette_leaf_yaw(serial, 0.06)
		var leaf_node := Node3D.new()
		var radial: float = crown_r * (0.35 + 0.65 * float(serial % 3) / 2.0)
		leaf_node.position = _clamp_growth_offset(Vector3(
			photo_offset.x + cos(yaw) * radial,
			VOXEL_SIZE * 0.12,
			photo_offset.y + sin(yaw) * radial,
		))
		leaf_node.rotation.y = yaw
		# Slight outward lean under good carpet habit (flow shimmer).
		leaf_node.rotation.x = lerpf(0.08, 0.18, habit) * (0.7 + 0.3 * float(serial % 2))
		var em_k: float = _emersed_scale_factor(leaf_node.position.y)
		leaf_node.scale = Vector3.ONE * em_k
		# Length tracks height: older crowns grow taller culms.
		var len_bonus: int = clampi(h_next - 1, 0, 2)
		var culm_len: int = clampi(leaf_length + len_bonus + (serial % 3) - 1, 2, 7)
		var template: Array = LeafShapes.get_leaf_template("needle", {
			"length": culm_len,
			"culms": 1,
		})
		_leaf_groups.append(_bake_leaf_template(
			leaf_node.transform, template,
			_emersed_waxy_ramp(ramp, leaf_node.position.y), age_frac,
			_leaf_mods_emersed(leaf_node.position.y, {})))
		_leaf_ages.append(_t)
		_register_leaf_age(_t)
		var booked: Dictionary = _leaf_states[_leaf_states.size() - 1]
		booked["hg_culm"] = serial
		booked["hg_birth_h"] = h_next
		leaf_node.free()
		have += 1


# VISUAL_TRUTH #269 — Ludwigia-type and other red-underside stem species.
func _is_lotus_species() -> bool:
	var sid: String = species_id.to_lower()
	return sid.contains("lotus") or sid == "tiger_lotus" or sid.contains("nymphaea")


# VISUAL_TRUTH #283 — red-brown mottled arrow pads on long stalks.
func _lotus_pad_mods(ramp: Array, _age_frac: float) -> Dictionary:
	var mods: Dictionary = _leaf_mods()
	var under: Color = Color8(112, 48, 34)
	if ramp.size() > 2:
		under = (ramp[2] as Color).darkened(0.18)
	mods["tone_under"] = under.lerp(Color8(88, 36, 28), clampf(red_potential, 0.0, 1.0) * 0.45)
	return mods


func _lotus_arrow_pad_voxels(radius: int, ramp: Array, age_frac: float,
		mods: Dictionary) -> Array:
	var nodes: Array = []
	var varieg: float = float(mods.get("variegation", 0.0))
	var lotus_irid: float = float(mods.get("iridescence", 0.0))
	var tone_under_v: Variant = mods.get("tone_under", null)
	var tip_z: int = radius + 1
	for dz in range(-radius, tip_z + 1):
		for dx in range(-radius, radius + 1):
			var nz: float = float(dz) / float(maxi(1, radius))
			var nx: float = float(dx) / float(maxi(1, radius))
			var squash: float = 1.0 - absf(nx) * 0.18
			if float(dx * dx) + float(dz * dz) * squash > float(radius * radius):
				continue
			if dz > radius and absi(dx) > maxi(1, radius - dz + radius):
				continue
			var t: float = clampf(Vector2(nx, nz).length(), 0.0, 1.0)
			var color: Color = LeafShapes._modify_color(
				LeafShapes._leaf_color(ramp, 1.0 - t, age_frac, dz == 0 and dx == 0),
				1.0 - t, varieg, tone_under_v, lotus_irid)
			var mi := MeshInstance3D.new()
			mi.mesh = VoxelMat.get_box(Vector3(
				VOXEL_SIZE * 0.82, VOXEL_SIZE * 0.17, VOXEL_SIZE * 0.82))
			mi.material_override = VoxelMat.make_foliage(color)
			mi.position = Vector3(
				float(dx) * VOXEL_SIZE * 0.72,
				0.0,
				float(dz) * VOXEL_SIZE * 0.72,
			)
			nodes.append(mi)
	return nodes


func _grow_lotus_leaf(ramp: Array, age_frac: float, rel: float,
		photo_offset: Vector2) -> void:
	var leaf_node := Node3D.new()
	var yaw: float = _rosette_leaf_yaw(current_height) if _is_rosette \
		else _leaf_yaw(current_height)
	var lean_s: Vector2 = _stem_lean_offset(rel) * 0.75
	var crown := Vector3(lean_s.x + photo_offset.x, VOXEL_SIZE * 0.35,
		lean_s.y + photo_offset.y)
	if _is_rosette:
		crown = _rosette_crown_pos()
	var emersed_k: float = clampf(_emersed_remaining / EMERSED_DURATION_S, 0.0, 1.0)
	var lsm: float = clampf(leaf_size_mult * _visual_youth_scale()
		* (1.0 + emersed_k * 0.15) * _shade_size_mult()
		* (_rosette_leaf_scale() if _is_rosette else _node_size_gradient(rel)),
		0.5, 1.8)
	var stalk_segs: int = clampi(int(leaf_length * lsm * 1.1), 3, 7)
	var stalk_col: Color = (ramp[1] as Color).darkened(0.22) if ramp.size() > 1 \
		else Color8(62, 88, 42)
	stalk_col = stalk_col.lerp(Color8(118, 72, 48), 0.28)
	var stalk_top: Vector3 = crown
	for seg_i in stalk_segs:
		var seg_y: float = float(seg_i + 1) * VOXEL_SIZE * 0.82
		var seg := MeshInstance3D.new()
		seg.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.78, VOXEL_SIZE * 0.14))
		seg.material_override = VoxelMat.make_foliage(
			stalk_col.lerp(stalk_col.lightened(0.12), float(seg_i) / float(stalk_segs)))
		seg.position = crown + Vector3(0.0, seg_y, 0.0)
		_register_stem_voxel(seg)
		stalk_top = seg.position
	leaf_node.position = stalk_top + Vector3(0.0, VOXEL_SIZE * 0.25, 0.0)
	# Hold the pad out in the mid-column, not flat on the substrate plane.
	leaf_node.rotation = Vector3(lerpf(0.22, 0.48, rel), yaw, 0.0)
	var radius: int = clampi(int(2.0 * lsm), 2, 4)
	var mods: Dictionary = _lotus_pad_mods(ramp, age_frac)
	var leaf_voxels: Array = _lotus_arrow_pad_voxels(radius, ramp, age_frac, mods)
	_leaf_groups.append(_bake_leaf(leaf_node, leaf_voxels))
	_leaf_ages.append(_t)
	_register_leaf_age(_t)
	leaf_node.free()


func _two_faced_leaf_tints() -> Dictionary:
	if is_carpet or _is_rosette:
		return {}
	if leaf_form not in ["lance", "oval", "spade", "pinnate", "paddle", "lobed", "fingered"]:
		return {}
	var sid: String = species_id.to_lower()
	var under: Color = Color8(176, 36, 28)
	if underside_tone is Color:
		under = underside_tone as Color
	elif sid.contains("ludwigia"):
		under = Color8(200, 42, 30) if sid.contains("super") else Color8(176, 36, 28)
	elif sid.contains("reineckii") or sid.contains("alternanthera"):
		under = Color8(150, 28, 110)
	else:
		return {}
	return {"under": under}


func _two_faced_voxel_color(base: Color, lv: LeafShapes.LeafVoxel,
		mods: Dictionary) -> Color:
	var under_v: Variant = mods.get("tone_under", null)
	if not (under_v is Color):
		return base
	var under: Color = under_v as Color
	var sz: Vector3 = lv.size
	var thin_axis: int = 0
	if sz.y < sz.x and sz.y <= sz.z:
		thin_axis = 1
	elif sz.z < sz.x and sz.z < sz.y:
		thin_axis = 2
	var comp: float = lv.xform.origin.x
	if thin_axis == 1:
		comp = lv.xform.origin.y
	elif thin_axis == 2:
		comp = lv.xform.origin.z
	if comp < -VOXEL_SIZE * 0.015:
		return base.lerp(under, 0.78)
	if comp > VOXEL_SIZE * 0.015:
		return base.lightened(0.06)
	return base.lerp(under, 0.32)


func _moss_growth_front_applies() -> bool:
	if is_moss_architecture():
		return true
	if PlantGenome.MOSS_LEAF_FORMS.has(leaf_form):
		return true
	return species_id.to_lower().contains("moss")


# VISUAL_TRUTH #272 — bright new growth at frond tips tracks growth_progress.
func _apply_moss_frond_growth_front() -> void:
	if _leaf_groups.is_empty():
		return
	var tip_k: float = clampf(growth_progress, 0.0, 1.0)
	if tip_k < 0.02:
		return
	var grp: Array = _leaf_groups[_leaf_groups.size() - 1]
	var start: int = maxi(0, grp.size() - 3)
	for i in range(start, grp.size()):
		var h: VoxelBatch.Handle = grp[i]
		if h != null and h.alive:
			var fresh: Color = h.base_color.lightened(0.08 + 0.38 * tip_k)
			h.set_color(fresh)


func _glossostigma_lies_flat() -> bool:
	return is_carpet and species_id.to_lower().contains("glosso")


func _grow_glossostigma_pair(ramp: Array, age_frac: float, photo_offset: Vector2,
		yaw: float, lsm: float, mods: Dictionary) -> void:
	var pose: Dictionary = _carpet_creep_node_pose(photo_offset)
	var habit: float = float(pose.habit)
	var base_pos: Vector3 = pose.pos as Vector3
	var creep_yaw: float = float(pose.yaw)
	# Prefer the caller's yaw when the creep phase has not advanced yet.
	if current_height <= 0:
		creep_yaw = yaw
	var sl: int = clampi(int(leaf_length * lsm), 2, 5)
	var sw: int = clampi(int(2.0 * lsm + 0.5), 2, 4)
	var template: Array = LeafShapes.get_leaf_template("spade", {
		"length": sl, "width": sw,
		"quilted": quilted, "wavy": wavy_edges,
	})
	# VISUAL_TRUTH #274 — met CO₂ keeps paddles flat; unmet climbs upright.
	var pitch: float = lerpf(0.22, PI * 0.5, habit)
	for pair_i in 2:
		var leaf_node := Node3D.new()
		var pair_yaw: float = creep_yaw + float(pair_i) * PI
		var spread: float = VOXEL_SIZE * lerpf(0.28, 0.20, habit)
		leaf_node.position = base_pos + Vector3(
			cos(pair_yaw) * spread,
			VOXEL_SIZE * 0.04,
			sin(pair_yaw) * spread,
		)
		leaf_node.rotation = Vector3(pitch, pair_yaw, 0.0)
		_leaf_groups.append(_bake_leaf_template(
			leaf_node.transform, template, ramp, age_frac, mods))
		_leaf_ages.append(_t)
		_register_leaf_age(_t)
		leaf_node.free()
	if habit > 0.32 or base_pos.y < VOXEL_SIZE * 0.38:
		_add_carpet_stolon_node_root_nub(base_pos, creep_yaw)


# PA-B07 — MC / HC creeping stem: opposite round pads on a horizontal node chain.
func _grow_carpet_creep_round_pair(ramp: Array, age_frac: float,
		photo_offset: Vector2, yaw: float, lsm: float, mods: Dictionary) -> void:
	var pose: Dictionary = _carpet_creep_node_pose(photo_offset)
	var habit: float = float(pose.habit)
	var base_pos: Vector3 = pose.pos as Vector3
	var creep_yaw: float = float(pose.yaw)
	if current_height <= 0:
		creep_yaw = yaw
	var stem_col: Color = (ramp[1] as Color).darkened(0.12) \
		if ramp.size() > 1 else Color8(48, 72, 38)
	var stem_mi := MeshInstance3D.new()
	stem_mi.mesh = VoxelMat.get_box(Vector3(
		VOXEL_SIZE * lerpf(0.14, 0.10, habit),
		VOXEL_SIZE * 0.08,
		VOXEL_SIZE * lerpf(0.24, 0.14, habit)))
	stem_mi.material_override = VoxelMat.make_foliage(stem_col)
	stem_mi.position = base_pos
	stem_mi.rotation.y = creep_yaw
	_register_stem_voxel(stem_mi)
	# Round pads are built in XZ, so a compact mat needs near-zero
	# tilt. A quarter turn would stand the blade on its edge.
	var pitch: float = lerpf(0.60, 0.03, habit)
	var pack: float = lerpf(0.85, 1.08, habit)
	var radius: int = clampi(int(2.0 * lsm * pack), 1, 4)
	for pair_i in 2:
		var leaf_node := Node3D.new()
		var pair_yaw: float = creep_yaw + float(pair_i) * PI
		var spread: float = VOXEL_SIZE * lerpf(0.30, 0.18, habit)
		leaf_node.position = base_pos + Vector3(
			cos(pair_yaw) * spread,
			VOXEL_SIZE * 0.04,
			sin(pair_yaw) * spread,
		)
		leaf_node.rotation = Vector3(pitch, pair_yaw, 0.0)
		var pads: Array = LeafShapes.build_round_pad(radius, ramp, age_frac, mods)
		_leaf_groups.append(_bake_leaf(leaf_node, pads))
		_leaf_ages.append(_t)
		_register_leaf_age(_t)
		leaf_node.free()
	if habit > 0.32 or base_pos.y < VOXEL_SIZE * 0.38:
		_add_carpet_stolon_node_root_nub(base_pos, creep_yaw)


# Compose the modifier Dictionary handed to the leaf builders. Populated
# from genome traits set in init() — variegation, quilted, wavy_edges, the
# optional underside tone. The builders accept missing keys (default 0/false).
func _leaf_mods() -> Dictionary:
	var mods: Dictionary = {
		"variegation": variegation,
		"quilted": quilted,
		"wavy": wavy_edges,
		"tone_under": underside_tone,
		"iridescence": iridescence,
		"asymmetry_seed": asymmetry_seed,
		"leaf_thickness": leaf_thickness,
	}
	var two_faced: Dictionary = _two_faced_leaf_tints()
	if not two_faced.is_empty():
		mods["tone_under"] = two_faced["under"]
		mods["two_faced"] = true
	return mods


# Unified grow path for the new (post-expansion) leaf forms. Each shape has
# a sensible default node placement; the builder is dispatched on `kind`.
# Returns the placed leaf_node's voxel array via _bake_leaf into _leaf_groups.
func _grow_shaped_leaf(ramp: Array, age_frac: float, rel: float,
		photo_offset: Vector2, kind: String) -> void:
	var leaf_node := Node3D.new()
	var yaw: float = _rosette_leaf_yaw(current_height) if _is_rosette \
		else _leaf_yaw(current_height)
	# Epiphytes: tip-biased rhizome attach (PA-B05 / I26.c) — newest leaf on
	# the apex, guild caps, crown clearance along the host normal (#666).
	# Non-epiphytes use the legacy vertical stacking.
	if is_epiphyte and _rhizome_attach_points.size() > 0:
		leaf_node.position = _rhizome_leaf_attach_pose(photo_offset)
		# Leaves emerge around the rhizome by the same divergence angle.
		leaf_node.rotation.y = yaw
	else:
		var lean_s: Vector2 = _stem_lean_offset(rel) * 0.92
		leaf_node.position = _clamp_growth_offset(Vector3(
			lean_s.x + photo_offset.x,
			current_height * VOXEL_SIZE * 0.85 + _internode_extension_y + VOXEL_SIZE * 0.4,
			lean_s.y + photo_offset.y,
		))
		leaf_node.rotation.y = yaw
	leaf_node.rotation.x = _shade_pitch()
	if _is_rosette:
		leaf_node.position = _rosette_crown_pos()
		leaf_node.rotation.x = _rosette_pitch()
	# Apply emersed-form size boost when the plant is still in its first
	# minute. Linear fade so the transition reads as growth changing form.
	var emersed_k: float = clampf(_emersed_remaining / EMERSED_DURATION_S, 0.0, 1.0)
	var node_local_y: float = leaf_node.position.y
	var lsm: float = clampf(leaf_size_mult * _visual_youth_scale()
		* (1.0 + emersed_k * 0.15) * _shade_size_mult()
		* (_rosette_leaf_scale() if _is_rosette else _node_size_gradient(rel))
		* _emersed_scale_factor(node_local_y),
		0.5, 1.8)
	var leaf_ramp: Array = _emersed_waxy_ramp(ramp, node_local_y)
	var mods: Dictionary = _leaf_mods_emersed(node_local_y, _leaf_mods())
	# Stem internode — visible thin stem segment for whorled-leaf plants
	# (Rotala, Limnophila). Without this they read as a stack of leaves
	# with no stem connecting them. Skipped for epiphytes (the rhizome IS
	# the visible structural element). Downy (helferi) owns its own
	# 4-angled stub inside LeafShapes.build_downy — don't double-draw.
	if whorled_leaves and not is_epiphyte and kind != "downy":
		var stem_color: Color = (ramp[1] as Color).darkened(0.22) \
			if ramp.size() > 1 else Color8(48, 62, 32)
		stem_color = _stem_tone(stem_color)
		var stem_mi := MeshInstance3D.new()
		stem_mi.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.36, VOXEL_SIZE * 0.85, VOXEL_SIZE * 0.36))
		stem_mi.material_override = VoxelMat.make_foliage(stem_color)
		stem_mi.position = leaf_node.position + Vector3(0.0, -VOXEL_SIZE * 0.30, 0.0)
		_add_petiole(leaf_node.position, ramp)
		_register_stem_voxel(stem_mi)
	# Deterministic forms come from the shared data-only template cache (#23);
	# the randomized ones below still build throwaway nodes, since their
	# geometry is rolled per leaf and must not be shared.
	var template: Array = []
	var leaf_voxels: Array = []
	match kind:
		"spade":
			if _glossostigma_lies_flat():
				_grow_glossostigma_pair(ramp, age_frac, photo_offset, yaw, lsm, mods)
				leaf_node.free()
				return
			if _is_anubias_species():
				_add_anubias_thick_petiole(leaf_node.position, leaf_ramp)
				template = _template_anubias_heart_leaf(lsm)
			else:
				var sl: int = clampi(int(leaf_length * lsm), 3, 8)
				var sw: int = clampi(int(3.0 * lsm + 0.5), 2, 5)
				template = LeafShapes.get_leaf_template("spade", {
					"length": sl, "width": sw,
					"quilted": quilted, "wavy": wavy_edges,
				})
		"cordate":
			# Cordate leaves stay flat-ish, but still spaced by divergence.
			leaf_node.rotation.y = yaw
			leaf_node.rotation.x = _shade_pitch() * 0.5
			template = LeafShapes.get_leaf_template("cordate", {
				"quilted": quilted, "wavy": wavy_edges,
			})
		"pinnate":
			var pl: int = clampi(int(leaf_length * lsm), 3, 7)
			var pin_kind: String = "bolbitis" if _is_bolbitis_species() else "pinnate"
			template = LeafShapes.get_leaf_template(pin_kind, {
				"length": pl, "quilted": quilted,
			})
		"starburst":
			# Starburst is a one-time rosette; only build at very low height
			# (the rosette IS the plant) — otherwise it stacks weirdly.
			if current_height > 2:
				_grow_column_voxel(ramp, rel, photo_offset)
				leaf_node.free()
				return
			var blades: int = clampi(int(7.0 * lsm), 5, 12)
			var blade_len: int = clampi(int(leaf_length * lsm), 3, 7)
			leaf_voxels = LeafShapes.build_starburst(
				blades, blade_len, ramp, age_frac, mods)
		"four_leaf":
			# Marsilea is a carpet rosette; only one cross per "plant".
			if current_height > 1:
				_grow_column_voxel(ramp, rel, photo_offset)
				leaf_node.free()
				return
			template = LeafShapes.get_leaf_template("four_leaf", {
				"lobes": _effective_leaflet_count(),
			})
		"fingered":
			var fl: int = clampi(int(leaf_length * lsm), 4, 8)
			var finger_n: int = 2 + int(clampf(age_frac, 0.0, 1.0) * 2.0)
			template = LeafShapes.get_leaf_template("fingered", {
				"length": fl, "fingers": finger_n, "quilted": quilted,
			})
		"downy":
			# One whorl unit per grow step; stacked short internodes = cushion.
			var dmods: Dictionary = mods.duplicate()
			dmods["etiolation"] = _current_etiolation()
			dmods["light"] = clampf(_light_avg / 0.48, 0.0, 1.0)
			dmods["whorl_count"] = 4 if whorl_count < 3 else whorl_count
			dmods["whorl_phase"] = float(current_height % 2) \
				* (TAU / float(maxi(2, int(dmods["whorl_count"]) * 2)))
			dmods["quilted"] = quilted
			dmods["wavy"] = wavy_edges
			leaf_voxels = LeafShapes.build_downy(ramp, age_frac, dmods)
		"round":
			# PA-B07 — MC / HC grow as opposite pads on a creeping stem, not a
			# vertical pad stack. Other round forms keep the raft pose.
			if _carpet_round_creep_species():
				_grow_carpet_creep_round_pair(
					ramp, age_frac, photo_offset, yaw, lsm, mods)
				leaf_node.free()
				return
			# Pads sit flat on the surface plane, rotated only about Y so a
			# raft of them does not share one orientation.
			leaf_node.rotation = Vector3(0.0, yaw, 0.0)
			var radius: int = clampi(int(2.0 * lsm), 2, 4)
			leaf_voxels = LeafShapes.build_round_pad(radius, ramp, age_frac, mods)
		"oval":
			if _is_anubias_species():
				_add_anubias_thick_petiole(leaf_node.position, leaf_ramp)
				template = _template_anubias_heart_leaf(lsm)
			elif _is_bucephalandra():
				_leaf_groups.append(_bake_buce_leaf(
					leaf_node.transform, leaf_ramp, age_frac, mods))
				_leaf_ages.append(_t)
				_register_leaf_age(_t)
				leaf_node.free()
				return
			else:
				template = LeafShapes.get_leaf_template("oval")
		"lobed":
			var ll: int = clampi(int(leaf_length * lsm), 3, 8)
			template = LeafShapes.get_leaf_template("lobed", {"length": ll})
		"java_moss", "christmas_moss", "weeping_moss", "flame_moss":
			var ml: int = clampi(int(leaf_length * lsm), 3, 7)
			template = LeafShapes.get_leaf_template(kind, {"length": ml})
		"feathery":
			# Feathery fan whorls stay level around the stem node with slight twist.
			leaf_node.rotation = Vector3(0.0, yaw, 0.0)
			var flen: int = clampi(int(leaf_length * lsm), 2, 5)
			template = LeafShapes.get_leaf_template("feathery", {"length": flen})
		_:
			_grow_column_voxel(ramp, rel, photo_offset)
			leaf_node.free()
			return
	if not template.is_empty():
		_leaf_groups.append(_bake_leaf_template(
			leaf_node.transform, template, leaf_ramp, age_frac, mods))
		_leaf_ages.append(_t)
		_register_leaf_age(_t)
		leaf_node.free()
		return
	if leaf_voxels.is_empty():
		leaf_node.free()
		return
	_leaf_groups.append(_bake_leaf(leaf_node, leaf_voxels))
	_leaf_ages.append(_t)
	_register_leaf_age(_t)
	leaf_node.free()


func _add_evolutionary_accessory(ramp: Array, rel: float, photo_offset: Vector2) -> void:
	var accent: Color = ramp[clampi(int(rel * 5.0), 0, 5)]
	# n is a transient transform holder; accessory voxels bake into the foliage
	# MultiMesh just like leaves.
	var n := Node3D.new()
	var y: float = current_height * VOXEL_SIZE * 0.82 + _internode_extension_y + VOXEL_SIZE * 0.45
	# Accessories sit on the divergence spiral too, one half-step off the
	# leaf at this node so they read as a branchlet beside it.
	var acc_yaw: float = _phyllotaxis_yaw(current_height) + PI * 0.5
	var side: float = cos(acc_yaw)
	n.position = _clamp_growth_offset(Vector3(
		photo_offset.x + side * VOXEL_SIZE * randf_range(0.45, 1.2),
		y,
		photo_offset.y + randf_range(-VOXEL_SIZE * 0.5, VOXEL_SIZE * 0.5),
	))
	var acc_voxels: Array = []
	match leaf_form:
		"ribbon":
			for i in 2 + int(randf() < 0.45):
				var mi := MeshInstance3D.new()
				mi.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.22, VOXEL_SIZE * 0.45, VOXEL_SIZE * 0.28))
				mi.material_override = VoxelMat.make_foliage(accent.lightened(0.04 * float(i)))
				mi.position = Vector3(side * VOXEL_SIZE * 0.18 * float(i), VOXEL_SIZE * 0.28 * float(i), 0)
				acc_voxels.append(mi)
		"needle":
			for x_side in [-1.0, 1.0]:
				var mi2 := MeshInstance3D.new()
				mi2.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.18, VOXEL_SIZE * 0.22, VOXEL_SIZE * 0.36))
				mi2.material_override = VoxelMat.make_foliage(accent.lightened(0.08))
				mi2.position = Vector3(x_side * VOXEL_SIZE * 0.16, VOXEL_SIZE * 0.1, 0)
				acc_voxels.append(mi2)
		"lance":
			for i in 2:
				var mi3 := MeshInstance3D.new()
				mi3.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.22, VOXEL_SIZE * 0.34, VOXEL_SIZE * 0.20))
				mi3.material_override = VoxelMat.make_foliage(accent.lerp(Color8(225, 205, 120), 0.05))
				mi3.position = Vector3(side * VOXEL_SIZE * 0.18, VOXEL_SIZE * 0.24 * float(i), VOXEL_SIZE * 0.16 * float(i))
				acc_voxels.append(mi3)
		_:
			# Column / moss fallback — a short connected stub, never a lone
			# mid-air cube. Two stacked voxels share the leaf group's sway.
			for i in 2:
				var mi4 := MeshInstance3D.new()
				mi4.mesh = VoxelMat.get_box(Vector3(
					VOXEL_SIZE * 0.20, VOXEL_SIZE * 0.28, VOXEL_SIZE * 0.20))
				mi4.material_override = VoxelMat.make_foliage(accent.lightened(0.04 * float(i)))
				mi4.position = Vector3(
					side * VOXEL_SIZE * 0.10,
					VOXEL_SIZE * 0.22 * float(i),
					0.0)
				acc_voxels.append(mi4)
	_leaf_groups.append(_bake_leaf(n, acc_voxels))
	_leaf_ages.append(_t)
	_register_leaf_age(_t)
	n.free()


func _build_stressed_ramp(base_ramp: Array) -> Array:
	var stressed: Array = []
	var stress_amt: float = clampf(1.0 - _health_smooth, 0.0, 1.0)
	for c in base_ramp:
		var sc: Color = LeafShapes.stress_color(c as Color, stress_amt, STRESS_RAMP)
		stressed.append(sc)
	return stressed


# Compute the "anthocyanin response" ramp — the brighter half of the ramp
# (sun-facing leaves) is lerped toward a red/orange/magenta target color
# proportional to:
#   red_potential * light * (1 - shade) * (0.6 + 0.4 * co2_met)
# Where co2_met = co2_level >= co2_demand (smooth).
# Real-tank parallel: red plants need high light + CO2 + lean nitrogen to
# produce visible anthocyanin. We approximate the lean-N requirement via
# the health/stress system implicitly — plants under nutrient stress get
# less green chlorophyll showing, letting the red drive through.
func _red_boosted_ramp(base_ramp: Array) -> Array:
	if base_ramp.size() < 4 or red_potential <= 0.0:
		return base_ramp
	var sim_d: Node = _find_sim()
	var light: float = clampf(_photosynthetic_exposure(sim_d, 1.0), 0.0, 1.0)
	var shade_term: float = clampf(_shade_mult, 0.5, 1.0)
	var co2_now: float = 0.0
	if sim_d != null and sim_d.has_method("co2_level"):
		co2_now = sim_d.co2_level()
	# Smooth co2_met: 0 when CO2 << demand, 1 when CO2 >= demand
	var co2_met: float = clampf((co2_now - co2_demand * 0.3) / maxf(co2_demand, 0.001), 0.0, 1.0)
	# Light spectrum multiplier — warm bulbs (>0.5) boost reds, cool bulbs
	# (<0.5) dampen them. Effect is mild (±35%) so it composes with the
	# bigger drivers (red_potential × light × co2_met).
	var spectrum: float = 0.5
	if sim_d != null and sim_d.has_method("light_spectrum"):
		spectrum = sim_d.light_spectrum()
	var spectrum_mult: float = 0.65 + spectrum * 0.7
	var k: float = red_potential * light * shade_term * (0.55 + 0.45 * co2_met) * spectrum_mult
	# Trace iron (#58): reds fade when the iron pool is drawn down — a heavy
	# red planting needs richer substrate or dosing to hold its color.
	if sim_d != null and sim_d.get("water_chemistry") != null \
			and sim_d.water_chemistry.has_method("iron_level"):
		k *= clampf(float(sim_d.water_chemistry.iron_level()) / 0.6, 0.3, 1.0)
	if k < 0.05:
		return base_ramp
	# Red target reads from the ramp's existing top color and lerps toward
	# a saturated red/magenta — we want "this plant's red", not arbitrary.
	# When ramp_override already has red bias (e.g. Ludwigia Super Red),
	# the lerp is gentle; when ramp is green, the lerp transforms.
	var hot: Color = Color(0.92, 0.32, 0.32)
	# Tinted hot: pull toward whatever the ramp's top color suggests so a
	# magenta-leaning ramp goes magenta and a peach-leaning ramp goes
	# orange. 30% of "hot" comes from ramp_top, 70% from our default.
	var top: Color = base_ramp[base_ramp.size() - 1]
	hot = hot.lerp(Color(top.r * 1.2, top.g * 0.55, top.b * 0.55), 0.30)
	var out: Array = []
	for i in base_ramp.size():
		var rel: float = float(i) / float(base_ramp.size() - 1)
		# Only the bright half (rel > 0.4) shifts — base / shade voxels keep
		# their original tone, giving the gradient a visible "red on top,
		# green at base" silhouette like a real Rotala H'ra stem.
		var per_voxel_k: float = k * smoothstep(0.4, 1.0, rel)
		var c: Color = (base_ramp[i] as Color).lerp(hot, per_voxel_k)
		out.append(c)
	return out


func biomass() -> int:
	# Trailing surface internodes are real stem tissue grown with nutrient
	# spent, so they count; vertical nodes are current_height as before.
	return current_height + _alive_trail_count()


# Holistic #141 — one authoritative budget for ecology + visuals.
# Adapter, shade, grazing, and trim all read this same number.
func ecology_biomass() -> float:
	return float(biomass())


func ecology_nutrient_demand() -> float:
	return clampf(nutrient_demand, 0.0, 1.0)


func ecology_graze(amount: int) -> int:
	return nibble(maxi(0, amount))


func ecology_die() -> void:
	if is_dying:
		return
	_on_death()
	queue_free()


func _vitals_growth_mult(sim_driver: Node) -> float:
	if sim_driver == null or sim_driver.get("tank_vitals") == null:
		return 1.0
	var vitals: Dictionary = sim_driver.tank_vitals
	var mult: float = 1.0
	match int(vitals.get("cycle_phase", 0)):
		WaterChemistry.CyclePhase.CYCLING, WaterChemistry.CyclePhase.ESTABLISHED:
			mult = 1.08
		WaterChemistry.CyclePhase.AMMONIA_SPIKE, WaterChemistry.CyclePhase.NITRITE_SPIKE:
			mult = 0.82
		WaterChemistry.CyclePhase.NEW_TANK:
			mult = 0.92
	var bloom: float = float(vitals.get("bloom_pressure", 0.0))
	mult *= 1.0 - bloom * 0.22
	return clampf(mult, 0.55, 1.15)


func _biofilm_spread_factor() -> float:
	if not is_epiphyte and not has_plantlets:
		return 1.0
	var sim_driver: Node = _find_sim()
	if sim_driver == null:
		return 1.0
	var w: Node = _world_node(sim_driver)
	if w == null or w.get("biofilm_progress") == null:
		return 0.5
	var bio: float = clampf(float(w.biofilm_progress), 0.0, 0.7)
	var graze: float = 0.0
	if w.has_method("live_microfauna_count"):
		graze = clampf(float(w.live_microfauna_count()) / 120.0, 0.0, 0.35)
	return clampf(bio / 0.42 - graze * 0.4, 0.08, 1.0)


static func _record_melt_cluster(sim_d: Node) -> void:
	var now: int = int(Time.get_unix_time_from_system())
	_melt_cluster_times.append(now)
	while _melt_cluster_times.size() > 0 and now - int(_melt_cluster_times[0]) > 60:
		_melt_cluster_times.pop_front()
	if _melt_cluster_times.size() >= 3 and now - _melt_wave_headline_unix > 90:
		_melt_wave_headline_unix = now
		if sim_d.has_method("emit_eco_event"):
			sim_d.emit_eco_event("flora",
				"Plant melt wave — cycling stress across the crypts.", 2, true)


# Scan sibling plants under plants_root for the tallest one within
# SHADE_RADIUS. If at least one is meaningfully taller (SHADE_HEIGHT_DELTA),
# this plant is shaded and grows slower. Called from tick() every few
# seconds, not per-tick, since the answer is slow-moving.
func _recompute_shade() -> void:
	_shade_mult = 1.0
	var sim_driver: Node = _find_sim()
	var candidates: Array = []
	if sim_driver != null:
		candidates = SimGate.query_plants_in_radius(sim_driver, _world_pos, SHADE_RADIUS)
	else:
		var parent := get_parent()
		if parent == null:
			return
		for child in parent.get_children():
			if child is Plant:
				candidates.append(child)
	var rad2: float = SHADE_RADIUS * SHADE_RADIUS
	for child in candidates:
		# Cached neighbors can disappear between grid rebuilds. Even `is`
		# raises on a freed Object, so validity must precede the type check.
		if not is_instance_valid(child) or not (child is Plant):
			continue
		var op: Plant = child
		if op == self or op.is_queued_for_deletion():
			continue
		var dx: float = op._world_pos.x - _world_pos.x
		var dz: float = op._world_pos.z - _world_pos.z
		if dx * dx + dz * dz > rad2:
			continue
		if op.current_height > current_height + SHADE_HEIGHT_DELTA:
			_shade_mult = SHADE_PENALTY
			return


# Compute & apply pale (CO₂) or yellow (iron) tint to the topmost voxels.
# Reads effective illumination and uses growth_progress as an indirect "stalled
# photosynthesis" signal. We tint the top quartile of voxels because
# deficiencies show first on new growth in real plants (carbon demand
# and iron mobility both favor the youngest tissue).
func _apply_deficiency_tints(nutrient_mult: float) -> void:
	if voxels.is_empty():
		return
	var sim_driver: Node = _find_sim()
	var daylight: float = _photosynthetic_exposure(sim_driver, 1.0)
	# Symptoms now report measured local availability. Environmental guards
	# keep the cues readable: carbon demand matters under light, and iron
	# chlorosis appears on otherwise viable tissue.
	var co2_stressed: bool = daylight > 0.55 \
		and _root_co2_available < maxf(0.16, co2_demand * 0.55) \
		and _health_smooth > 0.5
	var iron_stressed: bool = _root_iron_available < 0.24 \
		and nutrient_mult > 0.2 and _health_smooth > 0.5
	if sim_driver != null and sim_driver.get("tank_vitals") != null:
		var phase: int = int(sim_driver.tank_vitals.get("cycle_phase", 0))
		if phase == WaterChemistry.CyclePhase.AMMONIA_SPIKE:
			iron_stressed = false
			co2_stressed = false
		elif phase >= WaterChemistry.CyclePhase.ESTABLISHED \
				and nutrient_mult > 0.25 and nutrient_mult < 0.55:
			iron_stressed = true
	var nitrogen_stressed: bool = nutrient_mult < 0.42 and not iron_stressed \
		and _health_smooth > 0.3
	var potassium_stressed: bool = not nitrogen_stressed and not iron_stressed \
		and nutrient_mult > 0.28 and nutrient_mult < 0.62
	var new_state: String = ""
	if nitrogen_stressed:
		new_state = "nitrogen"
	elif iron_stressed:
		new_state = "iron"
	elif potassium_stressed:
		new_state = "potassium"
	elif co2_stressed:
		new_state = "co2"
	if new_state == _deficiency_active:
		return
	if _deficiency_active != "" and new_state == "":
		_recovery_flush = true
	_deficiency_active = new_state
	_clear_pinholes()

	var tint: Color = Color(1, 1, 1, 1)
	if new_state == "nitrogen":
		tint = Color(0.95, 0.78, 0.28)
	elif new_state == "iron":
		tint = Color(0.9, 0.91, 0.78)
	elif new_state == "co2":
		tint = Color(0.88, 0.95, 0.84)
	# Apply to the top quartile of voxels (newest growth). We can't use
	# `instance uniform` for this — Godot 4 allocates a buffer slot for
	# every instance using that shader, and the tank has thousands of
	# voxels, so it blows past the global-shader-params buffer. Instead,
	# duplicate the material per tinted voxel and bake the tint into
	# its `albedo`. Original colors are recovered by re-fetching from
	# the per-voxel `base_color` meta we set at build time (see
	# VoxelMat callers), or by leaving the duplicated material in place
	# on the lucky few that already had a unique mat.
	var n: int = voxels.size()
	var newest: int = maxi(1, n - int(ceil(float(n) * 0.25)))
	var oldest: int = maxi(1, int(ceil(float(n) * 0.25)))
	for i in n:
		var vx: VoxelBatch.Handle = voxels[i]
		if vx == null or not vx.alive:
			continue
		if new_state == "nitrogen" and i < oldest:
			vx.set_color(vx.base_color.lerp(tint, 0.72))
		elif new_state == "iron" and i >= newest:
			vx.set_color(vx.base_color.lerp(tint, 0.7))
		elif new_state == "co2" and i >= newest:
			_apply_voxel_tint(vx, tint)
		else:
			_clear_voxel_tint(vx)
	if new_state == "potassium":
		_punch_potassium_holes()


# Per-tick leaf wilt + recovery. Walks _leaf_groups and recolors only
# each leaf's last (tip) handle by lerping its base color toward a dull
# yellow-brown when _health_smooth drops, and back when it rises. The
# rest of the leaf voxels stay their original tint, so a struggling
# plant reads as "tips browning first" — the way real aquatic plants
# show stress. Cost is one set_color() per leaf only when the target
# wilt level moves more than a small epsilon from the last applied
# level, so a steady-state healthy plant pays nothing per tick.
const _WILT_TIP_COLOR: Color = Color(0.46, 0.39, 0.22)

func _apply_leaf_wilt() -> void:
	if _melt_active:
		return
	if _leaf_groups.is_empty():
		return
	# Target wilt: 0 at health >= 0.65, climbs to 1 as health falls to 0.10.
	# Smoothstep gives an easing rather than a hard knee.
	# REAL_TANK_FIDELITY #115/#118 — older leaves brown tips even when healthy.
	var age_wilt: float = 0.0
	if not _leaf_ages.is_empty():
		var oldest: float = _t - _leaf_ages[0]
		age_wilt = clampf(oldest / 180.0, 0.0, 0.55)
	var target_wilt: float = maxf(smoothstep(0.65, 0.10, _health_smooth), age_wilt * 0.7)
	# Only repaint if the change is meaningful — keeps a healthy plant
	# from re-writing the multimesh every tick.
	if absf(target_wilt - _wilt_applied) < 0.06:
		return
	_wilt_applied = target_wilt
	for group in _leaf_groups:
		var arr: Array = group as Array
		if arr.is_empty():
			continue
		# Tip = last handle in the leaf's bake order. LeafShapes builds
		# outward from base to tip, so this maps cleanly to the most
		# distal voxel — what the eye reads as "the tip."
		var tip: VoxelBatch.Handle = arr[arr.size() - 1] as VoxelBatch.Handle
		if tip == null or not tip.alive:
			continue
		var wilted: Color = tip.base_color.lerp(_WILT_TIP_COLOR, target_wilt * 0.70)
		tip.set_color(wilted)


# Apply a multiplicative tint to a voxel by duplicating its (cached, shared)
# ShaderMaterial and rewriting albedo on the copy. Stores the original
# albedo in a meta so _clear_voxel_tint can restore it. Idempotent — if
# the voxel already has a tinted-copy material, just update the albedo.
func _punch_potassium_holes() -> void:
	for grp in _leaf_groups:
		var arr: Array = grp
		for i in arr.size():
			if i % 4 != 2:
				continue
			var h: VoxelBatch.Handle = arr[i]
			if h == null or not h.alive:
				continue
			h.set_visible(false)
			_pinhole_handles.append(h)


func _clear_pinholes() -> void:
	for hv in _pinhole_handles:
		var h: VoxelBatch.Handle = hv
		if h != null and h.alive:
			h.set_visible(true)
	_pinhole_handles.clear()


func _apply_voxel_tint(vx: VoxelBatch.Handle, tint: Color) -> void:
	if vx != null and vx.alive:
		vx.set_color(vx.base_color * tint)


# Restore a voxel's original (cached, shared) material. Cheap when the
# voxel was never tinted (no-op).
func _clear_voxel_tint(vx: VoxelBatch.Handle) -> void:
	if vx != null and vx.alive:
		vx.set_color(vx.base_color)


var _footprint_enforce_timer: float = 0.0


var _footprint_world_cache: Node = null


func _footprint_world() -> Node:
	# Called every tick (root clamp) — cache the ancestor instead of walking
	# parents with has_method(); re-resolve if the plant is ever reparented.
	if _footprint_world_cache != null and is_instance_valid(_footprint_world_cache) \
			and _footprint_world_cache.is_ancestor_of(self):
		return _footprint_world_cache
	var n: Node = self
	while n != null:
		if n.has_method("clamp_xz_in_tank"):
			_footprint_world_cache = n
			return n
		n = n.get_parent()
	_footprint_world_cache = null
	return null


func _plant_lateral_reach() -> float:
	match leaf_form:
		"ribbon":
			return float(clampi(leaf_length, 4, 14)) * VOXEL_SIZE * 0.45
		"paddle":
			return float(clampi(leaf_length, 2, 6)) * VOXEL_SIZE * 0.55
		"lance":
			return VOXEL_SIZE * 1.4
		"needle":
			return float(clampi(leaf_length, 2, 6)) * VOXEL_SIZE * 0.35
		_:
			return VOXEL_SIZE * 0.9


func _clamp_growth_offset(local: Vector3, reach: float = -1.0) -> Vector3:
	if reach < 0.0:
		reach = _plant_lateral_reach()
	var w := _footprint_world()
	if w == null:
		return local
	var g: Vector3 = global_position
	var wx: float = g.x + local.x
	var wy: float = g.y + local.y
	var wz: float = g.z + local.z
	if w.has_method("fits_plant_at") and w.fits_plant_at(wx, wz, reach, 0.22, wy):
		return local
	var clamped: Vector2 = w.clamp_xz_in_tank(wx, wz, 0.22 + reach)
	var out := Vector3(clamped.x - g.x, local.y, clamped.y - g.z)
	for _i in 8:
		var test_y: float = g.y + out.y
		if w.fits_plant_at(g.x + out.x, g.z + out.z, reach, 0.22, test_y):
			return out
		out.x *= 0.68
		out.z *= 0.68
	return Vector3(0.0, local.y, 0.0)


func _clamp_root_to_footprint() -> void:
	var w := _footprint_world()
	if w == null or is_epiphyte:
		return
	var reach: float = _plant_lateral_reach()
	var g: Vector3 = global_position
	var floor_y: float = SimGate.column_surface_y(w, g.x, g.z, g.y)
	var xz: Vector2 = Vector2(g.x, g.z)
	if w.has_method("clamp_plant_site"):
		xz = w.clamp_plant_site(g.x, g.z, reach, 0.2, floor_y)
	elif w.has_method("clamp_xz_in_tank"):
		xz = w.clamp_xz_in_tank(g.x, g.z, 0.2 + reach, floor_y)
	# Always snap the crown to the sculpted substrate surface — saved Y from a
	# smaller tank or a flat rebuild must not leave stems buried or floating.
	# Runs every tick for every plant, and the crown is almost always already
	# there: assigning global_position unconditionally re-dirtied the plant's
	# whole voxel subtree (transform propagation) each tick for no change.
	var crown_pos := Vector3(xz.x, floor_y, xz.y)
	if crown_pos != g:
		global_position = crown_pos


func _clamp_node_xz_to_footprint(node: Node3D, margin: float = 0.22) -> void:
	var w := _footprint_world()
	if w == null:
		return
	# Reclamp in plant-local offsets so moving the crown doesn't scatter voxels.
	var plant_g: Vector3 = global_position
	var offset: Vector3 = node.global_position - plant_g
	var wx: float = plant_g.x + offset.x
	var wy: float = plant_g.y + offset.y
	var wz: float = plant_g.z + offset.z
	if wy > water_surface_y - 0.08 and w.has_method("clamp_emergent_in_tank"):
		node.global_position = w.clamp_emergent_in_tank(Vector3(wx, wy, wz), margin)
		return
	var xz: Vector2 = w.clamp_xz_in_tank(wx, wz, margin)
	node.global_position = Vector3(xz.x, wy, xz.y)


func _ensure_stem_batch() -> VoxelBatch:
	if _stem_batch == null:
		if _stem_mat == null:
			_stem_mat = ShaderMaterial.new()
			_stem_mat.shader = load("res://shaders/foliage_mm.gdshader") as Shader
			_stem_mat.set_shader_parameter("sway_phase_offset", _phase)
			_stem_mat.set_shader_parameter("caustic_leaf", 0.0)
			VoxelMat.register_foliage_mm(_stem_mat)
			_apply_sway_personality()
		_stem_batch = VoxelBatch.new(self, _stem_mat, 64)
		_stem_batch.set_bounds_margin(Vector3(0.35, 0.25, 0.35))
		_apply_visibility_range_to(_stem_batch.mmi)
	return _stem_batch


func _register_stem_voxel(mi: MeshInstance3D, margin: float = 0.22) -> void:
	# Keep builders as cheap templates, just like leaf baking. They are never
	# retained in the scene tree after their transform/color is extracted.
	add_child(mi)
	_clamp_node_xz_to_footprint(mi, margin)
	var size := Vector3(VOXEL_SIZE, VOXEL_SIZE, VOXEL_SIZE)
	var box := mi.mesh as BoxMesh
	if box != null:
		size = box.size
	var color: Color = Color.WHITE
	var shader_mat := mi.material_override as ShaderMaterial
	if shader_mat != null:
		color = VoxelMat.read_albedo(shader_mat, color)
	var final_xform := Transform3D(mi.transform.basis.scaled(size), mi.position)
	remove_child(mi)
	mi.free()
	var tiny_xform := Transform3D(
		final_xform.basis.scaled(Vector3.ONE * 0.02), final_xform.origin)
	var handle: VoxelBatch.Handle = _ensure_stem_batch().add(tiny_xform, color)
	# Logical transform is final from birth; the short tween only controls the
	# shared batch instance reveal and never allocates a voxel Node3D.
	handle.transform = final_xform
	handle.local_pos = final_xform.origin
	handle.growth_limit_code = _current_limit_code()
	# Keep each internode on the same travelling wave as its plant while its
	# local-height channel pins the first segment to the roots.
	handle.set_custom_data(Color(1.0, fposmod(_phase / TAU, 1.0), 0.0,
		_leaf_flex_weight(final_xform.origin.y)))
	voxels.append(handle)
	_stem_limit_history.append(handle.growth_limit_code)
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		if handle.alive:
			handle.set_transform(Transform3D(
				final_xform.basis.scaled(Vector3.ONE * k), final_xform.origin)),
		0.02, 1.0, 0.95).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if handle.alive:
			handle.set_transform(final_xform)
			if _stem_batch != null:
				_stem_batch.flush())
	_stem_batch.flush()


func _plant_visibility_range() -> float:
	var height_bonus: float = minf(
		float(max_height) * VOXEL_SIZE * 1.5, PLANT_LOD_HEIGHT_BONUS_MAX)
	return PLANT_LOD_BASE_RANGE + height_bonus


func canopy_shadow_sphere() -> Vector4:
	# One conservative crown summary replaces all leaf voxels in floor-shadow
	# selection. Radius is bounded so dense tanks never inflate shader work.
	var live_biomass: float = float(maxi(1, biomass()))
	var radius: float = clampf(sqrt(live_biomass) * VOXEL_SIZE * 0.34, 0.22, 1.25)
	var center_y: float = global_position.y + minf(
		float(current_height) * VOXEL_SIZE * 0.62, maxf(0.25, water_surface_y - global_position.y))
	return Vector4(global_position.x, center_y, global_position.z, radius)


# Transition-only reversible LOD. Per-group extrema define the coarse
# silhouette; form-aware keepers protect stems / rosettes / ribbons / carpets
# so far/low fidelity still reads distinct (Holistic #158).
func set_leaf_lod_reduced(reduced: bool) -> void:
	if _leaf_lod_reduced == reduced:
		return
	_leaf_lod_reduced = reduced
	if not reduced:
		for h in _leaf_lod_hidden:
			if h != null and h.alive:
				h.set_lod_visible(true)
		_leaf_lod_hidden.clear()
		if _foliage_batch != null:
			_foliage_batch.flush()
		return

	_leaf_lod_hidden.clear()
	var form: String = leaf_form
	var is_ribbon: bool = _uses_ribbon_blades()
	# Local name avoids shadowing `is_rosette()` (form heuristic for LOD only).
	var rosette_form: bool = form in ["paddle", "lobed", "fingered", "heart", "round"]
	var carpet_like: bool = is_carpet or form == "needle"
	for group_v in _leaf_groups:
		var group: Array = group_v
		# Tiny groups are already silhouette — keep whole.
		if group.size() < 4:
			continue
		var keep: Dictionary = {}
		# Axis extrema always stay (coarse bounding silhouette).
		for axis in 3:
			var min_h: VoxelBatch.Handle = null
			var max_h: VoxelBatch.Handle = null
			for value in group:
				var h: VoxelBatch.Handle = value
				if h == null or not h.alive:
					continue
				if min_h == null or h.local_pos[axis] < min_h.local_pos[axis]:
					min_h = h
				if max_h == null or h.local_pos[axis] > max_h.local_pos[axis]:
					max_h = h
			if min_h != null:
				keep[min_h] = true
			if max_h != null:
				keep[max_h] = true
		# Form keepers: tip + base for ribbons; radial samples for rosettes;
		# denser outline for carpets/moss-like needles.
		if is_ribbon and group.size() >= 2:
			var base_h: VoxelBatch.Handle = group[0]
			var tip_h: VoxelBatch.Handle = group[group.size() - 1]
			if base_h != null and base_h.alive:
				keep[base_h] = true
			if tip_h != null and tip_h.alive:
				keep[tip_h] = true
			# Mid-blade sample keeps strap readable at distance.
			var mid_h: VoxelBatch.Handle = group[int(float(group.size()) * 0.5)]
			if mid_h != null and mid_h.alive:
				keep[mid_h] = true
		elif rosette_form:
			# Keep every 3rd voxel so the radial crown stays a rosette, not a stick.
			for ri in range(0, group.size(), 3):
				var rh: VoxelBatch.Handle = group[ri]
				if rh != null and rh.alive:
					keep[rh] = true
		elif carpet_like:
			for ci in range(0, group.size(), 2):
				var ch: VoxelBatch.Handle = group[ci]
				if ch != null and ch.alive:
					keep[ch] = true
		for value in group:
			var h: VoxelBatch.Handle = value
			if h == null or not h.alive or keep.has(h):
				continue
			# Drop fewer interiors on distinctive forms.
			var drop_mask: int = 1
			if is_ribbon or rosette_form:
				drop_mask = 3  # hide ~1/4
			elif carpet_like:
				drop_mask = 7  # hide ~1/8
			if hash([asymmetry_seed, h.index]) & drop_mask != 0:
				continue
			h.set_lod_visible(false)
			_leaf_lod_hidden.append(h)
	if _foliage_batch != null:
		_foliage_batch.flush()


func _apply_visibility_range_to(geometry: GeometryInstance3D) -> void:
	if geometry == null:
		return
	geometry.visibility_range_begin = 0.0
	geometry.visibility_range_end = _plant_visibility_range()
	geometry.visibility_range_end_margin = PLANT_LOD_FADE_MARGIN
	geometry.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _apply_rooted_visibility_ranges() -> void:
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			if child is GeometryInstance3D:
				_apply_visibility_range_to(child as GeometryInstance3D)
			if child.get_child_count() > 0:
				stack.append(child)


func _reclamp_voxels_to_footprint() -> void:
	if _footprint_world() == null:
		return
	var world := _footprint_world()
	for h in voxels:
		if h == null or not h.alive:
			continue
		var world_pos: Vector3 = global_transform * h.local_pos
		var xz: Vector2 = world.clamp_xz_in_tank(world_pos.x, world_pos.z, 0.2)
		var local_pos: Vector3 = to_local(Vector3(xz.x, world_pos.y, xz.y))
		var xform: Transform3D = h.transform
		xform.origin = local_pos
		h.set_transform(xform)
	if _stem_batch != null:
		_stem_batch.flush()
	for leaf in _leaf_nodes:
		if leaf != null and is_instance_valid(leaf):
			_clamp_node_xz_to_footprint(leaf, 0.28)
			for child in leaf.get_children():
				if child is Node3D:
					_clamp_node_xz_to_footprint(child, 0.2)
	# Bloom voxels are authored in flower-local coordinates. Clamp their parent
	# once so repeated enforcement cannot collapse or scatter the silhouette.
	# Never clamp the flower independently of its stem tip — that opens a
	# visible air gap. The tip handle was already reclamped above; ride it.
	if _flower_node != null and is_instance_valid(_flower_node):
		_stabilize_flower_against_lean()
	# Root voxels hang below the crown in local -Y; reclamp only the stem/leaf
	# canopy so glass poke-through is fixed without scattering buried roots.


# Called by SimDriver each tick.
func tick_sleep_aware(dt: float, substrate: SubstrateGrid) -> void:
	var env_signature: int = _sleep_environment_signature(substrate)
	if _static_sleeping:
		_static_sleep_accum_s += dt
		if env_signature != _static_sleep_env_signature:
			wake_plant("environment")
		if not _static_sleep_dirty \
				and _static_sleep_accum_s < STATIC_SLEEP_CHEMISTRY_S:
			return
		var elapsed: float = _static_sleep_accum_s
		_static_sleep_accum_s = 0.0
		_static_sleep_dirty = false
		_static_sleep_env_signature = env_signature
		tick(elapsed, substrate)
		if not _static_sleep_eligible():
			_static_sleeping = false
			_static_sleep_stable_s = 0.0
		return

	tick(dt, substrate)
	if _static_sleep_eligible():
		_static_sleep_stable_s += dt
		if _static_sleep_stable_s >= STATIC_SLEEP_AFTER_S:
			_static_sleeping = true
			_static_sleep_dirty = false
			_static_sleep_accum_s = 0.0
			_static_sleep_env_signature = env_signature
	else:
		_static_sleep_stable_s = 0.0


func wake_plant(_reason: String = "") -> void:
	_static_sleep_dirty = true


func _static_sleep_eligible() -> bool:
	return current_height >= max_height and not is_dying and not _melt_active \
		and life_phase == LifePhase.VEGETATIVE and flower_stage == FlowerStage.NONE \
		and _pending_trim_nodes.is_empty() and _pending_axillary.is_empty() \
		and _brush_bend.length_squared() < 1e-6 \
		and _gust_tilt.length_squared() < 1e-6 and health >= 0.65 \
		and (_foliage_batch == null or not _foliage_batch.has_deferred_writes())


func _sleep_environment_signature(substrate: SubstrateGrid) -> int:
	var nutrient_bucket: int = 0
	if substrate != null and not is_epiphyte:
		nutrient_bucket = int(round(substrate.get_at(global_position) * 20.0))
	var sim: Node = _find_sim()
	var daylight_bucket: int = int(round(SimGate.daylight(sim, 0.5) * 8.0))
	var irradiance_bucket: int = int(round(_photosynthetic_exposure(sim, 0.5) * 8.0))
	var flow_bucket: int = int(round(_get_flow_bias() * 10.0))
	return hash([nutrient_bucket, daylight_bucket, irradiance_bucket, flow_bucket])


func tick(dt: float, substrate: SubstrateGrid) -> void:
	_process_leaf_bake_queue()
	if _foliage_batch != null:
		_foliage_batch.consider_compaction(dt)
	if _stem_batch != null:
		_stem_batch.consider_compaction(dt)
	# Refresh world-space anchor every tick. _ready() captures _world_pos
	# from global_position, but several spawn paths (base Plant, BranchPlant,
	# Coral, and the save-load _spawn_plant_from_dict path) assign
	# global_position AFTER add_child() has already fired _ready(). The
	# result was _world_pos stuck at (0,0,0) for most plants, so every
	# substrate.get_at() and consume_at() call hit cell (0,0) instead of
	# the plant's actual cell — collapsing the spatial nutrient model.
	# Spiral plants worked because their init() override re-captured.
	# Doing it here on every tick is one Vector3 read; trivial cost, and
	# robust against future spawn paths.
	_world_pos = global_position
	_clamp_root_to_footprint()
	plant_age_s += dt
	# Emersed → submersed transition. Skipped entirely once the timer
	# has run out (which is the case for any plant older than ~1 minute).
	if _emersed_remaining > 0.0:
		_emersed_remaining = maxf(0.0, _emersed_remaining - dt)

	_pollination_cooldown_s = maxf(0.0, _pollination_cooldown_s - dt)
	if life_phase == LifePhase.DORMANT_BULB:
		_tick_dormant_bulb(dt, substrate)
		return
	_footprint_enforce_timer -= dt
	if _footprint_enforce_timer <= 0.0:
		_footprint_enforce_timer = 1.0 if _footprint_world() != null else 2.5
		_reclamp_voxels_to_footprint()
	_t += dt
	_tropism_refresh_t -= dt
	if _tropism_refresh_t <= 0.0:
		_tropism_refresh_t = TROPISM_REFRESH_S
		_refresh_tropism()
		_tick_skeleton_motion(TROPISM_REFRESH_S)

	# ---- Flow-based sway ----
	# Dynamic time-based sway lives on the GPU (foliage_mm). CPU only applies a
	# soft root lean so the plant isn't a rigid stick — leaf motion stays on GPU.
	var flow_bias: float = _get_flow_bias()
	# Brush bend: a fish that swam through the foliage left a transient push
	# that springs back over ~1s, so the scenery visibly reacts to its
	# inhabitants instead of ignoring them.
	# Self-heal if an earlier large-dt step ever poisoned the bend or transform.
	if not _brush_bend.is_finite() or not _brush_bend_vel.is_finite():
		_brush_bend = Vector2.ZERO
		_brush_bend_vel = Vector2.ZERO
	if not rotation.is_finite():
		rotation = Vector3.ZERO
	if _brush_bend.length_squared() > 1e-6 or _brush_bend_vel.length_squared() > 1e-6:
		# #241: underdamped so a brush rings 2–3 visible oscillations.
		# Sub-step and clamp so coarse plant ticks (0.2–0.8s, or higher under
		# time_scale) can never drive explicit Euler unstable into NaN.
		var spring_k: float = 11.0
		var damp: float = 2.6
		var rem: float = minf(maxf(dt, 0.0), 1.0)
		while rem > 1e-5:
			var step_dt: float = minf(rem, 0.04)
			rem -= step_dt
			_brush_bend_vel += (-_brush_bend * spring_k - _brush_bend_vel * damp) * step_dt
			_brush_bend_vel = _brush_bend_vel.limit_length(2.2)
			_brush_bend = (_brush_bend + _brush_bend_vel * step_dt).limit_length(0.55)
		if _brush_bend.length() < 0.004 and _brush_bend_vel.length() < 0.02:
			_brush_bend = Vector2.ZERO
			_brush_bend_vel = Vector2.ZERO
	if _trim_recoil_t > 0.0:
		_trim_recoil_t = maxf(0.0, _trim_recoil_t - dt)
		_brush_bend_vel += Vector2(
			sin(_trim_recoil_t * 9.0) * 0.12 * _trim_recoil_t,
			cos(_trim_recoil_t * 7.5) * 0.08 * _trim_recoil_t) * dt
	if _trim_regrowth_boost > 1.01:
		_trim_regrowth_boost = maxf(1.0, _trim_regrowth_boost - dt * 0.07)
	if _gust_tilt.length_squared() > 1e-6:
		_gust_tilt = _gust_tilt.lerp(Vector2.ZERO, clampf(dt * 1.8, 0.0, 1.0))
	# Circumnutation (#5): a very slow elliptical nod of the growing tip,
	# strongest while the plant is still putting on height, negligible once it
	# caps. Subtle (~0.6°) so it reads as "alive and reaching," not wobbling.
	_circumnutation_phase += dt * 0.18
	var nutation: float = 0.012 if current_height < max_height else 0.004
	if has_flower and flower_stage >= FlowerStage.OPENING:
		nutation *= 0.2
	# Epiphytes barely lean at the root; carpets even less.
	var lean_scale: float = lerpf(0.55, 0.28, _co2_upright)
	if is_epiphyte:
		lean_scale = 0.22
	elif is_carpet:
		if _carpet_creep_species():
			lean_scale = lerpf(0.44, 0.16, _carpet_habit())
		else:
			lean_scale = 0.28
	elif leaf_form in ["paddle", "spade", "lobed", "oval"]:
		lean_scale = 0.38
	# Stem-skeleton plants take most of a fish brush as a chain bend (base
	# planted, tip yielding) instead of a rigid tilt of the whole plant.
	var brush_rigid: float = 0.3 if _chain_motion else 0.7
	rotation.z = (flow_bias * 0.025 + _brush_bend.x * brush_rigid + _gust_tilt.x * 0.65
			+ sin(_circumnutation_phase) * nutation) * lean_scale
	rotation.x = (_brush_bend.y * brush_rigid + _gust_tilt.y * 0.65
			+ cos(_circumnutation_phase) * nutation * 0.7) * lean_scale + _canopy_bob_amp
	_push_chain_bend()
	_stabilize_flower_against_lean(dt)
	_height_ghost_timer += dt
	if _height_ghost_timer > 180.0:
		_height_ghost_timer = 0.0
		_height_ghost_y = global_position.y + _get_stem_top()
		_update_height_ghost_marker()
	_tick_plant_mood(dt)

	# ---- Health tracking ----
	# Epiphytes don't tap the substrate grid — they cling to a host and
	# pull micros from the water column. We give them a modest, constant
	# nutrient_mult so they grow steadily but slowly, and skip the
	# substrate.consume_at() call further down so they don't drain the
	# soil under wherever they happen to be hovering.
	var nutrient_mult: float
	var growth_nutrient: float
	if is_epiphyte:
		nutrient_mult = EPIPHYTE_NUTRIENT_MULT
		growth_nutrient = EPIPHYTE_NUTRIENT_MULT
	else:
		var available: float = substrate.get_at(_world_pos)
		growth_nutrient = clampf(
			(available - substrate.NUTRIENT_BASELINE) / 0.4, 0.0, 1.0)
		nutrient_mult = growth_nutrient

	# Shade competition. Refresh every ~4-6 sim seconds (cheap to scan
	# sibling plants, but no need to do it per tick — taller neighbors
	# don't appear suddenly). Shade hits health/vitals only; growth rate
	# takes shade once via soft-min f_light (_shade_light_stack) — PA-A07
	# Cause B, no pre-softmin light/shade double-tax on growth_nutrient.
	_shade_check_t -= dt
	if _shade_check_t <= 0.0:
		_shade_check_t = randf_range(4.0, 6.0)
		_recompute_shade()

	var sim_v: Node = _find_sim()
	var light_pen: float = 1.0
	if sim_v != null:
		var w: Node = _world_node(sim_v)
		if w != null and w.has_method("light_penetration_at"):
			light_pen = float(w.light_penetration_at(_world_pos))
		# Submerged melt from floater shade (#22). Clamp canopy shade for
		# vitals; soft-min already folds melt into f_light — do not also
		# multiply nutrient_mult / growth_nutrient (IMPROVEMENT #19).
		if light_pen < 0.35:
			_floater_shade_melt_t += dt
		else:
			_floater_shade_melt_t = maxf(0.0, _floater_shade_melt_t - dt * 0.5)
		if _floater_shade_melt_t > 8.0:
			_shade_mult = minf(_shade_mult, 0.72)
	# Health/vitals shade after melt clamp; growth_nutrient stays shade-free.
	nutrient_mult *= _shade_mult
	if sim_v != null:
		var w_vit: Node = _world_node(sim_v)
		if is_epiphyte and w_vit != null and w_vit.get("biofilm_progress") != null:
			var bio: float = clampf(float(w_vit.biofilm_progress), 0.0, 0.7)
			nutrient_mult *= lerpf(0.72, 1.12, bio / 0.65)
		nutrient_mult *= _vitals_growth_mult(sim_v)
		if not is_epiphyte and sim_v.get("water_chemistry") != null:
			var wc: Variant = sim_v.water_chemistry
			var water_iron: float = float(wc.iron_level()) \
				if wc.has_method("iron_level") else SubstrateGrid.IRON_LEGACY_DEFAULT
			var water_co2: float = float(wc.dissolved_co2_level()) \
				if wc.has_method("dissolved_co2_level") else SubstrateGrid.CO2_LEGACY_DEFAULT
			substrate.exchange_water_availability_at(
				_world_pos, water_iron, water_co2, dt)
			_root_iron_available = substrate.get_iron_availability_at(_world_pos)
			_root_co2_available = substrate.get_co2_availability_at(_world_pos)

	# Substrate boost cached at init time — substrate type doesn't change
	# without a scene reload, so re-reading TankConfig every tick × 100
	# plants × 10 Hz was 1000 autoload lookups/sec for a constant.
	# CO₂ / light / temp live only in soft-min (PA-A07 / IMPROVEMENT #20).
	if not is_epiphyte and _substrate_boost != 1.0:
		nutrient_mult *= _substrate_boost
		growth_nutrient *= _substrate_boost
	# Water-column uptake (#18): in lean substrates (sand / inert gravel) plants
	# fall back on dissolved nitrate, so fish load or column dosing can keep
	# them alive instead of a slow decline to nothing.
	if not is_epiphyte and _substrate_boost <= 0.85 and sim_v != null \
			and sim_v.water_chemistry != null:
		var no3_wc: float = float(sim_v.water_chemistry.nitrate)
		nutrient_mult += clampf(no3_wc / 1.5, 0.0, 1.0) * 0.45
		growth_nutrient += clampf(no3_wc / 1.5, 0.0, 1.0) * 0.45
	if not is_epiphyte:
		nutrient_mult = clampf(nutrient_mult, 0.0, 1.5)
		growth_nutrient = clampf(growth_nutrient, 0.0, 1.5)

	# Allelopathy + root oxygenation (#37, #38)
	if not is_epiphyte:
		var allelo: float = substrate.get_allelopathy_pressure_at(
			_world_pos, allelopathy_family, allelopathy_resistance)
		if allelo > 0.05:
			var allelo_pen: float = 1.0 - clampf(allelo * 0.45, 0.0, 0.35)
			nutrient_mult *= allelo_pen
			growth_nutrient *= allelo_pen
		var root_o2: float = substrate.get_root_oxygen_at(_world_pos)
		if root_o2 > 0.1:
			var o2_boost: float = 1.0 + root_o2 * 0.12
			nutrient_mult *= o2_boost
			growth_nutrient *= o2_boost
		if allelopathy_strength > 0.05:
			substrate.add_family_allelochemical_at(
				_world_pos, allelopathy_family, allelopathy_strength * dt * 0.04)
		if _root_count > 2:
			substrate.add_root_oxygen_at(_world_pos, float(_root_count) * dt * 0.002)
			substrate.release_anaerobic_at(_world_pos, float(_root_count) * dt * 0.001)

	# Photosynthetic starch + light average (#3, #2). Soft-min owns light /
	# CO₂ / temp / starch for rate — no pre-softmin tax here (PA-A07).
	var dl_s: float = _photosynthetic_exposure(sim_v, 0.5)
	_tick_light_resources(dt, light_pen, dl_s)

	# Induced defense (#29)
	if _grazing_pressure > 0.35:
		nutrient_mult *= 1.0 - clampf((_grazing_pressure - 0.35) * 0.4, 0.0, 0.25)
		palatability = clampf(palatability - dt * 0.002, 0.05, 1.0)

	_grazing_pressure = maxf(0.0, _grazing_pressure - dt * 0.015)

	_tick_flow_stress(dt, absf(flow_bias))

	_tick_leaf_ecology(dt, substrate, sim_v)
	_tick_age_senescence(dt)
	_tick_resource_transport(dt)

	# Health trends toward nutrient satisfaction, with slow decay when starved.
	var target_health: float = 0.35 + 0.65 * nutrient_mult
	if sim_v != null and sim_v.get("tank_vitals") != null:
		var vitals: Dictionary = sim_v.tank_vitals
		if int(vitals.get("cycle_phase", 0)) == WaterChemistry.CyclePhase.AMMONIA_SPIKE:
			target_health = minf(1.0, target_health + 0.08 * nutrient_mult)
	health = lerpf(health, target_health, dt * (0.05 if target_health > health else 0.025))
	_health_smooth = lerpf(_health_smooth, health, dt * 0.05)

	# Environmental adaptation: well-fed plants slowly tune growth to local
	# nutrients (phenotypic plasticity, distinct from seedling genetic mutation).
	if health > 0.85 and nutrient_mult > 0.45 and randf() < 0.0002:
		growth_rate = clampf(
			growth_rate + (nutrient_mult - 0.5) * randf_range(-0.012, 0.018),
			0.06, 0.42)

	# ---- Deficiency symptoms ----
	if _health_smooth < 0.4 and not _has_pinholes and voxels.size() > 4:
		_apply_pinholes()
	if _health_smooth < 0.2 and not is_dying:
		_begin_dying()

	# Local iron/CO₂ availability drives the existing new-growth cues.
	_deficiency_check_t -= dt
	if _deficiency_check_t <= 0.0:
		_deficiency_check_t = randf_range(2.5, 4.0)
		_apply_deficiency_tints(nutrient_mult)
		_maybe_root_tab_halo(substrate)

	# Per-leaf wilt + recovery on the tip voxel. Reads _health_smooth
	# (low-pass-filtered health) so the visible droop tracks several
	# seconds behind the underlying state — wilting is gradual, recovery
	# more so. Only the tip handle of each leaf is tinted; the rest of
	# the leaf stays its base color so a plant that's recovering reads as
	# "healthy stem, struggling new growth" rather than uniformly dull.
	_apply_leaf_wilt()

	# ---- Starvation → leaf shedding ----
	# Throttled (25s → 60s) AND gated on global waste pressure. With many
	# stressed plants and no cleanup crew, each shed dropped a waste
	# particle, producing 5+ particles/sec across the tank — read as a
	# constant rain of falling stuff. Now most plants skip the shed when
	# the tank is already drowning in detritus.
	if _health_smooth < 0.45:
		_starvation_timer += dt
		if _starvation_timer > 60.0 and not _leaf_groups.is_empty():
			_starvation_timer = 0.0
			# Skip shed when global waste pile is over half cap. The leaf
			# stays attached (still wilted via _apply_leaf_wilt) but no new
			# waste particle joins the falling-rain effect.
			var sim_w: Node = _find_sim()
			var skip_shed: bool = false
			if sim_w != null:
				var w_arr: Variant = sim_w.get("waste")
				if w_arr is Array and (w_arr as Array).size() > 120:
					skip_shed = true
			if not skip_shed:
				_shed_oldest_leaf()

	# ---- Crypt melt: visible shed then rhizome regrow (VISUAL_TRUTH #291) ----
	if _melt_active:
		if not _melt_shed_complete:
			if _melt_pose_cache.is_empty() \
					and (_leaf_groups.size() > 0 or voxels.size() > 0):
				_cache_melt_pose_snapshots()
			_melt_shed_t += dt
			_apply_melt_visual(clampf(_melt_shed_t / MELT_SHED_S, 0.0, 1.0))
			if _melt_shed_t >= MELT_SHED_S:
				_melt_shed_complete = true
				_finish_crypt_melt_shed()
			return
		# New-plant melt mini-cycle (#57): melting tissue sheds detritus and a
		# little ammonia — the authentic "new plant melt" nutrient pulse that
		# nudges a fresh tank's cycle.
		if not _melt_cycled:
			_melt_cycled = true
			var sim_m: Node = _find_sim()
			if sim_m != null:
				if sim_m.water_chemistry != null:
					sim_m.water_chemistry.ammonia = clampf(
						float(sim_m.water_chemistry.ammonia) + 0.04, 0.0, 2.0)
				_spawn_decay_waste(_world_pos)
		_melt_regrow_timer += dt
		if _melt_regrow_timer > MELT_REGROW_S:
			_melt_active = false
			_melt_regrow_timer = 0.0
			_melt_shed_t = 0.0
			_melt_shed_complete = false
			_melt_pose_cache.clear()
			_melt_visual_applied = -1.0
			_melt_cycled = false
			is_dying = false
			health = 0.5
			_health_smooth = 0.5
			rotation.x = lerpf(rotation.x, 0.0, 0.45)
			_arm_crypt_heart_recovery()
			var sim_rec: Node = _find_sim()
			if sim_rec != null and sim_rec.has_method("emit_eco_event"):
				var rlabel: String = common_name if common_name != "" else plant_name
				if rlabel != "":
					sim_rec.emit_eco_event("flora",
						"%s recovering from melt — new leaves emerging." % rlabel, 1)
		return  # Don't grow during melt recovery.

	# ---- Decay ----
	if is_dying:
		_decay_timer += dt
		if _decay_timer > 2.0:
			_decay_timer = 0.0
			_decay_one_voxel()
		if voxels.is_empty():
			_on_death()
			queue_free()
		return

	# ---- Growth ----
	if emergent_growth and life_phase == LifePhase.VEGETATIVE and _at_surface_cap():
		_enter_canopy()

	if (life_phase == LifePhase.CANOPY and not surface_pooling) \
			or current_height >= max_height:
		_tick_trailing(dt, growth_nutrient, substrate)
		_tick_canopy(dt, nutrient_mult, substrate)
		return

	var growth_diag: Dictionary = _compute_growth_rate(growth_nutrient, light_pen, sim_v)
	var effective_rate: float = float(growth_diag.get("effective_rate", growth_rate * 0.5))
	effective_rate *= _trim_regrowth_boost
	if _growth_load_hold_s > 0.0:
		_growth_load_hold_s = maxf(0.0, _growth_load_hold_s - dt)
	else:
		growth_progress += effective_rate * dt
	if growth_progress >= 1.0:
		growth_progress = 0.0
		if _starch < 0.06:
			return
		if _try_consume_growth_budget() and _grow_one():
			_starch = maxf(0.0, _starch - 0.05)
			_spawn_growth_sparkle()
			if not is_epiphyte:
				if vascular_transport_rate > 0.0:
					var taken: float = substrate.consume_root_uptake(
						get_instance_id(), _world_pos, nutrient_demand)
					_root_reserve = minf(RESOURCE_RESERVOIR_CAP, _root_reserve + taken)
					_shoot_reserve = maxf(0.0, _shoot_reserve - nutrient_demand)
				else:
					substrate.consume_root_uptake(
						get_instance_id(), _world_pos, nutrient_demand)
				substrate.consume_iron_at(
					_world_pos, nutrient_demand * (0.025 + red_potential * 0.025))
				substrate.consume_co2_at(
					_world_pos, nutrient_demand * (0.04 + co2_demand * 0.04))
			_notify_growth_audio()
			if emergent_growth and _at_surface_cap():
				_enter_canopy()
			# A pooling blade keeps growing after it reaches the waterline,
			# so the bend has to be re-applied to each new voxel. The
			# layover only ran once, on entering the canopy - without this
			# the surplus blade grows straight up out of the water instead
			# of lying along it.
			elif surface_pooling and life_phase == LifePhase.CANOPY:
				_apply_canopy_layover()

	# ---- Pearling ----
	_tick_pearling(dt)

	# Submerged plants can still flower at genetic max height — rare event.
	if uses_flowering and not emergent_growth and not has_flower \
			and current_height >= max_height - 1 and randf() < 0.00008:
		_begin_flowering()

	# Seeding (submerged mature plants).
	_tick_seeding(dt)

	# Vegetative spread via runners (ribbon-form plants only).
	_tick_runner(dt)
	# PA-D03 / #647 — Anubias (and epi rhizome guild) lateral eyes → daughters.
	_tick_rhizome_division(dt)
	tick_fern_plantlet_drift(dt, _sample_plant_flow_velocity())

	# Crypt melt trigger throttled to every 5 sec. Water chemistry doesn't
	# crash in a single tick, so checking it every 0.1s was wasteful. The
	# trigger probability is scaled by the throttle period so the overall
	# rate of melts matches the un-throttled version.
	if melt_susceptibility >= 0.4 and not _melt_active:
		_melt_check_t -= dt
		if _melt_check_t <= 0.0:
			_melt_check_t = MELT_CHECK_PERIOD
			var now_unix: int = int(Time.get_unix_time_from_system())
			if now_unix - _last_melt_unix >= MELT_REARM_S:
				var sim_d: Node = _find_sim()
				if sim_d != null and sim_d.get("water_chemistry") != null:
					var nh3: float = float(sim_d.water_chemistry.ammonia)
					var no2: float = float(sim_d.water_chemistry.nitrite)
					if nh3 + no2 > MELT_TRIGGER_AMMONIA \
							and randf() < melt_susceptibility * MELT_CHECK_PERIOD * 0.5:
						_last_melt_unix = now_unix
						trigger_crypt_melt()
						if sim_d.has_method("emit_eco_event"):
							var label: String = common_name if common_name != "" \
								else (plant_name if plant_name != "" else "A crypt")
							sim_d.emit_eco_event("flora",
								"%s is melting — leaves dropping, will regrow from the rhizome."
								% label, 2)
							_record_melt_cluster(sim_d)


# Thigmomorphogenesis (#4). Apply the 0.5% reduction per stressed second,
# carrying fractional voxels so frequent ticks don't remove a whole node each.
func _tick_flow_stress(dt: float, magnitude: float) -> void:
	if magnitude <= 0.08:
		_flow_stress_timer = maxf(0.0, _flow_stress_timer - dt * 0.5)
		return
	_flow_stress_timer += dt
	var stressed_s: float = minf(dt, _flow_stress_timer - 8.0)
	var height_floor: int = maxi(4, current_height)
	if stressed_s <= 0.0 or max_height <= height_floor:
		return
	var target: float = maxf(float(height_floor),
		(float(max_height) - _flow_height_fraction) * pow(0.995, stressed_s))
	max_height = ceili(target)
	_flow_height_fraction = float(max_height) - target


func _tick_light_resources(dt: float, light_pen: float, exposure: float) -> void:
	var water_light: float = clampf(exposure * light_pen, 0.0, 1.5)
	var local_light: float = water_light * _shade_mult
	# Exact exponential keeps distance-bucketed coarse ticks from overshooting
	# the mean after dimming the lights or restoring a sleeping mature plant.
	# Growth already applies _shade_mult in its light limitation stack, so the
	# stored acclimation average excludes that second canopy multiplier.
	_light_avg = lerpf(_light_avg, water_light, 1.0 - exp(-maxf(0.0, dt) * 0.08))
	var usable: float = clampf(local_light, 0.0, 1.0)
	var carbon_gain: float = usable * 0.06
	var dark_draw: float = (1.0 - usable) * 0.02
	_starch = clampf(_starch + maxf(0.0, dt) * (carbon_gain - dark_draw), 0.0, 1.0)


func _tick_resource_transport(dt: float) -> void:
	if vascular_transport_rate <= 0.0:
		return
	var capacity: float = vascular_transport_rate * dt * (0.5 + 0.5 * health)
	var moved: float = minf(_root_reserve, minf(capacity, RESOURCE_RESERVOIR_CAP - _shoot_reserve))
	_root_reserve -= moved
	_shoot_reserve += moved


func _tick_canopy(dt: float, _nutrient_mult: float, substrate: SubstrateGrid) -> void:
	_tick_flowering(dt)
	_tick_seeding(dt)
	_tick_pearling(dt)
	_tick_runner(dt)
	_tick_rhizome_division(dt)
	tick_fern_plantlet_drift(dt, _sample_plant_flow_velocity())
	if life_phase == LifePhase.CANOPY and not has_flower and uses_flowering \
			and not monocarpic and not is_dying:
		_canopy_timer += dt
		# Reflower as a seasonal event (~2+ min), not a permanent tip hat.
		if _canopy_timer >= 140.0:
			_canopy_timer = 0.0
			_begin_flowering()
	if not is_epiphyte:
		substrate.consume_root_uptake(
			get_instance_id(), _world_pos, nutrient_demand * 0.08 * dt)


# Ribbon-form plants extend a horizontal stolon along the substrate that
# matures into a daughter plant at its tip. The chain grows one voxel
# every RUNNER_SEGMENT_TIME seconds so the player can watch the runner
# stretch. Skips if not mature enough, the cooldown is still active, or
# this individual is already running one.
func _tick_runner(dt: float) -> void:
	# Ribbon plants (Vallisneria/Sag) and carpet species (MC/HC/hairgrass)
	# both spread by runner — carpets fire faster + at lower minimum height
	# so a Monte Carlo tile actually fills its zone in reasonable time.
	# Plantlet plants (Echinodorus swords) also use this path, gated on
	# has_plantlets. Ferns do NOT — PA-D04 / A10 I10.2 / A41 I41.2: real
	# Microsorum daughters come from frond tips, not substrate stolons.
	if PlantGenome.is_fern_guild(_species_sid()):
		return
	var eligible: bool = false
	# Ribbon surface stolons are Vallisneria/Sag — not crypt ribbon crowns (A37.2).
	if leaf_form == "ribbon" and current_height >= 8 and not _is_rosette:
		eligible = true
	if is_carpet and current_height >= 1:
		eligible = true
	if has_plantlets and current_height >= 4:
		eligible = true
	# Crypts / swords spread by short rhizome runners into clonal daughters.
	if _rosette_runner_form() and current_height >= 6:
		if not _rosette_runner_armed:
			_rosette_runner_armed = true
			_runner_cooldown = maxf(_runner_cooldown, randf_range(150.0, 320.0))
		eligible = true
	if not eligible:
		return
	if _runner_active:
		_advance_runner(dt)
		return
	_runner_cooldown = maxf(0.0, _runner_cooldown - dt)
	if _runner_cooldown > 0.0:
		return
	if is_dying:
		return
	if health < 0.55:
		return
	if is_epiphyte or has_plantlets:
		var spread_f: float = _biofilm_spread_factor()
		if spread_f < 0.12:
			return
		if randf() > spread_f:
			return
	_begin_runner()


func _begin_runner() -> void:
	var best_dir: Vector3 = _pick_runner_direction()
	var dist: float = randf_range(RUNNER_DISTANCE_MIN, RUNNER_DISTANCE_MAX)
	if _rosette_runner_form():
		# Crypt clumps stay tight; other rosettes (ozelot) a touch longer.
		dist *= 0.55 if _species_sid().begins_with("crypt") else 0.72
	# PA-B08 / A11 / A07 — Val/Sag/hairgrass stolons start under the gravel.
	# PA-B03 / A03.3 — crypt runners are subterranean too.
	var bury_y: float = _stolon_bury_depth()
	_runner_origin = Vector3(0.0, bury_y, 0.0)
	_runner_target = best_dir * dist + Vector3(0.0, bury_y, 0.0)
	_runner_active = true
	_runner_progress = 0.0
	_runner_handles.clear()
	_prepare_runner_descriptors(true)


func _stolon_is_buried() -> bool:
	if stolon_habit == "buried":
		return true
	if stolon_habit == "surface" or stolon_habit == "peer_link" or stolon_habit == "none":
		return false
	# Unset habit: Val / Sag / hairgrass / crypts default underground.
	var sid: String = _species_sid()
	return sid.begins_with("crypt") or sid.contains("vallisneria") \
		or _is_dwarf_sag() or sid.contains("hairgrass") or sid.contains("eleocharis")


func _stolon_bury_depth() -> float:
	if not _stolon_is_buried():
		return 0.0
	# Packet A11: y = -VOXEL_SIZE * (0.4..1.2) under the crown plane.
	var u: float = float(absi(asymmetry_seed) % 100) / 100.0
	return -VOXEL_SIZE * lerpf(0.4, 1.2, u)


func _pick_runner_direction() -> Vector3:
	var sim_d: Node = _find_sim()
	var substrate: SubstrateGrid = null
	if sim_d != null and sim_d.get("substrate") != null:
		substrate = sim_d.substrate
	var best: Vector3 = Vector3(cos(randf() * TAU), 0.0, sin(randf() * TAU))
	var best_n: float = -1.0
	for _i in 8:
		var theta: float = randf() * TAU
		var dir := Vector3(cos(theta), 0.0, sin(theta))
		var probe: Vector3 = _world_pos + dir * 1.6
		var n_val: float = 0.35
		if substrate != null:
			n_val = substrate.get_at(probe)
		if n_val > best_n:
			best_n = n_val
			best = dir.normalized()
	return best


func _advance_runner(dt: float) -> void:
	# PA-B06 — reveal arched LeafShapes descriptors into `_runner_batch`.
	if _runner_segment_descs.is_empty():
		_prepare_runner_descriptors(true)
	_runner_progress += dt / RUNNER_SEGMENT_TIME
	var seg_total: int = maxi(1, _runner_segment_descs.size())
	var paced: float = clampf(
		_runner_progress / float(RUNNER_VOXEL_COUNT), 0.0, 1.0)
	var should_have: int = mini(int(ceil(paced * float(seg_total))), seg_total)
	var buried: bool = _stolon_is_buried()
	var touch_yaw: float = atan2(_runner_target.x, _runner_target.z)
	while _runner_handles.size() < should_have:
		var desc: Dictionary = _runner_segment_descs[_runner_handles.size()]
		_runner_handles.append(_bake_runner_desc(desc))
		# PA-B07 — adventitious roots at each carpet-creep stolon node.
		if _carpet_creep_species() and not buried:
			var pos: Vector3 = (desc["xform"] as Transform3D).origin
			_add_carpet_stolon_node_root_nub(pos, touch_yaw)
	if _runner_batch != null:
		_runner_batch.flush()
	if should_have >= seg_total:
		_finalize_runner()


func _finalize_runner() -> void:
	# Tip leaves + daughter plant. Stolon segments stay on `_runner_batch`.
	for tip in _runner_tip_descs:
		_runner_handles.append(_bake_runner_desc(tip))
	_runner_tip_descs.clear()
	if _runner_batch != null:
		_runner_batch.flush()
	var sim_driver: Node = _find_sim()
	if sim_driver != null:
		var w: Node = _world_node(sim_driver)
		if w != null and w.has_method("spawn_seedling"):
			var world_pos: Vector3 = global_position + _runner_target
			var mutated_ramp: Array = ramp_override.duplicate() if ramp_override.size() == 6 else PLANT_RAMP.duplicate()
			# PA-D07 / NATURALISM #362 — parent genome + clonal σ at spawn.
			var cfg: Dictionary = get_clonal_daughter_config()
			var daughter: Variant = w.spawn_seedling(
				world_pos, mutated_ramp, generation + 1, cfg)
			if is_instance_valid(daughter) and daughter is Node:
				var lineage_registry: PlantLineageRegistry = _resolve_lineage_registry()
				if lineage_registry != null:
					lineage_registry.register_clone_edge(
						get_instance_id(), (daughter as Node).get_instance_id())
	_runner_active = false
	_runner_progress = 0.0
	_runner_segment_descs.clear()
	# Carpet species fire more often than vallisneria — that's what makes
	# them carpet. Plantlets sit between the two.
	# Longer cooldowns keep runner spread from packing the tank into a wall of
	# foliage over play time — carpets still fill in, just more slowly.
	if is_carpet:
		_runner_cooldown = randf_range(60.0, 110.0)
	elif has_plantlets:
		_runner_cooldown = randf_range(90.0, 160.0)
	elif _rosette_runner_form():
		_runner_cooldown = randf_range(220.0, 380.0)
	else:
		_runner_cooldown = randf_range(RUNNER_COOLDOWN_MIN, RUNNER_COOLDOWN_MAX)


func _begin_flowering() -> void:
	wake_plant("reproduction")
	if not uses_flowering:
		return
	if flower_stage != FlowerStage.NONE:
		return
	var sim_gate: Node = _find_sim()
	var season_cfg: Node = AppServices.tank_config()
	var bloom_week: bool = false
	if season_cfg != null and bool(season_cfg.get("calendar_enabled")):
		var today: Dictionary = Time.get_datetime_dict_from_system()
		var season_now: Dictionary = WorldAtmosphere.seasonal_light_for(season_cfg)
		bloom_week = WorldAtmosphere.spring_bloom_week(String(season_now.get("name", "")), int(today.get("day", 1)))
	if sim_gate != null and sim_gate.get("tank_vitals") != null and not bloom_week:
		var vitals: Dictionary = sim_gate.tank_vitals
		if int(vitals.get("cycle_phase", 0)) < WaterChemistry.CyclePhase.CYCLING:
			return
	if _health_smooth < (0.45 if bloom_week else 0.6):
		return
	var first_flower: bool = not has_flower
	_pollen_ready = true
	flower_stage = FlowerStage.BUD
	_flower_timer = 0.0
	has_flower = true
	_pick_flower_palette()
	_flower_silhouette = _resolve_flower_silhouette()
	# Build bud.
	_create_flower_node()
	_build_flower_stage_geometry()
	_apply_sway_personality()
	if first_flower and sim_gate != null and sim_gate.has_method("note_first_flower"):
		sim_gate.note_first_flower(self)
	if first_flower and sim_gate != null and sim_gate.has_method("emit_eco_event"):
		var fl: String = common_name if common_name != "" else plant_name
		if fl != "":
			sim_gate.emit_eco_event("flora", "%s flowering — tank cycle paying off." % fl, 1)
	var amb: Node = get_node_or_null("/root/AmbientAudio")
	if amb != null and amb.has_method("play_aquarium_event"):
		amb.play_aquarium_event("story", 0.55)


func _resolve_flower_silhouette() -> String:
	if species_id.contains("cattail") or (emergent_growth and leaf_form == "ribbon"):
		return "spike"
	if leaf_form in ["paddle", "spade", "lobed", "oval", "downy"] \
			or species_id.contains("crypt"):
		return "crypt"
	# Lance / stem / column — small spathe rather than a big radial daisy.
	if leaf_form in ["lance", "pinnate", "fingered", "column"]:
		return "crypt"
	return "default"


func _build_flower_bud_voxels() -> Array:
	match _flower_silhouette:
		"spike":
			return LeafShapes.build_spike_bud(_flower_petal_color.darkened(0.35))
		"crypt":
			return LeafShapes.build_crypt_bud(_flower_petal_color.darkened(0.25))
		_:
			return LeafShapes.build_bud(_flower_petal_color.darkened(0.3))


func _flower_attachment_color() -> Color:
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	return ramp[3] as Color


func _create_flower_node() -> void:
	if _flower_node != null and is_instance_valid(_flower_node):
		return
	_flower_node = Node3D.new()
	_flower_node.name = "Flower"
	add_child(_flower_node)
	_stabilize_flower_against_lean()


func _append_flower_voxels(nodes: Array) -> void:
	if _flower_node == null or not is_instance_valid(_flower_node):
		return
	for v in nodes:
		_flower_node.add_child(v)
		if v is GeometryInstance3D:
			_apply_visibility_range_to(v as GeometryInstance3D)
		bloom_voxels.append(v)


func _build_flower_stage_geometry() -> void:
	if _flower_node == null or not is_instance_valid(_flower_node):
		return
	_append_flower_voxels(LeafShapes.build_flower_attachment(
		_flower_attachment_color(), _flower_silhouette))
	match flower_stage:
		FlowerStage.BUD:
			_append_flower_voxels(_build_flower_bud_voxels())
		FlowerStage.OPENING, FlowerStage.MATURE:
			_build_flower_meshes_once()
			_update_flower_opening(
				_flower_open_frac if flower_stage == FlowerStage.OPENING else 1.0)
		FlowerStage.SEED_POD, FlowerStage.RELEASING:
			var ripe: float = 0.4 if flower_stage == FlowerStage.SEED_POD else 0.9
			_append_flower_voxels(LeafShapes.build_seed_pod(_flower_center_color, ripe))


func _update_flower_opening(open_frac: float) -> void:
	open_frac = clampf(open_frac, 0.0, 1.0)
	if _flower_silhouette == "default":
		LeafShapes.update_flower(bloom_voxels.slice(2), 5, open_frac)
		return
	# Spike/spathe forms open by a tiny local expansion. Never scale the anchor
	# or pedicel: that would reintroduce a visible tip gap.
	var open_scale := Vector3.ONE.lerp(Vector3(1.08, 1.12, 1.08), open_frac)
	for i in range(2, bloom_voxels.size()):
		var voxel: Node3D = bloom_voxels[i]
		if voxel != null and is_instance_valid(voxel):
			voxel.scale = open_scale


func _restore_flower_geometry() -> void:
	if flower_stage == FlowerStage.NONE:
		has_flower = false
		return
	has_flower = true
	_flower_silhouette = _resolve_flower_silhouette()
	_clear_bloom()
	_create_flower_node()
	_build_flower_stage_geometry()
	_apply_sway_personality()


# Pick a petal + center color pair, biased by the current tank's light /
# warmth / saltwater / substrate so blooms feel like an event tied to the
# environment instead of a random sticker. ~14 palettes — players still
# see fresh tints after many seasons. A small "rare bloom" branch (~6 %
# chance) produces saturated jewel tones that have no environment bias.
func _pick_flower_palette() -> void:
	# Sample environment. Falls back to neutral defaults if no sim found.
	var sim_n: Node = _find_sim()
	var pressure: Dictionary = {
		"light": 0.5, "warmth": 0.6, "saltwater": false,
		"substrate": 0.5, "cover": 0.0, "edge": 0.5, "depth": 0.5,
		"substrate_local": 0.5, "o2": 0.55,
	}
	if sim_n != null:
		pressure = EvolutionPressure.sample_from_sim(sim_n, global_position)
	var light: float = float(pressure.get("light", 0.5))
	var warmth: float = float(pressure.get("warmth", 0.6))
	var sub: float = float(pressure.get("substrate", 0.5))
	var salt: bool = not not pressure.get("saltwater", false)

	# Rare-bloom branch: full-saturation tropical tones, no env bias.
	# Fires ~6 % of blooms — visible as a clear "wow, look at that one"
	# event without overwhelming the more common environment-fitted tints.
	if randf() < 0.06:
		var rare_palettes: Array = [
			[Color8(255, 70, 130),  Color8(255, 240, 90)],   # hot magenta + bright gold
			[Color8(110, 70, 220),  Color8(245, 220, 140)],  # vivid violet + cream
			[Color8(40, 220, 200),  Color8(245, 220, 100)],  # cyan teal + gold
			[Color8(255, 130, 30),  Color8(255, 230, 110)],  # tangerine + sunlight
			[Color8(255, 245, 240), Color8(255, 110, 110)],  # pale blush + ember
		]
		var rare: Array = rare_palettes[randi() % rare_palettes.size()]
		_flower_petal_color = rare[0]
		_flower_center_color = rare[1]
		return

	# Build a weighted candidate list. Weights reflect how well a hue
	# pair fits the current tank — bright light favors golds and oranges,
	# warm tanks favor reds and corals, cool tanks favor whites and blues,
	# saltwater shifts toward violet / aqua, rich substrate biases dense
	# pinks.
	var palettes: Array = [
		[Color8(230, 130, 200), Color8(245, 220, 90)],   # pink + gold
		[Color8(245, 220, 90),  Color8(255, 180, 60)],   # daffodil
		[Color8(170, 130, 220), Color8(200, 180, 60)],   # lavender + gold
		[Color8(240, 240, 240), Color8(245, 195, 100)],  # white + gold
		[Color8(220, 100, 100), Color8(230, 200, 60)],   # red + yellow
		[Color8(255, 165, 80),  Color8(240, 100, 60)],   # tangerine + ember (warm)
		[Color8(255, 215, 130), Color8(235, 145, 60)],   # apricot + amber (sunlit)
		[Color8(120, 195, 230), Color8(245, 230, 140)],  # ice-blue + soft gold (cool)
		[Color8(155, 120, 195), Color8(220, 195, 220)],  # mauve + pale lilac
		[Color8(85, 145, 200),  Color8(220, 230, 255)],  # cornflower + frost (salt)
		[Color8(95, 200, 175),  Color8(245, 245, 200)],  # aqua + pale cream (salt)
		[Color8(245, 165, 195), Color8(255, 240, 200)],  # peony pink + cream
		[Color8(200, 60, 80),   Color8(255, 220, 150)],  # crimson + buttercream (rich sub)
		[Color8(80, 160, 100),  Color8(245, 235, 130)],  # mint + gold (mild)
	]
	var weights: Array[float] = [
		1.0, 1.0, 1.0, 1.0, 1.0,
		warmth * 1.4 + 0.2,           # tangerine
		light * 1.6 + warmth * 0.4,   # apricot
		(1.0 - warmth) * 1.3 + 0.2,   # ice-blue
		(1.0 - light) * 0.8 + 0.4,    # mauve
		(2.0 if salt else 0.05),      # cornflower (salt-only)
		(1.6 if salt else 0.05),      # aqua (salt-only)
		sub * 1.2 + 0.4,              # peony
		sub * 1.4 + warmth * 0.3,     # crimson
		0.6 + (1.0 - warmth) * 0.4,   # mint
	]
	var total: float = 0.0
	for w in weights:
		total += w
	var pick: float = randf() * total
	var idx: int = 0
	for i in weights.size():
		pick -= weights[i]
		if pick <= 0.0:
			idx = i
			break
	var pal: Array = palettes[idx]
	# Small per-bloom hue jitter so even repeated picks vary.
	var jitter := Color(randf_range(-0.04, 0.04), randf_range(-0.04, 0.04), randf_range(-0.04, 0.04))
	_flower_petal_color = (pal[0] as Color) + jitter
	_flower_petal_color = Color(
		clampf(_flower_petal_color.r, 0.0, 1.0),
		clampf(_flower_petal_color.g, 0.0, 1.0),
		clampf(_flower_petal_color.b, 0.0, 1.0))
	_flower_center_color = pal[1]


func _tick_flowering(dt: float) -> void:
	if flower_stage == FlowerStage.NONE:
		return
	_flower_timer += dt
	match flower_stage:
		FlowerStage.BUD:
			# Bud grows for ~5 seconds, then starts opening.
			if _flower_timer > 5.0:
				flower_stage = FlowerStage.OPENING
				_flower_timer = 0.0
				_flower_open_frac = 0.0
				# Clear bud voxels and build the flower meshes once.
				_clear_bloom()
				_build_flower_stage_geometry()
		FlowerStage.OPENING:
			_flower_open_frac = clampf(_flower_timer / 4.0, 0.0, 1.0)
			_update_flower_opening(_flower_open_frac)
			if _flower_timer > 4.0:
				flower_stage = FlowerStage.MATURE
				_flower_timer = 0.0
				if emergent_growth and randf() < 0.45:
					var petal_world: Node = get_parent()
					if petal_world != null:
						petal_world = petal_world.get_parent()
					if petal_world != null and petal_world.has_method("spawn_floating_petal"):
						petal_world.spawn_floating_petal(global_position + Vector3(0.0, _get_stem_top(), 0.0))
		FlowerStage.MATURE:
			# Stay open for 20-40 seconds, then transition to seed pod.
			if _flower_timer > 25.0:
				flower_stage = FlowerStage.SEED_POD
				_flower_timer = 0.0
				_clear_bloom()
				_build_flower_stage_geometry()
		FlowerStage.SEED_POD:
			# Mature for 10 seconds, then release seeds.
			if _flower_timer > 10.0:
				flower_stage = FlowerStage.RELEASING
				_flower_timer = 0.0
		FlowerStage.RELEASING:
			# Release seeds, then senesce (monocarpic) or rest (perennial).
			if _flower_timer > 2.0:
				_cast_seed()
				_clear_bloom()
				if _flower_node != null and is_instance_valid(_flower_node):
					_flower_node.queue_free()
					_flower_node = null
				flower_stage = FlowerStage.NONE
				has_flower = false
				_apply_sway_personality()
				_finish_reproduction_cycle()


func _build_flower_meshes_once() -> void:
	if _flower_node == null or not is_instance_valid(_flower_node):
		return
	var flower_voxels: Array
	match _flower_silhouette:
		"spike":
			flower_voxels = LeafShapes.build_spike_flower(
				_flower_petal_color.darkened(0.2), _flower_center_color)
		"crypt":
			if species_id.contains("anubias"):
				flower_voxels = LeafShapes.build_crypt_flower(
					Color8(245, 236, 214), Color8(232, 210, 150))
			else:
				flower_voxels = LeafShapes.build_crypt_flower(
					_flower_petal_color, _flower_center_color)
		_:
			flower_voxels = LeafShapes.build_flower(
				_flower_petal_color, _flower_center_color, 5, 0.0)
	for v in flower_voxels:
		_append_flower_voxels([v])
	if _at_surface_cap() and _flower_node != null:
		var ring := MeshInstance3D.new()
		ring.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.9, 0.012, VOXEL_SIZE * 0.9))
		ring.material_override = VoxelMat.make_translucent(Color(0.9, 0.94, 0.96, 0.35))
		ring.position = Vector3(0.0, -0.02, 0.0)
		_flower_node.add_child(ring)


func _clear_bloom() -> void:
	for v in bloom_voxels:
		if is_instance_valid(v):
			v.queue_free()
	bloom_voxels.clear()

var _sim_driver_ref: Node = null
# Cached TankConfig autoload — resolved once, reused. _get_flow_bias runs in the
# per-tick plant tick(), so the old per-call "/root/TankConfig" lookup cost one
# autoload resolve per plant per tick.
var _cfg_ref: Node = null

func _notify_growth_audio() -> void:
	if randf() > 0.12:
		return
	var sim_driver: Node = _find_sim()
	if sim_driver != null and sim_driver.has_method("_play_ambient_event"):
		var intensity: float = clampf(float(current_height) / float(maxi(max_height, 1)), 0.2, 0.9)
		sim_driver._play_ambient_event("plant", intensity)


func _photosynthetic_exposure(sim_v: Node, fallback: float = 0.5) -> float:
	var tank_light: float = SimGate.irradiance(sim_v, fallback)
	if not is_instance_valid(sim_v):
		return tank_light
	var world: Node = _world_node(sim_v)
	if world == null:
		return tank_light
	var pos: Vector3 = _world_pos
	if pos == Vector3.ZERO:
		pos = global_position if is_inside_tree() else position
	# Source geometry is sampled before the existing water/floater absorption
	# and canopy shade. Applying those here too would shade the plant twice.
	return SimGate.irradiance_at(world, pos, tank_light)


func _world_node(sim_hint: Node = null) -> Node:
	var s: Node = sim_hint if sim_hint != null else _find_sim()
	if s != null and is_instance_valid(s):
		if s.has_method("world_node"):
			return s.world_node()
		var sp: Node = s.get_parent()
		if SimGate.is_world_like(sp):
			return sp
	var fw: Node = _footprint_world()
	if fw != null:
		return fw
	# Never return Plants (or any other intermediate Node3D) — SimGate treats a
	# non-null provider without the method as a broken contract.
	return null


func _find_sim() -> Node:
	if _sim_driver_ref != null and is_instance_valid(_sim_driver_ref):
		return _sim_driver_ref
	var p: Node = get_parent()
	while p != null:
		var s := p.get_node_or_null("SimDriver")
		if s != null:
			_sim_driver_ref = s
			return s
		p = p.get_parent()
	return null


# ---- Pearling ----

func _try_consume_growth_budget() -> bool:
	var sim_driver: Node = _find_sim()
	if sim_driver != null and sim_driver.has_method("try_consume_plant_growth"):
		return not not sim_driver.try_consume_plant_growth()
	return true


func _maybe_root_tab_halo(substrate: SubstrateGrid) -> void:
	if _tab_halo_done or substrate == null or not substrate.has_method("get_at"):
		return
	if substrate.get_at(global_position) < 1.15:
		return
	_tab_halo_done = true
	var rich := Color(0.12, 0.34, 0.16)
	for k in 6:
		var ang: float = float(k) / 6.0 * TAU
		var mi := MeshInstance3D.new()
		mi.mesh = VoxelMat.get_box(Vector3(0.06, 0.02, 0.06))
		mi.material_override = VoxelMat.make_foliage(rich)
		mi.position = Vector3(cos(ang) * 0.18, 0.02, sin(ang) * 0.18)
		add_child(mi)


func _cast_root_shadow() -> void:
	var sim_driver: Node = _find_sim()
	if sim_driver == null:
		return
	var w: Node = _world_node(sim_driver)
	if w != null and w.has_method("tint_substrate_cell"):
		w.tint_substrate_cell(global_position.x, global_position.z,
			Color(0.14, 0.24, 0.12), 0.26)
		for k in 4:
			var ang: float = float(k) * TAU / 4.0
			if (asymmetry_seed + k) % 2 == 0:
				continue
			w.tint_substrate_cell(global_position.x + cos(ang) * 0.42,
				global_position.z + sin(ang) * 0.42, Color(0.18, 0.28, 0.14), 0.1)


func _tick_pearling(dt: float) -> void:
	# CO2-met plants become pearling-eligible even when the genome rng didn't
	# pick them at spawn time — that's how real CO2-injected tanks light up
	# half their stems with champagne bubbles instead of the random subset.
	var sim_driver: Node = _find_sim()
	if sim_driver == null:
		return
	var co2_now: float = 0.0
	if sim_driver.has_method("co2_level"):
		co2_now = sim_driver.co2_level()
	var co2_met: float = clampf((co2_now - co2_demand * 0.3) / maxf(co2_demand, 0.001), 0.0, 1.0)
	_co2_upright = co2_met
	if not _pearling_eligible and co2_met > 0.6 and randf() < 0.04:
		# Promote this plant into the pearling pool when CO2 is dosed. The
		# random gate spreads the promotion across ticks so a sudden CO2
		# bump doesn't turn every plant on simultaneously.
		_pearling_eligible = true
		_pearling_strength = randf_range(0.6, 1.1)
	if not _pearling_eligible:
		return
	var o2: float = float(sim_driver.get("dissolved_o2"))
	var daylight: float = _photosynthetic_exposure(sim_driver, 1.0)
	if daylight < 0.22:
		if _pearling_particles != null:
			_pearling_particles.emitting = false
		_pearling_active = false
		return
	# Pearl when: O2 super-saturated + bright light + plant healthy + tall
	# enough that you'd actually see the bubble stream. CO2-met plants
	# get a multiplicative boost so a dosed tank reads dramatically — the
	# difference between an okay tank and an aquascaping-magazine tank is
	# visible bubble streams on most of the stems.
	var pearl_factor: float = clampf((o2 - 0.78) / 0.22, 0.0, 1.0) \
		* clampf((daylight - 0.45) / 0.55, 0.0, 1.0) \
		* clampf((health - 0.55) / 0.45, 0.0, 1.0) \
		* clampf(float(current_height - 3) / 12.0, 0.0, 1.0)
	# CO2 multiplier: 1.0 at no-CO2, up to 2.2× when fully dosed AND the
	# plant's co2_demand is being met. Pearling cranks visibly under good
	# conditions, fades to subtle under poor ones.
	pearl_factor *= (1.0 + co2_met * 1.2)
	var w: Node = _world_node(sim_driver)
	if w != null and w.has_method("light_penetration_at"):
		pearl_factor *= float(w.light_penetration_at(global_position))
	var global_damp: float = 1.0
	var should_pearl: bool = pearl_factor > 0.10
	if should_pearl and pearl_factor > 0.25:
		pearl_factor = minf(1.0, pearl_factor * 1.22)
	if should_pearl and sim_driver.has_method("try_claim_pearling_slot"):
		global_damp = float(sim_driver.try_claim_pearling_slot(pearl_factor))
		should_pearl = global_damp > 0.02
	if should_pearl:
		if _pearling_particles == null:
			_setup_pearling()
		if _pearling_particles == null:
			return
		if not _pearling_active:
			_pearling_active = true
			_pearling_particles.emitting = false
			_pearl_hold_left = randf_range(1.0, 3.0)
			if _shared_pearl_hold_mesh == null:
				var pearl_mesh := SphereMesh.new()
				pearl_mesh.radius = 0.012
				pearl_mesh.height = 0.024
				pearl_mesh.radial_segments = 4
				pearl_mesh.rings = 1
				pearl_mesh.material = VoxelMat.make_bubble(Color(1.1, 1.15, 1.05, 0.7), 1.3)
				_shared_pearl_hold_mesh = pearl_mesh
			if _pearl_hold_dot == null or not is_instance_valid(_pearl_hold_dot):
				_pearl_hold_dot = MeshInstance3D.new()
				_pearl_hold_dot.name = "PearlHold"
				_pearl_hold_dot.mesh = _shared_pearl_hold_mesh
				add_child(_pearl_hold_dot)
			_pearl_hold_dot.position = Vector3(0, _get_stem_top(), 0)
			_pearl_hold_dot.visible = true
			var dot: MeshInstance3D = _pearl_hold_dot
			get_tree().create_timer(_pearl_hold_left).timeout.connect(func() -> void:
				if is_instance_valid(dot):
					dot.visible = false
				if is_instance_valid(_pearling_particles):
					_pearling_particles.emitting = true
			)
		var form: String = String(leaf_form)
		var many: bool = form == "ribbon" or form == "needle" or form == "downy"
		var broad: bool = form == "paddle" or form == "spade"
		var amount_ratio: float = clampf(
			(0.12 + pearl_factor * 0.55) * _pearling_strength * global_damp,
			0.06, 0.62)
		if many:
			amount_ratio = minf(0.85, amount_ratio * 1.8)
		elif broad:
			amount_ratio = maxf(0.04, amount_ratio * 0.45)
		if form == "carpet" or form == "downy":
			if daylight > 0.65:
				amount_ratio = maxf(amount_ratio, 0.4)
		var host: Node = _world_node(sim_driver)
		if host != null and host.get("_visuals") != null and host._visuals.screenshot_boost_active():
			amount_ratio = minf(0.9, amount_ratio * 1.6)
		_pearl_sfx_cd = maxf(0.0, _pearl_sfx_cd - 0.1)
		if _pearl_sfx_cd <= 0.0 and host != null and host.get("_visuals") != null:
			_pearl_sfx_cd = 1.4
			host._visuals.play_pearl_tick(global_position)
		_pearling_particles.set("amount_ratio", amount_ratio)
		# Bubble size ladder — micro specks at low O₂, larger pass-2 bubbles when
		# pearling hard (style-guide 1px → 2×2 → 3×3 tiers after quantize).
		var pm: ParticleProcessMaterial = _pearling_particles.process_material as ParticleProcessMaterial
		if pm != null:
			if w != null:
				var flow_v: Vector3 = SimGate.sample_flow(w, global_position)
				var rise: Vector3 = Vector3(flow_v.x * 0.35, 1.0, flow_v.z * 0.35).normalized()
				pm.direction = rise
				pm.gravity = Vector3(flow_v.x * 0.12, 0.10, flow_v.z * 0.12)
			if pearl_factor > 0.72:
				pm.scale_min = 0.10
				pm.scale_max = 0.22
			elif pearl_factor > 0.38:
				pm.scale_min = 0.08
				pm.scale_max = 0.16
			else:
				pm.scale_min = 0.06
				pm.scale_max = 0.12
		if pearl_factor > 0.55 and _shared_pearling_mesh_medium != null:
			if _pearling_particles.draw_passes < 2:
				var med: SphereMesh = _shared_pearling_mesh_medium.duplicate()
				med.material = VoxelMat.make_bubble(
					Color(1.08, 1.14, 1.20, _pearling_opacity * 0.85), 1.32)
				_pearling_particles.draw_passes = 2
				_pearling_particles.draw_pass_2 = med
		elif _pearling_particles.draw_passes > 1:
			_pearling_particles.draw_passes = 1
		_bind_pearling_to_leaf(dt)
	elif _pearling_active:
		_pearling_active = false
		if _pearling_particles != null:
			_pearling_particles.emitting = false
			if _pearling_particles.draw_passes > 1:
				_pearling_particles.draw_passes = 1
		if w != null and w.has_method("release_pearling_emitter"):
			w.release_pearling_emitter(self)
		_pearling_particles = null


func _select_pearling_host() -> VoxelBatch.Handle:
	var best: VoxelBatch.Handle = null
	for i in mini(_leaf_groups.size(), _leaf_states.size()):
		var state: Dictionary = _leaf_states[i]
		if int(state.get("phase", LeafPhase.EXPANDING)) != LeafPhase.MATURE:
			continue
		for handle_v in _leaf_groups[i]:
			var handle: VoxelBatch.Handle = handle_v
			if handle != null and handle.alive and handle.visible \
					and (best == null or handle.local_pos.y > best.local_pos.y):
				best = handle
	return best


func _bind_pearling_to_leaf(dt: float) -> void:
	if _pearling_particles == null:
		return
	_pearling_detach_t -= dt
	_pearling_highlight_t -= dt
	if _pearling_host != null and _pearling_highlight_t <= 0.0:
		if _pearling_host.alive:
			_pearling_host.set_color(_pearling_host_restore)
		_pearling_host = null
	if _pearling_detach_t > 0.0:
		return
	var host := _select_pearling_host()
	if host == null:
		_pearling_particles.emitting = false
		return
	_pearling_particles.emitting = true
	_pearling_particles.position = host.local_pos
	_pearling_host = host
	_pearling_host_restore = host.batch._colors[host.index]
	host.set_color(_pearling_host_restore.lightened(0.18))
	_pearling_highlight_t = 0.22
	_pearling_detach_t = 1.15


# ---- Seeding ----

func _tick_seeding(dt: float) -> void:
	seed_timer += dt
	# PA-D05 — spore guild uses mist → hardscape, not seed-bank casting.
	_tick_spore_mist(dt)
	if _is_spore_reproducer():
		return
	# Germinate buried seeds (#14).
	var sim_d: Node = _find_sim()
	if sim_d != null and sim_d.substrate != null:
		var bank: float = sim_d.substrate.get_seed_bank_at(_world_pos)
		if bank > 0.2 and seed_timer > 12.0:
			var world: Node = _world_node(sim_d)
			if SimGate.plants_at_capacity(world):
				return
			var dl: float = SimGate.daylight(sim_d, 0.5)
			if dl > 0.45 and substrate_nutrient_ok(sim_d.substrate):
				var lot: Dictionary = sim_d.substrate.take_eligible_seed_lot_at(
					_world_pos, 0.25, {
						"daylight": dl,
						"nutrient_ok": true,
					})
				if float(lot.get("quantity", 0.0)) > 0.1:
					_germinate_seed_at(_world_pos, sim_d, lot.get("genome", {}))
					seed_timer = 0.0
	if has_emerged:
		if seed_timer >= 18.0 and randf() < 0.5:
			seed_timer = 0.0
			if _cast_seed():
				_seeds_cast_this_cycle += 1
				if _seeds_cast_this_cycle >= MAX_SEEDS_PER_CYCLE:
					_finish_reproduction_cycle()
	elif current_height >= max_height and seed_timer >= 60.0 and randf() < 0.25:
		seed_timer = 0.0
		_cast_seed()


# ---- Decay & death ----

func _begin_dying() -> void:
	wake_plant("damage")
	if is_dying:
		return
	is_dying = true
	_decay_timer = 0.0
	# Stop pearling.
	if _pearling_active:
		_pearling_active = false
		if _pearling_particles != null:
			_pearling_particles.emitting = false
			if _pearling_particles.draw_passes > 1:
				_pearling_particles.draw_passes = 1


func _decay_one_voxel() -> void:
	if voxels.is_empty():
		return
	# Tip dies first — that tip is also the canopy bob target.
	_stop_canopy_bob()
	# Remove from the top (tips die first).
	var v: VoxelBatch.Handle = voxels.pop_back()
	if v != null and v.alive:
		# Spawn a tiny waste particle at the voxel's world position.
		_spawn_decay_waste(global_transform * v.local_pos)
		v.hide()
	if _stem_batch != null:
		_stem_batch.flush()
	_recalc_height()


# Aquascape scissors / trim — remove stem tissue, return snapshot for undo.
# PA-D02 / Imp #44: top & all drop a drifting cutting; skeleton stems also
# break the apex so axillary buds resume (broken-apex recovery / #513).
func trim_for_aquascape(frac: float, mode: String = "all") -> Dictionary:
	wake_plant("damage")
	if is_dying or voxels.is_empty():
		return {}
	_stop_canopy_bob()
	var snap: Dictionary = to_save_dict()
	var amount: float = clampf(frac, 0.05, 0.75)
	var before_n: int = voxels.size()
	var frag_spawned: bool = false
	match mode:
		"top":
			var remove_n: int = maxi(1, int(ceil(float(voxels.size()) * amount * 0.55)))
			_spawn_stem_fragment(maxi(2, remove_n))
			frag_spawned = true
			for _i in remove_n:
				if voxels.is_empty():
					break
				_decay_one_voxel()
		"sides":
			var remove_s: int = maxi(1, int(ceil(float(voxels.size()) * amount * 0.35)))
			for _i in remove_s:
				if voxels.is_empty():
					break
				var v: VoxelBatch.Handle = voxels.pop_front()
				if v != null and v.alive:
					_spawn_decay_waste(global_transform * v.local_pos)
					v.hide()
				if _stem_batch != null:
					_stem_batch.flush()
				_recalc_height()
		"mow":
			if is_carpet:
				var cut: int = maxi(1, int(float(current_height) * amount))
				current_height = maxi(1, current_height - cut)
			var remove_m: int = maxi(1, int(ceil(float(voxels.size()) * amount * 0.4)))
			for _i in remove_m:
				if voxels.is_empty():
					break
				_decay_one_voxel()
		_:
			var remove_n: int = maxi(1, int(ceil(float(voxels.size()) * amount)))
			_spawn_stem_fragment(maxi(2, remove_n))
			frag_spawned = true
			for _i in remove_n:
				if voxels.is_empty():
					break
				_decay_one_voxel()
	# PA-D05 / #358/#491 — any moss disturbance sheds viable micro-tufts.
	var removed: int = before_n - voxels.size()
	if is_moss_architecture() and not frag_spawned and removed >= 1:
		_spawn_stem_fragment(maxi(2, removed))
	_trigger_trim_recoil()
	_emit_cut_stem_stream()
	if not voxels.is_empty():
		var cut_top: VoxelBatch.Handle = voxels[voxels.size() - 1]
		if cut_top != null:
			_apply_stem_cut_plane(cut_top)
			# #513 — callus scar at the cut so pruning shapes the parent.
			_place_trim_scar(cut_top.local_pos + Vector3(0.0, VOXEL_SIZE * 0.22, 0.0))
		if _stem_batch != null:
			_stem_batch.flush()
	return snap


# PA-D02 scissors ritual — intentional tip cutting on Plant+skeleton stems.
# Aquascape "top" / stem scissors route here so fragment → root stays one path.
func cut_stem_cutting(frac: float = 0.18) -> Dictionary:
	return trim_for_aquascape(frac, "top")


func _emit_cut_stem_stream() -> void:
	var host: Node = get_parent()
	while host != null and not host.has_method("spawn_cut_stem_stream"):
		host = host.get_parent()
	if host == null:
		return
	var tip: float = clampf(float(current_height) * 0.12, 0.4, 2.2)
	host.call("spawn_cut_stem_stream", global_position + Vector3(0.0, tip, 0.0))


func _trigger_trim_recoil() -> void:
	# LIVING_MOTION #68 — keeper trim echoes as spring-back + regrowth burst.
	_trim_recoil_t = 1.35
	_trim_regrowth_boost = 1.85
	# PA-D05 / NATURALISM #651 — trimmed moss regrows denser at the cut front.
	if is_moss_architecture():
		_trim_regrowth_boost = MOSS_TRIM_DENSIFY_BOOST
		_trim_recoil_t = 1.6
	_brush_bend_vel += Vector2(randf_range(-0.42, 0.42), randf_range(-0.28, 0.32))
	_arm_crypt_heart_recovery()


func _is_crypt_guild() -> bool:
	return species_id.contains("crypt") or melt_susceptibility >= 0.4


func _crypt_recovery_form() -> String:
	# Prefer juvenile ovate/heart shapes; fall back to oval for lance/ribbon adults.
	var juv: String = juvenile_leaf_form
	if juv in ["oval", "round", "cordate", "spade"]:
		return juv
	var adult: String = adult_leaf_form if adult_leaf_form != "" else leaf_form
	if adult in ["lance", "ribbon", "needle"] or leaf_form in ["lance", "ribbon", "needle"]:
		return "oval"
	if juv != "":
		return juv
	return "oval"


func _arm_crypt_heart_recovery() -> void:
	# PA-C04 / A03.4 — post-trim / post-melt heart-ovate flush for crypts.
	if not _is_crypt_guild():
		return
	_recovery_leaf_form = _crypt_recovery_form()
	_recovery_leaves_remaining = CRYPTO_RECOVERY_LEAF_COUNT


func _shed_oldest_leaf() -> void:
	# Drop the oldest (bottom) leaf, creating detritus. Leaves are MultiMesh
	# instances now, so we hide the whole handle group instead of freeing a node.
	if _leaf_groups.is_empty():
		return
	var oldest: Array = _leaf_groups.pop_front()
	if _leaf_ages.size() > 0:
		_leaf_ages.pop_front()
	if _leaf_states.size() > 0:
		_leaf_states.pop_front()
	for h in oldest:
		h.hide()
	_spawn_decay_waste(global_position)


func trigger_crypt_melt() -> void:
	_arm_crypt_melt()


func _arm_crypt_melt() -> void:
	if _melt_active:
		return
	_melt_active = true
	_melt_shed_t = 0.0
	_melt_shed_complete = false
	_melt_regrow_timer = 0.0
	_melt_cycled = false
	_melt_pose_cache.clear()
	_melt_visual_applied = -1.0
	_pre_melt_height = current_height
	_stop_canopy_bob()


func _cache_melt_pose_snapshots() -> void:
	_melt_pose_cache.clear()
	var top_y: float = maxf(_get_stem_top(), VOXEL_SIZE)
	for gi in _leaf_groups.size():
		var grp: Array = _leaf_groups[gi]
		var lean_dir: float = 1.0 if gi % 2 == 0 else -1.0
		for vi in grp.size():
			var h: VoxelBatch.Handle = grp[vi] as VoxelBatch.Handle
			if h == null or not h.alive:
				continue
			var along: float = float(vi) / float(maxi(1, grp.size() - 1))
			_melt_pose_cache.append({
				"h": h,
				"xform": h.transform,
				"custom": h.custom_data,
				"color": h.base_color,
				"lean": lean_dir,
				"height_t": clampf(h.local_pos.y / top_y, 0.0, 1.0),
				"along": along,
			})
	for v in voxels:
		if v == null or not v.alive:
			continue
		var lean: float = signf(v.local_pos.x) if absf(v.local_pos.x) > 0.02 else signf(v.local_pos.z)
		if lean == 0.0:
			lean = 1.0
		_melt_pose_cache.append({
			"h": v,
			"xform": v.transform,
			"custom": v.custom_data,
			"color": v.base_color,
			"lean": lean,
			"height_t": clampf(v.local_pos.y / top_y, 0.0, 1.0),
			"along": 0.5,
		})


func _apply_melt_visual(progress: float) -> void:
	if _melt_pose_cache.is_empty():
		return
	if absf(progress - _melt_visual_applied) < 0.035:
		return
	_melt_visual_applied = progress
	var eased: float = smoothstep(0.0, 1.0, progress)
	var melt_tint: Color = Color(0.72, 0.78, 0.62)
	for entry_v in _melt_pose_cache:
		var entry: Dictionary = entry_v
		var h: VoxelBatch.Handle = entry.get("h")
		if h == null or not h.alive:
			continue
		var base_xf: Transform3D = entry.get("xform", Transform3D.IDENTITY)
		var lean: float = float(entry.get("lean", 1.0))
		var height_t: float = float(entry.get("height_t", 0.5))
		var along: float = float(entry.get("along", 0.5))
		var droop: float = eased * lerpf(0.32, 1.48, height_t) * lerpf(0.65, 1.0, along)
		var xf: Transform3D = base_xf
		xf.basis = Basis(Vector3.RIGHT, droop * lean) * base_xf.basis
		xf.origin = base_xf.origin + Vector3(
			0.0, -VOXEL_SIZE * eased * (0.06 + height_t * 0.24), 0.0)
		h.set_transform(xf)
		var base_custom: Color = entry.get("custom", h.custom_data)
		var custom: Color = base_custom
		custom.r = lerpf(base_custom.r, 0.05, eased)
		h.set_custom_data(custom)
		var base_col: Color = entry.get("color", h.base_color)
		var tinted: Color = base_col.lerp(melt_tint, eased * 0.5)
		tinted.a = lerpf(1.0, 0.32, eased)
		h.set_color(tinted)
	rotation.x = lerpf(rotation.x, eased * 0.2, 0.28)


func _finish_crypt_melt_shed() -> void:
	var top_y: float = _get_stem_top()
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	for i in mini(6, maxi(1, current_height)):
		_spawn_melt_ghost(Vector3(
			randf_range(-VOXEL_SIZE * 0.55, VOXEL_SIZE * 0.55),
			top_y + randf_range(-VOXEL_SIZE * 0.35, VOXEL_SIZE * 0.65),
			randf_range(-VOXEL_SIZE * 0.55, VOXEL_SIZE * 0.55),
		), ramp[clampi(int(randf() * 5.0), 0, 5)] as Color)
	for grp in _leaf_groups:
		var arr: Array = grp
		if arr.is_empty():
			continue
		var edge: VoxelBatch.Handle = arr[arr.size() - 1]
		if edge != null and edge.alive:
			_spawn_melt_ghost(edge.local_pos, edge.base_color)
	for v in voxels:
		if v != null and v.alive:
			_spawn_melt_ghost(v.local_pos, v.base_color)
			_spawn_decay_waste(global_transform * v.local_pos)
			v.hide()
	voxels.clear()
	if _stem_batch != null:
		_stem_batch.clear()
	if _foliage_batch != null:
		_foliage_batch.clear()
	if _senescence_batch != null:
		_senescence_batch.clear()
	_leaf_groups.clear()
	_leaf_ages.clear()
	_leaf_states.clear()
	current_height = 0
	_melt_pose_cache.clear()
	_melt_visual_applied = -1.0
	_clear_bloom()
	has_flower = false
	flower_stage = FlowerStage.NONE
	# Roots stay! They're the rhizome that will regrow.


func _spawn_melt_ghost(local_pos: Vector3, col: Color) -> void:
	var ghost := MeshInstance3D.new()
	ghost.mesh = VoxelMat.get_box(Vector3(
		VOXEL_SIZE * randf_range(0.35, 0.75),
		VOXEL_SIZE * randf_range(0.35, 0.75),
		VOXEL_SIZE * randf_range(0.25, 0.55),
	))
	var sheer: ShaderMaterial = VoxelMat.make_translucent(Color(col.r, col.g, col.b, 0.42)).duplicate() as ShaderMaterial
	ghost.material_override = sheer
	var outward: Vector3 = local_pos
	if absf(outward.x) + absf(outward.z) > 0.01:
		outward += Vector3(signf(outward.x), 0.0, signf(outward.z)) * VOXEL_SIZE * 0.22
	ghost.position = outward
	add_child(ghost)
	var end_col: Color = Color(col.r, col.g, col.b, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ghost, "position", local_pos + Vector3(
		randf_range(-0.08, 0.08), -VOXEL_SIZE * 0.45, randf_range(-0.08, 0.08)), 1.35)
	tw.tween_property(sheer, "shader_parameter/albedo", end_col, 1.35)
	tw.chain().tween_callback(ghost.queue_free)


func _spawn_decay_waste(at: Vector3) -> void:
	var sim_driver: Node = _find_sim()
	if sim_driver == null:
		return
	if sim_driver.has_method("_spawn_waste"):
		# The visual settles before entering mulm; it no longer grants an
		# immediate dissolved-nutrient pulse.
		sim_driver._spawn_waste(at, 0.06, WasteParticle.KIND_PLANT)
	elif sim_driver.get("substrate") != null \
			and sim_driver.substrate.has_method("deposit_litter_at"):
		sim_driver.substrate.deposit_litter_at(at, 0.06)


# ---- Leaf flutter ----

func _flutter_leaves(_dt: float) -> void:
	pass


# ---- Flow response ----

func _sample_plant_flow_velocity() -> Vector3:
	var w: Node = _footprint_world()
	return SimGate.sample_flow(w, _world_pos)


func _get_flow_bias() -> float:
	var w: Node = _footprint_world()
	if w != null:
		var flow: Vector3 = SimGate.sample_flow(w, _world_pos)
		return clampf(flow.x * 0.55 + flow.z * 0.35, -0.65, 0.65)
	var sim_driver: Node = _find_sim()
	if sim_driver == null:
		return 0.0
	var aeration_x: float = 0.0
	if _cfg_ref == null or not is_instance_valid(_cfg_ref):
		_cfg_ref = AppServices.tank_config()
	var cfg := _cfg_ref
	if cfg != null:
		aeration_x = float(cfg.get("aeration_x_frac")) * 8.0  # rough world space
	var dx: float = _world_pos.x - aeration_x
	# Strength falls off with distance.
	var strength: float = clampf(1.0 - absf(dx) / 12.0, 0.0, 0.5)
	return sign(dx) * strength


# ---- Pinholes (potassium deficiency symptom) ----

func _apply_pinholes() -> void:
	_has_pinholes = true
	# REAL_TANK_FIDELITY #116 — torn / holed blades: prefer mid-leaf voxels on
	# ribbons so tips stay, leaving ragged gaps rather than random salt.
	var n_holes: int = maxi(1, int(voxels.size() / 6.0))
	var ribbon: bool = leaf_form == "ribbon" or species_id.contains("valli")
	for i in n_holes:
		var idx: int
		if ribbon and voxels.size() > 4:
			# Mid-blade band (avoid base + tip).
			var lo: int = int(float(voxels.size()) * 0.25)
			var hi: int = int(float(voxels.size()) * 0.85)
			idx = clampi(lo + randi() % maxi(1, hi - lo), 0, voxels.size() - 1)
		else:
			idx = randi() % maxi(1, voxels.size())
		if idx < voxels.size() and voxels[idx] != null and voxels[idx].alive:
			voxels[idx].set_visible(false)
			# Neighboring nibble for a torn edge read.
			if ribbon and idx + 1 < voxels.size() and randf() < 0.45 \
					and voxels[idx + 1] != null and voxels[idx + 1].alive:
				voxels[idx + 1].set_visible(false)
	if _stem_batch != null:
		_stem_batch.flush()


# Fish nibbling: remove up to `amount` bites from flower or stem tip.
# Return value = food units gained (flowers count double).
func has_grazeable_flower() -> bool:
	return has_flower and flower_stage >= FlowerStage.MATURE \
		and not bloom_voxels.is_empty()


func graze_target_world_y() -> float:
	if has_flower and not bloom_voxels.is_empty() \
			and _flower_node != null and is_instance_valid(_flower_node):
		return _flower_node.global_position.y + VOXEL_SIZE * 0.2
	return top_world_y()


func _nibble_flower(amount: int) -> int:
	var food: int = 0
	for _i in amount:
		if bloom_voxels.is_empty():
			break
		var v: MeshInstance3D = bloom_voxels.pop_back()
		if is_instance_valid(v):
			v.queue_free()
		if flower_stage >= FlowerStage.MATURE:
			food += 2
		else:
			food += 1
	if bloom_voxels.is_empty():
		_on_flower_consumed()
	return food


func _on_flower_consumed() -> void:
	_clear_bloom()
	if _flower_node != null and is_instance_valid(_flower_node):
		_flower_node.queue_free()
		_flower_node = null
	has_flower = false
	flower_stage = FlowerStage.NONE
	if monocarpic:
		_finish_reproduction_cycle()
	else:
		_canopy_timer = 0.0


func nibble(amount: int) -> int:
	if amount <= 0:
		return 0
	var cleaned: int = _graze_surface_units(amount)
	amount -= cleaned
	if amount == 0:
		return cleaned
	wake_plant("damage")
	_grazing_pressure = clampf(_grazing_pressure + float(amount) * 0.08, 0.0, 1.0)
	_lifetime_grazing_pressure = clampf(
		_lifetime_grazing_pressure + float(amount) * 0.025, 0.0, 1.0)
	if has_flower and not bloom_voxels.is_empty() \
			and flower_stage >= FlowerStage.BUD:
		return cleaned + _nibble_flower(amount)
	var removed: int = 0
	var any_stem_lost: bool = false
	var stem_before: int = voxels.size()
	if amount > 0 and not voxels.is_empty():
		_stop_canopy_bob()
	for i in amount:
		if not voxels.is_empty():
			var v: VoxelBatch.Handle = voxels.pop_back()
			if v != null and v.alive:
				v.hide()
			removed += 1
			any_stem_lost = true
		elif _take_youngest_leaf_voxel():
			removed += 1
		elif _rasp_leaf_scar():
			removed += 1
		else:
			break
		growth_progress = 0.0
	if any_stem_lost and not voxels.is_empty():
		var cut_top: VoxelBatch.Handle = voxels[voxels.size() - 1]
		if cut_top != null:
			_apply_stem_cut_plane(cut_top)
	if _stem_batch != null:
		_stem_batch.flush()
	# Fragment-to-plant (#13)
	if stem_before >= 2 and voxels.size() < stem_before - 1:
		_spawn_stem_fragment(stem_before - voxels.size())

	_recalc_height()
	var loss_fraction: float = float(stem_before - voxels.size()) / float(maxi(1, _peak_biomass))
	if reiteration_loss_threshold > 0.0 and loss_fraction >= reiteration_loss_threshold \
			and not _damage_episode_active and _reiterations_used < reiteration_capacity \
			and current_height > 0:
		_damage_episode_active = true
		_reiterations_used += 1
		# Integer division is intended: the cut node is the midpoint stem
		# segment, and segments are discrete.
		@warning_ignore("integer_division")
		_reiteration_pending_node = clampi(current_height / 2, 0, current_height - 1)
	# Real plants respond to apical loss by activating lateral buds — when
	# fish bite the top off, side shoots push from the cut node on the
	# next growth tick. We record the height at the cut so _grow_one can
	# place a lateral cluster there. Capped so a flock of grazers doesn't
	# queue up dozens of branches.
	if any_stem_lost and current_height > 0 \
			and _pending_trim_nodes.size() < MAX_PENDING_TRIM_NODES:
		_rebuild_auxin_profile(false)
		_pending_trim_nodes.append(current_height)
		_trigger_trim_recoil()

	if current_height <= 0 and voxels.is_empty() and not _has_live_leaf_voxel():
		_on_death()
		queue_free()
	return cleaned + removed


func _register_leaf_age(birth_t: float) -> void:
	_leaf_states.append({
		"age_s": 0.0,
		"birth_t": birth_t,
		"phase": LeafPhase.EXPANDING,  # unfurl tween covers BUD → EXPANDING
		"damage": 0.0,
		"light_dose": 0.0,
		"dose_visual": -1.0,
		"biofilm": 0.0,
		"gsa": 0.0,
		"mobile_n": 0.0,
		"nyctinasty": 0.0,
		"senesce_paint": 0.0,
		"senescence_migrated": false,
		"senesce_holes": 0,
	})


func _take_youngest_leaf_voxel() -> bool:
	if _leaf_groups.is_empty():
		return false
	var best_idx: int = _leaf_groups.size() - 1
	var best_age: float = INF
	for i in _leaf_groups.size():
		var age: float = _leaf_ages[i] if i < _leaf_ages.size() else _t
		if age < best_age:
			best_age = age
			best_idx = i
	var grp: Array = _leaf_groups[best_idx]
	while not grp.is_empty():
		var h = grp.pop_back()
		if h != null and h.alive:
			h.hide()
			if grp.is_empty():
				_leaf_groups.remove_at(best_idx)
				if best_idx < _leaf_ages.size():
					_leaf_ages.remove_at(best_idx)
				if best_idx < _leaf_states.size():
					_leaf_states.remove_at(best_idx)
			return true
	if grp.is_empty():
		_leaf_groups.remove_at(best_idx)
	return false


func _rasp_leaf_scar() -> bool:
	if _leaf_states.is_empty():
		return false
	var st: Dictionary = _leaf_states[_leaf_states.size() - 1]
	st.damage = clampf(float(st.get("damage", 0.0)) + 0.22, 0.0, 1.0)
	if st.damage > 0.28 and not bool(st.get("notched", false)) and not _leaf_groups.is_empty():
		st.notched = true
		var notch_grp: Array = _leaf_groups[_leaf_groups.size() - 1]
		if notch_grp.size() > 2:
			var notch: VoxelBatch.Handle = notch_grp[notch_grp.size() - 2]
			if notch != null and notch.alive:
				notch.set_visible(false)
	if st.damage < 0.85:
		return true
	return _take_youngest_leaf_voxel()


# Surface cleaning feeds detritivores without clipping stems or triggering
# tissue-damage defenses. Optional position prevents remote leaf harvesting.
func graze_surface_food(amount: int, at: Vector3 = Vector3.INF, reach: float = 0.5) -> int:
	return _graze_surface_units(maxi(0, amount), at, reach)


func _leaf_surface_position(index: int) -> Vector3:
	if index < 0 or index >= _leaf_groups.size():
		return Vector3.INF
	var group: Array = _leaf_groups[index]
	for h in group:
		if h is VoxelBatch.Handle and h.alive and h.visible:
			return to_global(h.local_pos)
	return Vector3.INF


func surface_graze_site(from: Vector3) -> Vector3:
	var best: Vector3 = Vector3.INF
	var best_d2: float = INF
	for i in _leaf_states.size():
		var st: Dictionary = _leaf_states[i]
		if float(st.get("biofilm", 0.0)) < 0.08 and float(st.get("hair", 0.0)) <= 0.05:
			continue
		var site: Vector3 = _leaf_surface_position(i)
		if not site.is_finite():
			continue
		var d2: float = from.distance_squared_to(site)
		if d2 < best_d2:
			best_d2 = d2
			best = site
	return best


func habitat_cover_score() -> float:
	if is_dying or _melt_active or health < 0.25:
		return 0.0
	return clampf(float(_leaf_groups.size()) / 6.0, 0.0, 1.0) * clampf(health, 0.0, 1.0)


func _graze_leaf_biofilm(amount: int) -> bool:
	return _graze_surface_units(amount) >= amount and amount > 0


func _graze_surface_units(amount: int, at: Vector3 = Vector3.INF, reach: float = 0.5) -> int:
	var grazed: int = 0
	for idx in range(_leaf_states.size() - 1, -1, -1):
		if grazed >= amount:
			break
		var st: Dictionary = _leaf_states[idx]
		var hair: float = float(st.get("hair", 0.0))
		var bio: float = float(st.get("biofilm", 0.0))
		if bio < 0.08 and hair <= 0.05:
			continue
		var site: Vector3 = _leaf_surface_position(idx)
		if not site.is_finite() or (at.is_finite() and site.distance_squared_to(at) > reach * reach):
			continue
		st.hair = maxf(0.0, hair - 0.2)
		st.biofilm = maxf(0.0, bio - 0.35)
		st.gsa = maxf(0.0, float(st.get("gsa", 0.0)) - 0.25)
		grazed += 1
	if grazed > 0:
		wake_plant("surface_cleaning")
		if at.is_finite():
			var touch: Vector3 = global_position - at
			if touch.length_squared() > 1e-6:
				brush(touch.normalized(), 0.018)
	return grazed


func graze_detritus_fleck(at: Vector3 = Vector3.INF, reach: float = 0.5) -> bool:
	for i in range(_detritus_fleck_nodes.size() - 1, -1, -1):
		var fleck: MeshInstance3D = _detritus_fleck_nodes[i]
		if not is_instance_valid(fleck) or fleck.is_queued_for_deletion():
			_detritus_fleck_nodes.remove_at(i)
			continue
		if at.is_finite() and fleck.global_position.distance_squared_to(at) > reach * reach:
			continue
		_detritus_fleck_nodes.remove_at(i)
		fleck.queue_free()
		return true
	return false


func _tick_leaf_ecology(dt: float, substrate: SubstrateGrid, sim_v: Node) -> void:
	var shed_indices: Array[int] = []
	var hair_rate: float = 0.0
	if leaf_form == "ribbon" or species_id.contains("valli"):
		hair_rate = 0.008 * _aufwuchs_pressure(sim_v)
	for i in _leaf_states.size():
		var st: Dictionary = _leaf_states[i]
		st.age_s = float(st.get("age_s", 0.0)) + dt
		st.biofilm = clampf(float(st.get("biofilm", 0.0)) + dt * 0.012, 0.0, 1.0)
		if leaf_form in ["paddle", "spade", "lobed"]:
			st.gsa = clampf(float(st.get("gsa", 0.0)) + dt * 0.007, 0.0, 1.0)
		# REAL_TANK_FIDELITY #73/#117 — hair algae accumulates on old ribbon leaves.
		if leaf_form == "ribbon" or species_id.contains("valli"):
			var age_s: float = float(st.get("age_s", 0.0))
			if age_s > 45.0:
				st.hair = clampf(float(st.get("hair", 0.0)) + dt * hair_rate, 0.0, 1.0)
		# New growth opens light lime and darkens as it matures.
		if i == _leaf_states.size() - 1 and not bool(st.get("burned", false)):
			var burn_light: float = _photosynthetic_exposure(_find_sim(), 0.5)
			if burn_light > 0.9 and not _leaf_groups.is_empty():
				st.burned = true
				for hv in _leaf_groups[_leaf_groups.size() - 1]:
					var bh: VoxelBatch.Handle = hv
					if bh != null and bh.alive:
						bh.set_color(bh.base_color.lightened(0.3))
		if (float(st.get("gsa", 0.0)) > 0.4 or (growth_rate < 0.09 and float(st.age_s) > 40.0)) \
				and not bool(st.get("algae_painted", false)) and i < _leaf_groups.size():
			st.algae_painted = true
			var algae_grp: Array = _leaf_groups[i]
			var spot: Color = Color(0.12, 0.16, 0.1) if int(asymmetry_seed) % 2 == 0 \
				else Color(0.32, 0.48, 0.18)
			for ai in range(maxi(0, algae_grp.size() - 2), algae_grp.size()):
				var ah: VoxelBatch.Handle = algae_grp[ai]
				if ah != null and ah.alive:
					ah.set_color(ah.base_color.lerp(spot, 0.65))
		if float(st.age_s) < YOUTH_TINT_S + 2.0:
			_tint_leaf_youth(i, st)
		elif i == 0 and not bool(st.get("old_speckled", false)) \
				and float(st.age_s) > LEAF_MATURE_S:
			_speckle_oldest_leaf(i, st)
		# Naturalism #41 — advance leaf lifecycle phase.
		_advance_leaf_phase(st, i)
		if int(st.get("phase", LeafPhase.MATURE)) == LeafPhase.SHED:
			shed_indices.append(i)
		elif int(st.get("phase", LeafPhase.MATURE)) == LeafPhase.SENESCENT:
			_paint_leaf_senescence(i, st)
	_tick_fern_frond_nursery()
	if leaf_form in ["needle", "downy", "pinnate"] and sim_v != null:
		var waste_arr: Variant = sim_v.get("waste")
		if waste_arr is Array and (waste_arr as Array).size() > 0 and randf() < dt * 0.15:
			substrate.add_at(_world_pos, 0.002)
		_tick_detritus_flecks(dt, sim_v)
	# Shed oldest-first so parallel indices stay valid while popping.
	shed_indices.reverse()
	for si in shed_indices:
		_shed_leaf_at(si)
	_tick_leaf_light_dose(dt, sim_v)
	_tick_root_bubbles(dt, substrate)
	_visual_tick_t -= dt
	if _visual_tick_t <= 0.0:
		_visual_tick_t = 0.25
		_tick_nyctinasty(sim_v)
		_tick_trim_scars(0.25)
		_tick_leaf_dust(0.25)
		_tick_dynamic_blush(sim_v)
		_tick_leaf_hair_visuals()



func _tick_leaf_light_dose(dt: float, sim_v: Node) -> void:
	if red_potential <= 0.0 or _leaf_states.is_empty():
		return
	var daylight_now: float = clampf(
		_photosynthetic_exposure(sim_v, 0.5),
		0.0, 1.0)
	for i in mini(_leaf_states.size(), _leaf_groups.size()):
		var state: Dictionary = _leaf_states[i]
		var canopy_position: float = float(i + 1) / float(maxi(1, _leaf_states.size()))
		var exposure: float = daylight_now * lerpf(0.35, 1.0, canopy_position)
		var dose: float = clampf(lerpf(float(state.get("light_dose", 0.0)),
			exposure, clampf(dt / 45.0, 0.0, 1.0)), 0.0, 1.0)
		state.light_dose = dose
		if absf(dose - float(state.get("dose_visual", -1.0))) < 0.02:
			continue
		state.dose_visual = dose
		for handle_v in _leaf_groups[i]:
			var handle: VoxelBatch.Handle = handle_v
			if handle != null and handle.alive:
				var custom: Color = handle.custom_data
				custom.b = dose
				handle.set_custom_data(custom)


func _leaf_light_doses_snapshot() -> Array:
	var doses: Array = []
	for state_v in _leaf_states:
		doses.append(clampf(float((state_v as Dictionary).get("light_dose", 0.0)), 0.0, 1.0))
	return doses


func _restore_leaf_light_doses(saved: Variant) -> void:
	if not saved is Array:
		return
	var values: Array = saved
	for i in mini(values.size(), _leaf_states.size()):
		var dose: float = clampf(float(values[i]), 0.0, 1.0)
		var state: Dictionary = _leaf_states[i]
		state.light_dose = dose
		state.dose_visual = -1.0


func _advance_leaf_phase(st: Dictionary, idx: int) -> void:
	var age_s: float = float(st.get("age_s", 0.0))
	var phase: int = int(st.get("phase", LeafPhase.EXPANDING))
	var mature_end: float = _leaf_mature_end(idx)
	var senesce_end: float = mature_end + LEAF_SENESCE_S
	match phase:
		LeafPhase.BUD:
			st.phase = LeafPhase.EXPANDING
		LeafPhase.EXPANDING:
			if age_s >= LEAF_EXPAND_S:
				st.phase = LeafPhase.MATURE
		LeafPhase.MATURE:
			if age_s >= mature_end:
				st.phase = LeafPhase.SENESCENT
		LeafPhase.SENESCENT:
			if age_s >= senesce_end:
				st.phase = LeafPhase.SHED


func _paint_leaf_senescence(idx: int, st: Dictionary) -> void:
	if idx < 0 or idx >= _leaf_groups.size():
		return
	var prev: float = float(st.get("senesce_paint", 0.0))
	var age_s: float = float(st.get("age_s", 0.0))
	var mature_end: float = _leaf_mature_end(idx)
	var t: float = clampf((age_s - mature_end) / maxf(LEAF_SENESCE_S, 0.01), 0.0, 1.0)
	if absf(t - prev) < 0.08:
		return
	st.senesce_paint = t
	if t >= 0.45 and not bool(st.get("senescence_migrated", false)):
		_migrate_senescent_leaf(idx)
		st.senescence_migrated = true
	_carve_senescent_holes(idx, st, t)
	var grp: Array = _leaf_groups[idx] as Array
	if grp.is_empty():
		return
	# Tip first, then work inward — classic leaf dieback.
	var tip: VoxelBatch.Handle = grp[grp.size() - 1] as VoxelBatch.Handle
	if tip != null and tip.alive:
		tip.set_color(tip.base_color.lerp(_SENESCE_TIP_COLOR, t * 0.85))
	var brown := Color(0.4, 0.26, 0.12)
	for vi in grp.size():
		var along: float = float(vi) / float(maxi(1, grp.size() - 1))
		var local: float = clampf((t - (1.0 - along) * 0.4) / 0.6, 0.0, 1.0)
		if local <= 0.0:
			continue
		var hv: VoxelBatch.Handle = grp[vi] as VoxelBatch.Handle
		if hv == null or not hv.alive:
			continue
		var dying: Color = hv.base_color.lerp(_SENESCE_TIP_COLOR, local * 0.85)
		if local > 0.55:
			dying = dying.lerp(brown, (local - 0.55) / 0.45)
		dying.a = local
		hv.set_color(dying)


func _ensure_senescence_batch() -> VoxelBatch:
	if _senescence_batch == null:
		_senescence_mat = ShaderMaterial.new()
		_senescence_mat.shader = load("res://shaders/foliage_senescent_mm.gdshader")
		_senescence_mat.set_shader_parameter("water_surface_y", water_surface_y)
		_senescence_batch = VoxelBatch.new(self, _senescence_mat, 32, true)
		_chain_bend_pushed = Vector2(INF, INF)
		_apply_visibility_range_to(_senescence_batch.mmi)
	return _senescence_batch


# VISUAL_TRUTH #290 — ragged hole cells carved before the leaf sheds.
func _carve_senescent_holes(idx: int, st: Dictionary, t: float) -> void:
	if t < 0.18:
		return
	if idx < 0 or idx >= _leaf_groups.size():
		return
	var grp: Array = _leaf_groups[idx] as Array
	var n: int = grp.size()
	if n < 5:
		return
	var carved: int = int(st.get("senesce_holes", 0))
	var max_holes: int = maxi(1, int((n - 2) / 3.0))
	var want: int = clampi(int((t - 0.18) / 0.13), 0, max_holes)
	var lo: int = 1
	var hi: int = n - 2
	while carved < want:
		var pick: int = lo + (carved * 7 + idx * 3) % maxi(1, hi - lo + 1)
		var h: VoxelBatch.Handle = grp[pick] as VoxelBatch.Handle
		if h != null and h.alive and h.visible:
			h.set_visible(false)
		carved += 1
	st.senesce_holes = carved


func _migrate_senescent_leaf(idx: int) -> void:
	if idx < 0 or idx >= _leaf_groups.size():
		return
	var target := _ensure_senescence_batch()
	var migrated: Array = []
	for old_v in _leaf_groups[idx]:
		var old: VoxelBatch.Handle = old_v
		if old == null or not old.alive:
			continue
		var current_color: Color = old.batch._colors[old.index]
		var replacement := target.add(old.transform, current_color)
		replacement.base_color = old.base_color
		replacement.set_custom_data(old.custom_data)
		old.hide()
		migrated.append(replacement)
	_leaf_groups[idx] = migrated
	target.flush()


func _shed_leaf_at(idx: int) -> void:
	if idx < 0 or idx >= _leaf_groups.size():
		return
	var grp: Array = _leaf_groups[idx] as Array
	_leaf_groups.remove_at(idx)
	if idx < _leaf_ages.size():
		_leaf_ages.remove_at(idx)
	if idx < _leaf_states.size():
		_leaf_states.remove_at(idx)
	# Detritus drops from where the leaf actually was, so a shaded stem's
	# lower leaves rain into the mulm under it rather than at the crown.
	var drop_at: Vector3 = global_position
	for h in grp:
		if h != null and h.alive:
			drop_at = global_transform * (h as VoxelBatch.Handle).local_pos
			break
	for h in grp:
		if h != null and h.alive:
			h.hide()
	_spawn_decay_waste(drop_at)
	if _is_rosette:
		# Leaf turnover: a shed crown leaf frees room for a new inner leaf.
		current_height = _live_leaf_count()


var _leaf_hair_nodes: Array = []


# Aufwuchs accrual multiplier: more light and more algae in the tank grow
# it faster (about 0.8 at a middling tank, the old flat rate).
func _aufwuchs_pressure(sim_v: Node) -> float:
	var light: float = clampf(_photosynthetic_exposure(sim_v, 0.5), 0.0, 1.0)
	var algae: float = 0.6
	var w: Node = _world_node(sim_v)
	if w != null and w.get("biofilm_progress") != null:
		algae = clampf(float(w.get("biofilm_progress")) / 0.42, 0.0, 1.5)
	return clampf((0.4 + 0.8 * light) * (0.35 + 1.1 * algae), 0.1, 2.0)


# Ribbon crowns have no stem voxels for filament nodes to sit on, so their
# aufwuchs is painted into the blade instead: the instance alpha, which
# foliage_mm reads as the fuzz load (1 - a). Never below the build-time
# age fuzz baked into base_color.a.
func _paint_ribbon_aufwuchs() -> void:
	for i in mini(_leaf_groups.size(), _leaf_states.size()):
		var st: Dictionary = _leaf_states[i]
		if not st.has("rb_seed"):
			continue
		var hair: float = float(st.get("hair", 0.0))
		if absf(hair - float(st.get("hair_paint", 0.0))) < 0.05:
			continue
		st["hair_paint"] = hair
		for hv in _leaf_groups[i]:
			var h: VoxelBatch.Handle = hv
			if h == null or not h.alive or h.batch == null:
				continue
			var c: Color = h.batch._colors[h.index]
			c.a = minf(h.base_color.a, 1.0 - hair * 0.45)
			h.set_color(c)


func _tick_leaf_hair_visuals() -> void:
	# Spawn sparse filament voxels on aged ribbon leaves (#73/#117).
	if not (leaf_form == "ribbon" or species_id.contains("valli")):
		return
	if _uses_ribbon_blades():
		_paint_ribbon_aufwuchs()
		return
	if voxels.is_empty() or _leaf_hair_nodes.size() >= 8:
		return
	var hair_avg: float = 0.0
	for st in _leaf_states:
		hair_avg += float(st.get("hair", 0.0))
	if not _leaf_states.is_empty():
		hair_avg /= float(_leaf_states.size())
	if hair_avg < 0.25 or randf() > hair_avg * 0.55:
		return
	var idx: int = clampi(int(float(voxels.size()) * randf_range(0.35, 0.9)), 0, voxels.size() - 1)
	var host: VoxelBatch.Handle = voxels[idx]
	if host == null or not host.alive or not host.visible:
		return
	var fil := MeshInstance3D.new()
	fil.name = "LeafHair"
	fil.mesh = VoxelMat.get_box(Vector3(0.04, randf_range(0.18, 0.38), 0.04))
	fil.material_override = VoxelMat.make_foliage(Color8(70, 110, 55))
	fil.position = host.local_pos + Vector3(randf_range(-0.06, 0.06), 0.02, randf_range(-0.06, 0.06))
	fil.rotation = Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.5, 0.5))
	add_child(fil)
	_leaf_hair_nodes.append(fil)


func _tick_root_bubbles(dt: float, substrate: SubstrateGrid) -> void:
	if is_epiphyte or _root_count < 3 or is_dying:
		return
	var root_o2: float = substrate.get_root_oxygen_at(_world_pos)
	if root_o2 < 0.12 or _health_smooth < 0.45:
		return
	_root_bubble_t += dt
	if _root_bubble_t < randf_range(2.5, 5.5):
		return
	_root_bubble_t = 0.0
	var bubble := MeshInstance3D.new()
	bubble.mesh = VoxelMat.get_box(Vector3(0.05, 0.05, 0.05))
	bubble.material_override = VoxelMat.make_bubble()
	bubble.position = Vector3(
		randf_range(-0.12, 0.12), -VOXEL_SIZE * 0.4, randf_range(-0.12, 0.12))
	add_child(bubble)
	var tw := create_tween()
	tw.tween_property(bubble, "position", bubble.position + Vector3(0, 0.35, 0), 1.8) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(bubble, "scale", Vector3.ZERO, 1.8)
	tw.chain().tween_callback(bubble.queue_free)


func _tick_detritus_flecks(dt: float, sim_v: Node) -> void:
	if _health_smooth < 0.25:
		return
	var waste_arr: Variant = sim_v.get("waste")
	if not (waste_arr is Array) or (waste_arr as Array).is_empty():
		return
	for i in range(_detritus_fleck_nodes.size() - 1, -1, -1):
		var old_fleck: MeshInstance3D = _detritus_fleck_nodes[i]
		if not is_instance_valid(old_fleck) or old_fleck.is_queued_for_deletion():
			_detritus_fleck_nodes.remove_at(i)
	if _detritus_fleck_nodes.size() >= 3:
		return
	if randf() > dt * 0.08:
		return
	var fleck := MeshInstance3D.new()
	fleck.mesh = VoxelMat.get_box(Vector3(0.05, 0.04, 0.05))
	fleck.material_override = VoxelMat.make_foliage(Color8(75, 60, 40))
	var y_off: float = _get_stem_top() * randf_range(0.2, 0.75)
	fleck.position = Vector3(randf_range(-0.15, 0.15), y_off, randf_range(-0.15, 0.15))
	add_child(fleck)
	_detritus_fleck_nodes.append(fleck)
	# A grazed fleck dies early: its timer must die with it. Bind a weak
	# reference instead of capturing a Node that may be freed by feeding.
	var tw := fleck.create_tween()
	tw.tween_interval(randf_range(8.0, 18.0))
	tw.tween_callback(_expire_detritus_fleck.bind(weakref(fleck)))


func _expire_detritus_fleck(fleck_ref: WeakRef) -> void:
	var fleck: MeshInstance3D = fleck_ref.get_ref() as MeshInstance3D
	if not is_instance_valid(fleck):
		return
	_detritus_fleck_nodes.erase(fleck)
	fleck.queue_free()


func _tick_age_senescence(dt: float) -> void:
	if _leaf_ages.is_empty() or is_dying:
		return
	if _leaf_ages[0] < AGE_SENESCENCE_S:
		return
	if randf() < dt * 0.04:
		_shed_oldest_leaf()


func _tick_dormant_bulb(dt: float, substrate: SubstrateGrid) -> void:
	_dormant_timer += dt
	if _dormant_timer < 120.0:
		return
	var n: float = substrate.get_at(_world_pos)
	var daylight: float = 0.5
	var warmth: float = temp_opt
	var sim: Node = _find_sim()
	if sim != null:
		daylight = SimGate.daylight(sim, daylight)
		var world: Node = _world_node(sim)
		warmth = SimGate.effective_warmth_at(world, _world_pos, warmth)
	if not _bulb_wake_allowed(daylight, warmth, n):
		return
	life_phase = LifePhase.VEGETATIVE
	_dormant_timer = 0.0
	_bulb_buried = false
	current_height = 0
	for _i in 2:
		_grow_one()


func _bulb_wake_allowed(daylight: float, warmth: float, nutrient: float) -> bool:
	if bulb_max_dormancy_s > 0.0 and _dormant_timer >= bulb_max_dormancy_s:
		return true
	if nutrient < SubstrateGrid.NUTRIENT_BASELINE + 0.1:
		return false
	# Negative windows are the legacy rich-substrate timer path.
	if bulb_photoperiod_min < 0.0 or bulb_photoperiod_max < 0.0:
		return true
	if daylight < bulb_photoperiod_min or daylight > bulb_photoperiod_max:
		return false
	if bulb_temp_min >= 0.0 and warmth < bulb_temp_min:
		return false
	if bulb_temp_max >= 0.0 and warmth > bulb_temp_max:
		return false
	return true


func _enter_dormant_bulb() -> void:
	if dormancy_type == PlantGenome.DORMANCY_NONE:
		_begin_dying()
		return
	life_phase = LifePhase.DORMANT_BULB
	_bulb_buried = true
	_dormant_timer = 0.0
	_stop_canopy_bob()
	for v in voxels:
		if v != null and v.alive:
			v.hide()
	voxels.clear()
	if _stem_batch != null:
		_stem_batch.clear()
	current_height = 0


func _spawn_stem_fragment(units: int) -> void:
	if units < 2:
		return
	var sim: Node = _find_sim()
	if sim == null or not sim.has_method("spawn_plant_fragment"):
		return
	var g: Dictionary = get_cutting_fragment_config()
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var origin: Vector3 = global_position + Vector3(0, VOXEL_SIZE, 0)
	for i in range(voxels.size() - 1, -1, -1):
		var h: VoxelBatch.Handle = voxels[i]
		if h != null and h.alive:
			origin = global_transform * h.local_pos
			break
	sim.spawn_plant_fragment(
		origin + Vector3(randf_range(-0.2, 0.2), 0.0, randf_range(-0.2, 0.2)),
		g, ramp, units, Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08)))


# PA-D02 — genome a drifting cutting carries into plant_fragment → root.
# spawn_seedling applies the single clonal mutate; rooted tip resumes monopodial.
func get_cutting_fragment_config() -> Dictionary:
	_ensure_plant_named()
	var cfg: Dictionary = PlantGenome.from_plant(self)
	cfg["repro_mode"] = PlantGenome.REPRO_FRAGMENT
	cfg["origin"] = "fragment"
	cfg["from_cutting"] = true
	cfg["parent_cut_height"] = current_height
	cfg["parent_lineage"] = plant_name if plant_name != "" else String(
			cfg.get("parent_lineage", "Cutting"))
	# Detached tip becomes a new apex — resume monopodial, not sympodial handoff.
	cfg["sympodial"] = false
	# PA-D05 — moss tufts stay epiphyte/moss so fragment re-grips hardscape.
	if is_moss_architecture():
		cfg["is_epiphyte"] = true
		cfg["architecture_class"] = PlantGenome.ARCH_MOSS
		cfg["parent_lineage"] = plant_name if plant_name != "" else "Moss fragment"
	cfg.erase("no_mutate")
	return cfg


func _tick_nyctinasty(sim_v: Node) -> void:
	var dl: float = SimGate.daylight(sim_v, 0.5)
	var fold: float = lerpf(0.0, -0.42, 1.0 - dl)
	rotation.x = _brush_bend.y + fold * 0.15
	if _foliage_mat != null:
		var depth_k: float = clampf((global_position.z + 5.0) / 10.0, 0.0, 1.0)
		var layer: float = lerpf(1.08, 0.82, depth_k)
		if whorled_leaves or leaf_form == "lance" or leaf_form == "needle":
			layer *= lerpf(1.0, 0.74, 1.0 - dl)
		_foliage_mat.set_shader_parameter("palette_value", layer)
		var season_cfg: Node = AppServices.tank_config()
		var season_shift: float = float(WorldAtmosphere.seasonal_light_for(season_cfg).get("hue", 0.0))
		_foliage_mat.set_shader_parameter("palette_hue_shift", season_shift)


func _apply_limiting_factor_tint() -> void:
	var cfg: Node = AppServices.tank_config()
	if cfg == null or not bool(cfg.get("plant_limit_overlay")):
		return
	if _foliage_mat == null:
		return
	var lim: String = String(_growth_diag.get("limiting_factor", ""))
	var tint: Color = Color.WHITE
	match lim:
		"light": tint = Color(0.82, 0.88, 1.12)
		"co2": tint = Color(1.12, 0.82, 0.82)
		"nutrient": tint = Color(1.08, 0.92, 0.78)
		_: return
	_foliage_mat.set_shader_parameter("palette_warmth", (tint.r - 1.0) * 0.35)


func _tick_dynamic_blush(sim_v: Node) -> void:
	if _foliage_mat == null:
		return
	var w: Node = _world_node(sim_v)
	var depth: float = 0.5
	if w != null and w.get("WATER_HEIGHT") != null:
		depth = clampf((_world_pos.y - float(w.SUBSTRATE_DEPTH)) / maxf(float(w.WATER_HEIGHT) - float(w.SUBSTRATE_DEPTH), 0.5), 0.0, 1.0)
	var mature: float = 0.0
	if sim_v != null:
		mature = clampf(float(sim_v.tank_age_s) / 3600.0, 0.0, 1.0)
	var sat: float = lerpf(1.0, 0.78, depth * 0.55)
	var warmth: float = mature * 0.12 - depth * 0.1
	# Compose current film with the base tint, never with the last tinted result.
	if leaf_form in ["paddle", "spade", "lobed"] and not _leaf_states.is_empty():
		var film_avg: float = 0.0
		var gsa_avg: float = 0.0
		for state in _leaf_states:
			film_avg += float(state.get("biofilm", 0.0))
			gsa_avg += float(state.get("gsa", 0.0))
		film_avg /= float(_leaf_states.size())
		gsa_avg /= float(_leaf_states.size())
		sat = lerpf(sat, 0.72, clampf(film_avg * 0.4 + gsa_avg * 0.55, 0.0, 0.65))
		warmth += gsa_avg * 0.18
	_foliage_mat.set_shader_parameter("palette_saturation", sat)
	_foliage_mat.set_shader_parameter("palette_warmth", warmth)
	var fresh_green: float = 1.0 - clampf(float(current_height) / float(maxi(1, max_height)), 0.0, 1.0)
	sat = lerpf(sat, minf(sat + 0.16, 1.2), fresh_green)
	warmth -= fresh_green * 0.08
	var health_vib: float = lerpf(0.78, 1.26, clampf(health, 0.0, 1.0))
	if absf(health_vib - _blush_last_vibrancy) > 0.04:
		_foliage_mat.set_shader_parameter("color_vibrancy", health_vib)
		_blush_last_vibrancy = health_vib
	_apply_limiting_factor_tint()
	if red_potential < 0.05:
		return
	var dl: float = SimGate.daylight(sim_v, 0.5)
	var blush: float = clampf(red_potential * dl * _shade_mult, 0.0, 1.0)
	if dl < 0.35:
		blush *= 0.35
	if _shade_mult < 0.8 and red_potential > 0.15:
		var green_back: float = clampf((1.0 - _shade_mult) * red_potential, 0.0, 0.4)
		var vib: float = 1.0 - green_back * 0.22
		if absf(vib - _blush_last_vibrancy) > 0.05:
			_foliage_mat.set_shader_parameter("color_vibrancy", vib)
			_blush_last_vibrancy = vib
	var sss: float = lerpf(0.35, 0.85, blush) * (1.1 - leaf_thickness * 0.4)
	if absf(sss - _blush_last_sss) > 0.05:
		_foliage_mat.set_shader_parameter("sss_strength", sss)
		_blush_last_sss = sss


func graze_palatability() -> float:
	return palatability


func is_spawn_substrate() -> bool:
	return leaf_form in ["paddle", "spade", "lobed", "oval"] and _grazing_pressure < 0.5


# Hide one leaf voxel from the most-recent non-empty leaf group; pops the group
# once fully eaten. Returns false when no leaf voxels remain.
func _take_one_leaf_voxel() -> bool:
	while not _leaf_groups.is_empty():
		var grp: Array = _leaf_groups[_leaf_groups.size() - 1]
		while not grp.is_empty():
			var h = grp.pop_back()
			if h != null and h.alive:
				h.hide()
				return true
		# Group fully consumed — drop it and its parallel age entry.
		_leaf_groups.pop_back()
		if _leaf_ages.size() > 0:
			_leaf_ages.pop_back()
		if _leaf_states.size() > 0:
			_leaf_states.pop_back()
	return false


func _has_live_leaf_voxel() -> bool:
	for group in _leaf_groups:
		for h in group:
			if h != null and h.alive:
				return true
	return false


func _recalc_height() -> void:
	# Stem handles retain their plant-local position after moving into a batch.
	var max_local_y: float = 0.0
	for h in voxels:
		if h != null and h.alive:
			max_local_y = maxf(max_local_y, h.local_pos.y)
	# Base-Plant leaf voxels live in the foliage MultiMesh (not the `voxels` node
	# array), so fold their baked plant-local heights in too — many plant forms
	# (paddle / ribbon / needle) grow only leaves and have no stem voxels at all.
	for group in _leaf_groups:
		for h in group:
			if h.alive:
				max_local_y = maxf(max_local_y, h.local_pos.y)
	current_height = maxi(0, int(max_local_y / VOXEL_SIZE))
	if _is_rosette:
		# A rosette's biomass is its leaf count, not its crown height.
		current_height = _live_leaf_count()
	if _is_stem_skeleton:
		_sync_skeleton_after_loss()


func _on_death() -> void:
	var sim_driver: Node = _find_sim()
	if sim_driver != null and sim_driver.substrate != null:
		sim_driver.substrate.deposit_litter_at(global_position, 0.35)
		sim_driver.substrate.note_disturbance_at(global_position, 0.2)
	var lineage_registry: PlantLineageRegistry = _resolve_lineage_registry()
	if lineage_registry != null:
		lineage_registry.unregister_plant(get_instance_id())


func _emerge_above_water() -> void:
	_enter_canopy()


func _seed_site_viable(seed_pos: Vector3, sim_driver: Node) -> bool:
	if sim_driver == null or sim_driver.get("substrate") == null:
		return true
	var sub: SubstrateGrid = sim_driver.substrate
	var n: float = sub.get_at(Vector3(seed_pos.x, 0.0, seed_pos.z))
	var baseline: float = SubstrateGrid.NUTRIENT_BASELINE
	if sub.baseline_override >= 0.0:
		baseline = sub.baseline_override
	return n >= baseline + SEED_SITE_NUTRIENT_MIN


func _spawn_failed_seed_waste(at: Vector3, sim_driver: Node) -> void:
	if sim_driver != null and sim_driver.has_method("_spawn_waste"):
		sim_driver._spawn_waste(at, 0.04, 0)


func substrate_nutrient_ok(sub: SubstrateGrid) -> bool:
	return sub.get_at(_world_pos) >= SubstrateGrid.NUTRIENT_BASELINE + SEED_SITE_NUTRIENT_MIN


func _germinate_seed_at(pos: Vector3, sim_d: Node, seed_genome: Dictionary = {}) -> void:
	var world: Node = _world_node(sim_d)
	if world == null or not world.has_method("spawn_seedling"):
		return
	var mutated_ramp: Array = ramp_override.duplicate()
	if mutated_ramp.size() == 6:
		EvolutionPressure.apply_plant_ramp(
			mutated_ramp, EvolutionPressure.sample_from_sim(sim_d, pos))
	var cfg: Dictionary = seed_genome.duplicate(true) \
		if not seed_genome.is_empty() else get_seed_config()
	cfg["from_seed_bank"] = true
	cfg["autonomous_spread"] = true
	world.spawn_seedling(pos, mutated_ramp, int(cfg.get("generation", generation + 1)), cfg)


func _is_spore_reproducer() -> bool:
	return repro_mode == PlantGenome.REPRO_SPORE \
			or architecture_class == PlantGenome.ARCH_MOSS \
			or architecture_class == PlantGenome.ARCH_FERN \
			or PlantGenome.is_spore_guild(species_id)


func _cast_seed() -> bool:
	if _is_spore_reproducer():
		return _cast_spore()
	var sim_driver: Node = _find_sim()
	if sim_driver == null:
		return false
	var world: Node = _world_node(sim_driver)
	if world == null:
		return false
	if sim_driver.substrate != null and world.has_method("begin_seed_drift"):
		var seed_genome: Dictionary = get_seed_config()
		var start: Vector3 = global_position + Vector3(0, _get_stem_top() * 0.5, 0)
		return bool(world.begin_seed_drift(start, seed_genome, {
			"type": String(seed_genome.get("dormancy_type", dormancy_type)),
		}))
	return false


# PA-D05 / NATURALISM #406 — puff spore mist that lodges on hardscape only.
func _cast_spore() -> bool:
	var sim_driver: Node = _find_sim()
	if sim_driver == null:
		return false
	var world: Node = _world_node(sim_driver)
	if world == null or not world.has_method("begin_spore_drift"):
		return false
	var start: Vector3 = global_position + Vector3(0.0, _get_stem_top() * 0.55, 0.0)
	return bool(world.begin_spore_drift(start, get_spore_config(), 0.16))


func get_spore_config() -> Dictionary:
	# Sexual spore σ via get_seed_config mutate path, then stamp spore geography.
	var cfg: Dictionary = get_seed_config()
	cfg["repro_mode"] = PlantGenome.REPRO_SPORE
	cfg["is_epiphyte"] = true
	cfg["from_spore_mist"] = true
	cfg["autonomous_spread"] = true
	if is_moss_architecture():
		cfg["architecture_class"] = PlantGenome.ARCH_MOSS
	elif architecture_class == PlantGenome.ARCH_FERN:
		cfg["architecture_class"] = PlantGenome.ARCH_FERN
	cfg.erase("from_seed_bank")
	return cfg


func can_sporulate() -> bool:
	if not _is_spore_reproducer() or health < 0.55 or is_dying:
		return false
	if is_moss_architecture():
		return plant_age_s >= SPORE_MIST_MIN_AGE_S \
				and current_height >= maxi(2, max_height - 1)
	# Ferns: fertile only after sori appear on at least one old frond.
	for st in _leaf_states:
		if bool(st.get("fern_sori", false)):
			return true
	return false


func _tick_spore_mist(dt: float) -> void:
	if not _is_spore_reproducer():
		return
	_spore_mist_cooldown = maxf(0.0, _spore_mist_cooldown - dt)
	if _spore_mist_cooldown > 0.0 or not can_sporulate():
		return
	# Occasional puff once fertile — rate scaled by dt so coarse ticks stay honest.
	if randf() > clampf(dt * 0.04, 0.004, 0.12):
		return
	if _cast_spore():
		_spore_mist_cooldown = SPORE_MIST_COOLDOWN_S
		_seeds_cast_this_cycle += 1


func _spawn_visible_seed_drift(seed_pos: Vector3) -> void:
	var w: Node = _find_sim()
	if w == null:
		return
	var world: Node = w.get_parent()
	if world == null:
		return
	var start: Vector3 = global_position + Vector3(0, _get_stem_top() * 0.5, 0)
	var drift_vis := MeshInstance3D.new()
	drift_vis.mesh = VoxelMat.get_box(Vector3(0.05, 0.05, 0.05))
	drift_vis.material_override = VoxelMat.make_foliage(Color8(120, 90, 45))
	world.add_child(drift_vis)
	drift_vis.global_position = start
	var land: Vector3 = Vector3(seed_pos.x, float(world.get("SUBSTRATE_DEPTH")) + 0.08, seed_pos.z)
	var tw := world.create_tween()
	tw.tween_property(drift_vis, "global_position", land, randf_range(2.5, 4.5)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(drift_vis.queue_free)


func _flower() -> void:
	# Legacy single-voxel flower for backward compatibility.
	_begin_flowering()


# Clonal daughter rail (runners / plantlets / propagate) — parent genome only.
# spawn_seedling applies PlantGenome.mutate at fragment/plantlet σ (#362).
# Library / designer spawns keep no_mutate; sexual cast still uses get_seed_config.
func get_clonal_daughter_config() -> Dictionary:
	_ensure_plant_named()
	var my_key: String = ""
	var lib := AppServices.species_library()
	if lib != null and lib.has_method("make_species_key"):
		my_key = String(lib.make_species_key(get_plant_genome()))
	var cfg: Dictionary = PlantGenome.from_plant(self)
	cfg["palatability"] = _heritable_palatability
	cfg["parent_lineage"] = plant_name
	cfg["parent_keys"] = [my_key] if my_key != "" else []
	cfg["plant_name"] = ""
	cfg["script"] = (get_script() as Script).resource_path
	cfg["autonomous_spread"] = true
	if is_epiphyte and not is_moss_architecture():
		cfg["repro_mode"] = PlantGenome.REPRO_RHIZOME
		# Pin habit mirrors so a second enrich() cannot strip epi via
		# empty/erect growth_habit sports (#647 daughter honesty).
		cfg["is_epiphyte"] = true
		cfg["growth_habit"] = PlantGenome.HABIT_EPIPHYTE
	elif has_plantlets:
		cfg["repro_mode"] = PlantGenome.REPRO_PLANTLET
	else:
		cfg["repro_mode"] = PlantGenome.REPRO_FRAGMENT
	if species_id != "":
		cfg["species_id"] = species_id
	cfg.erase("no_mutate")
	return cfg


func get_seed_config() -> Dictionary:
	_ensure_plant_named()
	var my_key: String = ""
	var lib := AppServices.species_library()
	if lib != null and lib.has_method("make_species_key"):
		my_key = String(lib.make_species_key(get_plant_genome()))
	var base_g: Dictionary = PlantGenome.from_plant(self)
	# Acclimation changes the live plant's palatability, but selection starts
	# from the inherited value and is applied only to produced offspring.
	base_g["palatability"] = _heritable_palatability
	base_g["parent_lineage"] = plant_name
	base_g["parent_keys"] = [my_key] if my_key != "" else []
	base_g["plant_name"] = ""
	base_g["script"] = (get_script() as Script).resource_path
	var cfg: Dictionary = {}
	var partner: Plant = _find_pollination_partner()
	if partner != null:
		var partner_g: Dictionary = PlantGenome.from_plant(partner)
		partner_g["palatability"] = partner._heritable_palatability
		cfg = PlantGenome.outcross(base_g, partner_g,
			maxi(generation, partner.generation) + 1)
		cfg["script"] = (get_script() as Script).resource_path
		_pollination_cooldown_s = POLLINATION_COOLDOWN_S
		partner._pollination_cooldown_s = POLLINATION_COOLDOWN_S
	else:
		cfg = PlantGenome.duplicate_mutate(base_g, generation + 1)
	var selection_pressure: float = _lifetime_grazing_pressure
	if partner != null:
		selection_pressure = (_lifetime_grazing_pressure
			+ partner._lifetime_grazing_pressure) * 0.5
	cfg = PlantGenome.apply_grazing_selection(cfg, selection_pressure)
	var sim_n: Node = _find_sim()
	if sim_n != null:
		EvolutionPressure.apply_plant_seed_config(
			cfg, EvolutionPressure.sample_from_sim(sim_n, global_position))
	return cfg


func _find_pollination_partner() -> Plant:
	if _pollination_cooldown_s > 0.0:
		return null
	var sim_n: Node = _find_sim()
	if sim_n == null:
		return null
	var checked: int = 0
	var best: Plant = null
	var best_d2: float = POLLINATION_RADIUS * POLLINATION_RADIUS
	for candidate_v in SimGate.query_plants_in_radius(sim_n, global_position, POLLINATION_RADIUS):
		if not is_instance_valid(candidate_v) or not (candidate_v is Plant):
			continue
		var candidate: Plant = candidate_v
		if candidate == self or candidate.is_queued_for_deletion():
			continue
		if checked >= MAX_POLLINATION_CANDIDATES:
			break
		checked += 1
		if candidate.flower_stage != FlowerStage.MATURE \
				or not candidate._pollen_ready \
				or candidate._pollination_cooldown_s > 0.0:
			continue
		if not _flowers_compatible(candidate):
			continue
		var d2: float = global_position.distance_squared_to(candidate.global_position)
		if d2 <= best_d2:
			best_d2 = d2
			best = candidate
	return best


func _flowers_compatible(other: Plant) -> bool:
	if other == null or other.repro_mode != PlantGenome.REPRO_SEED:
		return false
	if species_id != "" and other.species_id != "":
		return species_id == other.species_id
	return leaf_form == other.leaf_form



# ---- Phyllotaxis ------------------------------------------------------------
#
# Every leaf used to be placed by `side = ±1` off `current_height % 2`, which
# put the whole plant into two opposing planes: from any angle it read as a
# flat stack of the same leaf, and two specimens of a species were identical.
# Real plants set each successive leaf at a species-typical divergence angle
# around the stem:
#
#   spiral / alternate  ~137.5°  the golden angle — most stem plants, swords
#   distichous           180°    two-ranked (Vallisneria, some cryptocorynes)
#   decussate / opposite  90°    opposite pairs rotating 90° per node (Ludwigia, Bacopa)
#   whorled            360/n     n leaves at one node (Rotala, Limnophila, Egeria)
#
# The divergence is what produces the packed, non-repeating rosette look, and
# because each plant also carries a per-individual phase offset, a clump of
# one species no longer lines up leaf-for-leaf.
const GOLDEN_ANGLE: float = 2.39996323  # 137.507° in radians

# Light heading in radians, refreshed by _phototropic_offset(). NAN until the
# first growth step resolves TankConfig (headless tests never do).
var _light_yaw_cache: float = NAN

# How far a leaf may twist off its divergence angle to face the lamp. Real
# plants do this at the petiole — it is what produces a "leaf mosaic", the
# non-overlapping tiling you see looking down on a shade plant. Kept well
# under half so the underlying arrangement still reads.
const LEAF_MOSAIC_BIAS: float = 0.3

const PHYLLO_SPIRAL: String = "spiral"
const PHYLLO_ALTERNATE: String = "alternate"
const PHYLLO_DISTICHOUS: String = "distichous"
const PHYLLO_DECUSSATE: String = "decussate"
const PHYLLO_OPPOSITE: String = "opposite"
const PHYLLO_WHORLED: String = "whorled"


# Genome / library may use the hobby names (alternate / opposite / whorled).
func _canonical_phyllotaxis(mode: String) -> String:
	match mode:
		PHYLLO_SPIRAL, PHYLLO_ALTERNATE, "alternate":
			return PHYLLO_SPIRAL
		PHYLLO_DECUSSATE, PHYLLO_OPPOSITE, "opposite":
			return PHYLLO_DECUSSATE
		PHYLLO_WHORLED, "whorled":
			return PHYLLO_WHORLED
		PHYLLO_DISTICHOUS, "distichous":
			return PHYLLO_DISTICHOUS
		_:
			return PHYLLO_SPIRAL


# How many blades emerge at this stem node (VISUAL_TRUTH #267 / PA-B02).
# Slot count follows the resolved arrangement; tip densification never
# inflates a true 3-whorl Rotala / H'ra past its genome whorl_count.
func _stem_leaf_slot_count(rel: float) -> int:
	if is_epiphyte or is_carpet or _is_rosette:
		return 1
	var n: int = 1
	match phyllotaxis:
		PHYLLO_DECUSSATE:
			n = 2
		PHYLLO_WHORLED:
			n = maxi(2, whorl_count)
		_:
			n = 1
	# VISUAL_TRUTH #268 — tip pack only when the genome asks for denser
	# whorls (count ≥ 4). Basal thinning stays soft for lance stems.
	if phyllotaxis == PHYLLO_WHORLED and leaf_form == "lance":
		if whorl_count >= 4 and rel > 0.68:
			n = mini(6, n + 1)
		elif rel < 0.22:
			n = maxi(2, n - 1)
	# PA-C03 / NATURALISM #16 — overtopped stems spend the node on height
	# (fewer leaf slots) until they clear the taller neighbor.
	var overtop: float = _overtop_shade_factor()
	if overtop > 0.35 and n > 1:
		n -= 1
		if overtop > 0.85 and n > 1 and phyllotaxis == PHYLLO_WHORLED:
			n -= 1
	return clampi(n, 1, 6)


# Stable 0..TAU phase so two plants of one species do not present the same
# leaf face. Derived from asymmetry_seed, so it survives save/load and is
# inherited-with-drift exactly like the rest of the genome.
func _phyllotaxis_phase() -> float:
	return float(asymmetry_seed % 3600) / 3600.0 * TAU


# Rosette crowns always fan by the golden angle in leaf-age order so dense
# crypt / sword crowns do not clump on a few radial spokes (VISUAL_TRUTH #279).
func _rosette_leaf_yaw(leaf_index: int, jitter_spread: float = 0.09) -> float:
	var yaw: float = _phyllotaxis_phase() + float(leaf_index) * GOLDEN_ANGLE \
		+ _node_jitter(leaf_index, jitter_spread)
	if is_nan(_light_yaw_cache):
		return yaw
	var bias: float = LEAF_MOSAIC_BIAS * (0.6 + 0.4 * _shade_leaf_factor())
	var delta: float = wrapf(_light_yaw_cache - yaw, -PI, PI)
	return yaw + delta * bias


# Yaw for the first leaf at node index `node`, in radians (stem height step).
func _phyllotaxis_base_yaw(node: int) -> float:
	var phase: float = _phyllotaxis_phase()
	match phyllotaxis:
		PHYLLO_DISTICHOUS:
			return phase + float(node % 2) * PI
		PHYLLO_DECUSSATE:
			@warning_ignore("integer_division")
			return phase + float(node / 2) * (PI * 0.5)
		PHYLLO_WHORLED:
			var n: int = maxi(2, whorl_count)
			return phase + float(node) * (TAU / float(n)) * 0.5
		_:
			return phase + float(node) * GOLDEN_ANGLE


func _phyllotaxis_yaw(node: int) -> float:
	return _phyllotaxis_base_yaw(node)


func _apply_leaf_light_bias(yaw: float) -> float:
	if is_nan(_light_yaw_cache):
		return yaw
	var bias: float = LEAF_MOSAIC_BIAS * (0.6 + 0.4 * _shade_leaf_factor())
	var delta: float = wrapf(_light_yaw_cache - yaw, -PI, PI)
	return yaw + delta * bias


func _stem_leaf_yaw_at_slot(node: int, slot: int, slot_count: int) -> float:
	var yaw: float = _phyllotaxis_base_yaw(node)
	if slot_count > 1:
		yaw += float(slot) * (TAU / float(slot_count))
	return _apply_leaf_light_bias(yaw + _node_jitter(node * 5 + slot, 0.09))


# Final leaf heading: the species' divergence angle, twisted part-way toward
# the light. Under a strongly side-lit tank the whole plant visibly turns to
# face the lamp without collapsing into a single plane.
func _leaf_yaw(node: int, jitter_spread: float = 0.09) -> float:
	return _apply_leaf_light_bias(
		_phyllotaxis_base_yaw(node) + _node_jitter(node, jitter_spread))


# Small deterministic per-node wobble. Perfect divergence angles read as
# machined; a couple of degrees of scatter is what makes it read as grown.
func _node_jitter(node: int, spread: float) -> float:
	var h: int = (asymmetry_seed ^ (node * 2654435761)) & 0x7FFFFFFF
	return (float(h % 2000) / 1000.0 - 1.0) * spread


# Set by the planter: a stem on the outside of a bunch leans away from it, so
# a bunch opens like a bouquet instead of standing as one column. Zero = the
# genome's own direction (below). lean_gain scales how far it leans.
var lean_override: Vector2 = Vector2.ZERO
var lean_gain: float = 1.0


# The direction this individual leans. The old fixed `sin(rel)` arc bent every
# plant along +X, so a row of stems all bowed the same way.
func _lean_dir() -> Vector2:
	if lean_override.length_squared() > 1e-4:
		return lean_override.normalized()
	var a: float = _phyllotaxis_phase()
	return Vector2(cos(a), sin(a))


# Lateral offset of the node at `rel` (0 = base, 1 = tip) along the lean.
func _stem_lean_offset(rel: float) -> Vector2:
	return _lean_dir() * (sin(rel * PI * 0.6) * sway_amplitude * 0.6 * lean_gain)


# ---- Light-driven leaf plasticity --------------------------------------------
#
# A shade leaf and a sun leaf of the same species are different organs: the
# shade leaf is larger, thinner and held closer to horizontal to catch what
# little light there is, the sun leaf is smaller and steeper. Because leaves
# are baked at growth time, a plant that spent its life under a taller
# neighbour keeps that record in its geometry — you can read a plant's light
# history off its silhouette.
func _shade_leaf_factor() -> float:
	# 0 = full light, 1 = deep shade.
	var lit: float = clampf(_light_avg / 0.48, 0.0, 1.0)
	if _shade_mult < 1.0:
		lit *= 0.6
	return clampf(1.0 - lit, 0.0, 1.0)


# Size multiplier: shade leaves run up to ~28% larger; sun leaves in a
# bright spot run up to ~16% smaller (and denser - see _light_internode_delta).
func _shade_size_mult() -> float:
	var shade: float = _shade_leaf_factor()
	var sun: float = _sun_leaf_factor(shade)
	return 1.0 + shade * 0.28 - sun * 0.16


# 0 below "full light" (the genome's reference), 1 in a hot spot under the lamp.
func _sun_leaf_factor(shade: float) -> float:
	return clampf((_light_avg - 0.62) / 0.3, 0.0, 1.0) * (1.0 - shade)


# Shade leaves are thinner (more translucent); baked into thickness once.
func _shade_thin_mult() -> float:
	return lerpf(1.0, 0.72, _shade_leaf_factor())


# Pitch in radians: shade leaves lie flatter to present more area upward.
func _shade_pitch() -> float:
	return -_shade_leaf_factor() * 0.42


# Leaf area along the stem. Real stems carry their largest leaves in the
# mid-canopy: the apex is still expanding and the base is shaded out by
# everything above it. A flat size for every node is one of the strongest
# "procedural" tells.
func _node_size_gradient(rel: float) -> float:
	# Peaks ~0.62 up the stem, tapering to 0.78x at the base and 0.72x at the tip.
	var t: float = clampf(rel, 0.0, 1.0)
	return lerpf(0.78, 1.0, smoothstep(0.0, 0.62, t)) \
		- smoothstep(0.62, 1.0, t) * 0.28


func _phototropic_offset() -> Vector2:
	# Kept as a thin alias so older call sites / smokes still compile; new
	# growth goes through _tropism_lateral_offset() (Naturalism #1).
	return _tropism_lateral_offset()


# Naturalism #1 — desire direction: lamp heading + up + local flow.
# PA-C05 / A25 — same vector; inputs enriched with genome weights, local
# irradiance gradient, and open-water / hardscape obstruction lean (#13).
func _refresh_tropism() -> void:
	var up_w: float = 0.72
	var light_w: float = 0.42
	var flow_w: float = 0.22
	var open_w: float = 0.28
	var light_dir: Vector3 = Vector3.ZERO
	var tc: Node = AppServices.tank_config()
	if tc != null:
		var yaw_rad: float = float(tc.light_yaw) * TAU
		_light_yaw_cache = yaw_rad
		# Lamp is above; lateral component points toward the light azimuth.
		light_dir = Vector3(sin(yaw_rad), 0.35, cos(yaw_rad)).normalized()
	var flow_dir: Vector3 = Vector3.ZERO
	var open_dir: Vector3 = Vector3.ZERO
	var local_light_dir: Vector3 = Vector3.ZERO
	# Plants live under World/Plants — get_parent() is a bare Node3D and will
	# trip SimGate's World.sample_flow contract. Resolve the real World.
	var w: Node = _world_node()
	var pos: Vector3 = _world_pos if _world_pos != Vector3.ZERO else global_position
	if w != null:
		flow_dir = SimGate.sample_flow(w, pos)
		if flow_dir.length_squared() > 1e-8:
			flow_dir = flow_dir.normalized()
		open_dir = _tropism_open_water_lean(w, pos)
		local_light_dir = _tropism_local_light_bias(w, pos, light_dir)
	# Shade-stressed plants lean harder into light; healthy plants stay upright.
	var shade: float = _shade_leaf_factor()
	light_w = lerpf(0.28, 0.55, shade)
	up_w = lerpf(0.82, 0.55, shade)
	# Species/genome gains (defaults 1.0 — identity).
	up_w *= clampf(tropism_up_w, 0.25, 2.0)
	light_w *= clampf(tropism_light_w, 0.25, 2.0)
	flow_w *= clampf(tropism_flow_w, 0.25, 2.0)
	if local_light_dir.length_squared() > 1e-8:
		light_dir = (light_dir + local_light_dir * 0.85).normalized()
		light_w = maxf(light_w, lerpf(light_w, 0.62, shade * 0.5 + 0.25))
	# Near walls/hardscape, lean into free volume (#13); mild contact bias (#166).
	if open_dir.length_squared() > 1e-8:
		open_w = lerpf(0.18, 0.38, clampf(open_dir.length(), 0.0, 1.0))
		open_dir = open_dir.normalized()
	else:
		open_w = 0.0
	var desire: Vector3 = Vector3.UP * up_w + light_dir * light_w \
		+ flow_dir * flow_w + open_dir * open_w
	if desire.length_squared() < 1e-8:
		desire = Vector3.UP
	_tropism = desire.normalized()


# NATURALISM #13 — bias desire away from glass / hardscape into open water.
func _tropism_open_water_lean(w: Node, pos: Vector3) -> Vector3:
	var lean := Vector3.ZERO
	if w == null:
		return lean
	if w.has_method("tank_lateral_boundary_info"):
		var info: Dictionary = w.tank_lateral_boundary_info(pos, 0.12)
		var clearance: float = float(info.get("clearance", 99.0))
		var inward: Vector3 = info.get("inward", Vector3.ZERO) as Vector3
		# Within ~1.5 m of a wall, lean into the interior.
		var wall_prox: float = clampf(1.0 - clearance / 1.5, 0.0, 1.0)
		if wall_prox > 0.02 and inward.length_squared() > 1e-8:
			lean += Vector3(inward.x, 0.0, inward.z).normalized() * wall_prox
	# Hardscape / cover gradient: step toward lower cover (open volume).
	if w.has_method("habitat_profile_at"):
		var here: Dictionary = w.habitat_profile_at(pos)
		var cover0: float = float(here.get("cover", 0.0))
		var edge0: float = float(here.get("edge", 0.0))
		var step: float = 0.55
		var dirs: Array[Vector3] = [
			Vector3(step, 0.0, 0.0), Vector3(-step, 0.0, 0.0),
			Vector3(0.0, 0.0, step), Vector3(0.0, 0.0, -step),
		]
		var grad := Vector3.ZERO
		for d in dirs:
			var sample: Dictionary = w.habitat_profile_at(pos + d)
			var c: float = float(sample.get("cover", cover0))
			# Positive when neighbor is more open than here → lean that way.
			grad += d.normalized() * (cover0 - c)
		if grad.length_squared() > 1e-8:
			# Stronger when sitting in cover or near an edge.
			var strength: float = clampf(cover0 * 1.1 + edge0 * 0.35, 0.0, 1.0)
			lean += grad.normalized() * strength
	if lean.length_squared() < 1e-8:
		return Vector3.ZERO
	return lean.limit_length(1.0)


# Local irradiance samples — tip leans toward brighter water when the lamp
# field / hardscape shadow makes a real gradient (PA-C05 / I25.a).
func _tropism_local_light_bias(w: Node, pos: Vector3, lamp_dir: Vector3) -> Vector3:
	if w == null:
		return Vector3.ZERO
	var tip: Vector3 = pos + Vector3(0.0, maxf(0.2, float(current_height) * VOXEL_SIZE * 0.55), 0.0)
	var base_I: float = SimGate.irradiance_at(w, tip, -1.0)
	if base_I < 0.0:
		return Vector3.ZERO
	var step: float = 0.45
	var dirs: Array[Vector3] = [
		Vector3(step, 0.0, 0.0), Vector3(-step, 0.0, 0.0),
		Vector3(0.0, 0.0, step), Vector3(0.0, 0.0, -step),
	]
	if lamp_dir.length_squared() > 1e-8:
		var lat: Vector3 = Vector3(lamp_dir.x, 0.0, lamp_dir.z)
		if lat.length_squared() > 1e-8:
			dirs.append(lat.normalized() * step)
	var bias := Vector3.ZERO
	for d in dirs:
		var I: float = SimGate.irradiance_at(w, tip + d, base_I)
		var delta: float = I - base_I
		if delta > 0.01:
			bias += d.normalized() * delta
	if bias.length_squared() < 1e-8:
		return Vector3.ZERO
	return bias.normalized()


func _tropism_lateral_offset() -> Vector2:
	if _tropism.length_squared() < 1e-8:
		_refresh_tropism()
	# Strength grows with height — tips reach harder than the base.
	var height_factor: float = float(current_height) / float(maxi(1, max_height))
	var bias: float = 0.045 * height_factor * (0.7 + 0.5 * _shade_leaf_factor())
	return Vector2(_tropism.x, _tropism.z) * bias


func _get_stem_top() -> float:
	if _is_rosette:
		# Tallest leaf of the crown, not a stack of every leaf.
		return float(leaf_length) * VOXEL_SIZE * 0.95 + VOXEL_SIZE * 0.5
	var factor := 1.0
	if leaf_form == "paddle":
		factor = 0.9
	elif leaf_form == "lance":
		factor = 0.85
	return current_height * VOXEL_SIZE * factor + _internode_extension_y


# Quick world-space height of the top voxel (for fish to target nibbling).
func top_world_y() -> float:
	return global_position.y + _get_stem_top()


# ---- Stem skeleton (PlantSkeleton) ------------------------------------------
#
# Base-Plant stem species grow as an articulated chain. The skeleton decides
# lateral node placement, which axillary buds break, how the stem trails on
# the surface and how far the grown stem bows toward the lamp. Geometry is
# still the same baked voxels, so biomass and nutrient uptake are unchanged
# (trailing internodes add to biomass as the tissue they are).

const STEM_SKELETON_FORMS: Array[String] = [
	"lance", "pinnate", "fingered", "downy", "oval", "cordate", "column"]
const ROSETTE_RUNNER_FORMS: Array[String] = ["paddle", "spade", "lobed"]


func _compute_uses_stem_skeleton() -> bool:
	# PA-B09 — moss/fern architecture never rides PlantSkeleton (pads / rhizomes).
	if architecture_class == PlantGenome.ARCH_MOSS \
			or architecture_class == PlantGenome.ARCH_FERN:
		return false
	if _save_kind() != "plant" or is_epiphyte or is_carpet:
		return false
	# Rosette habit wins even for lance / oval STEM_SKELETON_FORMS.
	if _is_rosette:
		return false
	if whorled_leaves or STEM_SKELETON_FORMS.has(leaf_form):
		return true
	# W1-003 — erect stem with paddle/spade/lobed still uses the skeleton
	# (library stem guild kept those forms for blade shape, not habit).
	return growth_habit == PlantGenome.HABIT_ERECT \
			and ROSETTE_RUNNER_FORMS.has(leaf_form)


func is_moss_architecture() -> bool:
	return architecture_class == PlantGenome.ARCH_MOSS


func uses_stem_skeleton() -> bool:
	return _is_stem_skeleton


func is_rosette() -> bool:
	return _is_rosette


# Crypt / sword basal crown (PA-B03 / A37.1). Prefer growth_habit from enrich;
# species_id / leaf_form remain category + legacy fallbacks.
func _resolve_is_rosette() -> bool:
	if _save_kind() != "plant" or is_epiphyte or is_carpet:
		return false
	# W1-003 / QUEUE P3 — explicit erect/ribbon/creeping beats paddle/spade/lobed.
	if growth_habit == PlantGenome.HABIT_ERECT \
			or growth_habit == PlantGenome.HABIT_RIBBON \
			or growth_habit == PlantGenome.HABIT_CREEPING \
			or growth_habit == PlantGenome.HABIT_WEEPING:
		return false
	if growth_habit == PlantGenome.HABIT_ROSETTE:
		return true
	var sid: String = species_id.to_lower()
	if sid.begins_with("crypt"):
		return true
	if sid.begins_with("echinodorus") or sid == "amazon_sword" \
			or sid.contains("sword"):
		return true
	return ROSETTE_RUNNER_FORMS.has(leaf_form)


func _rosette_runner_form() -> bool:
	# Guild runners follow habit, not paddle-only leaf_form (A37.1 / A37.3).
	# Swords with has_plantlets keep the plantlet path; crypts stay runner.
	return _is_rosette and not has_plantlets


# Per-node height factor (x) and bias (y) used by the voxel builder that will
# place this node, so the skeleton's node sits exactly on the built stem.
func _skeleton_node_y_base() -> Vector2:
	match leaf_form:
		"lance":
			return Vector2(0.85, 0.5)
		"column":
			return Vector2(1.0, 0.5)
		_:
			return Vector2(0.85, 0.4)


# Places the next node and returns the photo_offset the builders expect
# (they add their own lean back on top, so subtract it here).
func _place_skeleton_node(rel: float) -> Vector2:
	var yb: Vector2 = _skeleton_node_y_base()
	# Nominal base (gene=1) — heritable×light spacing rides on
	# `_internode_extension_y` so replay can recover extension from saved Y.
	var base_y: float = float(current_height) * VOXEL_SIZE * yb.x + VOXEL_SIZE * yb.y
	var replay: Variant = skeleton.peek_replay()
	if replay is Vector3:
		_internode_extension_y = (replay as Vector3).y - base_y
	var shade: float = _shade_leaf_factor()
	var lean_k: float = 1.0 if leaf_form in ["lance", "column"] else 0.92
	var lean: Vector2 = _stem_lean_offset(rel) * lean_k
	# PA-C01 — grow_internode length is gene × light at placement (#3/#31).
	var step: float = VOXEL_SIZE * yb.x * _internode_placement_mult()
	var lat: Vector2 = skeleton.grow_internode(
		_tropism, step, lerpf(0.10, 0.22, shade),
		lerpf(PlantSkeleton.MAX_TILT_BRIGHT, PlantSkeleton.MAX_TILT_SHADE, shade),
		_plant_lateral_reach() * 1.3, base_y + _internode_extension_y, _t,
		_lean_dir() * sway_amplitude * 0.35)
	return lat - lean


# Heritable internode multiplier (PlantGenome.internode_len). Default 1.0.
func _internode_gene() -> float:
	return clampf(internode_len, 0.0, 4.0)


func _internode_form_factor() -> float:
	if _is_stem_skeleton:
		return _skeleton_node_y_base().x
	return 1.0


# Gene × placement-time light plasticity for grow_internode length.
# etiolation_sensitivity 0 → gene only (legacy silhouettes unchanged at 1.0).
func _internode_placement_mult() -> float:
	var gene: float = _internode_gene()
	if etiolation_sensitivity <= 0.0:
		return gene
	var etio: float = _current_etiolation()
	var sun: float = _sun_leaf_factor(_shade_leaf_factor())
	var light_k: float = 1.0 + 0.25 * etio - 0.08 * sun * etiolation_sensitivity
	return gene * clampf(light_k, 0.55, 1.75)


# Bright light compacts internodes into a dense, bushy stem (shade stretch is
# the existing etiolation term). Gated on the same genome trait, so legacy
# genomes (sensitivity 0) keep their exact spacing. Scales with internode_len
# so compact/wispy genes keep proportional sun response (PA-C01).
func _light_internode_delta() -> float:
	if etiolation_sensitivity <= 0.0:
		return 0.0
	var sun: float = _sun_leaf_factor(_shade_leaf_factor())
	return -VOXEL_SIZE * 0.10 * sun * etiolation_sensitivity * _internode_gene()


# PA-C03 / NATURALISM #16 — neighbor overtop only (taller plant in
# SHADE_RADIUS). Ambient light scarcity is etiolation; this is competition.
func _overtop_shade_factor() -> float:
	if _shade_mult >= 0.999:
		return 0.0
	var span: float = maxf(1.0 - SHADE_PENALTY, 0.05)
	return clampf((1.0 - _shade_mult) / span, 0.0, 1.0)


# Longer internodes while racing a taller neighbor. Scales with genome
# internode_len (identity 1.0). Does not touch soft-min rate.
func _overtop_internode_delta() -> float:
	var overtop: float = _overtop_shade_factor()
	if overtop <= 0.0:
		return 0.0
	# Floor so zero-gene stems still race; compose with PA-C01 gene helper.
	var gene: float = maxf(_internode_gene(), 0.35)
	return VOXEL_SIZE * 0.14 * overtop * gene


# Effective nutrient cue for axillary release: genome branch_prob (#12)
# raises lateral spend when the plant is fed. Default 0.0 is zero-effect.
func _branch_nutrient_drive(nutrient: float) -> float:
	var n: float = clampf(nutrient, 0.0, 1.0)
	if branch_prob <= 0.0:
		return n
	return clampf(n + branch_prob * n * 0.5, 0.0, 1.0)


# PA-C06 / NATURALISM #5 — genome ls_angle ±15% keyed by asymmetry_seed + node
# so no two branchings match. Degrees from vertical (BranchPlant tilt contract).
func _branch_takeoff_deg(node_idx: int) -> float:
	var base: float = clampf(ls_angle, 15.0, 55.0)
	var h: int = (asymmetry_seed ^ ((node_idx + 911) * 2654435761)) & 0x7FFFFFFF
	var u: float = float(h % 2000) / 1000.0 - 1.0  # -1..1
	return clampf(base * (1.0 + u * 0.15), 10.0, 70.0)


# PA-C06 / NATURALISM #18 — second-order fork chance. Strict decay with depth;
# default branch_prob=0 is zero-effect (no recursive stubs on legacy stems).
func _second_order_branch_chance(depth: int) -> float:
	var cap: int = maxi(0, ls_depth)
	if cap <= 0 or depth >= cap or branch_prob <= 0.0:
		return 0.0
	var remain: float = float(cap - depth) / float(cap)
	return clampf(branch_prob * pow(0.55, float(depth)) * remain, 0.0, 1.0)


func _maybe_release_axillary_bud(roll: float) -> int:
	var nutrient: float = clampf(float(_growth_diag.get("nutrient_mult", 0.5)), 0.0, 1.0)
	nutrient = _branch_nutrient_drive(nutrient)
	# Overtopped stems suppress laterals (height race); ambient shade already
	# damps pick_released_bud — push harder when neighbor shade is the cause.
	var shade: float = maxf(_shade_leaf_factor(), _overtop_shade_factor())
	# Legacy genomes (dominance 0) keep the soft floor so canopy trailing
	# still bushifies; opted-in species use their true dominance + the
	# polar auxin_at_node gate (PA-B01 / #4).
	var strength: float = auxin_dominance if auxin_dominance > 0.0 else 0.45
	var bud: int = skeleton.pick_released_bud(
		strength, nutrient, shade, roll,
		_auxin_by_node, _lateral_auxin_gate())
	if bud >= 0 and _pending_axillary.size() < MAX_PENDING_TRIM_NODES:
		_pending_axillary.append(bud)
	return bud


# A lateral shoot breaking from the axil at `node_idx`: it leaves on the
# node's leaf heading at genome ls_angle (PA-C06 / #5), then curves upward
# (negative gravitropism) and ends in a small leaf of the species' own form.
# `order` is the branch generation (0 = primary axillary); deeper orders are
# shorter and gated by ls_depth × decaying branch_prob (#18).
func _grow_axillary_shoot(ramp: Array, node_idx: int, order: int = 0,
		base_override: Variant = null) -> void:
	var base: Vector3 = skeleton.node_pos[node_idx] if base_override == null \
		else (base_override as Vector3)
	var yaw_key: int = node_idx + 31 + order * 97
	var theta: float = _leaf_yaw(node_idx) + _node_jitter(yaw_key, 0.35) \
		+ float(order) * 0.55
	# Basis(UP, theta) maps local +X to (cos, 0, -sin): the leaf's heading.
	var out := Vector3(cos(theta), 0.0, -sin(theta))
	var stem_color: Color = ramp[clampi(2, 0, ramp.size() - 1)]
	var takeoff: float = deg_to_rad(_branch_takeoff_deg(node_idx + order * 17))
	# Higher-order forks start a little flatter, then still curve upright.
	var start_ang: float = takeoff * lerpf(1.0, 1.15, clampf(float(order) * 0.35, 0.0, 1.0))
	var end_ang: float = takeoff * 0.28
	var seg_n: int = maxi(2, (3 + (1 if randf() < 0.5 else 0)) - order)
	var p: Vector3 = base
	for j in seg_n:
		var t: float = float(j) / float(maxi(1, seg_n - 1))
		var ang: float = lerpf(start_ang, end_ang, t)
		var d := Vector3(out.x * sin(ang), cos(ang), out.z * sin(ang))
		p += d * VOXEL_SIZE * (0.55 if order == 0 else 0.42)
		var mi := MeshInstance3D.new()
		var thick: float = lerpf(0.32, 0.22, t) * (1.0 if order == 0 else 0.85)
		mi.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * thick, VOXEL_SIZE * 0.6, VOXEL_SIZE * thick))
		mi.material_override = VoxelMat.make_foliage(stem_color)
		mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())),
			_clamp_growth_offset(p))
		_register_stem_voxel(mi)
		_aux_handles[voxels[voxels.size() - 1]] = true
	var template: Array = _small_leaf_template(node_idx)
	var tip := _clamp_growth_offset(p + Vector3(0.0, VOXEL_SIZE * 0.2, 0.0))
	if not template.is_empty():
		var leaf_scale: float = 0.62 * (1.0 if order == 0 else 0.78)
		var xf := Transform3D(Basis(Vector3.UP, theta).scaled(Vector3.ONE * leaf_scale), tip)
		_leaf_groups.append(_bake_leaf_template(xf, template, ramp, 0.0, _leaf_mods()))
	else:
		var tip_node := Node3D.new()
		tip_node.position = tip
		tip_node.rotation.y = theta
		var leaf_color: Color = ramp[clampi(ramp.size() - 2, 0, ramp.size() - 1)]
		var tip_voxels: Array = []
		for k in 3:
			var lv := MeshInstance3D.new()
			lv.mesh = VoxelMat.get_box(Vector3(
				VOXEL_SIZE * 0.32, VOXEL_SIZE * 0.22, VOXEL_SIZE * 0.32))
			lv.material_override = VoxelMat.make_foliage(leaf_color.lightened(0.04 * float(k)))
			lv.position = Vector3(VOXEL_SIZE * 0.18 * float(k), VOXEL_SIZE * 0.18 * float(k), 0.0)
			tip_voxels.append(lv)
		_leaf_groups.append(_bake_leaf(tip_node, tip_voxels))
		tip_node.free()
	_leaf_ages.append(_t)
	_register_leaf_age(_t)
	# Second-order: tip fork when genome opts into branching (#18).
	var next_order: int = order + 1
	if next_order < maxi(0, ls_depth) \
			and _aux_handles.size() < PlantSkeleton.SIDE_SHOOT_CAP * 4 \
			and randf() < _second_order_branch_chance(next_order):
		_grow_axillary_shoot(ramp, node_idx, next_order, tip)


func _small_leaf_template(node_idx: int) -> Array:
	match leaf_form:
		"lance":
			return LeafShapes.get_leaf_template("lance", {"pair_index": node_idx, "rise": 1})
		"oval", "lobed", "spade":
			return LeafShapes.get_leaf_template(leaf_form, {"length": 3})
		"pinnate":
			var pin_kind: String = "bolbitis" if _is_bolbitis_species() else "pinnate"
			return LeafShapes.get_leaf_template(pin_kind, {"length": 3, "quilted": quilted})
		"fingered":
			return LeafShapes.get_leaf_template("fingered",
				{"length": 4, "fingers": 2, "quilted": quilted})
		"cordate":
			return LeafShapes.get_leaf_template("cordate",
				{"quilted": quilted, "wavy": wavy_edges})
	return []


func _trail_max() -> int:
	@warning_ignore("integer_division")
	return clampi(max_height / 7, 2, PlantSkeleton.TRAIL_MAX_NODES)


func _alive_trail_count() -> int:
	var n: int = 0
	for h in _trail_handles:
		if h != null and (h as VoxelBatch.Handle).alive:
			n += 1
	return n


# Canopy growth for stem plants: the apex that met the waterline turns and
# runs along it; once the run is full, apical dominance is gone and lower
# buds break into side shoots (the bushy crown of an untrimmed stem).
func _tick_trailing(dt: float, growth_nutrient: float, substrate: SubstrateGrid) -> void:
	if not _is_stem_skeleton or life_phase != LifePhase.CANOPY or surface_pooling \
			or is_dying or not emergent_growth or _melt_active:
		return
	_trail_progress += growth_rate * 0.4 * clampf(0.3 + 0.7 * growth_nutrient, 0.0, 1.0) \
		* clampf(health, 0.0, 1.0) * dt
	if _trail_progress < 1.0:
		return
	_trail_progress = 0.0
	if _starch < 0.06 or not _try_consume_growth_budget():
		return
	var grew: bool = false
	if skeleton.trail_count() < _trail_max():
		grew = _grow_trailing_internode()
	else:
		var bud: int = _maybe_release_axillary_bud(randf())
		if bud >= 0:
			_pending_axillary.erase(bud)
			var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
			_grow_axillary_shoot(ramp, bud)
			grew = true
	if grew:
		_starch = maxf(0.0, _starch - 0.05)
		if substrate != null and not is_epiphyte:
			substrate.consume_root_uptake(get_instance_id(), _world_pos, nutrient_demand)


func _grow_trailing_internode() -> bool:
	if skeleton.node_count() == 0:
		return false
	var surface_local_y: float = water_surface_y - global_position.y - VOXEL_SIZE * 0.35
	var fallback: Vector2 = _lean_dir()
	if not is_nan(_light_yaw_cache):
		fallback = Vector2(sin(_light_yaw_cache), cos(_light_yaw_cache))
	var prev: Vector3 = skeleton.apex_pos()
	var pos: Vector3 = skeleton.grow_trail_node(surface_local_y, VOXEL_SIZE * 0.8, _t, fallback)
	pos = _clamp_growth_offset(pos, VOXEL_SIZE * 0.5)
	skeleton.node_pos[skeleton.node_count() - 1] = pos
	var seg: Vector3 = pos - prev
	seg.y = 0.0
	var yaw: float = atan2(-seg.z, seg.x) if seg.length_squared() > 1e-6 else 0.0
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.9, VOXEL_SIZE * 0.32, VOXEL_SIZE * 0.32))
	mi.material_override = VoxelMat.make_foliage((ramp[2] as Color).darkened(0.05))
	mi.transform = Transform3D(Basis(Vector3.UP, yaw),
		Vector3((prev.x + pos.x) * 0.5, pos.y, (prev.z + pos.z) * 0.5))
	_register_stem_voxel(mi)
	var handle: VoxelBatch.Handle = voxels[voxels.size() - 1]
	_aux_handles[handle] = true
	_trail_handles.append(handle)
	var template: Array = _small_leaf_template(skeleton.node_count())
	if not template.is_empty():
		var xf := Transform3D(Basis(Vector3.UP, _leaf_yaw(skeleton.node_count()))
			.scaled(Vector3.ONE * 0.9), pos)
		_leaf_groups.append(_bake_leaf_template(xf, template, ramp, 0.0, _leaf_mods()))
		_leaf_ages.append(_t)
		_register_leaf_age(_t)
	return true


# After tissue loss: drop eaten/trimmed nodes, release the buds under the cut
# (two shoots from a pinched stem) and let a cut-back canopy stem grow again.
func _sync_skeleton_after_loss() -> void:
	var stem_top: float = -INF
	for h in voxels:
		if h != null and h.alive and not _aux_handles.has(h):
			stem_top = maxf(stem_top, h.local_pos.y)
	if stem_top == -INF:
		for group in _leaf_groups:
			for h in group:
				if h != null and (h as VoxelBatch.Handle).alive:
					stem_top = maxf(stem_top, (h as VoxelBatch.Handle).local_pos.y)
	if stem_top == -INF:
		stem_top = 0.0
	var alive_trail: int = _alive_trail_count()
	var removed: int = skeleton.truncate(stem_top + VOXEL_SIZE * 0.45, alive_trail)
	if removed <= 0:
		return
	var kept: Array = []
	for h in _trail_handles:
		if h != null and (h as VoxelBatch.Handle).alive:
			kept.append(h)
	_trail_handles = kept
	if is_dying:
		return
	# Buds queued on nodes that this loss removed are gone with them.
	var live_pending: Array[int] = []
	for b in _pending_axillary:
		if b < skeleton.node_count():
			live_pending.append(b)
	_pending_axillary = live_pending
	# PA-B01 / #4 — tip loss collapses polar auxin so released buds are not
	# re-suppressed by a stale apex profile (nibble already did this; trim
	# and decay enter through this sync).
	_rebuild_auxin_profile(false)
	for bud in skeleton.release_buds_below_cut(2):
		if _pending_axillary.size() < MAX_PENDING_TRIM_NODES:
			_pending_axillary.append(bud)
	if life_phase == LifePhase.CANOPY and not has_flower:
		_reconcile_life_phase_from_geometry()


func _restore_skeleton_extras(saved: Variant) -> void:
	if not _is_stem_skeleton:
		skeleton.end_replay()
		return
	var ramp: Array = ramp_override if ramp_override.size() == 6 else PLANT_RAMP
	for _i in skeleton.replay_trail_count():
		if not _grow_trailing_internode():
			break
	for node_i in PlantSkeleton.saved_shoots(saved):
		if skeleton.release_bud_at(node_i):
			_grow_axillary_shoot(ramp, node_i)
	skeleton.end_replay()


# Height the chain is measured over: the built stem, or for strap blades the
# span their flex weights were normalised to (see _leaf_flex_weight).
func _chain_height() -> float:
	if _is_stem_skeleton:
		return maxf(_get_stem_top(), 0.0)
	var span: float = float(maxi(max_height, leaf_length)) * VOXEL_SIZE
	return clampf(span, 0.0, maxf(water_surface_y - global_position.y, VOXEL_SIZE))


func _live_leaf_count() -> int:
	var n: int = 0
	for group in _leaf_groups:
		for h in group:
			if h != null and (h as VoxelBatch.Handle).alive:
				n += 1
				break
	return n


# Crypt / sword crown: every leaf rises from the same basal point, set round
# it by the golden angle; the crown lifts only slightly as it ages.
func _rosette_crown_pos() -> Vector3:
	var n: int = current_height
	var j := Vector3(_node_jitter(n, VOXEL_SIZE * 0.12), 0.0,
		_node_jitter(n + 7919, VOXEL_SIZE * 0.12))
	return _clamp_growth_offset(j + Vector3(0.0,
		VOXEL_SIZE * (0.3 + 0.03 * float(mini(n, 8))), 0.0))


# First (outer) leaves splay wide; later inner leaves stand up. Shade lays
# the whole crown flatter.
func _rosette_pitch() -> float:
	var k: float = clampf(float(current_height) / 10.0, 0.0, 1.0)
	return -lerpf(0.95, 0.28, k) + _shade_pitch() * 0.6


# Juvenile leaves are short; a mature crown puts up full-length leaves.
func _rosette_leaf_scale() -> float:
	return lerpf(0.6, 1.08, clampf(float(current_height) / 8.0, 0.0, 1.0))


func _stem_stiffness() -> float:
	var s: float = clampf(plant_age_s / 900.0, 0.0, 0.55)
	if life_phase == LifePhase.SENESCENT or is_dying:
		s += 0.3
	return clampf(s, 0.0, 1.0)


func _local_flow_at(pos: Vector3) -> Vector3:
	var sim_v: Node = _find_sim()
	if sim_v == null:
		return Vector3.ZERO
	var w: Node = _world_node(sim_v)
	return SimGate.sample_flow(w, pos)


# Low-rate skeleton update (tropism cadence, ~2 Hz): phototropic bow, local
# flow lean, and an occasional refresh of the height-dependent sway params.
func _tick_skeleton_motion(step_s: float) -> void:
	if not _chain_motion or (voxels.is_empty() and _leaf_groups.is_empty()):
		return
	var stem_h: float = _chain_height()
	var light_xz := Vector2.ZERO
	# Strap blades do not bow to the lamp; stems do.
	if _is_stem_skeleton and not is_nan(_light_yaw_cache):
		light_xz = Vector2(sin(_light_yaw_cache), cos(_light_yaw_cache))
	skeleton.step_bend(
		PlantSkeleton.phototropic_target(light_xz, _shade_leaf_factor(), stem_h), step_s, stem_h)
	var flow: Vector3 = _local_flow_at(global_position + Vector3(0.0, stem_h * 0.6, 0.0))
	var chain: Dictionary = PlantSkeleton.chain_sway(stem_h, _stem_stiffness(), flow, sway_amplitude)
	_flow_lean = chain["flow_lean"]
	_skeleton_motion_ticks += 1
	if _skeleton_motion_ticks % 20 == 0:
		_apply_sway_personality()


# World-space rest pose for the chain shader: bow + flow lean + fish brush.
# Pushed only when it moves, so a settled plant costs one compare a tick.
func _push_chain_bend() -> void:
	if not _chain_motion:
		return
	var stem_h: float = _chain_height()
	var total: Vector2 = skeleton.rest_bend + _flow_lean + _brush_bend * stem_h * 0.10
	total = total.limit_length(minf(stem_h * 0.16, 2.0))
	if _chain_bend_pushed.is_finite() and total.distance_squared_to(_chain_bend_pushed) < 0.000009:
		return
	_chain_bend_pushed = total
	for m in [_foliage_mat, _stem_mat, _senescence_mat]:
		if m != null:
			(m as ShaderMaterial).set_shader_parameter("chain_bend", total)


# CPU mirror of the shader's rest pose, for rigid children (the bloom).
func _chain_offset_local(local_y: float) -> Vector3:
	if not _chain_motion or not _chain_bend_pushed.is_finite():
		return Vector3.ZERO
	var s: float = _leaf_flex_weight(local_y)
	var shape: float = s * s * (3.0 - s) * 0.5
	var w := Vector3(_chain_bend_pushed.x, 0.0, _chain_bend_pushed.y) * shape
	return global_transform.basis.inverse() * w


func _leaf_mature_end(idx: int) -> float:
	# Stress and health shorten mature life — starving plants turn over faster.
	var life_scale: float = lerpf(0.55, 1.0, clampf(_health_smooth, 0.0, 1.0))
	return LEAF_EXPAND_S + LEAF_MATURE_S * life_scale * _lower_leaf_shade_life(idx)


# Lower leaves on a shaded (or self-shading, tall) stem yellow and drop
# early — the bare lower stem of a stem plant under a canopy.
func _lower_leaf_shade_life(idx: int) -> float:
	if not _is_stem_skeleton:
		return 1.0
	var n: int = _leaf_states.size()
	if n < 6:
		return 1.0
	var canopy_pos: float = float(idx) / float(n - 1)
	var self_shade: float = clampf(float(n - 8) / 16.0, 0.0, 1.0)
	var shade: float = maxf(_shade_leaf_factor(), self_shade * 0.7)
	var low: float = 1.0 - smoothstep(0.0, 0.35, canopy_pos)
	return lerpf(1.0, 0.4, low * shade)


func _pose_unfurling_leaf(idx: int, youth: float) -> void:
	if idx < 0 or idx >= _leaf_groups.size() or idx >= _leaf_states.size():
		return
	var st: Dictionary = _leaf_states[idx]
	var grp: Array = _leaf_groups[idx]
	if not st.has("open_xforms"):
		var saved: Array = []
		for hv in grp:
			var open_h: VoxelBatch.Handle = hv
			saved.append(open_h.transform if open_h != null else Transform3D.IDENTITY)
		st.open_xforms = saved
	var saved_x: Array = st.open_xforms
	var roll: float = clampf(youth, 0.0, 1.0)
	for i in mini(grp.size(), saved_x.size()):
		var h: VoxelBatch.Handle = grp[i]
		if h == null or not h.alive:
			continue
		var open: Transform3D = saved_x[i]
		if roll < 0.02:
			h.set_transform(open)
			continue
		var posed := open
		posed.basis = open.basis.scaled(Vector3(lerpf(1.0, 0.28, roll), lerpf(1.0, 0.42, roll), 1.0))
		var axis: Vector3 = posed.basis.x
		if axis.length_squared() > 0.0001:
			posed.basis = posed.basis.rotated(axis.normalized(), deg_to_rad(-40.0) * roll)
		h.set_transform(posed)


func _speckle_oldest_leaf(idx: int, st: Dictionary) -> void:
	if idx < 0 or idx >= _leaf_groups.size():
		return
	st.old_speckled = true
	var n: int = 0
	for hv in _leaf_groups[idx]:
		var h: VoxelBatch.Handle = hv
		if h == null or not h.alive:
			continue
		var aged: Color = h.base_color.darkened(0.2)
		if n % 5 == 0:
			aged = aged.lerp(Color(0.28, 0.38, 0.16), 0.6)
		h.set_color(aged)
		n += 1


# VISUAL_TRUTH #292 — flat brighter cut cap on the trimmed stem top.
func _apply_stem_cut_plane(tip: VoxelBatch.Handle) -> void:
	if tip == null or not tip.alive:
		return
	var origin: Vector3 = tip.transform.origin
	var cap := Transform3D(
		Basis.from_scale(Vector3(VOXEL_SIZE * 0.44, VOXEL_SIZE * 0.20, VOXEL_SIZE * 0.44)),
		origin + Vector3(0.0, VOXEL_SIZE * 0.30, 0.0))
	tip.set_transform(cap)
	var interior: Color = tip.base_color.lightened(0.38).lerp(Color(0.84, 0.78, 0.58), 0.42)
	tip.base_color = interior
	tip.set_color(interior)


func _place_trim_scar(at: Vector3) -> void:
	var scar_size := Vector3(VOXEL_SIZE * 0.36, VOXEL_SIZE * 0.07, VOXEL_SIZE * 0.36)
	var handle: VoxelBatch.Handle = _ensure_stem_batch().add(
		Transform3D(Basis.from_scale(scar_size), at), Color(0.9, 0.86, 0.68))
	_trim_scars.append({"handle": handle, "age": 0.0})


var _dust_left: float = 0.0
var _dust_on: bool = false


func note_dust_settle() -> void:
	_dust_left = 10.0
	if _dust_on:
		return
	_dust_on = true
	_set_leaf_dust(true)


func _tick_leaf_dust(dt: float) -> void:
	if _dust_left <= 0.0:
		return
	_dust_left = maxf(0.0, _dust_left - dt)
	if _dust_left <= 0.0 and _dust_on:
		_dust_on = false
		_set_leaf_dust(false)


func _set_leaf_dust(on: bool) -> void:
	var n: int = 0
	for h in voxels:
		if n >= 10:
			break
		if h == null or not h.alive:
			continue
		h.set_color(h.base_color.darkened(0.16) if on else h.base_color)
		n += 1


func _tick_trim_scars(dt: float) -> void:
	var pale := Color(0.9, 0.86, 0.68)
	var healed := Color(0.26, 0.38, 0.2)
	for i in range(_trim_scars.size() - 1, -1, -1):
		var scar: Dictionary = _trim_scars[i]
		scar.age = float(scar.get("age", 0.0)) + dt
		var k: float = clampf(float(scar.age) / 8.0, 0.0, 1.0)
		var handle: VoxelBatch.Handle = scar.get("handle")
		if handle != null and handle.alive:
			handle.set_color(pale.lerp(healed, k))
		if k >= 1.0:
			if handle != null and handle.alive:
				handle.hide()
			_trim_scars.remove_at(i)


func _stem_tone(stem_color: Color) -> Color:
	if stem_color.r > stem_color.g * 1.15:
		return stem_color.lerp(Color(0.55, 0.24, 0.16), 0.35)
	return stem_color.lerp(Color(0.40, 0.30, 0.16), 0.48)


func _add_petiole(at: Vector3, ramp: Array) -> void:
	var blade: Color = ramp[mini(3, ramp.size() - 1)]
	var stalk: Color = blade.lightened(0.2).lerp(Color(0.58, 0.42, 0.24), 0.58)
	var mi := MeshInstance3D.new()
	# VISUAL_TRUTH #278 — half-voxel stalk, thinner than the blade base.
	mi.mesh = VoxelMat.get_box(Vector3(
		VOXEL_SIZE * 0.06, VOXEL_SIZE * 0.11, VOXEL_SIZE * 0.06))
	mi.material_override = VoxelMat.make_foliage(stalk)
	mi.position = at
	_register_stem_voxel(mi)


func _young_leaf_color(base: Color) -> Color:
	if red_potential > 0.3:
		return base.lightened(0.18).lerp(Color(0.78, 0.4, 0.34), 0.55)
	return Color(minf(base.r * 0.92 + 0.10, 1.0), minf(base.g * 1.22 + 0.10, 1.0),
		base.b * 0.72, base.a)


func _tint_leaf_youth(idx: int, st: Dictionary) -> void:
	if idx < 0 or idx >= _leaf_groups.size() or _deficiency_active != "":
		return
	if bool(st.get("senescence_migrated", false)):
		return
	var youth: float = 1.0 - clampf(float(st.get("age_s", 0.0)) / YOUTH_TINT_S, 0.0, 1.0)
	var paint: float = snappedf(youth, 0.2)
	if is_equal_approx(paint, float(st.get("youth_paint", -1.0))):
		return
	st.youth_paint = paint
	_pose_unfurling_leaf(idx, paint)
	for hv in _leaf_groups[idx]:
		var h: VoxelBatch.Handle = hv
		if h != null and h.alive:
			var fresh: Color = h.base_color.lerp(_young_leaf_color(h.base_color), paint * 0.6)
			fresh = fresh.lightened(0.16 * paint)
			h.set_color(fresh)


# ---- Utility ----

func _rng_range(lo: int, hi: int) -> int:
	return lo + randi() % maxi(1, hi - lo + 1)
