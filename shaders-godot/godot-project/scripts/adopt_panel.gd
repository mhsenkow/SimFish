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
# Per-slot lock so the same arrival cannot burn two quotas (double-submit).
var _taken: Dictionary = {}
const MAX_ADOPTIONS: int = 2

# Reference to the world for spawning. Resolved lazily.
var _world: Node3D = null

var _cards_container: VBoxContainer = null
var _status_label: Label = null
var _filter_row: HBoxContainer = null
var _empty_box: VBoxContainer = null
var _stratum_filter: String = "all"
var _confirm_open: bool = false

const FILTER_ALL := "all"
const FILTER_SURFACE := "surface"
const FILTER_MID := "midwater"
const FILTER_BENTHIC := "benthic"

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
	_confirm_open = false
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
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_status_label)

	outer.add_child(PanelTheme.make_rule())

	_filter_row = HBoxContainer.new()
	_filter_row.add_theme_constant_override("separation", PanelTheme.SPACE_1)
	_filter_row.name = "StratumFilter"
	outer.add_child(_filter_row)
	_build_filter_chips()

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

	_empty_box = VBoxContainer.new()
	_empty_box.visible = false
	_empty_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_empty_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_box.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	var sketch := EmptyStateSketch.new()
	_empty_box.add_child(sketch)
	var empty_lbl := Label.new()
	empty_lbl.name = "EmptyFilterLabel"
	empty_lbl.text = tr("No arrivals match this filter. Try All or Reroll.")
	empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_lbl.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	empty_lbl.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	_empty_box.add_child(empty_lbl)
	outer.add_child(_empty_box)

	# Footer: actions only — Reroll is the primary (Close is the header ×).
	var reroll := PanelTheme.make_primary_button(tr("Reroll"))
	reroll.name = "Reroll"
	reroll.pressed.connect(_regenerate)
	outer.add_child(PanelTheme.make_panel_footer(Callable(), reroll))


func _build_filter_chips() -> void:
	for c in _filter_row.get_children():
		_filter_row.remove_child(c)
		c.queue_free()
	var group := ButtonGroup.new()
	var specs: Array = [
		[FILTER_ALL, tr("All")],
		[FILTER_SURFACE, tr("Surface")],
		[FILTER_MID, tr("Midwater")],
		[FILTER_BENTHIC, tr("Benthic")],
	]
	for spec in specs:
		var id: String = String(spec[0])
		var chip := PanelTheme.make_chip_button(String(spec[1]))
		chip.toggle_mode = true
		chip.button_group = group
		chip.button_pressed = (id == _stratum_filter)
		chip.set_meta("stratum_filter", id)
		chip.pressed.connect(_on_filter_pressed.bind(id))
		_filter_row.add_child(chip)


func _on_filter_pressed(id: String) -> void:
	# ButtonGroup can fire pressed on the already-active chip; keep selection.
	if id == _stratum_filter:
		_sync_filter_chip_pressed()
		return
	_stratum_filter = id
	_sync_filter_chip_pressed()
	_rebuild_cards()
	_refocus_after_change()


func _sync_filter_chip_pressed() -> void:
	for c in _filter_row.get_children():
		if c is BaseButton and c.has_meta("stratum_filter"):
			(c as BaseButton).button_pressed = String(c.get_meta("stratum_filter")) == _stratum_filter


func _regenerate() -> void:
	_adopted = 0
	_taken.clear()
	_confirm_open = false
	_options.clear()
	for i in 3:
		_options.append(_random_genome(i))
	_set_status_ok("%d / %d adopted" % [_adopted, MAX_ADOPTIONS])
	_rebuild_cards()
	# Couch: land focus on first Adopt button when a pad is driving.
	_refocus_after_change()


func _rebuild_cards() -> void:
	# Tear down old cards.
	for c in _cards_container.get_children():
		_cards_container.remove_child(c)
		c.queue_free()
	var shown: int = 0
	for i in _options.size():
		if not _passes_filter(_options[i]):
			continue
		_cards_container.add_child(_make_card(i))
		shown += 1
	var empty: bool = shown == 0
	_cards_container.visible = not empty
	if _empty_box != null:
		_empty_box.visible = empty
	# After a filter wipe, keep Reroll as the escape hatch; status explains it.
	if empty and _stratum_filter != FILTER_ALL:
		_set_status_warn(tr("No arrivals match this filter. Try All or Reroll."))
	elif _adopted >= MAX_ADOPTIONS:
		_set_status_ok("%d / %d adopted — all taken" % [_adopted, MAX_ADOPTIONS])
	elif _status_label != null and _status_label.get_meta("is_error", false):
		pass
	else:
		_set_status_ok("%d / %d adopted" % [_adopted, MAX_ADOPTIONS])


