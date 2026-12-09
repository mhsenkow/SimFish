extends SceneTree

# VISUAL_TRUTH_500 #005 / #424 — UI token smoke (failing gate on violations).

const _PANEL_SCRIPTS: Array[String] = [
	"res://scripts/notifications_panel.gd",
	"res://scripts/adopt_panel.gd",
	"res://scripts/library_panel.gd",
	"res://scripts/residents_panel.gd",
	"res://scripts/mind_panel.gd",
	"res://scripts/chronicle_panel.gd",
	"res://scripts/camera_views_panel.gd",
	"res://scripts/settings_panel.gd",
	"res://scripts/render_panel.gd",
	"res://scripts/sound_panel.gd",
	"res://scripts/tank_menu.gd",
]


func _init() -> void:
	var t := TestSupport.Suite.new("smoke_ui_theme_tokens")
	var re_radius := RegEx.new()
	re_radius.compile("set_corner_radius_all\\s*\\(\\s*\\d+\\s*\\)")
	var re_color := RegEx.new()
	re_color.compile("Color\\s*\\(\\s*0\\.\\d+")
	var scanned := 0
	var radius_hits := 0
	var color_hits := 0
	for path in _PANEL_SCRIPTS:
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
	t.check(scanned >= 8, "scanned at least 8 panel scripts (got %d)" % scanned)
	t.check(radius_hits == 0,
		"no hardcoded set_corner_radius_all literals (%d hits)" % radius_hits)
	t.check(color_hits == 0,
		"no raw Color(0.* literals in panel scripts (%d hits)" % color_hits)
	_audit_panel_theme_meta(t)
	quit(t.finish())


func _audit_panel_theme_meta(t: TestSupport.Suite) -> void:
	var card := PanelTheme.panel_card("Audit")
	t.check(card.has_meta(&"panel_chrome"), "panel_card() sets panel_chrome meta (#423)")
	var sub := PanelTheme.make_subtitle("Context")
	t.check(sub.has_meta(&"fg_role"), "make_subtitle() sets fg_role meta (#423)")
	var sec := PanelTheme.make_section("Section")
	t.check(sec.has_meta(&"fg_role"), "make_section() sets fg_role meta (#423)")
