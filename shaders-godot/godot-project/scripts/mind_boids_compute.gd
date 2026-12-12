class_name MindBoidsCompute
extends RefCounted

# PERFORMANCE_UNTHROTTLED #57 — GPU compute pass with CPU fallback.

const SHADER_PATH := "res://shaders/mind_boids.glsl"
const WORKGROUP: int = 64
const CELL_SIZE: float = 3.0
const _CELL_OFFS: Array[int] = [-1, 0, 1]
const _VIEW_DOT_SQ: float = MindBoidsBuffer.VIEW_DOT * MindBoidsBuffer.VIEW_DOT
const _MAX_DENSE_CELLS: int = 4096
const _HASH_MASK: int = 1023
const _HASH_BUCKETS: int = 1024
const _MIN_PARALLEL_FISH: int = 80
const _PARALLEL_CHUNKS: int = 4

static var _rd: RenderingDevice = null
static var _shader: RID = RID()
static var _pipeline: RID = RID()
static var _gpu_ready: bool = false
static var _gpu_failed: bool = false

# Reusable flat spatial hash buffers (zero Dictionary / Array allocs per tick).
static var _cell_head: PackedInt32Array = PackedInt32Array()
static var _cell_next: PackedInt32Array = PackedInt32Array()
static var _cell_cx: PackedInt32Array = PackedInt32Array()
static var _cell_cz: PackedInt32Array = PackedInt32Array()
static var _grid_dense: bool = true
static var _grid_min_x: int = 0
static var _grid_min_z: int = 0
static var _grid_w: int = 1
static var _grid_h: int = 1

# Per-chunk isolated output buffers for race-free WorkerThreadPool dispatch.
static var _chunk_sep: Array = []
static var _chunk_ali: Array = []
static var _chunk_coh: Array = []
static var _chunk_nc: Array = []
static var _chunk_spd: Array = []
static var _chunk_topo: Array = []
static var _chunk_ranges: PackedInt32Array = PackedInt32Array()
static var _snap_pos: PackedVector3Array = PackedVector3Array()
static var _snap_vel: PackedVector3Array = PackedVector3Array()
static var _snap_head: PackedVector3Array = PackedVector3Array()
static var _snap_sp: PackedInt32Array = PackedInt32Array()
static var _snap_home_y: PackedFloat32Array = PackedFloat32Array()
static var _snap_sep_r: PackedFloat32Array = PackedFloat32Array()
static var _snap_topo_flag: PackedByteArray = PackedByteArray()
static var _snap_partner: PackedInt32Array = PackedInt32Array()
static var _snap_n: int = 0


static func reset_for_test() -> void:
	_gpu_ready = false
	_gpu_failed = false
	if _rd != null:
		if _pipeline.is_valid() and _rd.compute_pipeline_is_valid(_pipeline):
			_rd.free_rid(_pipeline)
		if _shader.is_valid():
			_rd.free_rid(_shader)
		_rd.free()
	_rd = null
	_shader = RID()
	_pipeline = RID()


static func shutdown() -> void:
	reset_for_test()


static func run() -> void:
	var n: int = MindBoidsBuffer.count
	if n <= 0:
		MindBoidsBuffer.backend = "none"
		return
	# Topological schooling uses the CPU path until the GPU shader catches up.
	if not _needs_topo_cpu(n) and _try_gpu(n):
		MindBoidsBuffer.backend = "gpu"
		return
	_cpu_dispatch(n)
	MindBoidsBuffer.backend = "cpu"


static func _needs_topo_cpu(n: int) -> bool:
	for i in n:
		if MindBoidsBuffer.uses_topo_at(i):
			return true
	return false


