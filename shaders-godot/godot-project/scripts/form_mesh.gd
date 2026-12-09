# VISUAL_TRUTH_500 #010 — procedural form meshes (SurfaceTool, face-budgeted).
class_name FormMesh
extends RefCounted

const MAX_FACES_PER_PROP: int = 512


static func superellipsoid(
		radii: Vector3,
		e1: float,
		e2: float,
		stacks: int = 8,
		slices: int = 12,
	) -> ArrayMesh:
	var dims := _clamp_lat_long(stacks, slices)
	stacks = dims.x
	slices = dims.y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var next_i: Array = [0]
	var ring: Array = []
	ring.resize(slices + 1)
	for si in stacks + 1:
		var vt: float = float(si) / float(stacks)
		var eta: float = lerpf(-PI * 0.5, PI * 0.5, vt)
		var row: PackedInt32Array = PackedInt32Array()
		row.resize(slices + 1)
		for sj in slices + 1:
			var ws: float = float(sj) / float(slices)
			var omega: float = lerpf(-PI, PI, ws)
			var pos := _superellipsoid_point(radii, e1, e2, eta, omega)
			row[sj] = _add_vertex(st, next_i, pos)
		if si > 0:
			for sj in slices:
				var i00: int = ring[sj]
				var i01: int = ring[sj + 1]
				var i10: int = row[sj]
				var i11: int = row[sj + 1]
				st.add_index(i00)
				st.add_index(i10)
				st.add_index(i11)
				st.add_index(i00)
				st.add_index(i11)
				st.add_index(i01)
		ring = row
	st.generate_normals()
	return st.commit()


static func rounded_prism(size: Vector3, bevel: float = 0.08, segments: int = 8) -> ArrayMesh:
	size = size.abs()
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var r: float = clampf(bevel, 0.001, minf(hx, minf(hy, hz)) * 0.98)
	segments = _clamp_rounded_prism_segments(segments, size, r)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var next_i: Array = [0]

	# Six flat faces (axis-aligned rectangles inset by the bevel radius).
	_add_quad(st, next_i,
		Vector3(-hx + r, hy, -hz + r), Vector3(hx - r, hy, -hz + r),
		Vector3(hx - r, hy, hz - r), Vector3(-hx + r, hy, hz - r))
	_add_quad(st, next_i,
		Vector3(-hx + r, -hy, hz - r), Vector3(hx - r, -hy, hz - r),
		Vector3(hx - r, -hy, -hz + r), Vector3(-hx + r, -hy, -hz + r))
	_add_quad(st, next_i,
		Vector3(-hx + r, -hy + r, hz), Vector3(hx - r, -hy + r, hz),
		Vector3(hx - r, hy - r, hz), Vector3(-hx + r, hy - r, hz))
	_add_quad(st, next_i,
		Vector3(hx - r, -hy + r, -hz), Vector3(-hx + r, -hy + r, -hz),
		Vector3(-hx + r, hy - r, -hz), Vector3(hx - r, hy - r, -hz))
	_add_quad(st, next_i,
		Vector3(hx, -hy + r, -hz + r), Vector3(hx, hy - r, -hz + r),
		Vector3(hx, hy - r, hz - r), Vector3(hx, -hy + r, hz - r))
	_add_quad(st, next_i,
		Vector3(-hx, -hy + r, hz - r), Vector3(-hx, hy - r, hz - r),
		Vector3(-hx, hy - r, -hz + r), Vector3(-hx, -hy + r, -hz + r))

	var edge_x: int = _edge_steps(size.x - 2.0 * r, r, segments)
	var edge_y: int = _edge_steps(size.y - 2.0 * r, r, segments)
	var edge_z: int = _edge_steps(size.z - 2.0 * r, r, segments)

	# Twelve quarter-cylinder edge strips (one per box edge).
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_edge_x(st, next_i, hx, hy, hz, r, segments, edge_x, Vector2(sy, sz))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_edge_y(st, next_i, hx, hy, hz, r, segments, edge_y, Vector2(sx, sz))
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			_add_edge_z(st, next_i, hx, hy, hz, r, segments, edge_z, Vector2(sx, sy))

	# Eight spherical-corner octants.
	_add_corner_octant(st, next_i, hx, hy, hz, r, segments, Vector3(1.0, 1.0, 1.0))
	_add_corner_octant(st, next_i, hx, hy, hz, r, segments, Vector3(1.0, 1.0, -1.0))
	_add_corner_octant(st, next_i, hx, hy, hz, r, segments, Vector3(1.0, -1.0, 1.0))
	_add_corner_octant(st, next_i, hx, hy, hz, r, segments, Vector3(1.0, -1.0, -1.0))
	_add_corner_octant(st, next_i, hx, hy, hz, r, segments, Vector3(-1.0, 1.0, 1.0))
	_add_corner_octant(st, next_i, hx, hy, hz, r, segments, Vector3(-1.0, 1.0, -1.0))
	_add_corner_octant(st, next_i, hx, hy, hz, r, segments, Vector3(-1.0, -1.0, 1.0))
	_add_corner_octant(st, next_i, hx, hy, hz, r, segments, Vector3(-1.0, -1.0, -1.0))

	st.generate_normals()
	return st.commit()


