extends SceneTree

# Comprehensive QA gate for all ScenarioPicker templates:
#   1. Legibility & onboarding metadata (SCENARIO_META, stock badges, filters)
#   2. Starter 3D objects integrity, mesh spawn, and glass-bounds clearance
#   3. Stocking species validity & positive counts
#   4. Hero framing & preview asset presence

const Picker := preload("res://scripts/scenario_picker.gd")
const Cfg := preload("res://scripts/tank_config.gd")
const Ol := preload("res://scripts/onboarding_legibility.gd")
const ObjLib := preload("res://scripts/aquascape_object_library.gd")
const ObjMeshes := preload("res://scripts/aquascape_object_meshes.gd")
const FishRefForm := preload("res://scripts/fish_reference_form.gd")

const NON_FISH_KEYS: Array[String] = [
	"shrimp", "snail", "mystery_snail", "nerite_snail", "ramshorn_snail",
	"assassin_snail", "crab", "crayfish", "frog", "tadpole", "hydra", "polyp",
	"coral", "anemone", "clam", "mussel", "daphnia", "copepod", "amphipod",
	"detritus_worm", "scud", "seed_shrimp", "limpet", "bristle_worm", "reef_fish",
]


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_template_qa")
	var scenarios: Array = Picker.SCENARIOS
	t.check(scenarios.size() == 44, "all 44 scenario templates registered (%d)" % scenarios.size())

	var picker_probe := Picker.new()
	var fish_species_ok: Dictionary = {}
	for k in FishSpeciesData._FAMILY_BY_SPECIES.keys():
		fish_species_ok[String(k)] = true
	for k in FishRefForm.PROFILES.keys():
		fish_species_ok[String(k)] = true
	for k in NON_FISH_KEYS:
		fish_species_ok[k] = true

	var starter_obj_templates: int = 0

	for sc in scenarios:
		var sid: String = String(sc.get("id", ""))
		var cfg: Dictionary = sc.get("config", {})
		var preset_key: String = String(cfg.get("tank_preset", ""))

		# --- 1. Legibility & Picker Metadata -----------------------------
		t.check(not String(sc.get("name", "")).strip_edges().is_empty(), "%s has readable name" % sid)
		t.check(not String(sc.get("tagline", "")).strip_edges().is_empty(), "%s has tagline" % sid)
		t.check(String(sc.get("body", "")).length() >= 35, "%s has informative description" % sid)

		t.check(Ol.SCENARIO_META.has(sid), "%s has SCENARIO_META entry" % sid)
		if Ol.SCENARIO_META.has(sid):
			var meta: Dictionary = Ol.SCENARIO_META[sid]
			var tier: int = int(meta.get("tier", -1))
			t.check(tier in [0, 1, 2], "%s tier valid (%d)" % [sid, tier])
			t.check(not String(meta.get("tier_why", "")).strip_edges().is_empty(),
				"%s has non-empty tier_why" % sid)

		var matched_any_filter: bool = false
		for flt in Picker.TEMPLATE_FILTERS:
			if flt == "All":
				continue
			if picker_probe._scenario_matches_filter(sc, flt):
				matched_any_filter = true
				break
		t.check(matched_any_filter, "%s appears in at least one category filter" % sid)

		# --- 2. Stocking & Preset Integrity ------------------------------
		t.check(Cfg.TANK_PRESETS.has(preset_key), "%s preset '%s' exists" % [sid, preset_key])
		var preset: Dictionary = Cfg.TANK_PRESETS.get(preset_key, {})
		var stocking: Dictionary = preset.get("stocking", {})
		var badge: String = Picker._stock_badge_text(sc)
		if not bool(sc.get("is_wildcard", false)) and sid != "polyp_lab":
			t.check(not stocking.is_empty(), "%s has non-empty stocking" % sid)
			t.check(not badge.is_empty(), "%s shows stock summary badge" % sid)
		for sp_k in stocking.keys():
			var sp_s: String = String(sp_k)
			var cnt: int = int(stocking[sp_k])
			t.check(cnt > 0, "%s stocking '%s' count > 0 (%d)" % [sid, sp_s, cnt])
			t.check(fish_species_ok.has(sp_s) or sp_s.contains("tetra") or sp_s.contains("goldfish")
				or sp_s.contains("cory") or sp_s.contains("snail") or sp_s.contains("shrimp")
				or sp_s.contains("coral") or sp_s.contains("tang") or sp_s.contains("clown"),
				"%s stocking species '%s' recognized" % [sid, sp_s])

		# --- 3. Starter 3D Objects Integrity & Glass Clearance -----------
		var hw: float = float(cfg.get("tank_half_w", 6.0))
		var hd: float = float(cfg.get("tank_half_d", 4.0))
		var starters: Variant = preset.get("starter_objects", null)
		if starters is Array and not (starters as Array).is_empty():
			starter_obj_templates += 1
			t.check(preset.has("hardscape_style"),
				"%s defines explicit hardscape_style to match description" % sid)
			var is_reef_preset: bool = String(preset.get("hardscape_style", "")) == "live_rock"
			if is_reef_preset:
				t.equals(String(cfg.get("substrate_type", "")), "ocean_sand",
					"%s reef template uses ocean_sand" % sid)
			else:
				t.check(preset.has("plant_palette"),
					"%s defines explicit plant_palette to match description" % sid)
			for item_v in (starters as Array):
				t.check(item_v is Dictionary, "%s starter_object entry is Dictionary" % sid)
				if not (item_v is Dictionary):
					continue
				var item: Dictionary = item_v
				var oid: String = String(item.get("id", ""))
				var obj_def: Dictionary = ObjLib.get_object(oid)
				t.check(not obj_def.is_empty(), "%s starter object '%s' exists in library" % [sid, oid])
				var sc_f: float = float(item.get("scale", 1.0))
				t.in_range(sc_f, 0.5, 2.0, "%s starter object '%s' scale sane" % [sid, oid])
				var sink_f: float = float(item.get("sink", 0.0))
				t.in_range(sink_f, 0.0, 0.5, "%s starter object '%s' sink sane" % [sid, oid])
				var xz: Vector2 = item.get("xz", Vector2.ZERO)
				t.in_range(xz.x, -0.65, 0.65, "%s starter object '%s' norm X inside tank" % [sid, oid])
				t.in_range(xz.y, -0.65, 0.65, "%s starter object '%s' norm Z inside tank" % [sid, oid])
				var fp: Vector3 = ObjMeshes.footprint(oid) * sc_f
				t.check(fp.x < hw * 1.8 and fp.z < hd * 1.8,
					"%s starter object '%s' fits tank span" % [sid, oid])
				var mesh_node: Node3D = ObjMeshes.spawn(oid)
				t.check(mesh_node.get_child_count() >= 1, "%s starter object '%s' spawns mesh" % [sid, oid])
				mesh_node.free()

		# --- 4. Hero Cam & Preview Asset ---------------------------------
		var hcam: Variant = sc.get("hero_cam", null)
		t.check(hcam is Dictionary and (hcam as Dictionary).has("radius"),
			"%s defines hero_cam" % sid)
		var shot := "res://assets/template_previews/%s.png" % sid
		t.check(FileAccess.file_exists(shot), "%s preview screenshot exists" % sid)

	t.check(starter_obj_templates >= 20,
		"at least 20 templates portray signature starter 3D objects (%d)" % starter_obj_templates)

	# --- 5. 100% FishReferenceForm Species Coverage --------------------------
	var cfg_probe = Cfg.new()
	var sp_lib: Dictionary = Cfg.SPECIES_LIBRARY
	var missing_forms: PackedStringArray = PackedStringArray()
	for sp_key in sp_lib.keys():
		var sk: String = String(sp_key)
		if not FishRefForm.PROFILES.has(sk):
			missing_forms.append(sk)
	t.check(sp_lib.size() >= 100, "SPECIES_LIBRARY populated (%d species)" % sp_lib.size())
	# Every fish stocking key across all TANK_PRESETS must resolve in SPECIES_LIBRARY.
	var non_fish_keys: Array[String] = ["shrimp", "snail", "snails", "hydra", "crayfish", "crab", "mantis"]
	var bad_stock: PackedStringArray = PackedStringArray()
	for pid in Cfg.TANK_PRESETS.keys():
		var pr: Dictionary = Cfg.TANK_PRESETS[pid]
		var st: Dictionary = pr.get("stocking", {})
		for sk in st.keys():
			var k: String = String(sk)
			if k not in non_fish_keys and not sp_lib.has(k):
				bad_stock.append("%s:%s" % [String(pid), k])
	t.check(bad_stock.is_empty(), "all preset stocking keys resolve in SPECIES_LIBRARY: %s" % ", ".join(bad_stock))
	t.check(missing_forms.is_empty(),
		"all %d species have contoured FishReferenceForm profiles (missing: %s)" % [
			sp_lib.size(), ", ".join(missing_forms)])
	cfg_probe.free()

	# --- 6. Biotope Water Optics & Surface Extras Purity ---------------------
	var WorldAtm = preload("res://scripts/world_atmosphere.gd")
	t.check(WorldAtm.water_for_scenario("betta_blackwater") == "peat", "blackwater uses peat optics")
	t.check(WorldAtm.water_for_scenario("clownfish_tang_reef") == "lagoon", "reef uses lagoon optics")
	t.check(WorldAtm.water_for_scenario("shell_dweller_lake") == "crystal", "rift lake uses crystal optics")
	t.check(WorldAtm.water_for_scenario("flowerhorn_monolith") == "crystal", "monolith uses crystal optics")
	t.check(WorldAtm.water_for_scenario("glass_catfish_twilight") == "moonpool", "twilight uses moonpool optics")
	for clean_id in ["flowerhorn_monolith", "shell_dweller_lake", "fancy_goldfish_zen",
			"jelly_cylinder", "clownfish_tang_reef", "marimo_sphere_desk"]:
		var cp: Dictionary = Cfg.TANK_PRESETS.get(clean_id, {})
		t.check(cp.has("surface_extras"), "%s defines explicit surface_extras" % clean_id)

	# --- 7. Pass III: Taxonomic, Care, Anatomy Family & Depth-Band QA --------
	var DepthBands = preload("res://scripts/fish_depth_bands.gd")
	var valid_waters: Array[String] = ["freshwater", "saltwater", "brackish"]
	var missing_latin: PackedStringArray = PackedStringArray()
	var bad_water: PackedStringArray = PackedStringArray()
	var missing_care: PackedStringArray = PackedStringArray()
	var missing_family: PackedStringArray = PackedStringArray()
	var missing_band: PackedStringArray = PackedStringArray()
	for sp_k in sp_lib.keys():
		var sk: String = String(sp_k)
		var g: Dictionary = sp_lib[sp_k].get("genome", {})
		if String(g.get("latin_name", "")).strip_edges().is_empty():
			missing_latin.append(sk)
		var wt: String = String(g.get("water_type", ""))
		if wt not in valid_waters:
			bad_water.append("%s(%s)" % [sk, wt])
		if String(g.get("temp_c", "")).is_empty() or String(g.get("ph_range", "")).is_empty() \
				or String(g.get("diet", "")).is_empty() or String(g.get("origin", "")).is_empty():
			missing_care.append(sk)
		if not FishSpeciesData._FAMILY_BY_SPECIES.has(sk):
			missing_family.append(sk)
		var b: Vector2 = DepthBands.band_for(g)
		if b.x < 0.05 or b.x > 0.95:
			missing_band.append(sk)
	t.check(missing_latin.is_empty(),
		"all %d species carry binomial latin_name (missing: %s)" % [sp_lib.size(), ", ".join(missing_latin)])
	t.check(bad_water.is_empty(),
		"all %d species carry valid water_type (invalid: %s)" % [sp_lib.size(), ", ".join(bad_water)])
	t.check(missing_care.is_empty(),
		"all %d species carry temp_c, ph_range, diet & origin (missing: %s)" % [sp_lib.size(), ", ".join(missing_care)])
	t.check(missing_family.is_empty(),
		"all %d species mapped in FishSpeciesData._FAMILY_BY_SPECIES (missing: %s)" % [sp_lib.size(), ", ".join(missing_family)])
	t.check(missing_band.is_empty(),
		"all %d species have ecological depth bands in FishDepthBands (missing: %s)" % [sp_lib.size(), ", ".join(missing_band)])

	picker_probe.free()
	quit(t.finish())
