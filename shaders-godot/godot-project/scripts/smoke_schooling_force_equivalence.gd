extends SceneTree

# The schooling pass is optimised (flat grid, worker chunks, cached worst slot).
# Two independent answers keep it honest:
#   - _reference() below, the rules written out with no grid and no caching;
#   - the recording from before the optimisations (dev/fixtures), wherever that
#     code was right. In groups of 64 or fewer it could count one neighbour
#     twice, so those rows only have to agree on who the neighbours are.
# Slot order is not part of the contract: every reader treats the slots as a set.

const Fixture = preload("res://scripts/schooling_fixture_test_stub.gd")
const BASELINE: String = "res://dev/fixtures/schooling_cpu_baseline.json"
const FORCE_EPS: float = 0.0001
const COUNT_COL: int = 9
const SPEED_COL: int = 10
const SLOT_COL: int = 11


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_schooling_force_equivalence")
	var recorded: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BASELINE))
	var duplicated: int = 0
	for count in [16, 64, 128, 256]:
		Fixture.prepare(count)
		MindBoidsCompute._cpu_dispatch(count)
		var got: Array = Fixture.snapshot()
		var old: Array = recorded[str(count)]
		t.equals(got.size(), old.size(), "fixture fish count %d" % count)
		for i in count:
			var label: String = "%d/%d" % [count, i]
			var slots: Array = _slots(got[i])
			t.equals(_unique(slots).size(), slots.size(), "no neighbour counted twice %s" % label)
			_check_row(t, got[i], _reference(i, count), "reference " + label)
			var old_slots: Array = _slots(old[i])
			if _unique(old_slots).size() == old_slots.size():
				_check_row(t, got[i], old[i], "recording " + label)
			else:
				duplicated += 1
				for j in _unique(old_slots):
					t.check(slots.has(j), "recording %s kept neighbour %d" % [label, j])
		Fixture.release()
	t.equals(duplicated, 40, "only the known double-counted rows skip the recorded forces")
	_check_selector(t)
	quit(t.finish())


func _check_row(t: TestSupport.Suite, got: Array, want: Array, label: String) -> void:
	for k in COUNT_COL:
		t.approx(got[k], want[k], "force %s/%d" % [label, k], FORCE_EPS)
	t.equals(int(got[COUNT_COL]), int(want[COUNT_COL]), "neighbour count %s" % label)
	# Truncated to whole millimetres, so summing in another order can move it by one.
	t.check(absi(int(got[SPEED_COL]) - int(want[SPEED_COL])) <= 1, "school speed %s" % label)
	t.equals(_slots(got), _slots(want), "neighbours %s" % label)


func _slots(row: Array) -> Array:
	var out: Array = []
	for k in range(SLOT_COL, SLOT_COL + MindBoidsBuffer.N_TOPO):
		if int(row[k]) >= 0:
			out.append(int(row[k]))
	out.sort()
	return out


func _unique(values: Array) -> Array:
	var seen: Dictionary = {}
	for v in values:
		seen[v] = true
	return seen.keys()


# One fish, straight from the rules: every pair tested, neighbours fully sorted.
func _reference(i: int, n: int) -> Array:
	var pos: Vector3 = MindBoidsBuffer.positions[i]
	var head: Vector3 = MindBoidsBuffer.headings[i].normalized()
	var home_y: float = MindBoidsBuffer.home_y_radii[i]
	var sep_r: float = MindBoidsBuffer.separation_radii[i]
	var topo: bool = MindBoidsBuffer.uses_topo_at(i)
	var partner: Node = MindBoidsBuffer.fish_refs[i].partner
	var sep := Vector3.ZERO
	var seen: Array = []
	for j in n:
		var other: Vector3 = MindBoidsBuffer.positions[j]
		var diff: Vector3 = pos - other
		var d2: float = diff.length_squared()
		if j == i or d2 < 1e-4:
			continue
		if topo:
			if d2 > MindBoidsBuffer.MAX_CANDIDATE_R2:
				continue
		elif absi(_cell(pos.x) - _cell(other.x)) > 1 or absi(_cell(pos.z) - _cell(other.z)) > 1:
			continue
		var same: bool = MindBoidsBuffer.species_hash[j] == MindBoidsBuffer.species_hash[i]
		# Topological swimmers push off their own kind below, weighted by flank.
		if d2 < sep_r * sep_r and not (topo and same):
			sep += _push(diff) / maxf(sqrt(d2), 0.1)
		if not same or absf(diff.y) > home_y * 2.4:
			continue
		if head.dot((-diff).normalized()) < MindBoidsBuffer.VIEW_DOT:
			continue
		var rank: float = d2 * (0.72 if MindBoidsBuffer.fish_refs[j] == partner else 1.0)
		seen.append([rank, j])
	if topo:
		seen.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		seen.resize(mini(seen.size(), MindBoidsBuffer.N_TOPO))
	var ali := Vector3.ZERO
	var coh := Vector3.ZERO
	var speed: float = 0.0
	for entry in seen:
		var j: int = entry[1]
		var diff: Vector3 = pos - MindBoidsBuffer.positions[j]
		var d: float = diff.length()
		var w: float = 1.0
		if topo:
			w += MindBoidsBuffer.flank_bias * (1.0 - absf(head.dot(diff / d)))
			if d < sep_r:
				sep += _push(diff) / maxf(d, 0.12) * w
		ali += MindBoidsBuffer.headings[j] * w
		coh += (MindBoidsBuffer.positions[j]
			+ MindBoidsBuffer.velocities[j] * MindBoidsBuffer.LOOKAHEAD) * w
		speed += MindBoidsBuffer.velocities[j].length() * w
		if absf(diff.y) < home_y * 0.85:
			sep.y += signf(-diff.y) * 0.28 * w
	var row: Array = [sep.x, sep.y, sep.z, ali.x, ali.y, ali.z, coh.x, coh.y, coh.z,
		seen.size(), int(speed * 1000.0)]
	for slot in MindBoidsBuffer.N_TOPO:
		row.append(int(seen[slot][1]) if topo and slot < seen.size() else -1)
	return row


func _cell(v: float) -> int:
	return floori(v / MindBoidsCompute.CELL_SIZE)


func _push(diff: Vector3) -> Vector3:
	return Vector3(diff.x, diff.y * 0.45, diff.z).normalized()


func _check_selector(t: TestSupport.Suite) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 314159
	for stream in 32:
		var reference := PackedFloat32Array()
		reference.resize(MindBoidsBuffer.N_TOPO)
		var actual := reference.duplicate()
		var ref_indices := PackedInt32Array()
		ref_indices.resize(MindBoidsBuffer.N_TOPO)
		var indices := ref_indices.duplicate()
		var selection := Vector2i.ZERO
		var count: int = 0
		for candidate in 160:
			# Repeated ties, sub-float32 differences and partner-weighted distances.
			var distance: float = rng.randi_range(0, 36) + (1e-8 if candidate % 7 == 0 else 0.0)
			if candidate % 4 == 0:
				distance *= 0.72
			if count < MindBoidsBuffer.N_TOPO:
				reference[count] = distance
				ref_indices[count] = candidate
				count += 1
			else:
				var worst: int = 0
				for k in range(1, MindBoidsBuffer.N_TOPO):
					if reference[k] > reference[worst]:
						worst = k
				if distance < reference[worst]:
					reference[worst] = distance
					ref_indices[worst] = candidate
			selection = MindBoidsCompute._insert_topo_cached(actual, indices, selection, distance, candidate)
			t.check(selection.x == count and actual == reference and indices == ref_indices,
				"cached selection preserves ties and slots %d/%d" % [stream, candidate])