static func torus_ring(
		major_r: float,
		minor_r: float,
		major_seg: int = 16,
		minor_seg: int = 8,
	) -> ArrayMesh:
	var dims := _clamp_lat_long(major_seg, minor_seg)
	major_seg = dims.x
	minor_seg = dims.y
	major_r = maxf(major_r, minor_r * 1.01)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var next_i: Array = [0]
	var ring: Array = []
	ring.resize(minor_seg + 1)
	for ui in major_seg + 1:
		var ut: float = float(ui) / float(major_seg)
		var theta: float = ut * TAU
		var cos_t: float = cos(theta)
		var sin_t: float = sin(theta)
		var row: PackedInt32Array = PackedInt32Array()
		row.resize(minor_seg + 1)
		for vi in minor_seg + 1:
			var vt: float = float(vi) / float(minor_seg)
			var phi: float = vt * TAU
			var cos_p: float = cos(phi)
			var sin_p: float = sin(phi)
			var ring_r: float = major_r + minor_r * cos_p
			var pos := Vector3(ring_r * cos_t, minor_r * sin_p, ring_r * sin_t)
			row[vi] = _add_vertex(st, next_i, pos)
		if ui > 0:
			for vi in minor_seg:
				var i00: int = ring[vi]
				var i01: int = ring[vi + 1]
				var i10: int = row[vi]
				var i11: int = row[vi + 1]
				st.add_index(i00)
				st.add_index(i10)
				st.add_index(i11)
				st.add_index(i00)
				st.add_index(i11)
				st.add_index(i01)
		ring = row
	st.generate_normals()
	return st.commit()


static func triangle_face_count(mesh: ArrayMesh) -> int:
	if mesh == null or mesh.get_surface_count() == 0:
		return 0
	var arrays: Array = mesh.surface_get_arrays(0)
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	if idx is PackedInt32Array:
		return int(idx.size() / 3)
	return 0


static func _add_vertex(st: SurfaceTool, next_i: Array, pos: Vector3) -> int:
	var idx: int = int(next_i[0])
	st.add_vertex(pos)
	next_i[0] = idx + 1
	return idx


static func _clamp_lat_long(stacks: int, slices: int) -> Vector2i:
	stacks = maxi(stacks, 2)
	slices = maxi(slices, 3)
	while stacks * slices * 2 > MAX_FACES_PER_PROP:
		if stacks >= slices:
			stacks -= 1
		else:
			slices -= 1
		if stacks < 2 or slices < 3:
			break
	return Vector2i(stacks, slices)


static func _edge_steps(span: float, bevel: float, segments: int) -> int:
	if span <= bevel * 0.25:
		return 1
	return clampi(maxi(1, int(round(span / maxf(bevel * 2.0, 0.001)))), 1, segments * 2)


