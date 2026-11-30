extends SceneTree

# BEAUTY_2000 0257 — a shoal stamps one ribbon, and each member stamps less often.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_school")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var ribbon := world.substr(world.find("func _stamp_school_ribbons"), 2200)
	t.check(ribbon.contains("_school_ribbon_t = 1.0"), "one ribbon each second")
	t.check(ribbon.contains("pattern != \"school\" and pattern != \"shoal\""),
		"only shoaling species draw a ribbon")
	t.check(ribbon.contains("stamp_pigment(sum / float(n), 0.5, avg, 0.12)"),
		"the stamp sits on the school centroid in the average colour")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var rate_at := fish.find("_pigment_stamp_t = 1.2")
	var rate := fish.substr(maxi(rate_at - 180, 0), 220)
	t.check(rate.contains("swim_pattern == \"school\" or swim_pattern == \"shoal\""),
		"shoaling fish stamp less often")
	quit(t.finish())
