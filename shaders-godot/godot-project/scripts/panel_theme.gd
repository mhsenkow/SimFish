# Shared visual language for the side-bar panels (Settings / Render / Sound
# Store). All three are PanelContainer subclasses built procedurally; this
# helper centralises the styling so a tweak here cascades across the app
# without each panel rolling its own colors and margins.
#
# Naming aligns with the TopHUD cluster look (see main.tscn SBF_cluster)
# so the panels feel like part of the same family.

class_name PanelTheme
extends RefCounted

const _DiceButton := preload("res://scripts/dice_button.gd")


# ---- Color tokens ------------------------------------------------------------

const BG: Color = Color(0.06, 0.07, 0.12, 0.75)
const LIST_EDGE_FADE := preload("res://shaders/list_edge_fade.gdshader")
const MODAL_SCRIM_SHADER := preload("res://shaders/modal_scrim.gdshader")


static func apply_modal_scrim(scrim: ColorRect) -> void:
	var cfg: Node = null
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		cfg = AppServices.tank_config()
	var solid := cfg == null or int(cfg.get("shader_perf_tier")) >= 2
	if solid:
		scrim.material = null
		scrim.color = MODAL_SCRIM
		return
	var mat := ShaderMaterial.new()
	mat.shader = MODAL_SCRIM_SHADER
	mat.set_shader_parameter("dim", MODAL_SCRIM.a)
	mat.set_shader_parameter("blur", FROST_BLUR_RADIUS)
	scrim.material = mat
	scrim.color = Color(1, 1, 1, 1)


static func attach_list_fades(host: Control) -> void:
	host.add_child(_list_edge_fade(true))
	host.add_child(_list_edge_fade(false))


