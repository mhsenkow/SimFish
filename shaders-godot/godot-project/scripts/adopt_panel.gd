# Retro "Adopt New Fish" panel.
#
# When the population crashes (or just for fun) the user clicks a corner
# button and gets three procedurally-generated unique fish. They can take
# home up to two of them; each one becomes a real spawn into the world.
# NOTE: This is a free in-game mechanic — no real money, no Steam Wallet,
# no microtransactions. Valve build review #24083947 flagged shop-looking
# UI as IAP; keep player-facing copy on "adopt / arrivals", never buy/store/$.
#
# Fish-card content (color swatches, traits) is built
# dynamically so the generator and the rendering aren't coupled.

extends PanelContainer


# 3 generated genome dicts. Each entry gets one card.
var _options: Array = []
var _adopted: int = 0
const MAX_ADOPTIONS: int = 2

# Reference to the world for spawning. Resolved lazily.
var _world: Node3D = null

var _cards_container: VBoxContainer = null
var _status_label: Label = null

# Pools used by the genome generator. Picking from these gives the random
# fish a recognisable shape rather than a uniform-distribution slurry.
const SWIM_POOL: Array[String] = [
	"school", "shoal", "dart", "hover", "cruise", "meander", "shuffle"
]
const NAME_ADJ: Array[String] = [
	"Neon", "Crimson", "Lazuli", "Sunlit", "Twilight", "Lunar", "Ember",
	"Coral", "Frost", "Onyx", "Citrine", "Verdant", "Pearl", "Mirage",
]
const NAME_NOUN: Array[String] = [
	"Darter", "Glider", "Nibbler", "Shimmer", "Spike", "Wisp", "Crest",
	"Tang", "Sprite", "Slip", "Drake", "Veil", "Mote", "Lance",
]


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# One close path for the header ×, Escape and main: hide, then tell
# UiPanelManager (via main) so its modal bookkeeping and backdrop clear too —
# a bare `visible = false` left the manager thinking Adopt was still open.
func close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var main: Node = get_tree().current_scene if is_inside_tree() else null
	if main != null and main.has_method("on_modal_closed"):
		main.on_modal_closed( "adopt")


func toggle() -> void:
	visible = not visible
	if visible:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_regenerate()
	else:
		mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_ui() -> void:
	custom_minimum_size = Vector2(PanelTheme.PANEL_MIN_W, 0)
	PanelTheme.apply_modal_chrome(self)

	# Outer layout — title, subtitle, status, cards, footer.
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	add_child(outer)

	outer.add_child(PanelTheme.make_panel_header(tr("Adopt Fish"), close))
	outer.add_child(PanelTheme.make_subtitle(tr("Free · take home up to 2 of 3")))

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_SMALL))
	_status_label.add_theme_color_override("font_color", PanelTheme.ACCENT_GOOD)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(_status_label)

	outer.add_child(PanelTheme.make_rule())

	# Cards container — rebuilt on each open so each visit shows fresh stock.
	# Generous 10-px row gap so the bordered cards have visual room and
	# don't look like they're stacked on top of each other.
	_cards_container = VBoxContainer.new()
	_cards_container.add_theme_constant_override("separation", 10)
	var cards_scroll := ScrollContainer.new()
	cards_scroll.name = "Arrivals"
	cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cards_scroll.follow_focus = true
	_cards_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_scroll.add_child(_cards_container)
	outer.add_child(cards_scroll)

	# Footer: actions only — Reroll is the primary (Close is the header ×).
	var reroll := PanelTheme.make_primary_button("Reroll")
	reroll.pressed.connect(_regenerate)
	outer.add_child(PanelTheme.make_panel_footer(Callable(), reroll))


func _regenerate() -> void:
	_adopted = 0
	_options.clear()
	for i in 3:
		_options.append(_random_genome(i))
	_status_label.text = "0 / %d adopted" % MAX_ADOPTIONS
	_rebuild_cards()
	# Couch: land focus on first Adopt button when a pad is driving.
	PanelTheme.schedule_couch_focus(self, PackedStringArray(["ADOPT", "Reroll"]))