func _passes_filter(g: Dictionary) -> bool:
	if _stratum_filter == FILTER_ALL:
		return true
	var stratum: String = String(_habitat_badge_info(g).get("stratum", "Midwater")).to_lower()
	match _stratum_filter:
		FILTER_SURFACE:
			return stratum == "surface"
		FILTER_MID:
			return stratum == "midwater"
		FILTER_BENTHIC:
			return stratum == "benthic"
	return true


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
	frame.set_meta("adopt_idx", idx)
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
	var sex_i: int = int(g.get("sex", 0))
	var sex_lbl: String = tr("Female") if sex_i == 1 else tr("Male")
	badge_row.add_child(_make_badge_pill(sex_lbl, Color(PanelTheme.ACCENT_INFO, 0.36)))
	var compat: String = _compat_hint(g)
	if not compat.is_empty():
		badge_row.add_child(_make_badge_pill(compat, Color(PanelTheme.ACCENT_CARE, 0.40)))
	var desc := Label.new()
	desc.text = _describe(g)
	desc.add_theme_font_size_override("font_size", PanelTheme.scaled_size(PanelTheme.SIZE_CAPTION))
	desc.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var adopt := PanelTheme.make_primary_button(tr("ADOPT"))
	adopt.name = "AdoptCta"
	adopt.set_meta("adopt_cta", true)
	adopt.set_meta("adopt_idx", idx)
	adopt.custom_minimum_size.x = 64
	adopt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if bool(_taken.get(idx, false)) or _adopted >= MAX_ADOPTIONS:
		adopt.disabled = true
		if bool(_taken.get(idx, false)):
			adopt.text = tr("ADOPTED")
			frame.modulate = Color(PanelTheme.DIM_FG, 0.55)
	else:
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
	var tint: Color = Color(PanelTheme.ACCENT_GOOD, 0.34)
	if aggr >= 0.55:
		role = "Territorial"
		tint = Color(PanelTheme.ACCENT_DANGER, 0.38)
	elif aggr >= 0.35:
		role = "Feisty"
		tint = Color(PanelTheme.ACCENT_CARE, 0.36)
	elif pattern in ["school", "shoal"]:
		role = "Shoaling"
		tint = Color(PanelTheme.ACCENT_INFO, 0.36)
	elif stratum == "Benthic":
		role = "Bottom-dweller"
		tint = Color(PanelTheme.ACCENT_GOOD.darkened(0.35), 0.36)
	return {
		"text": "%s · %s" % [stratum, role],
		"color": tint,
		"stratum": stratum,
		"role": role,
	}