# Shared flat stylebox factory so panels/widgets never roll raw StyleBoxFlat.new()
# outside PanelTheme (Item 36).
static func flat_box(bg: Color = Color(0, 0, 0, 0), corner: int = 0,
		border_w: int = 0, border_col: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	if corner > 0:
		sb.set_corner_radius_all(corner)
	if border_w > 0:
		sb.set_border_width_all(border_w)
		sb.border_color = border_col
	return sb


static func _list_edge_fade(top: bool) -> ColorRect:
	var strip := ColorRect.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.custom_minimum_size = Vector2(0, 22)
	if top:
		strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		strip.offset_bottom = 22
	else:
		strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		strip.offset_top = -22
	var mat := ShaderMaterial.new()
	mat.shader = LIST_EDGE_FADE
	mat.set_shader_parameter("edge_color", BG)
	mat.set_shader_parameter("flip", 0.0 if top else 1.0)
	strip.material = mat
	return strip


const SPACE_1: int = 4
const SPACE_2: int = 8
const SPACE_3: int = 12
const SPACE_4: int = 16
const SPACE_5: int = 24
const SPACE_6: int = 32
const BORDER: Color = Color(0.35, 0.45, 0.6, 0.55)
const TITLE_FG: Color = Color(0.95, 0.96, 0.98)
const SECTION_FG: Color = Color(0.65, 0.80, 1.0, 0.85)
const LABEL_FG: Color = Color(0.88, 0.90, 0.94)
const VALUE_FG: Color = Color(0.98, 0.99, 1.0)
const DIM_FG: Color = Color(0.82, 0.86, 0.92, 0.88)
const RULE_FG: Color = Color(0.35, 0.45, 0.6, 0.45)
const RULE_THICKNESS: int = 1
const TOOLTIP_DELAY_S: float = 0.3
# Primary fill darkened so PRIMARY_FG clears WCAG AA (≥4.5) on buttons.
const PRIMARY_BG: Color = Color(0.14, 0.42, 0.72, 0.9)
const PRIMARY_BG_HOVER: Color = Color(0.16, 0.45, 0.75, 0.95)
const PRIMARY_FG: Color = Color(0.98, 0.99, 1.0)
const ACCENT_INFO: Color = Color(0.42, 0.60, 0.82, 0.85)
const ACCENT_GOOD: Color = Color(0.42, 0.78, 0.55, 0.85)
const ACCENT_CARE: Color = Color(0.90, 0.68, 0.32, 0.90)
# Warm destructive accent (toasts, danger buttons — VISUAL_TRUTH #438).
const ACCENT_DANGER: Color = Color(0.92, 0.40, 0.38, 0.95)
const DANGER_BG: Color = Color(0.16, 0.07, 0.08, 0.55)
const DANGER_BG_HOVER: Color = Color(0.26, 0.10, 0.10, 0.78)
const DANGER_BG_PRESSED: Color = Color(0.32, 0.12, 0.11, 0.88)
# Shared frost strength for glass_panel + modal_scrim (VISUAL_TRUTH #447).
const FROST_BLUR_RADIUS: float = 2.2
# Pixel-honest pressed-state content shift (VISUAL_TRUTH #464).
const BUTTON_PRESS_NUDGE_TOP: int = 1
const BUTTON_PRESS_NUDGE_BOTTOM: int = -1
const HUD_BG: Color = Color(0.06, 0.07, 0.12, 0.62)
const HUD_BORDER: Color = Color(0.35, 0.45, 0.6, 0.45)
# Multi-view seam between split tank viewports (VISUAL_TRUTH #397 / #468).
const MULTIVIEW_GUTTER_PX: int = SPACE_1
const MULTIVIEW_DIVIDER_COLOR: Color = HUD_BORDER
# Unified outline for labels drawn over the tank viewport (VISUAL_TRUTH #445).
const HUD_TEXT_OUTLINE_SIZE: int = 3
const HUD_TEXT_OUTLINE_COLOR: Color = Color(0, 0, 0, 0.65)
const RAIL_ACTIVE_BG: Color = Color(0.42, 0.62, 0.86, 0.96)
const RAIL_ACTIVE_BORDER: Color = Color(0.72, 0.88, 1.0, 0.85)
const SHELF_BG: Color = Color(0.05, 0.04, 0.07, 1.0)
# Semantic tokens for panel headers, graphs, thumbnails, and audio meters (QA-007).
const SECTION_HEADER_HOVER_BG: Color = Color(0.14, 0.18, 0.26, 0.55)
const SWATCH_FALLBACK: Color = Color(0.10, 0.10, 0.12, 1.0)
const THUMB_BG: Color = Color(0.07, 0.10, 0.12, 1.0)
const THUMB_WATER: Color = Color(0.18, 0.42, 0.48, 1.0)
const THUMB_MARKER: Color = Color(0.95, 0.88, 0.62, 1.0)
const GRAPH_BG: Color = Color(0.06, 0.07, 0.12, 0.60)
const GRAPH_BUDGET: Color = Color(0.55, 0.85, 0.55, 0.45)
const GRAPH_SAMPLE: Color = Color(0.85, 0.92, 0.55, 0.95)
const METER_BAR_IDLE: Color = Color(0.20, 0.25, 0.35, 0.85)
const METER_BAR_OFF: Color = Color(0.15, 0.18, 0.25, 1.0)
const METER_CHANNELS: Array[Color] = [
	Color(0.95, 0.35, 0.45, 1.0),
	Color(0.45, 0.85, 0.95, 1.0),
	Color(0.75, 0.55, 1.0, 1.0),
	Color(1.0, 0.82, 0.35, 1.0),
]


static func music_section_color(sec: String) -> Color:
	match sec:
		"build":     return Color(1.0, 0.78, 0.32, 1.0)
		"drop":      return Color(1.0, 0.42, 0.32, 1.0)
		"breakdown": return Color(0.55, 0.55, 0.82, 1.0)
		"chorus":    return Color(0.42, 1.0, 0.78, 1.0)
		"verse":     return Color(0.85, 0.85, 0.92, 1.0)
		_:           return Color(0.60, 0.60, 0.70, 1.0)


static func shelf_light(hour: int) -> Color:
	var h: int = posmod(hour, 24)
	if h < 6 or h >= 21:
		return Color(0.025, 0.028, 0.05, 1.0)
	if h < 9:
		return Color(0.11, 0.07, 0.05, 1.0)
	if h >= 17:
		return Color(0.09, 0.055, 0.06, 1.0)
	return SHELF_BG
const SHELF_CARD_BG: Color = Color(0.07, 0.08, 0.13, 0.95)
const MODAL_SCRIM: Color = Color(0.0, 0.0, 0.0, 0.55)
const ELEVATION_HUD: int = 0
const ELEVATION_PANEL: int = 1
const ELEVATION_MODAL: int = 2
const PAPER_BG: Color = Color(0.94, 0.91, 0.84, 0.94)
const PAPER_INK: Color = Color(0.16, 0.12, 0.09, 1.0)
const PAPER_SECTION: Color = Color(0.38, 0.28, 0.16, 0.92)
# Slightly darker so alpha-composited captions still clear 4.5 on PAPER_BG.
const PAPER_DIM: Color = Color(0.40, 0.32, 0.22, 0.88)
const PAPER_BORDER: Color = Color(0.45, 0.36, 0.24, 0.55)
const HC_BG: Color = Color(0.0, 0.0, 0.0, 0.94)
const HC_FG: Color = Color(1.0, 1.0, 1.0, 1.0)
const HC_SECTION: Color = Color(1.0, 0.92, 0.45, 1.0)
const HC_DIM: Color = Color(0.92, 0.92, 0.92, 1.0)
const HC_BORDER: Color = Color(1.0, 1.0, 1.0, 0.85)

# Biotope-synced overrides (#91) — fall back to const tokens when unset.
static var _cohesion_bg: Color = BG
static var _cohesion_border: Color = BORDER
static var _cohesion_section: Color = SECTION_FG
static var _cohesion_primary: Color = PRIMARY_BG
static var _cohesion_glass_tint: Color = Color(0.07, 0.08, 0.11, 0.55)
static var _cohesion_active: bool = false


static func sync_biotope_cohesion(hexes: Array) -> void:
	var tok: Dictionary = AestheticsRuntime.ui_palette_tokens(hexes)
	if tok.is_empty():
		_cohesion_active = false
		return
	_cohesion_bg = tok.bg
	_cohesion_border = tok.border
	_cohesion_section = tok.section
	_cohesion_primary = tok.primary_bg
	_cohesion_glass_tint = tok.glass_tint
	_cohesion_active = true


static func glass_panel_tint() -> Color:
	return _cohesion_glass_tint if _cohesion_active else Color(0.07, 0.08, 0.11, 0.72)


static func cohesion_active() -> bool:
	return _cohesion_active


static func cohesion_border() -> Color:
	return _cohesion_border if _cohesion_active else BORDER


static var _look_id: String = "pixel"
static var _high_contrast: bool = false
static var _section_tracked: FontVariation


static func apply_look(id: String, root: Node = null) -> void:
	var next: String = id if id != "" else "pixel"
	var changed: bool = next != _look_id
	_look_id = next
	if changed and _check_icons_installed:
		_paint_check_icons()
	if changed and root != null:
		_restyle_look(root)
	if changed:
		_ui_pixel_scale_cache.clear()


static func look_is_paper() -> bool:
	return _look_id != "pixel" and _look_id != "lantern"


static func look_is_pixel() -> bool:
	return _look_id == "pixel"


static func apply_contrast(on: bool, root: Node = null) -> void:
	var changed: bool = on != _high_contrast
	_high_contrast = on
	if changed and _check_icons_installed:
		_paint_check_icons()
	if changed and root != null:
		_restyle_look(root)


static var _check_icons_installed: bool = false


# Godot's stock unticked box is a dark tile that vanishes on these panels, so
# an unticked option read as a bare label and the shelf showed a dark square
# before every tank name. Outline it in the label ink and fill the ticked box
# in the primary colour. Safe to call from every entry scene.
static func install_check_icons() -> void:
	if _check_icons_installed or ThemeDB.get_project_theme() == null:
		return
	_check_icons_installed = true
	_paint_check_icons()


static func _paint_check_icons() -> void:
	var theme: Theme = ThemeDB.get_project_theme()
	if theme == null:
		return
	var px: int = 18 if is_touch_device() else 16
	var ink: Color = fg_for("label")
	var faded := Color(ink, 0.35)
	theme.set_icon("unchecked", "CheckBox", _check_icon(px, false, ink))
	theme.set_icon("checked", "CheckBox", _check_icon(px, true, ink))
	theme.set_icon("unchecked_disabled", "CheckBox", _check_icon(px, false, faded))
	theme.set_icon("checked_disabled", "CheckBox", _check_icon(px, true, faded))


static func _check_icon(px: int, on: bool, ink: Color) -> ImageTexture:
	# Drawn at 3x and shown at px, like the slider thumb.
	var n: int = px * 3
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var half := float(n) * 0.5
	var box_half := half - 3.0
	var radius := float(n) * 0.2
	var stroke := maxf(3.0, float(n) * 0.09)
	var fill: Color = Color(PRIMARY_BG, 1.0) if on else Color(ink, 0.05)
	var edge: Color = Color(PRIMARY_BG, 1.0) if on else Color(ink, ink.a * 0.7)
	if ink.a < 0.5:
		fill.a *= 0.45
		edge.a = minf(edge.a, ink.a)
	var tick_a := Vector2(0.27, 0.53) * float(n)
	var tick_b := Vector2(0.43, 0.69) * float(n)
	var tick_c := Vector2(0.74, 0.34) * float(n)
	var tick_w := float(n) * 0.12
	for y in n:
		for x in n:
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var q := (p - Vector2(half, half)).abs() - Vector2(box_half - radius, box_half - radius)
			var d: float = Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius
			var inside := clampf(0.5 - d, 0.0, 1.0)
			var ring := clampf(0.5 - (absf(d + stroke * 0.5) - stroke * 0.5), 0.0, 1.0)
			var c := Color(fill, fill.a * inside)
			c = c.blend(Color(edge, edge.a * ring))
			if on:
				var dist := minf(_segment_distance(p, tick_a, tick_b), _segment_distance(p, tick_b, tick_c))
				var mark := clampf(tick_w * 0.5 - dist + 0.5, 0.0, 1.0)
				c = c.blend(Color(1.0, 1.0, 1.0, mark * inside * (1.0 if ink.a >= 0.5 else 0.6)))
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	tex.set_size_override(Vector2i(px, px))
	return tex


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func high_contrast() -> bool:
	return _high_contrast


static func token_bg() -> Color:
	if _high_contrast:
		return HC_BG
	if look_is_paper():
		return PAPER_BG
	return _cohesion_bg if _cohesion_active else BG


static func token_border() -> Color:
	if _high_contrast:
		return HC_BORDER
	if look_is_paper():
		return PAPER_BORDER
	return _cohesion_border if _cohesion_active else BORDER


static func fg_for(role: String) -> Color:
	if _high_contrast:
		if role == "section":
			return HC_SECTION
		if role == "dim":
			return HC_DIM
		return HC_FG
	if look_is_paper():
		if role == "section":
			return PAPER_SECTION
		if role == "dim":
			return PAPER_DIM
		if role == "primary":
			return Color(0.98, 0.96, 0.92)
		return PAPER_INK
	if role == "title":
		return TITLE_FG
	if role == "section":
		return _cohesion_section if _cohesion_active else SECTION_FG
	if role == "value":
		return VALUE_FG
	if role == "dim":
		return DIM_FG
	if role == "primary":
		return PRIMARY_FG
	return LABEL_FG


static func paint_fg(node: Control, role: String) -> void:
	node.set_meta(&"fg_role", role)
	node.add_theme_color_override("font_color", fg_for(role))


const THIN_SPACE: String = " "


static func with_unit(amount: String, unit: String) -> String:
	return "%s%s%s" % [amount, THIN_SPACE, unit]


static func ellipsize(label: Label, full: String) -> void:
	label.text = full
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	label.tooltip_text = full
	label.mouse_filter = Control.MOUSE_FILTER_STOP


static func apply_elevation(style: StyleBoxFlat, level: int) -> void:
	if level == ELEVATION_HUD:
		style.shadow_color = Color(0, 0, 0, 0.28)
		style.shadow_size = 4
		style.shadow_offset = Vector2(0, 2)
	elif level == ELEVATION_MODAL:
		style.shadow_color = Color(0, 0, 0, 0.55)
		style.shadow_size = 18
		style.shadow_offset = Vector2(0, 8)
	else:
		style.shadow_color = Color(0, 0, 0, 0.4)
		style.shadow_size = 8
		style.shadow_offset = Vector2(0, 4)


static func section_font() -> Font:
	if _section_tracked == null:
		var tracked := FontVariation.new()
		tracked.base_font = FONT_SANS_MED
		tracked.spacing_glyph = 2
		_section_tracked = tracked
	return _section_tracked


static func _restyle_look(node: Node) -> void:
	if node is PanelContainer and node.has_meta(&"panel_chrome"):
		apply_panel_chrome(node as PanelContainer, bool(node.get_meta(&"panel_modal", false)))
	if node is Control and node.has_meta(&"fg_role"):
		paint_fg(node as Control, String(node.get_meta(&"fg_role")))
	for child in node.get_children():
		_restyle_look(child)


# ---- Overlay z-index (document stacking order) -------------------------------

# In-game HUD bands, one per HudLayout region (low to high). Every region's
# z lives here so two regions can never tie by accident — they used to be
# literals (0, 80, 97, 110, 120, 130, 200, 220, 400) scattered over main.gd.
const Z_HUD: int = 0
const Z_STACK: int = 96
const Z_COLUMN: int = 110
const Z_FLYOUT: int = 130
const Z_POPOVER: int = 220
const Z_CENTRE_TOAST: int = 100
const Z_MODAL_SCRIM: int = 399  # Z_MENU_MODAL - 1
const Z_WALKTHROUGH: int = 280
const Z_HELP: int = 290
const Z_ONBOARDING: int = 300
const Z_MENU_MODAL: int = 400
const Z_GUARDIAN: int = 450
const Z_COACHMARK: int = 490
const Z_TUTORIAL: int = 500


# ---- HUD layout constants ----------------------------------------------------

# Fallbacks only: main.gd MEASURES the top bar and footer (HudLayout.regions).
# These match what the chrome actually renders (the old 44 / 48 did not, so
# every panel sat 8 px under the stats bar and the footer hung off-screen).
const HUD_TOP: float = 52.0
const HUD_BOTTOM: float = 28.0
const FOOTER_HEIGHT: float = 56.0
const EDGE_MARGIN: float = 12.0
const RAIL_WIDTH: float = 56.0
# Gap between the right rail icons and any leftward-docked chrome (portal card).
const RAIL_CLEARANCE: float = 14.0
const RAIL_BOTTOM_HEIGHT: float = 60.0
const RAIL_BUTTON: float = 48.0
# Creature follow card width (side-by-side layout) — keep in sync with main._relayout_portal.
const PORTAL_CARD_W: float = 312.0
const PORTAL_CARD_W_ABOVE: float = 208.0
const PANEL_MIN_W: float = 360.0
const PANEL_MAX_W: float = 520.0
const TOAST_STACK_W: float = 260.0
const TOAST_STACK_H: float = 160.0


# ---- Touch-target sizing -----------------------------------------------------
#
# The game renders into a fixed 1536x864-ish viewport and lets `stretch/mode =
# viewport` scale it to whatever panel the device has. That is great for the
# pixel art and terrible for hit targets: a 48 px rail button on a 1536-wide
# viewport shown on a 852 pt phone screen lands at ~27 pt, well under the ~44 pt
# / 7 mm minimum every mobile HIG asks for. Fingers are the same size no matter
# what we render at, so the minimum has to be computed in *physical* units and
# converted back into viewport pixels.
#
# 0.28 in ~= 7.1 mm ~= 44 pt at 160 dpi — the common floor across iOS/Android.
const MIN_TOUCH_INCHES: float = 0.28
const _TOUCH_SCALE_CAP: float = 2.4
# VISUAL_TRUTH_500 #396 — captions stay legible on small / hiDPI windows.
const MIN_PHYSICAL_FONT_PX: int = 9

static var _touch_px_cache: Dictionary = {}
static var _font_vp_floor_cache: Dictionary = {}
static var _ui_pixel_scale_cache: Dictionary = {}

# VISUAL_TRUTH_500 #383 — align HUD px to the upscaled internal pixel grid.
enum UiPixelSnap {
	OFF,
	AUTO,
	ON,
}


static func is_touch_device() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


# Smallest square, in viewport pixels, that is still comfortably tappable on
# this device. Returns 0.0 on desktop (mouse targets need no floor).
static func min_touch_px(vp: Viewport) -> float:
	if vp == null or not is_touch_device():
		return 0.0
	var view: Vector2 = vp.get_visible_rect().size
	var screen: Vector2i = DisplayServer.screen_get_size()
	var dpi: float = float(DisplayServer.screen_get_dpi())
	if view.x <= 0.0 or screen.x <= 0 or dpi <= 1.0:
		return 0.0
	var key: String = "%d/%d/%d" % [int(view.x), screen.x, int(dpi)]
	if _touch_px_cache.has(key):
		return _touch_px_cache[key]
	# Physical pixels needed for one finger, expressed in viewport pixels.
	var need_screen_px: float = MIN_TOUCH_INCHES * dpi
	var px: float = need_screen_px * (view.x / float(screen.x))
	_touch_px_cache[key] = px
	return px


# Grow `base` up to the touch floor, but never past _TOUCH_SCALE_CAP x so a
# mis-reported DPI cannot blow the HUD up over the tank.
static func touch_size(vp: Viewport, base: float) -> float:
	var floor_px: float = min_touch_px(vp)
	if floor_px <= base:
		return base
	return minf(floor_px, base * _TOUCH_SCALE_CAP)


# Rail button edge for this device — 48 px on desktop, finger-sized on phones.
static func rail_button_size(vp: Viewport) -> float:
	return touch_size(vp, RAIL_BUTTON)


# Right-edge inset that clears the vertical rail with a readable gutter.
# Overload-ish: pass a viewport on touch devices so the gutter tracks the
# grown rail buttons instead of the desktop constant.
static func rail_chrome_inset(vp: Viewport = null) -> float:
	var width: float = RAIL_WIDTH
	if vp != null:
		width = maxf(RAIL_WIDTH, rail_button_size(vp) + 8.0)
	return width + EDGE_MARGIN + RAIL_CLEARANCE


# Right-edge inset that also clears an open creature follow card.
static func portal_chrome_inset(portal_open: bool, above_layout: bool = false) -> float:
	var rail: float = rail_chrome_inset()
	if not portal_open:
		return rail
	var card_w: float = PORTAL_CARD_W_ABOVE if above_layout else PORTAL_CARD_W
	return rail + card_w + 10.0

# Shared corner radii (#194).
const CORNER_CHIP: int = 4
const CORNER_BUTTON: int = 6
const CORNER_RAIL: int = 8
const CORNER_PANEL: int = 10
const CORNER_MODAL: int = 12
# TopHUD / footer / rail cluster padding (VISUAL_TRUTH #415).
const HUD_CLUSTER_PAD_H: float = float(SPACE_2)
const HUD_CLUSTER_PAD_V: float = 6.0
const HUD_FOOTER_PAD_H: float = 10.0
const HUD_FOOTER_PAD_V: float = 5.0
const HUD_RAIL_CLUSTER_PAD_H: float = float(SPACE_1)
const HUD_RAIL_CLUSTER_PAD_V: float = float(SPACE_2)


# Transient notification cards — bottom-LEFT, clear of the tank (#187).
#
# They used to sit bottom-right, where they shared an edge with the rail and
# every panel that docks against it: an open panel covered the newest toast,
# which is the one most worth reading. The right edge is the controls side;
# messages get the left. `left_inset` slides the stack clear of whatever is
# currently docked left, so an open Residents / Mind / Library panel pushes
# the toasts aside instead of burying them.
static func layout_toast_stack(layer: Control, bottom_inset: float,
		left_inset: float = EDGE_MARGIN) -> void:
	layer.anchor_left = 0.0
	layer.anchor_top = 1.0
	layer.anchor_right = 0.0
	layer.anchor_bottom = 1.0
	layer.offset_left = left_inset
	layer.offset_right = left_inset + TOAST_STACK_W
	layer.offset_top = -(bottom_inset + TOAST_STACK_H)
	layer.offset_bottom = -bottom_inset


# True when keyboard focus is in a text field — suppress game shortcuts/panel toggles.
static func typing_focus_in_ui(viewport: Viewport) -> bool:
	var focus: Control = viewport.gui_get_focus_owner()
	if focus == null:
		return false
	if focus is LineEdit or focus is TextEdit:
		return true
	if focus.get_parent() is SpinBox:
		return true
	return false


# Couch / gamepad: HUD rail + icon buttons normally opt out of focus (mouse-first).
# When a pad is driving, flip them to FOCUS_ALL so D-pad / ui_* navigation works.
static var _couch_focus: bool = false


static func set_couch_focus(enabled: bool) -> void:
	_couch_focus = enabled


static func couch_focus() -> bool:
	return _couch_focus


static func _chrome_focus_mode() -> Control.FocusMode:
	return Control.FOCUS_ALL if _couch_focus else Control.FOCUS_NONE


# Walk a UI subtree and apply couch focus mode to focusable controls that
# opted out via style_rail_button / make_icon_button / etc. Covers Button
# (incl. CheckBox / OptionButton), LineEdit, TextEdit, and SpinBox so the
# warm care ring isn't Button-only. Safe to call on mode toggles.
# force_none: mute focus on this subtree only (doesn't flip the global couch flag).
static func apply_couch_focus_tree(root: Node, enabled: bool, force_none: bool = false) -> void:
	if not force_none:
		set_couch_focus(enabled)
	if root == null:
		return
	_apply_couch_focus_recursive(root, false if force_none else enabled, force_none)


static func _apply_couch_focus_recursive(n: Node, enabled: bool, force_none: bool = false) -> void:
	if n is Button:
		var b: Button = n as Button
		if force_none:
			b.focus_mode = Control.FOCUS_NONE
		elif b.focus_mode == Control.FOCUS_NONE or b.focus_mode == Control.FOCUS_ALL:
			if enabled:
				b.focus_mode = Control.FOCUS_ALL
				if not b.has_theme_stylebox_override("focus"):
					b.add_theme_stylebox_override("focus", _couch_focus_ring())
			elif b.get_meta("couch_was_none", false):
				b.focus_mode = Control.FOCUS_NONE
	elif n is LineEdit:
		_apply_couch_focus_line_edit(n as LineEdit, enabled, force_none)
	elif n is TextEdit:
		_apply_couch_focus_text_edit(n as TextEdit, enabled, force_none)
	elif n is SpinBox:
		_apply_couch_focus_spin_box(n as SpinBox, enabled, force_none)
	for c in n.get_children():
		_apply_couch_focus_recursive(c, enabled, force_none)


static func _apply_couch_focus_line_edit(e: LineEdit, enabled: bool, force_none: bool) -> void:
	if force_none:
		e.focus_mode = Control.FOCUS_NONE
		return
	if not e.editable:
		return
	if enabled:
		e.focus_mode = Control.FOCUS_ALL
		if not e.has_theme_stylebox_override("focus"):
			e.add_theme_stylebox_override("focus", _couch_focus_ring())
	elif e.get_meta("couch_was_none", false):
		e.focus_mode = Control.FOCUS_NONE


static func _apply_couch_focus_text_edit(e: TextEdit, enabled: bool, force_none: bool) -> void:
	if force_none:
		e.focus_mode = Control.FOCUS_NONE
		return
	if not e.editable:
		return
	if enabled:
		e.focus_mode = Control.FOCUS_ALL
		if not e.has_theme_stylebox_override("focus"):
			e.add_theme_stylebox_override("focus", _couch_focus_ring())
	elif e.get_meta("couch_was_none", false):
		e.focus_mode = Control.FOCUS_NONE


static func _apply_couch_focus_spin_box(s: SpinBox, enabled: bool, force_none: bool) -> void:
	if force_none:
		s.focus_mode = Control.FOCUS_NONE
		return
	if enabled:
		s.focus_mode = Control.FOCUS_ALL
		if not s.has_theme_stylebox_override("focus"):
			s.add_theme_stylebox_override("focus", _couch_focus_ring())
	elif s.get_meta("couch_was_none", false):
		s.focus_mode = Control.FOCUS_NONE


static func _couch_focus_ring() -> StyleBoxFlat:
	return make_focus_stylebox()


# Visible keyboard focus — warm care accent on a PRIMARY_BG hint (VISUAL_TRUTH #439).
static func make_focus_stylebox() -> StyleBoxFlat:
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(PRIMARY_BG.r, PRIMARY_BG.g, PRIMARY_BG.b, 0.22)
	ring.border_color = Color(ACCENT_CARE.r, ACCENT_CARE.g, ACCENT_CARE.b, 0.95)
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(CORNER_CHIP)
	return ring


const SHELF_TOP_BAR_H: float = 64.0
const SHELF_CARD_MIN_W: float = 260.0
const SHELF_CARD_MAX_W: float = 320.0
const MODAL_MIN_W: float = 320.0
const MODAL_MIN_H: float = 360.0
const MOBILE_NARROW_W: float = 480.0
const AQUASCAPE_WORKBENCH_W: float = 188.0
const AQUASCAPE_VIEW_BAR_H: float = 36.0


# ---- Type system -------------------------------------------------------------
#
# One bundled superfamily (IBM Plex) across the whole UI. The project default
# theme (assets/theme/walstad_theme.tres) already sets Plex Sans as the
# inherited font, so most controls need no font override at all. These helpers
# layer the two *other* voices on top where a role calls for it:
#   Serif → identity & narrative (titles, species names + lore, the story log)
#   Mono  → data & instruments  (stat values, parameters, slider readouts, ids)

const FONT_SANS: FontFile = preload("res://assets/fonts/IBMPlexSans-Regular.woff2")
const FONT_SANS_MED: FontFile = preload("res://assets/fonts/IBMPlexSans-Medium.woff2")
const FONT_SERIF: FontFile = preload("res://assets/fonts/IBMPlexSerif-Regular.woff2")
const FONT_SERIF_MED: FontFile = preload("res://assets/fonts/IBMPlexSerif-Medium.woff2")
const FONT_SERIF_ITALIC: FontFile = preload("res://assets/fonts/IBMPlexSerif-Italic.woff2")
const FONT_MONO: FontFile = preload("res://assets/fonts/IBMPlexMono-Regular.woff2")
const FONT_MONO_MED: FontFile = preload("res://assets/fonts/IBMPlexMono-Medium.woff2")

# Modular scale — replaces the old ad-hoc 9..28 spread. Floored at 11 so no UI
# text drops below comfortable legibility.
const SIZE_CAPTION: int = 11
const SIZE_SMALL: int = 12
const SIZE_BODY: int = 14
const SIZE_ITEM: int = 16
const SIZE_SECTION: int = 20
const SIZE_TITLE: int = 26
const SIZE_DISPLAY: int = 34


static func font_scale() -> float:
	var ml: MainLoop = Engine.get_main_loop()
	if ml == null:
		return 1.0
	var st: SceneTree = ml as SceneTree
	if st == null or st.root == null or not st.root.is_inside_tree():
		return 1.0
	var cfg := AppServices.tank_config()
	if cfg == null:
		return 1.0
	return clampf(float(cfg.ui_font_scale), 0.8, 1.5)


# Viewport font pixels so MIN_PHYSICAL_FONT_PX survives window/content scale.
static func _physical_font_viewport_floor() -> int:
	var ml: MainLoop = Engine.get_main_loop()
	if ml == null:
		return MIN_PHYSICAL_FONT_PX
	var st: SceneTree = ml as SceneTree
	if st == null or st.root == null or not st.root.is_inside_tree():
		return MIN_PHYSICAL_FONT_PX
	var view: Vector2 = st.root.get_viewport().get_visible_rect().size
	var screen: Vector2i = DisplayServer.screen_get_size()
	if view.x <= 0.0 or screen.x <= 0:
		return MIN_PHYSICAL_FONT_PX
	var key: String = "%d/%d" % [int(view.x), screen.x]
	if _font_vp_floor_cache.has(key):
		return _font_vp_floor_cache[key]
	var need_vp: float = float(MIN_PHYSICAL_FONT_PX) * (view.x / float(screen.x))
	var floor_px: int = maxi(MIN_PHYSICAL_FONT_PX, int(ceil(need_vp)))
	_font_vp_floor_cache[key] = floor_px
	return floor_px


# Viewport pixels per internal render pixel (min axis, matches display upscale).
static func ui_pixel_scale() -> float:
	var ml: MainLoop = Engine.get_main_loop()
	if ml == null:
		return 1.0
	var st: SceneTree = ml as SceneTree
	if st == null or st.root == null or not st.root.is_inside_tree():
		return 1.0
	var cfg: Node = AppServices.tank_config()
	var rw: int = 1024
	var rh: int = 576
	var aspect: float = 1.0
	if cfg != null:
		rw = maxi(int(cfg.get("render_width")), 1)
		rh = maxi(int(cfg.get("render_height")), 1)
		aspect = clampf(float(cfg.get("pixel_aspect")), 1.0, 1.2)
	var view: Vector2 = st.root.get_viewport().get_visible_rect().size
	if view.x <= 0.0 or view.y <= 0.0:
		return 1.0
	var key: String = "%d/%d/%d/%d/%s" % [int(view.x), int(view.y), rw, rh, _look_id]
	if _ui_pixel_scale_cache.has(key):
		return float(_ui_pixel_scale_cache[key])
	var ps: float = minf(view.x / (float(rw) * aspect), view.y / float(rh))
	ps = maxf(ps, 1.0)
	_ui_pixel_scale_cache[key] = ps
	return ps


static func _ui_snap_enabled(mode: UiPixelSnap) -> bool:
	match mode:
		UiPixelSnap.OFF:
			return false
		UiPixelSnap.ON:
			return true
		_:
			return look_is_pixel()


static func _snap_ui_scalar(value: float, pixel_scale: float) -> float:
	if pixel_scale <= 1.001:
		return value
	var snapped_val: float = snappedf(value, pixel_scale)
	if snapped_val < pixel_scale:
		snapped_val = pixel_scale
	return snapped_val


static func snap_ui_pos(pos: Vector2, pixel_scale: float) -> Vector2:
	if pixel_scale <= 1.001:
		return pos
	return Vector2(
		snappedf(pos.x, pixel_scale),
		snappedf(pos.y, pixel_scale))


static func scaled_size(base: int, pixel_snap: UiPixelSnap = UiPixelSnap.AUTO) -> int:
	var scaled: int = int(round(float(base) * font_scale()))
	scaled = maxi(maxi(8, scaled), _physical_font_viewport_floor())
	if not _ui_snap_enabled(pixel_snap):
		return scaled
	var ps: float = ui_pixel_scale()
	if ps <= 1.001:
		return scaled
	var snapped_px: int = int(round(_snap_ui_scalar(float(scaled), ps)))
	return maxi(maxi(8, snapped_px), _physical_font_viewport_floor())


# Apply a font family (+ optional size) to any text control. Hides the
# per-class override-key differences between Label/Button and RichTextLabel.
static func apply_font(node: Control, font: Font, size: int = -1) -> void:
	if size > 0:
		size = scaled_size(size)
	if node is RichTextLabel:
		node.add_theme_font_override("normal_font", font)
		if size > 0:
			node.add_theme_font_size_override("normal_font_size", size)
	else:
		node.add_theme_font_override("font", font)
		if size > 0:
			node.add_theme_font_size_override("font_size", size)


# Voice helpers. Each returns the node, so a fresh Label can be wrapped inline:
#   var l := PanelTheme.as_serif(Label.new(), PanelTheme.SIZE_SECTION, true)
static func as_sans(node: Control, size: int = SIZE_BODY, medium: bool = false) -> Control:
	apply_font(node, FONT_SANS_MED if medium else FONT_SANS, size)
	return node


static func as_serif(node: Control, size: int = SIZE_BODY, medium: bool = false) -> Control:
	apply_font(node, FONT_SERIF_MED if medium else FONT_SERIF, size)
	return node


static func as_serif_italic(node: Control, size: int = SIZE_BODY) -> Control:
	apply_font(node, FONT_SERIF_ITALIC, size)
	return node


static func as_mono(node: Control, size: int = SIZE_SMALL, medium: bool = false) -> Control:
	apply_font(node, FONT_MONO_MED if medium else FONT_MONO, size)
	return node


# ---- Panel chrome ------------------------------------------------------------

# Applies the dark rounded backdrop + generous padding to a PanelContainer.
# Call once from each panel's _build_ui() before adding any children.
#
# ONE radius per family: docked side panels and HUD popovers use CORNER_PANEL,
# centred modals (dialogs over a scrim) pass modal=true for CORNER_MODAL. The
# chrome is otherwise identical, so a side panel and a modal read as siblings.
static func apply_panel_chrome(panel: PanelContainer, modal: bool = false) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = token_bg()
	style.border_color = token_border()
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(CORNER_MODAL if modal else CORNER_PANEL)
	# Room to breathe inside the rounded edge. Wider sides (24) pushed the
	# Settings tab row past its width, hiding "Advanced" behind scroll arrows,
	# and wrapped the Creature Creator's tabs. Nested cards (panel_card) use
	# SPACE_3 on every side so list rows stay denser than full docked panels.
	var card: bool = panel.has_meta(&"panel_card") and bool(panel.get_meta(&"panel_card"))
	if card:
		style.content_margin_left = SPACE_3
		style.content_margin_right = SPACE_3
		style.content_margin_top = SPACE_3
		style.content_margin_bottom = SPACE_3
	else:
		style.content_margin_left = SPACE_4
		style.content_margin_right = SPACE_4
		style.content_margin_top = SPACE_4
		style.content_margin_bottom = SPACE_3
	apply_elevation(style, ELEVATION_MODAL if modal else ELEVATION_PANEL)
	panel.set_meta(&"panel_chrome", true)
	panel.set_meta(&"panel_modal", modal)
	panel.add_theme_stylebox_override("panel", style)


# Centred dialog chrome — apply_panel_chrome with the modal radius.
static func apply_modal_chrome(panel: PanelContainer) -> void:
	apply_panel_chrome(panel, true)


const META_CARD_BODY: StringName = &"card_body"


# Standard in-panel card: shared panel stylebox (SPACE_3 padding), optional
# title + rule, and a body VBox callers fill. Uses panel_chrome / fg_role meta
# so apply_look and high-contrast restyles apply automatically (VISUAL_TRUTH 015).
static func panel_card(title: String = "", modal: bool = false) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "PanelCard"
	card.set_meta(&"panel_card", true)
	apply_panel_chrome(card, modal)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", SPACE_2)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(root)
	if not title.is_empty():
		var head := Label.new()
		head.name = "CardTitle"
		head.text = title
		apply_font(head, FONT_SERIF_MED, SIZE_SECTION)
		paint_fg(head, "title")
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		root.add_child(head)
		root.add_child(make_rule())
	var body := VBoxContainer.new()
	body.name = "CardBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", SPACE_2)
	root.add_child(body)
	card.set_meta(META_CARD_BODY, body)
	return card


