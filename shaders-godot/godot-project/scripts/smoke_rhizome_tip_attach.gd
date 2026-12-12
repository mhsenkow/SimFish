extends SceneTree

# PA-B05 / A26 I26.c+d — tip-biased rhizome leaf attach + surface-tangent crawl.
# Acceptance: attach indices non-decreasing; ≤ guild cap per node; newest leaf
# on apex; crawl heading stays in the host tangent plane (#159 / #666).

const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_rhizome_tip_attach")
	var host := Node3D.new()
	host.name = "RhizomeTipHost"
	root.add_child(host)

	# ---- Tip-biased attach (Anubias cap = 1) ---------------------------------
	var anu: Plant = _make(host, {
		"leaf_form": "paddle",
		"is_epiphyte": true,
		"species_id": "anubias_nana",
		"max_height": 14,
		"asymmetry_seed": 424242,
	})
	t.check(anu._rhizome_leaf_cap_per_node() == 1, "anubias leaf cap is 1")
	var segs_before: int = anu._rhizome_segments
	for _i in 10:
		anu._grow_one()
	t.check(anu._rhizome_leaf_attach_indices.size() >= 8,
		"growth recorded rhizome leaf attach indices")
	var mono_ok: bool = true
	var prev: int = -1
	for i in anu._rhizome_leaf_attach_indices.size():
		var idx: int = int(anu._rhizome_leaf_attach_indices[i])
		if idx < prev:
			mono_ok = false
			break
		prev = idx
	t.check(mono_ok, "attach indices are non-decreasing (no modulo restack)")
	if anu._rhizome_leaf_attach_indices.size() > 0:
		var last_idx: int = int(anu._rhizome_leaf_attach_indices[
			anu._rhizome_leaf_attach_indices.size() - 1])
		t.check(last_idx == anu._rhizome_attach_points.size() - 1,
			"newest leaf claims the rhizome apex")
	var over: bool = false
	var tip_leaves: int = 0
	var apex: int = anu._rhizome_attach_points.size() - 1
	var span_cap: int = int(anu._rhizome_profile().get("max_segments", Plant.RHIZOME_MAX_SEGMENTS))
	var at_span: bool = anu._rhizome_segments >= span_cap
	for i in anu._rhizome_node_leaf_count.size():
		var c: int = int(anu._rhizome_node_leaf_count[i])
		# Apex may crowd only after the runner hits its guild span limit.
		if c > anu._rhizome_leaf_cap_per_node() and not (at_span and i == apex):
			over = true
		if i == apex:
			tip_leaves = c
	t.check(not over, "anubias respects leaf_cap_per_node before span limit")
	t.check(tip_leaves >= 1, "apex carries foliage")
	t.check(anu._rhizome_segments >= segs_before,
		"tip-cap pressure still crawls the runner")

	# Fern guild allows a denser tip (cap 2) before creeping.
	var fern: Plant = _make(host, {
		"leaf_form": "lance",
		"is_epiphyte": true,
		"species_id": "java_fern",
		"max_height": 12,
		"asymmetry_seed": 77,
	})
	t.check(fern._rhizome_leaf_cap_per_node() == 2, "fern tip cap is 2")
	t.check(int(fern._rhizome_profile().get("leaf_cap_per_node", 0)) == 2,
		"fern profile exposes leaf_cap_per_node")

	# ---- Surface-tangent crawl (#159 / #666) --------------------------------
	# Tilted host normal without grip: crawl must stay in that plane.
	var rock: Plant = _make(host, {
		"leaf_form": "paddle",
		"is_epiphyte": true,
		"species_id": "anubias_nana",
		"max_height": 10,
		"asymmetry_seed": 909,
	})
	var host_n: Vector3 = Vector3(0.55, 0.70, 0.45).normalized()
	rock._epiphyte_anchor_normal = host_n
	rock._epiphyte_grip_applied = false
	rock._rhizome_dir = rock._rhizome_project_onto_surface(Vector3.RIGHT)
	t.check(absf(rock._rhizome_dir.dot(host_n)) < 0.05,
		"initial crawl is surface-tangent (dot %.4f)" % rock._rhizome_dir.dot(host_n))
	var max_normal_leak: float = 0.0
	for i in 8:
		rock._extend_rhizome()
		max_normal_leak = maxf(max_normal_leak, absf(rock._rhizome_dir.dot(host_n)))
	t.check(max_normal_leak < 0.08,
		"extended crawl stays on the host plane (leak %.4f)" % max_normal_leak)
	# Crown clearance lifts leaves along the host normal, not into the rock.
	var pose: Vector3 = rock._rhizome_leaf_attach_pose(Vector2(0.1, -0.05))
	var tip_pos: Vector3 = rock._rhizome_attach_points[
		rock._rhizome_attach_points.size() - 1]
	var lift: float = (pose - tip_pos).dot(host_n)
	t.check(lift >= Plant.RHIZOME_CROWN_CLEARANCE * 0.9,
		"leaf pose clears the host along the normal (lift %.4f)" % lift)

	# Grip path: local UP is the host normal — crawl stays in local XZ.
	var gripped: Plant = _make(host, {
		"leaf_form": "paddle",
		"is_epiphyte": true,
		"species_id": "buce_kedagang",
		"max_height": 8,
		"asymmetry_seed": 13,
	})
	gripped.apply_epiphyte_anchor_grip(
		gripped.global_position, Vector3(0.2, 0.9, 0.35).normalized(), 0.05)
	t.check(gripped._epiphyte_grip_applied, "socket grip applied")
	gripped._rhizome_dir = gripped._rhizome_project_onto_surface(Vector3(1.0, 0.4, 0.2))
	t.check(absf(gripped._rhizome_dir.y) < 0.05,
		"gripped crawl has no into-host component (y=%.4f)" % gripped._rhizome_dir.y)
	for i in 5:
		gripped._extend_rhizome()
	t.check(absf(gripped._rhizome_dir.y) < 0.08,
		"gripped extend stays surface-tangent")

	anu.free()
	fern.free()
	rock.free()
	gripped.free()
	quit(t.finish())


func _make(host: Node3D, params: Dictionary) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.init(1, params)
	return p
