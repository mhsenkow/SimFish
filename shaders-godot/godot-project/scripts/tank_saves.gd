# Tank slots manager.
#
# Owns the user://tanks/ directory tree. Each "tank" is a numbered slot
# (1, 2, 3, ...) holding:
#   tanks/<slot>/config.cfg     - the TankConfig fields for this tank
#   tanks/<slot>/meta.cfg       - name, accumulated_runtime_s, created_unix, last_opened_unix
#   tanks/<slot>/state.json     - full SimDriver snapshot (fish/plants/substrate/...)
#   tanks/<slot>/state.json.bak - previous good state, kept around for corruption recovery
#   tanks/<slot>/thumbnail.png  - last-save screenshot, shown on the menu card
#
# tanks/index.cfg lists known slots and the last-opened one so the menu can
# default-select the tank the player was just in.
#
# Registered as an Autoload so any scene can call TankSaves.list_tanks() etc.

extends Node

const TANKS_DIR := "user://tanks"
const INDEX_PATH := "user://tanks/index.cfg"
const LEGACY_CONFIG_PATH := "user://tank_config.cfg"
# Schema version of state.json. SaveMigrations owns the value and does the
# stamping/gating (BROAD_DIRECTIONS #4) — this alias exists because callers
# and docs referred to TankSaves.STATE_VERSION. It was previously a dead
# constant: declared, never written, never read.
const STATE_VERSION: int = SaveMigrations.CURRENT_VERSION
const MAX_JSON_BYTES: int = 52_428_800  # 50 MiB
const BACKUP_COUNT: int = 3

# The slot the menu chose; main.tscn reads this on _ready to know which
# state.json to load. Defaults to 1 so a fresh install always has something.
var active_slot: int = 1


func _ready() -> void:
	_ensure_dir(TANKS_DIR)
	_migrate_legacy_if_needed()
	_load_index()
	set_process(false)


# ---- Public API ----

# Returns Array[Dictionary], one per tank, sorted by last_opened_unix desc.
# Each dict has: { "slot": int, "name": String, "runtime_s": int,
# "created_unix": int, "last_opened_unix": int, "thumbnail_path": String }.
var _save_manager_script: Script = null

func _save_manager() -> Script:
	# Load after autoload initialization; SaveManager depends on TankConfig.
	if _save_manager_script == null:
		_save_manager_script = load("res://scripts/save_manager.gd")
	return _save_manager_script

func arm_write_poll() -> void:
	_save_manager()
	set_process(true)

func _process(_dt: float) -> void:
	if _save_manager_script == null:
		set_process(false)
		return
	_save_manager_script.poll_writes()
	if not _save_manager_script.has_pending_writes():
		set_process(false)

func _exit_tree() -> void:
	if _save_manager_script != null:
		_save_manager_script.flush_pending_writes()


func list_tanks() -> Array:
	var out: Array = []
	var d := DirAccess.open(TANKS_DIR)
	if d == null:
		return out
	d.list_dir_begin()
	while true:
		var entry: String = d.get_next()
		if entry == "":
			break
		if not d.current_is_dir():
			continue
		if not entry.is_valid_int():
			continue
		var slot: int = int(entry)
		var meta: Dictionary = _read_meta(slot)
		if meta.is_empty():
			continue
		meta["slot"] = slot
		meta["thumbnail_path"] = thumbnail_path(slot)
		meta["has_saved_state"] = FileAccess.file_exists(state_path(slot)) or FileAccess.file_exists(state_path(slot) + ".bak")
		out.append(meta)
	d.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary):
		return int(a.get("last_opened_unix", 0)) > int(b.get("last_opened_unix", 0)))
	return out


# Create an empty new slot. Caller is expected to immediately set TankConfig
# fields (the menu's "+ New tank" flow does this) and then save it.
# Returns the new slot id.
func new_tank(tank_name: String = "New tank") -> int:
	var slot: int = _next_free_slot()
	var dir: String = _slot_dir(slot)
	_ensure_dir(dir)
	var now: int = int(Time.get_unix_time_from_system())
	_write_meta(slot, {
		"name": tank_name,
		"runtime_s": 0,
		"created_unix": now,
		"last_opened_unix": now,
	})
	active_slot = slot
	_save_index()
	return slot


