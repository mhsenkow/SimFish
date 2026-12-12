class_name MotionSchool
extends RefCounted

const _MotionWaveScript = preload("res://scripts/motion_wave.gd")

# LIVING_MOTION §A — per-school identity, fission–fusion, bank correlation, leaders.

const FISSION_VARIANCE: float = 2.8
const FISSION_HOLD_S: float = 2.0
const MERGE_DIST: float = 1.6

static var _next_school_id: int = 1
static var _fission_timer: Dictionary = {}

# Reusable index-space scratch buffers for zero-dict union-find and clustering.
static var _uf_parent: PackedInt32Array = PackedInt32Array()
static var _uf_root_slot: PackedInt32Array = PackedInt32Array()
static var _cluster_head: PackedInt32Array = PackedInt32Array()
static var _cluster_next: PackedInt32Array = PackedInt32Array()
static var _cluster_size: PackedInt32Array = PackedInt32Array()
static var _cluster_sid: PackedInt32Array = PackedInt32Array()
static var _school_ids: PackedInt32Array = PackedInt32Array()


static func reset_for_test() -> void:
	_next_school_id = 1
	_fission_timer.clear()


static func tick(fish_arr: Array, dt: float) -> void:
	if MindBoidsBuffer.backend == "none":
		return
	if MindBoidsBuffer.matches_array(fish_arr):
		_tick_soa(dt)
		return
	_union_find_ids(fish_arr)
	_tick_fission_fusion(fish_arr, dt)
	_tick_transient_leaders(fish_arr, dt)


static func _ensure_uf_capacity(n: int) -> void:
	if _uf_parent.size() < n:
		_uf_parent.resize(n)
		_uf_root_slot.resize(n)
		_cluster_head.resize(n)
		_cluster_next.resize(n)
		_cluster_size.resize(n)
		_cluster_sid.resize(n)
		_school_ids.resize(n)


static func _uf_find_i(x: int) -> int:
	var r: int = x
	while _uf_parent[r] != r:
		r = _uf_parent[r]
	while _uf_parent[x] != r:
		var nxt: int = _uf_parent[x]
		_uf_parent[x] = r
		x = nxt
	return r


