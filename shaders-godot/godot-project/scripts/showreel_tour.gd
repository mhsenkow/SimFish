extends RefCounted

# Multi-tank cinematic showreel for store video + in-app discovery.
#
# Cycles curated ScenarioPicker templates through a hidden dedicated slot,
# with capture_mode on so state.json is never written. Persist only the
# reel index / pause flag in user://showreel.cfg so scene reloads continue
# the tour. Esc / Exit returns to the tank shelf.

const STATE_PATH := "user://showreel.cfg"
const SLOT_NAME := "Showreel"
const META_FLAG := "showreel"
const ENV_FLAG := "WALSTAD_SHOWREEL"
const FLAG_FILE := "user://showreel.flag"

# Store-video pace: ~16 s of cinema per tank × 10 scenes ≈ 3 minutes/loop,
# plus settle fades. Order is visual variety — planted, stone, Dutch reds,
# tall discus, blackwater mood, reef, hex angels, current, jelly, ruins.
const REEL: Array[Dictionary] = [
	{"id": "nature_aquarium", "dwell_s": 17.0},
	{"id": "iwagumi", "dwell_s": 15.0},
	{"id": "dutch_competition", "dwell_s": 16.0},
	{"id": "discus_cathedral", "dwell_s": 18.0},
	{"id": "betta_blackwater", "dwell_s": 16.0},
	{"id": "clownfish_tang_reef", "dwell_s": 17.0},
	{"id": "angelfish_pillar", "dwell_s": 16.0},
	{"id": "hillstream_rapid", "dwell_s": 15.0},
	{"id": "jelly_cylinder", "dwell_s": 15.0},
	{"id": "sunken_ruins", "dwell_s": 17.0},
]

const DEFAULT_DWELL_S := 16.0
const SETTLE_PAD_S := 2.5


static func wants_autostart() -> bool:
	return OS.get_environment(ENV_FLAG) == "1" \
			or FileAccess.file_exists(FLAG_FILE)


static func is_active() -> bool:
	return bool(_load().get("active", false))


static func is_paused() -> bool:
	return bool(_load().get("paused", false))


static func set_paused(on: bool) -> void:
	var st: Dictionary = _load()
	if not bool(st.get("active", false)):
		return
	st["paused"] = on
	_save(st)


static func index() -> int:
	return int(_load().get("index", 0))


static func scene_count() -> int:
	return REEL.size()


static func current_entry() -> Dictionary:
	var n: int = REEL.size()
	if n <= 0:
		return {}
	return REEL[posmod(index(), n)]


static func current_scenario_id() -> String:
	return String(current_entry().get("id", ""))


static func dwell_seconds(entry: Dictionary = {}) -> float:
	var e: Dictionary = entry if not entry.is_empty() else current_entry()
	return maxf(8.0, float(e.get("dwell_s", DEFAULT_DWELL_S)))


static func scenario_by_id(scenario_id: String) -> Dictionary:
	for sc in ScenarioPicker.SCENARIOS:
		if String(sc.get("id", "")) == scenario_id:
			return sc
	return {}


static func current_scenario() -> Dictionary:
	return scenario_by_id(current_scenario_id())


static func title_for_current() -> String:
	var sc: Dictionary = current_scenario()
	return String(sc.get("name", "walstad loom"))


static func tagline_for_current() -> String:
	var sc: Dictionary = current_scenario()
	return String(sc.get("tagline", ""))


static func progress_label() -> String:
	var n: int = scene_count()
	if n <= 0:
		return ""
	return "%d / %d" % [posmod(index(), n) + 1, n]


static func start(cfg: Node = null, saves: Node = null) -> bool:
	cfg = cfg if cfg != null else AppServices.tank_config()
	saves = saves if saves != null else AppServices.tank_saves()
	if cfg == null or saves == null or REEL.is_empty():
		return false
	var slot: int = _ensure_slot(saves)
	var st := {
		"active": true,
		"paused": false,
		"index": 0,
		"slot": slot,
		"started_unix": int(Time.get_unix_time_from_system()),
	}
	_save(st)
	return _apply_index(cfg, saves, 0, slot)


static func stop(cfg: Node = null) -> void:
	cfg = cfg if cfg != null else AppServices.tank_config()
	var st: Dictionary = _load()
	st["active"] = false
	st["paused"] = false
	_save(st)
	if cfg != null:
		cfg.set("capture_mode", false)