# Duplicate slot's config + meta (but not its state — a clone starts fresh
# with the same parameters but a new seed/spawn). Returns the new slot id.
func duplicate_tank(src_slot: int, new_name: String = "") -> int:
	_save_manager().flush_pending_writes()
	var src_dir: String = _slot_dir(src_slot)
	var src_meta: Dictionary = _read_meta(src_slot)
	var new_slot: int = _next_free_slot()
	var new_dir: String = _slot_dir(new_slot)
	_ensure_dir(new_dir)
	# Copy config.cfg (so the new tank starts with the same params).
	var cfg_src: String = src_dir + "/config.cfg"
	if FileAccess.file_exists(cfg_src):
		_copy_file(cfg_src, new_dir + "/config.cfg")
	var now: int = int(Time.get_unix_time_from_system())
	var label: String = new_name if new_name != "" else String(src_meta.get("name", "Tank")) + " (copy)"
	_write_meta(new_slot, {
		"name": label,
		"runtime_s": 0,
		"created_unix": now,
		"last_opened_unix": now,
	})
	active_slot = new_slot
	_save_index()
	return new_slot


# Remove a tank slot from disk. Irreversible — caller should confirm.
func delete_tank(slot: int) -> void:
	_save_manager().flush_pending_writes()
	var dir: String = _slot_dir(slot)
	_remove_dir_recursive(dir)
	if active_slot == slot:
		# Fall back to whatever the most-recent remaining tank is, or 1 if
		# nothing's left (a fresh blank slot will be created on next save).
		var rest: Array = list_tanks()
		active_slot = int(rest[0]["slot"]) if rest.size() > 0 else 1
	_save_index()


static func _remove_dir_recursive(path: String) -> void:
	var d := DirAccess.open(path)
	if d != null:
		d.list_dir_begin()
		while true:
			var entry: String = d.get_next()
			if entry == "":
				break
			if entry == "." or entry == "..":
				continue
			var child: String = path.path_join(entry)
			if d.current_is_dir():
				_remove_dir_recursive(child)
			else:
				var rerr: Error = d.remove(entry)
				if rerr != OK:
					push_warning("[TankSaves] failed to remove %s: err %d" % [child, rerr])
		d.list_dir_end()
	if DirAccess.dir_exists_absolute(path):
		var derr: Error = DirAccess.remove_absolute(path)
		if derr != OK:
			push_warning("[TankSaves] failed to remove dir %s: err %d" % [path, derr])


# Mark a slot active and persist that choice in the index.
func set_active(slot: int) -> void:
	_save_manager().flush_pending_writes()
	active_slot = slot
	# Touch last_opened so the menu sorts this one to the top next time.
	var meta: Dictionary = _read_meta(slot)
	meta["last_opened_unix"] = int(Time.get_unix_time_from_system())
	_write_meta(slot, meta)
	_save_index()


# ---- File-layout helpers (also used by TankConfig + main.gd) ----

func slot_dir(slot: int) -> String:
	return _slot_dir(slot)


func config_path(slot: int) -> String:
	return _slot_dir(slot) + "/config.cfg"


func state_path(slot: int) -> String:
	return _slot_dir(slot) + "/state.json"


func state_backup_path(slot: int) -> String:
	return _slot_dir(slot) + "/state.json.bak"


func thumbnail_path(slot: int) -> String:
	return _slot_dir(slot) + "/thumbnail.png"


# True if the active slot has a saved state.json on disk that can be
# restored. Used by world.gd to know whether to skip _spawn_initial_*.
func has_state_for_active_slot() -> bool:
	return FileAccess.file_exists(state_path(active_slot))


