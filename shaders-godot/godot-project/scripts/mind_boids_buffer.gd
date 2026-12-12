class_name MindBoidsBuffer
extends RefCounted

# PERFORMANCE_UNTHROTTLED #57 — shared SoA layout for CPU/GPU boids backends.

const MAX_FISH: int = 256
const N_TOPO: int = 7
static var flank_bias: float = 0.45
const MAX_CANDIDATE_R2: float = 36.0
const RADIUS_SQ: float = 9.0
const VIEW_DOT: float = -0.4
const LOOKAHEAD: float = 0.4

static var positions: PackedVector3Array = PackedVector3Array()
static var velocities: PackedVector3Array = PackedVector3Array()
static var headings: PackedVector3Array = PackedVector3Array()
static var separation_radii: PackedFloat32Array = PackedFloat32Array()
static var home_y_radii: PackedFloat32Array = PackedFloat32Array()
static var species_hash: PackedInt32Array = PackedInt32Array()
static var lead_scores: PackedFloat32Array = PackedFloat32Array()
static var fish_refs: Array = []

static var sep_accum: PackedVector3Array = PackedVector3Array()
static var ali_accum: PackedVector3Array = PackedVector3Array()
static var coh_center: PackedVector3Array = PackedVector3Array()
static var neighbor_counts: PackedInt32Array = PackedInt32Array()
static var school_speed_milli: PackedInt32Array = PackedInt32Array()
static var swim_topo: PackedByteArray = PackedByteArray()
static var uses_wave: PackedByteArray = PackedByteArray()
static var partner_idx: PackedInt32Array = PackedInt32Array()
static var growth_factors: PackedFloat32Array = PackedFloat32Array()
static var topo_neighbors: PackedInt32Array = PackedInt32Array()

static var count: int = 0
static var tick_serial: int = 0
static var backend: String = "none"
static var _fish_index: Dictionary = {}
static var _species_hash_map: Dictionary = {}
static var _source_size: int = 0
static var _source_first: Variant = null
static var _source_last: Variant = null


static func _hash_species(sp: String) -> int:
	if _species_hash_map.has(sp):
		return int(_species_hash_map[sp])
	var h: int = hash(sp)
	_species_hash_map[sp] = h
	return h


static func sync_tuning(cfg: Node) -> void:
	if cfg == null:
		return
	flank_bias = clampf(float(cfg.get("motion_flank_bias") if cfg.get("motion_flank_bias") != null else flank_bias),
		0.0, 1.5)


static func reset_for_test() -> void:
	positions = PackedVector3Array()
	velocities = PackedVector3Array()
	headings = PackedVector3Array()
	separation_radii = PackedFloat32Array()
	home_y_radii = PackedFloat32Array()
	species_hash = PackedInt32Array()
	lead_scores = PackedFloat32Array()
	fish_refs = []
	sep_accum = PackedVector3Array()
	ali_accum = PackedVector3Array()
	coh_center = PackedVector3Array()
	neighbor_counts = PackedInt32Array()
	school_speed_milli = PackedInt32Array()
	swim_topo = PackedByteArray()
	uses_wave = PackedByteArray()
	partner_idx = PackedInt32Array()
	growth_factors = PackedFloat32Array()
	topo_neighbors = PackedInt32Array()
	count = 0
	tick_serial = 0
	backend = "none"
	_fish_index.clear()
	_source_size = 0
	_source_first = null
	_source_last = null
	flank_bias = 0.45


static func matches_array(fish_arr: Array) -> bool:
	if count <= 0 or fish_arr.size() != _source_size:
		return false
	if _source_size == 0:
		return false
	return fish_arr[0] == _source_first and fish_arr[_source_size - 1] == _source_last


