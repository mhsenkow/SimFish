# Crawling snail. Slides slowly along a tank-glass wall.
#
# The snail picks a direction in the tangent plane of its wall and inches that
# way. Periodically it pauses or turns. It clamps to a rectangle on the wall
# so it can't slide off into geometry.

extends Node3D

const CreatureNaming = preload("res://scripts/creature_naming.gd")
const SpeciesLibScript = preload("res://scripts/species_library.gd")
const ColonyMind = preload("res://scripts/colony_mind.gd")

@export var wall_normal: Vector3 = Vector3.RIGHT
@export var wall_min: Vector3 = Vector3(-7.6, 2.0, -3.6)
@export var wall_max: Vector3 = Vector3(7.6, 6.0, 3.6)
@export var is_baby: bool = false     # baby snails are 0.5x scale until they grow up

# ---- Heritable genome ----
# Shell color + size are passed parent -> egg -> baby with mutation. Bigger
# shells eat more (slower hunger climb but slower movement). Color drifts
# over generations.
@export var shell_color: Color = Color8(135, 44, 176)
@export var shell_size: float = 1.0   # multiplier on body voxel sizes
@export var generation: int = 0
@export var sex: int = 0   # 0/1 - used for snail breeding later if added
# Shell silhouette. "turbo" = freshwater default (round low spiral),
# "trochus" = tall pointed cone (marine algae grazer), "nassarius" =
# small flat oval that rides the substrate plane (marine scavenger),
# "apple" = big rounded globose shell.
# world.gd's _build_snail_body branches on this.
@export var shell_shape: String = "turbo"
@export var shell_spines: float = 0.0  # 0..1 shell protrusions; deters predators
@export var toxin_level: float = 0.0   # 0..1 warning chemistry / bright pattern
# Body (foot + eye-stalk) tint. Defaults to the classic dark snail flesh.
@export var body_color: Color = Color8(44, 31, 21)
# Shell banding / accent color used for the alternating shell whorls. Alpha 0
# is a sentinel meaning "unset" — the renderer then auto-derives a darker
# shade of shell_color (the original look). Anything with alpha > 0 overrides
# it, giving two-tone banded shells.
@export var shell_accent_color: Color = Color(0, 0, 0, 0)
# Crawl speed multiplier on the base SPEED. <1 = sluggish, >1 = brisk.
@export var crawl_speed: float = 1.0
# Appetite: multiplier on how fast hunger climbs. Hungrier snails graze more
# (clear detritus/algae faster) but starve sooner when food is scarce.
@export var appetite: float = 1.0
# Genome-overridable lifespan (seconds). Defaults to the class lifespan.
# Already lifespan-scaled (Fish.LIFESPAN_SCALE x the old 720 s): 12-minute
# snails turned the whole colony over twice an hour.
@export var max_age_s: float = 720.0 * Fish.LIFESPAN_SCALE
# ---- Expanded shell architecture (heritable) ----
# Defaults reproduce the original turbo spiral so existing saves are unchanged.
# spire_height stretches the spire vertically (low turbo → tall tower/cerith),
# whorl_count sets the number of coil segments, aperture_flare adds a flared
# lip (conch/apple), operculum draws the trapdoor disc (nerite/turbo), and
# shell_pattern picks the banding style.
@export var spire_height: float = 1.0      # 0.4..2.0 vertical stretch of the spire
@export var whorl_count: int = 4           # 3..8 number of shell coil segments
@export var aperture_flare: float = 0.0    # 0..1 flared aperture lip (conch / apple)
@export var operculum: bool = false        # trapdoor disc at the foot opening
@export var shell_pattern: int = 0         # 0 plain / 1 bands / 2 spots / 3 zigzag (nerite)
# Continuous shell-pattern modulators: scale sizes each band / spot, density adds
# more of them. Toxic lineages drift toward denser, bolder markings (aposematism).
@export var shell_pattern_scale: float = 0.5
@export var shell_pattern_density: float = 0.5
# Shell wall thickness, 0..1. Nerites and trochus lay down heavy calcite and
# shrug off soft water for a long time; ramshorns and bladder snails build
# thin, and pit within minutes of the KH bottoming out. Heritable.
@export var shell_thickness: float = 0.5
# True once a genome or save has stated a thickness; otherwise _ready() derives
# one from the shell shape so every existing species entry gets a sensible
# value without being edited.
var _shell_thickness_explicit: bool = false
var snail_name: String = ""
var parent_lineage: String = "Founders"
var _parent_keys: Array = []

const SPEED: float = 0.11                  # genuinely slow — REAL_TANK_FIDELITY #107
const TURN_INTERVAL_MIN: float = 6.0
const TURN_INTERVAL_MAX: float = 14.0
# Halved from 0.30 — the old chance produced multi-second freezes every
# few turns, which read as "broken" rather than "resting." 0.15 keeps
# the resting-pause behavior occasional, and PAUSE_DURATION_* below
# caps each pause to a short interval so motion resumes quickly.
const PAUSE_CHANCE: float = 0.15
const PAUSE_DURATION_MIN: float = 1.0
const PAUSE_DURATION_MAX: float = 4.0

# Breeding + lifecycle. Snails are prolific; reproduction is gated on
# energy/hunger and limited by food supply, predators, and finite lifespan.
const BREEDING_INTERVAL_MIN: float = 120.0
const BREEDING_INTERVAL_MAX: float = 240.0
const MATURITY_AGE: float = 60.0          # baby -> adult after a minute
const LIFESPAN_S: float = 720.0           # authored span; max_age_s applies Fish.LIFESPAN_SCALE

# Hunger / energy. Snails are grazers: hunger climbs steadily and is only
# pushed back down by eating detritus, algae, or biofilm/plant tissue. If
# hunger stays pinned (no food in reach) the snail's body condition (energy)
# drains and it eventually starves. This couples the snail population to the
# tank's food supply, so a clean, algae-free tank starves the colony down
# while a detritus-rich tank lets it boom - the real Walstad feedback loop.
const HUNGER_RATE: float = 0.011          # /s hunger climb (~75s fed -> hungry)
const STARVE_HUNGER: float = 0.85         # above this, energy drains
const STARVE_DRAIN: float = 0.030         # /s energy lost while starving (~110s empty -> dead)
const ENERGY_REGEN: float = 0.06          # /s energy regained when well-fed
const FEED_WASTE: float = 0.55            # hunger relief from a waste particle
const FEED_ALGAE: float = 0.5             # hunger relief from algae
const FEED_PLANT: float = 0.28            # hunger relief from rasping plant/coral
const BREED_ENERGY_MIN: float = 0.55      # body condition needed to lay eggs
const BREED_HUNGER_MAX: float = 0.7       # too hungry to breed above this

var _direction: Vector2 = Vector2.RIGHT     # in wall-tangent space
var _facing: Vector2 = Vector2.RIGHT        # smoothed direction the body points
var _crawl_speed_smoothed: float = 0.0      # eased scalar speed (avoids pulse stutter)
var _spacing_push: Vector3 = Vector3.ZERO   # soft overlap resolve, decayed per frame
var _t_until_turn: float = 0.0
var _rasp_cd: float = 1.6
var _paused: bool = false
# True when ANY fish is hovering close above us — even a non-predator fish.
# Snails freeze entirely (no crawl, no breeding) until the fish moves on.
# Kept separate from _paused so the other pause reasons (turn-pause, food
# break, etc.) aren't disrupted by adding/removing this signal.
var _fish_hover_freeze: bool = false
# Wall-plane anchor. Captured in _ready from the spawn position projected
# onto wall_normal — i.e. the snail's "depth into the wall." After motion,
# we re-project position onto this plane so floating-point drift in the
# wall-normal axis can't accumulate and walk the snail off the glass.
var _wall_anchor_offset: float = 0.0
# Cleaner-crew pursuit: true while we're tracking a waste particle. The
# crawl pulse runs faster while this is set, so the snail visibly
# accelerates on the food trail.
var _pursuing_waste: bool = false
# Public so the inspector / portal HUD can read it (it queries `age`).
var age: float = 0.0
# Hunger: 0 = just fed, 1 = starving (same convention as Fish.hunger).
var hunger: float = 0.25
# Energy / body condition: 1 = healthy, drops while starving, regenerates
# when well-fed. Hitting 0 kills the snail (starvation).
var energy: float = 1.0
var _t_until_breed: float = 0.0
# Foot-pulse phase: snails locomote by rhythmic muscular waves through their
# foot. We mimic this by oscillating the body's vertical scale + a tiny
# forward "step" added to the slide velocity. The fast-moving snails have
# more visible pulses; paused snails don't pulse.
var _pulse_phase: float = 0.0
# Eye-stalk animation. Found by name in _ready (the world's
# _build_snail_body creates a Node3D named "EyeStalks" wrapping the two
# stalk voxels). Stalks sway gently with a slow phase, and occasionally
# retract briefly — mimicking the real-life "stalk pull" snails do when
# disturbed or while reorienting.
var _eye_stalks: Node3D = null
var _operculum_pivot: Node3D = null
# Visual pivots built by world.gd (_build_snail_body): Body holds everything
# visible, Shell the calcite, Foot the muscular sole. Null for a bare snail.
var _body: Node3D = null
var _shell_pivot: Node3D = null
var _foot_pivot: Node3D = null
var _transform_warned: bool = false
var _operculum_ext: float = 0.0
var _eye_phase: float = 0.0
var _eye_retract_timer: float = 0.0
var _eye_retract_remaining: float = 0.0
# Eye scan saccade — when paused, the snail twitches its stalks toward a
# random target every ~2.4 s, then drifts back. The brief look-around
# read is the difference between "alive but resting" and "frozen voxel."
var _eye_scan_t: float = 0.0
var _eye_scan_target: Vector2 = Vector2.ZERO
# Stuck detection — accumulates when the snail tries to crawl but barely
# moves. Catches hardscape collisions, corner clipping, and any other
# obstruction generically without per-voxel hardscape scanning. Reset on
# successful progress; when it crosses STUCK_THRESHOLD the snail picks
# a fresh heading and a short re-orient pause.
var _stuck_timer: float = 0.0
var _last_progress_pos: Vector3 = Vector3.ZERO
const STUCK_THRESHOLD: float = 1.4
const STUCK_PROGRESS_MIN_SQ: float = 0.008 * 0.008  # ~8 mm minimum progress
# Cooldown between wall transitions so a snail at the substrate-glass
# corner doesn't oscillate between climbing and descending each scan
# tick. 1.5 s is enough for the snail to crawl meaningfully away from
# the corner on its new wall before another transition can fire.
var _wall_transition_cooldown: float = 0.0
# Holistic #126 — previous slime sample so corner hops do not chord the tank.
var _slime_prev_pos: Vector3 = Vector3.ZERO
var _slime_prev_normal: Vector3 = Vector3.ZERO
var _slime_prev_valid: bool = false
# --- Surface film (REAL_TANK_FIDELITY: the waterline band) ---------------
#
# Pulmonate snails (bladder, pond, ramshorn) glide inverted along the
# underside of the surface film, hanging from the water's surface tension
# with the foot spread flat against it and the shell dangling below. In a
# real planted tank this is where the snails congregate: a dense band right
# at the waterline, plus a handful upside-down out in open water.
#
# Modelled as one more attachment surface. wall_normal = DOWN (the film's
# inward normal points down into the water), which the existing tangent /
# bitangent basis already handles - the snail simply hangs from it.

# How close to the waterline a climbing glass snail must be to flip onto it.
const FILM_REACH: float = 0.34
# Chance per scan tick of taking the film when in reach. Below 1.0 so the
# waterline keeps a mix of snails on the glass and snails under the film,
# which is what the band actually looks like.
const FILM_ATTACH_CHANCE: float = 0.55
# How long a snail glides under the film before letting go.
const FILM_DWELL_MIN: float = 8.0
const FILM_DWELL_MAX: float = 26.0
# Heavy, operculate shells break through the film more easily, so they take
# it less often. Big apple snails still surface - just not as reliably.
const FILM_SIZE_PENALTY: float = 0.45
# The film sits just under the water plane so the shell is visibly wetted
# rather than floating on top of it.
const FILM_SUBMERGE: float = 0.05

# Depth below the water surface that counts as "at the waterline". A snail
# inside this band crawls along it instead of wandering back down the glass,
# which is what produces the dense line of snails at the surface.
const WATERLINE_BAND: float = 0.55
const WATERLINE_DWELL_MIN: float = 6.0
const WATERLINE_DWELL_MAX: float = 16.0

# Remaining glide time; > 0.0 exactly when the snail is under the film.
var _film_dwell: float = 0.0
var _film_dimple_t: float = 0.0

const WALL_TRANSITION_COOLDOWN: float = 1.5
# Set when the snail is attached to a CURVED tank wall (cylinder or
# sphere). Curved walls don't have a single fixed inward normal —
# wall_normal varies continuously around the surface. When this is
# true, _reclamp_to_footprint recomputes wall_normal each tick from
# the current radial direction and snaps the snail back to the curve
# instead of constraining it to a fixed plane via _wall_anchor_offset.
var _curved_attached: bool = false
# When the snail is climbing a plant trunk, hold a weak ref to that
# plant so _reclamp_to_footprint can project the snail back to the
# trunk surface each tick (the trunk is a per-plant cylinder, not a
# tank-level curve — tank_lateral_boundary_info doesn't help here).
# Cleared whenever the snail transitions to a different surface.
var _attached_plant: Node3D = null
var _attached_lily_pad: Node3D = null
# Eating pulse — set whenever the snail consumes something (waste, algae,
# biofilm, plant rasp). Drives a 1.2 s amplified body wave so the bite
# reads visually instead of being silent. Decays per tick.
var _eating_pulse_remaining: float = 0.0
const EATING_PULSE_DURATION: float = 1.2
# Wander heading drift — every tick we rotate _direction by a small
# random angle so the crawl curves naturally instead of straight-lining
# between major turns. Phase carried so the drift isn't pure noise.
var _wander_phase: float = 0.0
const EYE_RETRACT_INTERVAL_MIN: float = 6.0
const EYE_RETRACT_INTERVAL_MAX: float = 14.0
const EYE_RETRACT_DURATION: float = 0.8
# Tentacles invaginate quickly but not instantly, and come back out slowly
# (CREATURE_MOTION #39): ~0.15 s in, ~1.5 s out. Rates are 1/s for an
# exponential approach; 3 / rate is the 95% time.
const EYE_RETRACT_RATE: float = 20.0
const EYE_EXTEND_RATE: float = 2.0
const EYE_RETRACT_MIN: float = 0.15
var _eye_ext: float = 1.0
# Shell tuck (CREATURE_MOTION #28): 0 = out and crawling, 1 = clamped. The
# shell drops onto a flattened foot fast (~0.15 s) and lifts back slowly.
const TUCK_IN_RATE: float = 18.0
const TUCK_OUT_RATE: float = 2.2
const HOVER_TUCK: float = 0.7          # a fish hovering overhead: partly tucked
const SHELL_TUCK_DROP: float = 0.045   # x shell_size, model units
const CLAMP_FOOT_Y: float = 0.35       # foot height while clamped
var _tuck: float = 0.0
# #565: dark pedal-wave bands scrolling along the glass foot pad / foot sole.
var _pedal_bands: Array = []
var _foot_ruffle: Array = []
const _APERTURE_OPERCULATE_SHAPES: Array[String] = [
	"turbo", "trochus", "nassarius", "apple", "conch", "tower",
]
# VISUAL_TRUTH #309 — nerite shell pattern template ids (voxel overlays on the cap).
const NERITE_PATTERN_ZEBRA := "zebra_stripe"
const NERITE_PATTERN_SPOTTED := "spotted_dot"
const NERITE_PATTERN_CHEVRON := "chevron"
const _NERITE_PATTERN_TEMPLATES: Array[String] = [
	NERITE_PATTERN_ZEBRA, NERITE_PATTERN_SPOTTED, NERITE_PATTERN_CHEVRON,
]
var _pedal_dir: float = 1.0  # +1 forward (headward); some species reverse
var _apple_siphon: MeshInstance3D = null
var _apple_siphon_ext: float = 0.0
# #567: shell sits on a spring — rocks with the foot pulse, swings after turns.
var _shell_rock: float = 0.0
var _shell_swing: float = 0.0
var _shell_swing_vel: float = 0.0
var _facing_angle_prev: float = 0.0
# #576: ordered clamp — tentacles → foot/head → shell drop → operculum.
var _clamp_age: float = 0.0
# Shell-retraction defense. Real snails clamp the foot into the shell and
# go still when a predator brushes past. Set true while a snail_predator
# (loach / puffer) is within CLAMP_RADIUS. Movement is suspended and the
# body squashes flat against the wall.
var _clamped: bool = false
const CLAMP_RADIUS: float = 1.6
const CLAMP_RELEASE_GRACE: float = 0.7   # extra time clamped after threat leaves
var _clamp_grace_remaining: float = 0.0
const RETREAT_DURATION: float = 8.0
const RETREAT_SPEED_MULT: float = 1.45
var _retreat_remaining: float = 0.0
var _retreat_target: Vector3 = Vector3.INF
var _righting_remaining: float = 0.0

# Predator + food scans throttled to ~3 Hz. A real snail's chemosense is
# slow (it's tasting the water column, not seeing); the visible result
# of running these scans every render frame vs every 0.3 s is identical,
# but the cost drops from 60 Hz × N fish/waste to 3 Hz × N. Eye-stalk
# wiggle, foot pulse, facing lerp etc. all still update per frame so the
# motion stays smooth.
# #348: body reaction ~300 ms; tentacles use the faster invert table.
const SCAN_INTERVAL: float = 0.3
const MAX_STEP_DT: float = 0.05             # stabilizes motion at high time_scale
# #266: snails reverse in 4–6 s — cap near 0.6 rad/s (was an instant 5.5).
const FACING_TURN_RATE: float = 0.6
const STEER_RATE: float = 4.0               # food / retreat heading blend
const ORIENT_RATE: float = 6.0
const RIGHTING_RATE: float = 1.6            # 1/s; upright in ~1.9 s
var _scan_accum: float = 0.0
var _tentacle_react_delay: float = 0.0

# The body is built head-first along local +X (snail_shell.gd, world.gd), but
# Basis.looking_at aims local -Z. Every crawl basis is turned a quarter about
# local Y so +X lands on the crawl direction; without it the snail slid along
# sideways (CREATURE_MOTION #25). Columns: +X -> -Z, +Y -> +Y, +Z -> +X.
const MODEL_YAW: Basis = Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))

# Surface changes (glass/floor/corner/film/plant) move the logical snail at
# once, so every clamp and scan sees the right surface. The visible Body
# eases from where it was drawn to the new pose instead of snapping
# (CREATURE_MOTION #26). Easing position along with rotation keeps the shell
# from swinging through the glass or the floor on the way round.
const SURFACE_BLEND_S: float = 0.6
var _blend_from: Transform3D = Transform3D.IDENTITY
var _blend_t: float = -1.0                  # < 0: no blend running
var _visual_prev: Transform3D = Transform3D.IDENTITY
var _visual_prev_valid: bool = false

# Released from the surface film away from any glass: the snail drops
# shell-first to the substrate and rights itself there (#27).
const SINK_SPEED: float = 0.85
const SINK_ACCEL: float = 1.6
var _sinking: bool = false
var _sink_speed: float = 0.0

# Save/load id (see fish.gd for rationale).
var id: String = ""


func get_saved_genome() -> Dictionary:
	_ensure_named()
	return {
		"organism_type": "snail",
		"species": "snail",
		"shell_color": shell_color,
		"shell_size": shell_size,
		"shell_shape": shell_shape,
		"shell_spines": shell_spines,
		"toxin_level": toxin_level,
		"body_color": body_color,
		"shell_accent_color": shell_accent_color,
		"crawl_speed": crawl_speed,
		"appetite": appetite,
		"max_age_s": max_age_s,
		"lifespan_v": Fish.LIFESPAN_VERSION,
		"spire_height": spire_height,
		"whorl_count": whorl_count,
		"aperture_flare": aperture_flare,
		"operculum": operculum,
		"shell_pattern": shell_pattern,
		"shell_pattern_scale": shell_pattern_scale,
		"shell_pattern_density": shell_pattern_density,
		"shell_thickness": shell_thickness,
		"generation": generation,
		"snail_name": snail_name,
		"parent_lineage": parent_lineage,
		"parent_keys": _parent_keys.duplicate(),
	}