# Read just enough of the active slot's state.json to extract the saved
# substrate_type. Returns "" if no save exists or it's malformed. Used by
# world.gd to detect a substrate-type change between sessions (e.g. user
# switched a freshwater tank to ocean_sand via Settings) — when that
# happens, the saved freshwater plants don't make sense in the new tank
# and we want to discard them and respawn from scratch.
func peek_saved_substrate_type() -> String:
	var path: String = state_path(active_slot)
	if not FileAccess.file_exists(path):
		return ""
	var d: Dictionary = read_json(path)
	var sim_d: Dictionary = _saved_sim(d)
	return String(sim_d.get("substrate_type", ""))


# Same as peek_saved_substrate_type, but for tank_preset. Returns "" if the
# save predates the preset-in-header change (in which case the preset check
# in is_active_save_compatible is skipped — we don't want to invalidate
# legacy saves that just don't carry the field yet).
func peek_saved_preset() -> String:
	var path: String = state_path(active_slot)
	if not FileAccess.file_exists(path):
		return ""
	var d: Dictionary = read_json(path)
	var sim_d: Dictionary = _saved_sim(d)
	return String(sim_d.get("tank_preset", ""))


func _saved_sim(d: Dictionary) -> Dictionary:
	return d["sim"] if d.get("sim") is Dictionary else {}


func _saved_array(d: Dictionary, key: String) -> Array:
	return d[key] if d.get(key) is Array else []


# Only known ecological conflicts should retire a save. Leave unreadable
# and unsupported snapshots in place for SaveManager's recovery dialogs.
func is_active_save_compatible() -> bool:
	if not has_state_for_active_slot():
		return false
	return is_snapshot_compatible(read_json(state_path(active_slot)))


func is_snapshot_compatible(d: Dictionary) -> bool:
	var version: int = SaveMigrations.version_of(d)
	if d.is_empty() or version < 1 or version > SaveMigrations.CURRENT_VERSION:
		return true
	var sim: Dictionary = _saved_sim(d)
	var cfg := AppServices.tank_config()
	if cfg == null:
		return true  # can't validate, assume OK
	# Substrate mismatch — the original compatibility check. Saltwater corals
	# in a freshwater tank (or vice versa) make no ecological sense.
	var cur: String = String(cfg.substrate_type)
	var saved: String = str(sim.get("substrate_type", ""))
	if saved != "" and saved != cur:
		return false
	# Preset mismatch — if the player switched stocking presets (e.g.
	# Community → Tetra School) the saved fish list is stale. Without this
	# check, hitting Apply after a preset change reloaded the OLD fish and
	# the new preset's stocking never spawned, which read as "the preset
	# dropdown doesn't change anything". Empty saved_preset means a legacy
	# save predating this field — skip the check rather than invalidate it.
	var cur_preset: String = String(cfg.tank_preset)
	var saved_preset: String = str(sim.get("tank_preset", ""))
	if saved_preset != "" and saved_preset != cur_preset:
		return false
	# Ecological fallback (catches legacy saves that don't have substrate_type
	# in the file header). If the current substrate is saltwater but the
	# saved plants contain no corals, the save is from a freshwater spawn
	# that doesn't make sense in this tank. Same in reverse.
	var cur_is_salt: bool = _substrate_is_saltwater(cur)
	var save_has_coral := false
	var save_has_freshwater_plant := false
	for plant in _saved_array(d, "plants"):
		if plant is Dictionary:
			match plant.get("subclass", ""):
				"coral":
					save_has_coral = true
				"plant", "spiral_plant", "branch_plant":
					save_has_freshwater_plant = true
	if cur_is_salt and not save_has_coral and save_has_freshwater_plant:
		return false
	if not cur_is_salt and save_has_coral and not save_has_freshwater_plant:
		return false
	return _stocking_matches(d, cur_preset, cur)