static func panel_card_body(card: PanelContainer) -> VBoxContainer:
	if card == null:
		return null
	if card.has_meta(META_CARD_BODY):
		var v: Variant = card.get_meta(META_CARD_BODY)
		if v is VBoxContainer:
			return v as VBoxContainer
	return null


# HUD-family nested card (adopt arrivals, etc.) — toast translucency with optional
# warm accent border for hover/press feedback (VISUAL_TRUTH #418).
static func make_hud_arrival_card_style(border: Color = HUD_BORDER) -> StyleBoxFlat:
	var s := make_toast_style()
	s.border_color = border
	var accent: bool = border != HUD_BORDER
	s.border_width_left = 2 if accent else 1
	s.border_width_top = 2 if accent else 1
	s.border_width_right = 2 if accent else 1
	s.border_width_bottom = 2 if accent else 1
	return s


static func bind_hud_arrival_card_states(card: PanelContainer) -> void:
	var normal := make_hud_arrival_card_style()
	var hover := make_hud_arrival_card_style(ACCENT_CARE)
	var pressed := make_hud_arrival_card_style(ACCENT_CARE.darkened(0.12))
	pressed.bg_color = Color(HUD_BG.r, HUD_BG.g, HUD_BG.b, 0.88)
	card.add_theme_stylebox_override("panel", normal)
	card.mouse_entered.connect(func() -> void:
		card.add_theme_stylebox_override("panel", hover))
	card.mouse_exited.connect(func() -> void:
		card.add_theme_stylebox_override("panel", normal))
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				card.add_theme_stylebox_override("panel",
					pressed if mb.pressed else hover))


# One shadow/outline token for text drawn over the live tank (VISUAL_TRUTH #445).
static func apply_hud_text_shadow(label: Control) -> void:
	label.add_theme_constant_override("outline_size", HUD_TEXT_OUTLINE_SIZE)
	label.add_theme_color_override("font_outline_color", HUD_TEXT_OUTLINE_COLOR)


# Screen-space hover name over fish / plants / props (VISUAL_TRUTH #469).
static func style_hover_name_label(label: Label) -> void:
	as_serif(label, SIZE_CAPTION)
	paint_fg(label, "title")
	apply_hud_text_shadow(label)


# Billboard / Label3D captions over the tank — same outline as hover names (#445 / #469).
static func apply_hud_label3d_outline(label: Label3D) -> void:
	label.outline_modulate = HUD_TEXT_OUTLINE_COLOR
	label.outline_size = HUD_TEXT_OUTLINE_SIZE