func _rebuild_cards() -> void:
	# Tear down old cards.
	for c in _cards_container.get_children():
		_cards_container.remove_child(c)
		c.queue_free()
	for i in _options.size():
		_cards_container.add_child(_make_card(i))


func _swatch(color: Color, width: float) -> Panel:
	var chip := Panel.new()
	chip.custom_minimum_size = Vector2(width, 64)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := PanelTheme.flat_box()
	fill.bg_color = color
	fill.set_corner_radius_all(PanelTheme.CORNER_CHIP)
	chip.add_theme_stylebox_override("panel", fill)
	return chip


func _make_card(idx: int) -> Control:
	var g: Dictionary = _options[idx]
	var frame := PanelTheme.panel_card()
	PanelTheme.bind_hud_arrival_card_states(frame)
	var body := PanelTheme.panel_card_body(frame)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", PanelTheme.SPACE_3)
	if body != null:
		body.add_child(hb)
	else:
		frame.add_child(hb)

	# Body, accent and tail swatches: the palette is what you choose a fish by.
	# A water tile with a 2-px swimmer here hid all three colours.
	hb.add_child(_swatch(g.get("base_color", Color.WHITE), 44.0))
	hb.add_child(_swatch(g.get("accent_color", Color.GRAY), 12.0))
	hb.add_child(_swatch(g.get("tail_color", g.get("accent_color", Color.GRAY)), 12.0))

	# Text block — name on top, trait line beneath with looser leading
	# (separation 4) so the description doesn't crowd the name.
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", PanelTheme.SPACE_1)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(vbox)
	var name_label := Label.new()
	name_label.text = String(g.get("_display_name", "fish"))
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PanelTheme.as_serif(name_label, PanelTheme.SIZE_ITEM)
	name_label.add_theme_color_override("font_color", PanelTheme.ACCENT_CARE)
	vbox.add_child(name_label)
	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", PanelTheme.SPACE_1)
	vbox.add_child(badge_row)
	var badge_info: Dictionary = _habitat_badge_info(g)
	badge_row.add_child(_make_badge_pill(String(badge_info["text"]), badge_info["color"] as Color))
	var desc := Label.new()
	desc.text = _describe(g)
	desc.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	desc.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var adopt := PanelTheme.make_primary_button(tr("ADOPT"))
	adopt.custom_minimum_size.x = 64
	adopt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	adopt.pressed.connect(_on_adopt.bind(idx))
	hb.add_child(adopt)
	return frame


const _DepthBandsScript = preload("res://scripts/fish_depth_bands.gd")

# Returns a compact stratum & temperament badge for scape-compatibility at a glance.
func _habitat_badge_info(g: Dictionary) -> Dictionary:
	var py: float = float(g.get("preferred_y", 3.5))
	var pattern: String = String(g.get("swim_pattern", "school"))
	var aggr: float = float(g.get("aggression", 0.15))
	var stratum: String = "Midwater"
	var band: Vector2 = _DepthBandsScript.band_for(g)
	if band.x >= 0.0:
		stratum = _DepthBandsScript.stratum_label(band.x)
	elif py >= 4.6:
		stratum = "Surface"
	elif py <= 2.5 or pattern in ["bottom", "perch", "sift", "graze"]:
		stratum = "Benthic"
	var role: String = "Peaceful"
	var tint: Color = Color(0.24, 0.50, 0.44, 0.34)
	if aggr >= 0.55:
		role = "Territorial"
		tint = Color(0.66, 0.34, 0.22, 0.38)
	elif aggr >= 0.35:
		role = "Feisty"
		tint = Color(0.62, 0.44, 0.20, 0.36)
	elif pattern in ["school", "shoal"]:
		role = "Shoaling"
		tint = Color(0.22, 0.46, 0.62, 0.36)
	elif stratum == "Benthic":
		role = "Bottom-dweller"
		tint = Color(0.38, 0.46, 0.28, 0.36)
	return {"text": "%s · %s" % [stratum, role], "color": tint}


