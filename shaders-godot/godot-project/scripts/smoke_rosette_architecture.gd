extends SceneTree

# PA-B03 / A37.1–3 / A03.1+3 — crypt/sword rosette crown gate.
# Category (species_id / growth_habit) forces basal crown + no stem skeleton;
# crypt runners are short and buried. Leaf_form alone no longer decides habit.

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")

const CRYPTO_IDS: Array[String] = [
	"crypt_wendtii_green",
	"crypt_wendtii_brown",
	"crypt_parva",
	"crypt_spiralis",
	"crypt_balansae",
	"crypt_flamingo",
]

const SWORD_IDS: Array[String] = [
	"amazon_sword",
	"echinodorus_ozelot",
]


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_rosette_architecture")
	var host := Node3D.new()
	host.name = "RosetteArchHost"
	root.add_child(host)

	_check_crypt_cohort(t, host)
	_check_sword_cohort(t, host)
	_check_stem_negative(t, host)
	_check_form_fallback(t, host)
	_check_buried_short_runner(t, host)
	_check_compressed_crown(t, host)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _library_genome(sid: String) -> Dictionary:
	for e in RealSpeciesLibrary.entries():
		if String(e.get("id", "")) != sid:
			continue
		var g: Dictionary = (e.get("genome", {}) as Dictionary).duplicate(true)
		g["species_id"] = sid
		g["common_name"] = String(e.get("common_name", ""))
		g["latin_name"] = String(e.get("latin_name", ""))
		g["category"] = String(e.get("category", ""))
		g["asymmetry_seed"] = 4242
		return g
	return {"species_id": sid, "asymmetry_seed": 4242}


func _make(host: Node3D, params: Dictionary, height: int = 1) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.water_surface_y = 50.0
	p.init(height, params)
	return p


func _check_crypt_cohort(t: TestSupport.Suite, host: Node3D) -> void:
	for sid in CRYPTO_IDS:
		var p: Plant = _make(host, _library_genome(sid), 4)
		t.check(p.is_rosette(), "%s is rosette" % sid)
		t.check(not p.uses_stem_skeleton(), "%s suppresses stem skeleton" % sid)
		t.equals(p.growth_habit, PlantGenome.HABIT_ROSETTE,
			"%s growth_habit is rosette" % sid)
		t.check(p._rosette_runner_form(), "%s uses short rhizome runners" % sid)
		t.check(p._stolon_is_buried(), "%s runners bury" % sid)
		t.equals(p.skeleton.node_count(), 0, "%s grows no skeleton nodes" % sid)
		p.free()


func _check_sword_cohort(t: TestSupport.Suite, host: Node3D) -> void:
	for sid in SWORD_IDS:
		var p: Plant = _make(host, _library_genome(sid), 4)
		t.check(p.is_rosette(), "%s is rosette" % sid)
		t.check(not p.uses_stem_skeleton(), "%s suppresses stem skeleton" % sid)
		t.equals(p.growth_habit, PlantGenome.HABIT_ROSETTE,
			"%s growth_habit is rosette" % sid)
		# Amazon sword keeps plantlets; ozelot uses runners.
		if p.has_plantlets:
			t.check(not p._rosette_runner_form(),
				"%s plantlets win over rhizome runners" % sid)
		else:
			t.check(p._rosette_runner_form(), "%s spreads by runners" % sid)
		p.free()


func _check_stem_negative(t: TestSupport.Suite, host: Node3D) -> void:
	# Lance stem weed without crypt/sword category stays on the skeleton.
	var p: Plant = _make(host, {
		"leaf_form": "lance",
		"species_id": "rotala_rotundifolia",
		"whorled_leaves": true,
		"asymmetry_seed": 7,
	}, 3)
	t.check(not p.is_rosette(), "stem lance is not a rosette")
	t.check(p.uses_stem_skeleton(), "stem lance uses skeleton")
	p.free()


func _check_form_fallback(t: TestSupport.Suite, host: Node3D) -> void:
	# Legacy paddle without species still resolves rosette via form / habit.
	var p: Plant = _make(host, {"leaf_form": "paddle", "asymmetry_seed": 9}, 2)
	t.check(p.is_rosette(), "paddle form fallback is rosette")
	t.check(not p.uses_stem_skeleton(), "paddle form has no stem skeleton")
	p.free()


func _check_buried_short_runner(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make(host, _library_genome("crypt_wendtii_green"), 8)
	p._begin_runner()
	t.check(p._runner_active, "crypt runner arms")
	t.check(p._runner_origin.y <= 0.0,
		"crypt runner origin buried (y=%.3f)" % p._runner_origin.y)
	t.check(p._runner_target.y <= 0.0,
		"crypt runner target buried (y=%.3f)" % p._runner_target.y)
	var horiz: float = Vector2(p._runner_target.x, p._runner_target.z).length()
	var max_short: float = Plant.RUNNER_DISTANCE_MAX * 0.55 + 0.05
	t.check(horiz <= max_short,
		"crypt runner is short (%.3f ≤ %.3f)" % [horiz, max_short])
	p.free()


func _check_compressed_crown(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make(host, _library_genome("crypt_wendtii_brown"), 1)
	for _i in 7:
		p._grow_one()
	t.check(is_equal_approx(p._internode_extension_y, 0.0),
		"rosette keeps zero internode extension (got %.4f)" % p._internode_extension_y)
	t.equals(p.skeleton.node_count(), 0, "grown crypt still has no skeleton")
	# Crown leaves park near the basal origin, not stacked up a stem.
	var crown: Vector3 = p._rosette_crown_pos()
	t.check(crown.y < Plant.VOXEL_SIZE * 1.5,
		"crown stays basal (y=%.3f)" % crown.y)
	p.free()