static func _try_gpu(n: int) -> bool:
	# Extra local RenderingDevice + MultiMesh load on Metal fences badly.
	if _gpu_failed or DisplayServer.get_name() == "headless" or OS.get_name() == "macOS":
		return false
	if not _ensure_gpu():
		return false
	var params := PackedFloat32Array([
		float(n), MindBoidsBuffer.RADIUS_SQ, MindBoidsBuffer.VIEW_DOT, MindBoidsBuffer.LOOKAHEAD, 0.0,
	])
	var pos_buf := _pack_positions(n)
	var vel_buf := _pack_vec4(MindBoidsBuffer.velocities, n)
	var head_buf := _pack_vec4(MindBoidsBuffer.headings, n)
	var species_buf := PackedInt32Array()
	species_buf.resize(n)
	for i in n:
		species_buf[i] = MindBoidsBuffer.species_hash[i]
	var meta_buf := _pack_meta(n)
	var sep_out := _zero_vec4(n)
	var ali_out := _zero_vec4(n)
	var coh_out := _zero_vec4(n)
	var stats_out := PackedInt32Array()
	stats_out.resize(n * 4)
	stats_out.fill(0)

	var params_rid := _rd.storage_buffer_create(params.to_byte_array().size(), params.to_byte_array())
	var pos_rid := _rd.storage_buffer_create(pos_buf.size(), pos_buf)
	var vel_rid := _rd.storage_buffer_create(vel_buf.size(), vel_buf)
	var head_rid := _rd.storage_buffer_create(head_buf.size(), head_buf)
	var species_rid := _rd.storage_buffer_create(species_buf.to_byte_array().size(), species_buf.to_byte_array())
	var meta_rid := _rd.storage_buffer_create(meta_buf.size(), meta_buf)
	var sep_rid := _rd.storage_buffer_create(sep_out.size(), sep_out)
	var ali_rid := _rd.storage_buffer_create(ali_out.size(), ali_out)
	var coh_rid := _rd.storage_buffer_create(coh_out.size(), coh_out)
	var stats_rid := _rd.storage_buffer_create(stats_out.to_byte_array().size(), stats_out.to_byte_array())

	var uniforms: Array[RDUniform] = []
	for binding in 10:
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.binding = binding
		match binding:
			0: u.add_id(params_rid)
			1: u.add_id(pos_rid)
			2: u.add_id(vel_rid)
			3: u.add_id(head_rid)
			4: u.add_id(species_rid)
			5: u.add_id(meta_rid)
			6: u.add_id(sep_rid)
			7: u.add_id(ali_rid)
			8: u.add_id(coh_rid)
			9: u.add_id(stats_rid)
		uniforms.append(u)
	var uniform_set := _rd.uniform_set_create(uniforms, _shader, 0)
	if not _rd.uniform_set_is_valid(uniform_set):
		_free_gpu_dispatch_resources(RID(), [
			params_rid, pos_rid, vel_rid, head_rid, species_rid, meta_rid,
			sep_rid, ali_rid, coh_rid, stats_rid,
		])
		return false
	var cl := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(cl, _pipeline)
	_rd.compute_list_bind_uniform_set(cl, uniform_set, 0)
	var groups: int = int(ceil(float(n) / float(WORKGROUP)))
	_rd.compute_list_dispatch(cl, groups, 1, 1)
	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()

	_unpack_gpu_results(sep_rid, ali_rid, coh_rid, stats_rid, n)
	_free_gpu_dispatch_resources(uniform_set, [
		params_rid, pos_rid, vel_rid, head_rid, species_rid, meta_rid,
		sep_rid, ali_rid, coh_rid, stats_rid,
	])
	return true


static func _free_gpu_dispatch_resources(uniform_set: RID, buffer_rids: Array) -> void:
	if _rd == null:
		return
	# Free the uniform set before its storage buffers — freeing a bound buffer
	# first auto-invalidates the set (Godot #103073) and later free_rid calls
	# print "Attempted to free invalid ID". RID.is_valid() is not enough for sets.
	if _rd.uniform_set_is_valid(uniform_set):
		_rd.free_rid(uniform_set)
	for rid in buffer_rids:
		if rid is RID and (rid as RID).is_valid():
			_rd.free_rid(rid)


static func _ensure_gpu() -> bool:
	if _gpu_ready:
		return true
	if _gpu_failed:
		return false
	_rd = RenderingServer.create_local_rendering_device()
	if _rd == null:
		_gpu_failed = true
		return false
	if not ResourceLoader.exists(SHADER_PATH):
		_gpu_failed = true
		return false
	var shader_file: RDShaderFile = load(SHADER_PATH) as RDShaderFile
	if shader_file == null:
		_gpu_failed = true
		return false
	var spirv: RDShaderSPIRV = shader_file.get_spirv()
	if spirv == null:
		_gpu_failed = true
		return false
	_shader = _rd.shader_create_from_spirv(spirv)
	if not _shader.is_valid():
		_gpu_failed = true
		return false
	_pipeline = _rd.compute_pipeline_create(_shader)
	if not _pipeline.is_valid():
		_gpu_failed = true
		return false
	_gpu_ready = true
	return true