# Saved fish/shrimp species must match the active preset's stocking dict.
# Catches saves where tank_preset was rewritten (e.g. by autosave) but fauna
# was never respawned — reef header with community glassdarts, etc.
func is_stocking_fauna_compatible(preset_key: String = "", substrate_type: String = "") -> bool:
	if not has_state_for_active_slot():
		return true
	var cfg := AppServices.tank_config()
	var p_key: String = preset_key
	if p_key == "":
		p_key = String(cfg.tank_preset) if cfg != null else ""
	var sub: String = substrate_type
	if sub == "":
		sub = String(cfg.substrate_type) if cfg != null else ""
	return _stocking_matches(read_json(state_path(active_slot)), p_key, sub)


func _stocking_matches(d: Dictionary, p_key: String, sub: String) -> bool:
	var preset: Dictionary = TankConfig.TANK_PRESETS.get(p_key, {})
	var stocking: Dictionary = preset.get("stocking", {})
	if stocking.is_empty():
		return true
	if d.is_empty():
		return true
	var allowed_fish: Array[String] = []
	for k in stocking.keys():
		if k != "shrimp":
			allowed_fish.append(String(k))
	# A fallback stand-in (TANK_PRESETS "stocking_fallback") is what actually
	# spawned when the authored species is missing, so its saves are valid.
	for v in preset.get("stocking_fallback", {}).values():
		allowed_fish.append(String(v))
	for f in _saved_array(d, "fish"):
		if not f is Dictionary:
			continue
		var species: String = _species_from_creature_save(f)
		if species != "" and species not in allowed_fish:
			return false
	var wants_shrimp: bool = stocking.has("shrimp") and int(stocking["shrimp"]) > 0
	if not wants_shrimp and _saved_array(d, "shrimp").size() > 0:
		return false
	var is_salt: bool = _substrate_is_saltwater(sub)
	if is_salt:
		for p in _saved_array(d, "plants"):
			if p is Dictionary:
				var subc: String = String(p.get("subclass", ""))
				if subc == "plant" or subc == "spiral_plant" or subc == "branch_plant":
					return false
	return true


func _species_from_creature_save(d: Dictionary) -> String:
	var species: String = String(d.get("species", ""))
	if species != "":
		return species
	var g: Variant = d.get("genome", {})
	if g is Dictionary:
		return String((g as Dictionary).get("species", ""))
	return ""


func _substrate_is_saltwater(sub_type: String) -> bool:
	# Currently only ocean_sand is saltwater. If new saltwater substrates are
	# added to tank_config.gd, list them here.
	return sub_type == "ocean_sand"


func _backup_paths(path: String) -> Array[String]:
	var base := path + ".bak"
	var paths: Array[String] = [base]
	for i in range(1, BACKUP_COUNT):
		paths.append("%s.%d" % [base, i])
	return paths


# Offer the most recent usable generation. Do not load an unrelated tank
# or treat a version stamp alone as a recoverable snapshot.
func recovery_path(path: String) -> String:
	for candidate in _backup_paths(path):
		if not recovery_snapshot(candidate).is_empty():
			return candidate
	return ""


func recovery_snapshot(path: String) -> Dictionary:
	var d := read_json(path)
	if not d.get("sim") is Dictionary:
		return {}
	var migration := SaveMigrations.migrate(d)
	if not migration.get("ok", false):
		return {}
	var migrated: Dictionary = migration["dict"]
	return migrated if is_snapshot_compatible(migrated) else {}


