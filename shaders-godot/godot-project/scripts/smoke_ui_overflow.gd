extends SceneTree

# VISUAL_TRUTH_500 #451 — pseudo-localization width budgets (chips, tabs, footer).
# Complements dev/ui_capture.tscn pseudolocale pass (#409); this script is the
# fast headless gate on string metrics + ellipsis policy.

# Side-panel tab row (~348 px content); per-tab budget is generous vs scroll arrows.
const TAB_TEXT_BUDGET_PX: float = 92.0
const TAB_PAD_PX: float = 14.0
const HUD_BTN_BUDGET_PX: float = 96.0
const HUD_CHIP_BUDGET_PX: float = 128.0
const UiNavIcons := preload("res://scripts/ui_nav_icons.gd")


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ui_overflow")
	var tab_font: int = PanelTheme.SIZE_SMALL
	var hud_font: int = PanelTheme.SIZE_SMALL
	var btn_font: int = PanelTheme.SIZE_BODY
	var settings_panel_script: GDScript = load("res://scripts/settings_panel.gd")
	var settings_tabs: Array = settings_panel_script.get_script_constant_map().get("SETTINGS_TABS", [])
	var seen_icons: Dictionary = {}

	for spec in settings_tabs:
		var title: String = String(spec.get("title", ""))
		_assert_fits_or_ellipsizes(t, title, TAB_TEXT_BUDGET_PX + TAB_PAD_PX, tab_font,
			"settings tab '%s'" % title)
		var icon_id: String = String(spec.get("icon", ""))
		if icon_id.is_empty():
			continue
		t.check(UiNavIcons.has(icon_id),
			"settings tab '%s' icon '%s' exists" % [title, icon_id])
		t.check(not seen_icons.has(icon_id),
			"settings tab '%s' icon '%s' is unique (no Stock/Fauna collision)" % [title, icon_id])
		seen_icons[icon_id] = title

	var hud_labels: PackedStringArray = PackedStringArray([
		"Feed", "Care", "Water", "Filter", "Settings", "Menu",
	])
	for label in hud_labels:
		_assert_fits_or_ellipsizes(t, label, HUD_BTN_BUDGET_PX, hud_font,
			"hud button '%s'" % label)

	var chip_labels: PackedStringArray = PackedStringArray([
		"Apply", "Close", "High contrast", "Colorblind mode",
	])
	for label in chip_labels:
		_assert_fits_or_ellipsizes(t, label, HUD_CHIP_BUDGET_PX, btn_font,
			"panel control '%s'" % label)

	quit(t.finish())


func pseudo_loc(s: String) -> String:
	return "[!! " + s + " !!]"


func _assert_fits_or_ellipsizes(t: TestSupport.Suite, plain: String, max_w: float,
		font_size: int, ctx: String) -> void:
	if plain.is_empty():
		t.check(false, "%s: empty source label" % ctx)
		return
	var expanded: String = pseudo_loc(plain)
	t.check(not expanded.strip_edges().is_empty(), "%s: pseudo_loc must not be empty" % ctx)
	var ratio: float = float(expanded.length()) / float(plain.length())
	t.check(ratio >= 1.3, "%s: pseudo_loc expands length (~%.2fx)" % [ctx, ratio])
	var px: int = PanelTheme.scaled_size(font_size)
	var w: float = PanelTheme.FONT_SANS.get_string_size(
		expanded, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if w <= max_w:
		t.check(true, "%s fits %.0f px (%.0f)" % [ctx, max_w, w])
		return
	var label := Label.new()
	PanelTheme.ellipsize(label, expanded)
	t.check(label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS,
		"%s: wider than %.0f px must ellipsize, not clip silently (%.0f px)" % [ctx, max_w, w])
	t.check(label.clip_text, "%s: must clip inside its slot" % ctx)
	t.check(label.autowrap_mode == TextServer.AUTOWRAP_OFF,
		"%s: must not autowrap unbounded overflow" % ctx)
	t.check(not label.text.is_empty(), "%s: ellipsized label keeps visible text" % ctx)
	label.free()