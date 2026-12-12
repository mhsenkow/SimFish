extends SceneTree

# Library HIGH regressions from UI-QA 06:
# 1) search haystack covers latin / ids / descriptions
# 2) deferred preview epoch rejects stale loads
# 3) scope/type/view toggles stay visually pressed when re-clicked
# 4) Species tab wires Creator shrimp/snail presets (catalog completeness)

# Mirrors library_panel.gd enums (script has no class_name).
const SCOPE_ECOSYSTEM := 2
const SCOPE_SPECIES := 3
const TYPE_FISH := 1
const VIEW_TREE := 1


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("library_panel_search")

	var panel: Control = load("res://scripts/library_panel.gd").new()
	root.add_child(panel)
	await process_frame

	# --- Search haystack ---
	var fish_rows: Array = panel._fish_species_entries()
	t.check(fish_rows.size() > 0, "fish catalog rows exist")
	var poecilia_hits: int = 0
	for row_v in fish_rows:
		if row_v is Dictionary and panel._entry_matches_search(row_v, "poecilia"):
			poecilia_hits += 1
	t.check(poecilia_hits >= 1, "search matches latin Poecilia")

	var guppy_id_hits: int = 0
	for row_v2 in fish_rows:
		if row_v2 is Dictionary and panel._entry_matches_search(row_v2, "guppy"):
			guppy_id_hits += 1
	t.check(guppy_id_hits >= 1, "search matches species id guppy")

	panel._scope = SCOPE_ECOSYSTEM
	var eco: Array = panel._ecosystem_entries_with_live_counts()
	var ammonia_hits: int = 0
	for e_v in eco:
		if e_v is Dictionary and panel._entry_matches_search(e_v, "ammonia"):
			ammonia_hits += 1
	t.check(ammonia_hits >= 1, "ecosystem search matches description ammonia")

	panel._scope = SCOPE_SPECIES
	var species_rows: Array = panel._real_species_entries()
	var latin_plant_hits: int = 0
	for p_v in species_rows:
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v
		if String(p.get("organism_type", "")) != "plant":
			continue
		if panel._entry_matches_search(p, "anubias") or panel._entry_matches_search(p, "barteri"):
			latin_plant_hits += 1
	t.check(latin_plant_hits >= 1, "species search matches plant latin/common")

	# --- Catalog wiring (shrimp/snails present; aquascape objects intentionally out) ---
	var shrimp_n: int = 0
	var snail_n: int = 0
	for r_v in species_rows:
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v
		match String(r.get("organism_type", "")):
			"shrimp":
				shrimp_n += 1
			"snail":
				snail_n += 1
	t.check(shrimp_n >= 10, "Species tab includes Creator shrimp presets")
	t.check(snail_n >= 8, "Species tab includes Creator snail presets")

	# --- Toggle visual stickiness ---
	panel._set_type_filter(TYPE_FISH)
	t.check(panel._filter_fish.button_pressed, "Fish filter pressed after set")
	panel._filter_fish.button_pressed = false
	panel._set_type_filter(TYPE_FISH)
	t.check(panel._filter_fish.button_pressed, "re-click Fish restores pressed chrome")
	t.check(panel._type_filter == TYPE_FISH, "type filter state sticks")

	panel._set_scope(SCOPE_SPECIES)
	panel._tab_species.button_pressed = false
	panel._set_scope(SCOPE_SPECIES)
	t.check(panel._tab_species.button_pressed, "re-click Species tab restores pressed chrome")

	panel._set_view_mode(VIEW_TREE)
	panel._view_tree_btn.button_pressed = false
	panel._set_view_mode(VIEW_TREE)
	t.check(panel._view_tree_btn.button_pressed, "re-click Tree restores pressed chrome")
	t.check(not panel._view_list_btn.button_pressed, "List stays unpressed in Tree mode")

	# --- Deferred preview epoch ---
	var epoch_before: int = panel._preview_epoch
	panel._select_entry({})
	t.check(panel._preview_epoch == epoch_before + 1, "clear selection bumps preview epoch")
	var stale_epoch: int = panel._preview_epoch
	panel._preview_epoch += 1
	var dummy: Dictionary = {"species": "guppy", "organism_type": "fish",
		"base_color": Color.RED, "accent_color": Color.BLUE}
	panel.visible = true
	panel._load_preview_creature(dummy, "fish", stale_epoch)
	t.check(panel._preview_creature == null, "stale deferred preview is ignored")

	panel.queue_free()
	quit(t.finish())
