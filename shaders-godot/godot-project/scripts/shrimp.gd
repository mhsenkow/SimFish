# A shrimp. Walks on substrate, climbs plants to nibble their tips, hunts
# detritus and the occasional tiny prey (baby snail / fry).
#
# Movement model is simpler than the fish: shrimp use a directional velocity
# but they're "weighted" - they sink to the substrate when not actively climbing.
# A shrimp targeting a plant gets a strong upward velocity component; once it
# stops climbing, mild gravity pulls it back down.
#
# Food web role:
#   - Detritivore: claims waste particles as food
#   - Herbivore: nibbles tips of tall plants
#   - Opportunistic predator: occasionally catches fry / baby snails
#   - Excretes shrimp-grade waste particles (lighter, smaller than fish)
#
# Life cycle: berried adult → fry (small, vulnerable) → juvenile → adult →
# senescent → dies. Fry can be eaten by fish or other adult shrimp.

extends Node3D
class_name Shrimp

# See fish.gd for why we preload instead of relying on class_name.
const CreatureNaming = preload("res://scripts/creature_naming.gd")
const FaunaVoxelBuilder = preload("res://scripts/fauna_voxel_builder.gd")
const SpeciesLibScript = preload("res://scripts/species_library.gd")
const ColonyMind = preload("res://scripts/colony_mind.gd")

const MATURITY_FRY := 0
const MATURITY_JUVENILE := 1
const MATURITY_ADULT := 2
const MATURITY_SENESCENT := 3

enum Mode { WANDER, FORAGE_WASTE, CLIMB, NIBBLE, HUNT, COURT, REST, CLEAN }

# ---- Genome (set at spawn) ----
var species: String = "shrimp"
var base_color: Color = Color8(180, 90, 70)         # neocaridina red default
var accent_color: Color = Color8(245, 220, 200)     # belly cream
var adult_voxel_scale: float = 0.10                 # smaller than fish
var max_age_s: float = 360.0                        # pre-scale; see Fish.LIFESPAN_SCALE
var max_speed: float = 0.85
var max_turn_rate: float = 4.0                      # nimble
var sex: int = 0

# ---- Lineage ----
var generation: int = 0
var shrimp_name: String = ""
var parent_lineage: String = "Founders"


# ---- State ----
var age: float = 0.0
var hunger: float = 0.3
var energy: float = 1.0
var maturity: int = MATURITY_FRY
var velocity: Vector3 = Vector3.ZERO
var heading: Vector3 = Vector3.FORWARD
var speed: float = 0.0
var _escape_remaining: float = 0.0
var _pigment_flip_t: float = 0.0
var _react_delay: float = 0.0  # #348: species reaction latency before flip
var _settle_speed: float = 0.0
var _floor_sample_remaining: float = 0.0
var _pleopod_phase: float = 0.0
var _hydro_profile: Dictionary = {}
var current_mode: Mode = Mode.WANDER
var breed_cooldown: float = 0.0

# Climbing target. When non-null, shrimp moves toward this plant and ascends.
var climb_target: Plant = null
var climb_remaining_time: float = 0.0  # countdown before giving up
const CLIMB_GIVE_UP_TIME: float = 18.0  # if can't reach, give up

# Courtship + gravidity (berried-female mechanic).
var partner: Shrimp = null
var court_timer: float = 0.0
const COURT_DURATION: float = 4.0
const GRAVIDITY_DURATION: float = 25.0
var clutch_size: int = 3
# is_gravid: true on females after a completed courtship - they carry the
# egg cluster visibly under their tail for GRAVIDITY_DURATION seconds before
# releasing fry. Real cherry shrimp call this "berried".
var is_gravid: bool = false
var gravid_timer: float = 0.0
var gravid_partner_genome: Dictionary = {}  # cached mate genome at fertilization
var _egg_cluster: Node3D = null
# Molting: shrimp shed their exoskeleton periodically. Real cherry shrimp
# molt every 30-60 days; the sim's compressed time uses 60-120s. A molt
# produces a brief visible "pop" + drops an exuvia (small KIND_SHRIMP
# waste) at the substrate that snails / detritivores can eat.
var _molt_timer: float = 0.0
var _molt_flash: float = 0.0
var _moult_pale: float = 0.0
var _moult_paled: bool = false
var _gut_color: Color = Color8(48, 32, 24)
var _gut_handle: VoxelBatch.Handle = null
var _egg_handles: Array = []
var _egg_cluster_rest: Vector3 = Vector3.ZERO
# floor(INSTANCE_CUSTOM.b) tag for eye voxels (#302 / fish #215 wet gloss).
const FAUNA_CUSTOM_EYE_TAG: float = 16.0
const MOLT_INTERVAL_MIN: float = 60.0
const MOLT_INTERVAL_MAX: float = 120.0
# VISUAL_TRUTH #305 — exuvia fade length in sim-days (TankConfig.day_length_s).
const MOLT_PROP_DECAY_DAYS: float = 4.5

# Marine / cleaner-shrimp variant (Lysmata amboinensis - skunk cleaner).
# When is_cleaner == true:
#   - body builder uses a red base + a white spine stripe + extra-long
#     white antennae for the distinctive skunk look
#   - tick adds a CLEANING_STATION behavior tier: pause near high-stress
#     fish, reduce their stress, gain a tiny food reward (parasites)
# Set on saltwater spawns; freshwater cherry / amber morphs keep the
# default colour-only body.
var is_cleaner: bool = false
var defense_spines: float = 0.0  # 0..1, visual dorsal spines + anti-predator deterrence
var toxin_level: float = 0.0     # 0..1, warning coloration / distasteful prey
var claw_size: float = 0.25      # 0..1.2, enlarged chelae improve close hunting
var body_length_factor: float = 1.0  # 0.75..1.7, controls long-bodied morphs
# ---- Expanded crustacean architecture (heritable) ----
# body_shape branches the whole silhouette; the rest are continuous/discrete
# refinements. Defaults reproduce the classic caridean shrimp so existing
# saves and founder genomes render unchanged.
#  - body_shape    "caridean" (curl-tail shrimp, default), "crab" (wide flat
#                  carapace, tucked abdomen, splayed legs), "lobster"
#                  (crayfish/lobster — long straight abdomen + big claws),
#                  "mantis" (elongate, raptorial arms, stalked eyes).
#  - rostrum_length 0..1.5 saw-snout spike between the eyes (caridina long).
#  - eye_stalk_length 0..1 raised stalked eyes (crab/mantis); 0 = sessile.
#  - abdomen_curl  0..1 arch of the tail/abdomen (shrimp curl vs straight lobster).
#  - antenna_length_factor 0.5..2.5 (generalises the cleaner-shrimp long antennae).
#  - leg_length_factor 0.5..2.0 walking-leg length.
#  - claw_asymmetry 0..1 one claw enlarged (pistol shrimp, fiddler crab).
#  - filter_fans   bamboo/wood-shrimp feeding fans on the front legs.
#  - pattern_type  0 solid / 1 bands (crystal/bee) / 2 saddle spots / 3 stripe.
var body_shape: String = "caridean"
var rostrum_length: float = 0.3
var eye_stalk_length: float = 0.0
var abdomen_curl: float = 0.6
var antenna_length_factor: float = 1.0
var leg_length_factor: float = 1.0
var claw_asymmetry: float = 0.0
var filter_fans: bool = false
var pattern_type: int = 0
# Continuous pattern modulators (heritable; mirror the fish system). scale sizes
# each band / spot, intensity sets boldness, density adds extra rings / spots.
var pattern_scale: float = 0.5
var pattern_intensity: float = 0.5
var pattern_density: float = 0.5
var shelter_bonus: float = 0.0   # runtime anti-predator cover bonus (read by fish AI)
# Cleaning-station behavior state.
var _clean_target: Node3D = null
var _clean_hold: float = 0.0
const CLEAN_RADIUS: float = 1.4
const CLEAN_HOLD_DURATION: float = 3.0
const CLEAN_COOLDOWN: float = 12.0
var _clean_cooldown: float = 0.0
# SENTIENCE_THE_SPARK B35 — repeat clients at the cleaning station.
var clean_clients: Dictionary = {}
var _shelter_target: Plant = null
var _forage_pause_s: float = 0.0
const SHELTER_SCAN_RADIUS: float = 3.4
# Tracks how many successful broods this individual has had. Used for
# breeding-partner bias - successful breeders are more attractive (cheap
# stand-in for true sexual selection).
var breed_count: int = 0

# Internal substrate-top reference set by SimDriver via init.
var substrate_top_y: float = 1.6

# Shrimp size growth from feeding. Same mechanic as Fish.growth_factor:
# well-fed adults grow above baseline; chronically hungry shrink. Used for
# cannibalism size comparison.
var growth_factor: float = 1.0
const MAX_GROWTH: float = 1.5


func effective_size() -> float:
	return adult_voxel_scale * _maturity_scale() * growth_factor

# Animation
var _swim_phase: float = 0.0
var _tail_pivot: Node3D = null
# ---- Crawling gait (shrimp motion pass) ----
#
# Driven by DISTANCE TRAVELLED, not by time. A time-driven cycle keeps
# paddling when the animal stops, which reads as a treadmill; a
# distance-driven one stops dead with the body and speeds up when it hurries,
# which is what makes it look like the legs are what move it.
var _leg_pivots: Array = []
var _gait_phase: float = 0.0
var _gait_bob: float = 0.0
var _body_pivot_rest_y: float = 0.0

var _antenna_pivot: Node3D = null
var _antenna_seg_pivots: Array = []
var _antenna_chains: Array = []  # #242 MotionChain per antenna side
var _last_antenna_yaw: float = 0.0
var _bank_pivot: Node3D = null
var _voxel_builder: FaunaVoxelBuilder = null
var _last_yaw: float = 0.0
var _bank: float = 0.0

# Death animation state. Mirrors fish.gd — when a die event fires the shrimp
# tilts onto its side, drifts to the substrate, fades alpha, then frees and
# drops a mulm waste particle. Predator kills bypass this (kill_prey is still
# instant — the prey reads as eaten, not dying).
var _dying: bool = false
var _dying_timer: float = 0.0
# Wall-clock safety net — see fish.gd for the rationale. Force-frees a
# dying shrimp that's been stuck for too long (dt starvation, repeated
# save/load resets, etc.). 10s wall-clock vs 12s on fish because shrimp
# animation is only 2.5s.
var _dying_wall_start_unix: int = 0
const DEATH_WALL_CLOCK_MAX: int = 10
const DEATH_DURATION: float = 2.5

# Refs
var sim: Node = null


# ---- Save / load ----
# Stable cross-session id and original-genome cache. See fish.gd for the
# rationale — same pattern, applied to shrimp.
var id: String = ""
var _saved_genome: Dictionary = {}

# ---- AIDirector additions: personality + bio + name source ----
# Mirror of fish.gd's pattern. Shrimp skip the feed_heatmap (they forage
# by waste trail / wall crawl — too localized for a 3D heatmap to help)
# but get the same personality scalars and lifetime journal.
var name_source: String = "offline"
var personality: Dictionary = {}
var bio: Dictionary = {}


# ---- Setup ----

func get_saved_genome() -> Dictionary:
	return _saved_genome.duplicate(true)


func init_genome(genome: Dictionary) -> void:
	_saved_genome = genome.duplicate(true)
	if not _saved_genome.has("organism_type"):
		_saved_genome["organism_type"] = "shrimp"
	species = genome.get("species", species)
	base_color = genome.get("base_color", base_color)
	accent_color = genome.get("accent_color", accent_color)
	adult_voxel_scale = genome.get("adult_voxel_scale", adult_voxel_scale)
	max_age_s = genome.get("max_age_s", max_age_s)
	# Same once-per-lineage lifespan scale as fish: a 6-minute shrimp colony
	# aged out in a single generation (22 -> 2 in fifteen minutes).
	if int(genome.get("lifespan_v", 1)) < Fish.LIFESPAN_VERSION:
		max_age_s *= Fish.LIFESPAN_SCALE
		_saved_genome["max_age_s"] = max_age_s
		_saved_genome["lifespan_v"] = Fish.LIFESPAN_VERSION
	max_speed = genome.get("max_speed", max_speed)
	sex = genome.get("sex", randi() % 2)
	substrate_top_y = genome.get("substrate_top_y", substrate_top_y)
	is_cleaner = not not genome.get("is_cleaner", is_cleaner)
	defense_spines = clampf(float(genome.get("defense_spines", defense_spines)), 0.0, 1.0)
	toxin_level = clampf(float(genome.get("toxin_level", toxin_level)), 0.0, 1.0)
	claw_size = clampf(float(genome.get("claw_size", claw_size)), 0.0, 1.2)
	body_length_factor = clampf(float(genome.get("body_length_factor", body_length_factor)), 0.75, 1.7)
	# Expanded crustacean architecture genes.
	body_shape = String(genome.get("body_shape", body_shape))
	rostrum_length = clampf(float(genome.get("rostrum_length", rostrum_length)), 0.0, 1.5)
	eye_stalk_length = clampf(float(genome.get("eye_stalk_length", eye_stalk_length)), 0.0, 1.0)
	abdomen_curl = clampf(float(genome.get("abdomen_curl", abdomen_curl)), 0.0, 1.0)
	antenna_length_factor = clampf(float(genome.get("antenna_length_factor", antenna_length_factor)), 0.5, 2.5)
	leg_length_factor = clampf(float(genome.get("leg_length_factor", leg_length_factor)), 0.5, 2.0)
	claw_asymmetry = clampf(float(genome.get("claw_asymmetry", claw_asymmetry)), 0.0, 1.0)
	filter_fans = not not genome.get("filter_fans", filter_fans)
	pattern_type = int(genome.get("pattern_type", pattern_type))
	pattern_scale = clampf(float(genome.get("pattern_scale", pattern_scale)), 0.0, 1.0)
	pattern_intensity = clampf(float(genome.get("pattern_intensity", pattern_intensity)), 0.0, 1.0)
	pattern_density = clampf(float(genome.get("pattern_density", pattern_density)), 0.0, 1.0)
	# Body-plan defaults so a minimal founder genome still reads right: crab /
	# mantis carry stalked eyes, crab tucks its abdomen, lobster holds it straight.
	if (body_shape == "crab" or body_shape == "mantis") and not genome.has("eye_stalk_length"):
		eye_stalk_length = maxf(eye_stalk_length, 0.6)
	if body_shape == "crab" and not genome.has("abdomen_curl"):
		abdomen_curl = 1.0
	elif body_shape == "lobster" and not genome.has("abdomen_curl"):
		abdomen_curl = 0.1
	max_speed = clampf(
		max_speed * (1.0 + claw_size * 0.10 - (body_length_factor - 1.0) * 0.18),
		0.35, 1.6)
	generation = int(genome.get("generation", 0))
	
	shrimp_name = genome.get("shrimp_name", "")
	if shrimp_name == "":
		if genome.has("_display_name"):
			shrimp_name = String(genome["_display_name"])
		else:
			# Same offline-or-Ollama path as fish — AIDirector falls back to
			# CreatureNaming when the model is offline.
			var ai: Node = null
			if is_inside_tree():
				ai = AppServices.ai_director()
			var picked: Dictionary
			if ai != null and ai.has_method("consume_name"):
				picked = ai.consume_name("shrimp", {})
			else:
				picked = {"name": CreatureNaming.generate_name("shrimp", {}), "source": "offline"}
			shrimp_name = String(picked.get("name", "Shrimp"))
			name_source = String(picked.get("source", "offline"))
	parent_lineage = genome.get("parent_lineage", "Founders")
	# Personality + bio (inherit from genome if breeding hook set it).
	var inherited_p: Dictionary = genome.get("personality", {})
	if inherited_p.is_empty():
		personality = CreatureNaming.roll_personality()
	else:
		personality = CreatureNaming.roll_personality(inherited_p)
	if bio.is_empty():
		bio = {
			"birth_unix": int(Time.get_unix_time_from_system()),
			"meals_eaten": 0,
			"offspring": 0,
			"name_source": name_source,
		}
	
	_saved_genome["shrimp_name"] = shrimp_name
	_saved_genome["parent_lineage"] = parent_lineage
	_saved_genome["generation"] = generation
	_saved_genome["defense_spines"] = defense_spines
	_saved_genome["toxin_level"] = toxin_level
	_saved_genome["claw_size"] = claw_size
	_saved_genome["body_length_factor"] = body_length_factor
	_saved_genome["body_shape"] = body_shape
	_saved_genome["rostrum_length"] = rostrum_length
	_saved_genome["eye_stalk_length"] = eye_stalk_length
	_saved_genome["abdomen_curl"] = abdomen_curl
	_saved_genome["antenna_length_factor"] = antenna_length_factor
	_saved_genome["leg_length_factor"] = leg_length_factor
	_saved_genome["claw_asymmetry"] = claw_asymmetry
	_saved_genome["filter_fans"] = filter_fans
	_saved_genome["pattern_type"] = pattern_type
	_saved_genome["pattern_scale"] = pattern_scale
	_saved_genome["pattern_intensity"] = pattern_intensity
	_saved_genome["pattern_density"] = pattern_density
	
	scale = Vector3.ONE * _maturity_scale()
	_build_body()
	# Start each shrimp facing a random horizontal direction.
	var theta: float = randf() * TAU
	heading = Vector3(sin(theta), 0.0, -cos(theta))
	_last_yaw = atan2(heading.x, -heading.z)
	_visual_heading = heading
	# Start with random hunger so they don't all forage at once.
	hunger = randf_range(0.2, 0.5)
	# Make sure babies start at substrate level.
	position.y = substrate_top_y + 0.1


func _maturity_scale() -> float:
	match maturity:
		MATURITY_FRY:        return 0.40
		MATURITY_JUVENILE:   return 0.70
		MATURITY_ADULT:      return 1.0
		MATURITY_SENESCENT:  return 0.95
		_: return 1.0


# VISUAL_TRUTH #324 — pale amano / ghost / glassy caridina morphs (not cleaners
# or bamboo filter-feeders).
func is_ghost_shrimp() -> bool:
	if body_shape != "caridean" or filter_fans or is_cleaner:
		return false
	var lum: float = base_color.r * 0.299 + base_color.g * 0.587 + base_color.b * 0.114
	var mx: float = maxf(base_color.r, maxf(base_color.g, base_color.b))
	var mn: float = minf(base_color.r, minf(base_color.g, base_color.b))
	var chroma: float = mx - mn
	if lum >= 0.50 and chroma <= 0.30 and pattern_intensity <= 0.40:
		return true
	if pattern_type == 2 and base_color.b >= base_color.r * 0.82 and lum >= 0.36:
		return true
	if pattern_type == 3 and pattern_intensity <= 0.22:
		return true
	return false


