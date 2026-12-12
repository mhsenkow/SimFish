extends SceneTree

# PA-B10 lily slice (A12 I12.a–b / A42 I42.h): rhizome unit foundation +
# depth-matched petiole rebuild. Motion (bob) must keep working.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_lily_rhizome")
	var host := Node3D.new()
	host.name = "LilyRhizomeHost"
	root.add_child(host)

	var water_y: float = 6.5
	var substrate_y: float = 1.6
	var pad := LilyPad.new()
	host.add_child(pad)
	await process_frame
	pad.init_at(Vector3(0.0, water_y - 0.1, 0.0), substrate_y)

	t.check(pad.get_node_or_null("Rhizome") != null, "rhizome node exists")
	t.check(pad.get_node_or_null("Petiole") != null, "petiole holder exists")
	t.check(pad.get_node_or_null("PadMotion") != null, "PadMotion preserved")
	t.check(pad._rhizome_node != null and pad._rhizome_node.get_child_count() >= 2,
		"rhizome has crown voxels")
	t.check(pad._petiole_segs.size() >= 5, "petiole has bowed segments")
	t.check(pad.unit_index() == 0, "unit sequence starts at 0")
	t.check(pad.unit_phase() == LilyPad.UnitPhase.LEAF, "first unit phase is leaf")

	var expect_len: float = pad.water_surface_y - substrate_y - LilyPad.VOXEL_SIZE * 0.5
	t.approx(pad.petiole_length(), expect_len, "petiole_len = water−rhizome", 0.05)
	t.in_range(pad.water_surface_y, water_y - 0.15, water_y + 0.05,
		"init surface near waterline")
	t.approx(pad.rhizome_y, substrate_y, "rhizome_y tracks substrate", 0.001)
	t.approx(pad.stem_y, pad.rhizome_y, "stem_y aliases rhizome_y for saves", 0.001)

	var len_before: float = pad.petiole_length()
	var segs_before: int = pad._petiole_segs.size()
	# Deeper column → longer petiole (I12.b rebuild).
	pad.sync_column_depth(8.0, 1.0)
	var deep_expect: float = 8.0 - 1.0 - LilyPad.VOXEL_SIZE * 0.5
	t.check(pad.petiole_length() > len_before + 0.5,
		"deeper column lengthens petiole (%.2f → %.2f)"
		% [len_before, pad.petiole_length()])
	t.approx(pad.petiole_length(), deep_expect, "rebuilt length matches new column", 0.05)
	t.check(pad._petiole_segs.size() >= segs_before,
		"rebuild keeps a full petiole (%d → %d)"
		% [segs_before, pad._petiole_segs.size()])

	# Shallow column → shorter petiole.
	var deep_len: float = pad.petiole_length()
	pad._base_y = 3.0
	pad.sync_column_depth(3.0, 1.5)
	var shallow_expect: float = 3.0 - 1.5 - LilyPad.VOXEL_SIZE * 0.5
	t.check(pad.petiole_length() < deep_len - 0.5,
		"shallower column shortens petiole (%.2f → %.2f)"
		% [deep_len, pad.petiole_length()])
	t.approx(pad.petiole_length(), shallow_expect, "shallow rebuild matches column", 0.05)
	# Motion preserved: bob moves lamina; rhizome world Y stays put.
	pad._base_y = 6.4
	pad.sync_column_depth(6.5, 1.6)
	pad._t = 0.0
	pad._phase = 0.0
	var rhiz_world_0: float = pad.rhizome_world_position().y
	pad.tick(0.5)
	var bob_y: float = pad.position.y
	t.check(absf(bob_y - pad._base_y) > 1e-4, "surface bob still moves pad")
	var rhiz_local: float = pad._rhizome_node.position.y
	var rhiz_world: float = pad.position.y + rhiz_local
	t.approx(rhiz_world, rhiz_world_0, "rhizome stays world-anchored while pad bobs", 0.02)
	t.check(pad.ecology_biomass() > 0.0, "ecology biomass includes rhizome unit")

	quit(t.finish())