# Transient surface chrome shared by notification toasts, the feed toast, the
# status toast and the follow-thought strip: one radius (CORNER_PANEL), one
# padding scale, HUD translucency. `accent` tints the border (a severity
# colour on toasts); leave it transparent for the neutral HUD border.
# `compact` tightens the padding for single-line toasts.
static func make_toast_style(accent: Color = Color(0, 0, 0, 0),
		compact: bool = false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(HUD_BG.r, HUD_BG.g, HUD_BG.b, 0.78)
	s.border_color = HUD_BORDER if accent.a <= 0.0 else accent
	s.set_border_width_all(1)
	s.set_corner_radius_all(CORNER_PANEL)
	var h: float = 10.0 if compact else 12.0
	var v: float = 6.0 if compact else 8.0
	s.content_margin_left = h
	s.content_margin_right = h
	s.content_margin_top = v
	s.content_margin_bottom = v
	apply_elevation(s, ELEVATION_HUD)
	return s


# Lighter card chrome for the tank shelf grid — same family as side panels but
# subtler border and tighter padding.
static func apply_shelf_card_chrome(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = SHELF_CARD_BG
	style.border_color = Color(BORDER.r, BORDER.g, BORDER.b, 0.42)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	apply_elevation(style, ELEVATION_HUD)
	panel.add_theme_stylebox_override("panel", style)


static func make_shelf_card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = SHELF_CARD_BG
	style.border_color = Color(BORDER.r, BORDER.g, BORDER.b, 0.42)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


# Full-screen shelf backdrop.
static func make_page_background(parent: Control) -> ColorRect:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = SHELF_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)
	parent.move_child(bg, 0)
	return bg


# Modal overlay: dim scrim + centered host. Returns { overlay, center, panel_slot }.
# Schedules couch focus into the overlay on the next frame so callers can finish
# building buttons/fields in the same stack frame.
static func make_modal_root(parent: Node, z_index: int = Z_MENU_MODAL,
		on_dismiss: Callable = Callable(),
		prefer_focus_text: PackedStringArray = PackedStringArray()) -> Dictionary:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = z_index
	parent.add_child(overlay)

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	apply_modal_scrim(scrim)
	if on_dismiss.is_valid():
		scrim.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				on_dismiss.call())
	overlay.add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	schedule_couch_focus(overlay, prefer_focus_text)
	return {"overlay": overlay, "center": center, "scrim": scrim}


# Pull DualSense / Deck focus into a newly opened modal or panel.
# Prefer buttons whose text contains any prefer_focus_text substring; else the
# first LineEdit; else the first focusable BaseButton.
static func grab_couch_focus(root: Node,
		prefer_focus_text: PackedStringArray = PackedStringArray()) -> void:
	if root == null or not is_instance_valid(root):
		return
	var tree := root.get_tree()
	if tree == null:
		return
	var gp: Node = AppServices.gamepad_input()
	if gp == null or not gp.couch_focus_wanted():
		return
	apply_couch_focus_tree(root, true)
	# Keep Tab / D-pad inside this panel so focus cannot leak to HUD rail.
	seal_focus_scope(root)
	var target: Control = _preferred_focusable(root, prefer_focus_text)
	if target != null:
		target.call_deferred("grab_focus")