func _build_body() -> void:
	_voxel_builder = FaunaVoxelBuilder.new()
	# Crustaceans flex the abdomen in pitch; the shader's lateral fish wave
	# made every tail wag sideways.
	_voxel_builder.lateral_body_wave = false
	# Voxel crustacean facing -Z. body_shape branches the silhouette:
	#   caridean  curl-tailed shrimp (default)
	#   crab      wide flat carapace, tucked abdomen, splayed legs
	#   lobster   long straight abdomen + big claws (crayfish / lobster)
	#   mantis    elongate body, folded raptorial arms, stalked eyes
	var v: float = adult_voxel_scale
	var lenf: float = body_length_factor
	# Shrimp bodies are TRANSLUCENT — real freshwater shrimp (neocaridina,
	# crystal, amano) read as glassy with internal organs faintly visible
	# through the carapace. Body + belly use the translucent voxel shader
	# with alpha baked into the color; eyes/claws/antennae stay opaque so
	# they read as solid against the see-through body.
	var ghost_crystal: bool = is_ghost_shrimp()
	var body_color: Color = Color(base_color.r, base_color.g, base_color.b, 0.70)
	if ghost_crystal:
		body_color = Color(0.80, 0.85, 0.82, 0.18)
	elif base_color.r > base_color.b * 1.15 and base_color.r > 0.35:
		body_color.a = lerpf(0.36, 0.92, clampf(pattern_intensity, 0.0, 1.0))
	var belly_color: Color = Color(accent_color.r, accent_color.g, accent_color.b, 0.65)
	if ghost_crystal:
		belly_color = Color(0.92, 0.93, 0.90, 0.14)
	var mat_body := VoxelMat.make_translucent(body_color)
	var mat_belly := VoxelMat.make_translucent(belly_color)
	var mat_eye := VoxelMat.make(Color8(11, 11, 14))
	var mat_dark := VoxelMat.fauna_color_carrier(base_color.darkened(0.3))
	var mat_antenna := VoxelMat.make_translucent(Color(0.86, 0.84, 0.78, 0.55))
	if toxin_level > 0.35:
		var warn: Color = base_color.lerp(Color8(245, 235, 80), clampf(toxin_level * 0.55, 0.0, 0.55))
		# Warning coloration stays translucent — the toxin signal is the
		# yellow lerp, the shrimp is still see-through.
		var warn_color: Color = Color(warn.r, warn.g, warn.b, 0.78)
		mat_body = VoxelMat.make_translucent(warn_color)

	_bank_pivot = Node3D.new()
	_bank_pivot.name = "BankPivot"
	add_child(_bank_pivot)
	# Gait bob is applied relative to this, so capture it once here rather
	# than at each body-plan's _build_legs call site (there are four, and
	# only one of them got it the first time).
	_body_pivot_rest_y = _bank_pivot.position.y

	# ---- Body-plan core (carapace/thorax + abdomen + eyes + claws + legs +
	# _tail_pivot). Each branch creates _tail_pivot so the shared egg cluster
	# below can attach to it. ----
	match body_shape:
		"crab":
			_build_crab_core(v, lenf, mat_body, mat_belly, mat_eye, mat_dark)
		"lobster":
			_build_lobster_core(v, lenf, mat_body, mat_belly, mat_eye, mat_dark)
		"mantis":
			_build_mantis_core(v, lenf, mat_body, mat_belly, mat_eye, mat_dark)
		_:
			_build_caridean_core(v, lenf, mat_body, mat_belly, mat_eye, mat_dark)

	# ---- Shared appendages & ornaments ----
	# Antennae - thin voxels jutting forward on their own pivot so they twitch.
	# Length scales with antenna_length_factor; cleaner shrimp wave long bright
	# white antennae at fish (the "I'll clean you" cleaning-station signal).
	# Crabs are stubby.
	_antenna_pivot = Node3D.new()
	_antenna_pivot.name = "Antennae"
	_antenna_pivot.position = Vector3(0, v * 0.3, _head_eye_z(v, lenf) - v * 0.1)
	_bank_pivot.add_child(_antenna_pivot)
	var antenna_mat: Material = mat_antenna
	var head_reach: Vector2 = _species_head_reach(v, lenf)
	var antenna_len: float = 0.9 * antenna_length_factor * head_reach.y
	if is_cleaner:
		antenna_mat = VoxelMat.fauna_color_carrier(Color8(250, 250, 250))
		antenna_len = maxf(antenna_len, 1.6 * head_reach.y)
	if body_shape == "crab":
		antenna_len *= 0.4
	_antenna_seg_pivots.clear()
	_antenna_chains.clear()
	_build_antenna_chain(_antenna_pivot, 1.0, v, antenna_len, antenna_mat)
	_build_antenna_chain(_antenna_pivot, -1.0, v, antenna_len, antenna_mat)

	# Rostrum (#306): snout spine + tip cell; length scales with species and body.
	if rostrum_length > 0.05 and body_shape != "crab":
		_build_rostrum(v, lenf, head_reach.x)

	# Egg cluster (visible only when is_gravid). Bright yellow-orange spheres
	# carried under the swimmerets; parented to the tail pivot so they bob.
	_spawn_egg_cluster()

	# Colour banding pattern across the carapace + abdomen.
	if pattern_type > 0:
		_build_shrimp_pattern(v, lenf)

	# Cleaner-shrimp spine stripe: a single bright white voxel running along
	# the top of the body. The signature "skunk" stripe of Lysmata amboinensis.
	if is_cleaner:
		var stripe_mat := VoxelMat.fauna_color_carrier(Color8(252, 252, 252))
		_voxel(_bank_pivot, Vector3(0, v * 0.65, -v * 0.8),
			Vector3(v * 0.16, v * 0.08, v * 0.6), stripe_mat)
		_voxel(_bank_pivot, Vector3(0, v * 0.7, 0),
			Vector3(v * 0.16, v * 0.08, v * 0.85), stripe_mat)
		_voxel(_bank_pivot, Vector3(0, v * 0.65, v * 0.55),
			Vector3(v * 0.16, v * 0.08, v * 0.5), stripe_mat)

	# Defensive dorsal spines (Amano/cherry-style exaggerated trait). Higher
	# values add a more pronounced ridge, acting as visible anti-predator armor.
	if defense_spines > 0.12:
		var spine_mat: Material = VoxelMat.fauna_color_carrier(base_color.lightened(0.12))
		var spine_n: int = clampi(int(round(1.0 + defense_spines * 4.0)), 1, 5)
		for i in spine_n:
			var t: float = float(i) / float(maxi(1, spine_n - 1))
			var z: float = lerpf(-v * 0.65, v * 0.62, t)
			var h: float = v * (0.08 + defense_spines * 0.28) * (1.0 - absf(t - 0.5) * 0.4)
			_voxel(_bank_pivot, Vector3(0.0, v * 0.68 + h * 0.5, z),
				Vector3(v * 0.10, h, v * 0.08), spine_mat)
	# Filter-feeding fans (bamboo/wood shrimp) OR pleopod fan detail on large
	# grown shrimp.
	if filter_fans:
		_build_filter_fans(v)
	elif growth_factor > 1.05 or adult_voxel_scale > 0.12:
		var fan_mat: Material = VoxelMat.fauna_color_carrier(accent_color.lightened(0.05))
		var fan_n: int = clampi(2 + int((growth_factor - 1.0) * 5.0), 2, 5)
		for i in fan_n:
			var t: float = float(i) / float(maxi(1, fan_n - 1))
			var zf: float = lerpf(-v * 0.15, v * 0.95, t)
			_voxel(_bank_pivot, Vector3(v * 0.22, -v * 0.28, zf),
				Vector3(v * 0.09, v * 0.07, v * 0.24), fan_mat)
			_voxel(_bank_pivot, Vector3(-v * 0.22, -v * 0.28, zf),
				Vector3(v * 0.09, v * 0.07, v * 0.24), fan_mat)
	if toxin_level > 0.32:
		var warn_mat: Material = VoxelMat.fauna_color_carrier(base_color.lerp(Color8(250, 228, 110),
			clampf(toxin_level * 0.55, 0.0, 0.55)))
		var flange_h: float = v * (0.10 + toxin_level * 0.20)
		for zf in [-v * 0.35, v * 0.05, v * 0.45]:
			_voxel(_bank_pivot, Vector3(v * 0.56, v * 0.10, zf),
				Vector3(v * 0.08, flange_h, v * 0.16), warn_mat)
			_voxel(_bank_pivot, Vector3(-v * 0.56, v * 0.10, zf),
				Vector3(v * 0.08, flange_h, v * 0.16), warn_mat)

	# VISUAL_TRUTH #304 — ovary saddle shows through the shell on females.
	if sex == 1:
		_build_ovary_saddle(v, lenf)

	# VISUAL_TRUTH #301 — translucent outer carapace shell (form_detail ≥ 1).
	if _form_detail_tier() >= 1:
		_build_carapace_shell_layer(v, lenf)

	# Stagger first molt so the population doesn't molt in lock-step.
	_molt_timer = randf_range(MOLT_INTERVAL_MIN, MOLT_INTERVAL_MAX)
	if ghost_crystal and body_shape == "caridean":
		_reinforce_ghost_gut_line(v, lenf)
	if _voxel_builder != null:
		_voxel_builder.flush_all()


# ---- Body-plan cores ----
# Each builds the carapace/thorax, abdomen (creating _tail_pivot), eyes,
# claws and legs for one crustacean silhouette. Shared ornaments are added
# back in _build_body after the dispatch.

func _build_caridean_core(v: float, lenf: float, mat_body: Material, mat_belly: Material,
		mat_eye: Material, mat_dark: Material) -> void:
	# Classic shrimp: stacked carapace, thick mid, curl-up tail. With the
	# default genes (eye_stalk_length 0, abdomen_curl 0.6, claw_asymmetry 0,
	# leg_length_factor 1) this is byte-equivalent to the original body.
	_voxel(_bank_pivot, Vector3(0, v * 0.3, -v * 0.8 * lenf),
		Vector3(v * 0.9, v * 0.9, v * 0.9 * lenf), mat_body)
	_voxel(_bank_pivot, Vector3(0, -v * 0.3, -v * 0.8 * lenf),
		Vector3(v * 0.7, v * 0.3, v * 0.7 * lenf), mat_belly)
	_build_eyes(v, _head_eye_z(v, lenf), mat_eye, mat_dark)
	# Mid segment (thickest part of carapace).
	_voxel(_bank_pivot, Vector3(0, v * 0.3, 0), Vector3(v * 1.1, v * 1.0, v * 0.9 * lenf), mat_body)
	_voxel(_bank_pivot, Vector3(0, -v * 0.4, 0), Vector3(v * 0.9, v * 0.25, v * 0.7 * lenf), mat_belly)
	# Tail segments (curl upward and back). abdomen_curl scales the arch;
	# 0.6 reproduces the classic shrimp curl.
	_tail_pivot = Node3D.new()
	_tail_pivot.name = "TailPivot"
	_tail_pivot.position = Vector3(0, v * 0.4, v * 0.6 * lenf)
	_bank_pivot.add_child(_tail_pivot)
	var curl: float = abdomen_curl / 0.6
	_voxel(_tail_pivot, Vector3(0, 0, 0), Vector3(v * 0.8, v * 0.7, v * 0.6 * lenf), mat_body)
	_voxel(_tail_pivot, Vector3(0, v * 0.3 * curl, v * 0.5 * lenf),
		Vector3(v * 0.6, v * 0.5, v * 0.5 * lenf), mat_body)
	_voxel(_tail_pivot, Vector3(0, v * 0.5 * curl, v * 1.0 * lenf),
		Vector3(v * 0.7, v * 0.2, v * 0.3 * lenf), mat_dark)
	for band_z in [0.0, v * 0.5 * lenf, v * 1.0 * lenf]:
		_voxel(_tail_pivot, Vector3(0, v * 0.15, band_z + v * 0.16),
			Vector3(v * 0.62, v * 0.08, v * 0.06), mat_dark)
	var fan_edge: Material = VoxelMat.fauna_color_carrier(accent_color)
	_voxel(_tail_pivot, Vector3(0.0, v * 0.46 * curl, v * 1.24 * lenf),
		Vector3(v * 0.26, v * 0.08, v * 0.34), fan_edge)
	for fan_side in [-1.0, 1.0]:
		_voxel(_tail_pivot, Vector3(fan_side * v * 0.40, v * 0.42 * curl, v * 1.18 * lenf),
			Vector3(v * 0.30, v * 0.08, v * 0.28), fan_edge)
	# Delicate forward sensory antennules + dorsal Neocaridina racing stripe + swimmeret tufts.
	var feeler_mat: Material = VoxelMat.make(Color8(236, 240, 244))
	for f_side in [-1.0, 1.0]:
		_voxel(_bank_pivot, Vector3(f_side * v * 0.22, v * 0.16, -v * 1.48 * lenf),
			Vector3(v * 0.045, v * 0.045, v * 0.58 * lenf), feeler_mat)
	var stripe_mat: Material = VoxelMat.fauna_color_carrier(base_color.lightened(0.32))
	_voxel(_bank_pivot, Vector3(0.0, v * 0.82, -v * 0.2 * lenf),
		Vector3(v * 0.22, v * 0.06, v * 1.45 * lenf), stripe_mat)
	for pleo_i in 3:
		var pz: float = v * (0.05 + float(pleo_i) * 0.28) * lenf
		for p_side in [-1.0, 1.0]:
			_voxel(_tail_pivot, Vector3(p_side * v * 0.24, -v * 0.28, pz),
				Vector3(v * 0.07, v * 0.22, v * 0.08), mat_belly)
	_stamp_gut(v, lenf)
	_build_claws(v, lenf)
	_build_legs(v, mat_dark)


func _build_crab_core(v: float, lenf: float, mat_body: Material, mat_belly: Material,
		mat_eye: Material, mat_dark: Material) -> void:
	# Wide flat carapace (cephalothorax); the abdomen is reduced to a small
	# flap tucked underneath. Walking legs splay to both sides.
	_voxel(_bank_pivot, Vector3(0, v * 0.25, 0),
		Vector3(v * 1.7, v * 0.5, v * 1.25 * lenf), mat_body)
	_voxel(_bank_pivot, Vector3(0, v * 0.52, 0),
		Vector3(v * 1.55, v * 0.08, v * 1.1 * lenf),
		VoxelMat.fauna_color_carrier(base_color.lightened(0.28)))
	_voxel(_bank_pivot, Vector3(0, v * 0.5, -v * 0.1),
		Vector3(v * 1.3, v * 0.3, v * 0.9 * lenf), mat_body)
	_voxel(_bank_pivot, Vector3(0, -v * 0.1, 0),
		Vector3(v * 1.4, v * 0.25, v * 1.0 * lenf), mat_belly)
	# Tucked abdomen flap = the _tail_pivot (berried females carry eggs here).
	_tail_pivot = Node3D.new()
	_tail_pivot.name = "TailPivot"
	_tail_pivot.position = Vector3(0, -v * 0.12, v * 0.55 * lenf)
	_bank_pivot.add_child(_tail_pivot)
	_voxel(_tail_pivot, Vector3(0, 0, 0), Vector3(v * 0.5, v * 0.15, v * 0.45), mat_belly)
	_build_eyes(v, -v * 0.55 * lenf, mat_eye, mat_dark)
	_build_claws(v, lenf)
	_build_crab_legs(v, lenf, mat_dark)


func _build_lobster_core(v: float, lenf: float, mat_body: Material, mat_belly: Material,
		mat_eye: Material, mat_dark: Material) -> void:
	# Cephalothorax then a long STRAIGHT segmented abdomen — the crayfish /
	# lobster silhouette. abdomen_curl (default 0.1 for this plan) keeps it
	# extended rather than tucked.
	_voxel(_bank_pivot, Vector3(0, v * 0.3, -v * 0.9 * lenf),
		Vector3(v * 0.95, v * 0.9, v * 1.1 * lenf), mat_body)
	_voxel(_bank_pivot, Vector3(0, -v * 0.3, -v * 0.9 * lenf),
		Vector3(v * 0.75, v * 0.35, v * 0.9 * lenf), mat_belly)
	_voxel(_bank_pivot, Vector3(0, v * 0.25, 0),
		Vector3(v * 0.85, v * 0.8, v * 0.9 * lenf), mat_body)
	_build_eyes(v, -v * 1.25 * lenf, mat_eye, mat_dark)
	_tail_pivot = Node3D.new()
	_tail_pivot.name = "TailPivot"
	_tail_pivot.position = Vector3(0, v * 0.2, v * 0.5 * lenf)
	_tail_pivot.rotation.x = -abdomen_curl * 0.5
	_bank_pivot.add_child(_tail_pivot)
	for s in 3:
		var sz: float = v * (0.4 + s * 0.7) * lenf
		_voxel(_tail_pivot, Vector3(0, 0, sz),
			Vector3(v * (0.7 - s * 0.1), v * (0.55 - s * 0.08), v * 0.55 * lenf), mat_body)
		_voxel(_tail_pivot, Vector3(0, 0, sz + v * 0.22 * lenf),
			Vector3(v * (0.62 - s * 0.08), v * 0.08, v * 0.08), mat_dark)
	# Tail fan (telson) at the end.
	_voxel(_tail_pivot, Vector3(0, 0, v * 2.3 * lenf),
		Vector3(v * 0.9, v * 0.18, v * 0.4 * lenf), mat_dark)
	_build_claws(v, lenf)
	_build_legs(v, mat_dark)


