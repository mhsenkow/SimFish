extends SceneTree

# Smoke test for the unified ReferenceForm-backed fish generator.
# Verifies that Adopt fish ("stranger_*") and Creature Creator ("custom_fish")
# genomes build via FishReferenceForm across all body_shape archetypes and
# silhouette templates within the 520-voxel budget.

const FishScript = preload("res://scripts/fish.gd")
const ReferenceForm = preload("res://scripts/fish_reference_form.gd")
const FishGenomeGenerator = preload("res://scripts/fish_genome_generator.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("fish_generator")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211

	var host := Node3D.new()
	get_root().add_child(host)

	# 1. All 7 body_shape archetypes build cleanly via ReferenceForm.
	for shape: String in FishGenomeGenerator.BODY_SHAPES:
		var g: Dictionary = FishGenomeGenerator.random_genome("custom_fish", rng)
		g["body_shape"] = shape
		g["form_template"] = ""
		var f: Node3D = FishScript.new()
		host.add_child(f)
		f.init_genome(g)
		t.check(f._cached_meshes.size() > 0, "archetype '%s' produced voxel meshes" % shape)
		t.check(f._cached_meshes.size() <= 520, "archetype '%s' within 520-voxel budget (%d)" % [shape, f._cached_meshes.size()])
		t.check(f._head_pivot != null and f._body_mid_pivot != null and f._tail_pivot != null,
			"archetype '%s' created ReferenceForm pivots" % shape)
		f.queue_free()

	# 2. Adopt fish ("stranger_*") with template & pure archetype both build cleanly.
	for i in 6:
		var g: Dictionary = FishGenomeGenerator.random_genome("stranger_%d" % i, rng)
		t.has_keys(g, ["species", "_display_name", "base_color", "accent_color", "tail_color", "body_shape", "swim_pattern", "pattern_type"],
			"stranger_%d has core genome keys" % i)
		var f: Node3D = FishScript.new()
		host.add_child(f)
		f.init_genome(g)
		t.check(f._cached_meshes.size() > 0 and f._cached_meshes.size() <= 520,
			"stranger_%d built via ReferenceForm (%d cells)" % [i, f._cached_meshes.size()])
		f.queue_free()

	# 3. Explicit ReferenceForm silhouette template works on custom_fish.
	var g_tmpl: Dictionary = FishGenomeGenerator.random_genome("custom_fish", rng)
	g_tmpl["form_template"] = "angelfish"
	g_tmpl["nuchal_hump"] = 0.6
	g_tmpl["ventral_feelers"] = true
	g_tmpl["eye_spot"] = true
	var f_tmpl: Node3D = FishScript.new()
	host.add_child(f_tmpl)
	f_tmpl.init_genome(g_tmpl)
	t.check(f_tmpl._cached_meshes.size() > 0 and f_tmpl._cached_meshes.size() <= 520,
		"custom_fish with angelfish template built cleanly (%d cells)" % f_tmpl._cached_meshes.size())
	f_tmpl.queue_free()

	# 4. Catalog species still resolve exact PROFILES entries.
	for sk: String in ["neon_tetra", "betta", "angelfish"]:
		t.check(ReferenceForm.PROFILES.has(sk), "catalog species '%s' present in PROFILES" % sk)

	host.queue_free()
	quit(t.finish())
