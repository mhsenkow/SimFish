extends SceneTree

# VISUAL_TRUTH_500 #005 / #424 / QA-007 — UI token smoke (failing gate on violations).
# Auto-discovers every *_panel.gd script plus tank_menu.gd so newly added panels
# cannot bypass the token gate.

const _EXTRA_SCRIPTS: Array[String] = [
	"res://scripts/tank_menu.gd",
]


func _init() -> void:
	var t := TestSupport.Suite.new("smoke_ui_theme_tokens")
	var re_radius := RegEx.new()
	re_radius.compile("set_corner_radius_all\\s*\\(\\s*\\d+\\s*\\)")
	var re_color := RegEx.new()
	re_color.compile("Color\\s*\\(\\s*0\\.\\d+")

	var targets: Array[String] = _discover_panel_scripts()
	var scanned := 0
	var radius_hits := 0
	var color_hits := 0
	for path in targets:
		if not FileAccess.file_exists(path):
			continue
		scanned += 1
		var src := FileAccess.get_file_as_string(path)
		var r_matches := re_radius.search_all(src)
		var c_matches := re_color.search_all(src)
		radius_hits += r_matches.size()
		color_hits += c_matches.size()
		if r_matches.size() > 0 or c_matches.size() > 0:
			print("  [token-audit] %s: literal_radii=%d literal_colors=%d" % [
				path.get_file(), r_matches.size(), c_matches.size()
			])
	print("[smoke_ui_theme_tokens] scanned=%d literal_radii=%d literal_colors=%d" % [
		scanned, radius_hits, color_hits
	])
	t.check(scanned >= 11, "scanned at least 11 panel scripts (got %d)" % scanned)
	t.check(radius_hits == 0,
		"no hardcoded set_corner_radius_all literals (%d hits)" % radius_hits)
	t.check(color_hits == 0,
		"no raw Color(0.* literals in panel scripts (%d hits)" % color_hits)
	_audit_panel_theme_meta(t)
	quit(t.finish())


func _discover_panel_scripts() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open("res://scripts")
	if dir != null:
		dir.list_dir_begin()
		var fn: String = dir.get_next()
		while fn != "":
			if not dir.current_is_dir() and fn.ends_with("_panel.gd") and not fn.begins_with("smoke_"):
				out.append("res://scripts/" + fn)
			fn = dir.get_next()
		dir.list_dir_end()
	for extra in _EXTRA_SCRIPTS:
		if not out.has(extra):
			out.append(extra)
	out.sort()
	return out


func _audit_panel_theme_meta(t: TestSupport.Suite) -> void:
	var card := PanelTheme.panel_card("Audit")
	t.check(card.has_meta(&"panel_chrome"), "panel_card() sets panel_chrome meta (#423)")
	var sub := PanelTheme.make_subtitle("Context")
	t.check(sub.has_meta(&"fg_role"), "make_subtitle() sets fg_role meta (#423)")
	var sec := PanelTheme.make_section("Section")
	t.check(sec.has_meta(&"fg_role"), "make_section() sets fg_role meta (#423)")
	card.free()
	sub.free()
	sec.free()
