extends SceneTree

# BEAUTY_2000 0263 — substrate dust stamps a low wide puff in the cell's colour.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_dust")
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var dust := src.substr(src.find("func spawn_substrate_dust"), 900)
	t.check(dust.contains("TerrainVoxelGrid.DISPLAY_RAMP"), "the puff takes the cell's display ramp")
	t.check(dust.contains("stamp_pigment(pos, 0.62, ramp[0], 0.06, -0.4)"),
		"the puff is low, wide, and sinks")
	var creature := src.substr(src.find("func spawn_creature_substrate_dust"), 220)
	t.check(creature.contains("spawn_substrate_dust(pos)"), "creature dust uses the same puff")
	quit(t.finish())