static func _build_flat_grid(n: int, positions: PackedVector3Array) -> void:
	if _cell_next.size() < n:
		_cell_next.resize(n)
		_cell_cx.resize(n)
		_cell_cz.resize(n)
	var inv_cell: float = 1.0 / CELL_SIZE
	var min_x: int = 2147483647
	var max_x: int = -2147483647
	var min_z: int = 2147483647
	var max_z: int = -2147483647
	for i in n:
		var p: Vector3 = positions[i]
		var cx: int = floori(p.x * inv_cell)
		var cz: int = floori(p.z * inv_cell)
		_cell_cx[i] = cx
		_cell_cz[i] = cz
		if cx < min_x: min_x = cx
		if cx > max_x: max_x = cx
		if cz < min_z: min_z = cz
		if cz > max_z: max_z = cz
	var w: int = max_x - min_x + 1
	var h: int = max_z - min_z + 1
	if w > 0 and h > 0 and w * h <= _MAX_DENSE_CELLS:
		_grid_dense = true
		_grid_min_x = min_x
		_grid_min_z = min_z
		_grid_w = w
		_grid_h = h
		var total: int = w * h
		if _cell_head.size() < total:
			_cell_head.resize(total)
		for c in total:
			_cell_head[c] = -1
		for i in n:
			var bucket: int = (_cell_cx[i] - min_x) + (_cell_cz[i] - min_z) * w
			_cell_next[i] = _cell_head[bucket]
			_cell_head[bucket] = i
	else:
		_grid_dense = false
		if _cell_head.size() < _HASH_BUCKETS:
			_cell_head.resize(_HASH_BUCKETS)
		for c in _HASH_BUCKETS:
			_cell_head[c] = -1
		for i in n:
			var b: int = ((_cell_cx[i] * 73856093) ^ (_cell_cz[i] * 19349663)) & _HASH_MASK
			_cell_next[i] = _cell_head[b]
			_cell_head[b] = i


static func _ensure_chunk_buffers(chunks: int, chunk_cap: int) -> void:
	var n_topo: int = MindBoidsBuffer.N_TOPO
	if _chunk_sep.size() < chunks:
		_chunk_sep.resize(chunks)
		_chunk_ali.resize(chunks)
		_chunk_coh.resize(chunks)
		_chunk_nc.resize(chunks)
		_chunk_spd.resize(chunks)
		_chunk_topo.resize(chunks)
	for c in chunks:
		if not (_chunk_sep[c] is PackedVector3Array) or (_chunk_sep[c] as PackedVector3Array).size() < chunk_cap:
			var s := PackedVector3Array(); s.resize(chunk_cap); _chunk_sep[c] = s
			var a := PackedVector3Array(); a.resize(chunk_cap); _chunk_ali[c] = a
			var co := PackedVector3Array(); co.resize(chunk_cap); _chunk_coh[c] = co
			var nc := PackedInt32Array(); nc.resize(chunk_cap); _chunk_nc[c] = nc
			var sp := PackedInt32Array(); sp.resize(chunk_cap); _chunk_spd[c] = sp
			var tp := PackedInt32Array(); tp.resize(chunk_cap * n_topo); _chunk_topo[c] = tp


