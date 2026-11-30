extends SceneTree

# A frozen portrait fish (Creature Creator, Life Library) is painted as a
# settled adult. init_genome derives maturity from age, so a fresh fish is a
# fry, and the group wash draws a fry at a fifth of its saturation.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_portrait_colour")
	var host := Node3D.new()
	root.add_child(host)
	var f := Fish.new()
	host.add_child(f)
	f.maturity = Fish.MATURITY_ADULT
	f.init_genome({
		"species": "glassdart",
		"base_color": Color(0.25, 0.45, 0.78),
		"accent_color": Color(0.92, 0.84, 0.48),
	})
	t.check(f.maturity == Fish.MATURITY_FRY, "a fresh fish is still a fry after init_genome")
	f.pose_as_adult_portrait()
	t.check(f.maturity == Fish.MATURITY_ADULT, "the portrait is an adult")
	t.approx(float(f.get("_color_maturity")), 1.0, "the portrait has its adult colouring")
	t.check(f._shy_k() < 0.01, "the portrait carries no newcomer pallor")
	var creator: String = FileAccess.get_file_as_string("res://scripts/creature_creator.gd")
	var library: String = FileAccess.get_file_as_string("res://scripts/library_panel.gd")
	t.check(creator.contains("pose_as_adult_portrait()"), "the creature creator poses its preview")
	t.check(library.contains("pose_as_adult_portrait()"), "the life library poses its preview")
	host.queue_free()
	quit(t.finish())
