extends SceneTree

# BEAUTY_2000 1552–1553 — new wood blooms, then the bloom and the tannin clear.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_hardscape_age")
	var lib: GDScript = load("res://scripts/hardscape_age.gd") as GDScript
	t.check(lib != null, "hardscape_age.gd loads")
	if lib == null:
		quit(t.finish())
		return
	t.check(lib.biofilm_target(1.0) > 0.5, "new wood carries a biofilm bloom")
	t.check(lib.biofilm_target(20.0) < 0.15, "the bloom clears after the first weeks")
	t.check(lib.tannin_leach(0.5) > 0.9, "new wood leaches tannin")
	t.check(lib.tannin_leach(14.0) < 0.05, "the leach fades after the first days")
	t.check(lib.patina_age_01(30.0) > 0.3 and lib.patina_age_01(30.0) < 0.4,
		"thirty days is a third of the patina span")
	var shader: String = FileAccess.get_file_as_string("res://shaders/substrate_caustic.gdshader")
	t.check(shader.contains("patina_age") and shader.contains("scrub_sparkle"),
		"age and scrub reach the hardscape shader")
	t.check(shader.contains("crevice") and shader.contains("water_surface_y"),
		"moss prefers crevices and the waterline is marked")
	quit(t.finish())