static func _tick_soa(dt: float) -> void:
	var n: int = MindBoidsBuffer.count
	if n <= 0:
		return
	_ensure_uf_capacity(n)
	var wave_flags: PackedByteArray = MindBoidsBuffer.uses_wave
	var sp_hashes: PackedInt32Array = MindBoidsBuffer.species_hash
	var topo: PackedInt32Array = MindBoidsBuffer.topo_neighbors
	var positions: PackedVector3Array = MindBoidsBuffer.positions
	var headings: PackedVector3Array = MindBoidsBuffer.headings
	var refs: Array = MindBoidsBuffer.fish_refs
	var n_topo: int = MindBoidsBuffer.N_TOPO

	# 1. Init union-find and collect existing school_ids.
	for i in n:
		_uf_root_slot[i] = -1
		if wave_flags[i] == 0:
			_uf_parent[i] = -1
			_school_ids[i] = -1
			var f0: Variant = refs[i]
			if f0 is Fish:
				(f0 as Fish).school_id = -1
			elif is_instance_valid(f0):
				f0.school_id = -1
		else:
			_uf_parent[i] = i
			var f1: Variant = refs[i]
			if f1 is Fish:
				_school_ids[i] = (f1 as Fish).school_id
			elif is_instance_valid(f1):
				_school_ids[i] = int(f1.school_id)
			else:
				_school_ids[i] = -1

	# 2. Union topological same-species neighbors.
	for i in n:
		if wave_flags[i] == 0:
			continue
		var sp_i: int = sp_hashes[i]
		var base: int = i * n_topo
		for t in n_topo:
			var ni: int = topo[base + t]
			if ni < 0 or ni >= n or wave_flags[ni] == 0:
				continue
			if sp_hashes[ni] != sp_i:
				continue
			var ra: int = _uf_find_i(i)
			var rb: int = _uf_find_i(ni)
			if ra != rb:
				_uf_parent[rb] = ra

	# 3. Bucket connected components into linked lists (zero Array/Dictionary allocs).
	var num_clusters: int = 0
	for i in n:
		if wave_flags[i] == 0:
			continue
		var r: int = _uf_find_i(i)
		var slot: int = _uf_root_slot[r]
		if slot < 0:
			slot = num_clusters
			num_clusters += 1
			_uf_root_slot[r] = slot
			_cluster_head[slot] = i
			_cluster_next[i] = -1
			_cluster_size[slot] = 1
		else:
			_cluster_next[i] = _cluster_head[slot]
			_cluster_head[slot] = i
			_cluster_size[slot] += 1

	# 4. Assign persistent school IDs and check fission per cluster in one pass.
	var claimed: Dictionary = {}
	var active_sids: Dictionary = {}
	var species_school_first: Dictionary = {}
	var any_species_multi: bool = false

	for slot in num_clusters:
		var sid: int = -1
		var cur: int = _cluster_head[slot]
		var sz: int = _cluster_size[slot]
		var cx: float = 0.0
		var cz: float = 0.0
		var sp_h: int = sp_hashes[cur]
		while cur >= 0:
			var prev: int = _school_ids[cur]
			if prev >= 0:
				if prev >= _next_school_id:
					_next_school_id = prev + 1
				if not claimed.has(prev) and (sid < 0 or prev < sid):
					sid = prev
			var p: Vector3 = positions[cur]
			cx += p.x
			cz += p.z
			cur = _cluster_next[cur]
		if sid < 0:
			sid = _next_school_id
			_next_school_id += 1
		claimed[sid] = true
		active_sids[sid] = true
		_cluster_sid[slot] = sid

		# Fission variance check.
		var do_split: bool = false
		if sz < 4:
			if _fission_timer.has(sid):
				_fission_timer.erase(sid)
		else:
			var inv_sz: float = 1.0 / float(sz)
			cx *= inv_sz
			cz *= inv_sz
			var variance: float = 0.0
			cur = _cluster_head[slot]
			while cur >= 0:
				var p2: Vector3 = positions[cur]
				var dx: float = p2.x - cx
				var dz: float = p2.z - cz
				variance += dx * dx + dz * dz
				cur = _cluster_next[cur]
			variance *= inv_sz
			if variance > FISSION_VARIANCE:
				var ft: float = float(_fission_timer.get(sid, 0.0)) + dt
				if ft >= FISSION_HOLD_S:
					do_split = true
					_fission_timer.erase(sid)
				else:
					_fission_timer[sid] = ft
			elif _fission_timer.has(sid):
				var ft2: float = maxf(0.0, float(_fission_timer[sid]) - dt * 0.5)
				if ft2 <= 0.0:
					_fission_timer.erase(sid)
				else:
					_fission_timer[sid] = ft2

		# Write school_id back to fish (splitting second half if fission fired).
		var split_id: int = -1
		var half: int = sz >> 1
		if do_split:
			split_id = _next_school_id
			_next_school_id += 1
			any_species_multi = true
		var k: int = 0
		cur = _cluster_head[slot]
		while cur >= 0:
			var assigned: int = split_id if (do_split and k >= half) else sid
			_school_ids[cur] = assigned
			var f_cur: Variant = refs[cur]
			if f_cur is Fish:
				(f_cur as Fish).school_id = assigned
			elif is_instance_valid(f_cur):
				f_cur.school_id = assigned
			k += 1
			cur = _cluster_next[cur]

		if not any_species_multi:
			if species_school_first.has(sp_h):
				if int(species_school_first[sp_h]) != sid:
					any_species_multi = true
			else:
				species_school_first[sp_h] = sid

	# Prune stale fission timers.
	if not _fission_timer.is_empty():
		var stale: Array = []
		for k_sid in _fission_timer:
			if not active_sids.has(k_sid):
				stale.append(k_sid)
		for k_sid in stale:
			_fission_timer.erase(k_sid)

	# 5. Merge nearby same-species schools ONLY when at least one species has >= 2 schools.
	if any_species_multi:
		_merge_nearby_schools_soa(n, wave_flags, sp_hashes, positions, refs)

	# 6. Transient leaders in index space.
	var decay_lead: float = dt * 1.8
	var boost_lead: float = dt * 2.2
	for i in n:
		var f_v: Variant = refs[i]
		if f_v is Fish:
			var ff: Fish = f_v as Fish
			if wave_flags[i] == 0:
				ff.motion_lead_boost = maxf(0.0, ff.motion_lead_boost - decay_lead)
			var intent: Vector3 = ff.motion_turn_intent
			var l2: float = intent.length_squared()
			if l2 < 0.02:
				continue
			if ff.motion_agitation > 0.2:
				var dot_v: float = headings[i].dot(intent)
				if dot_v > 0.0 and dot_v * dot_v > 0.3025 * l2:
					ff.motion_lead_boost = clampf(ff.motion_lead_boost + boost_lead, 0.0, 0.85)
		elif is_instance_valid(f_v):
			if wave_flags[i] == 0:
				var cur_lb: Variant = f_v.get("motion_lead_boost")
				f_v.motion_lead_boost = maxf(0.0, (float(cur_lb) if cur_lb != null else 0.0) - decay_lead)
			var intent2: Vector3 = f_v.motion_turn_intent as Vector3
			var l2b: float = intent2.length_squared()
			if l2b < 0.02:
				continue
			if float(f_v.motion_agitation) > 0.2:
				var dot2: float = headings[i].dot(intent2)
				if dot2 > 0.0 and dot2 * dot2 > 0.3025 * l2b:
					f_v.motion_lead_boost = clampf(float(f_v.motion_lead_boost) + boost_lead, 0.0, 0.85)