func apply_genome_metadata(g: Dictionary) -> void:
	if g.is_empty():
		return
	# Library + save data store colors as [r,g,b,a] arrays. Convert before
	# assigning to the typed Color fields — passing the Array directly
	# crashes ("Trying to assign value of type 'Array' to 'Color'").
	shell_color = _coerce_color(g.get("shell_color", shell_color), shell_color)
	shell_size = float(g.get("shell_size", shell_size))
	shell_shape = String(g.get("shell_shape", shell_shape))
	shell_spines = clampf(float(g.get("shell_spines", shell_spines)), 0.0, 1.0)
	toxin_level = clampf(float(g.get("toxin_level", toxin_level)), 0.0, 1.0)
	body_color = _coerce_color(g.get("body_color", body_color), body_color)
	shell_accent_color = _coerce_color(g.get("shell_accent_color", shell_accent_color), shell_accent_color)
	crawl_speed = clampf(float(g.get("crawl_speed", crawl_speed)), 0.3, 2.5)
	appetite = clampf(float(g.get("appetite", appetite)), 0.4, 2.0)
	max_age_s = maxf(60.0, float(g.get("max_age_s", max_age_s)))
	if g.has("max_age_s") and int(g.get("lifespan_v", 1)) < Fish.LIFESPAN_VERSION:
		max_age_s *= Fish.LIFESPAN_SCALE
	spire_height = clampf(float(g.get("spire_height", spire_height)), 0.4, 2.0)
	whorl_count = clampi(int(g.get("whorl_count", whorl_count)), 3, 8)
	aperture_flare = clampf(float(g.get("aperture_flare", aperture_flare)), 0.0, 1.0)
	operculum = not not g.get("operculum", operculum)
	shell_pattern = int(g.get("shell_pattern", shell_pattern))
	shell_pattern_scale = clampf(float(g.get("shell_pattern_scale", shell_pattern_scale)), 0.0, 1.0)
	shell_pattern_density = clampf(float(g.get("shell_pattern_density", shell_pattern_density)), 0.0, 1.0)
	if g.has("shell_thickness"):
		shell_thickness = clampf(float(g["shell_thickness"]), 0.05, 1.0)
		_shell_thickness_explicit = true
	generation = int(g.get("generation", generation))
	snail_name = String(g.get("snail_name", snail_name))
	parent_lineage = String(g.get("parent_lineage", parent_lineage))
	var pk: Variant = g.get("parent_keys", [])
	if pk is Array:
		_parent_keys = pk.duplicate()
	_ensure_named()


func _ensure_named() -> void:
	if snail_name != "":
		return
	# AIDirector path (with offline fallback). Snails don't carry
	# personality or bio — they're too uniform behaviorally for the
	# personality vector to read as anything — but they still get
	# AI-flavored names when Ollama is on.
	var ai: Node = null
	if is_inside_tree():
		ai = AppServices.ai_director()
	if ai != null and ai.has_method("consume_name"):
		var picked: Dictionary = ai.consume_name("snail", {})
		snail_name = String(picked.get("name", "Snail"))
	else:
		snail_name = CreatureNaming.generate_name("snail", {})


# Coerce any color-shaped value (Color, [r,g,b,a] Array, or other) into a
# Color. Centralised because the library/save layer hands us arrays
# while runtime callers hand us Colors, and a typed assign of an Array
# crashes the engine.
func _coerce_color(v: Variant, default_c: Color) -> Color:
	if v is Color:
		return v
	if v is Array:
		return SaveHelpers.array_to_color(v, default_c)
	return default_c


func _ready() -> void:
	# Join the "snails" group so neighbor scans (local spacing, overlap
	# resolution) can identify sibling snails with a fast group check instead
	# of comparing each sibling's script resource_path string.
	add_to_group("snails")
	_ensure_named()
	_choose_new_direction()
	_facing = _direction
	_crawl_speed_smoothed = SPEED * crawl_speed
	_t_until_breed = randf_range(BREEDING_INTERVAL_MIN, BREEDING_INTERVAL_MAX)
	_pulse_phase = randf() * TAU
	_eye_phase = randf() * TAU
	_eye_retract_timer = randf_range(EYE_RETRACT_INTERVAL_MIN, EYE_RETRACT_INTERVAL_MAX)
	bind_body()
	if is_baby:
		scale = Vector3.ONE * 0.5
	# Lock the wall plane to the spawn position. World.gd places snails on a
	# specific wall (back glass, side glass, or substrate floor); we want
	# motion to stay on that exact plane forever, regardless of what the
	# wall_min / wall_max box-clamp would otherwise permit.
	_wall_anchor_offset = wall_normal.dot(position)
	if not _shell_thickness_explicit:
		shell_thickness = _default_shell_thickness(shell_shape)
	call_deferred("_sync_initial_orientation", false)


# Resolve the animated parts world.gd built. Called from _ready and again by
# world.gd once it has built the body, because every spawn path adds the
# snail to the tree first and builds it afterwards. Bodies built before the
# Body pivot existed (snail_egg's fallback) keep their parts at the root.
func bind_body() -> void:
	_body = get_node_or_null("Body") as Node3D
	var parts: Node = _body if _body != null else self
	_eye_stalks = parts.get_node_or_null("EyeStalks") as Node3D
	_shell_pivot = parts.get_node_or_null("Shell") as Node3D
	_foot_pivot = parts.get_node_or_null("Foot") as Node3D
	var op_parent: Node = _shell_pivot if _shell_pivot != null else parts
	_operculum_pivot = op_parent.get_node_or_null("Operculum") as Node3D
	if _operculum_pivot != null:
		_operculum_pivot.visible = _operculum_ext > 0.04
	_ensure_aperture_operculum()
	_ensure_pedal_bands()
	_ensure_foot_ruffle()
	_ensure_nerite_pattern_overlay()
	_ensure_ramshorn_truth()
	_ensure_limpet_glass_dome()
	_ensure_apple_siphon()
	# Nerites / limpets crawl with a reverse pedal wave (tailward bands).
	_pedal_dir = -1.0 if shell_shape in ["turbo", "limpet", "trochus"] else 1.0
	_facing_angle_prev = _facing.angle()


# Shell wall thickness by silhouette, matching how these animals actually
# build. Nerites (turbo + operculum) and trochus lay down heavy calcite and
# survive soft water for a long time; ramshorns and bladder snails are thin
# and pit fast — which is exactly the order a real keeper watches them go.
static func _default_shell_thickness(shape: String) -> float:
	match shape:
		"trochus", "conch":
			return 0.9
		"turbo", "nassarius":
			return 0.7
		"limpet":
			return 0.6
		"apple":
			return 0.5
		"tower":
			return 0.4
		"ramshorn":
			return 0.2
		_:
			return 0.5


# Pick a stable nerite pattern template from an integer id (instance id, hash, etc.).
static func nerite_pattern_for_id(snail_id: int) -> String:
	if _NERITE_PATTERN_TEMPLATES.is_empty():
		return NERITE_PATTERN_ZEBRA
	return _NERITE_PATTERN_TEMPLATES[posmod(snail_id, _NERITE_PATTERN_TEMPLATES.size())]


# VISUAL_TRUTH #308 — flat planispiral coil in one vertical plane (thin in Z).
static func ramshorn_planispiral_layers(ss: float, whorls: int) -> Array:
	var layers: Array = []
	var coil_whorls: int = maxi(whorls, 5)
	var turns: float = 1.55 + float(coil_whorls) * 0.26
	var n: int = coil_whorls * 8
	for i in n:
		var t: float = float(i) / float(maxi(1, n - 1))
		var ang: float = t * TAU * turns
		var r: float = (0.022 + t * 0.188) * ss
		var s: float = (0.04 + t * 0.098) * ss
		var thin_z: float = maxf(s * 0.36, 0.011)
		layers.append({
			"pos": Vector3(cos(ang) * r, 0.034 * ss + sin(ang) * r * 0.94, 0.0),
			"size": Vector3(maxf(s, 0.018), maxf(s * 0.9, 0.018), thin_z),
			"band_i": i,
		})
	return layers


# VISUAL_TRUTH #312 — flattened cone cap rings (low, wide domes on glass limpets).
static func limpet_glass_dome_layers(ss: float) -> Array:
	var layers: Array = []
	var ring_n: int = 5
	for ri in ring_n:
		var t: float = float(ri) / float(maxi(1, ring_n - 1))
		var radius: float = lerpf(0.36, 0.05, t) * ss
		var h: float = lerpf(0.014, 0.032, 1.0 - t) * ss
		var y: float = lerpf(0.01, 0.09, t) * ss
		layers.append({
			"pos": Vector3(0.0, y, 0.0),
			"size": Vector3(maxf(radius, 0.02), maxf(h, 0.01), maxf(radius * 0.78, 0.02)),
		})
	return layers


# Update LOD. A snail crawls ~0.1 u/s, a tenth of a render pixel per frame at
# the default view, so one small on screen updates on alternate frames with
# the skipped time carried into the next step. Only when the doubled step
# still fits MAX_STEP_DT, so a snail never crawls slower for it; close snails
# and anything without a camera (tests, headless tools) run every frame.
const LOD_FULL_RATE_PPU: float = 40.0
const LOD_PPU_REFRESH_FRAMES: int = 15
var _lod_carry: float = 0.0
var _lod_ppu: float = INF
var _lod_ppu_frame: int = -1000


func _lod_skip_frame(dt: float) -> bool:
	var frame: int = Engine.get_process_frames()
	if frame - _lod_ppu_frame >= LOD_PPU_REFRESH_FRAMES:
		_lod_ppu_frame = frame
		_lod_ppu = INF
		var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null:
			_lod_ppu = MotionLod.px_per_unit(cam, global_position,
				get_viewport().get_visible_rect().size.y)
	if _lod_ppu >= LOD_FULL_RATE_PPU or _lod_carry + dt * 2.0 > MAX_STEP_DT:
		return false
	if ((frame + (get_instance_id() >> 4)) & 1) == 0:
		return false
	_lod_carry += dt
	return true


func _process(dt: float) -> void:
	# Honor sim time_scale so pause/fast-forward affect snails too.
	var sim := _get_sim()
	if sim != null:
		dt *= float(sim.time_scale)
		if dt <= 0.0:
			return
		_rasp_cd = maxf(0.0, _rasp_cd - dt)
		if _rasp_cd <= 0.0 and hunger > 0.25 and sim.has_method("_ambient_audio"):
			_rasp_cd = 0.8
			var rasp_audio: Node = sim._ambient_audio()
			if rasp_audio != null and float(rasp_audio.get("_listen_underwater")) > 0.5 \
					and rasp_audio.has_method("play_aquarium_event"):
				_rasp_cd = 2.6
				rasp_audio.set_event_world_pos(global_position)
				rasp_audio.play_aquarium_event("rasp", 0.15, "snail")
	if _lod_skip_frame(dt):
		return
	dt += _lod_carry
	_lod_carry = 0.0
	dt = minf(dt, MAX_STEP_DT)
	_sanitize_wall_normal()
	_tick_surface_blend(dt)
	age += dt
	# Death by old age. queue_free with a small chance of leaving a shell
	# voxel behind (not done here - just remove). Lifespan is genome-driven
	# (max_age_s), defaulting to the class LIFESPAN_S.
	if age >= max_age_s:
		_return_shell_minerals()
		queue_free()
		return
	# Babies grow into adults over time. _apply_squash() reads is_baby + age
	# to compute scale, so we just flip the flag here.
	if is_baby and age >= MATURITY_AGE:
		is_baby = false
		if shell_shape == "ramshorn":
			_apply_ramshorn_young_translucency()

	# Hunger + body condition. Hunger climbs every tick; eating (handled in
	# _check_waste_nearby) pushes it back down. When hunger is pinned high
	# the snail burns body condition and eventually starves; when well-fed it
	# recovers. Babies are buffered by yolk reserves so they don't instantly
	# starve before they can forage.
	hunger = clampf(hunger + HUNGER_RATE * appetite * dt, 0.0, 1.0)
	var w_sn := _world_node()
	# Biofilm grazing: the film on glass, wood and leaves is a snail's staple
	# in a soil tank (see World.biofilm_graze_share).
	if w_sn != null and w_sn.has_method("biofilm_graze_share"):
		hunger = clampf(hunger - HUNGER_RATE * dt
			* float(w_sn.biofilm_graze_share("snail")), 0.0, 1.0)
	if w_sn != null and w_sn.has_method("build_graze_surface_boost"):
		var graze_boost: float = float(w_sn.build_graze_surface_boost())
		if graze_boost > 0.02 and w_sn.has_method("_is_hardscape_occupied") \
				and w_sn._is_hardscape_occupied(global_position.x, global_position.z, 0.35):
			hunger = clampf(hunger - graze_boost * dt * 0.4, 0.0, 1.0)
	# REAL_TANK_FIDELITY #22/#100 — grazing leaves clean tracks in green dust.
	if hunger > 0.15 and absf(wall_normal.y) < 0.55 and w_sn != null:
		var fid: Variant = w_sn.get("fidelity")
		if fid is TankFidelityRuntime and randf() < dt * 0.45:
			(fid as TankFidelityRuntime).record_graze_track(global_position, 0.14 * shell_size)
			(fid as TankFidelityRuntime).glass_dust = maxf(0.0,
				(fid as TankFidelityRuntime).glass_dust - dt * 0.0015)
	if hunger >= STARVE_HUNGER:
		energy = clampf(energy - STARVE_DRAIN * dt, 0.0, 1.0)
	elif hunger < 0.5:
		energy = clampf(energy + ENERGY_REGEN * dt, 0.0, 1.0)
	# Shell chemistry. Self-throttled to SHELL_CHECK_PERIOD internally, so
	# this is one float compare on most frames.
	_tick_shell_condition(dt, _get_sim())
	# Repairing a dissolving shell costs body condition — an eroding snail
	# runs down even when it is eating well.
	if shell_condition < 0.8:
		energy = clampf(energy - (0.8 - shell_condition) * 0.004 * dt, 0.0, 1.0)
	if energy <= 0.0 and not is_baby:
		_die_starved()
		return

	# Scan cadence: predator + food scans iterate sim.fish / sim.waste /
	# sim.algae linearly, so per-frame runs were the single biggest CPU
	# hit in a populated tank. Gate both behind a 0.3 s accumulator and
	# pass the accumulated dt so the clamp-release grace counter ticks
	# down at the same wall-clock rate as before.
	_scan_accum += dt
	var scan_interval: float = SCAN_INTERVAL
	if sim != null and SimGate.daylight(sim, 1.0) < 0.28:
		scan_interval *= 0.72
	var scan_due: bool = _scan_accum >= scan_interval
	var scan_dt: float = _scan_accum
	if scan_due:
		_scan_accum = 0.0

	# Predator scan: clamp into the shell when a snail-hunter is close.
	# Real snails go still + retract so soft body parts aren't exposed.
	# Throttled — 0.3 s detection latency reads as natural reaction time.
	if scan_due:
		_check_predator_threat(scan_dt)
		# Freeze-under-fish: even a harmless fish hovering close makes the
		# snail go still. Re-checks every scan tick so it un-freezes the
		# moment the fish drifts away.
		_check_fish_hover_freeze()
		# Wall transition checks — try every scan tick if we just haven't
		# recently transitioned. Cooldown prevents a snail at the
		# substrate-glass corner from oscillating climb/descend every
		# scan tick.
		_wall_transition_cooldown = maxf(0.0, _wall_transition_cooldown - scan_dt)
		# Surface-film glide runs on its own clock, outside the transition
		# cooldown: a snail under the film is not "between walls", it is
		# grazing, and cutting that short would break up the waterline band.
		if _film_dwell > 0.0:
			_film_dwell -= scan_dt
			if _film_dwell <= 0.0:
				_release_surface_film()
				_wall_transition_cooldown = WALL_TRANSITION_COOLDOWN
		if _retreat_remaining <= 0.0 and not _clamped and not _sinking \
				and _wall_transition_cooldown <= 0.0:
			# Waterline → surface film. Checked before the descent so a
			# snail that has just climbed to the top takes the film instead
			# of turning straight back down the glass.
			if _try_attach_to_surface_film():
				_wall_transition_cooldown = WALL_TRANSITION_COOLDOWN
			# Glass → adjacent glass around a box/hex corner (Holistic #126).
			elif _try_transfer_adjacent_wall():
				_wall_transition_cooldown = WALL_TRANSITION_COOLDOWN * 0.55
			# Glass → substrate descent for snails on vertical glass.
			elif _try_descend_to_substrate():
				_wall_transition_cooldown = WALL_TRANSITION_COOLDOWN
			# Substrate → glass climb for snails on the floor near a
			# wall. The boundary-bounce hook this used to live in
			# never actually fires (the reclamp keeps substrate snails
			# >0.34 from any wall, well clear of the bounce trigger),
			# so the climb has to be proactive on a proximity check.
			elif _try_climb_onto_glass():
				_wall_transition_cooldown = WALL_TRANSITION_COOLDOWN
			# Hardscape attach — climb onto rocks / driftwood when
			# crawling close to one.
			elif _try_attach_to_hardscape():
				_wall_transition_cooldown = WALL_TRANSITION_COOLDOWN
			elif _try_attach_to_lily_pad():
				_wall_transition_cooldown = WALL_TRANSITION_COOLDOWN
			# Plant attach — climb up a stem to graze canopy algae.
			elif _try_attach_to_plant():
				_wall_transition_cooldown = WALL_TRANSITION_COOLDOWN

	# Fast-path predator retract — checked every tick (not gated by the
	# 0.3 s scan accumulator). The 0.3 s latency of _check_predator_threat
	# was reading as "frozen, not responsive" when a fast fish darted past;
	# this gives an immediate stalk-pull while leaving the heavier clamp
	# decision on the throttled scan. Cheap: bails when no predators exist.
	_check_immediate_predator_retract()
	if _tentacle_react_delay > 0.0:
		_tentacle_react_delay = maxf(0.0, _tentacle_react_delay - dt)
		if _tentacle_react_delay <= 0.0 and _eye_retract_remaining <= 0.0:
			_eye_retract_remaining = EYE_RETRACT_DURATION
	# Eye stalk animation runs in every state (clamped, paused, crawling).
	# Slow sway is the resting wiggle real snails do as they sense around;
	# periodic retraction is the brief stalk-pull when they reset their
	# field of view. While the body is clamped into the shell, the stalks
	# are pulled in entirely (scale 0). Movement-state independent so the
	# tank doesn't go visually dead when snails pause.
	_tick_eye_stalks(dt)
	_tick_operculum(dt)
	_tick_apple_siphon(dt)
	_tick_tuck(dt)
	_tick_pedal_waves(dt)
	_tick_shell_swing(dt)

	# Falling from the surface film: withdrawn, no crawling, until it lands.
	if _sinking:
		_tick_sink(dt)
		_ensure_finite_transform()
		return

	# When clamped we suspend movement entirely - foot's pulled in, no
	# crawling, no foraging, no breeding decision needed. Skip the rest
	# of the tick. _tick_tuck eases the shell down onto a flattened foot.
	if _clamped:
		_apply_squash(1.0)
		_ensure_finite_transform()
		return

	# Fish-hover freeze: even harmless tankmates make the snail go still
	# while they hover overhead. Skip movement/breed/feed decisions until
	# the fish drifts away — eye stalks already retracted in the check.
	if _fish_hover_freeze:
		_apply_squash(1.0)  # partly tucked via _tick_tuck
		_ensure_finite_transform()
		return

	# Decay the eating-pulse amplifier. Set in _check_waste_nearby on a
	# consume event; _apply_squash reads it to amplify the body wave for
	# the duration so the bite has visible weight.
	if _eating_pulse_remaining > 0.0:
		_eating_pulse_remaining = maxf(0.0, _eating_pulse_remaining - dt)

	# Post-threat behavior: once we un-clamp, continue a short retreat toward
	# nearby hardscape so snail-predator encounters produce visible "hide"
	# movement rather than immediate normal grazing.
	if _retreat_remaining > 0.0:
		_retreat_remaining = maxf(0.0, _retreat_remaining - dt)

	_t_until_turn -= dt
	if _t_until_turn <= 0.0:
		_choose_new_direction()

	# Breeding: lay an egg sac once the timer expires when well-fed. Predators,
	# starvation, and substrate competition keep the colony in check.
	#
	# Predator-rebound: when no snail-hunters (loach / puffer) are in the
	# tank, snail breeding accelerates — the visible "no predators, snail
	# boom" dynamic you see in real tanks after a loach dies. We halve the
	# next breeding interval, doubling the laying rate. When a hunter is
	# present, intervals are normal and hunger/energy gates keep growth in check.
	if not is_baby:
		_t_until_breed -= dt
		if _t_until_breed <= 0.0:
			var w := _world_node()
			var at_cap: bool = false
			if w != null and w.has_method("snail_carrying_capacity"):
				var sim_n := _get_sim()
				if sim_n != null:
					at_cap = _count_snails() >= int(w.snail_carrying_capacity())
			if not at_cap and energy >= BREED_ENERGY_MIN and hunger <= BREED_HUNGER_MAX \
					and shell_breeding_ok():
				_lay_egg_sac()
				energy = clampf(energy - 0.2, 0.0, 1.0)
				hunger = clampf(hunger + 0.15, 0.0, 1.0)
			elif at_cap and w != null and w.get("fidelity") != null:
				# REAL_TANK_FIDELITY #199 — tell the player the ceiling is binding.
				var fr: Variant = w.get("fidelity")
				if fr is TankFidelityRuntime:
					var msg: String = (fr as TankFidelityRuntime).note_cap_bind("snail")
					if msg != "" and w.has_method("toast"):
						w.toast(msg)
					elif msg != "" and Engine.get_main_loop() != null:
						var ml: MainLoop = Engine.get_main_loop()
						var main: Node = null
						if ml is SceneTree:
							main = (ml as SceneTree).root.get_node_or_null("Main")
						if main != null and main.has_method("show_toast"):
							main.show_toast(msg)
			var rebound: float = 1.0
			var sim_n2 := _get_sim()
			if sim_n2 != null and int(sim_n2.snail_predator_count) == 0:
				rebound = 0.5
			# Food-crash coupling (#37): when detritus runs low the colony's
			# breeding slows sharply well before starvation, so the classic
			# snail boom-then-bust plays out instead of a flat population.
			var food_mult: float = 1.0
			if sim_n2 != null:
				food_mult = lerpf(2.4, 1.0,
					clampf(float(sim_n2.waste.size()) / 24.0, 0.0, 1.0))
			_t_until_breed = randf_range(BREEDING_INTERVAL_MIN,
				BREEDING_INTERVAL_MAX) * rebound * food_mult

	# Build tangent + bitangent vectors for this wall. Both must lie IN the
	# wall plane (perpendicular to wall_normal); using `up` as the second axis
	# was broken for floor/ceiling walls (where wall_normal ≈ up), because
	# then the "vertical" move on the wall actually pushed the snail through
	# the wall normal — straight out of the glass.
	var tangent: Vector3
	if absf(wall_normal.dot(Vector3.UP)) > 0.95:
		tangent = Vector3.RIGHT
	else:
		tangent = _safe_unit(wall_normal.cross(Vector3.UP), Vector3.RIGHT)
	# bitangent completes a right-handed frame inside the wall plane. For
	# vertical walls this resolves to ±UP (preserving the old "+y = climb up
	# the glass" semantic); for floor/ceiling walls it resolves to ±FORWARD,
	# so the snail moves along the plane instead of out of it.
	var bitangent: Vector3 = _safe_unit(tangent.cross(wall_normal), Vector3.UP)

	# Detritus seeking: if there's a waste particle near our wall, steer
	# toward it (within tangent-plane). Snails are the cleanup crew - they
	# detect detritus from a moderate distance and slow-crawl over to consume.
	# Same throttle as the predator scan — _direction stays set between
	# scans, so the snail continues crawling toward the last-detected target.
	if scan_due and _retreat_remaining <= 0.0:
		_check_waste_nearby(tangent, bitangent, dt)
	elif _retreat_remaining > 0.0 and _retreat_target != Vector3.INF:
		var to_cover: Vector3 = _retreat_target - global_position
		var rx: float = to_cover.dot(tangent)
		var ry: float = to_cover.dot(bitangent)
		var retreat_dir := Vector2(rx, ry)
		if retreat_dir.length() > 0.01:
			_steer_direction(retreat_dir.normalized(), dt)
			_paused = false

	# Wander drift — tiny continuous heading perturbation between major
	# turns so the crawl path curves naturally instead of straight-lining
	# from one turn to the next. The drift is sin-driven so it visibly
	# wanders S-shaped on a long crawl, with a small random component on
	# top so two snails on the same wall don't trace identical paths.
	# Skipped while pursuing food (we want a direct line) or retreating.
	if not _pursuing_waste and _retreat_remaining <= 0.0:
		_wander_phase += dt * 0.8
		var wander_amp: float = 0.018 * dt * 60.0  # framerate-independent
		var wander_angle: float = sin(_wander_phase) * wander_amp \
			+ randf_range(-wander_amp * 0.4, wander_amp * 0.4)
		_direction = _direction.rotated(wander_angle)
		if _direction.length_squared() > 1e-6:
			_direction = _direction.normalized()

	# Smoothly turn crawl heading toward the target direction.
	var facing_turn: float = wrapf(_direction.angle() - _facing.angle(), -PI, PI)
	_facing = Vector2.from_angle(_facing.angle() + clampf(facing_turn, -dt * FACING_TURN_RATE, dt * FACING_TURN_RATE))
	if _facing.length_squared() > 1e-6:
		_facing = _facing.normalized()

	# Foot-pulse motion. Phase advances at ~1.5 Hz; speed and shell-vertical
	# squash are modulated by sin(phase), creating a "creep" gait. Snails
	# move noticeably only on the forward stroke of the pulse.
	# Tilt is measured against the shell-up this surface wants, not world UP:
	# under the surface film the shell is SUPPOSED to hang down, and testing
	# against UP kept film snails in "righting" forever, never crawling.
	if absf(wall_normal.dot(Vector3.UP)) > 0.92:
		var shell_tilt: float = 1.0 - clampf(transform.basis.y.dot(_shell_up()), -1.0, 1.0)
		if shell_tilt > 0.26:
			_righting_remaining = maxf(_righting_remaining, 1.9)
	if _righting_remaining > 0.0:
		_righting_remaining = maxf(0.0, _righting_remaining - dt)
		_pulse_phase += dt * 0.45
		_apply_squash(1.0 + sin(_pulse_phase) * 0.04)
		# Keep the heading the body already has (model forward is +X). This
		# used to read basis.z and aim -Z at it, a target 180 degrees from
		# the current yaw every frame, so a righting snail spun in place.
		var rot_basis: Basis = transform.basis.orthonormalized()
		var flat_fwd: Vector3 = rot_basis.x - _shell_up() * rot_basis.x.dot(_shell_up())
		if flat_fwd.length_squared() < 1e-6:
			flat_fwd = tangent
		_slerp_rotation_toward(
			Basis.looking_at(flat_fwd.normalized(), _shell_up()) * MODEL_YAW,
			1.0 - exp(-RIGHTING_RATE * dt))
		_ensure_finite_transform()
		return
	if _paused:
		# Still pulse a little when paused (breathing).
		_pulse_phase += dt * 0.6
		var idle_squash: float = 1.0 + sin(_pulse_phase) * 0.04
		_apply_squash(idle_squash)
		_apply_wall_orientation(tangent * _facing.x + bitangent * _facing.y, dt)
		return

	# Pulse rate jumps when pursuing detritus - the snail visibly speeds up
	# toward food, which is the real "cleaner crew converging" pattern.
	var pulse_rate: float = 2.2 if _pursuing_waste else 1.35
	if _eating_pulse_remaining > 0.0 and not _pursuing_waste:
		pulse_rate = 4.6  # LIVING_MOTION #85 — in-place rasp while grazing
	_pulse_phase += dt * pulse_rate
	var pulse_factor: float = 0.5 + 0.5 * sin(_pulse_phase)  # 0..1
	var forward_stroke: float = maxf(0.0, sin(_pulse_phase))
	var speed_mult: float = 1.25 if _pursuing_waste else 1.0
	if _retreat_remaining > 0.0:
		speed_mult *= RETREAT_SPEED_MULT
	# Peristaltic foot wave drives glide on the forward stroke only (#22).
	var target_speed: float = SPEED * crawl_speed * speed_mult
	if _eating_pulse_remaining > 0.0 and _retreat_remaining <= 0.0:
		target_speed = 0.0
	# Tight turns shorten the glide while the head explores the new direction.
	var turn_alignment: float = clampf(_facing.dot(_direction), 0.0, 1.0)
	target_speed *= lerpf(0.35, 1.0, turn_alignment)
	_crawl_speed_smoothed = move_toward(
		_crawl_speed_smoothed, target_speed, 0.45 * dt)
	var gait_speed: float = _crawl_speed_smoothed * (0.28 + 0.72 * forward_stroke)
	var crawl_dir: Vector3 = tangent * _facing.x + bitangent * _facing.y
	if crawl_dir.length_squared() > 1e-6:
		crawl_dir = crawl_dir.normalized()
		var uphill: float = maxf(0.0, crawl_dir.dot(Vector3.UP))
		if uphill > 0.12:
			gait_speed *= lerpf(1.0, 0.58, clampf(uphill * 1.4, 0.0, 1.0))
			if randf() < dt * uphill * 0.08:
				gait_speed *= 0.35
		var pre_move: Vector3 = position
		position += crawl_dir * gait_speed * dt
		_apply_wall_orientation(crawl_dir, dt)
		_handle_boundary_bounce(tangent, bitangent, pre_move)
		# Stuck-detection. If the snail wanted to move (gait_speed
		# meaningful) but the boundary bounce / reclamp / hardscape pulled
		# us back to almost-the-same position, accumulate the stuck timer
		# and eventually force a turn. This generic version replaces
		# per-voxel hardscape scanning — catches any obstacle.
		# Progress counts from the last point the snail got 8 mm past, not
		# per frame: one frame of crawl is 1-2 mm, so the per-frame test
		# called every snail stuck and turned it at random every 1.4 s.
		if gait_speed > 0.02:
			if global_position.distance_squared_to(_last_progress_pos) >= STUCK_PROGRESS_MIN_SQ:
				_last_progress_pos = global_position
				_stuck_timer = 0.0
			else:
				_stuck_timer += dt
				if _stuck_timer > STUCK_THRESHOLD:
					_stuck_timer = 0.0
					_choose_new_direction()
					# Force unpause if _choose rolled a pause — being
					# stuck and then deciding to sit still reads as
					# broken; we want a heading change.
					_paused = false
					# Quick re-attempt so we don't sit still again.
					_t_until_turn = randf_range(0.4, 1.2)
	else:
		_apply_wall_orientation(tangent, dt)

	# Visual squash: subtle foot wave (decoupled from translation speed).
	var squash: float = 1.0 + (pulse_factor - 0.5) * 0.12
	_apply_squash(squash)

	# Soft spacing nudge (accumulated on scan ticks, eased here every frame).
	if _spacing_push.length_squared() > 1e-8:
		position += _spacing_push * clampf(dt * 14.0, 0.0, 1.0)
		_spacing_push = _spacing_push.lerp(Vector3.ZERO, 1.0 - exp(-dt * 10.0))

	_reclamp_to_footprint()
	if not _paused and gait_speed > 0.02:
		var wn := _world_node()
		if wn != null:
			var av = _aquarium_visuals()
			if av != null:
				# State-driven slime intensity. Real snails produce more
				# mucus when feeding (the rasping radula needs lubrication)
				# and less when just transiting. Pursuit-of-food mode
				# bumps the rate ~2×, recent eating pulse bumps it ~3×,
				# normal crawl uses the baseline rate.
				var rate: float = 0.32
				if _pursuing_waste:
					rate = 0.55
				if _eating_pulse_remaining > 0.0:
					rate = 0.90
				if randf() < dt * rate:
					_spawn_continuous_slime(av)
					av.record_compaction(global_position.x, global_position.z)
				if randf() < dt * 0.012:
					av.spawn_snail_bubble(global_position + wall_normal * 0.05)
		if wn != null and gait_speed > 0.025:
			if wn.has_method("spawn_creature_substrate_dust") and randf() < dt * 0.07:
				wn.spawn_creature_substrate_dust(global_position, 0.75)
			if wn.has_method("brush_plants_near") and randf() < dt * 0.14:
				wn.brush_plants_near(global_position, crawl_dir, gait_speed, 0.42)
	# Local spacing so wall snails don't visually stack into one clump. Runs on
	# the same 0.3 s scan cadence as the predator/food scans — it iterates all
	# sibling snails, so per-frame was wasteful; snails crawl slowly enough that
	# 0.3 s spacing updates are visually identical.
	if scan_due:
		_apply_local_spacing(tangent, bitangent)
	_ensure_finite_transform()


