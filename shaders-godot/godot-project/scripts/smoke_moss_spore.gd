extends SceneTree

# PA-D05 / A20 I20.c / A41 I41.5 — moss fragment densify + spore mist
# hardscape settle (#406/#358/#651). After PA-B09 + PA-D01.

const PlantScript := preload("res://scripts/plant.gd")
const SeedMoteDynamics := preload("res://scripts/seed_mote_dynamics.gd")
const PlantFragmentScript := preload("res://scripts/plant_fragment.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_moss_spore")
	var host := Node3D.new()
	host.name = "MossSporeHost"
	root.add_child(host)

	_check_spore_dynamics(t)
	_check_moss_plant_gates(t, host)
	_check_moss_trim_densify(t, host)
	_check_fragment_hardscape(t, host)
	_check_spore_lodge_refuse(t, host)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _check_spore_dynamics(t: TestSupport.Suite) -> void:
	var spore: Dictionary = SeedMoteDynamics.make_spore_state(
		Vector3(0.0, 2.0, 0.0),
		{"species_id": "java_moss", "repro_mode": PlantGenome.REPRO_SPORE},
		6.0, 0.16)
	t.check(bool(spore.get("prefer_hardscape", false)),
		"spore state prefers hardscape")
	t.check(bool(spore.get("spore_mist", false)), "spore_mist flag set")
	var seed_mote: Dictionary = SeedMoteDynamics.make_state(
		Vector3(0.0, 2.0, 0.0), {"species_id": "rotala"}, {}, 6.0)
	t.check(not bool(seed_mote.get("prefer_hardscape", false)),
		"ordinary seed does not prefer hardscape")

	# Spore rides flow farther / sinks slower than a seed under same inputs.
	var spore_pos := SeedMoteDynamics.make_spore_state(
		Vector3(0.0, 2.0, 0.0), {"species_id": "java_moss"}, 8.0)
	var seed_pos := SeedMoteDynamics.make_state(
		Vector3(0.0, 2.0, 0.0), {"species_id": "rotala"}, {}, 8.0)
	var clamp_xz := func(x: float, z: float) -> Vector2:
		return Vector2(clampf(x, -2.0, 2.0), clampf(z, -2.0, 2.0))
	for _i in 12:
		SeedMoteDynamics.integrate(
			spore_pos, 0.1, Vector3(0.6, 0.0, 0.0), 0.1, 3.0, clamp_xz)
		SeedMoteDynamics.integrate(
			seed_pos, 0.1, Vector3(0.6, 0.0, 0.0), 0.1, 3.0, clamp_xz)
	t.check(spore_pos.position.x > seed_pos.position.x + 0.02,
		"spore mist rides flow harder than seed (%.3f vs %.3f)"
		% [spore_pos.position.x, seed_pos.position.x])
	t.check(spore_pos.position.y > seed_pos.position.y + 0.02,
		"spore mist sinks slower than seed (%.3f vs %.3f)"
		% [spore_pos.position.y, seed_pos.position.y])


func _make_moss(host: Node3D) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.init(3, {
		"species_id": "java_moss",
		"leaf_form": "java_moss",
		"is_epiphyte": true,
		"category": "moss",
		"max_height": 4,
		"asymmetry_seed": 17,
	})
	return p


func _check_moss_plant_gates(t: TestSupport.Suite, host: Node3D) -> void:
	var moss: Plant = _make_moss(host)
	t.check(moss.is_moss_architecture(), "java_moss architecture")
	t.check(moss._is_spore_reproducer(), "moss is spore reproducer")
	t.check(not moss.uses_flowering, "moss never flowers")
	t.equals(String(moss.repro_mode), PlantGenome.REPRO_SPORE, "moss repro_mode spore")

	moss.plant_age_s = 10.0
	moss.current_height = 2
	moss.health = 1.0
	t.check(not moss.can_sporulate(), "young short moss cannot sporulate")

	moss.plant_age_s = Plant.SPORE_MIST_MIN_AGE_S + 1.0
	moss.current_height = moss.max_height
	t.check(moss.can_sporulate(), "mature moss can sporulate")

	var cfg: Dictionary = moss.get_spore_config()
	t.equals(String(cfg.get("repro_mode", "")), PlantGenome.REPRO_SPORE,
		"spore config repro_mode")
	t.check(bool(cfg.get("is_epiphyte", false)), "spore config is_epiphyte")
	t.check(bool(cfg.get("from_spore_mist", false)), "spore config from_spore_mist")
	t.check(not bool(cfg.get("from_seed_bank", false)),
		"spore config is not seed-bank")
	t.equals(String(cfg.get("architecture_class", "")), PlantGenome.ARCH_MOSS,
		"spore config keeps moss architecture")

	# Fern with sori also fertile for shared mist rail.
	var fern: Plant = PlantScript.new()
	host.add_child(fern)
	fern.init(4, {
		"species_id": "java_fern",
		"leaf_form": "lobed",
		"is_epiphyte": true,
		"has_plantlets": true,
		"max_height": 8,
		"asymmetry_seed": 3,
	})
	t.check(fern._is_spore_reproducer(), "fern is spore reproducer")
	t.check(not fern.can_sporulate(), "fern without sori cannot sporulate")
	fern._leaf_states.append({"fern_sori": true, "age_s": 60.0})
	fern.health = 1.0
	t.check(fern.can_sporulate(), "fern with sori can sporulate")
	moss.free()
	fern.free()