static func advance(cfg: Node = null, saves: Node = null, delta: int = 1) -> bool:
	cfg = cfg if cfg != null else AppServices.tank_config()
	saves = saves if saves != null else AppServices.tank_saves()
	if cfg == null or saves == null or REEL.is_empty():
		return false
	var st: Dictionary = _load()
	if not bool(st.get("active", false)):
		return false
	var slot: int = int(st.get("slot", 0))
	if slot <= 0:
		slot = _ensure_slot(saves)
		st["slot"] = slot
	var next_i: int = posmod(int(st.get("index", 0)) + delta, REEL.size())
	st["index"] = next_i
	st["paused"] = false
	_save(st)
	return _apply_index(cfg, saves, next_i, slot)


static func resume_into_active_slot(cfg: Node = null, saves: Node = null) -> bool:
	# Called when main boots and the reel is already active (scene advance).
	cfg = cfg if cfg != null else AppServices.tank_config()
	saves = saves if saves != null else AppServices.tank_saves()
	if cfg == null or saves == null or not is_active():
		return false
	var st: Dictionary = _load()
	var slot: int = int(st.get("slot", 0))
	if slot <= 0:
		slot = _ensure_slot(saves)
		st["slot"] = slot
		_save(st)
	# Slot already holds this scene's config from the previous advance;
	# just ensure capture_mode and active slot line up.
	if int(saves.active_slot) != slot:
		cfg.switch_to_slot(slot)
	cfg.set("capture_mode", true)
	return true


static func is_showreel_slot(meta: Dictionary) -> bool:
	return bool(meta.get(META_FLAG, false)) \
			or String(meta.get("name", "")) == SLOT_NAME


static func filter_shelf_tanks(tanks: Array) -> Array:
	var out: Array = []
	for entry in tanks:
		if entry is Dictionary and is_showreel_slot(entry as Dictionary):
			continue
		out.append(entry)
	return out


static func _apply_index(cfg: Node, saves: Node, idx: int, slot: int) -> bool:
	var entry: Dictionary = REEL[posmod(idx, REEL.size())]
	var sid: String = String(entry.get("id", ""))
	var scenario: Dictionary = scenario_by_id(sid)
	if scenario.is_empty():
		push_warning("[Showreel] missing scenario id '%s'" % sid)
		return false
	cfg.switch_to_slot(slot)
	ScenarioPicker.apply_scenario(scenario, cfg)
	cfg.set("capture_mode", true)
	if saves.has_method("clear_active_state"):
		saves.clear_active_state()
	saves.update_tank_meta(slot, {
		"name": "%s · %s" % [SLOT_NAME, String(scenario.get("name", sid))],
		META_FLAG: true,
		"last_opened_unix": int(Time.get_unix_time_from_system()),
	})
	if cfg.has_method("save_to_disk"):
		cfg.save_to_disk()
	return true


static func _ensure_slot(saves: Node) -> int:
	var listed: Array = saves.list_tanks()
	for entry in listed:
		if entry is Dictionary and is_showreel_slot(entry as Dictionary):
			return int((entry as Dictionary).get("slot", 0))
	var slot: int = int(saves.new_tank(SLOT_NAME))
	saves.update_tank_meta(slot, {META_FLAG: true, "name": SLOT_NAME})
	return slot


static func _load() -> Dictionary:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(STATE_PATH)
	if err != OK:
		return {"active": false, "paused": false, "index": 0, "slot": 0}
	return {
		"active": bool(cfg.get_value("showreel", "active", false)),
		"paused": bool(cfg.get_value("showreel", "paused", false)),
		"index": int(cfg.get_value("showreel", "index", 0)),
		"slot": int(cfg.get_value("showreel", "slot", 0)),
		"started_unix": int(cfg.get_value("showreel", "started_unix", 0)),
	}


static func _save(st: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(STATE_PATH)
	cfg.set_value("showreel", "active", bool(st.get("active", false)))
	cfg.set_value("showreel", "paused", bool(st.get("paused", false)))
	cfg.set_value("showreel", "index", int(st.get("index", 0)))
	cfg.set_value("showreel", "slot", int(st.get("slot", 0)))
	cfg.set_value("showreel", "started_unix", int(st.get("started_unix", 0)))
	cfg.save(STATE_PATH)
