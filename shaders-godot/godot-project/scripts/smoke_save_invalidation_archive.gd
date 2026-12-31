extends SceneTree

class FixtureSaves extends "res://scripts/tank_saves.gd":
	var reads := 0
	func read_json(path: String) -> Dictionary:
		reads += 1
		return super.read_json(path)

	func _slot_dir(_slot: int) -> String:
		return "user://smoke_save_invalidation_archive"


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_save_invalidation_archive")
	var saves := FixtureSaves.new()
	var path: String = saves.state_path(1)
	var backup: String = saves.state_backup_path(1)
	t.equals(saves.write_text_atomic(path, '{"sim":null,"plants":null,"fish":false,"shrimp":null}'), OK, "write damaged containers")
	t.check(saves.is_active_save_compatible(), "damaged containers reach save repair")
	t.equals(saves.reads, 1, "one parse per full compatibility check")
	var mismatch := {"sim": {"tank_preset": "unknown_fixture_preset"}}
	t.check(not saves.is_snapshot_compatible(mismatch), "legacy preset mismatch still retires")
	mismatch["save_version"] = SaveMigrations.CURRENT_VERSION + 1
	t.check(saves.is_snapshot_compatible(mismatch), "newer format reaches refusal before preset invalidation")
	mismatch["save_version"] = "invalid"
	t.check(saves.is_snapshot_compatible(mismatch), "unknown stamp reaches refusal")
	t.equals(saves.write_text_atomic(path, "older state"), OK, "fixture older state written")
	t.equals(saves.write_text_atomic(path, "previous exact state"), OK, "fixture previous state written")
	t.equals(saves.write_text_atomic(path, "current exact state"), OK, "fixture current state written")
	saves.clear_active_state()
	t.check(not FileAccess.file_exists(path), "incompatible current state cannot be loaded")
	t.check(not FileAccess.file_exists(backup), "incompatible backup cannot be loaded")
	t.check(not FileAccess.file_exists(backup + ".1"), "older generation retired")
	t.check(not FileAccess.file_exists(backup + ".2"), "oldest generation retired")
	var archives: PackedStringArray = DirAccess.get_directories_at(saves.slot_dir(1).path_join("invalidated"))
	t.check(not archives.is_empty(), "recovery archive exists")
	var found: bool = false
	for archive in archives:
		var directory: String = saves.slot_dir(1).path_join("invalidated").path_join(archive)
		if FileAccess.get_file_as_string(directory.path_join("state.json")) == "current exact state":
			t.equals(FileAccess.get_file_as_string(directory.path_join("state.json.bak")),
				"previous exact state", "both states are preserved byte for byte")
			t.equals(FileAccess.get_file_as_string(directory.path_join("state.json.bak.1")),
				"older state", "older backup preserved")
			t.check(FileAccess.file_exists(directory.path_join("state.json.bak.2")), "oldest backup preserved")
			found = true
	t.check(found, "current state is recoverable")
	saves.clear_active_state()
	t.equals(DirAccess.get_directories_at(saves.slot_dir(1).path_join("invalidated")).size(),
		archives.size(), "empty invalidation does not create another archive")
	t.equals(saves.recovery_path(path), "", "retired backups are never offered for a new tank")
	t.equals(saves.write_text_atomic(backup + ".2", '{"sim":{}}'), OK, "write legacy recovery candidate")
	t.equals(saves.write_text_atomic(backup + ".1", JSON.stringify(mismatch)), OK, "write unsupported backup")
	t.equals(saves.write_text_atomic(backup, '{"sim":false}'), OK, "write damaged backup")
	t.equals(saves.recovery_path(path), backup + ".2", "skip unreadable and unsupported backups")
	t.equals(saves.write_text_atomic(backup, '{"sim":{}}'), OK, "replace damaged backup")
	t.equals(saves.recovery_path(path), backup, "prefer latest usable generation")
	saves.free()
	quit(t.finish())
