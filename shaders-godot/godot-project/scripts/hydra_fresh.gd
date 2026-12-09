# Freshwater hydra polyp tentacles (VISUAL_TRUTH #319).
#
# Fine 4–6 segment chains from the column tip with slow sway; callers pass
# voxel/material hooks so Coral keeps its fluoro batching.

extends RefCounted


static func tentacle_count(instance_id: int, rel: float) -> int:
	return clampi(4 + (instance_id % 3) + int(rel * 1.6), 4, 6)


static func grow_tentacle_chains(host: Node3D, rel: float, tip_y: float,
		voxel_size: float, ramp: Array, bind_fluoro: Callable,
		out_chains: Array[Node3D]) -> void:
	var count: int = tentacle_count(host.get_instance_id(), rel)
	var col_base: int = clampi(3, 0, ramp.size() - 1)
	for i in count:
		var a: float = float(i) / float(count) * TAU + rel * 0.55
		var chain := Node3D.new()
		chain.name = "HydraTentacle%d" % i
		chain.position = Vector3(
			cos(a) * voxel_size * 0.1,
			tip_y + voxel_size * 0.06,
			sin(a) * voxel_size * 0.1)
		chain.rotation.y = a
		chain.set_meta("hydra_phase", float(i) * 0.73 + rel * 0.4)
		host.add_child(chain)
		var segs: Array[Node3D] = []
		var seg_n: int = clampi(4 + int(rel * 2.0), 4, 6)
		var parent_seg: Node3D = chain
		for si in seg_n:
			var taper: float = 1.0 - float(si) / float(maxi(1, seg_n)) * 0.42
			var seg_h: float = voxel_size * 0.075 * taper
			var seg_w: float = voxel_size * 0.05 * taper
			var seg := MeshInstance3D.new()
			seg.mesh = VoxelMat.get_box(Vector3(seg_w, seg_h, seg_w))
			var owned: ShaderMaterial = VoxelMat.make_foliage(
				ramp[clampi(col_base + (si % 2), 0, ramp.size() - 1)]).duplicate() as ShaderMaterial
			bind_fluoro.call(owned)
			seg.material_override = owned
			seg.position = Vector3(0.0, seg_h * 0.95 if si > 0 else 0.0, 0.0)
			parent_seg.add_child(seg)
			segs.append(seg)
			parent_seg = seg
		chain.set_meta("hydra_segments", segs)
		out_chains.append(chain)


static func animate_tentacles(chains: Array, sessile_phase: float, flow_bias: float,
		touch_tuck: float) -> void:
	var tuck: float = clampf(touch_tuck, 0.0, 1.0)
	var motion_on: float = 0.0 if AccessibilityRuntime.reduced_motion_enabled() else 1.0
	for i in chains.size():
		var h_v: Variant = chains[i]
		if h_v == null or not is_instance_valid(h_v) or not (h_v is Node3D):
			continue
		var chain: Node3D = h_v as Node3D
		if chain.is_queued_for_deletion():
			continue
		var hp: float = float(chain.get_meta("hydra_phase", float(i) * 0.73))
		var sway: float = (1.0 - tuck * 0.86) * motion_on
		var segs_v: Variant = chain.get_meta("hydra_segments", [])
		var segs: Array = segs_v if segs_v is Array else []
		chain.rotation.x = (sin(sessile_phase * 0.85 + hp) * 0.1 + flow_bias * 0.08) * sway
		chain.rotation.z = cos(sessile_phase * 0.72 + hp * 0.9) * 0.08 * sway
		chain.scale.y = lerpf(1.0, 0.36, tuck)
		for si in segs.size():
			var s_v: Variant = segs[si]
			if s_v == null or not is_instance_valid(s_v) or not (s_v is Node3D):
				continue
			var seg: Node3D = s_v as Node3D
			if seg.is_queued_for_deletion():
				continue
			var seg_amp: float = 0.16 * (1.0 - float(si) / maxf(1.0, float(segs.size())) * 0.55)
			seg.rotation.x = sin(sessile_phase * 1.15 + hp + float(si) * 0.55) * seg_amp * sway
			seg.rotation.z = cos(sessile_phase * 1.0 + hp * 0.8 + float(si) * 0.45) * (seg_amp * 0.75) * sway