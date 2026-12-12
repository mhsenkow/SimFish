extends RefCounted
class_name PlantAccuracyTestStub

# Plant-accuracy harness helpers (A44 / I44.a / swarm mission I04).
#
# Shared by later wildform / habit / growth smokes. Deliberately NOT named
# smoke_* — run_smokes.sh globs scripts/smoke_*.gd and executes every match;
# a helper without SceneTree MainLoop would boot the main scene and hang.
#
# Usage (from an extends SceneTree smoke):
#   const Stub := preload("res://scripts/plant_accuracy_test_stub.gd")
#   # or class_name PlantAccuracyTestStub after global_script_class_cache refresh
#   var host := Node3D.new(); root.add_child(host)
#   var p := PlantAccuracyTestStub.make_plant(host, {"leaf_form": "spade", "asymmetry_seed": 42})
#   PlantAccuracyTestStub.grow_steps(p, 20)
#   var occ: Dictionary = PlantAccuracyTestStub.voxel_occupancy(p)
#   var d: float = PlantAccuracyTestStub.silhouette_distance(occ_a, occ_b)
#   var rate: float = PlantAccuracyTestStub.mean_effective_rate(p, 1.0, 1.0)
#   var genome: Dictionary = PlantAccuracyTestStub.habit_exemplar("stem")

## Matches Plant.VOXEL_SIZE — kept local so occupancy works even if class_name
## Plant is mid-edit during parallel swarm work. Plant is loaded lazily in
## make_plant() (not preload) so silhouette/habit helpers still compile when
## plant.gd is momentarily broken by a parallel ticket.
const DEFAULT_CELL_SIZE: float = 0.32
const PLANT_SCRIPT_PATH := "res://scripts/plant.gd"

## Default Jaccard distance floor for within-species wildform (#40) — tune once.
const WILDFORM_DISTANCE_FLOOR: float = 0.08
## Stricter floor for cross-habit silhouettes (Wave A habit matrix).
const HABIT_DISTANCE_FLOOR: float = 0.18

## Architecture habit → init params / library id (legacy flags until growth_habit ships).
const HABIT_EXEMPLARS: Dictionary = {
	"rhizome_epiphyte": {
		"species_id": "anubias_nana",
		"leaf_form": "paddle",
		"is_epiphyte": true,
		"max_height": 8,
		"asymmetry_seed": 11001,
	},
	"rosette": {
		"species_id": "crypt_wendtii_green",
		"leaf_form": "paddle",
		"growth_habit": "rosette",
		"max_height": 10,
		"asymmetry_seed": 11002,
		# melt_susceptibility is forced ≥0.55 by crypt enrich; make_plant ages
		# past transplant melt so silhouette growth is not blocked.
	},
	"stem": {
		"species_id": "rotala_rotundifolia",
		"leaf_form": "lance",
		"whorled_leaves": true,
		"whorl_count": 3,
		"max_height": 14,
		"asymmetry_seed": 11003,
	},
	"carpet": {
		"species_id": "monte_carlo",
		"leaf_form": "needle",
		"is_carpet": true,
		"max_height": 4,
		"asymmetry_seed": 11004,
	},
	"ribbon": {
		"species_id": "vallisneria_spiralis",
		"leaf_form": "ribbon",
		"max_height": 16,
		"asymmetry_seed": 11005,
	},
	"moss": {
		"species_id": "java_moss",
		"leaf_form": "christmas_moss",
		"is_epiphyte": true,
		"max_height": 4,
		"asymmetry_seed": 11006,
	},
	"fern": {
		"species_id": "java_fern",
		"leaf_form": "lobed",
		"is_epiphyte": true,
		"max_height": 12,
		"asymmetry_seed": 11007,
	},
	# Floater / pad / emergent often need specialty Node3D adapters; genome
	# pins still help habit smokes that build a Plant stand-in first.
	"floater": {
		"species_id": "amazon_frogbit",
		"adapter": "res://scripts/floating_plant.gd",
		"leaf_form": "round",
		"max_height": 2,
		"asymmetry_seed": 11008,
	},
	"pad": {
		"species_id": "tiger_lotus",
		"adapter": "res://scripts/lily_pad.gd",
		"leaf_form": "round",
		"max_height": 6,
		"asymmetry_seed": 11009,
	},
	"emergent": {
		"species_id": "cattail",
		"adapter": "res://scripts/cattail_plant.gd",
		"leaf_form": "ribbon",
		"max_height": 18,
		"asymmetry_seed": 11010,
	},
}