func _make_badge_pill(text: String, bg: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var sb := PanelTheme.flat_box()
	sb.bg_color = bg
	sb.border_color = Color(bg.r + 0.25, bg.g + 0.25, bg.b + 0.25, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(PanelTheme.CORNER_CHIP)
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
# Enrich with sex + aggression so badges / breeding cues are real, not dead paths.
func _random_genome(slot_idx: int) -> Dictionary:
	var g: Dictionary = FishGenomeGenerator.random_genome("stranger_%d" % slot_idx)
	g["sex"] = randi() % 2
	var roll: float = randf()
	if roll < 0.08:
		g["aggression"] = randf_range(0.55, 0.85)
	elif roll < 0.22:
		g["aggression"] = randf_range(0.35, 0.54)
	else:
		g["aggression"] = randf_range(0.05, 0.34)
	return g


func _resolve_world() -> Node3D:
	if _world != null and is_instance_valid(_world):
		return _world
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var scene: Node = (ml as SceneTree).current_scene
		if scene != null:
			_world = scene.get_node_or_null("SubViewport/World") as Node3D
			if _world == null:
				var found: Node = scene.find_child("World", true, false)
				if found is Node3D:
					_world = found as Node3D
	return _world


# Soft stocking / temperament warning shown on the card and in the confirm copy.
func _compat_hint(g: Dictionary) -> String:
	var world: Node3D = _resolve_world()
	var ratio: float = 0.0
	if world != null:
		var sim: Variant = world.get("sim")
		if sim != null and sim.has_method("fish_stocking_ratio"):
			ratio = float(sim.fish_stocking_ratio())
	var aggr: float = float(g.get("aggression", 0.15))
	if ratio > 1.05:
		return tr("Tank crowded")
	if aggr >= 0.55 and ratio > 0.55:
		return tr("May spar")
	if aggr >= 0.55:
		return tr("Territorial")
	if aggr >= 0.35 and ratio > 0.85:
		return tr("Busy tank")
	return ""


func _on_adopt(idx: int) -> void:
	if _confirm_open:
		return
	if bool(_taken.get(idx, false)):
		return
	if _adopted >= MAX_ADOPTIONS:
		return
	if idx < 0 or idx >= _options.size():
		return
	var btn: Button = _find_adopt_cta(idx)
	# Immediate soft-lock so a double-press cannot open two confirms / spawn twice.
	if btn != null:
		btn.disabled = true
	_confirm_open = true
	var g: Dictionary = _options[idx]
	var fish_name: String = String(g.get("_display_name", "fish"))
	var msg: String = tr("Take home %s?") % fish_name
	var hint: String = _compat_hint(g)
	if not hint.is_empty():
		msg += "\n" + hint
	var dlg := ConfirmationDialog.new()
	dlg.title = tr("Adopt Fish")
	dlg.dialog_text = msg
	dlg.ok_button_text = tr("ADOPT")
	dlg.cancel_button_text = tr("Cancel")
	add_child(dlg)
	var done: Array = [false]
	var finish := func(ok: bool) -> void:
		if bool(done[0]):
			return
		done[0] = true
		_confirm_open = false
		if ok:
			_commit_adopt(idx)
		elif btn != null and is_instance_valid(btn) and not bool(_taken.get(idx, false)):
			btn.disabled = false
			btn.text = tr("ADOPT")
			_refocus_after_change()
		if is_instance_valid(dlg):
			dlg.queue_free()
	dlg.confirmed.connect(func() -> void: finish.call(true))
	dlg.canceled.connect(func() -> void: finish.call(false))
	dlg.close_requested.connect(func() -> void: finish.call(false))
	dlg.popup_centered()


func _commit_adopt(idx: int) -> void:
	if bool(_taken.get(idx, false)):
		return
	if _adopted >= MAX_ADOPTIONS:
		return
	if idx < 0 or idx >= _options.size():
		return
	# Lock the slot before spawn so any re-entry is a no-op.
	_taken[idx] = true
	var world: Node3D = _resolve_world()
	if world == null or not world.has_method("spawn_adopted_fish"):
		_taken.erase(idx)
		_set_status_err(tr("Cannot spawn: world not available."))
		var retry: Button = _find_adopt_cta(idx)
		if retry != null:
			retry.disabled = false
			retry.text = tr("ADOPT")
		_refocus_after_change()
		return
	world.spawn_adopted_fish(_options[idx])
	_adopted += 1
	var card_frame: PanelContainer = _find_card_frame(idx)
	if card_frame != null:
		card_frame.modulate = Color(PanelTheme.DIM_FG, 0.55)
	var adopt_btn: Button = _find_adopt_cta(idx)
	if adopt_btn != null:
		adopt_btn.disabled = true
		adopt_btn.text = tr("ADOPTED")
	_set_status_ok("%d / %d adopted" % [_adopted, MAX_ADOPTIONS])
	if _adopted >= MAX_ADOPTIONS:
		_set_status_ok("%d / %d adopted — all taken" % [_adopted, MAX_ADOPTIONS])
		_disable_remaining_adopt_ctas()
	_refocus_after_change()


func _find_card_frame(idx: int) -> PanelContainer:
	for c in _cards_container.get_children():
		if c is PanelContainer and int(c.get_meta("adopt_idx", -1)) == idx:
			return c as PanelContainer
	return null


func _find_adopt_cta(idx: int) -> Button:
	var frame: PanelContainer = _find_card_frame(idx)
	if frame == null:
		return null
	return _find_adopt_button(frame)


func _find_adopt_button(root: Node) -> Button:
	# Prefer meta (locale-proof); also match tr("ADOPT") so localized CTAs
	# disable correctly when meta is absent (QA P1 — never English-literal only).
	var adopt_label := tr("ADOPT")
	if root is Button:
		var b := root as Button
		if bool(b.get_meta("adopt_cta", false)) or b.text == adopt_label:
			return b
	for child in root.get_children():
		var found: Button = _find_adopt_button(child)
		if found != null:
			return found
	return null


func _disable_remaining_adopt_ctas() -> void:
	for c in _cards_container.get_children():
		var btn: Button = _find_adopt_button(c)
		if btn != null and not bool(_taken.get(int(btn.get_meta("adopt_idx", -1)), false)):
			btn.disabled = true


func _refocus_after_change() -> void:
	# Prefer an enabled Adopt CTA (meta-backed), then Reroll — works localized.
	var prefer := PackedStringArray([tr("ADOPT"), tr("Reroll"), "Reroll", "ADOPT"])
	PanelTheme.schedule_couch_focus(self, prefer)


func _set_status_ok(text: String) -> void:
	if _status_label == null:
		return
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", PanelTheme.ACCENT_GOOD)
	_status_label.set_meta("is_error", false)


func _set_status_warn(text: String) -> void:
	if _status_label == null:
		return
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", PanelTheme.ACCENT_CARE)
	_status_label.set_meta("is_error", false)


func _set_status_err(text: String) -> void:
	if _status_label == null:
		return
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", PanelTheme.ACCENT_DANGER)
	_status_label.set_meta("is_error", true)