func _check_moss_trim_densify(t: TestSupport.Suite, host: Node3D) -> void:
	var moss: Plant = _make_moss(host)
	moss._trigger_trim_recoil()
	t.check(is_equal_approx(moss._trim_regrowth_boost, Plant.MOSS_TRIM_DENSIFY_BOOST),
		"moss trim densify boost (got %.2f)" % moss._trim_regrowth_boost)
	t.check(moss._trim_recoil_t >= 1.5, "moss trim recoil elongated")

	# Stem control — ordinary recoil stays at the base boost.
	var stem: Plant = PlantScript.new()
	host.add_child(stem)
	stem.init(3, {
		"species_id": "rotala_rotundifolia",
		"leaf_form": "lance",
		"whorled_leaves": true,
		"max_height": 10,
		"asymmetry_seed": 9,
	})
	stem._trigger_trim_recoil()
	t.check(is_equal_approx(stem._trim_regrowth_boost, 1.85),
		"stem trim boost stays 1.85 (got %.2f)" % stem._trim_regrowth_boost)

	var cut: Dictionary = PlantGenome.from_plant(moss)
	var frag_cfg: Dictionary = moss.get_cutting_fragment_config()
	t.equals(String(frag_cfg.get("architecture_class", "")), PlantGenome.ARCH_MOSS,
		"cutting config keeps moss architecture")
	t.check(bool(frag_cfg.get("is_epiphyte", false)),
		"moss cutting stays epiphyte")
	t.equals(String(frag_cfg.get("repro_mode", "")), PlantGenome.REPRO_FRAGMENT,
		"moss cutting is clonal fragment")
	t.check(String(cut.get("repro_mode", "")) == PlantGenome.REPRO_SPORE,
		"parent moss remains spore primary")
	moss.free()
	stem.free()


func _check_fragment_hardscape(t: TestSupport.Suite, host: Node3D) -> void:
	var frag: PlantFragment = PlantFragmentScript.new()
	host.add_child(frag)
	frag.init(Vector3(0.5, 1.0, 0.0), {
		"species_id": "java_moss",
		"architecture_class": PlantGenome.ARCH_MOSS,
		"is_epiphyte": true,
		"category": "moss",
		"repro_mode": PlantGenome.REPRO_FRAGMENT,
	}, [], 3, Vector3.ZERO)
	t.check(frag._is_moss_hardscape_fragment(),
		"moss fragment classified for hardscape re-grip")

	var stem_frag: PlantFragment = PlantFragmentScript.new()
	host.add_child(stem_frag)
	stem_frag.init(Vector3(0.0, 1.0, 0.0), {
		"species_id": "rotala_rotundifolia",
		"leaf_form": "lance",
		"repro_mode": PlantGenome.REPRO_FRAGMENT,
	}, [], 3, Vector3.ZERO)
	t.check(not stem_frag._is_moss_hardscape_fragment(),
		"stem fragment is not moss hardscape class")
	frag.free()
	stem_frag.free()


func _check_spore_lodge_refuse(t: TestSupport.Suite, host: Node3D) -> void:
	# Bare-sand refuse without a hardscape anchor (#662).
	var world := _StubSporeWorld.new()
	host.add_child(world)
	t.check(not world._lodge_settled_spore(Vector3(1, 0.5, 1), {
		"species_id": "java_moss",
		"repro_mode": PlantGenome.REPRO_SPORE,
		"is_epiphyte": true,
	}), "spore refuses bare substrate with no hardscape")
	t.equals(world.spawn_count, 0, "no seedling when refuse")

	world.anchor = Vector3(0.8, 1.2, 0.4)
	t.check(world._lodge_settled_spore(Vector3(1, 0.5, 1), {
		"species_id": "java_moss",
		"repro_mode": PlantGenome.REPRO_SPORE,
		"is_epiphyte": true,
		"architecture_class": PlantGenome.ARCH_MOSS,
	}), "spore lodges when hardscape present")
	t.equals(world.spawn_count, 1, "one seedling on hardscape lodge")
	t.check(bool(world.last_cfg.get("is_epiphyte", false)),
		"lodged spore stays epiphyte")
	t.equals(String(world.last_cfg.get("repro_mode", "")), PlantGenome.REPRO_SPORE,
		"lodged spore keeps REPRO_SPORE")
	world.free()


# Minimal stand-in for world._lodge_settled_spore geography without a full World.
class _StubSporeWorld extends Node3D:
	var anchor: Vector3 = Vector3.ZERO
	var spawn_count: int = 0
	var last_cfg: Dictionary = {}

	func plants_at_capacity() -> bool:
		return false

	func _find_nearest_hardscape_anchor(_near: Vector3,
			_max_distance: float = 3.0) -> Vector3:
		return anchor

	func spawn_seedling(_pos: Vector3, _ramp: Array, _generation: int,
			seed_config: Dictionary) -> Node:
		spawn_count += 1
		last_cfg = seed_config.duplicate(true)
		return Node.new()

	func _lodge_settled_spore(world_pos: Vector3, genome: Dictionary) -> bool:
		if plants_at_capacity():
			return false
		var a: Vector3 = _find_nearest_hardscape_anchor(world_pos, 3.2)
		if a == Vector3.ZERO:
			return false
		var cfg: Dictionary = genome.duplicate(true)
		cfg["is_epiphyte"] = true
		cfg["repro_mode"] = PlantGenome.REPRO_SPORE
		cfg["from_spore_mist"] = true
		cfg["autonomous_spread"] = true
		cfg["from_seed_bank"] = false
		return spawn_seedling(a, [], int(cfg.get("generation", 1)), cfg) != null