# Keep all generations together so later tanks cannot inherit stale backups.
func clear_active_state() -> bool:
	_save_manager().flush_pending_writes()
	var sp: String = state_path(active_slot)
	var paths := _backup_paths(sp)
	# Archive the primary last. If any move fails it stays in place.
	paths.reverse()
	paths.append(sp)
	if not paths.any(FileAccess.file_exists):
		return true
	var archive: String = _slot_dir(active_slot).path_join("invalidated").path_join(
		"%d_%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()])
	_ensure_dir(archive)
	for path in paths:
		if not FileAccess.file_exists(path):
			continue
		var err: Error = DirAccess.rename_absolute(path, archive.path_join(path.get_file()))
		if err != OK:
			push_error("TankSaves: could not preserve incompatible state %s (%s)" % [path, err])
			return false
	return true


# Atomic write: write to .tmp then rename. Prevents half-written files if
# the OS kills the process mid-save.
func write_text_atomic(path: String, text: String) -> Error:
	return write_snapshot_atomic(path, text)


# Shared by synchronous writes and the save worker. A short write or a
# snapshot larger than the reader accepts must never displace a good save.
static func write_snapshot_atomic(path: String, text: String, limit: int = MAX_JSON_BYTES) -> Error:
	var bytes := text.to_utf8_buffer()
	if bytes.size() > limit:
		return ERR_OUT_OF_MEMORY
	var directory := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(directory):
		var mkdir_error := DirAccess.make_dir_recursive_absolute(directory)
		if mkdir_error != OK:
			return mkdir_error
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	var stored := f.store_buffer(bytes)
	f.close()
	# Check the on-disk length after close has flushed buffered output.
	if not stored or FileAccess.get_size(tmp) != bytes.size():
		DirAccess.remove_absolute(tmp)
		return ERR_FILE_CANT_WRITE
	if FileAccess.file_exists(path):
		rotate_backups_static(path)
	return DirAccess.rename_absolute(tmp, path)


static func rotate_backups_static(path: String, backup_count: int = BACKUP_COUNT) -> void:
	var base: String = path + ".bak"
	for i in range(backup_count - 1, 0, -1):
		var from: String = base if i == 1 else "%s.%d" % [base, i - 1]
		var to: String = "%s.%d" % [base, i]
		if FileAccess.file_exists(from):
			if FileAccess.file_exists(to):
				var rerr: Error = DirAccess.remove_absolute(to)
				if rerr != OK:
					push_warning("[TankSaves] remove backup failed %s: err %d" % [to, rerr])
			var mv_err: Error = DirAccess.rename_absolute(from, to)
			if mv_err != OK:
				push_warning("[TankSaves] rotate backup failed %s -> %s: err %d" % [from, to, mv_err])
	if FileAccess.file_exists(path):
		var cp_err: Error = DirAccess.copy_absolute(path, base)
		if cp_err != OK:
			push_warning("[TankSaves] copy backup failed %s -> %s: err %d" % [path, base, cp_err])


# Read JSON dict from disk. Returns empty dict on parse error.
func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var size: int = f.get_length()
	if size > MAX_JSON_BYTES:
		push_warning("[TankSaves] refusing oversized JSON (%d bytes): %s" % [size, path])
		f.close()
		return {}
	var text: String = f.get_as_text()
	f.close()
	text = SaveHelpers.sanitize_json_text(text)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}


# ---- Meta (per-slot small config) ----

func get_tank_meta(slot: int) -> Dictionary:
	return _read_meta(slot)


func update_tank_meta(slot: int, patch: Dictionary) -> void:
	var m: Dictionary = _read_meta(slot)
	for k in patch.keys():
		m[k] = patch[k]
	_write_meta(slot, m)


func rename_tank(slot: int, new_name: String) -> String:
	var trimmed: String = new_name.strip_edges()
	if trimmed == "":
		trimmed = "Tank %d" % slot
	update_tank_meta(slot, {"name": trimmed})
	return trimmed


func _read_meta(slot: int) -> Dictionary:
	var path: String = _slot_dir(slot) + "/meta.cfg"
	if not FileAccess.file_exists(path):
		return {}
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return {}
	var species_raw: Variant = cf.get_value("tank", "species_ids", [])
	var species_ids: Array = species_raw as Array if species_raw is Array else []
	return {
		"name": cf.get_value("tank", "name", "Tank %d" % slot),
		"runtime_s": int(cf.get_value("tank", "runtime_s", 0)),
		"created_unix": int(cf.get_value("tank", "created_unix", 0)),
		"last_opened_unix": int(cf.get_value("tank", "last_opened_unix", 0)),
		"tank_age_s": float(cf.get_value("tank", "tank_age_s", 0.0)),
		"species_ids": species_ids,
		"health": float(cf.get_value("tank", "health", 1.0)),
		"cycle_label": String(cf.get_value("tank", "cycle_label", "")),
		"sim_day_label": String(cf.get_value("tank", "sim_day_label", "")),
		"hud_mode": String(cf.get_value("tank", "hud_mode", "")),
		"ambient_hint": String(cf.get_value("tank", "ambient_hint", "")),
	}


