# Headless sweep for Node3D / MultiMesh transforms that go non-finite (QA-018 / QA-034).
# Supports multi-scenario sweeps via NAN_PROBE_SCENARIOS (e.g. "valli_jungle,reef,hex_jungle")
# and JSON reporting via NAN_PROBE_OUT.
#
#   scripts/dev_run.sh --headless --path shaders-godot/godot-project \
#     --script res://dev/nan_transform_probe.gd
extends SceneTree

const ScenarioPickerScript = preload("res://scripts/scenario_picker.gd")

const WARMUP_FRAMES: int = 240
const SAMPLE_FRAMES: int = 180


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var cfg: Node = root.get_node_or_null("TankConfig")
	if cfg != null:
		cfg.set("capture_mode", true)
	var saves: Node = root.get_node_or_null("TankSaves")
	if saves != null and saves.has_method("has_state_for_active_slot") \
			and bool(saves.call("has_state_for_active_slot")):
		push_error("nan_transform_probe: active save slot holds a tank; run through scripts/dev_run.sh")
		quit(2)
		return
	var main_ps: PackedScene = load("res://main.tscn") as PackedScene
	if main_ps == null:
		push_error("nan_transform_probe: cannot load main.tscn")
		quit(1)
		return

	var scen_env: String = OS.get_environment("NAN_PROBE_SCENARIOS").strip_edges()
	var scenarios: Array[String] = []
	if scen_env.is_empty():
		scenarios.append("")
	else:
		for s in scen_env.split(",", false):
			scenarios.append(s.strip_edges())

	var warmup: int = int(OS.get_environment("NAN_PROBE_WARMUP")) \
		if OS.get_environment("NAN_PROBE_WARMUP").strip_edges() != "" else WARMUP_FRAMES
	var samples: int = int(OS.get_environment("NAN_PROBE_SAMPLES")) \
		if OS.get_environment("NAN_PROBE_SAMPLES").strip_edges() != "" else SAMPLE_FRAMES

	var all_reports: Array = []
	var total_bad: int = 0

	for scen_id in scenarios:
		if cfg != null:
			if cfg.has_method("reset_to_defaults"):
				cfg.call("reset_to_defaults")
			cfg.set("capture_mode", true)
			if not scen_id.is_empty():
				for sc in ScenarioPickerScript.SCENARIOS:
					if String(sc.get("id", "")) == scen_id:
						ScenarioPickerScript.apply_scenario(sc, cfg)
						break
		var main: Node = main_ps.instantiate()
		root.add_child(main)
		var hits: Dictionary = {}
		var first_detail: Dictionary = {}
		for i in range(warmup + samples):
			await process_frame
			if i < warmup:
				continue
			_sweep(root, hits, first_detail)
		main.queue_free()
		await process_frame
		await process_frame
		total_bad += hits.size()
		all_reports.append({
			"scenario": scen_id if not scen_id.is_empty() else "default",
			"unique_bad_paths": hits.size(),
			"hits": hits,
			"first_detail": first_detail,
		})
		print("=== nan_transform_probe (%s) ===" % (scen_id if not scen_id.is_empty() else "default"))
		print("unique bad paths: %d" % hits.size())
		var keys: Array = hits.keys()
		keys.sort_custom(func(a, b): return int(hits[a]) > int(hits[b]))
		for idx in mini(40, keys.size()):
			var k: Variant = keys[idx]
			print("%5d  %s" % [hits[k], k])
			if first_detail.has(k):
				print("       %s" % first_detail[k])

	var out_path: String = OS.get_environment("NAN_PROBE_OUT").strip_edges()
	if not out_path.is_empty():
		var abs_out: String = ProjectSettings.globalize_path(out_path)
		DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
		var f := FileAccess.open(abs_out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify({
				"passed": total_bad == 0,
				"total_bad_paths": total_bad,
				"scenarios": all_reports,
			}, "  ") + "\n")
			f.close()

	quit(0 if total_bad == 0 else 2)


func _sweep(n: Node, hits: Dictionary, first_detail: Dictionary) -> void:
	if n is Node3D:
		var n3: Node3D = n as Node3D
		if n3.is_inside_tree():
			var gt: Transform3D = n3.global_transform
			if not gt.is_finite():
				var path: String = str(n3.get_path())
				hits[path] = int(hits.get(path, 0)) + 1
				if not first_detail.has(path):
					var parent_n: Node = n3.get_parent()
					var parent_name: String = String(parent_n.name) if parent_n != null else "?"
					first_detail[path] = "origin=%s scale=%s class=%s parent=%s" % [
						gt.origin, n3.scale, n3.get_class(), parent_name]
			if n3 is MultiMeshInstance3D:
				var mmi: MultiMeshInstance3D = n3 as MultiMeshInstance3D
				var mm: MultiMesh = mmi.multimesh
				if mm != null:
					var vis: int = mm.visible_instance_count
					var lim: int = mm.instance_count if vis < 0 else mini(vis, mm.instance_count)
					lim = mini(lim, 64)
					for j in range(lim):
						var xf: Transform3D = mm.get_instance_transform(j)
						if not xf.is_finite():
							var mp: String = "%s#mm[%d]" % [str(n3.get_path()), j]
							hits[mp] = int(hits.get(mp, 0)) + 1
							if not first_detail.has(mp):
								first_detail[mp] = "origin=%s" % xf.origin
	for c in n.get_children():
		_sweep(c, hits, first_detail)
