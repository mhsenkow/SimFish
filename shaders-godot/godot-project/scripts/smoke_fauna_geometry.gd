extends SceneTree

const Shell = preload("res://scripts/snail_shell.gd")

func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_fauna_geometry")
	for shape in 6:
		var fish := Fish.new()
		root.add_child(fish)
		fish.init_genome({"tail_shape": shape, "fin_length_factor": 2.4, "finnage": 1.8, "head_proportion": 1.0})
		fish.set_process(false)
		var tail_boxes: Array[AABB] = []
		var skull: Array[AABB] = []
		for h in fish.get("_cached_meshes"):
			if h.batch.mmi.get_parent() == fish.get("_head_pivot") and is_zero_approx(h.local_pos.x):
				skull.append(_handle_box(h))
		var eyes: int = 0
		for h in fish.get("_cached_meshes"):
			var parent: Node = h.batch.mmi.get_parent()
			var box: AABB = _handle_box(h)
			if parent.name in ["PecLeft", "PecRight", "DorsalPivot", "AnalPivot"]:
				t.approx(fposmod(h.custom_data.r, 1.0), 0.72,
					"%s receives the fin-flutter shader weight" % parent.name)
			if parent == fish.get("_tail_pivot"):
				tail_boxes.append(box)
			# Each eye has its own pivot under the head (#297) so gaze can turn
			# the pupil without yawing the skull. The pupil sits at the pivot's
			# origin; the catchlight rides the same pivot, offset.
			if (parent == fish.get("_eye_left_pivot") or parent == fish.get("_eye_right_pivot")) \
					and h.local_pos.is_zero_approx():
				eyes += 1
				var eye_pivot: Node3D = parent
				t.check(eye_pivot.get_parent() == fish.get("_head_pivot"),
					"the eye pivot hangs off the head")
				# Half-width of the skull right where the eye sits.
				var skin: float = 0.0
				for part in skull:
					if part.has_point(Vector3(0.0, eye_pivot.position.y, eye_pivot.position.z)):
						skin = maxf(skin, part.size.x * 0.5)
				t.check(skin > 0.0, "the pupil sits on the head, not ahead of or above it")
				t.check(absf(eye_pivot.position.x) + box.size.x * 0.5 > skin,
					"pupil protrudes from the head surface")
		t.equals(eyes, 2, "both pupils exist")
		t.check(_connected(tail_boxes), "tail shape %d has a connected peduncle and fin membrane" % shape)
		fish.free()

	for plan in ["caridean", "crab", "lobster", "mantis"]:
		for length in [0.65, 2.0]:
			var shrimp := Shrimp.new()
			root.add_child(shrimp)
			shrimp.maturity = Shrimp.MATURITY_ADULT
			shrimp.init_genome({"body_shape": plan, "body_length_factor": length})
			shrimp.set_process(false)
			var antenna: Node3D = shrimp.get("_antenna_pivot")
			var head_z: float = shrimp.call("_head_eye_z", shrimp.adult_voxel_scale, shrimp.body_length_factor)
			t.approx(antenna.position.z, head_z - shrimp.adult_voxel_scale * 0.1,
				"%s antennae follow head length %.2f" % [plan, length])
			shrimp.free()

	var library_script: GDScript = load("res://scripts/library_panel.gd")
	var library: PanelContainer = library_script.new()
	for shape in ["trochus", "tower", "ramshorn", "turbo"]:
		var g: Dictionary = {"shell_shape": shape, "spire_height": 2.0, "whorl_count": 5}
		var boxes: Array[AABB] = []
		var shell_boxes: Array[AABB] = []
		var host := Node3D.new()
		var foot := Node3D.new()
		var record := func(into: Array[AABB], pos: Vector3, size_v: Vector3) -> void:
			var mesh_size: Vector3 = VoxelMat.get_box(size_v).size
			into.append(AABB(pos - mesh_size * 0.5, mesh_size))
		Shell.build(host, g, func(parent: Node3D, pos: Vector3, size_v: Vector3, _color: Color):
			record.call(boxes, parent.transform * pos, size_v))
		# Continuity concerns the shell alone, so give the foot, its tentacles and
		# eyes a parent of their own and leave them out.
		Shell.build(host, g, func(parent: Node3D, pos: Vector3, size_v: Vector3, _color: Color):
			if parent == host:
				record.call(shell_boxes, pos, size_v), foot)
		foot.free()
		t.check(_connected(shell_boxes), "%s whorls stay connected at maximum spire height" % shape)
		var preview := Node3D.new()
		library.call("_build_preview_snail_shell", preview, g)
		# The two eyes now share a mobile pivot with the tentacles. Flatten
		# in emission order so their offsets are checked in model coordinates.
		var stalks := preview.get_node_or_null("EyeStalks")
		t.check(stalks != null and stalks.get_child_count() == 8,
			"%s has one pair of segmented tentacles with eyes and highlights" % shape)
		var actual: Array[AABB] = []
		for child: Node3D in preview.get_children():
			if child is MeshInstance3D:
				record.call(actual, child.position, child.mesh.size)
			else:
				t.check(child == stalks, "%s has only the shared stalk pivot" % shape)
				for mesh: MeshInstance3D in child.get_children():
					record.call(actual, child.transform * mesh.position, mesh.mesh.size)
		t.equals(actual.size(), boxes.size(), "%s has no duplicate or missing preview voxels" % shape)
		for i in mini(actual.size(), boxes.size()):
			t.check(actual[i].is_equal_approx(boxes[i]),
				"%s preview box %d matches live geometry" % [shape, i])
		preview.free()
		host.free()
	library.free()
	quit(t.finish())

func _handle_box(h: Variant) -> AABB:
	var xform: Transform3D = h.transform
	var size_v := Vector3(xform.basis.x.length(), xform.basis.y.length(), xform.basis.z.length())
	return AABB(xform.origin - size_v * 0.5, size_v)

func _connected(boxes: Array[AABB]) -> bool:
	if boxes.is_empty():
		return false
	var reached: Array[int] = [0]
	var cursor: int = 0
	while cursor < reached.size():
		var current: AABB = boxes[reached[cursor]].grow(0.0001)
		for i in boxes.size():
			if i not in reached and current.intersects(boxes[i]):
				reached.append(i)
		cursor += 1
	return reached.size() == boxes.size()
