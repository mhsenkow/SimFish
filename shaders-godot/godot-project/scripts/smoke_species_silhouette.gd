extends SceneTree

# VISUAL_TRUTH_500 #259 — pairwise silhouette feature distance (shape, not hue).
# Features: aspect ratio, finnage, body depth, caudal style, voxel scale.

const _FEATURE_WEIGHTS: Array = [1.0, 0.85, 1.0, 1.25, 0.9]


func _initialize() -> void:
	await process_frame
	var suite := TestSupport.Suite.new("smoke_species_silhouette")
	var cfg: Node = root.get_node_or_null("TankConfig")
	if not suite.check(cfg != null, "TankConfig autoload present"):
		quit(suite.finish())
		return
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY")
	var keys: Array = lib.keys()
	keys.sort()
	suite.check(keys.size() >= 70, "species library populated (%d)" % keys.size())

	var vectors: Dictionary = {}
	var by_vector_key: Dictionary = {}
	for key in keys:
		var entry: Dictionary = lib[key]
		var genome: Dictionary = entry.get("genome", {})
		var vec: PackedFloat32Array = _silhouette_vector(genome)
		vectors[key] = vec
		var vkey: String = _vector_key(vec)
		if by_vector_key.has(vkey):
			suite.fail("exact duplicate silhouette %s vs %s"
				% [String(key), String(by_vector_key[vkey])])
		else:
			by_vector_key[vkey] = key

	suite.check(by_vector_key.size() == keys.size(),
		"zero exact-duplicate silhouette vectors (%d unique / %d species)"
			% [by_vector_key.size(), keys.size()])

	var pairs: Array = []
	for i in keys.size():
		var left: String = String(keys[i])
		for j in range(i + 1, keys.size()):
			var right: String = String(keys[j])
			var dist: float = _feature_distance(vectors[left], vectors[right])
			pairs.append({"a": left, "b": right, "d": dist})
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d"]) < float(b["d"]))

	var report_n: int = mini(10, pairs.size())
	for idx in report_n:
		var p: Dictionary = pairs[idx]
		print("[species_silhouette] close #%d %s vs %s dist=%.4f"
			% [idx + 1, String(p["a"]), String(p["b"]), float(p["d"])])
	print("[species_silhouette] species=%d pairs=%d closest_dist=%.4f"
		% [keys.size(), pairs.size(),
			float(pairs[0]["d"]) if not pairs.is_empty() else -1.0])

	quit(suite.finish())


static func _silhouette_vector(genome: Dictionary) -> PackedFloat32Array:
	var body_depth: float = float(genome.get("body_depth_factor", 1.0))
	var elongation: float = float(genome.get("body_elongation", 1.0))
	var aspect: float = elongation / maxf(body_depth, 0.01)
	var finnage: float = float(genome.get("finnage", 1.0))
	var caudal: float = float(int(genome.get("tail_shape", 1)))
	var voxel_scale: float = float(genome.get("adult_voxel_scale", 0.18))
	return PackedFloat32Array([aspect, finnage, body_depth, caudal, voxel_scale])


static func _vector_key(vec: PackedFloat32Array) -> String:
	var parts: PackedStringArray = []
	for v in vec:
		parts.append(str(v))
	return "|".join(parts)


static func _feature_distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var sum_sq: float = 0.0
	var n: int = mini(a.size(), b.size())
	for i in n:
		var w: float = _FEATURE_WEIGHTS[i] if i < _FEATURE_WEIGHTS.size() else 1.0
		var delta: float = (a[i] - b[i]) * w
		sum_sq += delta * delta
	return sqrt(sum_sq)