static func capture(fish_arr: Array, serial: int) -> int:
	tick_serial = serial
	backend = "none"
	_fish_index.clear()
	count = 0
	_source_size = fish_arr.size()
	_source_first = fish_arr[0] if _source_size > 0 else null
	_source_last = fish_arr[_source_size - 1] if _source_size > 0 else null
	var need: int = mini(_source_size, MAX_FISH)
	if positions.size() < need:
		positions.resize(need)
		velocities.resize(need)
		headings.resize(need)
		separation_radii.resize(need)
		home_y_radii.resize(need)
		species_hash.resize(need)
		lead_scores.resize(need)
		fish_refs.resize(need)
		swim_topo.resize(need)
		uses_wave.resize(need)
		partner_idx.resize(need)
		growth_factors.resize(need)
		topo_neighbors.resize(need * N_TOPO)
	for f in fish_arr:
		if count >= MAX_FISH or not is_instance_valid(f):
			continue
		if f is Fish:
			var ff: Fish = f as Fish
			if ff._dying:
				continue
			positions[count] = ff.position
			velocities[count] = ff.velocity
			headings[count] = ff.heading
			separation_radii[count] = ff.separation_radius
			home_y_radii[count] = ff.home_y_radius
			species_hash[count] = _hash_species(ff.species)
			lead_scores[count] = ff.lead_score
			growth_factors[count] = ff.growth_factor
			var sp: String = ff.swim_pattern
			var wflag: int = 1 if (sp == "school" or sp == "shoal") and ff.schooling_strength > 0.4 else 0
			swim_topo[count] = wflag
			uses_wave[count] = wflag
		else:
			if f.get("_dying") == true or f.get("species") == null:
				continue
			positions[count] = f.position
			velocities[count] = f.velocity if f.get("velocity") != null else Vector3.ZERO
			headings[count] = f.heading if f.get("heading") != null else Vector3.FORWARD
			separation_radii[count] = float(f.separation_radius if f.get("separation_radius") != null else 0.55)
			home_y_radii[count] = float(f.home_y_radius if f.get("home_y_radius") != null else 0.35)
			species_hash[count] = _hash_species(str(f.species))
			lead_scores[count] = float(f.lead_score if f.get("lead_score") != null else 0.0)
			var gf_v: Variant = f.get("growth_factor")
			growth_factors[count] = float(gf_v) if gf_v != null else 1.0
			var sp_g: String = str(f.swim_pattern if f.get("swim_pattern") != null else "school")
			var sch_g: float = float(f.schooling_strength if f.get("schooling_strength") != null else 0.0)
			var wflag_g: int = 1 if (sp_g == "school" or sp_g == "shoal") and sch_g > 0.4 else 0
			swim_topo[count] = wflag_g
			uses_wave[count] = wflag_g
		fish_refs[count] = f
		_fish_index[f] = count
		count += 1
	_trim(count)
	for i in count:
		var fi: Variant = fish_refs[i]
		var partner: Variant = (fi as Fish).partner if fi is Fish else fi.get("partner")
		partner_idx[i] = int(_fish_index.get(partner, -1)) if partner != null else -1
	return count


static func _trim(n: int) -> void:
	if positions.size() != n:
		positions.resize(n)
		velocities.resize(n)
		headings.resize(n)
		separation_radii.resize(n)
		home_y_radii.resize(n)
		species_hash.resize(n)
		lead_scores.resize(n)
		fish_refs.resize(n)
	if sep_accum.size() != n:
		sep_accum.resize(n)
		ali_accum.resize(n)
		coh_center.resize(n)
		neighbor_counts.resize(n)
		school_speed_milli.resize(n)
		swim_topo.resize(n)
		uses_wave.resize(n)
		partner_idx.resize(n)
		growth_factors.resize(n)
		topo_neighbors.resize(n * N_TOPO)
	for i in n:
		sep_accum[i] = Vector3.ZERO
		ali_accum[i] = Vector3.ZERO
		coh_center[i] = Vector3.ZERO
		neighbor_counts[i] = 0
		school_speed_milli[i] = 0
		partner_idx[i] = -1
		var base: int = i * N_TOPO
		for t in N_TOPO:
			topo_neighbors[base + t] = -1


static func topo_neighbor_at(idx: int, slot: int) -> int:
	if idx < 0 or slot < 0 or slot >= N_TOPO:
		return -1
	var flat: int = idx * N_TOPO + slot
	if flat < 0 or flat >= topo_neighbors.size():
		return -1
	return topo_neighbors[flat]


static func uses_topo_at(idx: int) -> bool:
	if idx < 0 or idx >= swim_topo.size():
		return false
	return swim_topo[idx] != 0


static func index_for(f: Node) -> int:
	if f == null or count <= 0:
		return -1
	return int(_fish_index.get(f, -1))


static func has_outputs_for(f: Node) -> bool:
	var idx: int = index_for(f)
	return idx >= 0 and backend != "none"


static func neighbor_count_for(f: Node) -> int:
	var idx: int = index_for(f)
	if idx < 0:
		return 0
	return neighbor_counts[idx]


static func school_avg_speed_for(f: Node) -> float:
	var idx: int = index_for(f)
	if idx < 0 or neighbor_counts[idx] <= 0:
		return 0.0
	return float(school_speed_milli[idx]) / 1000.0 / float(neighbor_counts[idx])
