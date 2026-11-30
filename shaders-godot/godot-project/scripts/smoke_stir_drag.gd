extends SceneTree

# BEAUTY_2000 1861 — a drag through open water pushes the current, and no harder
# than the solver will take.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_stir_drag")
	var gentle: Vector3 = TankFlowField.stir_velocity(Vector3(0.4, 0.0, 0.0), 0.5)
	var hard: Vector3 = TankFlowField.stir_velocity(Vector3(40.0, 0.0, 0.0), 0.05)
	t.check(gentle.length() > 0.2 and gentle.length() < hard.length(), "a faster drag pushes harder")
	t.check(hard.length() <= TankFlowField.STIR_SPEED_CAP + 0.001, "the push is capped")
	var field := TankFlowField.new()
	field.setup(6.0, 3.0, 0.0, 5.0)
	field.set_threaded(false)
	field.deposit_wake(Vector3(0.0, 2.0, 0.0), hard, TankFlowField.STIR_BODY)
	var peak: float = 0.0
	var finite := true
	for i in field._imp_u.size():
		var comp: float = maxf(absf(field._imp_u[i]), maxf(absf(field._imp_v[i]), absf(field._imp_w[i])))
		if is_nan(comp) or is_inf(comp):
			finite = false
		peak = maxf(peak, comp)
	t.check(finite, "the impulse stays a number")
	t.check(peak < 1.0, "one finger cannot flood the solver")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("deposit_wake"), "the drag deposits a wake")
	t.check(src.contains("stamp_pigment"), "watercolor keeps a clear path")
	t.check(src.contains("KEY_CTRL"), "desktop stirs with Ctrl")
	t.check(src.contains("func _stir_wants") and src.contains("_aquascape.is_active"),
		"aquascape tools do not stir")
	t.check(src.contains("fast and dist"), "a fast close drag is the only startle")
	quit(t.finish())
