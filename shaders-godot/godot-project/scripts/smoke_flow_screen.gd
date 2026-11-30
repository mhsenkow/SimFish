extends SceneTree

# BEAUTY_2000 #0210. The CPU flow map encodes velocity and goes neutral at rest.


const FlowCpu = preload("res://scripts/flow_screen_cpu.gd")


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_flow_screen")
	var neutral: Image = FlowCpu.neutral_image(8, 4)
	var rest: Color = neutral.get_pixel(4, 2)
	t.approx(rest.r, 0.5, "neutral flow is centred")
	t.approx(rest.a, 0.0, "neutral flow has no coverage")
	var moving: Image = FlowCpu.neutral_image(8, 4)
	FlowCpu.fill_box(moving, Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 2.0, 2.0),
		func(_pos: Vector3) -> Vector3: return Vector3(0.4, 0.0, 0.0))
	var mid: Color = moving.get_pixel(4, 2)
	t.check(mid.r > 0.55, "a +x current encodes above neutral (got %.3f)" % mid.r)
	t.check(mid.a > 0.9, "a filled box covers the map (got %.3f)" % mid.a)
	var still: Image = FlowCpu.neutral_image(8, 4)
	FlowCpu.fill_box(still, Vector3.ZERO, Vector3(1.0, 1.0, 1.0),
		func(_pos: Vector3) -> Vector3: return Vector3.ZERO)
	var zero: Color = still.get_pixel(4, 2)
	t.approx(zero.r, 0.5, "zero velocity stays neutral")
	t.approx(zero.g, 0.5, "zero velocity stays neutral on y")
	quit(t.finish())