static func _merge_nearby_schools_soa(n: int, wave_flags: PackedByteArray,
		sp_hashes: PackedInt32Array, positions: PackedVector3Array, refs: Array) -> void:
	var inv_merge: float = 1.0 / MERGE_DIST
	var merge_r2: float = MERGE_DIST * MERGE_DIST
	var grid: Dictionary = {}
	var active: PackedInt32Array = PackedInt32Array()
	var cells: Array[Vector3i] = []
	var multi_species: Dictionary = {}
	var sp_first_sid: Dictionary = {}
	for i in n:
		if wave_flags[i] == 0:
			continue
		var sid: int = _school_ids[i]
		if sid < 0:
			continue
		var sp_h: int = sp_hashes[i]
		if sp_first_sid.has(sp_h):
			if int(sp_first_sid[sp_h]) != sid:
				multi_species[sp_h] = true
		else:
			sp_first_sid[sp_h] = sid
		var pos: Vector3 = positions[i]
		var cell := Vector3i(floori(pos.x * inv_merge), floori(pos.y * inv_merge),
			floori(pos.z * inv_merge))
		var ai: int = active.size()
		active.append(i)
		cells.append(cell)
		if grid.has(cell):
			(grid[cell] as Array).append(ai)
		else:
			grid[cell] = [ai]
	if multi_species.is_empty():
		return
	for ai in active.size():
		var idx_a: int = active[ai]
		var sp_a: int = sp_hashes[idx_a]
		if not multi_species.has(sp_a):
			continue
		var sid_a: int = _school_ids[idx_a]
		var pos_a: Vector3 = positions[idx_a]
		var c0: Vector3i = cells[ai]
		var candidates: Array[int] = []
		for ox in range(-1, 2):
			for oy in range(-1, 2):
				for oz in range(-1, 2):
					var cell := Vector3i(c0.x + ox, c0.y + oy, c0.z + oz)
					if grid.has(cell):
						for aj_v in grid[cell]:
							var aj: int = int(aj_v)
							if aj != ai and sp_hashes[active[aj]] == sp_a:
								candidates.append(aj)
		if candidates.size() > 1:
			candidates.sort()
		for aj in candidates:
			var idx_b: int = active[aj]
			if sid_a != _school_ids[idx_b] and pos_a.distance_squared_to(positions[idx_b]) < merge_r2:
				_school_ids[idx_b] = sid_a
				var fb: Variant = refs[idx_b]
				if fb is Fish:
					(fb as Fish).school_id = sid_a
				elif is_instance_valid(fb):
					fb.school_id = sid_a