func _build_mantis_core(v: float, lenf: float, mat_body: Material, mat_belly: Material,
		mat_eye: Material, mat_dark: Material) -> void:
	# Elongate strongly-segmented body with folded raptorial appendages under
	# the head and highly mobile stalked eyes.
	_voxel(_bank_pivot, Vector3(0, v * 0.3, -v * 1.0 * lenf),
		Vector3(v * 0.7, v * 0.7, v * 1.0 * lenf), mat_body)
	var mantis_cols: Array[Color] = [Color8(36, 150, 72), Color8(220, 110, 28),
		Color8(36, 92, 196), Color8(36, 150, 72)]
	for s in 4:
		var sz: float = v * (-0.2 + s * 0.7) * lenf
		var seg_mat: Material = VoxelMat.make(mantis_cols[s])
		_voxel(_bank_pivot, Vector3(0, v * 0.28, sz),
			Vector3(v * (0.78 - s * 0.04), v * 0.5, v * 0.6 * lenf), seg_mat)
		_voxel(_bank_pivot, Vector3(0, -v * 0.18, sz),
			Vector3(v * 0.6, v * 0.16, v * 0.55 * lenf), mat_belly)
	_build_eyes(v, -v * 1.4 * lenf, mat_eye, mat_dark)
	# Raptorial appendages folded under the head (the smasher/spearer arms).
	var rap_mat: Material = VoxelMat.fauna_color_carrier(base_color.darkened(0.25).lerp(accent_color, 0.2))
	for x_side in [-1.0, 1.0]:
		_voxel(_bank_pivot, Vector3(x_side * v * 0.32, -v * 0.15, -v * 1.35 * lenf),
			Vector3(v * 0.12, v * 0.12, v * 0.5 * lenf), rap_mat)
		_voxel(_bank_pivot, Vector3(x_side * v * 0.32, -v * 0.4, -v * 1.05 * lenf),
			Vector3(v * 0.1, v * 0.32, v * 0.12), rap_mat)
	# Tail fan as the pivot (egg cluster attaches here).
	_tail_pivot = Node3D.new()
	_tail_pivot.name = "TailPivot"
	_tail_pivot.position = Vector3(0, v * 0.25, v * 2.4 * lenf)
	_bank_pivot.add_child(_tail_pivot)
	_voxel(_tail_pivot, Vector3(0, 0, 0), Vector3(v * 0.8, v * 0.16, v * 0.4 * lenf), mat_dark)
	_build_legs(v, mat_dark)


# ---- Shared appendage builders ----

# Shared facial anchor so length genes cannot leave antennae in the thorax.
func _head_eye_z(v: float, lenf: float) -> float:
	match body_shape:
		"crab": return -v * 0.55 * lenf
		"lobster": return -v * 1.25 * lenf
		"mantis": return -v * 1.4 * lenf
		_: return -v * 1.1 * lenf


func _build_eyes(v: float, z: float, mat_eye: Material, mat_dark: Material) -> void:
	# #302 Compound eyes: dark facet clusters with wet gloss (#215 tag), on
	# stalks when the body plan calls for them (crab, mantis, eyed shrimp).
	var stalk: float = eye_stalk_length
	var qs: float = FaunaVoxelBuilder.QUARTER_STEP * v
	var mat_facet: Material = VoxelMat.make(Color8(6, 6, 10))
	var dome_s: float = v * (0.32 if body_shape == "mantis" else 0.24)
	for x_side in [-1.0, 1.0]:
		var eye_y: float = v * (0.32 + 0.56 * stalk)
		var eye_z: float = z - v * (0.11 + 0.06 * stalk)
		if stalk > 0.05:
			_voxel(_bank_pivot,
				Vector3(x_side * v * 0.4, v * (0.3 + 0.27 * stalk), z - v * 0.05 * stalk),
				Vector3(v * 0.075, v * (0.22 + 0.46 * stalk), v * 0.075), mat_dark)
		_voxel(_bank_pivot,
			Vector3(x_side * v * 0.55, eye_y, eye_z),
			Vector3(dome_s, dome_s * 0.94, dome_s * 0.90), mat_eye,
			Vector3(x_side * qs * 0.15, qs * 0.12, -qs * 0.1))
		_tag_last_voxel_as_fauna_eye()
		var facet_s: float = v * 0.075
		for facet_i in 4:
			var ang: float = float(facet_i) * TAU * 0.25 + x_side * 0.35
			_voxel(_bank_pivot,
				Vector3(x_side * v * 0.55 + cos(ang) * v * 0.11, eye_y + sin(ang) * v * 0.08, eye_z - v * 0.05),
				Vector3(facet_s, facet_s * 0.85, facet_s * 0.8), mat_facet,
				Vector3(cos(ang) * qs * 0.2, sin(ang) * qs * 0.18, -qs * 0.12))
			_tag_last_voxel_as_fauna_eye()
		_voxel(_bank_pivot,
			Vector3(x_side * v * 0.62, eye_y + v * 0.09, eye_z - v * 0.09),
			Vector3(v * 0.072, v * 0.072, v * 0.072),
			VoxelMat.make(Color8(250, 252, 255)),
			Vector3(x_side * qs * 0.08, qs * 0.1, -qs * 0.14))
		_tag_last_voxel_as_fauna_eye()


func _build_claws(v: float, lenf: float) -> void:
	if claw_size <= 0.05:
		return
	var claw_mat: Material = VoxelMat.fauna_color_carrier(base_color.darkened(0.38).lerp(accent_color, 0.16))
	for side in [-1.0, 1.0]:
		# claw_asymmetry enlarges the right claw and shrinks the left — the
		# pistol shrimp / fiddler crab signature.
		var side_scale: float = 1.0
		if claw_asymmetry > 0.05:
			side_scale = (1.0 + claw_asymmetry * 0.9) if side > 0.0 \
				else maxf(0.25, 1.0 - claw_asymmetry * 0.7)
		var cs: float = claw_size * side_scale
		var claw_len: float = v * (0.40 + cs * 1.05) * lenf
		var claw_thick: float = v * (0.08 + cs * 0.10)
		_voxel(_bank_pivot, Vector3(side * v * 0.62, v * 0.02, -v * (1.18 * lenf + cs * 0.26)),
			Vector3(claw_thick, claw_thick, claw_len), claw_mat)
		var tip_mat: Material = claw_mat
		if body_shape == "crab":
			tip_mat = VoxelMat.fauna_color_carrier(accent_color.lightened(0.15))
		elif body_shape == "lobster":
			tip_mat = VoxelMat.fauna_color_carrier(base_color.lightened(0.35))
		_voxel(_bank_pivot, Vector3(side * v * 0.70, -v * 0.03, -v * (1.48 * lenf + cs * 0.30)),
			Vector3(claw_thick * 0.9, claw_thick * 0.85, claw_len * 0.48), tip_mat)


func _build_legs(v: float, _mat_dark: Material) -> void:
	# Each leg hangs off its own pivot so the gait can swing it. They used to
	# be bare voxels welded to the body, which meant a "walking" shrimp slid
	# along with its legs frozen — the single biggest tell that it was not
	# really crawling.
	var ll: float = leg_length_factor
	_leg_pivots.clear()
	for i in 3:
		var xside: float = 0.5 - randf() * 0.3
		var zoff: float = -0.4 + i * 0.4
		for side in [1.0, -1.0]:
			var pivot := Node3D.new()
			pivot.name = "Leg%d%s" % [i, "R" if side > 0.0 else "L"]
			pivot.position = Vector3(side * xside * v, -v * 0.12, zoff * v * body_length_factor)
			_bank_pivot.add_child(pivot)
			var leg_pale := VoxelMat.make_translucent(Color(0.82, 0.8, 0.74, 0.45))
			_voxel(pivot, Vector3(0.0, -v * 0.22, 0.0),
				Vector3(v * 0.08, v * 0.22 * ll, v * 0.08), leg_pale)
			_voxel(pivot, Vector3(0.0, -v * 0.4 * ll, 0.0),
				Vector3(v * 0.05, v * 0.12 * ll, v * 0.05),
				VoxelMat.make_translucent(Color(0.9, 0.9, 0.86, 0.22)))
			# Alternating tripod: neighbouring legs on a side are out of
			# phase, and the two sides are offset, which is how real
			# arthropods keep three feet down at all times.
			var phase: float = float(i) * PI * 0.67 + (0.0 if side > 0.0 else PI)
			_leg_pivots.append({"node": pivot, "phase": phase, "side": side})


func _build_crab_legs(v: float, lenf: float, mat_dark: Material) -> void:
	# Four pairs splayed wide, each hinged at the carapace edge so the gait
	# can lift and swing it. They were welded to BankPivot, so a walking crab
	# slid sideways on frozen legs (#24). Same voxels as before, just re-homed
	# on a pivot: the resting silhouette is unchanged.
	var ll: float = leg_length_factor
	_leg_pivots.clear()
	for i in 4:
		var zf: float = lerpf(-0.5, 0.7, float(i) / 3.0) * lenf
		for x_side in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.name = "Leg%d%s" % [i, "R" if x_side > 0.0 else "L"]
			pivot.position = Vector3(x_side * v * 0.7, -v * 0.05, v * zf)
			_bank_pivot.add_child(pivot)
			_voxel(pivot, Vector3(x_side * v * 0.35, 0.0, 0.0),
				Vector3(v * 0.7 * ll, v * 0.08, v * 0.1), mat_dark)
			_voxel(pivot, Vector3(x_side * v * 0.75, -v * 0.2, 0.0),
				Vector3(v * 0.18, v * 0.4 * ll, v * 0.09), mat_dark)
			# A wave runs rear-to-front down each side and the two sides
			# alternate. A quarter-cycle between neighbours keeps adjacent
			# feet from scissoring through each other, which a half-cycle
			# tetrapod does at this leg spacing.
			var phase: float = float(3 - i) * PI * 0.5 + (0.0 if x_side > 0.0 else PI)
			_leg_pivots.append({"node": pivot, "phase": phase, "side": x_side})


func _build_filter_fans(v: float) -> void:
	# Bamboo / wood shrimp hold feathery feeding fans forward of the mouth and
	# sweep the current. Two splayed fan clusters.
	var fan_mat: Material = VoxelMat.make_translucent(Color(0.92, 0.9, 0.82, 0.5))
	for side in [-1.0, 1.0]:
		for k in 5:
			var spread: float = lerpf(0.15, 0.7, float(k) / 4.0)
			_voxel(_bank_pivot,
				Vector3(side * v * spread, v * 0.02, -v * (1.2 + k * 0.14)),
				Vector3(v * 0.04, v * 0.08, v * 0.28), fan_mat)


func _build_shrimp_pattern(v: float, lenf: float) -> void:
	# 1 = bands (crystal/bee red-white rings), 2 = saddle spots (sexy/ghost),
	# 3 = lateral stripe (amano dashes). Continuous modulators reshape each so a
	# colony's markings drift wider / bolder / denser over generations.
	var pat_mat: Material = VoxelMat.make(accent_color) if pattern_type == 1 \
		else VoxelMat.fauna_color_carrier(accent_color)
	var sizem: float = 0.6 + pattern_scale * 0.8
	var thickm: float = 0.6 + pattern_intensity * 0.8
	match pattern_type:
		1:
			var bands: Array = ([-v * 0.8 * lenf, 0.0, v * 0.6 * lenf] if pattern_density < 0.6
				else [-v * 0.9 * lenf, -v * 0.3 * lenf, v * 0.2 * lenf, v * 0.7 * lenf])
			for z in bands:
				_voxel(_bank_pivot, Vector3(0, v * 0.55, float(z)),
					Vector3(v * 1.0 * sizem, v * 0.12 * thickm, v * 0.2 * sizem), pat_mat)
		2:
			var spots: Array = ([-0.6, 0.0, 0.6] if pattern_density < 0.6
				else [-0.7, -0.25, 0.2, 0.65])
			for zk in spots:
				_voxel(_bank_pivot, Vector3(0, v * 0.6, v * float(zk) * lenf),
					Vector3(v * 0.3 * sizem, v * 0.18 * sizem, v * 0.22 * sizem), pat_mat)
		3:
			for x_side in [-1.0, 1.0]:
				_voxel(_bank_pivot, Vector3(x_side * v * 0.45, v * 0.2, 0),
					Vector3(v * 0.12 * thickm, v * 0.18 * sizem, v * 1.6 * lenf), pat_mat)


func _stamp_gut(v: float, lenf: float) -> void:
	var before: int = _voxel_builder.handles.size() if _voxel_builder != null else 0
	var gut_size: Vector3 = Vector3(v * 0.08, v * 0.06, v * 1.15 * lenf)
	if is_ghost_shrimp():
		_gut_color = Color8(24, 16, 12)
		gut_size = Vector3(v * 0.055, v * 0.045, v * 1.18 * lenf)
	_voxel(_bank_pivot, Vector3(0, v * 0.55, -v * 0.15 * lenf),
		gut_size, VoxelMat.make(_gut_color))
	if _voxel_builder != null and _voxel_builder.handles.size() > before:
		_gut_handle = _voxel_builder.handles[_voxel_builder.handles.size() - 1]


# Extra opaque gut tract for ghost morphs (#235 idiom — reads through shell).
func _reinforce_ghost_gut_line(v: float, lenf: float) -> void:
	var mat_gut: Material = VoxelMat.make(Color8(22, 14, 10))
	_voxel(_bank_pivot, Vector3(0, v * 0.52, -v * 0.08 * lenf),
		Vector3(v * 0.05, v * 0.04, v * 1.22 * lenf), mat_gut)
	if _form_detail_tier() >= 1:
		_voxel(_bank_pivot, Vector3(0, v * 0.50, v * 0.35 * lenf),
			Vector3(v * 0.07, v * 0.05, v * 0.22), mat_gut)


func _note_gut(food: Color) -> void:
	_gut_color = food.darkened(0.25)
	if _gut_handle != null:
		FaunaVoxelBuilder.set_handle_color(_gut_handle, _gut_color)


func _paint_moult_pale(on: bool) -> void:
	if _voxel_builder == null:
		return
	for h in _voxel_builder.handles:
		if h == null:
			continue
		var orig: Color = FaunaVoxelBuilder.handle_orig_color(h)
		var next: Color = orig
		if on:
			next = orig.lightened(0.35)
			next.a = orig.a
		FaunaVoxelBuilder.set_handle_color(h, next)


func _try_eat_exuvia() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var seen: int = 0
	for c in host.get_children():
		if seen >= 24:
			break
		seen += 1
		if String(c.name) != "Exuvia" or not c is Node3D:
			continue
		if global_position.distance_squared_to((c as Node3D).global_position) > 0.64:
			continue
		c.queue_free()
		hunger = maxf(0.0, hunger - 0.2)
		_note_gut(Color8(214, 210, 196))
		return


func _form_detail_tier() -> int:
	var cfg: Node = null
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		cfg = AppServices.tank_config()
	if cfg != null:
		return clampi(int(cfg.form_detail), 0, 2)
	return 2


func _tank_day_length_s() -> float:
	var cfg: Node = null
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		cfg = AppServices.tank_config()
	if cfg != null and cfg.get("day_length_s") != null:
		return maxf(15.0, float(cfg.day_length_s))
	return 360.0


# Per-species antenna / rostrum reach multipliers scaled to body size (#306).
func _species_head_reach(v: float, lenf: float) -> Vector2:
	var rost_mult: float = 1.0
	var ant_mult: float = 1.0
	match species:
		"crystal_shrimp":
			rost_mult = 1.32
		"amano_shrimp":
			rost_mult = 1.14
			ant_mult = 1.22
		"bamboo_shrimp":
			ant_mult = 1.38
		"cherry_shrimp":
			rost_mult = 0.86
			ant_mult = 0.94
		"cleaner_shrimp":
			ant_mult = 1.18
		"crayfish":
			rost_mult = 0.92
			ant_mult = 1.08
		"fiddler_crab":
			rost_mult = 0.35
			ant_mult = 0.55
		"mantis_shrimp":
			rost_mult = 0.72
			ant_mult = 1.12
	var body_scale: float = clampf(v / 0.10 * lenf, 0.68, 1.9)
	return Vector2(rost_mult * body_scale, ant_mult * body_scale)


func _build_rostrum(v: float, lenf: float, reach_scale: float) -> void:
	var eff_rost: float = rostrum_length * reach_scale
	var rost_mat: Material = VoxelMat.fauna_color_carrier(base_color.darkened(0.1))
	var head_z: float = _head_eye_z(v, lenf)
	var shaft_len: float = v * (0.35 + eff_rost * 0.95)
	var shaft_z: float = head_z - v * (0.18 + eff_rost * 0.72)
	_voxel(_bank_pivot, Vector3(0, v * 0.45, shaft_z),
		Vector3(v * 0.07, v * 0.1, shaft_len), rost_mat)
	var tip_mat: Material = VoxelMat.fauna_color_carrier(base_color.darkened(0.22))
	_voxel(_bank_pivot, Vector3(0, v * 0.44, shaft_z - shaft_len * 0.52),
		Vector3(v * 0.045, v * 0.06, v * (0.12 + eff_rost * 0.16)), tip_mat,
		Vector3(0.0, FaunaVoxelBuilder.QUARTER_STEP * v * 0.1, -FaunaVoxelBuilder.HALF_STEP * v))


func _build_ovary_saddle(v: float, lenf: float) -> void:
	if body_shape == "mantis":
		return
	var saddle_hue: Color = Color(0.94, 0.86, 0.34, 0.58) \
		if (get_instance_id() % 2) == 0 else Color(0.48, 0.84, 0.40, 0.52)
	var mat_saddle: Material = VoxelMat.make_translucent(saddle_hue)
	var hs: float = FaunaVoxelBuilder.HALF_STEP * v
	match body_shape:
		"crab":
			_voxel(_bank_pivot, Vector3(0, v * 0.38, -v * 0.05 * lenf),
				Vector3(v * 0.42, v * 0.14, v * 0.36 * lenf), mat_saddle)
		"lobster":
			_voxel(_bank_pivot, Vector3(0, v * 0.14, -v * 0.55 * lenf),
				Vector3(v * 0.48, v * 0.18, v * 0.32 * lenf), mat_saddle, Vector3(0, hs * 0.35, 0))
		_:
			_voxel(_bank_pivot, Vector3(0, v * 0.12, -v * 0.42 * lenf),
				Vector3(v * 0.52, v * 0.20, v * 0.34 * lenf), mat_saddle, Vector3(0, hs * 0.4, 0))
			for x_side in [-1.0, 1.0]:
				_voxel(_bank_pivot, Vector3(x_side * v * 0.22, v * 0.10, -v * 0.38 * lenf),
					Vector3(v * 0.16, v * 0.14, v * 0.22 * lenf), mat_saddle,
					Vector3(x_side * hs * 0.25, hs * 0.2, 0))


