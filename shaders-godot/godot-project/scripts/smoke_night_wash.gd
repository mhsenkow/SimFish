extends SceneTree

# BEAUTY_2000 1909 — tetras and pencilfish pale at night and colour up by day.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_night_wash")
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(src.contains("func _pales_at_night"), "night paling has a species gate")
	t.check(src.contains("tetra") and src.contains("pencil"), "tetras and pencilfish are included")
	t.check(src.contains("func _tick_night_wash"), "the wash is ticked")
	t.check(src.contains("h.set_color(base.lerp(washed, pale))"), "colour returns toward the real body by day")
	quit(t.finish())