## Attach a Plant under `host` and init with genome-like params.
## Returns the Plant Node3D. Loads plant.gd at call time so this stub's other
## static helpers stay parseable when plant.gd is mid-edit.
##
## Pins Godot's global RNG from `asymmetry_seed` before construction so two
## plants with the same seed land on identical occupancy (PA-A06 determinism).
## Ages past transplant-melt so crypt guild enrich (melt_sus ≥ 0.55) does not
## arm `_melt_active` and zero out `_grow_one` — silhouette gates need tissue.
## Pass `force_transplant_melt: true` when a smoke intentionally tests melt.
static func make_plant(host: Node3D, params: Dictionary, initial_height: int = 1) -> Node3D:
	var script: GDScript = load(PLANT_SCRIPT_PATH) as GDScript
	if script == null or not script.can_instantiate():
		push_error("PlantAccuracyTestStub.make_plant: plant.gd failed to load")
		return null
	var aseed: int = int(params.get("asymmetry_seed", 0))
	if aseed != 0:
		seed(aseed)
	var p: Node3D = script.new() as Node3D
	# Field initializers (e.g. _circumnutation_phase) consume RNG; re-pin so
	# init/_grow_one see the same stream for a given asymmetry_seed.
	if aseed != 0:
		seed(aseed)
	if host != null:
		host.add_child(p)
	if p != null:
		if not bool(params.get("force_transplant_melt", false)):
			# Plant.TRANSPLANT_MELT_AGE_S == 30 — stay comfortably above it.
			p.set("plant_age_s", 60.0)
		if p.has_method("init"):
			p.call("init", initial_height, params)
	return p


## Call `_grow_one` up to `n` times. Returns how many steps actually grew.
static func grow_steps(plant: Object, n: int) -> int:
	if plant == null or not plant.has_method("_grow_one"):
		return 0
	var grown: int = 0
	var steps: int = maxi(0, n)
	for _i in steps:
		if bool(plant.call("_grow_one")):
			grown += 1
	return grown


## Quantize live stem + foliage (+ rhizome) handle positions to a cell set.
## Keys are "x,y,z" integer cell ids in plant-local space (shape, not world pose).
static func voxel_occupancy(plant: Object, cell_size: float = -1.0) -> Dictionary:
	var cells: Dictionary = {}
	if plant == null:
		return cells
	var step: float = cell_size if cell_size > 0.0 else DEFAULT_CELL_SIZE
	_add_handle_array(cells, plant.get("voxels"), step)
	_add_handle_array(cells, plant.get("_rhizome_voxels"), step)
	_add_handle_array(cells, plant.get("_trail_handles"), step)
	var aux: Variant = plant.get("_aux_handles")
	if aux is Dictionary:
		for key in (aux as Dictionary).keys():
			_add_one_handle(cells, (aux as Dictionary)[key], step)
	var groups: Variant = plant.get("_leaf_groups")
	if groups is Array:
		for group in groups as Array:
			_add_handle_array(cells, group, step)
	return cells


## Jaccard distance on occupancy sets: 0 = identical, 1 = disjoint.
static func silhouette_distance(a: Dictionary, b: Dictionary) -> float:
	if a.is_empty() and b.is_empty():
		return 0.0
	if a.is_empty() or b.is_empty():
		return 1.0
	var inter: int = 0
	# Iterate the smaller set for fewer lookups.
	var small: Dictionary = a if a.size() <= b.size() else b
	var large: Dictionary = b if a.size() <= b.size() else a
	for key in small:
		if large.has(key):
			inter += 1
	var union_n: int = a.size() + b.size() - inter
	if union_n <= 0:
		return 0.0
	return 1.0 - float(inter) / float(union_n)


