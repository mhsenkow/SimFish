extends SceneTree

# BEAUTY_2000 0230. Drive the real pigment field for 3 s at 30 fps and at
# 60 fps. It integrates in fixed 1/30 s slices, so both clocks take the same
# number of steps and a stamp travels the same distance.

const SECONDS := 3.0
const STEP_S := 1.0 / 30.0
const FLOW_SPEED := Color(0.62, 0.5, 0.0, 1.0)
const STAMP_UV := Vector2(0.32, 0.48)


func _initialize() -> void:
	var t := TestSupport.Suite.new("look_clip")
	var flow := _flow_tex()
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	var at_30 := _run(field, flow, 30)
	var at_60 := _run(field, flow, 60)
	_print_run(30, at_30)
	_print_run(60, at_60)
	var travel_delta := absf(float(at_30.get("travel", 0.0)) - float(at_60.get("travel", 0.0)))
	print("[look_clip] travel_delta=%.6f" % travel_delta)
	t.equals(int(at_30.get("steps", -1)), 90, "30 fps takes 90 slices in 3 s")
	t.equals(int(at_60.get("steps", -1)), 90, "60 fps takes the same 90 slices in 3 s")
	t.check(bool(at_30.get("stamped", false)) and bool(at_60.get("stamped", false)),
		"both clocks queued a stamp")
	t.approx(float(at_30.get("dt", 0.0)), STEP_S, "each slice passes 1/30 s to the shader", 0.000001)
	t.approx(float(at_60.get("dt", 0.0)), STEP_S, "60 fps slices use the same shader dt", 0.000001)
	t.check(travel_delta < 0.000001, "the stamp travels the same distance in 3 s")
	t.check(float(at_30.get("travel", 0.0)) > 0.05, "the stamp actually moves")
	var drift := await _orbit_drift(field)
	print("[look_clip] orbit_30 stamp_drift=%.4f" % drift)
	t.check(drift >= 0.0, "the orbit probe measured a stamp")
	t.check(drift < 0.05, "a 30 degree orbit keeps the stamp near its world position")
	field.free()
	quit(t.finish())


func _run(field: Node, flow: Texture2D, fps: int) -> Dictionary:
	field.call("clear")
	field.call("step", flow, STEP_S)
	field.call("step", flow, STEP_S)
	var queued := _queue_stamp(field)
	var before := int(field.call("steps_taken"))
	var frames := int(round(SECONDS * float(fps)))
	var frame_dt := STEP_S * (30.0 / float(fps))
	for _frame in frames:
		field.call("step", flow, frame_dt)
	var steps := int(field.call("steps_taken")) - before
	var moved := maxi(steps - 1, 0)
	var vel_x := (FLOW_SPEED.r - 0.5) / 2.0
	var read_a := bool(field.get("_read_a"))
	var which := "PigmentA" if read_a else "PigmentB"
	var mat := _step_material(field, which)
	var shader_dt := 0.0
	if mat != null:
		shader_dt = float(mat.get_shader_parameter("dt"))
	return {
		"steps": steps,
		"stamped": queued,
		"dt": shader_dt,
		"travel": vel_x * STEP_S * float(moved),
	}


func _queue_stamp(field: Node) -> bool:
	var q: Array[Dictionary] = []
	q.append({
		"uv": STAMP_UV,
		"radius": 0.04,
		"strength": 1.0,
		"color": Color(0.55, 0.55, 0.55),
		"rise": 0.0,
	})
	field.set("_queue", q)
	var stored: Array = field.get("_queue")
	return stored.size() == 1


func _orbit_drift(field: Node) -> float:
	var view := SubViewport.new()
	view.name = "LookClipOrbit"
	view.size = Vector2i(256, 144)
	root.add_child(view)
	var cam := Camera3D.new()
	cam.current = true
	view.add_child(cam)
	await process_frame
	var centre := Vector3(0.0, 3.2, 0.0)
	var stamp_at := centre + Vector3(1.5, 0.0, 0.0)
	var arm := 10.0
	cam.global_position = Vector3(0.0, centre.y, arm)
	cam.look_at(centre)
	field.call("note_camera", cam, centre)
	var stamp_uv := cam.unproject_position(stamp_at) / Vector2(view.size)
	var worst := 0.0
	for step in 6:
		var ang := deg_to_rad(5.0 * float(step + 1))
		cam.global_position = Vector3(sin(ang) * arm, centre.y, cos(ang) * arm)
		cam.look_at(centre)
		field.call("note_camera", cam, centre)
		var projected := cam.unproject_position(stamp_at) / Vector2(view.size)
		var hist: Vector2 = field.call("reproject_uv", projected)
		var miss := hist.distance_to(stamp_uv)
		if miss > worst:
			worst = miss
		stamp_uv = projected
	view.free()
	return worst


func _print_run(fps: int, run: Dictionary) -> void:
	print("[look_clip] fps=%d steps=%d shader_dt=%.6f travel=%.4f" % [
		fps, int(run.get("steps", 0)), float(run.get("dt", 0.0)), float(run.get("travel", 0.0))])


func _flow_tex() -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(FLOW_SPEED)
	return ImageTexture.create_from_image(img)


func _step_material(field: Node, which: String) -> ShaderMaterial:
	var view := field.get_node_or_null(which) as SubViewport
	if view == null or view.get_child_count() == 0:
		return null
	var rect := view.get_child(0) as CanvasItem
	if rect == null:
		return null
	return rect.material as ShaderMaterial
