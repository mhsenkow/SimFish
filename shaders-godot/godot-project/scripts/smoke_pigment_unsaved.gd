extends SceneTree

# BEAUTY_2000 0218 — pigment is cosmetic and is not written into a tank save.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_unsaved")
	var field: String = FileAccess.get_file_as_string("res://scripts/pigment_field.gd")
	t.check(field.contains("Do not add pigment to save data"), "the field says it is not saved")
	var sim: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	var save_at: int = sim.find("func save_state")
	var save_body: String = sim.substr(save_at, 4000)
	t.check(save_at >= 0, "the sim has a save")
	t.check(not save_body.contains("pigment"), "the sim save does not store pigment")
	var saves: String = FileAccess.get_file_as_string("res://scripts/save_manager.gd")
	t.check(not saves.contains("pigment"), "the save manager does not store pigment")
	quit(t.finish())