# ---- Shell condition ---------------------------------------------------------
#
# A snail shell is aragonite sitting in the water it lives in. Below about
# KH 3 — and worse below pH 7 — the water is undersaturated and starts taking
# the shell back, apex first, because the oldest whorls are the thinnest and
# have had the longest exposure. Every freshwater keeper has seen it: a white
# chalky spire, then pitting, then a hole at the tip.
#
# The tank already simulated KH and pH; nothing consumed them. This closes the
# loop, and it is the one care signal that is genuinely legible at a glance —
# you can see a water problem on the animals before you open a panel.
#
# Erosion is close to one-way. `_shell_scar` is the high-water mark of damage
# and it never recovers: fixing the water lets the snail re-deposit at the
# growing edge (condition climbs back toward the ceiling), but the pitted apex
# stays pitted. That asymmetry is the point — neglect leaves a mark.

# 1.0 pristine, 0.0 badly eroded.
var shell_condition: float = 1.0
# Worst damage ever taken. Caps how far shell_condition can recover.
var _shell_scar: float = 0.0
var _shell_voxels: Array[MeshInstance3D] = []
# Voxel base colors, captured before any chalking so recovery can restore them.
var _shell_base_colors: PackedColorArray = PackedColorArray()
var _shell_visual_step: int = -1
var _shell_check_t: float = 0.0
var _shell_warned: bool = false

# Water this soft starts dissolving shell; comfortably above it, nothing.
const KH_SAFE: float = 4.0
const KH_CRITICAL: float = 1.0
const PH_SAFE: float = 7.2
const PH_CRITICAL: float = 6.2
# Full-tilt erosion for a paper-thin shell, per second.
const SHELL_EROSION_RATE: float = 0.010
# Re-deposition is far slower than loss, and only up to the scar ceiling.
const SHELL_RECOVERY_RATE: float = 0.0022
# Carbonate (dGH-equivalent) a single adult shell pulls per second just
# existing, and the extra it pulls while actively re-depositing.
const SHELL_UPKEEP_DRAW: float = 0.00022
const SHELL_REPAIR_DRAW: float = 0.00060
const SHELL_CHECK_PERIOD: float = 2.0
# Chalk / pitting is restyled in this many discrete steps, so a slow slide
# does not re-tint voxels every couple of seconds.
const SHELL_VISUAL_STEPS: int = 5
# Bone white — what calcite looks like once the periostracum has gone.
const SHELL_CHALK: Color = Color(0.86, 0.85, 0.79)


# Called by world.gd once the shell geometry exists. Sorted smallest-first:
# box volume is a shape-agnostic proxy for whorl age, so the front of this
# array is the apex on a cone or tower and the inner coil on a ramshorn.
func register_shell_voxels(vox: Array) -> void:
	_shell_voxels.clear()
	_shell_base_colors = PackedColorArray()
	var typed: Array[MeshInstance3D] = []
	for v in vox:
		if is_instance_valid(v) and v is MeshInstance3D:
			typed.append(v as MeshInstance3D)
	typed.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool:
		return _voxel_volume(a) < _voxel_volume(b))
	_shell_voxels = typed
	for v in _shell_voxels:
		_shell_base_colors.append(_voxel_albedo(v))
	# Re-apply whatever damage a loaded save carried.
	_shell_visual_step = -1
	_apply_shell_visual()
	if shell_shape == "ramshorn":
		_apply_ramshorn_young_translucency()


static func _voxel_volume(mi: MeshInstance3D) -> float:
	if mi == null or not (mi.mesh is BoxMesh):
		return 0.0
	var sz: Vector3 = (mi.mesh as BoxMesh).size
	return sz.x * sz.y * sz.z


static func _voxel_albedo(mi: MeshInstance3D) -> Color:
	var m: Material = mi.material_override
	if m is ShaderMaterial:
		var v: Variant = (m as ShaderMaterial).get_shader_parameter("albedo")
		if v is Color:
			return v
	elif m is StandardMaterial3D:
		return (m as StandardMaterial3D).albedo_color
	return Color.WHITE


# How aggressive the water is toward calcium carbonate, 0..1.
static func shell_dissolution_pressure(kh: float, ph: float) -> float:
	var kh_p: float = clampf((KH_SAFE - kh) / maxf(0.01, KH_SAFE - KH_CRITICAL), 0.0, 1.0)
	var ph_p: float = clampf((PH_SAFE - ph) / maxf(0.01, PH_SAFE - PH_CRITICAL), 0.0, 1.0)
	# Acidity and low buffering compound: soft AND acid is far worse than
	# either alone, which is exactly the blackwater-tank failure mode.
	return clampf(maxf(kh_p, ph_p) * (0.65 + 0.55 * minf(kh_p, ph_p) + 0.35), 0.0, 1.0)


func _tick_shell_condition(dt: float, sim: Node) -> void:
	_shell_check_t += dt
	if _shell_check_t < SHELL_CHECK_PERIOD:
		return
	var elapsed: float = _shell_check_t
	_shell_check_t = 0.0
	if sim == null:
		return
	var wc: Variant = sim.get("water_chemistry")
	if wc == null:
		return
	var kh: float = float(wc.get("kh"))
	var ph: float = float(wc.get("ph"))
	var pressure: float = shell_dissolution_pressure(kh, ph)
	# A thick shell buys time, it does not grant immunity.
	var resist: float = lerpf(1.0, 0.28, clampf(shell_thickness, 0.0, 1.0))
	if pressure > 0.01:
		var loss: float = SHELL_EROSION_RATE * pressure * resist * elapsed
		shell_condition = clampf(shell_condition - loss, 0.0, 1.0)
		_shell_scar = maxf(_shell_scar, 1.0 - shell_condition)
	else:
		# Good water: re-deposit, but never past the damage already done.
		var ceiling: float = clampf(1.0 - _shell_scar * 0.75, 0.15, 1.0)
		if shell_condition < ceiling:
			shell_condition = minf(ceiling,
				shell_condition + SHELL_RECOVERY_RATE * elapsed)
			_draw_carbonate(wc, elapsed * SHELL_REPAIR_DRAW)
	# Ongoing shell maintenance and growth costs carbonate whatever the water
	# is doing. Scaled by body size, so a colony of big apple snails pulls the
	# buffer down far faster than a few bladder snails — and that draw is what
	# eventually erodes them. The loop closes on itself.
	_draw_carbonate(wc, elapsed * SHELL_UPKEEP_DRAW
		* shell_size * (0.35 if is_baby else 1.0))
	_apply_shell_visual()
	_maybe_warn_shell()


func _draw_carbonate(wc: Variant, amount: float) -> void:
	if wc == null or amount <= 0.0:
		return
	if wc.has_method("draw_carbonate"):
		wc.call("draw_carbonate", amount)


# One story-log line the first time a snail's shell visibly goes. This is the
# care nudge: the player sees a chalky snail and gets told why.
func _maybe_warn_shell() -> void:
	if _shell_warned or shell_condition > 0.62:
		return
	_shell_warned = true
	var sim: Node = _get_sim()
	if sim != null and sim.has_method("log_story_event"):
		sim.log_story_event(
			"%s's shell is going chalky at the tip — the water is too soft to hold it."
				% _ensure_named_str())


func _ensure_named_str() -> String:
	_ensure_named()
	return snail_name


# Restyle the shell for the current condition. Damage eats from the oldest
# whorls outward: chalk first, then pitting (the voxel shrinks), then the very
# tip is gone entirely.
func _apply_shell_visual() -> void:
	if _shell_voxels.is_empty():
		return
	var damage: float = clampf(1.0 - shell_condition, 0.0, 1.0)
	var step: int = int(round(damage * float(SHELL_VISUAL_STEPS)))
	if step == _shell_visual_step:
		return
	_shell_visual_step = step
	var frac: float = float(step) / float(SHELL_VISUAL_STEPS)
	var n: int = _shell_voxels.size()
	# Erosion reaches at most two thirds of the way down the shell — the
	# aperture lip is new growth and stays sound.
	var affected: int = int(round(float(n) * frac * 0.66))
	for i in n:
		var mi: MeshInstance3D = _shell_voxels[i]
		if mi == null or not is_instance_valid(mi):
			continue
		var base: Color = _shell_base_colors[i] if i < _shell_base_colors.size() else Color.WHITE
		if i >= affected:
			_set_voxel_albedo(mi, base)
			mi.visible = true
			mi.scale = Vector3.ONE
			continue
		# 0 at the erosion front, 1 at the apex — oldest tissue is worst hit.
		var depth: float = 1.0 - (float(i) / maxf(1.0, float(affected)))
		_set_voxel_albedo(mi, base.lerp(SHELL_CHALK, clampf(0.35 + depth * 0.65, 0.0, 1.0)))
		# Pitting: the worst-hit whorls physically lose material.
		var shrink: float = 1.0 - clampf((depth - 0.35) * 0.95, 0.0, 0.5)
		mi.scale = Vector3.ONE * shrink
		# Past the last step the apex has simply gone.
		mi.visible = not (step >= SHELL_VISUAL_STEPS and depth > 0.82)


# VoxelMat caches and SHARES materials by colour, so writing albedo straight
# onto material_override would chalk every creature in the tank that happens to
# use the same shade. Take a private copy the first time a voxel is actually
# restyled — only snails in bad water pay for it.
const _META_OWN_MAT: StringName = &"snail_own_shell_mat"


func _set_voxel_albedo(mi: MeshInstance3D, col: Color) -> void:
	var m: Material = mi.material_override
	if m == null:
		return
	if not mi.has_meta(_META_OWN_MAT):
		if _voxel_albedo(mi).is_equal_approx(col):
			return  # nothing to change; don't fork the shared material
		m = m.duplicate()
		mi.material_override = m
		mi.set_meta(_META_OWN_MAT, true)
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("albedo", col)
	elif m is StandardMaterial3D:
		(m as StandardMaterial3D).albedo_color = col


# Health consequence. A badly eroded snail is leaking body condition into
# repair and is not fit to breed.
func shell_breeding_ok() -> bool:
	return shell_condition > 0.45


# Weak attraction toward a nearby snail that is actively feeding. Only bites
# when this snail has nothing better to do and is hungry enough to care, so a
# fed colony still disperses normally.
# How far off the snail's own wall plane a candidate may sit and still count
# as "on the same surface". Shared by the food scan and the neighbour scan.
const OFF_PLANE_MAX: float = 1.5
const AGGREGATE_RADIUS: float = 2.2
const AGGREGATE_HUNGER_MIN: float = 0.35
const AGGREGATE_STEER: float = 0.35


