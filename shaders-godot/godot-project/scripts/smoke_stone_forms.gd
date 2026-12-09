extends SceneTree

# StoneForm clusters (VISUAL_TRUTH_500 #210).

const SK := preload("res://scripts/stone_kinds.gd")


func _init() -> void:
	var t := TestSupport.Suite.new("stone_forms")
	var kinds: Array[String] = []
	for k in SK.KINDS.keys():
		kinds.append(String(k))
	kinds.sort()
	var sizes: Array[Vector3] = [
		Vector3(0.55, 0.42, 0.55),
		Vector3(0.9, 0.7, 0.9),
		Vector3(1.3, 0.8, 1.3),
	]
	var seeds: Array[int] = [17, 991]

	for kind in kinds:
		for size in sizes:
			for seed_val in seeds:
				var cluster: Array = StoneForm.generate_cluster(kind, size, seed_val, 2)
				var label: String = "%s %s seed=%d" % [kind, size, seed_val]
				t.check(cluster.size() >= 1, "%s has geometry" % label)
				t.check(cluster.size() <= StoneForm.MAX_CELLS_PER_STONE,
					"%s respects MAX_CELLS_PER_STONE (%d)" % [label, cluster.size()])
				for spec in cluster:
					t.check(spec.has("offset") and spec.has("scale")
						and spec.has("rot_y") and spec.has("role"),
						"%s cell has offset/scale/rot_y/role" % label)
					var scale: Vector3 = spec["scale"]
					t.check(scale.x > 0.0 and scale.y > 0.0 and scale.z > 0.0,
						"%s cell has positive scale" % label)

	var legacy: Array = StoneForm.generate_cluster("grey_ridge", Vector3.ONE, 5, 0)
	t.equals(legacy.size(), 1, "form_detail 0 returns one legacy cell")
	var composite: Array = StoneForm.generate_cluster("grey_ridge", Vector3.ONE, 5, 2)
	t.check(composite.size() > 1, "form_detail 2 returns a multi-box cluster")

	var f1: Dictionary = StoneForm.family_params(4242, "dragon")
	var f2: Dictionary = StoneForm.family_params(4242, "dragon")
	t.equals(f1, f2, "family_params is deterministic for same tank seed")
	t.equals(String(f1["kind"]), "dragon", "family_params resolves kind")
	t.check(f1["vein_dir"].length() > 0.99, "vein_dir is unit length")

	var w: String = _read("res://scripts/world.gd")
	t.check(w.contains("StoneForm.generate_cluster("),
		"world.gd builds stones from StoneForm clusters")
	t.check(w.contains("_place_hardscape_stone("),
		"world.gd has a stone placement helper")
	t.check(w.contains("-0.12 * size.y"),
		"stones bury into the bed")

	quit(t.finish())


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var s: String = f.get_as_text()
	f.close()
	return s