static func _cpu_dispatch(n: int) -> void:
	var positions: PackedVector3Array = MindBoidsBuffer.positions
	var velocities: PackedVector3Array = MindBoidsBuffer.velocities
	var headings: PackedVector3Array = MindBoidsBuffer.headings
	var species_hash: PackedInt32Array = MindBoidsBuffer.species_hash
	var home_y_radii: PackedFloat32Array = MindBoidsBuffer.home_y_radii
	var separation_radii: PackedFloat32Array = MindBoidsBuffer.separation_radii
	var swim_topo: PackedByteArray = MindBoidsBuffer.swim_topo
	var partner_idx: PackedInt32Array = MindBoidsBuffer.partner_idx
	_build_flat_grid(n, positions)

	var use_threads: bool = n >= _MIN_PARALLEL_FISH and not OS.has_feature("web")
	if use_threads:
		var chunks: int = _PARALLEL_CHUNKS
		var chunk_size: int = int(ceil(float(n) / float(chunks)))
		_ensure_chunk_buffers(chunks, chunk_size)
		_chunk_ranges.resize(chunks * 2)
		for c in chunks:
			var s0: int = c * chunk_size
			var s1: int = mini(s0 + chunk_size, n)
			_chunk_ranges[c * 2] = s0
			_chunk_ranges[c * 2 + 1] = s1
		# Snapshot references for read-only worker access.
		_snap_pos = positions
		_snap_vel = velocities
		_snap_head = headings
		_snap_sp = species_hash
		_snap_home_y = home_y_radii
		_snap_sep_r = separation_radii
		_snap_topo_flag = swim_topo
		_snap_partner = partner_idx
		_snap_n = n
		var task_id: int = WorkerThreadPool.add_group_task(_cpu_chunk_worker, chunks, -1, true, "MindBoidsCompute")
		WorkerThreadPool.wait_for_group_task_completion(task_id)
		var sep_out: PackedVector3Array = MindBoidsBuffer.sep_accum
		var ali_out: PackedVector3Array = MindBoidsBuffer.ali_accum
		var coh_out: PackedVector3Array = MindBoidsBuffer.coh_center
		var nc_out: PackedInt32Array = MindBoidsBuffer.neighbor_counts
		var spd_out: PackedInt32Array = MindBoidsBuffer.school_speed_milli
		var topo_out: PackedInt32Array = MindBoidsBuffer.topo_neighbors
		var n_topo: int = MindBoidsBuffer.N_TOPO
		for c in chunks:
			var s0: int = _chunk_ranges[c * 2]
			var s1: int = _chunk_ranges[c * 2 + 1]
			if s0 >= s1:
				continue
			var cs: PackedVector3Array = _chunk_sep[c]
			var ca: PackedVector3Array = _chunk_ali[c]
			var cc: PackedVector3Array = _chunk_coh[c]
			var cnc: PackedInt32Array = _chunk_nc[c]
			var cspd: PackedInt32Array = _chunk_spd[c]
			var ctp: PackedInt32Array = _chunk_topo[c]
			for i in range(s0, s1):
				var li: int = i - s0
				sep_out[i] = cs[li]
				ali_out[i] = ca[li]
				coh_out[i] = cc[li]
				nc_out[i] = cnc[li]
				spd_out[i] = cspd[li]
				var dst_b: int = i * n_topo
				var src_b: int = li * n_topo
				for t in n_topo:
					topo_out[dst_b + t] = ctp[src_b + t]
		return

	_compute_range(
		0, n, 0, n,
		positions, velocities, headings, species_hash, home_y_radii, separation_radii,
		swim_topo, partner_idx,
		MindBoidsBuffer.sep_accum, MindBoidsBuffer.ali_accum, MindBoidsBuffer.coh_center,
		MindBoidsBuffer.neighbor_counts, MindBoidsBuffer.school_speed_milli,
		MindBoidsBuffer.topo_neighbors)


static func _cpu_chunk_worker(chunk_idx: int) -> void:
	var s0: int = _chunk_ranges[chunk_idx * 2]
	var s1: int = _chunk_ranges[chunk_idx * 2 + 1]
	if s0 >= s1:
		return
	_compute_range(
		s0, s1, s0, _snap_n,
		_snap_pos, _snap_vel, _snap_head, _snap_sp, _snap_home_y, _snap_sep_r,
		_snap_topo_flag, _snap_partner,
		_chunk_sep[chunk_idx], _chunk_ali[chunk_idx], _chunk_coh[chunk_idx],
		_chunk_nc[chunk_idx], _chunk_spd[chunk_idx], _chunk_topo[chunk_idx])