func _follow_feeding_neighbour(tangent: Vector3, bitangent: Vector3, dt: float) -> void:
	if hunger < AGGREGATE_HUNGER_MIN or _clamped or _paused:
		return
	var best_n: Node3D = null
	var best_d2: float = AGGREGATE_RADIUS * AGGREGATE_RADIUS
	for other in get_tree().get_nodes_in_group("snails"):
		if other == self or not is_instance_valid(other) or not (other is Node3D):
			continue
		# Only follow a snail that is mid-rasp; a neighbour merely crawling
		# past carries no information about food.
		if float(other.get("_eating_pulse_remaining")) <= 0.0:
			continue
		var to_o: Vector3 = (other as Node3D).global_position - global_position
		# Same surface only — no pull through the glass to a snail on the floor.
		if absf(wall_normal.dot(to_o)) > OFF_PLANE_MAX:
			continue
		var d2: float = to_o.length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best_n = other as Node3D
	if best_n == null:
		return
	var to_n: Vector3 = best_n.global_position - global_position
	var local: Vector2 = Vector2(to_n.dot(tangent), to_n.dot(bitangent))
	if local.length_squared() < 1e-6:
		return
	# Hungrier snails commit harder to the trail.
	var pull: float = AGGREGATE_STEER * clampf(hunger, 0.0, 1.0)
	_steer_direction(_direction.lerp(local.normalized(), pull).normalized(), dt)


func _safe_unit(v: Vector3, fallback: Vector3) -> Vector3:
	if not v.is_finite() or v.length_squared() < 1e-8:
		if fallback.is_finite() and fallback.length_squared() > 1e-8:
			return fallback.normalized()
		return Vector3.UP
	return v.normalized()


func _sanitize_wall_normal() -> void:
	if wall_normal.is_finite() and wall_normal.length_squared() > 1e-8:
		wall_normal = wall_normal.normalized()
	else:
		wall_normal = Vector3.UP


func _ensure_finite_transform() -> void:
	var dirty: bool = false
	_sanitize_wall_normal()
	if not position.is_finite() or not global_position.is_finite():
		if global_position.is_finite():
			position = global_position
		else:
			position = Vector3.ZERO
		dirty = true
	if not scale.is_finite() or scale.x < 0.01 or scale.y < 0.01 or scale.z < 0.01:
		scale = Vector3.ONE * (0.5 if is_baby else 1.0)
		dirty = true
	if not quaternion.is_finite() or not transform.is_finite():
		var up: Vector3 = _shell_up()
		var fwd: Vector3 = _safe_unit(transform.basis.x, Vector3.FORWARD)
		quaternion = (Basis.looking_at(fwd, up) * MODEL_YAW).get_rotation_quaternion()
		dirty = true
	if _body != null and is_instance_valid(_body) and not _body.transform.is_finite():
		_body.transform = Transform3D.IDENTITY
		_blend_t = -1.0
		dirty = true
	if _foot_pivot != null and is_instance_valid(_foot_pivot) \
			and (not _foot_pivot.scale.is_finite() or _foot_pivot.scale.y < 0.01):
		_foot_pivot.scale = Vector3.ONE
		dirty = true
	if not _spacing_push.is_finite():
		_spacing_push = Vector3.ZERO
		dirty = true
	if _eye_stalks != null and is_instance_valid(_eye_stalks):
		if not _eye_stalks.scale.is_finite() or _eye_stalks.scale.y < 0.01:
			_eye_stalks.scale = Vector3.ONE
			dirty = true
		if not _eye_stalks.rotation.is_finite():
			_eye_stalks.rotation = Vector3.ZERO
			dirty = true
	if dirty and not _transform_warned:
		_transform_warned = true
		push_warning("[Snail] non-finite transform recovered")


func _check_waste_nearby(tangent: Vector3, bitangent: Vector3, dt: float) -> void:
	if hunger < 0.12 or _eating_pulse_remaining > 0.0:
		_pursuing_waste = false
		return
	# Scan the world for waste particles near our wall. If one is close
	# enough, point our motion toward it in the wall-tangent plane. When we
	# get very close, consume it (produces a tiny snail pellet).
	#
	# Cleaner-crew sequencing: snails can detect detritus from much further
	# than they used to (~5 units now) and they accelerate the crawl when
	# they're on a trail. The result is a visible "drift toward the corpse"
	# pattern with multiple snails converging on the same particle - real
	# Walstad cleanup behavior.
	var sim := _get_sim()
	if sim == null:
		return
	# Reject waste that's deep on the wrong side of our wall plane.
	# Without this, side-glass snails get lured by floor waste and vice
	# versa — the snail steers in the wall plane but the target is 5+
	# units away in the wall_normal axis, so they crawl uselessly toward
	# the projection. 1.5 units off-plane matches the comment that used
	# to claim this filter existed.
	var best: Node3D = null
	var best_d2: float = 5.0 * 5.0
	var waste_near: Array = sim.waste
	if sim.has_method("query_waste_in_radius"):
		waste_near = sim.query_waste_in_radius(global_position, 5.0)
	for w in waste_near:
		if not is_instance_valid(w):
			continue
		var to_w_pos: Vector3 = (w as Node3D).global_position - global_position
		if absf(wall_normal.dot(to_w_pos)) > OFF_PLANE_MAX:
			continue
		var d2: float = to_w_pos.length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best = w

	# If no waste is found, check for algae. Snails love algae!
	if best == null and sim.get("algae") != null:
		best_d2 = 5.0 * 5.0
		var algae_near: Array = sim.algae
		if sim.has_method("query_algae_in_radius"):
			algae_near = sim.query_algae_in_radius(global_position, 5.0)
		for a in algae_near:
			if not is_instance_valid(a) or (a.has_method("biomass") and a.biomass() <= 0):
				continue
			var to_a_pos: Vector3 = (a as Node3D).global_position - global_position
			if absf(wall_normal.dot(to_a_pos)) > OFF_PLANE_MAX:
				continue
			var d2: float = to_a_pos.length_squared()
			if d2 < best_d2:
				best_d2 = d2
				best = a
	# Living leaves supply surface film. Tissue is a last resort for very
	# hungry snails, and small establishing plants are spared that fallback.
	# Dense foliage makes encounter opportunities more frequent.
	var lush_plant_gate: float = 0.45
	var lush_biomass: int = int(sim.get("total_plant_biomass") if sim.get("total_plant_biomass") != null else 0)
	if lush_biomass > 250:
		lush_plant_gate = clampf(0.45 + (float(lush_biomass) - 250.0) / 500.0, 0.45, 0.85)
	if best == null and sim.get("plants") != null and randf() < lush_plant_gate:
		best_d2 = 2.8 * 2.8
		var plants_near: Array = SimGate.query_plants_in_radius(sim, global_position, 2.8, sim.plants)
		for p in plants_near:
			if not is_instance_valid(p):
				continue
			if not p.has_method("nibble") or p.biomass() <= 0 or (p is Plant and p.is_dying):
				continue
			var plant_site: Vector3 = p.surface_graze_site(global_position) if p is Plant else Vector3.INF
			if not plant_site.is_finite():
				if hunger <= 0.85 or p.biomass() < 8:
					continue
				plant_site = (p as Node3D).global_position
			var to_p_pos: Vector3 = plant_site - global_position
			if absf(wall_normal.dot(to_p_pos)) > OFF_PLANE_MAX:
				continue
			var d2p: float = to_p_pos.length_squared()
			if d2p < best_d2:
				best_d2 = d2p
				best = p
	# Rare climb floater roots (#36).
	if best == null and sim != null and randf() < 0.06:
		var w_sn: Node = sim.get_parent()
		if w_sn != null and w_sn.has_method("query_floaters_in_radius"):
			for fp in w_sn.query_floaters_in_radius(global_position, 1.8):
				if fp is FloatingPlant and (fp as FloatingPlant).root_length_current > 0.25:
					var d2f: float = fp.global_position.distance_squared_to(global_position)
					if d2f < best_d2:
						best_d2 = d2f
						best = fp

	# Nothing of its own to eat — follow a neighbour that IS eating. Real
	# snails pile onto a wafer within a minute, and they find it by tracking
	# each other's mucus trails, not by seeing the food. Doing it as a weak
	# pull toward whichever neighbour is mid-rasp reproduces the pile without
	# any explicit "go to the wafer" rule, and it costs one group scan.
	if best == null:
		_pursuing_waste = false
		# Colony feast: a melting plant draws the congregation in.
		var feast: Vector3 = ColonyMind.snail_feast_pull(sim, global_position)
		var feast_dir := Vector2(feast.dot(tangent), feast.dot(bitangent))
		if feast_dir.length() > 0.05:
			_steer_direction(feast_dir.normalized(), dt)
			_paused = false
			return
		_follow_feeding_neighbour(tangent, bitangent, dt)
		return
	# Compare in global space consistently — both endpoints in global, so
	# the snail's parent transform doesn't skew the comparison.
	var food_position: Vector3 = best.global_position
	if best is Plant:
		var leaf_site: Vector3 = (best as Plant).surface_graze_site(global_position)
		if leaf_site.is_finite():
			food_position = leaf_site
	var to_w: Vector3 = food_position - global_position
	# A leaf can be rasped within head reach, without occupying its voxel.
	var bite_reach: float = 0.45 if best is Plant else 0.25
	if to_w.length() < bite_reach:
		if best is WasteParticle:
			# It's waste — type-checked so we never try to erase a non-waste
			# node (algae / plant / floater) from the typed waste array.
			var nv_consumed: float = float(best.get("nutrient_value") if best.get("nutrient_value") != null else 0.1)
			sim.waste.erase(best)
			if sim.has_method("recycle_waste"):
				sim.recycle_waste(best as WasteParticle)
			else:
				(best as Node3D).queue_free()
			hunger = clampf(hunger - FEED_WASTE, 0.0, 1.0)
			# Detritivore → biofilm feedback. The snail's rasping breaks
			# the waste into bacteria-accessible fragments — biofilm grows
			# slightly faster, which in turn speeds the N-cycle. This is
			# the trophic level that makes a Walstad tank work.
			var wn_bio := _world_node()
			if wn_bio != null and wn_bio.has_method("boost_biofilm"):
				wn_bio.boost_biofilm(nv_consumed)
		else:
			var taken: int = 0
			var feeding_gain: float = FEED_PLANT
			if best is Plant:
				taken = (best as Plant).graze_surface_food(1, global_position, 0.5)
				if taken == 0 and hunger > 0.85:
					taken = (best as Plant).nibble(1)
			elif best.has_method("nibble"):
				taken = int(best.nibble(1))
				if not (best is FloatingPlant):
					feeding_gain = FEED_ALGAE
			if taken <= 0:
				_pursuing_waste = false
				return
			hunger = clampf(hunger - feeding_gain * float(taken), 0.0, 1.0)

		# Trigger the visible eating pulse — _apply_squash amplifies the
		# body wave for EATING_PULSE_DURATION so the bite reads as a
		# distinct beat instead of a silent consume.
		_eating_pulse_remaining = EATING_PULSE_DURATION
		# Tiny snail pellet on the substrate at our position.
		if sim.has_method("_spawn_waste"):
			sim._spawn_waste(global_position + Vector3(0, -0.05, 0), 0.04,
				WasteParticle.KIND_SNAIL)
		# Squeeze of slime at the bite point — real snails leave a thicker
		# mucus deposit where they've been actively rasping.
		var wn := _world_node()
		if wn != null:
			var av = _aquarium_visuals()
			if av != null:
				_spawn_continuous_slime(av)
		return
	# Project the to_w vector into wall-tangent space and override direction.
	var dx: float = to_w.dot(tangent)
	var dy: float = to_w.dot(bitangent)
	var dir := Vector2(dx, dy)
	if dir.length() > 0.01:
		_steer_direction(dir.normalized(), dt)
		_paused = false
		# Trail-mode flag: while pursuing, the foot pulse goes faster so the
		# snail visibly speeds up toward food. Reset by _choose_new_direction
		# once we lose sight of waste.
		_pursuing_waste = true


var _sim_driver_ref: Node = null

func _get_sim() -> Node:
	if _sim_driver_ref != null and is_instance_valid(_sim_driver_ref):
		return _sim_driver_ref
	var n: Node = get_parent()
	while n != null:
		var d := n.get_node_or_null("SimDriver")
		if d != null:
			_sim_driver_ref = d
			return d
		n = n.get_parent()
	return null


# Snap the logical pose to the current surface. On a surface change (blend =
# true) the visible Body then eases over from where it was last drawn; spawn
# and load pass false and simply appear in place.
func _sync_initial_orientation(blend: bool = true) -> void:
	var tangent: Vector3
	if absf(wall_normal.dot(Vector3.UP)) > 0.95:
		tangent = Vector3.RIGHT
	else:
		tangent = wall_normal.cross(Vector3.UP).normalized()
	var bitangent: Vector3 = tangent.cross(wall_normal).normalized()
	_apply_wall_orientation(tangent * _facing.x + bitangent * _facing.y, 1.0)
	if blend:
		_begin_surface_blend()


func _begin_surface_blend() -> void:
	if _body == null or not _visual_prev_valid or not is_inside_tree():
		return
	_blend_from = _visual_prev
	_blend_t = 0.0
	_apply_surface_blend()


# Runs first thing every tick, ahead of every early return, so a snail that
# clamps or freezes mid-transition still finishes the move.
func _tick_surface_blend(dt: float) -> void:
	if _body == null or not is_inside_tree():
		return
	if _blend_t >= 0.0:
		_blend_t += dt
		if _blend_t >= SURFACE_BLEND_S:
			_blend_t = -1.0
			_body.transform = Transform3D.IDENTITY
		else:
			_apply_surface_blend()
	_visual_prev = _body.global_transform
	_visual_prev_valid = true


func _apply_surface_blend() -> void:
	var u: float = smoothstep(0.0, 1.0, _blend_t / SURFACE_BLEND_S)
	var target: Transform3D = global_transform
	var shown: Transform3D = _blend_from.interpolate_with(target, u)
	var local: Transform3D = target.affine_inverse() * shown
	if local.is_finite():
		_body.transform = local
	else:
		_blend_t = -1.0
		_body.transform = Transform3D.IDENTITY


func is_surface_blending() -> bool:
	return _blend_t >= 0.0


# Wall transition probability. A snail that hits a corner only climbs /
# descends most of the time — sometimes they turn back, which keeps the
# population spread across multiple surfaces rather than draining onto
# the glass.
const WALL_TRANSITION_CHANCE: float = 0.80
# When transitioning, how far to nudge the snail onto the new wall so
# it doesn't immediately re-trigger the boundary handler.
const WALL_TRANSITION_NUDGE: float = 0.10


# How far the head or the tail reaches past the origin along the crawl axis,
# shell overhang included. With the head leading (#25) the body's long axis
# points at the floor while a snail climbs off it or heads down to it, so
# the floor corner has to keep the origin this high or the end whorl dips
# into the substrate.
func _body_half_length() -> float:
	return 0.27 * shell_size * absf(scale.x)


# Holistic #126 — transfer from one vertical glass face onto the adjacent
# face at a box or hex corner without jumping or cutting the interior.
func _try_transfer_adjacent_wall() -> bool:
	if absf(wall_normal.dot(Vector3.UP)) > 0.55:
		return false
	if _film_dwell > 0.0 or _attached_plant != null or _attached_lily_pad != null:
		return false
	var w := _world_node()
	if w == null or not w.has_method("tank_lateral_boundary_info"):
		return false
	var info: Dictionary = w.tank_lateral_boundary_info(global_position, 0.0)
	var nearest: Vector3 = info.get("inward", Vector3.ZERO)
	var clearance: float = float(info.get("clearance", 99.0))
	if not SnailSurface.should_transfer_wall(wall_normal, nearest, clearance):
		return false
	nearest = nearest.normalized()
	var old_n: Vector3 = wall_normal
	var old_pos: Vector3 = global_position
	global_position = SnailSurface.wrap_position_around_corner(
		global_position, old_n, nearest, WALL_TRANSITION_NUDGE)
	wall_normal = nearest
	_curved_attached = false
	_wall_anchor_offset = wall_normal.dot(global_position)
	# Re-project onto the new face so hex/box clamps don't yank through glass.
	if w.has_method("tank_lateral_boundary_info"):
		var after: Dictionary = w.tank_lateral_boundary_info(global_position, 0.0)
		var inward2: Vector3 = after.get("inward", nearest)
		var clear2: float = float(after.get("clearance", 0.0))
		if inward2.length_squared() > 0.01:
			inward2 = inward2.normalized()
			global_position -= inward2 * clear2
			wall_normal = inward2
			_wall_anchor_offset = wall_normal.dot(global_position)
	# Heading follows the new face; slight upward bias keeps motion readable.
	var tangent: Vector3
	if absf(wall_normal.dot(Vector3.UP)) > 0.95:
		tangent = Vector3.RIGHT
	else:
		tangent = wall_normal.cross(Vector3.UP).normalized()
	var bitangent: Vector3 = tangent.cross(wall_normal).normalized()
	var keep: Vector3 = tangent * _facing.x + bitangent * _facing.y
	if keep.length_squared() < 1e-6:
		keep = bitangent
	_direction = Vector2(keep.dot(tangent), keep.dot(bitangent))
	if _direction.length_squared() < 1e-6:
		_direction = Vector2(randf_range(-0.25, 0.25), 0.85).normalized()
	else:
		_direction = _direction.normalized()
	_facing = _direction
	_stuck_timer = 0.0
	_last_progress_pos = global_position
	_sync_initial_orientation()
	# Seed slime continuity so the next mark wraps the corner.
	_slime_prev_pos = old_pos
	_slime_prev_normal = old_n
	_slime_prev_valid = true
	return true


func _spawn_continuous_slime(av: Node) -> void:
	if av == null or not av.has_method("spawn_snail_slime_at"):
		if av != null and av.has_method("spawn_snail_slime"):
			av.spawn_snail_slime(global_position, wall_normal)
		_slime_prev_pos = global_position
		_slime_prev_normal = wall_normal
		_slime_prev_valid = true
		return
	var anchors: Array = [global_position + wall_normal * 0.02]
	if _slime_prev_valid:
		anchors = SnailSurface.slime_trail_anchors(
			_slime_prev_pos, _slime_prev_normal, global_position, wall_normal)
	for a in anchors:
		av.spawn_snail_slime_at(a as Vector3, wall_normal)
	_slime_prev_pos = global_position
	_slime_prev_normal = wall_normal
	_slime_prev_valid = true


# Try to climb from the substrate onto an adjacent vertical glass wall.
# Returns true if a transition happened. Called from the crawl path
# whenever the snail is within CLIMB_PROXIMITY of a tank wall — earlier
# this was hooked into _handle_boundary_bounce, but that path only
# triggers when the snail has pushed PAST the lateral boundary, and the
# reclamp keeps them clear of that boundary entirely. Proximity-based
# triggering means a substrate snail walking near the glass will reach
# the corner and start climbing as expected.
const CLIMB_PROXIMITY: float = 0.32

func _try_climb_onto_glass() -> bool:
	# Only meaningful for substrate snails.
	if absf(wall_normal.dot(Vector3.UP)) < 0.95:
		return false
	var w := _world_node()
	if w == null or not w.has_method("tank_lateral_boundary_info"):
		return false
	# `inward` points perpendicular to the closest tank wall, INTO the
	# tank interior. For an axis-aligned tank this is one of (±1,0,0) /
	# (0,0,±1); for cylinder/sphere it's the radial direction from the
	# tank's central axis to the wall surface.
	var info: Dictionary = w.tank_lateral_boundary_info(global_position, 0.0)
	var inward: Vector3 = info.get("inward", Vector3.ZERO)
	var clearance: float = float(info.get("clearance", 99.0))
	if inward.length_squared() < 0.1:
		return false
	# Only climb when we're within CLIMB_PROXIMITY of the wall.
	if clearance > CLIMB_PROXIMITY:
		return false
	inward = inward.normalized()
	# Detect curved vs flat walls. For axis-aligned (box) tanks `inward`
	# is close to a cardinal direction; for cylinder/sphere it points
	# radially at any angle.
	var max_axis: float = maxf(maxf(absf(inward.x), absf(inward.y)), absf(inward.z))
	var is_curved: bool = max_axis < 0.92
	if is_curved:
		# Only accept curved climbs on tank shapes that actually have a
		# well-defined curved wall surface — cylinder + sphere. Other
		# polygon tanks fall through to the flat-wall test instead.
		var shape_v: Variant = w.get("TANK_SHAPE")
		var shape: String = String(shape_v) if shape_v != null else "box"
		if shape != "cylinder" and shape != "sphere":
			return false
	if randf() > WALL_TRANSITION_CHANCE:
		return false

	# Commit the transition.
	wall_normal = inward
	_curved_attached = is_curved
	_attached_plant = null  # leaving any plant trunk attachment
	_attached_lily_pad = null
	# Snap Y just above the substrate so the snail visibly sits on the
	# glass right above the substrate-glass corner, its tail clear of the
	# gravel. The lateral X/Z stay where they are (we were already at the
	# boundary).
	var substrate_y: float = 1.6
	var sub_v: Variant = w.get("SUBSTRATE_DEPTH")
	if sub_v != null:
		substrate_y = float(sub_v)
	global_position.y = substrate_y + maxf(WALL_TRANSITION_NUDGE, _body_half_length())
	# Re-anchor the plane. _wall_anchor_offset is the projection of
	# position onto the new wall_normal — for flat walls this is the
	# fixed plane offset. For curved walls it's recomputed every tick
	# in _reclamp_to_footprint, but we set a sensible initial value.
	_wall_anchor_offset = wall_normal.dot(global_position)
	# For curved attaches, snap the snail to the actual wall surface
	# first by stepping outward (opposite of inward) by the clearance.
	if is_curved:
		global_position -= inward * clearance
	# Set heading to "climb up." On any vertical glass wall:
	#   tangent  = horizontal-in-wall  (depends on wall_normal)
	#   bitangent = world UP
	# so _facing.y > 0 → upward motion.
	_direction = Vector2(randf_range(-0.20, 0.20), 1.0).normalized()
	_facing = _direction
	# Reset stuck timer + force orientation re-sync immediately (not
	# deferred — the next crawl tick needs the correct basis).
	_stuck_timer = 0.0
	_last_progress_pos = global_position
	_sync_initial_orientation()
	return true