static func _clamp_rounded_prism_segments(segments: int, size: Vector3, bevel: float) -> int:
	segments = clampi(segments, 2, 32)
	while segments >= 2:
		var ex: int = _edge_steps(size.x - 2.0 * bevel, bevel, segments)
		var ey: int = _edge_steps(size.y - 2.0 * bevel, bevel, segments)
		var ez: int = _edge_steps(size.z - 2.0 * bevel, bevel, segments)
		var faces: int = 12
		faces += 4 * segments * ex * 2
		faces += 4 * segments * ey * 2
		faces += 4 * segments * ez * 2
		faces += 8 * segments * segments * 2
		if faces <= MAX_FACES_PER_PROP:
			return segments
		segments -= 1
	return 2


static func _signed_pow(base: float, exponent: float) -> float:
	var b: float = absf(base)
	if b <= 0.000001:
		return 0.0
	return signf(base) * pow(b, exponent)


static func _superellipsoid_point(
		radii: Vector3,
		e1: float,
		e2: float,
		eta: float,
		omega: float,
	) -> Vector3:
	var cos_eta: float = cos(eta)
	var sin_eta: float = sin(eta)
	var cos_omega: float = cos(omega)
	var sin_omega: float = sin(omega)
	var x: float = radii.x * _signed_pow(cos_eta, e1) * _signed_pow(cos_omega, e2)
	var y: float = radii.y * _signed_pow(cos_eta, e1) * _signed_pow(sin_omega, e2)
	var z: float = radii.z * _signed_pow(sin_eta, e1)
	return Vector3(x, y, z)


static func _add_quad(
		st: SurfaceTool,
		next_i: Array,
		a: Vector3,
		b: Vector3,
		c: Vector3,
		d: Vector3,
	) -> void:
	var ia: int = _add_vertex(st, next_i, a)
	var ib: int = _add_vertex(st, next_i, b)
	var ic: int = _add_vertex(st, next_i, c)
	var id: int = _add_vertex(st, next_i, d)
	st.add_index(ia)
	st.add_index(ib)
	st.add_index(ic)
	st.add_index(ia)
	st.add_index(ic)
	st.add_index(id)


static func _add_edge_x(
		st: SurfaceTool,
		next_i: Array,
		hx: float,
		hy: float,
		hz: float,
		r: float,
		arc_seg: int,
		span_seg: int,
		yz_sign: Vector2,
	) -> void:
	var y0: float = yz_sign.x * (hy - r)
	var z0: float = yz_sign.y * (hz - r)
	var ring: Array = []
	ring.resize(arc_seg + 1)
	for ti in span_seg + 1:
		var xt: float = float(ti) / float(span_seg)
		var x: float = lerpf(-hx + r, hx - r, xt)
		var row: PackedInt32Array = PackedInt32Array()
		row.resize(arc_seg + 1)
		for ai in arc_seg + 1:
			var at: float = float(ai) / float(arc_seg)
			var ang: float = at * PI * 0.5
			var y: float = y0 + yz_sign.x * r * sin(ang)
			var z: float = z0 + yz_sign.y * r * cos(ang)
			row[ai] = _add_vertex(st, next_i, Vector3(x, y, z))
		if ti > 0:
			for ai in arc_seg:
				var i00: int = ring[ai]
				var i01: int = ring[ai + 1]
				var i10: int = row[ai]
				var i11: int = row[ai + 1]
				st.add_index(i00)
				st.add_index(i10)
				st.add_index(i11)
				st.add_index(i00)
				st.add_index(i11)
				st.add_index(i01)
		ring = row