# Half-step-offset shell plates over existing body voxels (#301).
func _build_carapace_shell_layer(v: float, lenf: float) -> void:
	var hs: float = FaunaVoxelBuilder.HALF_STEP * v
	var shell_col := Color(base_color.r, base_color.g, base_color.b, 0.24)
	var mat_shell: Material = VoxelMat.make_translucent(shell_col)
	var plate: float = v * 0.10
	match body_shape:
		"crab":
			_carapace_shell_plate(_bank_pivot, Vector3(0, v * 0.52, 0),
				Vector3(v * 1.58, plate, v * 1.08 * lenf), mat_shell, Vector3(0, hs, 0))
			_carapace_shell_plate(_bank_pivot, Vector3(0, v * 0.28, -v * 0.05),
				Vector3(v * 1.48, plate * 0.85, v * 0.95 * lenf), mat_shell, Vector3(0, hs * 0.6, 0))
		"lobster", "mantis":
			_carapace_shell_plate(_bank_pivot, Vector3(0, v * 0.42, -v * 0.45 * lenf),
				Vector3(v * 0.92, plate, v * 1.05 * lenf), mat_shell, Vector3(0, hs, 0))
			_carapace_shell_plate(_bank_pivot, Vector3(0, v * 0.38, v * 0.15 * lenf),
				Vector3(v * 0.82, plate * 0.9, v * 0.82 * lenf), mat_shell, Vector3(0, hs * 0.75, 0))
		_:
			_carapace_shell_plate(_bank_pivot, Vector3(0, v * 0.42, -v * 0.8 * lenf),
				Vector3(v * 0.94, plate, v * 0.88 * lenf), mat_shell, Vector3(0, hs, 0))
			_carapace_shell_plate(_bank_pivot, Vector3(0, v * 0.48, 0),
				Vector3(v * 1.12, plate, v * 0.86 * lenf), mat_shell, Vector3(0, hs, 0))
			if _tail_pivot != null and is_instance_valid(_tail_pivot):
				_carapace_shell_plate(_tail_pivot, Vector3(0, v * 0.22, v * 0.25 * lenf),
					Vector3(v * 0.66, plate * 0.85, v * 0.48 * lenf), mat_shell, Vector3(0, hs * 0.5, 0))
	for x_side in [-1.0, 1.0]:
		var side_off := Vector3(x_side * hs * 0.9, hs * 0.35, 0)
		_carapace_shell_plate(_bank_pivot, Vector3(x_side * v * 0.46, v * 0.22, -v * 0.2 * lenf),
			Vector3(plate * 0.55, plate * 1.1, v * 0.62 * lenf), mat_shell, side_off)


func _carapace_shell_plate(parent: Node3D, pos: Vector3, size: Vector3, mat: Material,
		offset: Vector3) -> void:
	_voxel(parent, pos, size, mat, offset)


func _tag_last_voxel_as_fauna_eye() -> void:
	if _voxel_builder == null or _voxel_builder.handles.is_empty():
		return
	var h: VoxelBatch.Handle = _voxel_builder.handles[_voxel_builder.handles.size() - 1]
	if h == null:
		return
	h.set_meta("fauna_eye", true)
	var cd: Color = h.custom_data
	h.set_custom_data(Color(cd.r, cd.g, cd.b + FAUNA_CUSTOM_EYE_TAG, cd.a))


func _voxel(parent: Node3D, pos: Vector3, size: Vector3, mat: Material,
		sub_offset: Vector3 = Vector3.ZERO) -> void:
	if _voxel_builder == null:
		_voxel_builder = FaunaVoxelBuilder.new()
		_voxel_builder.lateral_body_wave = false
	_voxel_builder.add_voxel(parent, pos, size, mat, sub_offset)


func _is_shelter_plant(p: Plant) -> bool:
	if p == null or not is_instance_valid(p) or p.is_dying:
		return false
	if not (p is Coral):
		return p.habitat_cover_score() > 0.25
	var form: String = String(p.get("coral_form"))
	return form == "anemone" or form == "sponge" \
		or form == "sponge_fresh" or form == "hydra_fresh"


func _pick_shelter_plant(plants: Array) -> Plant:
	var candidates: Array = []
	var best_score: float = INF
	for p in _nearby_plants(plants, SHELTER_SCAN_RADIUS):
		if not (p is Plant):
			continue
		var pl: Plant = p
		if not _is_shelter_plant(pl):
			continue
		var d2: float = pl.global_position.distance_squared_to(position)
		if d2 > SHELTER_SCAN_RADIUS * SHELTER_SCAN_RADIUS:
			continue
		var score: float = d2 - float(pl.biomass()) * 0.02 - pl.habitat_cover_score() * 1.5
		if score < best_score:
			best_score = score
		candidates.append({"plant": pl, "score": score})
	if candidates.is_empty():
		return null
	# Don't send every fleeing shrimp to the same anemone — pick among near-ties.
	var cutoff: float = best_score + 0.8
	var viable: Array = []
	for c in candidates:
		if float((c as Dictionary).get("score", INF)) <= cutoff:
			viable.append(c)
	var pick: Dictionary = viable[int(get_instance_id()) % viable.size()] as Dictionary
	return pick.get("plant", null) as Plant


func _nearby_plants(plants: Array, radius: float) -> Array:
	return SimGate.query_plants_in_radius(sim, position, radius, plants)


func _nearby_algae(algae_array: Array, radius: float) -> Array:
	if sim != null and sim.has_method("query_algae_in_radius"):
		return sim.query_algae_in_radius(position, radius)
	return algae_array


func _note_cleaning_familiarity(client: Node3D) -> void:
	if client == null or not is_instance_valid(client):
		return
	var cid: String = String(client.get("id")) if client.get("id") != null else ""
	if cid == "":
		return
	clean_clients[cid] = clampf(float(clean_clients.get(cid, 0.0)) + 0.14, 0.0, 1.0)
	if client is Fish:
		var ff: Fish = client as Fish
		ff.cleaner_familiarity[id] = clampf(float(ff.cleaner_familiarity.get(id, 0.0)) + 0.14, 0.0, 1.0)


func _nearby_fish(radius_sq: float) -> Array:
	if sim != null and sim.has_method("query_fish_in_radius"):
		return sim.query_fish_in_radius(position, radius_sq)
	return sim.fish if sim != null else []


# ---- Brain (10 Hz tick) ----

