extends SceneTree

# PA-E03 / A44 I44.c / NATURALISM #80 — leaf lifecycle completeness gate.
#
# Fast-ages one stem leaf through BUD → EXPANDING → MATURE → SENESCENT → SHED
# via `_advance_leaf_phase`, then asserts `_shed_leaf_at` removes the group.
# Leaves still spawn as EXPANDING in production (A28 / #42); BUD is forced here
# so the enum rail is exercised. Shed currently drops detritus (`_spawn_decay_waste`),
# not a plant fragment — that fragment path is stem-trim (`_spawn_stem_fragment`).

const Stub := preload("res://scripts/plant_accuracy_test_stub.gd")
const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_leaf_lifecycle")

	var host := Node3D.new()
	host.name = "LeafLifecycleHost"
	root.add_child(host)

	var p: Node3D = Stub.make_plant(host, {
		"species_id": "rotala_rotundifolia",
		"leaf_form": "lance",
		"whorled_leaves": true,
		"whorl_count": 3,
		"max_height": 12,
		"asymmetry_seed": 80001,
		"growth_rate": 0.22,
	}, 3)
	t.check(p != null, "stem plant instantiates")
	if p == null:
		quit(t.finish())
		return

	Stub.grow_steps(p, 8)
	var states: Array = p.get("_leaf_states") as Array
	var groups: Array = p.get("_leaf_groups") as Array
	t.check(states.size() > 0, "leaf states registered after growth")
	t.check(groups.size() > 0, "leaf groups registered after growth")
	if states.is_empty():
		quit(t.finish())
		return

	var idx: int = 0
	var st: Dictionary = states[idx] as Dictionary
	t.check(st.has("phase"), "leaf state has phase")

	# Force BUD so the full enum rail is observable (spawn still starts EXPANDING).
	st["phase"] = PlantScript.LeafPhase.BUD
	st["age_s"] = 0.0
	p.call("_advance_leaf_phase", st, idx)
	t.equals(int(st["phase"]), PlantScript.LeafPhase.EXPANDING,
		"BUD → EXPANDING on advance")

	st["age_s"] = float(PlantScript.LEAF_EXPAND_S) + 1.0
	p.call("_advance_leaf_phase", st, idx)
	t.equals(int(st["phase"]), PlantScript.LeafPhase.MATURE,
		"EXPANDING → MATURE after expand window")

	var mature_end: float = float(p.call("_leaf_mature_end", idx))
	st["age_s"] = mature_end + 1.0
	p.call("_advance_leaf_phase", st, idx)
	t.equals(int(st["phase"]), PlantScript.LeafPhase.SENESCENT,
		"MATURE → SENESCENT after mature window")

	st["age_s"] = mature_end + float(PlantScript.LEAF_SENESCE_S) + 1.0
	p.call("_advance_leaf_phase", st, idx)
	t.equals(int(st["phase"]), PlantScript.LeafPhase.SHED,
		"SENESCENT → SHED after senesce window")

	var before_groups: int = (p.get("_leaf_groups") as Array).size()
	var before_states: int = (p.get("_leaf_states") as Array).size()
	t.check(before_groups > 0 and before_states > 0, "pre-shed leaf counts positive")
	p.call("_shed_leaf_at", idx)
	var after_groups: int = (p.get("_leaf_groups") as Array).size()
	var after_states: int = (p.get("_leaf_states") as Array).size()
	t.equals(after_groups, before_groups - 1, "shed removes one leaf group")
	t.equals(after_states, before_states - 1, "shed removes one leaf state")

	# Honesty note for A44: leaf shed → waste, not spawn_plant_fragment.
	t.check(p.has_method("_spawn_decay_waste"),
		"shed path has detritus helper (_spawn_decay_waste)")
	t.check(p.has_method("_spawn_stem_fragment"),
		"stem fragment helper exists (trim path, not leaf shed)")

	host.queue_free()
	await process_frame
	quit(t.finish())
