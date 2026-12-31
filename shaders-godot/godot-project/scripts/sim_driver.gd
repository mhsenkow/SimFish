# Central simulation ticker.
#
# Runs at a fixed rate (SIM_HZ) independent of the render rate. Each tick:
#   1. Gather neighbor lists (O(N^2) - fine for N <= 60 fish)
#   2. Tick every fish, collect events (waste, breed, die)
#   3. Tick every plant against the substrate grid
#   4. Tick every waste particle
#   5. Tick the substrate grid (diffuse + decay)
#   6. Resolve events: spawn fry, spawn waste, free dead fish
#
# Also tracks an autosave-able snapshot of the population stats and exposes
# a few signals for HUD/debug overlays.

extends Node
class_name SimDriver

const GuardianFish = preload("res://scripts/guardian_fish.gd")
const _Moments = preload("res://scripts/tank_moments.gd")
const GuardianMind = preload("res://scripts/guardian_mind.gd")
const GuardianJournal = preload("res://scripts/guardian_journal.gd")
const FishJournal = preload("res://scripts/fish_journal.gd")
const FishMind = preload("res://scripts/fish_mind.gd")
const DeltaG = preload("res://scripts/delta_g.gd")
const DeltaGCurve = preload("res://scripts/delta_g_curve.gd")
const MindConversation = preload("res://scripts/mind_conversation.gd")
const MindKeeperModel = preload("res://scripts/mind_keeper_model.gd")
const MindLexicon = preload("res://scripts/mind_lexicon.gd")
const MakeItThere = preload("res://scripts/make_it_there.gd")
const NightWatch = preload("res://scripts/night_watch.gd")
const TankMind = preload("res://scripts/tank_mind.gd")
const ColonyMind = preload("res://scripts/colony_mind.gd")
const TankChronicle = preload("res://scripts/tank_chronicle.gd")
const KeeperCare = preload("res://scripts/keeper_care.gd")
const FishContinuity = preload("res://scripts/fish_continuity.gd")
const SimRngScript = preload("res://scripts/sim_rng.gd")
const FishSparkExpression = preload("res://scripts/fish_spark_expression.gd")
const FishSparkBehavior = preload("res://scripts/fish_spark_behavior.gd")
const MindScheduler = preload("res://scripts/mind_scheduler.gd")
const _MindBrainPoolScript = preload("res://scripts/mind_brain_pool.gd")
const _AmbientSnapScript = preload("res://scripts/ambient_snap.gd")
const _MindTickScript = preload("res://scripts/mind_tick.gd")
const _MindPairCacheScript = preload("res://scripts/mind_pair_cache.gd")
const _MindArousalFieldScript = preload("res://scripts/mind_arousal_field.gd")
const _MindDriveSoAScript = preload("res://scripts/mind_drive_soa.gd")
const _StoryChronicleBufferScript = preload("res://scripts/story_chronicle_buffer.gd")
const _WastePhysicsBatchScript = preload("res://scripts/waste_physics_batch.gd")
const _MindBoidsBufferScript = preload("res://scripts/mind_boids_buffer.gd")
const _MindBoidsComputeScript = preload("res://scripts/mind_boids_compute.gd")
const _MotionFieldScript = preload("res://scripts/motion_field.gd")
const _FaunaSpeciesBatchScript = preload("res://scripts/fauna_species_batch.gd")
const _PlantFarFoliageBatchScript = preload("res://scripts/plant_far_foliage_batch.gd")
const FoodWebTraceScript = preload("res://scripts/food_web_trace.gd")
const _TankIlluminationScript = preload("res://scripts/tank_illumination.gd")
const UtteranceScript = preload("res://scripts/utterance.gd")
const TankVitalsScript = preload("res://scripts/tank_vitals.gd")

signal stats_changed(stats: Dictionary)
signal eco_event(kind: String, text: String, severity: int)

# Residents registry: fired as living creatures (fish/shrimp/snail/clam) enter
# and leave the tank, so UI can keep a live roster without polling. Removal is
# driven off each creature's tree_exiting (the node is still valid then), so no
# per-creature death code needs to change.
signal creature_added(creature: Node)
signal creature_removed(creature: Node)
# Fired when the player's favorite set changes (star toggled, or restored on load).
signal favorites_changed()
signal guardian_spoke(text: String, speaker: Fish, action: String)
signal guardian_recap_streaming(text: String)
signal fish_thought_spoke(speaker: Fish, text: String)
signal fish_voiced_wake(f: Fish)

const SIM_HZ: float = 10.0
const SIM_DT: float = 1.0 / SIM_HZ

# Standalone simulations are ready immediately. World stages its habitat over
# many frames and opens this gate only after founders, plants and saves exist.
var habitat_ready: bool = true

var _attention_counts: Dictionary = {}
var _attention_by_fish: Dictionary = {}
var _attention_summary_ready: bool = false


func _exit_tree() -> void:
	MindBrainPool.shutdown_join()


func _rebuild_attention_summary() -> void:
	_attention_counts.clear()
	_attention_by_fish.clear()
	for f in fish:
		if is_instance_valid(f):
			var focus: String = f.attention_focus
			_attention_by_fish[f.get_instance_id()] = focus
			if focus != "":
				_attention_counts[focus] = int(_attention_counts.get(focus, 0)) + 1
	_attention_summary_ready = true


func _refresh_fish_attention(f: Fish) -> void:
	if not _attention_summary_ready:
		_rebuild_attention_summary()
	var key: int = f.get_instance_id()
	if not _attention_by_fish.has(key):
		return
	var before: String = _attention_by_fish[key]
	var focus: String = f.attention_focus
	if before == focus:
		return
	if before != "":
		var remaining: int = int(_attention_counts[before]) - 1
		if remaining <= 0:
			_attention_counts.erase(before)
		else:
			_attention_counts[before] = remaining
	if focus != "":
		_attention_counts[focus] = int(_attention_counts.get(focus, 0)) + 1
	_attention_by_fish[key] = focus


func attention_theme_for(f: Fish) -> String:
	# Earlier fish have completed their ticks; this fish may just have applied
	# a worker decision. Update its focus before answering the shared census.
	_refresh_fish_attention(f)
	var top_n: int = 1
	var candidates: Dictionary = {}
	for focus in _attention_counts:
		var count: int = _attention_counts[focus]
		if count > top_n:
			top_n = count
			candidates = {focus: true}
		elif count == top_n and count >= 2:
			candidates[focus] = true
	if candidates.size() == 1:
		return str(candidates.keys()[0])
	# Preserve the original first-in-roster tie break even if keys were
	# inserted in a different order as attention changed during the tick.
	if candidates.size() > 1:
		for other in fish:
			if is_instance_valid(other) and candidates.has(other.attention_focus):
				return other.attention_focus
	return ""


func begin_habitat_build() -> void:
	habitat_ready = false
	_accum = 0.0


func finish_habitat_build() -> void:
	var biomass: int = 0
	var photosynthetic: float = 0.0
	for p in plants:
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			continue
		var bm: int = p.biomass()
		biomass += bm
		photosynthetic += float(bm) * clampf(p._health_smooth, 0.0, 1.0)
	total_plant_biomass = biomass + int(round(surface_plant_biomass))
	total_photosynthetic_biomass = photosynthetic + surface_plant_biomass
	# Prime from the complete canopy; thereafter retain the existing gentle
	# 30-second response to changes in plant capacity.
	_tick_carrying_capacity(0.0)
	habitat_ready = true


# 0 at the tick boundary → 1 just before the next sim step. Render paths use
# this to lerp between previous and current tick states (#33).
func sim_tick_blend() -> float:
	return clampf(_accum / SIM_DT, 0.0, 1.0)

# Time scale: 0=paused, 1=real-time, 4 / 16 = accelerated. Affects both the
# sim tick AND every creature's per-frame motion (each script multiplies its
# delta by sim.time_scale).
var time_scale: float = 1.0
# Day/night cycle: progresses 0..1 over DAY_LENGTH_S then wraps. 0=dawn,
# 0.25=midday, 0.5=dusk, 0.75=midnight.
var day_phase: float = 0.25  # start at midday
var day_phase_preview: float = -1.0
const DAY_LENGTH_S: float = 360.0  # 6-minute full cycle
# Deterministic seed shown in HUD. World reads this on init.
var tank_seed: int = 0xCAFEF155
var rng: SimRngScript = SimRngScript.new()

var fish: Array[Fish] = []
var shrimp: Array[Shrimp] = []
var plants: Array[Plant] = []
var plant_fragments: Array = []
const PLANT_FRAGMENT_POOL_CAP: int = 32
const PLANT_FRAGMENT_POOL_CHURN_GATE: int = 8
const PLANT_FRAGMENT_CHURN_WINDOW_MSEC: int = 30000
var _plant_fragment_pool: Array[PlantFragment] = []
var _plant_fragment_spawns: int = 0
var _plant_fragment_finishes: int = 0
var _plant_fragment_allocations: int = 0
var _plant_fragment_window_started_msec: int = 0
var _plant_fragment_pooling_enabled: bool = false
var waste: Array[WasteParticle] = []
var eggs: Array[FishEgg] = []
var algae: Array = []   # Algae nodes; untyped so the script loads even if
						# the Algae class hasn't reimported into the global
						# registry yet on a fresh project scan.
var clams: Array = []   # Clam filter feeders. Untyped for the same reason
						# as algae — the class is new, untyped avoids load
						# order brittleness on fresh project scans.
var substrate: SubstrateGrid = null
var snails_root: Node3D = null   # set by world so SimDriver can scan snail children
var algae_root: Node3D = null    # container for algae voxels
var clams_root: Node3D = null    # bivalve filter feeders on the substrate
var hardscape_root: Node3D = null  # driftwood + stones the fry hide against
var world_bounds: AABB = AABB(Vector3(-8, 1.6, -4), Vector3(16, 5, 8))
var substrate_top_y: float = 1.6

# Layout-related: where to parent new spawns.
var fauna_root: Node3D = null
var waste_root: Node3D = null
var waste_batch: WasteParticleBatch = null
var plants_root: Node3D = null
var world: Node = null
var _plant_far_batch: Node3D = null

# Filter intake world-space position. Set by world._build_filter_aerator()
# when the "filter" aeration profile is active; remains Vector3.ZERO for
# disk / stick / none. Microfauna and waste particles read it to drift
# toward the intake and despawn there, closing the "tiny life sucked in
# by the filter" loop that real planted tanks always have.
var filter_intake_pos: Vector3 = Vector3.ZERO


func filter_intake_active() -> bool:
	if filter_intake_pos == Vector3.ZERO:
		return false
	for c in clams:
		if c == null or not is_instance_valid(c):
			continue
		if int(c.get("current_mode")) == Clam.Mode.FEEDING:
			return true
	return aeration_fixture == "filter" and _filter_clog < 0.88

# Bloom intensity 0..1 (smoothed). Driven by the algae step each tick;
# world.gd reads it to lerp the water material toward green. Smoothing
# keeps the water tint from flickering on per-tick nutrient noise.
var bloom_intensity: float = 0.0

# Count of fish with snail_predator genome flag, refreshed each tick.
# snail.gd reads it: when 0 (no snail-hunter in tank), snail breeding
# accelerates — the visible "no predators, snail boom" rebound dynamic.
# Plant biomass exposed at the same cadence so other systems don't
# have to iterate plants[] themselves.
var snail_predator_count: int = 0

# ---- Player feed-tap memory ----
# Each ⌘+LMB drop records the position; the fish food finder reads this
# to bias its search toward recently-fed spots, simulating real fish
# learning to congregate where pellets habitually land. Entries expire
# after FEED_MEMORY_TTL seconds so old habit-spots fade.
const FEED_MEMORY_TTL: float = 30.0
const FEED_MEMORY_CAP: int = 5

# Global waste-particle cap. Logic nodes remain (for sim refs); visuals batch
# into WasteParticleBatch (#72).
# once a tank has many plants + no cleanup crew, decay byproducts can
# accumulate into thousands of particles, killing framerate AND visually
# reading as a constant rain of falling stuff. Cap at 240 — above that,
# decay spawns silently drop (food always still lands).
const WASTE_CAP: int = 240
# Each entry: {pos: Vector3, t: float (seconds since recorded)}
var _feed_memory: Array = []

# ---- Feed-time anticipation ----
# Wall-clock minute-of-day of every feed drop, capped to 30 entries (covers
# ~a month of once-daily feeds). The anticipation gate fires when at least
# 3 historical drops sit within ±5 minutes of the current minute-of-day —
# a robust "the player usually feeds around now" signal that doesn't fire
# on a single coincidence. Persists in save_state so the pattern survives
# across sessions.
const FEED_TIME_HISTORY_CAP: int = 30
const FEED_ANTICIPATION_WINDOW_MIN: int = 5
const FEED_ANTICIPATION_THRESHOLD: int = 3
var _feed_time_history: Array = []  # ints, minute-of-day (0..1439)
# META #30 — tank-global; recomputed once per wall-clock minute, not per fish.
var _feed_anticipation_cache_minute: int = -1
var _feed_anticipation_cached: bool = false

# Eco-event dedup — same kind+text won't re-fire for this many sim-seconds.
const ECO_EVENT_REPEAT_S: float = 300.0
var _eco_event_repeat_until: Dictionary = {}

# ---- Player glance ("look at the glass") ----
# main.gd pushes the camera's world position once per frame; we compute a
# nearby "interest point" inside the tank and a 0..1 proximity scalar.
# Bold fish (personality.boldness > 0.6) bias their wander toward this
# point — the result is the real-aquarium moment of fish drifting over
# when you walk up to the glass.
var _player_glance_point: Vector3 = Vector3.ZERO
var _player_glance_strength: float = 0.0
var _player_glance_hold_s: float = 0.0
var _player_glance_last_pos: Vector3 = Vector3.ZERO

# ---- Schooling pulse ----
# Tank-wide phase that all fish sample to modulate their school tightness.
# Reads on screen as the school "breathing" — synchronized expand/contract
# every ~30 sim-seconds. Costs one float increment per tick and one sin()
# per fish per tick.
var _school_pulse_phase: float = 0.0
const SCHOOL_PULSE_PERIOD: float = 28.0
var _school_audio_cd: float = 0.0
var _school_last_lock: float = 0.0

# ---- Mourning ----
# When a named fish dies, school-mates of the same species near the death
# point slow down and tighten cohesion for ~60s. Each entry is
# {species, position, until_unix}. Pruned in _tick when expired.
const MOURNING_DURATION_S: int = 60
const MOURNING_RADIUS: float = 6.0
var _mourning_events: Array = []

# ---- Guardian companion ----
var _guardian_arc: Dictionary = {}
var _guardian_id: String = ""
var _guardian_journal: Array = []
var _guardian_predecessor_journal: Array = []
var _guardian_predecessor_name: String = ""
var _guardian_predecessor_bio: String = ""
var _guardian_predecessor_moniker: String = ""
var _guardian_predecessor_memories: PackedStringArray = PackedStringArray()
var _guardian_predecessor_legend: String = ""
var _ai_bio_connected: bool = false
var _ai_guardian_connected: bool = false
var _fish_journals: Dictionary = {}
var _fish_legacies: Array = []
var _cast_fish_count: int = 0
var _ai_thought_connected: bool = false
var _make_it_there_session: Dictionary = MakeItThere.fresh_session()
var _away_dream_count: int = 0
var _last_feed_unix: int = 0
var _spark_calm: float = 0.0
var _spark_vespers: bool = false
var _spark_night_cathedral: bool = false
var _room_idle_s: float = 0.0
var _night_runtime: Dictionary = {
	"night_disturbed": false,
	"night_disturb_cd": 0.0,
	"slow_fauna_night": 0.0,
	"night_stillness": 0.0,
	"biofilter_calm": 0.0,
	"season_night_bias": 0.0,
	"watcher_sweep_t": 0.0,
	"confession_cd": 3600.0,
	"night_a11y_pulse": 0.0,
	"return_grace_s": 0.0,
	"dawn_spark_t": 0.0,
	"screensaver_mode": false,
}
var _tank_mind: Dictionary = {}
# LOOM #301/#251: the one tank self-model. Owns every vital, its normal, its
# deviation, its trend and a saved history ring. Readers call snapshot().
var _tank_vitals: TankVitals = TankVitalsScript.new()


# LOOM #301: the canonical read of "the tank" — every vital with its normal,
# deviation and trend. The mind, the voice and the chronicle read this.
func tank_vitals_snapshot() -> Dictionary:
	return _tank_vitals.snapshot()


func tank_vitals_model() -> TankVitals:
	return _tank_vitals


func night_runtime() -> Dictionary:
	return _night_runtime


func night_rt_f(key: String, fallback: float = 0.0) -> float:
	return float(_night_runtime.get(key, fallback))


func set_night_rt_f(key: String, value: float) -> void:
	_night_runtime[key] = value


func night_rt_b(key: String, fallback: bool = false) -> bool:
	return bool(_night_runtime.get(key, fallback))


func set_night_rt_b(key: String, value: bool) -> void:
	_night_runtime[key] = value


func tick_night_disturb_decay(dt: float) -> void:
	var cd: float = maxf(0.0, night_rt_f("night_disturb_cd") - dt)
	set_night_rt_f("night_disturb_cd", cd)
	if cd <= 0.0:
		set_night_rt_b("night_disturbed", false)


func note_night_disturbance() -> void:
	set_night_rt_b("night_disturbed", true)
	set_night_rt_f("night_disturb_cd", 8.0)


func night_is_disturbed() -> bool:
	return night_rt_b("night_disturbed")


func decay_return_grace(dt: float) -> void:
	if night_rt_f("return_grace_s") <= 0.0:
		return
	set_night_rt_f("return_grace_s", maxf(0.0, night_rt_f("return_grace_s") - dt))
	_player_glance_strength = minf(_player_glance_strength, 0.35)


func tick_dawn_spark_decay(dt: float) -> bool:
	if night_rt_f("dawn_spark_t") <= 0.0:
		return false
	set_night_rt_f("dawn_spark_t", maxf(0.0, night_rt_f("dawn_spark_t") - dt))
	return true


func trigger_dawn_spark(duration: float = 12.0) -> void:
	set_night_rt_f("dawn_spark_t", duration)


func tick_confession_cooldown(dt: float) -> void:
	set_night_rt_f("confession_cd", maxf(0.0, night_rt_f("confession_cd", 3600.0) - dt))


func night_a11y_pulse() -> float:
	return night_rt_f("night_a11y_pulse")


func make_it_there_session() -> Dictionary:
	return _make_it_there_session


func reset_make_it_there_session() -> void:
	_make_it_there_session = MakeItThere.fresh_session()


func note_away_dream() -> void:
	_away_dream_count += 1


func set_room_idle(seconds: float) -> void:
	_room_idle_s = maxf(0.0, seconds)


func set_screensaver_mode(on: bool) -> void:
	set_night_rt_b("screensaver_mode", on)


func screensaver_active() -> bool:
	return night_rt_b("screensaver_mode")


func spark_dawn_active() -> bool:
	return night_rt_f("dawn_spark_t") > 0.0


func advance_tank_age_coarse(seconds: float) -> void:
	tank_age_s += maxf(0.0, seconds)


func _sync_rng() -> void:
	if rng.master_seed() != tank_seed:
		rng.reset(tank_seed)


func _maybe_guardian_dream_journal(note: String) -> void:
	if note.strip_edges() == "" or rng.randf(SimRngScript.STREAM_EVENTS) > 0.14:
		return
	var g: Fish = _find_guardian_fish()
	if g == null:
		return
	_journal_append("(dream — not real): %s" % note.strip_edges(), "dream", "", "event")


# The one field shrimp need at night. tank_mind_snapshot() aggregates over
# every fish (delta-G, robustness curves); shrimp called it each per tick all
# night, so the shrimp stage went from ~1.5 ms by day to ~31 ms after dark -
# the slowdown players hit at the first nightfall, three minutes in.
func tank_asleep_fraction() -> float:
	return float(TankMind.ensure(self).get("asleep_fraction", 0.0))


func tank_mind_snapshot() -> Dictionary:
	_tank_mind = TankMind.ensure(self)
	var snap: Dictionary = TankMind.snapshot(self)
	if str(_tank_mind.get("focus", "")) != "":
		snap["focus"] = str(_tank_mind.get("focus"))
	snap["night_stillness"] = snappedf(night_rt_f("night_stillness"), 0.01)
	snap["slow_fauna"] = snappedf(night_rt_f("slow_fauna_night"), 0.01)
	snap["a11y_pulse"] = snappedf(night_rt_f("night_a11y_pulse"), 0.01)
	snap["return_grace_s"] = snappedf(night_rt_f("return_grace_s"), 0.01)
	snap["night_disturbed"] = night_rt_b("night_disturbed")
	var dg_tank: Dictionary = DeltaG.aggregate_tank(fish, self)
	if int(dg_tank.get("count", 0)) > 0:
		snap["delta_g_mean"] = snappedf(float(dg_tank.get("mean", 0.0)), 0.01)
		snap["delta_g_spread"] = snappedf(float(dg_tank.get("spread", 0.0)), 0.01)
	var rob: Dictionary = DeltaGCurve.tank_aggregate(fish)
	if int(rob.get("count", 0)) > 0:
		snap["delta_g_robust_mean"] = snappedf(float(rob.get("mean_robust", 0.0)), 0.01)
	return snap


func _export_night_runtime() -> Dictionary:
	return _night_runtime.duplicate(true)


func _import_night_runtime(d: Variant) -> void:
	if d is not Dictionary:
		return
	for k in (d as Dictionary).keys():
		_night_runtime[k] = (d as Dictionary)[k]


func _ensure_thought_connection() -> void:
	var ai: Node = AppServices.ai_director()
	if ai == null or _ai_thought_connected:
		return
	if ai.has_signal("fish_thought_ready"):
		ai.connect("fish_thought_ready", _on_fish_thought_ready)
		_ai_thought_connected = true


func _on_fish_thought_ready(fish_id: String, line: String, _source: String) -> void:
	for f in fish:
		if is_instance_valid(f) and String(f.id) == fish_id:
			f.set_current_thought(line)
			_emit_fish_utterance(f, line, UtteranceScript.INTENT_THOUGHT)
			emit_signal("fish_thought_spoke", f, line)
			return


# LOOM #22: build the one Utterance record for a fish speaking and emit it on
# the motion bus, so audio/pose/text/journal/neighbours all read one shape.
# The fish_thought_spoke signal stays for compatibility (#23 is a later item).
func _emit_fish_utterance(f: Fish, line: String, intent: StringName,
		addressee: String = "") -> void:
	if f == null or not is_instance_valid(f) or line.strip_edges() == "":
		return
	var act: StringName = UtteranceScript.ACT_BABBLE if addressee != "" \
			else UtteranceScript.ACT_LINE
	var u = UtteranceScript.for_fish(f, line, act, intent, addressee)
	u.emit(self)


func request_creature_thought(creature: Node, situation: String = "inspect") -> String:
	if not (creature is Fish):
		return ""
	var ff: Fish = creature
	_ensure_thought_connection()
	var ai: Node = AppServices.ai_director()
	if ai != null and ai.has_method("queue_fish_thought"):
		return String(ai.queue_fish_thought(ff, self, situation))
	return ff.get_inspect_thought()


func request_keeper_reply(f: Fish, result: Dictionary) -> String:
	if f == null or not is_instance_valid(f):
		return ""
	var away_first: String = MindConversation.consume_away_message(f)
	if away_first != "" and bool(result.get("ok", true)):
		MindConversation.note_reply(f, away_first, self)
		_emit_fish_utterance(f, away_first, UtteranceScript.INTENT_GREET, String(f.id))
		emit_signal("fish_thought_spoke", f, away_first)
		return away_first
	if bool(result.get("too_wary", false)):
		var kind: String = MindConversation.nonverbal_answer_kind(f, result)
		if kind != "" and f.has_method("answer_affect_cue"):
			f.answer_affect_cue(kind)
		return ""
	if not MindConversation.should_reply_words(f, result):
		var nv: String = MindConversation.nonverbal_answer_kind(f, result)
		if nv != "" and f.has_method("answer_affect_cue"):
			f.answer_affect_cue(nv)
		return ""
	var line: String = String(request_creature_thought(f, "keeper_reply")).strip_edges()
	if line == "" or line == "…":
		return ""
	line = MindConversation.shape_keeper_reply(f, line, str(result.get("text", "")))
	MindConversation.note_reply(f, line, self)
	_emit_fish_utterance(f, line, UtteranceScript.INTENT_REPLY, String(f.id))
	emit_signal("fish_thought_spoke", f, line)
	return line


func speak_creature_thought(f: Fish, situation: String) -> String:
	var line: String = String(request_creature_thought(f, situation)).strip_edges()
	if line == "" or line == "…":
		return ""
	var is_keeper: bool = situation.begins_with("keeper_")
	if is_keeper:
		MindConversation.note_reply(f, line, self)
	_emit_fish_utterance(f, line,
			UtteranceScript.INTENT_REPLY if is_keeper else UtteranceScript.INTENT_THOUGHT,
			String(f.id) if is_keeper else "")
	emit_signal("fish_thought_spoke", f, line)
	return line


func _deliver_fish_return_conversation(gap_s: int) -> void:
	for fish_i in fish:
		if not is_instance_valid(fish_i) or fish_i.familiarity < 0.35:
			continue
		MindKeeperModel.note_absence(fish_i, gap_s)
		if gap_s < 1800:
			continue
		var msg: String = ""
		if gap_s >= 86400 * 3:
			msg = "long water-turn… you're back"
		elif gap_s >= 86400:
			msg = "thought you'd gone for good"
		else:
			msg = "had something to tell you"
		if msg != "":
			MindConversation.set_away_message(fish_i, msg)
		if fish_i.is_guardian and gap_s >= 3600:
			append_fish_journal_entry(fish_i, "While you were gone, I kept watch.",
					PackedStringArray(["away", "conversation"]))


func note_keeper_care_for_fish(f: Fish, kind: String) -> void:
	if f != null and is_instance_valid(f):
		MindKeeperModel.note_care_event(f, kind)
		KeeperCare.note_keeper_ambient(f, kind, 0.55)


func append_fish_journal_entry(f: Fish, text: String,
		tags: PackedStringArray = PackedStringArray()) -> void:
	if f == null or String(f.id) == "" or text.strip_edges() == "":
		return
	FishJournal.append_entry(f.fish_journal, text, tags,
			{"sim_day": sim_day_label(), "t": elapsed_runtime_s})
	# Re-insert so the dictionary stays in least-recently-written order.
	_fish_journals.erase(String(f.id))
	_fish_journals[String(f.id)] = f.fish_journal.duplicate(true)
	_prune_fish_journals()


# Journals outlive their fish (memorial reads, save restore) but were never
# dropped, so a long-running tank carried one per voiced fish ever born into
# every save. Past the cap, the oldest-written journals of fish no longer in
# the tank go first; living fish are never pruned.
const FISH_JOURNALS_MAX: int = 96


func _prune_fish_journals() -> void:
	if _fish_journals.size() <= FISH_JOURNALS_MAX:
		return
	var living: Dictionary = {}
	for lf in fish:
		if is_instance_valid(lf):
			living[String(lf.id)] = true
	for k in _fish_journals.keys():
		if _fish_journals.size() <= FISH_JOURNALS_MAX:
			break
		if not living.has(k):
			_fish_journals.erase(k)


func notify_fish_voiced_wake(f: Fish) -> void:
	if f == null or not is_instance_valid(f):
		return
	append_fish_journal_entry(f,
			"Something in me woke — I notice the keeper differently now.",
			PackedStringArray(["voiced_wake", "milestone"]))
	emit_signal("fish_voiced_wake", f)


func tank_society_snapshot() -> Dictionary:
	return FishMind.society_snapshot(self)


func restore_fish_journal(f: Fish) -> void:
	if f == null or String(f.id) == "":
		return
	if _fish_journals.has(String(f.id)):
		f.fish_journal = (_fish_journals[String(f.id)] as Array).duplicate(true)


func _export_voice_caches() -> Dictionary:
	var ai: Node = AppServices.ai_director()
	if ai != null and ai.has_method("export_voice_caches"):
		return ai.export_voice_caches()
	return {}


func _import_voice_caches(d: Variant) -> void:
	if not (d is Dictionary):
		return
	var ai: Node = AppServices.ai_director()
	if ai != null and ai.has_method("import_voice_caches"):
		ai.import_voice_caches(d)


func _tick_crisis_voice() -> void:
	var ai: Node = AppServices.ai_director()
	if ai == null or not ai.has_method("set_crisis_active"):
		return
	var crisis: bool = dissolved_o2 < 0.35
	if water_chemistry != null:
		crisis = crisis or float(water_chemistry.toxic_ammonia) > 0.12 \
				or float(water_chemistry.ammonia) > 0.55
	ai.set_crisis_active(crisis)


func _tick_cast_change_guardian() -> void:
	var n: int = fish.size()
	if _cast_fish_count <= 0:
		_cast_fish_count = n
		return
	if n == _cast_fish_count:
		return
	var delta: int = n - _cast_fish_count
	_cast_fish_count = n
	if not _guardian_companion_enabled() or _guardian_id == "":
		return
	var g: Fish = _find_guardian_fish()
	if g == null:
		return
	if delta > 0:
		_speak_guardian(g, "newcomer", "")
	elif delta < 0:
		_speak_guardian(g, "loss", "")


func record_feed_drop(world_pos: Vector3, food_subtype: int = WasteParticle.FOOD_SUB_PELLET) -> void:
	_feed_memory.append({"pos": world_pos, "t": 0.0, "subtype": food_subtype, "w": 1.0})
	while _feed_memory.size() > FEED_MEMORY_CAP:
		_feed_memory.pop_front()
	_nudge_fish_feed_heatmap_at(world_pos, 0.14)
	# Also record the wall-clock minute-of-day for anticipation tracking.
	# Dedup the same minute so a player who drops 5 pellets in a row only
	# counts as one "feeding event" — pattern matters, frequency doesn't.
	var t: Dictionary = Time.get_time_dict_from_system()
	var mod: int = int(t.get("hour", 0)) * 60 + int(t.get("minute", 0))
	var new_minute: bool = _feed_time_history.is_empty() or int(_feed_time_history[-1]) != mod
	if new_minute:
		_feed_time_history.append(mod)
		while _feed_time_history.size() > FEED_TIME_HISTORY_CAP:
			_feed_time_history.pop_front()
		_feed_anticipation_cache_minute = -1
		_last_feed_unix = int(Time.get_unix_time_from_system())
		_make_it_there_session["feed_wait"] = 0.0
		_make_it_there_session.erase("feed_disappointed")
	# Music hook: food drop triggers a build → drop arc on the trance bed.
	# Only fire once per minute so a flurry of pellets doesn't keep restarting it.
	if new_minute:
		var audio := _ambient_audio()
		if audio != null and audio.has_method("play_feeding_event"):
			audio.play_feeding_event()
		if rng.randf(SimRngScript.STREAM_EVENTS) < 0.12:
			MakeItThere.record_parenting(_guardian_arc, "gentle")
		for ff in fish:
			if is_instance_valid(ff):
				note_keeper_care_for_fish(ff, "feed")
	if _guardian_companion_enabled():
		_ensure_guardian_arc()
		GuardianMind.record_player_action(_guardian_arc, "fed")
	var w_feed: Node = world_node()
	if w_feed != null and w_feed.has_method("scatter_floaters_at") \
			and world_pos.y > w_feed.WATER_HEIGHT - 0.5:
		w_feed.scatter_floaters_at(world_pos, 1.6, 1.1)
	if w_feed != null:
		var surf: Vector3 = world_pos
		if w_feed.has_method("get_water_surface_y"):
			surf.y = w_feed.get_water_surface_y() - 0.03
		elif w_feed.get("WATER_HEIGHT") != null:
			surf.y = float(w_feed.WATER_HEIGHT) - 0.03
		if w_feed.has_method("spawn_burst_ripple"):
			w_feed.spawn_burst_ripple(surf, 0.72)


# True when the current wall-clock minute is close to a minute the player
# has historically fed at (≥ FEED_ANTICIPATION_THRESHOLD matches within
# ±FEED_ANTICIPATION_WINDOW_MIN minutes). Cached per minute — O(30) once,
# not once per fish per tick (META #30).
func feed_anticipation_active() -> bool:
	var t: Dictionary = Time.get_time_dict_from_system()
	var now_mod: int = int(t.get("hour", 0)) * 60 + int(t.get("minute", 0))
	if now_mod != _feed_anticipation_cache_minute:
		_feed_anticipation_cache_minute = now_mod
		_feed_anticipation_cached = _compute_feed_anticipation(now_mod)
	return _feed_anticipation_cached


const FEED_SATIETY_GRACE_S: int = 600
const FEED_SATIETY_HUNGER: float = 0.48
const _GuardianFishScript = preload("res://scripts/guardian_fish.gd")


func tank_recently_fed(grace_s: int = FEED_SATIETY_GRACE_S) -> bool:
	if _last_feed_unix <= 0:
		return false
	return int(Time.get_unix_time_from_system()) - _last_feed_unix < grace_s


func tank_avg_hunger() -> float:
	return _GuardianFishScript.tank_avg_hunger(self)


func tank_feed_satiety_ok() -> bool:
	return tank_recently_fed() and tank_avg_hunger() < FEED_SATIETY_HUNGER


func _compute_feed_anticipation(now_mod: int) -> bool:
	if _feed_time_history.size() < FEED_ANTICIPATION_THRESHOLD:
		return false
	var matches: int = 0
	for m_v in _feed_time_history:
		var m: int = int(m_v)
		var d: int = absi(m - now_mod)
		if d > 720:
			d = 1440 - d
		if d <= FEED_ANTICIPATION_WINDOW_MIN:
			matches += 1
			if matches >= FEED_ANTICIPATION_THRESHOLD:
				return true
	return false


# Called by main.gd._process with the camera's world position. We compute
# a glance point INSIDE the tank near the camera (so fish can swim toward
# it without diving through the wall) and a 0..1 proximity strength. The
# strength rises further when the camera holds still — proxy for "the
# player has been staring at the tank, the fish notice."
func update_player_glance(camera_pos: Vector3) -> void:
	var w: Node = world_node()
	if w == null:
		_player_glance_strength = 0.0
		return
	var hw: float = float(w.get("TANK_HALF_W") if w.get("TANK_HALF_W") != null else 8.0)
	var hd: float = float(w.get("TANK_HALF_D") if w.get("TANK_HALF_D") != null else 4.0)
	var hh: float = float(w.get("TANK_HEIGHT") if w.get("TANK_HEIGHT") != null else 7.0)
	# Project camera into tank-space and clamp to the inner volume. The
	# clamped point is where bold fish will swim toward.
	var inner: Vector3 = Vector3(
		clampf(camera_pos.x, -hw + 0.5, hw - 0.5),
		clampf(camera_pos.y, 0.4, hh - 0.4),
		clampf(camera_pos.z, -hd + 0.5, hd - 0.5),
	)
	_player_glance_point = inner
	# Distance from camera to the clamped inner point measures how close
	# the player has their face to the glass. Threshold = 2 × the tank's
	# largest half-dim; outside that the strength is zero.
	var dist: float = camera_pos.distance_to(inner)
	var threshold: float = maxf(hw, hd) * 2.2
	var raw: float = clampf(1.0 - dist / threshold, 0.0, 1.0)
	# Hold bonus — when the camera barely moves, strength climbs toward 1.
	var moved: float = camera_pos.distance_to(_player_glance_last_pos)
	if moved < 0.05:
		_player_glance_hold_s = minf(_player_glance_hold_s + 0.016, 6.0)
	else:
		_player_glance_hold_s = 0.0
	_player_glance_last_pos = camera_pos
	var hold_bonus: float = clampf(_player_glance_hold_s / 3.0, 0.0, 0.4)
	_player_glance_strength = clampf(raw * (0.6 + hold_bonus), 0.0, 1.0)
	if _player_glance_strength > 0.55 and _guardian_companion_enabled():
		var now: int = int(Time.get_unix_time_from_system())
		var last_watch: int = int(_guardian_arc.get("_last_watch_unix", 0))
		if now - last_watch > 120:
			_guardian_arc["_last_watch_unix"] = now
			GuardianMind.record_player_action(_guardian_arc, "watched")


func get_player_glance() -> Dictionary:
	return {
		"point": _player_glance_point,
		"strength": _player_glance_strength,
	}


# Read the user's CO2 dosing config (0..1). Plants compare against their
# own co2_demand to compute growth + color + pearling response. The
# config is in TankConfig (set via the settings panel); we wrap it here
# so plants can query a single owner instead of touching TankConfig direct.
func co2_level() -> float:
	return dissolved_co2_level()


func dissolved_co2_level() -> float:
	if water_chemistry != null:
		return water_chemistry.dissolved_co2_level()
	var cfg: Node = AppServices.tank_config()
	if cfg == null:
		return 0.35
	var v: Variant = cfg.get("co2_level")
	if v == null:
		return 0.35
	return clampf(float(v), 0.0, 1.0)


func spawn_plant_fragment(at: Vector3, genome: Dictionary, ramp: Array,
		units: int, velocity: Vector3) -> void:
	_refresh_plant_fragment_churn_window()
	_plant_fragment_spawns += 1
	var frag: PlantFragment = null
	if _plant_fragment_pooling_enabled and not _plant_fragment_pool.is_empty():
		frag = _plant_fragment_pool.pop_back()
	else:
		frag = PlantFragment.new()
		_plant_fragment_allocations += 1
	if plants_root != null:
		if frag.get_parent() != plants_root:
			if frag.get_parent() != null:
				frag.reparent(plants_root)
			else:
				plants_root.add_child(frag)
	elif frag.get_parent() == null:
		add_child(frag)
	if not frag.finished.is_connected(_on_plant_fragment_finished):
		frag.finished.connect(_on_plant_fragment_finished)
	frag.init(at, genome, ramp, units, velocity)
	plant_fragments.append(frag)


func _on_plant_fragment_finished(frag: PlantFragment) -> void:
	plant_fragments.erase(frag)
	_plant_fragment_finishes += 1
	_refresh_plant_fragment_churn_window()
	if _plant_fragment_finishes >= PLANT_FRAGMENT_POOL_CHURN_GATE:
		_plant_fragment_pooling_enabled = true
	if _plant_fragment_pooling_enabled \
			and _plant_fragment_pool.size() < PLANT_FRAGMENT_POOL_CAP:
		frag.reset_for_pool()
		_plant_fragment_pool.append(frag)
	else:
		frag.queue_free()


func _refresh_plant_fragment_churn_window() -> void:
	var now: int = Time.get_ticks_msec()
	if _plant_fragment_window_started_msec == 0:
		_plant_fragment_window_started_msec = now
	elif now - _plant_fragment_window_started_msec > PLANT_FRAGMENT_CHURN_WINDOW_MSEC:
		_plant_fragment_window_started_msec = now
		_plant_fragment_spawns = 0
		_plant_fragment_finishes = 0
		_plant_fragment_pooling_enabled = false


func plant_fragment_pool_stats() -> Dictionary:
	return {
		"spawns": _plant_fragment_spawns,
		"finishes": _plant_fragment_finishes,
		"allocations": _plant_fragment_allocations,
		"pooled": _plant_fragment_pool.size(),
		"enabled": _plant_fragment_pooling_enabled,
		"cap": PLANT_FRAGMENT_POOL_CAP,
	}


# Light spectrum 0..1 (cool→warm). Used by plant red intensification:
# warm-leaning bulbs boost red plants further, cool-leaning bulbs dampen
# them. Same plumbing pattern as co2_level — single read, cached implicitly
# by the per-tick caller.
func light_spectrum() -> float:
	var cfg: Node = AppServices.tank_config()
	if cfg == null:
		return 0.5
	var v: Variant = cfg.get("light_spectrum")
	if v == null:
		return 0.5
	return clampf(float(v), 0.0, 1.0)


# Shift+click glass tap — brief attract pulse so bold fish drift toward the ripple.
# SENTIENCE_THE_SPARK B30 — write habituated + scale strength (cry-wolf when bored).
func pulse_glass_tap(world_pos: Vector3) -> void:
	_player_glance_point = world_pos
	var base_strength: float = 1.0
	var novelty_sum: float = 0.0
	var novelty_n: int = 0
	const TAP_R2: float = 49.0
	for ff in fish:
		if not is_instance_valid(ff):
			continue
		if ff.position.distance_squared_to(world_pos) > TAP_R2:
			continue
		FishSparkBehavior.glass_tap_habituation(ff, base_strength)
		novelty_sum += float(ff.habituated.get("player", 1.0))
		novelty_n += 1
	if novelty_n > 0:
		var mean_novelty: float = novelty_sum / float(novelty_n)
		base_strength *= clampf(mean_novelty, 0.12, 1.0)
	KeeperCare.broadcast_keeper_ambient(self, world_pos, "gaze", base_strength, 7.0)
	_player_glance_strength = base_strength
	_player_glance_hold_s = 3.0
	var tap_away: Vector3 = Vector3.ZERO
	var tap_n: int = 0
	for ff in fish:
		if not is_instance_valid(ff) or ff.get("_dying") == true:
			continue
		if ff.position.distance_squared_to(world_pos) > TAP_R2:
			continue
		var d: Vector3 = ff.position - world_pos
		d.y = 0.0
		if d.length_squared() > 0.04:
			tap_away += d.normalized()
			tap_n += 1
	if tap_n > 0:
		tap_away = (tap_away / float(tap_n)).normalized()
	_MotionFieldScript.inject_startle(fish, world_pos, base_strength * 0.55, tap_away, false)
	# Audible contract independent of whether any fish C-starts: a weak
	# panned plink scaled by habituation so cry-wolf taps stay soft.
	_play_ambient_event("startle", clampf(base_strength * 0.38, 0.08, 0.42),
		"", world_pos)
	_glass_tap_count += 1
	if daylight() < 0.28:
		NightWatch.note_night_disturbance(self)


var _glass_tap_count: int = 0
var _pending_witness_line: Dictionary = {}
var _shadow_cooldown: float = 0.0


func pulse_shadow(origin: Vector3, extent: float = 1.0) -> void:
	if _shadow_cooldown > 0.0:
		return
	_shadow_cooldown = 0.35
	_MotionFieldScript.inject_shadow(fish, origin, extent)
	topdown.pulse_density_wave(origin, 0.72)
	var w_node: Node = world_node()
	if w_node != null and w_node.has_method("spawn_burst_ripple"):
		w_node.spawn_burst_ripple(origin, 0.55)
	_play_ambient_event("startle", 0.72, "", origin)


func anticipated_feed_surface_pos() -> Vector3:
	if _feed_memory.is_empty():
		return Vector3.ZERO
	var sum: Vector3 = Vector3.ZERO
	var n: float = 0.0
	for entry in _feed_memory:
		var e: Dictionary = entry
		if float(e.get("t", 0.0)) >= FEED_MEMORY_TTL:
			continue
		var p: Vector3 = e.get("pos", Vector3.ZERO)
		var w: float = float(e.get("w", 1.0))
		p.y = maxf(p.y, substrate_top_y + 0.8)
		sum += p * w
		n += w
	if n <= 0:
		return Vector3.ZERO
	return sum / float(n)


func feeders_near(world_pos: Vector3, radius: float = 1.6) -> float:
	var r2: float = radius * radius
	var best: float = 0.0
	for f in fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		var d2: float = (f.global_position - world_pos).length_squared()
		if d2 < r2:
			best = maxf(best, 1.0 - sqrt(d2) / radius)
	return best


func _nudge_fish_feed_heatmap_at(world_pos: Vector3, weight: float) -> void:
	for f in fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		if f.feed_heatmap.size() == 0:
			continue
		var cell: int = FishMind.heatmap_cell_at(f, world_pos)
		if cell < 0 or cell >= f.feed_heatmap.size():
			continue
		f.feed_heatmap[cell] = minf(8.0, float(f.feed_heatmap[cell]) + weight)
		FishMind.note_heatmap_cell(f, cell, float(f.feed_heatmap[cell]))


func _apply_chemistry_stress_relief_immediate() -> void:
	if water_chemistry == null:
		return
	var nh3: float = float(water_chemistry.ammonia)
	var no2: float = float(water_chemistry.nitrite)
	var chem_now: float = maxf(clampf((nh3 - 0.25) / 0.75, 0.0, 1.0),
		clampf((no2 - 0.35) / 0.85, 0.0, 1.0))
	for f in fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		if f._prev_chem_stress - chem_now > 0.02:
			f.stress = clampf(f.stress - (f._prev_chem_stress - chem_now) * 0.45, 0.0, 1.0)
			f._relief_pulse = 1.0
		f._prev_chem_stress = chem_now


# Sample the tank-wide schooling pulse phase. Returns -1..1, sin-shaped.
# Fish.gd multiplies their school tightness by (1.0 + this * 0.15) so the
# tank visibly breathes in unison. Phase ticks in _tick.
func school_pulse() -> float:
	return sin(_school_pulse_phase)


# Raw phase (radians) for tail-wag lock among conspecific schoolers.
func school_pulse_phase() -> float:
	return _school_pulse_phase


# TOPDOWN §E — propagating synchronized turn wave (beat/downbeat triggered).
var topdown: SimTopdown = SimTopdown.new()


func pulse_startle_bolt(origin: Vector3, salience: float = 1.0, turn_away: Vector3 = Vector3.ZERO) -> void:
	topdown.pulse_startle_bolt(origin)
	var night: float = daylight()
	var night_scale: float = lerpf(0.58, 1.0, clampf(night / 0.35, 0.0, 1.0))
	var eff_sal: float = clampf(salience * night_scale, 0.0, 1.0)
	topdown.startle_bolt_remaining = lerpf(0.22, 0.62, eff_sal)
	var away: Vector3 = turn_away
	if away.length_squared() < 1e-4:
		away = Vector3.ZERO
	_MotionFieldScript.inject_startle(fish, origin, eff_sal, away, eff_sal > 0.5)
	# SENTIENCE_THE_SPARK #67 — radial water pulse when the tank startles.
	topdown.pulse_density_wave(origin, 0.88)
	var w_node: Node = world_node()
	if w_node != null and w_node.has_method("spawn_burst_ripple"):
		w_node.spawn_burst_ripple(origin)
	_play_ambient_event("startle", 0.55, "", origin)


func startle_bolt_active() -> bool:
	return topdown.startle_bolt_active()


func startle_bolt_origin() -> Vector3:
	return topdown.startle_bolt_origin


func topdown_wake_count() -> int:
	return SimTopdown.wake_count(self)


func topdown_caustic_beat() -> float:
	return SimTopdown.caustic_beat_pulse()


func pulse_sync_turn(dir: Vector3 = Vector3.ZERO, origin: Vector3 = Vector3.ZERO) -> void:
	topdown.pulse_sync_turn(dir, origin)


func sync_turn_heading_for(fish_pos: Vector3, instance_id: int) -> Vector3:
	return topdown.sync_turn_heading_for(fish_pos, instance_id)


func sync_turn_active() -> bool:
	return topdown.sync_turn_active()


func sync_polarization() -> float:
	return topdown.sync_polarization


func pulse_density_wave(origin: Vector3, strength: float = 1.0) -> void:
	topdown.pulse_density_wave(origin, strength)


func density_wave_push_at(pos: Vector3) -> Vector3:
	return topdown.density_wave_push_at(pos)


func flock_split_pull(instance_id: int, pos: Vector3) -> Vector3:
	return topdown.flock_split_pull(instance_id, pos)


func set_conduct_anchor(center: Vector3, radius: float, duration: float = 8.0) -> void:
	topdown.set_conduct_anchor(center, radius, duration)


func conduct_anchor_pull(pos: Vector3) -> Vector3:
	return topdown.conduct_anchor_pull(pos)


func pulse_predator_wave(origin: Vector3, away: Vector3) -> void:
	topdown.pulse_predator_wave(origin, away)


func register_sync_alignment(strength: float) -> void:
	topdown.register_sync_alignment(strength)


func topdown_motion_energy() -> float:
	return SimTopdown.motion_energy(self)


func topdown_tank_stress() -> float:
	return SimTopdown.tank_stress(self)


func topdown_cycle_ok() -> bool:
	return SimTopdown.cycle_ok(self)


func topdown_shadow_flash() -> float:
	return topdown.shadow_flash(self)


func sync_settle() -> float:
	return topdown.sync_settle


func _school_centroid_xz() -> Vector3:
	return SimTopdown._school_centroid(self)


# Append a mourning event (called when a named fish dies). Pruned in _tick.
func _record_mourning(species_id: String, pos: Vector3, weight: float = 1.0) -> void:
	if species_id == "":
		return
	# Weighted mourning (#90): a favorited / long-lived / alpha individual's
	# death mourns harder and longer than a random fry's.
	var dur: int = int(MOURNING_DURATION_S * clampf(weight, 1.0, 2.5))
	_mourning_events.append({
		"species": species_id,
		"position": pos,
		"until_unix": int(Time.get_unix_time_from_system()) + dur,
		"weight": clampf(weight, 1.0, 2.5),
	})
	# Cap so a long crash doesn't grow this unbounded.
	while _mourning_events.size() > 20:
		_mourning_events.pop_front()


# Return 0..1 mourning intensity for a fish of the given species at the
# given position. Fish.gd reads this in tick and uses it to dampen its
# top speed and tighten schooling cohesion — the school visibly slows
# around a recent death. O(active mournings); typically 0..2 entries.
func mourning_intensity_for(species_id: String, pos: Vector3) -> float:
	if _mourning_events.is_empty():
		return 0.0
	var now: int = int(Time.get_unix_time_from_system())
	var strongest: float = 0.0
	for entry in _mourning_events:
		var e: Dictionary = entry
		if String(e.get("species", "")) != species_id:
			continue
		var until: int = int(e.get("until_unix", 0))
		if until <= now:
			continue
		var ep: Vector3 = e.get("position", Vector3.ZERO)
		var d: float = ep.distance_to(pos)
		if d > MOURNING_RADIUS:
			continue
		# Distance + time falloff. Recent + close = ~1.0, far + about to
		# expire = ~0. Time normalisation goes (until - now) / DURATION.
		var ew: float = float(e.get("weight", 1.0))
		var eff_dur: float = float(MOURNING_DURATION_S) * ew
		var time_w: float = clampf(float(until - now) / eff_dur, 0.0, 1.0)
		var dist_w: float = 1.0 - d / (MOURNING_RADIUS * ew)
		if dist_w <= 0.0:
			continue
		strongest = maxf(strongest, time_w * dist_w * minf(ew, 1.4))
	return strongest


# SENTIENCE_THE_SPARK #98 — nearby fish loosen spacing; guardian line is delayed, not a toast.
func _schedule_witnessed_death(deceased: Fish) -> void:
	if deceased == null or not is_instance_valid(deceased):
		return
	const WITNESS_R2: float = 64.0
	var witness_n: int = 0
	for ff in fish:
		if not is_instance_valid(ff) or ff == deceased:
			continue
		if ff.position.distance_squared_to(deceased.position) > WITNESS_R2:
			continue
		ff._witnessed_death_spacing = maxf(float(ff._witnessed_death_spacing),
				lerpf(0.55, 1.0, 1.0 - deceased.position.distance_to(ff.position) / 8.0))
		if ff.species == deceased.species:
			witness_n += 1
	if witness_n <= 0 and deceased.fish_name == "":
		return
	_pending_witness_line = {
		"name": deceased.fish_name if deceased.fish_name != "" else deceased.species,
		"species": String(deceased.species),
		"t": 5.5,
		"witness_n": witness_n,
	}


func _tick_witnessed_death_line(dt: float) -> void:
	if _pending_witness_line.is_empty():
		return
	var remain: float = float(_pending_witness_line.get("t", 0.0)) - dt
	_pending_witness_line["t"] = remain
	if remain > 0.0:
		return
	var g: Fish = _find_guardian_fish()
	var dname: String = str(_pending_witness_line.get("name", "someone"))
	if g != null and _guardian_companion_enabled() \
			and float(_guardian_arc.get("speak_cd", 0.0)) <= 0.0:
		_guardian_arc["_witnessed_name"] = dname
		_speak_guardian(g, "witnessed_death", "", {
			"deceased_name": dname,
			"species": str(_pending_witness_line.get("species", "")),
			"witness_n": int(_pending_witness_line.get("witness_n", 0)),
		})
		_guardian_arc.erase("_witnessed_name")
	else:
		log_story_event("The school gave %s space after %s passed." % [
			"each other" if int(_pending_witness_line.get("witness_n", 0)) > 1 else "a moment",
			dname,
		])
	_pending_witness_line.clear()


func _apply_continuity_return_beats() -> void:
	if night_rt_f("return_grace_s") <= 0.0:
		return
	for ff in fish:
		if is_instance_valid(ff) and ff is Fish:
			FishContinuity.apply_return_beat(ff as Fish, self)


# Build the personalized epitaph for a named fish death. Reads bio dict so
# the story log says "Mira passed peacefully — 47 meals, 8 children, 3
# fights won" instead of the generic "First natural death — a tetra…".
# Returns "" if the fish lacks a name; caller falls back to the generic
# message in that case.
func _epitaph_for_fish(actor: Node) -> String:
	if actor == null or actor.get("fish_name") == null:
		return ""
	var fname: String = String(actor.fish_name)
	if fname == "":
		return ""
	var species_id: String = String(actor.species) if actor.get("species") != null else "fish"
	var parts: PackedStringArray = PackedStringArray()
	parts.append("%s, a %s, has passed" % [fname, species_id])
	if actor is Fish:
		var story: String = FishJournal.life_story_from_salient(actor)
		if story != "" and story.length() > 12:
			return story
	var bio_v: Variant = actor.get("bio")
	if bio_v is Dictionary:
		var bio_d: Dictionary = bio_v
		var meals: int = int(bio_d.get("meals_eaten", 0))
		var kids: int = int(bio_d.get("offspring", 0))
		var fights: int = int(bio_d.get("fights_won", 0))
		var stats: PackedStringArray = PackedStringArray()
		if meals > 0: stats.append("%d meals" % meals)
		if kids > 0: stats.append("%d children" % kids)
		if fights > 0: stats.append("%d fights won" % fights)
		if stats.size() > 0:
			parts.append(" — " + ", ".join(stats))
	parts.append(".")
	return "".join(parts)


# Return {offset: Vector3, strength: float} where offset points from
# `pos` toward the average of active feed memories within `radius`, and
# strength is 0..1 (higher = more / fresher memories). Used by fish.gd
# to bias the food finder. No allocations when memory is empty.
func recent_feed_spot_bias(pos: Vector3, radius: float) -> Dictionary:
	if _feed_memory.is_empty():
		return {"offset": Vector3.ZERO, "strength": 0.0}
	var sum: Vector3 = Vector3.ZERO
	var weight_total: float = 0.0
	var r2: float = radius * radius
	for entry in _feed_memory:
		var e: Dictionary = entry
		var p: Vector3 = e.get("pos", Vector3.ZERO)
		var t: float = float(e.get("t", 0.0))
		if t >= FEED_MEMORY_TTL:
			continue
		var d2: float = pos.distance_squared_to(p)
		if d2 > r2:
			continue
		# Weight = freshness × proximity. Both 0..1.
		var freshness: float = 1.0 - t / FEED_MEMORY_TTL
		var prox: float = 1.0 - sqrt(d2) / radius
		var w: float = freshness * prox
		sum += (p - pos) * w
		weight_total += w
	if weight_total <= 0.0001:
		return {"offset": Vector3.ZERO, "strength": 0.0}
	return {
		"offset": sum / weight_total,
		"strength": clampf(weight_total / float(FEED_MEMORY_CAP), 0.0, 1.0),
	}
# Live adult+baby snail count, refreshed each tick from the baby-snail scan
# loop. Used by the O2 model for snail respiration (cheap: avoids a second
# walk of snails_root just for the oxygen step).
var snail_count: int = 0
var total_plant_biomass: int = 0
var surface_plant_biomass: float = 0.0
# Health-weighted biomass: melting / etiolating / bleaching plants count for
# little, so a plant crash compounds into an O2 crisis (#29). Updated each tick
# alongside total_plant_biomass.
var total_photosynthetic_biomass: float = 0.0

# ---- Carrying-capacity model ----
# Plants are the bottleneck for sustainable fish stocking — they oxygenate
# the water, soak ammonia/nitrate, and provide cover for fry. We expose a
# soft cap derived from plant biomass + an aeration bonus + a tank-volume
# multiplier. The cap is "soft" in that breeding doesn't hard-stop at the
# threshold — instead every fish over the cap accumulates background
# stress proportional to the overshoot, which throttles breeding via the
# existing stress-blocks-courtship gate. The HUD also shows the
# current/cap ratio so the player gets a visible warning before the
# tank crashes.
const CARRYING_CAPACITY_PLANT_DIVISOR: float = 18.0
const CARRYING_CAPACITY_AERATION_BONUS: int = 3
const CARRYING_CAPACITY_FILTER_BACTERIA: float = 24.0
const CARRYING_CAPACITY_SPONGE_BACTERIA: float = 18.0
const CARRYING_CAPACITY_MIN: int = 6
const CARRYING_CAPACITY_MAX: int = 80


# Return the world-space position of the closest driftwood voxel to
# `pos`, or Vector3.ZERO if none / world has no driftwood. Used by
# wood-grazer fish (bristlenose pleco) to bias toward the log when
# they're hungry. Cheap — walks world._driftwood_voxels which is bounded
# to a few hundred voxels at most. Throttled to once a second per fish
# via the caller's gating.
func nearest_driftwood_pos(pos: Vector3) -> Vector3:
	var w: Node = world_node()
	if w == null:
		return Vector3.ZERO
	var dw_v: Variant = w.get("_driftwood_voxels")
	if not (dw_v is Array):
		return Vector3.ZERO
	var dw: Array = dw_v
	if dw.is_empty():
		return Vector3.ZERO
	var best: Vector3 = Vector3.ZERO
	var best_d2: float = 1e9
	for v in dw:
		if v == null or not is_instance_valid(v):
			continue
		var d2: float = (v.global_position - pos).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best = v.global_position
	return best


func fish_carrying_capacity() -> int:
	var w_volume_mult: float = 1.0
	var w: Node = world_node()
	if w != null:
		# Scale gently with tank volume. Tiny scenarios (polyp jar) get a
		# proportionally lower cap; big show tanks get a little more.
		var hw: Variant = w.get("TANK_HALF_W")
		var hd: Variant = w.get("TANK_HALF_D")
		var h: Variant = w.get("TANK_HEIGHT")
		if hw != null and hd != null and h != null:
			var ref_vol: float = 8.0 * 4.0 * 7.0 * 4.0  # the default-tank volume
			var live_vol: float = float(hw) * float(hd) * float(h) * 4.0
			w_volume_mult = clampf(live_vol / ref_vol, 0.4, 1.6)
	var biomass_cap: int = int(float(total_plant_biomass) / CARRYING_CAPACITY_PLANT_DIVISOR)
	var aeration_bonus: int = 0
	var bacterial_support: float = 0.0
	match aeration_fixture:
		"filter":
			aeration_bonus = CARRYING_CAPACITY_AERATION_BONUS + 2
			bacterial_support = CARRYING_CAPACITY_FILTER_BACTERIA * equipment_efficiency()
		"disk":
			aeration_bonus = CARRYING_CAPACITY_AERATION_BONUS
			bacterial_support = CARRYING_CAPACITY_SPONGE_BACTERIA
		"stick":
			aeration_bonus = CARRYING_CAPACITY_AERATION_BONUS - 1
		_:
			aeration_bonus = 0
	# Established substrate/filter bacteria also support sparse scapes. A
	# stone garden should not need a jungle's canopy to avoid stocking stress.
	# Fresh colonies and reduced aeration get proportionally less support.
	if water_chemistry != null:
		bacterial_support *= clampf(water_chemistry.bacteria_colony, 0.0, 1.0)
		var cfg_air: Node = _cfg()
		if cfg_air != null:
			bacterial_support *= clampf(float(cfg_air.aeration_strength), 0.0, 1.0)
	else:
		bacterial_support = 0.0
	var raw: float = (float(biomass_cap) + float(aeration_bonus) + bacterial_support) * w_volume_mult
	var soft: int = clampi(int(round(raw)), CARRYING_CAPACITY_MIN, CARRYING_CAPACITY_MAX)
	# Density dial + hard node ceiling (see TankConfig.population_cap).
	# Resolved through _cfg() rather than the bare autoload identifier so
	# this file still compiles in the headless `extends SceneTree` smoke
	# scripts, which run without autoloads registered.
	var cfg_pop: Node = _cfg()
	if cfg_pop == null:
		return soft
	return int(cfg_pop.population_cap("fish", soft))


# Lagged carrying capacity (#35): the tank doesn't respond instantly to a
# plant crash. _cap_smooth trails fish_carrying_capacity() so a sudden loss of
# plants gives the fish a grace period before stocking pressure ramps —
# delayed density-dependent feedback, the way a real tank's bioload lags its
# biofiltration.
var _cap_smooth: float = -1.0


func _tick_carrying_capacity(dt: float) -> void:
	var target: float = float(fish_carrying_capacity())
	if _cap_smooth < 0.0:
		_cap_smooth = target
	else:
		# ~30 s time constant; capacity drops are felt gently, gains arrive
		# only as fast as plants actually regrow anyway.
		_cap_smooth = lerpf(_cap_smooth, target, clampf(dt / 30.0, 0.0, 1.0))


func fish_carrying_capacity_smoothed() -> int:
	if _cap_smooth < 0.0:
		return fish_carrying_capacity()
	return maxi(CARRYING_CAPACITY_MIN, int(round(_cap_smooth)))


# Returns the live fish count / capacity ratio. Above 1.0 = over-stocked
# and fish are accumulating stress at the rate (ratio - 1.0) * 0.06/s.
func fish_stocking_ratio() -> float:
	var cap: int = fish_carrying_capacity_smoothed()
	if cap <= 0:
		return 0.0
	return float(fish.size()) / float(cap)


# Long-arc bookkeeping: maturation milestones, tank legacy, stability curve,
# equipment aging, anniversary reflections. Runs every tick but does its heavy
# work on slow cadences.
func _tick_long_arc(dt: float) -> void:
	# Equipment aging (#77): filter media matures over the first sim-days
	# (better biofiltration) then slowly clogs until the player rinses it.
	if aeration_fixture == "filter":
		_filter_media_age_s += dt
		_filter_clog = clampf(_filter_clog + dt * 0.0000045, 0.0, 0.5)
	# LOOM #301/#251: feed the one tank self-model its samples every tick.
	_tank_vitals.observe(self, dt)
	# Stability curve (#76): how steady the tank's chemistry is. 1.0 = serene,
	# 0 = crashing. Smoothed so it reads as a slow-settling line. The
	# instantaneous formula now lives in TankVitals (the single owner, #301);
	# this is a reader of it.
	_stability_sample_t -= dt
	if _stability_sample_t <= 0.0:
		_stability_sample_t = 1.0
		var inst: float = TankVitalsScript.stability_instant(self)
		stability = lerpf(stability, inst, 0.08)
		# Crash legacy (#75): record when the tank dips into a real crash so the
		# anniversary can recall "survived 2 crashes."
		if stability < 0.30 and not _crash_latch:
			_crash_latch = true
			tank_legacy["crashes"] = int(tank_legacy.get("crashes", 0)) + 1
			for ff in fish:
				if is_instance_valid(ff) and ff.bio is Dictionary:
					ff.bio["near_deaths"] = int(ff.bio.get("near_deaths", 0)) + 1
					MakeItThere.hardship_bio_boost(ff)
		elif stability > 0.55:
			_crash_latch = false
	# Slow cadence: legacy peaks + day milestones + anniversary.
	_long_arc_t -= dt
	if _long_arc_t <= 0.0:
		_long_arc_t = 5.0
		tank_legacy["peak_fish"] = maxi(int(tank_legacy.get("peak_fish", 0)), fish.size())
		tank_legacy["peak_shrimp"] = maxi(int(tank_legacy.get("peak_shrimp", 0)), shrimp.size())
		tank_legacy["peak_biomass"] = maxi(int(tank_legacy.get("peak_biomass", 0)), total_plant_biomass)
		_check_maturation_milestones()
		_note_calendar_moments()


# Gentle care nudges (#91/#92): when the tank drifts toward imbalance, surface
# ONE soft, optional suggestion framed as the tank asking for help — never a
# failure popup, and never repeated back-to-back. Every problem has a visible
# tell; this names it kindly and suggests a care action that matters (#93).
func _tick_care_nudge(dt: float) -> void:
	_nudge_timer -= dt
	if _nudge_timer > 0.0:
		return
	_nudge_timer = 75.0
	if water_chemistry == null:
		return
	var msg: String = ""
	var key: String = ""
	if float(water_chemistry.toxic_ammonia) > 0.06:
		key = "nh3"
		msg = "Ammonia is stressing the fish — ease off feeding while the biofilter catches up."
	elif dissolved_o2 < 0.42:
		key = "o2"
		msg = "The fish are gulping near the surface — more plants, fewer fish, or a water change would help."
	elif float(water_chemistry.nitrate) > 1.1:
		key = "no3"
		msg = "Nitrate is climbing — a partial water change or some floating plants would freshen it."
	elif bloom_intensity > 0.55:
		key = "bloom"
		msg = "Algae is taking hold — more plants or floating cover will starve it out."
	elif _filter_clog > 0.35:
		key = "clog"
		msg = "The filter flow is dropping — a quick rinse would restore it."
	if msg == "" or key == _last_nudge:
		# Don't repeat the same nudge twice in a row; let it breathe.
		if msg == "":
			_last_nudge = ""
		return
	_last_nudge = key
	# Severity 1 = gentle. Don't spam the permanent story log with nudges.
	emit_eco_event("care", msg, 1, false)


func _guardian_companion_enabled() -> bool:
	var cfg := _cfg()
	return cfg != null and bool(cfg.get("guardian_companion_enabled"))


func _connect_ai_bio() -> void:
	if _ai_bio_connected:
		return
	var ai: Node = AppServices.ai_director()
	if ai != null and ai.has_signal("fish_bio_ready"):
		ai.fish_bio_ready.connect(_on_fish_bio_ready)
		_ai_bio_connected = true


func _on_fish_bio_ready(fish_id: String, bio: String) -> void:
	for f in fish:
		if is_instance_valid(f) and String(f.id) == fish_id:
			f.character_bio = bio
			return


func is_guardian_creature(c: Node) -> bool:
	return is_instance_valid(c) and c is Fish and bool(c.is_guardian)


func _find_guardian_fish() -> Fish:
	for f in fish:
		if not is_instance_valid(f) or not (f is Fish):
			continue
		if f.is_queued_for_deletion() or f.get("_dying") == true:
			continue
		if f.is_guardian:
			return f
	return null


func _tick_guardian(dt: float) -> void:
	if not _guardian_companion_enabled():
		return
	_connect_ai_bio()
	_connect_guardian_ai()
	_ensure_guardian_arc()
	var g: Fish = _find_guardian_fish()
	if g == null:
		_ensure_guardian()
		g = _find_guardian_fish()
	if g == null:
		return
	GuardianMind.update_player_read(_guardian_arc, _feed_time_history)
	var result: Dictionary = GuardianFish.evaluate_tick(g, self, _guardian_arc, dt)
	if result.is_empty():
		if daylight() < 0.16 and rng.randf(SimRngScript.STREAM_EVENTS) < dt * 0.004:
			var quiet: String = GuardianMind.compose_quiet_inner_line(self, _guardian_arc, 0)
			GuardianMind.record_quiet_moment(_guardian_arc, quiet)
			_journal_append(quiet, "quiet_inner", "", "event")
		return
	var action: String = String(result.get("action", ""))
	_speak_guardian(g, String(result.get("situation", "")), action)
	_handle_guardian_action(action)


func _ensure_guardian_arc() -> void:
	if _guardian_arc.is_empty():
		_guardian_arc = GuardianMind.default_arc()
	else:
		GuardianMind.ensure_mind(_guardian_arc)


func _connect_guardian_ai() -> void:
	if _ai_guardian_connected:
		return
	var ai: Node = AppServices.ai_director()
	if ai == null:
		return
	if ai.has_signal("guardian_line_ready"):
		ai.guardian_line_ready.connect(_on_guardian_line_ready)
	if ai.has_signal("guardian_line_streaming"):
		ai.guardian_line_streaming.connect(_on_guardian_line_streaming)
	_ai_guardian_connected = true


func _voice_presentation_enabled() -> bool:
	var cfg := _cfg()
	return cfg != null and not bool(cfg.sentience_voice_off)


func _on_guardian_line_streaming(cache_key: String, partial: String) -> void:
	if partial.strip_edges() == "":
		return
	GuardianJournal.upgrade_entry_text(_guardian_journal, cache_key, partial)
	if _voice_presentation_enabled():
		emit_signal("guardian_recap_streaming", partial.strip_edges())


func _on_guardian_line_ready(cache_key: String, line: String, _source: String) -> void:
	if cache_key == "" or line.strip_edges() == "":
		return
	GuardianJournal.upgrade_entry_text(_guardian_journal, cache_key, line)
	GuardianMind.remember_line(_guardian_arc, line)
	if not _voice_presentation_enabled():
		return
	var g: Fish = _find_guardian_fish()
	if g != null and is_instance_valid(g):
		emit_signal("guardian_spoke", line.strip_edges(), g, "refined")


func _speak_guardian(g: Fish, situation: String, action: String = "", extra: Dictionary = {}) -> void:
	if g == null or not is_instance_valid(g) or situation == "":
		return
	_ensure_guardian_arc()
	if extra.has("gap_human"):
		_guardian_arc["_away_gap"] = String(extra.get("gap_human", ""))
	if extra.has("away_summary"):
		_guardian_arc["_away_summary"] = String(extra.get("away_summary", ""))
	var chapter: int = int(_guardian_arc.get("chapter", 0))
	var template: String = GuardianFish.arc_chapter_line(g, self, _guardian_arc, chapter, situation)
	_guardian_arc.erase("_away_gap")
	_guardian_arc.erase("_away_summary")
	var day_label: String = sim_day_label()
	var cache_key: String = GuardianMind.cache_key(_guardian_id, situation, day_label)
	var ctx: Dictionary = GuardianMind.build_ai_context(g, self, _guardian_arc, situation)
	ctx["situation"] = situation
	ctx["interpreted"] = GuardianMind.interpreted_situation(g, self, _guardian_arc, situation)
	for k in extra:
		ctx[k] = extra[k]
	var line: String = template
	var ai: Node = AppServices.ai_director()
	if ai != null and ai.has_method("queue_guardian_line"):
		line = String(ai.queue_guardian_line(ctx, template, cache_key))
	GuardianMind.remember_line(_guardian_arc, line)
	_journal_append(line, situation, cache_key, "template")
	if _voice_presentation_enabled():
		var display_action: String = action if action != "" else situation
		emit_signal("guardian_spoke", line, g, display_action)


func _journal_append(text: String, situation: String, cache_key: String, source: String) -> void:
	if text.strip_edges() == "":
		return
	var woven: String = GuardianJournal.weave_callback(_guardian_journal, text, situation)
	var tags: PackedStringArray = PackedStringArray([situation])
	if situation == "quiet_inner":
		tags.append("quiet")
	GuardianJournal.append_entry(_guardian_journal, woven,
			int(_guardian_arc.get("chapter", 0)), tags, {
				"t": elapsed_runtime_s,
				"tank_age_s": tank_age_s,
				"sim_day": sim_day_label(),
				"source": source,
				"cache_key": cache_key,
			})


func _maybe_guardian_journal_from_story(text: String) -> void:
	if not _guardian_companion_enabled() or _guardian_id == "":
		return
	var low: String = text.to_lower()
	if low.contains("dissolved o") or low.contains("filter rinsed"):
		return
	_journal_append("I noticed: %s" % text, "event", "", "event")


func usual_feed_hour() -> int:
	_ensure_guardian_arc()
	var mind: Dictionary = GuardianMind.ensure_mind(_guardian_arc)
	return int(mind.get("usual_feed_hour", -1))


func greet_known_fish() -> void:
	var front_z: float = -2.4
	var host: Node = world_node()
	if host != null and host.get("TANK_HALF_D") != null:
		front_z = -float(host.TANK_HALF_D) * 0.72
	for f in fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		var named: bool = String(f.get("fish_name")) != ""
		var favorite: bool = has_method("is_favorite") and is_favorite(f)
		var guardian: bool = bool(f.get("is_guardian"))
		if not _Moments.knows_keeper(guardian, favorite, named):
			continue
		f._interest_target = Vector3(f.position.x * 0.35, f.position.y, front_z)
		f._interest_remaining = 3.6
		if favorite:
			f.set_meta("_greeting_glow", 3.2)


func note_time_away(gap_s: int) -> void:
	if gap_s < 3600:
		return
	var away_days: float = float(gap_s) / 86400.0
	var add_s: float = minf(away_days * 0.5 * WaterChemistry.SIM_DAY_S, WaterChemistry.SIM_DAY_S * 14.0)
	tank_age_s += add_s
	var host: Node = world_node()
	if host != null and host.has_method("_push_hardscape_age"):
		host._push_hardscape_age()


func on_player_focus_in() -> void:
	greet_known_fish()
	var away_cfg := _cfg()
	var away_last: int = int(away_cfg.last_quit_unix) if away_cfg != null else 0
	var away_now: int = int(Time.get_unix_time_from_system())
	note_time_away(away_now - away_last if away_last > 0 else 0)
	if not _guardian_companion_enabled():
		return
	_ensure_guardian_arc()
	var g: Fish = _find_guardian_fish()
	if g == null:
		return
	var cfg := _cfg()
	var last: int = int(cfg.last_quit_unix) if cfg != null else 0
	var now: int = int(Time.get_unix_time_from_system())
	var gap_s: int = now - last if last > 0 else 0
	GuardianMind.record_visit(_guardian_arc, now, gap_s)
	GuardianMind.update_player_read(_guardian_arc, _feed_time_history)
	GuardianMind.note_tank_started(_guardian_arc, int(sim_day()))
	GuardianMind.maybe_advance_chapter(_guardian_arc, tank_age_s)
	var mind: Dictionary = GuardianMind.ensure_mind(_guardian_arc)
	var visits: int = int(mind.get("visit_count", 0))
	if visits == 1:
		GuardianMind.record_milestone(_guardian_arc, "the day you first watched the glass")
	elif visits == 10:
		GuardianMind.record_milestone(_guardian_arc, "a familiar rhythm between us")
	if MakeItThere.us_milestone_ready(_guardian_arc):
		MakeItThere.record_us_milestone(_guardian_arc)
	_maybe_guardian_daily_entry(g)
	MakeItThere.apply_guardian_hello(g, _guardian_arc, _make_it_there_session, visits)
	MakeItThere.try_one_shot_on_focus(self, _guardian_arc, visits,
			float(mind.get("care_trust", 0.0)))
	# Body-before-voice arrival hitch (#2): turn toward glass before any line.
	g._reaction_remaining = maxf(g._reaction_remaining, 0.42)
	g._interest_target = _player_glance_point
	g._interest_remaining = 0.55
	if gap_s >= 120 and float(_guardian_arc.get("speak_cd", 0.0)) <= 0.0:
		var action: String = "intro" if _guardian_id != "" and gap_s >= 900 else ""
		var speak_fn := func() -> void:
			if is_instance_valid(g):
				_speak_guardian(g, "arrival", action)
		get_tree().create_timer(0.38).timeout.connect(speak_fn, CONNECT_ONE_SHOT)
	if gap_s >= 1800 and g != null:
		var quiet: String = GuardianMind.compose_quiet_inner_line(self, _guardian_arc, gap_s)
		GuardianMind.record_quiet_moment(_guardian_arc, quiet)
		_journal_append(quiet, "quiet_inner", "", "event")
	_deliver_fish_return_conversation(gap_s)


func _tick_make_it_there(dt: float) -> void:
	var anticipated: bool = feed_anticipation_active()
	var fed_recently: bool = false
	if _last_feed_unix > 0:
		fed_recently = int(Time.get_unix_time_from_system()) - _last_feed_unix < 120
	if MakeItThere.tick_feed_disappointment(self, anticipated, fed_recently,
			_make_it_there_session, dt):
		_make_it_there_session["feed_disappointed"] = true
		var g: Fish = _find_guardian_fish()
		if g != null and is_instance_valid(g):
			g.mood = clampf(g.mood - 0.12, -1.0, 1.0)
			g._interest_target = _player_glance_point
			g._interest_remaining = 0.35
	_ensure_guardian_arc()
	MakeItThere.tick_sim(self, _guardian_arc, _make_it_there_session, dt)
	MakeItThere.try_grief_care(self, _guardian_arc)


func _tick_night_watch(dt: float) -> void:
	tick_night_disturb_decay(dt)
	decay_return_grace(dt)
	_tick_witnessed_death_line(dt)
	tick_dawn_spark_decay(dt)
	tick_confession_cooldown(dt)
	NightWatch.tick_sim(self, dt, _room_idle_s)
	_tank_mind = TankMind.ensure(self)
	# Idempotent: installs the chronicle watcher once the sim is live.
	TankChronicle.attach(self)


func note_luminous_farewell(f: Fish) -> void:
	if f == null or not is_instance_valid(f):
		return
	var g: Fish = _find_guardian_fish()
	if g != null and float(_guardian_arc.get("speak_cd", 0.0)) <= 0.0:
		_guardian_arc["_farewell_name"] = f.fish_name if f.fish_name != "" else f.species
		_speak_guardian(g, "luminous_farewell", f.fish_name)
		_guardian_arc.erase("_farewell_name")
	if f.fish_name != "" and randf() < 0.6:
		append_fish_journal_entry(f, "A last bright day — gentle and unhurried.",
				PackedStringArray(["farewell"]))
	if _voice_presentation_enabled() and f.familiarity >= 0.35:
		speak_creature_thought(f, "keeper_goodbye")


func spark_calm() -> float:
	return _spark_calm


func spark_vespers() -> bool:
	return _spark_vespers


func spark_night_cathedral() -> bool:
	return _spark_night_cathedral


func on_player_focus_out() -> void:
	if not _guardian_companion_enabled():
		return
	_ensure_guardian_arc()
	_away_dream_count = 0
	GuardianMind.record_departure(_guardian_arc, int(Time.get_unix_time_from_system()))
	var g: Fish = _find_guardian_fish()
	if g == null:
		return
	var mind: Dictionary = GuardianMind.ensure_mind(_guardian_arc)
	var sit: String = MakeItThere.departure_line(_guardian_arc, float(mind.get("care_trust", 0.0)))
	if float(_guardian_arc.get("speak_cd", 0.0)) <= 0.0:
		_speak_guardian(g, sit, "")


func _maybe_guardian_daily_entry(g: Fish) -> void:
	var day: int = int(sim_day())
	if int(_guardian_arc.get("last_daily_entry_day", -1)) == day:
		return
	_guardian_arc["last_daily_entry_day"] = day
	if float(_guardian_arc.get("speak_cd", 0.0)) <= 0.0:
		_speak_guardian(g, "daily", "")


func get_guardian_journal() -> Array:
	return _guardian_journal


func export_guardian_journal_plain() -> String:
	var g: Fish = _find_guardian_fish()
	var nm: String = g.fish_name if g != null and g.fish_name != "" else "Guardian"
	return GuardianJournal.export_plain(_guardian_journal, nm)


func _ensure_guardian() -> void:
	if not _guardian_companion_enabled() or fish.is_empty():
		return
	_ensure_guardian_arc()
	if _guardian_id != "":
		for f in fish:
			if is_instance_valid(f) and String(f.id) == _guardian_id:
				for g in fish:
					if is_instance_valid(g):
						g.is_guardian = false
				f.is_guardian = true
				return
	var pick: Fish = null
	if primary_favorite_id != "":
		for f in fish:
			if is_instance_valid(f) and String(f.id) == primary_favorite_id:
				pick = f
				break
	if pick == null:
		var best_b: float = -1.0
		for f in fish:
			if not is_instance_valid(f) or f.fish_name == "":
				continue
			var b: float = float(f.personality.get("boldness", 0.5)) \
				if not f.personality.is_empty() else 0.5
			if b > best_b:
				best_b = b
				pick = f
	if pick == null:
		for f in fish:
			if is_instance_valid(f) and f.fish_name != "":
				pick = f
				break
	if pick == null:
		for f in fish:
			if is_instance_valid(f):
				pick = f
				break
	if pick == null or not is_instance_valid(pick):
		return
	for f in fish:
		if is_instance_valid(f):
			f.is_guardian = false
	pick.is_guardian = true
	ensure_id(pick)
	if _guardian_id != "" and _guardian_id != String(pick.id):
		# Torch-pass (#47): successor inherits journal + memory of predecessor.
		var mind: Dictionary = GuardianMind.ensure_mind(_guardian_arc)
		mind["predecessor_name"] = _guardian_predecessor_name
		mind["predecessor_note"] = _guardian_predecessor_bio
		GuardianMind.inherit_predecessor_bond(_guardian_arc, _guardian_predecessor_name,
				_guardian_predecessor_moniker, _guardian_predecessor_memories)
		GuardianJournal.merge_predecessor(_guardian_journal,
				_guardian_predecessor_journal,
				_guardian_predecessor_name,
				_guardian_predecessor_bio,
				_guardian_predecessor_moniker,
				_guardian_predecessor_memories,
				_guardian_predecessor_legend)
		GuardianMind.apply_personality_drift(_guardian_arc, "successor")
		if _guardian_predecessor_name != "":
			var ring: Array = MindConversation.ensure_ring(pick)
			ring.append({
				"role": "keeper",
				"text": "they told me about %s" % _guardian_predecessor_name,
				"t": Time.get_ticks_msec(),
			})
			pick._dialogue_ring = ring
		_speak_guardian(pick, "successor", "successor")
	elif _guardian_id == "":
		_speak_guardian(pick, "arrival", "intro")
		MakeItThere.apply_burn_bright_blessing(pick, self)
		MakeItThere.try_song_moment(self, _guardian_arc, "first_guardian")
		MakeItThere.record_parenting(_guardian_arc, "patient")
	_guardian_id = String(pick.id)
	if pick.character_bio == "":
		pick.character_bio = GuardianFish.offline_guardian_bio(pick)
	if pick.has_method("_refresh_character_bio"):
		pick._refresh_character_bio()


func _handle_guardian_action(action: String) -> void:
	match action:
		"drop_feed":
			_guardian_drop_feed()
		"enable_autofeed":
			var cfg := _cfg()
			if cfg != null:
				cfg.auto_feed_fauna = true


func _guardian_drop_feed() -> void:
	var w := world_node()
	var spawn_x: float = 0.0
	var spawn_z: float = 0.0
	if w != null and w.has_method("sample_xz_in_tank"):
		var xz: Vector2 = w.sample_xz_in_tank(0.5)
		spawn_x = xz.x
		spawn_z = xz.y
	var fy: float = 5.95
	if w != null:
		var water_h = w.get("WATER_HEIGHT")
		if water_h != null:
			fy = float(water_h) - 0.55
	_spawn_waste(Vector3(spawn_x, fy, spawn_z), 0.5, WasteParticle.KIND_FOOD)


# Maturation milestones (#71) + anniversary reflection (#80).
func _check_maturation_milestones() -> void:
	if _is_saltwater_tank():
		return
	var day: int = int(sim_day())
	var beats: Dictionary = {
		30: "Day 30: the biofilm has matured — the tank runs itself now.",
		60: "Day 60: the soil has mellowed; growth steadies into old-growth calm.",
		90: "Day 90: a settled, self-sustaining little world.",
	}
	for d in beats.keys():
		if day >= int(d) and not _milestone_flags.has(d):
			_milestone_flags[d] = true
			log_story_event(String(beats[d]))
	# Closing-loop message (#100): the quiet payoff. Once the tank is genuinely
	# established and serene, name the Walstad metaphor the whole thing is for —
	# a small complete world where waste becomes food, death becomes soil, and
	# light becomes growth, keeping itself alive.
	if not _milestone_flags.has("closing_loop") \
			and water_chemistry != null \
			and water_chemistry.cycle_phase >= WaterChemistry.CyclePhase.ESTABLISHED \
			and stability > 0.7 and total_plant_biomass > 120:
		_milestone_flags["closing_loop"] = true
		log_story_event("The loop has closed — waste becomes food, death becomes soil, light becomes growth. The tank keeps itself alive now.")
		var g_loop: Fish = _find_guardian_fish()
		if g_loop != null and _guardian_companion_enabled():
			_speak_guardian(g_loop, "closing_loop", "")
	# Anniversary reflection every 30 days past 90.
	if day >= 120 and day % 30 == 0:
		var key: String = "anniv_%d" % day
		if not _milestone_flags.has(key):
			_milestone_flags[key] = true
			tank_legacy["anniversaries"] = int(tank_legacy.get("anniversaries", 0)) + 1
			log_story_event(anniversary_line())


# A quiet "this tank has lived" reflection (#80).
func anniversary_line() -> String:
	var day: int = maxi(1, int(sim_day()))
	return "This tank has been alive %d days — peak of %d fish, %d shrimp; survived %d crash(es)." % [
		day, int(tank_legacy.get("peak_fish", 0)),
		int(tank_legacy.get("peak_shrimp", 0)),
		int(tank_legacy.get("crashes", 0))]


# Filter biofiltration + flow efficiency from media maturity − clogging (#77).
func equipment_efficiency() -> float:
	if aeration_fixture != "filter":
		return 1.0
	var mature: float = clampf(_filter_media_age_s / (WaterChemistry.SIM_DAY_S * 3.0), 0.0, 1.0)
	return clampf(0.85 + mature * 0.25 - _filter_clog, 0.6, 1.1)


# Player maintenance: rinse the filter (#77) — restores flow, costs a little
# bacteria (you rinse some biofilm away).
func rinse_filter() -> void:
	_filter_clog = 0.0
	if water_chemistry != null:
		water_chemistry.bacteria_colony = maxf(0.04, float(water_chemistry.bacteria_colony) - 0.08)
	log_story_event("Filter rinsed — flow restored.")


func get_filter_clog() -> float:
	return _filter_clog


# Player maintenance: water change (#93/#8) — dilutes nitrate, refreshes
# minerals. Surfaced via the care-nudge path and Care dock (PLAYER_WISH #1).
func do_water_change(fraction: float = 0.35) -> void:
	if water_chemistry != null and water_chemistry.has_method("apply_water_change"):
		water_chemistry.apply_water_change(fraction)
	log_story_event("Water change — nitrate diluted, minerals refreshed.")
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene != null:
		var host: Variant = scene.get("world")
		if host != null and host.has_method("note_water_change"):
			host.note_water_change()
		if fraction >= 0.5 and host != null and host.has_method("note_deep_clean"):
			host.note_deep_clean()
	for ff in fish:
		if is_instance_valid(ff):
			note_keeper_care_for_fish(ff, "water_change")


var plant_growth_budget: int = 0
var _pearling_slots_used: int = 0
const PEARLING_MAX_SLOTS: int = 22
# Scaled by adaptive quality in main.gd (1.0 = full budget, 0 = off).
var pearling_budget_scale: float = 1.0
# All live snail nodes, rebuilt once per _tick from the "snails" group. Lets the
# same-tick overlap pass reuse the list instead of re-walking snails_root and
# string-comparing each child's script path.
var _live_snails: Array = []
# Cached autoloads / scene nodes — resolved lazily, reused thereafter. The
# per-tick "/root/TankConfig" lookup and per-event "AmbientAudio" tree walk were
# pure overhead since neither node ever moves.
var _cfg_cache: Node = null
var _ai_cache: Node = null
var _ambient_audio_cache: Node = null
# Cached active 3D camera for off-frustum brain-skip. Refreshed lazily when
# null/invalid. The camera is parented under SubViewport/World so we walk
# down from the running scene to find it once and reuse the reference.
var _cam_cache: Camera3D = null
# Alternates 0/1 each sim tick; off-frustum fish only run their brain when
# (instance_id % 2) == this phase, halving brain cost for entities the
# player can't see. Position integration still runs every render frame so
# fish stay where they should when the camera swings back to them.
var _off_frustum_phase: int = 0
var _plant_tick_index: int = 0
var _plant_tick_accum: Dictionary = {}
const PLANT_TICK_NEAR_DIST_SQ: float = 32.0 * 32.0
const CROWD_HALF_TICK_FISH: int = 32
const CROWD_HALF_TICK_PLANTS: int = 96
const PLANT_TICK_FAR_DIST_SQ: float = 44.0 * 44.0
var _guardian_mind_accum: float = 0.0
var _shrimp_brain_phase: int = 0
var _mind_tick_index: int = 0
var _save_mind_delta: bool = false


func set_save_mind_delta(v: bool) -> void:
	_save_mind_delta = v


func save_mind_delta() -> bool:
	return _save_mind_delta
var _waste_physics_batched: bool = false
const GUARDIAN_MIND_DT: float = 1.0 / 15.0
var _prev_tank_arousal: float = -1.0

var _accum: float = 0.0
var _stats_timer: float = 0.0
var _extinction_timer: float = 0.0
var _auto_feed_timer: float = 0.0


func _automatic_feed_portion_count() -> int:
	# Size rations by actual unmet appetite, not raw population. Healthy
	# grazers that already found biofilm/plants need no extra food.
	var demand: float = 0.0
	for f in fish:
		if is_instance_valid(f) and not f.is_queued_for_deletion() and not f._dying:
			demand += maxf(0.0, f.hunger - 0.32) / Fish.FOOD_HUNGER_DELTA
	for s in shrimp:
		if is_instance_valid(s) and not s.is_queued_for_deletion():
			# Detritivores get a small supplement only when grazing isn't enough.
			demand += maxf(0.0, s.hunger - 0.65) * 0.5
	var pending: int = 0
	for food in waste:
		if is_instance_valid(food) and not food.is_queued_for_deletion() \
				and food.kind == WasteParticle.KIND_FOOD:
			pending += 1
	var limit: int = 12
	if dissolved_o2 < 0.35 or water_chemistry.ammonia > 0.35:
		limit = 2
	return maxi(0, clampi(int(ceil(demand)), 0, limit) - pending)


func _drop_automatic_food(count: int) -> void:
	if count <= 0:
		return
	var pellet: float = 0.5
	if substrate != null:
		var cell_count: float = float(substrate.cells_x * substrate.cells_z)
		var n_density: float = substrate.total_above_baseline() / maxf(1.0, cell_count)
		if n_density > 0.10 or water_chemistry.ammonia > 0.35:
			pellet = 0.22
	var hungry: Array[Fish] = []
	for f in fish:
		if is_instance_valid(f) and not f.is_queued_for_deletion() and not f._dying and f.hunger > 0.32:
			hungry.append(f)
	hungry.sort_custom(func(a: Fish, b: Fish) -> bool: return a.hunger > b.hunger)
	var w: Node = world_node()
	var fy: float = 5.95
	if w != null and w.get("WATER_HEIGHT") != null:
		fy = float(w.get("WATER_HEIGHT")) - 0.55
	for i in count:
		var xz: Vector2 = Vector2.ZERO
		if i < hungry.size():
			# Spread the ration over hungry residents, giving shy and distant
			# school members a chance instead of one competitive feeding point.
			var pos: Vector3 = hungry[i].global_position
			xz = Vector2(pos.x, pos.z)
		elif w != null and w.has_method("sample_xz_in_tank"):
			xz = w.sample_xz_in_tank(0.5)
		_spawn_waste(Vector3(xz.x, fy, xz.y), pellet, WasteParticle.KIND_FOOD)


# Natural food pulse (#50): occasional "something fell in" surface event that
# the whole web reacts to — keeps the tank pulsing instead of flat-lining at
# equilibrium.
var _food_pulse_timer: float = 150.0
var _growth_debug_timer: float = 0.0
var _growth_debug_last: Dictionary = {}
var _flora_digest_day: int = -1

# ---- Long arc & time (H8) ----
# Maturation milestones (#71), tank legacy (#75), stability curve (#76),
# equipment aging (#77), anniversary reflection (#80).
var _milestone_flags: Dictionary = {}
var tank_legacy: Dictionary = {
	"peak_fish": 0, "peak_shrimp": 0, "peak_biomass": 0,
	"crashes": 0, "anniversaries": 0,
}
var stability: float = 1.0
var _stability_sample_t: float = 0.0
var _long_arc_t: float = 0.0
# Filter media matures (better biofiltration) then slowly clogs until rinsed.
var _filter_media_age_s: float = 0.0
var _filter_clog: float = 0.0
var _crash_latch: bool = false
# Gentle care nudges (#91/#92): the tank asks for help softly, never nags.
var _nudge_timer: float = 90.0
var _last_nudge: String = ""
var _has_logged_sterile_dissolve: bool = false
# Ecosystem diary — Walstad cycle headlines beyond first-death milestones.
var _diary_pulse_t: float = 240.0
var _diary_bloom_phase: int = 0          # 0 calm 1 rising 2 peak 3 crash
var _diary_o2_stressed: bool = false
var _diary_milestone_shrimp: int = 0
var _diary_milestone_fish: int = 0
var _diary_milestone_gen: int = 0
var _diary_last_morph_distinct: int = 0
var _logged_fish_extinct: bool = false
var _logged_shrimp_extinct: bool = false
var _logged_snail_extinct: bool = false
var _logged_plant_extinct: bool = false

# Rare rescue when a lineage is nearly gone — never repopulate from zero.
const RESILIENCE_INTERVAL_S: float = 24.0
const RESILIENCE_BANK_REFRESH_S: float = 7.0
const RESILIENCE_FISH_FLOOR: int = 2
const RESILIENCE_SHRIMP_FLOOR: int = 2
const RESILIENCE_SNAIL_FLOOR: int = 2
const RESILIENCE_PLANT_FLOOR: int = 4
const RESILIENCE_PLANT_BIOMASS_FLOOR: int = 40
const RESILIENCE_MAX_SNAIL_EGGS: int = 4
const RESILIENCE_RESCUE_CHANCE: float = 0.12
const RESILIENCE_WIND_SEED_CHANCE: float = 0.05
var _resilience_cooldown_s: float = 0.0
var _resilience_bank: Dictionary = {
	"fish": {},
	"shrimp": {},
	"snail": {},
	"plant": {},
}
const LIBRARY_ANALYSIS_REFRESH_S: float = 8.0
var _library_analysis_cache: Dictionary = {
	"fish": {},
	"shrimp": {},
	"snail": {},
	"plant": {},
}
const EVO_BURST_INTERVAL_S: float = 24.0
const EVO_BURST_CLUSTER_MIN: int = 2
const EVO_BURST_CLUSTER_MAX: int = 5
var _evo_burst_timer: float = 10.0

# ---- Save/load: stable per-entity IDs ----
# instance_id() is not stable across sessions, so anything that needs a
# saveable cross-reference (Fish.partner, Shrimp.partner, fish.target_plant,
# brooding parents) gets a string id minted here. The counter advances on
# every mint and is persisted in state.json so reloading doesn't recycle
# ids that point to still-alive entities.
var _next_entity_id: int = 1

# ---- Residents: favorites (player-pinned individuals) ----
# Set of creature ids (id -> true) the player has starred. Persisted in
# state.json as a top-level "favorites" array. Ids are minted on demand the
# first time a creature is favorited (see toggle_favorite), so a starred fish
# keeps its star across save/load even though most ids are minted lazily.
var favorite_ids: Dictionary = {}
# The one "primary" favorite the HUD can quick-jump to. Defaults to the first
# starred creature; persisted alongside favorites.
var primary_favorite_id: String = ""


func mint_id() -> String:
	var s: String = "e_" + str(_next_entity_id)
	_next_entity_id += 1
	return s


func tank_age_days() -> float:
	return tank_age_s / WaterChemistry.SIM_DAY_S


func sim_day() -> float:
	return tank_age_days()


func sim_day_label() -> String:
	return "Day %d" % maxi(1, int(sim_day()) + 1)


func hud_ecology_mode() -> String:
	if _is_saltwater_tank():
		return "reef"
	if water_chemistry == null:
		return "established"
	return WaterChemistry.hud_mode(water_chemistry.cycle_phase, sim_day(), false)


func _is_saltwater_tank() -> bool:
	var cfg := _cfg()
	if cfg == null or not cfg.has_method("current_substrate_profile"):
		return false
	return not not cfg.current_substrate_profile().get("is_saltwater", false)


func emit_eco_event(kind: String, text: String, severity: int = 1,
		log_story: bool = true) -> void:
	var key: String = "%s|%s" % [kind, text]
	if _eco_event_repeat_until.has(key) and tank_age_s < float(_eco_event_repeat_until[key]):
		return
	_eco_event_repeat_until[key] = tank_age_s + ECO_EVENT_REPEAT_S
	eco_event.emit(kind, text, severity)
	if log_story:
		log_story_event(text, true)


func apply_cycle_start_from_config() -> void:
	var cfg := AppServices.tank_config()
	if cfg == null or water_chemistry == null:
		return
	var mode: String = String(cfg.get("cycle_start_mode") if cfg.get("cycle_start_mode") != null else "fresh")
	if _is_saltwater_tank():
		water_chemistry.apply_reef_start()
		tank_age_s = WaterChemistry.SIM_DAY_S * 21.0
		dissolved_o2 = 0.90
	elif mode == "established":
		water_chemistry.apply_established_start()
		tank_age_s = WaterChemistry.SIM_DAY_S * 14.0
		dissolved_o2 = 0.88
	else:
		water_chemistry.apply_fresh_start()
		tank_age_s = 0.0
		dissolved_o2 = 0.85
	_filter_media_age_s = WaterChemistry.SIM_DAY_S * 3.0 \
		if mode == "established" or _is_saltwater_tank() else 0.0
	sync_aeration_from_config(false)


func _record_trophic_produced(amount: float) -> void:
	if amount <= 0.0:
		return
	trophic_ledger["produced"] = float(trophic_ledger.get("produced", 0.0)) + amount
	_trophic_hour_produced += amount


func _record_trophic_consumed(consumed_nv: float, leftover: float) -> void:
	# Absorbed by consumer; leftover re-enters only via _spawn_waste → produced.
	# Do not re-add leftover to produced here (that silently doubled food value).
	trophic_ledger["consumed"] = float(trophic_ledger.get("consumed", 0.0)) + consumed_nv
	var open_leftover: float = maxf(0.0, leftover)
	var absorbed: float = maxf(0.0, consumed_nv - open_leftover)
	trophic_ledger["absorbed"] = float(trophic_ledger.get("absorbed", 0.0)) + absorbed
	if open_leftover > 0.0 and open_leftover <= 0.04:
		# Tiny remainder evaporates as heat — document the loss; do not
		# discard the absorbed portion of the meal.
		trophic_ledger["lost"] = float(trophic_ledger.get("lost", 0.0)) + open_leftover
	_trophic_hour_recycled += absorbed * 0.4


func _record_trophic_deposited(amount: float) -> void:
	if amount <= 0.0:
		return
	trophic_ledger["deposited"] = float(trophic_ledger.get("deposited", 0.0)) + amount
	_trophic_hour_recycled += amount


func trace_food_web(chain_id: int, stage: String, amount: float, note: String = "") -> void:
	if food_web_trace == null:
		return
	food_web_trace.record(chain_id, stage, amount, note)
	if stage == FoodWebTraceScript.STAGE_SETTLE_DEPOSIT and chain_id > 0:
		_last_deposit_chain_id = chain_id


func food_web_events(limit: int = 16) -> Array:
	if food_web_trace == null:
		return []
	return food_web_trace.recent_events(limit)


func _refresh_tank_vitals(bloom_pressure: float, n_total: float, plant_biomass: int) -> void:
	var recycle_denom: float = maxf(0.001, float(trophic_ledger.get("consumed", 0.0)))
	var recycle_pct: float = clampf(
		(float(trophic_ledger.get("deposited", 0.0)) + _trophic_hour_recycled) / recycle_denom,
		0.0, 1.0)
	tank_vitals = {
		"o2": dissolved_o2,
		"nh3": water_chemistry.ammonia if water_chemistry != null else 0.0,
		"no2": water_chemistry.nitrite if water_chemistry != null else 0.0,
		"no3": water_chemistry.nitrate if water_chemistry != null else 0.0,
		"n_total": n_total,
		"bloom_pressure": bloom_pressure,
		"bloom_intensity": bloom_intensity,
		"cycle_phase": water_chemistry.cycle_phase if water_chemistry != null else 0,
		"cycle_label": _cycle_label_for_hud(),
		"bacteria_colony": water_chemistry.bacteria_colony if water_chemistry != null else 0.0,
		"alkalinity_proxy": water_chemistry.alkalinity_proxy if water_chemistry != null else 8.0,
		"reef_nutrients": water_chemistry.reef_nutrients if water_chemistry != null else 0.0,
		"is_saltwater": _is_saltwater_tank(),
		"tank_age_s": tank_age_s,
		"sim_day": sim_day(),
		"sim_day_label": sim_day_label(),
		"hud_mode": hud_ecology_mode(),
		"carrying_capacity": fish_carrying_capacity(),
		"stocking_ratio": fish_stocking_ratio(),
		"trophic_recycle_pct": recycle_pct,
		"trophic_recycle_hour_pct": clampf(
			_trophic_hour_recycled / maxf(0.001, _trophic_hour_produced), 0.0, 1.0),
		"waste_particles": waste.size(),
		"plant_biomass": plant_biomass,
		"floater_coverage": _floater_coverage(),
		"reef_bleach_level": _max_reef_bleach(),
		"ph": water_chemistry.ph if water_chemistry != null else 7.2,
		"dissolved_co2": water_chemistry.dissolved_co2 if water_chemistry != null else 0.4,
		"kh": water_chemistry.kh if water_chemistry != null else 4.0,
		"gh": water_chemistry.gh if water_chemistry != null else 6.0,
		"iron": water_chemistry.iron if water_chemistry != null else 0.7,
		"toxic_nh3": water_chemistry.toxic_ammonia if water_chemistry != null else 0.0,
		"stability": stability,
		"filter_clog": _filter_clog,
	}


func _cycle_label_for_hud() -> String:
	if _is_saltwater_tank():
		return WaterChemistry.reef_phase_label()
	if water_chemistry == null:
		return ""
	return WaterChemistry.phase_label(water_chemistry.cycle_phase)


func _floater_coverage() -> float:
	var w: Node = world_node()
	if w != null and w.has_method("floater_coverage"):
		return float(w.floater_coverage())
	return 0.0


func _floater_count() -> int:
	var w: Node = world_node()
	if w != null and w.has_method("floater_count"):
		return int(w.floater_count())
	return 0


# Nitrate strip + Azolla N-fixation (#23, #24).
func _tick_floater_nutrients(dt: float) -> void:
	if water_chemistry == null:
		return
	var w: Node = world_node()
	if w == null or not w.has_method("floater_count"):
		return
	var floaters: Array = w.get("_floaters") if w.get("_floaters") != null else []
	var consume: float = 0.0
	var fix: float = 0.0
	for f in floaters:
		if not is_instance_valid(f) or not (f is FloatingPlant):
			continue
		var fp: FloatingPlant = f
		if fp.turion_buried:
			continue
		# Floaters as algae insurance (#55): fast surface growth makes them
		# strong nitrate sponges, so a duckweed mat is the canonical emergency
		# fix for a nutrient-driven bloom (with the O2-choke + shade tradeoff
		# modeled elsewhere).
		var demand: float = fp.biomass() * 0.0032
		if fp.nitrogen_fixer > 0.1:
			fix += fp.nitrogen_fixer * demand * 0.35
		else:
			consume += demand
	water_chemistry.nitrate = maxf(0.0, water_chemistry.nitrate - consume * dt)
	water_chemistry.nitrate = clampf(water_chemistry.nitrate + fix * dt, 0.0, 3.0)


func _tank_warmth_sample() -> float:
	var w: Node = world_node()
	var cfg: Node = AppServices.tank_config()
	var fallback_w: float = float(cfg.light_warmth) if cfg != null and cfg.get("light_warmth") != null else 0.55
	return SimGate.effective_warmth_at(w, Vector3.ZERO, fallback_w)


func _max_reef_bleach() -> float:
	if not _is_saltwater_tank():
		return 0.0
	var peak: float = 0.0
	for p in plants:
		if not is_instance_valid(p):
			continue
		if p.has_method("is_reef_coral") and not p.is_reef_coral():
			continue
		if p.get("_bleach_level") != null:
			peak = maxf(peak, float(p._bleach_level))
	return peak


# Total real-world seconds this tank has been running with focus. Persisted
# in tanks/<slot>/meta.cfg and shown on the menu card. Ticked per real
# frame (NOT scaled by time_scale — this measures user attention).
var elapsed_runtime_s: float = 0.0
# Sim-time age (scaled by time_scale via tick dt). Drives cycle labels,
# HUD modes, and story diary day prefixes — distinct from elapsed_runtime_s
# which measures real wall-clock session time for the menu card.
var tank_age_s: float = 0.0

# Unified snapshot refreshed each sim tick — fauna, plants, algae, and HUD
# read the same values so chemistry and behaviour never disagree.
var tank_vitals: Dictionary = {}

# Rolling trophic accounting (nutrient units, not ppm).
var trophic_ledger: Dictionary = {
	"produced": 0.0,
	"consumed": 0.0,
	"absorbed": 0.0,
	"deposited": 0.0,
	"lost": 0.0,
}
var _trophic_hour_timer: float = 0.0
var _trophic_hour_produced: float = 0.0
var _trophic_hour_recycled: float = 0.0
# Holistic #121 — named meal-chain transfers (diagnostic, not simulation state).
var food_web_trace = FoodWebTraceScript.new()
var _active_meal_chain_id: int = -1
var _last_deposit_chain_id: int = -1

# ---- Dissolved-O2 model ----
# Tank-wide normalized scalar where 1.0 ≈ fully saturated, 0.0 = anoxic.
# Filled by the active aeration fixture, replenished modestly by plant
# photosynthesis during daylight, drawn down by fish + shrimp respiration.
# Fish read this to decide whether to gulp at the surface.
var dissolved_o2: float = 0.85
var water_chemistry: WaterChemistry = WaterChemistry.new()
var _terrain_sync_timer: float = 0.0
const TERRAIN_SYNC_INTERVAL_S: float = 6.0
# Rates derived from TankConfig via sync_aeration_from_config() — config is the
# source of truth; saved aeration_* fields are legacy hints only.
var aeration_air_rate: float = 0.6
var aeration_flow_rate: float = 0.15
var aeration_fixture: String = "disk"
var _aeration_cfg_key: String = ""
var _aeration_watch_t: float = 0.0
# Headless smokes may set this to exercise stock pressure without spawning fish.
var o2_test_fish_count: int = -1
# Tuning constants - in normalized-units per second. Sized so a typical
# community tank with the disk fixture sits around 0.85-0.95 O2 in steady
# state, drops noticeably to 0.4-0.6 if you switch to "none" with a full bio
# load, and recovers within ~1 in-game minute if you turn aeration back on.
#
# v0.1.69 retune: the prior values left mature planted tanks at chronic
# low-O2 because the photosynthesis terms were too weak vs. respiration.
# Real Walstad tanks (no equipment, dense plants) sit comfortably at
# 80–95 % daytime O2 without any aeration; that's the target steady
# state with these constants.
const O2_INJECT_PER_RATE: float = 0.20    # disk at strength=1 -> 0.20/s peak input
const O2_FLOW_BONUS_PER_RATE: float = 0.08
const O2_PHOTO_PER_PLANT: float = 0.0014  # was 0.0008; biomass + count scalar
const O2_PHOTO_FLOATER: float = 0.0016    # was 0.0012; surface contact + photo, the Walstad MVP
const O2_PHOTO_BIOMASS_MULT: float = 0.0110  # dense Walstad biomass must carry daytime O₂
const O2_PHOTO_PLANTS_MULT: float = 0.68  # stem count matters for pearling / gas exchange
const O2_RESPIRE_FISH: float = 0.0030     # was 0.0040; gentler fish breathing
const O2_RESPIRE_SHRIMP: float = 0.0016   # was 0.0020
const O2_RESPIRE_SNAIL: float = 0.0009    # was 0.0011
const O2_PASSIVE_SURFACE_GAS: float = 0.022   # was 0.015; faster boundary exchange
const O2_TARGET_NATURAL: float = 0.65         # was 0.55; healthier ambient
# Night exchange boost + lower fauna respiration model "sleeping tank" behavior:
# plants stop photosynthesizing after dusk, but fish/shrimp also settle down and
# the water column tends to stay calmer/cooler. This prevents nightly O2 crashes
# that can trigger perpetual panic loops in otherwise healthy tanks.
const O2_NIGHT_SURFACE_BONUS: float = 0.014
const O2_FISH_NIGHT_RESP_SCALE: float = 0.65
const O2_SHRIMP_NIGHT_RESP_SCALE: float = 0.78
const O2_RESPIRE_PLANT: float = 0.0011
const O2_AERATION_FLOOR_BASE: float = 0.32  # active aeration should clear stress band
const O2_STRESS_THRESHOLD: float = 0.42     # fish.gd / HUD low-O₂ band


static func compute_aeration_rates(cfg: Node) -> Dictionary:
	if cfg == null:
		return {"air_rate": 0.0, "flow_rate": 0.0, "fixture": "none"}
	var profile: Dictionary = cfg.current_aeration_profile() \
		if cfg.has_method("current_aeration_profile") else {}
	var strength: float = float(cfg.get("aeration_strength") if cfg.get("aeration_strength") != null else 0.6)
	var fixture: String = String(cfg.get("aeration_type") if cfg.get("aeration_type") != null else "disk")
	return {
		"air_rate": float(profile.get("air_rate", 0.0)) * strength,
		"flow_rate": float(profile.get("flow_rate", 0.0)) * strength,
		"fixture": fixture,
	}


static func _aeration_config_key(cfg: Node) -> String:
	if cfg == null:
		return ""
	return "%s|%.4f" % [
		String(cfg.get("aeration_type") if cfg.get("aeration_type") != null else "disk"),
		float(cfg.get("aeration_strength") if cfg.get("aeration_strength") != null else 0.6),
	]


func sync_aeration_from_config(heal_o2: bool = true) -> void:
	var cfg := _cfg()
	var rates: Dictionary = compute_aeration_rates(cfg)
	aeration_air_rate = float(rates["air_rate"])
	aeration_flow_rate = float(rates["flow_rate"])
	aeration_fixture = String(rates["fixture"])
	_aeration_cfg_key = _aeration_config_key(cfg)
	if heal_o2:
		var o2_floor: float = _o2_equipment_floor()
		if o2_floor > 0.08 and dissolved_o2 < o2_floor:
			dissolved_o2 = maxf(dissolved_o2, o2_floor * 0.94)


func _watch_aeration_config(dt: float) -> void:
	_aeration_watch_t += dt
	if _aeration_watch_t < 1.0:
		return
	_aeration_watch_t = 0.0
	var key: String = _aeration_config_key(_cfg())
	if key != "" and key != _aeration_cfg_key:
		sync_aeration_from_config(false)


func _o2_stock_pressure() -> float:
	var cap: int = maxi(1, fish_carrying_capacity_smoothed())
	return float(_fish_count_for_o2()) / float(cap)


func _fish_count_for_o2() -> int:
	if o2_test_fish_count >= 0:
		return o2_test_fish_count
	return fish.size()


func _floater_o2_exchange_mult() -> Dictionary:
	var w_o2: Node = world_node()
	if w_o2 == null or not w_o2.has_method("floater_coverage"):
		return {"drift": 1.0, "inject": 1.0}
	var fc: float = clampf(float(w_o2.floater_coverage()), 0.0, 1.0)
	# Dense duckweed/lily mats block surface gas exchange; bubbles still help.
	var drift_mult: float = 1.0
	if fc > 0.75:
		drift_mult = 1.0 - clampf((fc - 0.75) / 0.25, 0.0, 1.0) * 0.55
	elif fc > 0.45:
		drift_mult = 1.0 - clampf((fc - 0.45) / 0.30, 0.0, 1.0) * 0.18
	var inject_mult: float = 1.0
	if fc > 0.55:
		inject_mult = 1.0 - clampf((fc - 0.55) / 0.45, 0.0, 1.0) * 0.22
	return {"drift": drift_mult, "inject": inject_mult}


func _o2_equipment_floor() -> float:
	var o2_floor: float = 0.0
	if aeration_air_rate > 0.02 or aeration_flow_rate > 0.08:
		o2_floor = O2_AERATION_FLOOR_BASE \
			+ aeration_air_rate * 0.28 + aeration_flow_rate * 0.10
	if total_plant_biomass > 80:
		var plant_div: float = 600.0 if not _is_saltwater_tank() else 720.0
		o2_floor = maxf(o2_floor,
			0.10 + clampf(float(total_plant_biomass) / plant_div, 0.0, 0.14))
	return o2_floor


func _o2_effective_floor() -> float:
	var min_o2: float = _o2_equipment_floor()
	if min_o2 <= 0.001:
		return 0.0
	# Overstocked tanks outrun aeration — don't hold a fake healthy minimum.
	var pressure: float = _o2_stock_pressure()
	if pressure <= 1.08:
		return min_o2
	var over: float = clampf((pressure - 1.08) / 1.35, 0.0, 1.0)
	return lerpf(min_o2, min_o2 * 0.12, over)


func _tick_dissolved_o2(dt: float) -> void:
	# Tank-wide dissolved-O2 update — Walstad column model.
	#   + fixture injection, plant/floater photosynthesis, passive surface drift
	#   − fish/shrimp/snail/plant respiration, bloom overnight BOD
	var exchange: Dictionary = _floater_o2_exchange_mult()
	var inject: float = (aeration_air_rate * O2_INJECT_PER_RATE \
		+ aeration_flow_rate * O2_FLOW_BONUS_PER_RATE) * equipment_efficiency()
	inject *= float(exchange.get("inject", 1.0))
	var cfg_air: Node = _cfg()
	if cfg_air != null and bool(cfg_air.get("smart_air_enabled")) and dissolved_o2 < 0.5:
		inject += (0.5 - dissolved_o2) * 0.45
	var floater_n: int = 0
	var w_o2: Node = world_node()
	if w_o2 != null and w_o2.has_method("floater_count"):
		floater_n = w_o2.floater_count()
	var dl: float = daylight()
	var night: float = 1.0 - dl
	var light: float = irradiance()
	var photo_biomass: float = total_photosynthetic_biomass
	if photo_biomass <= 0.0:
		photo_biomass = float(total_plant_biomass)
	var photo: float = light * (
		photo_biomass * O2_PHOTO_PER_PLANT * O2_PHOTO_BIOMASS_MULT
		+ float(plants.size()) * O2_PHOTO_PER_PLANT * O2_PHOTO_PLANTS_MULT
		+ float(floater_n) * O2_PHOTO_FLOATER)
	var fish_resp_scale: float = lerpf(O2_FISH_NIGHT_RESP_SCALE, 1.0, dl)
	var shrimp_resp_scale: float = lerpf(O2_SHRIMP_NIGHT_RESP_SCALE, 1.0, dl)
	var plant_night_resp: float = float(total_plant_biomass) * O2_RESPIRE_PLANT \
		* (1.0 - clampf(light, 0.0, 1.0)) * 0.52
	var respire: float = float(_fish_count_for_o2()) * O2_RESPIRE_FISH * fish_resp_scale \
		+ float(shrimp.size()) * O2_RESPIRE_SHRIMP * shrimp_resp_scale \
		+ float(snail_count) * O2_RESPIRE_SNAIL \
		+ plant_night_resp
	var predawn: float = 0.0
	if day_phase > 0.6 and day_phase < 1.0:
		predawn = clampf((day_phase - 0.6) / 0.4, 0.0, 1.0)
	respire += photo_biomass * O2_RESPIRE_PLANT * predawn * 0.32
	respire += clampf(bloom_intensity, 0.0, 1.0) * 0.004 * night
	var warmth_o2: float = SimGate.effective_warmth_at(w_o2, Vector3.ZERO, 0.55)
	var warm_penalty: float = clampf((warmth_o2 - 0.55) / 0.45, 0.0, 1.0) * 0.12
	var drift_target: float = (O2_TARGET_NATURAL - warm_penalty) + night * 0.10
	var drift_rate: float = (O2_PASSIVE_SURFACE_GAS + night * O2_NIGHT_SURFACE_BONUS) \
		* float(exchange.get("drift", 1.0))
	if aeration_fixture == "filter":
		drift_rate += night * 0.022
	if total_plant_biomass > 120:
		var planted: float = clampf(float(total_plant_biomass) / 420.0, 0.0, 1.0)
		drift_target += planted * 0.08
		drift_rate += night * planted * 0.010
	var surf_scum: int = 0
	for a_scum in algae:
		if is_instance_valid(a_scum) and a_scum.has_method("algae_kind") \
				and a_scum.algae_kind() == Algae.AlgaeKind.SURFACE:
			surf_scum += 1
	if surf_scum > 0:
		drift_rate *= 1.0 - clampf(float(surf_scum) / 9.0, 0.0, 0.30)
	var drift: float = drift_rate * (drift_target - dissolved_o2)
	var o2_floor: float = _o2_effective_floor()
	dissolved_o2 = clampf(dissolved_o2 + (inject + photo + drift - respire) * dt,
		o2_floor, 1.2)


const ECO_ENGINEERING_INTERVAL: float = 1.2
const ECO_MAX_FISH_SAMPLES: int = 10
const ECO_MAX_SHRIMP_SAMPLES: int = 14
const ECO_MAX_SNAIL_SAMPLES: int = 12
const OVERLAP_RESOLVE_INTERVAL: float = 0.45
const BOUNDS_ENFORCE_INTERVAL: float = 0.22
const NUTRIENT_STRIP_INTERVAL: float = 0.5
var _nutrient_strip_t: float = 0.0
var _waste_pool: Array[WasteParticle] = []
const WASTE_POOL_CAP: int = 64


func register_fish(f: Fish) -> void:
	fish.append(f)
	_attention_summary_ready = false
	f.sim = self
	# Fry join sim.fish immediately — included in the next autosave (#83).
	if f.has_method("_reclamp_territory_to_tank"):
		f._reclamp_territory_to_tank()
	_record_organism_discovery(f.get_saved_genome())
	_register_resident(f)
	ensure_id(f)
	if f.has_method("_refresh_character_bio"):
		f._refresh_character_bio()
	if MakeItThere.runt_underdog_note(f) and f.fish_name != "":
		append_fish_journal_entry(f, "Small — but still here. Root for this one.",
				PackedStringArray(["underdog"]))
	if _guardian_companion_enabled():
		call_deferred("_ensure_guardian")


func register_shrimp(s: Shrimp) -> void:
	shrimp.append(s)
	s.sim = self
	_clamp_entity_to_bounds(s, 0.20, 0.04)
	_record_organism_discovery(s.get_saved_genome())
	_register_resident(s)


func register_snail(sn: Node) -> void:
	if sn == null or not is_instance_valid(sn):
		return
	if not sn.has_method("get_saved_genome"):
		return
	if sn is Node3D and sn.has_method("reclamp_to_footprint"):
		sn.reclamp_to_footprint()
	elif sn is Node3D:
		_clamp_entity_to_bounds(sn as Node3D, 0.28, 0.06, 0.10)
	_record_organism_discovery(sn.get_saved_genome())
	_register_resident(sn)


func register_clam(c: Node) -> void:
	if c == null or not is_instance_valid(c):
		return
	c.sim = self
	clams.append(c)
	if c is Node3D:
		_clamp_entity_to_bounds(c as Node3D, 0.28, 0.04, 0.06)
	if c.has_method("get_saved_genome"):
		_record_organism_discovery(c.get_saved_genome())


# ---- Residents registry ----
# A "resident" is a followable, nameable individual: fish, shrimp, adult snail
# (snail.gd), or clam. Trumpet snails and other microfauna are environmental and
# excluded. living_creatures() is the canonical roster (UI populates from it on
# open); creature_added/removed cover live deltas during a session.
func _is_roster_creature(c: Node) -> bool:
	if c == null or not is_instance_valid(c):
		return false
	if c is Fish or c is Shrimp:
		return true
	var scr: Script = c.get_script()
	var p: String = scr.resource_path if scr != null else ""
	return p.ends_with("/snail.gd") or p.ends_with("clam.gd")


# True when a node still belongs on the followable roster (not dying / freeing).
func _is_alive_resident(c: Node) -> bool:
	if c == null or not is_instance_valid(c):
		return false
	if c.is_queued_for_deletion():
		return false
	# Natural death fades for a few seconds before queue_free; keep corpses
	# out of UI / cycle pools so players cannot follow a sinking body.
	if c.get("_dying") == true:
		return false
	return true


# Snapshot of every living resident, deduped and validity-filtered.
func living_creatures() -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for f in fish:
		if _is_alive_resident(f):
			out.append(f)
			seen[f.get_instance_id()] = true
	for s in shrimp:
		if _is_alive_resident(s):
			out.append(s)
			seen[s.get_instance_id()] = true
	for cl in clams:
		if _is_alive_resident(cl) and (cl as Node).get("id") != null:
			out.append(cl)
			seen[(cl as Node).get_instance_id()] = true
	if snails_root != null and is_instance_valid(snails_root):
		for sn in snails_root.get_children():
			if not _is_alive_resident(sn) or seen.has(sn.get_instance_id()):
				continue
			var scr: Script = sn.get_script()
			var p: String = scr.resource_path if scr != null else ""
			if p.ends_with("/snail.gd"):
				out.append(sn)
	return out


# Player-initiated rehome: drop from live arrays, clear favorites, free node.
# Prefer this over start_dying() — release is not a death memorial.
func release_creature(c: Node) -> void:
	if c == null or not is_instance_valid(c):
		return
	if c is Fish:
		fish.erase(c)
	elif c is Shrimp:
		shrimp.erase(c)
	else:
		clams.erase(c)
	if c.get("id") != null:
		var cid: String = String(c.id)
		if cid != "" and favorite_ids.has(cid):
			favorite_ids.erase(cid)
			if primary_favorite_id == cid:
				primary_favorite_id = ""
			favorites_changed.emit()
	# tree_exiting → creature_removed while the node is still valid.
	c.queue_free()


# Hook a creature into the registry: wire its tree_exiting once and announce it.
# Called from register_* (live spawns/store/breeding).
func _register_resident(c: Node) -> void:
	if not _is_roster_creature(c):
		return
	_track_creature(c)
	creature_added.emit(c)


# Connect tree_exiting so creature_removed fires while the node is still valid.
# Idempotent via a meta flag. Used by both _register_resident and (for
# save-loaded creatures, which bypass register_*) track_all_living().
func _track_creature(c: Node) -> void:
	if c == null or not is_instance_valid(c):
		return
	if c.has_meta("_resident_tracked"):
		return
	c.set_meta("_resident_tracked", true)
	c.tree_exiting.connect(_on_creature_exiting.bind(c))


func _on_creature_exiting(c: Node) -> void:
	if c != null and is_instance_valid(c):
		creature_removed.emit(c)
		# Keep favorite_ids bounded between saves (deaths used to linger).
		_prune_dead_favorites()


# Ensure tree_exiting is wired for every currently-living creature. load_state
# spawns creatures without calling register_*, so call this after a load.
func track_all_living() -> void:
	for c in living_creatures():
		_track_creature(c)


# ---- Favorites ----
# Mint an id on demand and return it (favorites need a stable key). Returns ""
# if the node can't carry an id.
func ensure_id(c: Node) -> String:
	if c == null or not is_instance_valid(c) or c.get("id") == null:
		return ""
	if String(c.id) == "":
		c.id = mint_id()
	if c is Fish:
		_sync_rng()
		var stream_name: String = SimRngScript.entity_stream_name(
				SimRngScript.STREAM_BEHAVIOR, String(c.id))
		c.apply_spawn_variation(rng.stream(stream_name))
	return String(c.id)


func is_favorite(c: Node) -> bool:
	if c == null or not is_instance_valid(c) or c.get("id") == null:
		return false
	var cid: String = String(c.id)
	return cid != "" and favorite_ids.has(cid)


# Toggle a creature's favorite flag. Returns the new state (true = favorited).
func toggle_favorite(c: Node) -> bool:
	var cid: String = ensure_id(c)
	if cid == "":
		return false
	if favorite_ids.has(cid):
		favorite_ids.erase(cid)
		if primary_favorite_id == cid:
			primary_favorite_id = ""
	else:
		favorite_ids[cid] = true
		if primary_favorite_id == "":
			primary_favorite_id = cid
		_note_ai_event("creature_favorited", "%s is now a favorite" % _creature_name_for(c))
	favorites_changed.emit()
	return favorite_ids.has(cid)


# Pin a creature as THE primary favorite (also stars it).
func set_primary_favorite(c: Node) -> void:
	var cid: String = ensure_id(c)
	if cid == "":
		return
	favorite_ids[cid] = true
	primary_favorite_id = cid
	favorites_changed.emit()


# The primary favorite if alive, else the first living favorite, else null.
func primary_favorite_creature() -> Node:
	var favs: Array = favorite_creatures()
	if primary_favorite_id != "":
		for c in favs:
			if (c as Node).get("id") != null and String(c.id) == primary_favorite_id:
				return c
	return favs[0] if not favs.is_empty() else null


func _creature_name_for(c: Node) -> String:
	if c == null or not is_instance_valid(c):
		return "A creature"
	for k in ["fish_name", "shrimp_name", "snail_name", "clam_name"]:
		if c.get(k) != null and String(c.get(k)) != "":
			return String(c.get(k))
	return "A creature"


# Feed a notable moment to the AI chronicle (no-op when AI/chronicle is off).
func _note_ai_event(kind: String, summary: String) -> void:
	var ai := AppServices.ai_director()
	if ai != null and ai.has_method("note_event") \
			and bool(ai.get("enabled")) and bool(ai.get("chronicle_enabled")):
		ai.note_event(kind, summary)


# Living creatures the player has starred (for cycling scope + in-tank halos).
func favorite_creatures() -> Array:
	var out: Array = []
	if favorite_ids.is_empty():
		return out
	for c in living_creatures():
		if (c as Node).get("id") != null and favorite_ids.has(String(c.id)):
			out.append(c)
	return out


# Drop favorite ids that no longer resolve to a living creature (e.g. a starred
# fish that died). Called at save time so the persisted set stays bounded.
func _prune_dead_favorites() -> void:
	if favorite_ids.is_empty():
		return
	var live_ids: Dictionary = {}
	for c in living_creatures():
		if (c as Node).get("id") != null and String(c.id) != "":
			live_ids[String(c.id)] = true
	for fid in favorite_ids.keys():
		if not live_ids.has(fid):
			favorite_ids.erase(fid)
	if primary_favorite_id != "" and not live_ids.has(primary_favorite_id):
		primary_favorite_id = ""


# Bind snails_root to the populated Snails container (not a queued-free stub).
func ensure_snails_root() -> Node3D:
	if snails_root != null and is_instance_valid(snails_root):
		return snails_root
	var w: Node = world_node()
	if w == null:
		return null
	var best: Node3D = null
	var best_n: int = -1
	if w.has_method("_find_snails_container"):
		best = w._find_snails_container()
	else:
		for child in w.get_children():
			if child.name == "Snails" and is_instance_valid(child):
				var n: int = child.get_child_count()
				if n > best_n:
					best_n = n
					best = child as Node3D
	snails_root = best
	return snails_root


# Shrimp in Fauna but missing from the sim array still render but read as 0
# in the HUD. Re-attach orphans so stats, AI, and saves stay consistent.
func _reconcile_shrimp_registry() -> void:
	if fauna_root == null:
		return
	var seen: Dictionary = {}
	for s in shrimp:
		if is_instance_valid(s):
			seen[s.get_instance_id()] = true
	for child in fauna_root.get_children():
		if is_instance_valid(child) and child is Shrimp:
			var sid: int = child.get_instance_id()
			if seen.has(sid):
				continue
			var sh: Shrimp = child as Shrimp
			shrimp.append(sh)
			sh.sim = self
			seen[sid] = true


# Backfill the species library from everything currently alive. Snails are
# built before clear_tank() in world._ready, and load_state skips per-entity
# registration — call this after stocking finishes.
func sync_species_discoveries() -> void:
	for f in fish:
		if is_instance_valid(f):
			_record_organism_discovery(f.get_saved_genome(), true)
	for s in shrimp:
		if is_instance_valid(s):
			_record_organism_discovery(s.get_saved_genome(), true)
	if snails_root != null:
		for sn in snails_root.get_children():
			if is_instance_valid(sn) and sn.has_method("get_saved_genome"):
				_record_organism_discovery(sn.get_saved_genome(), true)
	for p in plants:
		if is_instance_valid(p) and p.has_method("get_plant_genome"):
			_record_organism_discovery(p.get_plant_genome(), true)


# Notify the SpeciesLibrary autoload that an organism entered the world.
func _record_organism_discovery(g: Dictionary, silent: bool = false) -> void:
	var lib := AppServices.species_library()
	if lib == null:
		return
	if g.is_empty():
		return
	var gen: int = int(g.get("generation", 0))
	var species_id: String = String(g.get("species", ""))
	var source: String = "evolved"
	var subspecies_id: String = String(g.get("subspecies_id", species_id))
	if species_id.begins_with("stranger_"):
		# Persisted discovery source. Legacy saves wrote "store" (from the
		# old Fish Store naming); readers still accept it (library_panel
		# src_label, main._discovery_source_label). Never a purchase.
		source = "adopt"
	elif gen == 0:
		source = "founder"
	elif species_id != "" and subspecies_id != "" and subspecies_id != species_id:
		source = "speciated"
	lib.record_discovery(g, source, silent)


func register_plant(p: Plant) -> void:
	plants.append(p)
	_track_plant_clock(p)
	if p.has_method("get_plant_genome"):
		_record_organism_discovery(p.get_plant_genome())
	_pulse_enrichment_novelty()


func _track_plant_clock(p: Plant) -> void:
	var exiting: Callable = _on_plant_clock_exiting.bind(p.get_instance_id())
	if not p.tree_exiting.is_connected(exiting):
		p.tree_exiting.connect(exiting)


func _on_plant_clock_exiting(instance_id: int) -> void:
	_plant_tick_accum.erase(instance_id)


# SENTIENCE_THE_SPARK #37 — hardscape/plant adds bump novelty salience briefly.
func _pulse_enrichment_novelty() -> void:
	for ff in fish:
		if not is_instance_valid(ff):
			continue
		var mods: Dictionary = {}
		if ff.get("_bid_salience_mods") is Dictionary:
			mods = (ff._bid_salience_mods as Dictionary).duplicate(true)
		mods["novelty"] = clampf(float(mods.get("novelty", 0.0)) + 0.12, 0.0, 0.25)
		ff._bid_salience_mods = mods
		ff.curiosity_drive = clampf(ff.curiosity_drive + 0.04, 0.0, 1.0)
		FishSparkBehavior.encounter_novelty(ff, "layout")


func try_consume_plant_growth() -> bool:
	if plant_growth_budget <= 0:
		return false
	plant_growth_budget -= 1
	return true


# Returns 0..1 dampening so dense tanks don't turn into a bubble blizzard.
# Plants tick in order; later plants get softer pearling once the cap fills.
func try_claim_pearling_slot(pearl_factor: float) -> float:
	if pearl_factor < 0.10 or pearling_budget_scale <= 0.0:
		return 0.0
	var slot_cap: int = maxi(1, int(round(float(PEARLING_MAX_SLOTS) * pearling_budget_scale)))
	if _pearling_slots_used >= slot_cap:
		return 0.0
	_pearling_slots_used += 1
	var fill: float = float(_pearling_slots_used) / float(slot_cap)
	return clampf(1.05 - fill * 0.75, 0.22, 1.0) * clampf(pearl_factor * 1.15, 0.0, 1.0)


const WASTE_GRID_CELL_SIZE: float = 1.5
var _waste_grid_cells: Array[Vector2i] = []
var _waste_grid: Dictionary = {}  # Vector2i → Array[WasteParticle]
var _waste_grid_stale: bool = true


func _mark_waste_grid_stale() -> void:
	_waste_grid_stale = true


func register_waste(w: WasteParticle) -> void:
	waste.append(w)
	_mark_waste_grid_stale()


func register_egg(e: FishEgg) -> void:
	eggs.append(e)


# Bound catch-up across all physics callbacks sharing one rendered frame.
# One expensive tick is unavoidable; repeating it eight times is avoidable.
const SIM_RENDER_WORK_BUDGET_USEC: int = 8000
var _sim_work_render_frame: int = -1
var _sim_work_usec: int = 0
var _last_tick_usec: int = 0


func _physics_process(dt: float) -> void:
	if not habitat_ready:
		return
	# Fish positions for snail predator scans — 10 Hz is enough for 0.3 s scan cadence.
	_fish_grid_t += dt
	if _fish_grid_t >= FISH_GRID_REBUILD_S:
		_fish_grid_t = 0.0
		_rebuild_fish_query_grid()
	# Real-time runtime accumulator (unscaled — measures how long the user
	# has had this tank open with focus). Used by the menu's "ran for X" line.
	elapsed_runtime_s += dt
	# Home-screen widget data export. Cheap: write a small JSON file every
	# WIDGET_EXPORT_INTERVAL_S so an Android AppWidget can read the current
	# tank state without IPC-ing into the running game. No-op on desktop.
	_widget_export_timer += dt
	if _widget_export_timer >= WIDGET_EXPORT_INTERVAL_S:
		_widget_export_timer = 0.0
		_export_widget_state()
	var render_frame: int = Engine.get_process_frames()
	if render_frame != _sim_work_render_frame:
		_sim_work_render_frame = render_frame
		_sim_work_usec = 0
	if _sim_work_usec >= SIM_RENDER_WORK_BUDGET_USEC:
		return
	var fast_forward: bool = time_scale >= 4.0
	var tick_limit: int = 1 if fast_forward else 4
	if not fast_forward and _last_tick_usec > 0:
		tick_limit = clampi(int(float(SIM_RENDER_WORK_BUDGET_USEC - _sim_work_usec)
			/ float(_last_tick_usec)), 1, 4)
	# Scale incoming delta by time_scale so pause/fast-forward work uniformly.
	var sdt: float = maxf(0.0, dt * time_scale)
	var previous_accum: float = _accum
	_accum += sdt
	# Clamp the accumulator to prevent a "spiral of death" on slow frames: at
	# time_scale=16 a single 100ms hitch enqueues 1.6s = 16 ticks; if any of
	# those ticks then runs slower than its share of real time, _accum grows
	# faster than it drains and the game-loop locks. Accepted work stays 0.4s.
	# At 4× and above that slice is ONE tick, so 5× and 10× cost the same CPU.
	# At 1× a hitch still splits into at most four 0.1s ticks.
	_accum = minf(_accum, SIM_DT * (4.0 if fast_forward else float(tick_limit)))
	# Light, seasonal cues and stats must consume the same accepted time as
	# ecology. Discarded hitch debt must not age daylight ahead of the tank.
	sdt = maxf(0.0, _accum - previous_accum)
	# Day phase only advances if the user hasn't frozen the cycle in the
	# Light panel. The rest of the sim keeps ticking either way. Cycle
	# length is also slider-driven (TankConfig.day_length_s); the constant
	# DAY_LENGTH_S is now just a fallback when no cfg is mounted (tests).
	var cfg_tc: Node = _cfg()
	if cfg_tc != null and SaveHelpers._flag(cfg_tc.get("day_follows_clock"), false):
		var clock: Dictionary = Time.get_datetime_dict_from_system()
		var hour: float = float(clock.get("hour", 12)) + float(clock.get("minute", 0)) / 60.0
		day_phase = fposmod(hour / 24.0, 1.0)
	elif cfg_tc == null or SaveHelpers._flag(cfg_tc.day_cycle_enabled, true):
		var cycle_len: float = DAY_LENGTH_S
		if cfg_tc != null:
			cycle_len = maxf(15.0, float(cfg_tc.day_length_s))
		day_phase = fposmod(day_phase + sdt / cycle_len, 1.0)
	if fast_forward:
		# Coalesce fast-forward into ~10 Hz ticks (one 0.4s slice at 4×) so 4×
		# costs the same CPU as 1× instead of calling _tick() at 60 Hz and
		# tripping SIM_RENDER_WORK_BUDGET_USEC on multi-tick frames.
		var fast_threshold: float = maxf(SIM_DT, SIM_DT * 4.0 - sdt * 0.5)
		if _accum >= fast_threshold:
			var step: float = _accum
			_accum = 0.0
			var tick_start: int = Time.get_ticks_usec()
			_tick(step)
			_last_tick_usec = maxi(1, Time.get_ticks_usec() - tick_start)
			_sim_work_usec += _last_tick_usec
	else:
		var ran_tick: bool = false
		while _accum >= SIM_DT:
			_accum -= SIM_DT
			ran_tick = true
			var tick_start: int = Time.get_ticks_usec()
			_live_fish_slicing = fish.size() >= _LIVE_FISH_SLICE_MIN and _accum < SIM_DT
			_tick(SIM_DT)
			_live_fish_slicing = false
			_last_tick_usec = maxi(1, Time.get_ticks_usec() - tick_start)
			_sim_work_usec += _last_tick_usec
		if not ran_tick and _fish_slice_cursor < _fish_slice_queue.size():
			var slice_start: int = Time.get_ticks_usec()
			_drain_fish_slice(false)
			_sim_work_usec += maxi(1, Time.get_ticks_usec() - slice_start)
	_stats_timer += sdt
	if _stats_timer >= 1.0:
		_stats_timer = 0.0
		_emit_stats()
		_push_swim_activity()


# Day/night light multiplier 0..1. Cosine over the cycle so it's a smooth
# bell. day_phase 0.25 = peak (midday), 0.75 = trough (midnight).
func daylight() -> float:
	var raw: float = 0.5 + 0.5 * cos((day_phase - 0.25) * TAU)
	var span: float = 1.0
	var cfg_day: Node = _cfg()
	if cfg_day != null:
		span = float(WorldAtmosphere.seasonal_light_for(cfg_day).get("day", 1.0))
	raw = clampf(raw * span, 0.0, 1.0)
	# Smooth dawn/dusk ramp (photoperiod crossfade ~30 sim-seconds at 1×).
	return raw * raw * (3.0 - 2.0 * raw)


# Photosynthesis follows the lamp and the room's solar exposure. The separate
# daylight() clock remains the source for animal activity and photoperiod.
# Hundreds of plants sample this several times per tick, so evaluate config
# once per rendered frame / sim tick rather than once per leaf or creature.
var _irradiance_sample_frame: int = -1
var _irradiance_sample_phase: float = -1.0
var _irradiance_value: float = 1.0


func irradiance() -> float:
	var frame: int = Engine.get_process_frames()
	if _irradiance_sample_frame == frame and _irradiance_sample_phase == day_phase:
		return _irradiance_value
	_irradiance_sample_frame = frame
	_irradiance_sample_phase = day_phase
	var dl: float = daylight()
	var cfg: Node = _cfg()
	if cfg == null:
		_irradiance_value = dl
	else:
		_irradiance_value = _TankIlluminationScript.normalized_irradiance(
			dl, float(cfg.global_intensity), float(cfg.room_darkness),
			LightingRig.fixture_output(cfg, dl) / _TankIlluminationScript.REFERENCE_INTENSITY,
			bool(cfg.light_master_enabled))
	return _irradiance_value


# Cached TankConfig autoload accessor. The autoload never moves, so the per-tick
# "/root/TankConfig" path lookups this replaces were pure overhead.
func _cfg() -> Node:
	if _cfg_cache == null or not is_instance_valid(_cfg_cache):
		if is_inside_tree():
			_cfg_cache = AppServices.tank_config()
		else:
			var ml: MainLoop = Engine.get_main_loop()
			if ml is SceneTree and (ml as SceneTree).root != null:
				_cfg_cache = AppServices.tank_config()
	return _cfg_cache


# Cached AIDirector autoload accessor — same rationale as _cfg(): the node
# never moves, so resolving "/root/AIDirector" once per sim tick was pure
# string-path overhead.
func _ai_director() -> Node:
	if _ai_cache == null or not is_instance_valid(_ai_cache):
		if is_inside_tree():
			_ai_cache = AppServices.ai_director()
		else:
			var ml: MainLoop = Engine.get_main_loop()
			if ml is SceneTree and (ml as SceneTree).root != null:
				_ai_cache = AppServices.ai_director()
	return _ai_cache


# Cached Camera3D accessor. Used to off-frustum-skip the brain tick of
# fish/shrimp the player can't see — the brain AI is the most expensive
# per-entity cost in the sim, and the position integration already runs
# at render rate from the last brain output, so off-screen entities stay
# coherent even if their brain runs at 5 Hz instead of 10.
func _get_camera() -> Camera3D:
	if _cam_cache != null and is_instance_valid(_cam_cache):
		return _cam_cache
	var ml: MainLoop = Engine.get_main_loop()
	if not (ml is SceneTree):
		return null
	var scene: Node = (ml as SceneTree).current_scene
	if scene == null:
		return null
	# The camera lives under SubViewport/World/Camera3D in main.tscn but
	# scene structure may evolve — find_child handles both flat and nested
	# layouts. recursive=true so we find it wherever it ended up.
	var found := scene.find_child("Camera3D", true, false)
	if found is Camera3D:
		_cam_cache = found as Camera3D
	return _cam_cache


func is_creature_visible_to_camera(node: Node3D) -> bool:
	var cam := _get_camera()
	if cam == null or node == null:
		return true
	return cam.is_position_in_frustum(node.global_position)


func _plant_tick_divisor(plant: Plant, camera: Camera3D) -> int:
	if camera == null or plant == null:
		return 1
	# A dense planting near the camera ran every plant at 10 Hz - ~13 ms of a
	# full Walstad tick at ~200 plants, most of them under 0.65 health at the
	# plant cap, so the stress exemption below covered nearly all of them.
	# Growth, stress and flowering all integrate the accumulated dt at 5 Hz.
	var crowd_min: int = 2 if plants.size() > CROWD_HALF_TICK_PLANTS else 1
	# Stress, death and active flowering remain responsive even when the camera
	# is far away. Calm vegetation can safely integrate a larger accumulated dt.
	if plant.is_dying or plant.health < 0.65 or int(plant.flower_stage) != 0:
		return crowd_min
	var dist_sq: float = camera.global_position.distance_squared_to(plant.global_position)
	if dist_sq <= PLANT_TICK_NEAR_DIST_SQ:
		return crowd_min
	if dist_sq <= PLANT_TICK_FAR_DIST_SQ:
		return 2
	return 4


func _tick_plant_distance_bucketed(plant: Plant, dt: float, camera: Camera3D) -> void:
	var id_key: int = plant.get_instance_id()
	var accumulated: float = float(_plant_tick_accum.get(id_key, 0.0)) + dt
	var divisor: int = _plant_tick_divisor(plant, camera)
	plant.set_leaf_lod_reduced(divisor >= 4)
	if divisor == 1 or int(id_key + _plant_tick_index) % divisor == 0:
		plant.tick_sleep_aware(accumulated, substrate)
		_plant_tick_accum.erase(id_key)
	else:
		_plant_tick_accum[id_key] = accumulated


func _update_plant_far_batch(camera: Camera3D, dt: float) -> void:
	if _plant_far_batch == null:
		var host := world_node() as Node3D
		if host == null:
			return
		_plant_far_batch = _PlantFarFoliageBatchScript.new()
		_plant_far_batch.name = "PlantFarFoliageBatch"
		host.add_child(_plant_far_batch)
	_plant_far_batch.update_far_batch(plants, camera, dt)


func _entity_near_tank_wall(pos: Vector3, band: float = 0.65) -> bool:
	var w: Node = world_node()
	if w != null and w.has_method("tank_lateral_boundary_info"):
		var lat: Dictionary = w.tank_lateral_boundary_info(pos, 0.28)
		if float(lat.get("clearance", 99.0)) < band:
			return true
		if w.has_method("tank_vertical_boundary_info"):
			var vert: Dictionary = w.tank_vertical_boundary_info(
				pos, 0.28, 0.55, 0.48)
			if bool(vert.get("active", false)) \
					and float(vert.get("clearance", 99.0)) < band:
				return true
		return false
	var bounds_min: Vector3 = world_bounds.position
	var bounds_max: Vector3 = world_bounds.position + world_bounds.size
	return pos.x < bounds_min.x + band or pos.x > bounds_max.x - band \
		or pos.y < bounds_min.y + band or pos.y > bounds_max.y - band \
		or pos.z < bounds_min.z + band or pos.z > bounds_max.z - band


# Cached AmbientAudio node accessor (sibling under the running scene). Replaces a
# get_tree().current_scene + get_node_or_null tree walk on every food/death event.
func _ambient_audio() -> Node:
	if _ambient_audio_cache == null or not is_instance_valid(_ambient_audio_cache):
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree:
			var scene: Node = (ml as SceneTree).current_scene
			if scene != null:
				_ambient_audio_cache = scene.get_node_or_null("AmbientAudio")
	return _ambient_audio_cache


# ---- Spatial hash grid for neighbor lookups ----
# Cell size chosen to match the fish neighbor radius (3.0 units) so each
# query only needs to check the 9 surrounding cells in 2D (Y is ignored
# for cell assignment since the tank is shallow). Rebuilt every tick from
# scratch — the insert is O(N), and queries are O(neighbors) instead of
# the previous O(N²) brute-force scan.
const SPATIAL_CELL_SIZE: float = 3.0
# Neighbor-cell offsets, hoisted to a constant so _spatial_query (called once
# per fish + once per shrimp every tick) doesn't allocate two [-1,0,1] array
# literals on every single call.
const _CELL_OFFSETS: Array[int] = [-1, 0, 1]
var _spatial_grid: Dictionary = {}  # Vector2i → Array[Node3D]
# SENTIENCE_THE_SPARK G89 — reuse scratch buffer for per-fish spatial queries.
var _spatial_scratch: Array = []
var _mind_budget_pressure: float = 0.0
const WASTE_GRID_REBUILD_S: float = 0.2
var _cadence_booted: bool = false
var _off_frustum_hz: int = 5
var _music_mods_frame: int = -1
var _music_mc_cache: Node = null
var _ambient_snap: Dictionary = {}  # PERFORMANCE_UNTHROTTLED #12
# Snail spatial grid (G88) — baby-snail predator scans.
var _snail_grid: Dictionary = {}
const SNAIL_GRID_CELL_SIZE: float = 2.0

# Plant spatial grid — sessile so we only need to rebuild every few
# sim-seconds instead of every tick. Each fish brain does up to 5
# plant-radius scans (shelter, cover, food target, dim-light rest,
# herbivore target), so with 750 plants and 30 fish the old O(plants ×
# fish) per-tick scan was ~225k distance checks/sec; this drops it to
# the cells the fish actually overlaps.
const PLANT_GRID_CELL_SIZE: float = 2.0
const PLANT_GRID_REBUILD_S: float = 0.5
var _plants_grid_cells: Array[Vector2i] = []
var _plants_grid: Dictionary = {}  # Vector2i → Array[Plant]


func _rebuild_plants_grid() -> void:
	_plants_grid.clear()
	for p in plants:
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			continue
		var cell := Vector2i(
			int(floor(p._world_pos.x / PLANT_GRID_CELL_SIZE)),
			int(floor(p._world_pos.z / PLANT_GRID_CELL_SIZE)))
		if _plants_grid.has(cell):
			_plants_grid[cell].append(p)
		else:
			_plants_grid[cell] = [p]

	_plants_grid_cells.assign(_plants_grid.keys())
	_plants_grid_cells.sort_custom(_grid_cell_less)

# Return all plants within max_dist of pos. Caller does the final
# distance check + biomass/state filters; this just narrows the search.
# Broad searches in sparse tanks walk occupied cells, rather than allocating
# hundreds of empty buckets per fish. Candidate membership and order are kept.
static func _grid_cell_less(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x or (a.x == b.x and a.y < b.y)


static func _grid_candidates(grid: Dictionary, cells: Array[Vector2i],
		center: Vector2i, reach: int) -> Array:
	var result: Array = []
	if grid.is_empty():
		return result
	var span: int = reach * 2 + 1
	if not cells.is_empty() and span * span > grid.size() * 2:
		for cell in cells:
			if absi(cell.x - center.x) <= reach and absi(cell.y - center.y) <= reach:
				result.append_array(grid[cell])
	else:
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var cell := center + Vector2i(dx, dz)
				if grid.has(cell):
					result.append_array(grid[cell])
	return result


func query_plants_in_radius(pos: Vector3, max_dist: float) -> Array:
	if not pos.is_finite() or not is_finite(max_dist) or max_dist < 0.0 or plants.is_empty():
		return []
	if _plants_grid.is_empty():
		# Cold start: bootstrap once so callers don't see a stall.
		_rebuild_plants_grid()
	var cx: int = int(floor(pos.x / PLANT_GRID_CELL_SIZE))
	var cz: int = int(floor(pos.z / PLANT_GRID_CELL_SIZE))
	var reach: int = maxi(1, int(ceil(max_dist / PLANT_GRID_CELL_SIZE)))
	var result: Array = _grid_candidates(_plants_grid, _plants_grid_cells, Vector2i(cx, cz), reach)
	# Plants are removed between the half-second grid refreshes. Keep the
	# returned neighborhood live, just as the waste query does.
	_prune_invalid(result)
	return result


func _rebuild_waste_grid() -> void:
	_waste_grid.clear()
	for w in waste:
		if not is_instance_valid(w):
			continue
		var wp: Vector3 = (w as Node3D).global_position
		var cell := Vector2i(
			int(floor(wp.x / WASTE_GRID_CELL_SIZE)),
			int(floor(wp.z / WASTE_GRID_CELL_SIZE)))
		if _waste_grid.has(cell):
			_waste_grid[cell].append(w)
		else:
			_waste_grid[cell] = [w]
	_waste_grid_stale = false

	_waste_grid_cells.assign(_waste_grid.keys())
	_waste_grid_cells.sort_custom(_grid_cell_less)


func query_waste_in_radius(pos: Vector3, max_dist: float) -> Array:
	if _waste_grid_stale or (_waste_grid.is_empty() and not waste.is_empty()):
		_rebuild_waste_grid()
	var cx: int = int(floor(pos.x / WASTE_GRID_CELL_SIZE))
	var cz: int = int(floor(pos.z / WASTE_GRID_CELL_SIZE))
	var reach: int = maxi(1, int(ceil(max_dist / WASTE_GRID_CELL_SIZE)))
	var result: Array = _grid_candidates(_waste_grid, _waste_grid_cells, Vector2i(cx, cz), reach)
	_prune_invalid(result)
	return result


func _begin_music_mods_frame() -> void:
	var frame: int = Engine.get_physics_frames()
	if _music_mods_frame == frame and is_instance_valid(_music_mc_cache):
		return
	_music_mods_frame = frame
	_music_mc_cache = AppServices.music_context()


func music_mods_for(f: Fish) -> Dictionary:
	if f == null:
		return {"speed": 1.0, "wander": 1.0, "accel": 1.0, "turn": 1.0, "scale": 1.0}
	# Use the same frame-cached response as locomotion. The former duplicate
	# trait builder omitted stress and sleep, so resting fish could still dance.
	return f._music_mods()


const ALGAE_GRID_CELL_SIZE: float = 1.5
var _algae_grid_cells: Array[Vector2i] = []
var _algae_grid: Dictionary = {}


func _rebuild_algae_grid() -> void:
	_algae_grid.clear()
	for a in algae:
		if not is_instance_valid(a) or a.is_queued_for_deletion():
			continue
		var ap: Vector3 = (a as Node3D).global_position
		var cell := Vector2i(
			int(floor(ap.x / ALGAE_GRID_CELL_SIZE)),
			int(floor(ap.z / ALGAE_GRID_CELL_SIZE)))
		if _algae_grid.has(cell):
			_algae_grid[cell].append(a)
		else:
			_algae_grid[cell] = [a]

	_algae_grid_cells.assign(_algae_grid.keys())
	_algae_grid_cells.sort_custom(_grid_cell_less)


func query_algae_in_radius(pos: Vector3, max_dist: float) -> Array:
	if _algae_grid.is_empty() and not algae.is_empty():
		_rebuild_algae_grid()
	var cx: int = int(floor(pos.x / ALGAE_GRID_CELL_SIZE))
	var cz: int = int(floor(pos.z / ALGAE_GRID_CELL_SIZE))
	var reach: int = maxi(1, int(ceil(max_dist / ALGAE_GRID_CELL_SIZE)))
	var result: Array = _grid_candidates(_algae_grid, _algae_grid_cells, Vector2i(cx, cz), reach)
	_prune_invalid(result)
	return result


# Persistent fish grid for render-rate queries (snail predator scans).
var _fish_query_grid: Dictionary = {}
var _fish_grid_t: float = 0.0
const FISH_GRID_REBUILD_S: float = 0.1


func _rebuild_fish_query_grid() -> void:
	_fish_query_grid.clear()
	for f in fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		var fp: Vector3 = f.global_position
		var cell := Vector2i(
			int(floor(fp.x / SPATIAL_CELL_SIZE)),
			int(floor(fp.z / SPATIAL_CELL_SIZE)))
		if _fish_query_grid.has(cell):
			_fish_query_grid[cell].append(f)
		else:
			_fish_query_grid[cell] = [f]


func query_fish_in_radius(pos: Vector3, radius_sq: float) -> Array:
	var result: Array = []
	if not pos.is_finite() or not is_finite(radius_sq) or radius_sq <= 0.0 or fish.is_empty():
		return result
	if _fish_query_grid.is_empty() and not fish.is_empty():
		_rebuild_fish_query_grid()
	var cx: int = int(floor(pos.x / SPATIAL_CELL_SIZE))
	var cz: int = int(floor(pos.z / SPATIAL_CELL_SIZE))
	var reach: int = maxi(1, int(ceil(sqrt(radius_sq) / SPATIAL_CELL_SIZE)))
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var cell := Vector2i(cx + dx, cz + dz)
			if not _fish_query_grid.has(cell):
				continue
			var bucket: Array = _fish_query_grid[cell]
			for f in bucket:
				if not is_instance_valid(f) or f.get("_dying") == true:
					continue
				if f.global_position.distance_squared_to(pos) < radius_sq:
					result.append(f)
	return result


# Live cross-frame fish-tick time-slicing (META #24) + hoisted per-tick tank invariants.
const _LIVE_FISH_SLICE_MIN: int = 25
const _LIVE_FISH_SLICE_FRAMES: int = 4
var _live_fish_slicing: bool = false
var _fish_slice_queue: Array = []
var _fish_slice_cursor: int = 0
var _fish_slice_per_frame: int = 16
var _fish_slice_dt: float = SIM_DT
var _fish_slice_baby_shrimp: Array = []
var _fish_slice_events: Array = []
var _fish_spatial_grid: Dictionary = {}

var _tick_invariants_ready: bool = false
var cached_daylight: float = 0.5
var cached_no2_stress: float = 0.0
var cached_total_chem: float = 0.0
var cached_world_parent: Node = null
var cached_has_stagnant_pocket: bool = false
var cached_has_build_shade: bool = false


func world_node() -> Node:
	if cached_world_parent != null and is_instance_valid(cached_world_parent):
		return cached_world_parent
	var p: Node = get_parent()
	if p != null:
		cached_world_parent = p
	return p


func _step_single_fish(f: Fish, dt: float, fish_n: int, cam: Camera3D, have_cam: bool,
		spark_enabled: bool, baby_shrimp_list: Array, out_events: Array) -> void:
	var fish_visible: bool = not have_cam or cam.is_position_in_frustum(f.position)
	var cur_tier: int = f._mind_lod_tier
	f._mind_lod_tier = MindLOD.tier_for_hysteresis(f, fish_visible, _mind_budget_pressure, dt, cur_tier)
	if have_cam and not fish_visible:
		if not _entity_near_tank_wall(f.position):
			var frustum_mask: int = 3 if _mind_budget_pressure > 0.55 else 1
			if (f.get_instance_id() & frustum_mask) != (_off_frustum_phase & frustum_mask):
				f.analytic_body_step(dt)
				f._skipped_tick_dt += dt
				return
	elif fish_n > CROWD_HALF_TICK_FISH and not f.is_guardian \
			and f._cached_glance_strength <= 0.12 \
			and (f.get_instance_id() & 1) != (_off_frustum_phase & 1) \
			and not _entity_near_tank_wall(f.position):
		f._skipped_tick_dt += dt
		return
	f._player_watched = have_cam and fish_visible and f._cached_glance_strength > 0.12
	var tick_dt: float = minf(dt + f._skipped_tick_dt, dt * 4.0)
	f._skipped_tick_dt = 0.0
	var neighbors: Array = _spatial_query_grid(_fish_spatial_grid, f.position, 9.0, f)
	var ev: Dictionary = f.tick(tick_dt, neighbors, plants, algae, waste, baby_shrimp_list, world_bounds)
	if fish_visible and spark_enabled:
		FishSparkExpression.tick(f, null, tick_dt)
	_refresh_fish_attention(f)
	if f.arousal > 0.06:
		_MindArousalFieldScript.deposit(f, f.arousal * tick_dt)
	if ev.size() > 0:
		ev["actor"] = f
		ev["actor_kind"] = "fish"
		out_events.append(ev)


func _drain_fish_slice(flush_all: bool) -> void:
	var q_size: int = _fish_slice_queue.size()
	if _fish_slice_cursor >= q_size:
		return
	var cam: Camera3D = _get_camera()
	var have_cam: bool = cam != null
	_begin_music_mods_frame()
	var spark_enabled: bool = FishSparkExpression.enabled()
	var fish_n: int = fish.size()
	var end_idx: int = q_size if flush_all else mini(q_size, _fish_slice_cursor + _fish_slice_per_frame)
	while _fish_slice_cursor < end_idx:
		var f: Variant = _fish_slice_queue[_fish_slice_cursor]
		_fish_slice_cursor += 1
		if not is_instance_valid(f) or not (f is Fish) or (f as Fish)._dying:
			continue
		_step_single_fish(f as Fish, _fish_slice_dt, fish_n, cam, have_cam, spark_enabled,
			_fish_slice_baby_shrimp, _fish_slice_events)
	MindBrainPool.flush_tick()
	if _fish_slice_cursor >= q_size:
		_fish_slice_queue.clear()
		_fish_slice_cursor = 0
		_MindDriveSoAScript.clear_flags(fish)


func _spatial_rebuild(entities: Array) -> void:
	_spatial_rebuild_into(_spatial_grid, entities)


func _spatial_rebuild_into(grid: Dictionary, entities: Array) -> void:
	for k in grid:
		(grid[k] as Array).clear()
	var inv_cell: float = 1.0 / SPATIAL_CELL_SIZE
	for e in entities:
		if not is_instance_valid(e):
			continue
		if e is Fish:
			if (e as Fish)._dying:
				continue
		elif e.get("_dying") == true:
			continue
		var p: Vector3 = (e as Node3D).position
		var cell := Vector2i(floori(p.x * inv_cell), floori(p.z * inv_cell))
		var bucket: Variant = grid.get(cell, null)
		if bucket != null:
			(bucket as Array).append(e)
		else:
			grid[cell] = [e]


func _spatial_query(pos: Vector3, radius_sq: float, exclude: Node3D = null) -> Array:
	return _spatial_query_grid(_spatial_grid, pos, radius_sq, exclude)


func _spatial_query_grid(grid: Dictionary, pos: Vector3, radius_sq: float, exclude: Node3D = null) -> Array:
	_spatial_scratch.clear()
	var inv_cell: float = 1.0 / SPATIAL_CELL_SIZE
	var cx: int = floori(pos.x * inv_cell)
	var cz: int = floori(pos.z * inv_cell)
	for dx in _CELL_OFFSETS:
		for dz in _CELL_OFFSETS:
			var bucket: Variant = grid.get(Vector2i(cx + dx, cz + dz), null)
			if bucket == null:
				continue
			for e in (bucket as Array):
				if e == exclude or not is_instance_valid(e):
					continue
				if (e as Node3D).position.distance_squared_to(pos) < radius_sq:
					_spatial_scratch.append(e)
	return _spatial_scratch


func _rebuild_snail_grid() -> void:
	_snail_grid.clear()
	ensure_snails_root()
	if snails_root == null or not is_instance_valid(snails_root):
		return
	for sn in snails_root.get_children():
		if not is_instance_valid(sn) or sn.is_queued_for_deletion() or not sn.is_in_group("snails"):
			continue
		var sp: Vector3 = (sn as Node3D).global_position
		var cell := Vector2i(
			int(floor(sp.x / SNAIL_GRID_CELL_SIZE)),
			int(floor(sp.z / SNAIL_GRID_CELL_SIZE)))
		if _snail_grid.has(cell):
			_snail_grid[cell].append(sn)
		else:
			_snail_grid[cell] = [sn]


func query_snails_in_radius(pos: Vector3, max_dist: float, babies_only: bool = true) -> Array:
	var result: Array = []
	if not pos.is_finite() or not is_finite(max_dist) or max_dist <= 0.0:
		return result
	if _snail_grid.is_empty():
		_rebuild_snail_grid()
	var cx: int = int(floor(pos.x / SNAIL_GRID_CELL_SIZE))
	var cz: int = int(floor(pos.z / SNAIL_GRID_CELL_SIZE))
	var reach: int = maxi(1, int(ceil(max_dist / SNAIL_GRID_CELL_SIZE)))
	var r2: float = max_dist * max_dist
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var cell := Vector2i(cx + dx, cz + dz)
			if not _snail_grid.has(cell):
				continue
			var bucket: Array = _snail_grid[cell]
			for sn in bucket:
				if not is_instance_valid(sn) or sn.is_queued_for_deletion():
					continue
				if babies_only and sn.get("is_baby") != true:
					continue
				if (sn as Node3D).global_position.distance_squared_to(pos) < r2:
					result.append(sn)
	return result


func _push_apart_pair(a: Variant, b: Variant, min_dist: float,
		push_frac: float = 0.5, y_weight: float = 0.55) -> void:
	var na: Node3D = _live_node3d(a)
	var nb: Node3D = _live_node3d(b)
	if na == null or nb == null:
		return
	var pa: Vector3 = na.global_position
	var pb: Vector3 = nb.global_position
	var diff: Vector3 = pa - pb
	diff.y *= y_weight
	var d2: float = diff.length_squared()
	var min_d2: float = min_dist * min_dist
	if d2 >= min_d2:
		return
	var dir: Vector3
	if d2 < 1e-6:
		var ang: float = randf() * TAU
		dir = Vector3(cos(ang), 0.0, sin(ang))
	else:
		dir = diff / sqrt(d2)
	var penetration: float = min_dist - sqrt(maxf(d2, 1e-6))
	var push: Vector3 = dir * penetration * push_frac
	pa += push
	pb -= push
	if pa.is_finite():
		na.global_position = pa
	if pb.is_finite():
		nb.global_position = pb


func _clamp_entity_to_bounds(e: Variant, margin: float = 0.22,
		_substrate_margin: float = 0.06, body_radius: float = 0.0) -> void:
	var node: Node3D = _live_node3d(e)
	if node == null:
		return
	var w: Node = world_node()
	if w != null and w.has_method("enforce_entity_in_tank"):
		w.enforce_entity_in_tank(node, margin, body_radius)
		return
	if w != null:
		node.global_position = SimGate.clamp_xyz_in_tank(w, node.global_position, margin, body_radius)


# Keep body position AND territory anchors inside the tank. Clamping position
# alone is not enough — saved home_x/home_z from a box tank still pull fish
# toward coordinates outside a cylinder wall every tick.
func _clamp_fish_territory(f: Variant) -> void:
	if f == null or not is_instance_valid(f) or not f is Fish:
		return
	var fish_n: Fish = f as Fish
	if fish_n.has_method("_reclamp_territory_to_tank"):
		fish_n._reclamp_territory_to_tank()
	else:
		_clamp_entity_to_bounds(fish_n, 0.28, 0.06)
	# Overlap separation can nudge fish past curved glass — slide onto the wall,
	# never snap toward tank center.
	var w: Node = null
	if fish_n.sim != null and is_instance_valid(fish_n.sim):
		w = fish_n.sim.get_parent()
	if w != null and w.has_method("enforce_entity_in_tank"):
		var body_m: float = fish_n._body_tank_margin() if fish_n.has_method("_body_tank_margin") else 0.42
		w.enforce_entity_in_tank(fish_n, 0.28, body_m * 0.55)


func _live_fauna(item: Variant) -> Node:
	if item == null or not is_instance_valid(item):
		return null
	if item is Node and (item as Node).is_queued_for_deletion():
		return null
	return item as Node


func _live_node3d(item: Variant) -> Node3D:
	if item == null or not is_instance_valid(item):
		return null
	if not item is Node3D:
		return null
	return item as Node3D


func _resolve_entity_group_overlaps(group: Array, min_dist: float,
		group_limit: int = 120, y_weight: float = 0.55) -> void:
	var local_grid: Dictionary = {}
	var n: int = mini(group.size(), group_limit)
	for i in n:
		var e: Node3D = _live_node3d(group[i])
		if e == null:
			continue
		var cell := Vector2i(
			int(floor(e.position.x / SPATIAL_CELL_SIZE)),
			int(floor(e.position.z / SPATIAL_CELL_SIZE)))
		if local_grid.has(cell):
			(local_grid[cell] as Array).append(i)
		else:
			local_grid[cell] = [i]
	var reach: int = maxi(1, int(ceil(min_dist / SPATIAL_CELL_SIZE)))
	for i in n:
		var a: Node3D = _live_node3d(group[i])
		if a == null:
			continue
		var cx: int = int(floor(a.position.x / SPATIAL_CELL_SIZE))
		var cz: int = int(floor(a.position.z / SPATIAL_CELL_SIZE))
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var bucket: Array = local_grid.get(Vector2i(cx + dx, cz + dz), [])
				for j in bucket:
					if int(j) <= i:
						continue
					var b: Node3D = _live_node3d(group[int(j)])
					if b == null:
						continue
					_push_apart_pair(a, b, min_dist, 0.5, y_weight)


func _resolve_cross_overlaps(primary: Array, other: Array, min_dist: float,
		primary_limit: int = 140, other_limit: int = 140, y_weight: float = 0.38) -> void:
	var other_grid: Dictionary = {}
	var n2: int = mini(other.size(), other_limit)
	for j in n2:
		var ob: Node3D = _live_node3d(other[j])
		if ob == null:
			continue
		var cell := Vector2i(
			int(floor(ob.position.x / SPATIAL_CELL_SIZE)),
			int(floor(ob.position.z / SPATIAL_CELL_SIZE)))
		if other_grid.has(cell):
			(other_grid[cell] as Array).append(j)
		else:
			other_grid[cell] = [j]
	var n1: int = mini(primary.size(), primary_limit)
	var reach: int = maxi(1, int(ceil(min_dist / SPATIAL_CELL_SIZE)))
	for i in n1:
		var a: Node3D = _live_node3d(primary[i])
		if a == null:
			continue
		var cx: int = int(floor(a.position.x / SPATIAL_CELL_SIZE))
		var cz: int = int(floor(a.position.z / SPATIAL_CELL_SIZE))
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var bucket: Array = other_grid.get(Vector2i(cx + dx, cz + dz), [])
				for j in bucket:
					var b: Node3D = _live_node3d(other[int(j)])
					if b == null:
						continue
					_push_apart_pair(a, b, min_dist, 0.34, y_weight)


func _resolve_hardscape_overlaps(group: Array, min_dist: float,
		entity_limit: int = 140, hardscape_limit: int = 220) -> void:
	if hardscape_root == null or not is_instance_valid(hardscape_root):
		return
	var hardscape_children: Array = hardscape_root.get_children()
	var hn: int = mini(hardscape_children.size(), hardscape_limit)
	if hn <= 0:
		return
	var en: int = mini(group.size(), entity_limit)
	for i in en:
		var e: Node3D = _live_node3d(group[i])
		if e == null:
			continue
		# Sample a subset of hardscape voxels — full O(n*m) against every
		# driftwood cube was contributing to GPU fence stalls on macOS.
		var step: int = maxi(1, int(ceil(float(hn) / 48.0)))
		for j in range(0, hn, step):
			var h: Node3D = _live_node3d(hardscape_children[j])
			if h == null:
				continue
			var pe: Vector3 = e.global_position
			var ph: Vector3 = h.global_position
			var diff: Vector3 = pe - ph
			diff.y *= 0.35
			var d2: float = diff.length_squared()
			if d2 >= min_dist * min_dist:
				continue
			var dir: Vector3
			if d2 > 1e-6:
				dir = diff.normalized()
			else:
				var jitter_seed := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1))
				if jitter_seed.length_squared() < 1e-6:
					jitter_seed = Vector3(1.0, 0.0, 0.0)
				dir = jitter_seed.normalized()
			pe += dir * (min_dist - sqrt(maxf(d2, 1e-6))) * 0.55
			if pe.is_finite():
				e.global_position = pe
		_clamp_entity_to_bounds(e)


func _resolve_soft_overlaps() -> void:
	# Soft collision-fiction pass:
	# - prevents obvious interpenetration between schooling entities
	# - keeps small fauna from sitting inside hardscape voxels
	# - remains gentle so movement still feels biological (not physics-rigid)
	# Cadence can fire before _tick's prune — drop stale refs first.
	_prune_invalid(fish)
	_prune_invalid(shrimp)
	var live_fish: Array = []
	for f in fish:
		var fn: Node = _live_fauna(f)
		if fn == null or fn.get("_dying") == true:
			continue
		live_fish.append(fn)
	var live_shrimp: Array = []
	for s in shrimp:
		var sn: Node = _live_fauna(s)
		if sn == null or sn.get("_dying") == true:
			continue
		live_shrimp.append(sn)
	var live_snails: Array = []
	ensure_snails_root()
	if snails_root != null and is_instance_valid(snails_root):
		for c in snails_root.get_children():
			var cl: Node = _live_fauna(c)
			if cl == null or not cl.is_in_group("snails"):
				continue
			live_snails.append(cl)

	_resolve_entity_group_overlaps(live_fish, 0.30, 90, 0.28)
	_resolve_entity_group_overlaps(live_shrimp, 0.20, 120, 0.42)
	_resolve_entity_group_overlaps(live_snails, 0.20, 80, 0.22)
	_resolve_cross_overlaps(live_fish, live_shrimp, 0.19, 90, 120, 0.30)
	_resolve_cross_overlaps(live_shrimp, live_snails, 0.16, 120, 80, 0.35)

	_resolve_hardscape_overlaps(live_fish, 0.30, 60, 120)
	_resolve_hardscape_overlaps(live_shrimp, 0.20, 80, 120)
	_resolve_hardscape_overlaps(live_snails, 0.18, 50, 120)
	# One clamp pass after all separation — pushing pairs apart can eject
	# fish past curved walls, but clamping inside every pair interaction
	# caused rim-clustering and fought saved home territories.
	for e in live_fish:
		_clamp_fish_territory(e)
	for e in live_shrimp:
		_clamp_entity_to_bounds(e, 0.18, 0.04)
	for e in live_snails:
		var snail_n: Node3D = _live_node3d(e)
		if snail_n == null:
			continue
		if snail_n.has_method("reclamp_to_footprint"):
			snail_n.reclamp_to_footprint()
		else:
			_clamp_entity_to_bounds(snail_n, 0.28, 0.06, 0.10)


func _enforce_all_fauna_in_tank() -> void:
	_prune_invalid(fish)
	_prune_invalid(shrimp)
	for f in fish:
		var fn: Node = _live_fauna(f)
		if fn == null or fn.get("_dying") == true:
			continue
		_clamp_fish_territory(fn)
	for s in shrimp:
		var sn: Node = _live_fauna(s)
		if sn == null or sn.get("_dying") == true:
			continue
		_clamp_entity_to_bounds(sn, 0.20, 0.04, 0.14)
	ensure_snails_root()
	if snails_root != null:
		for sn in snails_root.get_children():
			var snail_n: Node3D = _live_node3d(sn)
			if snail_n == null:
				continue
			if snail_n.has_method("reclamp_to_footprint"):
				snail_n.reclamp_to_footprint()
			else:
				_clamp_entity_to_bounds(snail_n, 0.28, 0.06, 0.10)
	for e in eggs:
		_clamp_entity_to_bounds(e, 0.20, 0.04)
	for w_part in waste:
		_clamp_entity_to_bounds(w_part, 0.16, 0.03)

# In-place removal of invalidated refs. Iterates backward and uses
# remove_at() so we never allocate a new Array — eliminates the GC
# pressure of the old Array.filter() approach.
# Also drops nodes already queue_free'd: they stay is_instance_valid until
# frame end but must not be written to (coral.gd, night_watch, etc.).
static func _prune_invalid(arr: Array) -> void:
	for i in range(arr.size() - 1, -1, -1):
		var item: Variant = arr[i]
		if not is_instance_valid(item):
			arr.remove_at(i)
			continue
		if item is Node and (item as Node).is_queued_for_deletion():
			arr.remove_at(i)


func _prune_non_finite_positions(arr: Array) -> void:
	for i in range(arr.size() - 1, -1, -1):
		if not is_instance_valid(arr[i]):
			arr.remove_at(i)
			continue
		var n: Node3D = _live_node3d(arr[i])
		if n == null:
			arr.remove_at(i)
			continue
		if not n.global_position.is_finite() or not n.transform.is_finite():
			n.queue_free()
			arr.remove_at(i)


func _prune_non_finite_snails() -> void:
	ensure_snails_root()
	if snails_root == null or not is_instance_valid(snails_root):
		return
	for i in range(snails_root.get_child_count() - 1, -1, -1):
		var child: Node = snails_root.get_child(i)
		if not is_instance_valid(child):
			continue
		var n: Node3D = child as Node3D
		if n == null:
			child.queue_free()
			continue
		if not n.global_position.is_finite() or not n.transform.is_finite():
			n.queue_free()


func _boot_sim_cadence() -> void:
	if _cadence_booted:
		return
	_cadence_booted = true
	SimCadence.every(WASTE_GRID_REBUILD_S, Callable(self, "_cadence_waste_grid"), 0.03)
	SimCadence.every(PLANT_GRID_REBUILD_S, Callable(self, "_cadence_plants_grid"), 0.08)
	SimCadence.every(OVERLAP_RESOLVE_INTERVAL, Callable(self, "_cadence_overlap_resolve"), 0.12)
	SimCadence.every(BOUNDS_ENFORCE_INTERVAL, Callable(self, "_cadence_bounds_enforce"), 0.06)
	SimCadence.every(LIBRARY_ANALYSIS_REFRESH_S, Callable(self, "_cadence_library_analysis"), 0.35)
	SimCadence.every(ECO_ENGINEERING_INTERVAL, Callable(self, "_cadence_eco_engineering"), 0.18)
	SimCadence.every(RESILIENCE_BANK_REFRESH_S, Callable(self, "_cadence_resilience_bank"), 0.42)
	SimCadence.every(1.0, Callable(self, "_cadence_resilience_seed"), 0.9)
	SimCadence.every(0.5, Callable(self, "_cadence_nan_sweep"), 0.11)
	SimCadence.every(2.0, Callable(self, "_cadence_chronicle_flush"), 0.55)
	_StoryChronicleBufferScript.bind(Callable(self, "_flush_story_entry"))


func _flush_story_entry(entry: Dictionary) -> void:
	story_events.append(entry)
	if story_events.size() > MAX_STORY_EVENTS:
		story_events.pop_front()


func _cadence_nan_sweep(_dt: float) -> void:
	if not OS.is_debug_build():
		return
	_prune_non_finite_positions(fish)
	_prune_non_finite_positions(shrimp)
	_prune_non_finite_snails()


func _cadence_chronicle_flush(_dt: float) -> void:
	_StoryChronicleBufferScript.flush()


func _cadence_waste_grid(_dt: float) -> void:
	_rebuild_waste_grid()


func _cadence_plants_grid(_dt: float) -> void:
	_rebuild_plants_grid()


func _cadence_overlap_resolve(_dt: float) -> void:
	ensure_snails_root()
	_resolve_soft_overlaps()


func _cadence_bounds_enforce(_dt: float) -> void:
	_enforce_all_fauna_in_tank()


func _cadence_library_analysis(_dt: float) -> void:
	_refresh_library_analysis_cache()


func _cadence_eco_engineering(_dt: float) -> void:
	_apply_ecosystem_engineering_body()


func _cadence_resilience_bank(_dt: float) -> void:
	_update_resilience_bank()


func _cadence_resilience_seed(_dt: float) -> void:
	if _resilience_cooldown_s > 0.0:
		return
	var spawned: bool = _try_resilience_seed()
	_resilience_cooldown_s = RESILIENCE_INTERVAL_S if spawned else 6.0


# Opt-in diagnostic; never sampled per creature and off in normal play.
var _tick_profile_enabled: bool = OS.get_environment("SIM_PROFILE") == "1"
var tick_profile: Dictionary = {}
var _tick_profile_stamp: int = 0

func _profile_tick_stage(stage: String) -> void:
	if not _tick_profile_enabled:
		return
	var now: int = Time.get_ticks_usec()
	var stats: Vector2i = tick_profile.get(stage, Vector2i.ZERO)
	stats.x += now - _tick_profile_stamp
	stats.y += 1
	tick_profile[stage] = stats
	_tick_profile_stamp = now


func _tick(dt: float) -> void:
	_irradiance_sample_frame = -1
	if _tick_profile_enabled:
		_tick_profile_stamp = Time.get_ticks_usec()
	_boot_sim_cadence()
	SimCadence.tick(dt)
	_profile_tick_stage("cadence")
	MindScheduler.poll_workers()
	_sync_rng()
	tank_age_s += dt
	_ambient_snap = _AmbientSnapScript.capture(self)
	_MindTickScript.apply_ambient_snap(_ambient_snap)
	# Prune queue_freed fauna before any tick logic that iterates fish/shrimp
	# (guardian pick, cast-change counts, spatial rebuild). Stale refs survive
	# until the engine deletes the node at frame end; casting them throws.
	_prune_invalid(fish)
	_rebuild_attention_summary()
	_prune_invalid(shrimp)
	_prune_invalid(eggs)
	_prune_invalid(waste)
	_tick_carrying_capacity(dt)
	_tick_long_arc(dt)
	# Narration, care prompts and the guardian mind do not change the water.
	# Skip them while the player is fast-forwarding.
	if time_scale < 4.0:
		_guardian_mind_accum += dt
		while _guardian_mind_accum >= GUARDIAN_MIND_DT:
			_guardian_mind_accum -= GUARDIAN_MIND_DT
			_tick_guardian(GUARDIAN_MIND_DT)
		_tick_make_it_there(dt)
		_tick_night_watch(dt)
		_tick_cast_change_guardian()
		_tick_care_nudge(dt)
		_tick_crisis_voice()
	_trophic_hour_timer += dt
	if _trophic_hour_timer >= 3600.0:
		_trophic_hour_timer = 0.0
		_trophic_hour_produced = 0.0
		_trophic_hour_recycled = 0.0
	ensure_snails_root()
	# Tank-wide schooling pulse. Phase advance is constant; fish.gd reads
	# school_pulse() each tick to modulate cohesion strength.
	_school_pulse_phase += dt * TAU / SCHOOL_PULSE_PERIOD
	if _school_pulse_phase > TAU * 1000.0:
		_school_pulse_phase = fmod(_school_pulse_phase, TAU)
	_shadow_cooldown = maxf(0.0, _shadow_cooldown - dt)
	_school_audio_cd = maxf(0.0, _school_audio_cd - dt)
	topdown.tick(self, dt, _school_pulse_phase)
	if time_scale < 4.0:
		_maybe_schooling_audio()
	_prune_invalid(plants)
	_resilience_cooldown_s = maxf(0.0, _resilience_cooldown_s - dt)

	_watch_aeration_config(dt)
	_tick_dissolved_o2(dt)
	var w_ripple: Node = world_node()
	if w_ripple != null and w_ripple.has_method("advance_substrate_ripple"):
		w_ripple.advance_substrate_ripple(dt)

	_profile_tick_stage("ambient")
	# 2. Substrate field + periodic 3D terrain nutrient sync.
	if substrate != null:
		substrate.tick(dt)
	_tick_floater_nutrients(dt)
	_terrain_sync_timer += dt
	if _terrain_sync_timer >= TERRAIN_SYNC_INTERVAL_S:
		_terrain_sync_timer = 0.0
		var w_sync: Node = world_node()
		if w_sync != null and w_sync.has_method("sync_terrain_nutrients"):
			w_sync.sync_terrain_nutrients()

	_profile_tick_stage("substrate")
	# 3. Plants — cap GPU-heavy growth steps per tick (Metal fence safety).
	# Walstad balance: more growth budget when cycled + planted; less during spikes.
	var cycle_bonus: float = 1.0
	if water_chemistry.cycle_phase >= WaterChemistry.CyclePhase.CYCLING:
		cycle_bonus = 1.12
	if water_chemistry.cycle_phase >= WaterChemistry.CyclePhase.ESTABLISHED:
		cycle_bonus = 1.28
	cycle_bonus *= 1.0 - clampf(bloom_intensity, 0.0, 1.0) * 0.18
	var biomass_bonus: int = int(float(total_plant_biomass) / 55.0)
	plant_growth_budget = clampi(
		int((28 + int(plants.size() / 12.0) + biomass_bonus) * cycle_bonus),
		24, 110)
	_pearling_slots_used = 0
	var plant_biomass: int = 0
	var photo_bm: float = 0.0
	var plant_camera: Camera3D = _get_camera()
	_plant_tick_index += 1
	for p in plants:
		if not is_instance_valid(p):
			continue
		_tick_plant_distance_bucketed(p, dt, plant_camera)
		var bm: int = p.biomass()
		plant_biomass += bm
		# Typed member read (Plant declares _health_smooth) instead of a
		# by-name get() per plant per tick.
		photo_bm += float(bm) * clampf(p._health_smooth, 0.0, 1.0)
	_update_plant_far_batch(plant_camera, dt)
	total_plant_biomass = plant_biomass + int(round(surface_plant_biomass))
	total_photosynthetic_biomass = photo_bm + surface_plant_biomass
	_log_growth_debug(dt)
	# Plant fragments (stem cuttings rooting).
	var frag_i: int = plant_fragments.size() - 1
	while frag_i >= 0:
		var frag: Variant = plant_fragments[frag_i]
		if not is_instance_valid(frag):
			plant_fragments.remove_at(frag_i)
		else:
			frag.tick(dt, self, world_node())
			if not is_instance_valid(frag):
				plant_fragments.remove_at(frag_i)
		frag_i -= 1

	# Coarse root-footprint competition. Rebuild only at the existing 2 Hz
	# ecology cadence, then divide each cell by overlapping active root mass.
	_nutrient_strip_t += dt
	if substrate != null and plant_biomass > 40 and _nutrient_strip_t >= NUTRIENT_STRIP_INTERVAL:
		_nutrient_strip_t = 0.0
		var strip: float = clampf(float(plant_biomass) / 600.0, 0.0, 0.006) \
			* NUTRIENT_STRIP_INTERVAL
		substrate.begin_root_footprint_refresh()
		for p in plants:
			if not is_instance_valid(p) or p.is_epiphyte:
				continue
			var pp: Vector3 = p.global_position
			var root_mass: float = maxf(1.0, float(p._root_count)) \
				* clampf(p._health_smooth, 0.05, 1.0)
			var radius_cells: int = clampi(int(float(p.biomass()) / 24.0), 0, 2)
			substrate.register_root_footprint(
				p.get_instance_id(), pp, radius_cells, root_mass)
		substrate.end_root_footprint_refresh()
		if strip > 0.0:
			for p in plants:
				if not is_instance_valid(p) or p.is_epiphyte:
					continue
				substrate.consume_root_uptake(
					p.get_instance_id(), p.global_position,
					strip * p.nutrient_demand * 0.4)

	_profile_tick_stage("plants")
	# 4. Fish: gather neighbors, tick, collect events.
	var events: Array[Dictionary] = []
	# Pre-collect fry list and baby snails for predator AI.
	var fry_list: Array = []
	for f in fish:
		if f.maturity == Fish.MATURITY_FRY:
			fry_list.append(f)
	var baby_shrimp_list: Array = []
	for s in shrimp:
		if s.maturity == Shrimp.MATURITY_FRY:
			baby_shrimp_list.append(s)
	var baby_snail_list: Array = []
	var snail_n: int = 0
	# Rebuild the shared live-snail list once here; the same-tick overlap pass
	# reuses it instead of re-walking snails_root.
	_live_snails.clear()
	if snails_root != null:
		for c in snails_root.get_children():
			# queue_free is deferred — children freed on the previous tick can
			# still appear here. Filter so predator AI doesn't lock onto a ghost.
			if not is_instance_valid(c):
				continue
			# Fast group check instead of comparing each child's script path.
			if c.is_queued_for_deletion() or not c.is_in_group("snails"):
				continue
			snail_n += 1
			_live_snails.append(c)
			if c.get("is_baby") == true:
				baby_snail_list.append(c)
	snail_count = snail_n

	# Plant spatial grid — refreshed on SimCadence (sessile; fish query via
	# query_plants_in_radius below).

	# Age feed-tap memories. Entries older than FEED_MEMORY_TTL are
	# pruned so the bias fades naturally between feedings.
	if not _feed_memory.is_empty():
		var pruned: bool = false
		for entry in _feed_memory:
			var e: Dictionary = entry
			e["t"] = float(e.get("t", 0.0)) + dt
			if float(e["t"]) >= FEED_MEMORY_TTL:
				pruned = true
		if pruned:
			var keep: Array = []
			for entry in _feed_memory:
				var e2: Dictionary = entry
				if float(e2.get("t", 0.0)) < FEED_MEMORY_TTL:
					keep.append(e2)
			_feed_memory = keep

	_rebuild_algae_grid()
	_rebuild_snail_grid()

	# #2 — p95 frame governor blended with fish-count pressure.
	var fish_n: int = fish.size()
	var count_pressure: float = clampf((float(fish_n) - 48.0) / 24.0, 0.0, 1.0)
	_mind_budget_pressure = clampf(maxf(PerfGovernor.budget_pressure, count_pressure), 0.0, 1.0)
	# #35 — under load, off-frustum brains drop from 5 Hz toward ~3 Hz.
	_off_frustum_hz = 3 if _mind_budget_pressure > 0.55 else 5

	# Flush any remaining time-sliced fish from the prior live frame before
	# starting a new sim tick so no fish is ever dropped or starved.
	if _fish_slice_cursor < _fish_slice_queue.size():
		_drain_fish_slice(true)
	if not _fish_slice_events.is_empty():
		events.append_array(_fish_slice_events)
		_fish_slice_events.clear()

	# Build spatial hash grid from all live (non-dying) fish. One O(N)
	# insert pass replaces the old O(N²) nested neighbor loop.
	_spatial_rebuild_into(_fish_spatial_grid, fish)
	_mind_tick_index += 1
	_profile_tick_stage("fish_setup")
	_MindBoidsBufferScript.capture(fish, _mind_tick_index)
	_MindBoidsComputeScript.run()
	_profile_tick_stage("school_neighbours")
	var motion_cfg: Node = _cfg()
	_MotionFieldScript.sync_tuning(motion_cfg)
	_MotionFieldScript.tick(fish, dt, world)
	_FaunaSpeciesBatchScript.set_active(_FaunaSpeciesBatchScript.should_enable(fish_n))

	_profile_tick_stage("school_fields")
	# Hoist tank-global invariants once per tick so fish.tick() avoids 150-300x
	# redundant chemistry/daylight/has_method() calls.
	cached_daylight = daylight()
	cached_world_parent = get_parent()
	cached_has_stagnant_pocket = cached_world_parent != null and cached_world_parent.has_method("query_stagnant_build_pocket")
	cached_has_build_shade = cached_world_parent != null and cached_world_parent.has_method("build_shade_factor")
	if water_chemistry != null:
		var _c_nh3: float = float(water_chemistry.toxic_ammonia_level()) \
			if water_chemistry.has_method("toxic_ammonia_level") else float(water_chemistry.ammonia)
		var _c_no2: float = float(water_chemistry.nitrite)
		var _c_nh3_s: float = clampf((_c_nh3 - 0.02) / 0.18, 0.0, 1.0)
		cached_no2_stress = clampf((_c_no2 - 0.35) / 0.85, 0.0, 1.0)
		cached_total_chem = maxf(_c_nh3_s, cached_no2_stress * 0.85)
	else:
		cached_no2_stress = 0.0
		cached_total_chem = 0.0
	_tick_invariants_ready = true

	# Off-frustum brain throttle. Flip the phase each tick so off-screen
	# fish whose (instance_id % 2) matches run their brain; the other half
	# skip. Net effect: brain ticks at 5 Hz for entities the player can't
	# see, 10 Hz for what they're looking at. Position integration runs at
	# render rate from each fish's current velocity regardless, so off-
	# screen fish keep drifting and remain coherent when the camera pans
	# back to them.
	#
	# IMPORTANT exception: entities near a tank wall always get their full
	# 10 Hz brain so the wall-avoidance reactions don't lag. Throttling on
	# wall approach was causing fish to visibly embed in surfaces before
	# the brain re-issued a heading-away command. world_bounds carries the
	# tank AABB; a fish within 0.6 m of any edge keeps full brain rate.
	_off_frustum_phase = 1 - _off_frustum_phase
	_shrimp_brain_phase = 1 - _shrimp_brain_phase
	_MindPairCacheScript.begin_tick()
	_MindArousalFieldScript.begin_tick(dt)
	_begin_music_mods_frame()
	if _music_mc_cache != null and _music_mc_cache.has_method("tank_ambient_scalar"):
		var phrase: String = ""
		if _music_mc_cache.has_method("tank_ambient_phrase"):
			phrase = String(_music_mc_cache.tank_ambient_phrase())
		_MotionFieldScript.tick_music_sweep(
			fish,
			float(_music_mc_cache.tank_ambient_scalar("sweep")),
			float(_music_mc_cache.tank_ambient_scalar("beat_phase")),
			phrase,
			float(_music_mc_cache.tank_ambient_scalar("downbeat")) > 0.5)
	_MindDriveSoAScript.integrate_fish(fish, dt, self)
	var cam: Camera3D = _get_camera()
	var have_cam: bool = cam != null
	_begin_music_mods_frame()
	var spark_enabled: bool = FishSparkExpression.enabled()
	MindBrainPool.begin_tick(self)
	var mind_eligible: int = 0
	for _mf in fish:
		if is_instance_valid(_mf) and not _mf._dying:
			mind_eligible += 1
	_MindTickScript.set_eligible_fish(mind_eligible)

	_profile_tick_stage("brain_setup")
	var do_slice: bool = _live_fish_slicing and fish_n >= _LIVE_FISH_SLICE_MIN
	var immediate_budget: int = int(ceil(float(fish_n) / float(_LIVE_FISH_SLICE_FRAMES))) if do_slice else fish_n
	var ticked_now: int = 0
	_fish_slice_queue.clear()
	_fish_slice_cursor = 0
	_fish_slice_per_frame = maxi(1, immediate_budget)
	_fish_slice_dt = dt
	_fish_slice_baby_shrimp = baby_shrimp_list
	for f in fish:
		if not is_instance_valid(f):
			continue
		if f._dying:
			continue
		if do_slice and ticked_now >= immediate_budget and not f.is_guardian \
				and f._cached_glance_strength <= 0.12 and not _entity_near_tank_wall(f.position):
			_fish_slice_queue.append(f)
			continue
		ticked_now += 1
		_step_single_fish(f, dt, fish_n, cam, have_cam, spark_enabled, baby_shrimp_list, events)

	MindBrainPool.flush_tick()
	if not do_slice or _fish_slice_queue.is_empty():
		_MindDriveSoAScript.clear_flags(fish)

	if world != null and world.has_method("set_tank_phi_coherence"):
		world.set_tank_phi_coherence(FishSparkExpression.tank_phi_coherence(fish))

	var arousal_sum: float = 0.0
	var arousal_n: int = 0
	for af in fish:
		if is_instance_valid(af) and not af._dying:
			arousal_sum += af.arousal
			arousal_n += 1
	if arousal_n > 0:
		var mean_arousal: float = arousal_sum / float(arousal_n)
		if _prev_tank_arousal >= 0.0:
			var spike: float = mean_arousal - _prev_tank_arousal
			if spike > 0.11:
				var amb_audio: Node = _ambient_audio()
				if amb_audio != null and amb_audio.has_method("pulse_contagion_harmonic"):
					amb_audio.pulse_contagion_harmonic(spike)
		_prev_tank_arousal = mean_arousal

	_profile_tick_stage("fish")
	# 4b. Shrimp — rebuild grid with shrimp entities.
	_spatial_rebuild(shrimp)

	for s in shrimp:
		if not is_instance_valid(s):
			continue
		# Skip dying shrimp from the brain tick + neighbor lists (matches the
		# fish loop above — corpses shouldn't drive courtship or schooling).
		if s.get("_dying") == true:
			continue
		# Micro-fauna brain at 5 Hz (sim is 10 Hz) — pose lerps in _process (#62).
		if _shrimp_brain_phase == 0:
			continue
		var shrimp_dt: float = dt * 2.0
		# Same off-frustum throttle as fish — shrimp brains do a lot of
		# pheromone-trail and plant-scan work that's wasted when the player
		# can't see them. Same wall-proximity guard so shrimp don't get
		# embedded against a corner with their brain stuck on the wrong
		# pheromone gradient.
		if have_cam and not cam.is_position_in_frustum(s.position):
			if not _entity_near_tank_wall(s.position) \
					and (s.get_instance_id() & 1) != _off_frustum_phase:
				continue
		# Spatial query: radius² = 4.0 (2.0 unit radius for shrimp)
		var sn: Array = _spatial_query(s.position, 4.0, s)
		var ev: Dictionary = s.tick(shrimp_dt, plants, algae, waste, fry_list, baby_snail_list,
			sn, world_bounds)
		if ev.size() > 0:
			ev["actor"] = s
			ev["actor_kind"] = "shrimp"
			events.append(ev)

	# 4c. Soft overlap pass — SimCadence (~0.45 s).

	# 4d. Periodic footprint enforcement — SimCadence (~0.22 s).

	_profile_tick_stage("shrimp")
	_tick_waste_clams_eggs(dt)
	_tick_chemistry_and_algae(dt, plant_biomass)
	_resolve_tick_events(events)

	# Push a tank summary to AIDirector when the LLM is ready for a new
	# intent refresh. The whole call is a single HTTP POST every ~60 s and
	# returns asynchronously; no per-tick latency. Off when AI is disabled
	# or Ollama is unreachable.
	var ai_d: Node = _ai_director()
	if ai_d != null and ai_d.has_method("intent_refresh_due") and ai_d.intent_refresh_due():
		if ai_d.has_method("flush_minute_batch"):
			ai_d.flush_minute_batch(_build_ai_summary())
		else:
			ai_d.push_tank_summary(_build_ai_summary())



func _tick_waste_clams_eggs(dt: float) -> void:
	# 5. Waste — batch physics for drifting detritus (#61), then per-particle logic.
	var sub_top: float = substrate_top_y if substrate != null else 0.0
	_waste_physics_batched = true
	_WastePhysicsBatchScript.integrate(waste, dt, self, sub_top)
	var i: int = waste.size() - 1
	while i >= 0:
		var w: WasteParticle = waste[i]
		w.last_deposit_amount = 0.0
		if w.tick(dt, substrate):
			waste.remove_at(i)
			recycle_waste(w)
		elif w.last_deposit_amount > 0.0:
			_record_trophic_deposited(w.last_deposit_amount)
			if w.meal_chain_id > 0:
				trace_food_web(w.meal_chain_id, FoodWebTraceScript.STAGE_SETTLE_DEPOSIT,
					w.last_deposit_amount, "substrate")
		i -= 1
	_waste_physics_batched = false
	if waste_batch != null:
		waste_batch.flush_blit()
	_mark_waste_grid_stale()

	# 5b. Clams. Filter feeders that pull waste particles within radius.
	# Runs after the waste-decay step so naturally-aging waste is gone
	# before clams scan; what they consume here drains the live pool.
	# Dead clams (energy 0 or age past max) drop a shell-fragment waste
	# inside their own tick before queue_free'ing themselves.
	var dead_clams: Array = []
	for cl in clams:
		if not is_instance_valid(cl):
			dead_clams.append(cl)
			continue
		cl.tick(dt, waste, substrate)
		if not is_instance_valid(cl):
			# tick() called queue_free on death — clear from our list too.
			dead_clams.append(cl)
	for cl in dead_clams:
		clams.erase(cl)

	# 6. Eggs - tick incubation, hatch when ready.
	var hatched: Array[FishEgg] = []
	var non_viable: Array[FishEgg] = []
	# One environmental sample for the whole brood, not a world query per egg.
	var egg_rate: float = FishEgg.development_rate(_tank_warmth_sample(), dissolved_o2) \
		if not eggs.is_empty() else 1.0
	for e in eggs:
		if e.tick(dt, egg_rate):
			if e.viable:
				hatched.append(e)
			else:
				non_viable.append(e)
	for e in hatched:
		_hatch(e)
		eggs.erase(e)
		e.queue_free()
	for e in non_viable:
		eggs.erase(e)
		e.dissolve()
		if not _has_logged_sterile_dissolve:
			_has_logged_sterile_dissolve = true
			log_story_event("Non-viable eggs dissolved — genetic incompatibility")

	_run_evolution_burst(dt)
	_run_ecosystem_diary(dt)

	# 6a. Auto-Respawn Fauna if completely empty (fish, shrimp, snails, etc.)
	var cfg = _cfg()
	if cfg != null and cfg.auto_respawn_fauna:
		if fauna_completely_extinct():
			_extinction_timer += dt
			if _extinction_timer >= 5.0:
				_extinction_timer = 0.0
				var w: Node = world_node()
				if w != null and w.has_method("respawn_extinct_fauna"):
					w.respawn_extinct_fauna()
		else:
			_extinction_timer = 0.0

	# 6b. Auto-feed supplements unmet appetite, subtracting existing meals.
	# The bounded ration scales with the community and stays quiet when sated.
	if cfg != null and cfg.auto_feed_fauna:
		_auto_feed_timer += dt
		if _auto_feed_timer >= 12.0:
			_auto_feed_timer = 0.0
			_drop_automatic_food(_automatic_feed_portion_count())

	# 6b2. Natural food pulse (#50). Skipped during an ammonia spike (don't pile
	# food on a struggling tank) and in saltwater (handled by reef feeding).
	_food_pulse_timer -= dt
	if _food_pulse_timer <= 0.0:
		_food_pulse_timer = rng.randf_range(180.0, 420.0, SimRngScript.STREAM_SPAWN)
		if (water_chemistry == null or water_chemistry.ammonia < 0.4) \
				and not _is_saltwater_tank():
			var wpz: Node = world_node()
			var fy2: float = 5.95
			if wpz != null:
				var wh: Variant = wpz.get("WATER_HEIGHT")
				if wh != null:
					fy2 = float(wh) - 0.3
			var n_pellets: int = rng.randi_range(3, 6, SimRngScript.STREAM_SPAWN)
			for _pi in n_pellets:
				var px: float = 0.0
				var pz: float = 0.0
				if wpz != null and wpz.has_method("sample_xz_in_tank"):
					var xz2: Vector2 = wpz.sample_xz_in_tank(0.4)
					px = xz2.x
					pz = xz2.y
				_spawn_waste(Vector3(px, fy2, pz), 0.4, WasteParticle.KIND_FOOD)
			log_story_event("Something drifts in at the surface — a brief feeding frenzy.")

	_profile_tick_stage("broods_food")

func _tick_chemistry_and_algae(dt: float, plant_biomass: int) -> void:
	# 6c. Algae bloom dynamics.
	#
	# Real planted tanks cycle: nutrients spike from over-feeding or new
	# substrate → algae bloom → green water → plants outcompete and
	# nutrients drop → bloom crashes → balance returns. We model this as
	# a continuous `bloom_pressure` (0..1) instead of a binary flag so:
	#   - spawn rate ramps gradually (no on/off pop-in)
	#   - cap rises during high pressure (a real bloom can carpet a tank)
	#   - water tint can lerp toward green proportionally
	#   - crash phase (high biomass, low nutrients) accelerates die-off
	# `bloom_intensity` is published on sim so world.gd's _process can
	# tint the water material to match.
	var n_total: float = 0.0
	if substrate != null:
		n_total = substrate.total_above_baseline()
	# plant_biomass + photo_bm already accumulated during the plant tick loop.
	# Refresh snail-predator count for snail.gd's rebound logic. Cheap
	# (iterating fish is already done elsewhere; here we just count flags).
	var sp_count: int = 0
	for f in fish:
		if not is_instance_valid(f):
			continue
		if f.get("snail_predator"):
			sp_count += 1
	snail_predator_count = sp_count

	# Carrying-capacity overshoot stress. The cap is plant-biomass-driven
	# (more plants → bigger sustainable population). Every fish over the
	# cap accumulates background stress at a rate proportional to how far
	# the population sits past it. Since the existing breed branch
	# already requires `stress < 0.4`, this throttles reproduction
	# automatically once the tank is over-stocked — without imposing a
	# hard population cap that would feel arbitrary.
	var stocking_ratio: float = fish_stocking_ratio()
	if stocking_ratio > 1.0:
		var overshoot: float = clampf(stocking_ratio - 1.0, 0.0, 1.5)
		for f in fish:
			if not is_instance_valid(f):
				continue
			if f.get("_dying") == true:
				continue
			# Adults feel the squeeze first; fry get a discount so they
			# can grow up before the population pressure pushes them
			# out. Senescent fish basically don't care.
			var mat_v: Variant = f.get("maturity")
			var maturity_w: float = 0.4
			if mat_v != null:
				if int(mat_v) == Fish.MATURITY_ADULT:
					maturity_w = 1.0
				elif int(mat_v) == Fish.MATURITY_JUVENILE:
					maturity_w = 0.65
			f.stress = clampf(float(f.stress) + overshoot * 0.006 * maturity_w, 0.0, 1.0)

	# Nutrient pressure: 0 at <=2.0 N, 1.0 at >=8.0 N; blend nitrate from N-cycle.
	var n_pressure: float = clampf((n_total - 2.0) / 6.0, 0.0, 1.0)
	var nitrate_p: float = clampf(water_chemistry.nitrate / 1.5, 0.0, 1.0)
	n_pressure = clampf(n_pressure * 0.65 + nitrate_p * 0.35, 0.0, 1.0)
	# Plant-shortage pressure: 0 when biomass >=450 (mature planted tank),
	# 1.0 when biomass <=150 (sparse / cycling tank).
	var plant_shortage: float = clampf((450.0 - float(plant_biomass)) / 300.0, 0.0, 1.0)
	var w_shade: Node = world_node()
	# floater_coverage() walks every floater; nothing in this section adds or
	# removes floaters, so read it once for the bloom, spawn and kind checks.
	var has_shade_cov: bool = w_shade != null and w_shade.has_method("floater_coverage")
	var shade_cov: float = float(w_shade.floater_coverage()) if has_shade_cov else 0.0
	# Combined bloom pressure. Multiplicative: needs BOTH high nutrients AND
	# low plant biomass to bloom. Floaters and snails suppress runaway blooms.
	var bloom_pressure: float = n_pressure * plant_shortage
	if has_shade_cov:
		bloom_pressure *= 1.0 - shade_cov * 0.45
	# Grazer cascade (#49): snails, shrimp, and herbivorous fish all crop algae,
	# so adding or removing a grazer guild visibly shifts the bloom — a trophic
	# cascade the player can watch.
	var grazers: float = float(snail_count) + float(shrimp.size()) * 0.5
	bloom_pressure *= 1.0 - clampf(grazers / 24.0, 0.0, 0.42)
	# Plant-health allelopathy (#46): healthy, actively-growing plants release
	# allelochemicals + outcompete algae for nutrients. Suppression tracks plant
	# HEALTH, not just biomass — a melting planting stops fighting algae and the
	# tank greens up.
	if total_plant_biomass > 0:
		var health_ratio: float = clampf(
			total_photosynthetic_biomass / float(total_plant_biomass), 0.0, 1.0)
		bloom_pressure *= 1.0 - health_ratio * 0.30
	# Eco-Complete algae risk (#17): its very rich volcanic substrate runs a
	# higher early bloom floor that tapers over the first ~2 weeks as plants
	# and bacteria take over — matching the "algae risk" warning on the profile.
	var cfg_b: Node = _cfg()
	if cfg_b != null and String(cfg_b.substrate_type) == "eco_complete":
		var young: float = clampf(1.0 - sim_day() / 14.0, 0.0, 1.0)
		bloom_pressure = maxf(bloom_pressure, 0.20 * young)
	bloom_intensity = lerpf(bloom_intensity, bloom_pressure, clampf(dt * 0.25, 0.0, 1.0))
	var waste_nh3: float = float(waste.size()) * 0.0004
	# Walstad coupling: substrate organics mineralize into ammonia. A clean
	# substrate (near baseline) contributes nothing; a mulm-loaded substrate
	# leaks NH3 the way a real tank does when poop and detritus accumulate
	# faster than soil bacteria can process them. This closes the soil →
	# ammonia → bacteria → nitrate → plant loop that makes Walstad tanks
	# work without a filter.
	#
	# The 0.0001/excess-unit coefficient is calibrated so a clean tank
	# (~0 excess) adds nothing, a normal stocked tank (~6 excess) adds
	# ~0.0006 NH3/sec (a tap drip), and an overfed/over-stocked tank
	# (~40 excess) climbs to ~0.004/sec — visible as an ammonia spike.
	var substrate_nh3: float = 0.0
	if substrate != null:
		substrate_nh3 = substrate.total_above_baseline() * 0.0001
	# Fresh-soil ammonia leach (#20): a brand-new fertile substrate off-gasses
	# ammonia on its own for the first days (the authentic new-aquasoil bump),
	# fading as the soil settles. Only fertile substrates do this.
	if substrate != null:
		var leak_frac: float = float(substrate.reservoir_leak_override)
		if leak_frac < 0.0:
			leak_frac = 0.00015
		var soil_young: float = clampf(1.0 - sim_day() / 6.0, 0.0, 1.0)
		substrate_nh3 += soil_young * leak_frac * 14.0
	var pore_no3: float = 0.0
	if substrate != null and substrate.has_method("pore_water_nitrate_leak"):
		pore_no3 = substrate.pore_water_nitrate_leak()
	water_chemistry.tick(dt, self, world_node(), plant_biomass,
		waste_nh3 + substrate_nh3, pore_no3, _is_saltwater_tank())
	_apply_chemistry_stress_relief_immediate()
	_refresh_tank_vitals(bloom_pressure, n_total, plant_biomass)
	var bloom_favor: bool = bloom_pressure > 0.35  # for algae.tick's pressure-curve

	# Soft crowding: dense algae patches spawn less often instead of hitting
	# a hard population ceiling.
	var algae_capacity: float = 80.0
	if w_shade != null and w_shade.has_method("algae_carrying_capacity"):
		algae_capacity = float(w_shade.algae_carrying_capacity())
	var algae_crowding: float = clampf(float(algae.size()) / algae_capacity, 0.0, 1.0)
	# Algae floor: always keep at least 3 clusters drifting so the cory /
	# algae_grazer food chain has something to graze even in a "clean"
	# tank. Without this baseline, the moment algae crashes the grazers
	# starve and the food web stalls.
	const ALGAE_FLOOR: int = 3
	var below_floor: bool = algae.size() < ALGAE_FLOOR

	# Spawn-rate ramps from 5% (baseline trickle) up to ~45% per-tick when
	# the bloom is full. Plus a force-spawn when we're below the floor.
	var spawn_chance: float = 0.05 + bloom_pressure * 0.40
	# Surface floating plants shade the water column and soak up the same
	# nutrients algae want, so a duckweed mat strongly suppresses algae blooms
	# (the real Walstad "float plants to beat algae" trick).
	if has_shade_cov:
		spawn_chance *= (1.0 - shade_cov * 0.7)
	spawn_chance *= (1.0 - algae_crowding * 0.88)
	# Algae are photosynthetic: new clumps follow the light the plants get, so
	# the bloom builds through the photoperiod and stalls at night or with the
	# lamp off (it used to spawn at the same rate in the dark).
	spawn_chance *= lerpf(0.12, 1.0, clampf(irradiance(), 0.0, 1.0))
	var sp_rng: RandomNumberGenerator = rng.stream(SimRngScript.STREAM_SPAWN)
	if (below_floor or sp_rng.randf() < spawn_chance) and algae_root != null:
		var a := Algae.new()
		algae_root.add_child(a)
		# Pick which niche this clump occupies, biased by tank state:
		#   SURFACE scum thrives where the surface gets bright light and
		#     few floaters are blocking it.
		#   HAIR algae prefers hardscape and high-flow zones.
		#   GSA appears on the glass walls under bright light.
		#   CLUSTER is the default substrate biofilm clump.
		var w := world_node()
		var floater_cov: float = shade_cov if has_shade_cov else 0.0
		var kind: int = Algae.AlgaeKind.CLUSTER
		var pick_kind: float = sp_rng.randf()
		# Young-tank diatom phase (#52): a brand-new tank reliably runs a brown
		# diatom film for the first few days that fades as plants + bacteria
		# establish — the universal new-tank experience.
		if sim_day() < 5.0 and pick_kind < 0.5:
			kind = Algae.AlgaeKind.DIATOM
		# Strong bloom + clear surface → scum thrives at the air-water film.
		elif pick_kind < 0.18 and floater_cov < 0.35:
			kind = Algae.AlgaeKind.SURFACE
		elif pick_kind < 0.35:
			kind = Algae.AlgaeKind.HAIR
		elif pick_kind < 0.58 and plant_biomass < 320:
			# GSA shows up in sparse / cycling tanks where plants aren't
			# outcompeting it yet — slightly more common on neglected glass.
			kind = Algae.AlgaeKind.GSA
		elif pick_kind < 0.68 and bloom_pressure > 0.32:
			# Green dust algae — micro fuzz on interior glass when nutrients
			# run ahead of plant uptake (visible neglect on the walls).
			kind = Algae.AlgaeKind.GDA
		elif pick_kind < 0.72 and filter_intake_pos != Vector3.ZERO \
				and bloom_pressure > 0.25:
			# Black beard algae colonizes high-flow filter outlets.
			kind = Algae.AlgaeKind.BBA
		# Spawn position depends on kind. CLUSTER uses the tank-aware
		# sampler; SURFACE picks the same XZ but pinned to the waterline;
		# HAIR picks a hardscape anchor; GSA pins to a glass wall.
		var spawn_x: float = 0.0
		var spawn_z: float = 0.0
		if w != null and w.has_method("sample_xz_in_tank"):
			var xz: Vector2 = w.sample_xz_in_tank(0.5)
			spawn_x = xz.x
			spawn_z = xz.y
		var apos := Vector3(spawn_x, substrate_top_y + sp_rng.randf_range(0.3, 1.2), spawn_z)
		match kind:
			Algae.AlgaeKind.SURFACE:
				# Pin to the local water-column surface so cylindrical /
				# sphere tanks still place scum at the air-water film.
				var surf_y: float = SimGate.column_surface_y(w, spawn_x, spawn_z, substrate_top_y + 6.0)
				apos = Vector3(spawn_x, surf_y - 0.05, spawn_z)
			Algae.AlgaeKind.HAIR:
				# Try to anchor near a piece of hardscape; otherwise fall
				# back to a low column position. _rock_voxels live on
				# world.gd; we look it up dynamically since SimDriver
				# doesn't normally touch hardscape internals.
				if w != null:
					var rocks_v: Variant = w.get("_rock_voxels")
					var drift_v: Variant = w.get("_driftwood_voxels")
					var anchors: Array = []
					if rocks_v is Array:
						for rv in (rocks_v as Array):
							if rv != null and is_instance_valid(rv):
								anchors.append(rv)
					if drift_v is Array:
						for dv in (drift_v as Array):
							if dv != null and is_instance_valid(dv):
								anchors.append(dv)
					if not anchors.is_empty():
						var host: MeshInstance3D = anchors[sp_rng.randi() % anchors.size()]
						apos = host.global_position + Vector3(
							sp_rng.randf_range(-0.18, 0.18),
							sp_rng.randf_range(0.18, 0.45),
							sp_rng.randf_range(-0.18, 0.18))
				if w != null:
					apos.y = clampf(apos.y, substrate_top_y + 0.1,
						SimGate.column_surface_y(w, apos.x, apos.z, substrate_top_y + 6.0) - 0.1)
			Algae.AlgaeKind.GSA, Algae.AlgaeKind.GDA:
				# Pin to the nearest glass wall. We pick a side at random
				# and snap X or Z to the tank wall half-extent.
				var tc: Node = _cfg()
				var half_w: float = 6.0
				var half_d: float = 4.5
				if tc != null:
					var hwv: Variant = tc.get("tank_half_w")
					var hdv: Variant = tc.get("tank_half_d")
					if hwv != null:
						half_w = float(hwv)
					if hdv != null:
						half_d = float(hdv)
				var side: int = sp_rng.randi() % 4
				var y_lo: float = 0.5 if kind == Algae.AlgaeKind.GSA else 0.35
				var y_hi: float = 4.2 if kind == Algae.AlgaeKind.GSA else 5.6
				if side == 0:
					apos = Vector3(half_w - 0.08,
						substrate_top_y + sp_rng.randf_range(y_lo, y_hi),
						sp_rng.randf_range(-half_d * 0.7, half_d * 0.7))
				elif side == 1:
					apos = Vector3(-(half_w - 0.08),
						substrate_top_y + sp_rng.randf_range(y_lo, y_hi),
						sp_rng.randf_range(-half_d * 0.7, half_d * 0.7))
				elif side == 2:
					apos = Vector3(sp_rng.randf_range(-half_w * 0.7, half_w * 0.7),
						substrate_top_y + sp_rng.randf_range(y_lo, y_hi),
						half_d - 0.08)
				else:
					apos = Vector3(sp_rng.randf_range(-half_w * 0.7, half_w * 0.7),
						substrate_top_y + sp_rng.randf_range(y_lo, y_hi),
						-(half_d - 0.08))
			Algae.AlgaeKind.BBA:
				if filter_intake_pos != Vector3.ZERO:
					apos = filter_intake_pos + Vector3(
						sp_rng.randf_range(-0.14, 0.14),
						sp_rng.randf_range(0.04, 0.38),
						sp_rng.randf_range(-0.14, 0.14))
				else:
					apos.y = substrate_top_y + sp_rng.randf_range(0.2, 0.8)
			_:
				if w != null:
					apos.y = SimGate.column_surface_y(w, spawn_x, spawn_z, substrate_top_y) + sp_rng.randf_range(0.3, 1.2)
		apos = SimGate.clamp_xyz_in_tank(w, apos, 0.35)
		a.global_position = apos
		var palette: Array[Color] = [
			Color8(120, 165, 60),
			Color8(95, 145, 70),
			Color8(140, 180, 80),
		]
		# Surface scum has the pale yellow-green of dust biofilm; GSA
		# reads as dark green dots; hair is brighter; cluster stays the
		# normal palette pick.
		var col: Color = palette[sp_rng.randi() % palette.size()]
		match kind:
			Algae.AlgaeKind.SURFACE:
				col = Color8(180, 200, 110)
			Algae.AlgaeKind.GSA:
				col = Color8(60, 105, 50)
			Algae.AlgaeKind.HAIR:
				col = Color8(125, 175, 80)
			Algae.AlgaeKind.GDA:
				col = Color8(145, 195, 95)
			Algae.AlgaeKind.BBA:
				col = Color8(28, 30, 26)  # near-black dark filaments
			Algae.AlgaeKind.DIATOM:
				col = Color8(165, 142, 92)  # tan brown
			Algae.AlgaeKind.CYANO:
				col = Color8(62, 142, 132)  # distinctive blue-green
		a.init(col, kind)
		algae.append(a)
		# Cyano bloom is the smelly-water signal real keepers know — log a
		# one-time story event the first time it appears this session so the
		# player knows what they're looking at.
		if kind == Algae.AlgaeKind.CYANO and not _logged_first_cyano:
			_logged_first_cyano = true
			log_story_event(
				"Blue-green algae (cyanobacteria) has appeared — smells musky and signals nutrient imbalance. Increase aeration, dose less.")
	# Tick existing algae. Crash phase: when plants are healthy (biomass
	# high) AND nutrients have dropped (n_total low), algae die faster.
	# This is the visible "plants outcompete the bloom" payoff that closes
	# the cycle — without it the bloom would just plateau.
	var crash: bool = plant_biomass > 360 and n_total < 4.0
	var ai: int = algae.size() - 1
	while ai >= 0:
		var a: Algae = algae[ai]
		if not is_instance_valid(a):
			algae.remove_at(ai)
			ai -= 1
			continue
		if a.tick(dt, bloom_favor) or (crash and randf() < dt * 0.12):
			algae.remove_at(ai)
			# A dead clump sloughs off as litter: its nutrients go back to the
			# soil instead of vanishing (only grazed algae used to recycle).
			if a.voxel_count() > 0:
				_spawn_waste(a.global_position, 0.04, WasteParticle.KIND_PLANT)
			a.queue_free()
		ai -= 1

	_profile_tick_stage("chemistry_algae")

func _resolve_tick_events(events: Array[Dictionary]) -> void:
	# 7. Resolve events from fish + shrimp.
	#
	# Targets that get consumed (waste particles, prey, snails, algae) are
	# tracked in a per-tick `consumed` set so two actors racing the same target
	# in the same tick don't both try to erase + queue_free it. Before the set
	# was added, the second consumer would re-call queue_free on an already-
	# freed node (Godot warns / can crash) and double-credit the food value.
	var consumed: Dictionary = {}
	for ev in events:
		var actor: Node3D = ev.get("actor", null)
		var actor_kind: String = ev.get("actor_kind", "fish")
		if actor == null or not is_instance_valid(actor):
			continue

		# Waste emission - kind depends on who pooped.
		if ev.has("waste_at"):
			var kind_const: int = WasteParticle.KIND_FISH
			if actor_kind == "shrimp":
				kind_const = WasteParticle.KIND_SHRIMP
			_spawn_waste(ev["waste_at"], ev.get("waste_amount", 0.2), kind_const)

		# Fish breeding -> eggs.
		if ev.has("lay_egg_with"):
			var partner_f: Fish = ev["lay_egg_with"]
			if is_instance_valid(partner_f):
				_lay_eggs(actor as Fish, partner_f)

		# Fish release livebearer fry (after gestation period).
		if ev.has("release_livebearer_fry"):
			var brood_genome: Dictionary = ev["release_livebearer_fry"]
			if brood_genome.size() > 0:
				_release_livebearer_fry(actor as Fish, brood_genome)

		# Mouthbrooder release — same shape as livebearer release but the
		# event also carries the cached clutch size so a mature brood
		# spawns intact even if the mother's hunger/stress changed mid-incubation.
		if ev.has("release_brooded_fry"):
			var brood_pack: Dictionary = ev["release_brooded_fry"]
			var bg: Dictionary = brood_pack.get("genome", {})
			if bg.size() > 0:
				_release_brooded_fry(actor as Fish, bg, int(brood_pack.get("count", 2)))

		# Shrimp release fry (after gravidity period). Genome was pre-computed
		# at fertilization time and stashed on the female; we just spawn the
		# babies now using it.
		if ev.has("release_fry"):
			var brood_genome: Dictionary = ev["release_fry"]
			if brood_genome.size() > 0:
				_release_shrimp_brood(actor as Shrimp, brood_genome)

		# Consume a waste particle (food). The eater absorbs most of the value,
		# but excretes a smaller metabolic waste at its own position. This
		# keeps the nutrient cycle closing - half-life waste descends until
		# the leftover falls below 0.04 and is lost as background heat.
		if ev.has("eat_waste"):
			var w: WasteParticle = ev["eat_waste"]
			if is_instance_valid(w) and not consumed.has(w):
				consumed[w] = true
				if actor is Shrimp:
					(actor as Shrimp).finish_detritus_meal()
					var dust_host: Node = world_node()
					if dust_host != null and dust_host.has_method("spawn_substrate_dust"):
						dust_host.spawn_substrate_dust(actor.global_position)
				_play_ambient_event("eat", -1.0, _node_species(actor), actor.position)
				var consumed_nv: float = w.nutrient_value
				var chain_id: int = w.meal_chain_id
				var leftover: float = consumed_nv * 0.4
				var heat_loss: float = 0.0
				if leftover <= 0.04:
					heat_loss = leftover
					leftover = 0.0
				_record_trophic_consumed(consumed_nv, heat_loss if heat_loss > 0.0 else leftover)
				if chain_id > 0:
					trace_food_web(chain_id, FoodWebTraceScript.STAGE_CONSUME,
						consumed_nv, _node_species(actor))
					trace_food_web(chain_id, FoodWebTraceScript.STAGE_ABSORB,
						consumed_nv - leftover - heat_loss, "eater")
					if heat_loss > 0.0:
						trace_food_web(chain_id, FoodWebTraceScript.STAGE_DOCUMENTED_LOSS,
							heat_loss, "metabolic_heat")
				if w.kind == WasteParticle.KIND_FOOD:
					var world_n: Node = world_node()
					if world_n != null and world_n.has_method("spawn_food_crumbs"):
						world_n.spawn_food_crumbs(w.global_position)
				waste.erase(w)
				recycle_waste(w)
				_mark_waste_grid_stale()
				if leftover > 0.04:
					var new_kind: int = WasteParticle.KIND_FISH
					if actor_kind == "shrimp":
						new_kind = WasteParticle.KIND_SHRIMP
					if chain_id > 0:
						trace_food_web(chain_id, FoodWebTraceScript.STAGE_METABOLIC_WASTE,
							leftover, "excrete")
					_spawn_waste(actor.global_position + Vector3(0, -0.1, 0),
						leftover, new_kind, WasteParticle.FOOD_SUB_PELLET, chain_id)
				# Detritivore → biofilm feedback (see snail.gd for the
				# matching call). The fragment the eater drops back into
				# the substrate AND the act of breaking the particle both
				# feed soil bacteria, speeding the N-cycle.
				var w_bio: Node = world_node()
				if w_bio != null and w_bio.has_method("boost_biofilm"):
					w_bio.boost_biofilm(consumed_nv)
				if actor is Fish or actor is Shrimp:
					FishSparkBehavior.pulse_feed_contagion_at(
						self, actor.global_position, actor, 0.62)

		# Predation - remove the prey.
		if ev.has("kill_prey"):
			var prey: Node = ev["kill_prey"]
			if is_instance_valid(prey) and not consumed.has(prey):
				consumed[prey] = true
				if prey is Fish or prey is Shrimp:
					_play_ambient_death(prey, "predation")
				else:
					_play_ambient_event("eat", -1.0, _node_species(actor), actor.position)
				ColonyMind.note_predation(self, actor, prey)
				TankChronicle.note_predation(self, actor, prey)
				# Visual flash at the bite — short bright burst at the
				# prey's last position. The audio event covers the beat;
				# the flash covers the eye. Spawned BEFORE queue_free
				# so we can read prey.global_position safely.
				var prey_pos: Vector3 = (prey as Node3D).global_position
				var w_node: Node = world_node()
				if w_node != null:
					var av := w_node.get_node_or_null("AquariumVisuals")
					if av != null and av.has_method("spawn_predation_flash"):
						av.call("spawn_predation_flash", prey_pos)
				# Surface-disturbance ripple if the strike happened near
				# the waterline. World caps via spawn_burst_ripple's own
				# tween lifespan, no extra throttle needed.
				if w_node != null and w_node.has_method("spawn_burst_ripple"):
					# Try to find the water surface height — most tanks
					# expose WATER_HEIGHT via the world script. Fall back
					# to a generous threshold otherwise.
					var water_y_v: Variant = w_node.get("WATER_HEIGHT")
					var water_y: float = 6.5 if water_y_v == null else float(water_y_v)
					if prey_pos.y > water_y - 1.2:
						w_node.call("spawn_burst_ripple", prey_pos, 1.3)
				if prey is Fish:
					fish.erase(prey)
				elif prey is Shrimp:
					shrimp.erase(prey)
				# baby snail is a Node3D under snails_root - no explicit array
				prey.queue_free()

		# Specialist predation - loach + puffer cropping baby snails. Same
		# free-the-node path as kill_prey but emitted by the tier 1.9
		# specialist diet code in fish.gd. We treat the snail's voxel body
		# as biomass returning to the substrate - drop a small waste particle
		# at the snail's last position so the loop closes.
		if ev.has("kill_snail"):
			var snail: Node = ev["kill_snail"]
			if is_instance_valid(snail) and not consumed.has(snail):
				consumed[snail] = true
				_play_ambient_event("eat", -1.0, _node_species(actor), actor.position)
				_spawn_waste(snail.global_position, 0.18, WasteParticle.KIND_FISH)
				ColonyMind.note_predation(self, actor, snail)
				snail.queue_free()

		# Specialist grazing - corydoras / algae_grazer cropping algae clusters.
		# Algae shrink (or get removed entirely) when consumed; drop a tiny
		# waste particle so the consumed nutrients re-enter the substrate.
		if ev.has("eat_algae"):
			var alga = ev["eat_algae"]
			if is_instance_valid(alga) and not consumed.has(alga):
				_play_ambient_event("eat", -1.0, _node_species(actor), actor.position)
				if alga.has_method("register_grazing"):
					alga.register_grazing(0.42)
				var removed: bool = true
				if alga.has_method("nibble") and alga.has_method("biomass") \
						and int(alga.biomass()) > 1:
					alga.nibble(1)
					if int(alga.biomass()) > 0:
						removed = false
				if removed:
					consumed[alga] = true
					algae.erase(alga)
					_spawn_waste(alga.global_position, 0.08, WasteParticle.KIND_FISH)
					alga.queue_free()

		if ev.get("die", false):
			if not consumed.has(actor):
				consumed[actor] = true
				# Infer the cause so the death note can bend (old age resolves,
				# starvation goes dim). Predation deaths come through kill_prey.
				var death_cause: String = ""
				if actor.get("age") != null and actor.get("max_age_s") != null \
						and float(actor.max_age_s) > 0.0 \
						and float(actor.age) >= float(actor.max_age_s):
					death_cause = "age"
				elif actor.get("hunger") != null and float(actor.hunger) > 0.8:
					death_cause = "starvation"
				_play_ambient_death(actor, death_cause)
				if actor_kind == "fish" and actor is Fish:
					_schedule_witnessed_death(actor as Fish)
				if actor_kind == "fish" and actor.get("id") != null \
						and favorite_ids.has(String(actor.id)):
					var hush_audio: Node = _ambient_audio()
					if hush_audio != null and hush_audio.has_method("pulse_favourite_death_hush"):
						hush_audio.pulse_favourite_death_hush()
				# Death ritual + mourning hook. For named fish we record a
				# mourning event so schoolmates visibly slow down for ~60s,
				# and we log a personalized epitaph using their lifetime
				# bio numbers — the player sees Mira's death as a sentence
				# about Mira, not a generic "a tetra died" line. Generic
				# message still fires on the very first unnamed death so
				# tutorials / first-launch tanks still get a marker line.
				if actor_kind == "fish" and actor.get("fish_name") != null \
						and String(actor.fish_name) != "":
					var species_id: String = String(actor.species) if actor.get("species") != null else ""
					# Weighted mourning (#90): favorited / long-lived individuals
					# leave a deeper, wider ripple through the tank.
					var mourn_w: float = 1.0
					var is_fav_death: bool = actor.get("id") != null \
							and favorite_ids.has(String(actor.id))
					if is_fav_death:
						mourn_w += 0.9
					if actor.get("age") != null and actor.get("max_age_s") != null \
							and float(actor.max_age_s) > 0.0 \
							and float(actor.age) / float(actor.max_age_s) > 0.9:
						mourn_w += 0.4
					if actor is Fish:
						mourn_w *= FishContinuity.on_death_weight(actor as Fish)
					_record_mourning(species_id, actor.position, mourn_w)
					var epitaph: String = _epitaph_for_fish(actor)
					if epitaph != "":
						log_story_event(epitaph)
					if actor is Fish:
						var ff: Fish = actor
						const MindSoulPass3 = preload("res://scripts/mind_soul_pass3.gd")
						for other in fish:
							if is_instance_valid(other) and other is Fish and other != ff:
								MindSoulPass3.on_witness_death(other as Fish, ff, self)
						MindSoulPass3.on_fish_death_legacy(ff, fish)
						var g_ob: Fish = _find_guardian_fish()
						if g_ob != null and is_instance_valid(g_ob) and not ff.is_guardian \
								and float(_guardian_arc.get("speak_cd", 0.0)) <= 0.0:
							_guardian_arc["_deceased_name"] = ff.fish_name
							var ob_ctx: Dictionary = MakeItThere.build_obituary_context(ff, self)
							_speak_guardian(g_ob, "obituary", "", ob_ctx)
							_guardian_arc.erase("_deceased_name")
						MakeItThere.note_loss(self, _guardian_arc)
						MakeItThere.try_coincidence_death(self, day_phase)
						if not _logged_first_death:
							MakeItThere.try_song_moment(self, _guardian_arc, "first_death")
						if ff.fish_journal.size() > 0 or ff.salient_memories.size() > 0:
							_fish_legacies.append({
								"id": String(ff.id),
								"name": ff.fish_name,
								"species": String(ff.species),
								"journal": ff.fish_journal.duplicate(true),
								"story": FishJournal.life_story_from_salient(ff),
								"sim_day": sim_day_label(),
							})
							while _fish_legacies.size() > 24:
								_fish_legacies.pop_front()
						# Visible marker at the death point — re-uses the
						# existing burst ripple shader for a clean
						# "something happened here" pulse.
						var w_node: Node = world_node()
						if w_node != null and w_node.has_method("spawn_burst_ripple"):
							w_node.spawn_burst_ripple(actor.position)
				if actor.has_method("start_dying"):
					if actor is Fish and actor.is_guardian:
						_guardian_predecessor_name = actor.fish_name if actor.fish_name != "" else "the Guardian"
						_guardian_predecessor_bio = String(actor.character_bio)
						_guardian_predecessor_journal = _guardian_journal.duplicate(true)
						var pred_mind: Dictionary = GuardianMind.ensure_mind(_guardian_arc)
						_guardian_predecessor_moniker = String(pred_mind.get("player_moniker", ""))
						_guardian_predecessor_memories = pred_mind.get("memories_of_you",
								PackedStringArray()) as PackedStringArray
						_guardian_predecessor_legend = GuardianMind.note_legend(
								_guardian_arc,
								_guardian_predecessor_name,
								tank_age_s,
								int(pred_mind.get("generations_witnessed", 0)))
						_speak_guardian(actor, "finale", "lost")
						_journal_append("%s is gone — the tank feels quieter." % _guardian_predecessor_name,
								"lost", "", "event")
						GuardianMind.apply_personality_drift(_guardian_arc, "predecessor_lost")
						_guardian_id = ""
						actor.is_guardian = false
						call_deferred("_ensure_guardian")
					actor.start_dying()
					var who: String = String(actor.get("fish_name")) if actor.get("fish_name") != null else ""
					log_story_event(_Moments.farewell_line(who))
				else:
					# Fallback for entities without a death animation (snails,
					# etc.) — old behavior: spawn waste + free immediately.
					var k: int = WasteParticle.KIND_FISH if actor_kind == "fish" else WasteParticle.KIND_SHRIMP
					_spawn_waste(actor.position, 0.4 if actor_kind == "fish" else 0.25, k)
					actor.queue_free()
				if not _logged_first_death:
					_logged_first_death = true
					var species_name: String = "creature"
					if actor.has_method("get") and actor.get("species") != null:
						species_name = String(actor.species)
					log_story_event("First natural death — a %s reached the end of its lifespan." % species_name)



# Home-screen widget snapshot. A flat JSON file at user://widget_state.json
# that an Android AppWidgetProvider plugin can read on each widget refresh.
# Resolves to /data/data/<package>/files/widget_state.json on Android, which
# is readable by the widget code since it runs in the same UID as the game.
# We rewrite every WIDGET_EXPORT_INTERVAL_S to keep the IO load trivial
# (every 30 sim seconds = ~6 KB/min worst case).
const WIDGET_EXPORT_INTERVAL_S: float = 30.0
const WIDGET_EXPORT_PATH: String = "user://widget_state.json"
var _widget_export_timer: float = 0.0


func _export_widget_state() -> void:
	# Only do this on mobile — desktop users don't have a home-screen widget,
	# and the periodic write would just spin the disk for nothing.
	if not (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		return
	var nh3: float = water_chemistry.ammonia if water_chemistry != null else 0.0
	var no3: float = water_chemistry.nitrate if water_chemistry != null else 0.0
	var phase_int: int = water_chemistry.cycle_phase if water_chemistry != null else 0
	var phase_label: String = WaterChemistry.phase_label(phase_int) if water_chemistry != null else ""
	# Last named birth: scan named fish for the youngest one as a proxy.
	var last_birth_name: String = ""
	var youngest_age: float = 99999.0
	for f in fish:
		if not is_instance_valid(f):
			continue
		var nm: String = String(f.get("fish_name") if f.get("fish_name") != null else "")
		if nm == "":
			continue
		var a: float = float(f.get("age") if f.get("age") != null else 99999.0)
		if a < youngest_age:
			youngest_age = a
			last_birth_name = nm
	var state: Dictionary = {
		"schema": 1,
		"updated_unix": int(Time.get_unix_time_from_system()),
		"fish_count": fish.size(),
		"shrimp_count": shrimp.size(),
		"snail_count": snail_count,
		"plant_count": plants.size(),
		"plant_biomass": total_plant_biomass,
		"o2_pct": int(clampf(dissolved_o2 / 1.2, 0.0, 1.0) * 100),
		"ammonia_ppm": "%.2f" % nh3,
		"nitrate_ppm": "%.2f" % no3,
		"cycle_phase": phase_label,
		"is_daylight": daylight() > 0.5,
		"bloom_intensity": "%.2f" % bloom_intensity,
		"last_named_fish": last_birth_name,
	}
	var tmp: String = WIDGET_EXPORT_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("[SimDriver] widget export open failed: err %d" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(state))
	f.close()
	var err: Error = DirAccess.rename_absolute(tmp, WIDGET_EXPORT_PATH)
	if err != OK:
		push_warning("[SimDriver] widget export rename failed: err %d" % err)


# Build the compact JSON-able summary handed to AIDirector. Kept under
# ~2 KB so a 3B-parameter model can produce a sub-second response. We
# pick up to 6 named fish (highest age * boldness so the most "characterful"
# ones are featured) and one-line aggregate stats.
func _build_ai_summary() -> Dictionary:
	var named: Array = []
	for f in fish:
		if not is_instance_valid(f):
			continue
		if String(f.get("fish_name") if f.get("fish_name") != null else "") == "":
			continue
		var personality_v: Variant = f.get("personality")
		var bold_p: float = 0.5
		if personality_v is Dictionary:
			bold_p = float((personality_v as Dictionary).get("boldness", 0.5))
		named.append({
			"fish": f,
			"score": float(f.age) * (0.5 + bold_p),
		})
	named.sort_custom(func(a: Dictionary, b: Dictionary):
		return float(a["score"]) > float(b["score"]))
	var max_named: int = mini(6, named.size())
	var named_out: Array = []
	for i in range(max_named):
		var f: Node = named[i]["fish"]
		var personality_v: Variant = f.get("personality")
		var traits_s: String = ""
		if personality_v is Dictionary:
			var pd: Dictionary = personality_v
			var top: String = "average"
			var top_val: float = 0.6
			for k in pd.keys():
				if float(pd[k]) > top_val:
					top_val = float(pd[k]); top = String(k)
			traits_s = top
		named_out.append({
			"id": String(f.get("id") if f.get("id") != null else ""),
			"name": String(f.get("fish_name") if f.get("fish_name") != null else ""),
			"trait": traits_s,
			"hunger": int(clampf(float(f.get("hunger") if f.get("hunger") != null else 0.0), 0.0, 1.0) * 100),
			"stress": int(clampf(float(f.get("stress") if f.get("stress") != null else 0.0), 0.0, 1.0) * 100),
		})
	var nh3: float = water_chemistry.ammonia if water_chemistry != null else 0.0
	return {
		"fish_count": fish.size(),
		"shrimp_count": shrimp.size(),
		"snail_count": snail_count,
		"o2_pct": int(clampf(dissolved_o2 / 1.2, 0.0, 1.0) * 100),
		"ammonia": "%.2f" % nh3,
		"day_phase": "%.2f" % day_phase,
		"is_daylight": daylight() > 0.5,
		"named_fish": named_out,
	}


func _prune_waste_pool() -> void:
	for i in range(_waste_pool.size() - 1, -1, -1):
		var item: Variant = _waste_pool[i]
		if item == null or not is_instance_valid(item):
			_waste_pool.remove_at(i)
			continue
		var node := item as Node
		if node != null and node.is_queued_for_deletion():
			_waste_pool.remove_at(i)


func recycle_waste(w: WasteParticle) -> void:
	if w == null or not is_instance_valid(w):
		return
	if w.is_queued_for_deletion():
		return
	w.prepare_for_pool()
	_prune_waste_pool()
	if _waste_pool.size() < WASTE_POOL_CAP:
		_waste_pool.append(w)
	else:
		w.queue_free()


func _acquire_waste() -> WasteParticle:
	_prune_waste_pool()
	while not _waste_pool.is_empty():
		var item: Variant = _waste_pool.pop_back()
		if item == null or not is_instance_valid(item):
			continue
		var w := item as WasteParticle
		if w == null or w.is_queued_for_deletion():
			continue
		w.visible = true
		return w
	var w_new := WasteParticle.new()
	waste_root.add_child(w_new)
	return w_new


func _spawn_waste(at: Vector3, amount: float, kind: int = 0,
		food_subtype: int = WasteParticle.FOOD_SUB_PELLET,
		meal_chain_id: int = -1) -> void:
	if waste_root == null:
		return
	# Global waste cap. Without it, an unattended cycling tank with many
	# plants and no cleanup crew accumulates thousands of waste particles
	# (each one a Node3D + animation), tanking framerate AND giving the
	# visual impression of "things falling forever." When the cap is hit,
	# food (kind=3) always lands (so feeding still works) but decay
	# byproducts (kind 0/1/2) are dropped silently.
	if waste.size() >= WASTE_CAP:
		if kind != WasteParticle.KIND_FOOD:
			return
		# At cap with a food spawn, recycle the oldest decay particle
		# so the cap stays at WASTE_CAP overall.
		for i in range(waste.size()):
			var old: WasteParticle = waste[i] as WasteParticle
			if old != null and old.kind != WasteParticle.KIND_FOOD:
				if is_instance_valid(old):
					recycle_waste(old)
				waste.remove_at(i)
				break
	var w := _acquire_waste()
	w.global_position = at
	w._reset_motion_interp()
	w.init(amount, substrate_top_y, kind, food_subtype)
	w.meal_chain_id = meal_chain_id
	register_waste(w)
	if kind == WasteParticle.KIND_FOOD and waste_batch != null:
		waste_batch.flush_blit()
	_record_trophic_produced(amount)


# Player tap-to-feed: spawns a small cluster at the water surface.
func spawn_player_food(world_pos: Vector3, food_subtype: int = WasteParticle.FOOD_SUB_PELLET) -> void:
	_sync_rng()
	var ev: String = SimRngScript.STREAM_EVENTS
	var count: int = 5
	var spread: float = 0.22
	var value: float = 0.45
	var base_y: float = _player_food_spawn_y(world_pos, food_subtype)
	match food_subtype:
		WasteParticle.FOOD_SUB_FLAKE:
			count = rng.randi_range(8, 12, ev)
			spread = 0.32
			value = 0.32
		WasteParticle.FOOD_SUB_WORM:
			count = rng.randi_range(4, 6, ev)
			spread = 0.26
			value = 0.62
		WasteParticle.FOOD_SUB_WAFER:
			count = rng.randi_range(3, 5, ev)
			spread = 0.22
			value = 0.55
		_:
			count = rng.randi_range(5, 8, ev)
	var chain_total: float = float(count) * value
	var chain_id: int = -1
	if food_web_trace != null:
		chain_id = food_web_trace.begin_chain("spawn_player_food", chain_total, food_subtype)
		_active_meal_chain_id = chain_id
	for i in count:
		var jx: float = rng.randf_range(-spread, spread, ev)
		var jz: float = rng.randf_range(-spread, spread, ev)
		var jy: float = rng.randf_range(-0.01, 0.04, ev)
		var pos: Vector3 = Vector3(world_pos.x + jx, base_y + jy, world_pos.z + jz)
		_spawn_waste(pos, value, WasteParticle.KIND_FOOD, food_subtype, chain_id)
		var feed_host: Node = world_node()
		if feed_host != null and feed_host.has_method("spawn_surface_dimple"):
			feed_host.spawn_surface_dimple(Vector3(pos.x, base_y, pos.z), 0.42)
	record_feed_drop(world_pos, food_subtype)
	if waste_batch != null:
		waste_batch.flush_blit()


func _player_food_spawn_y(world_pos: Vector3, food_subtype: int) -> float:
	var surf: float = world_pos.y
	var w := world_node()
	if w != null and w.get("WATER_HEIGHT") != null:
		# Match spawn_feeding_boil ripple plane so food sits on the visible meniscus.
		surf = float(w.WATER_HEIGHT) - 0.025
	match food_subtype:
		WasteParticle.FOOD_SUB_FLAKE:
			return surf + 0.055
		WasteParticle.FOOD_SUB_WAFER:
			return surf + 0.048
		WasteParticle.FOOD_SUB_WORM:
			return surf + 0.028
		_:
			return surf + 0.038


func _release_shrimp_brood(mother: Shrimp, brood_genome: Dictionary) -> void:
	# Release fry from the gravid mother. Each baby gets a fresh genome
	# derived from the cached brood_genome - the offspring traits were
	# pre-computed at fertilization. We re-randomize sex per baby and add
	# small per-baby color jitter so siblings are clearly siblings but not
	# identical clones.
	if fauna_root == null:
		return
	# Shrimplets past the colony's carrying capacity don't make it (same
	# idea as _fish_birth_room); release had no check and a full colony bred
	# past 100. Elders don't hold space - a colony must raise replacements
	# while its senescent cohort is still alive - but the total stays under
	# 125% of capacity.
	var room: int = 99
	var w_cap: Node = world_node()
	if w_cap != null and w_cap.has_method("shrimp_carrying_capacity"):
		var cap: int = int(w_cap.shrimp_carrying_capacity())
		var breeding_age: int = 0
		for s_c in shrimp:
			if is_instance_valid(s_c) and s_c.maturity != Shrimp.MATURITY_SENESCENT:
				breeding_age += 1
		room = mini(cap - breeding_age, int(float(cap) * 1.25) - shrimp.size())
	var n: int = mini(mini(mother.clutch_size, 4), room)
	var sp_s: String = SimRngScript.STREAM_SPAWN
	for i in n:
		var g: Dictionary = brood_genome.duplicate(true)
		g["sex"] = rng.randi(sp_s) % 2
		# Tiny per-baby color jitter so the litter isn't identical.
		if g.has("base_color"):
			g["base_color"] = (g["base_color"] as Color).lerp(
				Color(rng.randf(sp_s), rng.randf(sp_s), rng.randf(sp_s)), 0.05)
		var baby := Shrimp.new()
		fauna_root.add_child(baby)
		baby.global_position = mother.global_position + Vector3(
			rng.randf_range(-0.2, 0.2, sp_s), rng.randf_range(0.0, 0.05, sp_s), rng.randf_range(-0.2, 0.2, sp_s)
		)
		baby.init_genome(g)
		baby.age = 0.0
		baby.maturity = Shrimp.MATURITY_FRY
		register_shrimp(baby)
		_clamp_entity_to_bounds(baby, 0.18, 0.04)


# Room for new fish under the carrying capacity. Breeding is only suppressed
# softly (FishLifeBouts / _logistic_breed_suppress leaks ~10%), so without a
# check at birth a 45-fish Walstad tank bred to 80+ within minutes and every
# fish is a full per-tick brain. Fry the tank can't support simply don't make
# it, the way real fry get eaten or starve in a full tank.
func _fish_birth_room() -> int:
	var live: int = 0
	for f in fish:
		if is_instance_valid(f) and f.get("_dying") != true:
			live += 1
	# Unclamped: negative means over capacity (callers loop 0 times).
	return fish_carrying_capacity() - live - eggs.size()


func _release_livebearer_fry(mother: Fish, brood_genome: Dictionary) -> void:
	if fauna_root == null:
		return
	var n: int = mini(mini(mother.clutch_size, 4), _fish_birth_room())
	var sp: String = SimRngScript.STREAM_SPAWN
	for i in n:
		var g: Dictionary = brood_genome.duplicate(true)
		g["sex"] = rng.randi(sp) % 2
		# Tiny per-baby color jitter so the litter isn't identical.
		if g.has("base_color"):
			g["base_color"] = (g["base_color"] as Color).lerp(
				Color(rng.randf(sp), rng.randf(sp), rng.randf(sp)), 0.05)
		var fry := Fish.new()
		fauna_root.add_child(fry)
		fry.global_position = mother.global_position + Vector3(
			rng.randf_range(-0.15, 0.15, sp),
			rng.randf_range(-0.10, 0.05, sp),
			rng.randf_range(-0.15, 0.15, sp),
		)
		fry.init_genome(g)
		fry.maturity = Fish.MATURITY_FRY
		fry.hunger = 0.25
		fry.energy = 0.95
		fry.begin_fry_spawn(mother.global_position.y, mother.heading)
		register_fish(fry)
		MindLexicon.inherit_from_parent(fry, mother)
		fry._reclamp_territory_to_tank()
		_note_first_birth(fry)
	# Mother's belly is empty: extra exhaustion + small recovery cooldown.
	mother.energy = maxf(0.0, mother.energy - 0.20)
	_play_ambient_event("birth", -1.0, _node_species(mother))
	var birth_world: Node = world_node()
	if birth_world != null and birth_world.has_method("spawn_birth_shimmer"):
		birth_world.spawn_birth_shimmer(mother.global_position)


# Mouthbrooder fry release. Drops a small clutch from the female's
# throat — they swim out around her face for a moment, then disperse.
# Same fry registration path as livebearer drops.
func _release_brooded_fry(mother: Fish, brood_genome: Dictionary, count: int) -> void:
	if fauna_root == null:
		return
	var n: int = mini(clampi(count, 1, 4), _fish_birth_room())
	var sp: String = SimRngScript.STREAM_SPAWN
	for i in n:
		var g: Dictionary = brood_genome.duplicate(true)
		g["sex"] = rng.randi(sp) % 2
		if g.has("base_color"):
			g["base_color"] = (g["base_color"] as Color).lerp(
				Color(rng.randf(sp), rng.randf(sp), rng.randf(sp)), 0.05)
		var fry := Fish.new()
		fauna_root.add_child(fry)
		# Pop out from in front of the mother's head, slightly spread.
		var fwd: Vector3 = mother.heading * 0.18
		fry.global_position = mother.global_position + fwd + Vector3(
			rng.randf_range(-0.18, 0.18, sp),
			rng.randf_range(-0.05, 0.10, sp),
			rng.randf_range(-0.18, 0.18, sp))
		fry.init_genome(g)
		fry.maturity = Fish.MATURITY_FRY
		fry.hunger = 0.20
		fry.energy = 0.95
		fry.begin_fry_spawn(mother.global_position.y, mother.heading)
		register_fish(fry)
		MindLexicon.inherit_from_parent(fry, mother)
		fry._reclamp_territory_to_tank()
		_note_first_birth(fry)
	# Mother bottoms out — caring for a brood is expensive.
	mother.energy = maxf(0.0, mother.energy - 0.25)
	mother.stress = clampf(mother.stress * 0.5, 0.0, 0.5)
	_play_ambient_event("birth", -1.0, _node_species(mother))
	var brood_world: Node = world_node()
	if brood_world != null and brood_world.has_method("spawn_birth_shimmer"):
		brood_world.spawn_birth_shimmer(mother.global_position)
	if not _logged_first_hatch:
		_logged_first_hatch = true
		log_story_event("First fry released from mouthbrooding")


func _lay_eggs(a: Fish, b: Fish) -> void:
	# Branch on a.is_livebearer: guppies and platies don't lay eggs - the
	# female releases free-swimming juveniles directly. Everyone else
	# enters the FishEgg incubation pipeline.
	if fauna_root == null:
		return
	var n: int = mini(mini(a.clutch_size, 4), _fish_birth_room())
	if n <= 0:
		return
	var mid: Vector3 = (a.position + b.position) * 0.5

	if a.is_livebearer or b.is_livebearer:
		# Livebearer drop: spawn fry directly at the female's belly. Pick
		# whichever parent flagged the trait as the "mother" (in dimorphic
		# species the larger silvery female is sex == 1).
		var mother: Fish = a if a.sex == 1 else b
		var sp_f: String = SimRngScript.STREAM_SPAWN
		for i in n:
			var g: Dictionary = a.produce_offspring_genome(b)
			var fry := Fish.new()
			fauna_root.add_child(fry)
			fry.global_position = mother.global_position + Vector3(
				rng.randf_range(-0.15, 0.15, sp_f),
				rng.randf_range(-0.10, 0.05, sp_f),
				rng.randf_range(-0.15, 0.15, sp_f),
			)
			fry.init_genome(g)
			fry.maturity = Fish.MATURITY_FRY
			fry.hunger = 0.25
			fry.energy = 0.95
			fry.begin_fry_spawn(mother.global_position.y, mother.heading)
			register_fish(fry)
			fry._reclamp_territory_to_tank()
			_note_first_birth(fry)
		# Mother's belly is empty: extra exhaustion + small recovery cooldown.
		mother.energy = maxf(0.0, mother.energy - 0.20)
		_play_ambient_event("birth", -1.0, _node_species(mother))
		return

	# Egg-layers: choose a plant leaf if available, else drop on substrate.
	var lay_at: Vector3 = mid
	lay_at.y = maxf(substrate_top_y + 0.15, mid.y - 0.5)
	var best_plant: Plant = null
	var best_d2: float = 16.0
	for p in plants:
		if not is_instance_valid(p) or p.biomass() <= 0:
			continue
		var pp: Vector3 = p.global_position
		pp.y = p.top_world_y()
		var d2: float = pp.distance_squared_to(mid)
		if d2 < best_d2:
			best_d2 = d2
			best_plant = p
	if best_plant != null:
		lay_at = best_plant.global_position
		lay_at.y = best_plant.top_world_y()
	# Bubble-nest anchoring (#35): labyrinth breeders prefer floater shade.
	var w_lay: Node = world_node()
	if (a.labyrinth_breather or b.labyrinth_breather) and w_lay != null \
			and w_lay.has_method("query_floaters_in_radius"):
		var near_floaters: Array = w_lay.query_floaters_in_radius(mid, 3.0)
		var best_fp: FloatingPlant = null
		var best_fp_d2: float = 9.0
		for fp in near_floaters:
			if fp is FloatingPlant:
				var d2f: float = fp.position.distance_squared_to(mid)
				if d2f < best_fp_d2:
					best_fp_d2 = d2f
					best_fp = fp
		if best_fp != null:
			lay_at = best_fp.global_position + Vector3(0, -0.12, 0)

	# #177: prefer a spawn site with a clear ray to the camera.
	var cam_lay: Camera3D = null
	var tree_lay: SceneTree = get_tree()
	if tree_lay != null:
		var vp: Viewport = tree_lay.root.get_viewport()
		if vp != null:
			cam_lay = vp.get_camera_3d()
	lay_at = MotionStaging.prefer_visible_site(lay_at, cam_lay, plants, 0.8)

	var lay_species: String = String(a.species).to_lower()
	var neat_clutch: bool = a.guards_clutch or lay_species in [
		"ram", "krib", "convict", "firemouth", "angelfish", "discus", "oscar",
		"severum", "flowerhorn", "frontosa", "apisto",
	]
	if neat_clutch:
		lay_at = Vector3(mid.x, substrate_top_y + 0.12, mid.z)
		var pit_host: Node = world_node()
		if pit_host != null and pit_host.has_method("carve_cichlid_pit"):
			var pit_top: float = float(pit_host.call("carve_cichlid_pit", lay_at))
			if pit_top > 0.05:
				lay_at.y = pit_top + 0.06
	var scatter: bool = lay_species.contains("tetra") or lay_species.contains("rasbora") \
		or lay_species == "danio"
	for i in n:
		var g: Dictionary = a.produce_offspring_genome(b)
		var e := FishEgg.new()
		fauna_root.add_child(e)
		var egg_off: Vector3
		if neat_clutch:
			var col: int = i % 4
			var row: int = int(float(i) / 4.0)
			egg_off = Vector3(float(col) * 0.07 - 0.1, 0.02, float(row) * 0.07)
		elif scatter:
			egg_off = Vector3(
				rng.randf_range(-0.55, 0.55, SimRngScript.STREAM_SPAWN),
				rng.randf_range(0.0, 0.22, SimRngScript.STREAM_SPAWN),
				rng.randf_range(-0.55, 0.55, SimRngScript.STREAM_SPAWN))
		else:
			egg_off = Vector3(
				rng.randf_range(-0.2, 0.2, SimRngScript.STREAM_SPAWN),
				rng.randf_range(0.0, 0.15, SimRngScript.STREAM_SPAWN),
				rng.randf_range(-0.2, 0.2, SimRngScript.STREAM_SPAWN))
		e.global_position = lay_at + egg_off
		_clamp_entity_to_bounds(e, 0.22, 0.06)
		e.init(g)
		register_egg(e)
	# Story log: first egg event for the session is a milestone worth
	# recording. Subsequent spawns are routine and don't need to bloat
	# the log.
	if not _logged_first_egg:
		_logged_first_egg = true
		log_story_event("First eggs laid — a %s pair spawned %d eggs." % [
			a.species, n])

	# Pair-bonding/guarding species enter brooding mode: parents hover near
	# the nest and chase intruders. Hover species get full 90s duration;
	# other species with guards_clutch genome get 45s light brooding duration.
	var a_guards = a.get("guards_clutch") == true or a.swim_pattern == "hover"
	var b_guards = b.get("guards_clutch") == true or b.swim_pattern == "hover"
	if a_guards:
		a.brooding_at = lay_at
		a.brooding_remaining = Fish.BROODING_DURATION if a.swim_pattern == "hover" else Fish.BROODING_DURATION_LIGHT
	if b_guards:
		b.brooding_at = lay_at
		b.brooding_remaining = Fish.BROODING_DURATION if b.swim_pattern == "hover" else Fish.BROODING_DURATION_LIGHT

	_play_ambient_event("spawn", -1.0, _node_species(a))
	var tour_host: Node = world_node()
	if tour_host != null and tour_host.has_method("cinema_cut_to_event"):
		tour_host.cinema_cut_to_event("birth", a)


func _hatch(e: FishEgg) -> void:
	if fauna_root == null or e == null or not is_instance_valid(e):
		return
	# The egg itself still counts in _fish_birth_room, so add it back.
	if _fish_birth_room() + 1 <= 0:
		return
	var hatch_pos: Vector3 = e.global_position if e.is_inside_tree() else e.position
	var fry := Fish.new()
	fry.species = e.species
	fauna_root.add_child(fry)
	fry.global_position = hatch_pos + Vector3(0, 0.1, 0)
	fry.init_genome(e.genome)
	fry.maturity = Fish.MATURITY_FRY
	fry.hunger = 0.3
	fry.energy = 1.0
	fry.begin_fry_spawn(hatch_pos.y)
	var pop := MeshInstance3D.new()
	pop.mesh = VoxelMat.get_box(Vector3(0.05, 0.02, 0.07))
	pop.material_override = VoxelMat.make_translucent(Color(0.86, 0.9, 0.82, 0.5))
	fauna_root.add_child(pop)
	pop.global_position = hatch_pos
	var pop_tw := pop.create_tween()
	pop_tw.tween_property(pop, "scale", Vector3(1.6, 1.6, 1.6), 0.28)
	pop_tw.tween_callback(pop.queue_free)
	# LIVING_MOTION #89 — fry form tight nervous micro-schools on hatch.
	if fry.swim_pattern in ["school", "shoal"] or fry.schooling_strength > 0.35:
		fry.swim_pattern = "school"
		fry.schooling_strength = maxf(fry.schooling_strength, 1.35)
		fry.max_turn_rate = maxf(fry.max_turn_rate, 4.2)
	register_fish(fry)
	fry._reclamp_territory_to_tank()
	var mc := AppServices.music_context()
	if mc != null and mc.has_method("on_life_event"):
		mc.on_life_event(fry.get_instance_id())
	_play_ambient_event("birth", -1.0, _node_species(e))
	_note_first_birth(fry)
	if not _logged_first_hatch:
		_logged_first_hatch = true
		log_story_event("First fry hatched — a baby %s entered the tank." % e.species, false, String(fry.id))


# Helper - look up the audio node and emit a specific musical event.
# The optional `species` is used by the audio side to pick a per-species pitch
# palette (small bright fish trend up, large predators trend down).
func _play_ambient_event(event_name: String, intensity: float = -1.0, species: String = "",
		world_pos: Vector3 = Vector3.INF) -> void:
	var audio := _ambient_audio()
	if audio != null and audio.has_method("play_aquarium_event"):
		if world_pos.is_finite() and audio.has_method("set_event_world_pos"):
			audio.set_event_world_pos(world_pos)
		audio.play_aquarium_event(event_name, intensity, species)


# Feed average creature swim speed into the music once per second so the
# shaker / flow layer tracks how ACTIVE the tank is: a feeding frenzy or a
# startled, darting school lifts the groove; a calm tank settles it. The audio
# side (note_swim_activity) only raises the smoothed "flow" toward this value,
# so it decays naturally when the tank quiets — no need to push every frame.
func _maybe_schooling_audio() -> void:
	# Wire AmbientAudio.play_schooling_event when school fish show a cohesion
	# spike (mean pairwise speed lock + pulse near peak).
	if _school_audio_cd > 0.0 or fish.size() < 4:
		return
	var schoolers: Array = []
	for f in fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		var pat: String = String(f.get("swim_pattern"))
		if pat in ["school", "shoal"] or float(f.get("schooling_strength")) > 0.4:
			schoolers.append(f)
	if schoolers.size() < 4:
		return
	var pulse_peak: float = absf(sin(_school_pulse_phase))
	if pulse_peak < 0.82:
		return
	var lock_acc: float = 0.0
	var lock_n: int = 0
	var n: int = mini(schoolers.size(), 8)
	for i in n:
		var a: Node = schoolers[i]
		var sa: float = float(a.get("speed"))
		for j in range(i + 1, mini(n, i + 4)):
			var sb: float = float(schoolers[j].get("speed"))
			var denom: float = maxf(sa, sb)
			if denom < 0.05:
				continue
			lock_acc += 1.0 - absf(sa - sb) / denom
			lock_n += 1
	if lock_n <= 0:
		return
	var lock: float = lock_acc / float(lock_n)
	if lock < 0.72 or lock <= _school_last_lock + 0.04:
		_school_last_lock = maxf(_school_last_lock * 0.98, lock)
		return
	_school_last_lock = lock
	_school_audio_cd = 4.5
	var audio := _ambient_audio()
	var intensity: float = clampf(0.4 + lock * 0.45, 0.4, 0.85)
	if audio != null and audio.has_method("play_schooling_event"):
		audio.play_schooling_event(intensity)
	# Bidirectional: a cohesion spike also revs MusicContext so dancers lock in.
	if audio != null and audio.has_method("note_swim_activity"):
		audio.note_swim_activity(clampf(0.55 + lock * 0.4, 0.55, 1.0))
	var mc_school: Node = AppServices.music_context()
	if mc_school != null and schoolers.size() > 0 and is_instance_valid(schoolers[0]):
		if mc_school.has_method("on_life_event"):
			mc_school.on_life_event((schoolers[0] as Node).get_instance_id())


func _push_swim_activity() -> void:
	var audio := _ambient_audio()
	if audio == null or not audio.has_method("note_swim_activity"):
		return
	var total: float = 0.0
	var n: int = 0
	var bout_boost: float = 0.0
	for f in fish:
		if not is_instance_valid(f):
			continue
		var ms: float = float(f.max_speed)
		if ms > 0.01:
			var speed_n: float = clampf(float(f.speed) / ms, 0.0, 1.0)
			# Bouts can look busy (hover scull / clipped darts) while mean
			# speed stays low — bias the bed so visual activity is audible.
			if float(f.burst_remaining) > 0.05:
				speed_n = maxf(speed_n, 0.55)
				bout_boost += 0.12
			elif int(f._bout_kind) == 1:  # FishLifeBouts.BOUT_HOVER
				speed_n = maxf(speed_n, 0.28)
				bout_boost += 0.04
			total += speed_n
			n += 1
	for s in shrimp:
		if not is_instance_valid(s):
			continue
		var ms2: float = float(s.max_speed)
		if ms2 > 0.01:
			total += clampf(float(s.speed) / ms2, 0.0, 1.0)
			n += 1
	if n > 0:
		var mean: float = total / float(n)
		mean = clampf(mean + minf(bout_boost / float(n), 0.25), 0.0, 1.0)
		audio.note_swim_activity(mean)


# Emit a death musically, colored by the creature's age + cause when the audio
# engine supports the richer path (young deaths read higher/unresolved, old
# deaths resolve to the tonic; starvation/hypoxia bend the chord). Falls back
# to the plain death event on older audio builds.
func _moment_cfg() -> Node:
	return AppServices.tank_config()


func _note_first_birth(fry: Node) -> void:
	var cfg := _moment_cfg()
	if cfg == null or fry == null:
		return
	var flags: String = String(cfg.get("moment_flags"))
	if _Moments.has_flag(flags, "first_birth"):
		return
	cfg.set("moment_flags", _Moments.add_flag(flags, "first_birth"))
	var host: Node = world_node()
	if host != null and host.has_method("spawn_moment_ring"):
		host.spawn_moment_ring(fry.global_position)
	var main: Node = host.get_parent() if host != null else null
	if main != null and bool(cfg.get("moments_camera")):
		if AccessibilityRuntime.reduced_motion_enabled() and main.has_method("fade_moment"):
			main.fade_moment()
		elif main.has_method("follow_creature"):
			main.follow_creature(fry)


func note_first_flower(plant: Node) -> void:
	var cfg := _moment_cfg()
	if cfg == null or plant == null:
		return
	var flags: String = String(cfg.get("moment_flags"))
	if _Moments.has_flag(flags, "first_flower"):
		return
	cfg.set("moment_flags", _Moments.add_flag(flags, "first_flower"))
	var host: Node = world_node()
	if host != null and host.has_method("spawn_moment_ring"):
		host.spawn_moment_ring(plant.global_position)
	var main: Node = host.get_parent() if host != null else null
	if main != null and bool(cfg.get("moments_camera")):
		if AccessibilityRuntime.reduced_motion_enabled() and main.has_method("fade_moment"):
			main.fade_moment()
		elif main.has_method("follow_creature"):
			main.follow_creature(plant)


func _note_calendar_moments() -> void:
	var cfg := _moment_cfg()
	if cfg == null:
		return
	var flags: String = String(cfg.get("moment_flags"))
	var changed: bool = false
	var day: int = int(sim_day())
	var due: int = _Moments.due_milestone(day, flags)
	if due > 0:
		flags = _Moments.add_flag(flags, "day_%d" % due)
		changed = true
		log_story_event(_Moments.album_line(due))
		var main: Node = world_node().get_parent() if world_node() != null else null
		if main != null and main.has_method("push_notification"):
			main._push_notification("story", "info", "Day %d" % due, _Moments.album_line(due), true)
	if not _Moments.has_flag(flags, "balanced") and water_chemistry != null \
			and water_chemistry.cycle_phase >= WaterChemistry.CyclePhase.ESTABLISHED:
		flags = _Moments.add_flag(flags, "balanced")
		changed = true
		var host: Node = world_node()
		if host != null and host.has_method("clear_a_little"):
			host.clear_a_little()
		var audio := _ambient_audio()
		if audio != null and audio.has_method("play_bell_pluck"):
			audio.play_bell_pluck(392.0, 0.03, 1.2)
		log_story_event("The water cleared. The tank is holding itself.")
	if bool(cfg.get("calendar_enabled")):
		var today: Dictionary = Time.get_datetime_dict_from_system()
		var month_n: int = int(today.get("month", 1))
		var day_n: int = int(today.get("day", 1))
		var year_n: int = int(today.get("year", 2026))
		var solstice: String = WorldAtmosphere.solstice_note(month_n, day_n)
		if solstice != "" and not _Moments.has_flag(flags, "solstice_%d_%d" % [year_n, month_n]):
			flags = _Moments.add_flag(flags, "solstice_%d_%d" % [year_n, month_n])
			changed = true
			log_story_event(solstice)
		if WorldAtmosphere.keeper_birthday(month_n, day_n, String(cfg.get("keeper_birthday"))) \
				and not _Moments.has_flag(flags, "keeper_%d" % year_n):
			flags = _Moments.add_flag(flags, "keeper_%d" % year_n)
			changed = true
			log_story_event("A small light for the keeper's day.")
			var bday_host: Node = world_node()
			if bday_host != null and bday_host.has_method("spawn_moment_ring"):
				bday_host.spawn_moment_ring(Vector3(0.0, 0.4, 0.0))
	if changed:
		cfg.set("moment_flags", flags)
		if cfg.has_method("request_save_to_disk"):
			cfg.request_save_to_disk()


func _play_ambient_death(node: Node, cause: String = "") -> void:
	var audio := _ambient_audio()
	if audio == null:
		return
	var species: String = _node_species(node)
	var age01: float = -1.0
	if node != null:
		var a: Variant = node.get("age")
		var ma: Variant = node.get("max_age_s")
		if a != null and ma != null and float(ma) > 0.0:
			age01 = clampf(float(a) / float(ma), 0.0, 1.0)
	if audio.has_method("play_aquarium_event_extended"):
		audio.play_aquarium_event_extended("death", species, -1.0, age01, cause)
	elif audio.has_method("play_aquarium_event"):
		audio.play_aquarium_event("death", -1.0, species)


# Cheap species-id reader — safe on any node that may or may not have it.
func _node_species(n: Object) -> String:
	if n == null:
		return ""
	var v: Variant = n.get("species")
	if v == null:
		return ""
	return String(v)


func _apply_ecosystem_engineering_body() -> void:
	# Creature movement reshapes the substrate mosaic:
	# - fish stir upper substrate (slight depletion + nearby redeposit),
	# - shrimp/snails enrich local cells with detrital pellets.
	# The resulting nutrient map biases seedling/coral settlement sites.
	if substrate == null:
		return
	var w: Node = world_node()

	var fish_n: int = 0
	for f in fish:
		if fish_n >= ECO_MAX_FISH_SAMPLES:
			break
		if not is_instance_valid(f):
			continue
		if f.get("_dying") == true:
			continue
		var p: Vector3 = f.global_position
		if not SimGate.is_inside_tank(w, p.x, p.z, 0.35, p.y):
			continue
		substrate.consume_at(Vector3(p.x, substrate_top_y, p.z), 0.0014)
		var plume: Vector3 = Vector3(
			p.x + randf_range(-0.75, 0.75),
			substrate_top_y,
			p.z + randf_range(-0.75, 0.75))
		substrate.add_at(plume, 0.0010)
		# Bioturbation (#16): fish stirring the upper bed vent trapped anaerobic
		# gas, keeping the substrate healthy — the cory/loach mutualism made
		# mechanical. Bottom-dwellers stir hardest.
		if substrate.has_method("release_anaerobic_at"):
			var stir: float = 0.06 if p.y < substrate_top_y + 2.0 else 0.02
			substrate.release_anaerobic_at(Vector3(p.x, substrate_top_y, p.z), stir)
		fish_n += 1

	var shrimp_n: int = 0
	for s in shrimp:
		if shrimp_n >= ECO_MAX_SHRIMP_SAMPLES:
			break
		if not is_instance_valid(s):
			continue
		if s.get("_dying") == true:
			continue
		var sp: Vector3 = s.global_position
		if not SimGate.is_inside_tank(w, sp.x, sp.z, 0.35, sp.y):
			continue
		substrate.add_at(Vector3(sp.x, substrate_top_y, sp.z), 0.0016)
		shrimp_n += 1

	var sn_root: Node3D = ensure_snails_root()
	if sn_root == null:
		return
	var snail_n: int = 0
	for n in sn_root.get_children():
		if snail_n >= ECO_MAX_SNAIL_SAMPLES:
			break
		if not is_instance_valid(n):
			continue
		if not n.is_in_group("snails"):
			continue
		var np: Vector3 = (n as Node3D).global_position
		if not SimGate.is_inside_tank(w, np.x, np.z, 0.35, np.y):
			continue
		substrate.add_at(Vector3(np.x, substrate_top_y, np.z), 0.0013)
		snail_n += 1


func _count_live_fish() -> int:
	var n: int = 0
	for f in fish:
		if not is_instance_valid(f):
			continue
		if f.get("_dying") == true:
			continue
		n += 1
	return n


func _count_live_shrimp() -> int:
	var n: int = 0
	for s in shrimp:
		if not is_instance_valid(s):
			continue
		if s.get("_dying") == true:
			continue
		n += 1
	return n


func _count_snails_and_eggs() -> Dictionary:
	var snails: int = 0
	var eggs_n: int = 0
	var root: Node3D = ensure_snails_root()
	if root == null:
		return {"snails": 0, "eggs": 0}
	for c in root.get_children():
		if not is_instance_valid(c) or c.is_queued_for_deletion():
			continue
		if c.is_in_group("snails"):
			snails += 1
		else:
			var script: Script = c.get_script()
			if script != null and script.resource_path.ends_with("snail_egg.gd"):
				eggs_n += 1
	return {"snails": snails, "eggs": eggs_n}


# True when no fish, shrimp, eggs, snails, or other stocked fauna remain.
# Auto-respawn waits for this so trumpet snails / glass snails don't get
# duplicated while the tank still has a cleanup crew.
func fauna_completely_extinct() -> bool:
	if _count_live_fish() > 0 or _count_live_shrimp() > 0:
		return false
	for e in eggs:
		if is_instance_valid(e):
			return false
	for cl in clams:
		if is_instance_valid(cl):
			return false
	var sc: Dictionary = _count_snails_and_eggs()
	if int(sc.get("snails", 0)) > 0 or int(sc.get("eggs", 0)) > 0:
		return false
	var tree: SceneTree = get_tree()
	if tree != null:
		for n in tree.get_nodes_in_group("trumpet_snails"):
			if is_instance_valid(n):
				return false
		for n in tree.get_nodes_in_group("sea_cucumbers"):
			if is_instance_valid(n):
				return false
	var w: Node = world_node()
	if w != null:
		var wriggle: Variant = w.get("wriggle_root")
		if wriggle is Node3D and (wriggle as Node3D).get_child_count() > 0:
			return false
	return true


func _refresh_library_analysis_cache() -> void:
	var lib := AppServices.species_library()
	if lib == null or not lib.has_method("analyze_organism"):
		return
	_library_analysis_cache["fish"] = lib.analyze_organism("fish", true)
	_library_analysis_cache["shrimp"] = lib.analyze_organism("shrimp", true)
	_library_analysis_cache["snail"] = lib.analyze_organism("snail", true)
	_library_analysis_cache["plant"] = lib.analyze_organism("plant", true)


func _library_analysis(organism_type: String) -> Dictionary:
	var d: Variant = _library_analysis_cache.get(organism_type, {})
	if d is Dictionary:
		return d
	return {}


func _analysis_strength(d: Dictionary) -> float:
	var n: int = int(d.get("entry_count", 0))
	return clampf(float(n) / 12.0, 0.0, 1.0)


func _apply_library_guided_fish_tuning(g: Dictionary) -> Dictionary:
	var a: Dictionary = _library_analysis("fish")
	if int(a.get("entry_count", 0)) <= 0:
		return g
	var k: float = _analysis_strength(a)
	var gs: String = SimRngScript.STREAM_GENETICS
	g["body_elongation"] = clampf(
		lerpf(float(g.get("body_elongation", 1.0)), float(a.get("avg_elongation", 1.0)), 0.20 + k * 0.25)
			+ rng.randf_range(-0.07, 0.07, gs),
		0.5, 2.0)
	g["body_depth_factor"] = clampf(
		lerpf(float(g.get("body_depth_factor", 1.0)), float(a.get("avg_depth", 1.0)), 0.20 + k * 0.25)
			+ rng.randf_range(-0.06, 0.06, gs),
		0.5, 2.0)
	g["head_proportion"] = clampf(
		lerpf(float(g.get("head_proportion", 1.0)), float(a.get("avg_head", 1.0)), 0.16 + k * 0.20)
			+ rng.randf_range(-0.06, 0.06, gs),
		0.5, 2.0)
	g["fin_length_factor"] = clampf(
		lerpf(float(g.get("fin_length_factor", 1.0)), float(a.get("avg_fin_length", 1.0)), 0.15 + k * 0.22)
			+ rng.randf_range(-0.08, 0.08, gs),
		0.5, 2.5)
	g["max_speed"] = clampf(
		lerpf(float(g.get("max_speed", 1.2)), float(a.get("avg_speed", 1.2)), 0.18 + k * 0.24)
			+ rng.randf_range(-0.08, 0.08, gs),
		0.55, 3.0)
	g["jaw_claw_size"] = clampf(
		lerpf(float(g.get("jaw_claw_size", 0.0)), float(a.get("avg_jaw_claw_size", 0.0)), 0.18 + k * 0.24)
			+ rng.randf_range(-0.10, 0.12, gs),
		0.0, 1.2)
	g["size_potential"] = clampf(
		lerpf(float(g.get("size_potential", 1.0)), float(a.get("avg_size_potential", 1.0)), 0.20 + k * 0.22)
			+ rng.randf_range(-0.09, 0.10, gs),
		0.6, 2.4)
	var pred_bias: float = clampf(
		(float(a.get("snail_predator_ratio", 0.0)) + float(a.get("shrimp_predator_ratio", 0.0))) * 0.5,
		0.0, 1.0)
	if rng.randf(gs) < 0.22 + pred_bias * 0.38:
		g["snail_predator"] = g.get("snail_predator", false) or rng.randf(gs) < float(a.get("snail_predator_ratio", 0.0))
	if rng.randf(gs) < 0.22 + pred_bias * 0.38:
		g["shrimp_predator"] = g.get("shrimp_predator", false) or rng.randf(gs) < float(a.get("shrimp_predator_ratio", 0.0))
	if rng.randf(gs) < 0.10 + float(a.get("armor_ratio", 0.0)) * 0.35:
		g["armor_plates"] = g.get("armor_plates", false) or rng.randf(gs) < float(a.get("armor_ratio", 0.0))
	if rng.randf(gs) < 0.10 + float(a.get("barbels_ratio", 0.0)) * 0.30:
		g["has_barbels"] = g.get("has_barbels", false) or rng.randf(gs) < float(a.get("barbels_ratio", 0.0))
	var dom_shape: String = String(a.get("dominant_body_shape", ""))
	if dom_shape != "" and rng.randf(gs) < 0.15 + k * 0.22:
		g["body_shape"] = dom_shape
	return g


func _apply_library_guided_shrimp_tuning(g: Dictionary) -> Dictionary:
	var a: Dictionary = _library_analysis("shrimp")
	if int(a.get("entry_count", 0)) <= 0:
		return g
	var k: float = _analysis_strength(a)
	var gs: String = SimRngScript.STREAM_GENETICS
	g["defense_spines"] = clampf(
		lerpf(float(g.get("defense_spines", 0.0)), float(a.get("avg_spines", 0.0)), 0.18 + k * 0.25)
			+ rng.randf_range(-0.07, 0.08, gs),
		0.0, 1.0)
	g["toxin_level"] = clampf(
		lerpf(float(g.get("toxin_level", 0.0)), float(a.get("avg_toxin", 0.0)), 0.18 + k * 0.25)
			+ rng.randf_range(-0.06, 0.08, gs),
		0.0, 1.0)
	g["adult_voxel_scale"] = clampf(
		lerpf(float(g.get("adult_voxel_scale", 0.10)), float(a.get("avg_size", 0.10)), 0.15 + k * 0.20)
			+ rng.randf_range(-0.008, 0.010, gs),
		0.07, 0.30)
	g["max_speed"] = clampf(
		lerpf(float(g.get("max_speed", 0.85)), float(a.get("avg_speed", 0.85)), 0.16 + k * 0.20)
			+ rng.randf_range(-0.05, 0.06, gs),
		0.45, 1.55)
	g["claw_size"] = clampf(
		lerpf(float(g.get("claw_size", 0.25)), float(a.get("avg_claw_size", 0.25)), 0.20 + k * 0.24)
			+ rng.randf_range(-0.10, 0.14, gs),
		0.0, 1.2)
	g["body_length_factor"] = clampf(
		lerpf(float(g.get("body_length_factor", 1.0)), float(a.get("avg_length_factor", 1.0)), 0.18 + k * 0.22)
			+ rng.randf_range(-0.10, 0.12, gs),
		0.75, 1.7)
	if rng.randf(gs) < 0.10 + float(a.get("cleaner_ratio", 0.0)) * 0.28:
		g["is_cleaner"] = g.get("is_cleaner", false) or rng.randf(gs) < float(a.get("cleaner_ratio", 0.0))
	return g


func _apply_library_guided_snail_tuning(g: Dictionary) -> Dictionary:
	var a: Dictionary = _library_analysis("snail")
	if int(a.get("entry_count", 0)) <= 0:
		return g
	var k: float = _analysis_strength(a)
	var gs: String = SimRngScript.STREAM_GENETICS
	g["shell_size"] = clampf(
		lerpf(float(g.get("shell_size", 1.0)), float(a.get("avg_shell_size", 1.0)), 0.18 + k * 0.24)
			+ rng.randf_range(-0.05, 0.06, gs),
		0.65, 1.6)
	g["shell_spines"] = clampf(
		lerpf(float(g.get("shell_spines", 0.0)), float(a.get("avg_spines", 0.0)), 0.20 + k * 0.24)
			+ rng.randf_range(-0.08, 0.09, gs),
		0.0, 1.0)
	g["toxin_level"] = clampf(
		lerpf(float(g.get("toxin_level", 0.0)), float(a.get("avg_toxin", 0.0)), 0.18 + k * 0.24)
			+ rng.randf_range(-0.06, 0.08, gs),
		0.0, 1.0)
	var dom_shape: String = String(a.get("dominant_shell_shape", ""))
	if dom_shape != "" and rng.randf(gs) < 0.18 + k * 0.26:
		g["shell_shape"] = dom_shape
	return g


func _apply_library_guided_plant_tuning(seed_data: Dictionary) -> Dictionary:
	var a: Dictionary = _library_analysis("plant")
	if int(a.get("entry_count", 0)) <= 0:
		return seed_data
	var out: Dictionary = seed_data.duplicate(true)
	var cfg: Dictionary = out.get("seed_config", {}).duplicate(true)
	var k: float = _analysis_strength(a)
	cfg["max_height"] = clampi(int(round(
		lerpf(float(cfg.get("max_height", 14)), float(a.get("avg_height", 14.0)), 0.14 + k * 0.22)
		+ randf_range(-2.0, 2.5))), 6, 48)
	cfg["growth_rate"] = clampf(
		lerpf(float(cfg.get("growth_rate", 0.18)), float(a.get("avg_growth_rate", 0.18)), 0.18 + k * 0.24)
			+ randf_range(-0.03, 0.035),
		0.06, 0.62)
	cfg["sway_amplitude"] = clampf(
		lerpf(float(cfg.get("sway_amplitude", 0.22)), float(a.get("avg_sway", 0.22)), 0.14 + k * 0.20)
			+ randf_range(-0.03, 0.04),
		0.02, 0.90)
	cfg["leaf_length"] = clampi(int(round(
		lerpf(float(cfg.get("leaf_length", 4)), float(a.get("avg_leaf_length", 4.0)), 0.18 + k * 0.22)
		+ randf_range(-1.0, 1.2))), 2, 16)
	cfg["max_roots"] = clampi(int(round(
		lerpf(float(cfg.get("max_roots", 6)), float(a.get("avg_max_roots", 6.0)), 0.16 + k * 0.18)
		+ randf_range(-1.0, 1.0))), 3, 16)
	var dom_form: String = String(a.get("dominant_leaf_form", ""))
	if dom_form != "" and randf() < 0.16 + k * 0.24:
		cfg["leaf_form"] = dom_form
	out["seed_config"] = cfg
	return out


func _score_fish_resilience(f: Fish) -> float:
	var hunger_score: float = 1.0 - clampf(float(f.hunger), 0.0, 1.0)
	var energy_score: float = clampf(float(f.energy), 0.0, 1.0)
	var age_score: float = 0.0
	if float(f.max_age_s) > 0.0:
		age_score = clampf(float(f.age) / float(f.max_age_s), 0.0, 1.0)
	var mg: float = maxf(1.0, f.max_growth)
	var growth_score: float = clampf(f.growth_factor / mg, 0.0, 1.0)
	return hunger_score * 0.34 + energy_score * 0.34 + age_score * 0.18 + growth_score * 0.14


func _score_shrimp_resilience(s: Shrimp) -> float:
	var hunger_score: float = 1.0 - clampf(float(s.hunger), 0.0, 1.0)
	var energy_score: float = clampf(float(s.energy), 0.0, 1.0)
	var age_score: float = 0.0
	if float(s.max_age_s) > 0.0:
		age_score = clampf(float(s.age) / float(s.max_age_s), 0.0, 1.0)
	var growth_score: float = clampf(float(s.growth_factor) / maxf(1.0, float(Shrimp.MAX_GROWTH)), 0.0, 1.0)
	return hunger_score * 0.36 + energy_score * 0.30 + age_score * 0.18 + growth_score * 0.16


func _pick_elite_fish() -> Fish:
	var best: Fish = null
	var best_score: float = -INF
	for f in fish:
		if not is_instance_valid(f):
			continue
		if f.get("_dying") == true or f.maturity != Fish.MATURITY_ADULT:
			continue
		var score: float = _score_fish_resilience(f)
		if score > best_score:
			best_score = score
			best = f
	return best


func _pick_elite_shrimp() -> Shrimp:
	var best: Shrimp = null
	var best_score: float = -INF
	for s in shrimp:
		if not is_instance_valid(s):
			continue
		if s.get("_dying") == true or s.maturity != Shrimp.MATURITY_ADULT:
			continue
		var score: float = _score_shrimp_resilience(s)
		if score > best_score:
			best_score = score
			best = s
	return best


func _pick_elite_plant() -> Plant:
	var best: Plant = null
	var best_score: float = -INF
	for p in plants:
		if not is_instance_valid(p):
			continue
		var score: float = float(p.biomass()) + float(p.generation) * 4.0
		if score > best_score:
			best_score = score
			best = p
	return best


func _pick_random_adult_fish() -> Fish:
	var adults: Array[Fish] = []
	for f in fish:
		if not is_instance_valid(f):
			continue
		if f.get("_dying") == true or f.maturity != Fish.MATURITY_ADULT:
			continue
		adults.append(f)
	if adults.is_empty():
		return null
	return adults[randi() % adults.size()]


func _pick_random_adult_shrimp() -> Shrimp:
	var adults: Array[Shrimp] = []
	for s in shrimp:
		if not is_instance_valid(s):
			continue
		if s.get("_dying") == true or s.maturity != Shrimp.MATURITY_ADULT:
			continue
		adults.append(s)
	if adults.is_empty():
		return null
	return adults[randi() % adults.size()]


func _pick_elite_snail() -> Node3D:
	var best: Node3D = null
	var best_age: float = -INF
	var root: Node3D = ensure_snails_root()
	if root == null:
		return null
	for s in root.get_children():
		if not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		if not s.is_in_group("snails"):
			continue
		if s.get("is_baby") == true:
			continue
		var age: float = float(s.age)
		if age > best_age:
			best_age = age
			best = s as Node3D
	return best


func _mutate_color(c: Color, amt: float) -> Color:
	return c.lerp(Color(randf(), randf(), randf()), amt)


func _make_resilience_fish_genome() -> Dictionary:
	var parent: Fish = _pick_elite_fish()
	# Keep lineage diversity: occasionally seed from a non-elite adult too.
	if randf() < 0.35:
		var alt: Fish = _pick_random_adult_fish()
		if alt != null:
			parent = alt
	if parent != null and parent.has_method("produce_offspring_genome"):
		return _apply_library_guided_fish_tuning(parent.produce_offspring_genome(parent))
	return _apply_library_guided_fish_tuning(
		_mutate_bank_genome(_resilience_bank.get("fish", {}), "fish"))


func _make_resilience_shrimp_genome() -> Dictionary:
	var parent: Shrimp = _pick_elite_shrimp()
	if randf() < 0.35:
		var alt: Shrimp = _pick_random_adult_shrimp()
		if alt != null:
			parent = alt
	if parent != null and parent.has_method("produce_offspring_genome"):
		var g: Dictionary = parent.produce_offspring_genome(parent)
		g["defense_spines"] = clampf(float(g.get("defense_spines", 0.0)) + randf_range(-0.06, 0.10), 0.0, 1.0)
		g["toxin_level"] = clampf(float(g.get("toxin_level", 0.0)) + randf_range(-0.05, 0.09), 0.0, 1.0)
		return _apply_library_guided_shrimp_tuning(g)
	return _apply_library_guided_shrimp_tuning(
		_mutate_bank_genome(_resilience_bank.get("shrimp", {}), "shrimp"))


func _make_resilience_snail_genome() -> Dictionary:
	var elite: Node3D = _pick_elite_snail()
	if elite != null and elite.has_method("get_saved_genome"):
		var g: Dictionary = elite.get_saved_genome().duplicate(true)
		g["generation"] = int(g.get("generation", 0)) + 1
		g["shell_color"] = _mutate_color(g.get("shell_color", Color8(135, 44, 176)), 0.12)
		g["shell_size"] = clampf(float(g.get("shell_size", 1.0)) + randf_range(-0.05, 0.07), 0.65, 1.5)
		g["shell_spines"] = clampf(float(g.get("shell_spines", 0.0)) + randf_range(-0.08, 0.10), 0.0, 1.0)
		g["toxin_level"] = clampf(float(g.get("toxin_level", 0.0)) + randf_range(-0.08, 0.08), 0.0, 1.0)
		if randf() < 0.06:
			var shapes: Array = ["turbo", "trochus", "nassarius", "apple"]
			g["shell_shape"] = String(shapes[randi() % shapes.size()])
		g["organism_type"] = "snail"
		return _apply_library_guided_snail_tuning(g)
	return _apply_library_guided_snail_tuning(
		_mutate_bank_genome(_resilience_bank.get("snail", {}), "snail"))


func _make_resilience_plant_seed() -> Dictionary:
	var p: Plant = _pick_elite_plant()
	if p != null and p.has_method("get_seed_config") and p.has_method("get_plant_genome"):
		var g: Dictionary = p.get_plant_genome()
		var ramp: Array = g.get("ramp_override", []).duplicate(true)
		for i in ramp.size():
			ramp[i] = _mutate_color(ramp[i], 0.07)
		var cfg: Dictionary = p.get_seed_config()
		cfg["growth_rate"] = clampf(float(cfg.get("growth_rate", 0.18)) * randf_range(0.96, 1.14), 0.06, 0.45)
		cfg["max_height"] = clampi(int(cfg.get("max_height", 14)) + randi_range(-2, 3), 6, 44)
		return _apply_library_guided_plant_tuning({
			"ramp": ramp, "generation": int(g.get("generation", 0)) + 1, "seed_config": cfg})
	var bank: Dictionary = _resilience_bank.get("plant", {})
	if bank.is_empty():
		return {}
	var ramp_b: Array = bank.get("ramp_override", []).duplicate(true)
	for i in ramp_b.size():
		ramp_b[i] = _mutate_color(ramp_b[i], 0.06)
	var cfg_b: Dictionary = {
		"script": load("res://scripts/plant.gd"),
		"max_height": clampi(int(bank.get("max_height", 14)) + randi_range(-2, 2), 6, 40),
		"growth_rate": clampf(float(bank.get("growth_rate", 0.18)) + randf_range(-0.03, 0.03), 0.06, 0.42),
		"sway_amplitude": clampf(float(bank.get("sway_amplitude", 0.22)) + randf_range(-0.05, 0.05), 0.08, 0.70),
		"leaf_form": String(bank.get("leaf_form", "column")),
		"leaf_length": clampi(int(bank.get("leaf_length", 4)) + randi_range(-1, 1), 2, 14),
		"max_roots": clampi(int(bank.get("max_roots", 6)), 3, 14),
		"generation": int(bank.get("generation", 0)) + 1,
		"parent_lineage": String(bank.get("plant_name", "Reseed")),
		"parent_keys": bank.get("parent_keys", []).duplicate(),
		"plant_name": "",
	}
	return _apply_library_guided_plant_tuning({
		"ramp": ramp_b, "generation": int(bank.get("generation", 0)) + 1, "seed_config": cfg_b})


func _mutate_bank_genome(raw: Dictionary, organism_type: String) -> Dictionary:
	if raw == null or raw.is_empty():
		return {}
	var g: Dictionary = raw.duplicate(true)
	g["organism_type"] = organism_type
	g["generation"] = int(g.get("generation", 0)) + 1
	g["sex"] = randi() % 2
	match organism_type:
		"fish":
			g["base_color"] = _mutate_color(g.get("base_color", Color8(90, 140, 180)), 0.10)
			g["accent_color"] = _mutate_color(g.get("accent_color", Color8(180, 190, 210)), 0.08)
			g["tail_color"] = _mutate_color(g.get("tail_color", g.get("accent_color", Color8(180, 190, 210))), 0.08)
			g["max_age_s"] = clampf(float(g.get("max_age_s", 240.0)) * randf_range(0.95, 1.12), 120.0, 520.0)
			g["max_speed"] = clampf(float(g.get("max_speed", 1.4)) * randf_range(0.95, 1.10), 0.55, 3.0)
			g["jaw_claw_size"] = clampf(float(g.get("jaw_claw_size", 0.0)) + randf_range(-0.10, 0.14), 0.0, 1.2)
			g["size_potential"] = clampf(float(g.get("size_potential", 1.0)) + randf_range(-0.08, 0.12), 0.6, 2.4)
			g = _apply_library_guided_fish_tuning(g)
		"shrimp":
			g["base_color"] = _mutate_color(g.get("base_color", Color8(180, 90, 70)), 0.14)
			g["accent_color"] = _mutate_color(g.get("accent_color", Color8(245, 220, 200)), 0.08)
			g["adult_voxel_scale"] = clampf(float(g.get("adult_voxel_scale", 0.10)) + randf_range(-0.01, 0.015), 0.07, 0.30)
			g["max_age_s"] = clampf(float(g.get("max_age_s", 360.0)) * randf_range(0.95, 1.12), 160.0, 620.0)
			g["max_speed"] = clampf(float(g.get("max_speed", 0.85)) * randf_range(0.95, 1.08), 0.45, 1.45)
			g["claw_size"] = clampf(float(g.get("claw_size", 0.25)) + randf_range(-0.12, 0.16), 0.0, 1.2)
			g["body_length_factor"] = clampf(float(g.get("body_length_factor", 1.0)) + randf_range(-0.12, 0.14), 0.75, 1.7)
			g = _apply_library_guided_shrimp_tuning(g)
		"snail":
			g["shell_color"] = _mutate_color(g.get("shell_color", Color8(135, 44, 176)), 0.10)
			g["shell_size"] = clampf(float(g.get("shell_size", 1.0)) + randf_range(-0.05, 0.08), 0.65, 1.6)
			if randf() < 0.08:
				var shapes: Array = ["turbo", "trochus", "nassarius", "apple"]
				g["shell_shape"] = String(shapes[randi() % shapes.size()])
			g = _apply_library_guided_snail_tuning(g)
	return g


# Bottleneck scar (#38): a lineage rescued from the brink carries the genetic
# cost of inbreeding — reduced fecundity and the occasional minor deformity —
# so a population crash leaves a visible mark even after recovery.
func _apply_bottleneck_scar(genome: Dictionary, organism_type: String) -> Dictionary:
	if genome.is_empty():
		return genome
	var g: Dictionary = genome
	match organism_type:
		"fish":
			g["fecundity"] = clampf(float(g.get("fecundity", 0.6)) * 0.7, 0.0, 1.0)
			if randf() < 0.25:
				g["body_elongation"] = clampf(
					float(g.get("body_elongation", 1.0)) * randf_range(0.85, 1.15), 0.7, 1.6)
		"shrimp":
			g["max_age_s"] = clampf(float(g.get("max_age_s", 360.0)) * 0.9, 120.0, 620.0)
		"snail":
			g["shell_size"] = clampf(float(g.get("shell_size", 1.0)) * randf_range(0.9, 1.0), 0.6, 1.6)
	return g


func _update_resilience_bank() -> void:
	var best_fish: Fish = _pick_elite_fish()
	if best_fish != null and best_fish.has_method("get_saved_genome"):
		_resilience_bank["fish"] = best_fish.get_saved_genome().duplicate(true)
	var best_shrimp: Shrimp = _pick_elite_shrimp()
	if best_shrimp != null and best_shrimp.has_method("get_saved_genome"):
		_resilience_bank["shrimp"] = best_shrimp.get_saved_genome().duplicate(true)
	var best_snail: Node3D = _pick_elite_snail()
	if best_snail != null and best_snail.has_method("get_saved_genome"):
		_resilience_bank["snail"] = best_snail.get_saved_genome().duplicate(true)
	var best_plant: Plant = _pick_elite_plant()
	if best_plant != null and best_plant.has_method("get_plant_genome"):
		_resilience_bank["plant"] = best_plant.get_plant_genome().duplicate(true)


func _spawn_resilience_genome(genome: Dictionary, organism_type: String) -> bool:
	if genome.is_empty():
		return false
	var w: Node = world_node()
	if w == null or not w.has_method("spawn_library_entry"):
		return false
	return not not w.spawn_library_entry(genome, organism_type)


func _spawn_resilience_plant(seed_data: Dictionary) -> bool:
	if seed_data.is_empty():
		return false
	var w: Node = world_node()
	if w == null or not w.has_method("spawn_seedling"):
		return false
	var xz: Vector2 = Vector2.ZERO
	if w.has_method("sample_xz_in_tank"):
		xz = w.sample_xz_in_tank(0.55)
	var sub_y: float = float(w.get("SUBSTRATE_DEPTH")) if w.get("SUBSTRATE_DEPTH") != null else substrate_top_y
	var pos: Vector3 = Vector3(xz.x, sub_y, xz.y)
	w.spawn_seedling(pos, seed_data.get("ramp", []), int(seed_data.get("generation", 1)), seed_data.get("seed_config", {}))
	return true


func _try_resilience_seed() -> bool:
	var fish_live: int = _count_live_fish()
	var shrimp_live: int = _count_live_shrimp()
	var snail_counts: Dictionary = _count_snails_and_eggs()
	var snails_live: int = int(snail_counts.get("snails", 0))
	var snail_eggs: int = int(snail_counts.get("eggs", 0))
	var plant_live: int = plants.size()
	var plant_biomass: int = total_plant_biomass

	var spawned: bool = false
	# Only rescue lineages that still have survivors — no respawn from zero.
	if fish_live > 0 and fish_live <= RESILIENCE_FISH_FLOOR \
			and eggs.size() <= 1 and randf() < RESILIENCE_RESCUE_CHANCE:
		spawned = _spawn_resilience_genome(
			_apply_bottleneck_scar(_make_resilience_fish_genome(), "fish"), "fish")
		if spawned:
			log_story_event("A late-born fry survives the bottleneck — the line holds on.")

	if not spawned:
		if shrimp_live > 0 and shrimp_live <= RESILIENCE_SHRIMP_FLOOR \
				and randf() < RESILIENCE_RESCUE_CHANCE:
			spawned = _spawn_resilience_genome(
				_apply_bottleneck_scar(_make_resilience_shrimp_genome(), "shrimp"), "shrimp")
			if spawned:
				log_story_event("A lone berried shrimp releases her last brood — the colony rebuilds.")

	if not spawned:
		if snails_live > 0 and snails_live <= RESILIENCE_SNAIL_FLOOR \
				and snail_eggs < RESILIENCE_MAX_SNAIL_EGGS \
				and randf() < RESILIENCE_RESCUE_CHANCE:
			spawned = _spawn_resilience_genome(
				_apply_bottleneck_scar(_make_resilience_snail_genome(), "snail"), "snail")
			if spawned:
				log_story_event("A snail egg hitchhiked in on a leaf — a new clutch appears.")

	if not spawned:
		if plant_live == 0 and randf() < RESILIENCE_WIND_SEED_CHANCE:
			spawned = _spawn_resilience_plant(_make_resilience_plant_seed())
			if spawned:
				log_story_event("Wind-blown spore — a lone plant colonizes bare substrate.")
		elif plant_live > 0 and plant_live < RESILIENCE_PLANT_FLOOR \
				and plant_biomass < RESILIENCE_PLANT_BIOMASS_FLOOR \
				and randf() < RESILIENCE_RESCUE_CHANCE * 1.5:
			spawned = _spawn_resilience_plant(_make_resilience_plant_seed())

	if spawned and fish_live < RESILIENCE_FISH_FLOOR:
		var w: Node = world_node()
		if w != null:
			var xz: Vector2 = Vector2.ZERO
			if w.has_method("sample_xz_in_tank"):
				xz = w.sample_xz_in_tank(0.45)
			var fy: float = 6.3
			var water_h: Variant = w.get("WATER_HEIGHT")
			if water_h != null:
				fy = float(water_h) - 0.12
			_spawn_waste(Vector3(xz.x, fy, xz.y), 0.22, WasteParticle.KIND_FOOD)

	return spawned


func _run_evolution_burst(dt: float) -> void:
	# Visual succession pulse: periodically spawn a clustered burst of mutated
	# plant/coral descendants so morphology turnover is visible on minute scales.
	_evo_burst_timer = maxf(0.0, _evo_burst_timer - dt)
	if _evo_burst_timer > 0.0:
		return
	# Keep cadence dynamic: stronger algae bloom => faster community turnover.
	_evo_burst_timer = EVO_BURST_INTERVAL_S * (0.70 if bloom_intensity > 0.55 else 1.0)
	var seed_data: Dictionary = _make_resilience_plant_seed()
	if seed_data.is_empty():
		return
	var w: Node = world_node()
	if w == null or not w.has_method("spawn_seedling"):
		return
	# Bursts are succession, not stocking: they used to bypass the plant
	# ceiling (spawn_seedling only checks it for autonomous spread), adding
	# ~3 plants every 24 s for as long as the tank ran.
	if SimGate.plants_at_capacity(w):
		return
	var is_saltwater: bool = false
	var sw: Variant = w.get("_active_substrate_profile")
	if sw is Dictionary:
		is_saltwater = not not (sw as Dictionary).get("is_saltwater", false)
	var center: Vector2 = Vector2.ZERO
	if w.has_method("_pick_ecology_site"):
		var half_d: float = float(w.get("TANK_HALF_D")) if w.get("TANK_HALF_D") != null else 4.0
		center = w._pick_ecology_site(
			is_saltwater, -half_d * 0.82, half_d * 0.82, 0.35, 0.45)
	elif w.has_method("sample_xz_in_tank"):
		center = w.sample_xz_in_tank(0.45)
	var base_ramp: Array = seed_data.get("ramp", []).duplicate(true)
	var base_cfg: Dictionary = seed_data.get("seed_config", {}).duplicate(true)
	var cluster_n: int = randi_range(EVO_BURST_CLUSTER_MIN, EVO_BURST_CLUSTER_MAX)
	for i in cluster_n:
		var child_ramp: Array = base_ramp.duplicate(true)
		for j in child_ramp.size():
			child_ramp[j] = _mutate_color(child_ramp[j], 0.10 + bloom_intensity * 0.06)
		var child_cfg: Dictionary = base_cfg.duplicate(true)
		# Marks the child as self-propagated so spawn_seedling applies the
		# plant ceiling and drops it on a crowded site instead of relocating.
		child_cfg["autonomous_spread"] = true
		# Mutation is symmetric: the old always-upward multipliers ratcheted
		# every lineage to max growth rate and height over a long session.
		child_cfg["growth_rate"] = clampf(
			float(child_cfg.get("growth_rate", 0.18)) * randf_range(0.88, 1.14),
			0.08, 0.62)
		child_cfg["max_height"] = clampi(
			int(child_cfg.get("max_height", 14)) + randi_range(-3, 3), 5, 48)
		child_cfg["sway_amplitude"] = clampf(
			float(child_cfg.get("sway_amplitude", 0.18)) + randf_range(0.00, 0.10),
			0.02, 0.80)
		var ang: float = randf() * TAU
		var rad: float = randf_range(0.18, 1.10)
		var p := Vector3(center.x + cos(ang) * rad, substrate_top_y, center.y + sin(ang) * rad)
		w.spawn_seedling(p, child_ramp, int(seed_data.get("generation", 1)) + 1, child_cfg)


func _run_ecosystem_diary(dt: float) -> void:
	# Headline the Walstad cycles — bloom, crash, booms, busts, and balance.
	_diary_pulse_t = maxf(0.0, _diary_pulse_t - dt)
	var fish_n: int = fish.size()
	var shrimp_n: int = shrimp.size()
	var snail_n: int = snail_count
	var algae_n: int = algae.size()
	var plant_n: int = plants.size()
	var biomass: int = total_plant_biomass
	var n_total: float = substrate.total_above_baseline() if substrate != null else 0.0
	var o2: float = dissolved_o2
	var bloom: float = bloom_intensity
	var morph_d: int = 0
	var morph_seen: Dictionary = {}
	for f in fish:
		if not is_instance_valid(f):
			continue
		var ml: String = f.morph_label()
		if ml != f.species and not morph_seen.has(ml):
			morph_seen[ml] = true
			morph_d += 1

	# --- Extinction headlines (true zeros — no resilience from nothing) ---
	if fish_n == 0 and eggs.is_empty():
		if not _logged_fish_extinct:
			_logged_fish_extinct = true
			log_story_event("Fish extirpated — the tank runs without predators.")
	elif fish_n > 4:
		_logged_fish_extinct = false
	if shrimp_n == 0:
		if not _logged_shrimp_extinct:
			_logged_shrimp_extinct = true
			log_story_event("Shrimp colony collapsed — detritus loop thinning.")
	elif shrimp_n > 8:
		_logged_shrimp_extinct = false
	if snail_n == 0:
		if not _logged_snail_extinct:
			_logged_snail_extinct = true
			log_story_event("Snail grazers gone — algae may surge unchecked.")
	elif snail_n > 6:
		_logged_snail_extinct = false
	if plant_n == 0 and biomass == 0:
		if not _logged_plant_extinct:
			_logged_plant_extinct = true
			log_story_event("Plant cover lost — bare Walstad substrate cycling alone.")
	elif plant_n > 12:
		_logged_plant_extinct = false

	# --- Bloom phase transitions ---
	var phase: int = 0
	if bloom >= 0.52:
		phase = 2
	elif bloom >= 0.22:
		phase = 1
	elif _diary_bloom_phase >= 2 and bloom < 0.14:
		phase = 3
	if phase != _diary_bloom_phase:
		match phase:
			1:
				if _diary_bloom_phase == 0:
					log_story_event("Nutrients climbing — algae bloom beginning (N %.1f, plants %d)." % [n_total, plant_n])
			2:
				log_story_event("Green-water phase — bloom peak (algae %d, intensity %.0f%%)." % [algae_n, bloom * 100.0])
			3:
				log_story_event("Plants outcompeting the bloom — green water clearing (biomass %d)." % biomass)
		if phase != 3:
			_diary_bloom_phase = phase
		else:
			_diary_bloom_phase = 0

	# --- O₂ stress / recovery ---
	if o2 < 0.38 and not _diary_o2_stressed:
		_diary_o2_stressed = true
		log_story_event("Dissolved O₂ dipping — surface gas exchange struggling (%.0f%%)." % (o2 * 100.0))
	elif o2 > 0.62 and _diary_o2_stressed:
		_diary_o2_stressed = false
		log_story_event("O₂ recovering — photosynthesis catching up with respiration.")

	# --- Population milestones (log once per threshold crossed) ---
	for threshold in [25, 50, 100, 200, 400]:
		if shrimp_n >= threshold and _diary_milestone_shrimp < threshold:
			_diary_milestone_shrimp = threshold
			log_story_event("Shrimp colony swelling — %d adults and fry in the water column." % shrimp_n)
	for threshold in [8, 15, 30, 60]:
		if fish_n >= threshold and _diary_milestone_fish < threshold:
			_diary_milestone_fish = threshold
			log_story_event("Fish population at %d — territory and predation shaping the web." % fish_n)

	# --- Generation depth ---
	var max_gen: int = 0
	for f in fish:
		if is_instance_valid(f):
			max_gen = maxi(max_gen, int(f.get("generation")))
	for s in shrimp:
		if is_instance_valid(s):
			max_gen = maxi(max_gen, int(s.get("generation")))
	for threshold in [10, 25, 50, 100, 200]:
		if max_gen >= threshold and _diary_milestone_gen < threshold:
			_diary_milestone_gen = threshold
			log_story_event("Lineages deepening — generation %d reached in the tank." % max_gen)

	# --- New morphs discovered ---
	if morph_d > _diary_last_morph_distinct and _diary_last_morph_distinct > 0:
		log_story_event("New morphs drifting in the gene pool (+%d distinct forms)." % (morph_d - _diary_last_morph_distinct))
	_diary_last_morph_distinct = morph_d

	# --- Periodic Walstad pulse (every ~4 sim-minutes) ---
	if _diary_pulse_t > 0.0:
		return
	_diary_pulse_t = randf_range(210.0, 300.0)
	var pulse: String = _compose_walstad_pulse(
		fish_n, shrimp_n, snail_n, plant_n, algae_n, biomass, n_total, o2, bloom)
	log_story_event(pulse)


func _compose_walstad_pulse(fish_n: int, shrimp_n: int, snail_n: int, plant_n: int,
		algae_n: int, biomass: int, n_total: float, o2: float, bloom: float) -> String:
	# One scannable sentence capturing the tank's current ecological character.
	if bloom > 0.45 and plant_n < 40:
		return "Walstad pulse: cycling tank — bloom %.0f%%, sparse planting, N %.1f." % [bloom * 100.0, n_total]
	if biomass > 1200 and bloom < 0.2:
		return "Walstad pulse: mature jungle — biomass %d, %d plants, O₂ %.0f%%." % [biomass, plant_n, o2 * 100.0]
	if shrimp_n > fish_n * 3 and fish_n < 12:
		return "Walstad pulse: invertebrate-dominated — %d shrimp, %d fish, snails %d." % [shrimp_n, fish_n, snail_n]
	if fish_n > 20 and shrimp_n < fish_n:
		return "Walstad pulse: predator-forward — %d fish hunting %d shrimp." % [fish_n, shrimp_n]
	if algae_n < 5 and snail_n > 20:
		return "Walstad pulse: grazers keeping algae thin — snails %d, algae %d." % [snail_n, algae_n]
	if n_total > 6.0 and bloom > 0.3:
		return "Walstad pulse: nutrient-rich water — N %.1f, algae %d, plants %d." % [n_total, algae_n, plant_n]
	return "Walstad pulse: %d fish, %d shrimp, %d plants, biomass %d, bloom %.0f%%." % [
		fish_n, shrimp_n, plant_n, biomass, bloom * 100.0]


func _log_growth_debug(dt: float) -> void:
	var cfg: Node = _cfg_cache if _cfg_cache != null else AppServices.tank_config()
	if cfg == null or not bool(cfg.get("debug_growth_logging")):
		return
	_growth_debug_timer += dt
	if _growth_debug_timer < 10.0:
		return
	_growth_debug_timer = 0.0
	var spv_samples: Array = []
	var rate_samples: Array = []
	var factor_keys: Array[String] = [
		"nutrient_mult", "f_nutrient", "lim_light", "f_etiolation", "lim_co2",
		"f_starch", "softmin_core", "succession_mult", "growth_curve_mult",
	]
	var factor_samples: Dictionary = {}
	for k in factor_keys:
		factor_samples[k] = []
	for p in plants:
		if not is_instance_valid(p) or not p.has_method("get_growth_inspector"):
			continue
		var diag: Dictionary = p.get_growth_inspector().get("diag", {})
		if diag.is_empty():
			continue
		spv_samples.append(float(diag.get("seconds_per_voxel", 99.0)))
		rate_samples.append(float(diag.get("effective_rate", 0.0)))
		for k in factor_keys:
			factor_samples[k].append(float(diag.get(k, 0.0)))
	if spv_samples.is_empty():
		return
	spv_samples.sort()
	rate_samples.sort()
	var mid: float = spv_samples[spv_samples.size() >> 1]
	var mid_rate: float = rate_samples[rate_samples.size() >> 1]
	var median_factors: Dictionary = {}
	for k in factor_keys:
		var arr: Array = factor_samples[k]
		arr.sort()
		median_factors[k] = arr[arr.size() >> 1]
	_growth_debug_last = {
		"median_seconds_per_voxel": mid,
		"min_seconds_per_voxel": spv_samples[0],
		"max_seconds_per_voxel": spv_samples[spv_samples.size() - 1],
		"median_effective_rate": mid_rate,
		"median_factors": median_factors,
		"sample_count": spv_samples.size(),
	}
	print("[growth] median %.1fs/voxel (min %.1f max %.1f, n=%d) rate=%.4f softmin=%.2f N=%.2f L=%.2f eti=%.2f CO2=%.2f starch=%.2f succ=%.2f" % [
		mid, spv_samples[0], spv_samples[spv_samples.size() - 1], spv_samples.size(),
		mid_rate,
		float(median_factors.get("softmin_core", 0.0)),
		float(median_factors.get("f_nutrient", 0.0)),
		float(median_factors.get("lim_light", 0.0)),
		float(median_factors.get("f_etiolation", 0.0)),
		float(median_factors.get("lim_co2", 0.0)),
		float(median_factors.get("f_starch", 0.0)),
		float(median_factors.get("succession_mult", 0.0)),
	])


func get_growth_debug_last() -> Dictionary:
	return _growth_debug_last.duplicate()


func _maybe_flora_growth_digest() -> void:
	var day_n: int = int(sim_day())
	if day_n == _flora_digest_day or day_n < 2:
		return
	_flora_digest_day = day_n
	var tallest: Plant = null
	var tallest_h: int = 0
	var carpet_cover: int = 0
	for p in plants:
		if not is_instance_valid(p):
			continue
		if p.current_height > tallest_h:
			tallest_h = p.current_height
			tallest = p
		if p.is_carpet:
			carpet_cover += p.biomass()
	var lines: PackedStringArray = []
	if tallest != null and tallest_h > 6:
		var nm: String = tallest.common_name if tallest.common_name != "" else tallest.plant_name
		if nm != "":
			lines.append("Day %d: the %s reached midwater." % [day_n, nm])
	if carpet_cover > 80:
		lines.append("Day %d: the carpet has covered a third of the floor." % day_n)
	for line in lines:
		log_story_event(line)


func _emit_stats() -> void:
	_maybe_flora_growth_digest()
	# Re-filter here: _emit_stats runs at 1Hz
	# filter. Between two _tick calls, the engine may actually delete a
	# queue_freed Fish/Plant; the array still holds the stale ref. Iterating
	# without is_instance_valid causes "previously freed" crashes after long
	# runs with high mortality.
	_reconcile_shrimp_registry()
	var snails_container: Node3D = ensure_snails_root()
	var total_biomass: int = 0
	var n_adults: int = 0
	var n_juveniles: int = 0
	var n_fry: int = 0
	# Track emergent sub-species via fish.morph_label(). A fish whose
	# skeleton genes still match its species template returns plain
	# "species"; a drifted one returns "species sp. <tags>". morph_drifted
	# counts only the second kind, so HUD reads "morphs +N" when N
	# lineages have actually diverged.
	var morphs: Dictionary = {}
	var morph_drifted: int = 0
	# Tracked across fish + shrimp + snails. Declared here so the single fish
	# pass below folds in generation (was a second full fish loop).
	var max_gen: int = 0
	for f in fish:
		if not is_instance_valid(f):
			continue
		if f.maturity == Fish.MATURITY_ADULT or f.maturity == Fish.MATURITY_SENESCENT:
			n_adults += 1
		elif f.maturity == Fish.MATURITY_JUVENILE:
			n_juveniles += 1
		elif f.maturity == Fish.MATURITY_FRY:
			n_fry += 1
		max_gen = maxi(max_gen, int(f.generation))
		var ml: String = f.morph_label()
		if ml != f.species:
			# Count distinct drifted labels (not individuals).
			if not morphs.has(ml):
				morph_drifted += 1
		morphs[ml] = int(morphs.get(ml, 0)) + 1
	for p in plants:
		if not is_instance_valid(p):
			continue
		total_biomass += p.biomass()
	var flora_health_sum: float = 0.0
	var flora_growth_sum: float = 0.0
	var flora_n: int = 0
	for p in plants:
		if not is_instance_valid(p):
			continue
		flora_n += 1
		var hf: Variant = p.get("_health_smooth")
		flora_health_sum += clampf(float(hf) if hf != null else 1.0, 0.0, 1.0)
		if p.has_method("get_growth_inspector"):
			var insp: Dictionary = p.get_growth_inspector()
			var diag: Dictionary = insp.get("diag", {})
			flora_growth_sum += float(diag.get("effective_rate", 0.0))
	var flora_avg_health: float = flora_health_sum / float(maxi(1, flora_n))
	var flora_avg_growth: float = flora_growth_sum / float(maxi(1, flora_n))
	var shrimp_adults: int = 0
	var shrimp_juveniles: int = 0
	var shrimp_fry: int = 0
	var shrimp_total: int = 0
	for sh in shrimp:
		if not is_instance_valid(sh):
			continue
		shrimp_total += 1
		if sh.maturity == Shrimp.MATURITY_ADULT:
			shrimp_adults += 1
		elif sh.maturity == Shrimp.MATURITY_FRY:
			shrimp_fry += 1
		max_gen = maxi(max_gen, int(sh.generation))
	# Snails: peek at the children of snails_root - they don't live in a
	# typed array on SimDriver. Count adults vs babies via the per-snail
	# is_baby flag set by snail.gd.
	var snail_total: int = 0
	var snail_adults: int = 0
	var snail_babies: int = 0
	if snails_container != null:
		for s in snails_container.get_children():
			if not is_instance_valid(s) or s.is_queued_for_deletion():
				continue
			# Only count nodes that look like snails (have a generation field +
			# is_baby property). Skip stray markers / decoration / egg sacs.
			if s.get("generation") == null:
				continue
			snail_total += 1
			if s.get("is_baby") == true:
				snail_babies += 1
			else:
				snail_adults += 1
			max_gen = maxi(max_gen, int(s.get("generation")))
	var s: Dictionary = {
		"fish_total": fish.size(),
		"fish_adults": n_adults,
		"fish_juveniles": n_juveniles,
		"fish_fry": n_fry,
		"eggs": eggs.size(),
		"shrimp_total": shrimp_total,
		"shrimp_adults": shrimp_adults,
		"shrimp_juveniles": shrimp_juveniles,
		"shrimp_fry": shrimp_fry,
		"snails_total": snail_total,
		"snails_adults": snail_adults,
		"snails_babies": snail_babies,
		"algae_clusters": algae.size(),
		"max_generation": max_gen,
		"morph_count": morphs.size(),
		"morph_distinct": morph_drifted,
		"plants_alive": plants.size(),
		"plant_total_biomass": total_biomass,
		"flora_avg_health": flora_avg_health,
		"flora_avg_growth": flora_avg_growth,
		"growth_debug": _growth_debug_last.duplicate(),
		"fish_carrying_capacity": fish_carrying_capacity(),
		"fish_stocking_ratio": fish_stocking_ratio(),
		"waste_particles": waste.size(),
		"substrate_nutrients_total": substrate.total_above_baseline() if substrate else 0.0,
		"dissolved_o2": dissolved_o2,
		"daylight": daylight(),
		"night_breath_inhale": daylight() < 0.28,
		"ammonia": water_chemistry.ammonia,
		"nitrite": water_chemistry.nitrite,
		"nitrate": water_chemistry.nitrate,
		"cycle_phase": water_chemistry.cycle_phase,
		"cycle_label": _cycle_label_for_hud(),
		"bacteria_colony": water_chemistry.bacteria_colony,
		"alkalinity_proxy": water_chemistry.alkalinity_proxy,
		"reef_nutrients": water_chemistry.reef_nutrients,
		"is_saltwater": _is_saltwater_tank(),
		"effective_warmth": _tank_warmth_sample(),
		"floater_coverage": _floater_coverage(),
		"floater_count": _floater_count(),
		"bloom_intensity": bloom_intensity,
		"bloom_pressure": float(tank_vitals.get("bloom_pressure", bloom_intensity)),
		"tank_age_s": tank_age_s,
		"sim_day": sim_day(),
		"sim_day_label": sim_day_label(),
		"hud_mode": hud_ecology_mode(),
		"trophic_recycle_pct": float(tank_vitals.get("trophic_recycle_pct", 0.0)),
		"trophic_recycle_hour_pct": float(tank_vitals.get("trophic_recycle_hour_pct", 0.0)),
		"cycle_banner": WaterChemistry.phase_banner(water_chemistry.cycle_phase, sim_day()),
		"aeration_fixture": aeration_fixture,
		"reef_bleach_level": _max_reef_bleach(),
		# Living-balance readouts surfaced in the water-detail panel.
		"ph": water_chemistry.ph,
		"dissolved_co2": water_chemistry.dissolved_co2,
		"kh": water_chemistry.kh,
		"gh": water_chemistry.gh,
		"iron": water_chemistry.iron,
		"toxic_nh3": water_chemistry.toxic_ammonia,
		"stability": stability,
		"filter_clog": _filter_clog,
		"day_phase": day_phase,
	}
	var _care_stats: Dictionary = {
		"dissolved_o2": s["dissolved_o2"],
		"fish_stocking_ratio": s["fish_stocking_ratio"],
		"ammonia": s["ammonia"],
		"nitrite": s["nitrite"],
		"waste_particles": s["waste_particles"],
		"algae_clusters": s["algae_clusters"],
		"plant_total_biomass": s["plant_total_biomass"],
		"bloom_intensity": s["bloom_intensity"],
		"is_saltwater": s["is_saltwater"],
	}
	if s.has("reef_bleach_level"):
		_care_stats["reef_bleach_level"] = s["reef_bleach_level"]
	if s.has("alkalinity_proxy"):
		_care_stats["alkalinity_proxy"] = s["alkalinity_proxy"]
	if s.has("effective_warmth"):
		_care_stats["effective_warmth"] = s["effective_warmth"]
	s["tank_care_mood"] = KeeperCare.mood_score(_care_stats)
	s["tank_care_tier"] = KeeperCare.tier_label(KeeperCare.tier_from_stats(_care_stats))
	# Capture this snapshot into the ring buffer so chip-tap sparklines have
	# a 2-minute history to draw. _emit_stats fires at 1 Hz so HISTORY_LEN
	# entries = HISTORY_LEN seconds of history. Cheap (one append + maybe a
	# pop_front per metric per second).
	_push_history_sample(s)
	stats_changed.emit(s)
	print_verbose("[walstad_loom] ", s)


# ---- Population history ring buffer ----
#
# 120-second rolling window of the headline stat values, sampled at the
# 1 Hz _emit_stats cadence. main.gd reads this when the user taps a chip
# in the top HUD and renders it as a sparkline so you can see boom-bust
# population cycles visually instead of having to remember the last
# value you saw. Keys mirror chip ids where reasonable.
const HISTORY_LEN: int = 120
var population_history: Dictionary = {
	"fish_total": [],
	"shrimp_total": [],
	"snails_total": [],
	"algae_clusters": [],
	"plants_alive": [],
	"plant_total_biomass": [],
	"substrate_nutrients_total": [],
	"dissolved_o2": [],
	"ammonia": [],
	"nitrite": [],
	"nitrate": [],
	"bloom_intensity": [],
	"waste_particles": [],
	"cycle_phase": [],
	# Living-balance history: the stability curve (#76) and the CO2 half of the
	# breathing curve (#22) so chip-tap sparklines can plot them.
	"stability": [],
	"dissolved_co2": [],
}


func _push_history_sample(stats: Dictionary) -> void:
	for key in population_history.keys():
		var arr: Array = population_history[key]
		arr.append(stats.get(key, 0))
		if arr.size() > HISTORY_LEN:
			arr.pop_front()


# ---- Tank story log ----
#
# Append-only diary of meaningful events: first egg laid, first hatch,
# first death, breeding pair formed, speciation event, algae bloom,
# crash, etc. Each entry is `{"t": sim-seconds, "text": "..."}`. Capped
# at MAX_STORY_EVENTS so a long-running tank doesn't bloat the save.
# Read by main.gd's story dialog (tap "Menu" → "Story") so the player
# can scroll back through the tank's history.
const MAX_STORY_EVENTS: int = 200
var story_events: Array = []
# First-time-only flags so the diary doesn't repeat the same headline
# every time the event fires.
var _logged_first_egg: bool = false
var _logged_first_hatch: bool = false
var _logged_first_death: bool = false
# One-shot story event flag for cyanobacteria appearance — the iconic "smelly
# water" indicator gets a single contextual log on first sighting.
var _logged_first_cyano: bool = false


func log_story_event(text: String, skip_notification: bool = false, subject_id: String = "") -> void:
	var entry: Dictionary = {
		"t": elapsed_runtime_s,
		"tank_age_s": tank_age_s,
		"sim_day": sim_day_label(),
		"day_phase": day_phase,
		"text": text,
		"skip_notification": skip_notification,
		"subject_id": subject_id,
	}
	_StoryChronicleBufferScript.append(entry)
	_maybe_guardian_journal_from_story(text)
	# Trigger an ambient plink so the player hears a story beat even if
	# the dialog is closed.
	var amb: Node = _ambient_audio()
	if amb != null and amb.has_method("play_aquarium_event"):
		amb.play_aquarium_event("story", 0.72)


# ============================================================================
# SAVE / LOAD
# ============================================================================
# save_state() walks every entity, mints ids where missing, and returns a
# JSON-serializable Dictionary. load_state(d) does the inverse, spawning
# entities in dependency order: substrate first, then plants (fish reference
# plants for breeding), then creatures, then transient particles, then
# resolving cross-references in a final pass.

const SAVE_STATE_VERSION: int = 6


func save_state() -> Dictionary:
	_StoryChronicleBufferScript.flush()
	# Fish.to_save_dict() reads save_mind_delta() during the entity walk below.
	if save_mind_delta():
		pass
	# Mint ids for any entity that doesn't have one yet.
	_ensure_ids()
	# Drop favorites whose creature is gone so the persisted set stays bounded.
	_prune_dead_favorites()
	# Substrate type is included in the sim header so we can detect saltwater
	# ↔ freshwater swaps on load (those produce ecologically incompatible
	# plant lists — corals can't live in freshwater, vice versa). If the
	# loaded value doesn't match TankConfig.substrate_type at load time, the
	# loader bails and lets world.gd do a fresh initial spawn instead.
	var cfg := AppServices.tank_config()
	var cfg_substrate: String = String(cfg.substrate_type) if cfg != null else ""
	# Stocking preset goes in the save header too. Substrate alone wasn't
	# enough to invalidate the save on preset change — switching e.g.
	# Community → Tetra School left both at "aquasoil", the compatibility
	# check passed, and load_state restored the old community fish instead
	# of letting the new preset's stocking spawn. TankSaves.is_active_save_compatible
	# now checks this field too.
	var cfg_preset: String = String(cfg.tank_preset) if cfg != null else ""
	var out: Dictionary = {
		"version": SAVE_STATE_VERSION,
		"saved_unix": int(Time.get_unix_time_from_system()),
		"sim": {
			"time_scale": time_scale,
			"day_phase": day_phase,
			"tank_seed": tank_seed,
			"dissolved_o2": dissolved_o2,
			"aeration_air_rate": aeration_air_rate,
			"aeration_flow_rate": aeration_flow_rate,
			"aeration_fixture": aeration_fixture,
			"elapsed_runtime_s": elapsed_runtime_s,
			"tank_age_s": tank_age_s,
			"next_entity_id": _next_entity_id,
			"substrate_type": cfg_substrate,
			"tank_preset": cfg_preset,
			# Feed-time history — persisted so the player's feeding schedule
			# survives across sessions. Without this, anticipation resets to
			# zero on every reload and never builds up.
			"feed_time_history": _feed_time_history.duplicate(),
			# Long-arc state (H8): legacy stats, day milestones, equipment age,
			# stability curve.
			"tank_legacy": tank_legacy.duplicate(true),
			"milestone_flags": _milestone_flags.duplicate(true),
			"filter_media_age_s": _filter_media_age_s,
			"filter_clog": _filter_clog,
			"stability": stability,
			# LOOM #251: the tank's remembered vitals (long ring + normals).
			"tank_vitals_model": _tank_vitals.to_dict(),
			"guardian_arc": _guardian_arc.duplicate(true),
			"guardian_id": _guardian_id,
			"guardian_journal": _guardian_journal.duplicate(true),
			"guardian_predecessor_journal": _guardian_predecessor_journal.duplicate(true),
			"guardian_predecessor_name": _guardian_predecessor_name,
			"guardian_predecessor_bio": _guardian_predecessor_bio,
			"guardian_predecessor_moniker": _guardian_predecessor_moniker,
			"guardian_predecessor_memories": _guardian_predecessor_memories,
			"fish_journals": _fish_journals.duplicate(true),
			"fish_legacies": _fish_legacies.duplicate(true),
			"voice_caches": _export_voice_caches(),
			"tank_mind": TankMind.to_dict(self),
			"colony_mind": ColonyMind.to_dict(self),
			"night_runtime": _export_night_runtime(),
			"away_dream_count": _away_dream_count,
		},
		"substrate": substrate.to_save_dict() if substrate != null else {},
		"plants": [],
		"fish": [],
		"shrimp": [],
		"snails": [],
		"snail_eggs": [],
		"trumpet_snails": [],
		"fish_eggs": [],
		"waste": [],
		"algae": [],
		"clams": [],
		"discovered_species": _get_discovered_species_for_save(),
		"story_events": story_events.duplicate(true),
		"trophic_ledger": trophic_ledger.duplicate(true),
		# Player-starred individuals (Residents panel). _ensure_ids() above
		# guarantees every favorited creature already has a stable id.
		"favorites": favorite_ids.keys(),
		"primary_favorite": primary_favorite_id,
	}
	if water_chemistry != null:
		out["water_chemistry"] = water_chemistry.to_save_dict()
	for p in plants:
		if is_instance_valid(p):
			out["plants"].append(p.to_save_dict())
	out["plant_fragments"] = []
	for frag in plant_fragments:
		if is_instance_valid(frag) and frag.has_method("to_save_dict"):
			out["plant_fragments"].append(frag.to_save_dict())
	for f in fish:
		if is_instance_valid(f):
			out["fish"].append(f.to_save_dict())
	for sh in shrimp:
		if is_instance_valid(sh):
			out["shrimp"].append(sh.to_save_dict())
	if snails_root != null:
		for sn in snails_root.get_children():
			if not is_instance_valid(sn) or sn.is_queued_for_deletion():
				continue
			# Snail eggs and adult snails both live under snails_root; tell
			# them apart by script path. snail_egg has its own apply_save_dict
			# but doesn't extend Snail.
			var script: Script = sn.get_script()
			var path: String = script.resource_path if script != null else ""
			if path.ends_with("/snail.gd"):
				if sn.has_method("to_save_dict"):
					out["snails"].append(sn.to_save_dict())
			elif path.ends_with("/trumpet_snail.gd"):
				out["trumpet_snails"].append(sn.to_save_dict())
			elif path.ends_with("/snail_egg.gd"):
				if sn.has_method("to_save_dict"):
					out["snail_eggs"].append(sn.to_save_dict())
	for e in eggs:
		if is_instance_valid(e):
			out["fish_eggs"].append(e.to_save_dict())
	for w in waste:
		if is_instance_valid(w):
			out["waste"].append(w.to_save_dict())
	for a in algae:
		if is_instance_valid(a) and a.has_method("to_save_dict"):
			out["algae"].append(a.to_save_dict())
	for cl in clams:
		if is_instance_valid(cl) and cl.has_method("to_save_dict"):
			out["clams"].append(cl.to_save_dict())
	# Floating surface plants live on World (not in plants[]). Persist them so
	# custom Creature-Creator floaters survive a reload.
	var w_save: Node = world_node()
	if w_save != null and w_save.has_method("floaters_to_save"):
		out["floaters"] = w_save.floaters_to_save()
	if w_save != null and w_save.has_method("ambient_to_save"):
		out["world_ambient"] = w_save.ambient_to_save()
	return out


# Snapshot of SpeciesLibrary.tank_entries for inclusion in state.json. Returns
# an empty array if the autoload isn't available (defensive — see comment on
# _record_species_discovery).
func _get_discovered_species_for_save() -> Array:
	var lib := AppServices.species_library()
	if lib == null:
		return []
	return lib.get_tank_entries()


# Assign a fresh id to any entity that hasn't been minted yet. Idempotent:
# already-assigned ids are left untouched.
func _ensure_ids() -> void:
	for f in fish:
		if is_instance_valid(f) and String(f.id) == "":
			f.id = mint_id()
	for s in shrimp:
		if is_instance_valid(s) and String(s.id) == "":
			s.id = mint_id()
	for p in plants:
		if is_instance_valid(p) and String(p.id) == "":
			p.id = mint_id()
	if snails_root != null:
		for sn in snails_root.get_children():
			if is_instance_valid(sn) and sn.get("id") != null and String(sn.id) == "":
				sn.id = mint_id()


# Restore the entire sim from a saved Dictionary. world.gd's `loading_from_save`
# branch ensures _spawn_initial_* didn't run, so the scene is currently a
# bare tank (glass, substrate grid, aeration). We populate it.
func load_state(d: Dictionary) -> void:
	var save_ver: int = int(d.get("version", 0))
	if save_ver != SAVE_STATE_VERSION and save_ver < SAVE_STATE_VERSION:
		push_warning("[walstad_loom] save version mismatch; got %s, expected %d." % [save_ver, SAVE_STATE_VERSION])

	# 0. Restore species discoveries BEFORE any spawn happens. Spawn helpers
	# in load_state bypass register_fish (no double-recording risk), but we
	# want the library populated before the panel can open during load.
	var lib := AppServices.species_library()
	if lib != null:
		lib.set_tank_entries(d.get("discovered_species", []))

	# 1. SimDriver scalars (these need to be set before entities tick).
	var sim_d: Dictionary = d.get("sim", {})
	day_phase = float(sim_d.get("day_phase", day_phase))
	tank_seed = int(sim_d.get("tank_seed", tank_seed))
	rng.reset(tank_seed)
	dissolved_o2 = float(sim_d.get("dissolved_o2", dissolved_o2))
	# Legacy save fields — TankConfig is authoritative; resync after restore.
	aeration_air_rate = float(sim_d.get("aeration_air_rate", aeration_air_rate))
	aeration_flow_rate = float(sim_d.get("aeration_flow_rate", aeration_flow_rate))
	aeration_fixture = String(sim_d.get("aeration_fixture", aeration_fixture))
	sync_aeration_from_config(true)
	elapsed_runtime_s = float(sim_d.get("elapsed_runtime_s", 0.0))
	var has_tank_age: bool = sim_d.has("tank_age_s")
	if has_tank_age:
		tank_age_s = float(sim_d.get("tank_age_s", 0.0))
	else:
		tank_age_s = 0.0
	_next_entity_id = int(sim_d.get("next_entity_id", _next_entity_id))
	var saved_story: Variant = d.get("story_events", null)
	if saved_story is Array:
		story_events = (saved_story as Array).duplicate(true)
	var saved_trophic: Variant = d.get("trophic_ledger", null)
	if saved_trophic is Dictionary:
		trophic_ledger = (saved_trophic as Dictionary).duplicate(true)
	var saved_fth: Variant = sim_d.get("feed_time_history", null)
	if saved_fth is Array:
		_feed_time_history = (saved_fth as Array).duplicate()
	var saved_legacy: Variant = sim_d.get("tank_legacy", null)
	if saved_legacy is Dictionary:
		tank_legacy = (saved_legacy as Dictionary).duplicate(true)
	var saved_milestones: Variant = sim_d.get("milestone_flags", null)
	if saved_milestones is Dictionary:
		_milestone_flags = (saved_milestones as Dictionary).duplicate(true)
	_filter_media_age_s = float(sim_d.get("filter_media_age_s", 0.0))
	_filter_clog = float(sim_d.get("filter_clog", 0.0))
	stability = float(sim_d.get("stability", 1.0))
	_tank_vitals.from_dict(sim_d.get("tank_vitals_model", null))
	var saved_guardian_arc: Variant = sim_d.get("guardian_arc", null)
	if saved_guardian_arc is Dictionary:
		_guardian_arc = (saved_guardian_arc as Dictionary).duplicate(true)
	_guardian_id = String(sim_d.get("guardian_id", ""))
	var saved_gjournal: Variant = sim_d.get("guardian_journal", null)
	if saved_gjournal is Array:
		_guardian_journal = (saved_gjournal as Array).duplicate(true)
	var saved_pjournal: Variant = sim_d.get("guardian_predecessor_journal", null)
	if saved_pjournal is Array:
		_guardian_predecessor_journal = (saved_pjournal as Array).duplicate(true)
	_guardian_predecessor_name = String(sim_d.get("guardian_predecessor_name", ""))
	_guardian_predecessor_bio = String(sim_d.get("guardian_predecessor_bio", ""))
	_guardian_predecessor_moniker = String(sim_d.get("guardian_predecessor_moniker", ""))
	var saved_pmem: Variant = sim_d.get("guardian_predecessor_memories", null)
	if saved_pmem is PackedStringArray:
		_guardian_predecessor_memories = saved_pmem as PackedStringArray
	elif saved_pmem is Array:
		_guardian_predecessor_memories = PackedStringArray(saved_pmem)
	var saved_fj: Variant = sim_d.get("fish_journals", null)
	if saved_fj is Dictionary:
		_fish_journals = (saved_fj as Dictionary).duplicate(true)
	var saved_fl: Variant = sim_d.get("fish_legacies", null)
	if saved_fl is Array:
		_fish_legacies = (saved_fl as Array).duplicate(true)
	_import_voice_caches(sim_d.get("voice_caches", {}))
	TankMind.from_dict(self, sim_d.get("tank_mind", null))
	ColonyMind.from_dict(self, sim_d.get("colony_mind", null))
	_tank_mind = TankMind.ensure(self)
	_import_night_runtime(sim_d.get("night_runtime", null))
	_away_dream_count = int(sim_d.get("away_dream_count", 0))
	_ensure_guardian_arc()
	if water_chemistry != null:
		water_chemistry.apply_save_dict(d.get("water_chemistry", {}), save_ver)
	if not has_tank_age and save_ver < SAVE_STATE_VERSION and water_chemistry != null:
		match water_chemistry.cycle_phase:
			WaterChemistry.CyclePhase.ESTABLISHED:
				tank_age_s = WaterChemistry.SIM_DAY_S * 21.0
			WaterChemistry.CyclePhase.NITRITE_SPIKE:
				tank_age_s = WaterChemistry.SIM_DAY_S * 5.0
			WaterChemistry.CyclePhase.AMMONIA_SPIKE:
				tank_age_s = WaterChemistry.SIM_DAY_S * 2.0
			WaterChemistry.CyclePhase.CYCLING:
				tank_age_s = WaterChemistry.SIM_DAY_S * 1.0
			_:
				tank_age_s = 0.0

	# 2. Substrate (re-init was already done by world; overwrite nutrients).
	if substrate != null and d.has("substrate"):
		substrate.apply_save_dict(d["substrate"])

	# 3. Plants. Build the id→Node map as we go so post-load ref resolution
	# can find them.
	var id_map: Dictionary = {}
	for plant_dict in d.get("plants", []):
		var p: Plant = _spawn_plant_from_dict(plant_dict)
		if p != null:
			plants.append(p)
			_track_plant_clock(p)
			id_map[String(p.id)] = p

	for frag_dict in d.get("plant_fragments", []):
		var frag := PlantFragment.new()
		if plants_root != null:
			plants_root.add_child(frag)
		if not frag.finished.is_connected(_on_plant_fragment_finished):
			frag.finished.connect(_on_plant_fragment_finished)
		frag.apply_save_dict(frag_dict)
		plant_fragments.append(frag)

	# 4. Algae.
	for alga_dict in d.get("algae", []):
		var a: Node = _spawn_algae_from_dict(alga_dict)
		if a != null:
			algae.append(a)

	# 4b. Clams.
	for clam_dict in d.get("clams", []):
		var cl: Node = _spawn_clam_from_dict(clam_dict)
		if cl != null:
			id_map[String(cl.id)] = cl

	# 5. Fish.
	for fish_dict in d.get("fish", []):
		var f: Fish = _spawn_fish_from_dict(fish_dict)
		if f != null:
			fish.append(f)
			id_map[String(f.id)] = f

	# 6. Shrimp.
	for sh_dict in d.get("shrimp", []):
		var sh: Shrimp = _spawn_shrimp_from_dict(sh_dict)
		if sh != null:
			shrimp.append(sh)
			id_map[String(sh.id)] = sh

	# 7. Snails + snail eggs (children of snails_root).
	_snail_grid.clear()
	for ts_dict in d.get("trumpet_snails", []):
		_spawn_trumpet_from_dict(ts_dict)
	for sn_dict in d.get("snails", []):
		# Older builds mixed the trumpet's two-field snapshot into snails.
		if sn_dict.size() == 2 and sn_dict.has("age") and sn_dict.has("pos"):
			_spawn_trumpet_from_dict(sn_dict)
			continue
		var sn: Node3D = _spawn_snail_from_dict(sn_dict)
		if sn != null:
			id_map[String(sn.id)] = sn
	for se_dict in d.get("snail_eggs", []):
		_spawn_snail_egg_from_dict(se_dict)

	# 8. Fish eggs.
	for egg_dict in d.get("fish_eggs", []):
		var e: FishEgg = _spawn_fish_egg_from_dict(egg_dict)
		if e != null:
			eggs.append(e)

	# 9. Waste.
	for waste_dict in d.get("waste", []):
		var w: WasteParticle = _spawn_waste_from_dict(waste_dict)
		if w != null:
			waste.append(w)

	# 9b. Floating surface plants (stored on World, not in plants[]).
	var w_load: Node = world_node()
	if w_load != null and w_load.has_method("restore_floaters"):
		w_load.restore_floaters(d.get("floaters", null))
	if w_load != null and w_load.has_method("restore_ambient"):
		w_load.restore_ambient(d.get("world_ambient", {}))
	if save_ver < SAVE_STATE_VERSION and not d.has("world_ambient"):
		if w_load != null and w_load.has_method("backfill_legacy_ambient"):
			w_load.backfill_legacy_ambient(tank_age_s)

	# 10. Cross-reference pass: resolve partner_id → partner Node refs.
	_resolve_refs(d, id_map)

	sync_species_discoveries()

	# Clamp every restored entity — saves from box tanks or pre-clamp builds
	# can land outside curved (cylinder / sphere) walls.
	_clamp_loaded_entities()

	# 11b. Residents: restore favorites and start tracking loaded creatures.
	# load_state spawns creatures without calling register_*, so wire their
	# tree_exiting here; otherwise creature_removed would never fire for them.
	favorite_ids.clear()
	for fid in d.get("favorites", []):
		favorite_ids[String(fid)] = true
	primary_favorite_id = String(d.get("primary_favorite", ""))
	track_all_living()
	favorites_changed.emit()
	if _guardian_companion_enabled():
		call_deferred("_ensure_guardian")

	# 11. Finally, restore time_scale. We do this LAST because some entity
	# init paths read time_scale and we want them to see a stable state.
	time_scale = SaveHelpers._num(sim_d.get("time_scale", 1.0), 1.0)
	if not is_finite(time_scale) or time_scale < 0.0:
		time_scale = 1.0
	if w_load != null and w_load.has_method("flush_chemistry_visuals"):
		w_load.call("flush_chemistry_visuals")

	# "Previously on the tank" recap. When the gap since the last save is
	# meaningful (≥ 15 min real time) and the AI is enabled+narrating, ask
	# Ollama to compose a one-liner about what changed during the absence.
	# Offline path: log a built-in line so the player at least sees the
	# gap acknowledged ("You were away for 3 hours — the tank kept ticking").
	var saved_unix: int = int(d.get("saved_unix", 0))
	if saved_unix > 0:
		var gap_s: int = int(Time.get_unix_time_from_system()) - saved_unix
		if gap_s >= 900:  # 15 min
			NightWatch.simulate_away_gap(self, gap_s)
			set_night_rt_f("return_grace_s", clampf(float(gap_s) / 120.0, 25.0, 90.0))
			_apply_continuity_return_beats()
			_emit_away_recap(gap_s)


# Compose a "you were away for X" line. Tries Ollama first (when chronicle
# is on); falls back to a built-in human-readable description. Either way
# the result flows into the existing story_events log.
func _emit_away_recap(gap_s: int) -> void:
	var human_gap: String = _format_gap_human(gap_s)
	var g: Fish = _find_guardian_fish()
	var summary: String = _away_recap_summary(gap_s)
	var extras: Dictionary = MakeItThere.away_recap_extras(
			gap_s, stability, int(tank_legacy.get("crashes", 0)), _away_dream_count, _guardian_arc)
	extras.merge(NightWatch.away_summary_extra(self, gap_s))
	extras["away_summary"] = summary
	# COMMS #241 — claim return ceremony so welcome_back is suppressed.
	var host: Node = null
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		host = (ml as SceneTree).current_scene
	if host != null and host.has_method("claim_return_ceremony"):
		host.call("claim_return_ceremony", "away")
	if g != null and _guardian_companion_enabled():
		GuardianMind.record_player_action(_guardian_arc, "away_recap",
				"you were away for %s" % human_gap)
		_journal_append("While you were away for %s: %s" % [human_gap, summary],
				"away_recap", "", "event")
		if float(_guardian_arc.get("speak_cd", 0.0)) <= 0.0:
			_guardian_arc["_away_gap"] = human_gap
			_guardian_arc["_away_summary"] = summary
			var ctx_extra: Dictionary = extras.duplicate(true)
			ctx_extra["gap_human"] = human_gap
			ctx_extra["gap_s"] = gap_s
			ctx_extra["fish_count"] = fish.size()
			ctx_extra["shrimp_count"] = shrimp.size()
			_speak_guardian(g, "away_recap", "", ctx_extra)
		if host != null:
			var ob: Variant = host.get("_onboarding")
			if ob != null and ob.has_method("show_away_recap_card"):
				ob.call("show_away_recap_card", human_gap, summary)
		_away_dream_count = 0
		return
	# Snapshot stats the LLM can talk about: counts of living creatures,
	# how many bio'd fish (proxy for "named individuals"), tank cycle phase.
	var ai_d: Node = AppServices.ai_director()
	var ai_on: bool = ai_d != null and bool(ai_d.enabled) and bool(ai_d.chronicle_enabled) \
		and int(ai_d.conn_state) == int(ai_d.ConnState.OK)
	if not ai_on:
		# Away summary (#94): the tank lived independently while you were gone —
		# note that it managed (or weathered a scare) so its autonomy reads.
		var tail: String = "The tank kept itself going."
		if int(tank_legacy.get("crashes", 0)) > 0 and stability > 0.5:
			tail = "It weathered a rough patch and steadied itself."
		elif fish.size() > int(tank_legacy.get("peak_fish", 0)) - 1 and fish.size() > 0:
			tail = "Everyone's still here, holding steady."
		log_story_event("You were away for %s. %s" % [human_gap, tail])
		if host != null:
			var ob2: Variant = host.get("_onboarding")
			if ob2 != null and ob2.has_method("show_away_recap_card"):
				ob2.call("show_away_recap_card", human_gap, tail)
		return
	var named: int = 0
	for f in fish:
		if is_instance_valid(f) and f.get("fish_name") != null \
				and String(f.fish_name) != "":
			named += 1
	ai_d.note_event("away_recap", "Player returned after %s. %d fish, %d shrimp, %d named individuals. Water O2 %.0f%%." % [
		human_gap, fish.size(), shrimp.size(), named,
		clampf(dissolved_o2 / 1.2, 0.0, 1.0) * 100.0,
	])
	# Force a flush so the line appears immediately rather than waiting
	# for the next 18 s batch window — the recap reads as stale otherwise.
	if ai_d.has_method("_flush_chronicle"):
		ai_d._flush_chronicle()


func _away_recap_summary(gap_s: int) -> String:
	# SENTIENCE_THE_SPARK #96 — one grounded away event from logged tank state.
	var logged: PackedStringArray = TankMind.away_recap_lines(self)
	if not logged.is_empty():
		return "while you were away: %s" % str(logged[0])
	var tier: String = MakeItThere.away_recap_tier(gap_s)
	var tail: String = "the tank kept itself going"
	if int(tank_legacy.get("crashes", 0)) > 0 and stability > 0.5:
		tail = "it weathered a rough patch and steadied itself"
	elif fish.size() > 0:
		tail = "everyone held steady — %d fish, %d shrimp still here" % [fish.size(), shrimp.size()]
	if _away_dream_count > 0:
		tail += " — %d dream%s in the dark" % [_away_dream_count, "s" if _away_dream_count != 1 else ""]
	if daylight() < 0.32 or (day_phase > 0.65 and day_phase < 0.88):
		tail = "you returned in the dark — " + tail
	var tm: Dictionary = TankMind.ensure(self)
	var stream: String = str(tm.get("stream", ""))
	if stream != "":
		tail += " — %s" % stream
	elif str(tm.get("self_summary", "")) != "":
		tail += " — %s" % str(tm.get("self_summary", ""))
	if tier == "chapter":
		return "a quiet chapter: %s" % tail
	return tail


static func _format_gap_human(s: int) -> String:
	if s < 3600:
		var m: int = int(round(s / 60.0))
		return "%d minutes" % m
	if s < 86400:
		var h: float = float(s) / 3600.0
		return "%.1f hours" % h
	var d: float = float(s) / 86400.0
	return "%.1f days" % d


func _clamp_loaded_entities() -> void:
	for f in fish:
		if is_instance_valid(f):
			_clamp_fish_territory(f)
	for sh in shrimp:
		if is_instance_valid(sh):
			_clamp_entity_to_bounds(sh, 0.22, 0.04)
	for e in eggs:
		if is_instance_valid(e):
			_clamp_entity_to_bounds(e, 0.22, 0.06)
	for w_part in waste:
		if is_instance_valid(w_part):
			_clamp_entity_to_bounds(w_part, 0.18, 0.04)
	if snails_root != null:
		for sn in snails_root.get_children():
			if is_instance_valid(sn) and sn is Node3D:
				if sn.has_method("reclamp_to_footprint"):
					sn.reclamp_to_footprint()
				else:
					_clamp_entity_to_bounds(sn as Node3D, 0.28, 0.06, 0.10)
	# Ground plants: re-anchor crowns to the sculpted terrain surface after load
	# or tank resize. Epiphytes/corals keep their saved attach height.
	var w: Node = world_node()
	for p in plants:
		if not is_instance_valid(p) or p.is_epiphyte or p is Coral:
			continue
		p._clamp_root_to_footprint()
	if w != null:
		for a in algae:
			if not is_instance_valid(a) or not (a is Node3D):
				continue
			var g: Vector3 = (a as Node3D).global_position
			var floor_y: float = SimGate.column_surface_y(w, g.x, g.z, substrate_top_y)
			(a as Node3D).global_position = Vector3(g.x, floor_y + 0.02, g.z)


# ---- Spawn helpers (one per entity type) ----

func _spawn_plant_from_dict(d: Dictionary) -> Plant:
	if plants_root == null:
		return null
	var subclass: String = String(d.get("subclass", "plant"))
	var p: Plant = null
	match subclass:
		"spiral_plant":
			p = SpiralPlant.new()
		"branch_plant":
			p = BranchPlant.new()
		"coral":
			p = Coral.new()
		_:
			p = Plant.new()
	plants_root.add_child(p)
	p.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
	p.apply_save_dict(d)
	return p


func _spawn_algae_from_dict(d: Dictionary) -> Node:
	if algae_root == null:
		return null
	var a := Algae.new()
	algae_root.add_child(a)
	a.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
	a.apply_save_dict(d)
	return a


func _spawn_clam_from_dict(d: Dictionary) -> Node:
	if clams_root == null:
		# Fall back to fauna_root so saved clams aren't dropped on load when
		# the world hasn't built the dedicated container yet.
		if fauna_root == null:
			return null
		clams_root = fauna_root
	var cl_script: Script = load("res://scripts/clam.gd")
	if cl_script == null:
		return null
	var cl: Node = cl_script.new()
	clams_root.add_child(cl)
	cl.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
	cl.sim = self
	if cl.has_method("apply_save_dict"):
		cl.apply_save_dict(d)
	clams.append(cl)
	return cl


func _spawn_fish_from_dict(d: Dictionary) -> Fish:
	if fauna_root == null:
		return null
	var f := Fish.new()
	fauna_root.add_child(f)
	f.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
	f.sim = self
	f.apply_save_dict(d)
	restore_fish_journal(f)
	return f


func _spawn_shrimp_from_dict(d: Dictionary) -> Shrimp:
	if fauna_root == null:
		return null
	var sh := Shrimp.new()
	fauna_root.add_child(sh)
	sh.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
	sh.sim = self
	sh.apply_save_dict(d)
	return sh


func _spawn_trumpet_from_dict(d: Dictionary) -> void:
	var container := ensure_snails_root()
	if container == null:
		return
	var trumpet := preload("res://scripts/trumpet_snail.gd").new()
	trumpet.sim = self
	trumpet.substrate_top_y = substrate_top_y
	trumpet.apply_save_dict(d)
	container.add_child(trumpet)
	trumpet.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)


func _spawn_snail_from_dict(d: Dictionary) -> Node3D:
	var snails_parent: Node3D = ensure_snails_root()
	if snails_parent == null:
		return null
	var snail_script := load("res://scripts/snail.gd")
	if snail_script == null:
		return null
	var sn: Node3D = snail_script.new()
	sn.snail_name = str(d.get("snail_name", ""))
	snails_parent.add_child(sn)
	sn.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
	if sn.has_method("apply_save_dict"):
		sn.apply_save_dict(d)
	SimGate._build_snail_body(world_node(), sn)
	if sn.has_method("get_saved_genome"):
		_record_organism_discovery(sn.get_saved_genome())
	return sn


func _spawn_snail_egg_from_dict(d: Dictionary) -> Node3D:
	var snails_parent: Node3D = ensure_snails_root()
	if snails_parent == null:
		return null
	var egg_script := load("res://scripts/snail_egg.gd")
	if egg_script == null:
		return null
	var se: Node3D = egg_script.new()
	se.apply_save_dict(d)
	snails_parent.add_child(se)
	se.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
	return se


func _spawn_fish_egg_from_dict(d: Dictionary) -> FishEgg:
	if fauna_root == null:
		return null
	var e := FishEgg.new()
	fauna_root.add_child(e)
	e.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
	e.apply_save_dict(d)
	return e


func _spawn_waste_from_dict(d: Dictionary) -> WasteParticle:
	if waste_root == null:
		return null
	var w := _acquire_waste()
	w.global_position = SaveHelpers.array_to_vec3(d.get("pos", []), Vector3.ZERO)
	w.apply_save_dict(d)
	return w


# Second pass — every entity has been spawned and has its id assigned. Now
# walk again and resolve cross-refs (partner_id strings → Node references).
func _resolve_refs(saved: Dictionary, id_map: Dictionary) -> void:
	var fish_saves: Array = saved.get("fish", [])
	for i in mini(fish.size(), fish_saves.size()):
		var f: Fish = fish[i]
		if is_instance_valid(f) and f.has_method("resolve_refs"):
			f.resolve_refs(fish_saves[i], id_map)
	var shrimp_saves: Array = saved.get("shrimp", [])
	for i in mini(shrimp.size(), shrimp_saves.size()):
		var sh: Shrimp = shrimp[i]
		if is_instance_valid(sh) and sh.has_method("resolve_refs"):
			sh.resolve_refs(shrimp_saves[i], id_map)


# ---- Narrow public SimDriver APIs (Item 35) ----

func clamp_loaded_entities() -> void:
	_clamp_loaded_entities()


func tank_warmth_sample() -> float:
	return _tank_warmth_sample()


func set_spark_atmosphere(vespers: bool, night_cathedral: bool) -> void:
	_spark_vespers = vespers
	_spark_night_cathedral = night_cathedral


func set_spark_calm(value: float) -> void:
	_spark_calm = value