func tick(dt: float, plants: Array, algae_array: Array, waste: Array, _fry_array: Array, baby_snails: Array,
		  neighbors: Array, world_bounds: AABB) -> Dictionary:
	var events: Dictionary = {}
	_floor_sample_remaining -= dt
	if _floor_sample_remaining <= 0.0:
		_floor_sample_remaining = 0.25
		var habitat: Node = sim.get_parent() if sim != null else null
		substrate_top_y = SimGate.column_surface_y(habitat, global_position.x, global_position.z, substrate_top_y)

	# Dying shrimp are inert — no behavior, no events. _process handles
	# the sinking + fading animation and queue_free.
	if _dying:
		return events

	_prev_target_velocity = _target_velocity

	age += dt
	hunger = clampf(hunger + dt * 0.011, 0.0, 1.0)
	# Shrimp pick biofilm off every surface (World.biofilm_graze_share).
	var habitat_g: Node = sim.get_parent() if sim != null else null
	var film_share: float = 0.0
	if habitat_g != null and habitat_g.has_method("biofilm_graze_share"):
		film_share = float(habitat_g.biofilm_graze_share("shrimp"))
		hunger = clampf(hunger - dt * 0.011 * film_share, 0.0, 1.0)
	# Grazing feeds body condition too (energy drains 0.004/s). Hunger-only
	# relief left a sated colony too weak to breed (energy > 0.5), so it never
	# replaced its elders - the bug fish forage had (MindDriveSoA).
	energy = clampf(energy - dt * 0.004 + dt * 0.005 * film_share, 0.0, 1.0)
	breed_cooldown = maxf(0.0, breed_cooldown - dt)
	shelter_bonus = maxf(0.0, shelter_bonus - dt * 0.35)
	if _shelter_target != null and (not is_instance_valid(_shelter_target) \
			or not _is_shelter_plant(_shelter_target)):
		_shelter_target = null

	# Gravidity: if carrying eggs, count down and release fry when ready.
	if is_gravid:
		gravid_timer += dt
		var egg_t: float = clampf(gravid_timer / GRAVIDITY_DURATION, 0.0, 1.0)
		var egg_col: Color = Color(0.72, 0.86, 0.32).lerp(Color(0.55, 0.55, 0.52), egg_t)
		for h in _egg_handles:
			if h != null:
				FaunaVoxelBuilder.set_handle_color(h, egg_col)
		if gravid_timer >= GRAVIDITY_DURATION:
			events["release_fry"] = gravid_partner_genome
			is_gravid = false
			gravid_timer = 0.0
			gravid_partner_genome = {}

	# Molting (adults only - fry are still growing into their first shell).
	if maturity == MATURITY_ADULT:
		# Colony moult nights drain the timer faster (synchronised moults).
		_molt_timer = maxf(0.0, _molt_timer - dt * ColonyMind.shrimp_moult_mult(sim))
		if _molt_timer <= 0.0:
			_molt_timer = randf_range(MOLT_INTERVAL_MIN, MOLT_INTERVAL_MAX)
			_molt_flash = 1.0
			_moult_pale = 150.0
			ColonyMind.note(sim, "shrimp", "moult")
			_spawn_exuvia()
			# Drop the exuvia at substrate as a small KIND_SHRIMP waste so
			# snails / detritivores can graze it. sim_driver routes
			# waste_at via actor_kind to the right WasteParticle kind.
			events["waste_at"] = Vector3(position.x,
				substrate_top_y + 0.04, position.z)
			events["waste_amount"] = 0.05

	_update_maturity()

	# Death conditions.
	if maturity == MATURITY_SENESCENT and age >= max_age_s * 1.1:
		events["die"] = true
		return events
	if hunger >= 1.0 and energy < 0.1:
		events["die"] = true
		return events

	var target_velocity := Vector3.ZERO
	current_mode = Mode.WANDER

	# Tier 1: wall avoidance always adds.
	target_velocity += _wall_avoid(world_bounds) * 1.5
	# Soft intersection-fiction steering: avoid clipping through nearby shrimp,
	# hardscape cubes, and dense plant anchors.
	target_velocity += _neighbor_clearance_push(neighbors) * 1.1
	target_velocity += _plant_clearance_push(plants) * 0.9
	target_velocity += _hardscape_clearance_push() * 1.0

	# Tier 1.5: anti-predator sheltering. Under nearby fish-predator pressure
	# shrimp run for anemone/sponge/hydra structure and hunker down in cover.
	var predator_pressure: float = 0.0
	var predator_away: Vector3 = Vector3.ZERO
	if sim != null:
		for f in _nearby_fish(3.4 * 3.4):
			if not is_instance_valid(f):
				continue
			var species_v: Variant = f.get("species")
			var predatory: bool = not not f.get("shrimp_predator") \
				or String(species_v if species_v != null else "") == "betta"
			if not predatory:
				continue
			var d2f: float = f.global_position.distance_squared_to(position)
			if d2f > 3.4 * 3.4:
				continue
			var p: float = clampf(1.0 - sqrt(d2f) / 3.4, 0.0, 1.0)
			predator_pressure = maxf(predator_pressure, p)
			predator_away += (global_position - f.global_position).normalized() * p
	# Colony alarm: after a kill (or a predator loitering by the colony) the
	# whole colony hides, not just the shrimp inside the fish's reach.
	predator_pressure = maxf(predator_pressure, ColonyMind.shrimp_alarm(sim) * 0.6)
	# #348: cherry shrimp ~50 ms; crabs/lobsters 150–300 ms before the flip.
	if predator_pressure > 0.35 and shelter_bonus < 0.45 and hunger < 0.86 \
			and _escape_remaining <= 0.0 and _react_delay <= 0.0:
		var kind: String = "crab" if body_shape == "crab" else "cherry_shrimp"
		_react_delay = FishTiming.invert_react_seconds(kind, body_shape == "crab")
	if _react_delay > 0.0:
		_react_delay = maxf(0.0, _react_delay - dt)
		if _react_delay <= 0.0 and predator_pressure > 0.25 and shelter_bonus < 0.45:
			_escape_remaining = maxf(_escape_remaining, 0.28)
	if predator_pressure > 0.08 and hunger < 0.86:
		if _shelter_target == null:
			_shelter_target = _pick_shelter_plant(plants)
		if _shelter_target != null:
			current_mode = Mode.REST
			var shelter_pos: Vector3 = _shelter_target.global_position
			if _shelter_target is Coral:
				shelter_pos.y = _shelter_target.top_world_y() - 0.12
			else:
				shelter_pos.y += minf(0.55, maxf(0.08,
					(_shelter_target.top_world_y() - shelter_pos.y) * 0.35))
			var ring: float = _instance_yaw()
			shelter_pos += Vector3(cos(ring), 0.0, sin(ring)) * 0.34
			var to_cover: Vector3 = shelter_pos - position
			if to_cover.length() < 0.55:
				_escape_remaining = 0.0
				shelter_bonus = maxf(shelter_bonus, 0.45 + predator_pressure * 0.45)
				target_velocity *= 0.30
			else:
				shelter_bonus = maxf(shelter_bonus, 0.22 + predator_pressure * 0.30)
				target_velocity += to_cover.normalized() * max_speed * 1.25
			_apply_target(target_velocity)
			return events
		if predator_away.length_squared() > 1e-6:
			current_mode = Mode.REST
			target_velocity += predator_away.normalized() * max_speed * 1.35
			_apply_target(target_velocity)
			return events

	# A visible picking bout, interruptible by predators. Keep physiology
	# ticking while feeding; don't consume another bite every brain tick.
	if _forage_pause_s > 0.0:
		_forage_pause_s = maxf(0.0, _forage_pause_s - dt)
		current_mode = Mode.NIBBLE
		_apply_target(target_velocity * 0.15)
		return events

	# Tier 2: already paired - keep courting.
	if partner != null:
		if not is_instance_valid(partner) or partner.maturity != MATURITY_ADULT:
			partner = null
			court_timer = 0.0
		elif hunger > 0.75 or energy < 0.2:
			# CRITICAL HUNGER / EXHAUSTION ESCAPE.
			# Without this, a paired shrimp returned events at the bottom of
			# this branch on every tick — it couldn't break off to forage no
			# matter how starving it got. Pairs of starving adults could
			# starve to death together rather than abandon courtship. Here
			# we cut both partner-links cleanly and fall through to the
			# foraging tiers below.
			if is_instance_valid(partner):
				partner.partner = null
				partner.court_timer = 0.0
			partner = null
			court_timer = 0.0
		else:
			current_mode = Mode.COURT
			var to_p: Vector3 = partner.position - position
			var dist: float = to_p.length()
			# Walk alongside on substrate.
			var side := to_p.cross(Vector3.UP).normalized() * 0.25
			var ct: Vector3 = partner.position + side
			target_velocity += (ct - position).normalized() * max_speed * 0.7
			court_timer += dt
			if dist < 0.8 and court_timer >= COURT_DURATION:
				# Pick the female of the pair to become gravid. We compute
				# the offspring genome NOW (combining both parents) and stash
				# it on the female to release as fry once gravidity completes.
				var female: Shrimp = self if sex == 1 else partner
				var male: Shrimp = partner if sex == 1 else self
				female.is_gravid = true
				female.gravid_timer = 0.0
				female.gravid_partner_genome = female.produce_offspring_genome(male)
				breed_cooldown = 60.0
				energy = maxf(0.0, energy - 0.30)
				partner.breed_cooldown = 60.0
				partner.energy = maxf(0.0, partner.energy - 0.30)
				breed_count += 1
				partner.breed_count += 1
				if not bio.is_empty():
					bio["offspring"] = int(bio.get("offspring", 0)) + 1
				if partner != null and not partner.bio.is_empty():
					partner.bio["offspring"] = int(partner.bio.get("offspring", 0)) + 1
				partner.partner = null
				partner = null
				court_timer = 0.0
			_apply_target(target_velocity)
			return events

	# Tier 2.4: CLEANING STATION (cleaner-shrimp only). Real Lysmata
	# amboinensis set up "cleaning stations" - a fixed perch where fish
	# queue up to be cleaned of parasites and dead tissue. We approximate:
	# the shrimp finds the nearest fish with elevated stress within
	# CLEAN_RADIUS, walks toward it, then holds position for
	# CLEAN_HOLD_DURATION seconds. During the hold, the fish's stress
	# drops; the shrimp gains a small food reward. Cooldown prevents
	# the shrimp from chaining clean → clean → clean forever.
	_clean_cooldown = maxf(0.0, _clean_cooldown - dt)
	if is_cleaner and maturity != MATURITY_FRY and _clean_cooldown <= 0.0 \
			and hunger > 0.2 and sim != null:
		# Validate existing target.
		if _clean_target != null \
				and (not is_instance_valid(_clean_target)
					or _clean_target.position.distance_squared_to(position)
						> CLEAN_RADIUS * CLEAN_RADIUS * 4.0):
			_clean_target = null
			_clean_hold = 0.0
		# Find a target if we don't have one.
		if _clean_target == null:
			var best: Node3D = null
			var best_score: float = 0.45    # require min stress to bother
			for f in _nearby_fish(CLEAN_RADIUS * CLEAN_RADIUS):
				if not is_instance_valid(f) or f.maturity == Fish.MATURITY_FRY:
					continue
				var d2: float = f.position.distance_squared_to(position)
				if d2 > CLEAN_RADIUS * CLEAN_RADIUS:
					continue
				# Score = stress level. Highest-stress fish in range wins.
				var s: float = float(f.stress)
				var fam: float = float(clean_clients.get(String(f.id), 0.0))
				s += fam * 0.35
				if s > best_score:
					best_score = s
					best = f
			_clean_target = best
		if _clean_target != null and is_instance_valid(_clean_target):
			current_mode = Mode.CLEAN
			var to_t: Vector3 = (_clean_target as Node3D).position - position
			var dist: float = to_t.length()
			if dist > 0.35:
				# Approach the fish.
				target_velocity += to_t.normalized() * max_speed * 0.5
			else:
				# At the station - hold position, perform the clean.
				_clean_hold += dt
				# Fish stress drops + small hunger reward for the shrimp.
				if "stress" in _clean_target:
					_clean_target.stress = maxf(0.0,
						float(_clean_target.stress) - dt * 0.20)
				hunger = maxf(0.0, hunger - dt * 0.08)
				if _clean_hold >= CLEAN_HOLD_DURATION:
					_note_cleaning_familiarity(_clean_target)
					_clean_hold = 0.0
					_clean_target = null
					_clean_cooldown = CLEAN_COOLDOWN
			_apply_target(target_velocity)
			return events

	# Tier 2.5: CANNIBALISM. Only kicks in when the population is crowded
	# (>=22 shrimp). Below that, adults spare the fry so the colony can
	# build up. Above the threshold, hungry adults will eat young to keep
	# numbers in check - real cherry-shrimp self-thin this way.
	var shrimp_pop: int = sim.shrimp.size() if sim != null else 0
	if maturity == MATURITY_ADULT and hunger > 0.5 and shrimp_pop >= 22 \
			and randf() < 0.08 and sim != null:
		var claw_reach: float = 0.30 + claw_size * 0.12
		var fry_prey: Shrimp = null
		var best_d2: float = 1.0
		for s in sim.shrimp:
			if not is_instance_valid(s) or s == self:
				continue
			if s.maturity != MATURITY_FRY:
				continue
			# Cannibalism more likely when crowded.
			var d2: float = s.position.distance_squared_to(position)
			if d2 < best_d2:
				best_d2 = d2
				fry_prey = s
		if fry_prey != null:
			current_mode = Mode.HUNT
			var to_p: Vector3 = fry_prey.position - position
			if to_p.length() < claw_reach:
				events["kill_prey"] = fry_prey
				hunger = maxf(0.0, hunger - (0.35 + claw_size * 0.12))
				_note_gut(Color8(120, 48, 36))
				energy = minf(1.0, energy + 0.12)
				events["waste_at"] = position + Vector3(0, -0.05, 0)
				events["waste_amount"] = 0.10
			else:
				target_velocity += to_p.normalized() * max_speed * 1.2
				_apply_target(target_velocity)
				return events

	# Tier 3: rare predation on baby SNAILS only. Real shrimp don't usually
	# catch fish fry - they're too slow - so we leave fish-fry hunting out
	# of shrimp's repertoire entirely. Otherwise shrimp eat fish fry faster
	# than fish can recruit and the school crashes.
	if maturity == MATURITY_ADULT and hunger > 0.7 and randf() < 0.02:
		var claw_reach_snail: float = 0.40 + claw_size * 0.16
		var prey_pos: Vector3 = Vector3.INF
		var prey_ref: Node3D = null
		var best_d2: float = 1.2 * 1.2
		for s in baby_snails:
			if not is_instance_valid(s):
				continue
			var d2: float = (s as Node3D).global_position.distance_squared_to(position)
			if d2 < best_d2:
				best_d2 = d2
				prey_pos = (s as Node3D).global_position
				prey_ref = s
		if prey_ref != null:
			current_mode = Mode.HUNT
			var to_prey: Vector3 = prey_pos - position
			if to_prey.length() < claw_reach_snail:
				events["kill_prey"] = prey_ref
				hunger = maxf(0.0, hunger - (0.45 + claw_size * 0.10))
				energy = minf(1.0, energy + 0.15)
				events["waste_at"] = position + Vector3(0, -0.05, 0)
				events["waste_amount"] = 0.12
			else:
				target_velocity += to_prey.normalized() * max_speed * 1.3
				_apply_target(target_velocity)
				return events

	# Tier 4: seek breeding partner. Shrimp are happy to breed even when
	# moderately hungry as long as they have energy reserves. Crowding slows
	# reproduction — real colonies self-limit when the glass is full.
	if maturity == MATURITY_ADULT and breed_cooldown <= 0.0 and partner == null \
			and hunger < 0.6 and energy > 0.5 and _detritus_breed_ok():
		var colony_cap: int = 24
		if sim != null:
			var w: Node = sim.get_parent()
			if w != null and w.has_method("shrimp_carrying_capacity"):
				colony_cap = int(w.shrimp_carrying_capacity())
		# Senescent shrimp don't hold breeding space. Counting them let a
		# colony that filled in one burst stay a single age cohort: nothing
		# was born while it was full, and when that cohort aged out together
		# the colony went extinct (temporal soak: 51 -> 0). Now the colony
		# raises its replacements during the elders' senescent window.
		var overcrowded: bool = sim != null and _breeding_colony_size() >= colony_cap
		if not overcrowded:
			var best_mate: Shrimp = null
			var best_score: float = -INF
			for n in neighbors:
				if not (n is Shrimp):
					continue
				var s: Shrimp = n
				if s == self or s.species != species:
					continue
				if s.sex == sex or s.maturity != MATURITY_ADULT \
						or s.breed_cooldown > 0.0:
					continue
				if s.partner != null and is_instance_valid(s.partner):
					continue
				if s.hunger > 0.6 or s.energy < 0.45:
					continue
				var d2: float = s.position.distance_squared_to(position)
				if d2 > 9.0:
					continue
				var score: float = -d2 * 0.55 + _mate_habitat_score(s) * 1.8 \
					+ clampf(s.growth_factor / MAX_GROWTH, 0.0, 1.0) * 0.9
				if score > best_score:
					best_score = score
					best_mate = s
			if best_mate != null:
				partner = best_mate
				best_mate.partner = self
				court_timer = 0.0
				best_mate.court_timer = 0.0

	# Tier 5: claim nearby waste. The actual eat is resolved by SimDriver.
	var best_w: WasteParticle = null
	var best_w_d2: float = 25.0
	var waste_near: Array = waste
	if sim != null and sim.has_method("query_waste_in_radius"):
		waste_near = sim.query_waste_in_radius(position, 5.0)
	for w in waste_near:
		if not is_instance_valid(w):
			continue
		var d2: float = (w as Node3D).global_position.distance_squared_to(position)
		var max_dist: float = 25.0 if w.kind == 3 else 4.0
		if d2 < max_dist and d2 < best_w_d2:
			best_w_d2 = d2
			best_w = w
	if best_w != null:
		var wpos: Vector3 = best_w.global_position
		var crowd_n: int = 0
		for n in neighbors:
			if not (n is Shrimp) or n == self:
				continue
			if (n as Shrimp).position.distance_squared_to(wpos) < 0.28 * 0.28:
				crowd_n += 1
		if crowd_n < 2:
			current_mode = Mode.FORAGE_WASTE
			var ring: float = _instance_yaw()
			var stand_off: Vector3 = Vector3(cos(ring), 0.0, sin(ring)) * 0.24
			var to_w: Vector3 = (wpos + stand_off) - position
			if to_w.length() < 0.3:
				if best_w.kind == 3 and best_w.food_subtype == WasteParticle.FOOD_SUB_WAFER \
						and best_w.has_method("rasp_wafer"):
					if best_w.rasp_wafer(0.14):
						events["eat_waste"] = best_w
					else:
						finish_detritus_meal()
						_note_gut(Color8(120, 88, 48))
				else:
					events["eat_waste"] = best_w
				# SimDriver grants nutrition only to the successful claimant.
				_apply_target(target_velocity * 0.15)
				return events
			else:
				target_velocity += to_w.normalized() * max_speed * 0.9
				_apply_target(target_velocity)
				return events

	# Tier 5.5: ALGAE - Shrimp are excellent algae eaters.
	if hunger > 0.2:
		var best_a: Node3D = null
		var best_a_d2: float = 4.0
		for a in _nearby_algae(algae_array, 2.0):
			if not is_instance_valid(a) or a.biomass() <= 0:
				continue
			var d2: float = a.global_position.distance_squared_to(position)
			if d2 < best_a_d2:
				best_a_d2 = d2
				best_a = a
		if best_a != null:
			current_mode = Mode.NIBBLE
			var to_a: Vector3 = best_a.global_position - position
			if to_a.length() < 0.4:
				var taken: int = best_a.nibble(2)
				if taken > 0:
					hunger = maxf(0.0, hunger - 0.25 * float(taken))
					_note_gut(Color8(64, 120, 48))
					_try_eat_exuvia()
					energy = minf(1.0, energy + 0.08)
					_forage_pause_s = 0.7
					events["waste_at"] = position + Vector3(0, -0.05, 0)
					events["waste_amount"] = 0.10 * float(taken)
					_apply_target(target_velocity * 0.15)
					return events
			else:
				target_velocity += to_a.normalized() * max_speed * 1.0
				_apply_target(target_velocity)
				return events

	# Tier 5b: FLOATER ROOT AUFWUCHS (#33). Climb dangling roots before plants.
	if hunger > 0.35 and sim != null:
		var w_sh: Node = sim.get_parent()
		if w_sh != null and w_sh.has_method("query_floaters_in_radius"):
			var best_fp: FloatingPlant = null
			var best_fp_d2: float = 4.0
			var best_root: Vector3 = Vector3.INF
			for fp in w_sh.query_floaters_in_radius(position, 2.0):
				if not (fp is FloatingPlant) or fp.root_biofilm < 0.12:
					continue
				for rp in fp.root_world_positions():
					var d2r: float = (rp as Vector3).distance_squared_to(position)
					if d2r < best_fp_d2:
						best_fp_d2 = d2r
						best_fp = fp
						best_root = rp
			if best_fp != null:
				current_mode = Mode.NIBBLE
				var tgt: Vector3 = best_root
				if position.distance_squared_to(tgt) < 0.16:
					var grazed: float = minf(0.15, best_fp.root_biofilm)
					best_fp.root_biofilm = maxf(0.0, best_fp.root_biofilm - grazed)
					hunger = maxf(0.0, hunger - grazed * 1.2)
					energy = minf(1.0, energy + grazed * 0.4)
					_forage_pause_s = 0.7
					_apply_target(target_velocity * 0.15)
					return events
				else:
					target_velocity += (tgt - position).normalized() * max_speed * 0.9
					_apply_target(target_velocity)
					return events

	# Placed biofilm objects (cholla wood, almond leaves, sponge filter, moss ball, feed dish).
	if hunger > 0.24 and sim != null:
		var w_bio: Node = sim.get("world")
		if w_bio != null and w_bio.has_method("query_biofilm_site_near"):
			var bio_pt: Vector3 = w_bio.call("query_biofilm_site_near", position, 5.5)
			if bio_pt != Vector3.ZERO:
				current_mode = Mode.NIBBLE
				if position.distance_squared_to(bio_pt) < 0.25:
					hunger = maxf(0.0, hunger - dt * 0.22)
					energy = minf(1.0, energy + dt * 0.10)
					_forage_pause_s = 0.65
					_apply_target(target_velocity * 0.15)
					return events
				target_velocity += (bio_pt - position).normalized() * max_speed * 0.88
				_apply_target(target_velocity)
				return events

	# Tier 6: PLANTS - Only if plants are growing well and algae/food is scarce.
	if hunger > 0.4:
		# Corals are fallback forage when detritus/algae are scarce.
		if hunger > 0.82:
			var best_coral: Plant = null
			var best_coral_d2: float = 6.0
			for p in _nearby_plants(plants, 2.5):
				if not is_instance_valid(p) or p.biomass() < 10:
					continue
				if p is Coral:
					var d2c: float = p.global_position.distance_squared_to(position)
					if body_shape in ["crab", "lobster"] and p.top_world_y() > substrate_top_y + _ground_band() + 0.25:
						continue
					if d2c < best_coral_d2:
						best_coral_d2 = d2c
						best_coral = p
			if best_coral != null:
				current_mode = Mode.NIBBLE
				var coral_top: Vector3 = best_coral.global_position
				coral_top.y = best_coral.top_world_y()
				if coral_top.distance_squared_to(position) < 0.35 * 0.35:
					var ctaken: int = best_coral.nibble(1)
					if ctaken > 0:
						hunger = maxf(0.0, hunger - 0.20 * float(ctaken))
						energy = minf(1.0, energy + 0.05)
						events["waste_at"] = position + Vector3(0, -0.05, 0)
						events["waste_amount"] = 0.09 * float(ctaken)
						_apply_target(target_velocity)
						return events
				else:
					target_velocity += (coral_top - position).normalized() * max_speed * 1.0
					_apply_target(target_velocity)
					return events

		# Clean reachable leaf surfaces first. A nearby plant's root does
		# not make food high in its canopy magically reachable.
		for p in _nearby_plants(plants, 1.2):
			if not is_instance_valid(p) or not (p is Plant):
				continue
			if p.graze_detritus_fleck(global_position, 0.45):
				current_mode = Mode.NIBBLE
				hunger = maxf(0.0, hunger - 0.14)
				energy = minf(1.0, energy + 0.03)
				_forage_pause_s = 0.7
				_apply_target(target_velocity * 0.15)
				return events

		if climb_target == null:
			var best_p: Plant = null
			var best_p_d2: float = 12.0
			for p in _nearby_plants(plants, 3.5):
				if not is_instance_valid(p) or not (p is Plant) or p.is_dying:
					continue
				var site: Vector3 = _plant_food_site(p)
				if not site.is_finite():
					continue
				var d2: float = site.distance_squared_to(global_position)
				if d2 < best_p_d2:
					best_p_d2 = d2
					best_p = p
			if best_p != null:
				climb_target = best_p
				climb_remaining_time = CLIMB_GIVE_UP_TIME
				set_meta("_swim_arc_from", global_position)

	if climb_target != null:
		if not is_instance_valid(climb_target) or climb_target.is_dying or hunger < 0.28:
			climb_target = null
			if has_meta("_swim_arc_from"):
				remove_meta("_swim_arc_from")
		else:
			var site: Vector3 = _plant_food_site(climb_target)
			if not site.is_finite():
				climb_target = null
			else:
				climb_remaining_time -= dt
				current_mode = Mode.CLIMB
				var to_site: Vector3 = site - global_position
				if to_site.length() < 0.45:
					if has_meta("_swim_arc_from"):
						remove_meta("_swim_arc_from")
					var taken: int = climb_target.graze_surface_food(1, global_position, 0.5)
					# Tissue is a last resort, after surface food is exhausted.
					if taken == 0 and hunger > 0.82:
						taken = climb_target.nibble(1)
					if taken > 0:
						current_mode = Mode.NIBBLE
						hunger = maxf(0.0, hunger - 0.16 * float(taken))
						energy = minf(1.0, energy + 0.04)
						_forage_pause_s = 0.8
						events["waste_at"] = global_position + Vector3(0, -0.05, 0)
						events["waste_amount"] = 0.04 * float(taken)
						_apply_target(target_velocity * 0.15)
						return events
				else:
					# #290: perch-to-perch swim lifts, glides, descends in an arc.
					if not has_meta("_swim_arc_from"):
						set_meta("_swim_arc_from", global_position)
					var arc_from: Vector3 = get_meta("_swim_arc_from") as Vector3
					var horiz0: float = Vector3(site.x - arc_from.x, 0.0, site.z - arc_from.z).length()
					var horiz: float = Vector3(site.x - global_position.x, 0.0, site.z - global_position.z).length()
					var u: float = 1.0 - clampf(horiz / maxf(horiz0, 0.15), 0.0, 1.0)
					var arc_aim: Vector3 = FishEaseArcs.shrimp_swim_arc(arc_from, site, u, 0.55)
					var to_arc: Vector3 = arc_aim - global_position
					if to_arc.length_squared() > 1e-6:
						target_velocity += to_arc.normalized() * max_speed * 0.85
					else:
						target_velocity += to_site.normalized() * max_speed * 0.75
				if climb_remaining_time <= 0.0:
					climb_target = null
					if has_meta("_swim_arc_from"):
						remove_meta("_swim_arc_from")

	# Default: wander on substrate.
	if current_mode == Mode.WANDER:
		# Cheap wander: drift along heading with mild randomness.
		var wander_dir: Vector3 = heading + Vector3(
			randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3)
		)
		wander_dir.y = 0.0
		target_velocity += wander_dir.normalized() * max_speed * 0.4
		# Colony swarm: a fresh food drop pulls idle shrimp in together.
		target_velocity += ColonyMind.shrimp_swarm_pull(sim, position, hunger) * max_speed

	# Night-time dampening - shrimp slow by day; inherit the night when fish sleep (#33).
	if sim != null:
		var dl: float = float(sim.daylight())
		var night_factor: float = 0.35 + 0.65 * dl
		if dl < 0.28 and sim.has_method("tank_asleep_fraction"):
			var asleep: float = float(sim.tank_asleep_fraction())
			if asleep > 0.55:
				night_factor = 0.52 + 0.48 * dl
		target_velocity *= night_factor

	# Prefer MusicContext (unified generative/external clock); fall back to
	# the music_reactive group for legacy external-only scenes.
	var mods: Dictionary = _sample_music_mods()
	if not mods.is_empty():
		var spd_mul: float = float(mods.get("speed", 1.0))
		target_velocity *= spd_mul
		if bool(mods.get("beat_dart", false)):
			target_velocity *= 1.45

	# Size growth from feeding (mirrors Fish.growth_factor logic).
	if maturity == MATURITY_ADULT:
		if hunger < 0.35:
			growth_factor = minf(growth_factor + 0.0007 * dt, MAX_GROWTH)
		elif hunger > 0.7:
			growth_factor = maxf(growth_factor - 0.0004 * dt, 0.7)

	_apply_target(target_velocity)
	return events


func finish_detritus_meal() -> void:
	hunger = maxf(0.0, hunger - 0.30)
	energy = minf(1.0, energy + 0.04)
	_forage_pause_s = maxf(_forage_pause_s, 0.7)


func _plant_food_site(plant: Plant) -> Vector3:
	var site: Vector3 = plant.surface_graze_site(global_position)
	if not site.is_finite() and hunger > 0.82:
		site = plant.global_position
		site.y = plant.graze_target_world_y()
	# Heavier bottom walkers forage low structure instead of flying to tips.
	if site.is_finite() and body_shape in ["crab", "lobster"] \
			and site.y > substrate_top_y + _ground_band() + 0.25:
		return Vector3.INF
	return site


func _apply_target(t: Vector3) -> void:
	_target_velocity = _constrain_velocity_to_tank(t)


func _constrain_velocity_to_tank(vel: Vector3) -> Vector3:
	var w: Node = null
	if sim != null:
		w = sim.get_parent()
	return FaunaBoundary.constrain_velocity(w, global_position, vel, 0.32, 0.58, 0.38)