static func _compute_range(
		start_i: int, end_i: int, out_offset: int, n: int,
		positions: PackedVector3Array, velocities: PackedVector3Array,
		headings: PackedVector3Array, species_hash: PackedInt32Array,
		home_y_radii: PackedFloat32Array, separation_radii: PackedFloat32Array,
		swim_topo: PackedByteArray, partner_idx: PackedInt32Array,
		sep_out: PackedVector3Array, ali_out: PackedVector3Array,
		coh_out: PackedVector3Array, nc_out: PackedInt32Array,
		spd_out: PackedInt32Array, topo_out: PackedInt32Array) -> void:
	var n_topo: int = MindBoidsBuffer.N_TOPO
	var max_r2: float = MindBoidsBuffer.MAX_CANDIDATE_R2
	var lookahead: float = MindBoidsBuffer.LOOKAHEAD
	var flank_bias: float = MindBoidsBuffer.flank_bias
	var dense: bool = _grid_dense
	var min_x: int = _grid_min_x
	var min_z: int = _grid_min_z
	var gw: int = _grid_w
	var gh: int = _grid_h
	var cell_head: PackedInt32Array = _cell_head
	var cell_next: PackedInt32Array = _cell_next
	var cell_cx: PackedInt32Array = _cell_cx
	var cell_cz: PackedInt32Array = _cell_cz

	var topo_d2: PackedFloat32Array = PackedFloat32Array()
	topo_d2.resize(n_topo)
	var topo_idx: PackedInt32Array = PackedInt32Array()
	topo_idx.resize(n_topo)

	for i in range(start_i, end_i):
		var out_i: int = i - out_offset
		var pos_i: Vector3 = positions[i]
		var head_i: Vector3 = headings[i]
		var hl2: float = head_i.length_squared()
		if hl2 > 1e-6 and absf(hl2 - 1.0) > 1e-3:
			head_i = head_i / sqrt(hl2)
		var sp_i: int = species_hash[i]
		var home_y: float = home_y_radii[i]
		var home_y_max: float = home_y * 2.4
		var home_y_sep: float = home_y * 0.85
		var sep_r: float = separation_radii[i]
		var sep_r2: float = sep_r * sep_r
		var use_topo: bool = swim_topo[i] != 0
		var partner_i: int = partner_idx[i] if partner_idx.size() > i else -1
		var sep := Vector3.ZERO
		var ali := Vector3.ZERO
		var coh := Vector3.ZERO
		var speed_sum: float = 0.0
		var nc: int = 0
		var topo_base: int = out_i * n_topo
		for t in n_topo:
			topo_out[topo_base + t] = -1
		var cxi: int = cell_cx[i]
		var czi: int = cell_cz[i]

		if use_topo:
			for t in n_topo:
				topo_d2[t] = 1e9
				topo_idx[t] = -1
			var sel_count: int = 0
			var sel_worst: int = 0
			var worst_d2: float = 1e9
			if dense:
				var x0: int = maxi(0, cxi - min_x - 2)
				var x1: int = mini(gw - 1, cxi - min_x + 2)
				var z0: int = maxi(0, czi - min_z - 2)
				var z1: int = mini(gh - 1, czi - min_z + 2)
				for gz in range(z0, z1 + 1):
					var row_b: int = gz * gw
					for gx in range(x0, x1 + 1):
						var j: int = cell_head[row_b + gx]
						while j >= 0:
							if j != i:
								var diff: Vector3 = pos_i - positions[j]
								var d2: float = diff.length_squared()
								if d2 >= 1e-4 and d2 <= max_r2:
									if species_hash[j] != sp_i:
										if d2 < sep_r2:
											var push: Vector3 = diff
											push.y *= 0.45
											sep += push.normalized() / maxf(sqrt(d2), 0.1)
									else:
										var ranked_d2: float = d2 * (0.72 if j == partner_i else 1.0)
										if sel_count < n_topo or ranked_d2 < worst_d2:
											if absf(diff.y) <= home_y_max:
												var dot_v: float = -(head_i.x * diff.x + head_i.y * diff.y + head_i.z * diff.z)
												if dot_v >= 0.0 or dot_v * dot_v <= _VIEW_DOT_SQ * d2:
													if sel_count < n_topo:
														topo_d2[sel_count] = ranked_d2
														topo_idx[sel_count] = j
														if sel_count == 0 or ranked_d2 > worst_d2:
															sel_worst = sel_count
															worst_d2 = ranked_d2
														sel_count += 1
													else:
														topo_d2[sel_worst] = ranked_d2
														topo_idx[sel_worst] = j
														sel_worst = 0
														worst_d2 = topo_d2[0]
														for k in range(1, n_topo):
															if topo_d2[k] > worst_d2:
																worst_d2 = topo_d2[k]
																sel_worst = k
							j = cell_next[j]
			else:
				for ox in range(-2, 3):
					var qx: int = cxi + ox
					for oz in range(-2, 3):
						var qz: int = czi + oz
						var b: int = ((qx * 73856093) ^ (qz * 19349663)) & _HASH_MASK
						var j: int = cell_head[b]
						while j >= 0:
							if j != i and cell_cx[j] == qx and cell_cz[j] == qz:
								var diff: Vector3 = pos_i - positions[j]
								var d2: float = diff.length_squared()
								if d2 >= 1e-4 and d2 <= max_r2:
									if species_hash[j] != sp_i:
										if d2 < sep_r2:
											var push: Vector3 = diff
											push.y *= 0.45
											sep += push.normalized() / maxf(sqrt(d2), 0.1)
									else:
										var ranked_d2: float = d2 * (0.72 if j == partner_i else 1.0)
										if sel_count < n_topo or ranked_d2 < worst_d2:
											if absf(diff.y) <= home_y_max:
												var dot_v: float = -(head_i.x * diff.x + head_i.y * diff.y + head_i.z * diff.z)
												if dot_v >= 0.0 or dot_v * dot_v <= _VIEW_DOT_SQ * d2:
													if sel_count < n_topo:
														topo_d2[sel_count] = ranked_d2
														topo_idx[sel_count] = j
														if sel_count == 0 or ranked_d2 > worst_d2:
															sel_worst = sel_count
															worst_d2 = ranked_d2
														sel_count += 1
													else:
														topo_d2[sel_worst] = ranked_d2
														topo_idx[sel_worst] = j
														sel_worst = 0
														worst_d2 = topo_d2[0]
														for k in range(1, n_topo):
															if topo_d2[k] > worst_d2:
																worst_d2 = topo_d2[k]
																sel_worst = k
							j = cell_next[j]

			if sel_count < n_topo and n <= 64:
				for j in n:
					if j == i or species_hash[j] != sp_i:
						continue
					var diff2: Vector3 = pos_i - positions[j]
					var d2b: float = diff2.length_squared()
					if d2b < 1e-4 or d2b > max_r2:
						continue
					var ranked_d2b: float = d2b * (0.72 if j == partner_i else 1.0)
					if sel_count == n_topo and ranked_d2b >= worst_d2:
						continue
					if absf(diff2.y) > home_y_max:
						continue
					var dot_vb: float = -(head_i.x * diff2.x + head_i.y * diff2.y + head_i.z * diff2.z)
					if dot_vb < 0.0 and dot_vb * dot_vb > _VIEW_DOT_SQ * d2b:
						continue
					# Avoid duplicating indices already inserted from the grid.
					var dup: bool = false
					for t in sel_count:
						if topo_idx[t] == j:
							dup = true
							break
					if dup:
						continue
					if sel_count < n_topo:
						topo_d2[sel_count] = ranked_d2b
						topo_idx[sel_count] = j
						if sel_count == 0 or ranked_d2b > worst_d2:
							sel_worst = sel_count
							worst_d2 = ranked_d2b
						sel_count += 1
					else:
						topo_d2[sel_worst] = ranked_d2b
						topo_idx[sel_worst] = j
						sel_worst = 0
						worst_d2 = topo_d2[0]
						for k in range(1, n_topo):
							if topo_d2[k] > worst_d2:
								worst_d2 = topo_d2[k]
								sel_worst = k

			nc = sel_count
			for t in sel_count:
				var j: int = topo_idx[t]
				if j < 0:
					continue
				topo_out[topo_base + t] = j
				var diff: Vector3 = pos_i - positions[j]
				var d2: float = diff.length_squared()
				var inv_d: float = 1.0 / sqrt(d2) if d2 > 1e-6 else 0.0
				var align: float = absf((head_i.x * diff.x + head_i.y * diff.y + head_i.z * diff.z) * inv_d)
				var flank_w: float = 1.0 + flank_bias * (1.0 - align)
				if d2 < sep_r2:
					var push: Vector3 = diff
					push.y *= 0.45
					var ang_sep: float = minf(inv_d, 1.0 / 0.12)
					sep += push.normalized() * ang_sep * flank_w
				var vj: Vector3 = velocities[j]
				var predicted: Vector3 = positions[j] + vj * lookahead
				ali += headings[j] * flank_w
				coh += predicted * flank_w
				speed_sum += vj.length() * flank_w
				if absf(diff.y) < home_y_sep:
					sep.y += signf(-diff.y) * 0.28 * flank_w
		else:
			if dense:
				var x0: int = maxi(0, cxi - min_x - 1)
				var x1: int = mini(gw - 1, cxi - min_x + 1)
				var z0: int = maxi(0, czi - min_z - 1)
				var z1: int = mini(gh - 1, czi - min_z + 1)
				for gz in range(z0, z1 + 1):
					var row_b: int = gz * gw
					for gx in range(x0, x1 + 1):
						var j: int = cell_head[row_b + gx]
						while j >= 0:
							if j != i:
								var diff: Vector3 = pos_i - positions[j]
								var d2: float = diff.length_squared()
								if d2 >= 1e-4:
									if d2 < sep_r2:
										var push: Vector3 = diff
										push.y *= 0.45
										sep += push.normalized() / maxf(sqrt(d2), 0.1)
									if species_hash[j] == sp_i and absf(diff.y) <= home_y_max:
										var dot_v: float = -(head_i.x * diff.x + head_i.y * diff.y + head_i.z * diff.z)
										if dot_v >= 0.0 or dot_v * dot_v <= _VIEW_DOT_SQ * d2:
											var vj: Vector3 = velocities[j]
											ali += headings[j]
											coh += positions[j] + vj * lookahead
											speed_sum += vj.length()
											nc += 1
											if absf(diff.y) < home_y_sep:
												sep.y += signf(-diff.y) * 0.28
							j = cell_next[j]
			else:
				for ox in _CELL_OFFS:
					var qx: int = cxi + ox
					for oz in _CELL_OFFS:
						var qz: int = czi + oz
						var b: int = ((qx * 73856093) ^ (qz * 19349663)) & _HASH_MASK
						var j: int = cell_head[b]
						while j >= 0:
							if j != i and cell_cx[j] == qx and cell_cz[j] == qz:
								var diff: Vector3 = pos_i - positions[j]
								var d2: float = diff.length_squared()
								if d2 >= 1e-4:
									if d2 < sep_r2:
										var push: Vector3 = diff
										push.y *= 0.45
										sep += push.normalized() / maxf(sqrt(d2), 0.1)
									if species_hash[j] == sp_i and absf(diff.y) <= home_y_max:
										var dot_v: float = -(head_i.x * diff.x + head_i.y * diff.y + head_i.z * diff.z)
										if dot_v >= 0.0 or dot_v * dot_v <= _VIEW_DOT_SQ * d2:
											var vj: Vector3 = velocities[j]
											ali += headings[j]
											coh += positions[j] + vj * lookahead
											speed_sum += vj.length()
											nc += 1
											if absf(diff.y) < home_y_sep:
												sep.y += signf(-diff.y) * 0.28
							j = cell_next[j]
		sep_out[out_i] = sep
		ali_out[out_i] = ali
		coh_out[out_i] = coh
		nc_out[out_i] = nc
		spd_out[out_i] = int(speed_sum * 1000.0)