# True while the snail is gliding inverted under the surface film.
func on_surface_film() -> bool:
	return _film_dwell > 0.0


func _water_y() -> float:
	var w := _world_node()
	if w == null:
		return 6.5
	var v: Variant = w.get("WATER_HEIGHT")
	return 6.5 if v == null else float(v)


# Flip from vertical glass onto the underside of the water surface. Only
# fires for a snail that has actually climbed to the waterline, which is
# why it is cheap: the Y test rejects almost every caller immediately.
func _try_attach_to_surface_film() -> bool:
	if _film_dwell > 0.0:
		return false
	# Vertical surfaces only - a substrate snail is nowhere near the film.
	if absf(wall_normal.dot(Vector3.UP)) > 0.55:
		return false
	var water_y: float = _water_y()
	if global_position.y < water_y - FILM_REACH:
		return false
	# Heavier shells hang from surface tension less reliably.
	var chance: float = SnailSurface.film_attach_chance(
		FILM_ATTACH_CHANCE, shell_size, FILM_SIZE_PENALTY)
	if randf() > chance:
		return false

	wall_normal = Vector3.DOWN
	_curved_attached = false
	_attached_plant = null
	_attached_lily_pad = null
	_film_dwell = randf_range(FILM_DWELL_MIN, FILM_DWELL_MAX)
	# Hang just under the water plane, and step off the glass so the snail
	# reads as out on the film rather than still stuck to the corner.
	global_position.y = SnailSurface.film_plane_y(water_y, FILM_SUBMERGE)
	_wall_anchor_offset = wall_normal.dot(global_position)
	# Head away from the glass it just left, out across the film.
	_direction = Vector2(randf_range(-0.5, 0.5), 1.0).normalized()
	_facing = _direction
	_stuck_timer = 0.0
	_last_progress_pos = global_position
	_sync_initial_orientation()
	return true


# Let go of the film. Snails that drift back over a wall grab the glass;
# the rest simply sink, which is exactly what a released pond snail does.
func _release_surface_film() -> void:
	_film_dwell = 0.0
	var w := _world_node()
	var took_glass := false
	if w != null and w.has_method("tank_lateral_boundary_info"):
		var info: Dictionary = w.tank_lateral_boundary_info(global_position, 0.0)
		var inward: Vector3 = info.get("inward", Vector3.ZERO)
		if inward.length_squared() > 0.1 \
				and float(info.get("clearance", 99.0)) <= FILM_REACH:
			wall_normal = inward.normalized()
			_wall_anchor_offset = wall_normal.dot(global_position)
			# Nose down - it is coming off the surface, not climbing again.
			_direction = Vector2(randf_range(-0.30, 0.30), -1.0).normalized()
			took_glass = true
	if not took_glass:
		# Sink. The film anchor was DOWN·pos (= -film_y); flipping the normal
		# to UP without re-anchoring made the next reclamp project the snail
		# to y = -film_y, under the tank floor (CREATURE_MOTION #27). Anchor
		# on the substrate it falls to; _tick_sink drops it there shell-first
		# and the righting response turns it over once it lands.
		wall_normal = Vector3.UP
		_wall_anchor_offset = _substrate_y() + WALL_TRANSITION_NUDGE
		_sinking = true
		_sink_speed = 0.0
		var ang := randf() * TAU
		_direction = Vector2(cos(ang), sin(ang))
	_curved_attached = false
	_facing = _direction
	_stuck_timer = 0.0
	_last_progress_pos = global_position
	if took_glass:
		_sync_initial_orientation()


func _substrate_y() -> float:
	var w := _world_node()
	var v: Variant = w.get("SUBSTRATE_DEPTH") if w != null else null
	return 1.6 if v == null else float(v)


func _tick_sink(dt: float) -> void:
	_sink_speed = minf(SINK_SPEED, _sink_speed + SINK_ACCEL * dt)
	var p: Vector3 = global_position
	p.y = maxf(_wall_anchor_offset, p.y - _sink_speed * dt)
	var w := _world_node()
	if w != null:
		# XZ only: the volume clamp would also pull Y down off the film plane
		# in one step, which reads as a jump at the start of the fall.
		var body_r: float = shell_size * 0.10
		var c: Vector3 = SimGate.clamp_xyz_in_tank(w, p, body_r + 0.04, body_r)
		p.x = c.x
		p.z = c.z
	global_position = p
	_apply_squash(1.0)
	if p.y <= _wall_anchor_offset + 1e-4:
		_sinking = false
		_sink_speed = 0.0
		_stuck_timer = 0.0
		_last_progress_pos = global_position
		# Crawl off the way the body landed pointing, so righting is not
		# followed by a swivel. Floor frame: tangent +X, bitangent +Z.
		var fwd: Vector3 = transform.basis.x
		var heading := Vector2(fwd.x, fwd.z)
		if heading.length_squared() > 1e-4:
			_direction = heading.normalized()
			_facing = _direction


# Try to descend from a vertical glass wall down onto the substrate.
# Called periodically (scan_due) — a glass snail crawling along the
# substrate-glass corner doesn't go OUTSIDE the tank, so boundary_bounce
# never fires for them; this is the path that catches that case.
func _try_descend_to_substrate() -> bool:
	# Only meaningful for snails on vertical glass.
	if absf(wall_normal.dot(Vector3.UP)) > 0.55:
		return false
	var w := _world_node()
	if w == null:
		return false
	var substrate_y: float = 1.6
	var sub_v: Variant = w.get("SUBSTRATE_DEPTH")
	if sub_v != null:
		substrate_y = float(sub_v)
	# Only descend when we're already very close to the substrate floor:
	# head-first, that is when the head (not the origin) reaches it.
	if global_position.y > substrate_y + maxf(0.18, _body_half_length() + 0.04):
		return false
	if randf() > WALL_TRANSITION_CHANCE:
		return false
	# In bad water the colony stays on the glass, heading up, not down.
	if randf() < ColonyMind.snail_surface_bias(_get_sim()):
		return false

	# Commit the transition.
	var old_wall_normal: Vector3 = wall_normal
	wall_normal = Vector3.UP
	_curved_attached = false  # substrate is flat
	_attached_plant = null
	_attached_lily_pad = null
	# Land just above the substrate, and nudge slightly AWAY from the
	# old glass so the next tick doesn't immediately re-trigger climb.
	global_position.y = substrate_y + WALL_TRANSITION_NUDGE
	global_position += old_wall_normal * WALL_TRANSITION_NUDGE
	# Re-clamp inside the tank in case the nudge pushed us out.
	global_position = SimGate.clamp_xyz_in_tank(w, global_position, 0.30, 0.10)
	_wall_anchor_offset = wall_normal.dot(global_position)
	# On the substrate: tangent = RIGHT, bitangent = RIGHT × UP = (0,0,-1).
	# We want to head AWAY from the glass we just descended from. The
	# old wall_normal was the perpendicular-into-tank direction of that
	# glass, so moving in +old_wall_normal moves us into the tank.
	var new_tangent: Vector3 = Vector3.RIGHT
	var new_bitangent: Vector3 = new_tangent.cross(Vector3.UP).normalized()
	_direction = Vector2(
		old_wall_normal.dot(new_tangent),
		old_wall_normal.dot(new_bitangent))
	if _direction.length_squared() < 1e-6:
		_direction = Vector2(1.0, 0.0)
	_direction = _direction.normalized()
	_facing = _direction
	_stuck_timer = 0.0
	_last_progress_pos = global_position
	_sync_initial_orientation()
	return true


# Try to attach to a hardscape voxel (rock or driftwood) the snail is
# crawling near. Picks the closest hardscape voxel within HARDSCAPE_PROX,
# determines which face the snail is approaching from, and re-anchors
# wall_normal to that face's outward normal. Returns true on transition.
#
# Real freshwater snails (especially nerites, ramshorns) spend most of
# their grazing time on hardscape — that's where the biofilm + algae
# coats actually accumulate in a planted tank. Without this path the
# snails were stuck on the glass + substrate even when food was on the
# wood right next to them.
const HARDSCAPE_PROX: float = 0.42

func _try_attach_to_hardscape() -> bool:
	# Eligible from any starting wall. We skip if already on a curved
	# surface; "is on glass / substrate" is the only case currently.
	var sim := _get_sim()
	if sim == null:
		return false
	var root_v: Variant = sim.get("hardscape_root")
	if root_v == null or not (root_v is Node3D):
		return false
	var root: Node3D = root_v as Node3D
	if not is_instance_valid(root):
		return false
	var wn := _world_node()
	if wn != null and wn.has_method("query_build_shelter_near"):
		var bp: Vector3 = wn.query_build_shelter_near(global_position, HARDSCAPE_PROX + 0.6)
		if bp != Vector3.ZERO and randf() <= WALL_TRANSITION_CHANCE:
			_attached_lily_pad = null
			_attached_plant = null
			_curved_attached = false
			wall_normal = Vector3.UP
			global_position = bp + Vector3(0, 0.06, 0)
			_wall_anchor_offset = global_position.y
			var ang: float = randf() * TAU
			_direction = Vector2(cos(ang), sin(ang))
			_facing = _direction
			_stuck_timer = 0.0
			_last_progress_pos = global_position
			_sync_initial_orientation()
			return true
	# Walk hardscape voxels, find the closest one whose surface is within
	# HARDSCAPE_PROX of us. Capped iteration so a large hardscape doesn't
	# burn the tick.
	var children: Array = root.get_children()
	var n: int = mini(children.size(), 96)
	if n <= 0:
		return false
	var best: Node3D = null
	var best_d2: float = HARDSCAPE_PROX * HARDSCAPE_PROX
	for i in n:
		var h: Node3D = children[i] as Node3D
		if h == null or not is_instance_valid(h):
			continue
		var d2: float = (h.global_position - global_position).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best = h
	if best == null:
		return false
	if randf() > WALL_TRANSITION_CHANCE:
		return false

	# Figure out which face we're nearest. Treat the voxel as a box;
	# whichever component of (snail - voxel) has the largest absolute
	# value points to the dominant face.
	var rel: Vector3 = global_position - best.global_position
	var ax: float = absf(rel.x)
	var ay: float = absf(rel.y)
	var az: float = absf(rel.z)
	var face_normal: Vector3
	if ay >= ax and ay >= az:
		# Top or bottom face — snails almost always sit on the top, so
		# bias UP when the relative Y is near zero (avoid hanging from
		# the underside of a driftwood log).
		if rel.y >= -0.02:
			face_normal = Vector3.UP
		else:
			face_normal = Vector3.DOWN
	elif ax >= az:
		face_normal = Vector3.RIGHT if rel.x >= 0.0 else Vector3.LEFT
	else:
		face_normal = Vector3.BACK if rel.z >= 0.0 else Vector3.FORWARD

	# Snap onto that face. Approximate voxel half-size from its mesh; we
	# don't read the BoxMesh.size directly because Plant voxels could be
	# multimeshed (no per-voxel mesh) — fall back to 0.25 as a typical
	# hardscape cube extent if we can't introspect.
	var voxel_half: float = 0.25
	var mi: MeshInstance3D = best as MeshInstance3D
	if mi != null and mi.mesh is BoxMesh:
		var bm: BoxMesh = mi.mesh as BoxMesh
		# Pick the half-size on the dominant axis.
		if face_normal.y != 0.0:
			voxel_half = bm.size.y * 0.5
		elif face_normal.x != 0.0:
			voxel_half = bm.size.x * 0.5
		else:
			voxel_half = bm.size.z * 0.5
	# New attach point: voxel center + face_normal * (half + small offset
	# so the snail's foot sits on the face surface, not inside it).
	var snail_offset: float = shell_size * 0.10 + 0.02
	var attach_pos: Vector3 = best.global_position + face_normal * (voxel_half + snail_offset)

	wall_normal = face_normal
	_curved_attached = false  # hardscape voxels have flat box faces
	_attached_plant = null
	_attached_lily_pad = null
	global_position = attach_pos
	_wall_anchor_offset = wall_normal.dot(global_position)
	# Pick a sensible initial heading on the new face. For top faces use
	# substrate-like tangent (RIGHT); for side faces, climb up first.
	if absf(face_normal.dot(Vector3.UP)) > 0.95:
		# Top of a rock — head in a random tangent direction.
		var ang: float = randf() * TAU
		_direction = Vector2(cos(ang), sin(ang))
	else:
		# Side face — head upward (positive bitangent ≡ UP for vertical
		# face_normals), with a small lateral random component.
		_direction = Vector2(randf_range(-0.30, 0.30), 1.0).normalized()
	_facing = _direction
	_stuck_timer = 0.0
	_last_progress_pos = global_position
	_sync_initial_orientation()
	return true


const LILY_PAD_PROX: float = 0.48

func _try_attach_to_lily_pad() -> bool:
	var w := _world_node()
	if w == null or not w.has_method("query_lily_pads_in_radius"):
		return false
	var water_y_v: Variant = w.get("WATER_HEIGHT")
	var water_y: float = 6.5 if water_y_v == null else float(water_y_v)
	if global_position.y < water_y - 0.65:
		return false
	var best: Node3D = null
	var best_d2: float = LILY_PAD_PROX * LILY_PAD_PROX
	for lp in w.query_lily_pads_in_radius(global_position, LILY_PAD_PROX):
		if not is_instance_valid(lp):
			continue
		var pad_pos: Vector3 = lp.global_position
		if lp.has_method("surface_rest_position"):
			pad_pos = lp.surface_rest_position()
		var dx: float = pad_pos.x - global_position.x
		var dz: float = pad_pos.z - global_position.z
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best = lp
	if best == null or randf() > WALL_TRANSITION_CHANCE:
		return false
	_attached_lily_pad = best
	_attached_plant = null
	_curved_attached = false
	wall_normal = Vector3.UP
	var pad_top: Vector3 = best.global_position
	if best.has_method("surface_rest_position"):
		pad_top = best.surface_rest_position()
	global_position = pad_top + Vector3(
		randf_range(-0.12, 0.12), 0.06, randf_range(-0.12, 0.12))
	_wall_anchor_offset = global_position.y
	_direction = Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6)).normalized()
	_facing = _direction
	_stuck_timer = 0.0
	_last_progress_pos = global_position
	_sync_initial_orientation()
	return true


# Try to attach to a plant the snail is crawling near. Treats each plant
# as a vertical cylinder (trunk) at plant.global_position; the snail
# attaches to the radial outward face when close enough. Once attached
# the wall_normal is the horizontal direction from the trunk axis toward
# the snail's position, so the snail crawls AROUND the stem (positive
# tangent) or UP/DOWN it (bitangent = UP for vertical wall normals).
const PLANT_PROX: float = 0.36
const PLANT_TRUNK_RADIUS: float = 0.18

func _try_attach_to_plant() -> bool:
	var sim := _get_sim()
	if sim == null:
		return false
	var plants_v: Variant = sim.get("plants")
	if plants_v == null or not (plants_v is Array):
		return false
	var plants_arr: Array = plants_v
	if plants_arr.is_empty():
		return false
	var best: Node3D = null
	var best_d2: float = PLANT_PROX * PLANT_PROX
	# Use the existing XZ grid; roster order must not hide nearby plants.
	plants_arr = SimGate.query_plants_in_radius(sim, global_position, PLANT_PROX, plants_arr)
	for p_v in plants_arr:
		if not is_instance_valid(p_v) or not (p_v is Node3D):
			continue
		var p: Node3D = p_v as Node3D
		# Project distance into the horizontal plane only — vertical
		# clearance is unbounded along the trunk's length.
		var dx: float = p.global_position.x - global_position.x
		var dz: float = p.global_position.z - global_position.z
		var d2_xz: float = dx * dx + dz * dz
		# Snail must also be within the plant's vertical extent (trunk
		# height). Read current_height if available; fall back to 4 voxels.
		var trunk_top: float = p.global_position.y + 0.32 * 4.0
		var ch_v: Variant = p.get("current_height")
		if p is Plant:
			trunk_top = (p as Plant).top_world_y()
		elif ch_v != null:
			trunk_top = p.global_position.y + 0.32 * float(int(ch_v))
		if global_position.y < p.global_position.y - 0.2 or global_position.y > trunk_top + 0.1:
			continue
		if d2_xz < best_d2:
			best_d2 = d2_xz
			best = p
	if best == null:
		return false
	if randf() > WALL_TRANSITION_CHANCE:
		return false

	# Compute the outward radial direction from trunk axis to snail.
	var radial: Vector3 = Vector3(
		global_position.x - best.global_position.x,
		0.0,
		global_position.z - best.global_position.z)
	if radial.length_squared() < 1e-4:
		# Snail is essentially ON the trunk axis — pick a random outward
		# direction so the new wall_normal is well-defined.
		var ang: float = randf() * TAU
		radial = Vector3(cos(ang), 0.0, sin(ang))
	radial = radial.normalized()

	# Wall normal = the outward radial direction (snail's shell points
	# outward from the trunk). The trunk is a per-plant cylinder, so
	# we track _attached_plant + clear _curved_attached (which is for
	# tank curves). _reclamp_to_footprint handles the plant case
	# separately by projecting back to the trunk surface each tick.
	wall_normal = radial
	_curved_attached = false
	_attached_plant = best
	_attached_lily_pad = null
	# Snap snail position to the trunk surface at the current Y.
	var snail_offset: float = shell_size * 0.10 + 0.02
	global_position = Vector3(
		best.global_position.x + radial.x * (PLANT_TRUNK_RADIUS + snail_offset),
		global_position.y,
		best.global_position.z + radial.z * (PLANT_TRUNK_RADIUS + snail_offset))
	_wall_anchor_offset = wall_normal.dot(global_position)
	# Head upward along the stem with a tiny lateral wobble — snails
	# climbing a plant typically work upward to reach the canopy where
	# the freshest algae lives.
	_direction = Vector2(randf_range(-0.25, 0.25), 1.0).normalized()
	_facing = _direction
	_stuck_timer = 0.0
	_last_progress_pos = global_position
	_sync_initial_orientation()
	return true


func _steer_direction(target: Vector2, dt: float) -> void:
	if target.length_squared() < 1e-6:
		return
	var current_angle: float = _direction.angle()
	var turn: float = wrapf(target.angle() - current_angle, -PI, PI)
	_direction = Vector2.from_angle(current_angle + clampf(turn, -dt * STEER_RATE, dt * STEER_RATE))


func _shell_up() -> Vector3:
	# Dorsal axis: world-up on the substrate, INTO the tank on vertical
	# glass. wall_normal is stored as the inward normal of the glass
	# (perpendicular pointing INTO the tank from the wall surface), and
	# Basis.looking_at(forward, up) aligns local +Y with `up`. The snail
	# body builds its shell at local +Y, so shell_up must equal the
	# inward normal = wall_normal itself, NOT its negation.
	#
	# The previous version returned -wall_normal, which put the shell on
	# the OUTWARD side of the snail — i.e. embedded in the glass with
	# the foot pointing INTO the tank. Reads as "snail facing wrong way."
	#
	# NB the sign matters on a vertical normal, it is not always UP. A snail
	# gliding along the UNDERSIDE of the surface film has wall_normal = DOWN
	# (the inward normal of the film points down into the water), and its
	# shell hangs beneath its foot. Returning a bare Vector3.UP here would
	# stand those snails upright on top of the water instead of inverting
	# them under it.
	if wall_normal.length_squared() < 1e-8:
		return Vector3.UP
	return SnailSurface.shell_up_for(wall_normal)


func _slerp_rotation_toward(target_basis: Basis, blend: float) -> void:
	# Foot-pulse squash uses non-uniform scale; never slerp transform.basis
	# directly or Godot warns that the basis must be normalized to cast to
	# a quaternion. Drive rotation separately so _apply_squash keeps working.
	if not target_basis.is_finite():
		return
	blend = clampf(blend, 0.0, 1.0)
	var target_q: Quaternion = target_basis.get_rotation_quaternion()
	var current_q: Quaternion = transform.basis.get_rotation_quaternion()
	if not current_q.is_finite():
		quaternion = target_q
		return
	quaternion = current_q.slerp(target_q, blend)


func _apply_wall_orientation(crawl_hint: Vector3, dt: float) -> void:
	var crawl_dir: Vector3 = crawl_hint
	if crawl_dir.length_squared() < 1e-6:
		return
	crawl_dir = crawl_dir.normalized()
	var up: Vector3 = _shell_up()
	if absf(crawl_dir.dot(up)) > 0.92:
		var tangent: Vector3 = wall_normal.cross(Vector3.UP)
		if tangent.length_squared() < 1e-6:
			tangent = Vector3.RIGHT
		crawl_dir = tangent.normalized()
	# MODEL_YAW puts the head (+X) on the crawl direction, not -Z.
	var target_basis: Basis = Basis.looking_at(crawl_dir, up) * MODEL_YAW
	if not target_basis.is_finite():
		return
	var blend: float = clampf(dt * ORIENT_RATE, 0.0, 1.0)
	if blend >= 0.999:
		quaternion = target_basis.get_rotation_quaternion()
	else:
		_slerp_rotation_toward(target_basis, blend)