var _target_velocity: Vector3 = Vector3.ZERO
var _prev_target_velocity: Vector3 = Vector3.ZERO
var _visual_heading: Vector3 = Vector3(0.0, 0.0, -1.0)
var _was_camera_visible: bool = true
var _yaw_rate_state: float = 0.0
var _speed_ease: float = 0.0
const VISUAL_TURN_CAP: float = 5.5
# Tail-flip escape (#23). A caridean shoots BACKWARDS with its head still
# toward the threat; flexing the abdomen off-centre steers the thrust up to
# FLIP_CONE off straight back, and the body yaws only slowly between flips.
# When safety lies ahead (beyond the cone plus FLIP_REACH) it bolts forward.
const ESCAPE_FLIP_CONE: float = 0.6
const ESCAPE_FLIP_REACH: float = 0.8
const ESCAPE_FLIP_YAW_RATE: float = 2.0
# Touchdown (#37): the last of a descent eases onto the floor, then the body
# dips once on its legs. Grip engages once the feet are within GRIP_EPS.
const LAND_EASE_RATE: float = 4.0
const LAND_GRIP_EPS: float = 0.006
const LAND_SETTLE_TIME: float = 0.3
const LAND_SETTLE_DEPTH: float = 0.016
var _floor_gripped: bool = false
var _land_drop: float = 0.0
var _land_settle_t: float = 0.0
var _land_settle_amp: float = 0.0


var _music_ctx_ref: Node = null
var _music_ctx_checked: bool = false
var _music_mods_cache: Dictionary = {}
var _music_mods_next_ms: int = 0


func _sample_music_mods() -> Dictionary:
	var now_ms: int = Time.get_ticks_msec()
	if now_ms < _music_mods_next_ms:
		return _music_mods_cache
	_music_mods_next_ms = now_ms + 100
	if not _music_ctx_checked:
		_music_ctx_checked = true
		_music_ctx_ref = AppServices.music_context()
		if _music_ctx_ref == null and get_tree() != null:
			_music_ctx_ref = get_tree().get_first_node_in_group("music_reactive")
	if _music_ctx_ref != null and is_instance_valid(_music_ctx_ref) \
			and _music_ctx_ref.has_method("fauna_behavior_mods"):
		if _music_ctx_ref.name == "MusicContext":
			_music_mods_cache = _music_ctx_ref.fauna_behavior_mods(get_instance_id(), _music_traits())
		else:
			_music_mods_cache = _music_ctx_ref.fauna_behavior_mods(get_instance_id())
	else:
		_music_mods_cache = {}
	return _music_mods_cache


func _music_traits() -> Dictionary:
	var sleep_d: float = 1.0 if current_mode == Mode.REST else 0.0
	var stress_v: float = clampf(_escape_remaining, 0.0, 1.0)
	if get("stress") != null:
		stress_v = maxf(stress_v, float(get("stress")))
	return {
		"swim_pattern": "shuffle", "boldness": 0.45, "calm": 0.55,
		"stress": stress_v, "sleep_depth": sleep_d,
	}


func _look_up_for_direction(d: Vector3) -> Vector3:
	if d.length_squared() < 1e-8:
		return Vector3.UP
	if absf(d.normalized().dot(Vector3.UP)) > 0.95:
		return Vector3.FORWARD
	return Vector3.UP


func _motion_substep(dt: float) -> void:
	if _hydro_profile.is_empty():
		_hydro_profile = Hydrodynamics.profile_for_locomotion("shrimp", 0.14)
	_swim_phase = fposmod(_swim_phase + dt * (3.0 + speed * 4.0), TAU)
	var pre_move: Vector3 = global_position
	var bottom_walker: bool = body_shape in ["crab", "lobster"]
	var on_floor: bool = global_position.y <= substrate_top_y + 0.22
	var target_dir: Vector3 = heading
	var target_spd: float = 0.0
	var brain_target: Vector3 = _target_velocity
	if sim != null and sim.has_method("sim_tick_blend"):
		var blend: float = sim.sim_tick_blend()
		brain_target = _prev_target_velocity.lerp(_target_velocity, blend)
	# Foot contact removes vertical steering, without rewriting the brain's
	# command. Open-water shrimp settle gently between swimming bouts.
	if bottom_walker or (on_floor and climb_target == null and brain_target.y <= 0.0):
		brain_target.y = 0.0
		var flat_heading := Vector3(heading.x, 0.0, heading.z)
		if flat_heading.length_squared() > 1e-6:
			heading = flat_heading.normalized()
	if brain_target.length_squared() > 1e-4:
		target_spd = brain_target.length()
		target_dir = brain_target.normalized()
	target_spd *= _day_activity_mult()
	var constrained: Vector3 = _constrain_velocity_to_tank(target_dir * target_spd)
	if constrained.length_squared() > 1e-6:
		target_dir = constrained.normalized()
		target_spd = constrained.length()
	# A tail flip keeps the head toward the threat: the body only yaws so its
	# tail lines up with safety, instead of turning to face where it is going.
	var tail_flip: bool = _escape_remaining > 0.0 \
		and (-heading).angle_to(target_dir) <= ESCAPE_FLIP_CONE + ESCAPE_FLIP_REACH
	var steer_dir: Vector3 = -target_dir if tail_flip else target_dir
	var angle: float = heading.angle_to(steer_dir)
	if angle > 0.0005:
		var axis: Vector3 = heading.cross(steer_dir)
		if axis.length_squared() < 1e-6:
			axis = Vector3.UP
		axis = axis.normalized()
		# #264: angular spring with rate cap (not constant-rate yaw).
		var rate_cap: float = ESCAPE_FLIP_YAW_RATE if tail_flip else max_turn_rate
		var want_rate: float = minf(rate_cap, angle / maxf(dt, 1e-4))
		_yaw_rate_state = move_toward(_yaw_rate_state, want_rate, rate_cap * 3.5 * dt)
		var turn: float = minf(_yaw_rate_state * dt, angle)
		heading = heading.rotated(axis, turn).normalized()
		if not heading.is_finite() or heading.length_squared() < 0.5:
			heading = Vector3(sin(_last_yaw), 0.0, -cos(_last_yaw))
	else:
		_yaw_rate_state = move_toward(_yaw_rate_state, 0.0, max_turn_rate * 2.5 * dt)
	var w: Node = sim.get_parent() if sim != null else null
	var flow_vel: Vector3 = SimGate.sample_flow(w, global_position)
	if w != null:
		target_spd *= Hydrodynamics.upstream_effort(flow_vel, heading)
	var move_dir: Vector3 = heading
	if _escape_remaining > 0.0:
		_escape_remaining = maxf(0.0, _escape_remaining - dt)
		if tail_flip:
			move_dir = _tail_flip_direction(target_dir)
		else:
			heading = target_dir.normalized()
			move_dir = heading
		var burst_speed: float = maxf(max_speed * 1.8, 0.65)
		# #265: ease start/stop over ~two strides instead of a linear ramp.
		_speed_ease = MotionEase.damp(_speed_ease, burst_speed, 4.5, dt)
		speed = _speed_ease
	elif on_floor or bottom_walker:
		# Legs provide traction; idle swimmers' residual stroke thrust must
		# not make a resting bottom animal skate across the substrate.
		var corner_pace: float = lerpf(0.45, 1.0, clampf(heading.dot(target_dir), 0.0, 1.0))
		var want_spd: float = target_spd * corner_pace
		_speed_ease = MotionEase.damp(_speed_ease, want_spd, 3.2 if bottom_walker else 4.0, dt)
		speed = _speed_ease
	else:
		var stroke: float = Hydrodynamics.stroke_thrust(
			_swim_phase, _hydro_profile, speed, target_spd, max_speed)
		if climb_target != null or global_position.y > substrate_top_y + 0.35:
			stroke += maxf(0.0, sin(_swim_phase * 2.35)) * 0.18
		var drag_k: float = Hydrodynamics.drag_coeff(0.14, _hydro_profile)
		speed = Hydrodynamics.integrate_speed(
			speed, target_spd, stroke, drag_k, 3.0, dt, true)
		_speed_ease = speed
	if flow_vel.length_squared() > 1e-6 and not on_floor and not bottom_walker:
		global_position += flow_vel * dt * Hydrodynamics.flow_coupling(0.14)
	if tail_flip and w != null and w.has_method("stamp_pigment"):
		_pigment_flip_t -= dt
		if _pigment_flip_t <= 0.0:
			_pigment_flip_t = 0.12
			w.stamp_pigment(global_position - heading * 0.12, 0.08, base_color, 0.08)
	# Substrate grip — planted feet when walking, not tail-flipping (#21).
	# Arriving from above, the last of the drop eases in instead of snapping
	# 0.14 down in one frame (#37); once the feet are down the floor holds
	# exactly, so a walker neither skates nor bobs and cannot drift up.
	var floor_y: float = substrate_top_y + 0.08
	if climb_target == null and _escape_remaining <= 0.0 \
			and global_position.y <= substrate_top_y + 0.22:
		if _floor_gripped or global_position.y - floor_y <= LAND_GRIP_EPS:
			if not _floor_gripped:
				_floor_gripped = true
				_land_settle_amp = clampf(_land_drop / 0.14, 0.0, 1.0)
				_land_settle_t = LAND_SETTLE_TIME if _land_settle_amp > 0.05 else 0.0
			global_position.y = floor_y
		else:
			_land_drop = maxf(_land_drop, global_position.y - floor_y)
			global_position.y = lerpf(global_position.y, floor_y, 1.0 - exp(-LAND_EASE_RATE * dt))
		if target_spd < 0.4:
			speed = minf(speed, target_spd + 0.05)
	else:
		_floor_gripped = false
		_land_drop = 0.0
	velocity = move_dir * speed
	if climb_target == null and not on_floor and not bottom_walker:
		_settle_speed = move_toward(_settle_speed, 0.35, dt * 1.2)
		velocity.y -= _settle_speed
	else:
		_settle_speed = 0.0
	global_position += velocity * dt
	if bottom_walker or global_position.y < substrate_top_y + 0.08:
		global_position.y = move_toward(global_position.y, substrate_top_y + 0.08, dt * 2.0)
		global_position.y = maxf(global_position.y, substrate_top_y + 0.08)
	global_position = SimGate.clamp_xyz_in_tank(w, global_position, 0.20, 0.14)
	if speed > 0.55 and w != null:
		if w.has_method("deposit_wake"):
			w.deposit_wake(global_position, move_dir * speed, 0.14)
		if w.has_method("brush_plants_near") and randf() < dt * 0.5:
			w.brush_plants_near(global_position, move_dir, speed, 0.55)
		if w.has_method("spawn_creature_substrate_dust") and speed > 0.65 and randf() < dt * 0.35:
			w.spawn_creature_substrate_dust(global_position, 1.1)
	# Same non-finite guard as fish.gd — look_at(NaN) corrupts the basis and
	# every child VoxelBatch instance floods instance_set_transform errors.
	if not global_position.is_finite() or not transform.is_finite():
		push_warning("[Shrimp] non-finite motion transform detected; recovering from last yaw.")
		if not global_position.is_finite():
			var safe_y: float = substrate_top_y + 0.1
			var gp_bad: Vector3 = global_position
			var sx: float = gp_bad.x if is_finite(gp_bad.x) else 0.0
			var sz: float = gp_bad.z if is_finite(gp_bad.z) else 0.0
			global_position = Vector3(sx, safe_y, sz)
		heading = Vector3(sin(_last_yaw), 0.0, -cos(_last_yaw))
		var recover_d: Vector3 = heading
		if recover_d.is_finite():
			var up_r: Vector3 = _look_up_for_direction(recover_d)
			transform.basis = Basis.looking_at(recover_d, up_r)
	if speed > 0.04 and heading.length_squared() > 1e-4:
		# The body shows its real facing, tail flip included: a flip moves the
		# animal backwards along it rather than spinning it round (#23).
		var d: Vector3 = _visual_heading_for_display(dt, heading)
		# GROUND-LOCK. Orienting to the full 3D heading pitched the whole
		# body nose-down whenever gravity pulled it toward the substrate, so
		# a shrimp "crawling" was permanently tipped forward at whatever
		# angle it happened to be descending at. A walking animal stays
		# level: flatten to yaw while it is on the bottom, and only allow
		# pitch when it is genuinely swimming in open water.
		var on_bottom: bool = global_position.y <= substrate_top_y + _ground_band()
		if on_bottom:
			d = Vector3(d.x, 0.0, d.z)
			if d.length_squared() < 1e-6:
				d = Vector3(sin(_last_yaw), 0.0, -cos(_last_yaw))
			d = d.normalized()
		if d.is_finite():
			var up: Vector3 = _look_up_for_direction(d)
			look_at(global_position + d, up)
			if not transform.is_finite():
				transform.basis = Basis.looking_at(d, up)
	var current_yaw: float = atan2(heading.x, -heading.z)
	var yaw_diff: float = wrapf(current_yaw - _last_yaw, -PI, PI)
	_last_yaw = current_yaw
	var yaw_rate: float = yaw_diff / maxf(dt, 0.0001)
	# On the bottom a turning animal leans only slightly — banking like an
	# aircraft is a swimmer's motion and read as the shrimp rolling over.
	var grounded: bool = global_position.y <= substrate_top_y + _ground_band()
	var bank_limit: float = 0.12 if grounded else 0.4
	var bank_target: float = clampf(-yaw_rate * (0.07 if grounded else 0.2),
		-bank_limit, bank_limit)
	_bank = lerpf(_bank, bank_target, 1.0 - exp(-dt * 5.0))
	if _bank_pivot != null:
		_bank_pivot.rotation.z = _bank
	var ground_delta: Vector3 = global_position - pre_move
	ground_delta.y = 0.0
	# A flip is swimming, not walking: legs tuck rather than scurry backwards.
	_tick_gait(dt, grounded and _escape_remaining <= 0.0, ground_delta.length())


# Thrust direction for a tail flip: straight back along the body, bent toward
# the safe direction by at most ESCAPE_FLIP_CONE. The caller only flips when
# safety is within CONE + REACH of straight back, so this always leads away.
func _tail_flip_direction(safe_dir: Vector3) -> Vector3:
	var back: Vector3 = -heading
	var flat: Vector3
	if back.angle_to(safe_dir) <= ESCAPE_FLIP_CONE:
		flat = safe_dir.normalized()
	else:
		var axis: Vector3 = back.cross(safe_dir)
		if axis.length_squared() < 1e-8:
			flat = back
		else:
			flat = back.rotated(axis.normalized(), ESCAPE_FLIP_CONE).normalized()
	# #291: early flip pitches up, then glides down.
	var esc_frac: float = clampf(_escape_remaining / 0.28, 0.0, 1.0)
	return FishEaseArcs.shrimp_flip_arc(flat, esc_frac)


# ---- Crawling gait ----------------------------------------------------

# How far above the substrate still counts as "on the bottom". Scaled by the
# animal so a big lobster is not judged by a shrimp's clearance.
func _ground_band() -> float:
	return 0.18 + effective_size() * 0.35


# Gait character per body plan. This is where "different ways of crawling"
# lives — a crab does not move like a lobster, and the difference is mostly
# step rate, amplitude, and whether it walks sideways.
#
#   steps_per_unit : leg cycles per world unit travelled. Higher = scurrying.
#   swing          : how far a leg swings, radians.
#   bob            : vertical body bob per step, world units.
#   waddle         : side-to-side yaw wobble, radians.
#   sideways       : how much the body faces across its direction of travel.
func _gait_profile() -> Dictionary:
	match body_shape:
		"crab":
			# Crabs walk SIDEWAYS — the leg joints only bend that way. Facing
			# across the direction of travel is the whole silhouette.
			return {"steps_per_unit": 7.5, "swing": 0.55, "bob": 0.030,
				"waddle": 0.05, "sideways": 1.0}
		"lobster":
			# Heavy and deliberate: long slow strides, real weight transfer.
			return {"steps_per_unit": 3.2, "swing": 0.42, "bob": 0.055,
				"waddle": 0.10, "sideways": 0.0}
		"mantis":
			# Stalking — low, smooth, minimal bob so it reads as deliberate.
			return {"steps_per_unit": 4.5, "swing": 0.34, "bob": 0.018,
				"waddle": 0.04, "sideways": 0.0}
		_:
			# Caridean shrimp: quick, light, high step rate, tiny amplitude.
			return {"steps_per_unit": 9.0, "swing": 0.30, "bob": 0.022,
				"waddle": 0.13, "sideways": 0.0}


# Advance the walk cycle and pose the body from it.
func _tick_gait(dt: float, grounded: bool, travel_distance: float = -1.0) -> void:
	if _bank_pivot == null:
		return
	var g: Dictionary = _gait_profile()
	if grounded:
		# Distance-driven: the cycle advances with ground covered, so the
		# legs stop when the animal stops and quicken when it hurries.
		var distance: float = travel_distance if travel_distance >= 0.0 else speed * dt
		_gait_phase += distance * float(g["steps_per_unit"]) * TAU
	else:
		# Swimming: legs tuck and idle rather than freezing mid-stride.
		_gait_phase += dt * 1.5
	_gait_phase = fposmod(_gait_phase, TAU)

	var gait_speed: float = travel_distance / maxf(dt, 0.0001) if travel_distance >= 0.0 else speed
	var moving: float = clampf(gait_speed / 0.35, 0.0, 1.0) if grounded else 0.0

	# Legs swing fore/aft around their own pivots, in alternating tripod.
	for entry in _leg_pivots:
		var node: Node3D = entry.get("node")
		if node == null or not is_instance_valid(node):
			continue
		var ph: float = _gait_phase + float(entry["phase"])
		# A longer loaded stance and a quicker lifted recovery read as feet
		# pushing against a surface, rather than paddling through it.
		var cycle: float = fposmod(ph, TAU) / TAU
		var stance: float = 0.64
		var stroke: float = cycle / stance if cycle < stance else (cycle - stance) / (1.0 - stance)
		var swing: float = (lerpf(1.0, -1.0, stroke) if cycle < stance else lerpf(-1.0, 1.0, stroke)) * float(g["swing"]) * moving
		var lift: float = 0.0 if cycle < stance else sin(stroke * PI) * float(g["swing"]) * 0.45 * moving
		node.rotation.x = swing
		node.rotation.z = lift * float(entry["side"])

	# Body bob at twice leg frequency — two footfalls per cycle.
	var bob: float = sin(_gait_phase * 2.0) * float(g["bob"]) * moving
	_gait_bob = lerpf(_gait_bob, bob, 1.0 - exp(-dt * 12.0))
	# Touchdown settle (#37): one soft dip and recovery as the legs take the
	# weight, scaled by how far the animal eased down onto the floor.
	var settle: float = 0.0
	if _land_settle_t > 0.0:
		_land_settle_t = maxf(0.0, _land_settle_t - dt)
		settle = sin(PI * (1.0 - _land_settle_t / LAND_SETTLE_TIME)) * LAND_SETTLE_DEPTH * _land_settle_amp
	_bank_pivot.position.y = _body_pivot_rest_y + _gait_bob - settle

	# Waddle: a small yaw wobble in step with the legs. Subtle, but it is
	# what stops a walking animal looking like it is on rails.
	var waddle: float = sin(_gait_phase) * float(g["waddle"]) * moving
	_bank_pivot.rotation.y = waddle

	# Crabs face across their travel direction.
	var sideways: float = float(g["sideways"])
	if sideways > 0.0:
		_bank_pivot.rotation.y = waddle + (PI * 0.5) * sideways