static func topo_neighbors_store(fish_idx: int, slot: int, neighbor_idx: int) -> void:
	var flat: int = fish_idx * MindBoidsBuffer.N_TOPO + slot
	if flat >= 0 and flat < MindBoidsBuffer.topo_neighbors.size():
		MindBoidsBuffer.topo_neighbors[flat] = neighbor_idx


static func _buddy_topo_d2(fish_i: int, fish_j: int, d2: float) -> float:
	if fish_i < 0 or fish_j < 0 or fish_i >= MindBoidsBuffer.count or fish_j >= MindBoidsBuffer.count:
		return d2
	var fi: Node = MindBoidsBuffer.fish_refs[fish_i]
	var fj: Node = MindBoidsBuffer.fish_refs[fish_j]
	if fi != null and fj != null and fi.get("partner") == fj:
		return d2 * 0.72
	return d2


# Keep slot order, float32 distances and first-worst tie handling identical.
# Dense schools mostly reject candidates: those need only one comparison.
static func _insert_topo_cached(dists: PackedFloat32Array, indices: PackedInt32Array,
		selection: Vector2i, d2: float, j: int) -> Vector2i:
	var count: int = selection.x
	var worst: int = selection.y
	if count < MindBoidsBuffer.N_TOPO:
		dists[count] = d2
		indices[count] = j
		if dists[count] > dists[worst]:
			worst = count
		return Vector2i(count + 1, worst)
	if d2 >= dists[worst]:
		return selection
	dists[worst] = d2
	indices[worst] = j
	worst = 0
	for k in range(1, MindBoidsBuffer.N_TOPO):
		if dists[k] > dists[worst]:
			worst = k
	return Vector2i(count, worst)


