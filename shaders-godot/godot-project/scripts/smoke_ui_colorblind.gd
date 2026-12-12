extends SceneTree

# VISUAL_TRUTH_500 #473 — UI semantic tokens under protan / deutan / tritan matrices.
# Same 3×3 row layout as look_common.gdshader + AestheticsRuntime.cvd_rows.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ui_colorblind")
	var bg: Color = PanelTheme.BG
	var fg_pairs: Array = [
		[PanelTheme.TITLE_FG, bg, 4.5, "title on panel bg"],
		[PanelTheme.LABEL_FG, bg, 4.5, "label on panel bg"],
		[PanelTheme.VALUE_FG, bg, 4.5, "value on panel bg"],
		[PanelTheme.DIM_FG, bg, 4.5, "muted on panel bg"],
		[PanelTheme.SECTION_FG, bg, 4.5, "section on panel bg"],
		[PanelTheme.ACCENT_DANGER, bg, 3.0, "danger accent on panel bg"],
		# Primary is a filled CTA (AA gated in smoke_ui_contrast); under CVD the
		# fill sits closer to panel BG, so keep a softer accent floor here.
		[PanelTheme.PRIMARY_BG, bg, 2.0, "primary accent on panel bg"],
		# Button label contrast under CVD — 3.0 UI floor (tritan compresses blues).
		[PanelTheme.PRIMARY_FG, PanelTheme.PRIMARY_BG, 3.0, "primary label on primary fill"],
		[PanelTheme.PAPER_INK, PanelTheme.PAPER_BG, 4.5, "paper ink on paper bg"],
		[PanelTheme.PAPER_DIM, PanelTheme.PAPER_BG, 4.5, "paper dim on paper bg"],
	]
	var status_pairs: Array = [
		[PanelTheme.ACCENT_DANGER, PanelTheme.ACCENT_GOOD, 2.2, "danger vs good"],
		[PanelTheme.ACCENT_DANGER, PanelTheme.ACCENT_INFO, 2.0, "danger vs info"],
		[PanelTheme.ACCENT_CARE, PanelTheme.ACCENT_GOOD, 1.8, "care vs good"],
	]

	for mode in ["protan", "deutan", "tritan"]:
		for pair in fg_pairs:
			var fg: Color = _simulate_cvd(pair[0] as Color, mode)
			var back: Color = _simulate_cvd(pair[1] as Color, mode)
			var need: float = pair[2] as float
			var label: String = "%s / %s" % [mode, pair[3]]
			var ratio: float = _contrast(fg, back)
			t.check(ratio >= need, "%s contrast %.2f (need %.1f)" % [label, ratio, need])
		for pair in status_pairs:
			var a: Color = _simulate_cvd(pair[0] as Color, mode)
			var b: Color = _simulate_cvd(pair[1] as Color, mode)
			var label: String = "%s / %s" % [mode, pair[3]]
			var rgb_dist: float = Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()
			t.check(rgb_dist >= 0.14, "%s RGB separation %.2f (need 0.14)" % [label, rgb_dist])

	quit(t.finish())


func _cvd_rows(mode: String) -> Array:
	match mode:
		"protan":
			return [Vector3(0.567, 0.433, 0.0), Vector3(0.558, 0.442, 0.0), Vector3(0.0, 0.242, 0.758)]
		"deutan":
			return [Vector3(0.625, 0.375, 0.0), Vector3(0.700, 0.300, 0.0), Vector3(0.0, 0.300, 0.700)]
		"tritan":
			return [Vector3(0.950, 0.050, 0.0), Vector3(0.0, 0.433, 0.567), Vector3(0.0, 0.475, 0.525)]
		_:
			return [Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0)]


func _simulate_cvd(c: Color, mode: String) -> Color:
	var rows: Array = _cvd_rows(mode)
	var rgb := Vector3(c.r, c.g, c.b)
	var mapped := Vector3(
		(rows[0] as Vector3).dot(rgb),
		(rows[1] as Vector3).dot(rgb),
		(rows[2] as Vector3).dot(rgb),
	)
	return Color(
		clampf(mapped.x, 0.0, 1.0),
		clampf(mapped.y, 0.0, 1.0),
		clampf(mapped.z, 0.0, 1.0),
		c.a,
	)


func _lin(c: float) -> float:
	if c <= 0.04045:
		return c / 12.92
	return pow((c + 0.055) / 1.055, 2.4)


func _contrast(a: Color, b: Color) -> float:
	var la: float = 0.2126 * _lin(a.r) + 0.7152 * _lin(a.g) + 0.0722 * _lin(a.b)
	var lb: float = 0.2126 * _lin(b.r) + 0.7152 * _lin(b.g) + 0.0722 * _lin(b.b)
	var hi: float = maxf(la, lb)
	var lo: float = minf(la, lb)
	return (hi + 0.05) / (lo + 0.05)