func _visual_heading_for_display(dt: float, desired: Vector3) -> Vector3:
	if desired.length_squared() < 1e-6:
		return _visual_heading
	if _visual_heading.length_squared() < 1e-6:
		_visual_heading = desired
		return _visual_heading
	var angle: float = _visual_heading.angle_to(desired)
	if angle < 0.0003:
		_visual_heading = desired
		return _visual_heading
	var axis: Vector3 = _visual_heading.cross(desired)
	if axis.length_squared() < 1e-6:
		_visual_heading = desired
		return _visual_heading
	axis = axis.normalized()
	var step: float = minf(VISUAL_TURN_CAP * dt, angle)
	_visual_heading = _visual_heading.rotated(axis, step).normalized()
	return _visual_heading


func _snap_motion_interp() -> void:
	_prev_target_velocity = _target_velocity
	if heading.length_squared() > 1e-6:
		_visual_heading = heading


func _update_visibility_interp() -> void:
	if sim == null or not sim.has_method("is_creature_visible_to_camera"):
		return
	var vis: bool = sim.is_creature_visible_to_camera(self)
	if vis != _was_camera_visible:
		_snap_motion_interp()
	_was_camera_visible = vis


# ---- Physics + animation (render rate) ----

func _process(dt: float) -> void:
	if sim != null:
		dt *= sim.time_scale
		if dt <= 0.0:
			return

	# Death sequence — tilts, sinks, fades over DEATH_DURATION before
	# the sim_driver actually frees us. Skips the normal motion pipeline.
	if _dying:
		_animate_death(dt)
		return

	_update_visibility_interp()

	var on_cam: bool = sim == null or not sim.has_method("is_creature_visible_to_camera") \
		or sim.is_creature_visible_to_camera(self)
	# Substep at high time_scale — same stability rationale as fish.gd.
	# Off-camera shrimp take one step; 5× and 10× share the on-camera cap.
	var step_cap: int = 3 if on_cam else 1
	var n_steps: int = clampi(int(ceil(minf(dt, 0.32) / maxf(0.035 / clampf(speed / maxf(max_speed, 0.12), 0.5, 1.4), 0.022))), 1, step_cap)
	var sub_dt: float = dt / float(n_steps)
	for _step_i in n_steps:
		_motion_substep(sub_dt)

	var do_body_anim: bool = on_cam
	if not do_body_anim:
		return

	# Animation: tail flicks + pleopod paddle + antennae twitch + walking bob.
	_pleopod_phase += dt * (4.5 + speed * 5.0)
	# Tail-flick amplitude scales sharply with speed. A calm shrimp barely
	# twitches its tail; a spooked or fleeing shrimp executes the classic
	# big rapid "tail flip" escape - real shrimp use this to shoot
	# backwards away from predators.
	var tail_amp: float = 0.12 + minf(speed * 0.45, 0.45)
	if _escape_remaining > 0.0:
		tail_amp = 0.65 + _escape_remaining * 0.4
	if _tail_pivot != null:
		_tail_pivot.rotation.x = sin(_swim_phase) * tail_amp
	if _antenna_pivot != null:
		# #242: antennae as MotionChains driven by yaw rate + drag, not pure sine.
		var yaw_now: float = atan2(heading.x, -heading.z) if heading.length_squared() > 1e-6 else 0.0
		var yaw_rate: float = wrapf(yaw_now - _last_antenna_yaw, -PI, PI) / maxf(dt, 1e-4)
		_last_antenna_yaw = yaw_now
		var root: float = clampf(yaw_rate * 0.08, -0.55, 0.55) \
			+ sin(_swim_phase) * 0.06 * clampf(speed / maxf(max_speed, 0.1), 0.0, 1.0)
		var hang: float = 0.18 * (1.0 - clampf(speed / maxf(max_speed, 0.1), 0.0, 1.0))
		# Reach forward while exploring / nibbling.
		if current_mode == Mode.NIBBLE or current_mode == Mode.WANDER:
			hang -= 0.22
			root *= 0.5
		if _antenna_chains.is_empty() and not _antenna_seg_pivots.is_empty():
			# Lazy-bind: three segments per side → two chains of 3.
			for side in 2:
				var segs: Array = []
				for i in 3:
					var idx: int = side * 3 + i
					if idx < _antenna_seg_pivots.size():
						segs.append(_antenna_seg_pivots[idx])
				if segs.size() == 3:
					_antenna_chains.append({
						"pivots": segs,
						"chain": MotionChain.new(3, "antenna", 0.7),
					})
		for entry in _antenna_chains:
			var chain: MotionChain = entry["chain"]
			var pivots: Array = entry["pivots"]
			var rel: PackedFloat32Array = chain.step(dt, root, hang)
			for i in mini(pivots.size(), rel.size()):
				var seg: Node3D = pivots[i] as Node3D
				if seg == null:
					continue
				seg.rotation.y = rel[i]
				seg.rotation.x = hang * (0.35 + float(i) * 0.15)
				seg.rotation.z = 0.0
	# Feeding pose settles back to neutral on leaving the feeding bout.
	# The distance-driven gait owns vertical bob; don't overwrite its rest pose.
	if _bank_pivot != null:
		var feeding: bool = current_mode == Mode.NIBBLE and _forage_pause_s > 0.0
		var grab: float = 0.5 + 0.5 * sin(_swim_phase * 4.4) if feeding else 0.0
		var pose_blend: float = 1.0 - exp(-dt * 7.0)
		_bank_pivot.rotation.x = lerpf(_bank_pivot.rotation.x, -0.20 * grab, pose_blend)
		_bank_pivot.position.z = lerpf(_bank_pivot.position.z, -0.035 * grab, pose_blend)

	# Egg-cluster visibility: visible only during the gravid window.
	if _egg_cluster != null and _egg_cluster.visible != is_gravid:
		_egg_cluster.visible = is_gravid
	# #303 Berried females: pleopod-phase bob + shader-phase shimmer on egg cells.
	if _egg_cluster != null and is_gravid:
		var ev: float = adult_voxel_scale * _maturity_scale() * growth_factor
		var fan: float = sin(_pleopod_phase)
		_egg_cluster.position = _egg_cluster_rest + Vector3(0.0, fan * ev * 0.038, fan * ev * 0.02)
		var shimmer: float = 0.5 + 0.5 * sin(_pleopod_phase * 1.7 + float(get_instance_id() % 5) * 0.4)
		for eh in _egg_handles:
			if eh == null:
				continue
			var ecd: Color = eh.custom_data
			eh.set_custom_data(Color(ecd.r, shimmer * 0.22, ecd.b, ecd.a))

	# Molt visual: brief size pop on freshly-molted shrimp. _molt_flash is
	# set to 1.0 in tick() when a molt happens and decays here. We apply
	# it via the bank pivot's scale so it stacks cleanly with banking.
	if _molt_flash > 0.0:
		_molt_flash = maxf(0.0, _molt_flash - dt * 1.2)
		if _bank_pivot != null:
			var pop: float = 1.0 + _molt_flash * 0.10
			_bank_pivot.scale = Vector3(pop, pop, pop)
	elif _bank_pivot != null and _bank_pivot.scale != Vector3.ONE:
		_bank_pivot.scale = Vector3.ONE
	if _moult_pale > 0.0:
		_moult_pale = maxf(0.0, _moult_pale - dt)
		if not _moult_paled:
			_paint_moult_pale(true)
			_moult_paled = true
	elif _moult_paled:
		_paint_moult_pale(false)
		_moult_paled = false

	# Maturity scale lerps AND growth_factor so well-fed shrimp visibly bulk.
	var scale_target: float = _maturity_scale() * growth_factor
	var scale_mods: Dictionary = _sample_music_mods()
	if not scale_mods.is_empty():
		scale_target *= float(scale_mods.get("scale", 1.0))
		var kick: float = float(scale_mods.get("kick_thump", 0.0))
		if kick > 0.02:
			_pleopod_phase += kick * 0.45
			if _tail_pivot != null:
				_tail_pivot.rotation.x += sin(_swim_phase) * kick * 0.12
	scale = scale.lerp(Vector3.ONE * scale_target, 1.0 - exp(-dt * 0.5))


# Day/night activity multiplier. Shrimp are crepuscular — they peak at the
# dawn / dusk transitions and ebb at deep midday and midnight. We model
# this as 1 - |daylight - 0.5|*0.9 so the curve has shallow dips at the
# extremes and a soft plateau through the transition zones. Output range
# roughly [0.55, 1.0]. SimDriver.daylight() returns the 0..1 bell.
func _day_activity_mult() -> float:
	if sim == null:
		return 1.0
	var daylight: float = float(sim.daylight())
	return clampf(1.0 - absf(daylight - 0.5) * 0.9, 0.55, 1.0)


# Detritus-coupled breeding (#36): a scavenger colony booms when there's
# detritus + biofilm to eat and stalls when the tank is clean, so the shrimp
# population self-regulates around the available food instead of a flat timer.
func _detritus_breed_ok() -> bool:
	if sim == null:
		return true
	var waste_n: int = sim.waste.size()
	var bio_amt: float = 0.0
	var w: Node = sim.get_parent()
	if w != null and w.get("biofilm_progress") != null:
		bio_amt = float(w.biofilm_progress)
	var food: float = clampf(float(waste_n) / 30.0 + bio_amt, 0.0, 1.0)
	return randf() < clampf(0.30 + food * 0.70, 0.0, 1.0)


func _mate_habitat_score(s: Shrimp) -> float:
	if sim == null:
		return 0.5
	var world: Node = sim.get_parent()
	if world == null or not world.has_method("habitat_profile_at"):
		return 0.5
	var hv: Variant = world.habitat_profile_at(s.position)
	if not (hv is Dictionary):
		return 0.5
	var h: Dictionary = hv
	var cover: float = float(h.get("cover", 0.0))
	var edge: float = float(h.get("edge", 0.5))
	var substrate_local: float = float(h.get("substrate_local", 0.5))
	var score: float = 0.35 + cover * 0.35 + substrate_local * 0.25
	if edge < 0.3:
		score += 0.08
	return clampf(score, 0.0, 1.0)


# Triggers the death-animation state. Called by SimDriver when a die event
# fires (old age / starvation). Idempotent so multiple die events in the
# same tick don't reset the timer.
func start_dying() -> void:
	if _dying:
		return
	_dying = true
	_dying_timer = DEATH_DURATION
	_dying_wall_start_unix = int(Time.get_unix_time_from_system())
	_target_velocity = Vector3.ZERO
	speed = 0.0


# Death pose: rolls onto its side + curls the tail, drifts to the
# substrate, shrinks toward zero, then frees and drops a mulm waste
# particle. We shrink the bank pivot's scale rather than fading alpha —
# see fish.gd's matching _animate_death for the reason (Node3D has no
# `modulate`, and per-voxel transparency would be heavy for a 2.5-second
# anim). 2.5s here vs the fish's 3.5s because tiny shrimp on their side
# start to look stuck if they linger.
func _animate_death(dt: float) -> void:
	# Wall-clock safety net — see fish.gd. Force-completes if real time
	# elapsed since dying-start exceeds the cap, regardless of dt.
	if _dying_wall_start_unix > 0:
		var elapsed: int = int(Time.get_unix_time_from_system()) - _dying_wall_start_unix
		if elapsed >= DEATH_WALL_CLOCK_MAX:
			_dying_timer = 0.0
	# dt floor: ensure progress even when dt is starved.
	var dt_use: float = maxf(dt, 0.001)
	_dying_timer = maxf(0.0, _dying_timer - dt_use)
	var progress: float = clampf(1.0 - (_dying_timer / DEATH_DURATION), 0.0, 1.0)
	# Curl + tilt the body. Shrimp die-pose is curled tail-under, on their
	# side. We use the bank pivot's z-rotation for the side flop and the
	# tail pivot for a slight curl.
	if _bank_pivot != null:
		var tilt_target: float = PI * 0.5
		var tilt_speed: float = clampf(dt * 2.0, 0.0, 1.0)
		_bank_pivot.rotation.z = lerpf(_bank_pivot.rotation.z, tilt_target, tilt_speed)
		# Withering shrink — see fish.gd notes.
		var shrink: float = lerpf(1.0, 0.15, progress)
		_bank_pivot.scale = Vector3(shrink, shrink, shrink)
	if _tail_pivot != null:
		var curl_target: float = -0.7
		var curl_speed: float = clampf(dt * 1.6, 0.0, 1.0)
		_tail_pivot.rotation.x = lerpf(_tail_pivot.rotation.x, curl_target, curl_speed)
	# Drift to the substrate. Shrimp are negatively buoyant when dead.
	position.y -= 0.12 * dt
	if sim != null and position.y < substrate_top_y + 0.04:
		position.y = substrate_top_y + 0.04
	# End of sequence — drop the mulm and free.
	if _dying_timer <= 0.0:
		if sim != null and sim.has_method("_spawn_waste"):
			sim._spawn_waste(position, 0.25, WasteParticle.KIND_SHRIMP)
		queue_free()


# The berried egg mass is built once with the body and only ever shown or
# hidden. It hangs off the abdomen (TailPivot) so the eggs ride every tail
# flick. It used to be freed the first frame a shrimp was not gravid and
# rebuilt later on BankPivot, so berried females carried eggs that hung still
# under a moving tail (#22).
func _spawn_egg_cluster() -> void:
	if _tail_pivot == null or _egg_cluster != null:
		return
	var v: float = adult_voxel_scale
	_egg_cluster_rest = _egg_cluster_offset(v, body_length_factor)
	_egg_cluster = Node3D.new()
	_egg_cluster.name = "EggCluster"
	_egg_cluster.position = _egg_cluster_rest
	_egg_cluster.visible = is_gravid
	_tail_pivot.add_child(_egg_cluster)
	_egg_handles.clear()
	var egg_green: bool = (get_instance_id() % 2) == 0
	var mat_egg := VoxelMat.make_translucent(
		Color(0.55, 0.82, 0.28, 0.62) if egg_green else Color(0.94, 0.65, 0.24, 0.62))
	var egg_offsets: Array = [
		Vector3(-0.20, -0.04, -0.12), Vector3(-0.06, -0.06, -0.04), Vector3(0.12, -0.04, -0.10),
		Vector3(0.22, -0.05, 0.02), Vector3(-0.14, -0.05, 0.10), Vector3(0.0, -0.07, 0.12),
		Vector3(0.16, -0.06, 0.16), Vector3(-0.08, -0.04, 0.20), Vector3(0.06, -0.05, 0.24),
	]
	for off: Vector3 in egg_offsets:
		var before: int = _voxel_builder.handles.size() if _voxel_builder != null else 0
		_voxel(_egg_cluster, Vector3(off.x * v, off.y * v, off.z * v),
			Vector3(v * 0.15, v * 0.15, v * 0.15), mat_egg)
		if _voxel_builder != null and _voxel_builder.handles.size() > before:
			var eh: VoxelBatch.Handle = _voxel_builder.handles[_voxel_builder.handles.size() - 1]
			_egg_handles.append(eh)
			if eh != null:
				var cd: Color = eh.custom_data
				eh.set_custom_data(Color(cd.r, float((get_instance_id() + _egg_handles.size()) % 7) * 0.11, cd.b, cd.a))


# Where the egg mass hangs in TailPivot space: just under each body plan's
# abdomen, so the eggs peek out below it rather than sitting inside it.
func _egg_cluster_offset(v: float, lenf: float) -> Vector3:
	match body_shape:
		"crab": return Vector3(0.0, -v * 0.12, -v * 0.05)        # under the tucked flap
		"lobster": return Vector3(0.0, -v * 0.32, v * 0.75 * lenf)  # along the swimmerets
		"mantis": return Vector3(0.0, -v * 0.5, -v * 0.45 * lenf)   # under the last segment
		_: return Vector3(0.0, -v * 0.36, v * 0.15 * lenf)          # under the first segment


func _build_antenna_chain(parent: Node3D, side: float, v: float, total_len: float,
		mat: Material) -> void:
	var segs: int = 3
	var pivot: Node3D = parent
	var seg_len: float = v * total_len / float(segs)
	for i in segs:
		var seg_pivot := Node3D.new()
		seg_pivot.name = "AntSeg%d" % i
		if i == 0:
			seg_pivot.position = Vector3(side * v * 0.2, v * 0.1, 0.0)
		else:
			seg_pivot.position = Vector3(0.0, 0.0, -seg_len * 0.82)
		pivot.add_child(seg_pivot)
		var link_mat: Material = mat
		var link_w: float = v * 0.035
		if i == segs - 1:
			link_mat = VoxelMat.make(Color8(245, 242, 230))
			link_w = v * 0.045
		_voxel(seg_pivot, Vector3(0.0, 0.0, -seg_len * 0.42),
			Vector3(link_w, link_w, seg_len), link_mat)
		_antenna_seg_pivots.append(seg_pivot)
		pivot = seg_pivot


