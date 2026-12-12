extends SceneTree

# Verifies deterministic mind golden digest hash across repeated seeded runs.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_print_golden_hash")
	var parent := Node3D.new()
	root.add_child(parent)
	var f1 := Fish.new()
	parent.add_child(f1)
	f1.id = "golden_fish"
	f1.species = "glassdart"
	f1.swim_pattern = "school"
	f1.schooling_strength = 1.2
	seed(424242)
	var h1: int = MindReplayParity.golden_digest_hash(f1, null, 16)

	var f2 := Fish.new()
	parent.add_child(f2)
	f2.id = "golden_fish"
	f2.species = "glassdart"
	f2.swim_pattern = "school"
	f2.schooling_strength = 1.2
	seed(424242)
	var h2: int = MindReplayParity.golden_digest_hash(f2, null, 16)

	t.check(h1 != 0, "golden digest hash is non-zero (%d)" % h1)
	t.equals(h1, h2, "golden digest hash is deterministic for same seed + fish")
	print("[golden_hash] %d" % h1)
	parent.queue_free()
	quit(t.finish())
