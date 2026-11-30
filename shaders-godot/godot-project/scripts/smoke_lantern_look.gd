extends SceneTree

# BEAUTY_2000 0472 — living things carry their own glow.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_lantern_look")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_lantern.gdshader")
	t.check(src.contains("alive"), "fish and plants add a halo")
	t.check(src.contains("pigment_tex"), "wakes leave a light trail")
	t.check(src.contains("mote"), "bright specks become discs")
	t.check(src.contains("lace"), "caustics become thin threads")
	t.check(src.contains("fixture"), "the glow is warmer near the lamp")
	t.check(src.contains("mix(0.5, 0.18"), "noon still halves the room")
	t.check(src.contains("lantern_frame"), "a paper frame is optional")
	t.check(src.contains("1.047"), "the glow breathes over about six seconds")
	t.check(src.contains("motion_scale"), "reduced motion holds the glow still")
	var look: Dictionary = RenderLook.entry("lantern")
	t.check(String(look.get("description", "")).contains("half as bright"),
		"the description says noon stays dim")
	t.check(RenderLook.uses_pigment_field("lantern"), "trails can read the pigment field")
	quit(t.finish())
