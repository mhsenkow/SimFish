# A fish agent.
#
# Holds genome + state, builds its own voxel body, runs a small behavior tree
# every sim tick. Behaviors (in priority order):
#   1. Flee tank wall if too close
#   2. Breed if adult, healthy, near a conspecific of opposite sex with low hunger
#   3. Eat if hungry (herbivores seek plants; carnivores skipped here)
#   4. School: cohesion + alignment + separation with conspecifics
#   5. Wander
#
# Lifecycle: fry -> juvenile -> adult -> senescent -> dies (queue_free).
# Dying decomposes into a waste particle (so the loop closes nutrient-wise).

extends Node3D
class_name Fish

# Preloaded so parse works even before the editor has populated the
# global class_name registry — see ai_director.gd for the same trick.
const ColorArt = preload("res://scripts/aesthetics_runtime.gd")
const FishPigment = preload("res://scripts/fish_pigment.gd")
const CreatureNaming = preload("res://scripts/creature_naming.gd")
const FishMind = preload("res://scripts/fish_mind.gd")
const FishMindScience = preload("res://scripts/fish_mind_science.gd")
const FishSocial = preload("res://scripts/fish_social.gd")
const FishLearnedMind = preload("res://scripts/fish_learned_mind.gd")
const FishJournal = preload("res://scripts/fish_journal.gd")
const GuardianFish = preload("res://scripts/guardian_fish.gd")
const MakeItThere = preload("res://scripts/make_it_there.gd")
const _MindTickScript = preload("res://scripts/mind_tick.gd")
const MindCycle = preload("res://scripts/mind_cycle.gd")
const GlobalWorkspace = preload("res://scripts/global_workspace.gd")
const _MindBrainPoolScript = preload("res://scripts/mind_brain_pool.gd")
const SimRngScript = preload("res://scripts/sim_rng.gd")
const MindDebug = preload("res://scripts/mind_debug.gd")
const MindDaring = preload("res://scripts/mind_daring.gd")
const MindConversation = preload("res://scripts/mind_conversation.gd")
const MindLexicon = preload("res://scripts/mind_lexicon.gd")
const _MindCacheRegistryScript = preload("res://scripts/mind_cache_registry.gd")
const NightWatch = preload("res://scripts/night_watch.gd")
const _MotionFieldScript = preload("res://scripts/motion_field.gd")
const _MotionWaveScript = preload("res://scripts/motion_wave.gd")
const _FishLifeBouts = preload("res://scripts/fish_life_bouts.gd")
const _MotionSchoolScript = preload("res://scripts/motion_school.gd")
const MindWorldModel = preload("res://scripts/mind_world_model.gd")
const KeeperInput = preload("res://scripts/keeper_input.gd")
const FeltSelfLayer = preload("res://scripts/felt_self_layer.gd")
const FishQualia = preload("res://scripts/fish_qualia.gd")
const FishBinding = preload("res://scripts/fish_binding.gd")
const FishVolition = preload("res://scripts/fish_volition.gd")
const FaunaVoxelBuilder = preload("res://scripts/fauna_voxel_builder.gd")
const _FaunaSpeciesBatchScript = preload("res://scripts/fauna_species_batch.gd")
const SpeciesLibScript = preload("res://scripts/species_library.gd")
const FishExperience = preload("res://scripts/fish_experience.gd")
const FishSpawnSettle = preload("res://scripts/fish_spawn_settle.gd")
const FishSparkBehavior = preload("res://scripts/fish_spark_behavior.gd")

const MATURITY_FRY := 0
const MATURITY_JUVENILE := 1
const MATURITY_ADULT := 2
const MATURITY_SENESCENT := 3

# ---- Food reward tuning ----
# Hunger drop and energy gain per bite. FOOD_* applies to high-quality food
# pellets (kind == 3); WASTE_* applies to scavenged regular waste particles.
const FOOD_HUNGER_DELTA: float = 0.50
const FOOD_ENERGY_DELTA: float = 0.25
const WASTE_HUNGER_DELTA: float = 0.25
const WASTE_ENERGY_DELTA: float = 0.06
# Eating high-quality food rewinds age by this fraction of max_age_s ("back to life").
const FOOD_AGE_REVIVAL_FRAC: float = 0.08
# OmniLight3D energy applied to the food-glow halo on a food bite.
const FOOD_GLOW_ENERGY: float = 2.0

# Dissolved-O₂ threshold below which fish swim to the surface to gulp
# atmospheric oxygen. Real-world threshold for most freshwater species is
# ~3 mg/L (about 35% saturation); we use 0.45 (45% of saturated 1.0) so
# the visible response kicks in before fish actually start dying — the
# behavior is meant to read as "something's wrong, look at your aerator".
const SURFACE_GULP_O2: float = 0.32
# Stress threshold above which fish actively seek plant cover to hide.
# Real fish under chronic stress (pheromones, predators, water-quality
# spikes) retreat to shaded foliage; the response sells the "tank in
# distress" reading without needing a separate calm/scared animation.
const STRESS_HIDE_THRESHOLD: float = 0.65
# Every successful meal (waste, algae, plant nibble, predation) rewinds
# the fish's age by this fraction of max_age_s. Stacks with the larger
# FOOD_AGE_REVIVAL_FRAC bonus on auto-feeder pellets. Result: well-fed
# fish live well past max_age_s; starving fish hit senescence on schedule.
const MEAL_AGE_REDUCTION_FRAC: float = 0.012

const _BIOFILM_GRAZER_SPECIES: Dictionary = {
	"otocinclus": true, "bristlenose_pleco": true, "hillstream_loach": true,
	"panda_garra": true, "mudsifter": true, "corydoras": true,
	"panda_cory": true, "julii_cory": true, "pygmy_cory": true,
}
const _HAMMOCK_SPECIES: Dictionary = {
	"betta": true, "halfmoon_betta": true, "crowntail_betta": true,
	"pearl_gourami": true, "dwarf_gourami": true, "honey_gourami": true,
	"sparkling_gourami": true,
}
const _BUBBLE_SURF_SPECIES: Dictionary = {
	"clown_loach": true, "yoyo_loach": true, "kuhli": true, "danio": true,
	"tiger_barb": true, "corydoras": true, "panda_cory": true, "guppy": true,
	"platy": true, "rainbow_shark": true, "red_tail_shark": true,
}

# Behavior modes - what the fish is doing right now. Visible in the HUD if we
# add per-fish debug labels.
enum Mode { CRUISE, FORAGE, COURT, SPAWN, FLEE, REST }

# ---- Genome (set at spawn, immutable for this individual) ----
var species: String = "glassdart"
var subspecies_id: String = ""
var base_color: Color = Color8(195, 59, 59)
var accent_color: Color = Color8(230, 201, 42)
# Tail tint - a SEPARATE bright color zone applied to the tail fin voxels
# instead of falling back to a darkened base_color. This is what gives male
# guppies their dramatic "dark body, brilliant red tail" silhouette. If
# the genome doesn't supply one, we derive it from accent_color at build
# time (no behavior change for older fish).
var tail_color: Color = Color8(0, 0, 0)
var _tail_color_set: bool = false
# Optional species colour zones. head_color paints the head block (the
# rummy-nose red snout); caudal_stripes lays black/white bars along the
# caudal lobes (rummy nose); female_color / female_tail_color replace the
# generic grey female target on dimorphic species (a female guppy is
# olive-silver with a near-clear tail, not grey); gravid_spot marks adult
# livebearer females with the dark patch above the anal fin.
var head_color: Color = Color8(0, 0, 0)
var _head_color_set: bool = false
var caudal_stripes: bool = false
var female_color: Color = Color8(0, 0, 0)
var _female_color_set: bool = false
var female_tail_color: Color = Color8(0, 0, 0)
var _female_tail_color_set: bool = false
var gravid_spot: bool = false
var birthmark: String = ""
var saltation: String = ""
var _lod_paint_role: String = "body"
var _distance_bucket: int = -1
var _school_flash_owned: bool = false
var _school_flash_wait: float = -1.0
var _school_turn_cd: float = 0.0
var _cleaner_hold: float = 0.0
var _group_school: float = 0.0
var _group_pair: bool = false
var _group_feed: bool = false
var _group_edge: float = 0.0
var _group_clean: bool = false
var _group_fear: bool = false
var _group_night: float = 1.0
var _group_young: bool = false
var _group_breed: bool = false
var _group_family: String = "other"
var _group_grow: float = 1.0
var _group_stamp: int = -1
var _host_tint: Color = Color(0, 0, 0, 0)
# Marking tint - a SECONDARY marking color zone, distinct from base/accent.
# Used by the two-tone lateral band (cardinal tetra blue-over-red), the
# rear-flank wedge (harlequin rasbora), the caudal eye-spot ring, and the
# gourami two-tone flank. If the genome doesn't supply one we fall back to
# accent_color at build time (no behavior change for fish without it).
var marking_color: Color = Color8(0, 0, 0)
var _marking_color_set: bool = false
var adult_voxel_scale: float = 0.18
var max_age_s: float = 240.0            # pre-scale default; see LIFESPAN_SCALE
var _known_s: float = 0.0
# Species tables, saves and the creators author lifespans of 150-540 s - under
# one 360 s light cycle. A whole generation was born in a burst and died of
# old age within minutes, so a Walstad tank boom-busted from 45 fish to 3 by
# minute 30 (dev/temporal_soak.tscn). Lifespans now span ~2-6 sim days. The
# scale is applied once per lineage: genomes without `lifespan_v` (presets,
# old saves, creator) are scaled on init, offspring inherit already-scaled
# parents and carry the marker, so it never compounds down a lineage.
const LIFESPAN_SCALE: float = 4.0
# Smallest kill advantage the predation pass allows (clampf(..., 1.45, 2.05)).
const PREDATOR_FEAR_SIZE_RATIO: float = 1.45
const LIFESPAN_VERSION: int = 2
var max_speed: float = 1.8
var schooling_strength: float = 1.0
var separation_radius: float = 0.55
var herbivory: float = 0.0              # >0 means eats plants
var fecundity: float = 0.7
var clutch_size: int = 2
var preferred_y: float = 3.5            # mid-water by default
var sex: int = 0                        # 0 male, 1 female
# Sexual dimorphism strength 0..1 (heritable). 0 = monomorphic (both sexes look
# the same — the default, so existing fish are unchanged). Higher values make
# males showier (brighter, longer-finned) and females fuller + drabber. When the
# genome leaves it unset it is derived from reproductive strategy (livebearers,
# labyrinth fish and clutch-guarders are the dimorphic groups).
var dimorphism: float = 0.0

# ---- Lineage ----
var generation: int = 0   # max(parents) + 1 on birth; founders are 0
var fish_name: String = ""
var name_source: String = "offline"   # "ai" if AIDirector minted it, else "offline"
var parent_lineage: String = "Founders"

# ---- Personality ----
# Five trait scalars in [0,1]. Set on init_genome via CreatureNaming.roll_personality
# (or inherited from parents on breeding). Tunes existing behavior knobs at
# read time — keeps the per-tick cost flat. Saved/loaded as a flat dict.
#   boldness    -> nearer to glass / less startle, more dart_chance
#   curiosity   -> longer pause-and-look windows, more novelty interest
#   sociability -> tighter schooling, more cleaning-station seeking
#   gluttony    -> stronger food bias, longer feeding hover
#   calm        -> slower base wag freq, less spontaneous stress
var personality: Dictionary = {}

# ---- Lifetime journal ----
# Aggregate stats that survive saves. Surface on hover; the player builds
# attachment by watching numbers grow next to a named fish. Incremented in
# the existing event hooks (eat, breed, fight win, age tick).
#   meals_eaten        every successful nibble/pellet bite
#   offspring          every successful breed event
#   fights_won         every territorial chase where this fish was the chaser
#   age_peak_s         max age reached (in case of senescence rollback via food)
#   longest_friend_id  partner with the most shared time (set on breed pairing)
#   birth_unix         wall-clock seconds at hatch (Time.get_unix_time_from_system)
var bio: Dictionary = {}

# ---- Persistent memory ----
# feed_heatmap: tiny 4×4×4=64 scalar field of "I have eaten here before"
#   weights. Sampled on food search to bias toward proven spots. Decays
#   slowly (5% per minute) so abandoned spots fade. Persisted across saves
#   so a returning fish remembers its favorite corner.
var feed_heatmap: PackedFloat32Array = PackedFloat32Array()
const FEED_HEATMAP_SIZE: int = 4   # 4³ = 64 cells; cheap, plenty of resolution
# grudges: id (other fish stable id) -> remaining seconds. Set on chase
#   events; the predator-avoidance code reads this to give wider berth to
#   the specific bully rather than the bully's whole species.
var grudges: Dictionary = {}
# habituated: stimulus key (string) -> novelty 0..1. 1 = never seen, 0 = bored.
#   Used by the look-at-glass and novelty-pause code so repeated exposures
#   stop drawing attention.
var habituated: Dictionary = {}

# ---- Dominance ----
# Per-fish rank within its species — drifts toward 0.5 (neutral) but updates
# on territorial wins/losses. Higher rank gets first dibs on feed spots and
# breeding partners. Cheap: only updates when a fight resolves.
var rank_within_species: float = 0.5

# ---- Novelty: regions visited ----
# Tiny 4×4×4 bitmap (64 cells, 8 bytes) tracking tank regions this fish
# has been in. When entering an unvisited cell, briefly slow + face the
# new area before resuming. Personality.curiosity tunes how strongly
# unvisited reads as "novel" (and therefore how long the pause lasts).
# Cleared every ~30 minutes of game time so the fish eventually rediscovers
# its tank — fresh play after a long break feels novel again.
const NOVELTY_GRID: int = 4
var visited_regions: PackedByteArray = PackedByteArray()
var _novelty_pause_remaining: float = 0.0
var _novelty_reset_timer: float = 0.0

# ---- Gaze contagion ----
# When this fish is actively investigating something (the glass, a novel
# food cluster), it sets _interest_target to that world position and
# _interest_remaining > 0. Neighbors read these in their cruise tier and
# pick up a small additional steering pull toward the SAME point — so
# when one fish swims over to inspect the player, three more follow a
# beat later. Decays automatically; no per-frame book-keeping needed.
var _interest_target: Vector3 = Vector3.ZERO
var _interest_remaining: float = 0.0

# ---- Gaze target ----
# When the tick code spots a fast-moving neighbor, it sets a target head
# yaw angle (radians) here. The per-frame saccade reader prefers this
# value over a random twitch when it's recent, so a passing fish actually
# turns to look. Decays back to zero in the same lerp as random saccades.
var _gaze_yaw: float = 0.0
var _gaze_remaining: float = 0.0

# ---- Perf: cached autoload refs + decay throttle ----
# Caching the AIDirector node ref at _ready saves the get_node_or_null
# lookup on every tick path that samples intent drift. With 30+ fish at
# 10 Hz that was ~900 lookups/sec for what's almost always a const.
var _ai_director_cached: Node = null
# Decays (grudge, habituation, feed_heatmap, age_peak) don't need to fire
# every 10 Hz tick — every 5 sim-seconds is imperceptible to the player
# and 50× cheaper. _decay_throttle_t counts down; when it hits 0 we run
# the decays in bulk for the elapsed window and reset.
const DECAY_THROTTLE_PERIOD: float = 5.0
var _decay_throttle_t: float = 0.0
# Player-glance + novelty checks throttled similarly — every ~1s.
# The cached glance values are reused between samples so the steering
# pull still applies smoothly each tick.
const GLANCE_CHECK_PERIOD: float = 1.0
var _glance_check_t: float = 0.0
var _cached_glance_strength: float = 0.0
var _cached_glance_point: Vector3 = Vector3.ZERO
# Cached AI intent drift — refreshed on the throttle, applied every tick.
var _cached_ai_drift: Vector3 = Vector3.ZERO
var _ai_drift_check_t: float = 0.0
const AI_DRIFT_CHECK_PERIOD: float = 2.0

# ---- Inner life (the "sentience" layer) ----
# A unified, lightweight cognitive/emotional state that several behaviors and
# the animation layer read so a fish reads as a continuous individual mind
# instead of a per-tick rule evaluator. All scalars are cheap; the heavy
# lifting is reusing the steering hooks already present in the cruise tier.
#
# mood: valence (how good/bad) in [-1,1]. <0 = unhappy/anxious, >0 = content.
#   Drifts every tick from satisfaction toward a personality-anchored baseline.
# arousal: activation (calm↔excited) in [0,1]. Orthogonal to mood so you can
#   read "content & resting" (valence+, arousal-) vs "content & playing"
#   (valence+, arousal+) vs "sulking" (valence-, arousal-) vs panic (both high).
var mood: float = 0.2
var arousal: float = 0.3
var vigilance: float = 0.0
@warning_ignore("unused_private_class_variable")
var _contentment: float = 0.0
# Deliberation (#10–12): drift-diffusion evidence accumulation + mode commitment.
var _delib_active: bool = false
@warning_ignore("unused_private_class_variable")
var _delib_phase: float = 0.0
@warning_ignore("unused_private_class_variable")
var _delib_approach_pos: Vector3 = Vector3.ZERO
@warning_ignore("unused_private_class_variable")
var _delib_avoid_pos: Vector3 = Vector3.ZERO
@warning_ignore("unused_private_class_variable")
var _delib_ev_approach: float = 0.0
@warning_ignore("unused_private_class_variable")
var _delib_ev_avoid: float = 0.0
var _delib_approach_s: float = 0.0
var _delib_avoid_s: float = 0.0
# FishMind-owned deliberation state (read/written from fish_mind.gd only).
@warning_ignore("unused_private_class_variable")
var _delib_decided: bool = false
@warning_ignore("unused_private_class_variable")
var _delib_choice: int = 0
@warning_ignore("unused_private_class_variable")
var _commit_mode: int = -1
@warning_ignore("unused_private_class_variable")
var _commit_dwell: float = 0.0
var _aim_remaining: float = 0.0
var _double_take_remaining: float = 0.0
# Learning (#14, #18–19, #23).
var food_preferences: Dictionary = {}
var home_confidence: float = 0.0
var _patrol_heatmap_refresh_t: float = 0.0
var character_bio: String = ""
# Template backstory (FishBackstory) + environment-intent state (FishEnvironment).
const _FishBackstoryScript = preload("res://scripts/fish_backstory.gd")
const _FishEnvironmentScript = preload("res://scripts/fish_environment.gd")
var backstory: Dictionary = {}
var env_state: Dictionary = {}
var is_guardian: bool = false
# curiosity_drive: an appetite for novelty in [0,1]. Builds when nothing
#   interesting happens; discharged by investigating. Bored fish go exploring.
var curiosity_drive: float = 0.0
# spooked: lingering fear in [0,1] that decays slowly after a scare so the
#   fish stays jumpy and hugs cover for a while, instead of resetting instantly.
var spooked: float = 0.0
# familiarity: how much THIS fish trusts the player, in [0,1]. Rises when fed
#   near the camera; bold fish learn fast, shy fish stay wary. Makes the tank
#   feel like it knows you. Persisted across saves.
var familiarity: float = 0.0
# Prediction / surprise (Vol II #2).
var surprise: float = 0.0
var mood_disposition: float = 0.0
@warning_ignore("unused_private_class_variable")
var _predicted_feed_last: bool = false
# Episodic salience (Vol I #41).
var salient_memories: Array = []
var quirks: Array = []
var attention_focus: String = ""
var current_intention: String = ""
var _current_thought: String = ""
var _thought_cd: float = 0.0
var fish_journal: Array = []
var inferred_states: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _hypotheses: Dictionary = {}
var semantic_memory: Array = []
var dopamine: float = 0.45
var serotonin: float = 0.5
var cortisol: float = 0.2
var noradrenaline: float = 0.25
@warning_ignore("unused_private_class_variable")
var _mate_grief: float = 0.0
@warning_ignore("unused_private_class_variable")
var _learning_rate_mult: float = 1.0
@warning_ignore("unused_private_class_variable")
var _prospective: Dictionary = {}
# Learned mind (fish_learned_mind.gd): beliefs, trait-drift, milestones (saved);
# _belief_cue is its transient once-a-second read model (never saved).
@warning_ignore("unused_private_class_variable")
var _learned_mind: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _belief_cue: Dictionary = {}
var _experience_memory: Dictionary = {}
var _experience_response: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _experience_elapsed: float = 0.0
var _voiced_wake: bool = false
# A committed short-term goal so the fish doesn't re-decide every frame. The
# goal_kind string is diagnostic; goal_point is where it wants to go; goal_timer
# is how long it stays committed before it can pick something new.
var goal_kind: String = ""
var goal_point: Vector3 = Vector3.ZERO
var goal_timer: float = 0.0
var _goal_pick_cooldown: float = 0.0
# Working memory: a tiny ring of recent salient events (bullied/fed/saw player/
# startled). Each entry is {kind, pos, t} with t a countdown. Biases goal
# selection ("I found food over there a moment ago").
var memory: Array = []
const MEMORY_MAX: int = 6
# Global workspace + consciousness engineering (CONSCIOUSNESS_ENGINEERING_IDEAS).
# Written/read by mind_cycle, episodic_memory, global_workspace, etc.
var _mind_workspace: Array = []
var _mind_self_model: Dictionary = {}
var _behavior_ws_bias: Vector3 = Vector3.ZERO
var _workspace_ignited: bool = false
@warning_ignore("unused_private_class_variable")
var _ws_bids_digest: int = -1
@warning_ignore("unused_private_class_variable")
var _ws_broadcast_digest: int = -2
@warning_ignore("unused_private_class_variable")
var _ws_competition_cache: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _cycle_bias_cache: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _salient_prune_t: float = 0.0
@warning_ignore("unused_private_class_variable")
var _lod_tier_hold_s: float = 0.0
var _sleep_mind_cd: float = 0.0
@warning_ignore("unused_private_class_variable")
var _mind_accum: float = 0.0
@warning_ignore("unused_private_class_variable")
var _mind_stagger: float = -1.0  # <0 = unset; MindTick.init_fish assigns the phase
@warning_ignore("unused_private_class_variable")
var _ws_bias_lerp_from: Vector3 = Vector3.ZERO
@warning_ignore("unused_private_class_variable")
var _ws_bias_lerp_to: Vector3 = Vector3.ZERO
@warning_ignore("unused_private_class_variable")
var _bond_seek_cached: Vector3 = Vector3.ZERO
@warning_ignore("unused_private_class_variable")
var _bond_seek_t0: float = 0.0
@warning_ignore("unused_private_class_variable")
var _player_watched: bool = false
# Sim time this fish's behaviour tick skipped (LOD); SimDriver folds it into
# the next tick so nothing time-based runs slow.
@warning_ignore("unused_private_class_variable")
var _skipped_tick_dt: float = 0.0
var _feed_heatmap_decay_mul: float = 1.0
var _feed_heatmap_top3: Array = []
@warning_ignore("unused_private_class_variable")
var _bid_slow_cache: Array = []
@warning_ignore("unused_private_class_variable")
var _bid_slow_accum: float = 0.0
@warning_ignore("unused_private_class_variable")
var _bid_dirty: int = 0
@warning_ignore("unused_private_class_variable")
var _bid_slow_due: bool = true
@warning_ignore("unused_private_class_variable")
var _bid_last_daylight: float = 1.0
@warning_ignore("unused_private_class_variable")
var _bid_pool: Array = []
@warning_ignore("unused_private_class_variable")
var _bid_pool_i: int = 0
@warning_ignore("unused_private_class_variable")
var _meta_ring: Array = []
@warning_ignore("unused_private_class_variable")
var _meta_ring_head: int = 0
# PERFORMANCE_UNTHROTTLED #40 — boids accumulators reused for social bids.
var _boids_neighbor_count: int = 0
var _boids_shared_focus: String = ""
var _boids_shared_sal: float = 0.0
# PERFORMANCE_UNTHROTTLED #42 — mate scan cadence cache.
var _mate_scan_cd: float = 0.0
var _cached_preferred_mate: Fish = null
var _cached_breed_partner: Fish = null
@warning_ignore("unused_private_class_variable")
var _tom_model_ids: Array = []
@warning_ignore("unused_private_class_variable")
var _tom_set_hold: float = 0.0
@warning_ignore("unused_private_class_variable")
var _self_model_cache: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _self_model_key: String = ""
var _last_ws_encode_label: String = ""
var _thought_stream: String = ""
var _thought_stream_age: float = 0.0
var _last_stream_logged: String = ""
var _thought_tick_cd: float = 0.0
var _writeback_cd: float = 0.0
var _episodic_store: Array = []
var _episodic_retrieval_hint: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _episodic_retrieval_hint_ttl: float = 0.0
@warning_ignore("unused_private_class_variable")
var _episodic_hint_focus: String = ""
@warning_ignore("unused_private_class_variable")
var _cycle_use_efe: bool = false
@warning_ignore("unused_private_class_variable")
var _bid_decayed_this_cycle: bool = false
var _self_summary: String = ""
var _mind_writeback_log: Array = []
var _mind_snapshot_prev: Dictionary = {}
var _mind_timeline: Array = []
# Transient recall belongs to this individual, never a global id cache.
@warning_ignore("unused_private_class_variable")
var _episodic_recall_cache: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _episodic_revision: int = 0
var _td_eligibility_peak: float = 0.0
var _last_boldness: float = -1.0
# SENTIENCE_THE_DARING_MIND — keeper ears, lexicon, world model, self-stance.
var _keeper_pending: Dictionary = {}
var _keeper_message_salience: float = 0.0
var _learned_words: Dictionary = {}
var _word_milestones: Dictionary = {}
var _world_model: Dictionary = {}
var _prediction_error: float = 0.0
@warning_ignore("unused_private_class_variable")
var _delta_g_curve: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _delta_g_traj: Array = []
@warning_ignore("unused_private_class_variable")
var _delta_g_log: Array = []
# 1D — inter-fish signalling state (emitted/heard signal + learned reliability).
# Transient (≈3s decay) so it isn't persisted; managed entirely by FishSignals.
var _signal_state: Dictionary = {}
# Heard-signal ring for mind-worker capture (FishSignals.scan → proxy).
var _heard_signals: Array = []
# META #4 — predictive theory-of-mind: per-neighbour learned "charge" tendency
# (oid → {charge, prev_d}) + the current strongest predicted aggressor.
var _tom_pred: Dictionary = {}
var _tom_alert: Dictionary = {}
# META #8 — semantic schemas distilled from episodic memory during sleep:
# generalized spatial rules [{kind, center, valence, strength}] the fish wakes
# with and acts on. Rebuilt each sleep from the (persisted) episodic store.
var _semantic_schemas: Array = []
var _life_stance: String = ""
var _stance_drift_t: float = 0.0
var _active_plan: Dictionary = {}
var _bid_salience_mods: Dictionary = {}
var _last_cog_op: Dictionary = {}
var _last_cog_validation: String = ""
var _felt_self: Dictionary = {}
var _mend_trust: float = 0.0
var _mend_pending: bool = false
var _peak_stress_recent: float = 0.0
var _longing_residue: float = 0.0
# Externally managed mind LOD + homeostasis (sim_driver, mind_cycle, fish_homeostasis).
@warning_ignore("unused_private_class_variable")
var _mind_lod_tier: int = 2
@warning_ignore("unused_private_class_variable")
var _cycle_lod_tier: int = 2
@warning_ignore("unused_private_class_variable")
var _homeostasis: Dictionary = {}
# Per-instance fauna overrides (biolum / belly / vibrancy) for MultiMesh batches (#51).
var _fauna_inst_custom: Color = Color(0.0, 0.0, 0.0, 0.0)
var _motion_quiet_q: int = 0  # see _update_motion_quiet
# Per-pivot MultiMeshes that take the shader wave phase (empty when batched).
var _wave_instances: Array[GeometryInstance3D] = []
var _glow_meshes: Array = []  # PERFORMANCE_UNTHROTTLED #65
var _last_biolum_strength: float = -1.0
@warning_ignore("unused_private_class_variable")
var _homeostatic_feed_point: Vector3 = Vector3.ZERO
# SENTIENCE_THE_SPARK — expression/behavior (fish_spark_*.gd, global_workspace).
@warning_ignore("unused_private_class_variable")
var _spark_state: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _spark_signals: Dictionary = {}
var _spark_motion: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _spark_milestones: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _hide_timer: float = 0.0
var _puffer_inflate: float = 0.0
@warning_ignore("unused_private_class_variable")
var _longing_linger_pos: Vector3 = Vector3.ZERO
@warning_ignore("unused_private_class_variable")
var _breath_phase: float = 0.0
@warning_ignore("unused_private_class_variable")
var _self_summary_voice_cd: float = 0.0
@warning_ignore("unused_private_class_variable")
var _last_winning_affordance: String = ""
@warning_ignore("unused_private_class_variable")
var _fin_nicks: int = 0
# Soul / continuity / salience caches (mind_soul*.gd, fish_mind.gd, sim_driver).
@warning_ignore("unused_private_class_variable")
var _soul_mind: Dictionary = {}
@warning_ignore("unused_private_class_variable")
var _legacy_drive: float = 0.0
@warning_ignore("unused_private_class_variable")
var _mourning_spacing_w: float = 0.0
@warning_ignore("unused_private_class_variable")
var _witnessed_death_spacing: float = 0.0
@warning_ignore("unused_private_class_variable")
var _continuity_return_beat: float = 0.0
@warning_ignore("unused_private_class_variable")
var _salient_ring_head: int = 0
@warning_ignore("unused_private_class_variable")
var _salient_top_cache: Array = []
@warning_ignore("unused_private_class_variable")
var _feed_heatmap_best: float = 0.0
var _curiosity_about_keeper: float = 0.0
var _convo: Dictionary = {}
var _dialogue_ring: Array = []
var _keeper_model: Dictionary = {}
var _aesthetic_hue: float = 0.0
var _aesthetic_linger: float = 0.0
var foraging_commitment: float = 0.0
# Reaction shot: brief freeze-and-orient when something surprising appears.
var _reaction_remaining: float = 0.0
var _reaction_point: Vector3 = Vector3.ZERO
# Idle fidget: a queued micro-gesture (shimmy / flash / yawn) and its timer.
var _fidget_kind: int = 0   # 0 none, 1 shimmy, 2 yawn-gape, 3 substrate-flash
var _fidget_remaining: float = 0.0
var _fidget_cooldown: float = 0.0
# FISH_ALIVE #521 — freeze → flee → hide → peek → recover.
var _fear_phase: int = 0
var _fear_phase_t: float = 0.0
# Read cross-file by fish_alive.gd (`f._fear_peek_dir`), which the analyser
# cannot see — hence the ignore. Deleting this breaks the fear-peek behaviour.
@warning_ignore("unused_private_class_variable")
var _fear_peek_dir: Vector3 = Vector3.ZERO
# Social bonds: other fish ids this individual has chosen to associate with,
# id -> affinity [-1,1] (>0 friend, <0 rival). Built from repeated co-schooling
# and grudges. Cheap to maintain (updated on the decay throttle).
var bonds: Dictionary = {}
# Social graph detail beside `bonds` (familiarity, tags, last event, grief).
# Owned by fish_social.gd; persisted as "social".
var social: Dictionary = {}
# Leadership: a transient role within the local school. >0.5 means this fish is
# currently leading; followers weight cohesion toward it. Hands off over time.
var lead_score: float = 0.0
# Patrol anchors: 0-2 learned favorite spots the fish loops between, instead of
# pure random home drift. Each is a Vector3; _patrol_idx selects the active one.
var patrol_anchors: Array = []
var _patrol_idx: int = 0
var _patrol_retarget_t: float = 0.0
# Relief/escalation tracking for chemistry: remember last-tick chem stress so a
# sudden improvement reads as visible relief and a sudden worsening as alarm.
var _prev_chem_stress: float = 0.0
var _relief_pulse: float = 0.0
# Sleep: a real rest state at night for diurnal species (and inverted for
# nocturnal). Distinct from the cosmetic tilt — lowers sensing + speed and
# parks the fish at a chosen nook until disturbed.
var _asleep: bool = false
var _eye_shine_t: float = 0.0
var _night_wash_t: float = 0.0
var _night_wash: float = -1.0
var _column_scatter_t: float = 0.0
var _eye_shine_on: bool = false
var _sick_sheen: bool = false
var _painting_fin_tip: bool = false
var _fin_heal: float = 0.0
var _fin_nip_wait: float = 0.0
var _fin_nipped: Array = []
var _dreaming: bool = false
var _dream_note_logged: bool = false
var _sleep_nook: Vector3 = Vector3.ZERO
var _sleep_have_nook: bool = false
# Eye highlight target (local yaw the eye-dot looks toward).
var _eye_look: float = 0.0
var _fed_glow: float = 0.0
var _catch_left: MeshInstance3D = null
var _catch_right: MeshInstance3D = null
# Cached content shimmer + breathing load for the animation layer.
var _breath_load: float = 1.0


# ---- State (mutable) ----
var age: float = 0.0
var hunger: float = 0.3        # 0 = full, 1 = starving
var energy: float = 1.0
var stress: float = 0.0
# Nitrite "brown-blood" effect (#28): high nitrite binds the blood so the fish
# perceives less O2 than is dissolved — it gulps at the surface even when the
# water is well-oxygenated. Recomputed each tick from the nitrite reading.
var _chem_o2_penalty: float = 0.0
# Felt-body oxygen channels (SENTIENCE_THE_LOOM #178). Breath hunger is the
# effective-O₂ deficit vs the species set-point; gill burn is NH₃/nitrite sting.
# Both are written by FishProtoself.tick and read by felt vocabulary / tells
# (through set()/get(), which the analyzer cannot see).
@warning_ignore("unused_private_class_variable")
var _breath_hunger: float = 0.0
@warning_ignore("unused_private_class_variable")
var _gill_burn: float = 0.0
# Staggered maturation / senescence (#39): a small per-individual lifespan
# offset so siblings born in the same clutch don't all mature and die on the
# exact same tick — smooths the demographic into a believable age pyramid
# instead of synchronized cohort die-offs.
var _life_jitter: float = 0.0
# Rest debt (#84): night disturbances accumulate fatigue; a constantly-startled
# fish is sluggish the next day until it catches up on sleep.
var _rest_debt: float = 0.0
# Per-individual growth variance (#89): produces a natural size hierarchy and
# the occasional struggling runt within a single clutch.
var _growth_variance: float = 1.0
# Personality drift (#82): surviving a real fright leaves a lasting mark — the
# fish grows a little warier over its life.
var _scarred: bool = false
# Mate loyalty (#83): id of the last partner, so a pair preferentially re-bonds
# across spawns instead of re-rolling a random mate each cycle.
var _mate_id: String = ""
var maturity: int = MATURITY_FRY
var velocity: Vector3 = Vector3.ZERO
var _wake_mote_cd: float = 0.0
var breed_cooldown: float = 0.0
var nibble_cooldown: float = 0.0
var target_plant: Plant = null
var heading_offset: Vector3 = Vector3.ZERO  # personal randomness in schooling

var _food_glow: OmniLight3D = null

# ---- Body skeleton (heritable) ----
# These augment the existing body_elongation / body_depth_factor / head_proportion
# so the same skeleton can produce visually distinct silhouettes:
#  - barbels       whisker voxels under the head (catfish, loach, cory)
#  - mouth_orientation
#                  0 = horizontal (default), +1 = downturned (bottom feeder),
#                  -1 = upturned (surface feeder)
#  - eye_size_factor  0.6 (beady) to 1.6 (puffer / killifish bug-eyes)
#  - ventral_profile  1.0 = symmetric, <1 = flat-bellied (bottom dweller),
#                   >1 = round-bellied (puffer, gravid)
#  - back_arch     1.0 = symmetric, >1 = hump-backed (angelfish, gourami)
#  - tail_shape    0=forked, 1=fan/round, 2=lyre, 3=square, 4=lunate,
#                  5=lanceolate, 6=deep-fork lyre, 7=pintail, 8=spade,
#                  9=double-sword
#  - armor_plates  cory-style lateral plate accents (dark vertical stripes
#                  drawn over the body sides)
var has_barbels: bool = false
var mouth_orientation: int = 0
# Independent anatomy traits: fancy varieties use the same voxel builder.
var eye_sac_size: float = 0.0
var dorsal_absent: bool = false
var double_tail: bool = false
var eye_size_factor: float = 1.0
var ventral_profile: float = 1.0
var back_arch: float = 1.0
var tail_shape: int = 0
var armor_plates: bool = false

# ---- Extended silhouette traits (heritable) ----
# These let species read as themselves at a glance:
#  - anal_fin_length_factor   matches dorsal_height_factor for angelfish /
#                             betta where the anal fin is a long trailing
#                             mirror of the dorsal. 0.5 = vestigial nub
#                             (default), 1.5+ = full trailing mirror.
#  - adipose_fin              small extra dorsal nub between dorsal + tail.
#                             Defines the tetra silhouette (and a few
#                             other catfish-relatives).
#  - snout_pointed            adds an extra forward voxel to the head so
#                             cichlid-style faces (angelfish) read as
#                             pointed instead of round-blunt.
#  - body_shape               coarse silhouette branch on top of the
#                             elongation / depth scalars:
#                               "fusiform"      torpedo (default)
#                               "compressed"    tall thin disc (angelfish)
#                               "globiform"     spherical (puffer)
#                               "anguilliform"  eel-like (loach)
var anal_fin_length_factor: float = 0.5
var adipose_fin: bool = false
var snout_pointed: bool = false
var body_shape: String = "fusiform"
var form_template: String = ""

# ---- Expanded morphology (heritable) — widens real-species coverage ----
# Each defaults to "no change from the original silhouette" so existing
# genomes and saved tanks render byte-for-byte as before. They drift through
# produce_offspring_genome exactly like the older skeleton genes.
#  - body_width_factor   lateral width → _bank_pivot.scale.x. The missing
#                        cross-section axis: <1 = slab-thin (laterally
#                        compressed), >1 = flat-and-wide (rays, flatfish,
#                        plecos, hillstream loaches, gobies).
#  - snout_length_factor 0.5..2.5; long pointed snouts (gar, needlefish,
#                        pipefish, elephantnose).
#  - dorsal_length_factor 0.5..2.2; long-based dorsal fin running down the
#                        back (plecos, bichirs, oscars, knifefish).
#  - nuchal_hump         0..1; forehead / nape bulge (flowerhorn, severum,
#                        humphead wrasse, mature male cichlids).
#  - second_dorsal       spiny + soft dorsal — most perciforms (gobies,
#                        cichlids, bass, the majority of marine fish).
#  - ventral_sucker      ventral disc / sucker mouth (plecos, gobies,
#                        hillstream loaches, remora).
#  - barbel_count        whisker count. -1 sentinel = derive from has_barbels
#                        (0 or 4); 4/6/8 give catfish, 4 gives loaches.
var body_width_factor: float = 1.0
var snout_length_factor: float = 1.0
var dorsal_length_factor: float = 1.0
var nuchal_hump: float = 0.0
var second_dorsal: bool = false
var ventral_sucker: bool = false
var barbel_count: int = -1
# Swimming style. Derived from body_shape at init unless the genome
# overrides explicitly. Drives the per-frame animation amplitudes so
# different body silhouettes move in physically appropriate ways:
#   "subcarangiform"  Default. Rear half undulates, head stays mostly
#                     still. Tetras, danios, glassdarts, killifish.
#   "anguilliform"    Eel-like whole-body traveling wave from head to
#                     tail. Loaches, kuhlis, mudsifters.
#   "ostraciiform"    Rigid body, only the tail oscillates. Boxfish
#                     style — pufferfish in this sim.
#   "labriform"       Pectoral-fin rowing as the primary thrust;
#                     tail/body subdued. Reef tang / angelfish style
#                     where the laterally-compressed body relies on
#                     pec-fin strokes.
#   "thunniform"      Stiff body, narrow high-frequency tail. Tuna-
#                     style cruisers. Not assigned by default but
#                     available for custom genomes.
var locomotion_type: String = "subcarangiform"

# ---- Food preferences (per-species, not heritable) ----
# Walstad ecosystem wiring: which species hunt which prey beyond the
# generic boids brain. The fish brain checks these flags before deciding
# what to chase.
#   snail_predator   loach + puffer types preferentially target baby snails
#   shrimp_predator  niche that preferentially crops shrimp fry
#   algae_grazer     cory + small herbivores graze algae clusters
var snail_predator: bool = false
var shrimp_predator: bool = false
var algae_grazer: bool = false
# Wood-grazer — clings to driftwood + rasps biofilm. Bristlenose plecos
# express this; the AI tier below it biases the fish to spend time
# near hardscape voxels (driftwood, stones) instead of cruising the
# water column.
var wood_grazer: bool = false
# Bioluminescent — body voxels glow softly when the tank is dark.
# Heritable, rare (~3% of new fish). Visually the fish reads as a deep-
# sea lanternfish drifting at night; harmless during the day (no glow).
var is_bioluminescent: bool = false
var _biolum_t: float = 0.0
var _biolum_live: float = 0.0

# Acclimation buffer — new fish (just dropped in via fish store, or
# newly hatched) get ACCLIMATION_DURATION seconds of stress immunity
# while they adjust to the tank. After that, full ammonia / nitrite
# stress accrual kicks in. Real-world quarantine analog.
const ACCLIMATION_DURATION: float = 120.0
var _acclimation_remaining: float = ACCLIMATION_DURATION

# ---- Territory / swim pattern (heritable) ----
# Each fish has a "home point" it loosely orbits, plus a swim_pattern that
# controls HOW it moves around that home. Without this, every fish settles
# at the tank centroid because every brain agrees the centroid is optimal,
# so the whole population clumps. Giving each fish a different home spreads
# them across the tank realistically.
#
# All heritable, so lineages can split into different territorial niches
# over generations.
var home_x: float = INF                  # INF = set lazily from spawn pos
var home_y: float = INF                  # vertical territory anchor; INF = use preferred_y
# HOLISTIC #096 — temporary leave-band for feed/flee; decays back to preferred.
var _depth_excursion: float = 0.0
var home_z: float = INF
var home_radius: float = 2.5             # how far the fish wanders from home (XZ)
var home_y_radius: float = 0.8           # how far the fish strays vertically from home_y
var wander_strength: float = 1.0         # heading_offset magnitude multiplier
var dart_chance: float = 0.0             # per-second probability of darting
var dart_speed_mult: float = 1.6         # multiplier on speed during a dart
# Pattern dispatch - used to derive defaults + influence the brain. Patterns:
#   "school"   tight cohesive group (default)
#   "shoal"    loose group, wider territory
#   "dart"     surface dart-and-pause (killifish)
#   "hover"    station-keeps near home (angelfish)
#   "cruise"   slow long arcs (betta, large fish)
#   "meander"  slow random wander (pufferfish)
#   "shuffle"  bottom-hugging slow group (corydoras, mudsifter)
var swim_pattern: String = "school"


# ---- Emergent speciation ----
# Compare this fish's heritable skeleton genes against its species'
# template in TankConfig.SPECIES_LIBRARY. Fish that differ on discrete
# traits (tail_shape, has_barbels, armor_plates, mouth_orientation) OR
# drift past a percentage threshold on continuous traits (body_elongation,
# body_depth_factor, eye_size_factor) get a morph suffix like "sp. A".
#
# This is the simplest "new species" rule that's actually visible to the
# user: when a lineage drifts so far that it doesn't match the founder
# silhouette anymore, the HUD shows it as a separate morph.
func morph_label() -> String:
	var lib: Node = AppServices.tank_config()
	if lib == null or not lib.SPECIES_LIBRARY.has(species):
		return species
	var template: Dictionary = lib.SPECIES_LIBRARY[species].get("genome", {})
	var tags: Array[String] = []
	# Discrete trait changes - each maps to a single distinct morph letter.
	if int(template.get("tail_shape", 0)) != tail_shape:
		tags.append(["F", "R", "L", "S", "C", "P", "Y", "T", "E", "W"][clampi(tail_shape, 0, 9)])
	if (not not template.get("has_barbels", false)) != has_barbels:
		tags.append("B" if has_barbels else "b")
	if (not not template.get("armor_plates", false)) != armor_plates:
		tags.append("A" if armor_plates else "a")
	if int(template.get("mouth_orientation", 0)) != mouth_orientation:
		tags.append(["U", "M", "D"][clampi(mouth_orientation + 1, 0, 2)])
	# Body-plan shift away from the species template gets a two-letter code.
	if String(template.get("body_shape", "fusiform")) != body_shape:
		var shape_tag: Dictionary = {
			"compressed": "Kp", "globiform": "Gb", "anguilliform": "An",
			"depressed": "Fl", "sagittiform": "Pk", "ribbon": "Rb",
		}
		if shape_tag.has(body_shape):
			tags.append(shape_tag[body_shape])
	if (not not template.get("second_dorsal", false)) != second_dorsal and second_dorsal:
		tags.append("2D")
	if (not not template.get("ventral_sucker", false)) != ventral_sucker and ventral_sucker:
		tags.append("Su")
	# Continuous trait drift past LARGE thresholds - founders with normal
	# phenotype spread shouldn't trigger; only multi-generation drift should.
	if absf(body_elongation - float(template.get("body_elongation", 1.0))) > 0.45:
		tags.append("E")
	if absf(body_depth_factor - float(template.get("body_depth_factor", 1.0))) > 0.55:
		tags.append("d")
	if absf(eye_size_factor - float(template.get("eye_size_factor", 1.0))) > 0.55:
		tags.append("e")
	if absf(body_width_factor - float(template.get("body_width_factor", 1.0))) > 0.45:
		tags.append("W")
	if subspecies_id != "" and subspecies_id != species:
		var sid: String = _short_subspecies_tag(subspecies_id)
		if sid != "":
			tags.append(sid)
	if tags.is_empty():
		return species
	return "%s sp. %s" % [species, "".join(tags)]
var current_mode: Mode = Mode.CRUISE

# Courtship state machine:
#   partner: who we're trying to spawn with (or null)
#   court_timer: time spent courting (need to reach threshold to spawn)
#   pair_bond_timer: shared time post-spawn before the bond dissolves
var partner: Fish = null
var court_timer: float = 0.0
const COURT_DURATION: float = 6.0  # sim seconds of swimming together before spawn

# Livebearer flag (genome-driven). Real guppies, mollies, platies are
# viviparous - females release free-swimming fry instead of laying eggs.
# sim_driver._lay_eggs branches on this so the breeding event skips the
# FishEgg pipeline and spawns juveniles directly at the mother.
var is_livebearer: bool = false

# Livebearer gestation state. After courtship completion, livebearer females
# don't release fry immediately — they enter a visible pregnancy period where
# the belly gradually swells (ventral_profile scaled up) before dropping fry.
# _gestation_progress 0.0 = not pregnant, 0.01..1.0 = gestating, >= 1.0 = birth.
# _gestation_genome caches the offspring genome (like shrimp.gravid_partner_genome).
var _gestation_progress: float = 0.0
var _gestation_genome: Dictionary = {}
var _gestation_load_grace_s: float = 0.0
const GESTATION_DURATION: float = 25.0  # sim seconds of visible pregnancy

# Clutch guarding flag (genome-driven). Species that guard their eggs after
# spawning (angelfish, corydoras, killifish). When true, both parents enter
# brooding mode after laying eggs, even if they aren't "hover" pattern.
var guards_clutch: bool = false

# Sterile flag (genome-driven). When true, any offspring produced by this
# fish are marked non-viable (eggs dissolve instead of hatching). Used for
# hybrid crosses and genetic realism.
var sterile: bool = false

# Egg-guarding / brooding state. Set on both parents post-spawn for
# pair-bonding species (currently swim_pattern == "hover": angelfish).
# While brooding_remaining > 0 the fish hovers near brooding_at and
# chases the nearest non-partner intruder within range.
var brooding_at: Vector3 = Vector3.ZERO
var brooding_remaining: float = 0.0
const BROODING_DURATION: float = 90.0    # ~1.5 sim minutes of guarding
const BROODING_DURATION_LIGHT: float = 45.0  # lighter guarding for non-hover species
const BROODING_RADIUS: float = 1.2       # how far intruders trip a chase

# ---- Mouthbrooding ----
# Real cichlids (Cyrtocara, mbuna, jawfish) carry fertilized eggs in
# their throat pouch for several days. Visible throat bulge while the
# female is incubating; fry tumble out when ready. Genome-driven so
# only mouthbrooder species express it.
var is_mouthbrooder: bool = false
var _mouthbrood_progress: float = 0.0       # 0 = empty, 1 = ready to release
var _mouthbrood_genome: Dictionary = {}      # cached offspring genome
var _mouthbrood_count: int = 0
const MOUTHBROOD_DURATION: float = 40.0      # sim seconds of carrying
# Visible throat bulge node attached on demand to the head bone. Sized
# to clutch_size and progress so it visibly fills + recedes.
var _mouthbrood_bulge: MeshInstance3D = null
var _gravid_belly: MeshInstance3D = null  # #141: gestation bulge, own node

# ---- Bubble nest (#322) — male labyrinth breeders ----
var _bubble_nest_pos: Vector3 = Vector3.ZERO
var _bubble_nest_t: float = 0.0          # >0 while actively building/tending
var _bubble_nest_cooldown: float = 0.0
var _bubble_nest_bubbles: int = 0

# ---- Hierarchical territory defense ----
# Some species establish a personal territory and chase conspecific
# intruders out of it. Alpha rank = size_potential × age_factor. The
# higher-ranked individual wins challenges; the lower-ranked one yields.
var is_territorial: bool = false
var _territory_chase_target: Fish = null
var _territory_chase_t: float = 0.0
const TERRITORY_CHASE_DURATION: float = 1.8
const TERRITORY_CHASE_COOLDOWN: float = 3.5
var _territory_cooldown: float = 0.0

# ---- Cleaning station (fish side) ----
# When stressed and a cleaner shrimp/wrasse is nearby, the fish swims
# to the cleaner, slows to a stop, and tilts slightly while being
# cleaned. shrimp.gd already pursues stressed fish; this gates the
# fish to also seek out a clean.
var cleaner_familiarity: Dictionary = {}     # shrimp id -> trust [0,1]
var _seeking_clean: bool = false
var _being_cleaned: float = 0.0              # seconds remaining at station

# ---- Sleep posture (diurnal night rest) ----
# Diurnal fish at night drift gently with a slight body tilt and the
# occasional twitch. Independent from the hide-in-plants pull above —
# this drives the visual posture once the fish has settled near cover.
var _sleep_tilt: float = 0.0                 # smoothed roll for posture
var _sleep_twitch_t: float = 0.0             # countdown to next twitch
var _sleep_depth: float = 0.0                # 0..1 sleep depth (NIGHT_WATCH #11)
var _sleep_stage: int = 0                    # NightWatch.SleepStage
var _dream_wisp: String = ""                 # witnessable dream fragment (#22)
var _replay_glow: float = 0.0                # visible sleep replay (#42)
var _night_watcher: bool = false             # night vigil (#34)
var _morning_insight_applied: bool = false


func morning_insight_done() -> bool:
	return _morning_insight_applied


func mark_morning_insight() -> void:
	_morning_insight_applied = true


func reset_morning_insight() -> void:
	_morning_insight_applied = false


func try_mark_workspace_encode(label: String) -> bool:
	if label.strip_edges() == "" or label == _last_ws_encode_label:
		return false
	_last_ws_encode_label = label
	return true


func workspace_thought_for(label: String) -> String:
	if FeltSelfLayer.layer_enabled():
		if label in ["interoception", "gut", "gills", "fins", "fatigue", "body_hum"]:
			var ql: String = FishQualia.report_line(self)
			if ql != "":
				return ql
		var bound: String = str(FishBinding.ensure(self).get("moment_line", ""))
		if bound != "" and bound != _last_ws_encode_label:
			return bound
	var pool: PackedStringArray = _thought_pool_for(label)
	if pool.is_empty():
		return "mind on %s" % label.replace("_", " ")
	var bucket: int = int(Time.get_ticks_msec() / 14000.0)
	var idx: int = (hash(str(id) + "|" + label + "|" + str(bucket)) & 0x7fffffff) % pool.size()
	return pool[idx]


func _thought_pool_for(label: String) -> PackedStringArray:
	match label:
		"threat":
			return PackedStringArray([
				"the water feels wrong",
				"something shifted in the dark",
				"edges feel sharper tonight",
				"I keep listening for trouble",
				"not quite safe yet",
				"a prickle along the fins",
			])
		"vibration":
			return PackedStringArray([
				"a hum through the glass",
				"the tank ticks in the dark",
				"glass carries a distant tremor",
				"heater pulse under everything",
			])
		"night_quiet":
			return PackedStringArray([
				"dark and still",
				"the school breathes together",
				"nothing needs deciding",
				"quiet holds the water",
			])
		"rest":
			return PackedStringArray([
				"sinking into quiet sleep",
				"drifting without aim",
				"the nook holds me",
				"breath slows in the dark",
			])
		"dream":
			if _dream_wisp != "":
				return PackedStringArray([_dream_wisp.substr(0, mini(_dream_wisp.length(), 48))])
			return PackedStringArray([
				"something half-seen in sleep",
				"a scene replaying underwater",
				"chasing a shimmer that isn't there",
			])
		"food":
			return PackedStringArray([
				"thinking about food",
				"belly remembers the last meal",
				"that flake smell again",
			])
		"player":
			return PackedStringArray([
				"someone at the glass",
				"a familiar shape above",
				"the keeper's shadow returns",
			])
		"memory":
			return PackedStringArray([
				"an old moment surfacing",
				"this place remembers something",
				"a trace of yesterday",
			])
		"interoception":
			return PackedStringArray([
				"breath feels thin",
				"body running hot",
				"something inside won't settle",
			])
		"keeper_message":
			return PackedStringArray([
				"words ripple from above",
				"trying to hold what was said",
			])
		"novelty":
			return PackedStringArray([
				"what was that shape",
				"a new corner worth checking",
			])
		"collective_arousal":
			return PackedStringArray([
				"the school is restless",
				"many pulses, one water",
			])
		_:
			return PackedStringArray(["mind on %s" % label.replace("_", " ")])


func _apply_panic_burst(amount: float) -> void:
	if amount <= 0.0:
		return
	burst_remaining = maxf(burst_remaining, amount)
	motion_stamina = maxf(0.0, motion_stamina - amount * 0.35)
	if _is_puffer_species() and amount > 0.28 and _behavior_rng().randf() < 0.38:
		trigger_puff()
	if FeltSelfLayer.layer_enabled() and (stress > 0.45 or spooked > 0.35):
		FishVolition.try_veto(self)


func _is_puffer_species() -> bool:
	var sp: String = species.to_lower()
	return sp == "pea_puffer" or sp == "puffer" or sp.contains("puffer")


func trigger_puff() -> void:
	if not _is_puffer_species():
		return
	_puff_timer = PUFF_THREAT_DURATION_S
	if has_meta("_p2_puffer"):
		remove_meta("_p2_puffer")


func _puff_threat_body_scale() -> float:
	if _puff_timer <= 0.0:
		return 1.0
	var elapsed: float = PUFF_THREAT_DURATION_S - _puff_timer
	if elapsed < PUFF_THREAT_RISE_S:
		var rise: float = elapsed / PUFF_THREAT_RISE_S
		rise = rise * rise * (3.0 - 2.0 * rise)
		return lerpf(1.0, PUFF_THREAT_PEAK_SCALE, rise)
	var fall_dur: float = PUFF_THREAT_DURATION_S - PUFF_THREAT_RISE_S
	var fall: float = (elapsed - PUFF_THREAT_RISE_S) / maxf(fall_dur, 0.001)
	fall = fall * fall * (3.0 - 2.0 * fall)
	return lerpf(PUFF_THREAT_PEAK_SCALE, 1.0, fall)


func sync_sleep_stage_from_depth() -> void:
	if _sleep_depth > 0.15:
		_sleep_stage = NightWatch.SleepStage.NREM
	else:
		_sleep_stage = NightWatch.SleepStage.AWAKE


# ---- Pre-stress gill flush ----
# A rare gill cough animation that fires when stress is climbing but
# hasn't crossed the visible hide threshold yet. Early-warning visual
# the player can read before the fish actually panics.
var _gill_flush_t: float = 0.0               # animation phase (0 = idle)
var _gill_flush_check: float = 0.0           # countdown to next eligibility check

# ---- Pecking-order boldness ----
# Cached personality scalar: bold fish reach food first; timid hang back.
# Computed once per food query from (dart_chance + courage from low stress).
# Higher = more eager to chase distant food.
func _boldness() -> float:
	# dart_chance 0..0.5, stress 0..1, schooling_strength 0..2. Bold =
	# darty + calm + loose schooler. Timid = low dart + stressed + tight
	# schooler. Personality.boldness (0..1) shifts the range another ±0.4 so
	# the player-visible "bold one" and "shy one" reads at a glance.
	var p_bold: float = float(personality.get("boldness", 0.5)) if not personality.is_empty() else 0.5
	return clampf(0.6 + dart_chance * 1.6 - stress * 0.6
		+ (1.5 - schooling_strength) * 0.10
		+ (p_bold - 0.5) * 0.8, 0.4, 1.8)


# Player food subtype preference. Lower = more appealing (reduces effective distance).
# Learned preferences (#23) nudge the static species appeal over time.
func _food_appeal_multiplier(w: WasteParticle) -> float:
	if w.kind != WasteParticle.KIND_FOOD:
		return 1.0
	var base: float = 1.0
	match w.food_subtype:
		WasteParticle.FOOD_SUB_FLAKE:
			if mouth_orientation == -1:
				base = 0.42
			elif mouth_orientation == 1:
				base = 2.4
			else:
				base = 0.95
		WasteParticle.FOOD_SUB_PELLET:
			if mouth_orientation == 1:
				base = 0.48
			elif mouth_orientation == -1:
				base = 1.9
			else:
				base = 0.9
		WasteParticle.FOOD_SUB_WORM:
			if herbivory > 0.55:
				base = 2.8
			elif herbivory < 0.25:
				base = 0.45
			else:
				base = 1.1
		WasteParticle.FOOD_SUB_WAFER:
			if herbivory > 0.45 or algae_grazer:
				base = 0.38
			elif herbivory < 0.2:
				base = 2.0
			else:
				base = 1.0
		_:
			base = 1.0
	return base * FishMind.food_preference_mult(self, w.food_subtype)


# Convenience accessor — returns the personality value or 0.5 default. Used
# by the look-at-glass, gaze-contagion, and pause-and-look code to stay
# fast in the hot loop (no dict null check at every callsite).
func _trait(key: String) -> float:
	return float(personality.get(key, 0.5)) if not personality.is_empty() else 0.5


func _sees_world_pos(target_pos: Vector3, max_dist: float) -> bool:
	if has_meta("_scent_forage") and get_meta("_scent_forage") == true:
		remove_meta("_scent_forage")
		var to_t: Vector3 = target_pos - position
		return to_t.length_squared() <= (max_dist * 1.35) * (max_dist * 1.35)
	return FishMind.perceives_pos(self, target_pos, max_dist, sim)


func _refresh_character_bio() -> void:
	if fish_name == "":
		return
	if sim != null and sim.has_method("ensure_id"):
		sim.ensure_id(self)
	if id == "":
		return
	_FishBackstoryScript.ensure(self)
	if character_bio != "" and not is_guardian:
		return
	var ai: Node = _ai_director_cached
	if ai == null and is_inside_tree():
		ai = AppServices.ai_director()
		_ai_director_cached = ai
	if ai != null and ai.has_method("queue_fish_bio"):
		character_bio = String(ai.queue_fish_bio(self))
	elif character_bio == "":
		character_bio = FishMind.offline_character_bio(self)
	if is_guardian and character_bio == "":
		character_bio = GuardianFish.offline_guardian_bio(self)


func set_current_thought(line: String) -> void:
	_current_thought = line.strip_edges()
	_thought_cd = 12.0


# Called every tick per fish (mate grief); a linear String-compare scan of the
# whole population made it O(fish^2) per tick. Cache the mate's instance id,
# and re-scan for a missing mate at most every 2 s (a mate restored later in
# a load still gets found).
var _mate_cache_iid: int = 0
var _mate_missing_until_ms: int = 0


func _mate_is_alive() -> bool:
	if _mate_id == "" or sim == null or sim.get("fish") == null:
		return false
	if _mate_cache_iid != 0:
		var o: Object = instance_from_id(_mate_cache_iid)
		if o != null and is_instance_valid(o) and String(o.get("id")) == _mate_id:
			return true
		_mate_cache_iid = 0
	var now: int = Time.get_ticks_msec()
	if now < _mate_missing_until_ms:
		return false
	for ff in sim.fish:
		if is_instance_valid(ff) and String(ff.id) == _mate_id:
			_mate_cache_iid = ff.get_instance_id()
			return true
	_mate_missing_until_ms = now + 2000
	return false


func is_voiced_individual() -> bool:
	return is_guardian or familiarity >= FishMind.VOICED_FAMILIARITY or fish_name != ""


## Brief body cue when voice text is delayed (Node3D has no modulate — scale the bank pivot).
func pulse_affect_cue() -> void:
	answer_affect_cue("pulse")


## Non-verbal keeper answer vocabulary (CONVERSATION §A #7).
func answer_affect_cue(kind: String = "pulse") -> void:
	if _bank_pivot == null or not is_instance_valid(_bank_pivot):
		return
	# Tween the affect layer; the pose pass multiplies it onto the body
	# proportions, so the cue can't overwrite them.
	var base: Vector3 = Vector3.ONE
	var tween := create_tween()
	match kind:
		"turn_away":
			_gaze_remaining = 0.0
			_reaction_remaining = 0.65
			_reaction_point = global_position + Vector3(0, 0, 2.5)
			tween.tween_property(self, "_affect_scale", base * 0.94, 0.18)
			tween.tween_property(self, "_affect_scale", base, 0.42)
		"approach":
			tween.tween_property(self, "_affect_scale", base * 1.1, 0.14)
			tween.tween_property(self, "_affect_scale", base, 0.36)
		"flare":
			tween.tween_property(self, "_affect_scale", base * 1.14, 0.1)
			tween.tween_property(self, "_affect_scale", base * 0.98, 0.22)
			tween.tween_property(self, "_affect_scale", base, 0.28)
		"gaze_lock":
			_gaze_remaining = 1.4
			tween.tween_property(self, "_affect_scale", base * 1.04, 0.12)
			tween.tween_property(self, "_affect_scale", base, 0.38)
		_:
			tween.tween_property(self, "_affect_scale", base * 1.06, 0.12)
			tween.tween_property(self, "_affect_scale", base, 0.38)


func get_inspect_thought() -> String:
	if _current_thought.strip_edges() != "":
		return _current_thought
	if is_guardian and sim != null:
		return GuardianFish.guardian_thought(self, sim)
	var summary: Dictionary = FishMind.inspect_mind_summary(self)
	var parts: PackedStringArray = PackedStringArray()
	var feel: String = String(summary.get("feel", ""))
	if feel != "" and feel != "calm":
		parts.append(feel)
	var intent: String = String(summary.get("intention", ""))
	if intent != "" and intent != "cruising":
		parts.append(intent.replace("_", " "))
	var mem: Variant = summary.get("memories", null)
	if mem is PackedStringArray and (mem as PackedStringArray).size() > 0:
		parts.append(String((mem as PackedStringArray)[0]))
	var wonder: String = FishMindScience.hypothesis_line(self)
	if wonder != "":
		parts.append(wonder)
	if parts.is_empty():
		var want: Variant = summary.get("wants", null)
		if want is PackedStringArray and (want as PackedStringArray).size() > 0:
			return String((want as PackedStringArray)[0])
		return ""
	return " · ".join(parts)


# Mode commitment (#11): survival/reproduction bypass; others dwell before switching.
func _try_commit_return(_events: Dictionary, desired: Vector3, eff_max: float,
		proposed: Mode, dt: float, bypass: bool = false) -> bool:
	if bypass or proposed == Mode.FLEE or proposed == Mode.SPAWN \
			or brooding_remaining > 0.0:
		current_mode = proposed
		target_velocity = _apply_target_from_desired(desired, eff_max)
		return true
	if FishMind.tick_commitment(self, dt, int(proposed)):
		current_mode = proposed
		target_velocity = _apply_target_from_desired(desired, eff_max)
		return true
	return false


# Seasonal breeding readiness in roughly [0.7, 1.3] from the real-world month:
# peaks in spring (Mar-May), dips in winter. Matches the seasonal palette drift
# so the tank's look and its biology share one annual rhythm.
# UI explanations share the actual physiology gates used by mate seeking.
func breeding_condition_reason(season_breed: float = -1.0) -> String:
	if maturity != MATURITY_ADULT:
		return tr("Still growing")
	if breed_cooldown > 0.0:
		return tr("Recovering after breeding")
	if hunger >= 0.5:
		return tr("Needs food")
	if season_breed < 0.0:
		season_breed = _season_breed_mult()
	var sparse: float = _sparse_breed_ease()
	if energy <= lerpf(0.65, 0.45, sparse) / season_breed:
		return tr("Needs rest")
	if stress >= lerpf(0.4, 0.55, sparse) * season_breed:
		return tr("Needs calmer conditions")
	return ""


# Density-dependent readiness, the other half of _logistic_breed_suppress:
# 0 at or above 80% of carrying capacity (today's gates), 1 in an empty tank.
# Fish live 4-6 minutes, and with fixed gates a thinned population could not
# out-breed old age - a Walstad tank decayed to a handful of fish in ten
# minutes even when fed. Sparse populations breed more readily, so stocking
# recovers toward what the plants can carry instead of ratcheting down.
func _sparse_breed_ease() -> float:
	if sim == null or not sim.has_method("fish_stocking_ratio"):
		return 0.0
	return clampf(1.0 - float(sim.fish_stocking_ratio()) / 0.8, 0.0, 1.0)


func breeding_status_label() -> String:
	if _gestation_progress > 0.0:
		return tr("Gestating · %d%%") % int(clampf(_gestation_progress, 0.0, 1.0) * 100.0)
	if _mouthbrood_progress > 0.0:
		return tr("Mouthbrooding · %d young") % _mouthbrood_count
	if partner != null and is_instance_valid(partner):
		return tr("Courting")
	var reason: String = breeding_condition_reason()
	if reason != "":
		return reason
	if is_livebearer and sex == 0:
		return tr("Ready to respond to a mate")
	return tr("Conditions suitable; mate and habitat still required")


static var _breed_season_frame: int = -1
static var _breed_season_mult: float = 1.0

func _season_breed_mult() -> float:
	var frame: int = Engine.get_physics_frames()
	if _breed_season_frame == frame:
		return _breed_season_mult
	_breed_season_frame = frame
	var month: int = Time.get_datetime_dict_from_system().get("month", 6)
	# Phase so April (month 4) sits near the peak.
	_breed_season_mult = 1.0 + sin((float(month) - 4.0) / 12.0 * TAU) * 0.3
	return _breed_season_mult


func _mate_candidate_available(f: Fish) -> bool:
	return is_instance_valid(f) and not f.is_queued_for_deletion() \
		and f != self and not f._dying and f.species == species and f.sex != sex \
		and f.maturity == MATURITY_ADULT and f.breed_cooldown <= 0.0 \
		and f.partner == null and f.hunger <= 0.5 \
		and f.energy >= lerpf(0.55, 0.4, f._sparse_breed_ease()) \
		and f.stress <= lerpf(0.4, 0.55, f._sparse_breed_ease()) \
		and f.position.distance_squared_to(position) <= 9.0


# Logistic fecundity (#31): breeding is suppressed as the population approaches
# carrying capacity, so it asymptotes toward K smoothly instead of overshooting
# and then crashing on stress. Returns a 0..0.9 probability of skipping a
# courtship attempt this tick.
# Mate loyalty (#83): find the previous partner among neighbors if it's still
# adult, single, and ready — so bonded pairs reunite across spawns.
func _find_preferred_mate(neighbors: Array) -> Fish:
	if _mate_id == "":
		return null
	for n in neighbors:
		if not is_instance_valid(n) or not (n is Fish):
			continue
		var f: Fish = n
		if String(f.id) == _mate_id and _mate_candidate_available(f):
			return f
	return null


func _logistic_breed_suppress() -> float:
	if sim == null or not sim.has_method("fish_stocking_ratio"):
		return 0.0
	var r: float = sim.fish_stocking_ratio()
	return clampf((r - 0.6) / 0.4, 0.0, 0.9)


# Push a salient event into working memory. Cheap ring buffer; oldest entry is
# dropped when full. Used to bias goal selection and to seed mood changes.
func _confirm_region_hypothesis(outcome: String) -> void:
	var idx: int = _novelty_cell_index()
	if idx < 0:
		return
	FishMindScience.tick_hypothesis(self, idx, outcome)


func _novelty_cell_index() -> int:
	var w_nov: Node = _world_node()
	if w_nov == null:
		return -1
	var hw_n: float = float(w_nov.get("TANK_HALF_W") if w_nov.get("TANK_HALF_W") != null else 8.0)
	var hd_n: float = float(w_nov.get("TANK_HALF_D") if w_nov.get("TANK_HALF_D") != null else 4.0)
	var hh_n: float = float(w_nov.get("TANK_HEIGHT") if w_nov.get("TANK_HEIGHT") != null else 7.0)
	var rxn: float = clampf((position.x + hw_n) / (hw_n * 2.0), 0.0, 0.999)
	var ryn: float = clampf(position.y / hh_n, 0.0, 0.999)
	var rzn: float = clampf((position.z + hd_n) / (hd_n * 2.0), 0.0, 0.999)
	return int(rxn * NOVELTY_GRID) + int(ryn * NOVELTY_GRID) * NOVELTY_GRID \
			+ int(rzn * NOVELTY_GRID) * NOVELTY_GRID * NOVELTY_GRID


func remember(kind: String, pos: Vector3, ttl: float = 12.0) -> void:
	memory.append({"kind": kind, "pos": pos, "t": ttl})
	if memory.size() > MEMORY_MAX:
		memory.pop_front()
	if kind != "fed":
		FishLearnedMind.observe(self, kind, pos)
	match kind:
		"fed":
			_confirm_region_hypothesis("food")
			if familiarity > 0.25:
				FishMind.record_salient(self, "fed", "hand-fed near the glass", 0.45 + familiarity * 0.2, pos)
				_log_journal_event("fed near the glass", PackedStringArray(["fed"]))
		"startled":
			FishExperience.observe(self, "alarm", pos)
			_confirm_region_hypothesis("threat")
			FishMind.record_salient(self, "startled", "a sudden fright", 0.55 + spooked * 0.2, pos)
			_log_journal_event("startled by something sudden", PackedStringArray(["startle"]))
		"saw_player":
			if familiarity > 0.4:
				FishMind.record_salient(self, "player", "the keeper at the glass", 0.35, pos)
				_log_journal_event("noticed the keeper at the glass", PackedStringArray(["player"]))
		"bred":
			FishMind.record_salient(self, "bred", "spawned with a mate", 0.65, pos)
			_log_journal_event("spawned with a mate", PackedStringArray(["bond", "bred"]))


func _log_journal_event(text: String, tags: PackedStringArray = PackedStringArray()) -> void:
	if sim == null or not sim.has_method("append_fish_journal_entry"):
		return
	sim.append_fish_journal_entry(self, text, tags)


static func _blend_offspring_personality(a: Fish, b: Fish) -> Dictionary:
	var mid: Dictionary = {}
	for k in ["boldness", "curiosity", "sociability", "calm"]:
		var av: float = float(a.personality.get(k, 0.5)) if not a.personality.is_empty() else 0.5
		var bv: float = float(b.personality.get(k, 0.5)) if not b.personality.is_empty() else 0.5
		mid[k] = (av + bv) * 0.5
	return FishMindScience.inherit_disposition(a, mid)


# Most recent remembered event of a given kind that hasn't expired, or null.
func _recall(kind: String) -> Variant:
	for i in range(memory.size() - 1, -1, -1):
		var e: Dictionary = memory[i]
		if String(e.get("kind", "")) == kind and float(e.get("t", 0.0)) > 0.0:
			return e
	return null


func _mind_subsystem_fields_alive() -> bool:
	# Cross-module consciousness + daring-mind slots (mind_cycle, keeper_input, …).
	return _mind_workspace.size() >= 0 and _mind_self_model.size() >= 0 \
		and (not _workspace_ignited or _workspace_ignited) \
		and _thought_tick_cd >= 0.0 and _writeback_cd >= 0.0 \
		and _episodic_store.size() >= 0 and _episodic_retrieval_hint.size() >= 0 \
		and _self_summary.length() >= 0 and _mind_writeback_log.size() >= 0 \
		and _mind_snapshot_prev.size() >= 0 and _mind_timeline.size() >= 0 \
		and _td_eligibility_peak >= 0.0 and _last_boldness >= -1.0 \
		and _keeper_pending.size() >= 0 and _keeper_message_salience >= 0.0 \
		and _learned_words.size() >= 0 and _word_milestones.size() >= 0 \
		and _world_model.size() >= 0 and _prediction_error >= 0.0 \
		and _signal_state.size() >= 0 and _heard_signals.size() >= 0 and _tom_pred.size() >= 0 and _tom_alert.size() >= 0 \
		and _semantic_schemas.size() >= 0 \
		and _life_stance.length() >= 0 and _stance_drift_t >= 0.0 \
		and _active_plan.size() >= 0 and _bid_salience_mods.size() >= 0 \
		and _last_cog_op.size() >= 0 and _last_cog_validation.length() >= 0 \
		and _last_ws_encode_label.length() >= 0 and _last_stream_logged.length() >= 0 \
		and _felt_self.size() >= 0 \
		and _mend_trust >= 0.0 and (not _mend_pending or _mend_pending) \
		and _peak_stress_recent >= 0.0 and _longing_residue >= 0.0 \
		and _curiosity_about_keeper >= 0.0 and _convo.size() >= 0 and _dialogue_ring.size() >= 0 \
		and _keeper_model.size() >= 0 \
		and _aesthetic_hue >= 0.0 and _aesthetic_linger >= 0.0 and foraging_commitment >= 0.0


func _sleep_skips_mind_tick(dt: float) -> bool:
	# PERFORMANCE_UNTHROTTLED #8 — asleep fish skip mind ticks; dream/consolidation on a cadence.
	if not _asleep or _dreaming or _startle_remaining > 0.02:
		return false
	_sleep_mind_cd = maxf(0.0, _sleep_mind_cd - dt)
	if _sleep_mind_cd <= 0.0:
		_sleep_mind_cd = 0.85
		return false
	return true


# Maintain the unified inner-life state. Called once per brain tick BEFORE the
# behavior tiers so mood/curiosity/spooked/familiarity are fresh when the
# steering reads them. Returns nothing; mutates state in place. Throttle-safe:
# everything here is O(1) plus a small memory sweep.
static var life_profile: Dictionary = {}
var _life_profile_enabled: bool = OS.get_environment("SIM_PROFILE") == "1"
var _life_profile_stamp: int = 0

func _profile_life_stage(stage: String) -> void:
	if not _life_profile_enabled:
		return
	var now: int = Time.get_ticks_usec()
	var stats: Vector2i = life_profile.get(stage, Vector2i.ZERO)
	stats.x += now - _life_profile_stamp
	stats.y += 1
	life_profile[stage] = stats
	_life_profile_stamp = now


func _update_inner_life(dt: float, conspecifics_nearby: int, neighbors: Array = []) -> void:
	_music_mods_render_stamp = -1
	if _life_profile_enabled:
		_life_profile_stamp = Time.get_ticks_usec()
	assert(_mind_subsystem_fields_alive())
	var _ms: MindState = null
	var _brain_async: bool = MindBrainPool.enabled()
	if _brain_async:
		MindBrainPool.apply_pending(self)
	var _tick_snap: Dictionary = {}
	_profile_life_stage("state_capture")
	# Decay working memory with emotionally-weighted rates (#25).
	if not memory.is_empty():
		var i: int = 0
		while i < memory.size():
			var e: Dictionary = memory[i] as Dictionary
			var kind: String = str(e.get("kind", ""))
			var mult: float = FishMind.memory_decay_mult(kind)
			e["t"] = float(e.get("t", 0.0)) - dt * mult
			if float(e["t"]) > 0.0:
				i += 1
			else:
				var last_i: int = memory.size() - 1
				if i < last_i:
					memory[i] = memory[last_i]
				memory.resize(last_i)

	FishMind.tick_personality_conditioning(self, dt)
	FishMind.tick_home_confidence(self, dt)
	FishMind.tick_prediction_surprise(self, sim, dt)
	# 1D — emit our own signal + listen to neighbours BEFORE attention, so a heard
	# alarm/food/mate call can enter this cycle's workspace as a bid. (#14 ablatable)
	if MindAblation.enabled(MindAblation.SIGNALS):
		FishSignals.tick(self, dt)
		FishSignals.scan(self, neighbors)
	# META #10 — affect drifts toward the school's mood (excitement/calm spread).
	if MindAblation.enabled(MindAblation.CONTAGION):
		MindContagion.tick(self, neighbors, dt)
	_profile_life_stage("emotion_signals")
	var _mind_sleep_skip: bool = _sleep_skips_mind_tick(dt)
	var _mind_gate: Dictionary = _MindTickScript.advance(self, sim, dt)
	var _mind_dt: float = float(_mind_gate.get("mind_dt", dt))
	var _run_mind: bool = bool(_mind_gate.get("run", true)) and not _mind_sleep_skip
	# A gated/sleeping tick never stores a cognitive snapshot. Avoid copying
	# its workspace and self-model until a cycle will actually consume them.
	if _run_mind:
		# Gated ticks do not consume or commit a MindState. Build its detached
		# snapshot only for a real cycle, after any worker result is applied.
		_ms = MindChannel.for_cycle(self, is_guardian or fish_name != "" or familiarity > 0.4)
		_tick_snap = _ms.snapshot()
	if not _brain_async and _run_mind:
		_MindTickScript.on_mind_tick_start(self)
		MindCycle.begin_cycle(self, sim)
		_ms.episodic_retrieval_hint = _episodic_retrieval_hint.duplicate()
		MindCycle.run_attention_phase(self, sim, _ms, _mind_dt)
	_profile_life_stage("attention")
	if FeltSelfLayer.layer_enabled() and attention_focus == "boredom":
		FishVolition.willed_attention(self, "novelty")
	if _run_mind:
		MindDaring.tick(self, sim, _mind_dt, neighbors)
		MindConversation.tick(self, _mind_dt, sim)
		MindLexicon.try_pair_on_feed(self, sim)
	if _keeper_message_salience > 0.28:
		var keeper_text: String = str(_keeper_pending.get("keeper_text", ""))
		if keeper_text != "":
			MindLexicon.respond_to_known_word(self, keeper_text)
	if _workspace_ignited and attention_focus == "keeper_message":
		MindDebug.log_stream(self, FishMind.stream_tense_tag(self) + ": attended")
	MindDaring.self_authored_goal(self)
	FishMind.update_intention(self)
	_thought_cd = maxf(0.0, _thought_cd - dt)
	if _thought_cd <= 0.0 and _current_thought != "":
		_current_thought = ""
	if quirks.is_empty() and id != "":
		FishMind.seed_quirks(self)
	_patrol_heatmap_refresh_t -= dt
	if _patrol_heatmap_refresh_t <= 0.0 and _run_mind:
		_patrol_heatmap_refresh_t = 45.0
		FishMind.refresh_patrol_from_heatmap(self)

	# Spooked → vigilance → baseline (#34).
	if _startle_remaining > 0.0:
		spooked = maxf(spooked, clampf(0.55 + (1.0 - _trait("boldness")) * 0.45, 0.0, 1.0))
		vigilance = clampf(vigilance + dt * 0.5, 0.0, 1.0)
		# FISH_ALIVE #521 — startle opens the freeze→flee→hide→peek arc.
		if _fear_phase == FishAlive.FEAR_NONE:
			FishAlive.begin_fear_freeze(self, 0.18)
	spooked = maxf(0.0, spooked - dt * 0.12)

	# Reaction-shot + fidget timers.
	_reaction_remaining = maxf(0.0, _reaction_remaining - dt)
	_fidget_remaining = maxf(0.0, _fidget_remaining - dt)
	_fidget_cooldown = maxf(0.0, _fidget_cooldown - dt)
	_goal_pick_cooldown = maxf(0.0, _goal_pick_cooldown - dt)
	goal_timer = maxf(0.0, goal_timer - dt)
	_relief_pulse = maxf(0.0, _relief_pulse - dt * 1.5)
	_aim_remaining = maxf(0.0, _aim_remaining - dt)
	_double_take_remaining = maxf(0.0, _double_take_remaining - dt)

	# Curiosity builds when life is calm and uneventful; discharges when the
	# fish is actively investigating (interest set) or recently startled.
	var calm_now: bool = stress < 0.4 and _startle_remaining <= 0.0 and burst_remaining <= 0.0
	if calm_now and _interest_remaining <= 0.0:
		curiosity_drive = clampf(curiosity_drive + dt * (0.02 + _trait("curiosity") * 0.05), 0.0, 1.0)
	else:
		curiosity_drive = maxf(0.0, curiosity_drive - dt * 0.25)

	# Mood: a smoothed read of wellbeing. Satisfaction from full belly, calm,
	# company, oxygen; misery from hunger/stress/spook/isolation. Anchored
	# toward a personality baseline (bold + calm fish sit happier).
	var satisfaction: float = 0.0
	satisfaction += (0.5 - hunger) * 0.6
	satisfaction += (0.5 - stress) * 0.8
	satisfaction -= spooked * 0.6
	if conspecifics_nearby >= 2:
		satisfaction += 0.25
	elif maturity != MATURITY_FRY and schooling_strength > 0.4:
		satisfaction -= 0.25
	if sim != null and sim.get("dissolved_o2") != null:
		satisfaction += (float(sim.dissolved_o2) - 0.6) * 0.4
	var baseline: float = FishMind.mood_baseline(self)
	var mood_target: float = clampf(baseline + satisfaction, -1.0, 1.0)
	_profile_life_stage("goals")
	FishMind.tick_mood_disposition(self, dt, satisfaction)
	mood = lerpf(mood, mood_target, 1.0 - exp(-dt * 0.4))
	FishMind.tick_affect(self, dt)
	FishExperience.tick(self, dt)
	_tick_music_affect(dt)
	# Binding and the eventual channel commit must see the affect just felt,
	# rather than restoring the pre-tick snapshot over the music response.
	if _ms != null:
		_ms.mood = mood
		_ms.arousal = arousal
	if sim != null and sim.has_method("sim_day"):
		MakeItThere.apply_mood_weather(self, int(sim.sim_day()), dt)
	var enrich: float = FishMindScience.tank_enrichment(sim)
	var dl_guard: float = SimGate.daylight(sim, 1.0)
	# Dark-room guard (#36): at night, resting is correct; barren tanks still drift.
	if dl_guard < 0.28:
		if enrich < 0.32 and calm_now:
			curiosity_drive = clampf(curiosity_drive + dt * 0.012, 0.0, 0.45)
	elif calm_now and _interest_remaining <= 0.0 and enrich < 0.35 and curiosity_drive < 0.12:
		curiosity_drive = clampf(curiosity_drive + dt * 0.025, 0.0, 1.0)
	FishMindScience.tick_boredom_flow(self, enrich, dt)
	FishMindScience.tick_mate_grief(self, dt, _mate_is_alive())
	FishMindScience.tick_sleep_replay(self)
	FishMindScience.tick_prospective(self, dt)
	FishMindScience.tick_neuromodulators(self, dt, satisfaction, surprise)
	_profile_life_stage("affect")
	if _run_mind and not neighbors.is_empty() and MindAblation.enabled(MindAblation.THEORY_OF_MIND):
		FishMindScience.tick_theory_of_mind(self, neighbors)
		for n in neighbors:
			if n is Fish and MindConversation.session_active(n as Fish):
				MindConversation.overhear_nearby(self, n as Fish, dt)
	if familiarity >= FishMind.VOICED_FAMILIARITY and not _voiced_wake:
		_voiced_wake = true
		if sim != null and sim.has_method("notify_fish_voiced_wake"):
			sim.notify_fish_voiced_wake(self)
	if stress < 0.35 and spooked < 0.2:
		FishMindScience.reconsolidate_memory(self, "startled", true)

	# Chemistry relief/escalation. Compare this tick's chem stress to last.
	var chem_now: float = 0.0
	if sim != null and sim.get("water_chemistry") != null:
		var nh3c: float = float(sim.water_chemistry.ammonia)
		var no2c: float = float(sim.water_chemistry.nitrite)
		chem_now = maxf(clampf((nh3c - 0.25) / 0.75, 0.0, 1.0),
			clampf((no2c - 0.35) / 0.85, 0.0, 1.0))
	if _prev_chem_stress - chem_now > 0.04:
		_relief_pulse = 1.0   # water just got noticeably better → visible easing
	_prev_chem_stress = chem_now

	# Sleep architecture — NIGHT_WATCH §B (replaces binary on/off).
	if sim != null:
		NightWatch.tick_sleep(self, sim, dt)
		if not _asleep and not _dreaming:
			_dream_note_logged = false
		var dl_wake: float = SimGate.daylight(sim, 1.0)
		if dl_wake < 0.2:
			reset_morning_insight()
		if _night_watcher and dl_wake < 0.35:
			_interest_remaining = maxf(_interest_remaining, 0.15)


	# Leadership: a confident, high-ranking, mature fish drifts toward leading
	# its local school. A slow random walk lets the role change hands over time
	# so the same individual doesn't lead forever (organic, not rail-fixed).
	var lead_target: float = _trait("boldness") * 0.4 + rank_within_species * 0.4 \
		+ clampf(age / max_age_s, 0.0, 1.0) * 0.2
	lead_target += sin(age * 0.13 + float(get_instance_id() % 100)) * 0.12
	lead_score = lerpf(lead_score, clampf(lead_target, 0.0, 1.0), 1.0 - exp(-dt * 0.2))

	_profile_life_stage("social_memory")
	FishMind.tick_salient_decay(self, dt)
	if _run_mind:
		if _brain_async:
			MindCycle.run_bind_phase(self, sim, _ms, _mind_dt)
			_profile_life_stage("cognition_bind")
			MindCycle.run_encode_phase(self, _ms)
			_profile_life_stage("cognition_encode")
			MindCycle.tick_post_cycle(self, sim, _mind_dt)
			_profile_life_stage("cognition_post")
			_ms.capture_runtime_updates(self)
			MindBrainPool.queue_cognition(self, _ms, _mind_dt)
			_profile_life_stage("cognition_queue")
		else:
			CognitionKernel.run_bind_encode_learn(self, _ms, sim, _mind_dt)
		MindChannel.commit(self, _ms, true)
		MindCycle.store_snapshot(self, _tick_snap, _ms, true)
		_MindTickScript.on_mind_tick_end(self)
	_profile_life_stage("cognition")
	if _thought_stream != "":
		_thought_stream_age += dt
		if _thought_stream != _last_stream_logged:
			_last_stream_logged = _thought_stream
			MindDebug.log_stream(self, _thought_stream)


# Record a meal at the current position into both the bio counter and the
# spatial feed_heatmap. Called from every food-consumption site so the
# fish actually learns where it has eaten before. Costs a single int add
# and ~3 float ops — fine in the hot path.
func _trigger_mouth_gape() -> void:
	_mouth_gape = 1.0
	FishPhase2Pose.note_meal(self, 0.5)
	FishPoseRuntime.note_action_end(self, "chew", 0.45)


func _record_meal_at(pos: Vector3, weight: float = 1.0, food_subtype: int = -1) -> void:
	FishPhase2Pose.note_meal(self, weight)
	# #124: gape starts as the meal is taken (ahead of any delayed anim).
	_mouth_gape = maxf(_mouth_gape, clampf(0.55 + weight * 0.35, 0.55, 1.0))
	_trigger_mouth_gape()
	if bio.is_empty():
		bio["meals_eaten"] = 0
	bio["meals_eaten"] = int(bio.get("meals_eaten", 0)) + 1
	# Working memory + mood: a meal is a happy, salient event. Remember where
	# it happened so the fish can return to a proven spot when hungry again.
	remember("fed", pos, 14.0)
	FishLearnedMind.observe(self, "food" if food_subtype >= 0 else "graze", pos)
	mood = clampf(mood + 0.12 * weight, -1.0, 1.0)
	FishMind.nudge_arousal(self, 0.12 * weight)
	if food_subtype >= 0:
		FishExperience.observe(self, "food", pos)
		FishMind.record_food_preference(self, food_subtype, weight)
	var cell: int = FishMind.heatmap_cell_at(self, pos)
	if cell >= 0:
		FishMind.td_update_heatmap(self, cell, weight * 0.35)
	# Trust building: being fed while the player is watching teaches the fish
	# that the looming presence at the glass means food. This is the core of
	# "the tank knows you" — hand-fed fish learn to greet you.
	if _cached_glance_strength > 0.25:
		familiarity = clampf(familiarity + 0.03 * weight * (0.5 + _trait("boldness")), 0.0, 1.0)
	if feed_heatmap.size() == 0:
		return
	var w: Node = _world_node()
	if w == null:
		return
	# Tank-relative position. World exposes TANK_HALF_W / D / HEIGHT.
	var hw_v: Variant = w.get("TANK_HALF_W")
	var hd_v: Variant = w.get("TANK_HALF_D")
	var hh_v: Variant = w.get("TANK_HEIGHT")
	if hw_v == null or hd_v == null or hh_v == null:
		return
	var rx: float = clampf((pos.x + float(hw_v)) / (float(hw_v) * 2.0), 0.0, 0.999)
	var ry: float = clampf(pos.y / float(hh_v), 0.0, 0.999)
	var rz: float = clampf((pos.z + float(hd_v)) / (float(hd_v) * 2.0), 0.0, 0.999)
	var ix: int = int(rx * FEED_HEATMAP_SIZE)
	var iy: int = int(ry * FEED_HEATMAP_SIZE)
	var iz: int = int(rz * FEED_HEATMAP_SIZE)
	var idx: int = ix + iy * FEED_HEATMAP_SIZE + iz * FEED_HEATMAP_SIZE * FEED_HEATMAP_SIZE
	feed_heatmap[idx] = minf(1.0, feed_heatmap[idx] + 0.30 * weight)
	FishMind.note_heatmap_cell(self, idx, float(feed_heatmap[idx]))
	GlobalWorkspace.mark_bid_dirty(self, GlobalWorkspace.DIRTY_FEED)


# Sample the feed_heatmap at a given world position. Returns 0..1 — higher
# means "I've eaten here a lot." Cheap; nearest-neighbor lookup, no interp.
func _feed_memory_at(pos: Vector3) -> float:
	if feed_heatmap.size() == 0:
		return 0.0
	var w: Node = _world_node()
	if w == null:
		return 0.0
	var hw_v: Variant = w.get("TANK_HALF_W")
	var hd_v: Variant = w.get("TANK_HALF_D")
	var hh_v: Variant = w.get("TANK_HEIGHT")
	if hw_v == null or hd_v == null or hh_v == null:
		return 0.0
	var rx: float = clampf((pos.x + float(hw_v)) / (float(hw_v) * 2.0), 0.0, 0.999)
	var ry: float = clampf(pos.y / float(hh_v), 0.0, 0.999)
	var rz: float = clampf((pos.z + float(hd_v)) / (float(hd_v) * 2.0), 0.0, 0.999)
	var ix: int = int(rx * FEED_HEATMAP_SIZE)
	var iy: int = int(ry * FEED_HEATMAP_SIZE)
	var iz: int = int(rz * FEED_HEATMAP_SIZE)
	var idx: int = ix + iy * FEED_HEATMAP_SIZE + iz * FEED_HEATMAP_SIZE * FEED_HEATMAP_SIZE
	return feed_heatmap[idx]


# Render a one-line bio summary for the portal info panel. Format:
#   "Atlas the Bold · 23 meals · 4 offspring · 12m old"
# Returns "" if the fish has no name yet (very early in init).
func get_bio_summary() -> String:
	if fish_name == "":
		return ""
	var epithet: String = CreatureNaming.epithet_for_personality(
			personality, id if id != "" else fish_name)
	var title: String
	if epithet != "":
		title = "%s %s" % [fish_name, epithet]
	else:
		title = fish_name
	var meals: int = int(bio.get("meals_eaten", 0))
	var kids: int = int(bio.get("offspring", 0))
	var age_min: int = int(age / 60.0)
	var parts: PackedStringArray = PackedStringArray([title])
	if character_bio != "":
		parts.append(character_bio)
	var story_tag: String = _FishBackstoryScript.tagline(self)
	if story_tag != "":
		parts.append(story_tag)
	if character_bio == "" and is_guardian:
		parts.append(GuardianFish.offline_guardian_bio(self))
	if meals > 0:
		parts.append("%d %s" % [meals, "meal" if meals == 1 else "meals"])
	if kids > 0:
		parts.append("%d %s" % [kids, "child" if kids == 1 else "children"])
	if age_min > 0:
		parts.append("%dm old" % age_min)
	var dom: String = FishMind.dominance_hint(self)
	if dom != "":
		parts.append(dom)
	return " · ".join(parts)

# Burst mode: when fleeing or chasing food, fish can momentarily exceed
# max_speed by burst_multiplier. Drains energy faster.
var burst_remaining: float = 0.0
# LIVING_MOTION §B — propagating manoeuvre scalar (school/shoal only).
var motion_agitation: float = 0.0
var motion_agitation_snap: float = 0.0
var motion_turn_intent: Vector3 = Vector3.ZERO
var motion_refractory: float = 0.0
var motion_freeze_t: float = 0.0
var motion_stamina: float = 1.0
var motion_lead_boost: float = 0.0
var school_id: int = -1
var _steer_carry: Vector3 = Vector3.ZERO
var _shuffle_hop_t: float = 0.0
var _cruise_wp_angle: float = 0.0
var _gait_amp_bias: float = 1.0
var _motion_glide_bias: float = 0.5
var _curiosity_return_t: float = 0.0
var _prev_burst_snap: float = 0.0
var _idle_glance_t: float = 0.0
var _drive_soa_integrated: bool = false
# Flips to true while in MALE courtship display - drives the renderer to
# flare the tail wag and over-bank into the S-curve dance. Cleared
# automatically when courtship ends or the fish moves out of display
# range.
var _courtship_flare: bool = false
# FISH LIFE (scripts/fish_life_bouts.gd): per-fish speed bouts, turn inertia,
# livebearer pursuit + sigmoid display, idle pecking. State here, logic there.
# (Read and written from fish_life_bouts.gd, hence the targeted ignores.)
@warning_ignore("unused_private_class_variable")
var _bout_kind: int = 0
@warning_ignore("unused_private_class_variable")
var _bout_interrupted: bool = false
@warning_ignore("unused_private_class_variable")
var _bout_t: float = 0.0
@warning_ignore("unused_private_class_variable")
var _bout_level: float = 1.0
@warning_ignore("unused_private_class_variable")
var _bout_env: float = 1.0
@warning_ignore("unused_private_class_variable")
var _bout_yaw: float = 0.0
@warning_ignore("unused_private_class_variable")
var _bout_clock: float = 0.0
@warning_ignore("unused_private_class_variable")
var _bout_w: Vector4 = Vector4.ZERO      # personal rhythm freqs + phases; x==0 unseeded
@warning_ignore("unused_private_class_variable")
var _cruise_mult: float = 1.0
@warning_ignore("unused_private_class_variable")
var _turn_rate_state: float = 0.0
@warning_ignore("unused_private_class_variable")
var _turn_axis_state: Vector3 = Vector3.UP
@warning_ignore("unused_private_class_variable")
var _lb_target: Fish = null
@warning_ignore("unused_private_class_variable")
var _lb_follow_t: float = 0.0
@warning_ignore("unused_private_class_variable")
var _lb_cool: float = 0.0
@warning_ignore("unused_private_class_variable")
var _lb_display_t: float = 0.0
@warning_ignore("unused_private_class_variable")
var _lb_display_cool: float = 0.0
@warning_ignore("unused_private_class_variable")
var _lb_side: float = 1.0
@warning_ignore("unused_private_class_variable")
var _lb_sigmoid: float = 0.0
@warning_ignore("unused_private_class_variable")
var _lb_quiver: float = 0.0
@warning_ignore("unused_private_class_variable")
var _peck_rate: float = -1.0             # genome "peck_rate"; <0 = species table
@warning_ignore("unused_private_class_variable")
var _peck_state: int = 0                 # 0 idle, 1 approach, 2 pecking
@warning_ignore("unused_private_class_variable")
var _peck_t: float = 0.0
@warning_ignore("unused_private_class_variable")
var _peck_cool: float = 0.0
@warning_ignore("unused_private_class_variable")
var _peck_timeout: float = 0.0
@warning_ignore("unused_private_class_variable")
var _peck_point: Vector3 = Vector3.ZERO
@warning_ignore("unused_private_class_variable")
var _peck_normal: Vector3 = Vector3.ZERO   # surface normal at contact (Holistic #089)
@warning_ignore("unused_private_class_variable")
var _peck_kind: int = 0                   # 0 none, 1 film, 2 plant, 3 glass
@warning_ignore("unused_private_class_variable")
var _peck_plant: Variant = null           # Plant ref while pecking a blade
@warning_ignore("unused_private_class_variable")
var _peck_phase: float = 0.0
# Sync pulse window — true only during the final pre-spawn beats. Both
# fish puff up + flare in unison so the moment the eggs drop reads as
# its own visual event (rather than ambient swimming → eggs appearing).
var _courtship_sync: bool = false
# Independent phase for courtship body pulses so the "puff up" shimmer
# isn't locked to the swim-tail wag rhythm.
var _courtship_pulse_phase: float = 0.0
# Courtship intensity ramp (0.0 → 1.0 over COURT_DURATION). Drives the
# gradual ramping of S-curve dance amplitude, fin flare, and color
# saturation boost so the courtship BUILDS to a flash at the spawn moment
# rather than being an on/off display.
var _courtship_intensity: float = 0.0
# Pheromone trail: GPUParticles3D that trails a receptive female to
# visually signal she's in heat. Created on demand, freed when she's
# no longer receptive.
var _pheromone_trail: GPUParticles3D = null
var _belly_flash: float = 0.0
var _mouth_gape: float = 0.0
# Aerial respiration: cories + loaches periodically dart to the surface to
# gulp atmospheric air, then sink back to the substrate. Real Walstad
# behavior - it's a stress signal in healthy tanks but routine in any
# armored catfish. Counts down between trips, becomes negative during a
# trip (the negative value drives the upward bias).
var _aerial_timer: float = -1.0
var _aerial_target_y: float = 0.0
var _aerial_return_y: float = INF
# Substrate sifting: "shuffle" species (cory, loach) periodically tilt
# nose-down at the substrate and stay put for a couple of seconds, working
# their barbels through the mulm. Real Walstad behavior - the alternative
# is constant scuttling, which looks unrealistic at rest. Counts down
# between sift events; while > 0 the fish almost stops and applies a
# downward pitch tilt.
var _sift_timer: float = 0.0
var _sift_cooldown: float = 0.0
var _sift_puff_cd: float = 0.0
var _glitter_heading: Vector3 = Vector3.ZERO
var _glitter_cd: float = 0.0
# Startle: one fish triggering a burst can cause its school-mates to
# panic in the SAME direction (classic predator-evasion behavior).
# When _startle_remaining > 0, the dart heading is forced to match the
# group's startle vector.
var _startle_remaining: float = 0.0
var _startle_was: float = 0.0
var _fry_play_chase: bool = false
var _startle_heading: Vector3 = Vector3.ZERO
# VISUAL_TRUTH #254 — puffer threat inflation (scale-only, no new geometry).
const PUFF_THREAT_DURATION_S: float = 3.0
const PUFF_THREAT_PEAK_SCALE: float = 1.35
const PUFF_THREAT_RISE_S: float = 0.42
var _puff_timer: float = 0.0

# Size growth from feeding. Well-fed adults slowly grow above their starting
# size; chronically hungry ones shrink. effective_size() is the property
# used for size-based predation (bigger fish hunt smaller ones).
var growth_factor: float = 1.0
var max_growth: float = 1.4     # apex species (betta) override higher (~2.0)
var size_potential: float = 1.0
var jaw_claw_size: float = 0.0

# Visible phenotypes - heritable traits affecting body proportions + pattern.
# Drift over generations and create lineages that look distinct.
var fin_length_factor: float = 1.0   # multiplier on tail / dorsal / anal fin extent (0.6-1.6)
var body_elongation: float = 1.0     # body length stretch factor (0.85-1.15)
var body_depth_factor: float = 1.0   # body height stretch factor (0.7-1.4) - puffer vs minnow
var head_proportion: float = 1.0     # head size relative to body (0.7-1.3)
var dorsal_height_factor: float = 1.0  # dorsal fin height multiplier (0.6-1.6)
var tail_fork_depth: float = 1.0     # how spread the top/bottom prongs are (0.5-1.5)
# Number of discrete lateral motifs _paint_lateral_pattern() knows how to draw.
# Anything outside 0..PATTERN_TYPE_COUNT-1 falls through to solid, so raising
# this is save-compatible in both directions.
const PATTERN_TYPE_COUNT: int = 15
var pattern_type: int = 1            # 0=solid, 1=lateral stripe, 2=spots, 3=vertical bars,
									 # 4=two-tone band, 5=rear wedge, 6=reticulation, 7=blotch,
									 # 8=head-band, 9=ocellated, 10=lateral line,
									 # 11=rosette, 12=chevron, 13=countershaded,
									 # 14=constellation speckle
var color_dot_count: int = 0         # extra accent dots (0-4)
# Continuous pattern modulators (heritable). The discrete pattern_type picks the
# macro layout; these floats reshape it so each lineage reads as a unique face:
#   scale     = size of each pattern element (spot / bar / dash)
#   intensity = boldness / thickness of the marking
#   density   = how many repeated elements (spot rows, reticulation rows, bars)
#   coverage  = fraction of the body length the pattern spans (head -> tail)
#   contrast  = how dark / crisp the marking edges read
# A secondary motif (pattern_type_b, blended at pattern_blend) can overlay the
# primary so e.g. stripes + faint spots co-exist. Defaults reproduce the old look.
var pattern_scale: float = 0.5
var pattern_intensity: float = 0.5
var pattern_density: float = 0.5
var pattern_coverage: float = 1.0
var pattern_contrast: float = 0.5
var pattern_type_b: int = -1         # -1 = no secondary motif
var pattern_blend: float = 0.0       # 0..1 strength of the secondary motif
var metallic_scales: bool = false    # hatchetfish / silver flash — metallic shader finish
var eye_iris: String = ""            # VISUAL_TRUTH #212: gold / red / silver iris ring
# Ornamentation flags / factors (heritable; render-only beyond the breather).
var bar_edged: bool = false          # crisp dark-edged vertical bars (clownfish/angelfish)
var eye_spot: bool = false           # caudal ocellus near the tail base
var ventral_feelers: bool = false    # gourami pelvic feeler threads
var finnage: float = 1.0             # fin elaboration multiplier (>1 = flowing veil, betta)
var labyrinth_breather: bool = false # anabantid periodic surface-gulp mannerism
# Lifetime breed count - successful breeders are slightly more attractive.
var breed_count: int = 0


func effective_size() -> float:
	return adult_voxel_scale * _maturity_scale() * growth_factor

# Velocity has two parts: target (set by tick at 10Hz) and current (smoothed
# at render rate in _process). This keeps motion smooth even though the
# brain ticks slowly.
var target_velocity: Vector3 = Vector3.ZERO

# Animation + transform pivots.
#   _bank_pivot wraps the body and rotates around its local Z (forward axis)
#   to roll/bank into turns.
#   _tail_pivot wags side-to-side.
#   _body_mid_pivot counter-wags.
var _bank_pivot: Node3D = null
var _tail_pivot: Node3D = null
var _body_mid_pivot: Node3D = null
var _head_pivot: Node3D = null
var _dorsal_pivot: Node3D = null
var _dorsal2_pivot: Node3D = null
var _adipose_pivot: Node3D = null
var _pec_left_pivot: Node3D = null
var _pec_right_pivot: Node3D = null
var _anal_pivot: Node3D = null
# CREATURE_MOTION_700 #379: pelvic fins (and gourami feelers on the same pivots).
var _pelvic_left_pivot: Node3D = null
var _pelvic_right_pivot: Node3D = null
var _pelvic_phase: float = 0.0
var _dorsal_flick_t: float = 0.0
var _cough_after_t: float = 0.0
var _breath_girth: float = 1.0
var _collision_squash: float = 0.0
var _balance_noise_t: float = 0.0
var _balance_roll: float = 0.0
# Follow-through chains (#223, #227, #228). Each entry is
# { "pivots": Array[Node3D], "chain": MotionChain, "axis": int } where
# axis 0=X (pitch), 1=Y (yaw), 2=Z (roll).
var _soft_chains: Array = []
# CREATURE_MOTION_700 #297: each eye on its own pivot so gaze can move them
# without yawing the whole head. MotionGaze (#53) drives the angles.
var _eye_left_pivot: Node3D = null
var _eye_right_pivot: Node3D = null
var _built_eye: float = 0.12
var _built_body_h: float = 0.5
var _motion_gaze: MotionGaze = null
# #303 / #305: opercula flap with breath; the jaw opens for gape/yawn/cough
# instead of scaling the whole head.
var _operculum_left: Node3D = null
var _operculum_right: Node3D = null
var _jaw_pivot: Node3D = null
var _swim_phase: float = 0.0
var _motor_phase: float = 0.0
var _pec_phase: float = 0.0
var _gill_phase: float = 0.0
var _fin_tail_activity: float = 0.8
var _fin_effort_cache: Dictionary = {}
var _music_kick_pulse: float = 0.0
var _music_snare_flick: float = 0.0
var _music_trail_ghost: float = 0.0
var _music_eye_flash: float = 0.0
# Per-fish wag-frequency jitter — ±12% multiplier on every species' wag_freq
# so a tight school doesn't all tail-flick in lockstep. Combined with the
# already-random _swim_phase initial offset, this keeps phase relationships
# drifting continuously rather than holding fixed offsets.
var _wag_freq_jitter: float = 1.0
# #353: ±10% individual tempo on the stroke clock (kept separate from cruise pace).
var _tempo_personality: float = 1.0
# Tight schoolers share tail-wag phase within ±0.1 rad of the tank pulse.
# Fry-dart trail emitter cadence. Only used when maturity == MATURITY_FRY and
# the fry is currently in a dart burst (burst_remaining > 0). The trail
# afterimages are world-positioned so the smear visibly trails the fry
# rather than dragging behind in body-local space.
var _fry_trail_timer: float = 0.0
var _fry_smear_count: int = 0
var _belly_flash_cd: float = 0.0
var _last_belly_flash_push: float = -1.0
var _fauna_color_t: float = 0.0
# All whole-body color changes share one continuous state and one writer.
var _pigment_state: Vector4 = Vector4.ZERO
var _pigment_flush: float = 0.0
var _pigment_written: Vector4 = Vector4(-1.0, -1.0, -1.0, -1.0)
var _pigment_flush_written: float = -1.0
var _individual_color_variation: Vector3 = Vector3(0.0, 1.0, 1.0)
var _individual_color_ready: bool = false
var _last_yaw: float = 0.0
var _motion_transform_warned: bool = false
var _bank: float = 0.0
# Eye-saccade state. Drives a brief micro-yaw on _head_pivot when the
# fish is at rest. Tick-counted timer + a decaying target angle so the
# twitch reads as a "glance" rather than a sustained head-turn. Each
# fish's saccade is independently timed so the school doesn't twitch
# in sync.
var _saccade_t: float = 0.0
var _saccade_target: float = 0.0
# Wander refresh: periodically rotate heading_offset to a new random
# direction so the fish explores different patrol paths around its home.
# Without this, solo/low-schooling fish (betta, angelfish) repeat the
# same tight orbit forever because heading_offset is set once at _ready.
var _wander_refresh_timer: float = 0.0
# Home-drift timer: bottom-dwellers and solo fish periodically shift their
# home_x/home_z within the tank so they roam new territory. Real kuhli
# loaches explore the entire bottom over hours; bettas patrol different
# corners. Timer counts down, refreshes to a random interval.
var _home_drift_timer: float = 0.0
var _home_y_drift_timer: float = 12.0

# Heading + speed motion model (separates direction from magnitude). Real
# fish accelerate forward via tail thrust and steer via slow heading changes,
# they can't slide sideways. This gives us proper momentum + turn-radius.
var heading: Vector3 = Vector3.FORWARD  # unit vector, faces -Z initially
var speed: float = 0.0
var max_turn_rate: float = 2.6   # radians/sec - how fast the fish can yaw
var _hesitation_turn_mult: float = 1.0  # bounded transient turn damping (MindDaring)
var linear_accel: float = 2.5    # units/sec^2 - how fast speed changes
var _hydro_profile: Dictionary = {}
var _hover_depth: float = 0.0
var _buoy_bob_t: float = 0.0
var _breath_y_offset: float = 0.0
var _spawn_settle_remaining: float = 0.0
var _spawn_settle_duration: float = FishSpawnSettle.FRESH_DURATION
var _spawn_heading_supplied: bool = false
var _spawn_depth_target_y: float = INF
var _brake_pose: float = 0.0
var _station_keep: float = 0.0
var _surface_wake_t: float = 0.0
var _pigment_stamp_t: float = 0.0
var _pigment_bloom_t: float = 0.0
var _biolum_wake_t: float = 0.0
var _silver_flash: float = 0.0
var _turn_lean: float = 0.0
# Phase 2 body (CREATURE_MOTION_700 Part II). Springs give the caudal its
# lag and ring-out, the bank and pitch their overshoot; the rest positions
# let the spine pass chain the sibling pivots into one continuous body.
# Stiff enough not to amplify fast beats: about 7% gain at 3 Hz.
var _caudal_spring: MotionSpring = MotionSpring.new(6.0, 0.55, 0.0)
var _bank_spring: MotionSpring = MotionSpring.for_tissue("bank")
var _pitch_spring: MotionSpring = MotionSpring.new(1.2, 0.6, 0.0)
var _dorsal_lag: MotionSpring = MotionSpring.for_tissue("fin")
var _mid_rest_z: float = 0.0
var _tail_rest_z: float = 0.0
var _head_rest_pos: Vector3 = Vector3.ZERO
var _tail_nick_scale: float = 1.0
var _prev_pose_speed: float = 0.0
var _pose_t: float = 0.0
var _pec_drag: float = 0.0
var _beat_mood_mult: float = 1.0
var _spark_tail: float = 1.0
var _spark_fins: float = 1.0
var _spark_still: float = 0.0
# Visible tail phase = _motor_phase - π/2 + this. Starts at π/2 so a fresh fish
# keeps its spawn phase, then eases to a whole cycle; dancing pushes it away.
var _visual_phase_offset: float = PI * 0.5
var _last_motor_rate: float = 0.0
var _bump_yaw: float = 0.0                   # visual yaw easing out a wall redirect
var _wall_bump_t: float = 0.0
const WALL_BUMP_S: float = 0.3
var _posture_roll: float = 0.0               # cleaning / sleep roll added to the bank
# BankPivot.scale = _body_proportions * _display_scale * _affect_scale.
var _body_proportions: Vector3 = Vector3.ONE  # elongation / depth / width genes
var _display_scale: Vector3 = Vector3.ONE     # courtship puff
var _affect_scale: Vector3 = Vector3.ONE      # keeper-answer body cue (tweened)
var _body_mid_rest_scale: Vector3 = Vector3.ONE  # gravid bulge
var _home_loop_angle: float = 0.0
var _last_yaw_rate: float = 0.0
var _motion_target_spd: float = 0.0

# Death animation state. When a die event fires (old age / starvation), we
# don't queue_free immediately — we set _dying so the fish drifts sideways,
# tilts onto its flank, sinks, and fades over DEATH_DURATION before the
# sim_driver actually frees it and drops the mulm waste particle. Predator
# kills bypass this (the kill_prey event still frees instantly so it reads
# as eaten rather than dying of natural causes).
var _dying: bool = false
var _dying_timer: float = 0.0
# Wall-clock stamp when the fish entered dying state. Safety net for
# "stuck dying forever" — if real-world time since this exceeds
# DEATH_WALL_CLOCK_MAX, force queue_free regardless of _dying_timer.
# Covers cases where dt gets starved (time_scale flicker, _process gate
# misfire) or repeated save/load resets keep the timer alive.
var _dying_wall_start_unix: int = 0
const DEATH_WALL_CLOCK_MAX: int = 12
const DEATH_DURATION: float = 3.5

# Cached voxel handles (MultiMesh instances). Built once at the end of
# _build_body() and reused by aging tint, maturity color, courtship color
# boost, and restoration.
var _cached_meshes: Array = []
var _fry_glint_handle: VoxelBatch.Handle = null
var _spawn_variation_applied: bool = false
var _voxel_builder: FaunaVoxelBuilder = null

# ---- Refs ----
var sim: Node = null

# ---- Save/load ----
# Stable cross-session id minted by SimDriver. Used to resolve partner / target
# refs after a load. Empty string means "not yet assigned" — first save will
# fill it.
var id: String = ""
# Cached original genome dict that was passed to init_genome. We re-apply this
# on restore so dimorphic transformations + body_shape derivations run again
# from the same starting point (saving the post-transformation fields and
# replaying init_genome on them would double-transform).
var _saved_genome: Dictionary = {}


# Public accessor for the cached genome dict. SpeciesLibrary reads this on
# registration to record discoveries; we return a deep copy so the library
# can serialise it without our mutations leaking back in.
func get_saved_genome() -> Dictionary:
	return _saved_genome.duplicate(true)


func _behavior_rng() -> RandomNumberGenerator:
	return MindRng.for_fish(self, SimRngScript.STREAM_BEHAVIOR)


func _genetics_rng() -> RandomNumberGenerator:
	return MindRng.for_fish(self, SimRngScript.STREAM_GENETICS)


func apply_spawn_variation(rng: RandomNumberGenerator = null) -> void:
	if _spawn_variation_applied:
		return
	var r: RandomNumberGenerator = rng if rng != null else _behavior_rng()
	heading_offset = Vector3(
		r.randf_range(-0.5, 0.5),
		0.0,
		r.randf_range(-0.5, 0.5),
	)
	_swim_phase = r.randf() * TAU
	_motor_phase = _swim_phase
	_pec_phase = _swim_phase
	_pelvic_phase = _swim_phase + PI * 0.25
	_gill_phase = _swim_phase
	# #383: unique phase/pose seed so neighbours don't twin.
	_wag_freq_jitter = r.randf_range(0.88, 1.12)
	_motor_phase = wrapf(_motor_phase + r.randf() * TAU, 0.0, TAU * 100.0)
	_swim_phase = _motor_phase - PI * 0.5
	_visual_phase_offset = r.randf_range(-0.35, 0.35)
	_gait_amp_bias = r.randf_range(0.82, 1.18)
	_motion_glide_bias = r.randf_range(0.35, 0.72)
	# Retired school-pulse offset draw (kept for seed stability) + #353 tempo.
	r.randf_range(-0.1, 0.1)
	_tempo_personality = r.randf_range(0.90, 1.10)
	_home_loop_angle = r.randf() * TAU
	if not _spawn_heading_supplied:
		var theta: float = r.randf() * TAU
		heading = Vector3(sin(theta), 0.0, -cos(theta))
	else:
		heading = _safe_normalize(heading)
	heading.y = 0.0
	heading = _safe_normalize(heading)
	_breath_phase = r.randf()
	_buoy_bob_t = r.randf() * TAU
	heading_offset.y = 0.0
	_last_yaw = atan2(heading.x, -heading.z)
	_decay_throttle_t = r.randf() * DECAY_THROTTLE_PERIOD
	_life_jitter = r.randf_range(-0.12, 0.15)
	_growth_variance = r.randf_range(0.86, 1.14)
	_home_y_drift_timer = r.randf_range(8.0, 24.0)
	_spawn_variation_applied = true
	_begin_spawn_settle(FishSpawnSettle.FRY_DURATION \
		if maturity == MATURITY_FRY and is_finite(_spawn_depth_target_y) \
		else FishSpawnSettle.FRESH_DURATION)
	_reset_facing_from_direction(heading)


func set_spawn_heading(direction: Vector3) -> void:
	if not direction.is_finite() or direction.length_squared() < 1e-6:
		return
	heading = direction.normalized()
	_spawn_heading_supplied = true


func begin_fry_spawn(mother_depth: float, mother_heading: Vector3 = Vector3.ZERO) -> void:
	if is_finite(mother_depth):
		home_y = mother_depth
		_hover_depth = mother_depth
	if mother_heading.is_finite() and mother_heading.length_squared() > 1e-6:
		set_spawn_heading(mother_heading)
		target_velocity = heading * max_speed * 0.22
	_spawn_depth_target_y = preferred_y
	_begin_spawn_settle(FishSpawnSettle.FRY_DURATION)


func _begin_spawn_settle(duration: float) -> void:
	_spawn_settle_duration = clampf(duration, 0.05, FishSpawnSettle.FRESH_DURATION)
	_spawn_settle_remaining = _spawn_settle_duration
	if is_finite(global_position.y):
		_hover_depth = global_position.y
	_breath_y_offset = sin(_breath_phase * TAU) * _breath_amplitude()
	if heading.is_finite():
		heading.y = 0.0
		heading = _safe_normalize(heading)
	heading_offset.y = 0.0
	if heading.length_squared() > 1e-6:
		target_velocity = heading.normalized() * max_speed * 0.32


func spawn_settle_factor() -> float:
	return FishSpawnSettle.factor(_spawn_settle_remaining, _spawn_settle_duration)


var _mind_resave_on_enter: bool = false


func _enter_tree() -> void:
	if _mind_resave_on_enter:
		# Reparenting releases transient dirty flags. The destination's next
		# delta save must still contain the transferred fish's complete mind.
		MindDirtySave.mark_all_mind(self)
		_mind_resave_on_enter = false


func _exit_tree() -> void:
	_MindCacheRegistryScript.release_fish(self)
	_mind_resave_on_enter = true


func _ready() -> void:
	if id != "":
		apply_spawn_variation()
	if not _spawn_variation_applied:
		speed = 0.0

	_food_glow = OmniLight3D.new()
	_food_glow.light_color = Color.WHITE
	_food_glow.light_energy = 0.0
	_food_glow.omni_range = 1.8
	_food_glow.omni_attenuation = 2.0
	add_child(_food_glow)

	# Cache the AIDirector autoload ref ONCE at ready so every per-tick
	# AI sample (intent drift, mood) skips a get_node_or_null lookup.
	# Previously this was ~3 lookups per tick per fish × 10 Hz × 30 fish
	# = ~900 autoload lookups/sec. Cached, it's ~0.
	if is_inside_tree():
		_ai_director_cached = AppServices.ai_director()
	# Decay throttle: stagger so all fish don't decay on the same tick.
	if not _spawn_variation_applied:
		_decay_throttle_t = 0.0


# ---- Setup ----

# Memoised autoload handles. These are resolved once per run and shared by
# every Fish — the per-instance `get_node_or_null("/root/...")` calls they
# replace ran inside the per-fish tick and the motion substep, so with a
# stocked tank the engine was doing thousands of scene-path resolutions a
# second to reach two nodes that never move.
static var _tank_cfg_cache: Node = null
static var _music_ctx_cache: Node = null


static func _autoload(cached: Node, node_name: String) -> Node:
	if cached != null and is_instance_valid(cached):
		return cached
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		return (ml as SceneTree).root.get_node_or_null(node_name)
	return null


static func tank_cfg() -> Node:
	_tank_cfg_cache = _autoload(_tank_cfg_cache, "TankConfig")
	return _tank_cfg_cache


static func music_ctx() -> Node:
	_music_ctx_cache = _autoload(_music_ctx_cache, "MusicContext")
	return _music_ctx_cache


static func reset_autoload_cache_for_test() -> void:
	_tank_cfg_cache = null
	_music_ctx_cache = null


# Coerce a genome color value to a Color regardless of how it arrived. Breeding
# produces Colors, save/load round-trips through Arrays, but a genome that has
# passed through JSON.stringify comes back with colors as the string "(r, g, b, a)"
# — assigning that straight to a typed Color field throws "Invalid color name"
# on every hatch and floods the remote debugger. This accepts Color, [r,g,b,a],
# or that stringified form and falls back cleanly.
static func _coerce_color(v: Variant, fallback: Color) -> Color:
	if v is Color:
		return v
	if v is Array and (v as Array).size() >= 3:
		var arr: Array = v
		var aa: float = float(arr[3]) if arr.size() >= 4 else 1.0
		return Color(float(arr[0]), float(arr[1]), float(arr[2]), aa)
	if v is String:
		var s: String = (v as String).strip_edges()
		if s.begins_with("(") and s.ends_with(")"):
			var parts: PackedStringArray = s.substr(1, s.length() - 2).split(",")
			if parts.size() >= 3:
				var sa: float = parts[3].to_float() if parts.size() >= 4 else 1.0
				return Color(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), sa)
		if Color.html_is_valid(s):
			return Color.html(s)
	return fallback


func init_genome(genome: Dictionary) -> void:
	# Cache the genome that built this fish so we can replay init_genome on
	# load. We duplicate(true) so later mutation by the caller doesn't reach
	# back into our cached copy.
	_saved_genome = genome.duplicate(true)
	if not _saved_genome.has("organism_type"):
		_saved_genome["organism_type"] = "fish"
	# mixed_morphs (reef tank): each individual rolls a fresh tropical
	# colour + body + pattern + tail combo at spawn so a single species
	# entry produces a school that reads as a mixed reef community
	# (clownfish, tang, chromis, anthias, etc.). Applied BEFORE color
	# extraction so the rolled values land in the genome dict that the
	# rest of init_genome reads from.
	if genome.get("mixed_morphs", false):
		_apply_mixed_morph_jitter(genome)
		# Re-cache after jitter so the post-jitter genome (specific colour /
		# body roll for THIS fish) is what we replay on restore.
		_saved_genome = genome.duplicate(true)
	species = genome.get("species", species)
	subspecies_id = String(genome.get("subspecies_id", species))
	if subspecies_id == "":
		subspecies_id = species
	base_color = _coerce_color(genome.get("base_color", base_color), base_color)
	if not _individual_color_ready:
		_individual_color_variation = Vector3(_behavior_rng().randf_range(-0.07, 0.07),
			_behavior_rng().randf_range(0.94, 1.08), _behavior_rng().randf_range(0.92, 1.06))
		_individual_color_ready = true
	var hue_variation: float = clampf(float(genome.get("hue_variation", 0.07)), 0.0, 0.07)
	var hue_weight: float = hue_variation / 0.07
	base_color = Color.from_hsv(
		clampf(base_color.h + _individual_color_variation.x * hue_weight, 0.0, 1.0),
		clampf(base_color.s * _individual_color_variation.y, 0.0, 1.0),
		clampf(base_color.v * _individual_color_variation.z, 0.0, 1.0))
	var ident: String = id if id != "" else String(genome.get("id", str(get_instance_id())))
	var ident_h: int = ident.hash() & 0x7FFFFFFF
	if genome.has("founder_hue"):
		var kept: float = float(genome.get("founder_hue"))
		base_color.h = lerpf(base_color.h, kept, 0.28)
	var hue_j: float = (float(ident_h % 1000) / 1000.0 - 0.5) * (8.0 / 360.0)
	var val_j: float = (float((ident_h * 13) % 1000) / 1000.0 - 0.5) * 0.10
	base_color = Color.from_hsv(fposmod(base_color.h + hue_j * hue_weight, 1.0), base_color.s,
		clampf(base_color.v * (1.0 + val_j), 0.0, 1.0))
	accent_color = _coerce_color(genome.get("accent_color", accent_color), accent_color)
	if genome.has("tail_color"):
		tail_color = _coerce_color(genome["tail_color"], tail_color)
		_tail_color_set = true
	if genome.has("marking_color"):
		marking_color = _coerce_color(genome["marking_color"], marking_color)
		_marking_color_set = true
	if genome.has("head_color"):
		head_color = _coerce_color(genome["head_color"], head_color)
		_head_color_set = true
	caudal_stripes = bool(genome.get("caudal_stripes", false))
	if genome.has("female_color"):
		female_color = _coerce_color(genome["female_color"], female_color)
		_female_color_set = true
	if genome.has("female_tail_color"):
		female_tail_color = _coerce_color(genome["female_tail_color"], female_tail_color)
		_female_tail_color_set = true
	gravid_spot = bool(genome.get("gravid_spot", false))
	saltation = String(genome.get("saltation", ""))
	adult_voxel_scale = genome.get("adult_voxel_scale", adult_voxel_scale)
	max_age_s = genome.get("max_age_s", max_age_s)
	if int(genome.get("lifespan_v", 1)) < LIFESPAN_VERSION:
		max_age_s *= LIFESPAN_SCALE
		_saved_genome["max_age_s"] = max_age_s
		_saved_genome["lifespan_v"] = LIFESPAN_VERSION
	max_speed = genome.get("max_speed", max_speed)
	schooling_strength = genome.get("schooling_strength", schooling_strength)
	separation_radius = genome.get("separation_radius", separation_radius)
	herbivory = genome.get("herbivory", herbivory)
	fecundity = genome.get("fecundity", fecundity)
	clutch_size = genome.get("clutch_size", clutch_size)
	preferred_y = genome.get("preferred_y", preferred_y)
	_peck_rate = float(genome.get("peck_rate", _peck_rate))
	sex = genome.get("sex", _behavior_rng().randi() % 2)
	# Keep a rolled sex, or the fish is re-rolled (new colours, new fins) on load.
	_saved_genome["sex"] = sex
	generation = genome.get("generation", 0)
	
	fish_name = genome.get("fish_name", "")
	if fish_name == "":
		if genome.has("_display_name"):
			fish_name = String(genome["_display_name"])
		else:
			# AIDirector pulls from the same offline pool when Ollama is
			# off or unreachable, so this works in every mode. Gate on
			# is_inside_tree so a fish constructed before being attached
			# (rare) cleanly falls back to offline.
			var ai: Node = null
			if is_inside_tree():
				ai = AppServices.ai_director()
			var picked: Dictionary
			if ai != null and ai.has_method("consume_name"):
				picked = ai.consume_name("fish", {})
			else:
				picked = {"name": CreatureNaming.generate_name("fish", {}), "source": "offline"}
			fish_name = String(picked.get("name", "Fish"))
			name_source = String(picked.get("source", "offline"))
	parent_lineage = genome.get("parent_lineage", "Founders")
	# Personality + bio. Inherit personality from parents when present in
	# the genome (set by the breeding hook); otherwise roll fresh. Bio
	# starts as a stat sheet of zeros.
	var inherited: Dictionary = genome.get("personality", {})
	if inherited.is_empty():
		personality = CreatureNaming.roll_personality()
	else:
		personality = CreatureNaming.roll_personality(inherited)
	if bio.is_empty():
		bio = {
			"birth_unix": int(Time.get_unix_time_from_system()),
			"meals_eaten": 0,
			"offspring": 0,
			"fights_won": 0,
			"age_peak_s": 0.0,
			"name_source": name_source,
		}
	# Pre-allocate feed_heatmap on first init.
	if feed_heatmap.size() == 0:
		feed_heatmap.resize(FEED_HEATMAP_SIZE * FEED_HEATMAP_SIZE * FEED_HEATMAP_SIZE)
	# Pre-allocate the novelty bitmap (64 cells, 1 byte each — wasteful
	# vs a bitset but trivial in size and the index math stays simple).
	if visited_regions.size() == 0:
		visited_regions.resize(NOVELTY_GRID * NOVELTY_GRID * NOVELTY_GRID)
	
	_saved_genome["fish_name"] = fish_name
	_saved_genome["parent_lineage"] = parent_lineage
	_saved_genome["generation"] = generation
	_saved_genome["subspecies_id"] = subspecies_id
	call_deferred("_refresh_character_bio")

	fin_length_factor = genome.get("fin_length_factor", fin_length_factor)
	body_elongation = genome.get("body_elongation", body_elongation)
	body_depth_factor = genome.get("body_depth_factor", body_depth_factor)
	head_proportion = genome.get("head_proportion", head_proportion)
	dorsal_height_factor = genome.get("dorsal_height_factor", dorsal_height_factor)
	tail_fork_depth = genome.get("tail_fork_depth", tail_fork_depth)
	pattern_type = int(genome.get("pattern_type", pattern_type))
	color_dot_count = int(genome.get("color_dot_count", color_dot_count))
	pattern_scale = clampf(float(genome.get("pattern_scale", pattern_scale)), 0.0, 1.0)
	pattern_intensity = clampf(float(genome.get("pattern_intensity", pattern_intensity)), 0.0, 1.0)
	pattern_density = clampf(float(genome.get("pattern_density", pattern_density)), 0.0, 1.0)
	pattern_coverage = clampf(float(genome.get("pattern_coverage", pattern_coverage)), 0.2, 1.0)
	pattern_contrast = clampf(float(genome.get("pattern_contrast", pattern_contrast)), 0.0, 1.0)
	pattern_type_b = int(genome.get("pattern_type_b", pattern_type_b))
	pattern_blend = clampf(float(genome.get("pattern_blend", pattern_blend)), 0.0, 1.0)
	metallic_scales = not not genome.get("metallic_scales", metallic_scales)
	eye_iris = String(genome.get("eye_iris", eye_iris))
	# Ornamentation phenotypes.
	bar_edged = not not genome.get("bar_edged", bar_edged)
	eye_spot = not not genome.get("eye_spot", eye_spot)
	ventral_feelers = not not genome.get("ventral_feelers", ventral_feelers)
	finnage = float(genome.get("finnage", finnage))
	labyrinth_breather = not not genome.get("labyrinth_breather", labyrinth_breather)
	# Body skeleton phenotypes (heritable - drift in produce_offspring_genome).
	has_barbels = not not genome.get("has_barbels", has_barbels)
	mouth_orientation = int(genome.get("mouth_orientation", mouth_orientation))
	eye_sac_size = clampf(float(genome.get("eye_sac_size", 0.0)), 0.0, 1.5)
	dorsal_absent = bool(genome.get("dorsal_absent", false))
	double_tail = bool(genome.get("double_tail", false))
	eye_size_factor = float(genome.get("eye_size_factor", eye_size_factor))
	ventral_profile = float(genome.get("ventral_profile", ventral_profile))
	back_arch = float(genome.get("back_arch", back_arch))
	tail_shape = int(genome.get("tail_shape", tail_shape))
	armor_plates = not not genome.get("armor_plates", armor_plates)
	is_livebearer = not not genome.get("is_livebearer", is_livebearer)
	is_mouthbrooder = not not genome.get("is_mouthbrooder", is_mouthbrooder)
	is_territorial = not not genome.get("is_territorial", is_territorial)
	guards_clutch = not not genome.get("guards_clutch", guards_clutch)
	sterile = not not genome.get("sterile", sterile)
	anal_fin_length_factor = float(genome.get("anal_fin_length_factor",
		anal_fin_length_factor))
	adipose_fin = not not genome.get("adipose_fin", adipose_fin)
	snout_pointed = not not genome.get("snout_pointed", snout_pointed)
	body_shape = String(genome.get("body_shape", body_shape))
	form_template = String(genome.get("form_template", form_template))
	# Expanded morphology genes (heritable; default = original silhouette).
	body_width_factor = clampf(float(genome.get("body_width_factor", body_width_factor)), 0.5, 1.8)
	snout_length_factor = clampf(float(genome.get("snout_length_factor", snout_length_factor)), 0.5, 2.5)
	dorsal_length_factor = clampf(float(genome.get("dorsal_length_factor", dorsal_length_factor)), 0.5, 2.2)
	nuchal_hump = clampf(float(genome.get("nuchal_hump", nuchal_hump)), 0.0, 1.0)
	second_dorsal = not not genome.get("second_dorsal", second_dorsal)
	ventral_sucker = not not genome.get("ventral_sucker", ventral_sucker)
	# barbel_count: -1 sentinel means "derive from has_barbels" so legacy
	# genomes (which only carry has_barbels) keep the classic 4-whisker look.
	barbel_count = int(genome.get("barbel_count", -1))
	if barbel_count < 0:
		barbel_count = 4 if has_barbels else 0
	barbel_count = clampi(barbel_count, 0, 8)
	size_potential = clampf(float(genome.get("size_potential", size_potential)), 0.6, 2.4)
	jaw_claw_size = clampf(float(genome.get("jaw_claw_size", jaw_claw_size)), 0.0, 1.2)
	var inherited_max_growth: float = float(genome.get("max_growth", max_growth))
	var size_potential_t: float = clampf((size_potential - 0.6) / 1.8, 0.0, 1.0)
	max_growth = clampf(
		inherited_max_growth * lerpf(0.82, 1.45, size_potential_t),
		1.05, 2.8)
	# Sexual dimorphism. Runs AFTER all genome.get reads above so it applies on
	# top of the final genome-resolved values (the underlying stored genome is
	# untouched, so lineage drift still works). dimorphism (0..1) scales the
	# effect; at 0 both sexes render identically (the back-compat default). When
	# the genome doesn't specify it, derive from reproductive strategy: livebearers
	# (guppies/mollies), labyrinth fish (bettas/gouramis) and clutch-guarders
	# (cichlids) are the strongly dimorphic groups; most shoaling fish are not.
	dimorphism = float(genome.get("dimorphism", -1.0))
	if dimorphism < 0.0:
		dimorphism = 0.0
		if is_livebearer:
			dimorphism = 0.85
		elif labyrinth_breather:
			dimorphism = 0.7
		elif guards_clutch:
			dimorphism = 0.5
	dimorphism = clampf(dimorphism, 0.0, 1.0)
	_saved_genome["dimorphism"] = dimorphism
	if dimorphism > 0.05:
		var d: float = dimorphism
		if sex == 1:
			# Female form: drabber + fuller + shorter-finned, scaled by d.
			# A species can name its own female colouring. Otherwise she keeps
			# her hue and only loses saturation, so she is not a grey copy.
			var muted: Color = base_color
			muted.s *= 0.55
			muted.v = clampf(muted.v * 0.92, 0.0, 1.0)
			var f_body: Color = female_color if _female_color_set else muted
			base_color = base_color.lerp(f_body, (0.92 if _female_color_set else 0.55) * d)
			if _female_tail_color_set:
				tail_color = (tail_color if _tail_color_set else base_color) \
					.lerp(female_tail_color, 0.88 * d)
				_tail_color_set = true
			elif _tail_color_set:
				tail_color = tail_color.lerp(f_body, 0.45 * d)
			if _female_color_set:
				accent_color = accent_color.lerp(f_body.darkened(0.12), 0.80 * d)
				marking_color = marking_color.lerp(f_body.darkened(0.2), 0.75 * d)
			else:
				accent_color = accent_color.lerp(f_body.darkened(0.08), 0.45 * d)
			adult_voxel_scale *= lerpf(1.0, 1.35, d)
			body_depth_factor *= lerpf(1.0, 1.15, d)
			ventral_profile = clampf(ventral_profile * lerpf(1.0, 1.25, d), 0.55, 1.9)
			fin_length_factor = clampf(fin_length_factor * lerpf(1.0, 0.55, d), 0.5, 1.8)
			dorsal_height_factor = clampf(dorsal_height_factor * lerpf(1.0, 0.7, d), 0.5, 1.8)
		else:
			# Male form: showier — more saturated + brighter body and longer,
			# taller finnage, scaled by d.
			var bc: Color = base_color
			bc.s = minf(1.0, bc.s * (1.0 + 0.45 * d))
			bc.v = minf(1.0, bc.v * (1.0 + 0.14 * d))
			base_color = bc
			var ac: Color = accent_color
			ac.s = minf(1.0, ac.s * (1.0 + 0.4 * d))
			ac.v = minf(1.0, ac.v * (1.0 + 0.16 * d))
			accent_color = ac
			if _tail_color_set:
				var tc: Color = tail_color
				tc.s = minf(1.0, tc.s * (1.0 + 0.4 * d))
				tail_color = tc
			fin_length_factor = clampf(fin_length_factor * lerpf(1.0, 1.32, d), 0.5, 1.9)
			dorsal_height_factor = clampf(dorsal_height_factor * lerpf(1.0, 1.28, d), 0.5, 1.9)
			finnage = clampf(finnage * lerpf(1.0, 1.18, d), 1.0, 2.2)
	# #331: prefer declared species locomotion, then genome override, then
	# body_shape inference (silhouette ↔ thrust).
	var declared_loco: String = FishTiming.locomotion_for_species(species)
	if genome.has("locomotion_type"):
		locomotion_type = String(genome["locomotion_type"])
	elif not declared_loco.is_empty():
		locomotion_type = declared_loco
	else:
		match body_shape:
			"anguilliform", "ribbon":
				# Ribbon eels / knifefish undulate the whole body like a true eel.
				locomotion_type = "anguilliform"
			"globiform":
				locomotion_type = "ostraciiform"
			"compressed", "depressed":
				# Discs (angelfish/tangs) and flattened benthics (rays, hillstream
				# loaches) both row mainly with their pectorals.
				locomotion_type = "labriform"
			_:
				# fusiform + sagittiform (gar/pike) are body-caudal swimmers.
				locomotion_type = "subcarangiform"
	_refresh_hydro_profile()
	# Food preferences (species-level, not heritable).
	snail_predator = not not genome.get("snail_predator", snail_predator)
	shrimp_predator = not not genome.get("shrimp_predator", shrimp_predator)
	_apply_predator_morphology()
	algae_grazer = not not genome.get("algae_grazer", algae_grazer)
	wood_grazer = not not genome.get("wood_grazer", wood_grazer)
	# Bioluminescence. Either set explicitly in genome, or rolled fresh at
	# ~3% for first-generation founders so any tank eventually accumulates
	# a few glowing individuals.
	if genome.has("is_bioluminescent"):
		is_bioluminescent = not not genome["is_bioluminescent"]
	elif generation == 0 and _behavior_rng().randf() < 0.03:
		is_bioluminescent = true
		_saved_genome["is_bioluminescent"] = true
	# Swim pattern + territory (heritable).
	swim_pattern = String(genome.get("swim_pattern", swim_pattern))
	if genome.has("motion_glide_bias"):
		_motion_glide_bias = clampf(float(genome.get("motion_glide_bias")), 0.0, 1.0)
	if genome.has("motion_gait_bias"):
		_gait_amp_bias = clampf(float(genome.get("motion_gait_bias")), 0.7, 1.35)
	# Apply pattern-derived defaults FIRST so explicit genome values can
	# override them on the next reads below.
	_apply_swim_pattern_defaults()
	home_x = float(genome.get("home_x", home_x))
	home_y = float(genome.get("home_y", home_y))
	home_z = float(genome.get("home_z", home_z))
	home_radius = float(genome.get("home_radius", home_radius))
	home_y_radius = float(genome.get("home_y_radius", home_y_radius))
	wander_strength = float(genome.get("wander_strength", wander_strength))
	dart_chance = float(genome.get("dart_chance", dart_chance))
	dart_speed_mult = float(genome.get("dart_speed_mult", dart_speed_mult))
	max_turn_rate = float(genome.get("max_turn_rate", max_turn_rate))
	# Lazy initialization of home: if the genome didn't supply one, anchor
	# to the spawn position (XZ) and to preferred_y (Y) plus jitter. Each
	# fish ends up with its own 3D territory rather than every fish
	# converging on the tank centroid AT preferred_y.
	if is_inf(home_x):
		var spread_xz: float = _tank_home_spread_xz()
		home_x = global_position.x + _behavior_rng().randf_range(-spread_xz, spread_xz)
		home_z = global_position.z + _behavior_rng().randf_range(-spread_xz, spread_xz)
	if is_inf(home_y):
		# The spawner already sampled within the species' preferred band.
		# Anchor to that final clamped depth so startup has no correction snap.
		home_y = global_position.y
	if sim != null:
		_reclamp_territory_to_tank()
		_try_claim_build_cave_territory()
	_hover_depth = home_y
	# A fry is born tiny - we'll lerp scale as it matures.
	scale = Vector3.ONE * _maturity_scale()
	_build_body()
	_update_maturity()
	_apply_maturity_color()
	# Apply distance-LOD to voxels — tiny details drop out beyond ~8m,
	# secondary details beyond ~14m. Portal PiP camera is close so it
	# still sees full detail; the orbit camera at typical distance keeps
	# silhouettes but skips fin-bone-level voxels.
	_apply_lod_ranges()


# Apply per-pattern defaults via FISH_ALIVE #761 habit kit.
func _apply_swim_pattern_defaults() -> void:
	max_turn_rate = 2.6
	FishAlive.apply_habit_kit(self)


func _apply_predator_morphology() -> void:
	# Predator niches nudge visible morphology so predator lineages diverge
	# from grazing/generalist branches in a way the player can spot quickly.
	if not snail_predator and not shrimp_predator:
		return
	if snail_predator:
		mouth_orientation = clampi(maxi(mouth_orientation, 0), -1, 1)
		snout_pointed = true
		head_proportion = clampf(head_proportion * 1.08, 0.7, 1.5)
		body_depth_factor = clampf(body_depth_factor * 1.06, 0.7, 1.6)
		jaw_claw_size = clampf(jaw_claw_size + 0.16, 0.0, 1.2)
		if body_shape == "fusiform":
			body_shape = "anguilliform"
	if shrimp_predator:
		mouth_orientation = clampi(mini(mouth_orientation, 0), -1, 1)
		eye_size_factor = clampf(eye_size_factor * 1.05, 0.55, 1.8)
		body_elongation = clampf(body_elongation * 1.05, 0.85, 1.4)
		jaw_claw_size = clampf(jaw_claw_size + 0.12, 0.0, 1.2)
		if not snail_predator and body_shape == "compressed":
			body_shape = "fusiform"
		# A long body + shrimp-hunting bias reads as a lurking pike/gar ambush
		# predator: sagittiform silhouette with a lengthened pointed snout.
		if not snail_predator and body_elongation > 1.12 \
				and (body_shape == "fusiform" or body_shape == "sagittiform"):
			body_shape = "sagittiform"
			snout_length_factor = maxf(snout_length_factor, 1.3)
			snout_pointed = true
	if snail_predator and shrimp_predator:
		body_shape = "globiform"
		armor_plates = true
		jaw_claw_size = clampf(jaw_claw_size + 0.20, 0.0, 1.2)


# Body scale as a fraction of adult size. Continuous in age rather than one
# fixed number per maturity stage - see FishGrowth for why (three
# rubber-stamped sizes instead of the continuum a real breeding tank shows).
func _maturity_scale() -> float:
	if max_age_s <= 0.0:
		return 1.0
	return FishGrowth.scale_for(age / max_age_s)


# Mixed-morph spawn: when a reef-style species has mixed_morphs=true,
# this overwrites the genome's color + shape keys with a randomly-rolled
# tropical combination so each individual reads as a different species
# of reef fish even though they share one library entry. Mutates `genome`
# in place; init_genome reads the post-mutation values below.
func _apply_mixed_morph_jitter(genome: Dictionary) -> void:
	var g: RandomNumberGenerator = _genetics_rng()
	# Palettes live in FishMorphs so a genome can name which one it rolls
	# from ("reef" is the default and keeps the original behaviour exactly;
	# guppies roll the fancy-guppy spread instead of thirty identical fish).
	var palette_name: String = String(genome.get("morph_palette", "reef"))
	var palette_idx: int = FishMorphs.index_for(palette_name, g.randf())
	var p: Array = FishMorphs.entry(palette_name, palette_idx)
	genome["base_color"] = p[0]
	genome["accent_color"] = p[1]
	# The accent doubles as marking_color so morph patterns (two-tone band,
	# rear wedge, edged bars) read in the morph's own contrasting hue.
	genome["marking_color"] = p[1]
	if p.size() > 2 and (p[2] is int or p[2] is float):
		genome["pattern_type"] = int(p[2])
	if p.size() > 3 and p[3] is Color:
		genome["marking_color"] = p[3]
	# Tail color: 50/50 chance to be a third contrasting hue or match
	# accent. Real reef fish often have a bright tail flash.
	if g.randf() < 0.5:
		genome["tail_color"] = p[1]
	else:
		genome["tail_color"] = Color(g.randf(), g.randf() * 0.6 + 0.3, g.randf())
	if not FishMorphs.restyles_body(palette_name):
		# The tail of a colour-only morph (guppy, endler) is its signature
		# flash: a vivid relative of the accent, never the reef path's random
		# RGB, which rolled muddy olive and grey fans half the time.
		genome["tail_color"] = FishMorphs.tail_flash(p[0], p[1], g.randf_range(-0.06, 0.06))
		# Colour-only morph. A guppy morph is the same fish in a different
		# colour, so leave the species' own body plan, size and finnage
		# alone - rerolling them below would turn half the colony into
		# disc-shaped reef fish.
		return
	# Body shape: most reef fish are compressed (laterally flat) like
	# tangs / angelfish. Smaller chance of fusiform (anthias / chromis).
	genome["body_shape"] = "compressed" if g.randf() < 0.65 else "fusiform"
	# Pattern: random pick. Vertical bars (clownfish, damselfish),
	# horizontal stripes, spots, or solid. The clownfish palette (index 0)
	# is forced to crisp edged white vertical bars - the unmistakable
	# Amphiprion look - rather than a random pattern.
	if palette_name == "reef":
		genome["bar_edged"] = true
		if p.size() < 3:
			genome["pattern_type"] = 3 if palette_idx == 0 else g.randi() % 4
	else:
		genome["pattern_type"] = g.randi() % 4
		genome["bar_edged"] = g.randf() < 0.25
	# Tail shape: square paddle (tang / chromis), fan (anthias), or
	# forked (chromis); avoid lyre (cichlid).
	genome["tail_shape"] = [0, 1, 3][g.randi() % 3]
	# Skeletal variation. Body depth + elongation jitter heavy so some
	# reef morphs read as nearly-disc tang while others read as torpedo.
	genome["body_elongation"] = g.randf_range(0.78, 1.20)
	genome["body_depth_factor"] = g.randf_range(0.95, 1.65)
	genome["fin_length_factor"] = g.randf_range(0.7, 1.4)
	genome["dorsal_height_factor"] = g.randf_range(0.7, 1.4)
	genome["size_potential"] = g.randf_range(0.8, 2.2)
	genome["jaw_claw_size"] = g.randf_range(0.0, 0.9)
	# Anal fin matches dorsal-ish for the symmetric tang look.
	genome["anal_fin_length_factor"] = g.randf_range(0.5, 1.5)
	# Random dot count (some morphs have peppered flanks).
	genome["color_dot_count"] = g.randi_range(0, 4)
	# Marine perciforms almost all carry a spiny + soft two-dorsal arrangement;
	# give most reef morphs a second dorsal plus some lateral-width variety.
	genome["second_dorsal"] = g.randf() < 0.7
	genome["body_width_factor"] = g.randf_range(0.7, 1.15)
	# A fifth of reef morphs roll the richer marine patterns: reticulated
	# boxfish net, masked butterflyfish band, ocellated spot rows, plus the
	# scatter motifs (rosette / chevron / countershaded / constellation) that
	# keep a big reef shoal from reading as four repeated stamps.
	if g.randf() < 0.30:
		genome["pattern_type"] = [6, 8, 9, 11, 12, 13, 14][g.randi() % 7]
	# Rare bold body plans seen on the reef: a flattened ray/flounder or a
	# rounded boxfish.
	var shape_roll: float = g.randf()
	if shape_roll < 0.06:
		genome["body_shape"] = "depressed"
		genome["body_width_factor"] = g.randf_range(1.2, 1.6)
		genome["body_depth_factor"] = g.randf_range(0.6, 0.85)
	elif shape_roll < 0.10:
		genome["body_shape"] = "globiform"
	# Preferred Y as a FRACTION of the actual water column (0=substrate,
	# 1=surface). World.gd's _apply_water_column_scale converts this to
	# absolute Y at spawn based on the tank's real dimensions, so the
	# reef school spans the full column whether the tank is 5 units or
	# 15 units tall. Range 0.10..0.90 keeps every fish well inside the
	# water and gives the school maximum vertical diversity.
	genome["preferred_y_frac"] = g.randf_range(0.10, 0.90)
	# Reef fish are less territorially layered than freshwater
	# schoolers - they cruise more of the column. Give each one a
	# bigger vertical wander radius (25% of column, scaled in world).
	genome["home_y_radius"] = 1.25  # interpreted as 25% of ref column = 1.25
	# Trophic niche: roughly 30% of the school rolls polyp-grazer (high
	# herbivory like butterflyfish / tangs - actively nibble corals once
	# they're large enough). The other 70% read as planktivores /
	# carnivores: low herbivory, swim past corals without biting. This
	# gives the reef a believable mix where most fish ignore corals and
	# only a few specialists eat them - matching real reef behaviour.
	if g.randf() < 0.30:
		genome["herbivory"] = g.randf_range(0.65, 0.90)
	else:
		genome["herbivory"] = g.randf_range(0.05, 0.25)


const ReferenceForm = preload("res://scripts/fish_reference_form.gd")


func _build_body() -> void:
	_voxel_builder = FaunaVoxelBuilder.new()
	_soft_chains.clear()
	_taper_v = 0.0
	var fish_n: int = 0
	if sim != null and sim.get("fish") is Array:
		fish_n = (sim.fish as Array).size()
	if _FaunaSpeciesBatchScript.should_enable(fish_n):
		var w: Node = _world_node()
		if w is Node3D:
			_voxel_builder.enable_species_batch(w as Node3D, species)
	if ReferenceForm.build(self, adult_voxel_scale):
		_voxel_builder.flush_all()
		_cached_meshes = _voxel_builder.handles.duplicate()
		_wave_instances = _voxel_builder.pivot_instances()
		_apply_lod_ranges()
		_rebuild_glow_mesh_cache()
		return
	# Voxel fish facing -Z (Godot's default "forward"). With look_at, the fish
	# faces its velocity correctly without extra rotation tricks.
	#
	# Hierarchy:
	#   Fish (this Node3D - look_at faces velocity, position updates each frame)
	#   └── BankPivot (rolls around local Z to bank into turns)
	#       ├── Head (rigid)
	#       ├── BodyMid (gentle counter-wag around Y)
	#       └── TailPivot (strong wag around Y at the tail base)
	#
	# Axes:
	#   -Z = forward (head direction)
	#   +X = right (lateral, where stripes and pectorals go)
	#   +Y = up
	var v: float = adult_voxel_scale
	# Per-individual bilateral deviation — see _individual_asymmetry(). Read by
	# the eye highlight, the pectorals and the caudal nick below.
	var asym: Dictionary = _individual_asymmetry()
	if _matte_coat():
		metallic_scales = false
	var mat_body := _make_mat(base_color)
	var counter_pack: Dictionary = FishSpeciesData.counter_ramp_strength(species, _matte_coat())
	var counter: bool = bool(counter_pack.get("enabled", true))
	var dorsal_delta: float = float(counter_pack.get("dorsal", 0.10))
	var ventral_delta: float = float(counter_pack.get("ventral", 0.10))
	var dorsal_col: Color = base_color.darkened(dorsal_delta) if counter else base_color
	if _rides_the_bed():
		var bed: Color = _substrate_bed_color()
		if bed.get_luminance() < 0.25:
			dorsal_col = dorsal_col.lightened(0.12)
		elif bed.get_luminance() > 0.55:
			dorsal_col = dorsal_col.darkened(0.10)
	var belly_col: Color = base_color.lightened(ventral_delta) if counter else base_color
	var named_belly: String = species.to_lower()
	if named_belly == "ram" or named_belly == "krib":
		belly_col = Color8(196, 36, 42)
	elif named_belly == "firemouth":
		belly_col = belly_col.lerp(Color8(210, 42, 32), 0.75)
	elif named_belly == "convict" and sex == 1:
		belly_col = belly_col.lerp(Color8(228, 118, 36), 0.6)
	elif named_belly == "honey_gourami" and sex == 0:
		belly_col = Color8(48, 36, 24)
	elif named_belly == "figure_eight_puffer":
		belly_col = Color8(232, 228, 216)
	elif named_belly == "upside_down_cat":
		var pale_back: Color = dorsal_col
		dorsal_col = belly_col.lightened(0.2)
		belly_col = pale_back.darkened(0.35)
	if metallic_scales:
		belly_col = belly_col.lightened(0.18)
	else:
		belly_col = belly_col.lerp(Color(0.93, 0.78, 0.58), 0.16)
	var mat_top := _make_mat(dorsal_col)
	var mat_belly := _make_mat(belly_col)
	var mat_flank := _make_mat(base_color.lightened(0.06))
	var mat_peduncle := _make_mat(base_color.darkened(0.14))
	var mat_gill := _make_mat(base_color.darkened(0.2))
	var species_name: String = species.to_lower()
	if species_name.contains("tetra") or species_name.contains("rasbora"):
		for coat in [mat_body, mat_top, mat_belly, mat_flank]:
			coat.set_shader_parameter("irid_strength", 0.62)
	var mat_accent := _make_mat(accent_color)
	if species_name == "neon_tetra":
		mat_accent = mat_accent.duplicate() as ShaderMaterial
		mat_accent.set_shader_parameter("irid_strength", 0.9)
	var mat_eye := VoxelMat.make(Color8(11, 26, 34))
	# Fins carry more pigment than glass would. At tank distance a fish is 3-5
	# render pixels tall, and a 0.62-alpha fin over water quantises to the
	# water colour - the fins vanished and the fish read as a pill. Veil fins
	# (bettas, fancy guppies) keep their own lighter material below.
	var mat_fin := VoxelMat.make_translucent(
		Color(base_color.darkened(0.12).r, base_color.darkened(0.12).g,
			base_color.darkened(0.12).b, FIN_ALPHA).lerp(accent_color, 0.12))
	# Tail fin material: defaults to a darker shade of base_color, but if
	# the genome supplied an explicit tail_color we use that (male guppies'
	# bright red/orange fan against a dark body).
	var effective_tail: Color = tail_color if _tail_color_set \
		else base_color.darkened(0.15)
	var mat_tail := VoxelMat.make_translucent(
		Color(effective_tail.r, effective_tail.g, effective_tail.b, TAIL_ALPHA))
	var fin_root_c: Color = base_color
	fin_root_c.a = 0.82
	var fin_tip_c: Color = effective_tail.lerp(accent_color, 0.4)
	fin_tip_c.a = 0.34
	var fin_edge_c: Color = effective_tail.darkened(0.38)
	fin_edge_c.a = 0.12 if species == "crowntail_betta" else 0.72
	var mat_fin_root := VoxelMat.make_translucent(fin_root_c)
	var mat_fin_tip := VoxelMat.make_translucent(fin_tip_c)
	var mat_fin_edge := VoxelMat.make_translucent(fin_edge_c)
	var mat_fin_accent := VoxelMat.make_translucent(
		Color(accent_color.r, accent_color.g, accent_color.b, 0.7))
	var mat_pec := VoxelMat.make_translucent(
		Color(base_color.r, base_color.g, base_color.b, 0.26))
	if species == "glass_cat":
		mat_body = VoxelMat.make_translucent(Color(0.78, 0.84, 0.8, 0.22))
		mat_top = VoxelMat.make_translucent(Color(0.42, 0.48, 0.46, 0.28))
		mat_belly = VoxelMat.make_translucent(Color(0.9, 0.91, 0.84, 0.35))
		mat_flank = VoxelMat.make_translucent(Color(0.72, 0.78, 0.76, 0.18))
	elif species == "ropefish":
		mat_pec = VoxelMat.make_translucent(Color(0.16, 0.12, 0.1, 0.75))
	# Marking material: the secondary ornament color zone (tetra blue band,
	# rasbora rear wedge, gourami flank, eye-spot ring). Falls back to accent
	# when the genome supplies no explicit marking_color.
	var effective_marking: Color = marking_color if _marking_color_set \
		else accent_color
	var mat_marking := _make_mat(effective_marking)

	_bank_pivot = Node3D.new()
	_bank_pivot.name = "BankPivot"
	add_child(_bank_pivot)

	# ---- HEAD (animatable via _head_pivot) ----
	# head_proportion scales the head's overall size relative to the body,
	# so small-headed minnow types contrast against big-headed cichlids.
	# Anguilliform locomotion drives _head_pivot.rotation.y through a
	# head-leading sine wave so the whole body undulates head-to-tail.
	# Pivot stays at the bank_pivot origin; head voxels are 2.5v ahead,
	# so a small Y rotation makes the head swing laterally — exactly
	# the eel head-shake motion.
	var stage_props: Dictionary = FishGrowth.stage_proportions(maturity)
	var hp: float = head_proportion * float(stage_props["head_frac"])
	var stage_eye_frac: float = float(stage_props["eye_frac"])
	var stage_body_depth: float = float(stage_props["body_depth"])
	# Shorter snout on young fish: cheek/head frac grows faster than the muzzle.
	var muzzle_frac: float = clampf(
		1.0 - (float(stage_props["head_frac"]) - 1.0) * 2.4, 0.68, 1.0)
	_head_pivot = Node3D.new()
	_head_pivot.name = "Head"
	_bank_pivot.add_child(_head_pivot)
	var head: Node3D = _head_pivot
	# head_color (rummy nose): the whole head block takes its own colour.
	var mat_head: ShaderMaterial = _make_mat(head_color) if _head_color_set else mat_body
	var mat_head_top: ShaderMaterial = _make_mat((head_color if _head_color_set else base_color).darkened(0.05))
	_add_voxel_to(head, Vector3(0, 0, -2.5 * v),
		Vector3(v * 0.95 * hp, v * 0.9 * hp, v * 0.80 * hp), mat_head)
	# A smaller muzzle steps the cheek into the mouth without smoothing away
	# the voxel silhouette. The eye stays on the broad cheek behind it.
	_add_voxel_to(head, Vector3(0, -v * 0.06 * hp, -2.5 * v - v * 0.45 * hp * muzzle_frac),
		Vector3(v * 0.62 * hp, v * 0.58 * hp, v * 0.34 * hp * muzzle_frac), mat_head)
	# Forehead - lighter. Lifts on hump-backed phenotypes (angelfish, gourami).
	_add_voxel_to(head, Vector3(0, v * 0.5 * hp * back_arch, -2.5 * v),
		Vector3(v * 0.6 * hp, v * 0.3 * hp, v * 0.80 * hp), mat_head_top)
	# Nuchal hump: a bulging forehead / nape boss that grows up and forward
	# over the head. Defines mature cichlids (flowerhorn, severum, midas) and
	# the humphead wrasse / bumphead parrotfish on the reef.
	if nuchal_hump > 0.05:
		var hump: float = nuchal_hump
		_add_voxel_to(head, Vector3(0, v * (0.7 + 0.5 * hump) * hp, -2.55 * v),
			Vector3(v * 0.55 * hp, v * (0.4 + 0.6 * hump) * hp, v * 0.85 * hp),
			_make_mat(ColorArt.fauna_highlight_color(base_color)))
		_add_voxel_to(head, Vector3(0, v * (0.55 + 0.45 * hump) * hp, -2.95 * v),
			Vector3(v * 0.4 * hp, v * (0.3 + 0.45 * hump) * hp, v * 0.5 * hp), mat_body)
	# Belly under head. ventral_profile pulls it lower for round-bellied
	# species (puffer) or tightens it up for flat-bellied bottom dwellers
	# (cory, loach).
	_add_voxel_to(head, Vector3(0, -v * 0.5 * hp * ventral_profile, -2.5 * v),
		Vector3(v * 0.6 * hp, v * 0.3 * hp, v * hp), mat_belly)
	# Eyes — style-guide 1-voxel + highlight pixel for silhouette clarity.
	# Keep the dark pupil dominant after palette quantization; a large pale
	# catchlight made the whole eye read as a white bead at tank-view scale.
	# Each eye lives on its own pivot under the head (#297) so gaze can turn
	# the pupil without yawing the skull.
	var es: float = eye_size_factor * stage_eye_frac
	var eye_core: float = maxf(v * 0.18 * hp * es, v * 0.13 * hp)
	_built_eye = eye_core
	_built_body_h = maxf(v * 2.4 * hp, eye_core * 4.0)
	var mat_eye_hi := VoxelMat.make(Color8(210, 228, 235))
	var eye_hi: float = clampf(maxf(v * 0.05 * hp * es, v * 0.03 * hp), v * 0.028, eye_core * 0.36)
	var eye_lift: float = float(asym["eye_lift"])
	# VISUAL_TRUTH #248 — family eye line from the #020 table (not head-centre).
	var eye_line: Dictionary = FishSpeciesData.eye_pivot(
		species, body_shape, snout_length_factor, head_proportion, eye_core, v, hp)
	var eye_x: float = float(eye_line["eye_x"])
	var eye_y: float = float(eye_line["eye_y"])
	var eye_z: float = float(eye_line["eye_z"])
	if eye_sac_size > 0.0:
		# Paired rounded stepped sacs sit below the eyes, attached to the head.
		var sac: float = v * hp * eye_sac_size
		eye_x += sac * 0.45
		eye_y += sac * 0.45
		var sac_mat: Material = VoxelMat.make_translucent(
			Color(base_color.r, base_color.g, base_color.b, 0.72))
		for side: float in [-1.0, 1.0]:
			var sac_pivot := Node3D.new()
			sac_pivot.name = "EyeSacLeft" if side < 0.0 else "EyeSacRight"
			head.add_child(sac_pivot)
			sac_pivot.position = Vector3(side * eye_x, eye_y - sac * 0.68, eye_z)
			for band in 5:
				var t: float = float(band - 2) / 2.5
				var width: float = sqrt(1.0 - t * t) * sac
				_add_voxel_to(sac_pivot, Vector3(0, t * sac * 0.5, 0),
					Vector3(width, sac * 0.22, width), sac_mat)
	_eye_left_pivot = Node3D.new()
	_eye_left_pivot.name = "EyeLeft"
	_eye_left_pivot.position = Vector3(-eye_x, eye_y, eye_z)
	head.add_child(_eye_left_pivot)
	_eye_right_pivot = Node3D.new()
	_eye_right_pivot.name = "EyeRight"
	_eye_right_pivot.position = Vector3(eye_x, eye_y, eye_z)
	head.add_child(_eye_right_pivot)
	var species_eye: String = species.to_lower()
	_lod_paint_role = "eye"
	var mat_iris := _make_mat(_eye_iris_color(species_eye))
	_build_rounded_eye_cluster(_eye_left_pivot, eye_core, mat_eye, mat_iris)
	_build_rounded_eye_cluster(_eye_right_pivot, eye_core, mat_eye, mat_iris)
	# Catchlights ride the same pivots (#214: key-light side, not fixed ±X).
	var catch_offs: Dictionary = FishVoxel.catchlight_offsets(
		FishVoxel.key_light_dir_local(self), eye_core, v, hp, eye_lift)
	var catch_left_pos: Vector3 = catch_offs["left"]
	var catch_right_pos: Vector3 = catch_offs["right"]
	_add_voxel_to(_eye_left_pivot, catch_left_pos,
		Vector3(eye_hi, eye_hi, eye_hi), mat_eye_hi)
	_add_voxel_to(_eye_right_pivot, catch_right_pos,
		Vector3(eye_hi, eye_hi, eye_hi), mat_eye_hi)
	# Species-batched geometry has no mesh children on the eye pivots.
	_catch_left = null
	_catch_right = null
	if _eye_left_pivot.get_child_count() > 0:
		_catch_left = _eye_left_pivot.get_child(_eye_left_pivot.get_child_count() - 1) as MeshInstance3D
	if _eye_right_pivot.get_child_count() > 0:
		_catch_right = _eye_right_pivot.get_child(_eye_right_pivot.get_child_count() - 1) as MeshInstance3D
	_stamp_fry_glint_cell(eye_core, v, hp, es, catch_left_pos)
	if _pattern_hash() % 20 == 0:
		birthmark = "a small off-colour patch on the flank"
	_lod_paint_role = "body"
	if _catch_left != null:
		_catch_left.set_meta("rest_pos", catch_left_pos)
	if _catch_right != null:
		_catch_right.set_meta("rest_pos", catch_right_pos)
	if species_eye.contains("angelfish") or species_eye.contains("ram"):
		var mat_stripe := _make_mat(base_color.darkened(0.45))
		_add_voxel_to(head, Vector3(0, eye_y, eye_z),
			Vector3(v * 0.95 * hp, v * 0.12 * hp, v * 0.2), mat_stripe)
	if species_eye.contains("ram") or species_eye.contains("krib") or species_eye.contains("firemouth"):
		_add_voxel_to(head, Vector3(0, eye_y - v * 0.22 * hp, eye_z + v * 0.05),
			Vector3(v * 0.55 * hp, v * 0.16 * hp, v * 0.16), mat_marking)
	_motion_gaze = MotionGaze.new(hash(id) if id != "" else hash(get_instance_id()))
	# Opercula (#303): cheek plates behind the eye. They yaw outward on the
	# breath clock so resting fish pant without the whole head pulsing.
	var op_x: float = v * 0.42 * hp
	var op_y: float = -v * 0.02 * hp
	var op_z: float = -2.15 * v
	_operculum_left = Node3D.new()
	_operculum_left.name = "OperculumL"
	_operculum_left.position = Vector3(-op_x, op_y, op_z)
	head.add_child(_operculum_left)
	_operculum_right = Node3D.new()
	_operculum_right.name = "OperculumR"
	_operculum_right.position = Vector3(op_x, op_y, op_z)
	head.add_child(_operculum_right)
	_add_voxel_to(_operculum_left, Vector3(-v * 0.06 * hp, 0, v * 0.04),
		Vector3(v * 0.22 * hp, v * 0.45 * hp, v * 0.55 * hp), mat_head)
	_add_voxel_to(_operculum_right, Vector3(v * 0.06 * hp, 0, v * 0.04),
		Vector3(v * 0.22 * hp, v * 0.45 * hp, v * 0.55 * hp), mat_head)
	# Gill slit (#219): dark crescent tucked behind each operculum plate.
	var mat_gill_slit := _make_mat(base_color.darkened(0.58))
	var slit_z: float = op_z + v * 0.16
	var slit_drop: float = v * 0.14 * hp
	for x_side in [-1.0, 1.0]:
		_add_voxel_to(head,
			Vector3(x_side * op_x * 0.90, op_y - slit_drop, slit_z),
			Vector3(v * 0.05 * hp, v * 0.24 * hp, v * 0.07 * hp), mat_gill_slit)
		_add_voxel_to(head,
			Vector3(x_side * op_x * 0.74, op_y - slit_drop - v * 0.06 * hp, slit_z + v * 0.035),
			Vector3(v * 0.04 * hp, v * 0.11 * hp, v * 0.05 * hp), mat_gill_slit)
	# Lower jaw (#305): hangs under the muzzle; pitch opens the mouth.
	_jaw_pivot = Node3D.new()
	_jaw_pivot.name = "Jaw"
	_jaw_pivot.position = Vector3(0, -v * 0.22 * hp, -2.75 * v)
	head.add_child(_jaw_pivot)
	_add_voxel_to(_jaw_pivot, Vector3(0, -v * 0.04 * hp, -v * 0.12 * hp),
		Vector3(v * 0.38 * hp, v * 0.14 * hp, v * 0.32 * hp), mat_belly)
	# Mouth indicator: a small accent voxel positioned by mouth_orientation.
	# +1 = downturned (sifters), -1 = upturned (surface feeders), 0 = neutral.
	var mouth_y: float = -v * 0.25 * hp * float(mouth_orientation) - v * 0.1 * hp
	_add_voxel_to(head, Vector3(0, mouth_y, -3.0 * v),
		Vector3(v * 0.35 * hp, v * 0.12 * hp, v * 0.16 * hp),
		_make_mat(base_color.darkened(0.42)))
	# Dark mouth cavity behind the jaw hinge (#245) — reads when the jaw drops.
	_add_voxel_to(head, Vector3(0, mouth_y * 0.22, -2.84 * v),
		Vector3(v * 0.24 * hp, v * 0.18 * hp, v * 0.16 * hp),
		VoxelMat.make(Color8(10, 8, 14)))
	# VISUAL_TRUTH #216 — terminal mouths: lighter half-voxel lip rim above the mouth cell.
	if mouth_orientation == 0:
		var lip_hs: float = v * FaunaVoxelBuilder.HALF_STEP
		var mat_lip := _make_mat(base_color.lightened(0.16).lerp(belly_col, 0.22))
		_add_voxel_to(head, Vector3(0, mouth_y, -3.0 * v),
			Vector3(v * 0.22 * hp, v * 0.10 * hp, v * 0.14 * hp), mat_lip,
			Vector3(0, lip_hs * 0.62 + v * 0.05 * hp, 0))
	# VISUAL_TRUTH #247 — twin nostril pits above the upper lip.
	var mat_nostril := VoxelMat.make(Color8(16, 14, 18))
	var nostril_y: float = mouth_y + v * (0.16 if mouth_orientation == 0 else 0.10) * hp
	var nostril_z: float = -2.90 * v
	for side in [-1.0, 1.0]:
		_add_voxel_to(head, Vector3(side * v * 0.11 * hp, nostril_y, nostril_z),
			Vector3(v * 0.05 * hp, v * 0.05 * hp, v * 0.05 * hp), mat_nostril)
	if jaw_claw_size > 0.08:
		var mat_claw := _make_mat(base_color.darkened(0.35).lerp(accent_color, 0.22))
		var hook_len: float = v * (0.12 + jaw_claw_size * 0.28) * hp
		var hook_thickness: float = v * (0.05 + jaw_claw_size * 0.06) * hp
		var hook_span: float = v * (0.18 + jaw_claw_size * 0.10) * hp
		for side in [-1.0, 1.0]:
			_add_voxel_to(head, Vector3(side * hook_span, mouth_y - v * 0.02, -3.12 * v),
				Vector3(hook_thickness, hook_thickness, hook_len), mat_claw)
			_add_voxel_to(head, Vector3(side * hook_span * 0.78, mouth_y - v * 0.10, -3.00 * v),
				Vector3(hook_thickness * 0.9, hook_thickness * 0.9, hook_len * 0.55), mat_claw)
	# Pointed snout: cichlid-style face (angelfish). Adds a slim forward
	# voxel ahead of the mouth so the profile reads as wedge / pointed
	# instead of blunt-round. Skipped for blunt species (puffer, cory).
	if snout_pointed:
		_add_voxel_to(head, Vector3(0, mouth_y * 0.4, -3.35 * v),
			Vector3(v * 0.32 * hp, v * 0.35 * hp, v * 0.45 * hp), mat_body)
		# Upper jaw highlight - lighter top of the snout reads as the
		# forehead carrying forward.
		_add_voxel_to(head, Vector3(0, mouth_y * 0.4 + v * 0.18 * hp, -3.3 * v),
			Vector3(v * 0.22 * hp, v * 0.12 * hp, v * 0.35 * hp), mat_top)
	# Elongated snout / beak. Independent of snout_pointed so gar, needlefish,
	# pipefish (long beak) and elephantnose read distinctly. The voxel marches
	# forward from the mouth; the longer the snout the thinner it gets.
	if snout_length_factor > 1.05:
		var snout_ext: float = (snout_length_factor - 1.0) * v * 1.5 * hp
		var snout_thin: float = clampf(1.0 / snout_length_factor, 0.4, 1.0)
		_add_voxel_to(head, Vector3(0, mouth_y * 0.5, -3.15 * v - snout_ext * 0.5),
			Vector3(v * 0.22 * hp * snout_thin, v * 0.2 * hp * snout_thin,
				v * 0.5 * hp + snout_ext), mat_body)
		_add_voxel_to(head, Vector3(0, mouth_y * 0.5 + v * 0.1 * hp, -3.15 * v - snout_ext * 0.5),
			Vector3(v * 0.14 * hp * snout_thin, v * 0.08 * hp,
				v * 0.45 * hp + snout_ext), mat_top)
	# Barbels - catfish/loach whiskers (#227). Outer pair is a two-link
	# MotionChain so they trail while swimming; inner whiskers stay static
	# (draw-call budget).
	if has_barbels and barbel_count > 0:
		var mat_barbel := VoxelMat.make(Color8(214, 198, 168))
		var barbel_y: float = -v * 0.45 * hp
		var barbel_z: float = -2.9 * v
		@warning_ignore("integer_division")
		var pairs: int = barbel_count / 2
		for p in pairs:
			var x_off: float = 0.24
			if pairs > 1:
				x_off = lerpf(0.16, 0.34, float(p) / float(pairs - 1))
			var chain_this: bool = (p == pairs - 1)  # outermost pair only
			for x_side in [-1.0, 1.0]:
				if chain_this:
					_add_soft_chain(head,
						Vector3(x_side * x_off * v * hp, barbel_y, barbel_z),
						2, "fin", 0.7, 0,
						[Vector3.ZERO, Vector3(0, -v * 0.04, -v * 0.14)],
						[Vector3(v * 0.035, v * 0.04, v * 0.22), Vector3(v * 0.028, v * 0.035, v * 0.2)],
						mat_barbel, "Barbel")
				else:
					_add_voxel_to(head, Vector3(x_side * x_off * v * hp, barbel_y, barbel_z),
						Vector3(v * 0.06, v * 0.08, v * 0.25), mat_barbel)
		if barbel_count % 2 == 1:
			_add_voxel_to(head, Vector3(0, barbel_y - v * 0.05, barbel_z),
				Vector3(v * 0.06, v * 0.08, v * 0.25), mat_barbel)
	# Predator specializations:
	# - snail_predator: thicker crusher jaw / head profile
	# - shrimp_predator: longer rostrum for pecking in tight cover
	if snail_predator:
		var mat_jaw := _make_mat(accent_color.lightened(0.08))
		_add_voxel_to(head, Vector3(0, mouth_y - v * 0.08, -3.02 * v),
			Vector3(v * 0.50 * hp, v * 0.24 * hp, v * 0.28 * hp), mat_jaw)
		_add_voxel_to(head, Vector3(0, mouth_y + v * 0.12, -2.98 * v),
			Vector3(v * 0.42 * hp, v * 0.14 * hp, v * 0.25 * hp), mat_jaw)
	if shrimp_predator:
		var mat_rostrum := _make_mat(base_color.lightened(0.20))
		_add_voxel_to(head, Vector3(0, mouth_y * 0.3, -3.45 * v),
			Vector3(v * 0.18 * hp, v * 0.16 * hp, v * 0.55 * hp), mat_rostrum)

	# ---- BODY MID (gentle counter-wag) - thickest part of the fish ----
	_body_mid_pivot = Node3D.new()
	_body_mid_pivot.name = "BodyMid"
	_body_mid_pivot.position = Vector3(0, 0, -1.5 * v)
	_bank_pivot.add_child(_body_mid_pivot)
	# Everything placed on the body from here on - segments, accents, every
	# stripe, bar and spot - is squashed by the same depth profile along the
	# fish's length (_body_depth_profile), so the body is deepest just behind
	# the head and tapers to the tail, and the markings taper with it.
	_taper_v = v
	# Segments at z offsets 0, v, 2v (back along the body from the pivot).
	# ventral_profile shifts the belly center DOWN for round-bellied species
	# (puffer); back_arch lifts the top center UP for hump-backed species
	# (angelfish). Together these let one skeleton produce visibly different
	# silhouettes.
	var seg_widths: Array[float] = [1.15, 1.20, 1.0]
	var round_hull: bool = body_shape in ["fusiform", "sagittiform"]
	var hull_hs: float = v * FaunaVoxelBuilder.HALF_STEP
	var hull_qs: float = v * FaunaVoxelBuilder.QUARTER_STEP
	for i in seg_widths.size():
		var bw: float = seg_widths[i]
		var bs: float = v * bw
		var bz: float = i * v
		var body_h: float = bs * stage_body_depth
		# Main body voxel. Slightly off-center if ventral_profile != back_arch.
		var body_y_offset: float = (back_arch - ventral_profile) * v * 0.15
		_add_voxel_to(_body_mid_pivot, Vector3(0, body_y_offset, bz),
			Vector3(bs * 0.95, body_h, v), mat_body)
		# Top accent - pushed up by back_arch.
		var dorsal_off := Vector3.ZERO
		var ventral_off := Vector3.ZERO
		if round_hull:
			var along: float = float(i) / maxf(float(seg_widths.size() - 1), 1.0)
			dorsal_off = Vector3(0, hull_qs * 0.35, hull_qs * lerpf(-0.35, 0.35, along))
			ventral_off = Vector3(0, -hull_qs * 0.35, hull_qs * lerpf(0.35, -0.35, along))
			if i == 1:
				dorsal_off.x += hull_hs * 0.12
				ventral_off.x += hull_hs * 0.12
		_add_voxel_to(_body_mid_pivot, Vector3(0, body_h * 0.5 * back_arch, bz),
			Vector3(bs * 0.55, v * 0.25 * stage_body_depth, v), mat_top, dorsal_off)
		# Belly accent - pushed down by ventral_profile.
		_add_voxel_to(_body_mid_pivot, Vector3(0, -body_h * 0.5 * ventral_profile, bz),
			Vector3(bs * 0.55, v * 0.25 * stage_body_depth, v), mat_belly, ventral_off)
		_add_voxel_to(_body_mid_pivot, Vector3(bs * 0.42, body_y_offset + body_h * 0.08, bz),
			Vector3(v * 0.1, v * 0.14 * stage_body_depth, v * 0.85), mat_flank)
		_add_voxel_to(_body_mid_pivot, Vector3(-bs * 0.42, body_y_offset + body_h * 0.08, bz),
			Vector3(v * 0.1, v * 0.14 * stage_body_depth, v * 0.85), mat_flank)
	# VISUAL_TRUTH #235 — glass catfish: translucent hull, opaque spine + gut sac.
	if species == "glass_cat":
		var mat_spine: ShaderMaterial = _make_mat(Color8(108, 118, 124))
		var mat_gut_sac: ShaderMaterial = _make_mat(Color8(186, 194, 202))
		for i in seg_widths.size():
			var bz_gc: float = i * v
			_add_voxel_to(_body_mid_pivot, Vector3(0.0, v * 0.06, bz_gc),
				Vector3(v * 0.11, v * 0.09, v * 0.9), mat_spine)
			if i == 1:
				_add_voxel_to(_body_mid_pivot, Vector3(v * 0.15, -v * 0.14, bz_gc + v * 0.12),
					Vector3(v * 0.24, v * 0.2, v * 0.42), mat_gut_sac)
	# VISUAL_TRUTH #237 — yolk-sac bulge while still at newborn scale (~0.22).
	if maturity == MATURITY_FRY and _maturity_scale() <= FishGrowth.NEWBORN + 0.03:
		var mat_yolk := _make_mat(Color(1.0, 0.86, 0.50).lerp(belly_col, 0.10))
		var yolk_drop: float = v * stage_body_depth * (0.44 + ventral_profile * 0.14)
		_add_voxel_to(_body_mid_pivot, Vector3(0, -yolk_drop, v * 0.38),
			Vector3(v * 0.36, v * 0.28, v * 0.34), mat_yolk)
	if birthmark != "":
		_add_voxel_to(_body_mid_pivot, Vector3(v * 0.48, v * 0.1, v * 0.6),
			Vector3(v * 0.16, v * 0.16, v * 0.16),
			_make_mat(accent_color.lerp(Color(0.55, 0.32, 0.62), 0.65)))
	# Body-shape silhouette pass. Adds extra voxels ON TOP of the standard
	# seg_widths skeleton to push the silhouette into one of four classic
	# fish shapes:
	#   compressed   tall narrow disc (angelfish - vertical extension
	#                voxels above + below the body center)
	#   globiform    spherical (puffer - wraparound voxels filling out
	#                the front/rear hemispheres into a ball)
	#   anguilliform eel-like (loach - extra tail-ward filler so the
	#                long body reads continuous, not segmented)
	#   fusiform     default torpedo - no extras (do nothing)
	match body_shape:
		"compressed":
			# Overlapping contour bands follow the segment widths. Fixed-height
			# detached blocks made compressed fish look like floating fins.
			# body_depth_factor supplies the species' final disc height.
			for i in seg_widths.size():
				var bw_c: float = seg_widths[i]
				var bz_c: float = i * v
				_add_voxel_to(_body_mid_pivot,
					Vector3(0, v * bw_c * 0.48 * back_arch, bz_c),
					Vector3(v * bw_c * 0.55, v * bw_c * 0.62, v * 1.02), mat_top)
				_add_voxel_to(_body_mid_pivot,
					Vector3(0, -v * bw_c * 0.48 * ventral_profile, bz_c),
					Vector3(v * bw_c * 0.55, v * bw_c * 0.62, v * 1.02), mat_belly)
		"globiform":
			# Sphere body: add front + rear cap voxels plus lateral
			# bulge voxels so the puffer reads round instead of as 3
			# stacked boxes.
			_add_voxel_to(_body_mid_pivot, Vector3(0, 0, -v * 0.8),
				Vector3(v * 1.35, v * 1.25, v * 0.9), mat_body)
			_add_voxel_to(_body_mid_pivot, Vector3(0, 0, v * 2.6),
				Vector3(v * 1.15, v * 1.05, v * 0.8), mat_body)
			# Top + bottom caps.
			_add_voxel_to(_body_mid_pivot, Vector3(0, v * 0.85, v * 1.0),
				Vector3(v * 1.1, v * 0.35, v * 1.7), mat_top)
			_add_voxel_to(_body_mid_pivot, Vector3(0, -v * 0.85, v * 1.0),
				Vector3(v * 1.1, v * 0.35, v * 1.7), mat_belly)
			# Lateral cheeks for that puffed-out width.
			_add_voxel_to(_body_mid_pivot, Vector3(v * 1.2, 0, v * 1.0),
				Vector3(v * 0.55, v * 1.15, v * 1.5), mat_body)
			_add_voxel_to(_body_mid_pivot, Vector3(-v * 1.2, 0, v * 1.0),
				Vector3(v * 0.55, v * 1.15, v * 1.5), mat_body)
		"anguilliform":
			# Eel-like: extend the body further rearward with two extra
			# tail-ward segments so the loach silhouette reads as a
			# continuous tube, not 3 boxes + a tail.
			# #65: hang the rear segments on soft chain links so the 7-joint
			# body plan actually flexes between mid and caudal.
			_add_soft_chain(_body_mid_pivot, Vector3(0, 0, v * 2.6), 3, "body", 0.8, 1,
				[Vector3.ZERO, Vector3(0, 0, v * 1.25), Vector3(0, 0, v * 1.15)],
				[Vector3(v * 0.7, v * 0.55, v * 0.85), Vector3(v * 0.58, v * 0.48, v * 0.8),
					Vector3(v * 0.48, v * 0.4, v * 0.75)],
				mat_body, "SpineSeg")
		"depressed":
			# Dorsoventrally flattened bottom-hugger (rays, flatfish, plecos,
			# hillstream loaches). Wide low lateral shelves run the body length;
			# pairs with a high body_width_factor + low body_depth_factor.
			for i in seg_widths.size():
				var bw_d: float = seg_widths[i]
				var bz_d: float = i * v
				for x_side in [-1.0, 1.0]:
					_add_voxel_to(_body_mid_pivot,
						Vector3(x_side * v * bw_d * 0.8, -v * 0.2, bz_d),
						Vector3(v * bw_d * 0.95, v * 0.18, v * 0.95), mat_body)
			# A broad flat pectoral shelf near the head reads as ray "wings".
			for x_side in [-1.0, 1.0]:
				_add_voxel_to(_body_mid_pivot,
					Vector3(x_side * v * 0.85, -v * 0.1, -v * 0.2),
					Vector3(v * 0.7, v * 0.18, v * 0.9), mat_top)
		"sagittiform":
			# Pike / gar / needlefish: long cylindrical body carrying its mass
			# forward with a long rear taper. Pairs with a long snout + high
			# body_elongation; the dorsal sits far back (see dorsal placement).
			_add_voxel_to(_body_mid_pivot, Vector3(0, 0, v * 3.1),
				Vector3(v * 0.9, v * 0.85, v), mat_body)
			_add_voxel_to(_body_mid_pivot, Vector3(0, 0, v * 4.0),
				Vector3(v * 0.78, v * 0.72, v), mat_body)
		"ribbon":
			# Ribbon eel / knifefish: very long thin near-uniform tube with a
			# continuous low fin ridge instead of discrete dorsal/anal fins.
			for ri in 4:
				_add_voxel_to(_body_mid_pivot, Vector3(0, 0, v * (3.0 + ri * 0.95)),
					Vector3(v * 0.62, v * 0.66, v), mat_body)
			var mat_ribbon := _make_mat(base_color.darkened(0.18))
			for ri in 6:
				var rz: float = v * (0.4 + ri * 0.9)
				_add_voxel_to(_body_mid_pivot, Vector3(0, v * 0.55, rz),
					Vector3(v * 0.08, v * 0.3, v * 0.7), mat_ribbon)
				_add_voxel_to(_body_mid_pivot, Vector3(0, -v * 0.55, rz),
					Vector3(v * 0.08, v * 0.3, v * 0.7), mat_ribbon)
		_:
			pass  # fusiform - no extra voxels
	# Silhouette readability (#83): dorsal/ventral value anchors so zoomed-out
	# side views still read body mass by value alone at 384×216.
	var mat_sil_edge := _make_mat(base_color.darkened(0.58))
	for i in seg_widths.size():
		var bw_s: float = seg_widths[i]
		var bz_s: float = i * v
		_add_voxel_to(_body_mid_pivot,
			Vector3(0, v * bw_s * 0.58 * back_arch, bz_s),
			Vector3(v * bw_s * 0.40, v * 0.11, v * 0.50), mat_sil_edge)
		_add_voxel_to(_body_mid_pivot,
			Vector3(0, -v * bw_s * 0.58 * ventral_profile, bz_s),
			Vector3(v * bw_s * 0.36, v * 0.11, v * 0.50), mat_sil_edge)
	# Ventral sucker / oral disc: a wide flat pale disc under the front belly.
	# Plecos, gobies, hillstream loaches and remoras anchor to surfaces with it.
	if ventral_sucker:
		# Named disc pivot so #319 can rasp it while attached.
		var sucker := Node3D.new()
		sucker.name = "SuckerDisc"
		sucker.position = Vector3(0, -v * 0.62 * ventral_profile, -v * 0.4)
		_body_mid_pivot.add_child(sucker)
		var mat_sucker := _make_mat(base_color.darkened(0.28).lerp(accent_color, 0.18))
		_add_voxel_to(sucker, Vector3.ZERO,
			Vector3(v * 1.05, v * 0.16, v * 1.1), mat_sucker)
		_add_voxel_to(sucker, Vector3(0, -v * 0.08, 0),
			Vector3(v * 0.7, v * 0.12, v * 0.75), mat_belly)

	# Armor plates: cory-style lateral plating. Drawn as 4 thin dark vertical
	# bars across the lateral midline. Stacks ON TOP of pattern_type, so a
	# cory with vertical bars + armor reads as a peppered fish in armor.
	_add_voxel_to(head, Vector3(0, v * 0.05 * hp, -1.85 * v),
		Vector3(v * 0.9 * hp, v * 0.55 * hp, v * 0.07), mat_gill)
	if armor_plates:
		for i in seg_widths.size():
			var plate_col: Color = base_color.darkened(0.48 if i % 2 == 0 else 0.22)
			var mat_armor := _make_mat(plate_col)
			for x_side in [-1.0, 1.0]:
				_add_voxel_to(_body_mid_pivot, Vector3(x_side * v * 0.52, 0, i * v),
					Vector3(v * 0.08, v * 0.95, v * 0.22), mat_armor)
				_add_voxel_to(_body_mid_pivot,
					Vector3(x_side * v * 0.52, 0, i * v + v * 0.45),
					Vector3(v * 0.08, v * 0.95, v * 0.22), mat_armor)
	if snail_predator or shrimp_predator:
		var mat_pred := _make_mat(accent_color.lightened(0.18))
		var ridge_y: float = v * (0.52 if snail_predator else 0.42)
		for i in seg_widths.size():
			_add_voxel_to(_body_mid_pivot, Vector3(0, ridge_y, i * v),
				Vector3(v * 0.12, v * 0.12, v * 0.55), mat_pred)
	# Morphological elaboration from existing architecture genes:
	#   - long fins => trailing flank streamers
	#   - fast cruisers => caudal keels near peduncle
	#   - older lineages => dorsal ornament nubs
	if fin_length_factor > 1.15:
		# Veil streamers (#223): a three-link chain on each flank so betta /
		# fancy-guppy fins billow and settle instead of sticking out rigid.
		var mat_stream := _make_mat(accent_color.lightened(0.10))
		var link_n: int = clampi(2 + int((fin_length_factor - 1.15) * 2.0), 2, 3)
		var link_pos: Array = []
		var link_size: Array = []
		for i in link_n:
			link_pos.append(Vector3(0, 0, v * 0.45))
			link_size.append(Vector3(v * 0.06, v * (0.18 - float(i) * 0.02), v * 0.5))
		for x_side in [-1.0, 1.0]:
			var veil_locals: Array = [Vector3.ZERO]
			for i in range(1, link_n):
				veil_locals.append(link_pos[i] if i < link_pos.size() else Vector3(0, 0, v * 0.45))
			var stream_root: Vector3 = Vector3(x_side * v * 0.68, -v * 0.02, v * 0.2)
			_add_soft_chain(_body_mid_pivot, stream_root,
				link_n, "veil", 0.7, 1,
				veil_locals, link_size, mat_stream, "Veil")
			if finnage > 1.0:
				for depth_off in FishVoxel.veil_depth_offsets(v):
					_add_soft_chain(_body_mid_pivot, stream_root + depth_off,
						link_n, "veil", 0.68, 1,
						veil_locals, link_size, mat_stream, "VeilDepth")
	if max_speed > 1.75 or dart_speed_mult > 1.85:
		var mat_keel := _make_mat(base_color.darkened(0.40))
		for x_side in [-1.0, 1.0]:
			_add_voxel_to(_body_mid_pivot, Vector3(x_side * v * 0.56, 0, v * 2.35),
				Vector3(v * 0.08, v * 0.32, v * 0.55), mat_keel)
	if generation >= 3 and dorsal_height_factor > 1.05 and not dorsal_absent:
		var mat_orn := _make_mat(accent_color.lightened(0.20))
		var ornament_n: int = clampi(1 + int(generation / 4.0), 1, 4)
		for i in ornament_n:
			var z: float = (0.25 + float(i) * 0.55) * v
			_add_voxel_to(_body_mid_pivot, Vector3(0, v * 0.95, z),
				Vector3(v * 0.08, v * 0.18, v * 0.16), mat_orn)
	# Scale rows — subtle alternating lateral flecks between macro patterns.
	# They are near-camera detail; the distance pass fades them out.
	_lod_paint_role = "macro"
	_paint_scale_rows(_body_mid_pivot, v, seg_widths.size(), mat_marking)
	_lod_paint_role = "body"
	if gravid_spot and sex == 1:
		# Livebearer gravid spot: the dark patch on the rear belly above the
		# anal fin, the easiest way to tell a female guppy at a glance.
		var mat_gravid := _make_mat(base_color.darkened(0.66))
		var gz: float = float(maxi(1, seg_widths.size() - 1)) * v * 0.70
		for x_side in [-1.0, 1.0]:
			_add_voxel_to(_body_mid_pivot,
				Vector3(x_side * v * 0.50 * body_width_factor, -v * 0.24 * ventral_profile, gz),
				Vector3(v * 0.10, v * 0.30, v * 0.44), mat_gravid)
	# Lateral pattern. The discrete pattern_type chooses the macro layout; the
	# continuous modulators (scale / intensity / density / coverage / contrast)
	# reshape it, and an optional secondary motif blends in on top so a lineage
	# can carry two patterns at once (stripes + faint spots, bars + mottling, ...).
	_lod_paint_role = "pattern"
	_paint_lateral_pattern(pattern_type, _body_mid_pivot, v, seg_widths.size(),
		mat_accent, mat_marking, 1.0)
	if pattern_type_b >= 0 and pattern_type_b != pattern_type and pattern_blend > 0.12:
		_paint_lateral_pattern(pattern_type_b, _body_mid_pivot, v, seg_widths.size(),
			mat_accent, mat_marking, clampf(pattern_blend, 0.3, 0.85))
	_lod_paint_role = "body"
	# Caudal eye-spot (ocellus): a ringed marking near the tail base. Many
	# cichlids + some tetras carry one as a false-eye predator deterrent.
	if eye_spot:
		var mat_ocellus_ring := _make_mat(base_color.darkened(0.6))
		for x_side in [-1.0, 1.0]:
			_add_voxel_to(_body_mid_pivot, Vector3(x_side * v * 0.5, v * 0.05, v * 2.35),
				Vector3(v * 0.16, v * 0.46, v * 0.46), mat_ocellus_ring)
			_add_voxel_to(_body_mid_pivot, Vector3(x_side * v * 0.52, v * 0.05, v * 2.35),
				Vector3(v * 0.14, v * 0.26, v * 0.26), mat_marking)
	# Extra dots scattered on top of the body (independent decorative trait).
	for i in color_dot_count:
		var zoff: float = (float(i) / float(maxi(1, color_dot_count - 1)) - 0.5) * v * 2.0
		var xside: float = (-1.0 if i % 2 == 0 else 1.0) * v * 0.55
		_add_voxel_to(_body_mid_pivot, Vector3(xside, v * 0.35, zoff),
			Vector3(v * 0.2, v * 0.2, v * 0.2), mat_accent)
	# Dorsal fin (top) - pivoted at its base so it can sway lazily.
	# Height scaled by dorsal_height_factor so long-dorsal phenotype is visible.
	var dh: float = dorsal_height_factor
	_dorsal_pivot = Node3D.new()
	_dorsal_pivot.name = "DorsalPivot"
	_dorsal_pivot.position = Vector3(0, v * 0.75 * _body_depth_profile(v * 1.0), v * 1.0)
	_body_mid_pivot.add_child(_dorsal_pivot)
	if not dorsal_absent:
		var ray_n: int = 3 if dh <= 0.75 else 4
		var sail: float = 1.3 if dh >= 1.5 else (0.55 if dh <= 0.75 else 1.0)
		var spike: bool = dh > 1.15 and dorsal_length_factor < 0.95
		_lod_paint_role = "detail"
		for r in ray_n:
			var rz: float = lerpf(-0.15, 0.85, float(r) / float(maxi(1, ray_n - 1))) * v
			var spike_k: float = 0.35 if spike and r != ray_n - 2 else 1.0
			var ray_h: float = v * (0.12 + 0.10 * float(r)) * dh * sail * spike_k
			var ray_mat: Material = mat_fin_root if r < ray_n - 1 else mat_fin_tip
			if species == "ram" and r == 0:
				ray_mat = _make_mat(Color8(16, 14, 18))
			_add_dorsal_fin_voxel(Vector3(0, ray_h, rz),
				Vector3(v * 0.07, v * (0.18 + 0.06 * float(r)) * dh * sail * spike_k, v * 0.32), ray_mat)
			if r == ray_n - 1:
				_add_dorsal_fin_voxel(Vector3(0, ray_h + v * 0.12 * dh, rz),
					Vector3(v * 0.05, v * 0.06, v * 0.2), mat_fin_edge)
		_lod_paint_role = "body"
		if species == "reedfish" or species == "ropefish":
			var finlets: int = 6 if species == "ropefish" else 4
			var finlet_mat := _make_mat(base_color.darkened(0.08))
			for i in finlets:
				_add_voxel_to(_body_mid_pivot, Vector3(0, v * 0.7, v * (0.35 + float(i) * 0.42)),
					Vector3(v * 0.08, v * 0.18, v * 0.1), finlet_mat)
		# Long-based dorsal: stretch the dorsal's base fore-and-aft along the back
		# (plecos, bichirs, oscars, knifefish). Scales with dorsal_length_factor.
		if dorsal_length_factor > 1.05:
			var dlen: float = dorsal_length_factor
			var dn: int = clampi(1 + int((dlen - 1.0) * 3.0), 1, 5)
			for i in dn:
				var dz: float = lerpf(-0.5, 1.2, float(i) / float(maxi(1, dn - 1))) * v * dlen
				_add_dorsal_fin_voxel(Vector3(0, v * 0.18 * dh, dz),
					Vector3(v * 0.12, v * 0.34 * dh, v * 0.5), mat_fin)
		# Second (soft) dorsal: a separate fin block set behind the first. The
		# spiny + soft two-dorsal arrangement of most perciforms — gobies,
		# cichlids, bass, the majority of marine fish. Static (a soft dorsal
		# barely moves), so it needs no animation pivot.
		if second_dorsal:
			_dorsal2_pivot = Node3D.new()
			_dorsal2_pivot.name = "Dorsal2"
			_dorsal2_pivot.position = Vector3(0, v * 0.75 * _body_depth_profile(v * 1.95), v * 1.95)
			_body_mid_pivot.add_child(_dorsal2_pivot)
			_add_voxel_to(_dorsal2_pivot, Vector3(0, v * 0.16 * dh, 0),
				Vector3(v * 0.13, v * 0.3 * dh, v * 0.7), mat_fin_accent)
			_add_voxel_to(_dorsal2_pivot, Vector3(0, v * 0.34 * dh, v * 0.12),
				Vector3(v * 0.1, v * 0.2 * dh, v * 0.4), mat_fin_tip)
	# Anal fin (bottom). Default = small nub (anal_fin_length_factor < 1.0).
	# When the factor is high, build a long trailing fin that mirrors the
	# dorsal - this is what defines the angelfish + betta silhouette where
	# the dorsal and anal fins extend symmetrically into long fans.
	_anal_pivot = Node3D.new()
	_anal_pivot.name = "AnalPivot"
	_anal_pivot.position = Vector3(0, -v * 0.65 * _body_depth_profile(v * 1.6), v * 1.6)
	_body_mid_pivot.add_child(_anal_pivot)
	var afl: float = anal_fin_length_factor
	_add_anal_fin_voxel(Vector3(0, -v * 0.2 * afl, 0),
		Vector3(v * 0.12, v * 0.35 * afl, v * 0.7), mat_fin)
	if afl >= 1.0:
		# Trailing voxels stretch BACK along Z, sweeping downward with the
		# magnitude of afl. Two segments give the fin a tapered profile.
		_add_anal_fin_voxel(Vector3(0, -v * 0.45 * afl, v * 0.3),
			Vector3(v * 0.11, v * 0.4 * afl, v * 0.65), mat_fin)
		_add_anal_fin_voxel(Vector3(0, -v * 0.85 * afl, v * 0.65),
			Vector3(v * 0.10, v * 0.45 * afl, v * 0.5), mat_fin)
	# VISUAL_TRUTH #223 — adipose fin nub (static one cell on BodyMid dorsal rear).
	if adipose_fin or _species_wants_adipose_nub():
		_add_voxel_to(_body_mid_pivot, Vector3(0, v * 0.72, v * 2.2),
			Vector3(v * 0.08, v * 0.18, v * 0.22), mat_fin_accent)
	# Pectoral fins on both sides - each gets its own pivot so they can
	# flutter independently like a real fish's hovering stroke.
	var pec_r: float = float(asym["pec_r"])
	var pec_l: float = float(asym["pec_l"])
	_pec_right_pivot = Node3D.new()
	_pec_right_pivot.name = "PecRight"
	_pec_right_pivot.position = Vector3(v * 0.55, -v * 0.1, v * 0.2)
	_body_mid_pivot.add_child(_pec_right_pivot)
	_add_voxel_to(_pec_right_pivot, Vector3(v * 0.1, 0, 0),
		Vector3(v * 0.12, v * 0.25 * pec_r, v * 0.5 * pec_r), mat_pec)
	_add_voxel_to(_pec_right_pivot, Vector3(v * 0.16, v * 0.08, -v * 0.02),
		Vector3(v * 0.04, v * 0.16, v * 0.28), mat_fin_edge)
	_pec_left_pivot = Node3D.new()
	_pec_left_pivot.name = "PecLeft"
	_pec_left_pivot.position = Vector3(-v * 0.55, -v * 0.1, v * 0.2)
	_body_mid_pivot.add_child(_pec_left_pivot)
	_add_voxel_to(_pec_left_pivot, Vector3(-v * 0.1, 0, 0),
		Vector3(v * 0.12, v * 0.25 * pec_l, v * 0.5 * pec_l), mat_pec)
	_add_voxel_to(_pec_left_pivot, Vector3(-v * 0.16, v * 0.08, -v * 0.02),
		Vector3(v * 0.04, v * 0.16, v * 0.28), mat_fin_edge)
	# Pelvic fins (#379): hang under the belly just behind the pectorals.
	# Bottom fish use them as a rest tripod later (#380); gouramis replace
	# them with long feelers on the same pivots (#228 foundation).
	_pelvic_right_pivot = Node3D.new()
	_pelvic_right_pivot.name = "PelvicR"
	_pelvic_right_pivot.position = Vector3(v * 0.22, -v * 0.55 * ventral_profile, v * 0.55)
	_body_mid_pivot.add_child(_pelvic_right_pivot)
	_pelvic_left_pivot = Node3D.new()
	_pelvic_left_pivot.name = "PelvicL"
	_pelvic_left_pivot.position = Vector3(-v * 0.22, -v * 0.55 * ventral_profile, v * 0.55)
	_body_mid_pivot.add_child(_pelvic_left_pivot)
	if ventral_feelers:
		# Living feelers (#228): two-link veil chains hanging from the pelvic
		# roots so they trail at speed and settle when the fish stops.
		var feeler_color: Color = Color(0.9, 0.88, 0.78, 0.5)
		var mat_feeler := VoxelMat.make_translucent(feeler_color)
		for pivot in [_pelvic_left_pivot, _pelvic_right_pivot]:
			_add_soft_chain(pivot, Vector3(0, -v * 0.2, 0), 2, "veil", 0.65, 0,
				[Vector3.ZERO, Vector3(0, -v * 0.65, v * 0.18)],
				[Vector3(v * 0.03, v * 0.85, v * 0.04), Vector3(v * 0.025, v * 0.7, v * 0.035)],
				mat_feeler, "Feeler")
	else:
		_add_voxel_to(_pelvic_right_pivot, Vector3(v * 0.04, -v * 0.18, v * 0.05),
			Vector3(v * 0.10, v * 0.28, v * 0.36), mat_fin)
		_add_voxel_to(_pelvic_left_pivot, Vector3(-v * 0.04, -v * 0.18, v * 0.05),
			Vector3(v * 0.10, v * 0.28, v * 0.36), mat_fin)

	# ---- TAIL (strong wag) - tail base at the rear of the body ----
	_tail_pivot = Node3D.new()
	_tail_pivot.name = "TailPivot"
	_tail_pivot.position = Vector3(0, 0, 1.5 * v)
	_bank_pivot.add_child(_tail_pivot)
	_tail_rest_z = _tail_pivot.position.z
	_mid_rest_z = _body_mid_pivot.position.z if _body_mid_pivot != null else -1.5 * v
	_head_rest_pos = _head_pivot.position if _head_pivot != null else Vector3.ZERO
	# Tail peduncle: the waist in front of the tail. At three pixels tall the
	# pinch between body and caudal fin is the strongest single cue that the
	# shape is a fish, so it is narrower than the body's last segment by a
	# clear step rather than the near-flush 0.6 it was.
	var ped_lateral: float = v * 0.44
	var ped_depth: float = v * PEDUNCLE_DEPTH * _peduncle_depth_scale()
	if body_shape == "fusiform" or body_shape == "sagittiform":
		# VISUAL_TRUTH #250 — half-voxel vertical taper ("wrist") ahead of the caudal.
		var wrist_hs: float = v * FaunaVoxelBuilder.HALF_STEP
		_add_voxel_to(_body_mid_pivot, Vector3(0, 0, 2.22 * v),
			Vector3(ped_lateral * 1.08, ped_depth * 0.94, v * 0.86), mat_peduncle,
			Vector3(0, -wrist_hs * 0.42, 0))
		ped_depth *= 0.84
		ped_lateral *= 0.96
	_add_voxel_to(_tail_pivot, Vector3(0, 0, 0),
		Vector3(ped_lateral, ped_depth, v), mat_peduncle)
	# Healed caudal nick — a notch of body-dark punched into one side of the
	# peduncle on roughly a fifth of individuals. Reads as a survived
	# encounter rather than a modelling error, and it is the cheapest possible
	# cue that this particular fish has a history.
	if bool(asym["nick"]):
		_add_voxel_to(_tail_pivot,
			Vector3(float(asym["nick_side"]) * v * 0.22,
				float(asym["nick_y"]) * v, v * 0.28),
			Vector3(v * 0.14, v * 0.16, v * 0.20), mat_belly)
	# Tail fin shape — templates picked by `tail_shape` (0–9). Each uses
	# fin_length_factor for overall size + tail_fork_depth for fork spread.
	var fl: float = fin_length_factor
	var tf: float = tail_fork_depth
	# Tail voxels use mat_tail (the bright zone). Dorsal / anal / pectorals
	# above continue to use mat_fin.
	if double_tail:
		# Two laterally separated caudal fans, each with upper/lower lobes.
		for side: float in [-1.0, 1.0]:
			for strip in 6:
				var t: float = float(strip + 1) / 6.0
				var z: float = v * (0.35 + t * 1.75 * fl)
				var x: float = side * v * t * 0.72
				for lobe: float in [-1.0, 1.0]:
					_add_voxel_to(_tail_pivot, Vector3(x, lobe * v * t * 0.65, z),
						Vector3(v * 0.12, v * (0.28 + t * 0.65), v * fl * 0.34), mat_tail)
	else:
		match tail_shape:
			1:  # fan / round — a continuous widening membrane, not floating plates
				var fan_length: float = v * 0.95 * fl * maxf(1.0, finnage)
				var fan_step: float = fan_length / 6.0
				# Pigment is denser near the root; the outer membrane is thinner.
				# Three cached tones give the fan structure without noisy speckles.
				var root_color: Color = effective_tail.darkened(0.22)
				root_color.a = 0.78
				var edge_color: Color = effective_tail.lerp(base_color, 0.16).lightened(0.10)
				edge_color.a = 0.52
				var mat_root := VoxelMat.make_translucent(root_color)
				var mat_edge := VoxelMat.make_translucent(edge_color)
				for strip in 6:
					var progress: float = float(strip + 1) / 6.0
					var half_height: float = v * lerpf(0.28, 1.15 * maxf(1.0, finnage), progress)
					# Round the outer corners while retaining a broad guppy fan.
					if strip == 5:
						half_height *= 0.88
					var membrane_mat: Material = mat_root if strip < 2 else (mat_edge if strip == 5 else mat_tail)
					var strip_z: float = v * 0.35 + (float(strip) + 0.5) * fan_step
					_add_voxel_to(_tail_pivot, Vector3(0, 0, strip_z),
						Vector3(v * lerpf(0.14, 0.08, progress), half_height * 2.0,
							fan_step + v * 0.08), membrane_mat)
					# A single central ray reads at game scale; the stepped fan edge
					# supplies the other rays without adding a mesh of tiny lines.
					_add_voxel_to(_tail_pivot, Vector3(0, 0, strip_z),
						Vector3(v * 0.15, v * 0.09, fan_step + v * 0.08), mat_root)
			2:  # lyre - long top + bottom trailing rays
				_add_tail_fin_voxel(Vector3(0, v * 0.35 * tf, v * (0.8 * fl)),
					Vector3(v * 0.13, v * 0.35, v * (0.5 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, -v * 0.35 * tf, v * (0.8 * fl)),
					Vector3(v * 0.13, v * 0.35, v * (0.5 * fl)), mat_tail)
				_add_tail_fin_voxel(
					Vector3(0, v * (1.1 * fl * tf), v * (1.7 * fl)),
					Vector3(v * 0.12, v * (0.5 * fl), v * (0.7 * fl)), mat_tail)
				_add_tail_fin_voxel(
					Vector3(0, v * (-1.1 * fl * tf), v * (1.7 * fl)),
					Vector3(v * 0.12, v * (0.5 * fl), v * (0.7 * fl)), mat_tail)
			3:  # square paddle — short and tall, so it is not a lance
				_add_tail_fin_voxel(Vector3(0, 0, v * (0.5 * fl)),
					Vector3(v * 0.16, v * 1.55, v * (0.38 * fl)), mat_tail)
			4:  # lunate / crescent — fast pelagic cruisers (tuna, jacks)
				# Stiff narrow crescent: long swept tips top + bottom, pinched
				# centre. tail_fork_depth widens the spread of the tips.
				_add_tail_fin_voxel(Vector3(0, v * (0.9 * fl * tf), v * (1.0 * fl)),
					Vector3(v * 0.12, v * (0.7 * fl), v * (0.45 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, v * (-0.9 * fl * tf), v * (1.0 * fl)),
					Vector3(v * 0.12, v * (0.7 * fl), v * (0.45 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, v * (1.5 * fl * tf), v * (1.75 * fl)),
					Vector3(v * 0.1, v * (0.5 * fl), v * (0.35 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, v * (-1.5 * fl * tf), v * (1.75 * fl)),
					Vector3(v * 0.1, v * (0.5 * fl), v * (0.35 * fl)), mat_tail)
			5:  # lanceolate — single pointed spear (many gobies, blennies, eels)
				_add_tail_fin_voxel(Vector3(0, 0, v * (0.9 * fl)),
					Vector3(v * 0.15, v * 0.7, v * (0.6 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, 0, v * (1.5 * fl)),
					Vector3(v * 0.12, v * 0.32, v * (0.55 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, 0, v * (2.55 * fl)),
					Vector3(v * 0.08, v * 0.07, v * (0.38 * fl)), mat_tail)
			6:  # deep-fork lyre — long outer lobes, wide central notch (scissortails)
				for fork_i in 4:
					var fork_y: float = lerpf(0.65, 1.55, float(fork_i) / 3.0) * tf
					var fork_z: float = lerpf(0.85, 1.55, float(fork_i) / 3.0) * fl
					_add_tail_fin_voxel(Vector3(0, v * fork_y, v * fork_z),
						Vector3(v * 0.10, v * 0.20, v * (0.36 + 0.06 * float(fork_i))), mat_tail)
					_add_tail_fin_voxel(Vector3(0, -v * fork_y, v * fork_z),
						Vector3(v * 0.10, v * 0.20, v * (0.36 + 0.06 * float(fork_i))), mat_tail)
				_add_tail_fin_voxel(Vector3(0, v * (1.85 * fl * tf), v * (2.0 * fl)),
					Vector3(v * 0.09, v * (0.42 * fl), v * (0.38 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, v * (-1.85 * fl * tf), v * (2.0 * fl)),
					Vector3(v * 0.09, v * (0.42 * fl), v * (0.38 * fl)), mat_tail)
			7:  # pintail — one long central ray, shallow upper/lower prongs
				_add_tail_fin_voxel(Vector3(0, v * 0.22 * tf, v * (0.72 * fl)),
					Vector3(v * 0.12, v * 0.18, v * (0.34 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, -v * 0.22 * tf, v * (0.72 * fl)),
					Vector3(v * 0.12, v * 0.18, v * (0.34 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, 0, v * (1.35 * fl)),
					Vector3(v * 0.14, v * 0.55, v * (0.62 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, 0, v * (2.05 * fl)),
					Vector3(v * 0.10, v * 0.28, v * (0.48 * fl)), mat_tail)
			8:  # spade — broad rounded paddle tapering to a soft point
				for strip in 5:
					var progress: float = float(strip + 1) / 5.0
					var half_h: float = v * lerpf(0.42, 1.05, progress)
					if strip >= 3:
						half_h *= lerpf(1.0, 0.42, float(strip - 3) / 2.0)
					var strip_z: float = v * (0.38 + float(strip) * 0.34 * fl)
					_add_tail_fin_voxel(Vector3(0, 0, strip_z),
						Vector3(v * lerpf(0.16, 0.07, progress), half_h * 2.0,
							v * (0.34 + 0.06 * progress) * fl), mat_tail)
			9:  # double-sword — extended upper + lower swords (livebearer swords)
				_add_tail_fin_voxel(Vector3(0, 0, v * (0.55 * fl)),
					Vector3(v * 0.14, v * 0.62, v * (0.42 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, v * (0.45 * tf), v * (0.95 * fl)),
					Vector3(v * 0.11, v * 0.22, v * (0.44 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, -v * (0.45 * tf), v * (0.95 * fl)),
					Vector3(v * 0.11, v * 0.22, v * (0.44 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, v * (0.55 * tf), v * (1.85 * fl)),
					Vector3(v * 0.08, v * 0.14, v * (0.78 * fl)), mat_tail)
				_add_tail_fin_voxel(Vector3(0, -v * (0.55 * tf), v * (1.85 * fl)),
					Vector3(v * 0.08, v * 0.14, v * (0.78 * fl)), mat_tail)
			_:  # 0 = forked (default) — open notch, tips apart
				for fork_i in 3:
					var fork_y: float = lerpf(0.55, 1.3, float(fork_i) / 2.0) * tf
					var fork_z: float = lerpf(0.75, 1.35, float(fork_i) / 2.0) * fl
					_add_tail_fin_voxel(Vector3(0, v * fork_y, v * fork_z),
						Vector3(v * 0.10, v * 0.22, v * (0.38 + 0.08 * float(fork_i))), mat_tail)
					_add_tail_fin_voxel(Vector3(0, -v * fork_y, v * fork_z),
						Vector3(v * 0.10, v * 0.22, v * (0.38 + 0.08 * float(fork_i))), mat_tail)
				_add_tail_fin_voxel(
					Vector3(0, v * (-0.7 * fl * tf), v * (1.4 * fl)),
					Vector3(v * 0.12, v * (0.3 * fl), v * (0.4 * fl)), mat_tail)
	# #222: trailing caudal row as a soft chain so the tip flexes after the root.
	if fin_length_factor > 0.85 and not double_tail:
		var tip_mat: Material = mat_tail
		_add_soft_chain(_tail_pivot, Vector3(0, 0, v * (0.55 + 0.55 * fl)), 2, "fin", 0.7, 1,
			[Vector3.ZERO, Vector3(0, 0, v * 0.35 * fl)],
			[Vector3(v * 0.08, v * 0.35 * fl, v * 0.28), Vector3(v * 0.06, v * 0.28 * fl, v * 0.22)],
			tip_mat, "CaudalTip")
	# #229: angelfish long ventral/dorsal filaments trail on soft chains.
	if anal_fin_length_factor > 1.15 or (body_shape == "compressed" and dorsal_height_factor > 1.2):
		var fil_mat := VoxelMat.make_translucent(Color(effective_marking.r, effective_marking.g,
			effective_marking.b, 0.55))
		if _anal_pivot != null:
			_add_soft_chain(_anal_pivot, Vector3(0, -v * 0.35 * anal_fin_length_factor, v * 0.2),
				2, "veil", 0.55, 0,
				[Vector3.ZERO, Vector3(0, -v * 0.55 * anal_fin_length_factor, v * 0.15)],
				[Vector3(v * 0.05, v * 0.7, v * 0.08), Vector3(v * 0.04, v * 0.55, v * 0.06)],
				fil_mat, "AnalFil")
		if _dorsal_pivot != null and dorsal_height_factor > 1.15 and not dorsal_absent:
			_add_soft_chain(_dorsal_pivot, Vector3(0, v * 0.4 * dorsal_height_factor, v * 0.15),
				2, "veil", 0.55, 0,
				[Vector3.ZERO, Vector3(0, v * 0.5 * dorsal_height_factor, v * 0.12)],
				[Vector3(v * 0.05, v * 0.6, v * 0.08), Vector3(v * 0.04, v * 0.45, v * 0.06)],
				fil_mat, "DorsalFil")
	# #376: small overlap fillers at the head/mid and mid/tail joints.
	if _head_pivot != null and _body_mid_pivot != null:
		_add_voxel_to(_body_mid_pivot, Vector3(0, 0, -v * 0.15),
			Vector3(v * 0.55, v * 0.55, v * 0.35), mat_body)
	if _tail_pivot != null:
		_add_voxel_to(_tail_pivot, Vector3(0, 0, -v * 0.2),
			Vector3(v * 0.4, v * 0.4, v * 0.3), mat_body)
	if caudal_stripes:
		# Rummy-nose caudal: a black bar down each lobe and one on the midline
		# with white between - three dark bars on a fork still read at 3 px.
		# 0.13 v wide, so the bars stand proud of the 0.10 v lobe both sides.
		var mat_cbar := _make_mat(Color8(16, 16, 20))
		var mat_cwhite := _make_mat(Color8(238, 240, 232))
		for side_y in [-1.0, 1.0]:
			_add_voxel_to(_tail_pivot, Vector3(0, side_y * v * 0.56 * tf, v * 1.08 * fl),
				Vector3(v * 0.13, v * 0.13, v * 0.62 * fl), mat_cbar)
			_add_voxel_to(_tail_pivot, Vector3(0, side_y * v * 0.30 * tf, v * 0.92 * fl),
				Vector3(v * 0.12, v * 0.10, v * 0.50 * fl), mat_cwhite)
		_add_voxel_to(_tail_pivot, Vector3(0, 0, v * 0.72 * fl),
			Vector3(v * 0.14, v * 0.14, v * 0.56 * fl), mat_cbar)
	if color_dot_count > 0 and _dorsal_pivot != null and _tail_pivot != null and not dorsal_absent:
		for i in color_dot_count:
			_add_voxel_to(_dorsal_pivot, Vector3(0, v * 0.15 * float(i + 1), v * 0.1 * float(i)),
				Vector3(v * 0.08, v * 0.08, v * 0.08), mat_accent)
			_add_voxel_to(_tail_pivot, Vector3(0, v * 0.08 * float(i - 1), v * 0.45),
				Vector3(v * 0.08, v * 0.08, v * 0.08), mat_accent)
	# Finnage elaboration: flowing veil fins (betta / fancy livebearers). When
	# finnage > 1.0, append long trailing ray voxels to the caudal, dorsal and
	# anal fins so the silhouette reads as billowing drapery rather than a
	# tight functional tail.
	if finnage > 1.0 and tail_shape != 1 and not double_tail:
		# Fan-tail elaboration is already included in its membrane. Extending
		# all three fins again made guppies read as disconnected gold plates.
		var veil: float = finnage
		# Veil fins use the translucent voxel material so the silhouette
		# reads as "you can see the water behind the trailing rays" — the
		# defining look of betta / fancy livebearer fins. Alpha is set on
		# the color so the cached translucent shader handles it; vibrancy
		# stays at default (no boost) so the veil reads as delicate, not
		# the saturated body color.
		var veil_color: Color = Color(effective_tail.r, effective_tail.g, effective_tail.b, 0.55)
		var mat_veil := VoxelMat.make_translucent(veil_color)
		# Caudal veil streamers sweeping back well past the tail template.
		var veil_layers: Array[Vector3] = [Vector3.ZERO]
		veil_layers.append_array(FishVoxel.veil_depth_offsets(v))
		for depth_layer in veil_layers:
			for ang in [-1.0, -0.4, 0.4, 1.0]:
				_add_tail_fin_voxel(
					depth_layer + Vector3(0, v * ang * 0.7 * veil, v * (1.6 * fl * veil)),
					Vector3(v * 0.11, v * (0.45 * veil), v * (0.9 * fl * veil)), mat_veil)
			_add_tail_fin_voxel(
				depth_layer + Vector3(0, 0, v * (2.3 * fl * veil)),
				Vector3(v * 0.10, v * (1.0 * veil), v * (0.7 * fl)), mat_veil)
		# Dorsal + anal veil trails (the sweeping top + bottom fans).
		if _dorsal_pivot != null:
			_add_dorsal_fin_voxel(Vector3(0, v * 0.75 * dorsal_height_factor, v * 0.7),
				Vector3(v * 0.10, v * (0.7 * veil), v * (1.1 * veil)), mat_veil)
		if _anal_pivot != null:
			_add_anal_fin_voxel(Vector3(0, -v * 0.7 * veil, v * 0.9),
				Vector3(v * 0.10, v * (0.7 * veil), v * (1.0 * veil)), mat_veil)
	# Apply body elongation + depth scaling. The bank pivot's local Y stretches
	# the body height (puffer = 1.4, minnow = 0.7), Z stretches length.
	if _bank_pivot != null:
		# Lateral width (x) is the third cross-section axis. <1 = slab-thin
		# (laterally compressed), >1 = flat-and-wide (rays, flatfish, plecos).
		_body_proportions = Vector3(body_width_factor, body_depth_factor, body_elongation)
		_bank_pivot.scale = _body_proportions * _display_scale * _affect_scale

	if _voxel_builder != null:
		_voxel_builder.flush_all()
		_cached_meshes = _voxel_builder.handles.duplicate()
		_wave_instances = _voxel_builder.pivot_instances()
	_apply_lod_ranges()
	_rebuild_glow_mesh_cache()
	_stamp_reef_fluoro()


# Connect each caudal ray to the peduncle with a stepped membrane. Scaling
# fin_length_factor used to move the rays away from the body without adding
# their base, leaving large-finned guppies with visibly floating tail blocks.
func _stamp_reef_fluoro() -> void:
	if species != "reef_fish" or _voxel_builder == null:
		return
	var hue: float = base_color.h
	var glow := Color(0.2, 0.9, 1.0)
	var hot: bool = false
	if hue > 0.52 and hue < 0.72:
		hot = true
		glow = Color(0.22, 0.82, 1.0)
	elif hue > 0.88 or (hue < 0.04 and base_color.b > 0.25):
		hot = true
		glow = Color(1.0, 0.24, 0.42)
	if not hot:
		return
	var rgb := Vector3(glow.r, glow.g, glow.b)
	for batch in _voxel_builder.get_batches():
		if not (batch is VoxelBatch):
			continue
		var sm: ShaderMaterial = (batch as VoxelBatch).mmi.material_override as ShaderMaterial
		if sm == null:
			continue
		sm.set_shader_parameter("fluoro_color", rgb)
		sm.set_shader_parameter("fluoro_amount", 0.34)


func _refresh_host_tint() -> void:
	_host_tint = Color(0, 0, 0, 0)
	if species != "reef_fish" or sim == null:
		return
	var best: float = 2.0
	for plant in SimGate.query_plants_in_radius(sim, global_position, 1.4):
		if not is_instance_valid(plant):
			continue
		if String(plant.get("coral_form")) != "anemone":
			continue
		var host_pos: Vector3 = plant.global_position
		var stored_pos: Variant = plant.get("_world_pos")
		if stored_pos is Vector3:
			host_pos = stored_pos
		var d2: float = global_position.distance_squared_to(host_pos)
		if d2 < best:
			best = d2
			var tip_v: Variant = plant.get("tip_color")
			if tip_v is Color:
				_host_tint = tip_v


func _add_tail_fin_voxel(pos: Vector3, size_v: Vector3, mat: Material) -> void:
	_painting_fin_tip = pos.z > adult_voxel_scale * 1.15
	_add_connected_fin_voxel(_tail_pivot, pos, size_v, mat,
		Vector3(0, 0, adult_voxel_scale * 0.4))
	_painting_fin_tip = false


func _add_dorsal_fin_voxel(pos: Vector3, size_v: Vector3, mat: Material) -> void:
	if dorsal_absent:
		return
	_add_connected_fin_voxel(_dorsal_pivot, pos, size_v, mat, Vector3.ZERO)


func _add_anal_fin_voxel(pos: Vector3, size_v: Vector3, mat: Material) -> void:
	_add_connected_fin_voxel(_anal_pivot, pos, size_v, mat, Vector3.ZERO)


func _add_connected_fin_voxel(parent: Node3D, pos: Vector3, size_v: Vector3,
		mat: Material, start: Vector3) -> void:
	_add_voxel_to(parent, pos, size_v, mat)
	var end := Vector3(0, pos.y, pos.z)
	var count: int = clampi(ceili(start.distance_to(end) / (adult_voxel_scale * 0.5)), 1, 8)
	for i in count:
		var a: Vector3 = start.lerp(end, float(i) / float(count))
		var b: Vector3 = start.lerp(end, float(i + 1) / float(count))
		var padding: float = adult_voxel_scale * 0.12
		_add_voxel_to(parent, (a + b) * 0.5,
			Vector3(size_v.x * 0.8, absf(b.y - a.y) + maxf(padding, minf(size_v.y, adult_voxel_scale * 0.35)),
				absf(b.z - a.z) + padding), mat)


# Build a follow-through chain (#223/#227/#228). The first link sits at
# `root_pos` under `parent`; later links hang at `link_local[i]` relative to
# the previous link.
func _add_soft_chain(parent: Node3D, root_pos: Vector3, link_n: int,
		tissue: String, falloff: float, axis: int,
		link_local: Array, link_size: Array, mat: Material, name_prefix: String) -> void:
	if parent == null or link_n < 1:
		return
	var pivots: Array[Node3D] = []
	var cur: Node3D = parent
	for i in link_n:
		var link := Node3D.new()
		link.name = "%s%d" % [name_prefix, i]
		if i == 0:
			link.position = root_pos
		else:
			link.position = link_local[i] if i < link_local.size() else Vector3(0, 0, 0.2)
		cur.add_child(link)
		var sz: Vector3 = link_size[i] if i < link_size.size() else Vector3(0.05, 0.05, 0.2)
		_add_voxel_to(link, Vector3.ZERO, sz, mat)
		pivots.append(link)
		cur = link
	_soft_chains.append({
		"pivots": pivots,
		"chain": MotionChain.new(link_n, tissue, falloff),
		"axis": axis,
	})


# Eye gaze moves an eye voxel ~0.02 units; under half a pixel it cannot be seen
# (MotionLod.worth_animating, CREATURE_MOTION_700 #60) and is skipped.
const FACE_DETAIL_UNITS: float = 0.02
# Below this many render pixels per world unit (a ~0.6 u fish under ~24 px)
# the pose pass runs at half rate. Default framing at 1024x576 is ~37.
const POSE_FULL_RATE_PPU: float = 40.0
var _pose_lod_carry: float = 0.0


# Render pixels per world unit at this fish, or INF when it must stay at full
# detail: no camera (tests, headless tools), the guardian, or the fish the
# keeper is watching / following.
func _pose_lod_ppu() -> float:
	if is_guardian or _cached_glance_strength > 0.12 or not is_inside_tree():
		return INF
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return INF
	return MotionLod.px_per_unit(cam, global_position, vp.get_visible_rect().size.y)


# Fish under 6 px tall keep an eye at least one pixel across. Close fish
# stay at the built size.
func _distant_eye_hold(ppu: float) -> float:
	if not is_finite(ppu) or ppu <= 0.0:
		return 1.0
	var body_px: float = _built_body_h * scale.y * ppu
	if body_px >= 6.0:
		return 1.0
	var eye_px: float = _built_eye * scale.y * ppu
	if eye_px >= 1.0:
		return 1.0
	return clampf(1.0 / maxf(eye_px, 0.05), 1.0, 2.5)


func _step_soft_chains(dt: float) -> void:
	if _soft_chains.is_empty():
		return
	# #252: chains only at hero/near LOD.
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		var dist: float = global_position.distance_to(cam.global_position)
		var tier: int = MotionLod.tier_for(dist, true, false)
		if not MotionLod.has(tier, "chains"):
			return
	# Root angle tracks body yaw rate and swim wag so streamers trail turns
	# and settle after a stop. Bias hangs feelers/barbels slightly down.
	var root: float = clampf(_last_yaw_rate * 0.08, -0.45, 0.45) \
		+ sin(_swim_phase) * 0.06 * clampf(speed / maxf(max_speed, 0.1), 0.0, 1.0)
	var hang: float = 0.12 * (1.0 - clampf(speed / maxf(max_speed, 0.1), 0.0, 1.0))
	for entry in _soft_chains:
		var chain: MotionChain = entry["chain"]
		var pivots: Array = entry["pivots"]
		var axis: int = int(entry["axis"])
		var rel: PackedFloat32Array = chain.step(dt, root, hang if axis == 0 else 0.0)
		for i in mini(pivots.size(), rel.size()):
			var p: Node3D = pivots[i]
			if p == null:
				continue
			match axis:
				0:
					p.rotation.x = rel[i]
				1:
					p.rotation.y = rel[i]
				_:
					p.rotation.z = rel[i]
	# #251 flow deflection + #318 sift taps.
	var flow_v: Vector3 = Vector3.ZERO
	var wnode: Node = _world_node()
	flow_v = SimGate.sample_flow(wnode, global_position)
	FishPhase2Pose.apply_soft_chains_flow(self, flow_v)
	FishPhase2Pose.apply_sift_barbels(self, dt)


# VISUAL_TRUTH #211 / #212: rounded pupil cluster + coloured iris ring shell.
# VISUAL_TRUTH #323 — one bright gloss-tagged cell so fry clouds catch the light.
func _stamp_fry_glint_cell(eye_core: float, v: float, hp: float, es: float,
		catch_left_pos: Vector3) -> void:
	if _eye_left_pivot == null:
		return
	_lod_paint_role = "eye"
	var gsz: float = clampf(maxf(v * 0.038 * hp * es, v * 0.028), v * 0.022, eye_core * 0.4)
	var gpos: Vector3 = catch_left_pos \
		+ Vector3(eye_core * 0.05, eye_core * 0.16, eye_core * 0.1)
	_add_voxel_to(_eye_left_pivot, gpos, Vector3(gsz, gsz, gsz * 0.72), _make_mat(Color8(250, 255, 242)))
	if _voxel_builder != null and not _voxel_builder.handles.is_empty():
		_fry_glint_handle = _voxel_builder.handles[_voxel_builder.handles.size() - 1]
		_fry_glint_handle.set_meta("fry_glint", true)
	_lod_paint_role = "body"
	_sync_fry_glint_visibility()


func _sync_fry_glint_visibility() -> void:
	if _fry_glint_handle == null or not _fry_glint_handle.alive:
		return
	_fry_glint_handle.set_visible(maturity == MATURITY_FRY)


func _build_rounded_eye_cluster(pivot: Node3D, eye_core: float,
		mat_pupil: Material, mat_iris: Material) -> void:
	var q: float = eye_core * FaunaVoxelBuilder.QUARTER_STEP
	var half_cell: float = eye_core * FaunaVoxelBuilder.HALF_STEP
	var pupil_z: float = eye_core * 0.06
	var pupil_sz := Vector3(half_cell, half_cell, half_cell * 0.92)
	var centers: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(q, 0, 0), Vector3(-q, 0, 0),
		Vector3(0, q, 0), Vector3(0, -q, 0),
	]
	for c: Vector3 in centers:
		_add_voxel_to(pivot, c + Vector3(0, 0, pupil_z), pupil_sz, mat_pupil)
	var ring_z: float = eye_core * 0.14
	var ring_cell: float = half_cell * 0.52
	var ring_sz := Vector3(ring_cell, ring_cell, eye_core * 0.34)
	var ring_r: float = eye_core * 0.46
	for i in 4:
		var ang: float = float(i) * TAU / 4.0 + q * 0.4
		_add_voxel_to(pivot,
			Vector3(cos(ang) * ring_r, sin(ang) * ring_r, ring_z), ring_sz, mat_iris)
	_add_voxel_to(pivot, Vector3(0, 0, eye_core * 0.20),
		Vector3(eye_core * 1.08, eye_core * 1.08, eye_core * 0.38), mat_iris)


func _eye_iris_kind(species_eye: String = "") -> String:
	var kind: String = eye_iris.to_lower().strip_edges()
	if kind in ["gold", "red", "silver"]:
		return kind
	if species_eye == "":
		species_eye = species.to_lower()
	if species_eye.contains("black_balloon") or species_eye.contains("angelfish"):
		return "gold"
	if species_eye.contains("ram") or species_eye.contains("krib") or species_eye.contains("firemouth"):
		return "red"
	if species_eye == "black_neon" or species_eye == "lemon_tetra" or species_eye.contains("discus"):
		return "red"
	if saltation == "albino":
		return "red"
	if saltation == "melanistic":
		return "silver"
	if saltation == "leucistic" or metallic_scales:
		return "silver"
	match _colour_family():
		"cichlid":
			return "red"
		"tetra":
			return "red"
		"cat":
			return "gold"
		_:
			return "gold"


func _eye_iris_color(species_eye: String = "") -> Color:
	match _eye_iris_kind(species_eye):
		"red":
			return Color8(204, 52, 40)
		"silver":
			return Color8(186, 196, 204)
		_:
			return Color8(212, 168, 48)


func _add_voxel_to(parent: Node3D, pos: Vector3, size: Vector3, mat: Material,
		sub_offset: Vector3 = Vector3.ZERO) -> void:
	if _voxel_builder == null:
		_voxel_builder = FaunaVoxelBuilder.new()
	if parent == _body_mid_pivot and _taper_v > 0.0:
		var k: float = _body_depth_profile(pos.z)
		pos.y *= k
		size.y *= k
		if sub_offset.y != 0.0:
			sub_offset.y *= k
	_voxel_builder.add_voxel(parent, pos, size, mat, sub_offset)
	if not _voxel_builder.handles.is_empty():
		var tagged: VoxelBatch.Handle = _voxel_builder.handles[_voxel_builder.handles.size() - 1]
		if tagged != null:
			tagged.set_meta("lod_role", _lod_paint_role)
			if _lod_paint_role == "eye":
				tagged.set_meta("fauna_eye", true)
			if _painting_fin_tip:
				tagged.set_meta("fin_tip", true)


func _rides_the_bed() -> bool:
	return _matte_coat() or preferred_y < 1.8 or swim_pattern == "shuffle"


func _substrate_bed_color() -> Color:
	var cfg: Node = tank_cfg()
	var profile: Dictionary = {}
	if cfg != null and cfg.has_method("current_substrate_profile"):
		profile = cfg.current_substrate_profile()
	var colors: Array = profile.get("colors", [])
	if colors.is_empty() or not (colors[0] is Color):
		return Color(0.35, 0.28, 0.18)
	return colors[0]


# 0 = far (about twelve pixels of fish), 1 = ordinary tank view, 2 = macro / close.
func _distance_bucket_now() -> int:
	var ppu: float = _pose_lod_ppu()
	if not is_finite(ppu):
		return 1
	var cfg: Node = tank_cfg()
	var macro: bool = (cfg != null and bool(cfg.get("photo_macro_mode"))) or ppu > 40.0
	if macro:
		return 2
	var enter_far: float = 15.0 if _distance_bucket == 0 else 18.0
	if ppu < enter_far:
		return 0
	return 1


func _fish_behind_foliage(cam: Camera3D) -> bool:
	var w: Node = _world_node()
	if w == null or not ("plants_root" in w):
		return false
	var root: Node3D = w.get("plants_root")
	if root == null:
		return false
	var kids: Array = root.get_children()
	var n: int = kids.size()
	if n == 0:
		return false
	var step: int = maxi(1, int(float(n) / 12.0))
	var cam_p: Vector3 = cam.global_position
	var fish_p: Vector3 = global_position
	var span: Vector3 = fish_p - cam_p
	var span_sq: float = maxf(span.length_squared(), 0.01)
	var i: int = 0
	while i < n:
		var plant: Node3D = kids[i] as Node3D
		i += step
		if plant == null:
			continue
		var at: Vector3 = plant.global_position
		var t: float = clampf((at - cam_p).dot(span) / span_sq, 0.0, 1.0)
		if t < 0.18 or t > 0.92:
			continue
		if at.distance_squared_to(cam_p + span * t) < 0.72:
			return true
	return false


func _distance_color(handle: VoxelBatch.Handle, painted: Color) -> Color:
	var role: String = str(handle.get_meta("lod_role", "body")) if handle.has_meta("lod_role") else "body"
	if role == "eye":
		return painted
	var bucket: int = _distance_bucket if _distance_bucket >= 0 else 1
	var keep_base: Color = _keep_base if bucket == 0 else base_color
	var keep_accent: Color = _keep_accent if bucket == 0 else accent_color
	if role == "pattern" and bucket == 0:
		var keep_mark: bool = handle.has_meta("lod_keep_accent")
		painted = keep_accent if keep_mark else keep_base
	elif role == "macro":
		painted = keep_base.lerp(painted, 1.0 if bucket == 2 else 0.0)
	elif role == "detail":
		painted = keep_base.lerp(painted, 0.0 if bucket == 0 else 1.0)
	elif role == "body" and bucket == 0:
		var toward_accent: float = absf(painted.r - accent_color.r) + absf(painted.g - accent_color.g) + absf(painted.b - accent_color.b)
		var toward_base: float = absf(painted.r - base_color.r) + absf(painted.g - base_color.g) + absf(painted.b - base_color.b)
		var toward: Color = keep_accent if toward_accent + 0.02 < toward_base else keep_base
		painted = painted.lerp(toward, 0.62)
	if _foliage_dim and role != "eye":
		painted.s *= 0.78
	return painted


var _foliage_dim: bool = false
var _pattern_keep_marked: bool = false
var _keep_base: Color = Color.WHITE
var _keep_accent: Color = Color.WHITE


func _mark_pattern_keepers() -> void:
	if _pattern_keep_marked or _voxel_builder == null:
		return
	_pattern_keep_marked = true
	var seen: int = 0
	for h in _voxel_builder.handles:
		if h == null or not h.has_meta("lod_role"):
			continue
		if str(h.get_meta("lod_role")) != "pattern":
			continue
		if seen % 6 == 0:
			h.set_meta("lod_keep_accent", true)
		seen += 1


func _refresh_distance_read() -> void:
	_mark_pattern_keepers()
	var bucket: int = _distance_bucket_now()
	var sig: Array = SpeciesShelf.signature_colors(species)
	_keep_base = base_color.lerp(sig[0], 0.5)
	_keep_accent = accent_color.lerp(sig[1], 0.5)
	var behind: bool = false
	if is_inside_tree():
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null and bucket != 2:
			behind = _fish_behind_foliage(cam)
	var changed: bool = bucket != _distance_bucket or behind != _foliage_dim
	_distance_bucket = bucket
	_foliage_dim = behind
	_pulse_school_band(bucket == 0)
	if changed:
		_pigment_written = Vector4(-1, -1, -1, -1)


func _pulse_school_band(far: bool) -> void:
	var schooling: bool = far and _boids_neighbor_count >= 4 \
		and (swim_pattern == "school" or swim_pattern == "shoal")
	if _school_flash_wait >= 0.0 or _belly_flash > 0.05:
		return
	if not schooling:
		if _school_flash_owned:
			_apply_belly_flash_uniform(0.0)
			_school_flash_owned = false
		return
	var slot: int = int(float(Time.get_ticks_msec()) / 80.0)
	if (_pattern_hash() + slot) % 19 == 0:
		_apply_belly_flash_uniform(0.4)
		_school_flash_owned = true
	elif _school_flash_owned:
		_apply_belly_flash_uniform(0.0)
		_school_flash_owned = false


# ---- Side profile (REAL_TANK top-10 #3) ------------------------------------
#
# The body was three near-equal box segments (1.15 / 1.20 / 1.0 deep) and a
# 0.6 peduncle: in side view a rectangle with a head on it, which at tank
# distance is a pill. A fish in profile is a spindle - deepest a third of the
# way back, tapering steadily to a pinched peduncle before the tail flares.
const FIN_ALPHA: float = 0.80
const TAIL_ALPHA: float = 0.86
const PEDUNCLE_DEPTH: float = 0.38
# floor(INSTANCE_CUSTOM.b) tag for eye voxels (#215 wet gloss, #213 pupil mask).
const FAUNA_CUSTOM_EYE_TAG: float = 16.0
var _taper_v: float = 0.0


# Depth multiplier at body-pivot z (0 = first segment behind the head,
# +2v = last segment before the peduncle). Shapes whose whole point is a
# uniform section (a puffer's ball, an eel's tube) are left alone.
func _body_depth_profile(z: float) -> float:
	if _taper_v <= 0.0:
		return 1.0
	match body_shape:
		"globiform", "anguilliform":
			return 1.0
		"compressed":
			var tc: float = clampf(z / (_taper_v * 2.4), 0.0, 1.0)
			return lerpf(1.04, 0.84, pow(tc, 1.7))
	var t: float = clampf(z / (_taper_v * 2.4), 0.0, 1.0)
	return lerpf(1.08, 0.66, pow(t, 1.6))


func _peduncle_depth_scale() -> float:
	match body_shape:
		"globiform":
			return 1.15
		"anguilliform":
			return 1.6
	return 1.0


# Walk the body hierarchy once after _build_body and assign per-voxel
# `visibility_range_end` based on size. Smallest voxels (eyes, tiny fin
# bones, barbels) drop out first; larger structural voxels (head, body,
# tail) stay visible at longer distances. Godot's renderer does the
# distance check itself, per camera — so the portal PiP (very close
# camera) still sees full detail.
const _LOD_TINY_MAX_VOXEL: float = 0.07   # under this → tiny detail (barbels, eye glints)
const _LOD_SMALL_MAX_VOXEL: float = 0.13  # under this → secondary detail
# Ranges measured in world units. Default camera radius is 17.5, so the
# LOD threshold must sit well past that to keep fins/eyes visible at the
# normal viewing distance — only fish across the room from the camera
# should drop detail.
const _LOD_TINY_RANGE: float = 22.0       # pond MeshInstance detail range_end
const _LOD_SMALL_RANGE: float = 32.0      # legacy; body batches never use this
const _LOD_BIG_RANGE: float = 0.0         # 0 = never LOD out (default)


## Aquarium tanks (Iwagumi / Dutch / tall hex) put the camera at 31–36 with
## far corners past 40. MeshInstance LOD at 22 made leftover MI children
## pop as fish crossed the threshold. Body MultiMesh already never culls;
## aquarium MI matches that. Pond overhead still distance-culls detail.
static func mesh_lod_range_end() -> float:
	if TopdownMotion.pond_active:
		return _LOD_TINY_RANGE * TopdownMotion.overhead_lod_range_mult()
	return _LOD_BIG_RANGE


func _apply_lod_ranges() -> void:
	if _voxel_builder == null:
		return
	# Structural body batches stay visible at normal camera distances —
	# Applying SMALL_RANGE to every batch made fish in far tank corners
	# (often 30+ units from the camera) pop out entirely.
	for batch: VoxelBatch in _voxel_builder.get_batches():
		if batch.mmi != null:
			batch.mmi.visibility_range_begin = 0.0
			batch.mmi.visibility_range_end = _LOD_BIG_RANGE
			batch.mmi.visibility_range_end_margin = 0.0
	var mi_end: float = mesh_lod_range_end()
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			if c is MeshInstance3D:
				var mi: MeshInstance3D = c
				mi.visibility_range_begin = 0.0
				mi.visibility_range_end = mi_end
				mi.visibility_range_end_margin = 0.0 if mi_end <= 0.0 else 3.0
			if c.get_child_count() > 0:
				stack.push_back(c)


func _matte_coat() -> bool:
	if swim_pattern == "shuffle":
		return true
	var species_name: String = species.to_lower()
	return species_name.contains("cory") or species_name.contains("loach") \
		or species_name.contains("pleco") or species_name.contains("catfish")


func _make_mat(color: Color) -> ShaderMaterial:
	if metallic_scales:
		return VoxelMat.make_metallic_fauna(color, 0.58)
	return VoxelMat.make_fauna(color)


# Spawn a brief afterimage at the fry's current world position. Used by
# the dart-trail path in _process. The smear is a tiny tinted box that
# tweens to zero scale and alpha over ~0.35s, then queue_free's. Color
# matches the fry's body so the smear reads as a streak of the fish
# itself, not a generic puff.
# Off-frustum analytic body step — drag toward current heading without a full brain tick.
func analytic_body_step(dt: float) -> void:
	if _dying:
		return
	var drag: float = exp(-maxf(dt, 0.0) * 1.85)
	speed = clampf(speed * drag + 0.015, 0.05, max_speed)
	if heading.length_squared() < 1e-6:
		heading = Vector3(0.0, 0.0, -1.0)


# #370: one elongated afterimage on adult strikes / C-starts (fry trail pool).
func _spawn_adult_action_smear() -> void:
	if maturity == MATURITY_FRY:
		_spawn_fry_trail_smear()
		return
	const _DartTrailPoolScript = preload("res://scripts/dart_trail_pool.gd")
	var parent: Node = get_parent()
	if parent == null:
		return
	var tank_n: int = int(parent.get_meta("_adult_smear_tank", 0))
	if tank_n >= 12:
		return
	if int(get_meta("_adult_smear_live", 0)) >= 1:
		return
	var smear_color: Color = Color(base_color.r, base_color.g, base_color.b, 0.28)
	var released := Callable(self, "_on_adult_smear_released")
	var xform: Transform3D = global_transform
	xform.basis = xform.basis.scaled(Vector3(1.35, 0.85, 1.55))
	if not _DartTrailPoolScript.spawn(parent, xform, smear_color, heading, released):
		return
	parent.set_meta("_adult_smear_tank", tank_n + 1)
	set_meta("_adult_smear_live", 1)


func _on_adult_smear_released() -> void:
	set_meta("_adult_smear_live", 0)
	var parent: Node = get_parent()
	if parent != null:
		var tank_n: int = int(parent.get_meta("_adult_smear_tank", 0))
		parent.set_meta("_adult_smear_tank", maxi(tank_n - 1, 0))


func _spawn_fry_trail_smear() -> void:
	const MAX_PER_FISH: int = 3
	const _DartTrailPoolScript = preload("res://scripts/dart_trail_pool.gd")
	if _fry_smear_count >= MAX_PER_FISH:
		return
	var parent: Node = get_parent()
	if parent == null:
		return
	var tank_n: int = int(parent.get_meta("_fry_smear_tank", 0))
	if tank_n >= 36:
		return
	var smear_color: Color = Color(base_color.r, base_color.g, base_color.b, 0.38)
	var released := Callable(self, "_on_fry_smear_released")
	if not _DartTrailPoolScript.spawn(parent, global_transform, smear_color, heading, released):
		return
	parent.set_meta("_fry_smear_tank", tank_n + 1)
	_fry_smear_count += 1


func _on_fry_smear_released() -> void:
	_fry_smear_count = maxi(_fry_smear_count - 1, 0)
	var parent: Node = get_parent()
	if parent != null:
		var tank_n: int = int(parent.get_meta("_fry_smear_tank", 0))
		parent.set_meta("_fry_smear_tank", maxi(tank_n - 1, 0))


# Locate the closest cleaner shrimp/wrasse within `radius`. Walks
# sim.shrimp + sim.fish (other fish flagged with `is_cleaner` later if
# we add cleaner-wrasse fish). Returns null if none qualify.
func _find_nearest_cleaner(radius: float) -> Node3D:
	if sim == null:
		return null
	var best: Node3D = null
	var best_d2: float = radius * radius
	# Cleaner shrimp.
	for s in sim.shrimp:
		if not is_instance_valid(s):
			continue
		if not s.is_cleaner:
			continue
		if s.maturity == 0:  # MATURITY_FRY
			continue
		var d2: float = (s as Node3D).position.distance_squared_to(position)
		if d2 < best_d2:
			best_d2 = d2
			best = s
	return best


# #322: male labyrinth breeders build a bubble nest under floaters.
func _tick_bubble_nest(dt: float, desired: Vector3, effective_max: float) -> Vector3:
	_bubble_nest_cooldown = maxf(0.0, _bubble_nest_cooldown - dt)
	if not labyrinth_breather or sex != 0 or maturity != MATURITY_ADULT:
		_bubble_nest_t = 0.0
		return desired
	if stress > 0.55 or hunger > 0.75 or energy < 0.35:
		_bubble_nest_t = 0.0
		return desired
	# Start a bout under floater shade when calm and rested.
	if _bubble_nest_t <= 0.0:
		if _bubble_nest_cooldown > 0.0 or _behavior_rng().randf() > dt * 0.08:
			return desired
		var w: Node = _world_node()
		var nest: Vector3 = Vector3(home_x, _water_surface_y() - 0.35, home_z)
		if w != null and w.has_method("query_floaters_in_radius"):
			var near: Array = w.query_floaters_in_radius(global_position, 5.0)
			if near.is_empty():
				return desired
			var fp: Node3D = near[0] as Node3D
			if fp != null:
				nest = fp.global_position + Vector3(0.0, -0.3, 0.0)
		_bubble_nest_pos = nest
		_bubble_nest_t = _behavior_rng().randf_range(8.0, 14.0)
		_bubble_nest_bubbles = 0
		_bubble_nest_cooldown = _behavior_rng().randf_range(35.0, 70.0)
	_bubble_nest_t = maxf(0.0, _bubble_nest_t - dt)
	var to_nest: Vector3 = _bubble_nest_pos - global_position
	if to_nest.length_squared() > 0.04:
		desired += to_nest.normalized() * effective_max * 0.85
	if to_nest.length() < 0.55:
		# Gulp then spit a bubble into the nest.
		if _aerial_timer <= 0.0 and _behavior_rng().randf() < dt * 1.4:
			_aerial_timer = 0.55
			_mouth_gape = 1.0
			MotionEvents.emit(&"gulp", self, global_position, 0.6)
		elif _mouth_gape > 0.4 and _behavior_rng().randf() < dt * 2.2:
			var av: Node = get_tree().get_first_node_in_group("aquarium_visuals") \
				if is_inside_tree() else null
			if av != null and av.has_method("spawn_nest_bubble"):
				av.spawn_nest_bubble(_bubble_nest_pos + Vector3(
					_behavior_rng().randf_range(-0.12, 0.12), 0.02,
					_behavior_rng().randf_range(-0.12, 0.12)))
			elif av != null and av.has_method("spawn_snail_bubble"):
				av.spawn_snail_bubble(_bubble_nest_pos)
			_bubble_nest_bubbles += 1
			_mouth_gape = 0.0
			mood = clampf(mood + 0.04, -1.0, 1.0)
		# Tend: gentle pectoral fan.
		if _fidget_remaining <= 0.0 and _behavior_rng().randf() < dt * 0.6:
			_fidget_kind = 1
			_fidget_remaining = 0.55
	return desired


# #141: gravid belly as its own child of BodyMid so gestation doesn't scale fins.
func _update_gravid_belly() -> void:
	var gravid: bool = is_livebearer and sex == 1 and _gestation_progress > 0.05
	if not gravid:
		if _gravid_belly != null and is_instance_valid(_gravid_belly):
			_gravid_belly.queue_free()
			_gravid_belly = null
		return
	if _body_mid_pivot == null:
		return
	if _gravid_belly == null or not is_instance_valid(_gravid_belly):
		_gravid_belly = MeshInstance3D.new()
		var v: float = adult_voxel_scale
		_gravid_belly.mesh = VoxelMat.get_box(Vector3(v * 1.6, v * 1.1, v * 2.0))
		_gravid_belly.material_override = VoxelMat.make_mouthbrood_bulge(
			ColorArt.fauna_shadow_color(base_color).lerp(Color(0.95, 0.9, 0.8), 0.4))
		_body_mid_pivot.add_child(_gravid_belly)
		_gravid_belly.position = Vector3(0.0, -v * 0.55, v * 0.6)
	var g: float = clampf(_gestation_progress, 0.0, 1.0)
	var s: float = 0.45 + 0.9 * g
	_gravid_belly.scale = Vector3(s * 0.85, s, s * 0.9)


# Update the mouthbrood throat bulge. Lazily allocates a small voxel
# under the head; sized to `_mouthbrood_count` and `_mouthbrood_progress`
# so the bulge visibly grows as the brood matures, then disappears on
# release.
func _update_mouthbrood_bulge() -> void:
	if _mouthbrood_progress <= 0.0:
		if _mouthbrood_bulge != null and is_instance_valid(_mouthbrood_bulge):
			_mouthbrood_bulge.queue_free()
			_mouthbrood_bulge = null
		return
	if _mouthbrood_bulge == null or not is_instance_valid(_mouthbrood_bulge):
		_mouthbrood_bulge = MeshInstance3D.new()
		var v: float = adult_voxel_scale
		# Bulge is a slightly elongated box sitting under and forward of
		# the head pivot; parenting it to the head lets bank, pitch and head
		# rotation carry it. Falls back to self if no head pivot found.
		var anchor: Node = _head_pivot if _head_pivot != null else self
		_mouthbrood_bulge.mesh = VoxelMat.get_box(
			Vector3(v * 1.9, v * 1.1, v * 2.4))
		_mouthbrood_bulge.material_override = VoxelMat.make_mouthbrood_bulge(
			accent_color.lerp(Color(0.32, 0.16, 0.14), 0.7))
		anchor.add_child(_mouthbrood_bulge)
		# Below + slightly forward of the head: real cichlid throat
		# pouches sit under the lower jaw.
		_mouthbrood_bulge.position = Vector3(0.0, -v * 1.2, -v * 1.8)
	# Scale grows from 0.35 → 1.0 with progress + clutch_size weight.
	var prog: float = clampf(_mouthbrood_progress, 0.0, 1.0)
	var clutch_w: float = clampf(float(_mouthbrood_count) / 4.0, 0.4, 1.0)
	var s: float = (0.35 + 0.75 * prog) * clutch_w
	_mouthbrood_bulge.scale = Vector3(s, s, s)


func _apply_belly_flash_uniform(strength: float) -> void:
	strength = clampf(strength, 0.0, 0.68)
	_fauna_inst_custom.g = strength
	_push_fauna_inst_custom()
	for c in get_children():
		if c is MeshInstance3D:
			var sm := (c as MeshInstance3D).material_override as ShaderMaterial
			if sm != null and sm.get_shader_parameter("belly_flash") != null:
				# Legacy mesh materials may be shared between individuals.
				if not c.has_meta("belly_material_owned"):
					sm = sm.duplicate() as ShaderMaterial
					(c as MeshInstance3D).material_override = sm
					c.set_meta("belly_material_owned", true)
				sm.set_shader_parameter("belly_flash", strength)


func _push_fauna_inst_custom() -> void:
	if _cached_meshes.is_empty():
		return
	var cr: float = clampf(_fauna_inst_custom.r, 0.0, 0.72)
	var cg: float = clampf(_fauna_inst_custom.g, 0.0, 0.68)
	var cb_base: float = clampf(_fauna_inst_custom.b, 0.0, 0.42)
	if _sick_sheen:
		cb_base += 1.0
	for child in _cached_meshes:
		if not (child is VoxelBatch.Handle):
			continue
		var h: VoxelBatch.Handle = child
		var static_a: float = float(h.get_meta("fauna_custom_a", 0.0)) \
			if h.has_meta("fauna_custom_a") else 0.0
		static_a = clampf(static_a, 0.0, 0.85)
		# r packs the voxel's static bend weight with this fish's glow
		# (FaunaVoxelBuilder.pack_custom_r) - writing the glow alone here
		# used to zero the vertex wag the moment a fish flashed its belly.
		var bend: float = float(h.get_meta("fauna_bend", 0.22)) \
			if h.has_meta("fauna_bend") else 0.22
		# floor(g) carries the GPU bone-palette slot on skinned species
		# batches (fauna_species_batch.track_sync); only fract(g) is the
		# belly flash. Clobbering the floor would re-bone the voxel to the
		# identity slot and freeze it at the tank origin.
		var bone_slot: float = floorf(h.custom_data.g)
		var cb: float = cb_base
		if h.has_meta("fauna_eye"):
			cb += FAUNA_CUSTOM_EYE_TAG
		h.set_custom_data(Color(FaunaVoxelBuilder.pack_custom_r(bend, cr),
			bone_slot + cg, cb, static_a + float(_motion_quiet_q)))


# The shader's flank ripple rides the same phase as the pivots' tail beat
# (#50, #11): set per pivot draw, since INSTANCE_CUSTOM is per voxel and
# re-uploading every voxel every frame would cost more than the ripple is
# worth. Fish in a shared species batch keep the shader's global clock.
func _push_wave_phase() -> void:
	if _wave_instances.is_empty():
		return
	var ph: float = fposmod(_swim_phase, TAU)
	for gi in _wave_instances:
		if is_instance_valid(gi):
			gi.set_instance_shader_parameter(&"fauna_wave_phase", ph)


# How much of the shader's body ripple and fin flutter this fish shows
# (voxel_fauna_mm.gdshader, INSTANCE_CUSTOM.a). The ripple used to run on
# global TIME for every fish, including sleeping and dead ones. Quantised,
# with hysteresis, so a fish only re-uploads its voxels when the level moves.
func note_fin_nip() -> void:
	if _fin_heal > 0.0:
		return
	var hidden: int = 0
	for child in _cached_meshes:
		if hidden >= 3:
			break
		if not (child is VoxelBatch.Handle):
			continue
		var tip: VoxelBatch.Handle = child
		if not tip.has_meta("fin_tip") or not tip.alive or not tip.visible:
			continue
		tip.set_color(tip.base_color.darkened(0.6))
		tip.set_visible(false)
		_fin_nipped.append(tip)
		hidden += 1
	if hidden > 0:
		_fin_heal = 18.0


func _tick_fin_damage(dt: float) -> void:
	if _fin_heal > 0.0:
		_fin_heal = maxf(0.0, _fin_heal - dt)
		if _fin_heal <= 0.0:
			for tip_v in _fin_nipped:
				var tip_h: VoxelBatch.Handle = tip_v
				if tip_h != null and tip_h.alive:
					tip_h.set_color(tip_h.base_color)
					tip_h.set_visible(true)
			_fin_nipped.clear()
		return
	if spooked < 0.8 or sim == null:
		return
	_fin_nip_wait -= dt
	if _fin_nip_wait > 0.0:
		return
	_fin_nip_wait = 0.7
	for other in sim.fish:
		if other == self or other == null or not is_instance_valid(other):
			continue
		if global_position.distance_squared_to((other as Node3D).global_position) < 0.7:
			note_fin_nip()
			return


func _tick_sick_sheen() -> void:
	var sick: bool = energy < 0.35 or stress > 0.75
	if sick == _sick_sheen:
		return
	_sick_sheen = sick
	_push_fauna_inst_custom()


func _tick_eye_shine(dt: float) -> void:
	_eye_shine_t += dt
	if _eye_shine_t < 0.45:
		return
	_eye_shine_t = 0.0
	var want: bool = _eye_shine_wants()
	if want == _eye_shine_on:
		return
	_eye_shine_on = want
	var glint := Color(0.93, 0.96, 0.88)
	for child in _cached_meshes:
		if not (child is VoxelBatch.Handle):
			continue
		var h: VoxelBatch.Handle = child
		if not h.has_meta("lod_role") or str(h.get_meta("lod_role")) != "eye":
			continue
		h.set_color(glint if want else h.base_color)


func _pales_at_night() -> bool:
	var kind: String = species.to_lower()
	return kind.contains("tetra") or kind.contains("pencil") or kind.contains("nannostomus")


func _tick_night_wash(dt: float) -> void:
	if not _pales_at_night():
		return
	_night_wash_t += dt
	if _night_wash_t < 0.4:
		return
	_night_wash_t = 0.0
	var dl: float = SimGate.daylight(sim, 1.0)
	var pale: float = clampf((0.35 - dl) / 0.35, 0.0, 1.0) * 0.55
	if absf(pale - _night_wash) < 0.04:
		return
	_night_wash = pale
	for child in _cached_meshes:
		if not (child is VoxelBatch.Handle):
			continue
		var h: VoxelBatch.Handle = child
		if h.has_meta("lod_role") and str(h.get_meta("lod_role")) == "eye":
			continue
		var base: Color = h.base_color
		var washed := Color(
			lerpf(base.r, 0.82, 0.5),
			lerpf(base.g, 0.84, 0.5),
			lerpf(base.b, 0.88, 0.5),
			base.a)
		h.set_color(base.lerp(washed, pale))


func _eye_shine_wants() -> bool:
	if not FishTiming.nocturnal_eyes(species, swim_pattern):
		return false
	if sim == null or float(sim.daylight()) > 0.25:
		return false
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return false
	var lamp := Vector3(0.0, 8.0, 0.2)
	var host: Node = _world_node()
	if host != null and host.has_method("light_fixture_head_world"):
		var got: Vector3 = host.call("light_fixture_head_world")
		if got.is_finite():
			lamp = got
	var to_cam: Vector3 = cam.global_position - global_position
	var to_lamp: Vector3 = lamp - global_position
	if to_cam.length_squared() < 0.04 or to_lamp.length_squared() < 0.04:
		return false
	return to_cam.normalized().dot(to_lamp.normalized()) > 0.62


func _update_motion_quiet() -> void:
	var q: int
	if _dying:
		q = 15
	elif _asleep:
		q = 14
	else:
		var act: float = clampf(_fin_tail_activity / 0.92, 0.15, 1.0)
		var level: float = (1.0 - act) * 7.0
		if absf(level - float(_motion_quiet_q)) < 0.75:
			return
		q = clampi(roundi(level), 0, 6)
	if q != _motion_quiet_q:
		_motion_quiet_q = q
		_push_fauna_inst_custom()



func _tick_substrate_compaction(dt: float) -> void:
	if sim == null or speed < max_speed * 0.55:
		return
	if position.y > float(sim.substrate_top_y) + 1.35:
		return
	var w := _world_node()
	if w == null:
		return
	var av = w.get_node_or_null("AquariumVisuals")
	if av == null or not av.has_method("record_compaction"):
		return
	if _behavior_rng().randf() < dt * (0.10 + speed * 0.06):
		av.record_compaction(position.x, position.z, 0.006 + speed * 0.004)


# Push the bioluminescence uniform to every body voxel. VoxelMat caches
# materials by color so a plain set_shader_parameter would leak the glow
# to every fish sharing the color. We duplicate the material per fish on
# the first call so each bioluminescent individual carries its own copy;
# the duplicate is tagged via meta so subsequent calls reuse it.
func _apply_bioluminescence_uniform(strength: float) -> void:
	strength = clampf(strength, 0.0, 0.72)
	# PERFORMANCE_UNTHROTTLED #66 — skip redundant uniform writes.
	if absf(strength - _last_biolum_strength) < 0.02:
		return
	_last_biolum_strength = strength
	_fauna_inst_custom.r = strength
	_push_fauna_inst_custom()
	if _glow_meshes.is_empty():
		_rebuild_glow_mesh_cache()
	# PERFORMANCE_UNTHROTTLED #67 — batch path only when no legacy per-voxel glow meshes.
	if _glow_meshes.is_empty():
		return
	for mi_v in _glow_meshes:
		if not is_instance_valid(mi_v) or not (mi_v is MeshInstance3D):
			continue
		var mi: MeshInstance3D = mi_v as MeshInstance3D
		var sm: ShaderMaterial = mi.material_override as ShaderMaterial
		if sm == null:
			continue
		if sm.get_shader_parameter("bioluminescence") == null:
			continue
		if not mi.has_meta("biolum_owned"):
			mi.material_override = sm.duplicate() as ShaderMaterial
			mi.set_meta("biolum_owned", true)
			sm = mi.material_override as ShaderMaterial
		sm.set_shader_parameter("bioluminescence", strength)
		sm.set_shader_parameter("biolum_color", Vector3(
			accent_color.r, accent_color.g, accent_color.b))


func _rebuild_glow_mesh_cache() -> void:
	_glow_meshes.clear()
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back() as Node
		for c in n.get_children():
			if c is MeshInstance3D:
				var mi: MeshInstance3D = c as MeshInstance3D
				var sm: ShaderMaterial = mi.material_override as ShaderMaterial
				if sm != null and sm.get_shader_parameter("bioluminescence") != null:
					_glow_meshes.append(mi)
			elif c.get_child_count() > 0:
				stack.append(c)


func _apply_overhead_readability_uniform(strength: float) -> void:
	_fauna_inst_custom.b = strength
	_push_fauna_inst_custom()
	for c in get_children():
		if not (c is MeshInstance3D):
			continue
		var mi: MeshInstance3D = c
		var sm: ShaderMaterial = mi.material_override as ShaderMaterial
		if sm == null or sm.get_shader_parameter("color_vibrancy") == null:
			continue
		if not mi.has_meta("readability_owned"):
			mi.material_override = sm.duplicate() as ShaderMaterial
			mi.set_meta("readability_owned", true)
			sm = mi.material_override as ShaderMaterial
		sm.set_shader_parameter("color_vibrancy", 1.0 + strength * 0.32)


static func _walk_fauna_material_nodes(f: Fish, fn: Callable) -> void:
	if f == null or fn == null:
		return
	var stack: Array = [f]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			if c is MeshInstance3D:
				var mi: MeshInstance3D = c
				var sm: ShaderMaterial = mi.material_override as ShaderMaterial
				if sm != null:
					fn.call(mi, sm)
			if c.get_child_count() > 0:
				stack.push_back(c)
	if f._voxel_builder != null:
		for batch in f._voxel_builder.get_batches():
			if not (batch is VoxelBatch):
				continue
			var mmi: MultiMeshInstance3D = (batch as VoxelBatch).mmi
			if mmi == null or not is_instance_valid(mmi):
				continue
			var batch_sm: ShaderMaterial = mmi.material_override as ShaderMaterial
			if batch_sm != null:
				fn.call(mmi, batch_sm)


func _add_voxel(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMat.get_box(size)
	mi.position = pos
	mi.material_override = mat
	add_child(mi)


# ---- Tick (called by SimDriver) ----

const _DEFAULT_MUSIC_MODS: Dictionary = {
	"speed": 1.0, "wander": 1.0, "home_radius": 1.0, "home_pull": 1.0,
	"tightness": 1.0, "accel": 1.0, "turn": 1.0, "dart_chance": 0.0,
	"beat_dart": false, "wander_refresh": 1.0, "home_drift": 1.0,
	"wander_amp": 1.0, "sweep": 0.0, "vertical": 0.0, "beat_phase": 0.0,
	"scale": 1.0,
}

var _music_mods_cache: Dictionary = {}
var _music_traits_scratch: Dictionary = {}
var _buoy_prof_scratch: Dictionary = {}
var _pose_wall_dt: float = 0.016
var _sim_time_scale: float = 1.0
var _species_lower_cached: String = ""
var _species_lower_src: String = ""
var _pigment_target_cached: Vector4 = Vector4.ZERO
var _music_mods_render_stamp: int = -1
var _music_mods_physics_stamp: int = -1

func _music_mods() -> Dictionary:
	var render_stamp: int = Engine.get_process_frames()
	var physics_stamp: int = Engine.get_physics_frames()
	if _music_mods_render_stamp == render_stamp and _music_mods_physics_stamp == physics_stamp:
		return _music_mods_cache
	var mods: Dictionary
	var mc: Node = music_ctx()
	if mc != null and mc.has_method("fauna_behavior_mods"):
		var bot_y: float = float(sim.substrate_top_y if sim != null else 0.0) + 0.5
		var top_y: float = _water_surface_y() - 0.4
		_music_traits_scratch["swim_pattern"] = swim_pattern
		_music_traits_scratch["species"] = species
		_music_traits_scratch["lead_score"] = lead_score
		_music_traits_scratch["boldness"] = _trait("boldness")
		_music_traits_scratch["calm"] = _trait("calm")
		_music_traits_scratch["gluttony"] = _trait("gluttony")
		_music_traits_scratch["base_color"] = base_color
		_music_traits_scratch["accent_color"] = accent_color
		_music_traits_scratch["growth_factor"] = growth_factor
		_music_traits_scratch["preferred_y"] = preferred_y
		_music_traits_scratch["y_min"] = bot_y
		_music_traits_scratch["y_max"] = top_y
		_music_traits_scratch["mouth_orientation"] = mouth_orientation
		_music_traits_scratch["finnage"] = finnage
		_music_traits_scratch["eye_spot"] = eye_spot
		_music_traits_scratch["color_vibrancy"] = (_color_vibrancy(base_color) + _color_vibrancy(accent_color)) * 0.5
		_music_traits_scratch["stress"] = stress
		_music_traits_scratch["sleep_depth"] = _sleep_depth
		mods = mc.fauna_behavior_mods(get_instance_id(), _music_traits_scratch)
	else:
		var mr := get_tree().get_first_node_in_group("music_reactive")
		if mr != null and mr.has_method("fauna_behavior_mods"):
			mods = mr.fauna_behavior_mods(get_instance_id())
		else:
			mods = _DEFAULT_MUSIC_MODS
	if not _experience_response.is_empty() and FishExperience.listening_enabled(self):
		mods = mods.duplicate()
		var comfort_gain: float = float(_experience_response.get("comfort", 0.0)) * (1.0 - stress) * (1.0 - _sleep_depth)
		mods["wander_amp"] = float(mods.get("wander_amp", 1.0)) * (1.0 - comfort_gain * 0.08)
	var damped: Dictionary = _damp_music_mods_for_time_scale(mods)
	if is_same(damped, _music_mods_cache):
		damped = damped.duplicate()
	_music_mods_cache = damped
	_music_mods_render_stamp = render_stamp
	_music_mods_physics_stamp = physics_stamp
	return _music_mods_cache


func _tick_music_affect(dt: float) -> void:
	# The fish FEEL the song: a gentle ambient pull of mood toward the music's
	# valence and a small arousal lift on energetic music. Generative listening
	# is gentler than external choreography, and respects sleep and stress.
	# The keeper can disable both with the fish music response setting.
	var cfg: Node = tank_cfg()
	if cfg == null or not bool(cfg.get("music_sync_fish")):
		return
	var music: Node = music_ctx()
	if music == null or not music.has_method("is_active") or not bool(music.call("is_active")):
		return
	var external: bool = music.source_name() == "external"
	if external and not bool(cfg.get("music_sync_enabled")):
		return
	var intensity: float = clampf(float(cfg.get("music_sync_intensity")) if external \
		else float(cfg.get("music_reactivity")) * 0.35, 0.0, 1.0)
	intensity *= (1.0 - clampf(_sleep_depth, 0.0, 1.0)) * (1.0 - clampf(stress, 0.0, 1.0))
	if intensity <= 0.001:
		return
	var np: Dictionary = music.call("now_playing") if music.has_method("now_playing") else {}
	var k: float = clampf(dt * 0.2 * intensity, 0.0, 1.0)
	# Music colours the mood ~20% at equilibrium (wellbeing still dominates).
	var music_mood: float = clampf((float(np.get("valence", 0.5)) - 0.5) * 2.0
		+ float(_experience_response.get("comfort", 0.0)) * 0.18
		- float(_experience_response.get("alarm", 0.0)) * 0.25, -1.0, 1.0)
	mood = lerpf(mood, music_mood, k * 0.5)
	# Energetic music can lift arousal, never damp it below the felt baseline.
	var music_arousal: float = float(np.get("arousal", 0.5))
	if music_arousal > arousal:
		arousal = lerpf(arousal, music_arousal, k * 0.6)


func _damp_music_mods_for_time_scale(mods: Dictionary) -> Dictionary:
	# Generative music runs on wall-clock time; sim motion scales with time_scale.
	# Without damping, 4×/16× sim looks like frantic dance on slow music.
	if sim == null:
		return mods
	var ts: float = float(sim.time_scale)
	if ts <= 1.05:
		return mods
	var damp: float = 1.0 / ts
	var out: Dictionary = mods.duplicate()
	for key in ["sweep", "vertical", "dance_blend", "dance_bank", "dance_freeze", "bow"]:
		if out.has(key):
			out[key] = float(out.get(key, 0.0)) * damp
	if out.has("accel"):
		out["accel"] = float(out.get("accel", 1.0)) * lerpf(1.0, damp, 0.45)
	if out.has("turn"):
		out["turn"] = float(out.get("turn", 1.0)) * lerpf(1.0, damp, 0.45)
	if out.has("scale"):
		var sc: float = float(out.get("scale", 1.0))
		out["scale"] = lerpf(1.0, sc, damp)
	return out


func _music_cross_tank_target(mods: Dictionary, vertical_bias: float = 0.35) -> Vector3:
	var w := _world_node()
	if w == null:
		return position
	var hw: float = float(w.get("TANK_HALF_W") if w.get("TANK_HALF_W") != null else 8.0)
	var hd: float = float(w.get("TANK_HALF_D") if w.get("TANK_HALF_D") != null else 4.0)
	var bot_y: float = float(sim.substrate_top_y if sim != null else 0.0) + 0.5
	var top_y: float = _water_surface_y() - 0.4
	var mc: Node = music_ctx()
	if mc != null and float(mods.get("dance_blend", 0.0)) > 0.08 and mc.has_method("compute_dance_target"):
		var cam_yaw: float = 0.0
		if w.has_method("_find_tank_camera"):
			var cam: Camera3D = w._find_tank_camera()
			if cam != null:
				var fwd: Vector3 = -cam.global_transform.basis.z
				cam_yaw = atan2(fwd.x, fwd.z)
		var dance_pos: Vector3 = mc.compute_dance_target(
			get_instance_id(), mods, hw, hd, bot_y, top_y, home_y, cam_yaw,
			sim.fish.size() if sim != null else 24)
		dance_pos = _slide_anchor_in_tank(dance_pos, 0.35, _body_tank_margin() * 0.45)
		return dance_pos
	var lane: float = float(mods.get("beat_phase", 0.0)) + float(get_instance_id() % 997) * 0.11
	var vert: float = clampf(float(mods.get("vertical", 0.0)), 0.0, 1.0)
	var ty: float = lerpf(
		bot_y + 0.35,
		top_y - 0.25,
		clampf(0.5 + sin(lane * 1.35) * 0.44, 0.08, 0.92))
	ty = lerpf(home_y, ty, clampf(vertical_bias + vert * 0.65, 0.0, 1.0))
	var fallback := Vector3(
		sin(lane) * hw * 0.96,
		ty,
		cos(lane * 0.81 + 0.9) * hd * 0.96,
	)
	fallback = _slide_anchor_in_tank(fallback, 0.35, _body_tank_margin() * 0.45)
	return fallback


func _nudge_home_toward_music_target(target: Vector3, strength: float) -> void:
	if strength <= 0.0:
		return
	home_x = lerpf(home_x, target.x, strength)
	home_z = lerpf(home_z, target.z, strength)
	home_y = lerpf(home_y, target.y, strength * 0.45)


func _apply_music_beat_surge(mods: Dictionary, _effective_max: float) -> void:
	# #169: route beat surges through wind-up (anticipation → effort → dart).
	var anticipation: float = float(mods.get("anticipation", 0.0))
	# Derive the pre-beat only for a provider that dances (dart_chance > 0) but
	# sends no anticipation of its own. The neutral mods every non-dancing fish
	# gets carry beat_phase 0.0, and beat_anticipation(0.0) is 1.0 - the peak
	# of a beat - so this fallback used to re-arm a full 0.68 s music dart on
	# every fish every tick: burst_remaining never reached 0, which blocked
	# every hover/dart bout, peck and courtship gate and pinned fish at burst
	# speed (v0.2.52, fish probe: dart bouts 0%, speed cv 0.38 -> 0.16).
	if not mods.has("anticipation") and float(mods.get("dart_chance", 0.0)) > 0.0 \
			and mods.has("beat_phase"):
		anticipation = MusicChoreography.beat_anticipation(float(mods.get("beat_phase", 0.0)))
	if not bool(mods.get("beat_dart", false)) and anticipation < 0.35:
		return
	var surge: float = anticipation
	if bool(mods.get("beat_dart", false)):
		surge = maxf(surge, 0.85)
	# Wind-up on the pre-beat: scull + effort before peak speed.
	if surge < 0.7:
		set_meta("_ant_scull", maxf(float(get_meta("_ant_scull", 0.0)), surge))
		set_meta("_ant_effort", maxf(float(get_meta("_ant_effort", 0.0)), surge))
		set_meta("_ant_tail_cock", maxf(float(get_meta("_ant_tail_cock", 0.0)), surge * 0.85))
		return
	burst_remaining = maxf(burst_remaining, lerpf(0.32, 0.68, surge))
	var target: Vector3 = _music_cross_tank_target(mods, 0.72)
	var nudge: float = lerpf(0.14, 0.32, surge)
	_nudge_home_toward_music_target(target, nudge)
	var dart_dir: Vector3 = target - position
	if dart_dir.length_squared() < 0.08:
		dart_dir = Vector3(_behavior_rng().randf_range(-1.0, 1.0), _behavior_rng().randf_range(-0.35, 0.45), _behavior_rng().randf_range(-1.0, 1.0))
	if dart_dir.length_squared() > 1e-6:
		dart_dir = dart_dir.normalized()
		heading_offset = dart_dir * (2.0 + wander_strength * float(mods.get("wander", 1.0)) * 0.65)
		# Dance darts are voluntary, not startles — cock then go.
		_startle_remaining = 0.0
		FishAnticipation.note_turn_intent(self, dart_dir, 0.05)


func _apply_music_groove_steering(mods: Dictionary, desired: Vector3, effective_max: float) -> Vector3:
	var sweep: float = float(mods.get("sweep", 0.0))
	if sweep < 0.01:
		return desired
	# LIVING_MOTION #15 — sweep enters through the flock, not uniformly.
	if _MotionWaveScript.uses_wave(self):
		return desired
	var target: Vector3 = _music_cross_tank_target(mods, 0.55)
	var blend: float = float(mods.get("dance_blend", 1.0))
	_nudge_home_toward_music_target(target, 0.09 * sweep * blend)
	var to_target: Vector3 = target - position
	if to_target.length_squared() < 0.06:
		return desired
	var eased: float = MusicChoreography.ease_in_out_cubic(sweep)
	var pull: float = effective_max * (0.52 + eased * 1.42)
	if burst_remaining > 0.05:
		pull *= 1.12
	desired += to_target.normalized() * pull
	if bool(mods.get("overhead_view", false)):
		var phase: float = float(mods.get("beat_phase", 0.0)) / TAU
		desired += TopdownMotion.swing_path_offset(
			sweep, float(mods.get("swing_sway", 0.0)), phase, true) * effective_max
	return desired


func tick(dt: float, neighbors: Array, plants: Array, algae_array: Array, waste: Array,
		  baby_shrimp: Array, world_bounds: AABB) -> Dictionary:
	_music_mods_render_stamp = -1
	# Returns events for the SimDriver to act on (lay egg, eat waste,
	# kill prey, spawn waste, die).
	var events: Dictionary = {}

	# Dying fish are inert — no behavior, no events. _process handles the
	# sinking + fading animation and queue_free at the end of DEATH_DURATION.
	if _dying:
		return events

	age += dt
	_known_s += dt
	# #262: mood tempo eases over ≥0.5 s so a stance shift doesn't snap the beat.
	_beat_mood_mult = FishEaseArcs.damp_mood_tempo(self, _compute_beat_mood_mult(), dt)
	# Memory decay throttle. Bulk-decay grudges / habituation / heatmap once
	# every DECAY_THROTTLE_PERIOD (~5s) instead of every tick. Player-visible
	# behavior is identical (decay values change imperceptibly between ticks)
	# but we drop ~50× the dict iteration and PackedFloat32Array sweep cost.
	_decay_throttle_t -= dt
	if _decay_throttle_t <= 0.0:
		var decay_dt: float = DECAY_THROTTLE_PERIOD - _decay_throttle_t
		_decay_throttle_t = DECAY_THROTTLE_PERIOD
		# Lifetime journal: age_peak only needs to update on the throttle
		# (the difference between current age and peak grows monotonically).
		if not bio.is_empty():
			if age > float(bio.get("age_peak_s", 0.0)):
				bio["age_peak_s"] = age
		if not grudges.is_empty():
			var expired: Array = []
			for k in grudges.keys():
				grudges[k] = float(grudges[k]) - decay_dt
				if float(grudges[k]) <= 0.0:
					expired.append(k)
			for k in expired:
				grudges.erase(k)
		# PERFORMANCE_UNTHROTTLED #11 — bond arcs on the decay throttle, not every brain tick.
		# fish_social.gd: event-driven social graph + affinity decay toward 0.
		FishSocial.tick(self, decay_dt)
		if not habituated.is_empty():
			var hab_decay: float = FishMind.habituation_decay_rate(self) * decay_dt
			for k in habituated.keys():
				habituated[k] = clampf(
					float(habituated[k]) + hab_decay * 0.0008, 0.0, 1.0)
		if feed_heatmap.size() > 0:
			var heat_decay: float = pow(0.985, decay_dt / 0.1)
			_feed_heatmap_decay_mul = maxf(0.01, float(_feed_heatmap_decay_mul) * heat_decay)
			if _feed_heatmap_decay_mul < 0.22:
				for i in range(feed_heatmap.size()):
					feed_heatmap[i] *= _feed_heatmap_decay_mul
				_feed_heatmap_decay_mul = 1.0
				_feed_heatmap_best = 0.0
				_feed_heatmap_top3.clear()
	# Hunger accumulates slowly. Real fish go days without eating; we keep
	# the rate gentle so fish can spend more time on courtship / schooling
	# / exploration than on frantic foraging. 0.006/s = ~165s from sated
	# to starvation if the fish never finds a bite (longer than most
	# fish lifespans, so starvation is a real but uncommon kill switch).
	# Hunger/energy when not integrated by MindDriveSoA (#51).
	if not _drive_soa_integrated:
		hunger = clampf(hunger + dt * 0.006, 0.0, 1.0)
		if maturity == MATURITY_FRY and sim != null:
			var w_micro: Node = _world_node()
			if w_micro != null and w_micro.has_method("live_microfauna_count"):
				var micro_n: int = w_micro.live_microfauna_count()
				if micro_n > 4:
					hunger = maxf(0.0, hunger - dt * clampf(float(micro_n) / 60.0, 0.0, 1.0) * 0.012)
		var energy_drain := 0.004 + (MindDriveSoA.BURST_ENERGY_PER_S if burst_remaining > 0.0 else 0.0)
		energy = clampf(energy - dt * energy_drain, 0.0, 1.0)
		MindDriveSoA.apply_forage_and_reserves(self, dt, MindDriveSoA.forage_support(sim))
	var _burst_before: float = burst_remaining
	burst_remaining = maxf(0.0, burst_remaining - dt)
	FishEaseArcs.tick_burst_age(self, dt)
	# #216: a dart ends in a glide pose before easing back to cruise.
	if _burst_before > 0.08 and burst_remaining <= 0.0:
		FishPoseRuntime.note_action_end(self, "glide", 0.55)
	if burst_remaining <= 0.0:
		_fry_play_chase = false
	breed_cooldown = maxf(0.0, breed_cooldown - dt)
	nibble_cooldown = maxf(0.0, nibble_cooldown - dt)
	var prev_startle: float = _startle_remaining
	var startle_was: float = _startle_was
	if _startle_remaining > startle_was + 0.12 and sim != null \
			and position.y < float(sim.substrate_top_y) + 0.85:
		var slap_world: Node = _world_node()
		if slap_world != null and slap_world.has_method("spawn_substrate_dust"):
			slap_world.spawn_substrate_dust(global_position)
	_startle_was = _startle_remaining
	if _is_puffer_species() and _startle_remaining > startle_was + 0.12 \
			and _behavior_rng().randf() < 0.42:
		trigger_puff()
	_startle_remaining = maxf(0.0, _startle_remaining - dt)
	if _puff_timer > 0.0:
		_puff_timer = maxf(0.0, _puff_timer - dt)
	if schooling_strength > 0.45 and maturity != MATURITY_FRY and heading.length_squared() > 0.01:
		_glitter_cd = maxf(0.0, _glitter_cd - dt)
		var glitter_now: Vector3 = heading.normalized()
		if _glitter_cd <= 0.0 and _glitter_heading.length_squared() > 0.1 \
				and glitter_now.dot(_glitter_heading) < 0.65:
			_glitter_cd = 1.8
			var glitter_world: Node = _world_node()
			if glitter_world != null and glitter_world.has_method("spawn_scale_glitter"):
				glitter_world.spawn_scale_glitter(global_position - glitter_now * 0.22)
		_glitter_heading = glitter_now
	if prev_startle > 0.08 and _startle_remaining <= 0.0 and _trait("boldness") > 0.42 \
			and _trait("curiosity") > 0.32 and _interest_target.length_squared() > 0.08:
		_curiosity_return_t = lerpf(1.4, 2.6, _trait("curiosity"))
	if _tick_physiology_and_stress(dt, neighbors, events):
		return events

	# Behavior priority - higher tier wins. Each tier produces a desired velocity
	# (or events) for the brain.
	var desired := Vector3.ZERO
	# Burst speed uses the fish's own dart_speed_mult (heritable) when a dart
	# is active; falls back to a sensible 1.5 for non-dart-pattern bursts
	# (flee, chase) which still trigger burst_remaining.
	var burst_mult: float = dart_speed_mult if dart_speed_mult > 1.0 else 1.5
	var effective_max := max_speed * (burst_mult if burst_remaining > 0.0 else 1.0)
	var music_mods: Dictionary = _music_mods()
	effective_max *= float(music_mods.get("speed", 1.0))
	_apply_music_beat_surge(music_mods, effective_max)
	var fauna_rt: Dictionary = _fauna_runtime()
	current_mode = Mode.CRUISE

	# Tier 0: wall avoidance always runs (additive). Lateral glass only — floor
	# repulsion is handled by vertical band + home_y so fish don't climb the column.
	desired += _wall_avoid(world_bounds) * 4.0
	var shy_k: float = _shy_k()
	if shy_k > 0.08:
		var shy_host: Node = _world_node()
		var half_d: float = 4.0
		if shy_host != null and shy_host.get("TANK_HALF_D") != null:
			half_d = float(shy_host.get("TANK_HALF_D"))
		var shy_pull: Vector3 = Vector3(0.0, 0.0, half_d * 0.62 - global_position.z)
		if shy_pull.length_squared() > 0.04:
			desired += shy_pull.normalized() * effective_max * shy_k * 0.5
	# FISH_ALIVE #841 — lateral-line flinch from neighbor bursts (even behind).
	desired += FishAlive.lateral_line_flinch(self, neighbors)
	# FISH_ALIVE #521 — fear arc steering (peek/recover).
	var in_cover_now: bool = stress > STRESS_HIDE_THRESHOLD and current_mode == Mode.FLEE
	desired += FishAlive.tick_fear_arc(self, dt, in_cover_now)
	# Tier 0.1: soft anti-intersection steering. Keeps body volumes from
	# visually occupying the same space (other fish / dense plants /
	# hardscape) while staying subtle enough to preserve schooling.
	var clearance_plants: Array = [] if plants.is_empty() else (
		sim.query_plants_in_radius(position, 0.45) if sim != null else plants)
	desired += _local_clearance_push(neighbors, clearance_plants) * 1.25
	desired += _hardscape_clearance_push() * 1.6
	if _behavior_ws_bias.length_squared() > 0.0001:
		desired += _behavior_ws_bias * effective_max
	desired += _FishEnvironmentScript.steer(self, dt, effective_max)

	# Tier 0.2: SURFACE GULPING (hypoxia response). Only surface-adapted fish
	# panic-gulp at the meniscus; mid-column species rely on the softer home_y
	# lerp in the cruise tier instead of racing the whole school to the top.
	var eff_o2: float = float(sim.dissolved_o2) - _chem_o2_penalty if sim != null else 1.0
	# Spatial O2 (#23): in an unaerated tank the bottom + dead corners hold
	# less O2, so bottom dwellers feel the squeeze first.
	if sim != null and sim.aeration_air_rate < 0.2 and sim.aeration_flow_rate < 0.2:
		var col_h0: float = maxf(_water_column_height(), 0.5)
		var depth_frac: float = clampf(
			1.0 - (position.y - float(sim.substrate_top_y)) / col_h0, 0.0, 1.0)
		eff_o2 -= depth_frac * 0.08
	if sim != null and eff_o2 < SURFACE_GULP_O2:
		var col_h: float = maxf(_water_column_height(), 0.5)
		var top_frac: float = clampf((preferred_y - float(sim.substrate_top_y)) / col_h, 0.0, 1.0)
		var surface_adapted: bool = mouth_orientation == -1 or labyrinth_breather \
			or top_frac >= 0.62 or swim_pattern == "dart"
		if surface_adapted:
			var surface_y: float = _water_surface_y() - 0.15
			var gulp_dir: Vector3 = Vector3(0, surface_y - position.y, 0)
			# Add a small lateral random walk so the school of gulpers doesn't
			# converge to one column.
			gulp_dir.x += sin(_motor_phase * 0.7 + float(get_instance_id() % 100)) * 0.6
			desired += gulp_dir.normalized() * effective_max * 1.4
			current_mode = Mode.FORAGE
			if _behavior_rng().randf() < dt * 1.8:
				FishAlive.world_answer(self, "gulp")
			# Don't return — let wall avoid still mix in so we don't pin to glass.

	# Tier 0.3: EGG-GUARDING / BROODING. Pair-bonding species (currently
	# the "hover" pattern, i.e. angelfish) stay near the egg cluster for
	# BROODING_DURATION after spawning. Behavior:
	#   - Hover within ~0.4u of brooding_at.
	#   - Chase the nearest non-partner intruder within BROODING_RADIUS,
	#     producing visible territorial defense.
	#   - Other tiers (food, partner-seeking) are suppressed via early
	#     return so the parents don't wander off mid-watch.
	if brooding_remaining > 0.0:
		brooding_remaining = maxf(0.0, brooding_remaining - dt)
		current_mode = Mode.COURT  # closest mode we have to "guarding"
		# Keep nests below the meniscus — brooding parents shouldn't pin at surface.
		var nest_ceiling: float = _water_surface_y() - 0.55
		if brooding_at.y > nest_ceiling:
			brooding_at.y = nest_ceiling
		# Hold position at the nest. Damp velocity so the fish actually
		# settles instead of orbiting.
		var to_nest: Vector3 = brooding_at - position
		desired += to_nest * 1.5
		# Find the closest non-partner intruder to chase off.
		var threat: Fish = null
		var threat_d2: float = BROODING_RADIUS * BROODING_RADIUS
		for n in neighbors:
			if not (n is Fish):
				continue
			var nf: Fish = n
			if nf == partner or nf == self:
				continue
			if nf.maturity == MATURITY_FRY:
				continue
			var d2: float = nf.position.distance_squared_to(position)
			if d2 < threat_d2:
				threat_d2 = d2
				threat = nf
		if threat != null:
			var to_t: Vector3 = threat.position - position
			if to_t.length_squared() > 1e-4:
				desired += to_t.normalized() * effective_max * 1.8
				if burst_remaining < 0.25:
					burst_remaining = 0.25
		elif to_nest.length() < 0.6:
			# PARENTAL CARE: with no intruder to chase, the parent hovers over
			# the clutch and fans it — a gentle pectoral-driven shimmy that
			# oxygenates the eggs. Reads as attentive, devoted tending.
			if _fidget_remaining <= 0.0 and _behavior_rng().randf() < dt * 0.5:
				_fidget_kind = 1   # shimmy = fanning motion
				_fidget_remaining = 0.7
			mood = clampf(mood + dt * 0.08, -1.0, 1.0)   # proud, settled parent
		target_velocity = _apply_target_from_desired(desired, effective_max)
		return events

	# Tier 0.32: TERRITORY DEFENSE. Territorial species enforce a personal
	# zone around home_x/y/z. Same-species intruders inside home_radius
	# get chased out; subordinates (smaller, younger) yield instead. Alpha
	# rank = size_potential × age_factor — bigger and older wins. Real
	# cichlid + betta + gourami behavior.
	_territory_cooldown = maxf(0.0, _territory_cooldown - dt)
	if is_territorial and maturity == MATURITY_ADULT \
			and _territory_cooldown <= 0.0 and brooding_remaining <= 0.0:
		# Validate ongoing chase.
		if _territory_chase_target != null:
			if not is_instance_valid(_territory_chase_target) \
					or _territory_chase_target.is_queued_for_deletion() \
					or _territory_chase_target.get("_dying") == true \
					or _territory_chase_target.maturity == MATURITY_FRY \
					or _territory_chase_target.position.distance_squared_to(position) \
						> (home_radius * 2.5) * (home_radius * 2.5):
				_territory_chase_target = null
				_territory_chase_t = 0.0
				_territory_cooldown = TERRITORY_CHASE_COOLDOWN
		# Pick a new target if needed.
		if _territory_chase_target == null:
			var my_rank: float = size_potential * (0.5 + 0.5 * clampf(age / max_age_s, 0.0, 1.0))
			var best_int: Fish = null
			var best_score: float = 0.0
			for n in neighbors:
				if not (n is Fish):
					continue
				var nf: Fish = n
				if nf == self or nf == partner or nf.species != species:
					continue
				if nf.maturity == MATURITY_FRY:
					continue
				# Is the intruder inside my home zone?
				var dx: float = nf.position.x - home_x
				var dz: float = nf.position.z - home_z
				if dx * dx + dz * dz > home_radius * home_radius:
					continue
				var their_rank: float = nf.size_potential \
					* (0.5 + 0.5 * clampf(nf.age / nf.max_age_s, 0.0, 1.0))
				if their_rank >= my_rank:
					# Subordinate-to-them — we yield rather than chase.
					continue
				# Score = how deep they are inside my radius (closer to my
				# center = higher priority chase).
				var depth: float = home_radius * home_radius - (dx * dx + dz * dz)
				if depth > best_score:
					best_score = depth
					best_int = nf
			if best_int != null:
				_territory_chase_target = best_int
				_territory_chase_t = 0.0
				# #158: threat display before the charge (hold, then go).
				FishAnticipation.note_threat_display(self)
		if _territory_chase_target != null and is_instance_valid(_territory_chase_target):
			_territory_chase_t += dt
			var to_t: Vector3 = _territory_chase_target.position - position
			# Hold 0.35–0.8 s in threat pose before the burst charge.
			var threat_hold: float = lerpf(0.35, 0.8, 1.0 - clampf(stress, 0.0, 1.0))
			if _territory_chase_t < threat_hold:
				FishAnticipation.note_threat_display(self)
				desired *= 0.15
			elif to_t.length_squared() > 1e-4:
				desired += to_t.normalized() * effective_max * 1.6
				if burst_remaining < 0.2:
					burst_remaining = 0.2
			# Hit the intruder with a small stress nudge so a chase produces
			# the visible flee response on their end.
			var tgt: Fish = _territory_chase_target
			tgt.stress = clampf(tgt.stress + dt * 0.20, 0.0, 1.0)
			# Grudge formation: the chasee remembers WHO chased it (by id).
			# 10 real-time minutes. The food-finder and home-pull code can
			# read grudges[chaser_id] to give the bully extra berth instead
			# of just "predator-class avoidance".
			if id != "" and not tgt.grudges.has(id):
				tgt.grudges[id] = 600.0
			# End the chase after a short bout — the intruder gets the
			# message; we go on cooldown so chases don't loop forever.
			if _territory_chase_t >= TERRITORY_CHASE_DURATION:
				# Dominance + bio: chaser earns a fight win, both fish drift
				# in rank. The drift is small (0.02) so a single fight doesn't
				# flip the hierarchy — but consistent winners accumulate
				# clear alpha status across many bouts.
				if not bio.is_empty():
					bio["fights_won"] = int(bio.get("fights_won", 0)) + 1
				FishAlive.maybe_earn_fin_nick(self, 0.06)
				rank_within_species = clampf(rank_within_species + 0.02, 0.0, 1.0)
				tgt.rank_within_species = clampf(tgt.rank_within_species - 0.02, 0.0, 1.0)
				_territory_chase_target = null
				_territory_chase_t = 0.0
				_territory_cooldown = TERRITORY_CHASE_COOLDOWN
			target_velocity = _apply_target_from_desired(desired, effective_max)
			return events

	# Tier 0.34: CLEANING STATION (fish side). When stress is elevated and
	# a cleaner shrimp/wrasse is within reach, the fish swims over and
	# parks for a clean. Real coral-reef + freshwater behavior — the
	# recipient slows, tilts, and visibly "presents" gills/flanks for
	# parasite-pick service. Shrimp side handles the actual stress drop;
	# this just steers the fish into position.
	if maturity != MATURITY_FRY and stress > 0.45 and sim != null:
		var cleaner: Node3D = _find_nearest_cleaner(3.0)
		if cleaner != null:
			_seeking_clean = true
			var to_c: Vector3 = (cleaner as Node3D).position - position
			var d: float = to_c.length()
			if d > 0.45:
				# Approach the cleaning station — moderate pull so we
				# arrive without overshoot.
				desired += to_c.normalized() * effective_max * 0.65
			else:
				# Parked: damp velocity, hold a small tilt, gain a tiny
				# stress relief (mirrors the shrimp's contribution so
				# fast-disappearing shrimp still produce some calm).
				_being_cleaned = 1.0
				stress = maxf(0.0, stress - dt * 0.18)
				desired *= 0.05
			target_velocity = _apply_target_from_desired(desired, effective_max)
			return events
	else:
		_seeking_clean = false
	# Cleaned-flag decays so the tilt smoothly clears.
	if _being_cleaned > 0.0:
		_being_cleaned = maxf(0.0, _being_cleaned - dt * 1.2)

	# Tier 0.34b: WOOD & BIOFILM GRAZER. Plecos, otos, hillstream loaches,
	# and corys actively seek placed driftwood/biofilm props (mopani, cholla,
	# leaf litter, moss balls, feeding dish) to rasp biofilm and graze.
	var is_biofilm_grazer: bool = wood_grazer or _BIOFILM_GRAZER_SPECIES.has(species)
	if is_biofilm_grazer and maturity != MATURITY_FRY and sim != null:
		var wood_pos: Vector3 = sim.nearest_driftwood_pos(position) if wood_grazer else Vector3.ZERO
		var w_wood: Node = _world_node()
		if w_wood != null and w_wood.has_method("query_biofilm_site_near"):
			var bio_pos: Vector3 = w_wood.query_biofilm_site_near(position, 4.5)
			if bio_pos != Vector3.ZERO and (wood_pos == Vector3.ZERO \
					or position.distance_squared_to(bio_pos) < position.distance_squared_to(wood_pos)):
				wood_pos = bio_pos
		if wood_pos == Vector3.ZERO and wood_grazer and w_wood != null and w_wood.has_method("query_build_shelter_near"):
			wood_pos = w_wood.query_build_shelter_near(position, 4.0)
		if wood_pos != Vector3.ZERO:
			var to_wood: Vector3 = wood_pos - position
			var d_wood: float = to_wood.length()
			# Hungry grazers pull hard; satiated ones gently hold a
			# rest position next to the wood/leaf litter.
			var pull_scale: float = 1.0 if wood_grazer else 0.58
			var hunger_pull: float = lerpf(0.28, 1.0, clampf(hunger * 1.5, 0.0, 1.0)) * pull_scale
			if d_wood > 0.45:
				desired += to_wood.normalized() * effective_max * hunger_pull
			else:
				# At the wood/biofilm site — damp velocity, nibble biofilm locally.
				desired *= 0.25
				if hunger > 0.18:
					hunger = maxf(0.0, hunger - dt * 0.010)
	if (species == "reef_fish" or species == "clownfish") and maturity != MATURITY_FRY and sim != null:
		var host: Node = null
		var host_d2: float = 9.0
		for plant in sim.query_plants_in_radius(position, 3.0):
			if not is_instance_valid(plant):
				continue
			if String(plant.get("coral_form")) != "anemone":
				continue
			var host_pos: Vector3 = plant.global_position
			var stored_pos: Variant = plant.get("_world_pos")
			if stored_pos is Vector3:
				host_pos = stored_pos
			var d2: float = position.distance_squared_to(host_pos)
			if d2 < host_d2:
				host_d2 = d2
				host = plant
		if host != null:
			var host_at: Vector3 = host.global_position
			var held_pos: Variant = host.get("_world_pos")
			if held_pos is Vector3:
				host_at = held_pos
			var to_host: Vector3 = host_at - position
			if host_d2 > 0.36 and to_host.length_squared() > 0.0001:
				desired += to_host.normalized() * effective_max * 0.42
			else:
				desired *= 0.18
				# Reading the wood as a meal: low-rate hunger relief
				# proportional to existing biofilm on this driftwood.
				if hunger > 0.2:
					hunger = maxf(0.0, hunger - dt * 0.012)

	# Built ledges / outcrops — hoverers perch and ambush predators wait.
	if (swim_pattern == "hover" or swim_pattern == "cruise" or swim_pattern == "sit") \
			and maturity == MATURITY_ADULT and sim != null:
		var w_perch: Node = _world_node()
		if w_perch != null and w_perch.has_method("query_build_shelter_near"):
			var ledge: Vector3 = w_perch.query_build_shelter_near(position, 3.0)
			if ledge != Vector3.ZERO:
				var to_ledge: Vector3 = ledge - position
				if to_ledge.length() > 0.4:
					desired += to_ledge.normalized() * effective_max * 0.38
				elif hunger < 0.45:
					desired *= 0.22

	# Labyrinth hammock perching (bettas & gouramis) + bubble-column surfing.
	if maturity != MATURITY_FRY and sim != null:
		var w_hab: Node = _world_node()
		if w_hab != null and _HAMMOCK_SPECIES.has(species) \
				and w_hab.has_method("query_hammock_near") and hunger < 0.55:
			var h_phase: float = sin(age * 0.14 + float(id.hash() % 97))
			if h_phase > 0.25:
				var h_pos: Vector3 = w_hab.query_hammock_near(position, 4.5)
				if h_pos != Vector3.ZERO:
					var to_h: Vector3 = h_pos - position
					if to_h.length() > 0.32:
						desired += to_h.normalized() * effective_max * 0.44
					else:
						desired *= 0.15
		elif w_hab != null and _BUBBLE_SURF_SPECIES.has(species) \
				and w_hab.has_method("query_bubble_column_near") and hunger < 0.65:
			var b_phase: float = sin(age * 0.22 + float(id.hash() % 113))
			if b_phase > 0.55:
				var b_pos: Vector3 = w_hab.query_bubble_column_near(position, 3.8)
				if b_pos != Vector3.ZERO:
					var xz_d: float = Vector2(b_pos.x - position.x, b_pos.z - position.z).length()
					if xz_d < 0.65:
						# Riding the rising bubble stream upward with playful buoyancy.
						desired += Vector3(0.0, effective_max * 0.72, 0.0)
					else:
						var aim_b := Vector3(b_pos.x, maxf(position.y, b_pos.y + 0.4), b_pos.z)
						desired += (aim_b - position).normalized() * effective_max * 0.42

	# Tier 0.35: FRY PLANT SHELTER. Fresh fry seek the densest nearby plant
	# patch and hold position inside it until they hit juvenile stage. Real
	# fry do this instinctively — the foliage hides them from adult
	# predation and gives them first access to infusoria growing on leaves.
	# Once within ~0.5 units the fry dampens its velocity so it "nestles"
	# in the plant rather than orbiting around it. Play (tier 3.8) and
	# food (tier 1b) still fire when their conditions are met — this only
	# provides a default resting bias.
	if maturity == MATURITY_FRY:
		if sim != null:
			var cloud := Vector3.ZERO
			var cloud_n: int = 0
			for other in sim.fish:
				if other == self or not is_instance_valid(other):
					continue
				if int(other.get("maturity")) != MATURITY_FRY:
					continue
				var to_fry: Vector3 = other.position - position
				var fry_d2: float = to_fry.length_squared()
				if fry_d2 < 1.2 and fry_d2 > 0.01:
					cloud += to_fry
					cloud_n += 1
				if cloud_n >= 6:
					break
			if cloud_n >= 2 and cloud.length_squared() > 1e-6:
				desired += cloud.normalized() * effective_max * 0.24
				if randf() < dt * 1.4:
					var shimmer_world: Node = _world_node()
					if shimmer_world != null and shimmer_world.has_method("spawn_scale_glitter"):
						shimmer_world.spawn_scale_glitter(global_position)
		var shelter: Plant = null
		var shelter_d2: float = 16.0  # within 4 units
		var candidates: Array = SimGate.query_plants_in_radius(sim, position, 4.0, plants)
		for p in candidates:
			if not is_instance_valid(p):
				continue
			if p.biomass() < 8:
				continue
			var d2: float = p._world_pos.distance_squared_to(position)
			if d2 < shelter_d2:
				shelter_d2 = d2
				shelter = p
		# Fry refuge under floater roots (#32).
		var w_fry: Node = _world_node()
		var floater_cover: FloatingPlant = null
		if w_fry != null and w_fry.has_method("query_floaters_in_radius"):
			for fp in w_fry.query_floaters_in_radius(position, 3.5):
				if fp is FloatingPlant and (fp as FloatingPlant).is_fry_cover():
					var fd2: float = fp.position.distance_squared_to(position)
					if fd2 < shelter_d2:
						shelter_d2 = fd2
						floater_cover = fp
		if floater_cover != null:
			var to_roots: Vector3 = floater_cover.position - position
			to_roots.y -= floater_cover.root_length_current * 0.4
			if to_roots.length() > 0.5:
				desired += to_roots.normalized() * effective_max * 0.55
			else:
				desired *= 0.12
		elif w_fry != null and w_fry.has_method("query_lily_pads_in_radius"):
			var lily_cover: Node3D = null
			for lp in w_fry.query_lily_pads_in_radius(position, 4.0):
				if not is_instance_valid(lp) or not lp.has_method("fry_shade_factor"):
					continue
				if float(lp.fry_shade_factor()) < 0.2:
					continue
				var lp_pos: Vector3 = lp.global_position
				if lp.has_method("surface_rest_position"):
					lp_pos = lp.surface_rest_position()
				var ld2: float = Vector2(lp_pos.x - position.x, lp_pos.z - position.z).length_squared()
				if ld2 < shelter_d2:
					shelter_d2 = ld2
					lily_cover = lp
			if lily_cover != null:
				var to_pad: Vector3 = lily_cover.global_position - position
				if lily_cover.has_method("surface_rest_position"):
					to_pad = lily_cover.surface_rest_position() - position
				to_pad.y = -0.35
				if to_pad.length() > 0.45:
					desired += to_pad.normalized() * effective_max * 0.5
				else:
					desired *= 0.18
		elif shelter != null:
			var to_plant: Vector3 = shelter._world_pos - position
			to_plant.y += 0.3  # aim for mid-plant, not substrate base
			var dist: float = to_plant.length()
			if dist > 0.5:
				# Steer toward the plant at a gentle pace.
				desired += to_plant.normalized() * effective_max * 0.6
			else:
				# Inside the plant — dampen velocity to hold position.
				desired *= 0.15
		elif w_fry != null and w_fry.has_method("query_build_shelter_near"):
			var fry_cave: Vector3 = w_fry.query_build_shelter_near(position, 3.5)
			if fry_cave != Vector3.ZERO:
				var to_cave: Vector3 = fry_cave - position
				if to_cave.length() > 0.45:
					desired += to_cave.normalized() * effective_max * 0.52
				else:
					desired *= 0.14

	# Tier 0.4: FRY FLEE FROM ADULT CONSPECIFICS. Real fry instinctively dart
	# away from larger same-species fish that might cannibalize them. We
	# add a strong repulsion vector from any non-fry conspecific within
	# ~1.5 units. Burst is triggered so the flee reads as a panic dart
	# rather than steady drift.
	if maturity == MATURITY_FRY:
		var flee_threat: Fish = null
		var flee_d2_best: float = 2.25  # 1.5^2
		for n in neighbors:
			if not (n is Fish):
				continue
			var nf: Fish = n
			if nf.species != species or nf.maturity == MATURITY_FRY:
				continue
			var d2: float = nf.position.distance_squared_to(position)
			if d2 < flee_d2_best:
				flee_d2_best = d2
				flee_threat = nf
		if flee_threat != null:
			current_mode = Mode.FLEE
			var away: Vector3 = position - flee_threat.position
			if away.length_squared() > 1e-4:
				# #282: C-start sharp, then curved recovery.
				desired += FishEaseArcs.escape_then_curve(self, away) * effective_max * 2.0
				if burst_remaining < 0.3:
					burst_remaining = 0.3
				stress = clampf(stress + 0.15, 0.0, 1.0)

	# Tier 0.5: TERRITORIAL DEFENSE. swim_pattern "hover" species (angelfish)
	# claim a small territory around home_x/home_z and chase off conspecifics
	# OR similar-sized neighbors that enter it. Real angelfish behaviour - a
	# mated pair claims a corner of the tank and herds intruders out.
	if swim_pattern == "hover" and maturity == MATURITY_ADULT:
		for n in neighbors:
			if not (n is Fish):
				continue
			var intruder: Fish = n
			# Don't chase your own partner or fry.
			if intruder == partner:
				continue
			if intruder.maturity == MATURITY_FRY:
				continue
			# Is the intruder INSIDE my territory? Use home_radius.
			var dx: float = intruder.position.x - home_x
			var dz: float = intruder.position.z - home_z
			var d2: float = dx * dx + dz * dz
			if d2 < home_radius * home_radius:
				# Push outward, with the chasing fish pursuing the intruder
				# in the direction AWAY from home. Visible aggressive lunge.
				var to_intruder: Vector3 = intruder.position - position
				if to_intruder.length_squared() > 0.04:
					desired += to_intruder.normalized() * effective_max * 0.9
					if burst_remaining <= 0.0 and energy > 0.4:
						burst_remaining = 0.3

	# Tier 0.6: STRESS HIDE-IN-PLANTS. When stress crosses STRESS_HIDE_THRESHOLD
	# (chronic distress — repeated predator scares, hypoxia, etc.), the fish
	# breaks off courtship / foraging and steers into the densest plant
	# patch. Real fish do exactly this; reads as "this one is scared and
	# wants out of the open." Big plants only (≥6 voxels) so a wisp of
	# fresh growth doesn't count as cover.
	# Desperation overrides fear (#86): a starving fish braves the open to feed
	# even when stressed — need-arbitration, not a fixed fear response.
	if stress > STRESS_HIDE_THRESHOLD and hunger < 0.85:
		var nearest_cover: Plant = null
		var cover_d2: float = 9.0  # within 3 units to count as reachable
		var cover_candidates: Array = SimGate.query_plants_in_radius(sim, position, 3.0, plants)
		for p in cover_candidates:
			if not is_instance_valid(p):
				continue
			if p.biomass() < 6:
				continue
			var d2: float = p._world_pos.distance_squared_to(position)
			d2 += absf(p._world_pos.y - preferred_y) * 0.35
			if d2 < cover_d2:
				cover_d2 = d2
				nearest_cover = p
		if nearest_cover != null:
			var to_cover: Vector3 = nearest_cover._world_pos - position
			to_cover.y = lerpf(preferred_y, nearest_cover._world_pos.y + 0.4, 0.55)
			desired += to_cover.normalized() * effective_max * 0.7
			current_mode = Mode.FLEE
			if _fear_phase != FishAlive.FEAR_HIDE and _fear_phase != FishAlive.FEAR_PEEK:
				_fear_phase = FishAlive.FEAR_HIDE
				_fear_phase_t = maxf(_fear_phase_t, 2.5)
			FishAlive.world_answer(self, "hide")
		else:
			var w_stress: Node = _world_node()
			if w_stress != null and w_stress.has_method("query_build_shelter_near"):
				var cave_pt: Vector3 = w_stress.query_build_shelter_near(position, 3.5)
				if cave_pt != Vector3.ZERO:
					var to_cave: Vector3 = cave_pt - position
					to_cave.y = lerpf(preferred_y, cave_pt.y + 0.2, 0.5)
					desired += to_cave.normalized() * effective_max * 0.65
					current_mode = Mode.FLEE

	# Tier 1: COURTSHIP. Already paired? Continue the dance toward spawn.
	if partner != null:
		if not is_instance_valid(partner) or partner.is_queued_for_deletion() \
				or partner.get("_dying") == true or partner.maturity != MATURITY_ADULT:
			partner = null
			court_timer = 0.0
			_courtship_flare = false
			_courtship_sync = false
			_courtship_intensity = 0.0
		else:
			current_mode = Mode.COURT
			# REJECTION BEAT. Courtship is a real negotiation, not a timer.
			# Early in the dance the female may reject an unimpressive suitor
			# (low rank/size, or she's stressed/unwell) — she breaks off, darts
			# away, and the male is left displaying to no one. Only fires in the
			# first third of the dance so committed pairs still spawn.
			if sex == 1 and court_timer < COURT_DURATION * 0.33 and court_timer > 0.4:
				var suitor_appeal: float = partner.rank_within_species * 0.5 \
					+ clampf(partner.growth_factor - 0.8, 0.0, 0.6) + mood * 0.2
				var reject_chance: float = clampf(0.06 - suitor_appeal * 0.05 + stress * 0.08, 0.0, 0.12)
				if _behavior_rng().randf() < reject_chance * dt:
					# She's not interested. Both reset; she flees a beat.
					if is_instance_valid(partner) and not partner.is_queued_for_deletion() \
							and partner.get("_dying") != true:
						partner.partner = null
						partner.court_timer = 0.0
						partner._courtship_flare = false
						partner.mood = clampf(partner.mood - 0.15, -1.0, 1.0)
					partner = null
					court_timer = 0.0
					_courtship_flare = false
					_courtship_intensity = 0.0
					burst_remaining = 0.35
					return events
			var to_partner: Vector3 = partner.position - position
			var dist: float = to_partner.length()
			# Swim alongside (not into) the partner: target a point slightly to one side.
			# #173: prefer the camera-facing flank when either side works.
			var cam_court: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
			var flank: Vector3 = MotionStaging.prefer_camera_broadside(self, partner, cam_court)
			var side: Vector3 = (flank if flank.length_squared() > 1e-4 \
				else to_partner.cross(Vector3.UP).normalized()) * 0.4
			var courtship_target: Vector3 = partner.position + side
			courtship_target.y = lerpf(home_y, partner.home_y, 0.5)
			# #177: keep the dance in camera-clear water when behaviour allows.
			var los_plants: Array = SimGate.query_plants_in_radius(sim, courtship_target, 3.5, plants)
			courtship_target = MotionStaging.prefer_visible_site(
				courtship_target, cam_court, los_plants, 0.9)
			# Courtship intensity ramp: builds from 0 to 1 over the full
			# COURT_DURATION. Drives the gradual acceleration of the S-curve
			# dance, fin flare, and color saturation boost so the display
			# crescendos toward the spawn flash.
			_courtship_intensity = clampf(court_timer / COURT_DURATION, 0.0, 1.0)
			# MALE COURTING DISPLAY. Real male guppies + bettas parade
			# alongside the female in a tight S-curve, flaring their tail
			# fins to maximum spread. We simulate this by adding a
			# sinusoidal lateral offset (the S-curve) when the male is
			# close enough to display, scaled by the courtship sequence
			# duration so the dance accelerates as the spawn approaches.
			if sex == 0 and dist < 1.8:
				# Phase speed ramps from 3.0 → 6.0 as intensity builds.
				var t_phase: float = court_timer * lerpf(3.0, 6.0, _courtship_intensity)
				# Per-species courtship choreography. Each pattern picks a
				# distinct lateral / vertical envelope so the dance reads
				# differently per fish without needing per-species presets.
				var s_amp: float = lerpf(0.15, 0.45, _courtship_intensity)
				var lateral: Vector3 = to_partner.cross(Vector3.UP).normalized()
				var s_offset: Vector3 = Vector3.ZERO
				match swim_pattern:
					"dart":
						# Jerky lateral flash + brief pauses. #287 rounds each
						# corner over ~2 frames instead of a hard sign(sin).
						var snap: float = FishEaseArcs.rounded_snap(t_phase)
						s_offset = lateral * snap * s_amp * 1.2
					"hover":
						# Tight vertical figure-8 around the partner — real
						# angelfish + discus court. Adds a Y-component that
						# crosses lateral on a different beat.
						s_offset = lateral * sin(t_phase) * s_amp * 0.55
						s_offset.y += sin(t_phase * 2.0) * s_amp * 0.7
					"meander":
						# Slow wide lateral display — long-fin show species.
						s_offset = lateral * sin(t_phase * 0.6) * s_amp * 1.4
					"cruise":
						# Wide circling — fast open-water species (danios,
						# rainbows). Lateral with a forward push so the
						# orbit reads as forward motion.
						s_offset = lateral * sin(t_phase) * s_amp
						s_offset += to_partner.normalized() * sin(t_phase * 0.5) * s_amp * 0.4
					_:
						# Default school / shoal: side-by-side parallel S-curve.
						s_offset = lateral * sin(t_phase) * s_amp
				desired += (courtship_target + s_offset - position).normalized() \
					* effective_max * 0.85
				# Mark the renderer flag - _apply_render() uses it to flare the
				# tail wag amplitude AND temporarily boost the bank angle so
				# the dance reads visually.
				_courtship_flare = true
			else:
				desired += (courtship_target - position).normalized() * effective_max * 0.7
				_courtship_flare = false
			# Female receptivity. While the male flashes side-by-side, the
			# female slows + holds station (real fish behavior - she's
			# evaluating the male's display). Subtle pull-back so she
			# isn't chasing.
			if sex == 1 and dist < 1.5:
				desired *= 0.55
			court_timer += dt
			# Final-beat sync window: both fish puff up + flare in unison
			# in the last 0.5s before egg drop. The render pass picks
			# this up as a bigger pulse so the spawn moment reads visually.
			var pre_spawn: bool = court_timer >= COURT_DURATION - 0.5 and dist < 1.6
			_courtship_sync = pre_spawn
			if pre_spawn and partner != null:
				partner._courtship_sync = true
			# Spawn when we've been close enough for long enough.
			if dist < 1.2 and court_timer >= COURT_DURATION:
				current_mode = Mode.SPAWN
				if is_livebearer:
					var female: Fish = self if sex == 1 else partner
					var male: Fish = partner if sex == 1 else self
					if female != null and male != null:
						female._gestation_progress = 0.01
						female._gestation_genome = female.produce_offspring_genome(male)
				elif is_mouthbrooder or (partner != null and partner.is_mouthbrooder):
					# Mouthbrooders: the female scoops up the fertilized
					# eggs and incubates them in her throat. Visible bulge
					# grows for MOUTHBROOD_DURATION before fry release.
					var mom: Fish = self if sex == 1 else partner
					var dad: Fish = partner if sex == 1 else self
					if mom != null and dad != null:
						mom._mouthbrood_progress = 0.01
						mom._mouthbrood_genome = mom.produce_offspring_genome(dad)
						mom._mouthbrood_count = mini(mom.clutch_size, 4)
				else:
					events["lay_egg_with"] = partner
				breed_cooldown = 35.0
				energy = maxf(0.0, energy - 0.35)
				# Post-spawn burst: both fish dart apart visibly. Gives
				# the moment a clean "and we're done" punctuation
				# instead of cleanly resuming cruise.
				burst_remaining = 0.4
				_belly_flash = 0.55
				partner.breed_cooldown = 35.0
				partner.energy = maxf(0.0, partner.energy - 0.35)
				partner.burst_remaining = 0.4
				partner._belly_flash = 0.55
				breed_count += 1
				partner.breed_count += 1
				# Bio: both parents log an offspring. Each spawn produces a
				# variable clutch but we count the *event* (one breeding
				# moment) — the player sees "4 offspring" and reads that
				# as four successful breeds, which matches reality better
				# than fry-counted-on-egg-hatch.
				if not bio.is_empty():
					bio["offspring"] = int(bio.get("offspring", 0)) + 1
				if partner != null and not partner.bio.is_empty():
					partner.bio["offspring"] = int(partner.bio.get("offspring", 0)) + 1
				# Pair bond + shared joy. Successful mates form a lasting
				# positive affinity (recorded as longest_friend) and both get
				# a mood lift — relationships you can read across the tank.
				if partner != null:
					if partner.id != "":
						bonds[partner.id] = clampf(float(bonds.get(partner.id, 0.0)) + 0.5, -1.0, 1.0)
					if id != "":
						partner.bonds[id] = clampf(float(partner.bonds.get(id, 0.0)) + 0.5, -1.0, 1.0)
					if not bio.is_empty():
						bio["longest_friend_id"] = partner.id
					if not partner.bio.is_empty():
						partner.bio["longest_friend_id"] = id
					mood = clampf(mood + 0.4, -1.0, 1.0)
					partner.mood = clampf(partner.mood + 0.4, -1.0, 1.0)
					remember("bred", position, 16.0)
					partner.remember("bred", position, 16.0)
				partner.partner = null
				partner = null
				court_timer = 0.0
				_courtship_flare = false
				_courtship_sync = false
				_courtship_intensity = 0.0
			target_velocity = _apply_target_from_desired(desired, effective_max)
			return events

	# Tier 1a': FISH LIFE (fish_life_bouts.gd). A male livebearer tails a
	# female and pulls ahead of her into the sigmoid display; failing that, a
	# well-fed fish picks at a blade, the glass or the surface film. Both hand
	# back ZERO when idle, and the normal tiers below carry on.
	var life_steer: Vector3 = Vector3.ZERO
	if is_livebearer:
		life_steer = _FishLifeBouts.livebearer_steer(self, neighbors, dt, effective_max)
	if life_steer == Vector3.ZERO:
		life_steer = _FishLifeBouts.peck_steer(self, plants, dt, effective_max,
			SimGate.daylight(sim, 1.0) if sim != null else 1.0)
	if life_steer != Vector3.ZERO:
		desired += life_steer
		target_velocity = _apply_target_from_desired(desired, effective_max)
		return events

	# Tier 1b: SCAVENGE WASTE. Fish opportunistically eat waste particles
	# that drift past. Cheaper than chasing live food. Applies to all fish,
	# herbivores or not, when even slightly hungry.
	#
	# Surface-skim feeding: top-dwellers (preferred_y >= 4.5) get a vertical-
	# affinity bonus on KIND_FOOD that bobs on the surface — the real-world
	# behavior of killifish / danios / hatchetfish racing each other to the
	# top of the tank when flakes land. Implemented as a score penalty on
	# food that's BELOW the fish's preferred Y, so surface dwellers ignore
	# sunk pellets and grab surface ones first, while bottom dwellers do
	# the opposite (loaches and cory hoover sunk food).
	if hunger > 0.3 and maturity != MATURITY_FRY:
		# Pecking order at feed events. Bold fish (high dart_chance, low
		# stress) see food from farther away and pursue more aggressively
		# than timid fish, so dropped pellets visibly draw a queue: bold
		# ones up front, timid ones lagging at the back.
		var boldness: float = _boldness()
		var best_w: WasteParticle = null
		var second_w: WasteParticle = null
		# Range scales with boldness: timid fish see ~6u, bold ones see ~14u.
		var awareness: float = 36.0 + boldness * 72.0
		var best_d2: float = awareness
		var second_d2: float = awareness
		# Spatial memory of recent feed taps — drag the awareness radius
		# toward recently-fed spots so the fish "remembers" where pellets
		# usually land.
		var memory_bias: Vector3 = Vector3.ZERO
		var memory_pull: float = 0.0
		if sim != null and sim.has_method("recent_feed_spot_bias"):
			var bias: Dictionary = sim.recent_feed_spot_bias(position, 16.0)
			memory_bias = bias.get("offset", Vector3.ZERO)
			memory_pull = float(bias.get("strength", 0.0))
		var waste_near: Array = waste
		if sim != null and sim.has_method("query_waste_in_radius"):
			waste_near = sim.query_waste_in_radius(position, 12.0)
		for w in waste_near:
			if not is_instance_valid(w):
				continue
			var wpos: Vector3 = (w as Node3D).global_position
			var max_dist: float = 12.0 if w.kind == 3 else 4.0
			if not _sees_world_pos(wpos, max_dist):
				continue
			# Fish prefer fresh-fallen waste in mid-water, not settled.
			if w.settled and _behavior_rng().randf() > 0.4:
				continue
			var d2: float = (w as Node3D).global_position.distance_squared_to(position)
			var max_dist_sq: float = 144.0 if w.kind == 3 else 16.0 # 3=FOOD, 16.0=4.0^2 for regular waste
			# Y-affinity bias: penalize food in the WRONG water column for
			# this fish. Effect is mild (×1.5 at maximum penalty) so a
			# truly hungry fish still chases anything, but in normal play
			# the top-dwellers win the surface flakes and bottom-dwellers
			# clean up settled pellets.
			if w.kind == 3:
				var w_y: float = (w as Node3D).global_position.y
				var y_delta: float = absf(w_y - preferred_y)
				d2 *= 1.0 + clampf(y_delta * 0.18, 0.0, 0.5)
				if y_delta > home_y_radius * 1.5:
					d2 *= 1.0 + clampf((y_delta - home_y_radius * 1.5) * 0.45, 0.0, 1.0)
				d2 *= _food_appeal_multiplier(w)
				# Bold fish discount food cost; timid fish inflate it — but hunger
				# urgency overrides pecking order so timid fish aren't starved (#51).
				var hunger_urgency: float = clampf((hunger - 0.42) / 0.58, 0.0, 1.0)
				var bold_scale: float = lerpf(1.6, 0.55, clampf(boldness / 1.8, 0.0, 1.0))
				d2 *= lerpf(bold_scale, 1.0, hunger_urgency * 0.9)
				d2 *= lerpf(1.0, 0.82, rank_within_species * hunger_urgency * 0.35)
			if d2 < max_dist_sq and d2 < best_d2:
				second_d2 = best_d2
				second_w = best_w
				best_d2 = d2
				best_w = w
			elif d2 < max_dist_sq and d2 < second_d2:
				second_d2 = d2
				second_w = w
		# If no food in sight but we remember a recent drop, drift toward
		# the remembered spot so the school converges before the pellets
		# even hit our awareness range.
		if best_w == null and memory_pull > 0.0 and hunger > 0.45:
			desired += memory_bias.normalized() * effective_max * memory_pull * boldness
		if best_w != null:
			# #160: visible hesitation when two morsels are nearly tied.
			if second_w != null and best_d2 > 0.04 \
					and second_d2 < best_d2 * 1.35 \
					and _behavior_rng().randf() < 0.22:
				FishAnticipation.note_hesitation(self)
				desired *= 0.2
				FishAnticipation.note_turn_intent(self,
					second_w.global_position - global_position, dt)
			current_mode = Mode.FORAGE
			var to_w: Vector3 = best_w.global_position - position
			var bite_dist: float = to_w.length()
			# #183: curve toward the morsel early so intent reads before arrival.
			desired += MotionStaging.curve_intent(self, best_w.global_position) * effective_max
			# #281: curve while far, straighten into the strike.
			if to_w.length_squared() > 1e-6:
				desired += FishEaseArcs.curve_approach(self, to_w) * effective_max * 0.85
			# #156: brake before arrival so the bite isn't an overshoot.
			if bite_dist > 0.4:
				var brake_sc: float = FishAnticipation.brake_arrival_scale(
					self, bite_dist, maxf(max_speed * 2.4, 0.8))
				desired *= brake_sc
			# #184: boldest-first — timid fish wait a reaction-latency beat.
			var feed_wait: float = float(get_meta("_feed_stagger_t", 0.0))
			if feed_wait > 0.0:
				set_meta("_feed_stagger_t", feed_wait - dt)
				desired *= 0.15
			elif not bool(get_meta("_feed_stagger_armed", false)):
				set_meta("_feed_stagger_armed", true)
				set_meta("_feed_stagger_t", MotionStaging.stagger_delay(self, 0.06))
			# #124: expand buccal cavity ~40–60 ms before contact (head width, not length).
			if bite_dist < 1.15 and bite_dist >= 0.4:
				FishAnticipation.note_bite_intent(self)
				# #168: stalkers hold still (fin scull) before the S-lunge.
				if FishAnticipation.is_stalker(self) and bite_dist > 0.7:
					FishAnticipation.note_stalk_stillness(self)
				var pre: float = clampf(1.0 - (bite_dist - 0.4) / 0.75, 0.0, 1.0)
				_mouth_gape = maxf(_mouth_gape, lerpf(0.25, 0.85, pre))
				# #124: buccal expand via gape/opercula — never scale the skull
				# (smoke_motion_face: breath/gape must not stretch Head).
				set_meta("_head_pitch_bite", -0.45 * pre if mouth_orientation == 1 \
						and best_w.global_position.y > _water_surface_y() - 0.8 else 0.0)
			if bite_dist < 0.4:
				events["eat_waste"] = best_w
				var is_food: bool = best_w.kind == 3
				_record_meal_at(position, 1.5 if is_food else 0.7,
					best_w.food_subtype if is_food else -1)
				hunger = maxf(0.0, hunger - (FOOD_HUNGER_DELTA if is_food else WASTE_HUNGER_DELTA))
				if is_food:
					_fed_glow = 6.0
				energy = minf(1.0, energy + (FOOD_ENERGY_DELTA if is_food else WASTE_ENERGY_DELTA))
				# All meals rewind the age clock a little.
				age = maxf(0.0, age - max_age_s * MEAL_AGE_REDUCTION_FRAC)
				if is_food:
					# High-quality food stacks an additional big revival.
					age = maxf(0.0, age - max_age_s * FOOD_AGE_REVIVAL_FRAC)
					stress = 0.0
					match best_w.food_subtype:
						WasteParticle.FOOD_SUB_WORM:
							hunger = maxf(0.0, hunger - FOOD_HUNGER_DELTA * 0.35)
							burst_remaining = maxf(burst_remaining, 0.65)
						WasteParticle.FOOD_SUB_FLAKE:
							if mouth_orientation == -1:
								burst_remaining = maxf(burst_remaining, 0.4)
						WasteParticle.FOOD_SUB_WAFER:
							if herbivory > 0.4 or algae_grazer:
								energy = minf(1.0, energy + FOOD_ENERGY_DELTA * 0.25)
					if maturity == MATURITY_SENESCENT and age < max_age_s:
						maturity = MATURITY_ADULT
					if _food_glow != null:
						_food_glow.light_energy = FOOD_GLOW_ENERGY
				# Eating consumes the rest of this tick: apply accumulated
				# steering (wall_avoid + schooling) and return. Without this
				# return, the fish falls through into predation/breeding
				# tiers and can record multiple conflicting events that
				# overwrite each other in the same dict.
				target_velocity = _apply_target_from_desired(desired, effective_max)
				return events
			else:
				var pull: float = 0.9
				if best_w.kind == 3: # FOOD
					var appeal: float = _food_appeal_multiplier(best_w)
					pull = lerpf(1.4, 2.4, 1.0 - clampf(appeal - 0.4, 0.0, 1.6) / 1.6)
					var age_factor: float = clampf(age / max_age_s, 0.0, 1.2)
					pull += age_factor * 1.5
					var frenzy_chance: float = 0.4
					if best_w.food_subtype == WasteParticle.FOOD_SUB_WORM and herbivory < 0.35:
						frenzy_chance = 0.78
					elif best_w.food_subtype == WasteParticle.FOOD_SUB_FLAKE and mouth_orientation == -1:
						frenzy_chance = 0.62
					var approach_s: float = clampf(hunger * 1.0 + boldness * 0.25, 0.0, 1.0)
					var avoid_s: float = clampf(stress * 0.85 + spooked * 0.55, 0.0, 1.0)
					FishMind.update_conflict(self, approach_s, avoid_s,
						best_w.global_position, position)
					if _delib_active:
						FishMind.tick_ddm(self, dt, approach_s, avoid_s)
						pull *= 0.38
						desired += FishMind.deliberation_steer(self, dt, effective_max)
						if not FishMind.tick_commitment(self, dt, Mode.FORAGE):
							desired += to_w.normalized() * effective_max * pull * 0.5
							target_velocity = _apply_target_from_desired(desired, effective_max * 0.55)
							return events
					if _aim_remaining <= 0.0 and burst_remaining <= 0.0:
						FishMind.aim_before_burst(self)
					if _aim_remaining > 0.0:
						pull *= 0.22
					elif burst_remaining <= 0.0 and energy > 0.15 and _behavior_rng().randf() < frenzy_chance:
						burst_remaining = _behavior_rng().randf_range(0.4, 0.75) + (age_factor * 0.3)
						_startle_heading = to_w.normalized()
						_startle_remaining = 0.5
				desired += to_w.normalized() * effective_max * pull
				target_velocity = _apply_target_from_desired(desired, effective_max)
				return events

	# Tier 1b2: SIZE-BASED PREDATION on smaller fish + adult shrimp. Gated so
	# only "predator-class" fish hunt - either grown above 1.3x their base
	# size (well-fed adult that's earned it), or a carnivore species (betta).
	# Otherwise the betta at spawn is already 1.56x a glassdart's base size
	# and starts wiping the school day-one.
	var is_predator_class: bool = growth_factor >= 1.3 or species == "betta"
	if is_predator_class and maturity == MATURITY_ADULT and hunger > 0.45 and _behavior_rng().randf() < 0.10:
		var my_size: float = effective_size()
		var kill_advantage: float = clampf(1.95 - jaw_claw_size * 0.35, 1.45, 2.05)
		var kill_reach: float = 0.45 + jaw_claw_size * 0.16
		var best_prey: Node3D = null
		var best_prey_d2: float = 4.5 * 4.5
		# Smaller fish
		for n in neighbors:
			if not (n is Fish) or n == self:
				continue
			var of: Fish = n
			if of.species == species and of.maturity == MATURITY_FRY:
				# Same-species fry: only ~25% of fish will eat their own kind's
				# young (real species vary - we just model species-specific
				# cannibalism as a "betta only" thing).
				if species != "betta":
					continue
			# Need a stronger size advantage now (1.8x). At spawn the betta
			# is only 1.56x a glassdart - it has to grow before it can hunt.
			if my_size > of.effective_size() * kill_advantage:
				if not _sees_world_pos(of.position, 4.5):
					continue
				var d2: float = of.position.distance_squared_to(position)
				if d2 < best_prey_d2:
					best_prey_d2 = d2
					best_prey = of
		# Adult shrimp only become prey to very large predators (3x advantage).
		# This effectively limits adult-shrimp predation to a well-grown betta
		# - otherwise the school strips shrimp before they can recruit. Dying
		# shrimp are skipped so a predator doesn't snap-eat a fading corpse
		# mid-death animation.
		if sim != null:
			for s in sim.shrimp:
				if not is_instance_valid(s) or s.maturity != Shrimp.MATURITY_ADULT:
					continue
				if s.get("_dying") == true:
					continue
				if my_size > s.adult_voxel_scale * (3.0 - jaw_claw_size * 0.45):
					if not _sees_world_pos(s.position, 4.5):
						continue
					var d2: float = s.position.distance_squared_to(position)
					if d2 < best_prey_d2:
						best_prey_d2 = d2
						best_prey = s
		if best_prey != null and is_instance_valid(best_prey):
			current_mode = Mode.FORAGE
			var to_prey: Vector3 = (best_prey as Node3D).global_position - position
			if to_prey.length() < kill_reach:
				# Prey refuge (#33) + Holling-II functional response (#32): a
				# well-planted tank lets prey hide, and the fewer prey remain
				# the harder each is to catch (search time rises). Together
				# these stop a predator from instantly wiping a school and make
				# it starve in a depleted tank — producing real boom/bust cycles.
				var escape: float = 0.0
				if sim != null:
					escape += clampf(float(sim.total_plant_biomass) / 900.0, 0.0, 0.35)
					var prey_n: int = sim.fish.size() + sim.shrimp.size()
					escape += clampf((8.0 - float(prey_n)) / 8.0, 0.0, 0.40)
				if _behavior_rng().randf() < escape:
					if best_prey is Fish:
						(best_prey as Fish).stress = clampf(
							(best_prey as Fish).stress + 0.10, 0.0, 1.0)
					if burst_remaining <= 0.0 and energy > 0.3:
						burst_remaining = 0.5
					desired += to_prey.normalized() * effective_max * 1.3
					target_velocity = _apply_target_from_desired(desired, effective_max)
					return events
				events["kill_prey"] = best_prey
				_record_meal_at(position, 2.0)
				hunger = maxf(0.0, hunger - 0.50)
				energy = minf(1.0, energy + 0.18)
				age = maxf(0.0, age - max_age_s * MEAL_AGE_REDUCTION_FRAC)
				events["waste_at"] = position + Vector3(0, -0.1, 0)
				events["waste_amount"] = 0.20
				# A successful kill ends the tick. Falling through would
				# overwrite events["kill_prey"] / events["waste_at"] with a
				# later tier's target and drop the actual predation.
				target_velocity = _apply_target_from_desired(desired, effective_max)
				return events
			else:
				if burst_remaining <= 0.0 and energy > 0.3:
					burst_remaining = 0.5
				desired += to_prey.normalized() * effective_max * 1.3
				target_velocity = _apply_target_from_desired(desired, effective_max)
				return events

	# Tier 1c: PREDATION on baby shrimp.
	# shrimp_predator lineages are much more likely to pursue shrimp fry.
	var predation_chance: float = 0.10 if (species == "betta" or shrimp_predator) else 0.02
	if maturity == MATURITY_ADULT and hunger > 0.65 and not baby_shrimp.is_empty() \
			and _behavior_rng().randf() < predation_chance:
		var prey: Shrimp = null
		var best_d2: float = 1.2 * 1.2
		for s in baby_shrimp:
			if not is_instance_valid(s):
				continue
			var spos: Vector3 = (s as Node3D).global_position
			if not _sees_world_pos(spos, 1.2):
				continue
			var d2: float = spos.distance_squared_to(position)
			if d2 < best_d2:
				best_d2 = d2
				prey = s
		if prey != null:
			current_mode = Mode.FORAGE
			var prey_spines: float = 0.0
			var prey_toxin: float = 0.0
			var prey_shelter: float = 0.0
			var sp_v: Variant = prey.get("defense_spines")
			var tx_v: Variant = prey.get("toxin_level")
			var sh_v: Variant = prey.get("shelter_bonus")
			if sp_v != null:
				prey_spines = clampf(float(sp_v), 0.0, 1.0)
			if tx_v != null:
				prey_toxin = clampf(float(tx_v), 0.0, 1.0)
			if sh_v != null:
				prey_shelter = clampf(float(sh_v), 0.0, 1.0)
			var repel: float = clampf(
				prey_spines * 0.45 + prey_toxin * 0.55 + prey_shelter * 0.65,
				0.0, 0.94)
			if _behavior_rng().randf() < repel * 0.55:
				stress = minf(1.0, stress + repel * 0.08)
				target_velocity = _apply_target_from_desired(desired, effective_max)
				return events
			var to_prey: Vector3 = prey.global_position - position
			if to_prey.length() < 0.35:
				events["kill_prey"] = prey
				var meal_mult: float = clampf(1.0 - repel * 0.65, 0.2, 1.0)
				_record_meal_at(position, meal_mult * 1.5)
				hunger = maxf(0.0, hunger - 0.40 * meal_mult)
				energy = minf(1.0, energy + 0.12 * meal_mult)
				stress = minf(1.0, stress + prey_toxin * 0.16)
				age = maxf(0.0, age - max_age_s * MEAL_AGE_REDUCTION_FRAC)
				events["waste_at"] = position + Vector3(0, -0.1, 0)
				events["waste_amount"] = 0.15
				# Successful baby-shrimp kill: end the tick so events don't
				# get stomped by Tier 1.9 / 2 below.
				target_velocity = _apply_target_from_desired(desired, effective_max)
				return events
			else:
				if burst_remaining <= 0.0 and energy > 0.3:
					burst_remaining = 0.4
				desired += to_prey.normalized() * effective_max * 1.2
				target_velocity = _apply_target_from_desired(desired, effective_max)
				return events

	# Tier 1.9: SPECIALIST DIET. Loach + puffer hunt baby snails preferentially;
	# corydoras + algae_grazer species crop algae clusters before they touch
	# rooted plants. This is the Walstad-style species-specific food web:
	# different fish fill different niches and prevent any one prey type
	# (snails, algae) from running away with the tank.
	if hunger > 0.4 and maturity == MATURITY_ADULT and burst_remaining <= 0.0:
		if snail_predator and sim != null and sim.get("snails_root") != null:
			var best_snail: Node3D = null
			var best_snail_d2: float = 9.0
			for s in sim.snails_root.get_children():
				if not is_instance_valid(s) or s.get("is_baby") != true:
					continue
				var shell_spines: float = 0.0
				var toxin: float = 0.0
				var ss: Variant = s.get("shell_spines")
				var tx: Variant = s.get("toxin_level")
				if ss != null:
					shell_spines = clampf(float(ss), 0.0, 1.0)
				if tx != null:
					toxin = clampf(float(tx), 0.0, 1.0)
				var danger: float = shell_spines * 0.55 + toxin * 0.6
				if _behavior_rng().randf() < danger * 0.42:
					continue
				var d2: float = (s.global_position - position).length_squared()
				if d2 < best_snail_d2:
					best_snail_d2 = d2
					best_snail = s
			if best_snail != null:
				current_mode = Mode.FORAGE
				var to_snail: Vector3 = best_snail.global_position - position
				if best_snail_d2 < 0.25:
					var shell_spines: float = 0.0
					var toxin: float = 0.0
					var ss2: Variant = best_snail.get("shell_spines")
					var tx2: Variant = best_snail.get("toxin_level")
					if ss2 != null:
						shell_spines = clampf(float(ss2), 0.0, 1.0)
					if tx2 != null:
						toxin = clampf(float(tx2), 0.0, 1.0)
					var meal_mult: float = clampf(1.0 - (shell_spines * 0.45 + toxin * 0.65), 0.18, 1.0)
					events["kill_snail"] = best_snail
					hunger = maxf(0.0, hunger - 0.35 * meal_mult)
					stress = minf(1.0, stress + toxin * 0.18)
					age = maxf(0.0, age - max_age_s * MEAL_AGE_REDUCTION_FRAC)
					# Snail-snap done: return so the algae loop below doesn't
					# overwrite events["kill_snail"] with an eat_algae target.
					target_velocity = _apply_target_from_desired(desired, effective_max)
					return events
				else:
					if burst_remaining <= 0.0 and energy > 0.3:
						burst_remaining = 0.35
					desired += to_snail.normalized() * effective_max * 1.1
					target_velocity = _apply_target_from_desired(desired, effective_max)
					return events
		if herbivory > 0.0 and algae_array.size() > 0:
			var best_alga: Node3D = null
			var best_alga_rank: float = 6.0
			var best_alga_d2: float = 6.0
			var algae_near: Array = algae_array
			if sim != null and sim.has_method("query_algae_in_radius"):
				algae_near = sim.query_algae_in_radius(position, 2.5)
			for a in algae_near:
				if not is_instance_valid(a):
					continue
				if not _sees_world_pos(a.global_position, 2.5):
					continue
				var d2: float = (a.global_position - position).length_squared()
				# Grazer-specific control (#59): algae-grazers (otos) prefer the
				# glass films (GSA / GDA / diatoms) so they actually keep those
				# in check; generalist herbivores prefer soft clusters. We bias
				# the RANKING distance, not the real one, so eats still need
				# true contact.
				var rank: float = d2
				if a.has_method("algae_kind"):
					var ak: int = a.algae_kind()
					if algae_grazer:
						if ak == Algae.AlgaeKind.GSA or ak == Algae.AlgaeKind.GDA \
								or ak == Algae.AlgaeKind.DIATOM:
							rank *= 0.45
					elif ak == Algae.AlgaeKind.CLUSTER:
						rank *= 0.7
				if rank < best_alga_rank:
					best_alga_rank = rank
					best_alga_d2 = d2
					best_alga = a
			if best_alga != null:
				current_mode = Mode.FORAGE
				if best_alga_d2 < 0.25:
					events["eat_algae"] = best_alga
					_trigger_mouth_gape()
					hunger = maxf(0.0, hunger - 0.2)
					age = maxf(0.0, age - max_age_s * MEAL_AGE_REDUCTION_FRAC)
					# Algae crop done: return so Tier 2 herbivore plant-nibbling
					# below doesn't add an events["waste_at"] entry for this
					# same tick and double-count nutrients.
					target_velocity = _apply_target_from_desired(desired, effective_max)
					return events
				else:
					var to_alga: Vector3 = best_alga.global_position - position
					desired += to_alga.normalized() * effective_max * 0.9
					target_velocity = _apply_target_from_desired(desired, effective_max)
					return events

	# Tier 1.9: SURFACE FLOATER GRAZE (#31). Herbivores / top feeders crop mats.
	var surface_feeder: bool = preferred_y >= 4.2 or mouth_orientation < 0 or labyrinth_breather
	if herbivory > 0.25 and surface_feeder and hunger > 0.35 and maturity != MATURITY_FRY \
			and nibble_cooldown <= 0.0:
		var w_graze: Node = _world_node()
		if w_graze != null and w_graze.has_method("query_floaters_in_radius"):
			var target_fp: FloatingPlant = _find_nearest_floater(w_graze, 3.5)
			if target_fp != null:
				current_mode = Mode.FORAGE
				var fp_pos: Vector3 = target_fp.global_position
				fp_pos.y = _water_surface_y() - 0.08
				var fp_d2: float = fp_pos.distance_squared_to(position)
				if fp_d2 < 0.36:
					var ftaken: int = target_fp.nibble(1)
					if ftaken > 0:
						_trigger_mouth_gape()
						hunger = maxf(0.0, hunger - 0.22 * float(ftaken))
						energy = minf(1.0, energy + 0.05 * float(ftaken))
						nibble_cooldown = 0.85
						events["waste_at"] = position + Vector3(0, -0.08, 0)
						events["waste_amount"] = 0.12 * float(ftaken)
				else:
					desired += (fp_pos - position).normalized() * effective_max * 0.85
					target_velocity = _apply_target_from_desired(desired, effective_max)
					return events

	# Surface-feeder shade drift + stress relief (#38, #39) and lily-pad rest (#45).
	if surface_feeder and hunger < 0.5 and stress > 0.08:
		var w_shade: Node = _world_node()
		if w_shade != null and w_shade.has_method("query_floaters_in_radius"):
			var shade_fp: FloatingPlant = _find_nearest_floater(w_shade, 2.8)
			if shade_fp != null:
				var under: Vector3 = shade_fp.position - position
				under.y = 0.0
				if under.length() > 0.25:
					desired += under.normalized() * effective_max * 0.25
				else:
					stress = maxf(0.0, stress - dt * 0.04)
		if w_shade != null and w_shade.has_method("query_lily_pads_in_radius") \
				and hunger < 0.42 and maturity != MATURITY_FRY:
			var rest_pad: Node3D = null
			var rest_d2: float = 9.0
			for lp in w_shade.query_lily_pads_in_radius(position, 3.2):
				if not is_instance_valid(lp) or not lp.has_method("effective_shade_radius"):
					continue
				if float(lp.effective_shade_radius()) < 0.12:
					continue
				var pad_pos: Vector3 = lp.global_position
				if lp.has_method("surface_rest_position"):
					pad_pos = lp.surface_rest_position()
				var d2: float = Vector2(pad_pos.x - position.x, pad_pos.z - position.z).length_squared()
				if d2 < rest_d2:
					rest_d2 = d2
					rest_pad = lp
			if rest_pad != null:
				var rest_pos: Vector3 = rest_pad.global_position
				if rest_pad.has_method("surface_rest_position"):
					rest_pos = rest_pad.surface_rest_position()
				rest_pos.y = _water_surface_y() - 0.1
				var to_rest: Vector3 = rest_pos - position
				if to_rest.length() > 0.4:
					desired += to_rest.normalized() * effective_max * 0.32
				else:
					desired *= 0.18
					stress = maxf(0.0, stress - dt * 0.035)

	# Tier 2: HUNGRY HERBIVORE. Plants need at least 15 voxels of biomass
	# so fish have more food options before the shrimp graze them
	# down to nothing.
	# Lush-tank cropping bonus: when total plant biomass is high, herbivores
	# graze more eagerly (food is everywhere, less seeking cost). This is
	# the negative-feedback brake on plant overgrowth — without it, plants
	# coast to max_height and never get cropped back into a balanced
	# canopy. The 0.6× lush_bonus shifts both the random gate (up to 80%)
	# and the hunger threshold (down to 0.40) when biomass passes ~450.
	var lush_bonus: float = 0.0
	if sim != null:
		var b: int = int(sim.get("total_plant_biomass") if sim.get("total_plant_biomass") != null else 0)
		lush_bonus = clampf((float(b) - 150.0) / 300.0, 0.0, 0.6)
	var herb_hunger_gate: float = 0.55 - lush_bonus * 0.25
	var herb_random_gate: float = 0.5 + lush_bonus * 0.5
	if herbivory > 0.0 and hunger > herb_hunger_gate and maturity != MATURITY_FRY \
			and _behavior_rng().randf() < herb_random_gate:
		if target_plant == null or not is_instance_valid(target_plant) \
				or target_plant.biomass() < 15:
			target_plant = _find_nearest_tall_plant(plants, 5.0, 15)
		if target_plant != null:
			current_mode = Mode.FORAGE
			var top: Vector3 = target_plant.global_position
			top.y = _plant_graze_y(target_plant)
			var dist_sq: float = top.distance_squared_to(position)
			if dist_sq < 0.25 and nibble_cooldown <= 0.0:
				var taken := target_plant.nibble(1)
				if taken > 0:
					_trigger_mouth_gape()
					hunger = maxf(0.0, hunger - 0.30 * float(taken))
					energy = minf(1.0, energy + 0.06 * float(taken))
					age = maxf(0.0, age - max_age_s * MEAL_AGE_REDUCTION_FRAC * float(taken))
					nibble_cooldown = 0.9
					events["waste_at"] = position + Vector3(0, -0.1, 0)
					events["waste_amount"] = 0.15 * float(taken)
				target_plant = null
			else:
				if hunger > 0.8 and burst_remaining <= 0.0 and energy > 0.3:
					burst_remaining = 0.6
				desired += (top - position).normalized() * effective_max
				target_velocity = _apply_target_from_desired(desired, effective_max)
				return events

	# Tier 3: SEEK PARTNER. Adult, well-fed, not on cooldown, no current
	# partner. No global population cap — density is limited by food,
	# predation, and territory instead.
	# Livebearer males don't initiate courtship. Real guppy / platy
	# females cruise to sheltered cover and the male follows her there;
	# we approximate that here by letting only the female (sex == 1) of
	# a livebearer species call _find_breeding_partner. The male can
	# still ACCEPT a bond when a female pairs with him (handled by the
	# `candidate.partner = self` line below).
	var female_initiator_only: bool = is_livebearer and sex == 0
	# Seasonal rhythm: fish breed readily in spring and slow in winter, so the
	# population has a living annual cadence (driven by the real-world month,
	# same source as the seasonal palette shift).
	var season_breed: float = _season_breed_mult()
	if not female_initiator_only and partner == null \
			and breeding_condition_reason(season_breed) == "" \
			and _behavior_rng().randf() >= _logistic_breed_suppress():
		# PERFORMANCE_UNTHROTTLED #42 — mate scans at 0.5 Hz with cached refs.
		_mate_scan_cd -= dt
		if _mate_scan_cd <= 0.0:
			_mate_scan_cd = 0.5
			_cached_preferred_mate = _find_preferred_mate(neighbors)
			_cached_breed_partner = _find_breeding_partner(neighbors)
		var candidate: Fish = null
		# The 0.5 s cache can outlive its fish; a freed ref passed to the typed
		# parameter is a script error, so drop dead refs first.
		if not is_instance_valid(_cached_preferred_mate):
			_cached_preferred_mate = null
		if not is_instance_valid(_cached_breed_partner):
			_cached_breed_partner = null
		if _cached_preferred_mate != null and _mate_candidate_available(_cached_preferred_mate):
			candidate = _cached_preferred_mate
		elif _cached_breed_partner != null and _mate_candidate_available(_cached_breed_partner):
			candidate = _cached_breed_partner
		if candidate != null and candidate.partner == null:
			# #157: telegraph notice before the approach begins.
			if sex == 0:
				FishAnticipation.note_court_notice(self, candidate)
				# #173: prefer the broadside that faces the camera.
				var cam_c: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
				var side: Vector3 = MotionStaging.prefer_camera_broadside(self, candidate, cam_c)
				if side.length_squared() > 1e-4:
					desired += side * effective_max * 0.55
				MotionStaging.begin_big_event(global_position, &"court", 2.0)
				MotionStaging.light_actor(self, 1.2)
			# Mutual pair-bond.
			partner = candidate
			candidate.partner = self
			_mate_id = String(candidate.id)
			candidate._mate_id = String(id)
			court_timer = 0.0
			candidate.court_timer = 0.0
			if sim != null and sim.has_method("_play_ambient_event"):
				sim._play_ambient_event("courtship", 0.35, species, global_position)
				if String(species).contains("gourami"):
					sim._play_ambient_event("croak", 0.3, species, global_position)

	# Tier 3.8: JUVENILE PLAY (fry only). Fry chase each other in short
	# bursts — purely social motion, not foraging. Real fry do this
	# constantly between feeds and it reads as "alive" instantly. Skips
	# if the fry is hungry / stressed / out of energy.
	if maturity == MATURITY_FRY and hunger < 0.6 and stress < 0.5 \
			and energy > 0.45 and burst_remaining <= 0.0:
		# Roll the dice each tick for a brief play burst — every ~20 sim
		# seconds on average per fry (dt * 0.05).
		if _behavior_rng().randf() < dt * 0.05:
			var playmate: Fish = null
			var pd2: float = 4.0  # within 2 units
			for n in neighbors:
				if not (n is Fish):
					continue
				var nf: Fish = n
				if nf.maturity != MATURITY_FRY or nf == self:
					continue
				var d2: float = nf.position.distance_squared_to(position)
				if d2 < pd2:
					pd2 = d2
					playmate = nf
			if playmate != null:
				var to_mate: Vector3 = playmate.position - position
				if to_mate.length_squared() > 1e-4:
					desired += to_mate.normalized() * effective_max * 1.2
					burst_remaining = 0.4
					_fry_play_chase = true  # #190 trail gate

	# Tier 4: SCHOOL. Default behavior - boids with dynamic tightness.
	current_mode = Mode.CRUISE
	if burst_remaining <= 0.0:
		effective_max *= float(fauna_rt.get("speed", 1.0))
	# When stressed (too few neighbors), tighten the school dramatically.
	var tightness: float = 1.0 + stress * 1.5
	if stress < 0.22:
		tightness *= lerpf(0.68, 1.0, stress / 0.22)
	tightness *= float(music_mods.get("tightness", 1.0))
	if sim != null and sim.has_method("sync_settle"):
		tightness *= 1.0 + sim.sync_settle() * 0.4
	# Tank-wide school pulse retired (LIVING_MOTION #5) — breathing is emergent
	# from topological waves instead of a synchronized broadcast.
	# Mourning: when a same-species schoolmate just died nearby, intensify
	# cohesion and dampen our top speed for ~60s.
	var mourning_w: float = 0.0
	if bool(fauna_rt.get("mourning", true)) and sim != null \
			and sim.has_method("mourning_intensity_for"):
		mourning_w = sim.mourning_intensity_for(species, position)
		if mourning_w > 0.01:
			tightness *= 1.0 + mourning_w * 0.8
	# PREDATOR BALLING. When a much larger fish (a potential predator) is
	# close, the school cinches into a tight defensive ball and everyone's
	# fear spikes — the classic baitball response. Cheap manual scan; N small.
	var predator_near: float = 0.0
	for n in neighbors:
		if not (n is Fish):
			continue
		var pf: Fish = n
		if pf == self or pf.species == species:
			continue
		# "Threatening" = a fish that could actually eat us: the same predator
		# class and minimum size advantage the predation pass uses. Any bigger
		# fish used to count, so peaceful corydoras and gouramis kept small
		# schoolers in a permanent baitball - the largest stress source in a
		# community tank (temporal soak), which blocked breeding for good.
		var pf_predator: bool = pf.growth_factor >= 1.3 or pf.species == "betta"
		if pf_predator and pf.effective_size() > effective_size() * PREDATOR_FEAR_SIZE_RATIO:
			var pd2: float = pf.position.distance_squared_to(position)
			if pd2 < 12.0:
				predator_near = maxf(predator_near, 1.0 - sqrt(pd2) / 3.5)
	if predator_near > 0.01:
		tightness *= 1.0 + predator_near * 1.6
		stress = clampf(stress + predator_near * dt * 0.6, 0.0, 1.0)
		spooked = clampf(spooked + predator_near * 0.3, 0.0, 1.0)
		if predator_near > 0.62 and sim != null and sim.has_method("pulse_predator_wave"):
			for n in neighbors:
				if not (n is Fish) or n == self:
					continue
				var pf: Fish = n
				if pf.growth_factor * pf.adult_voxel_scale > adult_voxel_scale * 1.25:
					var away: Vector3 = position - pf.position
					away.y = 0.0
					if away.length_squared() > 0.08:
						sim.pulse_predator_wave(pf.position, away.normalized())
					break
	var fauna_sep: float = float(fauna_rt.get("separation", 1.0))
	var school_w: float = schooling_strength * float(fauna_rt.get("schooling", 1.0))
	if sim != null and _MotionWaveScript.uses_wave(self):
		var dl_sleep: float = SimGate.daylight(sim, 1.0)
		if dl_sleep < 0.18:
			school_w *= lerpf(0.32, 1.0, dl_sleep / 0.18)
			desired += Vector3(
				sin(_motor_phase * 0.28 + float(get_instance_id() % 17) * 0.2),
				sin(_motor_phase * 0.19) * 0.06,
				cos(_motor_phase * 0.24)) * effective_max * 0.07
	# Curiosity breakaway (#27) — peel toward novelty; cohesion decides if others follow.
	if _MotionWaveScript.uses_wave(self) and curiosity_drive > 0.5 and _interest_remaining > 0.15 \
			and _trait("curiosity") > 0.35 and burst_remaining <= 0.0:
		var peel_pt: Vector3 = _cached_glance_point if _cached_glance_strength > 0.2 else Vector3.ZERO
		if peel_pt == Vector3.ZERO and sim != null and sim.has_method("nearest_food_scent"):
			peel_pt = sim.nearest_food_scent(position)
		if peel_pt != Vector3.ZERO:
			var peel: Vector3 = peel_pt - position
			peel.y *= 0.25
			if peel.length_squared() > 0.12:
				desired += peel.normalized() * effective_max * curiosity_drive * 0.38
	if _curiosity_return_t > 0.0 and burst_remaining <= 0.0:
		_curiosity_return_t = maxf(0.0, _curiosity_return_t - dt)
		var back: Vector3 = _interest_target - position
		back.y *= 0.2
		if back.length_squared() > 0.05:
			desired += back.normalized() * effective_max * 0.3 * _curiosity_return_t
	if _MotionWaveScript.uses_wave(self):
		desired += _boids(neighbors, tightness, fauna_sep * FishAlive.posture_sep_mult(self)) * school_w
		desired += _MotionFieldScript.threat_avoid_steer(self, effective_max) * school_w
		desired += _MotionWaveScript.turn_intent_steer(self, effective_max) * school_w
	if float(music_mods.get("sweep", 0.0)) > 0.2:
		school_w *= maxf(0.22, 1.0 - float(music_mods.get("sweep", 0.0)) * 0.72)
	# Pair-bond choreography (#33) — mirror partner at close range.
	if partner != null and is_instance_valid(partner) and partner.get("_dying") != true:
		var pd: Vector3 = partner.position - position
		if pd.length_squared() < 2.25:
			var mirror: Vector3 = partner.velocity if partner.get("velocity") != null else Vector3.ZERO
			if mirror.length_squared() > 0.02:
				desired += mirror.normalized() * effective_max * 0.38
	if school_w > 0.35 and burst_remaining <= 0.0 and _startle_remaining <= 0.0 \
			and float(music_mods.get("sweep", 0.0)) < 0.25:
		_home_loop_angle += dt * TopdownMotion.calm_mill_rate(stress, float(_music_mods().get("sweep", 0.0)) > 0.35)
		var mill_r: float = maxf(home_radius * 0.55, 1.1)
		var mill_target := Vector3(
			home_x + cos(_home_loop_angle) * mill_r,
			0.0,
			home_z + sin(_home_loop_angle) * mill_r,
		)
		var to_mill: Vector3 = mill_target - position
		to_mill.y = 0.0
		if to_mill.length_squared() > 0.08:
			desired += to_mill.normalized() * effective_max * 0.28
	# Cruiser perimeter patrol (#34).
	if swim_pattern == "cruise" and schooling_strength < 0.4:
		_cruise_wp_angle += dt * lerpf(0.22, 0.38, _trait("boldness"))
		var patrol_r: float = maxf(home_radius * 0.85, 2.4)
		var patrol_target := Vector3(
			home_x + cos(_cruise_wp_angle) * patrol_r,
			home_y if is_finite(home_y) else preferred_y,
			home_z + sin(_cruise_wp_angle) * patrol_r,
		)
		var to_patrol: Vector3 = patrol_target - position
		to_patrol.y *= 0.35
		if to_patrol.length_squared() > 0.15:
			desired += to_patrol.normalized() * effective_max * 0.42
	# Hover station-keep (#32).
	if swim_pattern == "hover" and schooling_strength < 0.4:
		var patch: Vector3 = Vector3(home_x, home_y if is_finite(home_y) else preferred_y, home_z) - position
		if patch.length_squared() > 0.08:
			desired += patch.normalized() * effective_max * 0.22
	if sim != null and sim.has_method("sync_turn_heading_for") and sim.sync_turn_active():
		var sync_h: Vector3 = sim.sync_turn_heading_for(position, get_instance_id())
		if sync_h.length_squared() > 1e-4:
			desired += sync_h * effective_max * TopdownMotion.species_sync_tightness(swim_pattern, species)
			if sim.has_method("register_sync_alignment"):
				sim.register_sync_alignment(absf(heading.dot(sync_h.normalized())))
	# Soft territorial anchor — even inside home_radius, a gentle pull keeps
	# each schooler loosely tethered to its patrol zone so boids cohesion
	# can't collapse the whole population onto one centroid.
	if swim_pattern == "school" or swim_pattern == "shoal":
		var soft_home: Vector3 = Vector3(home_x - position.x, 0.0, home_z - position.z)
		var soft_d: float = soft_home.length()
		if soft_d > 0.05:
			# Keep below mill (0.28) so the soft tether can't cancel patrol.
			var anchor_w: float = 0.09 if swim_pattern == "school" else 0.07
			anchor_w *= float(music_mods.get("home_pull", 1.0))
			anchor_w *= maxf(0.02, 1.0 - float(music_mods.get("sweep", 0.0)) * 0.96)
			anchor_w *= lerpf(1.0, 0.32, clampf(float(fauna_rt.get("wander", 1.0)) / 2.5, 0.0, 1.0))
			desired += soft_home.normalized() * effective_max * anchor_w \
				* minf(soft_d / maxf(home_radius * float(music_mods.get("home_radius", 1.0)), 0.5), 1.0)

	# ---- Pre-walk neighbors ONCE ----
	# Four downstream blocks (personal space, gaze contagion, gaze
	# targeting, grudges) all walked `neighbors` independently doing the
	# same is-Fish + self + distance² filtering. We collapse them into a
	# single pre-walk that builds two parallel arrays the blocks read by
	# index. ~4× reduction in neighbor-loop iterations.
	var scan_fish: Array[Fish] = []
	var scan_d2: PackedFloat32Array = PackedFloat32Array()
	var scan_same_species: PackedByteArray = PackedByteArray()
	for n_pre in neighbors:
		if not (n_pre is Fish):
			continue
		var nf_pre: Fish = n_pre
		if nf_pre == self:
			continue
		scan_fish.append(nf_pre)
		scan_d2.append(nf_pre.position.distance_squared_to(position))
		scan_same_species.append(1 if nf_pre.species == species else 0)
	var scan_n: int = scan_fish.size()

	# PERSONAL SPACE. When a fish has many same-species neighbors crowded
	# inside ~2 units, push away from the local centroid. The standard
	# boids separation handles 1-on-1 spacing; this adds a soft "I don't
	# love being in a clump" bias that makes 30-fish schools distribute
	# naturally instead of converging on a single tight ball.
	var crowd_count: int = 0
	var crowd_centroid: Vector3 = Vector3.ZERO
	var crowd_zone_r2: float = 6.25 * fauna_sep * fauna_sep
	for i in scan_n:
		if scan_same_species[i] == 0:
			continue
		if scan_d2[i] < crowd_zone_r2:  # personal-space zone (scales with separation mult)
			crowd_count += 1
			crowd_centroid += scan_fish[i].position
	if crowd_count > 3:
		var center: Vector3 = crowd_centroid / float(crowd_count)
		var away: Vector3 = position - center
		if away.length_squared() > 1e-4:
			var clump_push: float = 0.22 + 0.06 * float(crowd_count - 3)
			desired += away.normalized() * effective_max * clampf(clump_push, 0.22, 0.42)

	# Mourning slowdown — apply to effective_max so the school visibly
	# drifts rather than sprints. Light (~30% top-speed cap at peak
	# intensity) so it reads as solemn, not broken.
	if mourning_w > 0.01:
		effective_max *= 1.0 - mourning_w * 0.30
	# Personal grief (fish_social.gd): slower, drifting to where a friend died.
	var social_grief: float = FishSocial.grief_level(self)
	if social_grief > 0.01:
		effective_max *= 1.0 - social_grief * FishSocial.GRIEF_SLOW
		desired += FishSocial.grief_pull(self) * effective_max * FishSocial.GRIEF_PULL * social_grief

	# Drift toward this fish's vertical territory (home_y). Each fish has
	# its own anchor (not just the species preferred_y) so 30 cory don't
	# stack on the same plane. Pull strength scales with how far past
	# home_y_radius the fish is, so close-to-layer doesn't fight wander but
	# wrong-layer is firm.
	#
	# If dissolved O2 is low, override: every fish biases up toward the
	# surface to gulp - the real-world "fish at the surface" symptom of an
	# under-aerated tank.
	var target_y: float = home_y + FishAlive.posture_y_offset(self)
	# Aerial respiration trip overrides home_y for its duration.
	# #152 / #279: one continuous bottom→surface→bottom loop (rise / gulp / curved dive).
	if _aerial_timer > 0.0:
		var trip_u: float = clampf(_aerial_timer / 3.5, 0.0, 1.0)
		var ret_y: float = _aerial_return_y if is_finite(_aerial_return_y) else home_y
		var dash: Dictionary = FishEaseArcs.air_dash_desired(
			self, trip_u, _aerial_target_y, ret_y, effective_max)
		target_y = float(dash.get("target_y", target_y))
		var phase: String = str(dash.get("phase", "dive"))
		if phase == "rise":
			FishAnticipation.note_pre_gulp(self)
			desired += dash.get("desired", Vector3.ZERO) as Vector3
		elif phase == "gulp":
			_mouth_gape = maxf(_mouth_gape, float(dash.get("gape", 0.9)))
			desired *= 0.35
		else:
			var dive_dir: Vector3 = dash.get("desired", Vector3.ZERO) as Vector3
			desired += dive_dir
			if dive_dir.length_squared() > 1e-6:
				FishAnticipation.note_turn_intent(self, dive_dir, dt)
	if sim != null and sim.get("dissolved_o2") != null:
		var o2: float = float(sim.dissolved_o2)
		var dl: float = SimGate.daylight(sim, 1.0)
		# At deep night, diurnal fish rest and tolerate mildly lower O2 without
		# panic-darting. Keep emergency behavior for truly low values.
		var gulp_threshold: float = lerpf(0.22, SURFACE_GULP_O2, dl)
		if o2 < gulp_threshold:
			var severity: float = clampf((gulp_threshold - o2) / maxf(gulp_threshold, 0.001), 0.0, 1.0)
			var surface_y: float = _water_surface_y()
			target_y = lerpf(home_y, surface_y, severity * 0.65)
			var stress_gain: float = lerpf(0.55, 1.0, dl)
			stress = clampf(stress + dt * severity * 0.05 * stress_gain, 0.0, 1.0)
	# Zero-mean depth wobble — keeps layers alive without drifting up/down.
	# Hold the spawn depth during settle so posture + wobble cannot fight the
	# hover spring and produce a first-second bob.
	if _spawn_settle_remaining > 0.0:
		target_y = global_position.y
	else:
		target_y += sin(_motor_phase * 0.45 + float(get_instance_id() % 53) * 0.11) \
			* home_y_radius * 0.16
	var dy: float = target_y - position.y
	# Stronger Y pull beyond home_y_radius; gentle within it. Result: fish
	# actively defend their water column layer instead of all sinking to
	# the substrate at night. At night, tighten the band so fish rest in-layer.
	var effective_y_radius: float = home_y_radius
	if sim != null and float(sim.daylight()) < 0.25:
		effective_y_radius *= 0.62
	var dy_outside: float = maxf(0.0, absf(dy) - effective_y_radius)
	var vertical_home_pull: float = signf(dy) \
		* (effective_y_radius * 0.55 + dy_outside * 1.65)
	if _spawn_settle_remaining > 0.0:
		vertical_home_pull *= FishSpawnSettle.factor(
			_spawn_settle_remaining, _spawn_settle_duration)
	# HOLISTIC #096 — foraging / flee may leave the preferred band; ease pull
	# while the excursion is live, then gradually restore home_y.
	var competing: bool = current_mode == Mode.FORAGE or current_mode == Mode.FLEE \
			or burst_remaining > 0.08
	if competing:
		_depth_excursion = minf(1.0, _depth_excursion + dt * 0.85)
	else:
		_depth_excursion = maxf(0.0, _depth_excursion - dt * 0.12)
		var pref_frac_v: Variant = _saved_genome.get("preferred_y_frac", null) \
			if not _saved_genome.is_empty() else null
		if _depth_excursion < 0.35 and pref_frac_v != null and sim != null:
			var world_n: Node = _world_node() if _world_node() != null else null
			if world_n != null and world_n.has_method("preferred_y_at"):
				var pref_y: float = float(world_n.call(
					"preferred_y_at", home_x, home_z, float(pref_frac_v)))
				home_y = lerpf(home_y, pref_y, 1.0 - exp(-dt * 0.08))
	vertical_home_pull *= lerpf(1.0, 0.18, _depth_excursion)
	desired.y += vertical_home_pull
	# Don't keep tugging toward the meniscus once the fish is already there —
	# that pins mid-water species sideways under the ceiling.
	if _aerial_timer <= 0.0 and sim != null and _meniscus_headroom() < 0.55:
		var o2_pull: float = float(sim.dissolved_o2) - _chem_o2_penalty \
			if sim.get("dissolved_o2") != null else 1.0
		if o2_pull >= SURFACE_GULP_O2 and desired.y > 0.0:
			desired.y = minf(desired.y, -effective_max * 0.22)

	# FRY HIDE-AT-LOG. Baby fish in real Walstad tanks survive by clinging
	# to driftwood, dense plants, or moss - anywhere larger fish can't
	# reach. We approximate this by pulling MATURITY_FRY individuals
	# toward the nearest hardscape voxel (driftwood or stone) on the
	# world's Hardscape + Aquascape containers. Once they grow into
	# juveniles the bias drops away. This dramatically improves fry
	# survival under predation pressure - matches the real "the babies
	# cling to the log" behavior the user observes in their tank.
	if maturity == MATURITY_FRY and sim != null:
		var hide_target: Vector3 = Vector3(INF, 0, 0)
		var best_d2: float = 16.0   # 4 unit search radius
		var hardscape = sim.get("hardscape_root")
		if hardscape != null:
			for h in hardscape.get_children():
				if not is_instance_valid(h):
					continue
				var d2: float = (h.global_position - position).length_squared()
				if d2 < best_d2:
					best_d2 = d2
					hide_target = h.global_position
		if not is_inf(hide_target.x):
			var to_hide: Vector3 = hide_target - position
			to_hide.y *= 0.35
			# Pull toward the log, but stop ~0.3 units short so the fry
			# hovers next to it rather than penetrating the voxel.
			var dist: float = to_hide.length()
			if dist > 0.3:
				desired += to_hide.normalized() * effective_max * 0.8

	# HOME-PULL. Each fish has its own home_x / home_z territory; if the fish
	# wanders past home_radius, pull it back. This is the single biggest fix
	# for "all the fish clump at the tank centroid" - without a per-fish
	# preferred horizontal position, the boids tier converges on the average
	# position of every neighbor, which IS the centroid.
	#
	# The pull strength scales with how far past home_radius the fish is, so
	# close-to-home doesn't fight wander but far-from-home is firm.
	var to_home: Vector3 = Vector3(home_x - position.x, 0.0, home_z - position.z)
	var dist_home: float = to_home.length()
	var eff_home_r: float = home_radius * float(music_mods.get("home_radius", 1.0))
	eff_home_r *= lerpf(0.82, 1.95, clampf(float(fauna_rt.get("wander", 1.0)) / 2.5, 0.0, 1.0))
	if dist_home > eff_home_r:
		var pull_strength: float = clampf(
			(dist_home / maxf(eff_home_r, 0.5)) - 1.0, 0.0, 2.0)
		var pull_mult: float = 0.5 * float(music_mods.get("home_pull", 1.0))
		pull_mult *= lerpf(1.35, 0.35, clampf(float(fauna_rt.get("wander", 1.0)) / 2.5, 0.0, 1.0))
		pull_mult *= lerpf(0.75, 1.15, home_confidence)
		pull_mult *= maxf(0.04, 1.0 - float(music_mods.get("sweep", 0.0)) * 0.92)
		pull_mult *= FishAlive.home_loiter_mult(self)
		if swim_pattern == "hover":
			pull_mult = 0.15 # gentler pull to avoid centering oscillations / spinning
		# Don't tug fish through glass when a saved home sits outside the footprint.
		if to_home.length_squared() > 1e-6:
			var home_dir: Vector3 = to_home.normalized()
			var bnd: Dictionary = _boundary_context(global_position)
			var inward: Vector3 = bnd.get("inward", Vector3.ZERO)
			if inward.length_squared() > 1e-6 and home_dir.dot(inward) < -0.12:
				pull_strength *= 0.15
		desired += to_home.normalized() * effective_max * pull_mult * pull_strength
	elif to_home.length_squared() > 1e-6:
		# FISH_ALIVE #481 — soft loaf attract inside home radius when calm/sated.
		var soft: float = FishAlive.home_soft_attract(self, dist_home, eff_home_r)
		if soft > 0.001:
			desired += to_home.normalized() * effective_max * soft

	# PLAYER GLANCE. Bold fish drift toward the spot the player is staring
	# at — the real-aquarium moment of fish noticing you've leaned into
	# the glass. Three gates keep this from being annoying:
	#   1. Personality.boldness must clear 0.55 (shy fish stay back)
	#   2. Sim must report a glance strength > 0.30 (player is genuinely
	#      close + holding still, not panning the camera past)
	#   3. Fish must not be in a high-stress mode — flee / spawn / etc.
	#      already short-circuit the tier above this one.
	# Habituation: each time the glance fires for a given fish, novelty
	# decays. After many sessions of being stared at, the fish reads the
	# player as background and stops swimming over. Real fish do this.
	# Throttle the EXPENSIVE sim.get_player_glance() call — the camera
	# doesn't move at 10 Hz so re-sampling that often is wasted Variant
	# ops + Dictionary reads. Refresh once per second, apply the cached
	# values every tick so steering pulls smoothly.
	_glance_check_t -= dt
	if _glance_check_t <= 0.0:
		_glance_check_t = GLANCE_CHECK_PERIOD
		if sim != null and sim.has_method("get_player_glance"):
			var glance: Dictionary = sim.get_player_glance()
			_cached_glance_strength = float(glance.get("strength", 0.0))
			_cached_glance_point = glance.get("point", Vector3.ZERO)
		else:
			_cached_glance_strength = 0.0
	if bool(fauna_rt.get("glance", true)) and _cached_glance_strength > 0.30:
		var b_personality: float = _trait("boldness")
		# RECOGNITION: a fish that trusts the player approaches even when it is
		# not naturally bold. Familiarity effectively lowers the boldness gate
		# and amplifies the pull, so a hand-fed fish learns to come greet you.
		var effective_bold: float = b_personality + familiarity * 0.4
		if effective_bold > 0.55:
			var novelty: float = float(habituated.get("player", 1.0))
			# Trust replaces novelty as the driver once the fish knows you:
			# habituation makes a stranger boring, but familiarity keeps a
			# friend interesting.
			var draw: float = maxf(novelty, familiarity)
			var pull: float = _cached_glance_strength * (effective_bold - 0.55) * 1.4 * draw
			var to_glass: Vector3 = _cached_glance_point - position
			if stress > 0.22 or spooked > 0.18:
				var approach_s: float = effective_bold * draw * _cached_glance_strength
				var avoid_s: float = clampf(stress * 0.75 + spooked * 0.5, 0.0, 1.0)
				FishMind.update_conflict(self, approach_s, avoid_s,
					_cached_glance_point, position)
				if _delib_active:
					FishMind.tick_ddm(self, dt, approach_s, avoid_s)
					pull *= 0.35
			if to_glass.length_squared() > 0.04:
				desired += to_glass.normalized() * effective_max * clampf(pull, 0.0, 0.6)
				if _delib_active:
					desired += FishMind.deliberation_steer(self, dt, effective_max)
				_interest_target = _cached_glance_point
				_interest_remaining = 1.2
			# A brand-new strong glance is startling/interesting → reaction shot
			# the first beat, then settles into approach.
			if _reaction_remaining <= 0.0 and float(habituated.get("player", 1.0)) > 0.7:
				_reaction_remaining = 0.5
				_reaction_point = _cached_glance_point
			# Familiarity creeps up slowly while the player holds attention; bold
			# and curious fish bond faster. Capped so it takes real time.
			familiarity = clampf(familiarity + dt * (0.01 + b_personality * 0.02 \
				+ _trait("curiosity") * 0.01), 0.0, 1.0)
			if _recall("saw_player") == null:
				remember("saw_player", _cached_glance_point, 8.0)
			if sim != null and sim.has_method("make_it_there_session"):
				var mit: Dictionary = sim.make_it_there_session()
				if MakeItThere.try_player_double_take(self, _cached_glance_strength, mit):
					pass
				elif MakeItThere.try_look_back_at_player(self, _cached_glance_strength, mit, dt):
					MakeItThere.apply_look_back_gaze(self, _cached_glance_point, mit)
	_interest_remaining = maxf(0.0, _interest_remaining - dt)

	# GAZE CONTAGION. When a neighbor of the same species is actively
	# investigating something, this fish picks up a small pull toward
	# the same point. Lower threshold than the originating fish (anyone
	# with boldness > 0.4 follows), so a single curious individual draws
	# a small entourage — the "uh-oh, whatever Atlas is looking at, I
	# should look too" reflex. Reuses the startle-propagation iteration
	# pattern from a few lines below.
	if _trait("boldness") > 0.4:
		var copied: Vector3 = Vector3.ZERO
		var copied_w: float = 0.0
		# Read from the pre-walked scan_fish / scan_d2 arrays — no more
		# per-loop is-Fish + self + distance² checks.
		for i in scan_n:
			if scan_same_species[i] == 0:
				continue
			var nf_g: Fish = scan_fish[i]
			if nf_g._interest_remaining <= 0.0:
				continue
			var d2: float = scan_d2[i]
			if d2 > 16.0:  # ~4 unit eyeshot for gaze contagion
				continue
			var w: float = (1.0 - sqrt(d2) / 4.0) * nf_g._interest_remaining
			copied += (nf_g._interest_target - position) * w
			copied_w += w
		if copied_w > 0.01:
			var pull_dir: Vector3 = (copied / copied_w)
			if pull_dir.length_squared() > 0.04:
				desired += pull_dir.normalized() * effective_max * 0.25 * clampf(copied_w, 0.0, 1.0)
				# CURIOSITY CONTAGION: a neighbor investigating something makes
				# this fish curious too, so one explorer draws a small crowd
				# that lingers even after the leader moves on.
				curiosity_drive = clampf(curiosity_drive + dt * 0.4 * _trait("curiosity"), 0.0, 1.0)
				if _interest_remaining <= 0.0:
					_interest_target = position + pull_dir.normalized() * 2.0
					_interest_remaining = 0.8

	# GAZE TARGETING. When a fast-moving neighbor passes through eyeshot
	# while WE are slow / resting, we turn to look. Sets _gaze_yaw which
	# the per-frame saccade reader uses in place of its random twitch —
	# so a swimming-by fish actually catches the eye of a resting one.
	# Cheap: only runs when our own speed is low and we have a free gaze
	# window. The brain only does the math once per tick.
	_gaze_remaining = maxf(0.0, _gaze_remaining - dt)
	if speed < 0.6 and _gaze_remaining <= 0.0:
		var fast_neighbor: Fish = null
		var best_speed: float = 1.2  # only neighbors faster than this qualify
		# Same pre-walked arrays — no per-loop type checks.
		for i in scan_n:
			var nf2: Fish = scan_fish[i]
			if nf2.speed < best_speed:
				continue
			if scan_d2[i] > 25.0:  # 5 unit eyeshot
				continue
			best_speed = nf2.speed
			fast_neighbor = nf2
		if fast_neighbor != null:
			# Compute the yaw angle from our facing to the neighbor — head
			# turns toward them by that small angle (clamped). This is local
			# yaw, so we project the relative position into our heading basis.
			var to_n: Vector3 = fast_neighbor.position - position
			var fwd: Vector3 = Vector3(-sin(_last_yaw), 0.0, -cos(_last_yaw))
			var right: Vector3 = Vector3(cos(_last_yaw), 0.0, -sin(_last_yaw))
			var local_x: float = to_n.dot(right)
			var local_z: float = to_n.dot(fwd)
			if absf(local_z) > 0.001:
				_gaze_yaw = clampf(atan2(local_x, local_z) * 0.35, -0.35, 0.35)
				_gaze_remaining = _behavior_rng().randf_range(1.2, 2.4)

	# GRUDGES. A specific neighbor with an active grudge reads as "the
	# bully" — we add a small repulsion vector away from them. Reads on
	# screen as the harassed fish hovering one body-length further from
	# the alpha than other tankmates, which is precisely what real
	# subordinate fish do.
	if not grudges.is_empty():
		var grudge_push: Vector3 = Vector3.ZERO
		# Same pre-walked arrays — type check + self + distance all cached.
		for i in scan_n:
			var nf_gr: Fish = scan_fish[i]
			if nf_gr.id == "" or not grudges.has(nf_gr.id):
				continue
			var d2: float = scan_d2[i]
			if d2 > 9.0:  # 3 unit personal-space radius for grudge bias
				continue
			var dirv: Vector3 = position - nf_gr.position
			if dirv.length_squared() > 1e-4:
				var w: float = 1.0 - sqrt(d2) / 3.0
				grudge_push += dirv.normalized() * w
		if grudge_push.length_squared() > 0.04:
			desired += grudge_push.normalized() * effective_max * 0.30

	var avoid_mem: Vector3 = FishMind.salient_avoid_steer(self, position)
	if avoid_mem.length_squared() > 0.01:
		desired += avoid_mem * effective_max * 0.28

	var bond_pull: Vector3 = FishMind.bond_seek_steer(self, scan_fish, scan_d2, scan_n)
	if bond_pull.length_squared() > 0.01 and burst_remaining <= 0.0 and _startle_remaining <= 0.0:
		desired += bond_pull * effective_max * 0.24

	# SHELTER FROM THE CURRENT. Holding station in moving water is real work,
	# so a fish the current is working hard drifts toward calmer water a body
	# length or so away - the lee of a rock, the inside of a plant bed, the
	# dead spot behind the wood - the way real fish rest in flow refuges. The
	# facing-into-it half needs no steering at all: it falls out of swimming
	# relative to the water (_motion_substep, Hydrodynamics.water_relative_target).
	if burst_remaining <= 0.0 and _startle_remaining <= 0.0:
		var w_s: Node = _world_node()
		if w_s != null and w_s.has_method("flow_strength_at"):
			var here: float = float(w_s.flow_strength_at(position))
			if here > max_speed * 0.25:
				var r: float = maxf(_body_tank_margin() * 2.5, 0.7)
				var shelter: Vector3 = Hydrodynamics.shelter_steer(here,
					float(w_s.flow_strength_at(position + Vector3(r, 0.0, 0.0))),
					float(w_s.flow_strength_at(position - Vector3(r, 0.0, 0.0))),
					float(w_s.flow_strength_at(position + Vector3(0.0, 0.0, r))),
					float(w_s.flow_strength_at(position - Vector3(0.0, 0.0, r))),
					max_speed)
				if shelter.length_squared() > 1e-4:
					desired += shelter * effective_max * 0.22
			# Positive rheotaxis: with nowhere particular to be, a fish turns
			# into the current - the lateral line and the optomotor reflex
			# both drive it - which is why the fish in a filter's stream all
			# point the same way. Scaled by how much of a current it is for
			# this fish, so fry feel a trickle the adults ignore.
			if current_mode == Mode.CRUISE and here > 0.03:
				var fv_r: Vector3 = SimGate.sample_flow(w_s, position)
				var pull_r: float = clampf(here / maxf(max_speed * 0.3, 0.05), 0.0, 1.0)
				if fv_r.length_squared() > 1e-6:
					desired += -Vector3(fv_r.x, fv_r.y * 0.3, fv_r.z).normalized() \
						* effective_max * 0.28 * pull_r

	# AI DIRECTOR INTENT DRIFT. When the LLM is running and has populated
	# its 4×4×4 mood grid, sample the cell our tank-relative position is
	# in and add the tiny drift vector. Magnitude ≤ 0.15 of effective_max
	# so existing steering remains primary.
	#
	# Throttle the sample to every ~2s — the LLM only refreshes the grid
	# every 30-60s anyway, so re-sampling at 10 Hz was 100× over-cost.
	# Cached drift gets applied every tick so steering still composes
	# smoothly.
	var ai_node: Node = _ai_director_cached
	_ai_drift_check_t -= dt
	if _ai_drift_check_t <= 0.0:
		_ai_drift_check_t = AI_DRIFT_CHECK_PERIOD
		_cached_ai_drift = Vector3.ZERO
		if ai_node != null and ai_node.has_method("get_intent_drift"):
			var w_node: Node = _world_node()
			if w_node != null:
				var hw_a: float = float(w_node.get("TANK_HALF_W") if w_node.get("TANK_HALF_W") != null else 8.0)
				var hd_a: float = float(w_node.get("TANK_HALF_D") if w_node.get("TANK_HALF_D") != null else 4.0)
				var hh_a: float = float(w_node.get("TANK_HEIGHT") if w_node.get("TANK_HEIGHT") != null else 7.0)
				var rel: Vector3 = Vector3(
					clampf((position.x + hw_a) / (hw_a * 2.0), 0.0, 0.999),
					clampf(position.y / hh_a, 0.0, 0.999),
					clampf((position.z + hd_a) / (hd_a * 2.0), 0.0, 0.999),
				)
				var cell: Dictionary = ai_node.get_intent_drift(rel)
				var d_drift: Vector3 = cell.get("drift", Vector3.ZERO)
				if d_drift.length_squared() > 1e-5:
					_cached_ai_drift = d_drift
				if id != "" and ai_node.has_method("get_fish_mood_drift"):
					var pf: Vector3 = ai_node.get_fish_mood_drift(id)
					if pf.length_squared() > 1e-5:
						_cached_ai_drift += pf
	if _cached_ai_drift.length_squared() > 1e-5:
		desired += _cached_ai_drift * effective_max

	# NOVELTY: pause-and-look when entering an unvisited tank region.
	# Curious fish (personality.curiosity > 0.5) trigger longer pauses on
	# novel cells. Habituation: every NOVELTY_RESET_S the bitmap clears
	# so well-explored tanks eventually feel fresh again. This makes
	# every fish read as having a small spatial map they're filling in.
	const NOVELTY_RESET_S: float = 1800.0  # 30 min of game time
	_novelty_reset_timer += dt
	if _novelty_reset_timer >= NOVELTY_RESET_S:
		_novelty_reset_timer = 0.0
		for vi in range(visited_regions.size()):
			visited_regions[vi] = 0
	_novelty_pause_remaining = maxf(0.0, _novelty_pause_remaining - dt)
	if visited_regions.size() > 0 and _novelty_pause_remaining <= 0.0 \
			and burst_remaining <= 0.0 and _startle_remaining <= 0.0:
		var w_nov: Node = _world_node()
		if w_nov != null:
			var idxn: int = _novelty_cell_index()
			if idxn >= 0 and visited_regions[idxn] == 0:
				visited_regions[idxn] = 1
				FishMindScience.tick_hypothesis(self, idxn, "unknown")
				# Pause-and-look. Curious fish hold longer.
				var curiosity: float = _trait("curiosity")
				if curiosity > 0.35:
					_novelty_pause_remaining = lerpf(0.4, 1.4, curiosity)
					FishMind.maybe_double_take(self, curiosity)
	# When pausing, dampen speed so the fish visibly slows + looks around.
	# Other steering terms still apply at reduced strength so wall_avoid
	# can still nudge it out of trouble.
	if _novelty_pause_remaining > 0.0:
		desired *= 0.25
	if _double_take_remaining > 0.0:
		desired *= 0.18
		_gaze_yaw = clampf(_gaze_yaw - 0.55, -0.55, 0.55)
		_gaze_remaining = maxf(_gaze_remaining, _double_take_remaining)

	# FEED ANTICIPATION. When the wall-clock minute matches the player's
	# historical feed times, hungry fish drift upward toward the surface
	# in advance — they "know" food is coming. Cheap: SimDriver checks
	# the time history once and caches the boolean; we just read it here.
	if hunger > 0.4 and sim != null and sim.has_method("feed_anticipation_active") \
			and sim.feed_anticipation_active():
		var disappointed: bool = false
		if sim.has_method("make_it_there_session"):
			disappointed = bool(sim.make_it_there_session().get("feed_disappointed", false))
		if disappointed:
			mood = clampf(mood - dt * 0.04, -1.0, 1.0)
			if familiarity > 0.2 and _cached_glance_point.length_squared() > 0.01:
				var away: Vector3 = position - _cached_glance_point
				away.y *= 0.2
				if away.length_squared() > 0.2:
					desired += away.normalized() * effective_max * 0.28
		else:
			var headroom: float = _meniscus_headroom()
			if headroom > 0.12:
				var anticipation_bias: float = clampf(headroom * 0.25, -0.5, 1.2)
				desired.y += anticipation_bias * effective_max * 0.35
			# #150: wire feed_anticipation_drift (gather at the remembered spot).
			var feed_drift: Vector3 = FishSparkBehavior.feed_anticipation_drift(self, sim)
			if feed_drift.length_squared() > 1e-6:
				desired += feed_drift * effective_max
			# Begging at the glass: familiar fish that associate the player with
			# food crowd toward the last place they saw you and pace expectantly.
			if familiarity > 0.25 and _cached_glance_point.length_squared() > 0.01:
				var to_you: Vector3 = _cached_glance_point - position
				if to_you.length_squared() > 0.25:
					desired += to_you.normalized() * effective_max * 0.3 * familiarity
			mood = clampf(mood + dt * 0.05, -1.0, 1.0)
			FishMind.nudge_arousal(self, dt * 0.35)

	# #161: predator inspection — shoalers approach a large stranger in stop-start steps.
	if (swim_pattern == "school" or swim_pattern == "shoal") \
			and stress < 0.55 and burst_remaining <= 0.0 and _startle_remaining <= 0.0:
		var fear: float = FishSparkBehavior.landscape_fear_from_neighbors(self, neighbors)
		if fear > 0.35 and float(get_meta("_ant_inspect", 0.0)) <= 0.05 \
				and _behavior_rng().randf() < dt * 0.12:
			var big: Fish = null
			var big_d2: float = 16.0
			for n in neighbors:
				if not (n is Fish) or n == self:
					continue
				var nf: Fish = n
				if nf.species == species:
					continue
				if nf.growth_factor * nf.adult_voxel_scale <= adult_voxel_scale * 1.35:
					continue
				var d2: float = nf.position.distance_squared_to(position)
				if d2 < big_d2:
					big_d2 = d2
					big = nf
			if big != null:
				FishAnticipation.note_predator_inspect(self, big)
				set_meta("_ant_inspect_oid", big.get_instance_id())
		var oid: int = int(get_meta("_ant_inspect_oid", 0))
		if oid != 0 and float(get_meta("_ant_inspect", 0.0)) > 0.05:
			for n2 in neighbors:
				if n2 is Fish and (n2 as Fish).get_instance_id() == oid:
					desired += FishAnticipation.inspect_steer(self, n2 as Node3D, effective_max)
					break

	# #322: bubble-nest building — male labyrinth fish gulp and spit under floaters.
	desired = _tick_bubble_nest(dt, desired, effective_max)

	# #174 / #175: yield from busy hero events; defer fidgets when the region is full.
	if MotionStaging.region_busy(global_position):
		desired *= 0.55
		if _fidget_remaining <= 0.0 and burst_remaining <= 0.0 and _behavior_rng().randf() < 0.7:
			pass  # skip starting optional play while an event owns the stage
	for ev in MotionEvents.recent(&"dart_started"):
		if int(ev.get("source_id", 0)) == get_instance_id():
			continue
		var ep: Vector3 = ev.get("position", Vector3.ZERO)
		if ep.distance_squared_to(global_position) < 16.0:
			desired += MotionStaging.yield_field(self, ep, 0.4) * effective_max
			break

	# #185: rest clearance from glass / neighbours.
	var glass_hw := Vector2(8.0, 5.0)
	var w_stage: Node = _world_node()
	if w_stage != null:
		glass_hw = Vector2(float(w_stage.get("TANK_HALF_W") if w_stage.get("TANK_HALF_W") != null else 8.0),
			float(w_stage.get("TANK_HALF_D") if w_stage.get("TANK_HALF_D") != null else 5.0))
	desired += MotionStaging.rest_clearance_nudge(self, neighbors, glass_hw) * effective_max

	# #187: keep something still — gently bias desired pace on calm fish when
	# the whole tank is busy, but NEVER clamp `speed` directly (that created a
	# 10 Hz brake-check oscillation as `resting_now` toggled on and off).
	var resting_now: bool = speed < 0.22 and burst_remaining <= 0.0 and _startle_remaining <= 0.0
	MotionStaging.note_activity(resting_now)
	if MotionStaging.should_force_rest() and not resting_now and _boldness() < 0.55 \
			and current_mode == Mode.CRUISE and (get_instance_id() & 3) == 0:
		desired *= 0.65

	# #188: night reflection display — bettas/cichlids flare at the front glass.
	if labyrinth_breather or is_territorial:
		var dl_ref: float = SimGate.daylight(sim, 1.0) if sim != null else 1.0
		if dl_ref < 0.18 and stress < 0.45 and _behavior_rng().randf() < dt * 0.04:
			var front: Vector3 = Vector3(0.0, global_position.y, glass_hw.y - 0.4)
			desired += (front - global_position).normalized() * effective_max * 0.6
			_courtship_flare = true
			FishAnticipation.note_threat_display(self)
			MotionStaging.begin_big_event(global_position, &"reflection", 1.5)

	# #192: prefer open water for court/feed (escapes still seek cover).
	desired += MotionStaging.open_water_bias(self, _hardscape_clearance_push())

	# STRESS CONTAGION + STARTLE PROPAGATION.
	if sim != null and sim.has_method("startle_bolt_active") and sim.startle_bolt_active():
		if _MotionWaveScript.uses_wave(self):
			if motion_agitation > 0.06 and _startle_remaining <= 0.0:
				var bolt_o: Vector3 = sim.startle_bolt_origin() if sim.has_method("startle_bolt_origin") else Vector3.ZERO
				var radial: Vector3 = TopdownMotion.startle_radial_dir(
					position, bolt_o, motion_turn_intent if motion_turn_intent.length_squared() > 0.01 else heading)
				_startle_heading = radial
				var prox_b: float = clampf(motion_agitation, 0.0, 1.0)
				_startle_remaining = maxf(_startle_remaining, lerpf(0.18, 0.55, prox_b))
				_apply_panic_burst(lerpf(0.15, 0.5, prox_b))
				motion_refractory = _MotionWaveScript.REFRACTORY_DURATION
		else:
			var bolt_o: Vector3 = sim.startle_bolt_origin() if sim.has_method("startle_bolt_origin") else Vector3.ZERO
			var d_bolt: float = Vector2(position.x - bolt_o.x, position.z - bolt_o.z).length()
			if d_bolt < 9.0 and _startle_remaining <= 0.0:
				var prox_b: float = 1.0 - clampf(d_bolt / 9.0, 0.0, 1.0)
				var radial: Vector3 = TopdownMotion.startle_radial_dir(
					position, bolt_o, _startle_heading if _startle_heading.length_squared() > 0.01 else heading)
				_startle_heading = radial
				_startle_remaining = maxf(_startle_remaining, lerpf(0.22, 0.58, prox_b))
				_apply_panic_burst(lerpf(0.2, 0.55, prox_b))
	# Every fish — not just
	# school/shoal species — picks up the panic of conspecifics in
	# neighborhood range. The signal weakens with distance so a panic
	# ring radiates outward through the population rather than firing
	# simultaneously. Closely-bonded species (school/shoal) copy the
	# heading exactly; looser groupings just dart away from the panic
	# source. Stress itself climbs slightly for every fish near a
	# panicking conspecific, so a single scare ripples through the tank.
	if _startle_remaining <= 0.0 and burst_remaining <= 0.0:
		var nearest_panic: Fish = null
		var nearest_panic_d2: float = 16.0  # 4u influence radius
		for n in neighbors:
			if not (n is Fish):
				continue
			var nf: Fish = n
			if nf == self or nf.species != species:
				continue
			if nf.burst_remaining > 0.2 and nf._startle_heading.length_squared() > 0.01:
				var d2: float = nf.position.distance_squared_to(position)
				if d2 < nearest_panic_d2:
					nearest_panic_d2 = d2
					nearest_panic = nf
		if nearest_panic != null:
			# #163: alarm reactions lag 80–250 ms so the viewer sees the wave.
			var react_delay: float = FishSparkBehavior.signal_reaction_delay(
				self, nearest_panic, 0.12)
			var pending: float = float(get_meta("_ant_react_wait", 0.0))
			if not bool(get_meta("_ant_react_armed", false)):
				set_meta("_ant_react_wait", react_delay)
				set_meta("_ant_react_armed", true)
				set_meta("_ant_react_prox", 1.0 - sqrt(nearest_panic_d2) / 4.0)
				# #162: track the threat with eyes/head while waiting.
				FishAnticipation.note_turn_intent(self,
					nearest_panic.global_position - global_position, dt)
			else:
				pending = maxf(0.0, pending - dt)
				set_meta("_ant_react_wait", pending)
				FishAnticipation.note_turn_intent(self,
					nearest_panic.global_position - global_position, dt)
				if pending <= 0.0:
					set_meta("_ant_react_armed", false)
					var prox: float = float(get_meta("_ant_react_prox", 0.5))
					# Habituation (#81): a fish that's grown familiar with the tank /
					# owner stays calmer in a panic — long-kept fish spook less.
					var calm_fam: float = 1.0 - clampf(float(familiarity), 0.0, 1.0) * 0.4
					stress = clampf(stress + prox * 0.18 * calm_fam, 0.0, 1.0)
					spooked = clampf(spooked + prox * 0.6, 0.0, 1.0)
					if _recall("startled") == null:
						remember("startled", nearest_panic.position, 10.0)
					var tight: bool = swim_pattern == "school" or swim_pattern == "shoal"
					var sh: Vector3
					if tight:
						sh = nearest_panic._startle_heading
					else:
						var away: Vector3 = position - nearest_panic.position
						sh = away if away.length_squared() > 1e-4 else Vector3.FORWARD
					sh.y *= 0.22
					if sh.length_squared() > 1e-6:
						_startle_heading = sh.normalized()
					else:
						_startle_heading = Vector3(sh.x, 0.0, sh.z).normalized()
					var st_scale: float = NightWatch.startle_scale(self)
					_startle_remaining = lerpf(0.18, 0.45, prox) * st_scale
					_apply_panic_burst(lerpf(0.15, 0.40, prox) * st_scale)
		else:
			set_meta("_ant_react_armed", false)
			set_meta("_ant_react_wait", 0.0)

	# Pattern-specific locomotion (#36–38, #35).
	if swim_pattern == "shuffle":
		var hop_dur: float = float(get_meta("_shuffle_hop_dur")) if has_meta("_shuffle_hop_dur") else 0.3
		_shuffle_hop_t = maxf(0.0, _shuffle_hop_t - dt)
		if _shuffle_hop_t <= 0.0 and speed < 0.35 and _behavior_rng().randf() < dt * 0.35:
			_shuffle_hop_t = _behavior_rng().randf_range(0.18, 0.42)
			set_meta("_shuffle_hop_dur", _shuffle_hop_t)
			burst_remaining = maxf(burst_remaining, 0.12)
			heading_offset += Vector3(
				_behavior_rng().randf_range(-0.5, 0.5), 0.08, _behavior_rng().randf_range(-0.5, 0.5))
		elif _shuffle_hop_t > 0.0:
			desired *= 0.35
			# #295: low parabolic hop arc.
			desired += FishEaseArcs.shuffle_hop_arc(self, _shuffle_hop_t, hop_dur) * effective_max
	elif swim_pattern == "meander":
		desired += Vector3(
			sin(_motor_phase * 1.7) * effective_max * 0.12,
			sin(_motor_phase * 2.3) * 0.06,
			cos(_motor_phase * 1.4) * effective_max * 0.12)
	elif swim_pattern == "sit" and burst_remaining <= 0.0 and _startle_remaining <= 0.0:
		# #293: gobies / hillstream sitters hop in short arcs; they don't hover.
		desired *= lerpf(0.04, 0.18, hunger)
		var sit_hop_dur: float = float(get_meta("_sit_hop_dur")) if has_meta("_sit_hop_dur") else 0.28
		_shuffle_hop_t = maxf(0.0, _shuffle_hop_t - dt)
		if _shuffle_hop_t <= 0.0 and hunger > 0.4 and _behavior_rng().randf() < dt * 0.22:
			_shuffle_hop_t = _behavior_rng().randf_range(0.16, 0.34)
			set_meta("_sit_hop_dur", _shuffle_hop_t)
			burst_remaining = maxf(burst_remaining, 0.12)
			motion_stamina = maxf(0.0, motion_stamina - 0.05)
		elif _shuffle_hop_t > 0.0:
			desired += FishEaseArcs.bottom_hopper_arc(_shuffle_hop_t, sit_hop_dur) * effective_max
			desired += heading * effective_max * 0.35
		elif hunger > 0.55 and _behavior_rng().randf() < dt * 0.08:
			burst_remaining = 0.22
			motion_stamina = maxf(0.0, motion_stamina - 0.08)
	elif swim_pattern == "dart":
		var surface_y: float = _water_surface_y() - 0.15
		desired.y += clampf(surface_y - position.y, -0.2, 0.35) * effective_max * 0.35

	# DART TRIGGER. swim_pattern "dart" fish (killifish, shrimp-hunters) burst
	# unpredictably, breaking the tank's overall motion rhythm. dart_chance
	# is heritable so lineages can drift toward calmer or twitchier.
	#
	# `dart_chance` is a per-second probability; multiply by `dt` to get the
	# per-tick probability (SIM_DT=0.1 → 0.1× scaling). The previous code had
	# an extra `* 10.0` that canceled the dt scaling, so every fish darted at
	# 10× the heritable rate — schools twitched constantly.
	if dart_chance > 0.0 and burst_remaining <= 0.0 \
			and _behavior_rng().randf() < dart_chance * dt and energy > 0.25:
		burst_remaining = _behavior_rng().randf_range(0.25, 0.45)
		# Snap heading_offset to a new random direction so the dart goes
		# somewhere new (not just "faster in current direction").
		var ang: float = _behavior_rng().randf() * TAU
		var dart_dir := Vector3(sin(ang), _behavior_rng().randf_range(-0.15, 0.15), cos(ang))
		heading_offset = dart_dir * (1.0 + wander_strength)
		# Record startle heading so school-mates can copy it (mostly horizontal).
		_startle_heading = Vector3(dart_dir.x, dart_dir.y * 0.2, dart_dir.z).normalized()
		_startle_remaining = 0.4
		# Surface ripple — if the fish darts near the meniscus, the
		# motion breaks surface tension and we spawn an expanding ring
		# at the surface above its current position. Top-water schools
		# (killifish, danios at preferred_y ≥ 4.5) trigger this often;
		# bottom dwellers basically never. World caps via short ripple
		# lifespan, no explicit pool.
		if position.y > home_y * 0.85 and preferred_y >= 4.0 \
				and sim != null and sim.has_method("get_parent"):
			var w := _world_node()
			if w != null:
				if w.has_method("spawn_jump_splash"):
					w.spawn_jump_splash(position)
				elif w.has_method("spawn_burst_ripple"):
					w.spawn_burst_ripple(position)
				if w.has_method("get_node") and w.get_node_or_null("AquariumVisuals") != null \
						and not w.has_method("spawn_jump_splash"):
					w.get_node("AquariumVisuals").spawn_splash_crown(position)
	# #314: surface dwellers dimple the meniscus with quiet fin flicks.
	if preferred_y >= 4.5 and position.y > _water_surface_y() - 0.85 \
			and speed < max_speed * 0.35 and _behavior_rng().randf() < dt * 0.35:
		var w_dim: Node = _world_node()
		if w_dim != null and w_dim.has_method("spawn_surface_dimple"):
			w_dim.spawn_surface_dimple(global_position, 0.4)
	if speed > max_speed * 0.72:
		_wake_mote_cd -= dt
		if _wake_mote_cd <= 0.0:
			_wake_mote_cd = 0.14
			var w_wake: Node = _world_node()
			if w_wake != null and w_wake.has_method("spawn_tail_wake"):
				var back := Vector3.ZERO
				if velocity.length_squared() > 0.0001:
					back = -velocity.normalized()
				w_wake.spawn_tail_wake(global_position, back)
	else:
		_wake_mote_cd = 0.0

	# Music-sync darts — any species can get an extra groove-driven burst.
	var music_dart: float = float(music_mods.get("dart_chance", 0.0))
	if music_dart > 0.0 and burst_remaining <= 0.0 and energy > 0.3 \
			and _behavior_rng().randf() < music_dart * dt:
		burst_remaining = _behavior_rng().randf_range(0.62, 1.05)
		var dart_target: Vector3 = _music_cross_tank_target(music_mods, 0.65)
		_nudge_home_toward_music_target(dart_target, 0.45)
		var dart_m: Vector3 = dart_target - position
		if dart_m.length_squared() < 0.08:
			var ang_m: float = _behavior_rng().randf() * TAU
			dart_m = Vector3(sin(ang_m), _behavior_rng().randf_range(-0.35, 0.45), cos(ang_m))
		if dart_m.length_squared() > 1e-6:
			dart_m = dart_m.normalized()
			heading_offset = dart_m * (2.0 + wander_strength * float(music_mods.get("wander", 1.0)))
			_startle_heading = dart_m
			_startle_remaining = 0.32

	# HOVER / INVESTIGATE TRIGGER. Any fish might occasionally stop mid-water to
	# look around. This breaks up the constant swimming and adds lifelike personality.
	#
	# Previously this zeroed `desired` AND `target_velocity` then returned —
	# which threw away the Tier-0 wall_avoid contribution. With dt=0.1 and a
	# ~12% per-second trigger rate, a fish near the glass had ~12% chance per
	# second to LOCK itself against the wall (no avoidance force, no motion).
	# The fix preserves the wall-avoid (and schooling/home_pull) contributions
	# already in `desired`, just heavily damped — fish drifts slowly while
	# "investigating" instead of freezing.
	# Hysteresis: don't interrupt a committed goal or sleep with a random pause
	# (that flip-flopping is what reads as mechanical). Pause rate is shaped by
	# temperament — curious fish stop to look around more, jumpy fish less.
	var pause_rate: float = dt * lerpf(0.06, 0.18, _trait("curiosity"))
	if float(music_mods.get("sweep", 0.0)) > 0.08:
		pause_rate = 0.0
	if burst_remaining <= 0.0 and _startle_remaining <= 0.0 and goal_timer <= 0.0 \
			and not _asleep and _behavior_rng().randf() < pause_rate and energy > 0.3:
		# 15% of max speed → enough motion to slide off a wall, slow enough to
		# read as "pausing to look around."
		target_velocity = _apply_target_from_desired(desired, effective_max * 0.15)
		# Pausing to look is the moment the fish notices things — let curiosity
		# discharge into a gaze so neighbors can pick it up.
		if curiosity_drive > 0.3:
			_interest_target = position + heading * 2.0
			_interest_remaining = 1.0
		return events
		
	# PLAYFUL DART (ZOOMIES). Even non-dart species occasionally get a burst of
	# energy if they are well-fed and healthy. Happy fish play more.
	var zoom_rate: float = dt * (0.05 + clampf(mood, 0.0, 1.0) * 0.06)
	if burst_remaining <= 0.0 and energy > 0.7 and hunger < 0.2 and _behavior_rng().randf() < zoom_rate:
		burst_remaining = _behavior_rng().randf_range(0.3, 0.6)
		var ang: float = _behavior_rng().randf() * TAU
		heading_offset = Vector3(sin(ang), _behavior_rng().randf_range(-0.4, 0.6), cos(ang)) * 1.5

	# IDLE FIDGETS. Small spontaneous gestures (a shimmy, a yawn-gape, a
	# substrate flash) that break the metronome of constant swimming. Only when
	# calm, slow, and not already busy. Cheap: just arms a timer the animation
	# layer reads; the actual motion is applied in _motion_substep.
	# FISH_ALIVE #1 — denser idle micro-life (shorter cooldown, higher rate).
	var calm_trait: float = float(personality.get("calm", 0.5)) if personality is Dictionary else 0.5
	var fidget_rate: float = dt * lerpf(0.16, 0.08, calm_trait)
	# #323: livebearer shimmy has a cause — chem / cold stress raises rate.
	if is_livebearer and _prev_chem_stress > 0.2:
		fidget_rate *= 1.0 + _prev_chem_stress * 1.8
	if _fidget_cooldown <= 0.0 and _fidget_remaining <= 0.0 and speed < 0.7 \
			and burst_remaining <= 0.0 and _startle_remaining <= 0.0 \
			and not _asleep and _behavior_rng().randf() < fidget_rate:
		var r: float = _behavior_rng().randf()
		# Prefer shimmy when irritated (#323).
		if is_livebearer and _prev_chem_stress > 0.25 and r < 0.7:
			_fidget_kind = 1
			_fidget_remaining = 0.75
		elif r < 0.45:
			_fidget_kind = 1   # shimmy
			_fidget_remaining = 0.6
		elif r < 0.8:
			# Real yawn (#306): ~0.7 s of jaw + opercula + fin spread.
			_fidget_kind = 2
			_fidget_remaining = 0.7
			_trigger_mouth_gape()
		elif position.y < (sim.substrate_top_y + 1.2 if sim != null else 2.0):
			# #310: flashing with a cause — irritation (chem stress) raises rate.
			var irrit: float = clampf(_prev_chem_stress, 0.0, 1.0)
			if irrit >= 0.12 or _behavior_rng().randf() < 0.35:
				_fidget_kind = 3
				_fidget_remaining = 0.5
				var wf := _world_node()
				if wf != null and wf.has_method("spawn_substrate_dust"):
					wf.spawn_substrate_dust(global_position)
				FishAlive.world_answer(self, "sift")
			else:
				_fidget_kind = 1
				_fidget_remaining = 0.5
		else:
			_fidget_kind = 1
			_fidget_remaining = 0.5
		_fidget_cooldown = _behavior_rng().randf_range(2.5, 7.0)

	# PLANT BRUSH: passing bodies deflect foliage (#43).
	# #311: chafing — irritated fish rub along a leaf when near plants.
	if speed > 0.55 and _behavior_rng().randf() < dt * 0.6:
		var wf: Node = _world_node()
		if wf != null and wf.has_method("brush_plants_near"):
			var brush_dir: Vector3 = velocity
			if brush_dir.length_squared() > 1e-4:
				wf.brush_plants_near(position, brush_dir.normalized(), speed)
	elif _prev_chem_stress > 0.3 and speed < 0.45 and _behavior_rng().randf() < dt * 0.25:
		var wf_chafe: Node = _world_node()
		if wf_chafe != null and wf_chafe.has_method("brush_plants_near"):
			wf_chafe.brush_plants_near(position, -heading.normalized() if heading.length_squared() > 1e-4 else Vector3.FORWARD, 0.35)
			_fidget_kind = 1
			_fidget_remaining = maxf(_fidget_remaining, 0.4)

	return _tick_wander_diurnal_and_growth(dt, plants, desired, effective_max,
		music_mods, fauna_rt, events)



func _tick_wander_diurnal_and_growth(dt: float, plants: Array, desired: Vector3,
		effective_max: float, music_mods: Dictionary, fauna_rt: Dictionary,
		events: Dictionary) -> Dictionary:
	# Wander refresh: periodically rotate heading_offset to a new random
	# direction. Interval is shorter for solo fish (every 4-8s) so they
	# explore actively, longer for tight schoolers (every 15-25s) where
	# the school boids already provide direction variety.
	_wander_refresh_timer -= dt
	if _wander_refresh_timer <= 0.0:
		var interval: float = 8.0 + _behavior_rng().randf() * 6.0  # schooler default
		if schooling_strength < 0.4:
			interval = 4.0 + _behavior_rng().randf() * 4.0  # solo fish: much more frequent
		elif swim_pattern == "shuffle":
			interval = 5.0 + _behavior_rng().randf() * 6.0  # loaches: frequent zig-zags
		interval /= maxf(float(music_mods.get("wander_refresh", 1.0)), 1.0)
		_wander_refresh_timer = interval
		var y_wander: float = 0.15
		if _tank_is_dome() or _water_column_height() > 6.0:
			y_wander = 0.38
		y_wander += float(music_mods.get("vertical", 0.0)) * 0.55
		if swim_pattern == "shuffle":
			y_wander *= 0.55
		var overhead_wander: bool = TopdownMotion.pond_active \
			or bool(music_mods.get("overhead_view", false))
		# #277: continuous meander (OU curvature). Refresh re-seeds travel amp and
		# nudges yaw so fish pick a new corridor every few seconds instead of
		# slowly curling around one spot forever.
		var wander_amp: float = float(music_mods.get("wander", 1.0)) * float(music_mods.get("wander_amp", 1.0))
		if overhead_wander:
			var sig: TopdownMotion.PathSignature = TopdownMotion.plan_path_signature(
				locomotion_type, swim_pattern)
			wander_amp *= sig.wander_amp
			y_wander *= 0.35
		else:
			wander_amp *= _behavior_rng().randf_range(0.42, 0.72)
		set_meta("_wander_amp_seed", wander_amp)
		set_meta("_wander_y_seed", y_wander)
		var yaw0: float = atan2(heading.x, -heading.z) if heading.length_squared() > 1e-6 else 0.0
		set_meta("_wander_yaw", yaw0 + _behavior_rng().randf_range(-0.9, 0.9))
	# Advance the meander every brain tick while calm so paths stay continuous.
	if burst_remaining <= 0.0 and _startle_remaining <= 0.0 and not _courtship_flare \
			and not _asleep and current_mode != Mode.FLEE:
		var w_amp: float = float(get_meta("_wander_amp_seed")) if has_meta("_wander_amp_seed") else 0.55
		var w_y: float = float(get_meta("_wander_y_seed")) if has_meta("_wander_y_seed") else 0.15
		heading_offset = FishEaseArcs.wander_meander(self, dt, w_y, w_amp)

	# Home-point drift: bottom-dwellers (shuffle) and solo/low-schooling fish
	# periodically shift their home_x/home_z so they roam the tank over time
	# instead of circling the same spot. Real kuhli loaches explore the
	# entire substrate; bettas patrol different territories.
	_home_drift_timer -= dt
	if _home_drift_timer <= 0.0:
		var drift_interval: float = 30.0 + _behavior_rng().randf() * 30.0  # default: 30-60s
		var drift_radius: float = 1.5
		if swim_pattern == "shuffle":
			drift_interval = 15.0 + _behavior_rng().randf() * 15.0  # loaches: faster roaming
			drift_radius = 3.0  # cover more ground
		elif schooling_strength < 0.4:
			drift_interval = 20.0 + _behavior_rng().randf() * 15.0  # solo fish: moderate drift
			drift_radius = 2.5
		elif swim_pattern == "school" or swim_pattern == "shoal":
			drift_interval = 20.0 + _behavior_rng().randf() * 16.0
			drift_radius = 3.2 if swim_pattern == "school" else 4.0
		drift_radius *= float(fauna_rt.get("wander", 1.0))
		drift_radius *= float(music_mods.get("home_radius", 1.0))
		drift_radius += float(music_mods.get("sweep", 0.0)) * 2.8
		drift_interval /= maxf(float(music_mods.get("home_drift", 1.0)), 1.0)
		drift_interval /= maxf(float(fauna_rt.get("wander", 1.0)) * 0.55, 0.35)
		_home_drift_timer = drift_interval
		_home_loop_angle += _behavior_rng().randf_range(-0.8, 0.8)
		var w := _world_node()
		if w != null:
			var new_x: float = home_x + _behavior_rng().randf_range(-drift_radius, drift_radius)
			var new_z: float = home_z + _behavior_rng().randf_range(-drift_radius, drift_radius)
			var p: Vector3 = SimGate.clamp_xyz_in_tank(
				w, Vector3(new_x, home_y, new_z), 0.4, _body_tank_margin() * 0.5)
			home_x = p.x
			home_z = p.z

	# Vertical territory drift — dome bowls and tall columns let fish roam, but
	# stay near each individual's preferred water column instead of random full-column hops.
	if _tank_is_dome() or _water_column_height() > 6.5:
		_home_y_drift_timer -= dt
		if _home_y_drift_timer <= 0.0:
			_home_y_drift_timer = 18.0 + _behavior_rng().randf() * 32.0
			var target_home_y: float
			var w_drift := _world_node()
			if w_drift != null and w_drift.has_method("preferred_y_at"):
				var bot_y: float = float(sim.substrate_top_y if sim != null else 0.0) + 0.45
				var col_h: float = maxf(_water_surface_y() - bot_y, 0.5)
				var pref_frac: float = clampf((preferred_y - bot_y) / col_h, 0.12, 0.88)
				pref_frac = clampf(pref_frac + _behavior_rng().randf_range(-0.14, 0.14), 0.08, 0.92)
				var floor_y: float = SimGate.column_surface_y(w_drift, home_x, home_z, bot_y)
				target_home_y = w_drift.preferred_y_at(home_x, home_z, pref_frac, floor_y)
			else:
				var top_y: float = _water_surface_y() - 0.35
				var bot_y: float = float(sim.substrate_top_y if sim != null else 0.0) + 0.45
				var col_h: float = maxf(top_y - bot_y, 0.5)
				var pref_frac: float = clampf((preferred_y - bot_y) / col_h, 0.12, 0.88)
				target_home_y = bot_y + col_h * clampf(
					pref_frac + _behavior_rng().randf_range(-0.14, 0.14), 0.08, 0.92)
			home_y = lerpf(home_y, target_home_y, lerpf(0.18, 0.38, wander_strength))

	# Mild wander via personal heading offset, scaled by wander_strength so
	# meanderers wander more, hoverers wander less. During startle propagation,
	# force the heading to the shared school direction.
	if _startle_remaining > 0.0:
		desired += _startle_heading * effective_max * 0.8
	else:
		var wander_base: float = 0.5
		if float(music_mods.get("sweep", 0.0)) > 0.08:
			wander_base = lerpf(0.75, 1.25, float(music_mods.get("sweep", 0.0)))
		desired += heading_offset * wander_base * wander_strength \
			* float(fauna_rt.get("wander", 1.0)) * float(music_mods.get("wander", 1.0)) \
			* float(music_mods.get("wander_amp", 1.0))

	desired = FishExperience.steer(self, desired, effective_max)
	desired = _apply_music_groove_steering(music_mods, desired, effective_max)

	# Diurnal / nocturnal / crepuscular activity. The generic "everyone slows
	# at night" was wrong - real freshwater fish split by activity period.
	# Each swim_pattern picks a different scaling of day-vs-night activity:
	#   shuffle   nocturnal   - cory + loach are MOST active in the dark
	#   school    diurnal     - tetras + danios doze at night, blast at day
	#   shoal     diurnal     - guppies likewise
	#   dart      crepuscular - killifish peak at dawn / dusk
	#   cruise    crepuscular - betta patrols dawn / dusk most
	#   meander   diurnal-mild  - puffer slow either way
	#   hover     ambient     - angelfish steady throughout
	if sim != null:
		var dl: float = float(sim.daylight())  # 1=midday, 0=midnight
		# Crepuscular factor: peaks at 0.5 daylight (transitions), drops at
		# extremes. = 1 - (2*dl - 1)^2 maps to a smooth bell.
		var crep: float = 1.0 - pow(2.0 * dl - 1.0, 2.0)
		var activity: float = 1.0
		match swim_pattern:
			"shuffle":
				# Nocturnal: 1.0 at night, 0.35 at noon.
				activity = 0.35 + 0.65 * (1.0 - dl)
			"school", "shoal":
				# Diurnal: 1.0 at noon, 0.25 at midnight.
				activity = 0.25 + 0.75 * dl
			"dart", "cruise":
				# Crepuscular: peaks at dawn/dusk, dips at extremes.
				activity = 0.4 + 0.6 * crep
			"meander":
				# Mostly diurnal but mild range.
				activity = 0.5 + 0.4 * dl
			"hover":
				# Steady; just a small night dip.
				activity = 0.7 + 0.3 * dl
			_:
				activity = 0.3 + 0.7 * dl
		if float(music_mods.get("sweep", 0.0)) > 0.08:
			activity = 1.0
		desired *= activity

		# Sleep shelter-seeking. When daylight drops below 0.18 (deep
		# night) AND the species is diurnal (low pattern types), bias
		# the fish gently toward the nearest large plant — like real
		# tetras / killis / guppies tucking into the foliage to sleep.
		# Only kicks in if no higher-priority drive is already set
		# (hungry / breeding fish keep moving). Soft pull so it reads
		# as drifting, not herding.
		if dl < 0.18 and current_mode == Mode.CRUISE \
				and (swim_pattern == "school" or swim_pattern == "shoal" \
					or swim_pattern == "hover" or swim_pattern == "meander"):
			var shelter: Plant = null
			var sd2: float = 16.0  # within 4 units
			var sleep_candidates: Array = SimGate.query_plants_in_radius(sim, position, 4.0, plants)
			for p in sleep_candidates:
				if not is_instance_valid(p):
					continue
				if p.biomass() < 6:
					continue
				var d2: float = p._world_pos.distance_squared_to(position)
				if d2 < sd2:
					sd2 = d2
					shelter = p
			if shelter != null:
				var shelter_pos: Vector3 = shelter._world_pos + Vector3(0.0, 0.5, 0.0)
				# #177: rest just outside dense crowns when the camera is blocked.
				var cam_rest: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
				shelter_pos = MotionStaging.prefer_visible_site(
					shelter_pos, cam_rest, sleep_candidates, 0.7)
				var to_shelter: Vector3 = shelter_pos - position
				desired += to_shelter.normalized() * effective_max * 0.35
				current_mode = Mode.REST
			else:
				var w_slp: Node = _world_node()
				if w_slp != null and w_slp.has_method("query_build_shelter_near"):
					var cave_slp: Vector3 = w_slp.query_build_shelter_near(position, 4.2)
					if cave_slp != Vector3.ZERO:
						desired += (cave_slp - position).normalized() * effective_max * 0.35
						current_mode = Mode.REST
		# Cave & hide-dwelling species tuck into placed caves/logs at midday or when startled.
		elif (dl > 0.65 or stress > 0.35) and current_mode == Mode.CRUISE and species in [
			"kuhli", "clown_loach", "yoyo_loach", "bristlenose_pleco",
			"apisto", "ram", "krib", "convict", "firemouth",
			"bumblebee_goby", "upside_down_cat", "synodontis",
		]:
			var w_hide: Node = _world_node()
			if w_hide != null and w_hide.has_method("query_build_shelter_near"):
				var hide_pt: Vector3 = w_hide.query_build_shelter_near(position, 4.5)
				if hide_pt != Vector3.ZERO:
					var to_hide: Vector3 = hide_pt - position
					var hide_pull: float = 0.65 if stress > 0.35 else 0.30
					if to_hide.length() > 0.38:
						desired += to_hide.normalized() * effective_max * hide_pull
					elif stress <= 0.35:
						desired *= 0.25

	# ---- COMMITTED GOALS + CURIOSITY + PATROL (the "it has a plan" layer) ----
	# A fish that re-evaluates from scratch every tick reads as twitchy. Here it
	# commits to a short-lived goal and steers toward it for several seconds.
	if goal_timer > 0.0 and goal_point.length_squared() > 0.0:
		var to_goal: Vector3 = goal_point - position
		if to_goal.length() < 0.7:
			goal_timer = 0.0   # arrived — free to pick a new goal next window
		elif to_goal.length_squared() > 1e-4:
			desired += to_goal.normalized() * effective_max * 0.5
	elif _goal_pick_cooldown <= 0.0 and burst_remaining <= 0.0 \
			and _startle_remaining <= 0.0 and not _asleep \
			and current_mode == Mode.CRUISE:
		_goal_pick_cooldown = _behavior_rng().randf_range(3.0, 7.0)
		# Curiosity discharge: if bored, go inspect a remembered spot or a
		# random unexplored point. Otherwise occasionally pick a wander goal.
		if curiosity_drive > 0.6 or _behavior_rng().randf() < 0.25:
			var picked: bool = false
			var fed: Variant = _recall("fed")
			if fed != null and hunger > 0.45:
				goal_point = (fed as Dictionary).get("pos", position)
				goal_kind = "revisit_food"
				picked = true
			if not picked:
				var w_g: Node = _world_node()
				if w_g != null:
					var ang_g: float = _behavior_rng().randf() * TAU
					var reach: float = lerpf(2.0, 5.5, _trait("curiosity"))
					var cand: Vector3 = position + Vector3(
						cos(ang_g) * reach,
						_behavior_rng().randf_range(-1.0, 1.2),
						sin(ang_g) * reach)
					goal_point = SimGate.clamp_xyz_in_tank(w_g, cand, 0.5, _body_tank_margin())
					goal_kind = "explore"
					picked = true
			if picked:
				goal_timer = _behavior_rng().randf_range(2.5, 5.0)
				curiosity_drive = maxf(0.0, curiosity_drive - 0.5)
				_interest_target = goal_point
				_interest_remaining = 1.4   # let neighbors catch the curiosity

	# Patrol anchors: loosely loop between 1-2 learned favorite spots instead of
	# pure random drift. Built lazily from the current home once the fish has
	# settled. Gentle pull so it reads as "doing its rounds", not rail-riding.
	if patrol_anchors.is_empty() and is_finite(home_x) and is_finite(home_y) \
			and _behavior_rng().randf() < dt * 0.05 and maturity == MATURITY_ADULT:
		patrol_anchors.append(Vector3(home_x, home_y, home_z))
		var w_p: Node = _world_node()
		if w_p != null:
			var off: Vector3 = Vector3(_behavior_rng().randf_range(-3.0, 3.0), _behavior_rng().randf_range(-0.8, 0.8), _behavior_rng().randf_range(-3.0, 3.0))
			patrol_anchors.append(SimGate.clamp_xyz_in_tank(
				w_p, Vector3(home_x, home_y, home_z) + off, 0.5, _body_tank_margin()))
	if patrol_anchors.size() >= 2 and goal_timer <= 0.0 and not _asleep:
		_patrol_retarget_t -= dt
		if _patrol_retarget_t <= 0.0:
			_patrol_retarget_t = _behavior_rng().randf_range(8.0, 16.0)
			_patrol_idx = (_patrol_idx + 1) % patrol_anchors.size()
		# refresh_patrol_from_heatmap can rebuild a shorter anchor list under a
		# live index (out-of-bounds script errors every tick in long runs).
		_patrol_idx = _patrol_idx % patrol_anchors.size()
		var anchor: Vector3 = patrol_anchors[_patrol_idx]
		var to_anchor: Vector3 = anchor - position
		if to_anchor.length() > 1.0 and to_anchor.length_squared() > 1e-4:
			desired += to_anchor.normalized() * effective_max * 0.18

	# Reaction shot: a brief freeze-and-orient when something surprising just
	# appeared. Strongly damps motion so the fish visibly "takes it in".
	if _reaction_remaining > 0.0:
		desired *= 0.2

	# Real sleep: park at a chosen nook, sensing + motion way down. Distinct
	# from the cosmetic night tilt — the fish actually settles.
	if _asleep:
		if not _sleep_have_nook:
			# Prefer the nearest plant/hardscape; fall back to current spot.
			_sleep_nook = position
			_sleep_have_nook = true
			var sd2n: float = 20.0
			var sc: Array = SimGate.query_plants_in_radius(sim, position, 4.5, plants)
			var cam_sleep: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
			for p in sc:
				if not is_instance_valid(p) or p.biomass() < 5:
					continue
				var cand_nook: Vector3 = p._world_pos + Vector3(0.0, 0.35, 0.0)
				cand_nook = MotionStaging.prefer_visible_site(cand_nook, cam_sleep, sc, 0.65)
				var d2n: float = cand_nook.distance_squared_to(position)
				# Prefer nearer nooks, but bias toward camera-clear ones.
				if not MotionStaging.clear_to_camera(cand_nook, cam_sleep, sc):
					d2n *= 1.55
				if d2n < sd2n:
					sd2n = d2n
					_sleep_nook = cand_nook
		var to_nook: Vector3 = _sleep_nook - position
		var stage_drift: float = 0.3
		var stage_settle: float = 0.12
		match _sleep_stage:
			NightWatch.SleepStage.MICRO:
				stage_drift = 0.38
				stage_settle = 0.18
			NightWatch.SleepStage.REM:
				stage_drift = 0.34
				stage_settle = 0.16
			NightWatch.SleepStage.NREM:
				stage_drift = 0.22
				stage_settle = 0.08
		if to_nook.length() > 0.5 and to_nook.length_squared() > 1e-4:
			desired = to_nook.normalized() * effective_max * stage_drift
		else:
			# #270: park with a final glide + reverse-scull instead of a hard stop.
			desired = FishEaseArcs.park_adjust(self, to_nook, dt) * effective_max
			desired += heading * effective_max * stage_settle * 0.15
		current_mode = Mode.REST
	else:
		_sleep_have_nook = false

	if is_guardian and sim != null:
		desired += GuardianFish.guardian_steer(self, sim, dt)

	var wm_bias: Vector3 = MindWorldModel.curiosity_target_bias(self)
	if wm_bias.length_squared() > 0.0001:
		desired += wm_bias
	var imagined: float = MindWorldModel.imagined_threat(self, desired)
	if imagined > 0.35:
		effective_max *= lerpf(1.0, 0.62, imagined)

	if _delib_active:
		FishMind.tick_ddm(self, dt, _delib_approach_s, _delib_avoid_s, sim)
		desired += FishMind.deliberation_steer(self, dt, effective_max)
		var indec_spd: float = float(FishMind.indecision_modifiers(self).get("speed_mult", 1.0))
		if indec_spd < 0.99:
			effective_max *= indec_spd

	target_velocity = _apply_target_from_desired(desired, effective_max)
	# Position + facing now updated in _process at render rate.

	# Senescence speeds hunger a little but no longer punishes; meals
	# can still meaningfully rewind the age clock even for old fish.
	if maturity == MATURITY_SENESCENT:
		hunger = clampf(hunger + dt * 0.007, 0.0, 1.0)

	# Starvation kills.
	if hunger >= 1.0 and energy < 0.1:
		events["die"] = true

	# Size growth from feeding history. Adults that maintain low hunger
	# slowly grow; ones that stay starved shrink toward 0.6x. This is what
	# makes well-fed populations produce bigger fish over time and creates
	# the size-based predation dynamic.
	if maturity == MATURITY_ADULT:
		# Per-individual growth variance (#89): a faster-growing fish tops out
		# bigger; a runt tops out smaller — a natural size hierarchy within a
		# clutch instead of identical adults.
		var gv: float = _growth_variance
		if hunger < 0.35:
			growth_factor = minf(
				growth_factor + 0.0008 * dt * (0.75 + size_potential * 0.65) * gv,
				max_growth * gv)
		elif hunger > 0.7:
			growth_factor = maxf(
				growth_factor - 0.0004 * dt * (1.18 - size_potential * 0.35), 0.6 * gv)

	# Update body scale across maturity AND growth_factor.
	if not is_finite(growth_factor) or growth_factor <= 0.0:
		growth_factor = 1.0
	if not scale.is_finite():
		scale = Vector3.ONE * _maturity_scale() * growth_factor
	var scale_target: float = _maturity_scale() * growth_factor
	var tc_music: Node = tank_cfg()
	if tc_music != null and (bool(tc_music.music_enabled) or bool(tc_music.music_sync_fish)):
		scale_target *= SaveHelpers._num(_music_mods().get("scale", 1.0), 1.0)
	if not is_finite(scale_target) or scale_target <= 0.0:
		scale_target = _maturity_scale()
	scale = scale.lerp(Vector3.ONE * scale_target, 1.0 - exp(-dt * 0.5))

	return events


# Per-frame: bounded-turn-rate steering + speed acceleration + banking. The
# brain (tick at 10Hz) produces target_velocity; this physics layer translates
# it into smooth heading + speed changes that respect momentum.
#
# Fish can't slide sideways, can't 180° in place, and bank into yaw turns.


func _tick_physiology_and_stress(dt: float, neighbors: Array, events: Dictionary) -> bool:
	# Acclimation: counts down from ACCLIMATION_DURATION when the fish
	# is newly spawned. Caps cycle-spike stress accrual while it ticks.
	_acclimation_remaining = maxf(0.0, _acclimation_remaining - dt)

	# Cycling-stage water-quality stress. Ammonia + nitrite are toxic
	# to fish at elevated concentrations; healthy established tanks read
	# them as near-zero. Fresh tanks during the cycle dump high levels
	# of both. Acclimating fish only feel a fraction of this stress, so
	# the player CAN drop fish into a new tank without immediate
	# panic — but they'll start stressing once acclimation ends if the
	# chemistry hasn't cleared.
	if sim != null and sim.water_chemistry != null and maturity != MATURITY_FRY:
		var no2_stress: float
		var total_chem: float
		if sim._tick_invariants_ready:
			no2_stress = sim.cached_no2_stress
			total_chem = sim.cached_total_chem
		else:
			var nh3: float = float(sim.water_chemistry.ammonia)
			if sim.water_chemistry.has_method("toxic_ammonia_level"):
				nh3 = float(sim.water_chemistry.toxic_ammonia_level())
			var no2: float = float(sim.water_chemistry.nitrite)
			var nh3_stress: float = clampf((nh3 - 0.02) / 0.18, 0.0, 1.0)
			no2_stress = clampf((no2 - 0.35) / 0.85, 0.0, 1.0)
			total_chem = maxf(nh3_stress, no2_stress * 0.85)
		_chem_o2_penalty = no2_stress * 0.22
		var accl_frac: float = clampf(
			_acclimation_remaining / ACCLIMATION_DURATION, 0.0, 1.0)
		var accl_mult: float = lerpf(1.0, 0.30, accl_frac)
		stress = clampf(stress + total_chem * accl_mult * dt * 0.045, 0.0, 1.0)
		var w_pocket: Node = _world_node()
		if w_pocket != null:
			var has_pocket: bool = sim.cached_has_stagnant_pocket if sim._tick_invariants_ready else w_pocket.has_method("query_stagnant_build_pocket")
			if has_pocket and w_pocket.query_stagnant_build_pocket(position):
				stress = clampf(stress + dt * 0.06, 0.0, 1.0)
			var has_shade: bool = sim.cached_has_build_shade if sim._tick_invariants_ready else w_pocket.has_method("build_shade_factor")
			if has_shade:
				var shade: float = float(w_pocket.build_shade_factor(position.x, position.z, position.y))
				if shade > 0.25 and (swim_pattern == "hover" or swim_pattern == "cruise"):
					stress = clampf(stress - dt * shade * 0.05, 0.0, 1.0)
		if total_chem > 0.7 and stress > 0.95 and _behavior_rng().randf() < dt * 0.05:
			events["die"] = true
			return true

	# Gestation progress (livebearer females only)
	if is_livebearer and sex == 1 and _gestation_progress > 0.0:
		if _gestation_load_grace_s > 0.0:
			_gestation_load_grace_s = maxf(0.0, _gestation_load_grace_s - dt)
		else:
			_gestation_progress += dt / GESTATION_DURATION
			if _gestation_progress >= 1.0:
				events["release_livebearer_fry"] = _gestation_genome.duplicate(true)
				_gestation_progress = 0.0
				_gestation_genome = {}
	# Mouthbrooding: bulge grows for MOUTHBROOD_DURATION, then the
	# female releases her brood. Stress / heavy chase can spit early
	# (real cichlid behavior).
	if _mouthbrood_progress > 0.0:
		_mouthbrood_progress += dt / MOUTHBROOD_DURATION
		# Stressed mothers spit early: stress > 0.7 + recent dart → drop now.
		if stress > 0.72 and burst_remaining > 0.15:
			_mouthbrood_progress = 1.0
		if _mouthbrood_progress >= 1.0:
			events["release_brooded_fry"] = {
				"genome": _mouthbrood_genome.duplicate(true),
				"count": _mouthbrood_count,
			}
			_mouthbrood_progress = 0.0
			_mouthbrood_genome = {}
			_mouthbrood_count = 0

	# Substrate sifting (shuffle species only). Slow countdown to next
	# sift. While _sift_timer > 0 the brain damps velocity to almost
	# zero AND we tilt nose-down via _process. Sifts happen near the
	# substrate (don't sift if home_y is mid-water).
	if swim_pattern == "shuffle" and home_y < 3.0:
		_sift_cooldown = maxf(0.0, _sift_cooldown - dt)
		_sift_timer = maxf(0.0, _sift_timer - dt)
		if _sift_timer <= 0.0 and _sift_cooldown <= 0.0 \
				and burst_remaining <= 0.0 and _behavior_rng().randf() < dt * 0.4:
			_sift_timer = _behavior_rng().randf_range(1.5, 3.0)
			_sift_cooldown = _behavior_rng().randf_range(6.0, 12.0)
			# Substrate dig: a persistent mulm voxel for the carpet, plus a
			# brief dust burst that rises + fades over ~1.4s. The dust is
			# the visible "kicked up the substrate" moment that just adding
			# a static voxel can't sell on its own. World caps the mulm
			# carpet so the persistent voxels don't balloon.
			if sim != null and position.y < sim.substrate_top_y + 1.0:
				var w := _world_node()
				if w != null:
					if w.has_method("add_mulm_voxel"):
						w.add_mulm_voxel(global_position)
					if w.has_method("spawn_substrate_dust"):
						w.spawn_substrate_dust(global_position)
		if _sift_timer > 0.0 and sim != null and position.y < sim.substrate_top_y + 1.0:
			_sift_puff_cd = maxf(0.0, _sift_puff_cd - dt)
			if _sift_puff_cd <= 0.0:
				_sift_puff_cd = 0.38
				var trail_world: Node = _world_node()
				if trail_world != null and trail_world.has_method("spawn_substrate_dust"):
					trail_world.spawn_substrate_dust(global_position)

	# Surface air-gulping. Two niches use the same machinery:
	#   - "shuffle" cory/loach aerial respiration (~25-40s between trips)
	#   - labyrinth_breather anabantids (gourami, betta) that breathe
	#     atmospheric air at the surface far more habitually (~15-28s).
	# A trip darts the fish to just under the water surface, then it sinks
	# back. Implemented by overriding home_y via _aerial_timer +
	# _aerial_target_y - see the Y-enforcement block.
	if swim_pattern == "shuffle" or labyrinth_breather:
		if _aerial_timer <= 0.0:
			# Idle - count down to next trip OR start a trip.
			_aerial_timer -= dt
			var next_trip: float = _behavior_rng().randf_range(15.0, 28.0) if labyrinth_breather \
				else _behavior_rng().randf_range(25.0, 40.0)
			if _aerial_timer < -next_trip:
				# #167: hang nose-up a beat before the rise.
				FishAnticipation.note_pre_gulp(self)
				# Begin the gulp trip - target Y just below water surface.
				_aerial_return_y = home_y
				_aerial_target_y = _water_surface_y() - 0.2
				# Labyrinth surface association (#34): drift gulp under floater shade.
				if labyrinth_breather and sim != null:
					var w_lab: Node = _world_node()
					if w_lab != null and w_lab.has_method("query_floaters_in_radius"):
						var near_fp: FloatingPlant = _find_nearest_floater(w_lab, 4.0)
						if near_fp != null:
							home_y = near_fp.position.y - 0.35
				# #344: gulp exposure sheet (rise / gulp / dive).
				_aerial_timer = FishTiming.gulp_trip_seconds(_behavior_rng())
		else:
			_aerial_timer -= dt
			if _aerial_timer <= 0.0:
				# #315: spent-air bubble as a motion event after a labyrinth gulp.
				if labyrinth_breather:
					var av: Node = get_tree().get_first_node_in_group("aquarium_visuals") \
						if is_inside_tree() else null
					if av != null and av.has_method("spawn_snail_bubble"):
						av.spawn_snail_bubble(global_position + Vector3(0.0, 0.15, 0.0))
				if is_finite(_aerial_return_y):
					home_y = _aerial_return_y
				_aerial_return_y = INF
				_aerial_timer = -0.01

	# Schooling stress climbs if too few conspecifics nearby.
	var conspecifics_nearby: int = 0
	if (swim_pattern == "school" or swim_pattern == "shoal") and _boids_neighbor_count > 0:
		conspecifics_nearby = _boids_neighbor_count
	else:
		for n in neighbors:
			if n is Fish and (n as Fish).species == species:
				conspecifics_nearby += 1
	# Social need scales with how strong a schooler the species is (#88): a
	# tight schooler kept under-numbered is chronically stressed (teaching
	# "don't keep just one tetra"), while a solitary species is content alone.
	var ideal_shoal: int = int(round(clampf(schooling_strength, 0.0, 2.0) * 2.5))
	if maturity != MATURITY_FRY and ideal_shoal >= 2 and conspecifics_nearby < ideal_shoal:
		var deficit: float = clampf(
			float(ideal_shoal - conspecifics_nearby) / float(ideal_shoal), 0.0, 1.0)
		stress = clampf(stress + dt * 0.05 * deficit, 0.0, 1.0)
	else:
		stress = maxf(0.0, stress - dt * 0.08)
	if sim != null and sim.total_plant_biomass > 320 and sim.dissolved_o2 > 0.65:
		stress = maxf(0.0, stress - dt * 0.025)

	# Rest debt (#84): a fish disturbed at night banks fatigue; sleeping pays it
	# back. High rest debt makes it sluggish the next day (applied to the
	# day-activity multiplier below).
	var dl_rest: float = sim.cached_daylight if (sim != null and sim._tick_invariants_ready) else SimGate.daylight(sim, 0.5)
	if dl_rest < 0.3:
		_rest_debt = clampf(_rest_debt + stress * dt * 0.02, 0.0, 1.0)
		if _asleep:
			_rest_debt = maxf(0.0, _rest_debt - dt * 0.05)
	else:
		_rest_debt = maxf(0.0, _rest_debt - dt * 0.012)

	# Personality drift (#82): surviving a real fright nudges the fish warier
	# (lower boldness) once it calms — a lasting experiential mark, bounded so
	# it's a gentle lifelong arc rather than a runaway.
	if stress > 0.85:
		_scarred = true
	elif _scarred and stress < 0.25:
		_scarred = false
		if personality.has("boldness"):
			personality["boldness"] = clampf(float(personality["boldness"]) - 0.03, 0.05, 1.0)

	# Inner life: mood, curiosity, lingering fear, sleep, relief, blink, memory.
	# Runs before the behavior tiers so steering reads a fresh emotional state.
	_update_inner_life(dt, conspecifics_nearby, neighbors)
	_MindTickScript.lerp_visuals(self, dt)

	_update_maturity()

	# Life-stage pigment is composed with mood in the render update. Rewriting
	# adult colors here at 10 Hz used to erase pallor/courtship between frames.

	# Death conditions.
	# Old fish can hang on for 25% past max_age_s. Meal-driven age
	# reductions stack against this clock, so a well-fed senescent fish
	# can hold its place for a long time before finally dying of old age.
	if maturity == MATURITY_SENESCENT and age >= max_age_s * (1.25 + _life_jitter):
		events["die"] = true
		return true
	# Diet-breadth starvation order (#34): narrow-diet specialists (obligate
	# carnivores, snail-hunters) run out of options first when the food web
	# collapses, so a die-off has a believable sequence and generalists outlast
	# specialists.
	var starve_thresh: float = 1.0
	if sim != null and (snail_predator or float(herbivory) < 0.15):
		var food_scarce: float = 1.0 - clampf(float(sim.total_plant_biomass) / 220.0, 0.0, 1.0)
		starve_thresh -= food_scarce * 0.12
	if hunger >= starve_thresh and energy < 0.12:
		events["die"] = true
		return true

	return false


func _process(dt: float) -> void:
	if _food_glow != null and _food_glow.light_energy > 0.0:
		_food_glow.light_energy = maxf(0.0, _food_glow.light_energy - dt * 1.5)

	var wall_dt: float = dt
	var time_scale: float = 1.0
	if sim != null:
		time_scale = float(sim.time_scale)
		dt *= time_scale
		if dt <= 0.0:
			return  # paused
	# #352: under slow-mo, pose interpolation keeps wall-clock fidelity.
	_pose_wall_dt = wall_dt
	_sim_time_scale = time_scale
	# Off-camera fish still swim. They do not need glows, trails, or extra
	# integration steps the player cannot see.
	var on_cam: bool = sim == null or not sim.has_method("is_creature_visible_to_camera") \
		or sim.is_creature_visible_to_camera(self)
	if is_finite(_spawn_depth_target_y) and not is_inf(_spawn_depth_target_y):
		# Fry begin in the mother's layer, then migrate gently toward their
		# inherited species niche instead of snapping there at birth.
		var depth_rate: float = maxf(0.04, absf(_spawn_depth_target_y - home_y) / 14.0)
		home_y = move_toward(home_y, _spawn_depth_target_y, depth_rate * dt)
		_hover_depth = home_y
		if absf(home_y - _spawn_depth_target_y) < 0.01:
			home_y = _spawn_depth_target_y
			_hover_depth = home_y
			_spawn_depth_target_y = INF

	# Fry dart trail (#190): only escapes and play chases, not every wander burst.
	if on_cam and maturity == MATURITY_FRY and burst_remaining > 0.0 and speed > max_speed * 0.45 \
			and MotionStaging.fry_trail_allowed(self):
		_fry_trail_timer -= dt
		if _fry_trail_timer <= 0.0:
			_fry_trail_timer = 0.065
			_spawn_fry_trail_smear()

	# Bioluminescence sweep — only bioluminescent individuals push the
	# uniform, and we update once a second to keep the cost trivial.
	# The pulse animation runs in-shader (TIME based), so we just set
	# the strength scalar; no per-frame work needed beyond the gate.
	if on_cam and is_bioluminescent:
		_biolum_t += dt
		if _biolum_t > 1.0:
			_biolum_t = 0.0
			var dl: float = SimGate.daylight(sim, 1.0)
			# Strength ramps from 0 (dawn/dusk) to ~1 (midnight). Mute
			# entirely during the day so the fish reads normal then.
			var strength: float = smoothstep(0.32, 0.05, dl)
			if sim != null:
				var dp: float = fposmod(float(sim.day_phase), 1.0)
				strength *= 0.55 + 0.45 * sin(dp * TAU)
				if sim.has_method("_is_saltwater_tank") and sim._is_saltwater_tank():
					var bleach: float = 0.0
					if sim.get("tank_vitals") != null:
						bleach = float(sim.tank_vitals.get("reef_bleach_level", 0.0))
					strength *= (1.0 - bleach) \
						* clampf(float(sim.dissolved_o2) / 0.88, 0.35, 1.0)
			# Light panel master multiplier — 0 hides biolum entirely, >1 over-bright.
			var tc: Node = tank_cfg()
			if tc != null:
				strength *= clampf(float(tc.biolum_multiplier), 0.0, 3.0)
			_biolum_live = strength
			_apply_bioluminescence_uniform(strength)
	else:
		_biolum_live = 0.0
	# Witnessable dream wisp (#22) — faint night glow over sleeping dreamers.
	if on_cam and _asleep and _dreaming and _dream_wisp != "" and sim != null:
		var dl_w: float = SimGate.daylight(sim, 1.0)
		if dl_w < 0.38:
			var wisp: float = 0.14 + 0.11 * absf(sin(_motor_phase * 1.85 + float(get_instance_id() % 23) * 0.07))
			if stress > 0.5:
				wisp *= 1.35
			_apply_bioluminescence_uniform(wisp)
	if on_cam and species == "glowlight" and sim != null:
		var glow_day: float = SimGate.daylight(sim, 1.0)
		if glow_day < 0.4:
			_apply_bioluminescence_uniform(lerpf(0.42, 0.05, glow_day / 0.4))
	if on_cam and float(_replay_glow) > 0.01:
		_replay_glow = maxf(0.0, _replay_glow - dt * 0.25)
		_apply_bioluminescence_uniform(_replay_glow * 0.55)

	if on_cam:
		_update_pheromone_trail()
	# Belly/silver flash: courtship + spawn only — music sync used to drive this
	# every frame via instance custom data and read as the whole fish strobing.
	_belly_flash_cd = maxf(0.0, _belly_flash_cd - dt)
	_school_turn_cd = maxf(0.0, _school_turn_cd - dt)
	if _cleaner_hold > 0.0:
		_cleaner_hold = maxf(0.0, _cleaner_hold - dt)
		speed = minf(speed, 0.05)
	if _school_flash_wait >= 0.0:
		_school_flash_wait -= dt
		if _school_flash_wait <= 0.0:
			_belly_flash = maxf(_belly_flash, 0.5)
			_school_flash_wait = -1.0
	elif _school_turn_cd <= 0.0 and _boids_neighbor_count >= 3 \
			and schooling_strength > 0.4 and absf(_last_yaw_rate) > 1.15:
		var axis: Vector3 = heading.cross(Vector3.UP)
		if axis.length_squared() < 1e-6:
			axis = Vector3.RIGHT
		else:
			axis = axis.normalized()
		var along: float = global_position.dot(axis)
		# About 70 ms per body-length along the turn, so the flash walks the school.
		_school_flash_wait = clampf(fposmod(along, 6.0) * 0.14, 0.0, 0.84)
		_school_turn_cd = 1.6
	if _belly_flash > 0.0:
		_belly_flash = maxf(0.0, _belly_flash - dt * 2.5)
	# Iridescent flank flash when a metallic fish turns broadside to the
	# overhead fixture (#120). Non-metallic schoolers (glassdart / Iwagumi)
	# used to strobe every bank under sunny light — that read as flashing.
	if metallic_scales and velocity.length_squared() > 0.10:
		var flank_up: float = absf(global_transform.basis.x.y)
		if flank_up > 0.76:
			_silver_flash = maxf(_silver_flash, 0.52)
	if _silver_flash > 0.0:
		_silver_flash = maxf(0.0, _silver_flash - dt * 3.5)
	var belly_push: float = clampf(_belly_flash + _silver_flash * 0.45, 0.0, 0.55)
	if on_cam and belly_push > 0.01 and absf(belly_push - _last_belly_flash_push) > 0.03:
		_apply_belly_flash_uniform(belly_push)
		_last_belly_flash_push = belly_push
	elif on_cam and belly_push <= 0.01 and _last_belly_flash_push > 0.01:
		_apply_belly_flash_uniform(0.0)
		_last_belly_flash_push = 0.0
	if on_cam and TopdownMotion.pond_active and sim != null:
		var y_min: float = float(sim.substrate_top_y if sim != null else 0.0) + 0.5
		var y_max: float = _water_surface_y() - 0.4
		var band: float = TopdownMotion.species_depth_band_tint(home_y, y_min, y_max) - 1.0
		_apply_overhead_readability_uniform(band)
	if _mouth_gape > 0.0:
		_mouth_gape = maxf(0.0, _mouth_gape - dt * 5.5)
	_tick_substrate_compaction(dt)
	if sim != null and sim.has_method("spark_calm"):
		var calm: float = sim.spark_calm()
		if calm > 0.2 and _startle_remaining <= 0.0 and burst_remaining <= 0.0:
			velocity *= lerpf(1.0, 0.72, calm)
	if on_cam:
		MakeItThere.tick_fish_body(self, sim, dt)

	# Satiety (#125) fills the belly a little when the fish has just eaten.
	# Gestation bulge lives on its own child node (#141) so fins stay unscaled.
	var full: float = clampf(1.0 - hunger, 0.0, 1.0)
	var satiety_y: float = 1.0 + full * 0.06
	_body_mid_rest_scale = Vector3(1.0 + full * 0.02, satiety_y, 1.0)
	if on_cam and is_livebearer and sex == 1:
		_update_gravid_belly()
	if on_cam and _mouthbrood_progress > 0.0:
		_update_mouthbrood_bulge()

	# Death sequence — drifts sideways, sinks, fades over DEATH_DURATION
	# before the sim_driver actually frees us. Skips the normal motion
	# pipeline so a dying fish doesn't fight the death pose.
	if _dying:
		_animate_death(dt)
		return

	# Substep at high time_scale. With time_scale=16 and a 60-fps render
	# frame, a single naive step gets dt ≈ 0.27 s — long enough that the
	# fish translates past its steering target, the brain inverts the
	# desired velocity next frame, and the fish ping-pongs in place
	# (the "spinning stupidly" bug). Splitting into ≤ 0.05 s sub-steps
	# keeps Euler integration stable while preserving the nominal sim
	# rate. One sub-step at 1× time_scale (the common case) so there's
	# no cost when it doesn't matter.
	if not is_finite(speed):
		speed = 0.0
	# 5× and 10× used to buy stability with more substeps (up to 20). Cap at
	# the 5× count so faster playback does not multiply the motion cost.
	var step_cap: int = 3 if on_cam else 1
	var n_steps: int = clampi(int(ceil(dt / maxf(0.05 / clampf(speed / maxf(max_speed, 0.15), 0.55, 1.6), 0.028))), 1, step_cap)
	var sub_dt: float = dt / float(n_steps)
	var pose_frame: float = FishTiming.pose_dt_for_time_scale(
		dt, _pose_wall_dt, _sim_time_scale)
	for step in n_steps:
		# Integration needs small steps; fin/bank transforms only need the
		# final pose that this rendered frame can actually display.
		_motion_substep(sub_dt, pose_frame if step == n_steps - 1 else 0.0)

	_tick_fauna_body_color(dt)

	# Posture overlays. Layered on top of the bank pivot's natural roll
	# from _motion_substep so the cleaning + sleep poses ride on top of
	# whatever motion lean the fish has earned in this frame.
	_apply_posture_overlays(dt)
	_tick_gill_flush(dt)


# Apply two ambient pose adjustments on top of the bank pivot's
# motion-driven roll: cleaning-station tilt (head-down + flank tilt
# while parked at a cleaner) and night-sleep posture (slow roll + tiny
# twitches for diurnal fish at deep night).
func _apply_posture_overlays(dt: float) -> void:
	if _bank_pivot == null:
		return
	# FISH_ALIVE #641 — torn caudal from fights / wear.
	FishAlive.apply_fin_nicks_visual(self)
	# These set _posture_roll, which _motion_substep adds to the bank (the
	# substep owns rotation.z, so writing it here was erased next frame). The
	# cleaning pitch lives in the substep's pitch targets.
	# Cleaning tilt — the recipient presents flank to the cleaner.
	if _being_cleaned > 0.05:
		var target_roll: float = 0.42 * sign(sin(get_instance_id() * 0.01))
		_posture_roll = lerpf(_posture_roll, target_roll, 1.0 - exp(-dt * 3.0))
		return
	# Sleep posture — a sleeping fish settles into a slight body tilt that
	# deepens with sleep depth, with occasional twitches.
	if _asleep and swim_pattern != "shuffle" and maturity != MATURITY_FRY:
		# Keep the direction stable by deriving it from the instance id, so
		# each sleeper picks a side.
		var side: float = -1.0 if (get_instance_id() % 2 == 0) else 1.0
		var sleep_roll: float = side * 0.22 * clampf(_sleep_depth, 0.0, 1.0)
		_sleep_tilt = lerpf(_sleep_tilt, sleep_roll, 1.0 - exp(-dt * 1.5))
		# Occasional twitch — a small dart that the brain will absorb
		# on the next tick. Real sleeping fish twitch every few minutes.
		_sleep_twitch_t -= dt
		if _sleep_twitch_t <= 0.0:
			_sleep_twitch_t = _behavior_rng().randf_range(8.0, 25.0)
			if energy > 0.2 and burst_remaining <= 0.0:
				burst_remaining = 0.18
				heading_offset += Vector3(
					_behavior_rng().randf_range(-0.4, 0.4), 0.0, _behavior_rng().randf_range(-0.4, 0.4))
	else:
		_sleep_tilt = lerpf(_sleep_tilt, 0.0, 1.0 - exp(-dt * 2.0))
	_posture_roll = lerpf(_posture_roll, _sleep_tilt, 1.0 - exp(-dt * 3.0))


# Pre-stress gill flush. Periodically rolls a chance to play a short
# "gill cough": opercula flare and the jaw snaps (#307 foundation). Triggers
# ONLY when stress is climbing (0.30..0.55) and either O2 is mid-low or
# recent waste is high — an early warning before hide-in-plants.
func _tick_gill_flush(dt: float) -> void:
	# Animate any in-flight flush — even if conditions no longer warrant.
	# Pose application lives in the motion substep (_operculum flare /
	# _mouth_gape); here we only advance the timer and seed the mouth snap.
	if _gill_flush_t > 0.0:
		_gill_flush_t = maxf(0.0, _gill_flush_t - dt)
		if _gill_flush_t > 0.35:
			_mouth_gape = maxf(_mouth_gape, 0.55)
		return
	# Eligibility check at a slow cadence — never per-frame.
	_gill_flush_check -= dt
	if _gill_flush_check > 0.0:
		return
	_gill_flush_check = _behavior_rng().randf_range(2.5, 5.5)
	if sim == null or maturity == MATURITY_FRY:
		return
	# CONTENT BRANCH: when stress is very low and the fish is essentially
	# parked, fire a relaxed gill pulse occasionally. Reads as the fish
	# breathing visibly while at rest — the most universal "alive" tell.
	# Rate is gated so it doesn't fire during active swimming.
	if stress < 0.10 and speed < 0.5 and energy > 0.4:
		if _behavior_rng().randf() < 0.35:
			_gill_flush_t = 0.5
		return
	# Pre-stress window — once stress crosses the hide threshold the
	# flee/hide tiers take over and the cough would be lost in the panic.
	if stress < 0.30 or stress > 0.55:
		return
	# Water-quality cue: mildly low O2 OR rising waste density. Both are
	# proxies for "the water is starting to get unpleasant."
	var o2: float = float(sim.dissolved_o2) if sim.get("dissolved_o2") != null else 0.6
	var waste_load: float = float(sim.waste.size()) / 30.0 if sim.get("waste") != null else 0.0
	if o2 > 0.52 and waste_load < 0.4:
		return
	# Rare — about one cough per ~30s under bad water.
	if _behavior_rng().randf() < 0.5:
		_gill_flush_t = 0.5


# Day/night activity multiplier. 1.0 = nominal speed, <1 = drowsy / asleep
# behavior, >1 = nocturnal alertness. SimDriver.daylight() peaks at 1.0 at
# midday and bottoms at 0.0 at midnight. Bottom-dwellers (shuffle swim
# pattern: corydoras + mudsifter / kuhli loaches) invert the curve because
# real loaches forage at night. Result: at midnight, top-water tetras
# barely cruise while the bottom group is actively shuffling — a tiny
# touch but exactly what makes a tank feel alive 24h.
func _day_activity_mult() -> float:
	if sim == null:
		return 1.0
	var daylight: float = float(sim.daylight())
	# #336: per-species diel curve (crepuscular / nocturnal / diurnal).
	return FishTiming.day_activity(species, daylight, swim_pattern)


# Triggers the death-animation state. Called by SimDriver when a die event
# fires (old age / starvation). Idempotent so multiple die events in the
# same tick don't reset the timer.
func _clear_partner_refs_on_death() -> void:
	if partner != null and is_instance_valid(partner) and partner is Fish:
		var p: Fish = partner as Fish
		if p.partner == self:
			p.partner = null
		if p._mate_id == id:
			p._mate_id = ""
	partner = null
	_mate_id = ""


func start_dying() -> void:
	if _dying:
		return
	FishSocial.on_death(self)
	_clear_partner_refs_on_death()
	_dying = true
	_dying_timer = DEATH_DURATION
	# Stamp wall-clock so the safety net in _animate_death can force-free
	# a fish that's been stuck in dying state for too long (e.g. if
	# _process is getting starved or dt is being suppressed somehow).
	_dying_wall_start_unix = int(Time.get_unix_time_from_system())
	_prepare_farewell_color()
	if fish_name != "":
		var memorial_host: Node = _world_node()
		if memorial_host != null and memorial_host.has_method("place_memorial"):
			memorial_host.place_memorial(fish_name, global_position)
	# Stop all forward motion + steering targets so the brain's last
	# commanded velocity doesn't keep the corpse swimming.
	target_velocity = Vector3.ZERO
	speed = 0.0
	burst_remaining = 0.0
	# A corpse doesn't ripple.
	_update_motion_quiet()


var _farewell_mat: ShaderMaterial = null
var _farewell_color: Color = Color.WHITE


func _prepare_farewell_color() -> void:
	if _bank_pivot == null or _farewell_mat != null:
		return
	var meshes: Array = _bank_pivot.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return
	var mi: MeshInstance3D = meshes[0]
	if not (mi.material_override is ShaderMaterial):
		return
	_farewell_mat = (mi.material_override as ShaderMaterial).duplicate()
	mi.material_override = _farewell_mat
	var alb: Variant = _farewell_mat.get_shader_parameter("albedo")
	_farewell_color = alb if alb is Color else Color(0.62, 0.55, 0.42)


func _fade_farewell_color(progress: float) -> void:
	if _farewell_mat == null:
		_prepare_farewell_color()
	if _farewell_mat == null:
		return
	_farewell_mat.set_shader_parameter("albedo",
		_farewell_color.lerp(Color(0.42, 0.42, 0.46), progress))


# Death pose: tilts onto its side, drifts slowly downward, shrinks toward
# zero, then frees the node. We shrink the bank pivot's scale rather than
# fading alpha because Node3D has no `modulate` (that's a CanvasItem 2D
# property) and the voxel body is dozens of MeshInstance3Ds — touching
# their materials would mean turning transparency on per-voxel for a
# 3-second animation. Scaling reads as "withering" and is one Vector3
# write per frame. Combined with the sink + tilt + final mulm drop, the
# visual story is: tip, drift, dissolve.
func _animate_death(dt: float) -> void:
	# Covers fish reloaded mid-death, which never ran start_dying.
	_update_motion_quiet()
	# Wall-clock safety net — if the fish has been dying for more than
	# DEATH_WALL_CLOCK_MAX seconds of REAL time (independent of sim time
	# scale or dt starvation), force-complete the animation. Catches any
	# scenario where the visual loops because dt never accumulates.
	if _dying_wall_start_unix > 0:
		var elapsed: int = int(Time.get_unix_time_from_system()) - _dying_wall_start_unix
		if elapsed >= DEATH_WALL_CLOCK_MAX:
			_dying_timer = 0.0  # force exit branch below
	# Ensure progress is monotonic even when dt is suspiciously small.
	# This adds a tiny floor so a fish that's been dying for at least a
	# frame always loses a sliver of timer per call.
	var dt_use: float = maxf(dt, 0.001)
	_dying_timer = maxf(0.0, _dying_timer - dt_use)
	var progress: float = clampf(1.0 - (_dying_timer / DEATH_DURATION), 0.0, 1.0)
	_fade_farewell_color(progress)
	# Tilt: rotate onto right flank over the first ~30% of the death
	# duration. Real fish flip belly-up or onto a flank when they die; the
	# bank pivot already exists so we just push its z-rotation to PI/2.
	if _bank_pivot != null:
		var tilt_target: float = PI * 0.5
		var tilt_speed: float = clampf(dt * 1.8, 0.0, 1.0)
		_bank_pivot.rotation.z = lerpf(_bank_pivot.rotation.z, tilt_target, tilt_speed)
		# Reset the live pitch toward zero so the dying pose isn't still
		# nosing down from sift / senescence.
		_bank_pivot.rotation.x = lerpf(_bank_pivot.rotation.x, 0.0, tilt_speed)
		# Shrink toward 0.15× over the death duration. Keeps a faint
		# silhouette through ~70% of the animation, then drops fast at
		# the end so the queue_free is visually motivated.
		var shrink: float = lerpf(1.0, 0.15, progress)
		_bank_pivot.scale = _body_proportions * shrink
	# Sink slowly — real dead fish drop to the substrate as buoyancy fails.
	# #289: rock sideways like a falling leaf on the way down.
	position.y -= 0.18 * dt
	position += FishEaseArcs.dying_rock_offset(self, progress, dt_use)
	# Stop above substrate so the corpse rests on the bottom rather than
	# clipping through it. SimDriver's substrate_top_y is the floor.
	if sim != null and position.y < sim.substrate_top_y + 0.1:
		position.y = sim.substrate_top_y + 0.1
	if sim != null:
		var w: Node = _world_node()
		global_position = SimGate.clamp_xyz_in_tank(w, global_position, 0.24, _body_tank_margin())
	# At the end of the sequence, drop the mulm and remove the node.
	if _dying_timer <= 0.0:
		if sim != null and sim.has_method("_spawn_waste"):
			var kind: int = WasteParticle.KIND_FISH
			sim._spawn_waste(position, 0.4, kind)
		# Mycelium spawn — pale fungal threads grow on the decaying
		# corpse if the cleanup crew doesn't grab the waste fast enough.
		# About 55% of deaths produce a visible patch.
		if sim != null:
			var w_node: Node = _world_node()
			if w_node != null and w_node.has_method("spawn_mycelium_patch"):
				var mc_pos := Vector3(position.x, sim.substrate_top_y + 0.04, position.z)
				w_node.spawn_mycelium_patch(mc_pos)
		queue_free()


# Single physics integration step. Pulled out of _process so we can call it
# multiple times per frame at high time_scale without the integration
# blowing up. Reads target_velocity (set by the brain at 10 Hz), writes
# heading + position + look_at + bank.
func _look_up_for_direction(d: Vector3) -> Vector3:
	if absf(d.normalized().dot(Vector3.UP)) > 0.95:
		return Vector3.FORWARD
	return Vector3.UP


func _reset_facing_from_direction(d: Vector3) -> void:
	if not d.is_finite() or d.length_squared() < 1e-6:
		return
	var dir := d.normalized()
	var up := _look_up_for_direction(dir)
	var new_basis := Basis.looking_at(dir, up)
	if not new_basis.is_finite():
		return
	global_transform = Transform3D(new_basis, global_position)


func _safe_normalize(v: Vector3, fallback: Vector3 = Vector3(0.0, 0.0, -1.0)) -> Vector3:
	if not v.is_finite():
		return _safe_normalize(fallback, Vector3(0.0, 0.0, -1.0))
	if v.length_squared() < 1e-8:
		if fallback.is_finite() and fallback.length_squared() > 1e-8:
			return fallback.normalized()
		return Vector3(0.0, 0.0, -1.0)
	return v.normalized()


func _sanitize_posture_pivot(p: Node3D) -> void:
	if p == null or not is_instance_valid(p):
		return
	if not p.transform.is_finite() or not p.scale.is_finite():
		p.transform = Transform3D.IDENTITY
		return
	p.scale = Vector3(
		clampf(p.scale.x, 0.08, 2.2),
		clampf(p.scale.y, 0.08, 2.2),
		clampf(p.scale.z, 0.08, 2.2))
	var r: Vector3 = p.rotation
	if not r.is_finite():
		p.rotation = Vector3.ZERO
	else:
		p.rotation = Vector3(
			clampf(r.x, -PI * 0.55, PI * 0.55),
			clampf(r.y, -PI, PI),
			clampf(r.z, -PI * 0.65, PI * 0.65))


func _repair_motion_state() -> void:
	if not global_position.is_finite():
		var _safe_y: float = clampf(home_y, 0.5, 8.0) if is_finite(home_y) and not is_inf(home_y) else 2.5
		var _safe_x: float = home_x if is_finite(home_x) and not is_inf(home_x) else 0.0
		var _safe_z: float = home_z if is_finite(home_z) and not is_inf(home_z) else 0.0
		if is_inf(_safe_x) or is_inf(_safe_z) or not is_finite(_safe_x):
			var iid: int = get_instance_id()
			_safe_x = float(iid % 997) / 997.0 * 4.0 - 2.0
			_safe_z = float(iid % 503) / 503.0 * 4.0 - 2.0
		global_position = Vector3(_safe_x, _safe_y, _safe_z)
	if not is_finite(growth_factor) or growth_factor <= 0.0:
		growth_factor = 1.0
	if not scale.is_finite() or scale.x <= 0.0 or scale.y <= 0.0 or scale.z <= 0.0:
		scale = Vector3.ONE * _maturity_scale() * clampf(growth_factor, 0.6, 2.0)
	if not is_finite(_last_yaw):
		_last_yaw = atan2(heading.x, -heading.z) if heading.is_finite() else 0.0
	if not heading.is_finite() or heading.length_squared() < 1e-8:
		heading = Vector3(sin(_last_yaw), 0.0, -cos(_last_yaw))
	if not velocity.is_finite():
		velocity = Vector3.ZERO
	if not is_finite(speed):
		speed = 0.0
	if not transform.is_finite():
		_reset_facing_from_direction(heading)


func _face_direction(d: Vector3) -> void:
	_reset_facing_from_direction(d)


func _breath_amplitude() -> float:
	var breath_load: float = maxf(_breath_load, 0.55)
	var amplitude: float = 0.022 + clampf(breath_load - 1.0, 0.0, 1.0) * 0.045
	# #357: sleep breathing ~60% rate/amp.
	amplitude *= FishTiming.sleep_breath_mult(_asleep)
	if _asleep:
		amplitude *= 0.75  # remaining depth cut after the 0.6 rate factor
	elif speed > max_speed * 0.55:
		amplitude *= 0.28
	# HOLISTIC #093 — suppress whole-body bob at hero distance; opercula carry it.
	var ppu: float = _pose_lod_ppu()
	if ppu < 18.0:
		amplitude *= lerpf(0.35, 1.0, clampf(ppu / 18.0, 0.0, 1.0))
	return amplitude


func _breath_motion_delta(dt: float) -> float:
	# Frame-correct successor to FishAlive.micro_idle_y: preserve that helper's
	# living-breath intent without accumulating an absolute sine every frame.
	if _dying:
		return 0.0
	var previous_phase: float = _breath_phase
	var breath_load: float = maxf(_breath_load, 0.55)
	var breath_rate: float = lerpf(0.7, 1.55, clampf(breath_load - 0.4, 0.0, 1.2))
	breath_rate *= FishTiming.sleep_breath_mult(_asleep)
	if sim != null and sim.get("dissolved_o2") != null:
		# #335: low O₂ speeds the opercula / breath clock.
		breath_rate *= FishTiming.oxygen_opercula_tempo(float(sim.dissolved_o2) - _chem_o2_penalty)
	_breath_phase += dt * breath_rate
	var amplitude: float = _breath_amplitude()
	var next_offset: float = sin(_breath_phase * TAU) * amplitude
	var delta: float = next_offset - _breath_y_offset
	# Legacy/new fish begin with zero stored offset. Use the analytical
	# previous sample so the first frame cannot pop to an arbitrary phase.
	if is_zero_approx(_breath_y_offset) and previous_phase > 0.0:
		delta = FishSpawnSettle.oscillator_delta(
			previous_phase, _breath_phase, amplitude)
	_breath_y_offset = next_offset
	return delta


func _floor_y_here(w: Node) -> float:
	return SimGate.column_surface_y(w, global_position.x, global_position.z, 0.0)


func _motion_velocity_floor(current_speed: float) -> float:
	if _asleep or _dying or motion_freeze_t > 0.05:
		return current_speed
	if current_mode == Mode.REST and swim_pattern == "sit":
		return maxf(current_speed, 0.02)
	var floor_speed: float = 0.04 + (0.03 if swim_pattern == "hover" else 0.0)
	return maxf(current_speed, floor_speed)


# A wall block redirects the path in one step; that is collision, and
# physics keeps it. The body shouldn't snap with it: the visual yaw holds
# where it was and eases into the new heading (_bump_yaw on the bank pivot),
# the bank doesn't read the snap as a turn, and the fish brakes briefly.
func _note_wall_bump(before: Vector3, after: Vector3) -> void:
	_collision_squash = 1.0  # #136: two-frame compress + recoil
	var dyaw: float = wrapf(atan2(after.x, -after.z) - atan2(before.x, -before.z), -PI, PI)
	if absf(dyaw) < 0.02:
		return
	_bump_yaw = clampf(_bump_yaw + dyaw, -PI * 0.75, PI * 0.75)
	_last_yaw = wrapf(_last_yaw + dyaw, -PI, PI)
	_wall_bump_t = WALL_BUMP_S


# One stroke clock (CREATURE_MOTION_700 #49, #13). Thrust reads it, and the
# visible tail is this phase a quarter cycle back (see _motion_substep's pose),
# so each stroke's push lands as the tail sweeps through the midline. The
# beat rate includes effort, glide and mood, all of which come from state the
# sim keeps for every fish, so a culled fish strokes exactly like a drawn one.
var _rest_pose_cache: Dictionary = {}


func _rest_pose() -> Dictionary:
	if _rest_pose_cache.is_empty():
		_rest_pose_cache = MotionPoseLibrary.rest_pose(species)
	return _rest_pose_cache


func _advance_motor_phase(dt: float, target_spd: float = -1.0, flow: Vector3 = Vector3.ZERO) -> void:
	var body_length: float = adult_voxel_scale * 5.5 * body_elongation * maxf(scale.x, 0.1)
	# #354: stress/arousal keep a flutter floor even when patrol speed is
	# damped (cover-holding). Calm floor stays low so a parked fish doesn't
	# thrash like a sprinter; stress still lifts the floor above cruise speed
	# so tense fish read faster in the shared clock.
	var floor_frac: float = 0.07 + stress * 0.28 + arousal * 0.12
	if swim_pattern in ["hover", "sit"] or _bout_kind == 1:  # BOUT_HOVER
		floor_frac = maxf(floor_frac, 0.09)
	var beat_u: float = maxf(speed, max_speed * floor_frac)
	var rate: float = Hydrodynamics.locomotion_tailbeat_rate(beat_u, body_length, locomotion_type) \
		* _wag_freq_jitter * _tempo_personality * _beat_rate_mult(target_spd, flow)
	_motor_phase = Hydrodynamics.advance_phase(_motor_phase, rate, dt, TAU * 100.0)
	_last_motor_rate = rate


func _jet_flutter() -> float:
	var host: Node = _world_node()
	if host == null or not host.has_method("outflow_point"):
		return 1.0
	var outlet: Vector3 = host.call("outflow_point")
	if outlet.x > 100.0:
		return 1.0
	var dx: float = global_position.x - outlet.x
	var dz: float = global_position.z - outlet.z
	if dx * dx + dz * dz > 1.6:
		return 1.0
	if speed > max_speed * 0.55:
		return 1.0
	return 1.7


func _beat_rate_mult(target_spd: float, flow: Vector3) -> float:
	var mult: float = _beat_mood_mult * _jet_flutter()
	if _courtship_flare:
		mult *= 1.0 + _courtship_intensity * 0.5
	if target_spd >= 0.0:
		mult *= Hydrodynamics.effort_beat_mult(speed, target_spd, max_speed, flow, heading)
	if swim_pattern in ["cruise", "hover", "meander"] and speed < max_speed * 0.45:
		mult *= lerpf(1.0, 0.2, _motion_glide_bias)
	# #334 / #335: temperature + oxygen swim tempo.
	if sim != null:
		var warmth: float = 0.55
		if sim.has_method("tank_warmth_sample"):
			warmth = float(sim._tank_warmth_sample())
		elif sim.get("care_stats") is Dictionary:
			warmth = float((sim.care_stats as Dictionary).get("effective_warmth", warmth))
		mult *= FishTiming.temperature_tempo(warmth)
		if sim.get("dissolved_o2") != null:
			mult *= FishTiming.oxygen_swim_tempo(float(sim.dissolved_o2) - _chem_o2_penalty)
	mult *= FishTiming.life_stage_amp_mult(maturity)
	return mult


# Mood and arousal quicken or slow the beat (#26 / #354 / #355).
func _compute_beat_mood_mult() -> float:
	var m: float = FishTiming.mood_tempo(stress, spooked, mood, hunger, arousal)
	if not personality.is_empty():
		m -= float(personality.get("calm", 0.5)) * 0.12 - 0.06
	m += float(FishMind.animation_modifiers(self).get("wag_freq", 0.0))
	return clampf(m, 0.55, 1.75)


func _motion_substep(dt: float, pose_dt: float = -1.0) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	if not is_finite(speed):
		speed = 0.0
	if not is_finite(_last_yaw):
		_last_yaw = atan2(heading.x, -heading.z) if heading.is_finite() else 0.0
	if not is_finite(growth_factor) or growth_factor <= 0.0:
		growth_factor = 1.0
	if not scale.is_finite() or scale.x <= 0.0 or scale.y <= 0.0 or scale.z <= 0.0:
		scale = Vector3.ONE * _maturity_scale() * growth_factor
	if not heading.is_finite() or heading.length_squared() < 0.0001:
		heading = Vector3(sin(_last_yaw), 0.0, -cos(_last_yaw))
	if not global_position.is_finite():
		var _sy: float = clampf(home_y, 0.5, 8.0) if is_finite(home_y) else 2.5
		global_position = Vector3(
			home_x if is_finite(home_x) else 0.0, _sy,
			home_z if is_finite(home_z) else 0.0)
	var music_mm: Dictionary = _music_mods()
	var eff_accel: float = linear_accel * float(music_mm.get("accel", 1.0))
	var eff_turn: float = max_turn_rate * float(music_mm.get("turn", 1.0)) * _hesitation_turn_mult
	if _hesitation_turn_mult < 1.0:
		_hesitation_turn_mult = minf(1.0, _hesitation_turn_mult + dt * 0.25)
	var settle_factor: float = 1.0
	if _spawn_settle_remaining > 0.0:
		_spawn_settle_remaining = maxf(0.0, _spawn_settle_remaining - dt)
		settle_factor = FishSpawnSettle.factor(
			_spawn_settle_remaining, _spawn_settle_duration)
		eff_accel *= lerpf(0.28, 1.0, settle_factor)
		eff_turn *= lerpf(0.35, 1.0, settle_factor)
	# Decompose the brain's target into a desired direction + desired speed.
	# Sifting fish (cory mid-graze) almost stop while the timer is active.
	var target_dir: Vector3 = heading
	var target_spd: float = 0.0
	if target_velocity.length_squared() > 0.0001:
		target_spd = target_velocity.length()
		target_dir = target_velocity.normalized()
	if _sift_timer > 0.0:
		target_spd *= 0.15
	# Senescent fish swim noticeably slower - tired old animals drift
	# instead of darting. Stress also damps speed (chronically distressed
	# fish move less, hold still in cover).
	if maturity == MATURITY_SENESCENT:
		target_spd *= 0.4
	elif stress > 0.6:
		target_spd *= 0.75
	# Day/night activity modulation. Diurnal species (tetras, bettas, etc.)
	# slow at night to half-speed; bottom-dwellers with the shuffle swim
	# pattern (cory, mudsifter) are nocturnal in real tanks and become
	# noticeably MORE active when the lights go down. Subtle by design —
	# the tank should never feel frozen, even at deep midnight.
	target_spd *= _day_activity_mult()
	if float(music_mm.get("dance_freeze", 0.0)) > 0.55:
		target_spd *= 0.08
	elif float(music_mm.get("bow", 0.0)) > 0.12:
		target_spd *= lerpf(1.0, 0.42, float(music_mm.get("bow", 0.0)))
	# Rest debt (#84): a sleep-deprived fish moves sluggishly through the day.
	if _rest_debt > 0.05:
		target_spd *= 1.0 - clampf(_rest_debt, 0.0, 1.0) * 0.25
	if settle_factor < 1.0:
		target_spd *= lerpf(0.32, 1.0, settle_factor)
	# Enrichment vs boredom (#85): a barren tank is dull — fish drift listlessly;
	# a complex, well-planted tank keeps them lively and exploring.
	if sim != null:
		var enrich: float = clampf(float(sim.total_plant_biomass) / 300.0, 0.0, 1.0)
		target_spd *= lerpf(0.85, 1.0, enrich)
	# FISH LIFE bouts: each fish's own cruise pace / hover / dart schedule, so
	# neighbours stop changing speed in lockstep. Hunger/hypoxia/escape/breeding
	# soft-abort decorative bouts inside FishLifeBouts (Holistic #082).
	var bout_ok: bool = settle_factor >= 1.0 and burst_remaining <= 0.0 \
		and _sift_timer <= 0.0 and partner == null and _lb_target == null \
		and _peck_state == 0 \
		and (current_mode == Mode.CRUISE or current_mode == Mode.FORAGE)
	target_spd = _FishLifeBouts.bout_speed(self, target_spd, dt, bout_ok,
		SimGate.daylight(sim, 1.0) if sim != null else 1.0)
	if _FishLifeBouts.is_darting(self):
		eff_accel *= 4.0
		target_dir = target_dir.rotated(Vector3.UP, _bout_yaw * 0.5)
	_motion_target_spd = target_spd
	if not is_finite(target_spd):
		target_spd = 0.0
		_motion_target_spd = 0.0

	motion_freeze_t = maxf(0.0, motion_freeze_t - dt)
	motion_stamina = clampf(motion_stamina + dt * (0.04 if burst_remaining <= 0.0 else 0.012), 0.0, 1.0)
	if motion_freeze_t > 0.02 and _MotionWaveScript.uses_wave(self):
		target_spd *= lerpf(0.08, 0.35, motion_freeze_t / 0.35)
	if motion_stamina < 0.35:
		target_spd *= lerpf(0.55, 1.0, motion_stamina / 0.35)

	var body_m: float = _body_tank_margin()
	if _hydro_profile.is_empty():
		_refresh_hydro_profile()
	var full_hydro: bool = Hydrodynamics.use_full_physics(sim, self)
	var flow_vel: Vector3 = Vector3.ZERO
	var w_h: Node = _world_node()
	if w_h != null:
		flow_vel = SimGate.sample_flow(w_h, global_position)
		if not flow_vel.is_finite():
			flow_vel = Vector3.ZERO
	# #387: crab into a cross-current (heading turns into flow; track can lag).
	if flow_vel.length_squared() > 0.0004 and heading.length_squared() > 1e-6:
		heading = FishPhase2Pose.crab_heading_bias(heading, flow_vel)
	# How much of that current moves this fish (boundary layer, resting on
	# the bed); the swim target below and the carry after the move both use it.
	var bed_h: float = global_position.y - _floor_y_here(w_h)
	var on_bed: bool = swim_pattern == "sit" and current_mode == Mode.REST and bed_h < 0.35
	var carry_raw: float = Hydrodynamics.carry_share(bed_h, on_bed) if full_hydro else 0.0
	# #268: ease into current carry over ~0.5 s so drift doesn't start abruptly.
	var carry_w: float = FishEaseArcs.carry_blend(self, carry_raw, dt) if FishEaseArcs.enabled else carry_raw
	var carried_flow: Vector3 = flow_vel * carry_w if full_hydro else Vector3.ZERO
	var margin: float = 0.22
	var body_r: float = body_m * 0.55

	# Never steer toward the glass — strip outward velocity before turning.
	var constrained: Vector3 = _constrain_velocity_to_tank(target_dir * target_spd)
	if constrained.length_squared() > 1e-6:
		target_dir = constrained.normalized()
		target_spd = constrained.length()
	# Non-surface species resist slow upward creep above their home band.
	if _aerial_timer <= 0.0 and mouth_orientation > -1:
		var o2_ok: bool = sim == null or float(sim.dissolved_o2) >= SURFACE_GULP_O2
		if o2_ok and position.y > home_y + home_y_radius * 1.25 and target_dir.y > 0.12:
			var capped: Vector3 = Vector3(target_dir.x, target_dir.y * 0.3, target_dir.z)
			if capped.length_squared() > 1e-6:
				target_dir = capped.normalized()
				target_spd *= 0.92
	# Surface-pin release. Without this, fish that drift up to the meniscus
	# (e.g. mid-cruise wobble + lateral collision-slide along the ceiling)
	# get stuck swimming sideways at the surface because movement follows
	# heading, which turns slowly, while upward cruise bias keeps fighting
	# the ceiling. Snap heading + target_dir downward so the fish actually
	# leaves the meniscus this tick.
	if _surface_pin_release_active():
		target_dir = _heading_away_from_meniscus(target_dir)
		target_spd = maxf(target_spd, max_speed * 0.55)
		heading = target_dir
	# Everything above is where the fish wants to go over the GROUND. It swims
	# through the WATER, so subtract what the water is doing: to hold station
	# in a current it faces into it and swims at the current's speed.
	if carried_flow.length_squared() > 1e-6:
		var swim_v: Vector3 = Hydrodynamics.water_relative_target(
			target_dir * target_spd, carried_flow, max_speed)
		if swim_v.length_squared() > 1e-6:
			target_dir = swim_v.normalized()
			target_spd = swim_v.length()

	eff_turn *= Hydrodynamics.turn_rate_scale(speed, max_speed, _hydro_profile)
	eff_turn *= TopdownMotion.turn_rate_at_speed(speed, max_speed)
	eff_turn *= _MotionWaveScript.agitation_turn_boost(motion_agitation)
	# Holistic #083: larger bodies turn in broader arcs; fry stay nimble.
	eff_turn *= FishLocomotion.body_speed_turn_scale(body_m, speed, max_speed)
	if maturity == MATURITY_SENESCENT:
		eff_turn *= 0.78
	elif maturity == MATURITY_FRY:
		eff_turn *= 1.12
	# #275: single turn-radius law caps yaw by body length × speed.
	if FishEaseArcs.enabled:
		eff_turn = minf(eff_turn, FishEaseArcs.max_yaw_from_radius(self, speed))
	var min_turn_r: float = lerpf(0.35, 2.6, clampf(speed / maxf(max_speed, 0.12), 0.0, 1.0))
	eff_turn = minf(eff_turn, min_turn_r * max_turn_rate)
	if TopdownMotion.pond_active or bool(music_mm.get("overhead_view", false)):
		var psig: TopdownMotion.PathSignature = TopdownMotion.plan_path_signature(
			locomotion_type, swim_pattern)
		eff_turn *= psig.turn_mult
	eff_turn *= clampf(1.0 - speed / maxf(max_speed, 0.15) * 0.42, 0.48, 1.0)
	if full_hydro:
		eff_turn *= Hydrodynamics.added_mass_turn_scale(speed, max_speed, _hydro_profile)

	# ---- Rotate heading toward target_dir, bounded by max_turn_rate ----
	var bnd: Dictionary = _lateral_boundary_context(global_position, body_m, target_dir)
	var clearance: float = float(bnd.get("clearance", 99.0))
	var repel_dist: float = body_m * 2.4 + 0.45
	var wall_t: float = 1.0 - clampf(clearance / repel_dist, 0.0, 1.0)
	# #285 / #286: early perimeter arcs + glass-parallel approaches.
	# Helpers no-op when clearance is large, so open-water cruise stays clean.
	if FishEaseArcs.enabled and clearance < body_m * 4.5 + 1.2:
		var wall_in: Vector3 = bnd.get("inward", Vector3.ZERO) as Vector3
		if wall_in.length_squared() > 1e-6:
			var corner: Vector3 = FishEaseArcs.corner_arc_steer(self, wall_in, clearance, body_m)
			var glass: Vector3 = FishEaseArcs.glass_parallel_steer(self, wall_in, clearance, body_m)
			var wall_steer: Vector3 = corner + glass
			if wall_steer.length_squared() > 1e-6:
				var blended: Vector3 = target_dir * target_spd + wall_steer
				if blended.length_squared() > 1e-6:
					target_dir = blended.normalized()
					target_spd = minf(blended.length(), max_speed)
	var angle: float = heading.angle_to(target_dir)
	if angle > 0.0005:
		var axis: Vector3 = heading.cross(target_dir)
		if axis.length_squared() < 1e-6:
			axis = Vector3.UP
		axis = axis.normalized()
		var turn_boost: float = lerpf(1.0, 1.14, wall_t * wall_t)
		var max_step: float = eff_turn * turn_boost * dt * FishLocomotion.steering_axis_gain(axis)
		# UP is the yaw axis; horizontal axis components produce pitch.
		# Damp pitch without weakening yaw or amplifying diagonal climbs.
		axis = FishLocomotion.steering_axis(axis)
		# Turn inertia (FishLifeBouts): the yaw rate ramps, it does not snap.
		# Body + speed gate the floor so near-zero speed cannot spin in place.
		var spd_frac: float = clampf(speed / maxf(max_speed, 0.12), 0.0, 1.0)
		var turn: float = _FishLifeBouts.inertial_turn(
			self, angle, max_step, dt, wall_t, spd_frac, body_m, axis)
		heading = _safe_normalize(heading.rotated(axis, turn), heading)
		# Defensive NaN guard: if axis was degenerate in a way the checks
		# above missed, the rotation can leak NaN into heading. Restore from
		# _last_yaw so the fish doesn't enter a spin-forever orientation
		# (look_at(NaN) silently corrupts the transform basis).
		if not heading.is_finite() or heading.length_squared() < 0.5:
			heading = Vector3(sin(_last_yaw), 0.0, -cos(_last_yaw))
	else:
		# #256: limit angular deceleration so aligned fish don't shed yaw in one frame.
		if FishEaseArcs.enabled:
			_turn_rate_state = FishEaseArcs.limit_yaw_decel(
				_turn_rate_state, 0.0, eff_turn * 2.2, dt)
		else:
			_turn_rate_state = move_toward(_turn_rate_state, 0.0, eff_turn * 4.0 * dt)
	# Limit pitch for mid-water cruisers — real fish rarely climb/dive steeply.
	# Music sync loosens this so groove-driven swoops read vertically.
	if _sift_timer <= 0.0 and mouth_orientation != 1 and swim_pattern != "dart":
		var flat: Vector3 = Vector3(heading.x, 0.0, heading.z)
		if flat.length_squared() > 0.04:
			var max_pitch: float = 0.40 if mouth_orientation == 0 else 0.52
			var vert_lift: float = float(music_mm.get("vertical", 0.0))
			if vert_lift > 0.12:
				max_pitch = lerpf(max_pitch, 0.78, vert_lift)
			if absf(heading.y) > max_pitch:
				heading = Vector3(flat.x, signf(heading.y) * max_pitch, flat.z).normalized()

	_advance_motor_phase(dt, target_spd, flow_vel)
	# #349: drafting neighbours pull partly into phase (not lockstep).
	if w_h != null and w_h.has_method("draft_in_wake") and schooling_strength > 0.35:
		var draft_ph: float = float(w_h.draft_in_wake(global_position, heading))
		if draft_ph > 0.08:
			var neigh_phase: float = _nearest_conspecific_motor_phase()
			if neigh_phase >= 0.0:
				_motor_phase = FishTiming.school_phase_pull(
					_motor_phase, neigh_phase, draft_ph, schooling_strength)
	# Modulate the requested pace, not the integrated speed every substep.
	# Repeated speed multiplication made fast-forward fish lose momentum.
	if burst_remaining <= 0.0:
		target_spd *= TopdownMotion.burst_glide_speed_mult(_motor_phase, swim_pattern)
	if _MotionWaveScript.uses_wave(self) and absf(_last_yaw_rate) > 0.45:
		target_spd *= 1.0 + clampf(absf(_last_yaw_rate) * 0.06, 0.0, 0.1)
	target_spd *= lerpf(1.0, 0.68, smoothstep(0.15, 0.9, wall_t))
	# #351: above 4×, request a calmer pace so trajectories smooth in time-lapse.
	var ts_now: float = _sim_time_scale
	if ts_now > 4.0:
		target_spd *= lerpf(1.0, 0.55, clampf((ts_now - 4.0) / 8.0, 0.0, 1.0))
	_motion_target_spd = target_spd
	# ---- Hydrodynamic speed: stroke thrust + quadratic drag + coast (#1–11) ----
	var drag_k: float = Hydrodynamics.drag_coeff(body_m, _hydro_profile)
	var stroke_push: float = 0.0
	var pec_push: float = 0.0
	if full_hydro:
		stroke_push = Hydrodynamics.stroke_thrust(
			_motor_phase, _hydro_profile, speed, target_spd, max_speed) * 1.22
		pec_push = Hydrodynamics.pec_thrust(_motor_phase, _hydro_profile, speed, target_spd)
		if w_h != null and w_h.has_method("draft_in_wake"):
			var draft: float = w_h.draft_in_wake(global_position, heading)
			stroke_push *= 1.0 - draft * 0.38
		# #255: early burst frames get an impulse so peak arrives in ~2–4 beats.
		stroke_push = FishEaseArcs.explosive_burst_thrust(self, stroke_push)
	var coasting: bool = burst_remaining <= 0.0 and target_spd < speed * 0.82
	# #254: when clearly slowing (not just cruise ripple), lean on quadratic drag.
	if FishEaseArcs.enabled and coasting and target_spd < speed * 0.55:
		drag_k *= 1.25
	if full_hydro:
		speed = Hydrodynamics.integrate_speed(
			speed, target_spd, stroke_push + pec_push, drag_k, eff_accel, dt, coasting)
	else:
		speed = move_toward(speed, target_spd, eff_accel * dt * 0.7)
	# #257: hovering fish keep a tiny eased drift (moving hold).
	if FishEaseArcs.enabled and burst_remaining <= 0.0 \
			and target_spd < max_speed * 0.18 and speed < max_speed * 0.18:
		var hover_d: Vector3 = FishEaseArcs.hover_drift(self, dt)
		if hover_d.length_squared() > 1e-8:
			global_position += hover_d * dt
	# #109: cruise is never a dead flat — a tiny stroke ripple keeps accel alive
	# between rests so the speed curve always has texture. Scaled by dt so
	# 60 Hz and 120 Hz land the same path (#72 / smoke_motion_phase1).
	if speed > 0.1 and absf(speed - target_spd) < maxf(max_speed * 0.08, 0.05):
		speed += sin(_motor_phase) * max_speed * 0.55 * dt
	FishPhase2Pose.apply_anti_skate(self, dt)
	# Keep living motion above zero, but ramp that floor during startup.
	if settle_factor < 1.0:
		speed = maxf(speed, _motion_velocity_floor(0.0) * settle_factor)
	else:
		speed = _motion_velocity_floor(speed)
	if burst_remaining > _prev_burst_snap + 0.08 and swim_pattern == "sit":
		global_position -= heading * 0.045 * _body_tank_margin()
	# FISH_ALIVE #881 — dart answers with ripple/plant wake.
	if burst_remaining > _prev_burst_snap + 0.12:
		FishAlive.world_answer(self, "dart")
	_prev_burst_snap = burst_remaining
	_brake_pose = Hydrodynamics.brake_pose_amount(speed, target_spd)
	# #274: brake pose starts before the wall steering push (legibility first).
	if FishEaseArcs.enabled:
		_brake_pose = maxf(_brake_pose, wall_t * wall_t * 0.55)
	if _wall_bump_t > 0.0:
		_wall_bump_t = maxf(0.0, _wall_bump_t - dt)
		_brake_pose = maxf(_brake_pose, _wall_bump_t / WALL_BUMP_S * 0.8)
	_station_keep = Hydrodynamics.station_keep_pec(
		_swim_phase, flow_vel.length(), target_spd)
	if full_hydro:
		if settle_factor < 1.0:
			# Intro: pin hydro hover to the current depth and skip the spring.
			# Breath still fades in below; established fish are unchanged.
			_hover_depth = global_position.y
			_buoy_bob_t += dt * 0.55
		else:
			# #378: bottom fish sink when not thrusting.
			FishPhase2Pose.apply_bottom_contact(self, dt, _world_node())
			var sink_boost: float = FishPhase2Pose.bottom_sink_boost(self)
			var buoy_prof: Dictionary = _hydro_profile
			if sink_boost > 0.0:
				if _buoy_prof_scratch.is_empty():
					_buoy_prof_scratch = _hydro_profile.duplicate()
				else:
					for k in _hydro_profile:
						_buoy_prof_scratch[k] = _hydro_profile[k]
				_buoy_prof_scratch["buoyancy"] = float(_hydro_profile.get("buoyancy", 1.0)) * (1.0 - sink_boost * 0.55)
				buoy_prof = _buoy_prof_scratch
			# #259: ease into hover-depth changes (bettas keep a slight bounce).
			var buoy_hover: float = FishEaseArcs.ease_hover_depth(self, _hover_depth, dt)
			var buoy: Dictionary = Hydrodynamics.buoyancy_step(
				global_position.y, buoy_hover, speed, target_spd, dt, _buoy_bob_t, buoy_prof)
			var y_delta: float = float(buoy.get("y_delta", 0.0))
			if is_finite(y_delta):
				global_position.y += y_delta
			_buoy_bob_t = float(buoy.get("bob_t", _buoy_bob_t))
			# #271: bottom sitters glide onto the bed.
			if (swim_pattern == "sit" or swim_pattern == "shuffle") and target_spd < max_speed * 0.25:
				var floor_y: float = _floor_y_here(_world_node())
				global_position.y = FishEaseArcs.bottom_land_y(self, floor_y, dt)

	# Integrate the oscillator's change, not its absolute sine sample. Adding
	# the absolute amplitude each frame caused severe FPS-dependent Y drift.
	# #316: wire breath_hover_offset (always-on bob via FishAlive.micro_idle_y).
	var breath_y: float = FishSparkBehavior.breath_hover_offset(self, dt)
	if is_finite(breath_y):
		global_position.y += breath_y * settle_factor

	# ---- Move only as far as the tank allows (never swim into glass) ----
	var gp: Vector3 = global_position
	var move_dir: Vector3 = heading
	if move_dir.length_squared() < 1e-6:
		move_dir = target_dir
	# Belt-and-suspenders: if still pinned at the meniscus, don't let a
	# horizontal heading keep skidding along the ceiling.
	if _surface_pin_release_active() and move_dir.y > -0.15:
		move_dir = _heading_away_from_meniscus(move_dir)
		heading = move_dir
		speed = maxf(speed, max_speed * 0.45)
	if move_dir.length_squared() > 1e-6:
		move_dir = _safe_normalize(move_dir, heading)
		var want_len: float = speed * dt
		if not is_finite(want_len) or want_len <= 0.0:
			want_len = 0.0
		var allowed: float = _max_inside_travel(gp, move_dir, want_len, margin, body_r)
		if not is_finite(allowed) or allowed < 0.0:
			allowed = 0.0
		if allowed < want_len * 0.92:
			var inward: Vector3 = bnd.get("inward", Vector3.ZERO)
			inward.y = 0.0
			# Lateral escape only handled above; also catch the ceiling so fish
			# don't get pinned motionless when pressing against the water surface.
			if inward.length_squared() < 1e-6:
				var vb: Dictionary = _vertical_boundary_context(global_position)
				if bool(vb.get("active", false)) and float(vb.get("clearance", 99.0)) < 0.35:
					inward = vb.get("inward", Vector3.ZERO)
			if inward.length_squared() > 1e-6:
				inward = _safe_normalize(inward, Vector3.UP)
			if inward.length_squared() > 1e-6:
				var outward: Vector3 = -inward
				var out_comp: float = move_dir.dot(outward)
				if out_comp > 0.05:
					var bounced: Vector3 = _reflect_heading_at_wall(move_dir, inward)
					var pre_bump: Vector3 = move_dir
					move_dir = _safe_normalize(heading.lerp(bounced, 0.62), bounced)
					allowed = _max_inside_travel(gp, move_dir, want_len, margin, body_r)
					if not is_finite(allowed) or allowed < 0.0:
						allowed = 0.0
					_note_wall_bump(pre_bump, move_dir)
		global_position = gp + move_dir * allowed
		if not global_position.is_finite():
			var w_fix := _world_node()
			global_position = SimGate.clamp_xyz_in_tank(w_fix, gp, margin, body_r)
		speed = allowed / maxf(dt, 1e-5) if allowed > 0.0 else 0.0
		if not is_finite(speed):
			speed = 0.0
		heading = move_dir
	# The water carries the fish. Same wall clamp as the swim move, so a
	# current can press a fish against the glass but never through it. Speed
	# and heading stay water-relative: that is what the fins are doing.
	if carried_flow.length_squared() > 1e-6:
		var carry_len: float = carried_flow.length() * dt
		var carry_dir: Vector3 = carried_flow / carried_flow.length()
		var carry_ok: float = _max_inside_travel(global_position, carry_dir, carry_len,
			margin, body_r)
		if is_finite(carry_ok) and carry_ok > 0.0:
			global_position += carry_dir * carry_ok
	velocity = move_dir * speed if move_dir.length_squared() > 1e-6 else Vector3.ZERO
	# Sideslip in sharp turns (#386): body drifts slightly outward of the arc.
	if absf(_last_yaw_rate) > 0.55 and speed > 0.15 and heading.length_squared() > 1e-6:
		var right: Vector3 = Vector3(heading.z, 0.0, -heading.x)
		if right.length_squared() > 1e-6:
			right = right.normalized()
			var slip: float = -signf(_last_yaw_rate) * absf(_last_yaw_rate) * speed * 0.018 * dt
			var slip_ok: float = _max_inside_travel(global_position, right * signf(slip),
				absf(slip), margin, body_r)
			if is_finite(slip_ok) and slip_ok > 0.0:
				global_position += right * signf(slip) * slip_ok
	if full_hydro and speed > 0.1 and w_h != null:
		if _biolum_live > 0.02 and w_h.has_method("stamp_pigment"):
			_biolum_wake_t -= dt
			if _biolum_wake_t <= 0.0:
				_biolum_wake_t = 0.4
				w_h.stamp_pigment(global_position, 0.22, Color(0.78, 0.86, 0.72), -0.14)
		if (current_mode == Mode.COURT or _courtship_flare) and w_h.has_method("stamp_pigment"):
			_pigment_bloom_t -= dt
			if _pigment_bloom_t <= 0.0:
				_pigment_bloom_t = 1.0
				w_h.stamp_pigment(global_position, 0.28 * 3.0, accent_color, 0.2)
		if w_h.has_method("stamp_pigment") and speed > max_speed * 0.3:
			_pigment_stamp_t -= dt
			if _pigment_stamp_t <= 0.0:
				var darting := burst_remaining > 0.0 or _startle_remaining > 0.0
				if darting:
					_pigment_stamp_t = 0.2
				elif swim_pattern == "school" or swim_pattern == "shoal":
					_pigment_stamp_t = 1.2
				else:
					_pigment_stamp_t = 0.5
				var ink := base_color
				if energy < 0.4:
					ink = Color(0.45, 0.52, 0.42)
				elif fin_length_factor > 1.3 and _tail_color_set:
					ink = tail_color
				if darting:
					var back := heading
					if back.length_squared() < 0.000001:
						back = move_dir
					if back.length_squared() > 0.000001:
						back = back.normalized()
					else:
						back = Vector3(0.0, 0.0, 1.0)
					w_h.stamp_pigment(global_position, 0.28, ink, 0.15)
					w_h.stamp_pigment(global_position - back * 0.4, 0.22, ink, 0.15)
					w_h.stamp_pigment(global_position - back * 0.8, 0.16, ink, 0.15)
				else:
					w_h.stamp_pigment(global_position, 0.28, ink, 0.05)
		if w_h.has_method("deposit_wake"):
			w_h.deposit_wake(global_position, move_dir * speed, body_m)
		if w_h.has_method("aerator_column") and w_h.has_method("deposit_flow_burst") \
				and speed > max_speed * 0.35:
			_column_scatter_t -= dt
			if _column_scatter_t <= 0.0:
				var column: Vector3 = w_h.call("aerator_column")
				var aside := Vector2(global_position.x - column.x, global_position.z - column.z)
				if column.x < 100.0 and aside.length_squared() < 0.9 and global_position.y > column.y:
					_column_scatter_t = 0.18
					var kick: Vector3 = Vector3(aside.x, 0.15, aside.y)
					if kick.length_squared() < 0.01:
						kick = Vector3(heading.z, 0.15, -heading.x)
					w_h.deposit_flow_burst(global_position, kick.normalized(), 0.9)
		if w_h.has_method("spawn_surface_wake"):
			var surf_h: float = float(w_h.get("WATER_HEIGHT")) if w_h.get("WATER_HEIGHT") != null else 6.5
			if global_position.y > surf_h - 0.38:
				_surface_wake_t -= dt
				var trail: float = _music_trail_ghost
				if trail > 0.12:
					_surface_wake_t -= dt * 1.8
				if _surface_wake_t <= 0.0:
					var wake_i: float = TopdownMotion.wake_intensity(speed, _last_yaw_rate, absf(_last_yaw_rate) > 0.8)
					if trail > 0.12:
						wake_i = maxf(wake_i, 0.45 + trail * 0.95)
					if w_h.has_method("spawn_surface_wake_ex"):
						w_h.spawn_surface_wake_ex(global_position, speed, _last_yaw_rate, heading)
					else:
						w_h.spawn_surface_wake(global_position, speed * wake_i)
					if trail > 0.12 and w_h.has_method("spawn_burst_ripple"):
						w_h.spawn_burst_ripple(global_position, 0.42 + trail * 0.75)
					_surface_wake_t = TopdownMotion.dance_trail_wake_interval(trail) \
						if trail > 0.12 else lerpf(0.38, 0.14, clampf(speed / maxf(max_speed, 0.1), 0.0, 1.0))
				if is_bioluminescent and sim != null:
					_biolum_wake_t -= dt
					var bg: float = TopdownMotion.biolum_wake_gain(float(sim.daylight()), true)
					if bg > 0.15 and _biolum_wake_t <= 0.0 and w_h.has_method("spawn_burst_ripple"):
						w_h.spawn_burst_ripple(global_position, 0.32 + bg * 0.55)
						_biolum_wake_t = lerpf(0.55, 0.22, bg)
	if velocity.y > 0.12 and _belly_flash_cd <= 0.0 and _courtship_sync:
		_belly_flash = maxf(_belly_flash, 0.42)
		_belly_flash_cd = 0.22

	# ---- Face the heading. look_at points local -Z at the target. Body is
	# built so its forward = -Z, so the fish faces its motion correctly.
	# We only re-orient when the fish has meaningful forward speed; when
	# nearly stopped the brain may flip target_velocity direction frame-to-
	# frame and look_at would snap the fish around (read as "spinning"). ----
	#
	# Belt-and-suspenders: guard position + basis here. A non-finite position
	# produces a non-finite look_at target even with a valid heading, and
	# look_at with a NaN target silently corrupts the Transform3D basis,
	# which then propagates to every child MultiMeshInstance3D and floods the
	# console with "instance_set_transform: !v.is_finite()" errors. Checking
	# only global_position misses a corrupted basis that still has a finite
	# origin — children keep spamming until the basis is rebuilt.
	if not global_position.is_finite() or not transform.is_finite() or not scale.is_finite():
		if not _motion_transform_warned:
			_motion_transform_warned = true
			push_warning("[Fish] non-finite motion transform detected; recovering from last yaw.")
		_repair_motion_state()
	if speed > 0.04 and heading.length_squared() > 0.0001:
		_face_direction(heading)

	if pose_dt == 0.0:
		var substep_yaw: float = atan2(heading.x, -heading.z)
		_last_yaw_rate = wrapf(substep_yaw - _last_yaw, -PI, PI) / maxf(dt, 0.0001)
		_last_yaw = substep_yaw
		return
	_update_motion_pose(dt, pose_dt, flow_vel, settle_factor, wall_t)



func _update_motion_pose(dt: float, pose_dt: float, flow_vel: Vector3,
		settle_factor: float, wall_t: float) -> void:
	var cam_vis: bool = sim == null or not sim.has_method("is_creature_visible_to_camera") \
		or sim.is_creature_visible_to_camera(self)
	# #273: seed/blend body pose when entering the frustum so it doesn't pop.
	var frustum_w: float = 1.0 if cam_vis else 0.0
	if FishEaseArcs.enabled:
		frustum_w = FishEaseArcs.frustum_enter_blend(self, cam_vis, dt)
	var do_body_anim: bool = cam_vis or frustum_w > 0.05
	var mm: Dictionary = _music_mods() if do_body_anim else {}

	# ---- Banking into yaw turns ----
	# Compute the world-space yaw of the heading on the XZ plane. The change
	# in yaw between frames is the yaw rate; bank angle is proportional to it.
	var current_yaw: float = atan2(heading.x, -heading.z)
	var yaw_diff: float = wrapf(current_yaw - _last_yaw, -PI, PI)
	var yaw_rate: float = yaw_diff / maxf(dt, 0.0001)
	_last_yaw_rate = yaw_rate
	if pose_dt > 0.0:
		dt = pose_dt
	# Pose LOD (CREATURE_MOTION_700 #59, MOTION_BUDGET "far" tier). Movement
	# above always integrates every frame; this pose pass (bank, wave, fins,
	# head, overlays) is the expensive part. A fish small on screen runs it on
	# alternate frames with the skipped time carried, so springs and phases
	# advance exactly; the watched/followed fish and close fish never skip.
	var lod_ppu: float = _pose_lod_ppu() if do_body_anim else INF
	if do_body_anim and lod_ppu < POSE_FULL_RATE_PPU:
		if ((Engine.get_process_frames() + (get_instance_id() >> 4)) & 1) == 1:
			_pose_lod_carry = minf(_pose_lod_carry + dt, 0.1)
			_last_yaw = current_yaw
			return
		dt += _pose_lod_carry
	_pose_lod_carry = 0.0
	if do_body_anim:
		# Mid-body bend toward the turn. It follows the realised yaw rate, so
		# it is a lean, not anticipation.
		_turn_lean = lerpf(_turn_lean, -yaw_rate * 0.12, 1.0 - exp(-dt * 6.0))
		var bank_target: float = clampf(-yaw_rate * 0.35, -0.6, 0.6)
		bank_target += Hydrodynamics.centripetal_bank(speed, yaw_rate) * (1.15 if absf(yaw_rate) > 0.5 else 1.0)
		# #154 / #164: roll into the turn from intent; school leaders telegraph first.
		var turn_dir: Vector3 = target_velocity if target_velocity.length_squared() > 1e-4 else heading
		FishAnticipation.note_turn_intent(self, turn_dir, dt)
		if motion_lead_boost > 0.25:
			# Leaders show a stronger head/bank cue 1–2 frames before injection.
			FishAnticipation.note_turn_intent(self, turn_dir, dt * (1.0 + motion_lead_boost))
		bank_target += FishAnticipation.bank_lead(self) * (1.0 + motion_lead_boost * 0.35)
		bank_target *= settle_factor
		if _MotionWaveScript.uses_wave(self):
			bank_target = lerpf(bank_target, _MotionSchoolScript.bank_correlation(self), 0.38)
		var dance_bank: float = float(mm.get("dance_bank", 0.0))
		var bank_lim: float = 0.65
		if dance_bank > 0.02:
			bank_lim = MusicChoreography.dance_bank_cap(swim_pattern)
			var accent: float = maxf(float(mm.get("kick_thump", 0.0)), float(mm.get("snare_flick", 0.0)))
			bank_target += dance_bank * signf(yaw_rate + 0.001) * (1.0 + accent * 0.35)
		bank_target = clampf(bank_target, -bank_lim, bank_lim)
		# Underdamped: at a turn's exit the fish rolls a little past level and
		# settles (#232).
		# Dorsal-up stability (#385): healthy fish recover toward level roll.
		if not _dying and not _asleep and stress < 0.85:
			bank_target *= 0.92
		_bank = _bank_spring.step(dt, bank_target)
		if _bank_pivot != null:
			# Active balance (#392): tiny roll errors while hovering.
			_balance_noise_t += dt
			var hover: float = 1.0 - clampf(speed / maxf(max_speed * 0.2, 0.05), 0.0, 1.0)
			var bal_tgt: float = sin(_balance_noise_t * 2.3 + float(get_instance_id() & 15)) \
				* 0.04 * hover
			_balance_roll = lerpf(_balance_roll, bal_tgt, 1.0 - exp(-dt * 3.0))
			# Cleaning and sleep postures ride on the motion bank.
			_bank_pivot.rotation.z = _bank + _posture_roll + _balance_roll
			_bump_yaw = lerpf(_bump_yaw, 0.0, 1.0 - exp(-dt * 14.0))
			# Body yaw overshoot (#231).
			_bank_pivot.rotation.y = _bump_yaw + FishPhase2Pose.body_yaw_overshoot(self, dt, yaw_rate)
			# Sifting nose-down tilt. While _sift_timer > 0 we apply a pitch
			# rotation around X so the fish's head points down at the
			# substrate - the classic cory grazing pose. Lerp in + out for
			# smoothness; courtship-display males ALSO tilt slightly for the
			# parade swim.
			# Resting balance (#377): heavy-headed species idle nose-down,
			# per their rest pose; swimming levels them out.
			var slow: float = 1.0 - clampf(speed / maxf(max_speed * 0.3, 0.05), 0.0, 1.0)
			var pitch_target: float = float(_rest_pose().get("head_pitch", 0.0)) * slow
			if _being_cleaned > 0.05:
				pitch_target = -0.18   # presenting to the cleaner
			elif _sift_timer > 0.0:
				pitch_target = 0.55
			elif _brake_pose > 0.12:
				pitch_target = -0.22 * _brake_pose   # nose up while braking
			elif hunger > 0.5 and velocity.y < -0.12 and current_mode == Mode.FORAGE:
				pitch_target = 0.34   # head-down: diving to forage at the bottom
			elif current_mode == Mode.FORAGE and velocity.y > 0.12:
				pitch_target = -0.18   # head-up: rising to surface-feed
			elif _courtship_flare and sex == 0:
				pitch_target = -0.14   # male: nose up for the parade display
			elif partner != null and sex == 1:
				# Female receptivity tilt: slight nose-down + look toward the
				# courting male. Real females signal acceptance with a head-
				# down "approach me" pose during the dance.
				pitch_target = 0.05
			elif maturity == MATURITY_SENESCENT:
				# Old fish lose buoyancy control - nose tips downward as they
				# drift toward the substrate, a recognisable "dying fish" pose
				# before queue_free. Stronger tilt than the stress slump below.
				pitch_target = 0.22
			elif stress > 0.6:
				# Chronic stress: shoulders-down body language. Subtle compared
				# to sifting / dying so the player reads it as mood, not action.
				pitch_target = 0.08
			# #259 / #278: porpoising pitch from vertical velocity (S-curve).
			# Nose passes level by a few degrees after a rise or dive, then
			# settles (#233).
			pitch_target += FishEaseArcs.porpoise_pitch(self, velocity.y)
			_bank_pivot.rotation.x = _pitch_spring.step(dt, pitch_target)
	_last_yaw = current_yaw

	if not do_body_anim:
		return

	# ---- Swim animation ----
	# Per-locomotion amplitudes + phase relationships. Real fish use very
	# different propulsion strategies based on body shape; we drive the
	# three-segment chain (head → body_mid → tail) and the pectoral fins
	# differently per locomotion_type so loaches actually undulate like
	# eels, puffers stiffly paddle their tails, reef tangs row with
	# their pec fins, and the default schoolers carangiform-wag.
	# The beat rate is the stroke clock's (courtship, effort, glide and mood
	# included); only dancing departs from it, below.
	var wag_freq: float = _last_motor_rate / maxf(_wag_freq_jitter, 0.01)
	if FishEaseArcs.enabled:
		wag_freq = FishEaseArcs.damp_wag_freq(self, wag_freq, dt)
	# #333: anti-alias the visible beat; physics clock may be faster.
	var wag_vis_scale: float = FishTiming.visible_amp_scale(wag_freq * _wag_freq_jitter)
	wag_freq = FishTiming.visible_wag_rate(wag_freq * _wag_freq_jitter) / maxf(_wag_freq_jitter, 0.01)
	var wag_amp_extra: float = 0.0
	var pec_amp_extra: float = 0.0
	if _courtship_flare:
		# Wag and pec amplitudes ramp with courtship intensity so the
		# display crescendos from a subtle shimmy to a dramatic flare.
		wag_amp_extra = 0.10 + _courtship_intensity * 0.25
		# Pectoral fins flare wider during display - real courting fish
		# spread their pec fins maximally to look bigger / fitter.
		pec_amp_extra = 0.10 + _courtship_intensity * 0.30
	if _lb_sigmoid > 0.01:
		pec_amp_extra = maxf(pec_amp_extra, 0.32 * _lb_sigmoid)
	# Pre-spawn sync window: both fish puff up + flare in unison the
	# beat before egg drop. Drives the body pulse and a brief extra
	# pec spread so the spawn moment reads as a flash.
	if _courtship_sync:
		wag_amp_extra += 0.20
		pec_amp_extra += 0.25

	# Per-locomotion tuning. Phase offsets are measured FROM the tail's
	# sin(phase) reference. Positive offset = that segment leads the tail.
	# A traveling head→tail wave needs head leading, body mid leading by
	# half, tail trailing — values below produce that for anguilliform.
	var prof: Dictionary = FishMotionProfiles.get_profile(locomotion_type)
	var tl_amp: float = FishTiming.timelapse_amp_scale(_sim_time_scale)
	var tail_amp: float = float(prof["tail_amp"]) * wag_vis_scale * tl_amp
	# #396: reduce tail sweep near glass / hardscape so voxels don't clip.
	if wall_t > 0.15:
		tail_amp *= lerpf(1.0, 0.55, clampf(wall_t, 0.0, 1.0))
	var body_amp: float = float(prof["body_amp"]) * tl_amp
	var body_phase: float = float(prof["body_phase"])
	var head_amp: float = float(prof["head_amp"]) * tl_amp
	var head_phase: float = float(prof["head_phase"])
	var pec_amp_base: float = float(prof["pec_amp"]) * tl_amp
	# #345: species/loco pectoral rate (labriform 2–4 Hz; caudal keep ratio).
	var pec_freq_base: float = FishTiming.pec_freq(
		locomotion_type, _last_motor_rate, speed, max_speed)
	pec_freq_base = lerpf(
		float(prof["pec_freq_base"]) + speed * float(prof["pec_freq_speed"]),
		pec_freq_base, 0.65)
	# Travelling-wave envelope (#66): small at the head, max at the tip.
	# Wavelength sets how much the mid-body leads the tail when we have only
	# three segments (full multi-joint spine is still #65).
	var wave_len: float = float(prof.get("wave_length", 0.9))
	var tip_frac: float = float(prof.get("tip_frac", 0.10))
	# #65: sample the travelling-wave envelope at the body-plan joint lattice.
	var jn: int = FishAnticipation.joint_count_for(self)
	var env_mid: float = FishAnticipation.wave_envelope(self, tip_frac, 0.5)
	var env_tip: float = FishAnticipation.wave_envelope(self, tip_frac, 0.85)
	body_amp *= clampf(env_mid / maxf(tip_frac, 0.01), 0.55, 1.35)
	tail_amp *= clampf(env_tip / maxf(tip_frac, 0.01), 0.7, 1.4)
	# Finer joint counts stretch phase lag so the wave reads as more segments.
	body_phase *= clampf(float(jn) / 5.0, 0.75, 1.45)
	# #394: overhead / pond view needs a stronger lateral wave to read.
	if TopdownMotion.pond_active:
		body_amp *= 1.18
		tail_amp *= 1.12
	# Shorter wavelength → more phase lag between mid and tail.
	body_phase *= clampf(0.9 / maxf(wave_len, 0.3), 0.7, 1.6)
	body_phase -= FishPhase2Pose.heavy_body_lag(self)  # #237
	FishPhase2Pose.tick(self, dt)
	FishAnticipation.tick(self, dt)
	MotionStaging.boot_audio_bridge()
	MotionStaging.tick_rim(self)
	if MotionStaging.silhouette_mode:
		MotionStaging.apply_silhouette(self)
	tail_amp *= 1.0 + FishAnticipation.effort_amp(self)  # #155
	# #171: lift key channels to ≥2 px at the default camera.
	var cam_n: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var face_lod: bool = MotionLod.worth_animating(FACE_DETAIL_UNITS, lod_ppu)
	tail_amp *= MotionStaging.legibility_scale(self, maxf(tail_amp, 0.04), cam_n)
	# #172: when the lateral beat is foreshortened, emphasise caudal spread + heave.
	# Heave is a bounded offset from rest Y — never integrate current+delta
	# (that drifted caudal pivots across the tank over a long session).
	var cam_rel: Dictionary = MotionStaging.camera_relative_tail_boost(self, cam_n)
	tail_amp *= float(cam_rel.get("amp", 1.0))
	if _tail_pivot != null:
		var heave_tgt: float = float(cam_rel.get("heave", 0.0))
		_tail_pivot.position.y = lerpf(_tail_pivot.position.y, heave_tgt, 0.35)
	# Body flexibility for the turn lean, from the locomotion's base bend
	# (before effort scaling): rigid boxfish bend little, eels a lot.
	var body_flex: float = clampf(body_amp / 0.1, 0.0, 1.4)
	# Fry are soft and bend more; old fish stiffen (#135).
	var age_flex: float = 1.2 if maturity == MATURITY_FRY else (0.75 if maturity == MATURITY_SENESCENT else 1.0)
	body_amp *= age_flex
	head_amp *= age_flex
	body_flex *= age_flex

	var hydro_effort: float = Hydrodynamics.effort_wag_boost(
		speed, _motion_target_spd, max_speed)
	hydro_effort += clampf(absf(_motion_target_spd - speed) / maxf(max_speed, 0.1), 0.0, 0.5) * 0.45
	Hydrodynamics.fin_effort_into(speed, _motion_target_spd, max_speed,
		flow_vel, heading, _fin_effort_cache)
	var fin_eff: Dictionary = _fin_effort_cache
	_fin_tail_activity = lerpf(_fin_tail_activity, float(fin_eff["tail_amp"]),
		1.0 - exp(-dt * 6.0))
	# Mind-stance expression (_spark_motion, set by the sim at the brain
	# tick): playful fish flare fins and swing wider, wary ones tuck, and
	# stillness quiets the stroke. Eased, since the stance changes in steps.
	_spark_tail = MotionEase.damp(_spark_tail, float(_spark_motion.get("tail_amp", 1.0)), 2.5, dt)
	_spark_fins = MotionEase.damp(_spark_fins, float(_spark_motion.get("fin_spread", 1.0)), 2.5, dt)
	_spark_still = MotionEase.damp(_spark_still, float(_spark_motion.get("stillness", 0.0)), 2.5, dt)
	var expression_amp: float = _spark_tail * (1.0 - _spark_still * 0.6)
	# Apply effort to the main wave, not only its small acceleration bonus.
	tail_amp *= _fin_tail_activity * expression_amp
	body_amp *= _fin_tail_activity
	head_amp *= _fin_tail_activity
	hydro_effort *= float(fin_eff.get("tail_amp", 1.0))
	if float(fin_eff.get("carried", 0.0)) > 0.2:
		# Drift with the current: quiet the body, leave light pec trim.
		hydro_effort *= lerpf(1.0, 0.35, float(fin_eff["carried"]))
	elif flow_vel.length_squared() > 0.02:
		hydro_effort += flow_vel.length() * 0.18
	pec_amp_extra += float(fin_eff.get("pec_amp", 0.0))
	if hydro_effort > 0.04:
		tail_amp += hydro_effort * 0.52
		wag_amp_extra += hydro_effort * 0.32
	elif speed < 0.14 and _motion_target_spd < 0.18:
		tail_amp *= 0.84
		body_amp *= 0.78
	# Station-holding against flow reads as pec rowing, not tail thrust.
	if float(fin_eff.get("station", 0.0)) > 0.5:
		tail_amp *= 0.72
		pec_amp_extra = maxf(pec_amp_extra, 0.28 + flow_vel.length() * 6.0)
	if float(fin_eff.get("braking", 0.0)) > 0.2:
		tail_amp *= lerpf(1.0, 0.62, float(fin_eff["braking"]))
		pec_amp_extra = maxf(pec_amp_extra, float(fin_eff["braking"]) * 0.45)

	# Mood and arousal shape fins and breath here; their effect on the beat
	# rate lives in the shared stroke clock (_beat_rate_mult).
	var aff_anim: Dictionary = FishMind.animation_modifiers(self)

	var dance_blend: float = float(mm.get("dance_blend", 0.0))
	var dance_freeze: float = float(mm.get("dance_freeze", 0.0))
	var bow: float = float(mm.get("bow", 0.0))
	if dance_blend > 0.04:
		var wft: float = float(mm.get("wag_freq_target", 0.0))
		if wft > 0.01:
			wag_freq = lerpf(wag_freq, wft, (1.0 - exp(-dt * 5.5)) * dance_blend)
		wag_amp_extra += float(mm.get("tail_amp_extra", 0.0)) * dance_blend
		pec_amp_extra += float(mm.get("pec_flutter", 0.0)) * dance_blend
		pec_amp_extra += float(mm.get("fin_flare", 0.0)) * dance_blend
		pec_amp_extra += float(mm.get("motion_trail", 0.0)) * dance_blend * 0.55
		if float(mm.get("downbeat_pulse", 0.0)) > 0.5:
			wag_amp_extra += 0.14 * dance_blend
		_music_kick_pulse = maxf(_music_kick_pulse - dt * 5.0, float(mm.get("kick_thump", 0.0)) * dance_blend)
		_music_snare_flick = maxf(_music_snare_flick - dt * 7.0, float(mm.get("snare_flick", 0.0)) * dance_blend)
		_music_snare_flick = maxf(_music_snare_flick, float(mm.get("wave_tail", 0.0)) * dance_blend * 0.55)
		if eye_spot or _color_vibrancy(base_color) > 0.62:
			_music_eye_flash = maxf(_music_eye_flash - dt * 4.5,
				float(mm.get("eye_flash", 0.0)) * dance_blend)
		_music_trail_ghost = maxf(_music_trail_ghost - dt * 5.5,
			float(mm.get("motion_trail", 0.0)) * dance_blend)
		var glide: float = float(mm.get("glide_hold", 0.0))
		var phase_rate: float = 0.18 if glide > 0.45 else 1.0
		if dance_freeze > 0.55:
			# CREATURE_MOTION #677 — moving hold: pecs/breath/eyes keep going.
			phase_rate = 0.12
			pec_amp_extra = maxf(pec_amp_extra, 0.10)
			_music_eye_flash = maxf(_music_eye_flash, 0.10 * dance_blend)
		elif bow > 0.12:
			phase_rate = lerpf(phase_rate, 0.35, bow)
		# Dancing beats to the music, not the stroke clock: the difference
		# accumulates in the visual offset and eases back out afterwards.
		_visual_phase_offset += dt * (wag_freq * _wag_freq_jitter * phase_rate - _last_motor_rate)
	else:
		_music_kick_pulse = maxf(_music_kick_pulse - dt * 9.0, 0.0)
		_music_snare_flick = maxf(_music_snare_flick - dt * 11.0, 0.0)
		_music_eye_flash = maxf(_music_eye_flash - dt * 8.0, 0.0)
		_music_trail_ghost = maxf(_music_trail_ghost - dt * 5.5, 0.0)
		# Re-lock to the stroke clock at the nearest whole cycle (whole cycles
		# keep the fins' non-integer harmonics continuous).
		var lock_to: float = _visual_phase_offset - wrapf(_visual_phase_offset, -PI, PI)
		_visual_phase_offset = MotionEase.damp(_visual_phase_offset, lock_to, 0.8, dt)
	# The visible tail is the stroke clock a quarter cycle back: the tail
	# crosses the midline (its fastest sweep) as max(0, sin(_motor_phase))
	# thrust peaks. Tail-beat phase lock to tank pulse retired (LIVING_MOTION #5).
	_swim_phase = _motor_phase - PI * 0.5 + _visual_phase_offset
	# #273: fade body amp in over ~0.1 s when entering view.
	if frustum_w < 0.999:
		tail_amp *= frustum_w
		body_amp *= frustum_w
		head_amp *= frustum_w
		wag_amp_extra *= frustum_w
		pec_amp_extra *= frustum_w
	# #263: dance freeze eases amp toward zero (last flick) while breath stays alive.
	if FishEaseArcs.enabled:
		var freeze_w: float = FishEaseArcs.dance_freeze_amp(self, dance_freeze, dt)
		if freeze_w > 0.05:
			tail_amp *= lerpf(1.0, 0.08, freeze_w)
			body_amp *= lerpf(1.0, 0.12, freeze_w)
			if freeze_w > 0.4 and freeze_w < 0.75:
				wag_amp_extra += 0.06 * (1.0 - absf(freeze_w - 0.55) * 4.0)
	if _tail_pivot != null:
		# Real fish swim faster by beating faster at a near-constant amplitude
		# (~0.2 body lengths), so speed adds only a little amplitude (#88).
		_tail_pivot.rotation.y = sin(_swim_phase) * (tail_amp + wag_amp_extra \
			+ minf(speed * 0.06, 0.08)) * _gait_amp_bias + _music_snare_flick * 0.42
		# #283: caudal pitch heave at 2× beat — flattened figure-eight tip path.
		if FishEaseArcs.enabled:
			_tail_pivot.rotation.x = lerpf(_tail_pivot.rotation.x,
				sin(_swim_phase * 2.0) * (tail_amp + wag_amp_extra) * 0.22, 1.0 - exp(-dt * 8.0))
		if _brake_pose > 0.12:
			_tail_pivot.rotation.y += _brake_pose * 0.38
		if _music_trail_ghost > 0.02:
			# CREATURE_MOTION #683 — trail is fin spread / follow-through, not tail scale.
			_tail_pivot.rotation.y += sin(_swim_phase * 1.45) * _music_trail_ghost * 0.08
			pec_amp_extra += _music_trail_ghost * 0.32
		if absf(_tail_pivot.scale.z - 1.0) > 0.01:
			_tail_pivot.scale.z = lerpf(_tail_pivot.scale.z, 1.0, 1.0 - exp(-dt * 6.0))
	if _body_mid_pivot != null:
		_body_mid_pivot.rotation.y = sin(_swim_phase + body_phase) \
			* (body_amp + wag_amp_extra * 0.4) \
			+ clampf(_turn_lean, -0.22, 0.22) * body_flex
		# The gravid bulge is the rest scale; the music kick pulses on top.
		# Stronger thump so generative onsets read on-body, not just in bank.
		if _music_kick_pulse > 0.02:
			var kick_scale: float = 1.0 + _music_kick_pulse * 0.055
			_body_mid_pivot.scale = _body_mid_rest_scale * Vector3(kick_scale, kick_scale * 0.9, 1.0)
			_body_mid_pivot.rotation.x = lerpf(_body_mid_pivot.rotation.x,
				-_music_kick_pulse * 0.08, 1.0 - exp(-dt * 14.0))
		else:
			if not _body_mid_pivot.scale.is_equal_approx(_body_mid_rest_scale):
				_body_mid_pivot.scale = _body_mid_pivot.scale.lerp(_body_mid_rest_scale,
					1.0 - exp(-dt * 8.0))
			if absf(_body_mid_pivot.rotation.x) > 0.002:
				_body_mid_pivot.rotation.x = lerpf(_body_mid_pivot.rotation.x, 0.0,
					1.0 - exp(-dt * 10.0))
		# Collision squash (#136): compress along travel for ~2 frames, recoil.
		if _collision_squash > 0.0:
			_collision_squash = maxf(0.0, _collision_squash - dt * 10.0)
			var sq: float = sin(_collision_squash * PI) * 0.06
			_body_mid_pivot.scale.z *= 1.0 - sq
			_body_mid_pivot.scale.y *= 1.0 + sq * 0.5
		FishPhase2Pose.apply_body_scale(self, dt,
			1.0 - clampf(speed / maxf(max_speed, 0.1), 0.0, 1.0))
		if _puff_timer > 0.0:
			var puff_mul: float = _puff_threat_body_scale()
			_body_mid_pivot.scale *= Vector3(puff_mul, puff_mul, puff_mul)
	# Livebearer sigmoid display (FishLifeBouts): the male bends into an S -
	# tail one way, mid-body the other, head back - fins wide, quivering.
	var lb_sig: float = _FishLifeBouts.sigmoid_env(self, dt) if is_livebearer else 0.0
	if lb_sig > 0.001:
		var s_amt: float = 0.5 * _lb_side * lb_sig
		var quiv: float = sin(_lb_quiver) * 0.05 * lb_sig
		if _tail_pivot != null:
			_tail_pivot.rotation.y = lerpf(_tail_pivot.rotation.y, s_amt + quiv, lb_sig)
		if _body_mid_pivot != null:
			_body_mid_pivot.rotation.y = lerpf(_body_mid_pivot.rotation.y,
				-s_amt * 0.85 - quiv, lb_sig)
	# ---- Spine (#64, #66, #221, #230, #376) ----
	# The caudal chases its wave target through a spring: it trails the
	# stroke, whips at reversal and rings out when thrust stops.
	var activity_n: float = clampf(_fin_tail_activity / 0.92, 0.0, 1.0)
	if _tail_pivot != null:
		_tail_pivot.rotation.y = _caudal_spring.step(dt, _tail_pivot.rotation.y)
		# Caudal spread (#128): the fin opens through the power stroke (as
		# the tail sweeps the midline) and furls at reversal. Torn fins
		# (FishAlive) scale it down. Pose library (#193+) biases the rest spread.
		var pose_spread: float = float(get_meta("_pose_caudal_spread")) if has_meta("_pose_caudal_spread") else 1.0
		if absf(pose_spread - 1.0) < 0.06:
			pose_spread = 1.0
		var spread: float = pose_spread * (1.0 + 0.12 * absf(cos(_swim_phase)) * activity_n)
		_tail_pivot.scale.y = _tail_nick_scale * spread
	# Spine as a curvature midline (#64, #67). Sibling pivots stay siblings;
	# lateral X + compressed Z keep body length as the mid bends. Anguilliform
	# follow-the-leader (#68) eases the tip toward a delayed head lateral.
	# Head stays pinned at rest — sliding it at a fraction of mid X sheared the
	# skull off the trunk (pug/broken-neck look). Bend lives in yaw, not offset.
	if _body_mid_pivot != null and _tail_pivot != null:
		# Clamp curvature used for positions so cos() never folds the tail
		# through the mid when amps stack (C-start / display / legibility).
		var th_b: float = clampf(_body_mid_pivot.rotation.y, -0.85, 0.85)
		var th_t: float = clampf(_tail_pivot.rotation.y, -1.15, 1.15)
		var seg: float = _tail_rest_z - _mid_rest_z
		var x0: float = -seg * 0.5 * sin(th_b)
		_body_mid_pivot.position.x = x0
		_body_mid_pivot.position.z = _mid_rest_z
		var tip_yaw: float = th_b + (th_t - th_b) * 0.45
		_tail_pivot.position.x = x0 + seg * sin(tip_yaw)
		_tail_pivot.position.z = _mid_rest_z + seg * cos(th_b)
		if _head_pivot != null:
			_head_pivot.position = _head_rest_pos
		if FishPhase2Pose.enabled and locomotion_type == "anguilliform" and _head_pivot != null:
			# Time-based follow-the-leader (~80 ms delay), not sample-count.
			var hist: Array = get_meta("_p2_lead_hist", []) as Array
			hist.append([_head_pivot.position.x, dt])
			var budget: float = 0.0
			var cut: int = 0
			for i in range(hist.size() - 1, -1, -1):
				budget += float((hist[i] as Array)[1])
				if budget > 0.08:
					cut = i
					break
			if budget > 0.08:
				while cut > 0:
					hist.pop_front()
					cut -= 1
			set_meta("_p2_lead_hist", hist)
			if budget >= 0.06 and not hist.is_empty():
				_tail_pivot.position.x = lerpf(_tail_pivot.position.x, float((hist[0] as Array)[0]),
					1.0 - exp(-dt * 5.0))
	if _head_pivot != null:
		# Smooth head rotation in to avoid pop when locomotion changes.
		var head_target: float = sin(_swim_phase + head_phase) * head_amp
		head_target = lerpf(head_target, 0.3 * _lb_side, _lb_sigmoid)
		head_target += Hydrodynamics.tail_recoil_yaw(_swim_phase, hydro_effort)
		# #143: head leads the turn before the trunk follows.
		head_target += FishAnticipation.head_lead_yaw(self)
		# #250: big tails pull the head (folded into head_target so #301
		# eye stabilize counters the same yaw the skull actually uses).
		if fin_length_factor > 1.2 and _tail_pivot != null:
			head_target -= _tail_pivot.rotation.y * 0.08 * (fin_length_factor - 1.0)
		# Gaze (#297): eyes move on their own pivots; the head only leads a
		# little (MotionGaze.HEAD_LEAD_MAX). Attention from tick() and idle
		# glances feed MotionGaze; the old whole-head saccade stays as a
		# soft remainder so far LOD still reads without visible eye motion.
		var rest_factor: float = 1.0 - clampf(speed * 2.5, 0.0, 1.0)
		_saccade_t -= dt
		if rest_factor > 0.5 and _saccade_t <= 0.0:
			_saccade_t = _behavior_rng().randf_range(2.5, 5.5)
			if _gaze_remaining > 0.0 and absf(_gaze_yaw) > 0.02:
				_saccade_target = _gaze_yaw * 0.35
			else:
				_saccade_target = _behavior_rng().randf_range(-0.08, 0.08)
		_saccade_target = lerpf(_saccade_target, 0.0, 1.0 - exp(-dt * 1.8))
		_idle_glance_t -= dt
		if rest_factor > 0.35 and speed < max_speed * 0.35 and _idle_glance_t <= 0.0:
			_idle_glance_t = _behavior_rng().randf_range(2.8, 6.5)
			_saccade_target = _behavior_rng().randf_range(-0.12, 0.12)
		var gaze_hold: float = clampf(_gaze_yaw, -0.3, 0.3) if _gaze_remaining > 0.0 else 0.0
		gaze_hold += float(aff_anim.get("gaze_split", 0.0))
		var keeper_glance: float = float(get_meta("_keeper_glance", 0.0))
		if keeper_glance > 0.01:
			gaze_hold = 0.26
			set_meta("_keeper_glance", maxf(0.0, keeper_glance - dt))
		_eye_look = lerpf(_eye_look, gaze_hold * rest_factor, 1.0 - exp(-dt * 2.0))
		if _catch_left != null and _catch_right != null:
			var look_z: float = clampf(_eye_look, -0.4, 0.4) * 0.015
			var dim: float = 0.35 if _asleep else (1.35 if _startle_remaining > 0.05 else 1.0)
			if sim != null and sim.has_method("is_favorite") and sim.is_favorite(self):
				dim *= 1.22
			if float(get_meta("_greeting_glow", 0.0)) > 0.0:
				dim *= 1.18
				set_meta("_greeting_glow", maxf(0.0, float(get_meta("_greeting_glow", 0.0)) - dt))
			var hp_live: float = head_proportion * float(
				FishGrowth.stage_proportions(maturity)["head_frac"])
			var catch_live: Dictionary = FishVoxel.catchlight_offsets(
				FishVoxel.key_light_dir_local(self), _built_eye, adult_voxel_scale,
				hp_live, float(_individual_asymmetry()["eye_lift"]))
			_catch_left.position = catch_live["left"] + Vector3(0.0, 0.0, -look_z)
			_catch_right.position = catch_live["right"] + Vector3(0.0, 0.0, -look_z)
			_catch_left.set_meta("rest_pos", catch_live["left"])
			_catch_right.set_meta("rest_pos", catch_live["right"])
			_catch_left.scale = Vector3.ONE * dim
			_catch_right.scale = Vector3.ONE * dim
		var gaze_head: float = 0.0
		if face_lod and _motion_gaze != null and (_eye_left_pivot != null or _eye_right_pivot != null):
			# Keeper at the glass (#302) beats curiosity glances.
			if _cached_glance_strength > 0.30 and _cached_glance_point.length_squared() > 0.01:
				_motion_gaze.look_at_point(&"keeper", _cached_glance_point,
					0.6 + _cached_glance_strength)
			elif _gaze_remaining > 0.0 and absf(_gaze_yaw) > 0.02:
				# Basis columns carry the fish's non-uniform scale, so
				# .rotated()'s axis must be re-normalized (Godot asserts).
				var look_dir: Vector3 = _safe_normalize(-global_transform.basis.z).rotated(
					_safe_normalize(global_transform.basis.y, Vector3.UP), _gaze_yaw)
				_motion_gaze.look_at_point(&"curiosity",
					global_position + look_dir * 2.5, maxf(_gaze_remaining, 0.4))
			elif _behavior_ws_bias.length_squared() > 0.0025:
				# LOOM #196: the eyes go where the mind is. The workspace's
				# winning content pulls the body via _behavior_ws_bias; let the
				# gaze lead toward that same direction so the fish visibly
				# looks at what it is attending to.
				var mind_dir: Vector3 = _safe_normalize(_behavior_ws_bias)
				_motion_gaze.look_at_point(&"mind",
					global_position + mind_dir * 2.5, 0.8)
			# Converge when feeding / gaping / yawning (#299).
			var want_converge: float = 0.0
			if _mouth_gape > 0.15 or current_mode == Mode.FORAGE:
				want_converge = clampf(_mouth_gape + 0.35, 0.0, 1.0)
			_motion_gaze.converge = lerpf(_motion_gaze.converge, want_converge, 1.0 - exp(-dt * 4.0))
			_motion_gaze.step(dt, global_transform, rest_factor)
			# Counter-rotate against the head's swim wag so gaze holds still
			# while the skull oscillates (#301).
			var stabilize: float = -head_target * 0.85 * (1.0 - rest_factor)
			if _eye_left_pivot != null:
				_eye_left_pivot.rotation.y = _motion_gaze.left_eye_yaw() + stabilize
				_eye_left_pivot.rotation.x = _motion_gaze.left_eye_pitch()
			if _eye_right_pivot != null:
				_eye_right_pivot.rotation.y = _motion_gaze.right_eye_yaw() + stabilize
				_eye_right_pivot.rotation.x = _motion_gaze.right_eye_pitch()
			gaze_head = _motion_gaze.head_yaw()
		# Fish have no neck (#384): bigger turns come from the body bend.
		_head_pivot.rotation.y = clampf(lerpf(_head_pivot.rotation.y,
			head_target + gaze_head + (_saccade_target + _eye_look * 0.25) * rest_factor,
			1.0 - exp(-dt * 12.0)), -0.3, 0.3)
		# Gill flare at rest. When the fish is barely moving (drifting,
		# sifting, sleeping), the eye reads a subtle head-width pulse as
		# gill-cover breathing — a real fish at rest does this constantly
		# and a still aquarium fish that DOESN'T do it reads as "frozen".
		# Active swimming hides the pulse anyway (wag dominates the visual).
		# Breathing you can see: gill-cover pulse rate + depth scale with
		# exertion and low oxygen. A fish that just sprinted, or one in a
		# starved-for-air tank, visibly pants; a resting fish in good water
		# breathes slow and shallow.
		var o2_now2: float = float(sim.dissolved_o2) if sim != null and sim.get("dissolved_o2") != null else 1.0
		# HOLISTIC #093 — stronger O₂ contrast at rest; calm water stays shallow.
		var o2_drive: float = (0.72 - o2_now2) * 1.55
		var breath_load: float = clampf(0.35 + speed * 0.42 + o2_drive + stress * 0.35, 0.35, 2.35)
		breath_load *= 1.0 - float(aff_anim.get("breath_calm", 0.0))
		_breath_load = lerpf(_breath_load, breath_load, 1.0 - exp(-dt * 3.0))
		_gill_phase = Hydrodynamics.advance_phase(_gill_phase,
			2.2 * _breath_load * _wag_freq_jitter
			* FishTiming.oxygen_opercula_tempo(o2_now2 - _chem_o2_penalty), dt)
		# Opercula (#303) open on the breath sine. A yawn flares them (#306);
		# a cough clamps shut then flares (#307).
		var breath_wave: float = sin(_gill_phase)
		# Hero/wide views: keep the swim floor tiny so the whole school does not
		# pant; close LOD + hypoxia amplify via FishExaggeration (#372 / #093).
		var op_rest: float = maxf(rest_factor, 0.08 if speed > max_speed * 0.45 else 0.22)
		# Close LOD (high ppu): full hypoxia contrast; hero/wide stays near 1×.
		var hyp_mult: float = FishExaggeration.hypoxia_opercula_mult(o2_now2 - _chem_o2_penalty)
		var close_w: float = clampf((lod_ppu - 6.0) / 22.0, 0.12, 1.0)
		hyp_mult = lerpf(1.0, hyp_mult, close_w)
		var breath_open: float = maxf(0.0, breath_wave) \
			* (0.14 + clampf(_breath_load - 0.9, 0.0, 1.3) * 0.16) \
			* op_rest * hyp_mult
		var yawn_flare: float = 0.0
		if _fidget_kind == 2 and _fidget_remaining > 0.0:
			# Wide open middle of the yawn, settle at the end.
			var yp: float = 1.0 - clampf(_fidget_remaining / 0.7, 0.0, 1.0)
			yawn_flare = sin(yp * PI) * 0.32
		var flush_flare: float = 0.0
		if _gill_flush_t > 0.0:
			var cp: float = 1.0 - _gill_flush_t / 0.5
			if cp < 0.35:
				flush_flare = -0.14 * (cp / 0.35)           # clamp shut
			else:
				flush_flare = sin((cp - 0.35) / 0.65 * PI) * 0.42  # reverse flare
		var op_angle: float = breath_open + flush_flare + yawn_flare
		if _operculum_left != null:
			_operculum_left.rotation.y = -op_angle
		if _operculum_right != null:
			_operculum_right.rotation.y = op_angle
		# Jaw (#305): gape / yawn / cough, plus a quiet anti-phase breath (#304).
		var buccal: float = maxf(0.0, -breath_wave) * 0.08 * maxf(rest_factor, 0.15)
		var jaw_open: float = clampf(_mouth_gape * 0.55 + buccal + yawn_flare * 0.5, 0.0, 0.85)
		if _jaw_pivot != null:
			_jaw_pivot.rotation.x = jaw_open
		# Breathing girth (#138): tracked for other readers; opercula carry the
		# visible pulse — never write Head.scale (skull stretch = pug faces).
		var girth_tgt: float = 1.0 + breath_wave * 0.01 * maxf(rest_factor, 0.0)
		_breath_girth = lerpf(_breath_girth, girth_tgt, 1.0 - exp(-dt * 6.0))
		# Music eye flash scales the eye pivots instead of the skull.
		var eye_flash: float = _music_eye_flash
		if eye_flash > 0.001:
			var beat_cfg := AppServices.tank_config()
			if beat_cfg != null and not bool(beat_cfg.get("music_visual_beat")):
				eye_flash = 0.0
		var eye_pulse: float = 1.0 + eye_flash * 0.035
		var eye_hold: float = _distant_eye_hold(lod_ppu)
		if _eye_left_pivot != null:
			_eye_left_pivot.scale = Vector3.ONE * eye_pulse * eye_hold
		if _eye_right_pivot != null:
			_eye_right_pivot.scale = Vector3.ONE * eye_pulse * eye_hold
		_head_pivot.scale = Vector3.ONE
		FishPhase2Pose.apply_head_face(self, dt, rest_factor, breath_wave)
		# Cough afterbeat (#247): two or three small cover beats after a flush.
		if _gill_flush_t > 0.0 and _gill_flush_t < 0.08 and _cough_after_t <= 0.0:
			_cough_after_t = 0.55
		if _cough_after_t > 0.0:
			_cough_after_t = maxf(0.0, _cough_after_t - dt)
			var after: float = sin((0.55 - _cough_after_t) * TAU * 3.0) * 0.08 \
				* clampf(_cough_after_t / 0.55, 0.0, 1.0)
			if _operculum_left != null:
				_operculum_left.rotation.y -= after
			if _operculum_right != null:
				_operculum_right.rotation.y += after
	# Dorsal: small sway with the body counter-wag, faster small flutter on top.
	# Median fins fold back at speed to cut drag and stand up for slow
	# manoeuvring and turns (#129); the dorsal lags the roll (#225).
	var speed_frac: float = clampf(speed / maxf(max_speed, 0.1), 0.0, 1.0)
	var fold: float = clampf(smoothstep(0.35, 0.9, speed_frac)
		- clampf(absf(_last_yaw_rate) * 0.3, 0.0, 1.0) * 0.5, 0.0, 1.0)
	# Dorsal flick (#309): occasional raise-and-lower at rest.
	if _dorsal_flick_t > 0.0:
		_dorsal_flick_t = maxf(0.0, _dorsal_flick_t - dt)
	elif speed < max_speed * 0.25 and _behavior_rng().randf() < dt * 0.05:
		_dorsal_flick_t = 0.35
	var flick: float = 0.0
	if _dorsal_flick_t > 0.0:
		flick = sin((0.35 - _dorsal_flick_t) / 0.35 * PI) * 0.55
	if _dorsal_pivot != null:
		_dorsal_pivot.rotation.x = sin(_swim_phase * 1.3) * 0.08 * (1.0 - fold) \
			+ fold * 0.55 - flick
		var roll_lag: float = clampf(_dorsal_lag.step(dt, _bank) - _bank, -0.3, 0.3)
		_dorsal_pivot.rotation.z = -sin(_swim_phase) * 0.05 + roll_lag
	if _anal_pivot != null:
		_anal_pivot.rotation.x = -sin(_swim_phase * 1.3) * 0.10 * (1.0 - fold) - fold * 0.45
	# Soft dorsal and adipose come alive (#236): tiny lag behind the main dorsal.
	if _dorsal2_pivot != null:
		_dorsal2_pivot.rotation.x = sin(_swim_phase * 1.15 + 0.4) * 0.06 * (1.0 - fold) \
			+ fold * 0.25 - flick * 0.4
	if _adipose_pivot != null:
		_adipose_pivot.rotation.z = sin(_swim_phase * 0.9) * 0.04
	# Pectoral fins: faster rowing flutter. Each side offset by PI/2 so the
	# motion looks like a continuous paddle. Labriform / ostraciiform get
	# bigger amplitude because their bodies don't propel — the pecs do.
	var pec_freq: float = pec_freq_base
	var pec_amp: float = pec_amp_base + pec_amp_extra - minf(speed * 0.12, 0.30)
	pec_amp += _station_keep
	if _brake_pose > 0.12:
		pec_amp += _brake_pose * 0.55
	pec_amp += float(aff_anim.get("fin_twitch", 0.0))
	# FIN BODY LANGUAGE. Confidence and contentment flare the fins wider;
	# fear and sickness clamp them tight against the body. Continuous so the
	# fish's mood is legible at a glance even when it's holding still.
	var fin_mood: float = clampf(mood, -1.0, 1.0) * 0.18 - spooked * 0.4 \
		- clampf((stress - 0.55) / 0.45, 0.0, 1.0) * 0.3 + float(aff_anim.get("fin_amp", 0.0))
	# #258: ease fin carriage / breath out of fear over several seconds.
	# Breath weight is visual-only (gill rate below) — writing `_breath_load`
	# here made culled↔seen hover paths diverge.
	var fear_w: Dictionary = FishEaseArcs.fear_recover_weights(self, dt)
	fin_mood -= float(fear_w.get("fin", 0.0)) * 0.55
	var fear_breath: float = float(fear_w.get("breath", 1.0))
	pec_amp = maxf(pec_amp + fin_mood, 0.06)
	if speed < max_speed * 0.08:
		pec_amp = maxf(pec_amp, 0.14)
	# Ventilating pectorals (#308): at rest the beat follows the breath clock
	# (covers and pecs help move water over the gills), not a fixed floor.
	var rest_vent: float = 1.0 - clampf(speed / maxf(max_speed * 0.35, 0.05), 0.0, 1.0)
	if rest_vent > 0.05:
		var breath_hz: float = 2.2 * _breath_load * fear_breath * _wag_freq_jitter / TAU
		pec_freq = lerpf(pec_freq, maxf(breath_hz, 0.35), rest_vent)
	# Integrate the pectoral oscillator independently. Multiplying the tail
	# phase by a changing frequency ratio caused abrupt pose jumps, and the
	# old idle boost advanced the tail a second time after posing the body.
	_pec_phase = Hydrodynamics.advance_phase(_pec_phase,
		pec_freq * _wag_freq_jitter, dt)
	if bow > 0.08:
		pec_amp += bow * 0.22 * dance_blend
	# A small static spread offset: relaxed fish hold pecs slightly out; clamped
	# fish tuck them in. Applied as a bias on top of the rowing oscillation.
	var pec_spread: float = clampf(0.12 + clampf(mood, 0.0, 1.0) * 0.12 - spooked * 0.18 \
		+ float(aff_anim.get("pec_spread", 0.0)), -0.1, 0.35) * _spark_fins
	# Braking flares both pectorals out as brakes, on top of the spread.
	if _brake_pose > 0.12:
		pec_spread += _brake_pose * 0.55
	# Accelerating sweeps them back with drag (#226); a burst tucks them flat
	# against the body (#130).
	var accel: float = (speed - _prev_pose_speed) / maxf(dt, 1e-4)
	_prev_pose_speed = speed
	_pec_drag = MotionEase.damp(_pec_drag, clampf(accel * 0.25, 0.0, 0.35), 8.0, dt)
	var tuck: float = smoothstep(0.65, 0.95, speed_frac)
	pec_spread -= _pec_drag + tuck * 0.25
	pec_amp *= 1.0 - tuck * 0.6
	# Yawn spreads the fins (#306).
	if _fidget_kind == 2 and _fidget_remaining > 0.0:
		var yp2: float = sin((1.0 - clampf(_fidget_remaining / 0.7, 0.0, 1.0)) * PI)
		pec_spread += yp2 * 0.22
		pec_amp += yp2 * 0.08
	var _p2_fins: Dictionary = FishPhase2Pose.apply_fins(self, dt, speed_frac, fold, pec_spread, pec_amp)
	fold = float(_p2_fins.get("fold", fold))
	pec_spread = float(_p2_fins.get("pec_spread", pec_spread))
	pec_amp = float(_p2_fins.get("pec_amp", pec_amp))
	var _ant_pec: Dictionary = FishAnticipation.apply_pec_scull(self, pec_amp, pec_spread)
	pec_amp = float(_ant_pec.get("pec_amp", pec_amp))
	pec_spread = float(_ant_pec.get("pec_spread", pec_spread))
	# #193–#217: settle procedural motion into the key-pose library.
	var _pose_pec: Dictionary = FishPoseRuntime.apply(self, pec_amp, pec_spread, dt)
	pec_amp = float(_pose_pec.get("pec_amp", pec_amp))
	pec_spread = float(_pose_pec.get("pec_spread", pec_spread))
	# #260: spring pec amplitude so the eight-term rebuild can't jump.
	if FishEaseArcs.enabled:
		pec_amp = FishEaseArcs.damp_pec_amp(self, pec_amp, dt)
	# #172: caudal spread reads when the lateral wave is foreshortened.
	pec_spread += float(cam_rel.get("spread", 0.0)) * 0.55
	# Ease back to 1 as well: gating this on spread > 0 left the caudal
	# widened after the camera moved off broadside.
	if _tail_pivot != null:
		_tail_pivot.scale.x = lerpf(_tail_pivot.scale.x,
			1.0 + float(cam_rel.get("spread", 0.0)) * 0.4, 1.0 - exp(-dt * 10.0))
	# No twin pectorals (#382): each side breathes on its own noise.
	_pose_t += dt
	var seed_i: int = get_instance_id() & 0xffff
	var pec_r_var: float = 1.0 + 0.12 * MotionNoise.value1(seed_i, _pose_t * 0.7)
	var pec_l_var: float = 1.0 + 0.12 * MotionNoise.value1(seed_i + 7919, _pose_t * 0.7)
	var turn_load: float = clampf(_last_yaw_rate * 0.12, -0.20, 0.20)
	# #284: pec rotation.z / .y a quarter cycle apart → elliptical tip path.
	var pec_ellipse: float = cos(_pec_phase) * pec_amp * 0.35 if FishEaseArcs.enabled else 0.0
	if _pec_right_pivot != null:
		_pec_right_pivot.rotation.z = sin(_pec_phase) * pec_amp * pec_r_var * (1.0 + turn_load) + pec_spread
		if FishEaseArcs.enabled:
			_pec_right_pivot.rotation.y = lerpf(_pec_right_pivot.rotation.y,
				pec_ellipse * pec_r_var, 1.0 - exp(-dt * 10.0))
	if _pec_left_pivot != null:
		_pec_left_pivot.rotation.z = -sin(_pec_phase + PI * 0.5) * pec_amp * pec_l_var * (1.0 - turn_load) - pec_spread
		if FishEaseArcs.enabled:
			_pec_left_pivot.rotation.y = lerpf(_pec_left_pivot.rotation.y,
				-cos(_pec_phase + PI * 0.5) * pec_amp * 0.35 * pec_l_var, 1.0 - exp(-dt * 10.0))
	# Pelvics (#379): slower, smaller flutter than the pectorals; hang more
	# vertical at rest so bottom fish can plant them (#380). Feelers trail
	# with a soft pitch lag instead of a rowing stroke.
	_pelvic_phase = Hydrodynamics.advance_phase(_pelvic_phase, pec_freq * 0.55, dt)
	var pelvic_amp: float = 0.12 + pec_amp * 0.25
	var pelvic_rest: float = 0.35 * (1.0 - clampf(speed / maxf(max_speed, 0.1), 0.0, 1.0))
	if ventral_feelers:
		pelvic_amp *= 0.55
		pelvic_rest = 0.15
	if _pelvic_right_pivot != null:
		_pelvic_right_pivot.rotation.z = sin(_pelvic_phase) * pelvic_amp + pelvic_rest * 0.15
		_pelvic_right_pivot.rotation.x = pelvic_rest + sin(_pelvic_phase * 0.7) * pelvic_amp * 0.4
	if _pelvic_left_pivot != null:
		_pelvic_left_pivot.rotation.z = -sin(_pelvic_phase + PI * 0.4) * pelvic_amp - pelvic_rest * 0.15
		_pelvic_left_pivot.rotation.x = pelvic_rest + sin(_pelvic_phase * 0.7 + 0.5) * pelvic_amp * 0.4
	_step_soft_chains(dt)
	FishPhase2Pose.apply_channel_order(self, dt)
	FishPhase2Pose.apply_spit_retake(self, dt)
	FishPhase2Pose.apply_sucker_rasp(self, dt)
	FishPhase2Pose.apply_fin_edge_thickness(self)
	FishPhase2Pose.apply_feeler_probe(self, dt, [])
	FishAnticipation.apply_tail_cock(self)
	FishAnticipation.apply_freeze_pose(self)
	FishAnticipation.apply_c_start(self)
	FishAnticipation.apply_s_start(self)
	FishAnticipation.apply_fixate_hold(self)
	FishAnticipation.apply_court_pose(self)
	FishAnticipation.apply_threat_pose(self)
	FishAnticipation.apply_pre_gulp_pose(self)
	FishAnticipation.apply_takeoff_pose(self)
	# One settled head pitch after every pose writer. Without this, gulp /
	# takeoff / bite / station lerps stacked and never returned — pug faces.
	if _head_pivot != null:
		var pitch_tgt: float = float(get_meta("_head_pitch_gulp", 0.0)) \
			+ float(get_meta("_head_pitch_brake", 0.0)) \
			+ float(get_meta("_head_pitch_station", 0.0)) \
			+ float(get_meta("_head_pitch_takeoff", 0.0)) \
			+ float(get_meta("_head_pitch_bite", 0.0))
		pitch_tgt = clampf(pitch_tgt, -0.4, 0.35)
		_head_pivot.rotation.x = lerpf(_head_pivot.rotation.x, pitch_tgt,
			1.0 - exp(-dt * 8.0))
		_head_pivot.scale = Vector3.ONE
		# Bite pitch is one-shot per brain tick; clear so it doesn't stick.
		if absf(float(get_meta("_head_pitch_bite", 0.0))) > 0.001:
			set_meta("_head_pitch_bite",
				lerpf(float(get_meta("_head_pitch_bite", 0.0)), 0.0, 1.0 - exp(-dt * 4.0)))

	# ---- Idle fidgets: shimmy / substrate-flash micro-gestures ----
	# Applied as transient roll/wiggle on the bank pivot, layered over banking.
	if _fidget_remaining > 0.0 and _bank_pivot != null:
		var fphase: float = _fidget_remaining * 18.0
		if _fidget_kind == 1:      # shimmy: quick low-amplitude body shiver
			_bank_pivot.rotation.z += sin(fphase) * 0.12
		elif _fidget_kind == 3:    # substrate flash: a fast half-roll
			_bank_pivot.rotation.z += sin(fphase * 0.7) * 0.5

	# ---- Courtship body pulse ----
	# Subtle scale shimmy that reads as "puffing up" during display.
	# Independent of swim_phase so the pulse doesn't lock to the tail
	# wag. Stronger for males during display, biggest during the sync
	# window. Amplitude now scales with _courtship_intensity so the
	# puffing builds gradually toward the spawn flash.
	if _bank_pivot != null:
		var display_amp: float = 0.0
		if _courtship_flare:
			var base_amp: float = 0.03 if sex == 0 else 0.015
			display_amp = base_amp + _courtship_intensity * (0.05 if sex == 0 else 0.025)
		if _courtship_sync:
			display_amp += 0.08
		if display_amp > 0.0:
			_courtship_pulse_phase += dt * 7.0
			var pulse: float = 1.0 + sin(_courtship_pulse_phase) * display_amp
			# Apply differentially: width swells more than length so the
			# fish reads as fuller-bodied, not stretched.
			_display_scale = Vector3(pulse, pulse * 0.6 + 0.4, 1.0)
		elif not _display_scale.is_equal_approx(Vector3.ONE):
			# Ease back to normal scale when not displaying.
			_display_scale = _display_scale.lerp(Vector3.ONE, 1.0 - exp(-dt * 6.0))
		# Pufferfish startle puffing (#35): puffers swell briefly when startled, then relax.
		var puff_scale := Vector3.ONE
		if species in ["pea_puffer", "pufferfish", "figure_eight_puffer", "figure_eight"]:
			var puff_target: float = 1.0 if (_startle_remaining > 0.0 or spooked > 0.55) else 0.0
			var puff_rate: float = 5.5 if puff_target > _puffer_inflate else 1.4
			_puffer_inflate = lerpf(_puffer_inflate, puff_target, 1.0 - exp(-dt * puff_rate))
			if _puffer_inflate > 0.005:
				puff_scale = Vector3(
					1.0 + _puffer_inflate * 0.42,
					1.0 + _puffer_inflate * 0.34,
					1.0 + _puffer_inflate * 0.14)
		# The bank pivot's scale also carries the body proportions, so every
		# layer multiplies onto them instead of overwriting them.
		_bank_pivot.scale = _body_proportions * _display_scale * _affect_scale * puff_scale

	_update_motion_quiet()
	_tick_eye_shine(dt)
	_tick_night_wash(dt)
	_tick_sick_sheen()
	_tick_fin_damage(dt)
	_push_wave_phase()
	_sanitize_posture_pivot(_bank_pivot)
	_sanitize_posture_pivot(_tail_pivot)
	_sanitize_posture_pivot(_body_mid_pivot)
	_sanitize_posture_pivot(_head_pivot)
	if not transform.is_finite() or not scale.is_finite():
		_repair_motion_state()


# Life-stage, stress and display all use this writer. It runs once per
# rendered frame (never in integration substeps), easing the wash before
# admitting a changed color to the GPU at at most 10 Hz.

func _tick_fauna_body_color(dt: float) -> void:
	if _cached_meshes.is_empty() or _dying:
		return
	_fed_glow = maxf(0.0, _fed_glow - dt)
	_fauna_color_t -= dt
	var target_due: bool = _fauna_color_t <= 0.0
	if target_due:
		_pigment_target_cached = _pigment_target()
	var flush: float = clampf((stress - 0.40) / 0.60, 0.0, 1.0)
	# Visual easing is bounded on a stalled frame; biological time is intact.
	var blend: float = 1.0 - exp(-minf(maxf(dt, 0.0), 0.10) * 1.6)
	_pigment_state = _pigment_state.lerp(_pigment_target_cached, blend)
	_pigment_flush = lerpf(_pigment_flush, flush, blend)
	if not target_due:
		return
	_fauna_color_t = 0.10
	_refresh_distance_read()
	_prepare_group_wash()
	if _group_stamp_now() != _group_stamp:
		_group_stamp = _group_stamp_now()
		_pigment_written = Vector4(-1, -1, -1, -1)
	_write_fauna_pigment()


func _shy_k() -> float:
	return clampf(1.0 - _known_s / (3.0 * 864.0), 0.0, 1.0)


func _pigment_target() -> Vector4:
	var flare: float = 0.0
	if _courtship_flare and sex == 0 and _courtship_intensity > 0.05:
		flare = 0.58 if _courtship_sync else _courtship_intensity * 0.42
	flare = maxf(flare, _lb_sigmoid * 0.35) + _relief_pulse * 0.14
	# #312: colour moves with pose — display brightens, alert darkens, sleep pales.
	if current_mode == Mode.COURT or _lb_sigmoid > 0.1 or _courtship_flare or partner != null:
		flare = maxf(flare, 0.8)
	var pallor: float = clampf((stress - 0.4) / 0.5, 0.0, 1.0) * 0.5
	pallor = clampf(pallor + spooked * 0.28 + clampf(-mood, 0.0, 1.0) * 0.18, 0.0, 0.75)
	if _asleep:
		pallor = clampf(pallor + 0.22, 0.0, 0.85)
		flare *= 0.35
	elif stress > 0.35 or _startle_remaining > 0.0 or spooked > 0.2:
		# Alert darken (pigment maturity channel rises → darker wash).
		pallor = maxf(0.0, pallor - 0.12)
	if sex == 0:
		if rank_within_species > 0.65:
			flare = maxf(flare, 0.45)
		elif rank_within_species < 0.35:
			pallor = clampf(pallor + 0.18, 0.0, 0.75)
	if _species_lower_src != species:
		_species_lower_src = species
		_species_lower_cached = species.to_lower()
	var species_l: String = _species_lower_cached
	var shy: float = _shy_k()
	if shy > 0.02:
		pallor = maxf(pallor, shy * 0.48)
	if species_l.contains("tetra") or species_l.contains("pencil"):
		var day: float = SimGate.daylight(sim, 1.0)
		if day < 0.28:
			pallor = maxf(pallor, lerpf(0.42, 0.1, day / 0.28))
	if _fed_glow > 0.0:
		flare = maxf(flare, 0.28)
	var aged: float = smoothstep(0.80, 1.05, age / maxf(max_age_s, 0.001))
	var maturity_wash: float = 1.0 - _color_maturity
	if stress > 0.35 and not _asleep:
		maturity_wash = clampf(maturity_wash + 0.12, 0.0, 1.0)
	return Vector4(maturity_wash, aged, clampf(flare, 0.0, 0.8), pallor)


func _species_wants_adipose_nub() -> bool:
	var n: String = species.to_lower()
	if n.contains("cory"):
		return true
	return _colour_family() == "tetra" or n == "glassdart" \
		or n.contains("pencil") or n.contains("nannostomus")


func _colour_family() -> String:
	var n: String = species.to_lower()
	if n.contains("tetra") or n.contains("rasbora") or n == "danio" or n == "glowlight" \
			or n == "scissortail" or n == "lambchop":
		return "tetra"
	if n.contains("cory") or n.contains("loach") or n.contains("cat") or n.contains("pleco") \
			or n.contains("garra") or n == "synodontis":
		return "cat"
	if _reads_as_cichlid() or n == "oscar" or n == "discus" or n == "frontosa" \
			or n == "severum" or n == "flowerhorn" or n == "angelfish" \
			or n == "yellow_lab" or n == "demasoni" or n == "acei" or n == "peacock" \
			or n == "jewel" or n == "convict" or n == "apisto":
		return "cichlid"
	return "other"


func _reads_as_cichlid() -> bool:
	var species_name: String = species.to_lower()
	return species_name.contains("cichlid") or species_name.contains("angel") or species_name.contains("discus") \
		or species_name.contains("krib") or species_name.contains("oscar") or species_name.contains("apisto") \
		or species_name.contains("firemouth") or species_name.contains("flowerhorn") or species_name.contains("convict") \
		or species_name.contains("ram")


func _bonded_pair() -> bool:
	if partner == null or not is_instance_valid(partner):
		return false
	if partner.partner != self or not _reads_as_cichlid():
		return false
	return true


func _predator_nearby() -> bool:
	if sim == null or snail_predator or shrimp_predator:
		return false
	var seen: int = 0
	for other in sim.fish:
		if seen >= 36:
			break
		seen += 1
		if other == self or not is_instance_valid(other):
			continue
		var foe: Fish = other as Fish
		if foe == null or not (foe.snail_predator or foe.shrimp_predator):
			continue
		if global_position.distance_squared_to(foe.global_position) < 12.25:
			return true
	return false


func _prepare_group_wash() -> void:
	_group_grow = 1.0
	if maturity == MATURITY_FRY or maturity == MATURITY_JUVENILE:
		_group_grow = clampf(_color_maturity, 0.0, 1.0)
	_group_school = 0.0
	if schooling_strength > 0.4 and maturity != MATURITY_FRY:
		if _boids_neighbor_count >= 3:
			_group_school = 1.0
		elif _boids_neighbor_count <= 0:
			_group_school = -1.0
	_group_pair = _bonded_pair()
	_group_feed = false
	if sim != null:
		var fed: int = int(sim.get("_last_feed_unix"))
		if fed > 0 and int(Time.get_unix_time_from_system()) - fed < 25:
			_group_feed = true
	_group_edge = 0.0
	if is_territorial and home_radius > 0.3 and not is_inf(home_x):
		var dx: float = global_position.x - home_x
		var dz: float = global_position.z - home_z
		var edge: float = sqrt(dx * dx + dz * dz) / home_radius
		if edge > 0.72:
			_group_edge = clampf((edge - 0.72) / 0.28, 0.0, 1.0)
	_group_clean = false
	if maturity != MATURITY_FRY and _find_nearest_cleaner(1.15) != null:
		_group_clean = true
		_cleaner_hold = 0.45
	_group_fear = _predator_nearby()
	_group_night = SimGate.daylight(sim, 1.0)
	_group_young = maturity == MATURITY_FRY or maturity == MATURITY_JUVENILE
	_group_family = _colour_family()
	_group_breed = (_group_family == "cichlid" and (_courtship_flare or _lb_sigmoid > 0.3) \
		and (species == "ram" or species == "krib" or species == "convict" or species == "firemouth")) \
		or (guards_clutch and partner != null)
	_refresh_host_tint()


func _group_stamp_now() -> int:
	var stamp: int = int(_group_school * 3.0) + int(_group_edge * 4.0)
	if _group_pair:
		stamp += 16
	if _group_feed:
		stamp += 32
	if _group_clean:
		stamp += 64
	if _group_fear:
		stamp += 128
	stamp += int(_group_grow * 5.0) * 256
	if _host_tint.v > 0.05:
		stamp += 512
	return stamp


func _apply_group_wash(painted: Color, original: Color, role: String) -> Color:
	var kept_hue: float = painted.h
	if _group_grow < 0.98:
		if role == "eye":
			painted = painted.darkened((1.0 - _group_grow) * 0.5)
		else:
			painted.s *= lerpf(0.2, 1.0, _group_grow)
			painted.v = lerpf(minf(original.v + 0.22, 0.92), painted.v, _group_grow)
			if maturity == MATURITY_FRY:
				painted.a = lerpf(0.36, original.a, _group_grow)
	if role != "eye":
		if _group_school > 0.0:
			painted.v = lerpf(painted.v, 0.55, 0.16)
		elif _group_school < 0.0:
			painted.v *= 0.88
		if _group_pair:
			painted.v = minf(painted.v * 1.08, 1.0)
			painted.s = minf(painted.s * 1.06, 1.0)
		if _group_feed:
			painted.s = minf(painted.s * 1.05, 1.0)
		if _group_edge > 0.0:
			painted.v *= 1.0 - _group_edge * 0.14
		if _group_clean:
			painted.s *= 0.7
			painted.v = minf(painted.v * 1.1, 1.0)
		if _group_fear:
			painted.s *= 0.88
			painted.v *= 0.94
		if _host_tint.v > 0.05:
			painted = painted.lerp(_host_tint, 0.2)
		if maturity == MATURITY_FRY and role != "eye":
			var stage: float = clampf(_color_maturity, 0.0, 1.0)
			if stage < 0.3:
				painted = Color(0.86, 0.88, 0.84, painted.a)
			elif stage < 0.55 and painted.v < 0.6:
				painted = painted.lerp(Color8(96, 64, 40), 0.5)
			elif stage < 0.8:
				painted.s *= 0.4
		if _group_young:
			match species:
				"oscar":
					painted = painted.lerp(Color8(36, 32, 24), 0.4)
				"clown_loach":
					painted.v = minf(painted.v * 1.1, 1.0)
				"frontosa":
					painted = painted.lerp(Color8(16, 20, 32), 0.3)
				"discus":
					painted.s *= 0.5
		if _group_breed and painted.r > painted.b * 0.9:
			painted.s = minf(painted.s * 1.16, 1.0)
		if _group_night < 0.32:
			if _group_family == "tetra":
				painted.v = minf(painted.v * 1.06, 1.0)
				painted.s *= 0.88
			elif _group_family == "cichlid":
				painted.v *= 0.86
	painted.h = kept_hue
	return painted


func _write_fauna_pigment(force: bool = false) -> void:
	var delta: Vector4 = (_pigment_state - _pigment_written).abs()
	if not force and maxf(maxf(delta.x, delta.y), maxf(delta.z, delta.w)) < 0.008 \
			and absf(_pigment_flush - _pigment_flush_written) < 0.008:
		return
	_pigment_written = _pigment_state
	_pigment_flush_written = _pigment_flush
	_prepare_group_wash()
	for child in _cached_meshes:
		if child is VoxelBatch.Handle:
			var handle: VoxelBatch.Handle = child
			if not handle.alive:
				continue
			var original: Color = FaunaVoxelBuilder.handle_orig_color(handle)
			var linear_pigment: bool = bool(handle.get_meta("linear_pigment", false))
			if linear_pigment:
				original = original.linear_to_srgb()
			var painted: Color = FishPigment.compose(original,
				_pigment_state, _pigment_flush, accent_color, base_color)
			if gravid_spot and _lb_sigmoid > 0.45 and original.v < base_color.v * 0.72:
				painted = painted.darkened(0.2 * _lb_sigmoid)
			painted = _distance_color(handle, painted)
			if handle.has_meta("fry_glint"):
				if maturity == MATURITY_FRY:
					FaunaVoxelBuilder.set_handle_color(handle, Color8(250, 255, 242))
				continue
			var role: String = str(handle.get_meta("lod_role", "body")) if handle.has_meta("lod_role") else "body"
			painted = _apply_group_wash(painted, original, role)
			if linear_pigment:
				painted = painted.srgb_to_linear()
			if maturity == MATURITY_FRY and role != "eye" and painted.a < original.a - 0.04:
				handle.set_color(painted)
			else:
				FaunaVoxelBuilder.set_handle_color(handle, painted)


func _update_maturity() -> void:
	var t := age / max_age_s
	if t < 0.1:
		maturity = MATURITY_FRY
	elif t < 0.3:
		maturity = MATURITY_JUVENILE
	elif t < 0.85:
		maturity = MATURITY_ADULT
	else:
		maturity = MATURITY_SENESCENT
	_sync_fry_glint_visibility()
	# Color maturity: smooth ramp from 0 (newborn, pale) to 1 (full adult
	# coloration). Fry start at 0, reach ~0.5 at juvenile stage boundary,
	# and hit 1.0 well before adulthood. The curve front-loads color gain
	# so the transition from "washed out" to "getting color" is visible
	# early and the last 30% of juvenile life looks nearly adult.
	_color_maturity = clampf(t / 0.28, 0.0, 1.0)


func motion_agitation_display() -> float:
	if sim == null or not sim.has_method("sim_tick_blend"):
		return motion_agitation
	return lerpf(motion_agitation_snap, motion_agitation, sim.sim_tick_blend())


# ---- Boids ----

func _uses_topological_schooling() -> bool:
	return _MotionWaveScript.uses_wave(self)


# #349: nearest live conspecific motor phase for partial draft lock (or -1).
func _nearest_conspecific_motor_phase() -> float:
	if not MindBoidsBuffer.has_outputs_for(self):
		return -1.0
	var idx: int = MindBoidsBuffer.index_for(self)
	if idx < 0:
		return -1.0
	var best_d2: float = 1.6 * 1.6
	var best_phase: float = -1.0
	for t in MindBoidsBuffer.N_TOPO:
		var ni: int = MindBoidsBuffer.topo_neighbor_at(idx, t)
		if ni < 0:
			continue
		var nf: Node = MindBoidsBuffer.fish_refs[ni]
		if nf == null or not is_instance_valid(nf):
			continue
		if String(nf.get("species")) != species:
			continue
		var d2: float = global_position.distance_squared_to(nf.global_position)
		if d2 >= best_d2:
			continue
		best_d2 = d2
		best_phase = float(nf.get("_motor_phase"))
	return best_phase


func _flank_neighbor_weight(to_neighbor: Vector3) -> float:
	if to_neighbor.length_squared() < 1e-6:
		return 1.0
	var align: float = absf(heading.normalized().dot(to_neighbor.normalized()))
	return 1.0 + MindBoidsBuffer.flank_bias * (1.0 - align)


func _boids(neighbors: Array, tightness: float = 1.0, separation_mult: float = 1.0) -> Vector3:
	# Improved schooling. Three rules (sep + ali + coh) with three upgrades:
	#   1. View cone - a fish ignores conspecifics outside ~120° of its forward
	#      heading. You can't school with fish behind you.
	#   2. Position prediction - alignment + cohesion target where neighbors
	#      WILL be (current pos + velocity * lookahead), not where they ARE.
	#      This causes the school to anticipate turns and look more cohesive.
	#   3. Speed matching - the fish drives toward the school's average speed
	#      so the whole group cruises together.
	#
	# Returns a steering vector that, added to the brain's target_velocity,
	# nudges this fish into formation. The vector's magnitude scales with how
	# urgently the fish needs to school (tightness).
	if neighbors.is_empty():
		_boids_neighbor_count = 0
		_boids_shared_focus = ""
		_boids_shared_sal = 0.0
		return Vector3.ZERO

	_boids_shared_focus = ""
	_boids_shared_sal = 0.0

	const LOOKAHEAD: float = 0.4         # seconds of future-prediction
	const VIEW_DOT_THRESHOLD: float = -0.4  # cos(~115°) - rear blind spot

	var sep := Vector3.ZERO
	var ali := Vector3.ZERO
	var coh := Vector3.ZERO
	var school_speed_sum: float = 0.0
	var count_conspecific: int = 0
	var effective_sep_radius: float = separation_radius * separation_mult / tightness
	var sep_r2: float = effective_sep_radius * effective_sep_radius
	var batch_idx: int = -1
	var use_batch: bool = MindBoidsBuffer.has_outputs_for(self)
	if use_batch:
		batch_idx = MindBoidsBuffer.index_for(self)
		use_batch = batch_idx >= 0
	if use_batch:
		sep = MindBoidsBuffer.sep_accum[batch_idx]
		ali = MindBoidsBuffer.ali_accum[batch_idx]
		coh = MindBoidsBuffer.coh_center[batch_idx]
		count_conspecific = MindBoidsBuffer.neighbor_counts[batch_idx]
		school_speed_sum = float(MindBoidsBuffer.school_speed_milli[batch_idx]) / 1000.0
	else:
		var topo_d2: PackedFloat32Array = PackedFloat32Array()
		topo_d2.resize(MindBoidsBuffer.N_TOPO)
		var topo_fish: Array[Fish] = []
		topo_fish.resize(MindBoidsBuffer.N_TOPO)
		var topo_n: int = 0
		var use_topo: bool = _uses_topological_schooling()
		for n in neighbors:
			if not n is Fish or n == self:
				continue
			var f: Fish = n
			var diff: Vector3 = position - f.position
			var d2: float = diff.length_squared()
			if d2 < 1e-4:
				continue
			if use_topo:
				if f.species != species:
					if d2 < sep_r2:
						var sep_push: Vector3 = diff
						if mouth_orientation == 0:
							sep_push.y *= 0.38
						elif mouth_orientation == 1:
							sep_push.y *= 0.55
						sep += sep_push.normalized() / maxf(sqrt(d2), 0.1)
					continue
				if absf(diff.y) > maxf(home_y_radius, f.home_y_radius) * 2.4:
					continue
				if heading.dot((-diff).normalized()) < VIEW_DOT_THRESHOLD:
					continue
				if topo_n < MindBoidsBuffer.N_TOPO:
					topo_d2[topo_n] = d2
					topo_fish[topo_n] = f
					topo_n += 1
				else:
					var worst: int = 0
					for k in range(1, MindBoidsBuffer.N_TOPO):
						if topo_d2[k] > topo_d2[worst]:
							worst = k
					if d2 < topo_d2[worst]:
						topo_d2[worst] = d2
						topo_fish[worst] = f
				continue
			if d2 < sep_r2:
				var sep_push: Vector3 = diff
				if mouth_orientation == 0:
					sep_push.y *= 0.38
				elif mouth_orientation == 1:
					sep_push.y *= 0.55
				var defer: float = 1.0
				if f.species == species and f.rank_within_species > rank_within_species + 0.12:
					defer = 1.6
				if not grudges.is_empty() and f.id != "" and grudges.has(f.id):
					defer = maxf(defer, 1.8)
				sep += sep_push.normalized() / maxf(sqrt(d2), 0.1) * defer
			if f.species != species:
				continue
			if absf(diff.y) > maxf(home_y_radius, f.home_y_radius) * 2.4:
				continue
			var to_neighbor: Vector3 = -diff
			var dot_v: float = heading.dot(to_neighbor.normalized())
			if dot_v < VIEW_DOT_THRESHOLD:
				continue
			var predicted_pos: Vector3 = f.position + f.velocity * LOOKAHEAD
			ali += f.heading
			coh += predicted_pos
			school_speed_sum += f.speed
			count_conspecific += 1
			if absf(diff.y) < maxf(home_y_radius, 0.35) * 0.85:
				sep.y += signf(-diff.y) * 0.28
		if use_topo:
			count_conspecific = topo_n
			for t in range(topo_n):
				var f: Fish = topo_fish[t]
				if f == null:
					continue
				var diff: Vector3 = position - f.position
				var d2: float = diff.length_squared()
				var to_neighbor: Vector3 = -diff
				var flank_w: float = _flank_neighbor_weight(to_neighbor)
				if d2 < sep_r2:
					var sep_push: Vector3 = diff
					if mouth_orientation == 0:
						sep_push.y *= 0.38
					elif mouth_orientation == 1:
						sep_push.y *= 0.55
					var defer: float = 1.0
					if f.rank_within_species > rank_within_species + 0.12:
						defer = 1.6
					if not grudges.is_empty() and f.id != "" and grudges.has(f.id):
						defer = maxf(defer, 1.8)
					sep += sep_push.normalized() * (1.0 / maxf(sqrt(d2), 0.12)) * flank_w * defer
				var predicted_pos: Vector3 = f.position + f.velocity * LOOKAHEAD
				ali += f.heading * flank_w
				coh += predicted_pos * flank_w
				school_speed_sum += f.speed * flank_w
				if absf(diff.y) < maxf(home_y_radius, 0.35) * 0.85:
					sep.y += signf(-diff.y) * 0.28 * flank_w

	# Leader tracking + friendship still need the neighbor list.
	var best_lead: float = lead_score
	var leader_pos: Vector3 = Vector3.ZERO
	var have_leader: bool = false
	var friend_pull: Vector3 = Vector3.ZERO
	var friend_w: float = 0.0

	for n in neighbors:
		if not n is Fish or n == self:
			continue
		var f: Fish = n
		var diff: Vector3 = position - f.position
		var d2: float = diff.length_squared()
		if d2 < 1e-4:
			continue
		if use_batch and d2 < sep_r2 and f.species == species:
			var defer: float = 1.0
			if f.rank_within_species > rank_within_species + 0.12:
				defer = 1.6
			if not grudges.is_empty() and f.id != "" and grudges.has(f.id):
				defer = maxf(defer, 1.8)
			if defer > 1.01:
				var sep_push: Vector3 = diff
				if mouth_orientation == 0:
					sep_push.y *= 0.38
				elif mouth_orientation == 1:
					sep_push.y *= 0.55
				sep += sep_push.normalized() / maxf(sqrt(d2), 0.1) * (defer - 1.0)
		if f.species != species:
			continue
		if f.lead_score > best_lead and d2 < 16.0:
			best_lead = f.lead_score
			leader_pos = f.position + f.velocity * 0.4
			have_leader = true
		if not bonds.is_empty() and f.id != "":
			var aff: float = float(bonds.get(f.id, 0.0))
			if aff > 0.1 and d2 > 0.36:
				friend_pull += (f.position - position).normalized() * aff
				friend_w += aff
			if aff >= 0.35 and f._workspace_ignited and f.attention_focus != "":
				var sal: float = aff * 0.55
				if sal > _boids_shared_sal:
					_boids_shared_sal = sal
					_boids_shared_focus = f.attention_focus

	var steer := sep * 2.85

	if count_conspecific > 0:
		ali /= float(count_conspecific)
		coh /= float(count_conspecific)
		var school_avg_speed: float = school_speed_sum / float(count_conspecific)
		var ali_strength: float = 1.15 if swim_pattern == "school" else 0.72
		if sim != null and sim.has_method("sync_polarization"):
			var pol: float = float(sim.sync_polarization())
			ali_strength *= TopdownMotion.polarization_align_boost(pol)
			tightness *= 1.0 + TopdownMotion.polarization_tightness(pol) * 0.35
		var density_factor: float = 1.0
		if not _uses_topological_schooling():
			if count_conspecific >= 6:
				density_factor = 0.42
			elif count_conspecific >= 4:
				density_factor = 0.62
			elif count_conspecific >= 3:
				density_factor = 0.80
		var equalize: float = sqrt(float(MindBoidsBuffer.N_TOPO) / maxf(float(count_conspecific), 1.0))
		var coh_strength: float = (0.82 if swim_pattern == "school" else 0.58) \
				* tightness * density_factor * equalize
		# Alignment: steer toward avg heading.
		if ali.length() > 0.001:
			steer += ali.normalized() * ali_strength
		# Cohesion: steer toward predicted center of mass + a stable personal
		# slot so conspecifics fan out around the group instead of stacking.
		var slot_angle: float = float(get_instance_id() % 360) * 0.174532925
		var slot_r: float = clampf(separation_radius * (2.35 if swim_pattern == "school" else 3.1) \
				/ maxf(tightness, 0.7), 0.7, 2.6)
		var formation_slot: Vector3 = Vector3(
			cos(slot_angle) * slot_r,
			sin(float(get_instance_id() % 127) * 0.11) * slot_r * 0.35,
			sin(slot_angle) * slot_r
		)
		# #186: slow drift so slots never settle into a lattice.
		formation_slot = MotionStaging.formation_drift(self, formation_slot, _motor_phase)
		var to_center: Vector3 = coh + formation_slot - position
		to_center.y *= 0.52
		if to_center.length() > 0.001:
			steer += to_center.normalized() * coh_strength
	# Leader following: a follower biases toward the leader's predicted
		# position. The more clearly someone out-leads us, the stronger the pull.
		if have_leader:
			var to_leader: Vector3 = leader_pos - position
			to_leader.y *= 0.5
			if to_leader.length() > 0.6 and to_leader.length_squared() > 1e-4:
				var fan: float = (best_lead - lead_score + motion_lead_boost) * 0.9
				if to_leader.length() > 1.2:
					fan *= 1.18
				steer += to_leader.normalized() * fan
		# Jockeying for the core (#21) — timid fish push inward, bold fish margin.
		if _uses_topological_schooling() and count_conspecific >= 3:
			var to_c_j: Vector3 = coh - position
			to_c_j.y = 0.0
			if to_c_j.length_squared() > 0.05:
				var margin_pref: float = lerpf(0.42, -0.28, _trait("boldness"))
				steer += to_c_j.normalized() * margin_pref * 0.35
		# Marginal-fish opacity — hull fish swim faster back into the body.
		var to_c: Vector3 = coh - position
		to_c.y = 0.0
		var edge_dist: float = to_c.length()
		if _uses_topological_schooling() and count_conspecific >= 3:
			var enclosed: float = clampf(float(count_conspecific) / float(MindBoidsBuffer.N_TOPO), 0.0, 1.0)
			if enclosed < 0.55:
				steer += to_c.normalized() * 0.38 * (1.0 - enclosed)
			elif edge_dist > 2.2:
				steer += to_c.normalized() * 0.42
			elif edge_dist > 0.05 and edge_dist < 1.35:
				steer -= to_c.normalized() * 0.28
		elif edge_dist > 2.2 and count_conspecific >= 4:
			steer += to_c.normalized() * 0.42
		elif edge_dist > 0.05 and edge_dist < 1.35:
			steer -= to_c.normalized() * 0.28
		# Vacuole / torus — hollow center under high tightness + stress.
		if tightness > 1.65 and edge_dist < slot_r * 0.55:
			steer -= to_c.normalized() * 0.35
		# #288: shared turning centre — consistent curvature around the school CoM.
		if ali.length_squared() > 1e-4 and swim_pattern == "school":
			steer += FishEaseArcs.school_turn_centre_steer(self, coh, ali, slot_r)
		# Speed matching: soft nudge only. Personal bouts own pace; startle
		# still propagates through MotionSchool.speed_match_weight (#086).
		var speed_delta: float = school_avg_speed - speed
		var match_w: float = MotionSchool.speed_match_weight(
			swim_pattern, _bout_kind, _bout_env, burst_remaining,
			_startle_remaining, motion_agitation)
		steer += heading * clampf(speed_delta * match_w, -0.18, 0.18)

	# Friendship cohesion (applies even outside a formal school count).
	if friend_w > 0.01:
		steer += (friend_pull / friend_w).normalized() * clampf(friend_w, 0.0, 1.0) * 0.5

	if sim != null and TopdownMotion.pond_active:
		if sim.has_method("density_wave_push_at"):
			steer += sim.density_wave_push_at(position) * 1.35
		if sim.has_method("flock_split_pull") and count_conspecific >= 3:
			steer += sim.flock_split_pull(get_instance_id(), position) * 0.38
		if sim.has_method("conduct_anchor_pull"):
			steer += sim.conduct_anchor_pull(position) * 0.48

	_boids_neighbor_count = count_conspecific
	return steer


# Smooth biological color maturity, updated by _update_maturity().
var _color_maturity: float = 0.0


# Initialise a newly built or restored body before its first rendered frame.
# Live age/emotion changes use _tick_fauna_body_color rather than resetting
# whole-body materials from separate simulation timers.
func _apply_maturity_color() -> void:
	_pigment_state = _pigment_target()
	_pigment_flush = clampf((stress - 0.40) / 0.60, 0.0, 1.0)
	_write_fauna_pigment(true)


# Portrait previews (Creature Creator, Life Library) freeze a freshly built
# fish. init_genome derives maturity from age, so without this the portrait
# keeps a newborn's washed-out body and a newcomer's shy pallor for good.
func pose_as_adult_portrait() -> void:
	age = maxf(max_age_s, 1.0) * 0.5
	_known_s = 3.0 * 864.0
	_update_maturity()
	_apply_maturity_color()


func _all_meshes(node: Node) -> Array:
	var out: Array = []
	for c in node.get_children():
		if c is MeshInstance3D:
			out.append(c)
		out.append_array(_all_meshes(c))
	return out


func _world_node() -> Node:
	if sim == null or not is_instance_valid(sim):
		return null
	if sim.has_method("world_node"):
		return sim.world_node()
	return sim.get_parent()


func _fauna_tier_scale(raw: float, lo: float, hi: float, tiers: PackedFloat32Array) -> float:
	var t: float = clampf(raw, lo, hi)
	var step: float = (hi - lo) / float(maxi(tiers.size() - 1, 1))
	var idx: float = (t - lo) / step
	var lo_i: int = int(floor(idx))
	var hi_i: int = mini(lo_i + 1, tiers.size() - 1)
	return lerpf(tiers[lo_i], tiers[hi_i], idx - float(lo_i))


func _fauna_runtime() -> Dictionary:
	var cfg: Node = tank_cfg()
	if cfg == null:
		return {
			"schooling": 1.0,
			"separation": 1.0,
			"wander": 1.0,
			"speed": 1.0,
			"pulse_on": true,
			"pulse_amp": 0.15,
			"mourning": true,
			"glance": true,
		}
	var schooling_raw: float = float(cfg.fauna_schooling_mult)
	var separation_raw: float = float(cfg.fauna_separation_mult)
	var wander_raw: float = float(cfg.fauna_wander_mult)
	var speed_raw: float = float(cfg.fauna_speed_mult)
	return {
		"schooling": _fauna_tier_scale(
			schooling_raw, 0.0, 2.0,
			PackedFloat32Array([0.05, 0.55, 1.0, 1.45, 1.95])),
		"separation": _fauna_tier_scale(
			separation_raw, 0.5, 2.0,
			PackedFloat32Array([0.72, 1.0, 1.38, 1.85])),
		"wander": _fauna_tier_scale(
			wander_raw, 0.0, 2.0,
			PackedFloat32Array([0.08, 0.48, 1.0, 1.65, 2.45])),
		"speed": _fauna_tier_scale(
			speed_raw, 0.5, 2.0,
			PackedFloat32Array([0.62, 1.0, 1.32, 1.72])),
		"pulse_on": bool(cfg.fauna_school_pulse_enabled) and not bool(cfg.reduced_motion),
		"pulse_amp": float(cfg.fauna_school_pulse_amplitude),
		"mourning": bool(cfg.fauna_mourning_enabled),
		"glance": bool(cfg.fauna_player_glance_enabled),
	}


func _tank_home_spread_xz() -> float:
	# Horizontal jitter for per-fish home anchors — scales with tank width so
	# large footprints seed patrol zones across the whole volume.
	var w := _world_node()
	if w == null:
		return 1.8
	var hw: float = float(w.get("TANK_HALF_W")) if w.get("TANK_HALF_W") != null else 4.0
	var hd: float = float(w.get("TANK_HALF_D")) if w.get("TANK_HALF_D") != null else 4.0
	return clampf(maxf(hw, hd) * 0.30, 2.0, 6.5)


func _tank_is_dome() -> bool:
	var w := _world_node()
	return w != null and str(w.get("TANK_SHAPE")) == "sphere"


func _water_surface_y() -> float:
	var w := _world_node()
	if w != null and w.get("WATER_HEIGHT") != null:
		return float(w.WATER_HEIGHT)
	if sim != null and sim.get("substrate_top_y") != null:
		return float(sim.substrate_top_y) + 5.0
	return home_y + 4.0


func _water_column_height() -> float:
	var w := _world_node()
	if w != null and w.get("WATER_HEIGHT") != null and w.get("SUBSTRATE_DEPTH") != null:
		return maxf(1.0, float(w.WATER_HEIGHT) - float(w.SUBSTRATE_DEPTH))
	if sim != null and sim.get("substrate_top_y") != null:
		return maxf(1.0, 5.0)
	return 5.0


# Boundary + collision-avoidance steering now lives in FishLocomotion (#1 / 0C).
# These stay as thin delegates so Tier-0 / Tier-0.1 call sites are unchanged.
func _wall_avoid(_b: AABB) -> Vector3:
	return FishLocomotion.wall_avoid(self, _b)


func _local_clearance_push(neighbors: Array, plants: Array) -> Vector3:
	return FishLocomotion.local_clearance_push(self, neighbors, plants)


func _hardscape_clearance_push() -> Vector3:
	return FishLocomotion.hardscape_clearance_push(self)


func _find_breeding_partner(neighbors: Array) -> Fish:
	# Same-species, opposite sex, available, healthy, within 3 units.
	# Among valid candidates, prefer the one with the best *attractiveness*
	# score = local fitness + lower distance bonus + breed_count bias.
	# This strengthens selection pressure: robust, less-stressed, well-fed
	# fish pair more often and pass those traits forward.
	var best: Fish = null
	var best_score: float = -INF
	for n in neighbors:
		if not is_instance_valid(n) or not n is Fish:
			continue
		var f: Fish = n
		if not _mate_candidate_available(f):
			continue
		# Assortative mating: lineages prefer their own subspecies.
		if subspecies_id != "" and f.subspecies_id != "" and subspecies_id != f.subspecies_id:
			if _behavior_rng().randf() > 0.06:
				continue
		var d2: float = f.position.distance_squared_to(position)
		# Lower distance is better, more breed_count is better, and fitter
		# candidates have a stronger mate-choice advantage.
		var fitness: float = _mate_fitness_score(f)
		var score: float = -d2 * 0.6 + sqrt(float(f.breed_count)) * 0.4 + fitness * 2.5
		if score > best_score:
			best_score = score
			best = f
	return best


func _mate_fitness_score(f: Fish) -> float:
	var stress_score: float = 1.0 - clampf(f.stress, 0.0, 1.0)
	var hunger_score: float = 1.0 - clampf(f.hunger, 0.0, 1.0)
	var energy_score: float = clampf(f.energy, 0.0, 1.0)
	var size_score: float = clampf(
		f.growth_factor / maxf(0.01, f.max_growth), 0.0, 1.0)
	var vivid_score: float = (_color_vibrancy(f.base_color)
		+ _color_vibrancy(f.accent_color)) * 0.5
	var habitat_score: float = _habitat_trait_match_score(f)
	return stress_score * 0.35 + energy_score * 0.25 + hunger_score * 0.20 \
		+ size_score * 0.10 + vivid_score * 0.03 + habitat_score * 0.07


func _color_vibrancy(c: Color) -> float:
	var cmax: float = maxf(c.r, maxf(c.g, c.b))
	var cmin: float = minf(c.r, minf(c.g, c.b))
	if cmax <= 0.0001:
		return 0.0
	return clampf((cmax - cmin) / cmax, 0.0, 1.0)


func _habitat_trait_match_score(f: Fish) -> float:
	if sim == null:
		return 0.5
	var world: Node = _world_node()
	if world == null or not world.has_method("habitat_profile_at"):
		return 0.5
	var hv: Variant = world.habitat_profile_at(f.position)
	if not (hv is Dictionary):
		return 0.5
	var h: Dictionary = hv
	var cover: float = float(h.get("cover", 0.0))
	var edge: float = float(h.get("edge", 0.5))
	var depth: float = float(h.get("depth", 0.5))
	var score: float = 0.5
	if cover > 0.45:
		if f.armor_plates:
			score += 0.16
		if f.has_barbels:
			score += 0.09
		if f.body_shape == "compressed" or f.body_shape == "anguilliform":
			score += 0.08
	if edge < 0.35:
		if f.body_shape == "fusiform":
			score += 0.10
		if f.schooling_strength > 0.9:
			score += 0.10
	if depth > 0.65 and f.mouth_orientation == 1:
		score += 0.12
	elif depth < 0.35 and f.mouth_orientation == -1:
		score += 0.12
	return clampf(score, 0.0, 1.0)


func _short_subspecies_tag(subspecies: String) -> String:
	if subspecies == "" or subspecies == species:
		return ""
	var parts: PackedStringArray = subspecies.split(".")
	var tail: String = parts[parts.size() - 1] if parts.size() > 0 else subspecies
	return tail.right(4)


func _founder_divergence_score(genome: Dictionary) -> int:
	var lib: Node = AppServices.tank_config()
	if lib == null or not lib.SPECIES_LIBRARY.has(species):
		return 0
	var template: Dictionary = lib.SPECIES_LIBRARY[species].get("genome", {})
	var score: int = 0
	if int(genome.get("tail_shape", 0)) != int(template.get("tail_shape", 0)):
		score += 1
	if (not not genome.get("has_barbels", false)) != (not not template.get("has_barbels", false)):
		score += 1
	if (not not genome.get("armor_plates", false)) != (not not template.get("armor_plates", false)):
		score += 1
	if (not not genome.get("snout_pointed", false)) != (not not template.get("snout_pointed", false)):
		score += 1
	if String(genome.get("body_shape", "fusiform")) != String(template.get("body_shape", "fusiform")):
		score += 1
	if absf(float(genome.get("body_elongation", 1.0))
			- float(template.get("body_elongation", 1.0))) > 0.25:
		score += 1
	if absf(float(genome.get("body_depth_factor", 1.0))
			- float(template.get("body_depth_factor", 1.0))) > 0.35:
		score += 1
	if absf(float(genome.get("eye_size_factor", 1.0))
			- float(template.get("eye_size_factor", 1.0))) > 0.35:
		score += 1
	if absf(float(genome.get("jaw_claw_size", 0.0))
			- float(template.get("jaw_claw_size", 0.0))) > 0.25:
		score += 1
	if absf(float(genome.get("size_potential", 1.0))
			- float(template.get("size_potential", 1.0))) > 0.28:
		score += 1
	return score


func _subspecies_signature(genome: Dictionary) -> String:
	var q_e: int = int(round(clampf(float(genome.get("body_elongation", 1.0)), 0.55, 1.7) * 10.0))
	var q_d: int = int(round(clampf(float(genome.get("body_depth_factor", 1.0)), 0.55, 1.9) * 10.0))
	var q_eye: int = int(round(clampf(float(genome.get("eye_size_factor", 1.0)), 0.5, 1.8) * 10.0))
	var q_claw: int = int(round(clampf(float(genome.get("jaw_claw_size", 0.0)), 0.0, 1.2) * 10.0))
	return "%s%d%d%d%d%d%s%s%d" % [
		String(genome.get("body_shape", "f")).left(1),
		int(genome.get("tail_shape", 0)),
		1 if genome.get("has_barbels", false) else 0,
		1 if genome.get("armor_plates", false) else 0,
		q_e,
		q_d,
		str(q_eye),
		"h" if genome.get("snout_pointed", false) else "n",
		q_claw,
	]


func _derive_subspecies_id(mate: Fish, child_genome: Dictionary) -> String:
	var base: String = species
	var a: String = subspecies_id if subspecies_id != "" else species
	var b: String = mate.subspecies_id if mate.subspecies_id != "" else species
	if a == b and _behavior_rng().randf() < 0.92:
		base = a
	elif _behavior_rng().randf() < 0.55:
		base = a
	else:
		base = b
	var divergence: int = _founder_divergence_score(child_genome)
	if divergence >= 3:
		return "%s.%s" % [species, _subspecies_signature(child_genome)]
	return base


func _plant_graze_y(p: Plant) -> float:
	if p.has_method("graze_target_world_y"):
		return p.graze_target_world_y()
	return p.top_world_y()


func _find_nearest_plant(plants: Array, max_dist: float) -> Plant:
	var best: Plant = null
	var best_d2: float = max_dist * max_dist
	var candidates: Array = SimGate.query_plants_in_radius(sim, position, max_dist, plants)
	for p in candidates:
		if not is_instance_valid(p) or p.biomass() <= 0:
			continue
		var top_pos: Vector3 = (p as Plant).global_position
		top_pos.y = _plant_graze_y(p as Plant)
		var d2: float = top_pos.distance_squared_to(position)
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


func _find_nearest_floater(world: Node, max_dist: float) -> FloatingPlant:
	var best: FloatingPlant = null
	var best_d2: float = max_dist * max_dist
	if world == null or not world.has_method("query_floaters_in_radius"):
		return null
	for fp in world.query_floaters_in_radius(position, max_dist):
		if not is_instance_valid(fp) or not (fp is FloatingPlant):
			continue
		var floater: FloatingPlant = fp
		if floater.turion_buried or floater.biomass() < 0.15:
			continue
		if floater.graze_palatability() < 0.2 and _behavior_rng().randf() > 0.2:
			continue
		var top_pos: Vector3 = floater.global_position
		top_pos.y = _water_surface_y() - 0.06
		var d2: float = top_pos.distance_squared_to(position)
		if d2 < best_d2:
			best_d2 = d2
			best = floater
	return best


func _find_nearest_tall_plant(plants: Array, max_dist: float, min_biomass: int) -> Plant:
	# Fish only nibble plants that are at least min_biomass voxels tall.
	# Spares saplings + carpets. Prefer open canopy flowers when hungry.
	var best: Plant = null
	var best_d2: float = max_dist * max_dist
	var candidates: Array = SimGate.query_plants_in_radius(sim, position, max_dist, plants)
	for p in candidates:
		if not is_instance_valid(p) or p.biomass() < min_biomass:
			continue
		if p.has_method("graze_palatability"):
			if float(p.graze_palatability()) < 0.22 and _behavior_rng().randf() > 0.15:
				continue
		var top_pos: Vector3 = (p as Plant).global_position
		top_pos.y = _plant_graze_y(p as Plant)
		var d2: float = top_pos.distance_squared_to(position)
		if p.has_method("has_grazeable_flower") and p.has_grazeable_flower():
			d2 *= 0.35
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


# Used by SimDriver when this fish breeds with a partner.
@warning_ignore("shadowed_variable")
# Paints one lateral pattern motif onto the body, reshaped by the continuous
# pattern modulators so each lineage reads uniquely. Called once for the primary
# pattern_type and again (faintly) for an optional secondary motif so two motifs
# can co-exist. `strength` (1.0 primary, <1 secondary) scales prominence;
# `seg_count` is the number of body mid-segments.
func _paint_scale_rows(body: Node3D, v: float, seg_count: int, _mat_scale) -> void:
	if seg_count <= 0 or pattern_density < 0.18:
		return
	var interval: int = clampi(int(round(3.0 - pattern_density * 2.0)), 1, 3)
	var scale_col: Color = marking_color if _marking_color_set else accent_color
	for row in 2:
		var nudge: float = v * 0.5 if row == 1 else 0.0
		var row_col: Color = scale_col.lightened(0.03) if row == 1 else scale_col.darkened(0.03)
		var row_mat := _make_mat(row_col)
		for i in seg_count:
			if (i + row) % interval != 0:
				continue
			for xs in [-1.0, 1.0]:
				_add_voxel_to(body, Vector3(xs * v * 0.52, v * (0.02 + float(row) * 0.1), i * v + nudge),
					Vector3(v * 0.06, v * 0.08, v * 0.4), row_mat)


# Stable 31-bit hash of this fish's identity. Used by the scatter patterns so
# the same individual rebuilds an identical coat every load, while two fish of
# the same species still differ. Falls back to the instance id for fish that
# have not been assigned a persistent id yet (previews, the creator panel).
func _pattern_hash() -> int:
	var src: String = id if id != "" else str(get_instance_id())
	var h: int = 2166136261
	for i in src.length():
		h = (h ^ src.unicode_at(i)) & 0xFFFFFFFF
		h = (h * 16777619) & 0xFFFFFFFF
	return (h ^ (h >> 15)) & 0x7FFFFFFF


# Per-individual bilateral deviation, derived from _pattern_hash() so it is
# stable for a given fish and uncorrelated between siblings. Magnitudes are
# deliberately small (a few percent) — the goal is that a shoal stops reading
# as one mesh repeated, not that anything looks deformed.
func _individual_asymmetry() -> Dictionary:
	var h: int = _pattern_hash()
	# 0..1 draws from successive LCG steps of the id hash.
	h = (h * 1103515245 + 12345) & 0x7FFFFFFF
	var d0: float = float(h % 1000) / 1000.0
	h = (h * 1103515245 + 12345) & 0x7FFFFFFF
	var d1: float = float(h % 1000) / 1000.0
	h = (h * 1103515245 + 12345) & 0x7FFFFFFF
	var d2: float = float(h % 1000) / 1000.0
	# One pectoral runs up to 7% longer than the other, in either direction.
	var lean: float = (d0 - 0.5) * 0.14
	return {
		"pec_r": 1.0 + lean,
		"pec_l": 1.0 - lean,
		"eye_lift": (d1 - 0.5) * 0.06,
		"nick": d2 > 0.80,
		"nick_side": 1.0 if d1 > 0.5 else -1.0,
		"nick_y": (d0 - 0.5) * 0.5,
	}


func _paint_lateral_pattern(ptype: int, body: Node3D, v: float, seg_count: int,
		mat_a, mat_m, strength: float) -> void:
	if ptype <= 0 or seg_count <= 0:
		return
	var sizem: float = 0.6 + pattern_scale * 0.8
	var thickm: float = (0.58 + pattern_intensity * 0.84) * strength
	var seg: int = clampi(int(ceil(float(seg_count) * pattern_coverage)), 1, seg_count)
	var i0: int = 0
	if strength < 0.95:
		i0 = maxi(1, int(seg / 2.0))
	var count_j: int = int(round(float((_pattern_hash() % 5) - 2) *
		clampf(float(_saved_genome.get("pattern_variation", 1.0)), 0.0, 1.0)))
	seg = clampi(seg + count_j, 1, seg_count)
	if i0 >= seg:
		i0 = maxi(0, seg - 1)
	var dens: float = pattern_density
	var mat_edge = _make_mat(base_color.darkened(0.35 + pattern_contrast * 0.45))
	match ptype:
		1:
			# Horizontal stripe; a dense genotype adds a second lower line.
			# The line dips toward the tail, following the spine.
			var mat_mid = _make_mat(base_color.lerp(accent_color, 0.45))
			for i in range(i0, seg):
				var stripe_y: float = -float(i) * v * 0.055
				for xs in [-1.0, 1.0]:
					_add_voxel_to(body, Vector3(xs * v * 0.5, stripe_y, i * v),
						Vector3(v * 0.15 * sizem, v * 0.35 * thickm, v * 0.9 * sizem), mat_a)
					if not bar_edged:
						_add_voxel_to(body, Vector3(xs * v * 0.48, stripe_y + v * 0.16, i * v),
							Vector3(v * 0.1 * sizem, v * 0.1, v * 0.7 * sizem), mat_mid)
			if dens > 0.62:
				for i in range(i0, seg):
					for xs in [-1.0, 1.0]:
						_add_voxel_to(body, Vector3(xs * v * 0.5, -v * 0.32 - float(i) * v * 0.03, i * v),
							Vector3(v * 0.12 * sizem, v * 0.22 * thickm, v * 0.85 * sizem), mat_a)
		2:
			# Spots: rows scale with density. Size comes from the fish's hash.
			var rows: int = clampi(1 + int(round(maxf(0.0, dens - 0.34) * 3.0)), 1, 3)
			var spot_h: int = _pattern_hash()
			for i in range(maxi(i0, 1), seg):
				spot_h = (spot_h * 1103515245 + 12345) & 0x7FFFFFFF
				var spot_s: float = 0.72 + float(spot_h % 100) / 100.0 * 0.55
				for r in rows:
					var dy: float = (0.0 if rows <= 1
						else (float(r) / float(rows - 1) - 0.5) * v * 0.6)
					for xs in [-1.0, 1.0]:
						var flank_z: float = i * v + (v * 0.12 if xs > 0.0 else -v * 0.08)
						_add_voxel_to(body, Vector3(xs * v * 0.5, dy, flank_z),
							Vector3(v * 0.15 * sizem * spot_s, v * 0.3 * sizem * spot_s, v * 0.3 * sizem * spot_s), mat_a)
		3:
			# Vertical bars, widest at the back and narrower toward the belly.
			var mat_mid_bar = _make_mat(base_color.lerp(accent_color, 0.4))
			for i in range(i0, seg):
				for xs in [-1.0, 1.0]:
					_add_voxel_to(body, Vector3(xs * v * 0.5, v * 0.28, i * v),
						Vector3(v * 0.15 * sizem, v * 0.55 * thickm, v * 0.32 * sizem), mat_a)
					_add_voxel_to(body, Vector3(xs * v * 0.5, -v * 0.22, i * v),
						Vector3(v * 0.14 * sizem, v * 0.36 * thickm, v * 0.16 * sizem), mat_a)
					if not bar_edged:
						_add_voxel_to(body, Vector3(xs * v * 0.46, v * 0.05, i * v),
							Vector3(v * 0.08, v * 0.2, v * 0.1), mat_mid_bar)
					if bar_edged:
						for zoff_edge in [-v * 0.22 * sizem, v * 0.22 * sizem]:
							_add_voxel_to(body, Vector3(xs * v * 0.5, 0, i * v + zoff_edge),
								Vector3(v * 0.16 * sizem, v * 1.02 * thickm, v * 0.06), mat_edge)
		4:
			# Two-tone lateral band (tetra): bright upper marking + darker lower shadow.
			for i in seg:
				for xs in [-1.0, 1.0]:
					_add_voxel_to(body, Vector3(xs * v * 0.5, v * 0.22, i * v),
						Vector3(v * 0.16 * sizem, v * 0.42 * thickm, v * 0.95 * sizem), mat_m)
					_add_voxel_to(body, Vector3(xs * v * 0.5, -v * 0.28, i * v),
						Vector3(v * 0.15 * sizem, v * 0.38 * thickm, v * 0.95 * sizem), mat_a)
		5:
			# Rear-flank wedge (rasbora): tapering block over the rear segments.
			for i in range(1, seg):
				var wedge_h: float = v * (1.0 - 0.32 * float(i - 1)) * thickm
				for xs in [-1.0, 1.0]:
					_add_voxel_to(body, Vector3(xs * v * 0.46, -v * 0.1, i * v + v * 0.2),
						Vector3(v * 0.16 * sizem, maxf(wedge_h, v * 0.1), v * 0.7 * sizem), mat_m)
		6:
			# Reticulated net: a grid of accent dots; density adds rows.
			var cell: float = clampf(pattern_scale, 0.45, 1.6)
			var grid: Array = ([-0.3 * cell, 0.0, 0.3 * cell] if dens < 0.66
				else [-0.36 * cell, -0.12 * cell, 0.12 * cell, 0.36 * cell])
			for i in seg:
				for gy in grid:
					var zjit: float = 0.0 if int(roundf(float(gy) * 10.0)) % 2 == 0 else v * 0.3
					for xs in [-1.0, 1.0]:
						_add_voxel_to(body, Vector3(xs * v * 0.5, v * float(gy), i * v + zjit),
							Vector3(v * 0.14 * sizem, v * 0.14 * sizem, v * 0.14 * sizem), mat_a)
		7:
			# Marbled / mottled: irregular blotches; density adds more.
			var blotch: Array = [
				Vector3(0.5, 0.2, 0.1), Vector3(0.5, -0.25, 1.1), Vector3(0.5, 0.05, 2.0),
			]
			if dens > 0.6:
				blotch.append(Vector3(0.5, 0.3, 1.6))
				blotch.append(Vector3(0.5, -0.1, 0.6))
			for b in blotch:
				for xs in [-1.0, 1.0]:
					_add_voxel_to(body,
						Vector3(xs * v * float(b.x), v * float(b.y), v * float(b.z)),
						Vector3(v * 0.16 * sizem, v * 0.34 * sizem, v * 0.4 * sizem), mat_m)
		8:
			# Head-band / mask: a dark bar across the front of the body.
			for xs in [-1.0, 1.0]:
				_add_voxel_to(body, Vector3(xs * v * 0.5, 0, 0),
					Vector3(v * 0.16 * sizem, v * 1.0 * thickm, v * 0.45 * sizem), mat_m)
		9:
			# Ocellus: dark centre, pale ring, mid-tone outer ring.
			var mid_ring = _make_mat(base_color.lerp(accent_color, 0.35))
			var pale_ring = _make_mat(base_color.lightened(0.28))
			var dark_core = _make_mat(base_color.darkened(0.55))
			for i in range(i0, seg):
				for xs in [-1.0, 1.0]:
					_add_voxel_to(body, Vector3(xs * v * 0.48, v * 0.05, i * v),
						Vector3(v * 0.16 * sizem, v * 0.42 * sizem, v * 0.42 * sizem), mid_ring)
					_add_voxel_to(body, Vector3(xs * v * 0.51, v * 0.05, i * v),
						Vector3(v * 0.14 * sizem, v * 0.26 * sizem, v * 0.26 * sizem), pale_ring)
					_add_voxel_to(body, Vector3(xs * v * 0.54, v * 0.05, i * v),
						Vector3(v * 0.12 * sizem, v * 0.12 * sizem, v * 0.12 * sizem), dark_core)
		10:
			# Lateral line — a pale dotted seam (palettized neuromast read).
			var step: int = clampi(2 - int(round(dens)), 1, 2)
			for i in range(i0, seg, step):
				var line_y: float = -float(i) * v * 0.04
				for xs in [-1.0, 1.0]:
					_add_voxel_to(body, Vector3(xs * v * 0.54, line_y, i * v),
						Vector3(v * 0.08 * sizem, v * 0.08 * sizem, v * 0.22 * sizem),
						_make_mat(base_color.lightened(0.28 + pattern_intensity * 0.12)))
		11:
			# Rosette / leopard: a pale core ringed by a darker annulus. Two
			# concentric voxels read as a rosette once the palette quantizer
			# has crushed them to 2 flat colors — the same trick real
			# pixel-art uses for a big cat's coat.
			var ring_mat = _make_mat(base_color.darkened(0.30 + pattern_contrast * 0.40))
			var core_mat = _make_mat(
				(marking_color if _marking_color_set else accent_color).lightened(0.18))
			var rows_r: int = 1 if dens < 0.55 else 2
			for i in seg:
				for r in rows_r:
					var ry: float = 0.0 if rows_r <= 1 else (float(r) - 0.5) * v * 0.52
					for xs in [-1.0, 1.0]:
						_add_voxel_to(body, Vector3(xs * v * 0.5, ry, i * v),
							Vector3(v * 0.15 * sizem, v * 0.40 * sizem, v * 0.40 * sizem),
							ring_mat)
						_add_voxel_to(body, Vector3(xs * v * 0.53, ry, i * v),
							Vector3(v * 0.13 * sizem, v * 0.20 * sizem, v * 0.20 * sizem),
							core_mat)
		12:
			# Chevron / zigzag: dashes that alternate above and below the
			# midline so the flank reads as a running V-series (pike, killifish,
			# many Aphyosemion). Amplitude tracks intensity.
			var amp: float = v * (0.16 + 0.30 * pattern_intensity)
			for i in seg:
				var up: bool = i % 2 == 0
				for xs in [-1.0, 1.0]:
					_add_voxel_to(body,
						Vector3(xs * v * 0.5, amp if up else -amp, i * v),
						Vector3(v * 0.15 * sizem, v * 0.44 * thickm, v * 0.34 * sizem), mat_a)
					_add_voxel_to(body,
						Vector3(xs * v * 0.5, (-amp if up else amp) * 0.45, i * v + v * 0.30),
						Vector3(v * 0.14 * sizem, v * 0.30 * thickm, v * 0.26 * sizem), mat_m)
		13:
			# Countershading ramp: four thin bands stepping dorsal->ventral
			# from the top tone to the belly tone. No hard motif at all — this
			# is the smooth "photographic" morph that makes a shoal of stripes
			# and spots look less uniform.
			var bands: int = 4
			var top_c: Color = base_color.darkened(0.34 + pattern_contrast * 0.30)
			var bot_c: Color = base_color.lightened(0.30 + pattern_contrast * 0.22)
			for bi in bands:
				var f: float = float(bi) / float(bands - 1)
				var band_mat = _make_mat(top_c.lerp(bot_c, f))
				var by: float = lerpf(v * 0.46, -v * 0.46, f)
				for i in seg:
					for xs in [-1.0, 1.0]:
						_add_voxel_to(body, Vector3(xs * v * 0.5, by, i * v),
							Vector3(v * 0.12 * sizem, v * 0.26, v * 0.95), band_mat)
		14:
			# Constellation speckle: fine pale dots scattered by a stable hash
			# of this fish's id, so every individual carries its own star-map
			# and siblings never stamp identically. Deterministic — a reload
			# rebuilds the exact same scatter.
			var h: int = _pattern_hash()
			var dots: int = clampi(4 + int(round(dens * 8.0)), 4, 12)
			var speck_col: Color = (marking_color if _marking_color_set else accent_color).lightened(0.34)
			var speck_mat: Material = VoxelMat.make_emissive(speck_col)
			for d in dots:
				h = (h * 1103515245 + 12345) & 0x7FFFFFFF
				# Span the same z range the other motifs use — segment centres
				# run 0..(seg-1)*v; going to seg*v would drop a speck a whole
				# voxel past the last body segment.
				var dz: float = float(h % 1000) / 1000.0 * float(maxi(seg - 1, 1)) * v
				h = (h * 1103515245 + 12345) & 0x7FFFFFFF
				var dy: float = (float(h % 1000) / 1000.0 - 0.5) * v * 1.05
				h = (h * 1103515245 + 12345) & 0x7FFFFFFF
				var ds: float = v * (0.09 + 0.09 * float(h % 100) / 100.0) * sizem
				for xs in [-1.0, 1.0]:
					_add_voxel_to(body, Vector3(xs * v * 0.52, dy, dz),
						Vector3(v * 0.11 * sizem, ds, ds), speck_mat)
		_:
			pass


@warning_ignore("shadowed_variable")
func produce_offspring_genome(partner: Fish) -> Dictionary:
	# Mix parental traits with moderate mutation so color + size drift is
	# visible across 3-5 generations. Heritable: color, accent color,
	# voxel scale (size), max_speed, lifespan, preferred Y layer.
	var mix := 0.5
	var color_muta := 0.18   # noticeable hue jiggle per generation
	var size_muta := 0.06    # size drift; capped within reasonable bounds
	var lerp_random_base := Color(_behavior_rng().randf(), _behavior_rng().randf(), _behavior_rng().randf())
	var lerp_random_accent := Color(_behavior_rng().randf(), _behavior_rng().randf(), _behavior_rng().randf())
	var new_size: float = (adult_voxel_scale + partner.adult_voxel_scale) * 0.5 \
		+ _behavior_rng().randf_range(-size_muta, size_muta) * adult_voxel_scale
	# Hold size in a reasonable band so mutation can't shrink/grow the species
	# unboundedly across generations.
	new_size = clampf(new_size, adult_voxel_scale * 0.6, adult_voxel_scale * 1.5)
	# Phenotype inheritance: average parents + small mutation, clamped.
	var new_fin: float = clampf(
		(fin_length_factor + partner.fin_length_factor) * 0.5 + _behavior_rng().randf_range(-0.12, 0.12),
		0.6, 1.6)
	var new_elong: float = clampf(
		(body_elongation + partner.body_elongation) * 0.5 + _behavior_rng().randf_range(-0.10, 0.10),
		0.65, 1.55)
	var new_depth: float = clampf(
		(body_depth_factor + partner.body_depth_factor) * 0.5 + _behavior_rng().randf_range(-0.10, 0.10),
		0.7, 1.4)
	var new_head: float = clampf(
		(head_proportion + partner.head_proportion) * 0.5 + _behavior_rng().randf_range(-0.08, 0.08),
		0.7, 1.3)
	var new_dorsal: float = clampf(
		(dorsal_height_factor + partner.dorsal_height_factor) * 0.5 + _behavior_rng().randf_range(-0.12, 0.12),
		0.6, 1.6)
	var new_fork: float = clampf(
		(tail_fork_depth + partner.tail_fork_depth) * 0.5 + _behavior_rng().randf_range(-0.10, 0.10),
		0.5, 1.5)
	var new_size_potential: float = clampf(
		(size_potential + partner.size_potential) * 0.5 + _behavior_rng().randf_range(-0.12, 0.15),
		0.6, 2.4)
	var new_jaw_claw: float = clampf(
		(jaw_claw_size + partner.jaw_claw_size) * 0.5 + _behavior_rng().randf_range(-0.12, 0.18),
		0.0, 1.2)
	# Expanded morphology inheritance: continuous traits average + jitter,
	# clamped to the same bounds init_genome enforces.
	var new_body_width: float = clampf(
		(body_width_factor + partner.body_width_factor) * 0.5 + _behavior_rng().randf_range(-0.10, 0.10),
		0.5, 1.8)
	var new_snout_len: float = clampf(
		(snout_length_factor + partner.snout_length_factor) * 0.5 + _behavior_rng().randf_range(-0.10, 0.12),
		0.5, 2.5)
	var new_dorsal_len: float = clampf(
		(dorsal_length_factor + partner.dorsal_length_factor) * 0.5 + _behavior_rng().randf_range(-0.10, 0.12),
		0.5, 2.2)
	var new_nuchal: float = clampf(
		(nuchal_hump + partner.nuchal_hump) * 0.5 + _behavior_rng().randf_range(-0.08, 0.10),
		0.0, 1.0)
	# Discrete fin / sucker traits stay in the lineage with rare flips.
	var new_second_dorsal: bool = (second_dorsal if _behavior_rng().randf() < 0.96
		else (partner.second_dorsal if _behavior_rng().randf() < 0.5 else not second_dorsal))
	var new_ventral_sucker: bool = (ventral_sucker if _behavior_rng().randf() < 0.97
		else (partner.ventral_sucker if _behavior_rng().randf() < 0.5 else not ventral_sucker))
	# Barbel count drifts ±1 occasionally; clamped 0..8.
	var new_barbel_count: int = clampi(
		int(round((barbel_count + partner.barbel_count) * 0.5))
		+ ((_behavior_rng().randi() % 3 - 1) if _behavior_rng().randf() < 0.12 else 0), 0, 8)
	# Pattern: usually inherits from one parent, small chance to mutate to
	# any pattern (0-9, now incl. reticulated / marbled / mask / ocellated).
	var new_pattern: int = pattern_type if _behavior_rng().randf() < 0.5 else partner.pattern_type
	if _behavior_rng().randf() < 0.06:
		new_pattern = _behavior_rng().randi() % 10
	# Dots: average then small jitter, clamped 0-4.
	var new_dots: int = clampi(
		int((color_dot_count + partner.color_dot_count) * 0.5 + _behavior_rng().randf_range(-1.0, 1.0)),
		0, 4)
	# Continuous pattern modulators: average parents + jitter, clamped. These let
	# a lineage's markings drift wider/finer/bolder over generations so siblings
	# diverge into visibly distinct faces.
	var new_pat_scale: float = clampf(
		(pattern_scale + partner.pattern_scale) * 0.5 + _behavior_rng().randf_range(-0.12, 0.12), 0.0, 1.0)
	var new_pat_intensity: float = clampf(
		(pattern_intensity + partner.pattern_intensity) * 0.5 + _behavior_rng().randf_range(-0.12, 0.12), 0.0, 1.0)
	var new_pat_density: float = clampf(
		(pattern_density + partner.pattern_density) * 0.5 + _behavior_rng().randf_range(-0.12, 0.12), 0.0, 1.0)
	var new_pat_coverage: float = clampf(
		(pattern_coverage + partner.pattern_coverage) * 0.5 + _behavior_rng().randf_range(-0.10, 0.10), 0.2, 1.0)
	var new_pat_contrast: float = clampf(
		(pattern_contrast + partner.pattern_contrast) * 0.5 + _behavior_rng().randf_range(-0.12, 0.12), 0.0, 1.0)
	# Secondary motif: usually inherited from a parent; a rare new overlay can
	# emerge, seeding two-pattern phenotypes that compound over later generations.
	var new_pat_type_b: int = pattern_type_b if _behavior_rng().randf() < 0.6 else partner.pattern_type_b
	var new_pat_blend: float = clampf(
		(pattern_blend + partner.pattern_blend) * 0.5 + _behavior_rng().randf_range(-0.08, 0.08), 0.0, 1.0)
	if new_pat_type_b < 0 and _behavior_rng().randf() < 0.04:
		new_pat_type_b = _behavior_rng().randi() % 10
		new_pat_blend = _behavior_rng().randf_range(0.2, 0.5)
	# Previously species-locked silhouette/lifestyle genes can now drift at
	# low rates, letting lineages branch into visibly new forms over long runs.
	var prey_pressure: float = 0.0
	if sim != null:
		var fish_n: float = maxf(1.0, float(sim.fish.size()))
		var shrimp_n: float = float(sim.shrimp.size())
		var snail_n: float = 0.0
		var sn_root: Variant = sim.get("snails_root")
		if sn_root != null and is_instance_valid(sn_root):
			snail_n = float((sn_root as Node).get_child_count())
		prey_pressure = clampf((shrimp_n * 0.7 + snail_n * 0.9) / (fish_n * 3.2), 0.0, 1.0)
	var predator_mut_boost: float = prey_pressure * 0.08
	var new_snail_predator: bool = (snail_predator if _behavior_rng().randf() < (0.985 - predator_mut_boost)
		else (partner.snail_predator if _behavior_rng().randf() < 0.5 else not snail_predator))
	var new_shrimp_predator: bool = (shrimp_predator if _behavior_rng().randf() < (0.985 - predator_mut_boost)
		else (partner.shrimp_predator if _behavior_rng().randf() < 0.5 else not shrimp_predator))
	var new_algae_grazer: bool = (algae_grazer if _behavior_rng().randf() < 0.985
		else (partner.algae_grazer if _behavior_rng().randf() < 0.5 else not algae_grazer))
	var new_livebearer: bool = (is_livebearer if _behavior_rng().randf() < 0.995
		else partner.is_livebearer)
	var new_guards_clutch: bool = (guards_clutch if _behavior_rng().randf() < 0.97
		else (partner.guards_clutch if _behavior_rng().randf() < 0.5 else not guards_clutch))
	var new_adipose_fin: bool = (adipose_fin if _behavior_rng().randf() < 0.985
		else (partner.adipose_fin if _behavior_rng().randf() < 0.5 else not adipose_fin))
	var new_snout_pointed: bool = (snout_pointed if _behavior_rng().randf() < 0.985
		else (partner.snout_pointed if _behavior_rng().randf() < 0.5 else not snout_pointed))
	var new_body_shape: String = body_shape if _behavior_rng().randf() < 0.86 else partner.body_shape
	if _behavior_rng().randf() < 0.04:
		var shapes: Array[String] = FishSpeciesData.allowed_shapes_for_clade(species, body_shape)
		new_body_shape = shapes[_behavior_rng().randi() % shapes.size()]
	var new_form_template: String = form_template if _behavior_rng().randf() < 0.85 else partner.form_template
	var new_mouth_orientation: int = (mouth_orientation if _behavior_rng().randf() < 0.93
		else partner.mouth_orientation if _behavior_rng().randf() < 0.5
		else clampi(mouth_orientation + (1 if _behavior_rng().randf() < 0.5 else -1), -1, 1))
	# Predator-branch morphology pressure. As prey pressure rises, predator
	# lineages get stronger selection toward specialized mouth/body forms.
	if new_snail_predator:
		new_mouth_orientation = clampi(
			maxi(new_mouth_orientation, 0)
			+ (1 if _behavior_rng().randf() < 0.45 + prey_pressure * 0.30 else 0),
			-1, 1)
		new_snout_pointed = new_snout_pointed or _behavior_rng().randf() < 0.58 + prey_pressure * 0.18
		new_head = clampf(new_head + _behavior_rng().randf_range(0.02, 0.07), 0.7, 1.5)
		if _behavior_rng().randf() < 0.50 + prey_pressure * 0.22:
			new_body_shape = "anguilliform"
	if new_shrimp_predator:
		if not new_snail_predator:
			new_mouth_orientation = clampi(
				mini(new_mouth_orientation, 0)
				- (1 if _behavior_rng().randf() < 0.32 + prey_pressure * 0.28 else 0),
				-1, 1)
		new_elong = clampf(new_elong + _behavior_rng().randf_range(0.01, 0.06), 0.85, 1.25)
		if _behavior_rng().randf() < 0.42 + prey_pressure * 0.20:
			new_body_shape = "fusiform"
	if new_snail_predator and new_shrimp_predator and _behavior_rng().randf() < 0.42 + prey_pressure * 0.25:
		new_body_shape = "globiform"
		new_snout_pointed = true
	var g: Dictionary = {
		"species": species,
		"base_color": FishPigment.blend_parents(base_color, partner.base_color, mix).lerp(
			lerp_random_base, color_muta),
		"accent_color": accent_color.lerp(partner.accent_color, mix).lerp(
			lerp_random_accent, color_muta * 0.7),
		# Tail color inherits like the others if either parent had one set.
		"tail_color": (tail_color if _tail_color_set else accent_color).lerp(
			partner.tail_color if partner._tail_color_set else partner.accent_color,
			mix).lerp(Color(_behavior_rng().randf(), _behavior_rng().randf(), _behavior_rng().randf()), color_muta * 0.5),
		# Marking color inherits the same way - keeps tetra bands / rasbora
		# wedges / gourami flanks coherent down a lineage.
		"marking_color": (marking_color if _marking_color_set else accent_color).lerp(
			partner.marking_color if partner._marking_color_set else partner.accent_color,
			mix).lerp(Color(_behavior_rng().randf(), _behavior_rng().randf(), _behavior_rng().randf()), color_muta * 0.5),
		"adult_voxel_scale": new_size,
		"size_potential": new_size_potential,
		"max_growth": clampf((max_growth + partner.max_growth) * 0.5 * _behavior_rng().randf_range(0.94, 1.06), 1.05, 2.8),
		"max_age_s": (max_age_s + partner.max_age_s) * 0.5
			+ _behavior_rng().randf_range(-25.0, 25.0) * LIFESPAN_SCALE,
		"lifespan_v": LIFESPAN_VERSION,
		"max_speed": (max_speed + partner.max_speed) * 0.5 + _behavior_rng().randf_range(-0.15, 0.15),
		"schooling_strength": (schooling_strength + partner.schooling_strength) * 0.5,
		"separation_radius": separation_radius,
		"herbivory": herbivory,
		"fecundity": fecundity,
		"clutch_size": clutch_size,
		"preferred_y": preferred_y + _behavior_rng().randf_range(-0.4, 0.4),
		"sex": _behavior_rng().randi() % 2,
		"generation": maxi(generation, partner.generation) + 1,
		"parent_lineage": "%s & %s" % [fish_name, partner.fish_name],
		"founder_hue": (base_color.h if fish_name != "" else partner.base_color.h),
		"fin_length_factor": new_fin,
		"body_elongation": new_elong,
		"body_depth_factor": new_depth,
		"head_proportion": new_head,
		"dorsal_height_factor": new_dorsal,
		"tail_fork_depth": new_fork,
		"pattern_type": new_pattern,
		"pattern_scale": new_pat_scale,
		"pattern_intensity": new_pat_intensity,
		"pattern_density": new_pat_density,
		"pattern_coverage": new_pat_coverage,
		"pattern_contrast": new_pat_contrast,
		"pattern_type_b": new_pat_type_b,
		"pattern_blend": new_pat_blend,
		"color_dot_count": new_dots,
		# Swim pattern + territory inheritance. Pattern usually stays in the
		# lineage; ~5% chance a fry tries a different niche. home_x/z drift
		# from the midpoint of the parents so siblings spread radially,
		# colonising different parts of the tank over generations.
		"swim_pattern": (swim_pattern if _behavior_rng().randf() < 0.95 else partner.swim_pattern),
		"home_x": clampf((home_x + partner.home_x) * 0.5 + _behavior_rng().randf_range(-2.0, 2.0),
			-10.0, 10.0),
		"home_y": clampf((home_y + partner.home_y) * 0.5 + _behavior_rng().randf_range(-0.4, 0.4),
			0.5, 7.5),
		"home_y_radius": clampf((home_y_radius + partner.home_y_radius) * 0.5
			+ _behavior_rng().randf_range(-0.12, 0.12), 0.3, 2.5),
		"home_z": clampf((home_z + partner.home_z) * 0.5 + _behavior_rng().randf_range(-2.0, 2.0),
			-8.0, 8.0),
		"home_radius": clampf((home_radius + partner.home_radius) * 0.5
			+ _behavior_rng().randf_range(-0.4, 0.4), 0.6, 7.0),
		"wander_strength": clampf((wander_strength + partner.wander_strength) * 0.5
			+ _behavior_rng().randf_range(-0.15, 0.15), 0.2, 2.0),
		"dart_chance": clampf((dart_chance + partner.dart_chance) * 0.5
			+ _behavior_rng().randf_range(-0.005, 0.005), 0.0, 0.08),
		"dart_speed_mult": clampf((dart_speed_mult + partner.dart_speed_mult) * 0.5
			+ _behavior_rng().randf_range(-0.10, 0.10), 1.0, 2.5),
		# Skeleton phenotype inheritance. Most params drift continuously;
		# the booleans (barbels, armor) flip at ~3% mutation rate so lineages
		# can occasionally lose / gain those features (driven speciation).
		"has_barbels": (has_barbels if _behavior_rng().randf() < 0.97
			else (partner.has_barbels if _behavior_rng().randf() < 0.5 else not has_barbels)),
		"armor_plates": (armor_plates if _behavior_rng().randf() < 0.97
			else (partner.armor_plates if _behavior_rng().randf() < 0.5 else not armor_plates)),
		"mouth_orientation": new_mouth_orientation,
		"tail_shape": (tail_shape if _behavior_rng().randf() < 0.94
			else partner.tail_shape if _behavior_rng().randf() < 0.5
			else _behavior_rng().randi() % 6),
		"hue_variation": (float(_saved_genome.get("hue_variation", 0.07))
			+ float(partner._saved_genome.get("hue_variation", 0.07))) * 0.5,
		"pattern_variation": (float(_saved_genome.get("pattern_variation", 1.0))
			+ float(partner._saved_genome.get("pattern_variation", 1.0))) * 0.5,
		"eye_sac_size": (eye_sac_size + partner.eye_sac_size) * 0.5,
		"dorsal_absent": dorsal_absent if _behavior_rng().randf() < 0.5 else partner.dorsal_absent,
		"double_tail": double_tail if _behavior_rng().randf() < 0.5 else partner.double_tail,
		"eye_size_factor": clampf((eye_size_factor + partner.eye_size_factor) * 0.5
			+ _behavior_rng().randf_range(-0.10, 0.10), 0.55, 1.7),
		"ventral_profile": clampf((ventral_profile + partner.ventral_profile) * 0.5
			+ _behavior_rng().randf_range(-0.08, 0.08), 0.55, 1.7),
		"back_arch": clampf((back_arch + partner.back_arch) * 0.5
			+ _behavior_rng().randf_range(-0.08, 0.08), 0.65, 1.6),
		# Lifestyle traits can mutate slowly to support niche shifts.
		"snail_predator": new_snail_predator,
		"shrimp_predator": new_shrimp_predator,
		"algae_grazer": new_algae_grazer,
		"is_livebearer": new_livebearer,
		"guards_clutch": new_guards_clutch,
		"dimorphism": clampf((dimorphism + partner.dimorphism) * 0.5 + _behavior_rng().randf_range(-0.05, 0.05), 0.0, 1.0),
		"sterile": sterile or partner.sterile or (_behavior_rng().randf() < 0.01),
		"viable": not (sterile or partner.sterile or (species != partner.species) or (_behavior_rng().randf() < 0.03)),
		# Silhouette traits. Most drift continuously; select booleans + shape
		# now mutate rarely to create emergent long-run morphology splits.
		"anal_fin_length_factor": clampf(
			(anal_fin_length_factor + partner.anal_fin_length_factor) * 0.5
			+ _behavior_rng().randf_range(-0.10, 0.10), 0.3, 2.0),
		"adipose_fin": new_adipose_fin,
		"snout_pointed": new_snout_pointed,
		"body_shape": new_body_shape,
		"form_template": new_form_template,
		"body_width_factor": new_body_width,
		"snout_length_factor": new_snout_len,
		"dorsal_length_factor": new_dorsal_len,
		"nuchal_hump": new_nuchal,
		"second_dorsal": new_second_dorsal,
		"ventral_sucker": new_ventral_sucker,
		"barbel_count": new_barbel_count,
		"jaw_claw_size": new_jaw_claw,
		# Ornamentation traits stay in the lineage with rare flips so a
		# bar-edged or eye-spotted founder line keeps its look but can drift.
		"bar_edged": (bar_edged if _behavior_rng().randf() < 0.97
			else (partner.bar_edged if _behavior_rng().randf() < 0.5 else not bar_edged)),
		"eye_spot": (eye_spot if _behavior_rng().randf() < 0.97
			else (partner.eye_spot if _behavior_rng().randf() < 0.5 else not eye_spot)),
		"eye_iris": (eye_iris if eye_iris != "" and _behavior_rng().randf() < 0.97
			else (partner.eye_iris if partner.eye_iris != "" else eye_iris)),
		"ventral_feelers": (ventral_feelers if _behavior_rng().randf() < 0.98
			else (partner.ventral_feelers if _behavior_rng().randf() < 0.5 else not ventral_feelers)),
		"finnage": clampf((finnage + partner.finnage) * 0.5
			+ _behavior_rng().randf_range(-0.08, 0.08), 1.0, 2.2),
		"labyrinth_breather": (labyrinth_breather if _behavior_rng().randf() < 0.99
			else partner.labyrinth_breather),
		"organism_type": "fish",
		"parent_keys": SpeciesLibScript.parent_keys_for_breeding([
			get_saved_genome(), partner.get_saved_genome(),
		]),
		"personality": _blend_offspring_personality(self, partner),
	}
	g["subspecies_id"] = _derive_subspecies_id(partner, g)
	if sim != null:
		EvolutionPressure.apply_fish_offspring(
			g, EvolutionPressure.sample_from_sim(sim, position))
	_apply_saltation(g)
	return g


# Rare, discontinuous "sport" mutations — the gasp moments. ~0.4% of offspring
# get a dramatic jump (albino, melanistic, xanthic, veil-fin, balloon body, or a
# bold disruptive overlay) that gradual drift would never produce. Tagged in the
# genome so discovery + future specimen cards can call them out.
func _apply_saltation(g: Dictionary) -> void:
	if _behavior_rng().randf() > 0.004:
		return
	var kinds: Array[String] = ["albino", "melanistic", "leucistic", "xanthic", "veil",
		"balloon", "disruptive"]
	var kind: String = kinds[_behavior_rng().randi() % kinds.size()]
	match kind:
		"albino":
			var b: Color = g.get("base_color", Color(1, 1, 1))
			g["base_color"] = Color(1.0, 0.88, 0.88).lerp(b, 0.12)
			g["accent_color"] = Color(1.0, 0.74, 0.74)
			g["marking_color"] = Color(1.0, 0.62, 0.56)
			g["pattern_intensity"] = clampf(float(g.get("pattern_intensity", 0.5)) * 0.4, 0.0, 1.0)
		"melanistic":
			for k in ["base_color", "accent_color", "marking_color"]:
				if g.get(k) is Color:
					g[k] = (g[k] as Color).darkened(0.7)
			g["pattern_contrast"] = 0.2
		"leucistic":
			var pale: Color = g.get("base_color", Color(0.9, 0.9, 0.88))
			g["base_color"] = Color(0.9, 0.88, 0.84).lerp(pale, 0.2)
			g["accent_color"] = Color(0.82, 0.8, 0.76)
			g["pattern_intensity"] = 0.15
		"xanthic":
			g["base_color"] = Color(1.0, 0.72, 0.12)
			g["accent_color"] = Color(1.0, 0.5, 0.06)
		"veil":
			g["fin_length_factor"] = clampf(float(g.get("fin_length_factor", 1.0)) * 1.5, 0.6, 1.6)
			g["finnage"] = clampf(float(g.get("finnage", 1.0)) + 0.8, 1.0, 2.2)
			g["tail_fork_depth"] = clampf(float(g.get("tail_fork_depth", 1.0)) * 1.3, 0.5, 1.5)
		"balloon":
			g["body_depth_factor"] = clampf(float(g.get("body_depth_factor", 1.0)) * 1.5, 0.7, 1.4)
			g["body_elongation"] = clampf(float(g.get("body_elongation", 1.0)) * 0.7, 0.65, 1.55)
		"disruptive":
			g["pattern_type_b"] = _behavior_rng().randi() % PATTERN_TYPE_COUNT
			g["pattern_blend"] = _behavior_rng().randf_range(0.55, 0.9)
			g["pattern_contrast"] = clampf(float(g.get("pattern_contrast", 0.5)) + 0.4, 0.0, 1.0)
			g["pattern_density"] = clampf(float(g.get("pattern_density", 0.5)) + 0.3, 0.0, 1.0)
	g["saltation"] = kind


# ---- Save / load ----

# Convert all Color-valued genome entries to JSON-friendly Arrays. Used both
# when saving and as a static utility from the loader side.
static func _genome_to_json(g: Dictionary) -> Dictionary:
	var out: Dictionary = g.duplicate(true)
	for key in ["base_color", "accent_color", "tail_color", "marking_color"]:
		if out.has(key) and out[key] is Color:
			out[key] = SaveHelpers.color_to_array(out[key])
	return out


static func _genome_from_json(g: Dictionary) -> Dictionary:
	var out: Dictionary = g.duplicate(true)
	for key in ["base_color", "accent_color", "tail_color", "marking_color"]:
		if out.has(key) and out[key] is Array:
			out[key] = SaveHelpers.array_to_color(out[key])
	return out


func _growth_factor_for_save() -> float:
	if is_finite(growth_factor) and growth_factor > 0.0:
		return growth_factor
	push_warning("[Fish] invalid growth_factor on save for %s — writing 1.0" % id)
	return 1.0


func to_save_dict() -> Dictionary:
	return {
		"id": id,
		"pos": SaveHelpers.vec3_to_array(global_position),
		"genome": _genome_to_json(_saved_genome),
		# Individual appearance is cosmetic, not a heritable mutation. Keep it
		# outside the genome so the same fish doesn't change hue on every load.
		"color_variation": SaveHelpers.vec3_to_array(_individual_color_variation),
		# Dynamic state. velocity + heading are derived from each other in
		# the locomotion code, so we save both for fidelity; speed is the
		# magnitude. partner_id is resolved post-load by SimDriver._resolve_refs.
		"age": age,
		"known_s": _known_s,
		"hunger": hunger,
		"energy": energy,
		"stress": stress,
		"maturity": int(maturity),
		"velocity": SaveHelpers.vec3_to_array(velocity),
		"heading": SaveHelpers.vec3_to_array(heading),
		"speed": SaveHelpers._num(speed, 0.0),
		"hover_depth": SaveHelpers._num(_hover_depth, global_position.y),
		"buoy_bob_t": SaveHelpers._num(_buoy_bob_t, 0.0),
		"breath_phase": SaveHelpers._num(_breath_phase, 0.0),
		"breath_y_offset": SaveHelpers._num(_breath_y_offset, 0.0),
		"spawn_settle_remaining": SaveHelpers._num(_spawn_settle_remaining, 0.0),
		"spawn_settle_duration": SaveHelpers._num(_spawn_settle_duration,
			FishSpawnSettle.FRESH_DURATION),
		"spawn_depth_target_y": SaveHelpers._num(
			_spawn_depth_target_y if is_finite(_spawn_depth_target_y) \
				and not is_inf(_spawn_depth_target_y) else -9999.0, -9999.0),
		"current_mode": int(current_mode),
		"breed_cooldown": breed_cooldown,
		"acclimation_remaining": _acclimation_remaining,
		"nibble_cooldown": nibble_cooldown,
		"breed_count": breed_count,
		"growth_factor": _growth_factor_for_save(),
		"heading_offset": SaveHelpers.vec3_to_array(heading_offset),
		"partner_id": _id_of(partner),
		"court_timer": court_timer,
		"brooding_at": SaveHelpers.vec3_to_array(brooding_at),
		"brooding_remaining": brooding_remaining,
		"burst_remaining": burst_remaining,
		"gestation_progress": _gestation_progress,
		"gestation_genome": _genome_to_json(_gestation_genome),
		"home": [
			SaveHelpers._num(home_x if is_finite(home_x) and not is_inf(home_x) else global_position.x, 0.0),
			SaveHelpers._num(home_y if is_finite(home_y) and not is_inf(home_y) else global_position.y, 2.5),
			SaveHelpers._num(home_z if is_finite(home_z) and not is_inf(home_z) else global_position.z, 0.0),
		],
		# Persistent identity + memory (added with the AIDirector pass).
		# Names persist so a "Mira" in your tank stays Mira next session.
		# Bio + feed_heatmap give the player a sense of continuity with
		# specific individuals.
		"display_name": fish_name,
		"name_source": name_source,
		"personality": personality.duplicate(),
		"bio": bio.duplicate(),
		"feed_heatmap": Array(feed_heatmap),
		"grudges": grudges.duplicate(),
		"habituated": habituated.duplicate(),
		"rank_within_species": rank_within_species,
		"visited_regions": Array(visited_regions),
		# Inner life persisted so a fish stays the individual you know: it keeps
		# trusting you (familiarity), keeps its friends (bonds), and keeps its
		# emotional baseline (mood) across sessions.
		"familiarity": familiarity,
		"mood": mood,
		"arousal": arousal,
		"experience": _experience_memory.duplicate(true),
		"mind": FishMind.mind_to_dict(self, sim != null and sim.has_method("save_mind_delta") and sim.save_mind_delta()),
		"character_bio": character_bio,
		"backstory": _FishBackstoryScript.to_save(self),
		"is_guardian": is_guardian,
		"bonds": bonds.duplicate(),
		"social": FishSocial.to_save(self),
		# Individual-aliveness state (H9): lifelong size/lifespan variance, the
		# wariness scar from past frights, and the bonded mate id so loyalty +
		# the size hierarchy survive a reload.
		"life_jitter": _life_jitter,
		"growth_variance": _growth_variance,
		"scarred": _scarred,
		"mate_id": _mate_id,
		# Death animation state — persisting these means a fish that was
		# mid-death-pose when autosave fired comes back still dying instead
		# of being "resurrected" only to immediately re-die (which reads as
		# a looping death animation to the player). Wall-clock start also
		# persisted so the 12s safety timeout doesn't reset on each reload.
		"_dying": _dying,
		"_dying_timer": _dying_timer,
		"_dying_wall_start_unix": _dying_wall_start_unix,
		"sleep_depth": _sleep_depth,
		"sleep_stage": _sleep_stage,
		"sleep_nook": SaveHelpers.vec3_to_array(_sleep_nook),
		"sleep_have_nook": _sleep_have_nook,
		"rest_debt": _rest_debt,
		"dream_note_logged": _dream_note_logged,
		"night_watcher": _night_watcher,
		"morning_insight_applied": _morning_insight_applied,
		"replay_glow": _replay_glow,
	}


# Restore a fish from a saved dict. Caller has already add_child'd this node
# and assigned its global_position. partner ref is resolved by SimDriver in
# a second pass after every entity has its id assigned.
func apply_save_dict(d: Dictionary) -> void:
	_music_mods_render_stamp = -1
	FishExperience.restore(self, d.get("experience", {}))
	var raw_id: Variant = d.get("id", id)
	if raw_id is String or raw_id is StringName:
		var s_id := String(raw_id)
		if not s_id.is_empty():
			id = s_id
	# Old saves have no cosmetic roll; derive a stable one from their identity.
	var color_fallback := Vector3(
		lerpf(-0.07, 0.07, FishSpawnSettle.seeded_phase(id, 41)),
		lerpf(0.94, 1.08, FishSpawnSettle.seeded_phase(id, 42)),
		lerpf(0.92, 1.06, FishSpawnSettle.seeded_phase(id, 43)))
	_individual_color_variation = SaveHelpers.array_to_vec3(
		d.get("color_variation", []), color_fallback)
	if not _individual_color_variation.is_finite():
		_individual_color_variation = color_fallback
	_individual_color_variation = _individual_color_variation.clamp(
		Vector3(-0.07, 0.94, 0.92), Vector3(0.07, 1.08, 1.06))
	_individual_color_ready = true
	_MindCacheRegistryScript.reset_transient(self)
	# Replay init_genome with the saved genome — this re-derives all the
	# phenotype fields including the dimorphic transformation.
	var g: Dictionary = _genome_from_json(d.get("genome", {}))
	init_genome(g)
	# Patch dynamic state AFTER init so init_genome doesn't clobber it.
	age = maxf(0.0, SaveHelpers._num(d.get("age", 0.0), 0.0))
	_known_s = maxf(0.0, SaveHelpers._num(d.get("known_s", age), age))
	hunger = clampf(SaveHelpers._num(d.get("hunger", 0.3), 0.3), 0.0, 1.0)
	energy = clampf(SaveHelpers._num(d.get("energy", 1.0), 1.0), 0.0, 1.0)
	stress = clampf(SaveHelpers._num(d.get("stress", 0.0), 0.0), 0.0, 1.0)
	maturity = clampi(int(SaveHelpers._num(d.get("maturity", MATURITY_FRY), float(MATURITY_FRY))), MATURITY_FRY, MATURITY_SENESCENT)
	velocity = SaveHelpers.array_to_vec3(d.get("velocity", []), Vector3.ZERO)
	if not velocity.is_finite():
		velocity = Vector3.ZERO
	heading = SaveHelpers.array_to_vec3(d.get("heading", []), Vector3.FORWARD)
	if not heading.is_finite() or heading.length_squared() < 0.0001:
		heading = Vector3(0.0, 0.0, -1.0)
	_last_yaw = atan2(heading.x, -heading.z)
	if not is_finite(_last_yaw):
		_last_yaw = 0.0
	speed = SaveHelpers._num(d.get("speed", 0.0), 0.0)
	if not is_finite(speed):
		speed = 0.0
	_hover_depth = SaveHelpers._num(d.get("hover_depth", global_position.y), global_position.y)
	_buoy_bob_t = SaveHelpers._num(d.get("buoy_bob_t",
		FishSpawnSettle.seeded_phase(id, 2) * TAU), 0.0)
	_breath_phase = SaveHelpers._num(d.get("breath_phase",
		FishSpawnSettle.seeded_phase(id, 3)), 0.0)
	_breath_y_offset = SaveHelpers._num(d.get("breath_y_offset", 0.0), 0.0)
	var saved_settle_duration: float = SaveHelpers._num(
		d.get("spawn_settle_duration", FishSpawnSettle.FRESH_DURATION),
		FishSpawnSettle.FRESH_DURATION)
	var saved_settle_remaining: float = SaveHelpers._num(
		d.get("spawn_settle_remaining", 0.0), 0.0)
	var saved_fraction: float = clampf(
		saved_settle_remaining / maxf(saved_settle_duration, 0.001), 0.0, 1.0)
	_spawn_settle_duration = FishSpawnSettle.RESTORE_DURATION
	_spawn_settle_remaining = FishSpawnSettle.RESTORE_DURATION \
		* (saved_fraction if saved_settle_remaining > 0.0 else 1.0)
	var saved_depth_target: float = SaveHelpers._num(
		d.get("spawn_depth_target_y", -9999.0), -9999.0)
	_spawn_depth_target_y = saved_depth_target if saved_depth_target > -9000.0 else INF
	current_mode = int(d.get("current_mode", Mode.CRUISE)) as Mode
	breed_cooldown = float(d.get("breed_cooldown", 0.0))
	# Default: fully acclimated on load (assume reloaded fish are
	# already established; this avoids unfair stress for saved tanks).
	_acclimation_remaining = float(d.get("acclimation_remaining", 0.0))
	nibble_cooldown = float(d.get("nibble_cooldown", 0.0))
	breed_count = int(d.get("breed_count", 0))
	growth_factor = SaveHelpers._num(d.get("growth_factor", 1.0), 1.0)
	if not is_finite(growth_factor) or growth_factor <= 0.0:
		growth_factor = 1.0
	_life_jitter = float(d.get("life_jitter", _life_jitter))
	_growth_variance = float(d.get("growth_variance", _growth_variance))
	_scarred = not not d.get("scarred", false)
	var raw_mate: Variant = d.get("mate_id", "")
	_mate_id = String(raw_mate) if (raw_mate is String or raw_mate is StringName) else ""
	_sleep_depth = float(d.get("sleep_depth", 0.0))
	_sleep_stage = int(d.get("sleep_stage", 0))
	_rest_debt = float(d.get("rest_debt", 0.0))
	_sleep_have_nook = bool(d.get("sleep_have_nook", false))
	_sleep_nook = SaveHelpers.array_to_vec3(d.get("sleep_nook", []), Vector3.ZERO)
	_dream_note_logged = bool(d.get("dream_note_logged", false))
	_night_watcher = bool(d.get("night_watcher", false))
	_morning_insight_applied = bool(d.get("morning_insight_applied", false))
	_replay_glow = float(d.get("replay_glow", 0.0))
	heading_offset = SaveHelpers.array_to_vec3(d.get("heading_offset", []), Vector3.ZERO)
	court_timer = float(d.get("court_timer", 0.0))
	brooding_at = SaveHelpers.array_to_vec3(d.get("brooding_at", []), Vector3.ZERO)
	brooding_remaining = float(d.get("brooding_remaining", 0.0))
	burst_remaining = float(d.get("burst_remaining", 0.0))
	_gestation_progress = float(d.get("gestation_progress", 0.0))
	_gestation_genome = _genome_from_json(d.get("gestation_genome", {}))
	if _gestation_progress >= 1.0:
		_gestation_progress = clampf(_gestation_progress, 0.85, 0.99)
		_gestation_load_grace_s = 4.0
	var home: Array = d.get("home", [])
	if home.size() >= 3:
		home_x = SaveHelpers._num(home[0], home_x)
		home_y = SaveHelpers._num(home[1], home_y)
		home_z = SaveHelpers._num(home[2], home_z)
	_reclamp_territory_to_tank()
	# Repair saves written while a load bug stacked everyone at the origin.
	if global_position.length_squared() < 0.25 \
			and is_finite(home_x) and is_finite(home_y) and is_finite(home_z):
		global_position = Vector3(home_x, home_y, home_z)
	if not is_finite(_hover_depth) or is_inf(_hover_depth):
		_hover_depth = global_position.y
	if not scale.is_finite() or scale.x <= 0.0 or scale.y <= 0.0 or scale.z <= 0.0:
		scale = Vector3.ONE * _maturity_scale() * growth_factor
	_reset_facing_from_direction(heading)
	# Transient refs are NOT restored — they're cheap to re-pick next tick
	# and trying to resolve them across saves is fragile (the plant might
	# have just been nibbled to death). Clear them so the AI starts fresh.
	target_plant = null
	# Persistent identity + memory. init_genome already populated defaults;
	# we overwrite with the saved values when present so the player's named
	# fish keep their stats and personality across sessions.
	var raw_dn: Variant = d.get("display_name", "")
	if (raw_dn is String or raw_dn is StringName) and String(raw_dn) != "":
		fish_name = String(raw_dn)
	var raw_ns: Variant = d.get("name_source", null)
	if raw_ns is String or raw_ns is StringName:
		name_source = String(raw_ns)
	var saved_personality: Variant = d.get("personality", null)
	if saved_personality is Dictionary and not (saved_personality as Dictionary).is_empty():
		personality = (saved_personality as Dictionary).duplicate()
	var saved_bio: Variant = d.get("bio", null)
	if saved_bio is Dictionary and not (saved_bio as Dictionary).is_empty():
		bio = (saved_bio as Dictionary).duplicate()
	var saved_heatmap: Variant = d.get("feed_heatmap", null)
	if saved_heatmap is Array and (saved_heatmap as Array).size() == feed_heatmap.size():
		for i in range(feed_heatmap.size()):
			feed_heatmap[i] = float((saved_heatmap as Array)[i])
	var saved_grudges: Variant = d.get("grudges", null)
	if saved_grudges is Dictionary:
		grudges = (saved_grudges as Dictionary).duplicate()
	var saved_hab: Variant = d.get("habituated", null)
	if saved_hab is Dictionary:
		habituated = (saved_hab as Dictionary).duplicate()
	rank_within_species = clampf(SaveHelpers._num(d.get("rank_within_species", 0.5), 0.5), 0.0, 1.0)
	familiarity = clampf(SaveHelpers._num(d.get("familiarity", 0.0), 0.0), 0.0, 1.0)
	mood = clampf(SaveHelpers._num(d.get("mood", 0.2), 0.2), -1.0, 1.0)
	arousal = clampf(SaveHelpers._num(d.get("arousal", 0.3), 0.3), 0.0, 1.0)
	var mind_d: Variant = d.get("mind", null)
	if mind_d is Dictionary:
		FishMind.apply_mind_dict(self, mind_d as Dictionary)
	character_bio = str(d.get("character_bio", character_bio))
	_FishBackstoryScript.load_into(self, d.get("backstory", null))
	is_guardian = bool(d.get("is_guardian", is_guardian))
	_refresh_character_bio()
	var saved_bonds: Variant = d.get("bonds", null)
	if saved_bonds is Dictionary:
		bonds = (saved_bonds as Dictionary).duplicate()
	FishSocial.from_save(self, d.get("social", null))
	var saved_visited: Variant = d.get("visited_regions", null)
	if saved_visited is Array and (saved_visited as Array).size() == visited_regions.size():
		for i in range(visited_regions.size()):
			visited_regions[i] = int((saved_visited as Array)[i])
	# Restore death-animation state. Without this, a dying fish reloaded
	# from save comes back at full health and immediately re-dies — the
	# "fish death animation looping" bug.
	_dying = bool(d.get("_dying", false))
	_dying_timer = float(d.get("_dying_timer", 0.0))
	# Persist wall-clock start across reloads. If the save predates this
	# field, treat the fish as "just started dying" (stamp now). Without
	# this the 12s safety timeout would refresh on every reload and the
	# fish could spin forever in dying state.
	_dying_wall_start_unix = int(d.get("_dying_wall_start_unix", 0))
	if _dying and _dying_wall_start_unix == 0:
		_dying_wall_start_unix = int(Time.get_unix_time_from_system())
	# Safety: if the loaded state says we're dying but the timer is past
	# DEATH_DURATION (shouldn't happen, but defends against corrupted saves),
	# clamp to a small positive value so the fish completes the animation.
	if _dying and _dying_timer <= 0.0:
		_dying_timer = 0.1
	# Apply the dying pose immediately so the reloaded fish doesn't pop
	# from swimming to tilted on the first frame.
	if _dying and _bank_pivot != null:
		_bank_pivot.rotation.z = PI * 0.5
		var shrink: float = lerpf(1.0, 0.15, clampf(1.0 - _dying_timer / DEATH_DURATION, 0.0, 1.0))
		_bank_pivot.scale = _body_proportions * shrink

	_update_maturity()
	_apply_maturity_color()

# Pull body + territory anchors inside the tank footprint. Saved games from
# box tanks (or pre-curved-wall builds) can carry home coords outside a
# cylinder — clamping position alone leaves fish swimming into the void.
func _refresh_hydro_profile() -> void:
	var body_m: float = _body_tank_margin()
	var key: String = locomotion_type
	if maturity == MATURITY_FRY:
		key = "fry"
	_hydro_profile = Hydrodynamics.profile_for_locomotion(key, body_m)
	if _hover_depth <= 0.01:
		_hover_depth = home_y


func _body_tank_margin() -> float:
	var base: float = clampf(adult_voxel_scale * _maturity_scale() * 2.4 + 0.32, 0.38, 0.65)
	match swim_pattern:
		"hover":
			return base * 0.88
		"dart":
			return base * 0.94
		"school", "shoal":
			return base * 1.04
		"shuffle":
			return base * 1.02
		_:
			return base


func _vertical_bands() -> Vector2:
	var floor_band: float = 0.50
	var ceil_band: float = 0.42
	if mouth_orientation == 1:
		floor_band = 0.72
	elif mouth_orientation == -1:
		ceil_band = 0.58
	if swim_pattern == "shuffle":
		floor_band = 0.85
	return Vector2(floor_band, ceil_band)


func _meniscus_headroom() -> float:
	return _water_surface_y() - position.y


func _surface_niche() -> bool:
	if mouth_orientation == -1 or labyrinth_breather or swim_pattern == "dart":
		return true
	if sim == null:
		return preferred_y >= 4.2
	var col_h: float = maxf(_water_column_height(), 0.5)
	var top_frac: float = clampf(
		(preferred_y - float(sim.substrate_top_y)) / col_h, 0.0, 1.0)
	return top_frac >= 0.62


func _surface_pin_release_active() -> bool:
	if _aerial_timer > 0.0 or brooding_remaining > 0.0 or sim == null:
		return false
	var o2_now: float = float(sim.dissolved_o2) - _chem_o2_penalty \
		if sim.get("dissolved_o2") != null else 1.0
	if o2_now < SURFACE_GULP_O2:
		return false
	var headroom: float = _meniscus_headroom()
	if headroom >= 0.65:
		return false
	if _surface_niche():
		# Top dwellers belong high, but shouldn't skid sideways along the glass.
		return headroom < 0.35
	return position.y > home_y + maxf(home_y_radius * 0.8, 0.4)


func _heading_away_from_meniscus(hz_hint: Vector3) -> Vector3:
	var hx: float = hz_hint.x
	var hz: float = hz_hint.z
	var horiz_len: float = sqrt(hx * hx + hz * hz)
	if horiz_len < 0.15:
		var phase_seed: float = float(get_instance_id() % 360)
		hx = cos(phase_seed)
		hz = sin(phase_seed)
		horiz_len = 1.0
	var down_y: float = -0.55
	var horiz_scale: float = sqrt(maxf(0.0, 1.0 - down_y * down_y))
	return Vector3(
		hx / horiz_len * horiz_scale,
		down_y,
		hz / horiz_len * horiz_scale)


func _slide_anchor_in_tank(p: Vector3, margin: float, body_m: float) -> Vector3:
	var w := _world_node()
	if w == null:
		return p
	var total_m: float = margin + body_m
	p = SimGate.clamp_xyz_in_tank(w, p, margin, body_m)
	if w.has_method("is_inside_tank_volume") and w.has_method("tank_lateral_boundary_info") \
			and w.has_method("boundary_point_on_wall"):
		if not w.is_inside_tank_volume(p.x, p.y, p.z, total_m * 0.45):
			var info: Dictionary = w.tank_lateral_boundary_info(p, total_m * 0.55)
			var inward: Vector3 = info.get("inward", Vector3.ZERO)
			inward.y = 0.0
			if inward.length_squared() > 1e-6:
				return w.boundary_point_on_wall(p.y, inward.normalized(), total_m * 0.42)
	return p


func _reclamp_territory_to_tank() -> void:
	if sim == null:
		return
	if not is_finite(home_x) or is_inf(home_x) \
			or not is_finite(home_y) or is_inf(home_y) \
			or not is_finite(home_z) or is_inf(home_z):
		if global_position.is_finite():
			home_x = global_position.x
			home_y = global_position.y
			home_z = global_position.z
		else:
			return
	var w: Node = _world_node()
	if w == null:
		return
	var m: float = _body_tank_margin()
	# Territory anchors only — body position is integrated in _motion_substep.
	var hp: Vector3 = _slide_anchor_in_tank(Vector3(home_x, home_y, home_z), 0.35, m * 0.5)
	home_x = hp.x
	home_y = hp.y
	home_z = hp.z
	if brooding_remaining > 0.0:
		brooding_at = _slide_anchor_in_tank(brooding_at, 0.30, m * 0.35)


func _try_claim_build_cave_territory() -> void:
	if not is_territorial or maturity == MATURITY_FRY:
		return
	var w: Node = _world_node()
	if w == null or not w.has_method("query_build_territory_near"):
		return
	var cave: Vector3 = w.query_build_territory_near(global_position, 5.5)
	if cave == Vector3.ZERO:
		return
	home_x = cave.x
	home_y = cave.y
	home_z = cave.z
	home_radius = maxf(home_radius, 2.6)


func _apply_target_from_desired(desired: Vector3, max_spd: float) -> Vector3:
	if _cleaner_hold > 0.0:
		_steer_carry = _steer_carry.lerp(Vector3.ZERO, 0.35)
		return _constrain_velocity_to_tank(Vector3.ZERO)
	var raw: Vector3 = desired.limit_length(max_spd)
	if raw.length_squared() < 1e-6:
		_steer_carry = _steer_carry.lerp(Vector3.ZERO, 0.35)
		return _constrain_velocity_to_tank(raw)
	# LIVING_MOTION #24 — slight underdamped steer so fish overshoot and settle.
	_steer_carry = _steer_carry.lerp(raw - raw.normalized() * minf(raw.length(), max_spd) * 0.92, 0.18)
	var carried: Vector3 = raw + _steer_carry * 0.14
	# #276: curvature-limited aim so 10 Hz targets don't leave polyline corners.
	carried = FishEaseArcs.curvature_follow(self, carried.limit_length(max_spd * 1.06), 0.1)
	# #253: critically damp between 10 Hz brain ticks so target_velocity doesn't stair-step.
	carried = FishEaseArcs.smooth_target_velocity(self, carried, 0.1)
	return _constrain_velocity_to_tank(carried)


func _lateral_boundary_context(gp: Vector3 = global_position, body_m: float = -1.0,
		heading_hint: Vector3 = Vector3.ZERO) -> Dictionary:
	const _MindBoundaryCacheScript = preload("res://scripts/mind_boundary_cache.gd")
	if body_m < 0.0:
		body_m = _body_tank_margin()
	return _MindBoundaryCacheScript.lateral(self, gp, body_m, heading_hint)


func _lateral_boundary_context_uncached(gp: Vector3 = global_position, body_m: float = -1.0,
		heading_hint: Vector3 = Vector3.ZERO) -> Dictionary:
	if body_m < 0.0:
		body_m = _body_tank_margin()
	var w := _world_node()
	if w == null or not w.has_method("tank_lateral_boundary_info"):
		return {"clearance": 99.0, "inward": Vector3.ZERO, "body_m": body_m}
	var margin: float = body_m * 0.85 + 0.22
	var info: Dictionary = w.tank_lateral_boundary_info(gp, margin)
	if heading_hint.length_squared() > 0.01:
		var hz: Vector3 = Vector3(heading_hint.x, 0.0, heading_hint.z)
		if hz.length_squared() > 1e-6:
			hz = hz.normalized()
			var ahead: Vector3 = gp + hz * (body_m * 1.2 + 0.42)
			var ahead_info: Dictionary = w.tank_lateral_boundary_info(ahead, margin)
			if float(ahead_info.get("clearance", 99.0)) < float(info.get("clearance", 99.0)):
				info = ahead_info
	info["body_m"] = body_m
	return info


func _vertical_boundary_context(gp: Vector3 = global_position, body_m: float = -1.0) -> Dictionary:
	if body_m < 0.0:
		body_m = _body_tank_margin()
	var w := _world_node()
	if w == null or not w.has_method("tank_vertical_boundary_info"):
		return {"clearance": 99.0, "inward": Vector3.ZERO, "active": false}
	var bands: Vector2 = _vertical_bands()
	return w.tank_vertical_boundary_info(
		gp, body_m * 0.55 + 0.12, bands.x, bands.y)


func _boundary_context(gp: Vector3 = global_position, body_m: float = -1.0) -> Dictionary:
	return _lateral_boundary_context(gp, body_m)


func _max_inside_travel(from: Vector3, dir: Vector3, max_len: float,
		margin: float, body_r: float) -> float:
	var w := _world_node()
	if w == null or max_len <= 0.0:
		return 0.0
	if not from.is_finite() or not dir.is_finite() or not is_finite(max_len):
		return 0.0
	if dir.length_squared() < 1e-8:
		return 0.0
	dir = _safe_normalize(dir)
	# Ordinary swimming stays wholly inside the vessel. Avoid fourteen
	# iterative clamps when the requested endpoint already fits. Retain the
	# conservative search for travel that reaches glass or the water surface.
	var endpoint: Vector3 = from + dir * max_len
	var water_line: float = _water_surface_y()
	if endpoint.is_finite() and from.y <= water_line and endpoint.y <= water_line:
		var endpoint_clamped: Vector3 = SimGate.clamp_xyz_in_tank(w, endpoint, margin, body_r)
		if endpoint_clamped.is_finite() and endpoint.distance_squared_to(endpoint_clamped) < 1e-10:
			return max_len
	var lo: float = 0.0
	var hi: float = max_len
	for _i in 14:
		var mid: float = (lo + hi) * 0.5
		if not is_finite(mid):
			return 0.0
		var probe: Vector3 = from + dir * mid
		if not probe.is_finite():
			return lo
		var clamped: Vector3 = SimGate.clamp_xyz_in_tank(w, probe, margin, body_r)
		if not clamped.is_finite():
			hi = mid
			continue
		if probe.distance_squared_to(clamped) < 1e-10:
			lo = mid
		else:
			hi = mid
	return lo if is_finite(lo) else 0.0


func _constrain_velocity_to_tank(vel: Vector3) -> Vector3:
	if vel.length_squared() < 1e-8:
		return vel
	vel = _constrain_velocity_lateral(vel)
	vel = _constrain_velocity_vertical(vel)
	return vel


func _constrain_velocity_lateral(vel: Vector3) -> Vector3:
	var hint: Vector3 = vel if vel.length_squared() > 1e-6 else heading
	var bnd: Dictionary = _lateral_boundary_context(global_position, -1.0, hint)
	var clearance: float = float(bnd.get("clearance", 99.0))
	var inward: Vector3 = bnd.get("inward", Vector3.ZERO)
	var body_m: float = float(bnd.get("body_m", _body_tank_margin()))
	if inward.length_squared() < 1e-6:
		return vel
	var h_in: Vector3 = inward
	h_in.y = 0.0
	if h_in.length_squared() < 1e-6:
		return vel
	h_in = h_in.normalized()
	var h_vel: Vector3 = Vector3(vel.x, 0.0, vel.z)
	if h_vel.length_squared() < 1e-8:
		return vel
	var repel_dist: float = body_m * 2.4 + 0.42
	var outward: Vector3 = -h_in
	var out_speed: float = h_vel.dot(outward)
	if out_speed > 0.0:
		if clearance < repel_dist:
			h_vel -= outward * out_speed
		elif clearance < repel_dist * 1.8:
			var fade: float = 1.0 - (clearance - repel_dist) / (repel_dist * 0.8)
			h_vel -= outward * (out_speed * clampf(fade, 0.0, 1.0))
	if clearance < body_m * 0.55:
		var into: float = maxf(0.0, h_vel.dot(outward))
		if into > 0.08:
			h_vel += h_in * (body_m * 0.55 - clearance) * 0.55
	return Vector3(h_vel.x, vel.y, h_vel.z)


func _constrain_velocity_vertical(vel: Vector3) -> Vector3:
	var vert: Dictionary = _vertical_boundary_context(global_position)
	if not bool(vert.get("active", false)):
		return vel
	var clearance: float = float(vert.get("clearance", 99.0))
	var inward: Vector3 = vert.get("inward", Vector3.ZERO)
	if inward.length_squared() < 1e-6:
		return vel
	var outward: Vector3 = -inward
	var out_speed: float = vel.dot(outward)
	if out_speed > 0.0 and clearance < 0.48:
		var fade: float = 1.0 - clampf(clearance / 0.48, 0.0, 1.0)
		vel -= outward * (out_speed * fade)
	if clearance < 0.28:
		vel += inward * (0.28 - clearance) * 0.75
	return vel


func _pick_wall_escape_heading(inward: Vector3, blocked: Vector3) -> Vector3:
	var outward: Vector3 = -inward
	var tangent: Vector3 = blocked - outward * blocked.dot(outward)
	if tangent.length_squared() > 0.06:
		return tangent.normalized()
	if absf(inward.y) < 0.9:
		return Vector3(-inward.z, 0.0, inward.x).normalized()
	return Vector3(1.0, 0.0, 0.0)


# Damped specular bounce off lateral glass (matches floater _resolve_floater_glass).
func _reflect_heading_at_wall(move_dir: Vector3, inward: Vector3) -> Vector3:
	const BOUNCE_DAMP: float = 0.72
	inward.y = 0.0
	if inward.length_squared() < 1e-6:
		return move_dir
	inward = inward.normalized()
	var outward: Vector3 = -inward
	var h_move: Vector3 = Vector3(move_dir.x, 0.0, move_dir.z)
	if h_move.length_squared() < 1e-6:
		return _pick_wall_escape_heading(inward, move_dir)
	h_move = h_move.normalized()
	var vn: float = h_move.dot(outward)
	if vn <= 0.05:
		return move_dir
	var tangent: Vector3 = h_move - outward * vn
	var reflected: Vector3 = tangent - outward * (vn * BOUNCE_DAMP)
	if reflected.length_squared() < 0.04:
		return _pick_wall_escape_heading(inward, move_dir)
	var out: Vector3 = reflected.normalized()
	out.y = clampf(move_dir.y * 0.85, -0.52, 0.52)
	if out.length_squared() < 1e-6:
		return _pick_wall_escape_heading(inward, move_dir)
	return out.normalized()


static func _id_of(n: Node) -> String:
	if n == null or not is_instance_valid(n):
		return ""
	return String(n.get("id"))


# Second-pass ref resolution. Called by SimDriver._resolve_refs after every
# entity has been spawned and registered in id_map. Maps the saved partner_id
# string back into a Fish reference.
func resolve_refs(saved: Dictionary, id_map: Dictionary) -> void:
	var pid: String = String(saved.get("partner_id", ""))
	if pid != "" and id_map.has(pid):
		var p: Node = id_map[pid]
		if is_instance_valid(p) and p is Fish:
			partner = p


func _update_pheromone_trail() -> void:
	var is_receptive: bool = (
		maturity == MATURITY_ADULT
		and sex == 1
		and breed_cooldown <= 0.0
		and hunger < 0.5
		and energy > 0.65
		and stress < 0.4
		and partner == null
		and not _dying
	)

	if is_receptive:
		if _pheromone_trail == null:
			_pheromone_trail = GPUParticles3D.new()
			_pheromone_trail.amount = 8
			_pheromone_trail.lifetime = 2.5
			_pheromone_trail.local_coords = false

			var proc_mat := ParticleProcessMaterial.new()
			proc_mat.gravity = Vector3(0, -0.05, 0)
			proc_mat.direction = Vector3.ZERO
			proc_mat.spread = 180.0
			proc_mat.initial_velocity_min = 0.02
			proc_mat.initial_velocity_max = 0.1
			proc_mat.scale_min = 0.3
			proc_mat.scale_max = 0.8
			proc_mat.color = Color(1.0, 0.8, 0.65, 0.25)

			_pheromone_trail.process_material = proc_mat

			var quad := QuadMesh.new()
			quad.size = Vector2(0.06, 0.06)

			var mat := StandardMaterial3D.new()
			mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
			mat.vertex_color_use_as_albedo = true
			mat.billboard_mode = StandardMaterial3D.BILLBOARD_PARTICLES

			quad.material = mat
			_pheromone_trail.draw_passes = 1
			_pheromone_trail.set_draw_pass_mesh(0, quad)

			_pheromone_trail.position = Vector3(0, 0, 0.3)
			add_child(_pheromone_trail)
			_pheromone_trail.emitting = true
	else:
		if _pheromone_trail != null:
			_pheromone_trail.queue_free()
			_pheromone_trail = null


# ---- Narrow public mind/pose APIs (Item 35) ----

func set_felt_self(fs: Dictionary) -> void:
	_felt_self = fs


func set_homeostasis(h: Dictionary) -> void:
	_homeostasis = h


func set_homeostatic_feed_point(p: Vector3) -> void:
	_homeostatic_feed_point = p


func set_learned_mind(st: Dictionary) -> void:
	_learned_mind = st


func set_soul_mind(st: Dictionary) -> void:
	_soul_mind = st


func set_belief_cue(cue: Dictionary) -> void:
	_belief_cue = cue


func mark_bid_dirty(mask: int = 4) -> void:
	_bid_dirty = _bid_dirty | mask


func set_thought(line: String) -> void:
	_current_thought = line
	_thought_stream = line
	_thought_stream_age = 0.0


func set_salient_ring_head(h: int) -> void:
	_salient_ring_head = h


func set_salient_top_cache(arr: Array) -> void:
	_salient_top_cache = arr


func set_prospective(intent: String, pos: Vector3, ttl: float) -> void:
	_prospective = {"intent": intent, "pos": pos, "t": ttl}


func set_respiratory_strain(breath: float, gill: float) -> void:
	_breath_hunger = breath
	_gill_burn = gill


func set_signal_state(st: Dictionary) -> void:
	_signal_state = st


func set_workspace_cache(digest: int, res: Dictionary) -> void:
	_ws_bids_digest = digest
	_ws_competition_cache = res


func set_workspace_broadcast_digest(dig: int) -> void:
	_ws_broadcast_digest = dig


func set_keeper_model(km: Dictionary) -> void:
	_keeper_model = km


func set_learned_words(words: Dictionary) -> void:
	_learned_words = words


func set_self_model_cache(key: String, cache: Dictionary) -> void:
	_self_model_key = key
	_self_model_cache = cache


func spawn_adult_action_smear() -> void:
	_spawn_adult_action_smear()


func trigger_mouth_gape() -> void:
	_trigger_mouth_gape()


func trait_value(key: String) -> float:
	return _trait(key)