static func _union_find_ids(fish_arr: Array) -> void:
	var parent: Dictionary = {}
	for f_v in fish_arr:
		if not is_instance_valid(f_v) or f_v.get("_dying") == true:
			continue
		if not _MotionWaveScript.uses_wave(f_v):
			f_v.school_id = -1
			continue
		var idx: int = MindBoidsBuffer.index_for(f_v)
		if idx < 0:
			f_v.school_id = -1
			continue
		parent[idx] = idx
	for f_v in fish_arr:
		if not is_instance_valid(f_v) or f_v.get("_dying") == true:
			continue
		if not _MotionWaveScript.uses_wave(f_v):
			continue
		var idx: int = MindBoidsBuffer.index_for(f_v)
		if idx < 0:
			continue
		for t in MindBoidsBuffer.N_TOPO:
			var ni: int = MindBoidsBuffer.topo_neighbor_at(idx, t)
			if ni < 0:
				continue
			var nf: Node = MindBoidsBuffer.fish_refs[ni]
			if nf == null or str(nf.get("species")) != str(f_v.get("species")):
				continue
			_union(parent, idx, ni)
	var clusters: Dictionary = {}
	for f_v in fish_arr:
		if not is_instance_valid(f_v) or f_v.get("_dying") == true:
			continue
		if not _MotionWaveScript.uses_wave(f_v):
			continue
		var idx: int = MindBoidsBuffer.index_for(f_v)
		if idx < 0:
			continue
		var root: int = _find(parent, idx)
		if not clusters.has(root):
			clusters[root] = []
		(clusters[root] as Array).append(f_v)
	# Connected schools keep their identity across ticks. Regenerating IDs
	# every tick prevented fission timers accumulating and leaked old timers.
	var claimed: Dictionary = {}
	for members in clusters.values():
		var sid: int = -1
		for f in members:
			var previous: int = int(f.school_id)
			if previous >= 0:
				_next_school_id = maxi(_next_school_id, previous + 1)
				if not claimed.has(previous) and (sid < 0 or previous < sid):
					sid = previous
		if sid < 0:
			sid = _next_school_id
			_next_school_id += 1
		claimed[sid] = true
		for f in members:
			f.school_id = sid


static func _union(parent: Dictionary, a: int, b: int) -> void:
	var ra: int = _find(parent, a)
	var rb: int = _find(parent, b)
	if ra != rb:
		parent[rb] = ra


static func _find(parent: Dictionary, x: int) -> int:
	while parent.get(x, x) != x:
		parent[x] = parent.get(parent[x], parent[x])
		x = int(parent[x])
	return x


static func _tick_fission_fusion(fish_arr: Array, dt: float) -> void:
	var by_id: Dictionary = {}
	for f_v in fish_arr:
		if not is_instance_valid(f_v) or f_v.get("_dying") == true:
			continue
		if not _MotionWaveScript.uses_wave(f_v):
			continue
		var sid: int = int(f_v.get("school_id") if f_v.get("school_id") != null else -1)
		if sid < 0:
			continue
		if not by_id.has(sid):
			by_id[sid] = []
		(by_id[sid] as Array).append(f_v)
	for previous in _fission_timer.keys():
		if not by_id.has(previous):
			_fission_timer.erase(previous)
	var split_ids: Array[int] = []
	for sid_v in by_id.keys():
		var sid: int = int(sid_v)
		var group: Array = by_id[sid]
		if group.size() < 4:
			_fission_timer.erase(sid)
			continue
		var centroid: Vector3 = Vector3.ZERO
		for g in group:
			centroid += g.position as Vector3
		centroid /= float(group.size())
		var variance: float = 0.0
		for g in group:
			variance += Vector2(
				(g.position as Vector3).x - centroid.x,
				(g.position as Vector3).z - centroid.z).length_squared()
		variance /= float(group.size())
		if variance > FISSION_VARIANCE:
			_fission_timer[sid] = float(_fission_timer.get(sid, 0.0)) + dt
			if float(_fission_timer[sid]) >= FISSION_HOLD_S:
				split_ids.append(sid)
		else:
			_fission_timer[sid] = maxf(0.0, float(_fission_timer.get(sid, 0.0)) - dt * 0.5)
	for sid in split_ids:
		var group: Array = by_id[sid]
		var half: int = int(group.size() / 2.0)
		var new_id: int = _next_school_id
		_next_school_id += 1
		for i in range(half, group.size()):
			group[i].school_id = new_id
		_fission_timer.erase(sid)
	_merge_nearby_schools(fish_arr)


