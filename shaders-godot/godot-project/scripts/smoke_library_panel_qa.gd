extends SceneTree
# F06 — Library panel search / stale selection / deep-link / Species catalog.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("library_panel_qa")
	var panel: Control = load("res://scripts/library_panel.gd").new()
	root.add_child(panel)
	await process_frame

	t.check(panel.has_method("select_species"), "select_species API present")
	t.check(panel.has_method("_entry_matches_search"), "search helper present")
	t.check(panel.has_method("_catalog_key_for_discovery"), "deep-link catalog fallback present")

	# Species tab includes Creator shrimp/snail presets (not fish-only).
	panel._scope = panel.Scope.SPECIES
	var species_rows: Array = panel._real_species_entries()
	var shrimp_n: int = 0
	var snail_n: int = 0
	var fish_n: int = 0
	for row in species_rows:
		if not (row is Dictionary):
			continue
		match String(row.get("organism_type", "")):
			"shrimp":
				shrimp_n += 1
			"snail":
				snail_n += 1
			"fish":
				fish_n += 1
	t.check(fish_n > 0, "Species tab has fish")
	t.check(shrimp_n >= 8, "Species tab has shrimp presets")
	t.check(snail_n >= 8, "Species tab has snail presets")

	# Search haystack includes latin / description / ecosystem triggers.
	panel._scope = panel.Scope.SPECIES
	panel._type_filter = panel.TypeFilter.ALL
	panel._search_query = "poecilia"
	var latin_hits: Array = panel._filter_entries(panel._current_scope_entries())
	t.check(latin_hits.size() > 0, "latin search finds guppy lineage")

	panel._search_query = "cherry"
	var shrimp_hits: Array = panel._filter_entries(panel._current_scope_entries())
	var cherry_ok: bool = false
	for row in shrimp_hits:
		if String(row.get("species_key", "")).contains("cherry"):
			cherry_ok = true
			break
	t.check(cherry_ok, "shrimp preset searchable by label")

	panel._scope = panel.Scope.ECOSYSTEM
	panel._search_query = "ammonia"
	var eco_hits: Array = panel._filter_entries(panel._current_scope_entries())
	t.check(eco_hits.size() > 0, "ecosystem search hits description/trigger")

	# Toggle early-return re-presses the active chip (ButtonGroup + sync).
	panel._type_filter = panel.TypeFilter.FISH
	panel._sync_type_filter_buttons()
	t.check(panel._filter_fish.button_pressed, "fish filter pressed after sync")
	panel._set_type_filter(panel.TypeFilter.FISH)
	t.check(panel._filter_fish.button_pressed, "re-clicking fish keeps pressed")

	# Deferred preview epoch: cleared selection invalidates queued load.
	panel._scope = panel.Scope.SPECIES
	panel._search_query = ""
	panel._preview_epoch = 7
	panel.call("_load_preview_creature", {"species": "guppy"}, "fish", 3)
	t.check(panel._preview_creature == null, "stale preview epoch is ignored")

	# Deep-link routing for catalog keys.
	panel._search_query = ""
	if panel._search_input != null:
		panel._search_input.text = ""
	panel.select_species("species:shrimp:cherry_shrimp", false)
	t.check(panel._scope == panel.Scope.SPECIES, "species: deep-link opens Species tab")
	t.check(panel._selected_key == "species:shrimp:cherry_shrimp"
			or panel._row_by_key.has("species:shrimp:cherry_shrimp"),
		"species deep-link selects shrimp row")

	panel.select_species("ecosystem:tubifex", false)
	t.check(panel._scope == panel.Scope.ECOSYSTEM, "ecosystem: deep-link opens Ecosystem tab")

	# Empty / ecosystem disable share+import.
	panel._select_entry({})
	t.check(panel._share_button.disabled, "empty selection disables share")
	t.check(panel._import_button.disabled, "empty selection disables import")

	var eco_entry: Dictionary = {}
	for e in panel._ecosystem_entries_with_live_counts():
		if String(e.get("species_key", "")) == "ecosystem:tubifex":
			eco_entry = e
			break
	t.check(not eco_entry.is_empty(), "tubifex ecosystem entry exists")
	if not eco_entry.is_empty():
		panel._select_ecosystem_entry(eco_entry)
		t.check(panel._share_button.disabled, "ecosystem disables share")
		t.check(panel._import_button.disabled, "ecosystem disables import")

	# Discovery → catalog fallback key mapping.
	t.check(panel._catalog_key_for_discovery("fish:guppy:guppy:aabb")
			== "species:fish:guppy", "fish discovery maps to catalog key")
	t.check(panel._catalog_key_for_discovery("shrimp:cherry_shrimp:x")
			== "species:shrimp:cherry_shrimp", "shrimp discovery maps to catalog key")

	panel.queue_free()
	await process_frame
	quit(t.finish())
