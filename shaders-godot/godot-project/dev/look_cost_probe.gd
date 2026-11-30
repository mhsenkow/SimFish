extends SceneTree

# BEAUTY_2000 #0054. Boots the real main scene, samples a few frames on each
# look, and prints one median-ms line per look. Not headless: the dummy
# renderer does not time a real frame. Run through scripts/dev_run.sh.
#
#   LOOK_COST_SETTLE=90 LOOK_COST_SAMPLES=24 \
#     scripts/dev_run.sh --path shaders-godot/godot-project res://dev/look_cost_probe.gd

const RenderLookScript = preload("res://scripts/render_look.gd")

var _main: Node = null
var _looks: PackedStringArray = PackedStringArray()
var _look_i: int = 0
var _phase: String = "boot"
var _left: int = 0
var _samples: Array[float] = []
var _settle: int = 90
var _sample_n: int = 24


func _initialize() -> void:
	await process_frame
	var cfg := root.get_node_or_null("TankConfig")
	if cfg == null:
		push_error("[look_cost] TankConfig missing")
		quit(1)
		return
	cfg.set("capture_mode", true)
	if cfg.has_method("reset_to_defaults"):
		cfg.reset_to_defaults()
	_settle = maxi(int(OS.get_environment("LOOK_COST_SETTLE") if OS.get_environment("LOOK_COST_SETTLE") != "" else "90"), 1)
	_sample_n = maxi(int(OS.get_environment("LOOK_COST_SAMPLES") if OS.get_environment("LOOK_COST_SAMPLES") != "" else "24"), 4)
	for id in RenderLookScript.LOOKS.keys():
		_looks.append(String(id))
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)
	_phase = "settle"
	_left = _settle
	print("[look_cost] looks=%s settle=%d samples=%d" % [",".join(_looks), _settle, _sample_n])


func _process(dt: float) -> bool:
	if _phase == "boot" or _look_i >= _looks.size():
		return false
	if _phase == "settle":
		_left -= 1
		if _left > 0:
			return false
		_phase = "sample"
		_samples.clear()
		_apply_look()
		_left = 8
		return false
	if _phase == "sample":
		if _left > 0:
			_left -= 1
			return false
		_samples.append(dt * 1000.0)
		if _samples.size() < _sample_n:
			return false
		_samples.sort()
		var mid: float = _samples[int(float(_samples.size()) * 0.5)]
		print("[look_cost] %s median_ms=%.2f n=%d" % [_looks[_look_i], mid, _samples.size()])
		_look_i += 1
		if _look_i >= _looks.size():
			print("[look_cost] done")
			quit(0)
			return true
		_phase = "settle"
		_left = 12
		_apply_look()
	return false


func _apply_look() -> void:
	var cfg := root.get_node_or_null("TankConfig")
	if cfg != null and cfg.has_method("notify_look_changed"):
		cfg.set("render_look", _looks[_look_i])
		cfg.notify_look_changed(_looks[_look_i])
	elif _main != null and _main.has_method("_apply_render_config"):
		if cfg != null:
			cfg.set("render_look", _looks[_look_i])
		_main.call("_apply_render_config")
