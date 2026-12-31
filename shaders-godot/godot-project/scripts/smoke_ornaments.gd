extends SceneTree

# BEAUTY_2000 1561–1575 — ornament meshes carry the details the backlog names.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ornaments")
	var ids: Array[String] = [
		"boulder", "pebble", "arch", "torii", "castle", "treasure", "shipwreck",
		"ruin_column", "cave_mouth", "amphora", "crystal_spire", "anchor",
		"pumpkin", "gift_box", "blossom_tree",
	]
	for id in ids:
		var node: Node3D = AquascapeObjectMeshes.spawn(id, {"stone_kind": "slate"})
		t.check(node.get_child_count() >= 3, "%s has a built shape" % id)
		node.free()
	var ridge: Node3D = AquascapeObjectMeshes.spawn("boulder", {"stone_kind": "grey_ridge"})
	var slate: Node3D = AquascapeObjectMeshes.spawn("boulder", {"stone_kind": "slate"})
	var ridge_h: float = (ridge.get_child(0).mesh as BoxMesh).size.y
	var slate_h: float = (slate.get_child(0).mesh as BoxMesh).size.y
	t.check(slate_h < ridge_h, "a slate boulder is flatter than a ridge")
	ridge.free()
	slate.free()
	var gift: Node3D = AquascapeObjectMeshes.spawn("gift_box")
	t.check(AquascapeObjectMeshes.open_gift(gift), "a gift opens once")
	t.check(not AquascapeObjectMeshes.open_gift(gift), "and stays open")
	var lid: Node3D = gift.get_node("Lid") as Node3D
	t.check(lid.rotation.x < -0.4, "the lid tilts open")
	gift.free()
	var arch: Node3D = AquascapeObjectMeshes.spawn("arch")
	var opening: float = AquascapeObjectMeshes.footprint("arch").x
	t.check(opening > 1.4, "the arch is wide enough to swim through")
	arch.free()
	for id in ["stone_lantern", "buddha_statue", "emerald_horse", "bronze_snail", "porcelain_crane", "lotus_lamp"]:
		t.check(not AquascapeObjectLibrary.voxels_for(id).is_empty(), "%s has blueprint cells" % id)
		var statue := AquascapeObjectMeshes.spawn(id)
		var footprint := AquascapeObjectMeshes.footprint(id)
		var bounds := AABB(Vector3(-0.5 * footprint.x, 0, -0.5 * footprint.z), footprint).grow(0.0001)
		var contained := true
		var pieces: Array[AABB] = []
		for part: MeshInstance3D in statue.get_children():
			pieces.append(part.transform * part.get_aabb())
			for vertex in part.mesh.get_faces():
				if not bounds.has_point(part.transform * vertex):
					contained = false
		t.check(contained, "%s fits its placement preview even at rotated extremities" % id)
		# Flood from the base to catch isolated trim or detached limbs.
		var connected: Array[AABB] = [pieces.pop_front()]
		for current in connected:
			for i in range(pieces.size() - 1, -1, -1):
				if current.grow(0.0001).intersects(pieces[i]):
					connected.append(pieces.pop_at(i))
		t.check(pieces.is_empty(), "%s has no floating details" % id)
		if id == "stone_lantern":
			var light := statue.get_node("Light") as MeshInstance3D
			var roof := statue.get_node("Eaves") as MeshInstance3D
			t.check(light.material_override is StandardMaterial3D and light.material_override.emission_enabled,
				"lantern still lights its four windows")
			t.check(roof.get_aabb().size.x > light.get_aabb().size.x * 2.0, "wide overhanging eaves")
		if id == "emerald_horse":
			var hoof_count := 0
			for piece in connected:
				if piece.position.y < 0.16 and piece.end.y > 0.16:
					hoof_count += 1
			t.equals(hoof_count, 2, "two separate hind hooves support the rearing horse")
		statue.free()
	quit(t.finish())