var _av_cached: Node = null


# Cached AquariumVisuals node — the per-tick string lookup (slime / compaction
# while crawling) is resolved once; the node is stable for the tank's life.
func _aquarium_visuals() -> Node:
	if _av_cached != null and is_instance_valid(_av_cached):
		return _av_cached
	var wn := _world_node()
	if wn != null:
		_av_cached = wn.get_node_or_null("AquariumVisuals")
	return _av_cached


func _world_node() -> Node:
	var sim := _get_sim()
	if sim == null:
		return null
	return sim.get_parent()


# Shape-aware bounds: the legacy wall_min/wall_max AABB lies outside hex,
# triangle, cylinder, and sphere glass. Crawl stays on the spawn wall plane
# but X/Y/Z are pulled back inside the tank footprint every frame.
func _reclamp_to_footprint() -> void:
	# Mid-fall the anchor is the landing plane; projecting onto it here (the
	# sim's periodic bounds pass calls this too) would teleport the snail
	# down. _tick_sink keeps it inside the glass until it lands.
	if _sinking:
		return
	# Under the film the snail is on a horizontal plane just below the water
	# surface. Hold that plane exactly, and let the normal tank clamp keep
	# it inside the walls, so it can glide right up to the glass.
	if _film_dwell > 0.0:
		var wf := _world_node()
		var film_y: float = SnailSurface.film_plane_y(_water_y(), FILM_SUBMERGE)
		global_position.y = film_y
		_film_dimple_t -= 0.1
		if _film_dimple_t <= 0.0:
			_film_dimple_t = 0.7
			if wf != null and wf.has_method("spawn_surface_dimple"):
				wf.spawn_surface_dimple(global_position, 0.18)
		if wf != null:
			var margin_f: float = 0.20 + shell_size * 0.05
			global_position = SimGate.clamp_xyz_in_tank(
				wf, global_position, margin_f, 0.0)
			global_position.y = film_y
		_wall_anchor_offset = wall_normal.dot(global_position)
		return

	var w := _world_node()
	# Tighter clamp margin so snails can actually crawl right up to the
	# glass surface (and approach hardscape voxels close enough to attach).
	# The previous 0.28 + shell_size*0.08 ≈ 0.34 kept them too far from
	# any wall to ever trigger the climb transition. Snail bodies are
	# small (shell_size * 0.20 across) so a margin matched to body_r is
	# plenty to keep voxels visibly inside the glass.
	var body_r: float = shell_size * 0.10
	var margin: float = body_r + 0.04
	if w == null:
		return
	if _attached_lily_pad != null:
		if not is_instance_valid(_attached_lily_pad):
			_attached_lily_pad = null
		else:
			var pad_top: Vector3 = _attached_lily_pad.global_position
			if _attached_lily_pad.has_method("surface_rest_position"):
				pad_top = _attached_lily_pad.surface_rest_position()
			global_position.x = clampf(
				global_position.x, pad_top.x - 0.28, pad_top.x + 0.28)
			global_position.z = clampf(
				global_position.z, pad_top.z - 0.28, pad_top.z + 0.28)
			global_position.y = pad_top.y + 0.06
			wall_normal = Vector3.UP
			_wall_anchor_offset = global_position.y
			return
	# Plant-attached path: the trunk is a per-plant cylinder, so we
	# project back onto its surface at the snail's current Y. Walk away
	# from this branch if the plant has been freed (grazed down, died,
	# tank reset). When that happens, drop the snail to substrate so it
	# doesn't get stuck in air.
	if _attached_plant != null:
		if not is_instance_valid(_attached_plant):
			_attached_plant = null
		else:
			var pp: Vector3 = _attached_plant.global_position
			# Outward radial direction from trunk axis to snail (XZ only).
			var rad: Vector3 = Vector3(
				global_position.x - pp.x, 0.0, global_position.z - pp.z)
			if rad.length_squared() < 1e-4:
				# Snail wandered into the trunk axis (rare). Pick the
				# old wall_normal direction as outward.
				rad = Vector3(wall_normal.x, 0.0, wall_normal.z)
				if rad.length_squared() < 1e-4:
					rad = Vector3.RIGHT
			rad = rad.normalized()
			# Snap XZ to the trunk surface.
			global_position.x = pp.x + rad.x * PLANT_TRUNK_RADIUS
			global_position.z = pp.z + rad.z * PLANT_TRUNK_RADIUS
			# Keep Y inside the trunk's vertical extent — if the snail
			# climbed off the top, treat it as a drop and clear the
			# attachment so the next scan tick can pick a new surface.
			var trunk_top: float = pp.y + 0.32 * 4.0
			var ch_v: Variant = _attached_plant.get("current_height")
			if _attached_plant is Plant:
				trunk_top = (_attached_plant as Plant).top_world_y()
			elif ch_v != null:
				trunk_top = pp.y + 0.32 * float(int(ch_v))
			if global_position.y > trunk_top + 0.05:
				_attached_plant = null  # off the top
			elif global_position.y < pp.y - 0.1:
				_attached_plant = null  # off the bottom
			else:
				wall_normal = rad
				_wall_anchor_offset = wall_normal.dot(global_position)
				return
	# Curved-wall path: cylinder, sphere, and polygon tanks (hex / triangle)
	# where the inward normal varies along each face.
	var tank_shape: String = String(w.get("TANK_SHAPE")) if w.get("TANK_SHAPE") != null else "box"
	var polygon_wall: bool = tank_shape == "hex" or tank_shape == "triangle"
	if (_curved_attached or polygon_wall) and w.has_method("tank_lateral_boundary_info"):
		var info: Dictionary = w.tank_lateral_boundary_info(global_position, 0.0)
		var inward: Vector3 = info.get("inward", Vector3.ZERO)
		var clearance: float = float(info.get("clearance", 0.0))
		if inward.length_squared() > 0.01:
			inward = inward.normalized()
			# Holistic #126 — at hex/box polygon corners, wrap onto the new
			# face instead of slamming the normal and chord-cutting interior.
			if absf(wall_normal.y) < 0.55 \
					and SnailSurface.should_transfer_wall(wall_normal, inward, clearance, 0.34):
				var old_n: Vector3 = wall_normal
				global_position = SnailSurface.wrap_position_around_corner(
					global_position, old_n, inward, 0.04)
				wall_normal = inward
				_wall_anchor_offset = wall_normal.dot(global_position)
				_slime_prev_pos = global_position
				_slime_prev_normal = old_n
				_slime_prev_valid = true
			else:
				# Project the snail onto the curve. clearance > 0 means we
				# drifted inward away from the wall; clearance < 0 means we
				# pushed through to the outside. Either way, subtract
				# `inward * clearance` to land on the surface.
				global_position -= inward * clearance
				# Soften normal flips so shell pose does not snap at seams.
				if wall_normal.dot(inward) < 0.92 and absf(wall_normal.y) < 0.55:
					wall_normal = SnailSurface.blend_wall_normal(wall_normal, inward, 0.45)
				else:
					wall_normal = inward
				_wall_anchor_offset = wall_normal.dot(global_position)
		# Clamp Y so we don't burrow into the substrate or break the
		# surface. Y stays whatever the crawl set it to within these
		# limits.
		var substrate_y_v: Variant = w.get("SUBSTRATE_DEPTH")
		var sub_y: float = 1.6 if substrate_y_v == null else float(substrate_y_v)
		var water_y_v: Variant = w.get("WATER_HEIGHT")
		var water_y: float = 6.5 if water_y_v == null else float(water_y_v)
		global_position.y = clampf(global_position.y, sub_y + 0.05, water_y - 0.10)
		return
	# Flat-wall + substrate path (unchanged): the wall is a fixed plane,
	# so we project onto _wall_anchor_offset and rely on clamp_xyz_in_tank
	# for tank-volume containment.
	if w != null:
		var plane_drift: float = wall_normal.dot(global_position) - _wall_anchor_offset
		if absf(plane_drift) > 1e-5:
			global_position -= wall_normal * plane_drift
		global_position = SimGate.clamp_xyz_in_tank(w, global_position, margin, body_r)
		plane_drift = wall_normal.dot(global_position) - _wall_anchor_offset
		global_position -= wall_normal * plane_drift
		if w.has_method("is_inside_tank_volume") \
				and not w.is_inside_tank_volume(
					global_position.x, global_position.y, global_position.z, margin * 0.35):
			var safe: Vector3 = w.clamp_xyz_in_tank(
				Vector3(0.0, global_position.y, 0.0), margin, body_r)
			global_position = safe
			global_position -= wall_normal * (
				wall_normal.dot(global_position) - _wall_anchor_offset)
		return


func _handle_boundary_bounce(_tangent: Vector3, _bitangent: Vector3, _pre_move: Vector3) -> void:
	var w := _world_node()
	if w != null and w.has_method("is_inside_tank_volume"):
		var margin: float = 0.28 + shell_size * 0.06
		if w.is_inside_tank_volume(
				global_position.x, global_position.y, global_position.z, margin * 0.35):
			return
		# (Substrate→glass climbing now lives on the scan-tick proximity
		# check, not here — the reclamp keeps substrate snails far enough
		# from the boundary that this branch never fires for them. This
		# path now only handles curved-tank wall slides.)
		# Hit the curved / polygon wall — slide along the glass tangent.
		var plane_slide := Vector2(_direction.x, _direction.y)
		if w.has_method("tank_lateral_boundary_info"):
			var info: Dictionary = w.tank_lateral_boundary_info(global_position, margin * 0.55)
			var inward: Vector3 = info.get("inward", Vector3.ZERO)
			inward.y = 0.0
			if inward.length_squared() > 1e-6:
				inward = inward.normalized()
				var tangent3: Vector3 = Vector3(-inward.z, 0.0, inward.x)
				if tangent3.dot(_tangent * _direction.x + _bitangent * _direction.y) < 0.0:
					tangent3 = -tangent3
				plane_slide = Vector2(
					tangent3.dot(_tangent),
					tangent3.dot(_bitangent))
		if plane_slide.length_squared() < 1e-6:
			plane_slide = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
		# Soften the boundary reflection. The previous 90° flip made every
		# wall hit read as a hard snap turn; a smaller randomized angle
		# (45..80°) on whichever side actually points back inward gives
		# the snail a smooth curl along the curved glass instead of a
		# right-angle clip.
		var turn_sign: float = 1.0 if randf() > 0.5 else -1.0
		var turn_angle: float = randf_range(PI * 0.25, PI * 0.45) * turn_sign
		plane_slide = plane_slide.rotated(turn_angle)
		if plane_slide.length_squared() > 1e-6:
			# Lerp the new heading in rather than snapping — _facing's
			# slerp will catch up, but the underlying _direction also
			# eases so the next few ticks don't fight the old direction.
			_direction = _direction.lerp(plane_slide.normalized(), 0.65)
			if _direction.length_squared() > 1e-6:
				_direction = _direction.normalized()
		_t_until_turn = minf(_t_until_turn, randf_range(2.5, 5.0))
		return
	if w == null:
		return


func _apply_squash(squash_y: float) -> void:
	# Foot-wave creep — instead of a single uniform Y squash (which read
	# as "bouncing block"), modulate three axes so the foot visibly
	# COMPRESSES on the back stroke and STRETCHES forward on the push.
	# Real snail crawl is a wave of muscular contraction running tail →
	# head; we approximate by tying the forward stretch to the same
	# _pulse_phase but at quarter-period offset so the foot lengthens just
	# as it pushes down. Width jitters slightly out of phase for the
	# side-to-side inching feel.
	#
	# Only the Foot pivot deforms (CREATURE_MOTION #28). The shell is calcite:
	# it used to squash and stretch with the whole node, and the predator
	# clamp set the whole snail to 0.35 tall in one frame. The root now
	# carries only the uniform growth scale; a clamp lowers the shell onto a
	# flattened foot through _tuck, eased in _tick_tuck.
	var base: float = 0.5 if is_baby else 1.0
	if is_baby:
		base = 0.5 + 0.5 * clampf(age / MATURITY_AGE, 0.0, 1.0)
	var grown: Vector3 = Vector3.ONE * base
	if grown.is_finite() and base > 0.01:
		scale = grown
	# Eating pulse — bigger compress/release during a consumption beat.
	var eat_amp: float = 1.0
	if _eating_pulse_remaining > 0.0:
		var ep_t: float = 1.0 - (_eating_pulse_remaining / EATING_PULSE_DURATION)
		# Bell curve over the eating window — peak amplitude mid-pulse.
		eat_amp = 1.0 + 0.30 * sin(clampf(ep_t, 0.0, 1.0) * PI)
	# A tucked foot is pulled in, not crawling: the wave fades with the tuck
	# and the foot draws in a little under the shell.
	var wave: float = eat_amp * (1.0 - _tuck)
	# Model frame: +X is forward. Creep stretches forward on the push (sin
	# of phase + π/2) and squashes back; Z is the side shimmy.
	var creep_x: float = (1.0 + sin(_pulse_phase + PI * 0.5) * 0.10 * wave) \
		* lerpf(1.0, 0.8, _tuck)
	var shimmy_z: float = (1.0 + sin(_pulse_phase * 0.65 + 0.7) * 0.04 * wave) \
		* lerpf(1.0, 0.85, _tuck)
	# Y squash: the original foot pulse, amplified by eating, flattened by
	# the clamp. The Foot pivot sits at the sole, so the sole stays put.
	var y_axis: float = (1.0 + (squash_y - 1.0) * eat_amp) * lerpf(1.0, CLAMP_FOOT_Y, _tuck)
	if _foot_pivot != null:
		var fs: Vector3 = Vector3(creep_x, y_axis, shimmy_z)
		if fs.is_finite() and fs.x > 0.01 and fs.y > 0.01 and fs.z > 0.01:
			_foot_pivot.scale = fs
	# Shell drop / rock / swing live in `_tick_shell_swing` (#567 / #576).


# Ease the shell tuck toward the current threat level: in fast, out slow.
func _tick_tuck(dt: float) -> void:
	# #576: tentacles lead (~0.15 s via eye retract); foot/head follow next.
	if _clamped or _sinking:
		_clamp_age += dt
	else:
		_clamp_age = 0.0
	var target: float = 0.0
	if _clamped or _sinking:
		# Foot/head follow immediately (eyes lead visually via faster retract);
		# operculum waits on `_clamp_age` in `_tick_operculum` (#576).
		target = 1.0
	elif _fish_hover_freeze:
		target = HOVER_TUCK
	var rate: float = TUCK_IN_RATE if target > _tuck else TUCK_OUT_RATE
	_tuck = lerpf(_tuck, target, 1.0 - exp(-rate * dt))


# #565 / #566: scroll dark bands along the sole; foot volume already pulses
# in `_apply_squash` (forward stretch + Y squash, shell undeformed).
func _ensure_pedal_bands() -> void:
	_pedal_bands.clear()
	if _foot_pivot == null:
		return
	var host: Node3D = _foot_pivot.get_node_or_null("GlassFootPad") as Node3D
	if host == null:
		host = _foot_pivot
	# Rebuild if a previous bind left bands behind.
	for child in host.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("PedalBand"):
			child.queue_free()
	var band_mat := StandardMaterial3D.new()
	band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	band_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	band_mat.albedo_color = Color(0.12, 0.14, 0.11, 0.55)
	band_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ss: float = maxf(shell_size, 0.35)
	for i in 4:
		var band := MeshInstance3D.new()
		band.name = "PedalBand%d" % i
		var box := BoxMesh.new()
		box.size = Vector3(0.04 * ss, 0.008 * ss, 0.16 * ss)
		band.mesh = box
		band.material_override = band_mat
		host.add_child(band)
		_pedal_bands.append(band)


func _tick_pedal_waves(_dt: float) -> void:
	if _pedal_bands.is_empty():
		return
	# Hide during surface blends / clamps so band AABBs never pierce glass/floor.
	var bands_on: bool = not _clamped and not _sinking and _tuck < 0.55 \
		and _wall_transition_cooldown <= 0.0 \
		and not (has_method("is_surface_blending") and is_surface_blending())
	var crawl: float = 0.0 if not bands_on else \
		clampf(_crawl_speed_smoothed / maxf(SPEED * crawl_speed, 0.02), 0.0, 1.0)
	var amp: float = lerpf(0.15, 1.0, crawl)
	var span: float = 0.22 * maxf(shell_size, 0.35)
	for i in _pedal_bands.size():
		var band: MeshInstance3D = _pedal_bands[i] as MeshInstance3D
		if band == null or not is_instance_valid(band):
			continue
		# Bands travel headward (+X) with the pedal wave (or reverse for nerites).
		var u: float = fposmod(_pulse_phase * _pedal_dir / TAU + float(i) / float(_pedal_bands.size()), 1.0)
		band.position = Vector3((u - 0.5) * span * 2.0, 0.018 * shell_size, 0.0)
		band.visible = bands_on and amp > 0.08
		band.scale = Vector3(1.0, lerpf(0.35, 1.0, amp), 1.0)


# #567: shell rocks 2–4° with each foot pulse; swings then settles after turns.
func _tick_shell_swing(dt: float) -> void:
	if _shell_pivot == null:
		return
	# Quiet the rock during surface blends / righting so the shell never
	# dips through the floor or glass (penetration smoke).
	var quiet: bool = _clamped or _sinking or _paused or _righting_remaining > 0.0 \
		or (has_method("is_surface_blending") and is_surface_blending()) \
		or _wall_transition_cooldown > 0.0
	var facing_a: float = _facing.angle()
	var d_yaw: float = wrapf(facing_a - _facing_angle_prev, -PI, PI)
	_facing_angle_prev = facing_a
	if quiet:
		_shell_rock = lerpf(_shell_rock, 0.0, 1.0 - exp(-dt * 14.0))
		_shell_swing = lerpf(_shell_swing, 0.0, 1.0 - exp(-dt * 14.0))
		_shell_swing_vel = 0.0
	else:
		var pulse_rock: float = sin(_pulse_phase) * deg_to_rad(2.5) * (1.0 - _tuck)
		_shell_rock = lerpf(_shell_rock, pulse_rock, 1.0 - exp(-dt * 6.0))
		# Impulse the swing spring when the head turns; settle in 0.3–0.6 s.
		_shell_swing_vel += d_yaw * 2.8
		_shell_swing_vel += -_shell_swing * 18.0 * dt
		_shell_swing_vel *= exp(-dt * 5.5)
		_shell_swing += _shell_swing_vel * dt
		_shell_swing = clampf(_shell_swing, -0.35, 0.35)
	var tuck_drop: float = -_tuck * SHELL_TUCK_DROP * shell_size
	_shell_pivot.position.y = tuck_drop
	_shell_pivot.rotation.x = _shell_rock
	_shell_pivot.rotation.y = _shell_swing * (1.0 - _tuck)


func _count_snails() -> int:
	# Count all Snail siblings under our parent (the Snails container).
	# Includes egg sacs - we don't want to lay more if the wall is already
	# covered in pending eggs.
	var parent := get_parent()
	if parent == null:
		return 0
	return parent.get_child_count()


