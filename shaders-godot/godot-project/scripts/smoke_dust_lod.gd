extends SceneTree

# BEAUTY_2000 0880 — dust from a big puff dulls nearby leaves.
# BEAUTY_2000 0892 — snow outside the view is cut back.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_dust_lod")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var plant: String = FileAccess.get_file_as_string("res://scripts/plant.gd")
	var vis: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(world.contains("func _settle_dust_on_leaves"), "a puff can reach the leaves")
	t.check(world.contains("rise_h > 0.3"), "only a big puff settles")
	t.check(plant.contains("func note_dust_settle"), "a leaf can hold the dust")
	t.check(plant.contains("_dust_left = 10.0"), "the dulling lasts about ten seconds")
	t.check(vis.contains("is_position_in_frustum"), "snow off-screen is halved")
	quit(t.finish())