static func _flank_weight(head: Vector3, to_neighbor: Vector3) -> float:
	if to_neighbor.length_squared() < 1e-6:
		return 1.0
	var align: float = absf(head.normalized().dot(to_neighbor.normalized()))
	return 1.0 + MindBoidsBuffer.flank_bias * (1.0 - align)


static func _build_index_grid(n: int) -> Dictionary:
	var grid: Dictionary = {}
	var inv_cell: float = 1.0 / CELL_SIZE
	for i in n:
		var p: Vector3 = MindBoidsBuffer.positions[i]
		var cell := Vector2i(int(floor(p.x * inv_cell)), int(floor(p.z * inv_cell)))
		if grid.has(cell):
			(grid[cell] as Array).append(i)
		else:
			grid[cell] = [i]
	return grid


static func _pack_positions(n: int) -> PackedByteArray:
	var buf := PackedFloat32Array()
	buf.resize(n * 4)
	for i in n:
		var p: Vector3 = MindBoidsBuffer.positions[i]
		buf[i * 4 + 0] = p.x
		buf[i * 4 + 1] = p.y
		buf[i * 4 + 2] = p.z
		buf[i * 4 + 3] = MindBoidsBuffer.separation_radii[i]
	return buf.to_byte_array()


static func _pack_vec4(src: PackedVector3Array, n: int) -> PackedByteArray:
	var buf := PackedFloat32Array()
	buf.resize(n * 4)
	for i in n:
		var v: Vector3 = src[i]
		buf[i * 4 + 0] = v.x
		buf[i * 4 + 1] = v.y
		buf[i * 4 + 2] = v.z
		buf[i * 4 + 3] = 0.0
	return buf.to_byte_array()