# Ring Tab and empty D-pad neighbors among focusables under `root` so couch
# navigation cannot jump to chrome outside the panel (QA 15 focus leak).
# Authored neighbor paths are left alone.
static func seal_focus_scope(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	var nodes: Array[Control] = []
	_collect_scope_focusables(root, nodes)
	if nodes.size() < 2:
		return
	for i in nodes.size():
		var c: Control = nodes[i]
		var prev: Control = nodes[(i - 1 + nodes.size()) % nodes.size()]
		var next: Control = nodes[(i + 1) % nodes.size()]
		c.focus_previous = prev.get_path()
		c.focus_next = next.get_path()
		if c.focus_neighbor_left.is_empty():
			c.focus_neighbor_left = prev.get_path()
		if c.focus_neighbor_right.is_empty():
			c.focus_neighbor_right = next.get_path()
		if c.focus_neighbor_top.is_empty():
			c.focus_neighbor_top = prev.get_path()
		if c.focus_neighbor_bottom.is_empty():
			c.focus_neighbor_bottom = next.get_path()


static func _collect_scope_focusables(n: Node, out: Array[Control]) -> void:
	if n is Control:
		var c: Control = n as Control
		if c.focus_mode != Control.FOCUS_NONE and c.visible:
			var ok := true
			if c is BaseButton:
				ok = not (c as BaseButton).disabled
			elif c is LineEdit:
				ok = (c as LineEdit).editable
			elif c is TextEdit:
				ok = (c as TextEdit).editable
			if ok:
				out.append(c)
	for child in n.get_children():
		_collect_scope_focusables(child, out)


static func schedule_couch_focus(root: Node,
		prefer_focus_text: PackedStringArray = PackedStringArray()) -> void:
	if root == null or not is_instance_valid(root):
		return
	var tree := root.get_tree()
	# Capturing a Node directly logs a freed-lambda error before the validity
	# guard runs if the player leaves the scene before the next frame.
	var panel_ref: WeakRef = weakref(root)
	if tree == null:
		# Not in tree yet — try again once added.
		root.ready.connect(func():
			var panel: Node = panel_ref.get_ref()
			if panel != null:
				schedule_couch_focus(panel, prefer_focus_text), CONNECT_ONE_SHOT)
		return
	tree.process_frame.connect(func():
		var panel: Node = panel_ref.get_ref()
		if panel != null:
			grab_couch_focus(panel, prefer_focus_text), CONNECT_ONE_SHOT)


static func _preferred_focusable(root: Node,
		prefer_focus_text: PackedStringArray) -> Control:
	if not prefer_focus_text.is_empty():
		var preferred: BaseButton = _find_button_matching(root, prefer_focus_text)
		if preferred != null:
			return preferred
	# Couch / DualSense: land on a button, not a search LineEdit. Keyboard
	# users can still Tab into edits; pads should never open into typing focus.
	var btn: BaseButton = _find_first_focusable_button(root)
	if btn != null:
		return btn
	return _find_first_line_edit(root)


static func _find_button_matching(n: Node, prefer: PackedStringArray) -> BaseButton:
	if n is BaseButton:
		var b: BaseButton = n as BaseButton
		if _focusable_button_ok(b):
			var t: String = b.text
			var is_header_close: bool = b.has_meta(HEADER_CLOSE_META) or b.name == "HeaderClose"
			for p in prefer:
				var needle: String = String(p)
				# Header × glyph is "×"; callers prefer "Close" or "×".
				# Text-only "Close" would otherwise miss × / hit "Clear all".
				if is_header_close and (needle.to_lower() == "close" or needle == "×"):
					return b
				if t.findn(needle) >= 0:
					return b
	for c in n.get_children():
		var found: BaseButton = _find_button_matching(c, prefer)
		if found != null:
			return found
	return null


static func _find_first_line_edit(n: Node) -> LineEdit:
	if n is LineEdit:
		var e: LineEdit = n as LineEdit
		if e.focus_mode != Control.FOCUS_NONE and e.visible and e.editable:
			return e
	for c in n.get_children():
		var found: LineEdit = _find_first_line_edit(c)
		if found != null:
			return found
	return null


static func _find_first_focusable_button(n: Node) -> BaseButton:
	if n is BaseButton:
		var b: BaseButton = n as BaseButton
		if _focusable_button_ok(b):
			return b
	for c in n.get_children():
		var found: BaseButton = _find_first_focusable_button(c)
		if found != null:
			return found
	return null


static func _focusable_button_ok(b: BaseButton) -> bool:
	return b.focus_mode != Control.FOCUS_NONE and b.visible and not b.disabled \
			and b.is_visible_in_tree()


# Viewport-relative modal panel sizing (replaces fixed 720×580 offsets).
static func layout_modal_panel(panel: PanelContainer, vp: Vector2,
		min_w: float = MODAL_MIN_W, min_h: float = MODAL_MIN_H,
		max_w_frac: float = 0.92, max_h_frac: float = 0.88) -> void:
	# The viewport ceiling wins over the minimum: a 560 px floor on a 600 px
	# window used to push the modal past the footer. Clamp and let it scroll.
	var w: float = minf(maxf(vp.x * max_w_frac, min_w), vp.x - EDGE_MARGIN * 2.0)
	var h: float = minf(maxf(vp.y * max_h_frac, min_h), vp.y - EDGE_MARGIN * 2.0)
	panel.custom_minimum_size = Vector2(maxf(0.0, w), maxf(0.0, h))


# Narrow phones leave < PANEL_MIN_W of safe work (notch + rail + margins).
# Shared by HudLayout.column_width and clamp_panel_width so neither asks for
# 360 px on a ~300 px band (UI QA 14 portrait panels).
static func panel_floor_w(vp_width: float) -> float:
	if vp_width < MOBILE_NARROW_W:
		return minf(PANEL_MIN_W, maxf(260.0, vp_width * 0.88))
	return PANEL_MIN_W


# Side / modal column width token (VISUAL_TRUTH #466).
# Floor tracks panel_floor_w and never exceeds the usable viewport width —
# the old clamp forced ≥ PANEL_MIN_W even when that overflowed the phone.
static func clamp_panel_width(panel: Control, vp_width: float) -> void:
	if panel == null:
		return
	var margin: float = HudLayout.MODAL_MARGIN * 2.0
	var usable: float = maxf(0.0, vp_width - margin)
	var floor_w: float = panel_floor_w(vp_width)
	if usable > 0.0:
		floor_w = minf(floor_w, usable)
	var ceiling: float = maxf(floor_w, usable)
	var w: float = clampf(minf(PANEL_MAX_W, ceiling), floor_w, ceiling)
	panel.custom_minimum_size.x = w


# z band for a HudLayout region name.
static func z_for_region(region: String) -> int:
	match region:
		"LEFT_COLUMN", "RIGHT_COLUMN":
			return Z_COLUMN
		"BOTTOM_LEFT_STACK":
			return Z_STACK
		"BOTTOM_CENTRE":
			return Z_CENTRE_TOAST
		"CENTRE_MODAL":
			return Z_MENU_MODAL
		"RAIL":
			return Z_FLYOUT
	return Z_HUD


static func stacking_sane() -> bool:
	return Z_FLYOUT > Z_CENTRE_TOAST \
		and Z_COLUMN > Z_CENTRE_TOAST \
		and Z_MENU_MODAL > Z_FLYOUT \
		and Z_CENTRE_TOAST > Z_STACK


# Standard top-bar row for menu pages.
static func make_top_bar_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	return row


# Visually groups related toolbar buttons (Create / Manage / Help).
static func make_action_cluster(buttons: Array[Button], separation: int = 8) -> HBoxContainer:
	var cluster := HBoxContainer.new()
	cluster.add_theme_constant_override("separation", separation)
	for btn in buttons:
		if btn != null:
			cluster.add_child(btn)
	return cluster


# ---- Typography --------------------------------------------------------------

# Full-height side dock — all rail-triggered panels share the same slot
# (right edge, below TopHUD, above FooterBar, inset for the rail).
static func apply_side_dock(panel: Control, edge: String = "right") -> void:
	if edge == "left":
		panel.anchor_left = 0.0
		panel.anchor_top = 0.0
		panel.anchor_right = 0.0
		panel.anchor_bottom = 1.0
	else:
		panel.anchor_left = 1.0
		panel.anchor_top = 0.0
		panel.anchor_right = 1.0
		panel.anchor_bottom = 1.0


# ---- Panel motion ------------------------------------------------------------
#
# Side panels used to pop in and out with a bare `visible = not visible`. A
# short fade plus a settle scale pivoted on the docked edge is what makes the
# chrome feel attached to the app rather than blitted over it, and the pivot
# tells the eye WHERE the panel came from — which matters on a phone, where
# the rail is a thumb-reach away from the panel it opens.
#
# Reduced motion (Settings -> Accessibility) collapses this to an instant
# show/hide — the whole point of that switch is that nothing slides.
const PANEL_FADE_IN_S: float = 0.16
const PANEL_FADE_OUT_S: float = 0.12
# Render-only scale, not a position slide. Control.position writes back into
# anchor offsets, so tweening it would fight layout_side_panel() and leave the
# panel parked wherever the tween stopped. scale/pivot_offset are pure draw
# transforms — layout never sees them.
const PANEL_SETTLE_SCALE: float = 0.965
const PANEL_SLIDE_PX: float = 8.0

const _META_TWEEN: StringName = &"panel_transition_tween"
const _META_CLOSING: StringName = &"panel_closing"
const _META_SLIDE_BASE: StringName = &"panel_slide_base"


# True while a panel is on screen and not already fading away. Callers that
# ask "is this panel open?" must prefer this over `.visible`, which stays true
# for the length of the out-tween.
static func is_panel_open(panel: Control) -> bool:
	if panel == null or not panel.visible:
		return false
	return not _is_closing(panel)


# get_meta() logs an error for a key that was never set, even when a default
# is supplied, so every read is guarded.
static func _is_closing(panel: Control) -> bool:
	return panel.has_meta(_META_CLOSING) and bool(panel.get_meta(_META_CLOSING))


static func _kill_panel_tween(panel: Control) -> void:
	if not panel.has_meta(_META_TWEEN):
		return
	var prev: Variant = panel.get_meta(_META_TWEEN)
	if prev is Tween and (prev as Tween).is_valid():
		(prev as Tween).kill()
	if panel.has_meta(_META_TWEEN):
		panel.remove_meta(_META_TWEEN)


static func _reset_panel_transform(panel: Control) -> void:
	panel.modulate.a = 1.0
	panel.scale = Vector2.ONE
	panel.pivot_offset = Vector2.ZERO
	_restore_panel_slide(panel)


static func motion_edge_for_region(region: String) -> String:
	match region:
		HudLayout.LEFT_COLUMN:
			return "left"
		HudLayout.RIGHT_COLUMN:
			return "right"
		_:
			return "modal"


static func _dock_slide(edge: String) -> bool:
	return edge == "left" or edge == "right"


static func _slide_delta(edge: String) -> float:
	return -PANEL_SLIDE_PX if edge == "left" else PANEL_SLIDE_PX


static func _capture_offsets(panel: Control) -> Vector4:
	return Vector4(panel.offset_left, panel.offset_top, panel.offset_right,
			panel.offset_bottom)


static func _restore_panel_slide(panel: Control) -> void:
	if not panel.has_meta(_META_SLIDE_BASE):
		return
	var base: Vector4 = panel.get_meta(_META_SLIDE_BASE)
	panel.offset_left = base.x
	panel.offset_top = base.y
	panel.offset_right = base.z
	panel.offset_bottom = base.w
	panel.remove_meta(_META_SLIDE_BASE)


static func _stash_slide_base(panel: Control) -> Vector4:
	var base := _capture_offsets(panel)
	panel.set_meta(_META_SLIDE_BASE, base)
	return base


static func _apply_slide_offsets(panel: Control, base: Vector4, delta: float) -> void:
	panel.offset_left = base.x + delta
	panel.offset_top = base.y
	panel.offset_right = base.z + delta
	panel.offset_bottom = base.w


# Grow the panel out of the edge it is docked against: pivot on that edge so
# the scale reads as "this came from the rail", not "this zoomed from nowhere".
static func _set_dock_pivot(panel: Control, edge: String) -> void:
	var sz: Vector2 = panel.size
	panel.pivot_offset = Vector2(0.0 if edge == "left" else sz.x, sz.y * 0.5)


# Fade `panel` in or out with a short settle. `edge` matches apply_side_dock.
static func transition_panel(panel: Control, open: bool, edge: String = "right") -> void:
	if panel == null:
		return
	if not open and not panel.visible:
		return
	# A second close request mid-animation is a no-op, so a stray
	# click-outside during the fade cannot ping-pong the panel.
	if not open and _is_closing(panel):
		return
	preload("res://scripts/ui_sfx.gd").play("open" if open else "close")
	_kill_panel_tween(panel)
	if AccessibilityRuntime.reduced_motion_enabled():
		panel.set_meta(_META_CLOSING, not open)
		panel.visible = true
		panel.scale = Vector2.ONE
		_restore_panel_slide(panel)
		panel.modulate.a = 0.0 if open else 1.0
		panel.mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE
		var soft: Tween = panel.create_tween()
		soft.tween_property(panel, "modulate:a", 1.0 if open else 0.0, 0.08)
		if not open:
			soft.tween_callback(func() -> void:
				if _is_closing(panel):
					panel.visible = false
					_reset_panel_transform(panel)
					panel.set_meta(_META_CLOSING, false))
		panel.set_meta(_META_TWEEN, soft)
		return
	var docked := _dock_slide(edge)
	if open:
		panel.set_meta(_META_CLOSING, false)
		panel.visible = true
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.modulate.a = 0.0
		if docked:
			panel.scale = Vector2.ONE
			panel.pivot_offset = Vector2.ZERO
			var base_in: Vector4 = _stash_slide_base(panel)
			_apply_slide_offsets(panel, base_in, _slide_delta(edge))
			var tw_slide_in: Tween = panel.create_tween().set_parallel(true)
			tw_slide_in.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			tw_slide_in.tween_property(panel, "modulate:a", 1.0, PANEL_FADE_IN_S)
			tw_slide_in.tween_property(panel, "offset_left", base_in.x, PANEL_FADE_IN_S)
			tw_slide_in.tween_property(panel, "offset_right", base_in.z, PANEL_FADE_IN_S)
			panel.set_meta(_META_TWEEN, tw_slide_in)
		else:
			_set_dock_pivot(panel, edge)
			panel.scale = Vector2(PANEL_SETTLE_SCALE, PANEL_SETTLE_SCALE)
			var tw_in: Tween = panel.create_tween().set_parallel(true)
			tw_in.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			tw_in.tween_property(panel, "modulate:a", 1.0, PANEL_FADE_IN_S)
			tw_in.tween_property(panel, "scale", Vector2.ONE, PANEL_FADE_IN_S)
			panel.set_meta(_META_TWEEN, tw_in)
		return
	panel.set_meta(_META_CLOSING, true)
	# Stop taking input the instant the close starts — a fading panel must not
	# swallow the tap that lands behind it.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if docked:
		panel.scale = Vector2.ONE
		panel.pivot_offset = Vector2.ZERO
		var base_out: Vector4 = _capture_offsets(panel)
		if not panel.has_meta(_META_SLIDE_BASE):
			panel.set_meta(_META_SLIDE_BASE, base_out)
		var out_delta: float = _slide_delta(edge)
		var tw_slide_out: Tween = panel.create_tween().set_parallel(true)
		tw_slide_out.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
		tw_slide_out.tween_property(panel, "modulate:a", 0.0, PANEL_FADE_OUT_S)
		tw_slide_out.tween_property(panel, "offset_left", base_out.x + out_delta, PANEL_FADE_OUT_S)
		tw_slide_out.tween_property(panel, "offset_right", base_out.z + out_delta, PANEL_FADE_OUT_S)
		tw_slide_out.chain().tween_callback(func() -> void:
			if _is_closing(panel):
				panel.visible = false
				_reset_panel_transform(panel)
				panel.set_meta(_META_CLOSING, false))
		panel.set_meta(_META_TWEEN, tw_slide_out)
		return
	_set_dock_pivot(panel, edge)
	var tw_out: Tween = panel.create_tween().set_parallel(true)
	tw_out.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw_out.tween_property(panel, "modulate:a", 0.0, PANEL_FADE_OUT_S)
	tw_out.tween_property(panel, "scale",
		Vector2(PANEL_SETTLE_SCALE, PANEL_SETTLE_SCALE), PANEL_FADE_OUT_S)
	tw_out.chain().tween_callback(func() -> void:
		# Guard against a re-open that landed while we were fading.
		if _is_closing(panel):
			panel.visible = false
			_reset_panel_transform(panel)
			panel.set_meta(_META_CLOSING, false))
	panel.set_meta(_META_TWEEN, tw_out)


static func layout_side_panel(panel: Control, rail_inset: float, top: float,
		bottom: float, width: float, edge: String = "right") -> void:
	apply_side_dock(panel, edge)
	panel.offset_top = top
	panel.offset_bottom = -bottom
	if edge == "left":
		panel.offset_left = EDGE_MARGIN
		panel.offset_right = EDGE_MARGIN + width
	else:
		panel.offset_left = -(rail_inset + width)
		panel.offset_right = -rail_inset


# ---- Panel header / footer / shell ---------------------------------------
#
# THE PANEL PATTERN (every side panel, modal and popover):
#   header  — title on the left, ONE compact "×" close at the top-right
#             (make_panel_header). It is always focusable so a pad or the
#             keyboard can reach it, tooltip "Close (Esc)", and finger-sized
#             on touch devices. Escape closes the panel too.
#   body    — a ScrollContainer around a VBox (make_panel_shell), so every
#             panel scrolls the same way instead of some clipping.
#   footer  — ACTIONS ONLY (make_panel_footer), primary rightmost. Close is
#             never repeated down here; a panel with no actions has no footer.

const HEADER_CLOSE_TOOLTIP: String = "Close (Esc)"
const HEADER_CLOSE_META: StringName = &"panel_header_close"


# The one close control: a square "×" icon at the header's right edge.
static func make_header_close_button(on_close: Callable = Callable()) -> Button:
	var b := Button.new()
	b.name = "HeaderClose"
	b.text = "×"
	b.tooltip_text = HEADER_CLOSE_TOOLTIP
	b.set_meta(HEADER_CLOSE_META, true)
	# Always focusable — this is the control a pad / keyboard player can
	# always land on, even in a panel that is otherwise read-only.
	b.focus_mode = Control.FOCUS_ALL
	var side: float = 48.0 if is_touch_device() else 32.0
	b.custom_minimum_size = Vector2(side, side)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	apply_font(b, FONT_SANS, SIZE_SECTION)
	b.add_theme_color_override("font_color", DIM_FG)
	b.add_theme_color_override("font_hover_color", TITLE_FG)
	b.add_theme_color_override("font_pressed_color", SECTION_FG)
	b.add_theme_color_override("font_focus_color", TITLE_FG)
	b.add_theme_stylebox_override("normal", _icon_button_stylebox(Color(0, 0, 0, 0)))
	b.add_theme_stylebox_override("hover",
		_icon_button_stylebox(Color(0.22, 0.28, 0.36, 0.7)))
	b.add_theme_stylebox_override("pressed",
		_pressed_icon_stylebox(Color(0.32, 0.38, 0.48, 0.8)))
	b.add_theme_stylebox_override("focus", make_focus_stylebox())
	if on_close.is_valid():
		b.pressed.connect(on_close)
	return b


# Title row + the header close. Every panel starts with this.
static func make_panel_header(title_text: String, on_close: Callable = Callable(),
		shortcut_hint: String = "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PanelHeader"
	row.add_theme_constant_override("separation", 8)
	var title := make_title(title_text)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = 120.0
	row.add_child(title)
	# SYSTEMIC #97 — optional shortcut chip so keyboard players see the hotkey.
	if not shortcut_hint.is_empty():
		var hint := Label.new()
		hint.name = "ShortcutHint"
		hint.text = shortcut_hint
		apply_font(hint, FONT_MONO, SIZE_CAPTION)
		paint_fg(hint, "dim")
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(hint)
	if on_close.is_valid():
		row.add_child(make_header_close_button(on_close))
	return row


# Compact title row for HUD chip popovers — same close control, smaller title.
static func make_chip_popup_header(title_text: String, on_close: Callable = Callable()) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PanelHeader"
	row.add_theme_constant_override("separation", 6)
	var title := Label.new()
	title.text = title_text
	apply_font(title, FONT_SERIF_MED, SIZE_SECTION)
	title.add_theme_color_override("font_color", TITLE_FG)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = 120.0
	row.add_child(title)
	if on_close.is_valid():
		row.add_child(make_header_close_button(on_close))
	return row


# Labelled "Close" pill — only for full-screen menus (tank menu, scenario
# picker) whose Cancel/Close sits beside other dialog choices. Panels use
# make_panel_header's × instead.
static func make_close_button(on_close: Callable = Callable()) -> Button:
	var b := make_secondary_button("Close")
	if on_close.is_valid():
		b.pressed.connect(on_close)
	return b


# Pinned footer row: ACTIONS ONLY, right-aligned, `primary` rightmost.
# Legacy: a valid `on_close` still appends a "Close" pill (the full-screen
# menus rely on it); migrated panels pass Callable() and close from the header.
static func make_panel_footer(on_close: Callable, primary: Button = null,
		middle: Array[Button] = []) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.name = "PanelFooter"
	block.add_theme_constant_override("separation", 8)
	block.add_child(make_rule())
	var hb := HFlowContainer.new()
	hb.alignment = FlowContainer.ALIGNMENT_END
	hb.add_theme_constant_override("h_separation", 8)
	hb.add_theme_constant_override("v_separation", 6)
	block.add_child(hb)
	for btn in middle:
		if btn != null:
			hb.add_child(btn)
	if on_close.is_valid():
		hb.add_child(make_close_button(on_close))
	if primary != null:
		hb.add_child(primary)
	return block


# Standard panel skeleton: header (title + ×), a rule, a scrolling body and an
# optional actions footer. Returns
#   {root: VBoxContainer, header: HBoxContainer, scroll: ScrollContainer,
#    body: VBoxContainer, footer: VBoxContainer or null}
# Add `root` to the PanelContainer and fill `body`. `footer_actions` are laid
# out left-to-right, so pass the primary action LAST.
static func make_panel_shell(title_text: String, on_close: Callable,
		footer_actions: Array = [], shortcut_hint: String = "") -> Dictionary:
	var root := VBoxContainer.new()
	root.name = "PanelShell"
	root.add_theme_constant_override("separation", 8)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var header := make_panel_header(title_text, on_close, shortcut_hint)
	root.add_child(header)
	root.add_child(make_rule())
	var scroll := make_panel_scroll()
	root.add_child(scroll)
	var body := scroll.get_child(0) as VBoxContainer
	var footer: VBoxContainer = null
	if not footer_actions.is_empty():
		var middle: Array[Button] = []
		for i in footer_actions.size() - 1:
			if footer_actions[i] is Button:
				middle.append(footer_actions[i])
		var last: Button = footer_actions.back() as Button
		footer = make_panel_footer(Callable(), last, middle)
		root.add_child(footer)
	if couch_focus():
		apply_couch_focus_tree(root, true)
	return {"root": root, "header": header, "scroll": scroll,
		"body": body, "footer": footer}


# The body scroller every panel shares: vertical only, content fills the width
# (so autowrap labels get a real width), one VBox child.
static func make_panel_scroll() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "PanelBody"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	return scroll


# Let a built form shrink to PANEL_MIN_W: long checkbox labels wrap, and
# dropdowns size to their current choice (clipped) instead of their longest
# item. Those two alone held Settings at 467 px and Sound at 450 px, pushing
# the side panel off a 900-wide screen. Call once at the end of _build_ui().
static func fit_panel_content(root: Node) -> void:
	if root == null:
		return
	if root is ScrollContainer:
		(root as ScrollContainer).follow_focus = true
	if root is CheckBox or root is CheckButton:
		var b: Button = root as Button
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, 120.0)
	elif root is Label:
		var lbl: Label = root as Label
		if lbl.autowrap_mode != TextServer.AUTOWRAP_OFF and lbl.custom_minimum_size.x > PANEL_MIN_W - 48.0:
			lbl.custom_minimum_size.x = 0.0
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elif root is OptionButton:
		var o: OptionButton = root as OptionButton
		o.fit_to_longest_item = false
		o.clip_text = true
		o.custom_minimum_size.x = maxf(o.custom_minimum_size.x, 96.0)
	elif root is HBoxContainer:
		# A row of buttons (tier pickers, transport controls): drop the
		# 88/110 px pill floors so the row is as wide as its labels.
		var buttons: Array[Button] = []
		var only_buttons: bool = root.get_child_count() > 1
		for c in root.get_children():
			if c is Button and not (c is CheckBox or c is CheckButton or c is OptionButton):
				buttons.append(c as Button)
			elif c is Control and (c as Control).visible:
				only_buttons = false
		if only_buttons and (root as Control).get_combined_minimum_size().x > PANEL_MIN_W - 48.0:
			# Too wide for the narrowest panel: let the row wrap. The HBox
			# stays (callers may hold it) and hosts a flow that takes the
			# buttons, so its minimum width becomes the widest button.
			var hb: HBoxContainer = root as HBoxContainer
			var flow := HFlowContainer.new()
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var sep: int = hb.get_theme_constant("separation")
			flow.add_theme_constant_override("h_separation", sep)
			flow.add_theme_constant_override("v_separation", sep)
			if hb.alignment == BoxContainer.ALIGNMENT_END:
				flow.alignment = FlowContainer.ALIGNMENT_END
			elif hb.alignment == BoxContainer.ALIGNMENT_CENTER:
				flow.alignment = FlowContainer.ALIGNMENT_CENTER
			for b in buttons:
				b.custom_minimum_size.x = minf(b.custom_minimum_size.x, 56.0)
				hb.remove_child(b)
				flow.add_child(b)
			hb.add_child(flow)
			return
	for c in root.get_children():
		fit_panel_content(c)


# The header × of a built panel (or null) — for focus and tests.
static func find_header_close(root: Node) -> Button:
	if root == null:
		return null
	if root is Button and root.has_meta(HEADER_CLOSE_META):
		return root as Button
	for c in root.get_children():
		var f: Button = find_header_close(c)
		if f != null:
			return f
	return null


# Big panel title. Pair with add_rule() right after for a clean separator
# between the title and the body content.
static func make_living_preview(accent: Color, preview_seed: float, height: float = 96.0) -> Control:
	var frame := PanelContainer.new()
	frame.name = "LivingPreview"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.clip_contents = true
	frame.custom_minimum_size = Vector2(0, height)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.12, 1.0)
	style.set_corner_radius_all(6)
	frame.add_theme_stylebox_override("panel", style)
	var water := ColorRect.new()
	water.set_anchors_preset(Control.PRESET_FULL_RECT)
	water.offset_left = 2.0
	water.offset_top = 2.0
	water.offset_right = -2.0
	water.offset_bottom = -2.0
	water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prev_shader: Shader = load("res://shaders/tank_preview.gdshader")
	if prev_shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = prev_shader
		var top: Color = accent.lerp(Color(0.18, 0.38, 0.46), 0.55)
		var bottom: Color = Color(0.04, 0.08, 0.12).lerp(accent, 0.18)
		mat.set_shader_parameter("top_color", top)
		mat.set_shader_parameter("bottom_color", bottom)
		mat.set_shader_parameter("fish_color", accent)
		mat.set_shader_parameter("seed", preview_seed)
		water.material = mat
	frame.add_child(water)
	return frame


