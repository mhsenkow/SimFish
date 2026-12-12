extends SceneTree

# QA-038 — Golden save corpus regression gate.
# Verifies every anonymized fixture under res://dev/fixtures/saves/ loads through
# SafeJson -> SaveMigrations -> SaveRepair without crashes and honors version gating.

const FIXTURE_DIR := "res://dev/fixtures/saves"


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_save_corpus")

	var dir := DirAccess.open(FIXTURE_DIR)
	t.check(dir != null, "fixture directory exists: %s" % FIXTURE_DIR)
	if dir == null:
		quit(t.finish())
		return

	var files: PackedStringArray = []
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.ends_with(".json"):
			files.append(name)
		name = dir.get_next()
	dir.list_dir_end()
	files.sort()

	t.check(files.size() >= 4, "corpus contains at least 4 golden fixtures (found %d)" % files.size())

	for fname in files:
		var path := "%s/%s" % [FIXTURE_DIR, fname]
		var d: Dictionary = SafeJson.read_dict(path)
		t.check(not d.is_empty(), "%s parses as non-empty Dictionary via SafeJson.read_dict" % fname)
		if d.is_empty():
			continue
		var mig: Dictionary = SaveMigrations.migrate(d)

		if fname.begins_with("future_"):
			t.check(not bool(mig.get("ok", true)), "%s future save refused" % fname)
			t.equals(String(mig.get("refused", "")), "future", "%s refusal code is 'future'" % fname)
			t.check(d.has("fish") and (d["fish"] as Array).size() == 1, "%s untouched on refusal" % fname)
			continue

		t.check(bool(mig.get("ok", false)), "%s migrates cleanly: %s" % [fname, String(mig.get("reason", ""))])
		var migrated: Dictionary = mig.get("dict", {})
		var clean: Dictionary = SaveRepair.sanitize(migrated)
		t.check(clean is Dictionary and not clean.is_empty(), "%s sanitized cleanly" % fname)

		var sim: Dictionary = clean.get("sim", {})
		if sim.has("day_phase"):
			t.in_range(float(sim["day_phase"]), 0.0, 1.0, "%s day_phase clamped" % fname)
		if sim.has("dissolved_o2"):
			t.in_range(float(sim["dissolved_o2"]), 0.0, 1.0, "%s dissolved_o2 clamped" % fname)
		if sim.has("stability"):
			t.in_range(float(sim["stability"]), 0.0, 1.0, "%s stability clamped" % fname)
		if sim.has("tank_age_s"):
			t.check(float(sim["tank_age_s"]) >= 0.0, "%s tank_age_s non-negative" % fname)
		if sim.has("time_scale"):
			t.in_range(float(sim["time_scale"]), 0.0, 64.0, "%s time_scale clamped" % fname)

		if fname == "corrupt_partial_fields.json":
			t.check(not sim.has("tank_mind"), "%s stripped non-dict tank_mind" % fname)
			t.check(not sim.has("guardian_arc"), "%s stripped non-dict guardian_arc" % fname)
			t.check(clean.get("plants") is Array, "%s repaired non-array plants" % fname)
			t.check((clean.get("fish", []) as Array).size() == 1, "%s filtered non-dict fish entries" % fname)
			t.check(not clean.has("discovered_species"), "%s dropped non-array discovered_species" % fname)
			t.check(not clean.has("terrain"), "%s dropped non-dict terrain" % fname)

		# Apply every surviving fish dict into a real Fish node to prove no runtime crash.
		for fraw in (clean.get("fish", []) as Array):
			if fraw is Dictionary:
				var f := Fish.new()
				root.add_child(f)
				f.apply_save_dict(fraw as Dictionary)
				t.check(f.position.is_finite(), "%s fish position finite after apply_save_dict" % fname)
				f.queue_free()

	quit(t.finish())
