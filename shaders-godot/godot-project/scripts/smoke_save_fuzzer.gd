extends SceneTree

# QA-039 — Deterministic save-deserialization fuzzer.
# Feeds truncated JSON, wrong-type payloads, NaN/Inf tokens, oversize entity lists,
# deep nesting, and corrupt mind dicts through SafeJson -> SaveMigrations -> SaveRepair
# -> Fish.apply_save_dict, asserting graceful degradation with zero crashes.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_save_fuzzer")
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xF0225AFE

	# 1) Malformed / truncated / garbage strings -> SafeJson must never crash.
	var bad_strings: Array[String] = [
		"",
		"{",
		"[]",
		"null",
		"12345",
		"\"just a string\"",
		"{\"version\": 1, \"sim\": {",
		"{\"sim\": {\"day_phase\": NaN}}",
		"{\"sim\": {\"dissolved_o2\": Infinity}}",
		"{}".repeat(8),
		"{\"a\":[".repeat(64) + "]}".repeat(64),
	]
	var baseline_json: String = FileAccess.get_file_as_string(
		"res://dev/fixtures/saves/current_v1_populated.json")
	for i in 12:
		var cut: int = rng.randi_range(1, maxi(1, baseline_json.length() - 1))
		bad_strings.append(baseline_json.substr(0, cut))

	for idx in bad_strings.size():
		var s: String = bad_strings[idx]
		var parsed: Dictionary = SafeJson.parse_text(s)
		var repaired: Dictionary = SaveRepair.sanitize(parsed)
		t.check(repaired is Dictionary, "malformed payload #%d yields Dictionary from SaveRepair" % idx)

	# 2) Oversize entity list capping.
	var huge_fish: Array = []
	for i in SaveRepair.MAX_FISH + 40:
		huge_fish.append({"id": "fuzz-%d" % i, "species": "guppy"})
	var huge_clean: Dictionary = SaveRepair.sanitize({"version": 1, "fish": huge_fish})
	t.check((huge_clean["fish"] as Array).size() <= SaveRepair.MAX_FISH,
		"oversize fish array capped at MAX_FISH (%d <= %d)" % [
			(huge_clean["fish"] as Array).size(), SaveRepair.MAX_FISH])

	# 3) Seeded dict-level mutations: wrong types, NaN/Inf floats, corrupt mind blobs.
	var weird_values: Array = [
		null,
		true,
		false,
		-1e30,
		1e30,
		NAN,
		INF,
		-INF,
		"",
		"corrupt",
		[1, "two", null],
		{"nested": [NAN, null, "x"]},
	]
	var keys := ["version", "sim", "fish", "plants", "fish_eggs", "shrimp",
		"snails", "discovered_species", "aquascape", "terrain"]
	for trial in 24:
		var mutated: Dictionary = {}
		for k in keys:
			if rng.randf() < 0.7:
				mutated[k] = weird_values[rng.randi() % weird_values.size()]
		var mig: Dictionary = SaveMigrations.migrate(mutated)
		t.check(mig is Dictionary and mig.has("ok"), "mutated trial #%d migrate returns verdict" % trial)
		var clean: Dictionary = SaveRepair.sanitize(mutated)
		t.check(clean.has("sim") and clean["sim"] is Dictionary, "mutated trial #%d sim is dict" % trial)
		t.check(clean.has("fish") and clean["fish"] is Array, "mutated trial #%d fish is array" % trial)

	# 4) Corrupt fish dicts fed directly into Fish.apply_save_dict.
	var fish_mutations: Array[Dictionary] = [
		{},
		{"id": null, "species": 999, "pos": "bad", "mind": "not_a_dict"},
		{"id": "nan-fish", "pos": [NAN, INF, -INF], "familiarity": NAN, "maturity": -99},
		{"id": "weird-mind", "personality": "nope", "mind": {"valence": NAN, "arousal": INF}},
		{"id": "empty-arrays", "pos": [], "vel": [1.0], "mind": {"episodes": "corrupt"}},
	]
	for idx in fish_mutations.size():
		var f := Fish.new()
		root.add_child(f)
		f.apply_save_dict(fish_mutations[idx])
		t.check(f.position.is_finite(), "fish mutation #%d keeps finite position" % idx)
		t.check(not is_nan(float(f.familiarity)), "fish mutation #%d keeps non-NaN familiarity" % idx)
		f.queue_free()

	quit(t.finish())
