# Fish portrait — the shipped render, with a species lineup held in front of
# the lens.
#
# WHY THIS EXISTS. The fauna look is judged at the size a player actually sees
# it: 15-30 render pixels long inside a planted tank, under the real palette,
# post chain and lighting. dev/visual_capture.tscn gives that frame but not the
# fish in it — the stocked fish swim wherever the brain sends them, and at the
# default angles a guppy is a few pixels somewhere behind a leaf. This harness
# is visual_capture.gd plus one thing: at the moment the harness arms, it
# spawns one adult male and one adult female of each named species and pins
# them in a row facing +X, broadside to the camera, in open water.
#
# The lineup fish are NOT registered with the sim: the brain never ticks them,
# so they hold station and show the hover pose (pectoral sculling, breathing,
# tail idle) instead of swimming off. _process still runs the whole visual
# pipeline — pivots, custom data, colour ticks.
#
#   FISH_PORTRAIT_SPECIES   comma list of SPECIES_LIBRARY keys
#                           (default guppy,glassdart)
#   FISH_PORTRAIT_SPACING   world units between columns (default 1.5)
#   FISH_PORTRAIT_CLEAR     1 hides scenery and other fauna for inspection
#   FISH_PORTRAIT_YAW       lineup heading in radians (default 0 = facing +X)
#
# Every VISUAL_CAPTURE_* override still applies; pair it with a close
# VISUAL_CAPTURE_CAM, e.g. "0.0,-0.02,4.5,0.62". Like visual_capture it sets
# capture_mode, so no save slot is read or written.

extends "res://dev/visual_capture.gd"

var _lineup: Array = []
var _spawned: bool = false


func _process(dt: float) -> void:
	if not _spawned and _world_ready and _frame >= _settle - 2 and _main != null:
		_spawned = true
		_spawn_lineup()
	super._process(dt)
	_pin_lineup()


func _spawn_lineup() -> void:
	var world: Variant = _main.get("world")
	var sim: Variant = _main.get("_sim")
	if not (world is Node3D):
		push_warning("[fish_portrait] no world")
		return
	var root: Node = (world as Node).get("fauna_root")
	if root == null:
		root = world
	var cfg := get_node_or_null("/root/TankConfig")
	var keys: PackedStringArray = _env("FISH_PORTRAIT_SPECIES", "guppy,glassdart").split(",", false)
	var spacing: float = _env("FISH_PORTRAIT_SPACING", "1.5").to_float()
	var floor_y: float = float((world as Node).get("SUBSTRATE_DEPTH"))
	var surface_y: float = float((world as Node).get("WATER_HEIGHT"))
	var mid_y: float = lerpf(floor_y, surface_y, 0.62)
	var look_id: String = str(cfg.get("render_look")) if cfg != null else ""
	var asked: String = _env("VISUAL_CAPTURE_LOOK", "pixel")
	print("[fish_portrait] look=", look_id, " asked=", asked)
	if look_id != "" and look_id != asked:
		push_warning("[fish_portrait] look %s did not match VISUAL_CAPTURE_LOOK=%s" % [look_id, asked])
	var n: int = keys.size()
	for i in n:
		var key: String = keys[i].strip_edges()
		var lib: Dictionary = cfg.SPECIES_LIBRARY if cfg != null else {}
		var entry: Dictionary = lib.get(key, {})
		if entry.is_empty():
			push_warning("[fish_portrait] unknown species " + key)
			continue
		for sex in 2:
			var g: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
			g["sex"] = sex
			g["id"] = "portrait_%s_%d" % [key, sex]
			var f := Fish.new()
			f.age = float(g.get("max_age_s", 240.0)) * 0.45
			root.add_child(f)
			var x: float = (float(i) - float(n - 1) * 0.5) * spacing
			var y: float = mid_y + (0.45 if sex == 0 else -0.45)
			f.global_position = Vector3(x, y, 0.0)
			f.init_genome(g)
			f.pose_as_adult_portrait()
			if sim is Node:
				f.sim = sim
			_lineup.append({"fish": f, "pos": f.global_position})
	if _env("FISH_PORTRAIT_TANK_ROW", "1") != "0":
		_spawn_tank_row(root, sim, cfg, keys, spacing, mid_y)
	print("[fish_portrait] lineup=", _lineup.size())


# A second row sitting at the hero camera distance (radius 20), so the same
# species can be judged at tank scale in the same frame as the close pair.
func _spawn_tank_row(root: Node, sim: Variant, cfg: Node, keys: PackedStringArray,
		spacing: float, mid_y: float) -> void:
	var cam: Camera3D = root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	var n: int = keys.size()
	var center: Vector3 = Vector3(0.0, mid_y - 1.7, -12.0)
	var right: Vector3 = Vector3.RIGHT
	if cam != null:
		right = cam.global_transform.basis.x
		center = cam.global_position - cam.global_transform.basis.z * 20.0
		center -= cam.global_transform.basis.y * 1.8
	var lib: Dictionary = cfg.SPECIES_LIBRARY if cfg != null else {}
	for i in n:
		var key: String = keys[i].strip_edges()
		var entry: Dictionary = lib.get(key, {})
		if entry.is_empty():
			continue
		var g: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
		g["sex"] = 0
		g["id"] = "portrait_%s_tank" % key
		var f := Fish.new()
		f.age = float(g.get("max_age_s", 240.0)) * 0.45
		root.add_child(f)
		var x: float = (float(i) - float(n - 1) * 0.5) * spacing
		f.global_position = center + right * x
		f.init_genome(g)
		f.pose_as_adult_portrait()
		if sim is Node:
			f.sim = sim
		_lineup.append({"fish": f, "pos": f.global_position})


func _pin_lineup() -> void:
	var yaw: float = _env("FISH_PORTRAIT_YAW", "0").to_float()
	var fwd := Vector3(cos(yaw), 0.0, -sin(yaw))
	for e in _lineup:
		var f: Variant = e["fish"]
		if f == null or not is_instance_valid(f):
			continue
		var fn: Node3D = f
		fn.global_position = e["pos"]
		fn.look_at(fn.global_position + fwd, Vector3.UP)
		fn.set("heading", fwd)
		fn.set("velocity", Vector3.ZERO)
		fn.set("target_velocity", Vector3.ZERO)

	if _env("FISH_PORTRAIT_CLEAR", "0") == "1" and _main != null:
		# Hide nested scenery too; some rocks live below non-spatial roots.
		for geometry: Node in _main.find_children("*", "GeometryInstance3D", true, false):
			var belongs_to_lineup: bool = false
			for item: Dictionary in _lineup:
				var specimen: Node = item["fish"]
				if specimen.is_ancestor_of(geometry):
					belongs_to_lineup = true
					break
			if not belongs_to_lineup:
				(geometry as GeometryInstance3D).hide()
