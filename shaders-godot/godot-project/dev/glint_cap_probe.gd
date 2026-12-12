# VISUAL_TRUTH #059 — meter open-water sparkle against GlintBudget / water #054.
# scripts/dev_run.sh --script res://dev/glint_cap_probe.gd
extends SceneTree

# Must match water.gdshader IAQ_OPEN_GLINT_THRESHOLD.
const OPEN_GLINT_THRESHOLD := 0.9962

var _half_w := 8.0
var _half_d := 4.0
var _floor_y := 1.0
var _surface_y := 6.5
var _step := 0.25


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("TankConfig").capture_mode = true
	var suite := TestSupport.Suite.new("glint_cap_probe")
	suite.equals(GlintBudget.MAX_GLINTS_PER_FRAME, 12, "authoritative glint cap")
	# Read live shader constant directly so probe cannot drift from water.gdshader (QA-033).
	var water_src: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	var re_thr := RegEx.new()
	re_thr.compile("IAQ_OPEN_GLINT_THRESHOLD\\s*=\\s*([0-9.]+)")
	var m_thr := re_thr.search(water_src)
	var live_thr: float = float(m_thr.get_string(1)) if m_thr != null else -1.0
	suite.check(m_thr != null, "water.gdshader defines IAQ_OPEN_GLINT_THRESHOLD")
	suite.approx(live_thr, OPEN_GLINT_THRESHOLD, "probe threshold matches water.gdshader", 0.0001)
	# Also verify SurfaceField instantiates and exposes a live texture alongside GlintBudget.
	var sf := SurfaceField.new(_half_w, _half_d)
	suite.check(sf.texture() != null, "SurfaceField publishes live texture")
	suite.check(sf.sample_slope(Vector2(0.5, 0.5)).is_finite(), "SurfaceField slope is finite")
	var frames: Array[Dictionary] = []
	var max_raw := 0
	var max_budgeted := 0
	for fi in 8:
		var tt := fi * 0.37 + 1.1
		var raw := _count_shader_candidates(tt, 0.85)
		var budgeted := _apply_budget(raw)
		frames.append({"frame": fi, "time": tt, "raw_candidates": raw, "budgeted": budgeted})
		max_raw = maxi(max_raw, raw)
		max_budgeted = maxi(max_budgeted, budgeted)
	var dim_raw := _count_shader_candidates(0.0, 0.2)
	frames.append({"frame": -1, "label": "weak_beam", "raw_candidates": dim_raw, "budgeted": 0})
	suite.check(dim_raw == 0, "beam below 0.5 produces zero open-water glint candidates")
	suite.check(max_budgeted <= GlintBudget.MAX_GLINTS_PER_FRAME,
		"budgeted glints never exceed MAX_GLINTS_PER_FRAME")
	suite.check(max_raw >= max_budgeted,
		"raw candidates meet or exceed the budgeted count (sparse gate + cap)")
	print("[glint_cap_probe] cap=%d threshold=%.4f max_raw=%d max_budgeted=%d"
		% [GlintBudget.MAX_GLINTS_PER_FRAME, OPEN_GLINT_THRESHOLD, max_raw, max_budgeted])
	print("[glint_cap_probe] ", JSON.stringify(frames))
	var out := OS.get_environment("GLINT_CAP_PROBE_OUT")
	if out.is_empty():
		out = "user://glint_cap_probe"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var file := FileAccess.open(out.path_join("frames.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(frames, "\t"))
	file.close()
	var status := suite.finish()
	quit(status)


func _glint_hash(cell: Vector2) -> float:
	return fposmod(sin(cell.dot(Vector2(127.1, 311.7))) * 43758.5453, 1.0)


func _open_mid(depth_norm: float) -> float:
	return smoothstep(0.18, 0.42, depth_norm) * (1.0 - smoothstep(0.58, 0.85, depth_norm))


func _count_shader_candidates(time: float, beam_strength: float) -> int:
	if beam_strength < 0.5:
		return 0
	var span := maxf(_surface_y - _floor_y, 0.15)
	var depth_norm := 0.38
	var open_k := _open_mid(depth_norm)
	if open_k < 0.001:
		return 0
	var wy := _surface_y - depth_norm * span
	var count := 0
	var x := -_half_w
	while x <= _half_w:
		var z := -_half_d
		while z <= _half_d:
			var cell := Vector2(floor(x * 19.0 + wy * 13.0), floor(z * 19.0 + wy * 13.0))
			var h := _glint_hash(cell)
			if h >= OPEN_GLINT_THRESHOLD:
				var twinkle := 0.35 + 0.65 * sin(time * 4.1 + h * 12.0)
				if twinkle > 0.02:
					count += 1
			z += _step
		x += _step
	return count


func _apply_budget(raw: int) -> int:
	var budget := GlintBudget.new()
	budget.begin_frame()
	var granted := 0
	for _i in raw:
		if budget.try_claim(1):
			granted += 1
		else:
			break
	return granted