static func _pack_meta(n: int) -> PackedByteArray:
	var buf := PackedFloat32Array()
	buf.resize(n * 4)
	for i in n:
		buf[i * 4 + 0] = MindBoidsBuffer.home_y_radii[i]
		buf[i * 4 + 1] = MindBoidsBuffer.lead_scores[i]
		buf[i * 4 + 2] = 0.0
		buf[i * 4 + 3] = 0.0
	return buf.to_byte_array()


static func _zero_vec4(n: int) -> PackedByteArray:
	var buf := PackedFloat32Array()
	buf.resize(n * 4)
	buf.fill(0.0)
	return buf.to_byte_array()


static func _unpack_gpu_results(sep_rid: RID, ali_rid: RID, coh_rid: RID, stats_rid: RID, n: int) -> void:
	var sep_f := _rd.buffer_get_data(sep_rid).to_float32_array()
	var ali_f := _rd.buffer_get_data(ali_rid).to_float32_array()
	var coh_f := _rd.buffer_get_data(coh_rid).to_float32_array()
	var stats_i := _rd.buffer_get_data(stats_rid).to_int32_array()
	for i in n:
		MindBoidsBuffer.sep_accum[i] = Vector3(sep_f[i * 4], sep_f[i * 4 + 1], sep_f[i * 4 + 2])
		MindBoidsBuffer.ali_accum[i] = Vector3(ali_f[i * 4], ali_f[i * 4 + 1], ali_f[i * 4 + 2])
		MindBoidsBuffer.coh_center[i] = Vector3(coh_f[i * 4], coh_f[i * 4 + 1], coh_f[i * 4 + 2])
		MindBoidsBuffer.neighbor_counts[i] = stats_i[i * 4]
		MindBoidsBuffer.school_speed_milli[i] = stats_i[i * 4 + 1]


static func smoke_ok() -> bool:
	MindBoidsBuffer.reset_for_test()
	var parent := Node3D.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.root.add_child(parent)
	var a := Fish.new()
	parent.add_child(a)
	a.id = "boid_a"
	a.species = "glassdart"
	a.position = Vector3.ZERO
	a.heading = Vector3.FORWARD
	a.velocity = Vector3(0.1, 0.0, 0.0)
	var b := Fish.new()
	parent.add_child(b)
	b.id = "boid_b"
	b.species = "glassdart"
	b.position = Vector3(0.8, 0.0, 0.0)
	b.heading = Vector3.FORWARD
	b.velocity = Vector3(0.1, 0.0, 0.0)
	MindBoidsBuffer.capture([a, b], 1)
	run()
	var ok: bool = MindBoidsBuffer.backend != "none" \
		and MindBoidsBuffer.neighbor_counts[0] >= 1 \
		and MindBoidsBuffer.neighbor_counts[1] >= 1
	if tree != null and is_instance_valid(parent):
		parent.queue_free()
	return ok