static func _merge_nearby_schools(fish_arr: Array) -> void:
	# Preserve the original ordered merge decisions, but inspect only local
	# candidates. Eligibility and species are collected once, not per pair.
	var active: Array[Node3D] = []
	var species: Array[String] = []
	var cells: Array[Vector3i] = []
	var grid: Dictionary = {}
	var schools_by_species: Dictionary = {}
	for f in fish_arr:
		if not is_instance_valid(f) or f.get("_dying") == true or not _MotionWaveScript.uses_wave(f):
			continue
		if int(f.school_id) < 0:
			continue
		var pos: Vector3 = f.position
		var cell := Vector3i(floori(pos.x / MERGE_DIST), floori(pos.y / MERGE_DIST),
			floori(pos.z / MERGE_DIST))
		var index: int = active.size()
		active.append(f)
		var name: String = String(f.species)
		species.append(name)
		if not schools_by_species.has(name):
			schools_by_species[name] = {}
		(schools_by_species[name] as Dictionary)[int(f.school_id)] = true
		cells.append(cell)
		if not grid.has(cell):
			grid[cell] = []
		(grid[cell] as Array).append(index)
	for i in active.size():
		if (schools_by_species[species[i]] as Dictionary).size() < 2:
			continue
		var a: Node3D = active[i]
		var sid: int = int(a.get("school_id"))
		var candidates: Array[int] = []
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					var cell: Vector3i = cells[i] + Vector3i(x, y, z)
					if grid.has(cell):
						for j in grid[cell]:
							if j != i and species[i] == species[j]:
								candidates.append(j)
		candidates.sort()
		for j in candidates:
			var b: Node3D = active[j]
			if sid != int(b.get("school_id")) and a.position.distance_squared_to(b.position) < MERGE_DIST * MERGE_DIST:
				b.set("school_id", sid)


static func _tick_transient_leaders(fish_arr: Array, dt: float) -> void:
	for f_v in fish_arr:
		if not is_instance_valid(f_v) or f_v.get("_dying") == true:
			continue
		if not _MotionWaveScript.uses_wave(f_v):
			f_v.motion_lead_boost = maxf(0.0, float(f_v.get("motion_lead_boost") if f_v.get("motion_lead_boost") != null else 0.0) - dt * 1.8)
		var intent: Vector3 = f_v.motion_turn_intent as Vector3
		if intent.length_squared() < 0.02:
			continue
		var front: float = (f_v.heading as Vector3).dot(intent.normalized())
		if front > 0.55 and float(f_v.motion_agitation) > 0.2:
			f_v.motion_lead_boost = clampf(float(f_v.motion_lead_boost) + dt * 2.2, 0.0, 0.85)


# Holistic #086 — school speed matching weight. Keep cohesion / startle
# propagation, but do not lock personal bout paces to neighbours.
static func speed_match_weight(swim_pattern: String, bout_kind: int, bout_env: float,
		burst_remaining: float, startle_remaining: float, agitation: float) -> float:
	# Startle / burst: allow schools to surge together (response propagation).
	if burst_remaining > 0.0 or startle_remaining > 0.0 or agitation > 0.35:
		return 0.24
	var w: float = 0.07 if swim_pattern == "school" else 0.035
	# Decorative hover/dart and off-cruise envelopes own their pace.
	if bout_kind != 0 or bout_env < 0.82 or bout_env > 1.18:
		w *= 0.2
	return w


static func bank_correlation(f: Node) -> float:
	if f == null or not _MotionWaveScript.uses_wave(f):
		return 0.0
	var idx: int = MindBoidsBuffer.index_for(f)
	if idx < 0 or f.get("_bank_pivot") == null:
		return 0.0
	var my_bank: float = float((f._bank_pivot as Node3D).rotation.z)
	var sum: float = 0.0
	var n: int = 0
	for t in MindBoidsBuffer.N_TOPO:
		var ni: int = MindBoidsBuffer.topo_neighbor_at(idx, t)
		if ni < 0:
			continue
		# The boids buffer is captured once per tick; a neighbour can be freed
		# before this runs, and assigning a freed ref to a typed var errors.
		var nf_v: Variant = MindBoidsBuffer.fish_refs[ni]
		if not is_instance_valid(nf_v):
			continue
		var nf: Node = nf_v
		if nf.get("_bank_pivot") == null:
			continue
		sum += float((nf._bank_pivot as Node3D).rotation.z)
		n += 1
	if n <= 0:
		return 0.0
	return lerpf(my_bank, sum / float(n), 0.22)