func _lay_egg_sac() -> void:
	# VISUAL_TRUTH #322 — nerite egg dots are static (no hatch in freshwater).
	if _is_nerite_snail():
		_lay_nerite_static_clutch()
		return
	# Spawn an egg sac that inherits our shell genome with mutation. The baby
	# that hatches will look like a drifted-color child of this snail.
	var sac := Node3D.new()
	sac.set_script(load("res://scripts/snail_egg.gd"))
	get_parent().add_child(sac)
	sac.position = position + wall_normal * 0.04
	var w := _world_node()
	sac.global_position = SimGate.clamp_xyz_in_tank(
		w, sac.global_position, 0.30, shell_size * 0.08)
	if shell_shape == "apple":
		# Mystery / apple clutches sit above the waterline (#322).
		var gp: Vector3 = sac.global_position
		gp.y = _water_y() + 0.11 + randf_range(-0.02, 0.05)
		gp = SimGate.clamp_xyz_in_tank(w, gp, 0.30, shell_size * 0.08)
		sac.global_position = gp
	sac.set("wall_normal", wall_normal)
	sac.set("wall_min", wall_min)
	sac.set("wall_max", wall_max)
	# REAL_TANK_FIDELITY #103–104 — clutch morph by species.
	var clutch: String = "disc" if shell_shape == "ramshorn" else "sausage"
	sac.set("clutch_morph", clutch)
	sac.set("clutch_scale", 0.55 if clutch == "disc" else 0.85)
	if shell_shape == "apple":
		sac.set("clutch_scale", 0.95)
	# Inherit shell traits with mutation. Color drift ~0.18 per generation;
	# size mutation small so the trend is mostly visual.
	var color_muta := 0.18
	var new_color: Color = shell_color.lerp(
		Color(randf(), randf() * 0.6 + 0.2, randf()), color_muta)
	var pressure: Dictionary = EvolutionPressure.sample_from_sim(_get_sim(), position)
	new_color = EvolutionPressure.apply_snail_shell_color(new_color, pressure)
	var new_size: float = clampf(shell_size + randf_range(-0.08, 0.08), 0.65, 1.5)
	var new_shape: String = _mutate_shell_shape(shell_shape)
	# Environmental nudge: saltwater occasionally favors tall marine spires
	# (cerith / trumpet) or a flared conch lip; rich substrate grows shells
	# with more whorls.
	var is_salt: bool = bool(pressure.get("saltwater", false))
	if is_salt and randf() < 0.05:
		new_shape = "tower" if randf() < 0.6 else "conch"
	var sub: float = float(pressure.get("substrate", 0.5))
	var new_spines: float = clampf(shell_spines + randf_range(-0.12, 0.12), 0.0, 1.0)
	var new_toxin: float = clampf(toxin_level + randf_range(-0.10, 0.10), 0.0, 1.0)
	var new_spire: float = clampf(spire_height + randf_range(-0.12, 0.12)
		+ (0.25 if new_shape == "tower" else 0.0), 0.4, 2.0)
	var new_flare: float = clampf(aperture_flare + randf_range(-0.10, 0.10)
		+ (0.3 if new_shape == "conch" else 0.0), 0.0, 1.0)
	var new_whorls: int = clampi(whorl_count + ((randi() % 3 - 1) if randf() < 0.15 else 0)
		+ (1 if sub > 0.6 and randf() < 0.3 else 0), 3, 8)
	sac.set("inherited_shell_color", new_color)
	sac.set("inherited_shell_size", new_size)
	sac.set("inherited_generation", generation + 1)
	sac.set("inherited_shell_shape", new_shape)
	sac.set("inherited_shell_spines", new_spines)
	sac.set("inherited_toxin_level", new_toxin)
	# New heritable traits: body color drifts slightly; banding color, crawl
	# speed, appetite, and lifespan pass through with small mutation so a
	# designed lineage stays recognisable but still evolves.
	sac.set("inherited_body_color", body_color.lerp(
		Color(randf() * 0.5, randf() * 0.4, randf() * 0.4), 0.08))
	sac.set("inherited_shell_accent_color", shell_accent_color)
	sac.set("inherited_crawl_speed", clampf(crawl_speed + randf_range(-0.1, 0.1), 0.3, 2.5))
	sac.set("inherited_appetite", clampf(appetite + randf_range(-0.08, 0.08), 0.4, 2.0))
	sac.set("inherited_max_age_s", maxf(60.0, max_age_s + randf_range(-30.0, 30.0)))
	# Expanded shell architecture drifts down the lineage too (pressure-nudged).
	sac.set("inherited_spire_height", new_spire)
	sac.set("inherited_whorl_count", new_whorls)
	sac.set("inherited_aperture_flare", new_flare)
	sac.set("inherited_operculum", operculum if randf() < 0.95 else not operculum)
	sac.set("inherited_shell_pattern", shell_pattern if randf() < 0.9 else randi() % 4)
	sac.set("inherited_shell_pattern_scale",
		clampf(shell_pattern_scale + randf_range(-0.1, 0.1), 0.0, 1.0))
	# Aposematism: toxic lineages drift toward denser, bolder shell markings.
	sac.set("inherited_shell_pattern_density",
		clampf(shell_pattern_density + randf_range(-0.1, 0.1) + new_toxin * 0.12, 0.0, 1.0))
	# Shell wall thickness inherits with drift. Soft water is a real selection
	# pressure: parents that are visibly eroding bias their young thicker,
	# so a tank left soft breeds a heavier-shelled line over generations.
	var thick_bias: float = (1.0 - shell_condition) * 0.10
	sac.set("inherited_shell_thickness",
		clampf(shell_thickness + randf_range(-0.06, 0.06) + thick_bias, 0.05, 1.0))
	sac.set("inherited_parent_lineage", snail_name)
	sac.set("inherited_parent_keys", SpeciesLibScript.parent_keys_for_breeding([get_saved_genome()]))


func _mutate_shell_shape(base_shape: String) -> String:
	var shape: String = base_shape
	# Rare shape mutation keeps local lineages mostly coherent while allowing
	# long-run emergence of visibly distinct shell classes.
	if randf() < 0.08:
		var options: Array[String] = ["turbo", "trochus", "nassarius", "apple",
			"ramshorn", "tower", "limpet", "conch"]
		for _attempt in 5:
			var candidate: String = options[randi() % options.size()]
			if candidate != base_shape:
				shape = candidate
				break
	return shape


func _tick_eye_stalks(dt: float) -> void:
	if _eye_stalks == null:
		return
	_eye_phase += dt * 1.8
	# Scheduled retraction: every EYE_RETRACT_INTERVAL_*, briefly pull
	# the stalks in over EYE_RETRACT_DURATION before letting them re-
	# extend. Don't restart the cycle while we're already in a retract.
	if _eye_retract_remaining > 0.0:
		_eye_retract_remaining = maxf(0.0, _eye_retract_remaining - dt)
	else:
		_eye_retract_timer = maxf(0.0, _eye_retract_timer - dt)
		if _eye_retract_timer <= 0.0:
			_eye_retract_remaining = EYE_RETRACT_DURATION
			_eye_retract_timer = randf_range(
				EYE_RETRACT_INTERVAL_MIN, EYE_RETRACT_INTERVAL_MAX)
	# Stalk extension factor.
	#   1.0  fully extended (default)
	#   0.0  fully retracted (clamped or falling)
	# A pull (scheduled, predator flinch, hovering fish) holds the stalks in
	# at EYE_RETRACT_MIN for the retract window. The target used to be
	# applied directly, so a clamp pulled them in - and an unclamp shot them
	# back out - in one frame. Ease toward it instead: fast in, slow out.
	var ext_target: float = 1.0
	if _clamped or _sinking:
		ext_target = 0.0
	elif _eye_retract_remaining > 0.0:
		ext_target = EYE_RETRACT_MIN
	var ext_rate: float = EYE_RETRACT_RATE if ext_target < _eye_ext else EYE_EXTEND_RATE
	_eye_ext = lerpf(_eye_ext, ext_target, 1.0 - exp(-ext_rate * dt))
	var ext: float = _eye_ext
	# Base sway — slow resting wiggle, suppressed during retraction. The
	# pivot is in the model frame (head on +X): yaw is about Y, and pitch -
	# leaning fore and aft - is about Z, negative leaning forward.
	var yaw: float = sin(_eye_phase) * 0.18 * ext
	var pitch: float = sin(_eye_phase * 0.7 + 1.1) * 0.10 * ext
	# Crawl bias — when actively crawling, the eye stalks lean forward.
	# Stronger lean during fast pursuit-of-food crawl so the snail visibly
	# "leans into" the chase.
	if not _paused and not _clamped and _crawl_speed_smoothed > 0.02:
		var lean_strength: float = (0.30 if _pursuing_waste else 0.18) * ext
		pitch -= lean_strength
		# Yaw bias toward heading curve — if the snail is mid-turn the
		# stalks pre-point in the new direction, like a real snail
		# orienting before the body catches up. (tangent, bitangent) winds
		# clockwise seen from the shell side (tangent × bitangent is
		# -wall_normal), so a positive heading delta is a right turn: a
		# negative yaw about the shell-up axis.
		var turn_lean: float = clampf(
			-wrapf(_direction.angle() - _facing.angle(), -PI, PI), -1.0, 1.0)
		yaw += turn_lean * 0.22 * ext
	else:
		# Paused: wider scan amplitude — looking around for food / threats.
		# Random saccades stacked on the base sway every ~2.4 s.
		_eye_scan_t -= dt
		if _eye_scan_t <= 0.0:
			_eye_scan_t = randf_range(1.8, 3.4)
			_eye_scan_target = Vector2(
				randf_range(-0.32, 0.32),
				randf_range(-0.15, 0.18))
		# Decay scan target toward 0 so the saccade is a brief twitch
		# rather than a permanent head-cock.
		_eye_scan_target = _eye_scan_target.lerp(Vector2.ZERO, 1.0 - exp(-dt * 1.2))
		yaw += _eye_scan_target.x * ext
		pitch += _eye_scan_target.y * ext
	_eye_stalks.rotation.y = yaw
	_eye_stalks.rotation.z = pitch
	# Scale the stalks along Y so they visually pull into the body
	# during retraction. Width stays steady so they don't look thinner.
	var stalk_scale_y: float = lerpf(0.1, 1.0, ext)
	if is_finite(stalk_scale_y):
		_eye_stalks.scale = Vector3(1.0, stalk_scale_y, 1.0)


func _shows_aperture_operculum() -> bool:
	return operculum or shell_shape in _APERTURE_OPERCULATE_SHAPES


func _ensure_aperture_operculum() -> void:
	if not _shows_aperture_operculum() or _operculum_pivot != null:
		return
	var parent: Node3D = _shell_pivot
	if parent == null:
		parent = _body if _body != null else self
	var pivot := Node3D.new()
	pivot.name = "Operculum"
	parent.add_child(pivot)
	var disc := MeshInstance3D.new()
	var ss: float = maxf(shell_size, 0.35)
	disc.mesh = VoxelMat.get_box(Vector3(0.11 * ss, 0.028 * ss, 0.09 * ss))
	disc.material_override = VoxelMat.make_fauna(shell_color.darkened(0.48))
	disc.position = Vector3(0.07 * ss, -0.04 * ss, 0.0)
	pivot.add_child(disc)
	_operculum_pivot = pivot
	pivot.visible = false


func _shell_pattern_dark() -> Color:
	if shell_accent_color.a > 0.5:
		return shell_accent_color
	return shell_color.darkened(0.24)


func _is_nerite_snail() -> bool:
	return shell_shape == "turbo" and operculum


func _ramshorn_youth_translucency() -> float:
	if shell_shape != "ramshorn":
		return 0.0
	if is_baby:
		return lerpf(0.58, 0.32, clampf(age / MATURITY_AGE, 0.0, 1.0))
	if age < MATURITY_AGE * 0.85:
		return lerpf(0.34, 0.0, clampf(age / (MATURITY_AGE * 0.85), 0.0, 1.0))
	if shell_thickness < 0.32:
		return 0.22
	return 0.0


func _apply_ramshorn_young_translucency() -> void:
	if shell_shape != "ramshorn":
		return
	var youth: float = _ramshorn_youth_translucency()
	var targets: Array[MeshInstance3D] = []
	for vi in _shell_voxels.size():
		var mi: MeshInstance3D = _shell_voxels[vi]
		if mi != null and is_instance_valid(mi):
			targets.append(mi)
	if _shell_pivot != null:
		for child in _shell_pivot.get_children():
			if child is MeshInstance3D and String(child.name).begins_with("RamshornSpiral"):
				targets.append(child as MeshInstance3D)
	for mi in targets:
		var base: Color = _voxel_albedo(mi)
		if youth <= 0.01:
			var opaque := Color(base.r, base.g, base.b, 0.72)
			if mi.material_override is ShaderMaterial:
				(mi.material_override as ShaderMaterial).set_shader_parameter("albedo", opaque)
			else:
				mi.material_override = VoxelMat.make_translucent(opaque)
			continue
		var alpha: float = lerpf(0.72, 0.32, youth)
		var tc := Color(base.r, base.g, base.b, alpha)
		if mi.material_override is ShaderMaterial:
			(mi.material_override as ShaderMaterial).set_shader_parameter("albedo", tc)
		else:
			mi.material_override = VoxelMat.make_translucent(tc)


# VISUAL_TRUTH #308 — replace coarse ramshorn stack with a thin planispiral cap.
func _ensure_ramshorn_truth() -> void:
	if _shell_pivot == null or shell_shape != "ramshorn":
		return
	for child in _shell_pivot.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("RamshornSpiral"):
			# Detach now: a queued node keeps its name until the frame ends,
			# and the replacement would be renamed out of this lookup.
			_shell_pivot.remove_child(child)
			child.queue_free()
	for mi in _shell_voxels:
		if mi != null and is_instance_valid(mi):
			mi.visible = false
	var ss: float = maxf(shell_size, 0.35)
	var dark: Color = _shell_pattern_dark()
	var band := func(i: int) -> Color:
		return shell_color if (i % 2) == 0 else dark
	var layers: Array = ramshorn_planispiral_layers(ss, whorl_count)
	for li in layers.size():
		var spec: Dictionary = layers[li]
		var band_i: int = int(spec.get("band_i", li))
		var sp := MeshInstance3D.new()
		sp.name = "RamshornSpiral%d" % li
		sp.mesh = VoxelMat.get_box(spec["size"])
		var col: Color = band.call(band_i)
		var youth: float = _ramshorn_youth_translucency()
		if youth > 0.01:
			sp.material_override = VoxelMat.make_translucent(
				Color(col.r, col.g, col.b, lerpf(0.88, 0.36, youth)))
		else:
			sp.material_override = VoxelMat.make_translucent(Color(col.r, col.g, col.b, 0.72))
		sp.position = spec["pos"]
		_shell_pivot.add_child(sp)
	_apply_ramshorn_young_translucency()


# VISUAL_TRUTH #322 — white nerite egg dots on wood / glass (static props).
func _lay_nerite_static_clutch() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var prop := Node3D.new()
	prop.name = "NeriteEggClutch"
	parent.add_child(prop)
	prop.position = position + wall_normal * 0.028
	var w := _world_node()
	prop.global_position = SimGate.clamp_xyz_in_tank(
		w, prop.global_position, 0.22, shell_size * 0.05)
	var dot_col: Color = Color8(246, 242, 232)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(get_instance_id()) ^ int(prop.get_instance_id())
	var dot_n: int = rng.randi_range(6, 11)
	for di in dot_n:
		var dot := MeshInstance3D.new()
		dot.name = "NeriteEggDot%d" % di
		var ds: float = rng.randf_range(0.018, 0.028)
		dot.mesh = VoxelMat.get_box(Vector3(ds, ds * 0.85, ds * 0.75))
		dot.material_override = VoxelMat.make_fauna(dot_col)
		var ang: float = rng.randf_range(-PI, PI)
		var rad: float = rng.randf_range(0.02, 0.11)
		dot.position = Vector3(cos(ang) * rad, rng.randf_range(-0.02, 0.03), sin(ang) * rad * 0.6)
		prop.add_child(dot)


func _nerite_pattern_name() -> String:
	if shell_pattern == 1:
		return NERITE_PATTERN_ZEBRA
	if shell_pattern == 2:
		return NERITE_PATTERN_SPOTTED
	if shell_pattern == 3:
		return NERITE_PATTERN_CHEVRON
	if operculum and shell_shape == "turbo":
		return nerite_pattern_for_id(get_instance_id())
	return ""


func _shows_nerite_pattern_overlay() -> bool:
	if shell_shape != "turbo":
		return false
	return shell_pattern > 0 or operculum


# VISUAL_TRUTH #309 — stripe / dot / chevron templates on the nerite cap.
func _ensure_nerite_pattern_overlay() -> void:
	if _shell_pivot == null or not _shows_nerite_pattern_overlay():
		return
	for child in _shell_pivot.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("NeritePat"):
			child.queue_free()
	var template: String = _nerite_pattern_name()
	if template == "":
		return
	var ss: float = maxf(shell_size, 0.35)
	var mark_col: Color = _shell_pattern_dark()
	var mark_mat: Material = VoxelMat.make_fauna(mark_col)
	match template:
		NERITE_PATTERN_ZEBRA:
			var stripe_n: int = clampi(2 + int(round(shell_pattern_density * 5.0)), 3, 7)
			var stripe_h: float = 0.01 + shell_pattern_scale * 0.012
			for si in stripe_n:
				var t: float = float(si) / float(maxi(1, stripe_n - 1))
				var stripe := MeshInstance3D.new()
				stripe.name = "NeritePatZ%d" % si
				var spread: float = lerpf(0.12, 0.22, t) * ss
				stripe.mesh = VoxelMat.get_box(Vector3(spread, stripe_h * ss, spread * 0.62))
				stripe.material_override = mark_mat
				stripe.position = Vector3(0.0, (0.04 + t * 0.14) * ss, 0.0)
				_shell_pivot.add_child(stripe)
		NERITE_PATTERN_SPOTTED:
			var spot_n: int = clampi(3 + int(round(shell_pattern_density * 5.0)), 3, 8)
			var spot_s: float = (0.018 + shell_pattern_scale * 0.022) * ss
			var rng := RandomNumberGenerator.new()
			rng.seed = int(get_instance_id()) & 0x7fffffff
			for pi in spot_n:
				var dot := MeshInstance3D.new()
				dot.name = "NeritePatS%d" % pi
				dot.mesh = VoxelMat.get_box(Vector3(spot_s, spot_s * 0.65, spot_s * 0.85))
				dot.material_override = mark_mat
				var ang: float = rng.randf_range(-PI, PI)
				var rad: float = rng.randf_range(0.04, 0.16) * ss
				dot.position = Vector3(
					cos(ang) * rad,
					rng.randf_range(0.05, 0.17) * ss,
					sin(ang) * rad * 0.55)
				_shell_pivot.add_child(dot)
		NERITE_PATTERN_CHEVRON:
			var row_n: int = clampi(3 + int(round(shell_pattern_density * 3.0)), 3, 6)
			var chev_w: float = (0.022 + shell_pattern_scale * 0.018) * ss
			for ci in row_n:
				var cy: float = (0.06 + float(ci) / float(maxi(1, row_n - 1)) * 0.10) * ss
				for side in [-1.0, 1.0]:
					var chev := MeshInstance3D.new()
					chev.name = "NeritePatC%d_%d" % [ci, int(side)]
					chev.mesh = VoxelMat.get_box(Vector3(chev_w, 0.014 * ss, chev_w * 0.85))
					chev.material_override = mark_mat
					chev.rotation.y = side * 0.62
					chev.position = Vector3(side * 0.07 * ss, cy, 0.0)
					_shell_pivot.add_child(chev)


# VISUAL_TRUTH #312 — wide low cone silhouette (distinct from turbo spire stacks).
func _ensure_limpet_glass_dome() -> void:
	if _shell_pivot == null or shell_shape != "limpet":
		return
	for child in _shell_pivot.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("LimpetDome"):
			# Detach now: a queued node keeps its name until the frame ends,
			# and the replacement would be renamed out of this lookup.
			_shell_pivot.remove_child(child)
			child.queue_free()
	var ss: float = maxf(shell_size, 0.35)
	var layers: Array = limpet_glass_dome_layers(ss)
	var light: Color = shell_color
	var dark: Color = _shell_pattern_dark()
	for li in layers.size():
		var spec: Dictionary = layers[li]
		var ring := MeshInstance3D.new()
		ring.name = "LimpetDome%d" % li
		ring.mesh = VoxelMat.get_box(spec["size"])
		var col: Color = light if li % 2 == 0 else dark
		ring.material_override = VoxelMat.make_translucent(Color(col.r, col.g, col.b, 0.62))
		ring.position = spec["pos"]
		_shell_pivot.add_child(ring)
	# Glass-reading skirt: one extra-wide base ring flat against the wall.
	var skirt := MeshInstance3D.new()
	skirt.name = "LimpetDomeSkirt"
	var skirt_s: float = 0.38 * ss
	skirt.mesh = VoxelMat.get_box(Vector3(skirt_s, 0.012 * ss, skirt_s * 0.82))
	skirt.material_override = VoxelMat.make_translucent(Color(light.r, light.g, light.b, 0.55))
	skirt.position = Vector3(0.0, 0.008 * ss, 0.0)
	_shell_pivot.add_child(skirt)


func _at_surface_for_air() -> bool:
	if shell_shape != "apple":
		return false
	if _film_dwell > 0.0:
		return true
	if absf(wall_normal.y) < 0.55:
		return SnailSurface.in_waterline_band(global_position.y, _water_y(), WATERLINE_BAND)
	return false


# VISUAL_TRUTH #310 — pulmonate breathing tube during waterline / film trips.
func _ensure_apple_siphon() -> void:
	if shell_shape != "apple" or _body == null:
		return
	var existing := _body.get_node_or_null("AppleSiphon") as MeshInstance3D
	if existing != null:
		_apple_siphon = existing
		return
	var ss: float = maxf(shell_size, 0.35)
	_apple_siphon = MeshInstance3D.new()
	_apple_siphon.name = "AppleSiphon"
	_apple_siphon.mesh = VoxelMat.get_box(Vector3(0.05 * ss, 0.032 * ss, 0.032 * ss))
	var sip_col: Color = body_color.lightened(0.12)
	_apple_siphon.material_override = VoxelMat.make_fauna(sip_col)
	_apple_siphon.position = Vector3(0.11 * ss, -0.03 * ss, 0.0)
	_apple_siphon.visible = false
	_body.add_child(_apple_siphon)


func _tick_apple_siphon(dt: float) -> void:
	_ensure_apple_siphon()
	if _apple_siphon == null:
		return
	var want: float = 0.0
	if _at_surface_for_air() and not _clamped and not _sinking and _tuck < 0.5:
		want = 1.0
	_apple_siphon_ext = lerpf(_apple_siphon_ext, want, 1.0 - exp(-dt * 6.5))
	_apple_siphon.visible = _apple_siphon_ext > 0.05
	if not _apple_siphon.visible:
		return
	var ss: float = maxf(shell_size, 0.35)
	var ext: float = _apple_siphon_ext
	_apple_siphon.scale = Vector3(lerpf(0.4, 1.75, ext), lerpf(0.85, 1.05, ext), 1.0)
	var base_x: float = 0.11 * ss
	_apple_siphon.position.x = base_x + 0.035 * ss * ext
	# Under the film the snail is inverted; point the tube toward the air gap.
	if SnailSurface.is_film_normal(wall_normal):
		_apple_siphon.rotation.x = lerpf(0.0, -0.55, ext)
	else:
		_apple_siphon.rotation.x = lerpf(0.0, 0.35, ext)


