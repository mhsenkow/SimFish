extends SceneTree

# BEAUTY_2000 1708 — high contrast is a setting.
# BEAUTY_2000 1709 — text tokens clear 4.5 against their backgrounds.
# BEAUTY_2000 1719 — a long name ellipsizes and keeps a tooltip.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ui_contrast")
	var pairs: Array = [
		[PanelTheme.TITLE_FG, PanelTheme.BG],
		[PanelTheme.LABEL_FG, PanelTheme.BG],
		[PanelTheme.VALUE_FG, PanelTheme.BG],
		[PanelTheme.SECTION_FG, PanelTheme.BG],
		[PanelTheme.PAPER_INK, PanelTheme.PAPER_BG],
		[PanelTheme.PAPER_DIM, PanelTheme.PAPER_BG],
		[PanelTheme.PRIMARY_FG, PanelTheme.PRIMARY_BG],
		[PanelTheme.PRIMARY_FG, PanelTheme.PRIMARY_BG_HOVER],
		[PanelTheme.HC_FG, PanelTheme.HC_BG],
		[PanelTheme.HC_SECTION, PanelTheme.HC_BG],
	]
	for pair in pairs:
		var ratio: float = _contrast(pair[0], pair[1])
		t.check(ratio >= 4.5, "contrast %.2f" % ratio)
	# Alpha-composited PAPER_DIM captions must still clear AA on paper fills.
	var paper_dim_comp: Color = _composite(PanelTheme.PAPER_DIM, PanelTheme.PAPER_BG)
	t.check(_contrast(paper_dim_comp, PanelTheme.PAPER_BG) >= 4.5,
		"composited PAPER_DIM contrast %.2f" % _contrast(paper_dim_comp, PanelTheme.PAPER_BG))
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	var settings: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(cfg.contains("var high_contrast: bool = false"), "high contrast is saved")
	t.check(settings.contains("High contrast"), "the setting is in accessibility")
	t.check(theme.contains("func ellipsize"), "names can ellipsize")
	var label := Label.new()
	PanelTheme.ellipsize(label, "A very long resident name")
	t.check(label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS, "the name clips with an ellipsis")
	t.check(label.tooltip_text == "A very long resident name", "the full name stays on the tooltip")
	label.free()
	quit(t.finish())


func _lin(c: float) -> float:
	if c <= 0.04045:
		return c / 12.92
	return pow((c + 0.055) / 1.055, 2.4)


func _composite(src: Color, dst: Color) -> Color:
	var a: float = src.a
	return Color(
		src.r * a + dst.r * (1.0 - a),
		src.g * a + dst.g * (1.0 - a),
		src.b * a + dst.b * (1.0 - a),
		1.0,
	)


func _contrast(a: Color, b: Color) -> float:
	var la: float = 0.2126 * _lin(a.r) + 0.7152 * _lin(a.g) + 0.0722 * _lin(a.b)
	var lb: float = 0.2126 * _lin(b.r) + 0.7152 * _lin(b.g) + 0.0722 * _lin(b.b)
	var hi: float = maxf(la, lb)
	var lo: float = minf(la, lb)
	return (hi + 0.05) / (lo + 0.05)
