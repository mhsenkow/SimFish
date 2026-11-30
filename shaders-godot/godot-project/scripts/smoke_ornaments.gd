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
	quit(t.finish())