static func _add_edge_y(
		st: SurfaceTool,
		next_i: Array,
		hx: float,
		hy: float,
		hz: float,
		r: float,
		arc_seg: int,
		span_seg: int,
		xz_sign: Vector2,
	) -> void:
	var x0: float = xz_sign.x * (hx - r)
	var z0: float = xz_sign.y * (hz - r)
	var ring: Array = []
	ring.resize(arc_seg + 1)
	for ti in span_seg + 1:
		var yt: float = float(ti) / float(span_seg)
		var y: float = lerpf(-hy + r, hy - r, yt)
		var row: PackedInt32Array = PackedInt32Array()
		row.resize(arc_seg + 1)
		for ai in arc_seg + 1:
			var at: float = float(ai) / float(arc_seg)
			var ang: float = at * PI * 0.5
			var x: float = x0 + xz_sign.x * r * sin(ang)
			var z: float = z0 + xz_sign.y * r * cos(ang)
			row[ai] = _add_vertex(st, next_i, Vector3(x, y, z))
		if ti > 0:
			for ai in arc_seg:
				var i00: int = ring[ai]
				var i01: int = ring[ai + 1]
				var i10: int = row[ai]
				var i11: int = row[ai + 1]
				st.add_index(i00)
				st.add_index(i10)
				st.add_index(i11)
				st.add_index(i00)
				st.add_index(i11)
				st.add_index(i01)
		ring = row


static func _add_edge_z(
		st: SurfaceTool,
		next_i: Array,
		hx: float,
		hy: float,
		hz: float,
		r: float,
		arc_seg: int,
		span_seg: int,
		xy_sign: Vector2,
	) -> void:
	var x0: float = xy_sign.x * (hx - r)
	var y0: float = xy_sign.y * (hy - r)
	var ring: Array = []
	ring.resize(arc_seg + 1)
	for ti in span_seg + 1:
		var zt: float = float(ti) / float(span_seg)
		var z: float = lerpf(-hz + r, hz - r, zt)
		var row: PackedInt32Array = PackedInt32Array()
		row.resize(arc_seg + 1)
		for ai in arc_seg + 1:
			var at: float = float(ai) / float(arc_seg)
			var ang: float = at * PI * 0.5
			var x: float = x0 + xy_sign.x * r * sin(ang)
			var y: float = y0 + xy_sign.y * r * cos(ang)
			row[ai] = _add_vertex(st, next_i, Vector3(x, y, z))
		if ti > 0:
			for ai in arc_seg:
				var i00: int = ring[ai]
				var i01: int = ring[ai + 1]
				var i10: int = row[ai]
				var i11: int = row[ai + 1]
				st.add_index(i00)
				st.add_index(i10)
				st.add_index(i11)
				st.add_index(i00)
				st.add_index(i11)
				st.add_index(i01)
		ring = row


static func _add_corner_octant(
		st: SurfaceTool,
		next_i: Array,
		hx: float,
		hy: float,
		hz: float,
		r: float,
		seg: int,
		oct: Vector3,
	) -> void:
	var cx: float = oct.x * (hx - r)
	var cy: float = oct.y * (hy - r)
	var cz: float = oct.z * (hz - r)
	var ring: Array = []
	ring.resize(seg + 1)
	for ui in seg + 1:
		var ut: float = float(ui) / float(seg)
		var u: float = ut * PI * 0.5
		var row: PackedInt32Array = PackedInt32Array()
		row.resize(seg + 1)
		for vi in seg + 1:
			var vt: float = float(vi) / float(seg)
			var v: float = vt * PI * 0.5
			var dir := Vector3(
				oct.x * sin(u) * cos(v),
				oct.y * cos(u) * cos(v),
				oct.z * sin(u) * sin(v))
			dir = dir.normalized()
			row[vi] = _add_vertex(st, next_i, Vector3(cx, cy, cz) + dir * r)
		if ui > 0:
			for vi in seg:
				var i00: int = ring[vi]
				var i01: int = ring[vi + 1]
				var i10: int = row[vi]
				var i11: int = row[vi + 1]
				st.add_index(i00)
				st.add_index(i10)
				st.add_index(i11)
				st.add_index(i00)
				st.add_index(i11)
				st.add_index(i01)
		ring = row