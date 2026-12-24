extends SceneTree

# BEAUTY_2000 1946 — a brighter parent's hue stays in the child.
# BEAUTY_2000 1970 — accessibility settings sit on their own page.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_lineage_hue")
	var pigment = load("res://scripts/fish_pigment.gd")
	var warm := Color(0.86, 0.16, 0.1)
	var cool := Color(0.12, 0.18, 0.42)
	var child: Color = pigment.blend_parents(warm, cool, 0.5)
	var to_warm: float = _hue_gap(child.h, warm.h)
	var to_cool: float = _hue_gap(child.h, cool.h)
	t.check(to_warm < to_cool, "the child keeps the brighter hue")
	var settings: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	var tab: int = -1
	var tabs: Array = load("res://scripts/settings_panel.gd").SETTINGS_TABS
	for i in tabs.size():
		if String(tabs[i]["id"]) == "accessibility":
			tab = i
	t.check(tab >= 0 and settings.contains(
		"var vbox_access := _new_settings_tab(_settings_tabs, SETTINGS_TABS[%d])" % tab),
		"accessibility has its own page")
	t.check(settings.contains("_row_host(vbox_access).add_child(_reduced_motion_check)"), "reduced motion is on that page")
	t.check(settings.contains("vbox_access, \"UI font scale\""), "font size is on that page")
	quit(t.finish())


func _hue_gap(a: float, b: float) -> float:
	var gap: float = absf(a - b)
	return minf(gap, 1.0 - gap)
