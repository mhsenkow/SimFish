extends SceneTree

# BEAUTY_2000 0765 — a glowing fish lights the specks beside it.
# BEAUTY_2000 0778 — the lava lamp and the clock bloom softly.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_glow_room")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var snow: String = FileAccess.get_file_as_string("res://shaders/mote.gdshader")
	var clock: int = world.find("func _build_room_clock")
	var lava: int = world.find("func _build_room_lava_lamp")
	t.check(fish.contains("_biolum_live"), "a glowing fish remembers its light")
	t.check(world.contains("func _push_biolum_motes"), "that light is handed to the snow")
	t.check(snow.contains("biolum_pts"), "a speck near the glow brightens")
	t.check(clock >= 0 and world.find("make_emissive", clock) > clock, "the clock face can bloom")
	t.check(lava >= 0 and world.find("make_emissive", lava) > lava, "the lava wax can bloom")
	quit(t.finish())