func _make_badge_pill(text: String, bg: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var sb := PanelTheme.flat_box()
	sb.bg_color = bg
	sb.border_color = Color(bg.r + 0.25, bg.g + 0.25, bg.b + 0.25, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	pill.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	lbl.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	pill.add_child(lbl)
	return pill


# Returns a short trait line for the card body.
func _describe(g: Dictionary) -> String:
	var pattern: String = String(g.get("swim_pattern", "school")).replace("_", " ")
	var py: float = float(g.get("preferred_y", 3.5))
	var band: Vector2 = _DepthBandsScript.band_for(g)
	var layer: String = "midwater"
	if band.x >= 0.0:
		layer = _DepthBandsScript.stratum_label(band.x).to_lower()
	elif py >= 4.6:
		layer = "surface"
	elif py <= 2.5:
		layer = "benthic"
	var size_class: String
	var sz: float = float(g.get("adult_voxel_scale", 0.18))
	if sz < 0.14:
		size_class = "tiny"
	elif sz < 0.20:
		size_class = "small"
	elif sz < 0.25:
		size_class = "medium"
	else:
		size_class = "large"
	var tags: Array[String] = [pattern, layer, size_class]
	if g.get("has_barbels", false):
		tags.append("barbels")
	if g.get("armor_plates", false):
		tags.append("armored")
	if int(g.get("mouth_orientation", 0)) > 0:
		tags.append("sifter")
	elif int(g.get("mouth_orientation", 0)) < 0:
		tags.append("surface-feeder")
	return " · ".join(tags)


const FishGenomeGenerator = preload("res://scripts/fish_genome_generator.gd")

# Random genome builder — delegates to the shared FishGenomeGenerator so Adopt
# fish and Creature Creator pull from the same ReferenceForm-backed engine.
func _random_genome(slot_idx: int) -> Dictionary:
	return FishGenomeGenerator.random_genome("stranger_%d" % slot_idx)


func _on_adopt(idx: int) -> void:
	if _adopted >= MAX_ADOPTIONS:
		return
	if idx < 0 or idx >= _options.size():
		return
	if _world == null:
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree:
			var scene: Node = (ml as SceneTree).current_scene
			if scene != null:
				_world = scene.get_node_or_null("SubViewport/World")
	if _world == null or not _world.has_method("spawn_adopted_fish"):
		return
	_world.spawn_adopted_fish(_options[idx])
	_adopted += 1
	var card_frame: PanelContainer = _cards_container.get_child(idx) as PanelContainer
	if card_frame == null:
		return
	card_frame.modulate = Color(PanelTheme.DIM_FG, 0.55)
	var adopt_btn: Button = _find_adopt_button(card_frame)
	if adopt_btn != null:
		adopt_btn.disabled = true
		adopt_btn.text = tr("ADOPTED")
	_status_label.text = "%d / %d adopted" % [_adopted, MAX_ADOPTIONS]
	if _adopted >= MAX_ADOPTIONS:
		_status_label.text = "%d / %d adopted — all taken" % [_adopted, MAX_ADOPTIONS]
		for c in _cards_container.get_children():
			for sub in c.get_children():
				_disable_children(sub)


func _find_adopt_button(root: Node) -> Button:
	if root is Button and (root as Button).text == "ADOPT":
		return root as Button
	for child in root.get_children():
		var found: Button = _find_adopt_button(child)
		if found != null:
			return found
	return null


func _disable_children(node: Node) -> void:
	if node is Button and (node as Button).text == "ADOPT":
		(node as Button).disabled = true
	for c in node.get_children():
		_disable_children(c)
