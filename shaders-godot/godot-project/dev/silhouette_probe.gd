extends SceneTree

# VISUAL_TRUTH_500 #007 / VISUAL_DIRECTIONS #9 — silhouette budget instrument.
# Headless table of estimated on-screen profile height (px) for every playable
# species in TankConfig.SPECIES_LIBRARY at the shipped internal resolution.
#
#   ./scripts/godot.sh --headless --path shaders-godot/godot-project \
#     --script res://dev/silhouette_probe.gd
#
# Height is the built fish's world-space AABB extent along +Y (dorsal–ventral),
# divided by the main camera's world-per-pixel at the probe framing constants
# below (same formula as main.gd pixel-snap: 2·tan(fov/2)·radius / render_h).

const FishScript := preload("res://scripts/fish.gd")

# Probe framing (VD #9 default read). TankConfig ships radius 15.5; the doc's
# "~20" hero distance is the budget line until scenario hero_cam (#386) lands.
const PROBE_CAMERA_RADIUS: float = 20.0
const PROBE_FOV_DEG: float = 45.0
const PROBE_RENDER_HEIGHT: float = 576.0
const MIN_READABLE_PX: float = 10.0


func _initialize() -> void:
	await process_frame
	var cfg: Node = root.get_node_or_null("TankConfig")
	if cfg == null:
		push_error("[silhouette_probe] TankConfig autoload missing")
		quit(1)
		return
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY")
	var keys: Array = lib.keys()
	keys.sort()
	var wpp: float = _world_per_pixel(PROBE_CAMERA_RADIUS, PROBE_FOV_DEG, PROBE_RENDER_HEIGHT)
	var rows: Array[Dictionary] = []
	var host := Node3D.new()
	host.name = "SilhouetteProbeHost"
	root.add_child(host)
	for species_key in keys:
		var entry: Dictionary = lib[species_key]
		var genome: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
		genome["species"] = species_key
		genome["id"] = "sil_probe_%s" % String(species_key)
		var fish: Fish = FishScript.new()
		fish.set_process(false)
		fish.set_physics_process(false)
		host.add_child(fish)
		fish.init_genome(genome)
		var world_h: float = _merged_mesh_height(fish)
		fish.queue_free()
		var est_analytic: float = _estimate_height_world(genome)
		# Built bounds are ground truth; analytic tracks adult_voxel_scale × depth.
		var use_h: float = world_h if world_h > 0.001 else est_analytic
		var px: float = use_h / wpp
		rows.append({
			"key": String(species_key),
			"label": String(entry.get("label", species_key)),
			"px": px,
			"scale": float(genome.get("adult_voxel_scale", 0.18)),
			"depth": float(genome.get("body_depth_factor", 1.0)),
			"length": float(genome.get("body_elongation", 1.0)),
		})
	host.queue_free()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["px"]) < float(b["px"]))
	_print_table(rows, wpp)
	var under: int = 0
	for row in rows:
		if float(row["px"]) < MIN_READABLE_PX:
			under += 1
	print("[silhouette_probe] species=%d under_%.0fpx=%d wpp=%.5f radius=%.1f fov=%.0f render_h=%.0f" % [
		rows.size(), MIN_READABLE_PX, under, wpp, PROBE_CAMERA_RADIUS, PROBE_FOV_DEG, PROBE_RENDER_HEIGHT])
	var out_path: String = OS.get_environment("SILHOUETTE_PROBE_OUT").strip_edges()
	if not out_path.is_empty():
		var abs_out: String = ProjectSettings.globalize_path(out_path)
		DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
		var f := FileAccess.open(abs_out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify({
				"species_count": rows.size(),
				"min_readable_px": MIN_READABLE_PX,
				"under_count": under,
				"rows": rows,
			}, "  ") + "\n")
			f.close()
	var gate_on: bool = OS.get_environment("SILHOUETTE_PROBE_GATE").strip_edges() == "1"
	var max_under: int = int(OS.get_environment("SILHOUETTE_PROBE_MAX_UNDER")) \
		if OS.get_environment("SILHOUETTE_PROBE_MAX_UNDER").strip_edges() != "" else 0
	quit(1 if (gate_on and under > max_under) else 0)


