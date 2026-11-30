extends SceneTree

# BEAUTY_2000 0695 — the extra water effects stay off on the lowest tier.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_water_potato")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var at: int = world.find("var low_tier")
	var body: String = world.substr(at, 2200)
	t.check(at >= 0, "the water pass knows the tier")
	t.check(body.contains("shimmer = 0.0"), "heater shimmer is off on the low tier")
	t.check(body.contains("cone = 0.0"), "the cloudy beam is off on the low tier")
	t.check(body.contains("mirror = 0.0"), "the underside mirror is off on the low tier")
	quit(t.finish())