## Pairwise Jaccard distances for an Array of occupancy Dictionaries.
## Returns Array of {"i": int, "j": int, "d": float}, sorted ascending by d.
static func pairwise_silhouette_distances(occupancies: Array) -> Array:
	var pairs: Array = []
	var n: int = occupancies.size()
	for i in n:
		var left: Dictionary = occupancies[i] as Dictionary
		for j in range(i + 1, n):
			var right: Dictionary = occupancies[j] as Dictionary
			pairs.append({
				"i": i,
				"j": j,
				"d": silhouette_distance(left, right),
			})
	pairs.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["d"]) < float(y["d"]))
	return pairs


## Minimum pairwise distance across an occupancy list (−1 if fewer than 2).
static func pairwise_min_distance(occupancies: Array) -> float:
	var pairs: Array = pairwise_silhouette_distances(occupancies)
	if pairs.is_empty():
		return -1.0
	return float(pairs[0]["d"])


## Genome / library pin for one architecture habit (see HABIT_EXEMPLARS).
static func habit_exemplar(habit_id: String) -> Dictionary:
	var key: String = habit_id.strip_edges()
	if not HABIT_EXEMPLARS.has(key):
		return {}
	return (HABIT_EXEMPLARS[key] as Dictionary).duplicate(true)


## All habit ids the matrix covers (stable order).
static func habit_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray([
		"rhizome_epiphyte", "rosette", "stem", "carpet", "ribbon",
		"moss", "fern", "floater", "pad", "emergent",
	])
	return ids


## Sample `_compute_growth_rate` under pinned light. `light_factor` is 0..1
## (0 ≈ night, 1 ≈ full daylight). Averages over `seconds` at 0.25 s steps
## (deterministic given plant state — useful as a stable rate readout).
static func mean_effective_rate(plant: Object, seconds: float, light_factor: float,
		nutrient: float = 1.0) -> float:
	if plant == null or not plant.has_method("_compute_growth_rate"):
		return 0.0
	var lf: float = clampf(light_factor, 0.0, 1.0)
	var prev_light: float = float(plant.get("_light_avg"))
	# Map factor onto the soft-min light band used by plant.gd (~0.48 saturation).
	plant.set("_light_avg", lerpf(0.02, 0.72, lf))
	var light_pen: float = lf
	var dt: float = 0.25
	var samples: int = maxi(1, int(ceil(maxf(seconds, dt) / dt)))
	var sum: float = 0.0
	for _i in samples:
		var diag: Variant = plant.call("_compute_growth_rate", nutrient, light_pen, null)
		if diag is Dictionary:
			sum += float((diag as Dictionary).get("effective_rate", 0.0))
	plant.set("_light_avg", prev_light)
	return sum / float(samples)


static func _add_handle_array(cells: Dictionary, arr: Variant, cell_size: float) -> void:
	if arr == null or not (arr is Array):
		return
	for item in arr as Array:
		_add_one_handle(cells, item, cell_size)


static func _add_one_handle(cells: Dictionary, handle: Variant, cell_size: float) -> void:
	if handle == null:
		return
	if handle is Object:
		var alive_v: Variant = handle.get("alive")
		if alive_v != null and not bool(alive_v):
			return
		var pos_v: Variant = handle.get("local_pos")
		if pos_v is Vector3:
			_add_cell(cells, pos_v as Vector3, cell_size)


static func _add_cell(cells: Dictionary, local_pos: Vector3, cell_size: float) -> void:
	var inv: float = 1.0 / maxf(cell_size, 1e-6)
	var ix: int = int(floor(local_pos.x * inv))
	var iy: int = int(floor(local_pos.y * inv))
	var iz: int = int(floor(local_pos.z * inv))
	cells["%d,%d,%d" % [ix, iy, iz]] = true