# VISUAL_TRUTH #311 — ruffled lip where the apple/mystery foot meets the glass.
func _ensure_foot_ruffle() -> void:
	_foot_ruffle.clear()
	if shell_shape != "apple" or _foot_pivot == null:
		return
	var host: Node3D = _foot_pivot.get_node_or_null("GlassFootPad") as Node3D
	if host == null:
		host = _foot_pivot
	for child in host.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("FootRuffle"):
			child.queue_free()
	var ss: float = maxf(shell_size, 0.35)
	var rim_col: Color = body_color.darkened(0.14)
	var half_w: float = 0.32 * ss * 1.35 * 0.5
	var ruffle_n: int = 11
	for i in ruffle_n:
		var ang: float = lerpf(-PI * 0.88, PI * 0.88, float(i) / float(maxi(1, ruffle_n - 1)))
		var lip := MeshInstance3D.new()
		lip.name = "FootRuffle%d" % i
		var wobble: float = 1.0 + sin(float(i) * 1.7) * 0.12
		lip.mesh = VoxelMat.get_box(Vector3(0.013 * ss * wobble, 0.02 * ss, 0.016 * ss))
		lip.material_override = VoxelMat.make_fauna(rim_col)
		lip.position = Vector3(
			sin(ang) * half_w * 1.04,
			0.006 * ss,
			cos(ang) * half_w * 0.36)
		host.add_child(lip)
		_foot_ruffle.append(lip)


func _tick_operculum(dt: float) -> void:
	_ensure_aperture_operculum()
	if _operculum_pivot == null or not _shows_aperture_operculum():
		return
	# #576 / #313: seal the aperture when retracted; full clamp still closes last.
	var want_closed: bool = false
	if _clamped:
		want_closed = _clamp_age >= 0.4
	elif _sinking:
		want_closed = true
	elif _tuck > 0.52:
		want_closed = true
	var target: float = 1.0 if want_closed else (0.5 if _fish_hover_freeze else 0.0)
	_operculum_ext = lerpf(_operculum_ext, target, 1.0 - exp(-dt * 9.0))
	_operculum_pivot.visible = _operculum_ext > 0.04
	_operculum_pivot.scale = Vector3(
		lerpf(0.65, 1.08, _operculum_ext),
		lerpf(0.4, 1.0, _operculum_ext),
		lerpf(0.35, 1.0, _operculum_ext),
	)


# Fast per-tick check for a predator inside the immediate-retract radius.
# Only the cheap distance loop here — the heavier "should clamp" decision
# stays on the 0.3 s scan tick in _check_predator_threat. Triggers an
# instant eye-stalk pull-in so a fish darting past gets a reactive read.
const _IMMEDIATE_RETRACT_RADIUS_SQ: float = 0.7 * 0.7

func _check_immediate_predator_retract() -> void:
	# Already retracting / clamped → nothing to do.
	if _clamped or _eye_retract_remaining > 0.0:
		return
	if _tentacle_react_delay > 0.0:
		return
	var sim := _get_sim()
	if sim == null:
		return
	# Bail fast when no snail-hunting fish are in the tank at all.
	var predator_count_v: Variant = sim.get("snail_predator_count")
	if predator_count_v != null and int(predator_count_v) == 0:
		return
	var self_pos: Vector3 = global_position
	var nearby: Array = sim.fish
	if sim.has_method("query_fish_in_radius"):
		nearby = sim.query_fish_in_radius(self_pos, _IMMEDIATE_RETRACT_RADIUS_SQ)
	for f in nearby:
		if not is_instance_valid(f):
			continue
		var is_pred_v: Variant = f.get("snail_predator")
		if is_pred_v == null or not bool(is_pred_v):
			continue
		var d2: float = (f.global_position - self_pos).length_squared()
		if d2 < _IMMEDIATE_RETRACT_RADIUS_SQ:
			# #348: tentacles withdraw after ~150 ms, not the same frame.
			_tentacle_react_delay = FishTiming.invert_react_seconds("snail", false)
			return


# Set _fish_hover_freeze when any (non-darting) fish is hovering close.
# Snails freeze entirely while this is true — separate from the predator
# clamp so a non-snail-eating tetra hovering above still triggers the
# "stay still until it moves on" reflex real snails have. Cheap: walks
# sim.fish but bails on first match; called only when scan_due fires.
const _HOVER_FREEZE_RADIUS_SQ: float = 1.2 * 1.2
const _HOVER_FREEZE_MAX_FISH_SPEED: float = 0.85

func _check_fish_hover_freeze() -> void:
	var sim := _get_sim()
	if sim == null:
		_fish_hover_freeze = false
		return
	var self_pos: Vector3 = global_position
	var nearby: Array = sim.fish
	if sim.has_method("query_fish_in_radius"):
		nearby = sim.query_fish_in_radius(self_pos, _HOVER_FREEZE_RADIUS_SQ)
	for f in nearby:
		if not is_instance_valid(f):
			continue
		# Only hovering fish (not zooming past) trigger the freeze.
		var sp_v: Variant = f.get("speed")
		if sp_v == null or float(sp_v) > _HOVER_FREEZE_MAX_FISH_SPEED:
			continue
		# Skip fry — too small to read as a threat.
		var mat_v: Variant = f.get("maturity")
		if mat_v != null and int(mat_v) == 0:  # MATURITY_FRY
			continue
		var d2: float = (f.global_position - self_pos).length_squared()
		if d2 < _HOVER_FREEZE_RADIUS_SQ:
			_fish_hover_freeze = true
			# Also pull the stalks in so the visual reads as "noticed it."
			if _eye_retract_remaining <= 0.0:
				_eye_retract_remaining = EYE_RETRACT_DURATION * 0.6
			return
	_fish_hover_freeze = false


func _check_predator_threat(dt: float) -> void:
	# Find the nearest fish with snail_predator == true (loach, puffer).
	# Clamp if any are inside CLAMP_RADIUS; otherwise tick down the
	# release grace so the snail doesn't instantly un-clamp when a fish
	# briefly passes by.
	var sim := _get_sim()
	if sim == null:
		_clamped = false
		return
	var threat_close: bool = false
	var radius_sq: float = CLAMP_RADIUS * CLAMP_RADIUS
	var nearest_threat: Node3D = null
	var nearest_d2: float = INF
	var nearby: Array = sim.fish
	if sim.has_method("query_fish_in_radius"):
		nearby = sim.query_fish_in_radius(global_position, radius_sq)
	for f in nearby:
		if not is_instance_valid(f):
			continue
		if not f.snail_predator:
			continue
		var d2: float = f.position.distance_squared_to(position)
		if d2 < nearest_d2:
			nearest_d2 = d2
			nearest_threat = f
		if d2 < radius_sq:
			threat_close = true
	if threat_close:
		_clamped = true
		_clamp_grace_remaining = CLAMP_RELEASE_GRACE
		_pursuing_waste = false
		_retreat_remaining = RETREAT_DURATION
		_retreat_target = _pick_hardscape_retreat_point(sim)
		if _retreat_target == Vector3.INF and nearest_threat != null:
			var away: Vector3 = (global_position - nearest_threat.global_position).normalized()
			if away.length_squared() > 0.001:
				_retreat_target = global_position + away * 1.2
	elif _clamped:
		_clamp_grace_remaining = maxf(0.0, _clamp_grace_remaining - dt)
		if _clamp_grace_remaining <= 0.0:
			_clamped = false


func _die_starved() -> void:
	# Starvation death. Drop an empty shell into the substrate drift
	# (REAL_TANK_FIDELITY #83/#109) plus a small detritus pellet, then free.
	var sim := _get_sim()
	var w := _world_node()
	if w != null and w.has_method("spawn_empty_snail_shell"):
		w.spawn_empty_snail_shell(global_position, shell_color, shell_size, shell_shape)
	elif sim != null and sim.has_method("_spawn_waste"):
		sim._spawn_waste(global_position + Vector3(0, -0.05, 0), 0.05,
			WasteParticle.KIND_SNAIL)
	if sim != null and sim.has_method("_spawn_waste"):
		sim._spawn_waste(global_position + Vector3(0, -0.05, 0), 0.04,
			WasteParticle.KIND_SNAIL)
	_return_shell_minerals()
	queue_free()


# Dissolving shell slowly returns calcium carbonate to the water + bed (#19).
func _return_shell_minerals() -> void:
	var sim := _get_sim()
	if sim == null:
		return
	if sim.water_chemistry != null and sim.water_chemistry.has_method("add_gh"):
		sim.water_chemistry.add_gh(0.01 if is_baby else 0.05)
	if sim.substrate != null:
		sim.substrate.add_at(global_position, 0.02)


func _choose_new_direction() -> void:
	# Clear cleaner-crew pursuit flag - if there was a waste trail nearby
	# we'd still be locked onto it via _check_waste_nearby. By the time
	# we get here we've either eaten the target or lost it.
	_pursuing_waste = false
	_t_until_turn = randf_range(TURN_INTERVAL_MIN, TURN_INTERVAL_MAX)
	var colony_sim: Node = _get_sim()
	# Colony stress: the congregation pulls into its shells together.
	if randf() < ColonyMind.snail_withdraw(colony_sim) * 0.35:
		_clamped = true
		_clamp_grace_remaining = CLAMP_RELEASE_GRACE * 4.0
	_paused = randf() < PAUSE_CHANCE
	if _paused:
		# Cap the pause to a short interval so it reads as "resting" not
		# "frozen." When the timer expires we run _choose_new_direction
		# again, which usually rolls a new heading rather than another
		# pause. (#107 — never fully stationary for long.)
		_t_until_turn = randf_range(PAUSE_DURATION_MIN, minf(PAUSE_DURATION_MAX, 1.8))
		return
	# REAL_TANK_FIDELITY #108 — occasional climb toward surface for air (pulmonate).
	# Bad water (low O2 / ammonia) sends the colony up — a real keeper's tell.
	if absf(wall_normal.y) < 0.55 and randf() < 0.08 + ColonyMind.snail_surface_bias(colony_sim) * 0.7:
		_direction = Vector2(0.0, 1.0)
		_t_until_turn = randf_range(2.5, 5.0)
		return
	# Waterline band. In a real tank the snails are not scattered evenly up
	# the glass - they pile into a dense line at the surface, because that is
	# where the biofilm collects and where a pulmonate goes to breathe. A
	# snail that has already reached the top therefore crawls ALONG the
	# waterline rather than turning back down it.
	if absf(wall_normal.y) < 0.55 and _film_dwell <= 0.0:
		if SnailSurface.in_waterline_band(
				global_position.y, _water_y(), WATERLINE_BAND):
			# Near-horizontal heading, holding station in the band. The
			# small upward component keeps it pressed against the surface
			# instead of sagging out of the band over time.
			_direction = Vector2(
				1.0 if randf() < 0.5 else -1.0,
				randf_range(0.0, 0.35)).normalized()
			_t_until_turn = randf_range(WATERLINE_DWELL_MIN, WATERLINE_DWELL_MAX)
			return
	# Substrate snails gently bias toward placed biofilm props (wood, leaf litter, moss balls).
	if absf(wall_normal.y) >= 0.55 and colony_sim != null and randf() < 0.35:
		var w_sn: Node = colony_sim.get("world")
		if w_sn != null and w_sn.has_method("query_biofilm_site_near"):
			var sn_bio: Vector3 = w_sn.call("query_biofilm_site_near", global_position, 4.0)
			if sn_bio != Vector3.ZERO:
				var to_b := Vector2(sn_bio.x - global_position.x, sn_bio.z - global_position.z)
				if to_b.length_squared() > 0.04:
					_direction = to_b.normalized()
					_t_until_turn = randf_range(2.2, 4.5)
					return
	# Bias the new heading toward the current heading so the turn reads
	# as a gentle redirection rather than a 180° flip. We rotate the old
	# direction by a moderate random angle instead of picking pure uniform
	# random — keeps the crawl path coherent.
	var turn: float = randf_range(-PI * 0.55, PI * 0.55)
	# Occasionally (~25%) take a bigger turn, including the rare reversal.
	if randf() < 0.25:
		turn = randf_range(-PI, PI)
	if _direction.length_squared() < 1e-6:
		var ang := randf() * TAU
		_direction = Vector2(cos(ang), sin(ang))
	else:
		_direction = _direction.rotated(turn)
		_direction = _direction.normalized()


func _pick_hardscape_retreat_point(sim: Node) -> Vector3:
	var root: Variant = sim.get("hardscape_root")
	if root == null or not is_instance_valid(root):
		return Vector3.INF
	var best: Vector3 = Vector3.INF
	var best_d2: float = INF
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n == root:
			continue
		if not (n is Node3D):
			continue
		var p: Vector3 = (n as Node3D).global_position
		var d2: float = p.distance_squared_to(global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


func _apply_local_spacing(tangent: Vector3, bitangent: Vector3) -> void:
	var sim := _get_sim()
	if sim == null:
		return
	var root: Variant = sim.get("snails_root")
	if root == null or not (root is Node3D):
		return
	const SPACE_R: float = 0.22
	var pushed: int = 0
	for s in (root as Node3D).get_children():
		if s == self or not is_instance_valid(s):
			continue
		# Fast group check instead of per-sibling script resource_path string
		# compare. Snails join the "snails" group in _ready.
		if not s.is_in_group("snails"):
			continue
		var to_other: Vector3 = global_position - (s as Node3D).global_position
		# Only repel neighbors on roughly the same wall plane.
		if absf(wall_normal.dot(to_other)) > 0.22:
			continue
		var dx: float = to_other.dot(tangent)
		var dy: float = to_other.dot(bitangent)
		var d2: float = dx * dx + dy * dy
		if d2 < 1e-6 or d2 >= SPACE_R * SPACE_R:
			continue
		var dir2 := Vector2(dx, dy).normalized()
		var merged: Vector2 = _direction + dir2 * 0.55
		if merged.length_squared() > 1e-6:
			_direction = merged.normalized()
		_spacing_push += (tangent * dir2.x + bitangent * dir2.y) \
			* (SPACE_R - sqrt(d2)) * 0.35
		pushed += 1
		if pushed >= 4:
			break


# ---- Save / load ----

func to_save_dict() -> Dictionary:
	return {
		"id": id,
		"pos": SaveHelpers.vec3_to_array(global_position),
		"wall_normal": SaveHelpers.vec3_to_array(wall_normal),
		# Must ride along with wall_normal: a DOWN normal means "under the
		# surface film", and without the remaining glide time the snail
		# reloads hanging inverted with no timer left to release it.
		"film_dwell": _film_dwell,
		"wall_min": SaveHelpers.vec3_to_array(wall_min),
		"wall_max": SaveHelpers.vec3_to_array(wall_max),
		"is_baby": is_baby,
		"shell_color": SaveHelpers.color_to_array(shell_color),
		"shell_size": shell_size,
		"shell_shape": shell_shape,
		"shell_spines": shell_spines,
		"toxin_level": toxin_level,
		"body_color": SaveHelpers.color_to_array(body_color),
		"shell_accent_color": SaveHelpers.color_to_array(shell_accent_color),
		"crawl_speed": crawl_speed,
		"appetite": appetite,
		"max_age_s": max_age_s,
		"lifespan_v": Fish.LIFESPAN_VERSION,
		"spire_height": spire_height,
		"whorl_count": whorl_count,
		"aperture_flare": aperture_flare,
		"operculum": operculum,
		"shell_pattern": shell_pattern,
		"shell_pattern_scale": shell_pattern_scale,
		"shell_pattern_density": shell_pattern_density,
		"shell_thickness": shell_thickness,
		"shell_condition": shell_condition,
		"shell_scar": _shell_scar,
		"shell_warned": _shell_warned,
		"generation": generation,
		"sex": sex,
		"direction": SaveHelpers.vec2_to_array(_direction),
		"facing": SaveHelpers.vec2_to_array(_facing),
		"wall_anchor_offset": _wall_anchor_offset,
		"age": age,
		"hunger": hunger,
		"energy": energy,
		"t_until_breed": _t_until_breed,
		"t_until_turn": _t_until_turn,
		"paused": _paused,
		"pursuing_waste": _pursuing_waste,
		"clamped": _clamped,
		"clamp_grace_remaining": _clamp_grace_remaining,
		"eye_retract_remaining": _eye_retract_remaining,
		"eye_retract_timer": _eye_retract_timer,
		# Curved-tank flag — _reclamp_to_footprint uses it to decide
		# whether to project to a fixed plane or to the curved surface.
		# Plant attachment isn't saved (it's a node ref, which doesn't
		# survive save/load); on load the snail starts on whatever wall
		# its wall_normal indicates and the next scan tick can reattach.
		"curved_attached": _curved_attached,
	}


func apply_save_dict(d: Dictionary) -> void:
	id = String(d.get("id", id))
	wall_normal = SaveHelpers.array_to_vec3(d.get("wall_normal", []), wall_normal)
	_film_dwell = maxf(0.0, float(d.get("film_dwell", 0.0)))
	# Belt and braces: an inverted normal with no glide time left cannot
	# release itself, so give it one rather than stranding the snail.
	if _film_dwell <= 0.0 and SnailSurface.is_film_normal(wall_normal):
		_film_dwell = randf_range(FILM_DWELL_MIN, FILM_DWELL_MAX)
	wall_min = SaveHelpers.array_to_vec3(d.get("wall_min", []), wall_min)
	wall_max = SaveHelpers.array_to_vec3(d.get("wall_max", []), wall_max)
	is_baby = not not d.get("is_baby", is_baby)
	shell_color = SaveHelpers.array_to_color(d.get("shell_color", []), shell_color)
	shell_size = float(d.get("shell_size", shell_size))
	shell_shape = String(d.get("shell_shape", shell_shape))
	shell_spines = clampf(float(d.get("shell_spines", shell_spines)), 0.0, 1.0)
	toxin_level = clampf(float(d.get("toxin_level", toxin_level)), 0.0, 1.0)
	body_color = SaveHelpers.array_to_color(d.get("body_color", []), body_color)
	shell_accent_color = SaveHelpers.array_to_color(d.get("shell_accent_color", []), shell_accent_color)
	crawl_speed = clampf(float(d.get("crawl_speed", crawl_speed)), 0.3, 2.5)
	appetite = clampf(float(d.get("appetite", appetite)), 0.4, 2.0)
	max_age_s = maxf(60.0, float(d.get("max_age_s", max_age_s)))
	if d.has("max_age_s") and int(d.get("lifespan_v", 1)) < Fish.LIFESPAN_VERSION:
		max_age_s *= Fish.LIFESPAN_SCALE
	spire_height = clampf(float(d.get("spire_height", spire_height)), 0.4, 2.0)
	whorl_count = clampi(int(d.get("whorl_count", whorl_count)), 3, 8)
	aperture_flare = clampf(float(d.get("aperture_flare", aperture_flare)), 0.0, 1.0)
	operculum = not not d.get("operculum", operculum)
	shell_pattern = int(d.get("shell_pattern", shell_pattern))
	shell_pattern_scale = clampf(float(d.get("shell_pattern_scale", shell_pattern_scale)), 0.0, 1.0)
	shell_pattern_density = clampf(float(d.get("shell_pattern_density", shell_pattern_density)), 0.0, 1.0)
	if d.has("shell_thickness"):
		shell_thickness = clampf(float(d["shell_thickness"]), 0.05, 1.0)
		_shell_thickness_explicit = true
	shell_condition = clampf(float(d.get("shell_condition", shell_condition)), 0.0, 1.0)
	_shell_scar = clampf(float(d.get("shell_scar", _shell_scar)), 0.0, 1.0)
	_shell_warned = not not d.get("shell_warned", _shell_warned)
	# Force a restyle so a loaded eroded shell comes back chalky, not pristine.
	_shell_visual_step = -1
	_apply_shell_visual()
	generation = int(d.get("generation", 0))
	sex = int(d.get("sex", 0))
	_direction = SaveHelpers.array_to_vec2(d.get("direction", []), Vector2.RIGHT)
	_facing = SaveHelpers.array_to_vec2(d.get("facing", []), Vector2.RIGHT)
	_wall_anchor_offset = float(d.get("wall_anchor_offset", _wall_anchor_offset))
	age = float(d.get("age", 0.0))
	hunger = clampf(float(d.get("hunger", hunger)), 0.0, 1.0)
	energy = clampf(float(d.get("energy", energy)), 0.0, 1.0)
	_t_until_breed = float(d.get("t_until_breed", _t_until_breed))
	_t_until_turn = float(d.get("t_until_turn", _t_until_turn))
	_paused = not not d.get("paused", false)
	_pursuing_waste = not not d.get("pursuing_waste", false)
	_clamped = not not d.get("clamped", false)
	_clamp_grace_remaining = float(d.get("clamp_grace_remaining", 0.0))
	_eye_retract_remaining = float(d.get("eye_retract_remaining", 0.0))
	_eye_retract_timer = float(d.get("eye_retract_timer", _eye_retract_timer))
	_curved_attached = not not d.get("curved_attached", false)
	_attached_plant = null  # plant refs don't survive save/load
	if is_baby:
		scale = Vector3.ONE * 0.5
	_reclamp_to_footprint()
	# Re-apply orientation so the loaded snail snaps to its saved wall
	# pose immediately. Without this, the basis stays at engine-default
	# until the next crawl tick, and a paused snail visibly "lays on its
	# side" for a frame or two before the orientation catches up. The
	# call is deferred to next-frame so the parent transform is settled.
	_last_progress_pos = global_position
	call_deferred("_sync_initial_orientation", false)


func reclamp_to_footprint() -> void:
	_reclamp_to_footprint()
