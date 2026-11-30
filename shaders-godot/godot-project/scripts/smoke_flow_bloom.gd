extends SceneTree

# BEAUTY_2000 0657 — current arrows in the aquascape view.
# BEAUTY_2000 0674 — milky water puts a soft halo on the lamp.
# BEAUTY_2000 0686 — bubbles in a tall column grow as they rise.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_flow_bloom")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	var bubbles: String = FileAccess.get_file_as_string("res://shaders/flow_bubbles.gdshader")
	t.check(world.contains("func set_flow_overlay"), "the current can be drawn")
	t.check(world.contains("sample_flow(sample_at)"), "arrows come from the flow field")
	t.check(aqua.contains("\"Flow\""), "the aquascape view has a flow toggle")
	t.check(water.contains("lamp_halo"), "a bloom puts a halo on the lamp")
	t.check(bubbles.contains("rise_grow"), "tall bubbles can grow as they rise")
	t.check(world.contains("rise_grow"), "only a tall column asks them to grow")
	quit(t.finish())