func spawn_molt_prop() -> void:
	var host: Node3D = get_parent() as Node3D
	if host == null:
		return
	var root := Node3D.new()
	root.name = "Exuvia"
	root.position = Vector3(position.x, substrate_top_y + 0.025, position.z)
	root.rotation.y = rotation.y
	host.add_child(root)
	var v: float = adult_voxel_scale * _maturity_scale() * growth_factor
	var ghost := Color(0.93, 0.94, 0.9, 0.42)
	var mat: ShaderMaterial = VoxelMat.make_translucent(ghost)
	var parts: Array = [
		[Vector3(0, v * 0.3, -v * 0.5), Vector3(v * 0.85, v * 0.85, v * 0.75)],
		[Vector3(0, v * 0.3, 0), Vector3(v * 1.0, v * 0.95, v * 0.8)],
		[Vector3(0, v * 0.35, v * 0.55), Vector3(v * 0.7, v * 0.55, v * 0.5)],
		[Vector3(0, v * 0.55, v * 0.95), Vector3(v * 0.55, v * 0.18, v * 0.22)],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = VoxelMat.get_box(p[1])
		mi.position = p[0]
		mi.material_override = mat.duplicate()
		root.add_child(mi)
	var fade_s: float = _tank_day_length_s() * MOLT_PROP_DECAY_DAYS
	var tw := create_tween()
	tw.set_parallel(true)
	for c in root.get_children():
		if c is MeshInstance3D:
			var sm: ShaderMaterial = (c as MeshInstance3D).material_override as ShaderMaterial
			if sm != null:
				var end_col: Color = Color(ghost.r, ghost.g, ghost.b, 0.0)
				tw.tween_property(sm, "shader_parameter/albedo", end_col, fade_s)
	get_tree().create_timer(fade_s + 0.5).timeout.connect(root.queue_free)


func _spawn_exuvia() -> void:
	spawn_molt_prop()


func _update_maturity() -> void:
	var t: float = age / max_age_s
	if t < 0.1:
		maturity = MATURITY_FRY
	elif t < 0.3:
		maturity = MATURITY_JUVENILE
	elif t < 0.85:
		maturity = MATURITY_ADULT
	else:
		maturity = MATURITY_SENESCENT


func _wall_avoid(_b: AABB) -> Vector3:
	var push := Vector3.ZERO
	var w: Node = null
	if sim != null:
		w = sim.get_parent()
	if w != null and w.has_method("tank_lateral_boundary_info"):
		var body_m: float = 0.38
		var info: Dictionary = w.tank_lateral_boundary_info(global_position, body_m * 0.75 + 0.18)
		var clearance: float = float(info.get("clearance", 99.0))
		var inward: Vector3 = info.get("inward", Vector3.ZERO)
		if inward.length_squared() > 1e-6:
			var repel_dist: float = body_m * 2.2 + 0.35
			if clearance < repel_dist:
				var t: float = 1.0 - clampf(clearance / repel_dist, 0.0, 1.0)
				push += inward * t * t * 0.95
		if w.has_method("tank_vertical_boundary_info"):
			var vert: Dictionary = w.tank_vertical_boundary_info(global_position, 0.22)
			if bool(vert.get("active", false)):
				var v_clear: float = float(vert.get("clearance", 99.0))
				var v_in: Vector3 = vert.get("inward", Vector3.ZERO)
				if v_in.length_squared() > 1e-6 and v_clear < 0.38:
					var vt: float = 1.0 - clampf(v_clear / 0.38, 0.0, 1.0)
					push += v_in * vt * vt * 0.7
		if push.length_squared() > 1e-6:
			return push
	return Vector3.ZERO


func _instance_yaw() -> float:
	return float(get_instance_id() % 1024) / 1024.0 * TAU


func _neighbor_clearance_push(neighbors: Array) -> Vector3:
	const SHRIMP_SPACE: float = 0.21
	var r2: float = SHRIMP_SPACE * SHRIMP_SPACE
	var push := Vector3.ZERO
	for n in neighbors:
		if not (n is Shrimp):
			continue
		var s: Shrimp = n
		var d: Vector3 = position - s.position
		d.y *= 0.55
		var d2: float = d.length_squared()
		if d2 >= r2:
			continue
		if d2 < 1e-6:
			var ang: float = _instance_yaw()
			d = Vector3(cos(ang), 0.0, sin(ang))
			d2 = 1.0
		push += d.normalized() * (SHRIMP_SPACE - sqrt(d2)) * 1.5
	return push


func _plant_clearance_push(plants: Array) -> Vector3:
	const PLANT_SPACE: float = 0.15
	var r2: float = PLANT_SPACE * PLANT_SPACE
	var push := Vector3.ZERO
	var checked: int = 0
	for p in _nearby_plants(plants, PLANT_SPACE * 2.5):
		if not is_instance_valid(p):
			continue
		var d: Vector3 = position - p.global_position
		d.y *= 0.45
		var d2: float = d.length_squared()
		if d2 >= r2:
			continue
		if d2 < 1e-6:
			var ang: float = _instance_yaw() + 0.7
			d = Vector3(cos(ang), 0.0, sin(ang))
			d2 = 1.0
		push += d.normalized() * (PLANT_SPACE - sqrt(d2)) * 1.2
		checked += 1
		if checked >= 8:
			break
	return push


func _hardscape_clearance_push() -> Vector3:
	if sim == null:
		return Vector3.ZERO
	var root: Variant = sim.get("hardscape_root")
	if root == null or not (root is Node3D):
		return Vector3.ZERO
	const CLEAR_R: float = 0.16
	var r2: float = CLEAR_R * CLEAR_R
	var push := Vector3.ZERO
	var checked: int = 0
	for h in (root as Node3D).get_children():
		if not is_instance_valid(h):
			continue
		var d: Vector3 = position - h.global_position
		d.y *= 0.35
		var d2: float = d.length_squared()
		if d2 >= r2:
			continue
		if d2 < 1e-6:
			d = Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1))
			if d.length_squared() < 1e-6:
				d = Vector3(1.0, 0.0, 0.0)
			d2 = maxf(d.length_squared(), 1e-6)
		push += d.normalized() * (CLEAR_R - sqrt(d2)) * 1.25
		checked += 1
		if checked >= 10:
			break
	return push


# META #31 — seeded per-entity genetics stream (deterministic offspring under a
# fixed master seed; mirrors fish.gd's _genetics_rng). Order-independent of other
# entities because the stream is keyed on this shrimp's id.
func _genetics_rng() -> RandomNumberGenerator:
	return MindRng.stream(sim, MindRng.entity_id(self), SimRng.STREAM_GENETICS)


func produce_offspring_genome(other: Shrimp) -> Dictionary:
	# Strong color + size drift so cherry-red colonies slowly diverge into
	# amber, olive, blue, etc. over many generations.
	var _g: RandomNumberGenerator = _genetics_rng()
	var mix := 0.5
	var color_muta := 0.2
	var size_muta := 0.08
	var new_size: float = (adult_voxel_scale + other.adult_voxel_scale) * 0.5 \
		+ _g.randf_range(-size_muta, size_muta) * adult_voxel_scale
	new_size = clampf(new_size, adult_voxel_scale * 0.65, adult_voxel_scale * 1.5)
	var new_spines: float = clampf(
		(defense_spines + other.defense_spines) * 0.5 + _g.randf_range(-0.12, 0.12), 0.0, 1.0)
	var new_toxin: float = clampf(
		(toxin_level + other.toxin_level) * 0.5 + _g.randf_range(-0.10, 0.10), 0.0, 1.0)
	var new_claw_size: float = clampf(
		(claw_size + other.claw_size) * 0.5 + _g.randf_range(-0.14, 0.18), 0.0, 1.2)
	var new_length: float = clampf(
		(body_length_factor + other.body_length_factor) * 0.5 + _g.randf_range(-0.16, 0.16),
		0.75, 1.7)
	# Expanded architecture inheritance (continuous avg + jitter, clamped).
	var new_rostrum: float = clampf(
		(rostrum_length + other.rostrum_length) * 0.5 + _g.randf_range(-0.12, 0.12), 0.0, 1.5)
	var new_eye_stalk: float = clampf(
		(eye_stalk_length + other.eye_stalk_length) * 0.5 + _g.randf_range(-0.10, 0.10), 0.0, 1.0)
	var new_abdomen_curl: float = clampf(
		(abdomen_curl + other.abdomen_curl) * 0.5 + _g.randf_range(-0.10, 0.10), 0.0, 1.0)
	var new_antenna: float = clampf(
		(antenna_length_factor + other.antenna_length_factor) * 0.5 + _g.randf_range(-0.12, 0.12), 0.5, 2.5)
	var new_leg: float = clampf(
		(leg_length_factor + other.leg_length_factor) * 0.5 + _g.randf_range(-0.10, 0.12), 0.5, 2.0)
	var new_claw_asym: float = clampf(
		(claw_asymmetry + other.claw_asymmetry) * 0.5 + _g.randf_range(-0.10, 0.12), 0.0, 1.0)
	var new_filter_fans: bool = (filter_fans if _g.randf() < 0.95
		else (other.filter_fans if _g.randf() < 0.5 else not filter_fans))
	# body_shape is clade-locked to the parents' body plan so a crab colony
	# stays crab and a caridean shrimp colony never mutates into a mantis.
	var new_body_shape: String = body_shape if _g.randf() < 0.9 else other.body_shape
	var new_pattern: int = pattern_type if _g.randf() < 0.85 else other.pattern_type
	if _g.randf() < 0.06:
		new_pattern = _g.randi() % 4
	var new_pat_scale: float = clampf(
		(pattern_scale + other.pattern_scale) * 0.5 + _g.randf_range(-0.12, 0.12), 0.0, 1.0)
	var new_pat_intensity: float = clampf(
		(pattern_intensity + other.pattern_intensity) * 0.5 + _g.randf_range(-0.12, 0.12), 0.0, 1.0)
	var new_pat_density: float = clampf(
		(pattern_density + other.pattern_density) * 0.5 + _g.randf_range(-0.12, 0.12), 0.0, 1.0)
	var g: Dictionary = {
		"organism_type": "shrimp",
		"species": species,
		"base_color": base_color.lerp(other.base_color, mix).lerp(
			Color(_g.randf(), _g.randf(), _g.randf()), color_muta),
		"accent_color": accent_color.lerp(other.accent_color, mix).lerp(
			Color(_g.randf(), _g.randf(), _g.randf()), color_muta * 0.5),
		"adult_voxel_scale": new_size,
		"max_age_s": (max_age_s + other.max_age_s) * 0.5
			+ _g.randf_range(-30.0, 30.0) * Fish.LIFESPAN_SCALE,
		"lifespan_v": Fish.LIFESPAN_VERSION,
		"max_speed": (max_speed + other.max_speed) * 0.5 + _g.randf_range(-0.08, 0.08),
		"sex": _g.randi() % 2,
		"substrate_top_y": substrate_top_y,
		"is_cleaner": is_cleaner or other.is_cleaner,
		"defense_spines": new_spines,
		"toxin_level": new_toxin,
		"claw_size": new_claw_size,
		"body_length_factor": new_length,
		"body_shape": new_body_shape,
		"rostrum_length": new_rostrum,
		"eye_stalk_length": new_eye_stalk,
		"abdomen_curl": new_abdomen_curl,
		"antenna_length_factor": new_antenna,
		"leg_length_factor": new_leg,
		"claw_asymmetry": new_claw_asym,
		"filter_fans": new_filter_fans,
		"pattern_type": new_pattern,
		"pattern_scale": new_pat_scale,
		"pattern_intensity": new_pat_intensity,
		"pattern_density": new_pat_density,
		"generation": maxi(generation, other.generation) + 1,
		"parent_lineage": "%s & %s" % [shrimp_name, other.shrimp_name],
		"parent_keys": SpeciesLibScript.parent_keys_for_breeding([
			get_saved_genome(), other.get_saved_genome(),
		]),
	}
	if sim != null:
		EvolutionPressure.apply_shrimp_offspring(
			g, EvolutionPressure.sample_from_sim(sim, position))
	_apply_shrimp_saltation(g, _g)
	return g


# Rare shrimp "sport" morphs — the prized colony surprises (deep blue, golden,
# snowball, carbon black, jumbo, neon). ~0.4% of fry. Tagged for discovery.
static func _apply_shrimp_saltation(g: Dictionary, rng: RandomNumberGenerator) -> void:
	if rng.randf() > 0.004:
		return
	var kinds: Array[String] = ["blue", "golden", "snowball", "carbon", "jumbo", "neon"]
	var kind: String = kinds[rng.randi() % kinds.size()]
	match kind:
		"blue":
			g["base_color"] = Color(0.12, 0.22, 0.62)
			g["accent_color"] = Color(0.3, 0.5, 0.95)
		"golden":
			g["base_color"] = Color(0.95, 0.72, 0.12)
			g["accent_color"] = Color(1.0, 0.88, 0.4)
		"snowball":
			g["base_color"] = Color(0.93, 0.95, 0.97)
			g["accent_color"] = Color(0.8, 0.9, 1.0)
			g["pattern_intensity"] = 0.2
		"carbon":
			for k in ["base_color", "accent_color"]:
				if g.get(k) is Color:
					g[k] = (g[k] as Color).darkened(0.72)
		"jumbo":
			g["adult_voxel_scale"] = clampf(float(g.get("adult_voxel_scale", 0.1)) * 1.4, 0.06, 0.4)
		"neon":
			g["pattern_density"] = clampf(float(g.get("pattern_density", 0.5)) + 0.4, 0.0, 1.0)
			g["pattern_intensity"] = clampf(float(g.get("pattern_intensity", 0.5)) + 0.35, 0.0, 1.0)
			if g.get("accent_color") is Color:
				g["accent_color"] = (g["accent_color"] as Color).lerp(Color(0.2, 1.0, 0.7), 0.4)
	g["saltation"] = kind


# ---- Save / load ----

static func _genome_to_json(g: Dictionary) -> Dictionary:
	var out: Dictionary = g.duplicate(true)
	for key in ["base_color", "accent_color"]:
		if out.has(key) and out[key] is Color:
			out[key] = SaveHelpers.color_to_array(out[key])
	return out


static func _genome_from_json(g: Dictionary) -> Dictionary:
	var out: Dictionary = g.duplicate(true)
	for key in ["base_color", "accent_color"]:
		if out.has(key) and out[key] is Array:
			out[key] = SaveHelpers.array_to_color(out[key])
	return out


func to_save_dict() -> Dictionary:
	return {
		"id": id,
		"pos": SaveHelpers.vec3_to_array(global_position),
		"genome": _genome_to_json(_saved_genome),
		# Dynamic state
		"age": age,
		"hunger": hunger,
		"energy": energy,
		"maturity": int(maturity),
		"velocity": SaveHelpers.vec3_to_array(velocity),
		"heading": SaveHelpers.vec3_to_array(heading),
		"speed": speed,
		"current_mode": int(current_mode),
		"breed_cooldown": breed_cooldown,
		"breed_count": breed_count,
		"clutch_size": clutch_size,
		"is_gravid": is_gravid,
		"gravid_timer": gravid_timer,
		"gravid_partner_genome": _genome_to_json(gravid_partner_genome),
		"partner_id": _id_of(partner),
		"court_timer": court_timer,
		"growth_factor": growth_factor,
		"generation": generation,
		# Persistent identity (AIDirector pass)
		"display_name": shrimp_name,
		"name_source": name_source,
		"personality": personality.duplicate(),
		"bio": bio.duplicate(),
		# Death animation state — prevents the looping-death bug where a
		# dying shrimp saved mid-animation gets resurrected by load and
		# immediately re-dies (same fix as fish.gd). Wall-clock persisted
		# so the safety timeout doesn't reset on each reload.
		"_dying": _dying,
		"_dying_timer": _dying_timer,
		"_dying_wall_start_unix": _dying_wall_start_unix,
		"clean_clients": clean_clients.duplicate(),
	}


func apply_save_dict(d: Dictionary) -> void:
	id = String(d.get("id", id))
	var g: Dictionary = _genome_from_json(d.get("genome", {}))
	init_genome(g)
	age = float(d.get("age", 0.0))
	hunger = float(d.get("hunger", 0.3))
	energy = float(d.get("energy", 1.0))
	maturity = int(d.get("maturity", MATURITY_FRY))
	velocity = SaveHelpers.array_to_vec3(d.get("velocity", []), Vector3.ZERO)
	heading = SaveHelpers.array_to_vec3(d.get("heading", []), Vector3.FORWARD)
	speed = float(d.get("speed", 0.0))
	current_mode = int(d.get("current_mode", Mode.WANDER)) as Mode
	breed_cooldown = float(d.get("breed_cooldown", 0.0))
	breed_count = int(d.get("breed_count", 0))
	clutch_size = int(d.get("clutch_size", clutch_size))
	is_gravid = not not d.get("is_gravid", false)
	gravid_timer = float(d.get("gravid_timer", 0.0))
	gravid_partner_genome = _genome_from_json(d.get("gravid_partner_genome", {}))
	court_timer = float(d.get("court_timer", 0.0))
	growth_factor = float(d.get("growth_factor", 1.0))
	generation = int(d.get("generation", 0))
	# Persistent identity (AIDirector). When the save predates the AI pass
	# the fields are absent and we keep whatever init_genome rolled.
	if d.has("display_name") and String(d["display_name"]) != "":
		shrimp_name = String(d["display_name"])
	if d.has("name_source"):
		name_source = String(d["name_source"])
	var saved_p: Variant = d.get("personality", null)
	if saved_p is Dictionary and not (saved_p as Dictionary).is_empty():
		personality = (saved_p as Dictionary).duplicate()
	var saved_b: Variant = d.get("bio", null)
	if saved_b is Dictionary and not (saved_b as Dictionary).is_empty():
		bio = (saved_b as Dictionary).duplicate()
	# Restore death-animation state so a dying shrimp doesn't get
	# resurrected on reload only to immediately re-die (the looping
	# death animation bug).
	_dying = bool(d.get("_dying", false))
	_dying_timer = float(d.get("_dying_timer", 0.0))
	_dying_wall_start_unix = int(d.get("_dying_wall_start_unix", 0))
	var saved_clients: Variant = d.get("clean_clients", null)
	if saved_clients is Dictionary:
		clean_clients = (saved_clients as Dictionary).duplicate()
	if _dying and _dying_wall_start_unix == 0:
		_dying_wall_start_unix = int(Time.get_unix_time_from_system())
	if _dying and _dying_timer <= 0.0:
		_dying_timer = 0.1
	# Maturity-dependent scale needs to be re-applied since init_genome ran
	# before we'd set the maturity.
	scale = Vector3.ONE * _maturity_scale()
	climb_target = null  # cheap to re-pick


static func _id_of(n: Node) -> String:
	if n == null or not is_instance_valid(n):
		return ""
	return String(n.get("id"))


func resolve_refs(saved: Dictionary, id_map: Dictionary) -> void:
	var pid: String = String(saved.get("partner_id", ""))
	if pid != "" and id_map.has(pid):
		var p: Node = id_map[pid]
		if is_instance_valid(p) and p is Shrimp:
			partner = p


# Per-frame cache: every breeding-ready shrimp asks.
static var _colony_size_frame: int = -1
static var _colony_size: int = 0


func _breeding_colony_size() -> int:
	var frame: int = Engine.get_process_frames()
	if frame == _colony_size_frame:
		return _colony_size
	_colony_size_frame = frame
	_colony_size = 0
	for s in sim.shrimp:
		if is_instance_valid(s) and s.maturity != MATURITY_SENESCENT:
			_colony_size += 1
	return _colony_size
