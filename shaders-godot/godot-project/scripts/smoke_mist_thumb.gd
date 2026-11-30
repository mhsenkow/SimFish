extends SceneTree

# BEAUTY_2000 0678 — CO2 mist rides the current.
# BEAUTY_2000 0698 — a photo asks the surface for more wave.
# BEAUTY_2000 0699 — a menu card can wear the tank's water colour.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_mist_thumb")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var thumbs: String = FileAccess.get_file_as_string("res://scripts/tank_thumbnail.gd")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	var mist: int = world.find("func _add_co2_checker")
	t.check(mist >= 0 and world.find("flow_bubbles.gdshader", mist) > mist, "the diffuser mist uses the current")
	t.check(world.contains("screenshot_boost_active()"), "a photo raises the waves")
	t.check(world.contains("wave2_amplitude"), "the second wave rises with the shot")
	t.check(thumbs.contains("func water_colors_from_config"), "a card can read the water preset")
	t.check(menu.contains("top_color"), "an empty card wears that colour")
	var plain: Image = preload("res://scripts/tank_thumbnail.gd").illustration(20)
	var tea: Image = preload("res://scripts/tank_thumbnail.gd").illustration(20, Color(0.72, 0.48, 0.22))
	t.check(plain.get_pixel(40, 40) != tea.get_pixel(40, 40), "a set preset changes the illustration")
	t.check(plain.get_pixel(40, 40) == Color("25434b"), "an unset tank keeps the old water")
	quit(t.finish())
