extends SceneTree

# BEAUTY_2000 0655 — still water gathers a little snow.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_still_eddy")
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(src.contains("func _spawn_still_mote"), "quiet water can hold a mote")
	t.check(src.contains("quiet_spd > 0.12"), "only the slow water keeps it")
	t.check(src.contains("func _spawn_eddy_motes"), "a stone can turn a small eddy")
	t.check(src.contains("flow_turbulence_at"), "the eddy follows the turbulence")
	quit(t.finish())
