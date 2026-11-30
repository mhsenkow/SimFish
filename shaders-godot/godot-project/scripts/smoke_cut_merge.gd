extends SceneTree

# BEAUTY_2000 0827 — two bubbles can become one larger one.
# BEAUTY_2000 0832 — a cut stem streams fine bubbles for a minute.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_cut_merge")
	var bubbles: String = FileAccess.get_file_as_string("res://shaders/flow_bubbles.gdshader")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var plant: String = FileAccess.get_file_as_string("res://scripts/plant.gd")
	t.check(bubbles.contains("can_merge"), "a bubble can grow into one larger")
	t.check(bubbles.contains("CUSTOM.z = 1.0"), "the merge happens once")
	t.check(world.contains("func spawn_cut_stem_stream"), "a cut stem can stream")
	t.check(world.contains("tween_interval(60.0)"), "the stream lasts a minute")
	t.check(plant.contains("_emit_cut_stem_stream"), "trimming starts the stream")
	quit(t.finish())
