extends SceneTree

# BEAUTY_2000 0238 — a second view drops the pigment field back to the water wash.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_split")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var gate := src.substr(src.find("func _ensure_pigment_field"), 900)
	t.check(gate.contains("not _multi_view_active()"), "split views do not build the pigment field")
	t.check(gate.contains("pigment_gain\", 0.0"), "the look falls back to the static wash")
	var multi := src.substr(src.find("func _multi_view_active"), 280)
	t.check(multi.contains("portal_container.visible"), "an open portal is a second view")
	t.check(multi.contains("_follow_mode != FollowMode.OFF"), "a follow magnifier is a second view")
	var pip := src.substr(src.find("func _update_portal_pip"), 700)
	t.check(pip.contains("_sync_pigment_views()"), "opening or closing the portal refreshes the field")
	quit(t.finish())
