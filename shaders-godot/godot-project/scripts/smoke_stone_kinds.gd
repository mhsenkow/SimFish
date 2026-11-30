extends SceneTree

# BEAUTY_2000 1531–1537 — each stone kind has a ramp, a vein rule, and a shape.
# Loads stone_kinds.gd directly so the check does not compile world.gd.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_stone_kinds")
	var lib: GDScript = load("res://scripts/stone_kinds.gd") as GDScript
	t.check(lib != null, "stone_kinds.gd loads")
	if lib == null:
		quit(t.finish())
		return
	var ids: Array[String] = ["grey_ridge", "dragon", "river", "slate", "lava", "sandstone"]
	for id in ids:
		t.check(lib.KINDS.has(id), "%s kind exists" % id)
		var kind: Dictionary = lib.KINDS[id]
		var ramp: Array = kind.get("ramp", [])
		t.check(ramp.size() >= 3, "%s ramp" % id)
		t.check(kind.has("vein") and kind.has("shape"), "%s vein and shape" % id)
	var ridge: Vector3 = lib.apply_shape("grey_ridge", Vector3.ONE)
	t.check(ridge.y > 1.2 and ridge.x < 0.8, "grey ridge is tall and sharp")
	var slate: Vector3 = lib.apply_shape("slate", Vector3.ONE)
	t.check(slate.y < 0.5 and slate.x > 1.1, "slate is a flat layer")
	var river: Vector3 = lib.apply_shape("river", Vector3(1.4, 0.3, 0.8))
	t.check(absf(river.x - river.z) < 0.05, "river stones round out")
	var dragon: Vector3 = lib.apply_shape("dragon", Vector3.ONE)
	t.check(dragon.x > 1.0 and dragon.y < 1.0, "dragon stone stays chunky")
	var sand: Vector3 = lib.apply_shape("sandstone", Vector3.ONE)
	t.check(sand.y < 0.7 and sand.x > 1.0, "sandstone is banded and low")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("const STONE_KINDS"), "world publishes STONE_KINDS")
	quit(t.finish())