func _write_meta(slot: int, meta: Dictionary) -> void:
	_ensure_dir(_slot_dir(slot))
	var cf := ConfigFile.new()
	cf.set_value("tank", "name", meta.get("name", "Tank %d" % slot))
	cf.set_value("tank", "runtime_s", int(meta.get("runtime_s", 0)))
	cf.set_value("tank", "created_unix", int(meta.get("created_unix", 0)))
	cf.set_value("tank", "last_opened_unix", int(meta.get("last_opened_unix", 0)))
	cf.set_value("tank", "tank_age_s", float(meta.get("tank_age_s", 0.0)))
	var sp_v: Variant = meta.get("species_ids", [])
	cf.set_value("tank", "species_ids", sp_v if sp_v is Array else [])
	cf.set_value("tank", "health", float(meta.get("health", 1.0)))
	cf.set_value("tank", "cycle_label", String(meta.get("cycle_label", "")))
	cf.set_value("tank", "sim_day_label", String(meta.get("sim_day_label", "")))
	cf.set_value("tank", "hud_mode", String(meta.get("hud_mode", "")))
	cf.set_value("tank", "ambient_hint", String(meta.get("ambient_hint", "")))
	var err: int = cf.save(_slot_dir(slot) + "/meta.cfg")
	if err != OK:
		push_warning("[TankSaves] failed to write meta.cfg for slot %d (err %d)" % [slot, err])


# ---- Internals ----

func _slot_dir(slot: int) -> String:
	return TANKS_DIR + "/" + str(slot)


func _next_free_slot() -> int:
	# Smallest positive integer not already a slot directory.
	var n: int = 1
	while DirAccess.dir_exists_absolute(_slot_dir(n)):
		n += 1
	return n


func _ensure_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		DirAccess.make_dir_recursive_absolute(path)


func _copy_file(src: String, dst: String) -> void:
	var err: Error = DirAccess.copy_absolute(src, dst)
	if err != OK:
		push_warning("[TankSaves] copy failed %s -> %s: err %d" % [src, dst, err])


func _load_index() -> void:
	var cf := ConfigFile.new()
	if cf.load(INDEX_PATH) != OK:
		# First launch (after migration). Pick the most-recently-opened tank,
		# or slot 1 if there's nothing.
		var tanks: Array = list_tanks()
		active_slot = int(tanks[0]["slot"]) if tanks.size() > 0 else 1
		return
	active_slot = int(cf.get_value("session", "active_slot", 1))


func _save_index() -> void:
	var cf := ConfigFile.new()
	cf.set_value("session", "active_slot", active_slot)
	var err: Error = cf.save(INDEX_PATH)
	if err != OK:
		push_warning("[TankSaves] _save_index failed at %s: err %d" % [INDEX_PATH, err])


# One-shot migration: if the legacy user://tank_config.cfg exists but no
# tanks/1/ has been set up yet, move the legacy file in as slot 1 and write
# its meta. Preserves the player's existing tank across the upgrade.
func _migrate_legacy_if_needed() -> void:
	if not FileAccess.file_exists(LEGACY_CONFIG_PATH):
		return
	if DirAccess.dir_exists_absolute(_slot_dir(1)):
		return
	_ensure_dir(_slot_dir(1))
	_copy_file(LEGACY_CONFIG_PATH, _slot_dir(1) + "/config.cfg")
	var now: int = int(Time.get_unix_time_from_system())
	_write_meta(1, {
		"name": "My tank",
		"runtime_s": 0,
		"created_unix": now,
		"last_opened_unix": now,
	})
	active_slot = 1
	_save_index()
	print_verbose("[tank_saves] migrated legacy tank_config.cfg → tanks/1/")