static func _world_per_pixel(radius: float, fov_deg: float, render_h: float) -> float:
	var fov_rad: float = deg_to_rad(clampf(fov_deg, 20.0, 110.0))
	var rh: float = maxf(64.0, render_h)
	return 2.0 * tan(fov_rad * 0.5) * radius / rh


# Analytic dorsal–ventral extent from shelf genome fields (fish.gd _build_body).
static func _estimate_height_world(genome: Dictionary) -> float:
	var v: float = maxf(float(genome.get("adult_voxel_scale", 0.18)), 0.001)
	var depth: float = float(genome.get("body_depth_factor", 1.0))
	var dorsal: float = float(genome.get("dorsal_height_factor", 1.0))
	var back_arch: float = float(genome.get("back_arch", 1.0))
	var ventral: float = float(genome.get("ventral_profile", 1.0))
	var finnage: float = float(genome.get("finnage", 1.0))
	var shape: String = String(genome.get("body_shape", "fusiform"))
	var seg_h: float = v * 1.2
	var body_y_off: float = (back_arch - ventral) * v * 0.15
	var body_top: float = body_y_off + seg_h * 0.5
	var accent_top: float = seg_h * 0.5 * back_arch + v * 0.125
	var local_h: float = maxf(body_top + accent_top, seg_h * 0.5 + v * 0.25)
	match shape:
		"compressed":
			var stack_top: float = v * (1.25 * back_arch + 0.25) + v * 0.45
			var stack_bot: float = v * (1.2 * ventral + 0.2) + v * 0.4
			local_h = maxf(local_h, maxf(stack_top, stack_bot))
		"globiform":
			local_h = maxf(local_h, maxf(v * 1.35 + v * 0.35, v * 0.85 + v * 0.175))
		"depressed":
			local_h = maxf(local_h, v * 0.55)
	var sail: float = 1.3 if dorsal >= 1.5 else (0.55 if dorsal <= 0.75 else 1.0)
	var ray_n: int = 3 if dorsal <= 0.75 else 4
	var ray_h: float = v * (0.12 + 0.10 * float(ray_n - 1)) * dorsal * sail
	var dorsal_top: float = v * 0.75 + ray_h + v * 0.12 * dorsal
	local_h = maxf(local_h, dorsal_top)
	if finnage > 1.0:
		var veil: float = finnage
		local_h = maxf(local_h, v * 0.75 * dorsal + v * 0.7 * veil)
	return local_h * depth


static func _merged_mesh_height(root_node: Node3D) -> float:
	var lo: float = INF
	var hi: float = -INF
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var ab: AABB = mi.get_aabb()
				var t: Transform3D = mi.global_transform
				for i in 8:
					var corner: Vector3 = ab.position + Vector3(
						ab.size.x * float(i & 1),
						ab.size.y * float((i >> 1) & 1),
						ab.size.z * float((i >> 2) & 1))
					var wy: float = (t * corner).y
					lo = minf(lo, wy)
					hi = maxf(hi, wy)
		for child in n.get_children():
			stack.append(child)
	if hi < lo:
		return 0.0
	return hi - lo


static func _print_table(rows: Array[Dictionary], wpp: float) -> void:
	print("=== silhouette_probe (VD #9) smallest-first ===")
	print("  px_h   flag   scale   depth  length  species")
	print("  ----   ----   -----   -----  ------  -------")
	for row in rows:
		var px: float = float(row["px"])
		var flag: String = "  LOW" if px < MIN_READABLE_PX else "     "
		print(" %5.1f  %s  %5.2f  %5.2f   %4.2f  %s" % [
			px, flag,
			float(row["scale"]), float(row["depth"]), float(row["length"]),
			String(row["key"])])
	print("(world_per_pixel=%.5f)" % wpp)