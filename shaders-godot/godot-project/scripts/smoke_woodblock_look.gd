extends SceneTree

# BEAUTY_2000 0422 — the woodblock water fades from Prussian blue.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_woodblock_look")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_woodblock.gdshader")
	t.check(src.contains("bokashi"), "water carries a printed gradient")
	t.check(src.contains("ink_vermilion"), "the plate snaps to named inks")
	t.check(src.contains("across / 10.0"), "current lines are ten pixels apart")
	t.check(src.contains("hook"), "the surface can grow wave claws")
	t.check(src.contains("scallop"), "fish carry a faint scale pattern")
	t.check(src.contains("paper_age"), "the paper can age")
	var finish: String = FileAccess.get_file_as_string("res://shaders/look_woodblock_finish.gdshader")
	t.check(finish.contains("0.04"), "grain stays within two percent")
	t.check(RenderLook.WOODBLOCK_INKS.size() == 8, "there are eight woodblock inks")
	t.check(RenderLook.uses_finish_pass("woodblock"), "grain has a finish pass")
	quit(t.finish())