static func retint_living_preview(frame: Control, accent: Color) -> void:
	if frame == null or frame.get_child_count() < 1:
		return
	var water := frame.get_child(0) as CanvasItem
	if water == null:
		return
	var mat := water.material as ShaderMaterial
	if mat == null:
		return
	var top: Color = accent.lerp(Color(0.18, 0.38, 0.46), 0.55)
	var bottom: Color = Color(0.04, 0.08, 0.12).lerp(accent, 0.18)
	mat.set_shader_parameter("top_color", top)
	mat.set_shader_parameter("bottom_color", bottom)
	mat.set_shader_parameter("fish_color", accent)


static func make_shot_preview(tex: Texture2D, height: float = 120.0) -> TextureRect:
	var shot := TextureRect.new()
	shot.name = "QuitShot"
	shot.custom_minimum_size = Vector2(0, height)
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	shot.texture = tex
	shot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return shot


static func make_title(text: String) -> Label:
	var l := Label.new()
	l.text = text
	apply_font(l, FONT_SERIF_MED, SIZE_TITLE)
	paint_fg(l, "title")
	return l


# Optional subtitle / context line shown right under the title. Smaller
# and dimmer so the eye lands on the title first.
static func make_subtitle(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", scaled_size(SIZE_CAPTION))
	paint_fg(l, "dim")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


# Section header. Uppercase, slight tracking, tinted as a category label.
static func make_section(text: String) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", section_font())
	l.add_theme_font_size_override("font_size", scaled_size(SIZE_CAPTION))
	paint_fg(l, "section")
	l.set_meta("explore_section", true)
	return l


# Section title with the shared horizontal rule tucked underneath (VISUAL_TRUTH #465).
static func section_header(text: String) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", SPACE_1)
	block.add_child(make_section(text))
	block.add_child(make_rule())
	return block


# Put a die on every section header that owns at least four controls.
# Pressing it rolls a new face and a new combination of those controls.
static func arm_explore_sections(root: Node) -> void:
	if root == null:
		return
	_arm_explore_container(root)


static func _arm_explore_container(node: Node) -> void:
	var i := 0
	while i < node.get_child_count():
		var child := node.get_child(i)
		if _explore_has_dice(child):
			i += 1
			continue
		if _is_explore_header(child):
			_install_explore_dice(child)
			i += 1
			continue
		if child.get_child_count() > 0:
			_arm_explore_container(child)
		i += 1


static func _is_explore_header(node: Node) -> bool:
	return node.has_meta("explore_section") or node.has_meta("explore_fold")


static func _explore_has_dice(node: Node) -> bool:
	for child in node.get_children():
		if String(child.name) == "ExploreDice":
			return true
	return false


static func _install_explore_dice(header: Node) -> void:
	if bool(header.get_meta("explore_skip", false)):
		return
	if _targets_after(header).size() < 4:
		return
	var parent := header.get_parent()
	if parent == null:
		return
	var idx := header.get_index()
	var fold := header.has_meta("explore_fold")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.set_meta("explore_fold" if fold else "explore_section", true)
	parent.add_child(row)
	parent.move_child(row, idx)
	parent.remove_child(header)
	if header is Control:
		(header as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(header)
	var dice: Button = _DiceButton.new()
	dice.name = "ExploreDice"
	dice.set_meta("explore_fold", fold)
	row.add_child(dice)
	# Resolve row/header from the die on press — do not close over Nodes that
	# creator rebuild (queue_free + re-arm) may free before the signal fires.
	dice.pressed.connect(_on_explore_dice_pressed.bind(dice))


static func _on_explore_dice_pressed(dice: Button) -> void:
	if dice == null or not is_instance_valid(dice) or not dice.is_inside_tree():
		return
	dice.call("roll_face")
	var host: Node = dice.get_parent()
	if host == null or not is_instance_valid(host):
		return
	var hdr: Node = null
	for child in host.get_children():
		if child != dice:
			hdr = child
			break
	if bool(dice.get_meta("explore_fold", false)) and hdr != null and is_instance_valid(hdr):
		_expand_fold_for_dice(host, hdr)
	_roll_controls(_targets_after(host))


static func _expand_fold_for_dice(row: Node, header: Node) -> void:
	if row == null or not is_instance_valid(row):
		return
	var parent := row.get_parent()
	if parent == null:
		return
	var next_idx := row.get_index() + 1
	if next_idx >= parent.get_child_count():
		return
	var body := parent.get_child(next_idx) as CanvasItem
	if body == null or body.visible:
		return
	if header is Button and is_instance_valid(header):
		var btn := header as Button
		if btn.toggle_mode:
			btn.button_pressed = true
		else:
			btn.pressed.emit()
	else:
		body.visible = true


static func _targets_after(header: Node) -> Array[Node]:
	var found: Array[Node] = []
	var parent := header.get_parent()
	if parent == null:
		return found
	var start := header.get_index() + 1
	if header.has_meta("explore_fold"):
		if start < parent.get_child_count():
			_collect_rollable(parent.get_child(start), found)
		return found
	var j := start
	while j < parent.get_child_count():
		var sib := parent.get_child(j)
		if _is_explore_header(sib):
			break
		_collect_rollable(sib, found)
		j += 1
	return found


static func _collect_rollable(node: Node, found: Array[Node]) -> void:
	if bool(node.get_meta("explore_skip", false)):
		return
	if _is_rollable(node):
		found.append(node)
		return
	if _is_explore_header(node):
		return
	for child in node.get_children():
		if _is_explore_header(child):
			continue
		_collect_rollable(child, found)


static func _is_rollable(node: Node) -> bool:
	return node is HSlider or node is CheckBox or node is OptionButton or node is ColorPickerButton


static func _roll_controls(controls: Array[Node]) -> void:
	for node in controls:
		if not node is Control:
			continue
		if bool(node.get_meta("explore_skip", false)):
			continue
		if node is HSlider:
			var slider := node as HSlider
			if not slider.editable:
				continue
			slider.value = _rolled_slider_value(slider)
		elif node is CheckBox:
			var box := node as CheckBox
			if box.disabled:
				continue
			box.button_pressed = randf() < 0.5
		elif node is OptionButton:
			var opt := node as OptionButton
			if opt.disabled or opt.item_count < 2:
				continue
			var idx: int = randi() % opt.item_count
			if idx == opt.selected:
				idx = (idx + 1) % opt.item_count
			opt.select(idx)
			opt.item_selected.emit(idx)
		elif node is ColorPickerButton:
			var picker := node as ColorPickerButton
			if picker.disabled:
				continue
			var color := Color.from_hsv(randf(), randf_range(0.35, 0.9), randf_range(0.4, 0.95))
			picker.color = color
			picker.color_changed.emit(color)


static func _rolled_slider_value(slider: HSlider) -> float:
	var raw := randf_range(slider.min_value, slider.max_value)
	if slider.step > 0.0:
		var steps: float = round((raw - slider.min_value) / slider.step)
		raw = slider.min_value + steps * slider.step
	raw = clampf(raw, slider.min_value, slider.max_value)
	if is_equal_approx(raw, slider.value) and slider.step > 0.0:
		var bump := slider.step if randf() < 0.5 else -slider.step
		raw = clampf(slider.value + bump, slider.min_value, slider.max_value)
	return raw


# Description line under a dropdown. Wraps automatically; reads as
# secondary information so it doesn't compete with the labels.
static func description_wrap_width() -> float:
	var px: int = scaled_size(SIZE_CAPTION)
	return FONT_SANS.get_string_size("n".repeat(62), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func make_description() -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", scaled_size(SIZE_CAPTION))
	paint_fg(l, "dim")
	# About 62 characters: inside the 45–70 measure, and not the full panel.
	l.custom_minimum_size.x = description_wrap_width()
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


static func _rule_stylebox() -> StyleBoxFlat:
	var rule_style := StyleBoxFlat.new()
	rule_style.bg_color = RULE_FG
	return rule_style


# Thin horizontal separator. Replaces the default HSeparator look (which
# is high-contrast and blocky) with a near-invisible tint line (#465).
static func make_rule() -> HSeparator:
	var s := HSeparator.new()
	s.add_theme_stylebox_override("separator", _rule_stylebox())
	s.custom_minimum_size = Vector2(0, RULE_THICKNESS)
	return s


# Pure vertical spacer — useful between section header and first row,
# or above section headers for breathing room.
static func make_spacer(height: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c


# ---- Form rows ---------------------------------------------------------------

# A tab row that has to fit many tabs across a side panel: the small size and
# tighter padding keep every tab visible instead of behind the scroll arrows.
# The stock tab boxes are duplicated, so the tabs keep their look.
static func compact_tabs(tabs: TabContainer) -> void:
	tabs.add_theme_font_size_override("font_size", scaled_size(SIZE_SMALL))
	for item in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled", "tab_focus"]:
		var stock: StyleBox = tabs.get_theme_stylebox(item)
		if stock == null:
			continue
		var tight: StyleBox = stock.duplicate()
		tight.content_margin_left = 7.0
		tight.content_margin_right = 7.0
		tabs.add_theme_stylebox_override(item, tight)


static var _slider_grab_cache: Dictionary = {}


# A thin visible track filled in the primary colour, and a light thumb ringed
# in that colour so it reads as a handle on dark and paper panels alike.
# The track's height is its content margins: Godot draws the fill at the same
# height, so thick margins turn the slider into a progress bar.
# Ticked slider with default metadata + a value bubble while dragging (VISUAL_TRUTH #463).
static func make_ticked_slider(min_v: float, max_v: float, step_v: float,
		default_v: float, tick_count: int = 5) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.value = clampf(default_v, min_v, max_v)
	s.tick_count = maxi(tick_count, 2)
	s.ticks_on_borders = true
	style_slider(s)
	s.set_meta(&"slider_default", default_v)
	s.set_meta(&"slider_step", step_v)
	_attach_slider_value_bubble(s)
	return s


static func _format_slider_readout(value: float, step_v: float) -> String:
	if step_v >= 1.0:
		return str(int(round(value)))
	if step_v >= 0.1:
		return "%.1f" % value
	if step_v >= 0.01:
		return "%.2f" % value
	return "%.3f" % value


static func _attach_slider_value_bubble(slider: HSlider) -> void:
	var host := PanelContainer.new()
	host.name = "ValueBubble"
	host.visible = false
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.z_index = 8
	host.add_theme_stylebox_override("panel", tooltip_panel_stylebox())
	var lbl := Label.new()
	lbl.name = "Value"
	apply_font(lbl, FONT_MONO, SIZE_SMALL)
	paint_fg(lbl, "value")
	host.add_child(lbl)
	slider.add_child(host)

	var sync := func() -> void:
		if not is_instance_valid(slider) or not is_instance_valid(host):
			return
		var step_v: float = float(slider.get_meta(&"slider_step", slider.step))
		lbl.text = _format_slider_readout(slider.value, step_v)
		host.reset_size()
		var grab_px: float = 26.0 if is_touch_device() else 14.0
		var span: float = maxf(float(slider.size.x) - grab_px, 1.0)
		var t: float = (slider.value - slider.min_value) \
				/ maxf(slider.max_value - slider.min_value, 0.0001)
		var cx: float = grab_px * 0.5 + t * span
		host.position = Vector2(cx - host.size.x * 0.5, -host.size.y - SPACE_1)

	slider.drag_started.connect(func() -> void:
		host.visible = true
		sync.call())
	slider.drag_ended.connect(func(_changed: bool) -> void:
		host.visible = false)
	slider.value_changed.connect(func(_v: float) -> void:
		if host.visible:
			sync.call())
	slider.resized.connect(func() -> void:
		if host.visible:
			sync.call())


static func style_slider(s: HSlider) -> void:
	var touch := is_touch_device()
	var track := StyleBoxFlat.new()
	track.bg_color = Color(BORDER.r, BORDER.g, BORDER.b, 0.45)
	track.set_corner_radius_all(2)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	s.add_theme_stylebox_override("slider", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = PRIMARY_BG
	s.add_theme_stylebox_override("grabber_area", fill)
	var fill_hi := track.duplicate() as StyleBoxFlat
	fill_hi.bg_color = PRIMARY_BG_HOVER
	s.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	var grab_px := 26 if touch else 14
	s.add_theme_icon_override("grabber",
		_slider_grab(grab_px, Color(0.90, 0.93, 0.97), PRIMARY_BG))
	s.add_theme_icon_override("grabber_highlight",
		_slider_grab(grab_px, Color.WHITE, PRIMARY_BG_HOVER))
	s.add_theme_icon_override("grabber_disabled",
		_slider_grab(grab_px, Color(0.52, 0.56, 0.62), Color(0.34, 0.39, 0.47)))
	s.custom_minimum_size = Vector2(0, 40 if touch else 24)


static func _slider_grab(px: int, fill: Color, ring: Color) -> ImageTexture:
	var key := "%d|%s|%s" % [px, fill.to_html(), ring.to_html()]
	if _slider_grab_cache.has(key):
		return _slider_grab_cache[key]
	# Drawn at 3x and shown at px, so the edge stays smooth on a scaled canvas.
	var n: int = px * 3
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var mid := float(n) * 0.5
	var outer := mid - 1.0
	var band := maxf(3.0, float(n) * 0.14)
	for y in n:
		for x in n:
			var d := Vector2(float(x) + 0.5 - mid, float(y) + 0.5 - mid).length()
			var cover := clampf(outer - d + 0.5, 0.0, 1.0)
			var c := fill.lerp(ring, clampf(d - (outer - band) + 0.5, 0.0, 1.0))
			c.a *= cover
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	tex.set_size_override(Vector2i(px, px))
	_slider_grab_cache[key] = tex
	return tex


# Standard label + slider + value layout. The value_label is built by
# the caller (so they can hold a reference for live updates) and is
# right-aligned in a fixed-width column for tidy decimal alignment.
static func add_slider_row(parent: Node, label_text: String, min_val: float,
		max_val: float, step: float, value_label: Label,
		tick_count: int = 0, value_label_width: float = 56.0) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(160, 0)
	paint_fg(l, "label")
	row.add_child(l)

	var s := HSlider.new()
	s.min_value = min_val
	s.max_value = max_val
	s.step = step
	if tick_count > 0:
		s.tick_count = tick_count
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	style_slider(s)
	row.add_child(s)

	value_label.custom_minimum_size = Vector2(value_label_width, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	paint_fg(value_label, "value")
	# Numeric readout → Mono so decimals line up in the fixed-width column.
	as_mono(value_label, SIZE_BODY)
	row.add_child(value_label)
	var sfx: GDScript = preload("res://scripts/ui_sfx.gd")
	# value_changed also fires when a panel loads its settings; only a slider
	# the player is handling should tick.
	s.value_changed.connect(func(_v: float) -> void:
		if s.has_focus() or (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
				and s.get_global_rect().has_point(s.get_global_mouse_position())):
			sfx.play("tick"))
	return s


# Standard label + dropdown layout. Returns the OptionButton so the
# caller can populate it with their domain-specific options.
static func add_dropdown_row(parent: Node, label_text: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(160, 0)
	paint_fg(l, "label")
	row.add_child(l)

	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	style_dropdown(ob)
	row.add_child(ob)
	return ob


# Closed control and its popup share the panel border, background, and type.
static func style_dropdown(ob: OptionButton) -> void:
	var face := _outlined_stylebox()
	face.bg_color = Color(BG.r, BG.g, BG.b, 0.92)
	ob.add_theme_stylebox_override("normal", face)
	var face_hi := face.duplicate() as StyleBoxFlat
	face_hi.border_color = PRIMARY_BG
	ob.add_theme_stylebox_override("hover", face_hi)
	ob.add_theme_stylebox_override("pressed", face_hi)
	ob.add_theme_stylebox_override("focus", face_hi)
	ob.add_theme_color_override("font_color", LABEL_FG)
	ob.add_theme_color_override("font_hover_color", TITLE_FG)
	apply_font(ob, FONT_SANS, SIZE_BODY)
	ob.custom_minimum_size = Vector2(0, _button_min_height())
	var popup := ob.get_popup()
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(BG.r, BG.g, BG.b, 0.96)
	panel.border_color = BORDER
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(CORNER_PANEL)
	panel.content_margin_left = 6.0
	panel.content_margin_right = 6.0
	panel.content_margin_top = 4.0
	panel.content_margin_bottom = 4.0
	popup.add_theme_stylebox_override("panel", panel)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(PRIMARY_BG.r, PRIMARY_BG.g, PRIMARY_BG.b, 0.45)
	hover.set_corner_radius_all(CORNER_CHIP)
	hover.content_margin_left = 8.0
	hover.content_margin_right = 8.0
	hover.content_margin_top = 4.0
	hover.content_margin_bottom = 4.0
	popup.add_theme_stylebox_override("hover", hover)
	popup.add_theme_color_override("font_color", LABEL_FG)
	popup.add_theme_color_override("font_hover_color", TITLE_FG)
	popup.add_theme_font_override("font", FONT_SANS)
	popup.add_theme_font_size_override("font_size", scaled_size(SIZE_BODY))


# ---- Footer buttons ----------------------------------------------------------

# Primary action (Apply): filled tinted button. Visually stronger than
# the secondary so the user knows which one commits.
# Per-platform button height. Mobile gets 48dp to satisfy Material Design's
# minimum tap target. Desktop keeps the denser 34px so a settings panel
# doesn't feel cavernous on a mouse-driven display.
static func _button_min_height() -> int:
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		return 48
	return 34


static func make_primary_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(110, _button_min_height())
	apply_font(b, FONT_SANS_MED, SIZE_BODY)
	b.add_theme_color_override("font_color", PRIMARY_FG)
	b.add_theme_color_override("font_hover_color", PRIMARY_FG)
	b.add_theme_color_override("font_pressed_color", PRIMARY_FG)
	b.add_theme_stylebox_override("normal", _filled_stylebox(PRIMARY_BG))
	b.add_theme_stylebox_override("hover", _filled_stylebox(PRIMARY_BG_HOVER))
	b.add_theme_stylebox_override("pressed",
		_pressed_filled_stylebox(PRIMARY_BG.darkened(0.15)))
	b.add_theme_stylebox_override("focus", make_focus_stylebox())
	# Always keyboard-focusable. Do NOT set couch_was_none — that meta is for
	# chrome that starts FOCUS_NONE (rail / tool chips) and must not strip
	# panel actions after a pad session ends (QA 15 sticky FOCUS_NONE).
	b.focus_mode = Control.FOCUS_ALL
	_seal_button(b)
	return b


# Secondary action (Close, Cancel, etc.): flat outlined button.
static func make_secondary_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(88, _button_min_height())
	apply_font(b, FONT_SANS_MED, SIZE_BODY)
	b.add_theme_color_override("font_color", LABEL_FG)
	b.add_theme_stylebox_override("normal", _outlined_stylebox())
	b.add_theme_stylebox_override("hover", _filled_stylebox(Color(0.22, 0.28, 0.36, 0.7)))
	b.add_theme_stylebox_override("pressed",
		_pressed_filled_stylebox(Color(0.32, 0.38, 0.48, 0.8)))
	b.add_theme_stylebox_override("focus", make_focus_stylebox())
	b.focus_mode = Control.FOCUS_ALL
	_seal_button(b)
	return b


# Destructive action (reset, clear): warm danger border + confirm at call site.
static func make_danger_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(88, _button_min_height())
	apply_font(b, FONT_SANS_MED, SIZE_BODY)
	b.add_theme_color_override("font_color", LABEL_FG)
	b.add_theme_color_override("font_hover_color", TITLE_FG)
	b.add_theme_color_override("font_pressed_color", TITLE_FG)
	b.add_theme_stylebox_override("normal", _danger_outlined_stylebox())
	b.add_theme_stylebox_override("hover", _danger_hover_stylebox())
	b.add_theme_stylebox_override("pressed", _pressed_danger_stylebox())
	b.add_theme_stylebox_override("focus", make_focus_stylebox())
	b.focus_mode = Control.FOCUS_ALL
	_seal_button(b)
	return b


static func confirm_destructive(host: Node, message: String, ok_label: String,
		on_confirm: Callable) -> void:
	if host == null or not is_instance_valid(host):
		return
	var dlg := ConfirmationDialog.new()
	dlg.dialog_text = message
	dlg.ok_button_text = ok_label
	host.add_child(dlg)
	dlg.confirmed.connect(func() -> void:
		if on_confirm.is_valid():
			on_confirm.call()
		dlg.queue_free())
	dlg.canceled.connect(func() -> void:
		dlg.queue_free())
	dlg.close_requested.connect(func() -> void:
		dlg.queue_free())
	dlg.popup_centered()


static func bind_destructive_confirm(btn: Button, host: Node, message: String,
		ok_label: String, action: Callable) -> void:
	btn.pressed.connect(func() -> void:
		confirm_destructive(host, message, ok_label, action))


# Tertiary / example actions — dim outlined chips (demo tracks, optional links).
static func make_chip_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(108, _button_min_height() - 2)
	apply_font(b, FONT_SANS, SIZE_SMALL)
	b.add_theme_color_override("font_color", DIM_FG)
	b.add_theme_color_override("font_hover_color", LABEL_FG)
	b.add_theme_color_override("font_pressed_color", SECTION_FG)
	var normal := _outlined_stylebox()
	normal.bg_color = Color(0.09, 0.11, 0.16, 0.72)
	normal.border_color = Color(BORDER.r, BORDER.g, BORDER.b, 0.38)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", _filled_stylebox(Color(0.16, 0.20, 0.28, 0.82)))
	b.add_theme_stylebox_override("pressed",
		_pressed_filled_stylebox(Color(0.20, 0.26, 0.34, 0.9)))
	b.add_theme_stylebox_override("focus", make_focus_stylebox())
	b.focus_mode = Control.FOCUS_ALL
	_seal_button(b)
	return b


# Square glyph button for inline row actions (rename / duplicate / delete on a
# card). Distinct from make_chip_button, which is a *wide* labelled pill — an
# icon button is sized to its glyph so three of them don't crowd out a title.
static func make_icon_button(glyph: String) -> Button:
	var b := Button.new()
	b.text = glyph
	# Always focusable (card rename / delete). couch_was_none is only for
	# chrome that starts FOCUS_NONE — see make_primary_button.
	b.focus_mode = Control.FOCUS_ALL
	var side: int = 40 if _button_min_height() >= 48 else 32
	b.custom_minimum_size = Vector2(side, side)
	apply_font(b, FONT_SANS, SIZE_ITEM)
	b.add_theme_color_override("font_color", DIM_FG)
	b.add_theme_color_override("font_hover_color", LABEL_FG)
	b.add_theme_color_override("font_pressed_color", SECTION_FG)
	var normal := _icon_button_stylebox(Color(0.09, 0.11, 0.16, 0.0))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover",
		_icon_button_stylebox(Color(0.16, 0.20, 0.28, 0.82)))
	b.add_theme_stylebox_override("pressed",
		_pressed_icon_stylebox(Color(0.20, 0.26, 0.34, 0.9)))
	b.add_theme_stylebox_override("focus", make_focus_stylebox())
	_seal_button(b)
	return b


static func _seal_button(b: Button) -> void:
	_name_button(b)
	if is_touch_device():
		var floor_px: float = 44.0
		if b.is_inside_tree():
			floor_px = touch_size(b.get_viewport(), floor_px)
		b.custom_minimum_size = Vector2(
			maxf(b.custom_minimum_size.x, floor_px),
			maxf(b.custom_minimum_size.y, floor_px))
	_wire_ui_button(b)


static func _name_button(b: Button) -> void:
	var spoken: String = b.text.strip_edges()
	if spoken.length() <= 2 and b.tooltip_text.strip_edges() != "":
		spoken = b.tooltip_text.strip_edges()
	if spoken == "":
		spoken = "Button"
	if b.tooltip_text.strip_edges() == "":
		b.tooltip_text = spoken
	b.accessibility_name = spoken


static func _wire_ui_button(b: BaseButton) -> void:
	var sfx: GDScript = preload("res://scripts/ui_sfx.gd")
	# pressed fires only for the player's click (after the state flips); toggled
	# also fires when a panel loads saved values, which chirped on every refresh.
	if b is CheckBox:
		b.pressed.connect(func() -> void:
			sfx.play("toggle_on" if b.button_pressed else "toggle_off"))
	else:
		b.pressed.connect(func() -> void: sfx.play("press"))
	b.mouse_entered.connect(func() -> void: sfx.play("hover"))


static func _icon_button_stylebox(bg: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.corner_radius_top_left = 6
	s.corner_radius_top_right = 6
	s.corner_radius_bottom_left = 6
	s.corner_radius_bottom_right = 6
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


static func _apply_button_press_nudge(s: StyleBoxFlat) -> void:
	s.content_margin_top += BUTTON_PRESS_NUDGE_TOP
	s.content_margin_bottom += BUTTON_PRESS_NUDGE_BOTTOM


static func _pressed_filled_stylebox(bg: Color) -> StyleBoxFlat:
	var s := _filled_stylebox(bg)
	_apply_button_press_nudge(s)
	return s


static func _pressed_icon_stylebox(bg: Color) -> StyleBoxFlat:
	var s := _icon_button_stylebox(bg)
	_apply_button_press_nudge(s)
	return s


static func _danger_outlined_stylebox() -> StyleBoxFlat:
	var s := _outlined_stylebox()
	s.border_color = Color(ACCENT_DANGER.r, ACCENT_DANGER.g, ACCENT_DANGER.b, 0.72)
	s.bg_color = Color(DANGER_BG.r, DANGER_BG.g, DANGER_BG.b, 0.42)
	return s


static func _danger_hover_stylebox() -> StyleBoxFlat:
	var s := _filled_stylebox(DANGER_BG_HOVER)
	s.border_color = Color(ACCENT_DANGER.r, ACCENT_DANGER.g, ACCENT_DANGER.b, 0.78)
	s.border_width_left = 1
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	return s


static func _pressed_danger_stylebox() -> StyleBoxFlat:
	var s := _filled_stylebox(DANGER_BG_PRESSED)
	s.border_color = Color(ACCENT_DANGER.r, ACCENT_DANGER.g, ACCENT_DANGER.b, 0.85)
	s.border_width_left = 1
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	_apply_button_press_nudge(s)
	return s


# Left-aligned list entry for menus / flyouts: flat until hovered, full body
# text, a visible focus ring for pads.
static func make_menu_item_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, _button_min_height())
	apply_font(b, FONT_SANS, SIZE_BODY)
	b.add_theme_color_override("font_color", LABEL_FG)
	b.add_theme_color_override("font_hover_color", TITLE_FG)
	b.add_theme_color_override("font_pressed_color", SECTION_FG)
	b.add_theme_color_override("font_focus_color", TITLE_FG)
	for pair in [["normal", Color(0, 0, 0, 0)], ["hover", Color(0.22, 0.28, 0.36, 0.7)],
			["pressed", Color(0.32, 0.38, 0.48, 0.8)], ["focus", Color(0.22, 0.28, 0.36, 0.5)]]:
		var sb := _filled_stylebox(pair[1])
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		if pair[0] == "focus":
			b.add_theme_stylebox_override("focus", make_focus_stylebox())
			continue
		if pair[0] == "pressed":
			_apply_button_press_nudge(sb)
		b.add_theme_stylebox_override(String(pair[0]), sb)
	b.focus_mode = Control.FOCUS_ALL
	return b


# Flat text-only control (disclosure toggles, low-priority links).
static func make_ghost_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, _button_min_height() - 6)
	apply_font(b, FONT_SANS, SIZE_SMALL)
	b.add_theme_color_override("font_color", DIM_FG)
	b.add_theme_color_override("font_hover_color", LABEL_FG)
	b.add_theme_color_override("font_pressed_color", SECTION_FG)
	var empty := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", _filled_stylebox(Color(0.14, 0.17, 0.24, 0.55)))
	b.add_theme_stylebox_override("pressed",
		_pressed_filled_stylebox(Color(0.18, 0.22, 0.30, 0.65)))
	b.add_theme_stylebox_override("focus", empty)
	return b


static func _filled_stylebox(bg: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.corner_radius_top_left = 6
	s.corner_radius_top_right = 6
	s.corner_radius_bottom_left = 6
	s.corner_radius_bottom_right = 6
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


static func _outlined_stylebox() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0, 0, 0, 0)
	s.border_color = BORDER
	s.border_width_left = 1
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.corner_radius_top_left = 6
	s.corner_radius_top_right = 6
	s.corner_radius_bottom_left = 6
	s.corner_radius_bottom_right = 6
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


# ---- HUD / rail chrome -------------------------------------------------------

# Vertical seam between multi-view subports — MULTIVIEW_DIVIDER_COLOR + MULTIVIEW_GUTTER_PX (#468).
static func multiview_divider_stylebox() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = HUD_BG
	s.border_color = MULTIVIEW_DIVIDER_COLOR
	s.border_width_left = RULE_THICKNESS
	s.border_width_right = RULE_THICKNESS
	s.content_margin_left = MULTIVIEW_GUTTER_PX
	s.content_margin_right = MULTIVIEW_GUTTER_PX
	return s


# Top-bar cluster backdrop — matches main.tscn SBF_cluster but sourced here
# so future tweaks stay in one place.
static func make_hud_cluster_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = HUD_BG
	s.border_color = HUD_BORDER
	s.border_width_left = 1
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.set_corner_radius_all(CORNER_PANEL)
	s.content_margin_left = HUD_CLUSTER_PAD_H
	s.content_margin_top = HUD_CLUSTER_PAD_V
	s.content_margin_right = HUD_CLUSTER_PAD_H
	s.content_margin_bottom = HUD_CLUSTER_PAD_V
	apply_elevation(s, ELEVATION_HUD)
	return s


# Bottom footer dock — rounded top edge only so it reads as attached to the
# viewport bottom; flat bottom sits flush with the screen edge.
static func make_footer_bar_style() -> StyleBoxFlat:
	var s := make_hud_cluster_style()
	s.corner_radius_bottom_left = 0
	s.corner_radius_bottom_right = 0
	s.content_margin_left = HUD_FOOTER_PAD_H
	s.content_margin_right = HUD_FOOTER_PAD_H
	s.content_margin_top = HUD_FOOTER_PAD_V
	s.content_margin_bottom = HUD_FOOTER_PAD_V
	return s


# Vertical rail dock — taller, softer shadow so it reads as a sidebar.
static func make_rail_cluster_style() -> StyleBoxFlat:
	var s := make_hud_cluster_style()
	s.content_margin_left = HUD_RAIL_CLUSTER_PAD_H
	s.content_margin_right = HUD_RAIL_CLUSTER_PAD_H
	s.content_margin_top = HUD_RAIL_CLUSTER_PAD_V
	s.content_margin_bottom = HUD_RAIL_CLUSTER_PAD_V
	s.shadow_size = 6
	s.shadow_offset = Vector2(-2, 0)
	return s


static func hud_rail_divider_stylebox() -> StyleBoxFlat:
	return _rule_stylebox()


static func _rail_button_stylebox(bg: Color, radius: int = CORNER_RAIL) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


static func _pressed_rail_stylebox(bg: Color, radius: int = CORNER_RAIL) -> StyleBoxFlat:
	var s := _rail_button_stylebox(bg, radius)
	_apply_button_press_nudge(s)
	return s


# Style a rail icon button. `active` tints the background when its panel/mode
# is open so the dock communicates state at a glance.
static func style_rail_button(btn: Button, active: bool = false) -> void:
	btn.flat = true
	btn.set_meta("couch_was_none", true)
	btn.focus_mode = _chrome_focus_mode()
	var edge: float = RAIL_BUTTON
	if btn.is_inside_tree():
		edge = rail_button_size(btn.get_viewport())
	btn.custom_minimum_size = Vector2(edge, edge)
	# Size only: the emoji face is set by UiIcons.apply_mark, which callers run
	# before or after this. The mark scales with the button so a finger-sized
	# target does not read as a small icon lost in a big empty square.
	btn.add_theme_font_size_override("font_size",
		int(round(20.0 * clampf(edge / RAIL_BUTTON, 1.0, 1.6))))
	if btn.icon != null:
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", int(round(edge * 0.58)))
	btn.add_theme_stylebox_override("normal",
		_rail_button_stylebox(Color(0, 0, 0, 0)))
	btn.add_theme_stylebox_override("hover",
		_rail_button_stylebox(Color(0.18, 0.24, 0.34, 0.55)))
	btn.add_theme_stylebox_override("pressed",
		_pressed_rail_stylebox(Color(0.32, 0.46, 0.62, 0.7)))
	btn.add_theme_stylebox_override("focus", make_focus_stylebox())
	if active:
		var active_box := _rail_button_stylebox(RAIL_ACTIVE_BG)
		active_box.border_color = RAIL_ACTIVE_BORDER
		active_box.border_width_left = 2
		active_box.border_width_top = 2
		active_box.border_width_right = 2
		active_box.border_width_bottom = 2
		btn.add_theme_stylebox_override("normal", active_box)
		btn.modulate = Color(1.0, 1.0, 1.0, 1.0)
	else:
		btn.modulate = Color(0.92, 0.94, 0.98, 0.92)


# Compact tool chip for aquascape / inline toolbars.
static func style_compact_tool_button(btn: Button, active: bool = false) -> void:
	btn.set_meta("couch_was_none", true)
	btn.focus_mode = _chrome_focus_mode()
	btn.custom_minimum_size = Vector2(0, 28)
	apply_font(btn, FONT_SANS, SIZE_CAPTION)
	var fg: Color = PRIMARY_FG if active else LABEL_FG
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", PRIMARY_FG)
	btn.add_theme_color_override("font_pressed_color", PRIMARY_FG)
	var normal := _filled_stylebox(Color(0.10, 0.12, 0.18, 0.55) if active else Color(0.08, 0.10, 0.15, 0.45))
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 3
	normal.content_margin_bottom = 3
	normal.border_color = Color(SECTION_FG.r, SECTION_FG.g, SECTION_FG.b, 0.55 if active else 0.22)
	normal.border_width_left = 1
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", _filled_stylebox(Color(0.16, 0.20, 0.28, 0.78)))
	btn.add_theme_stylebox_override("pressed",
		_pressed_filled_stylebox(Color(0.20, 0.26, 0.34, 0.9)))
	btn.add_theme_stylebox_override("focus", make_focus_stylebox())


# Top aquascape toolbar — lighter than a full side panel, same HUD family.
static func apply_aquascape_toolbar_chrome(panel: PanelContainer) -> void:
	var style := make_hud_cluster_style()
	style.bg_color = Color(HUD_BG.r, HUD_BG.g, HUD_BG.b, 0.92)
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	panel.add_theme_stylebox_override("panel", style)


# Thin vertical rule between stat-chip groups in the top bar.
static func make_hud_chip_divider() -> Control:
	var sep := VSeparator.new()
	var rule := StyleBoxFlat.new()
	rule.bg_color = Color(RULE_FG.r, RULE_FG.g, RULE_FG.b, 0.65)
	sep.add_theme_stylebox_override("separator", rule)
	sep.custom_minimum_size = Vector2(2, 22)
	return sep


# Wider silent gap between chip groups (#167).
static func make_hud_chip_group_spacer() -> Control:
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(14, 0)
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sp


# Shared TooltipPanel chrome — hover tips, walkthrough steps, coachmarks
# (VISUAL_TRUTH #458).
static func tooltip_panel_stylebox() -> StyleBoxFlat:
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(HUD_BG.r, HUD_BG.g, HUD_BG.b, 0.96)
	panel.border_color = Color(0.55, 0.72, 0.92, 0.9)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(CORNER_CHIP)
	panel.content_margin_left = 10
	panel.content_margin_right = 10
	panel.content_margin_top = 6
	panel.content_margin_bottom = 6
	return panel


# HUD chip popover shell — shared by ChipPopup (VISUAL_TRUTH #467).
static func chip_popover_stylebox(accent: Color = HUD_BORDER) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	var bg: Color = token_bg()
	style.bg_color = Color(bg.r, bg.g, bg.b, 0.96)
	var border: Color = cohesion_border() if cohesion_active() else BORDER
	if accent.a > 0.0 and not accent.is_equal_approx(HUD_BORDER):
		border = Color(accent.r, accent.g, accent.b, 0.68)
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(CORNER_PANEL)
	style.content_margin_left = SPACE_3
	style.content_margin_right = SPACE_3
	style.content_margin_top = SPACE_2
	style.content_margin_bottom = SPACE_3
	apply_elevation(style, ELEVATION_HUD)
	return style


# Populate a Theme resource from PanelTheme tokens (VISUAL_TRUTH #411) so
# controls created without explicit overrides still inherit house chrome.
static func apply_to_theme(theme: Theme) -> void:
	if theme == null:
		return
	var body_px: int = scaled_size(SIZE_BODY)
	var small_px: int = scaled_size(SIZE_SMALL)
	theme.default_font = FONT_SANS
	theme.default_font_size = body_px

	theme.set_font("font", "Label", FONT_SANS)
	theme.set_font_size("font_size", "Label", body_px)
	theme.set_color("font_color", "Label", fg_for("label"))

	theme.set_font("font", "Button", FONT_SANS_MED)
	theme.set_font_size("font_size", "Button", body_px)
	theme.set_color("font_color", "Button", LABEL_FG)
	theme.set_color("font_hover_color", "Button", TITLE_FG)
	theme.set_color("font_pressed_color", "Button", TITLE_FG)
	theme.set_color("font_disabled_color", "Button", DIM_FG)
	theme.set_color("font_focus_color", "Button", TITLE_FG)
	theme.set_stylebox("normal", "Button", _outlined_stylebox())
	theme.set_stylebox("hover", "Button", _filled_stylebox(Color(0.22, 0.28, 0.36, 0.7)))
	theme.set_stylebox("pressed", "Button", _pressed_filled_stylebox(Color(0.32, 0.38, 0.48, 0.8)))
	var disabled_btn := _outlined_stylebox()
	disabled_btn.bg_color = Color(0.08, 0.10, 0.14, 0.35)
	disabled_btn.border_color = Color(BORDER.r, BORDER.g, BORDER.b, 0.28)
	theme.set_stylebox("disabled", "Button", disabled_btn)
	theme.set_stylebox("focus", "Button", make_focus_stylebox())

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = token_bg()
	panel_style.border_color = token_border()
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(CORNER_PANEL)
	panel_style.content_margin_left = SPACE_4
	panel_style.content_margin_right = SPACE_4
	panel_style.content_margin_top = SPACE_4
	panel_style.content_margin_bottom = SPACE_3
	apply_elevation(panel_style, ELEVATION_PANEL)
	theme.set_stylebox("panel", "PanelContainer", panel_style)

	theme.set_stylebox("panel", "TooltipPanel", tooltip_panel_stylebox())
	theme.set_color("font_color", "TooltipLabel", TITLE_FG)
	theme.set_font("font", "TooltipLabel", FONT_SANS)
	theme.set_font_size("font_size", "TooltipLabel", small_px)


# Hover tips use the same panel language as the HUD. The project theme
# otherwise leaves TooltipPanel on the engine default, which reads as a
# stray OS popup next to these buttons.
static func install_hover_tooltips() -> void:
	var theme := ThemeDB.get_project_theme()
	if theme == null:
		return
	apply_to_theme(theme)
	ProjectSettings.set_setting("gui/timers/tooltip_delay_sec", TOOLTIP_DELAY_S)


static func style_hud_toggle_button(btn: Button, active: bool = false) -> void:
	btn.flat = true
	btn.set_meta("couch_was_none", true)
	btn.focus_mode = _chrome_focus_mode()
	btn.custom_minimum_size = Vector2(0, _button_min_height())
	btn.add_theme_font_size_override("font_size", 14)
	var normal_bg: Color = RAIL_ACTIVE_BG if active else Color(0, 0, 0, 0)
	btn.add_theme_stylebox_override("normal",
		_rail_button_stylebox(normal_bg, CORNER_BUTTON))
	btn.add_theme_stylebox_override("hover",
		_rail_button_stylebox(Color(0.18, 0.24, 0.34, 0.55), CORNER_BUTTON))
	btn.add_theme_stylebox_override("pressed",
		_pressed_rail_stylebox(Color(0.32, 0.46, 0.62, 0.7), CORNER_BUTTON))
	btn.add_theme_stylebox_override("focus",
		_rail_button_stylebox(Color(0, 0, 0, 0), CORNER_BUTTON))
	btn.modulate = Color(1, 1, 1, 1) if active else Color(0.92, 0.94, 0.98, 0.95)


# Safe main-scene lookup — get_tree() can be null during reload/teardown.
static func main_scene(from: Node) -> Node:
	if from == null or not is_instance_valid(from):
		return null
	var tree: SceneTree = from.get_tree()
	if tree != null:
		return tree.current_scene
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).current_scene
	return null


static func main_tree(from: Node) -> SceneTree:
	if from != null and is_instance_valid(from):
		var tree: SceneTree = from.get_tree()
		if tree != null:
			return tree
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		return ml as SceneTree
	return null
