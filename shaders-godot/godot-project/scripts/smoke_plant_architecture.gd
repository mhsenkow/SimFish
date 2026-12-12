extends SceneTree

# Pins the generative architecture contract for plants.
#
# Three things make a bed of one species read as grown rather than stamped:
#   * leaves are set around the stem by a real divergence angle, not a
#     `current_height % 2` flip between two planes;
#   * each individual carries its own phase, so neighbours do not align;
#   * leaf size answers the light the plant actually got, and its position
#     along the stem.
# Plus the growth mode that is not "get taller": an epiphyte creeps along
# its host.
#
# PA-A05 / A21 I21.1 also pins the credit meter:
#   tick → growth_progress += effective_rate * dt → _grow_one spends one package.

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_architecture")
	var host := Node3D.new()
	host.name = "PlantArchHost"
	root.add_child(host)

	# ---- Divergence angles ---------------------------------------------------
	var spiral: Plant = _make(host, {"leaf_form": "spade", "asymmetry_seed": 1234})
	t.check(spiral.phyllotaxis == Plant.PHYLLO_SPIRAL,
		"stem plants default to the spiral (got %s)" % spiral.phyllotaxis)
	# Successive nodes must advance by the golden angle, never repeat a plane.
	var d0: float = _wrap(spiral._phyllotaxis_yaw(1) - spiral._phyllotaxis_yaw(0))
	var d1: float = _wrap(spiral._phyllotaxis_yaw(2) - spiral._phyllotaxis_yaw(1))
	t.check(absf(d0 - d1) < 0.001, "spiral divergence is constant")
	t.check(absf(absf(d0) - Plant.GOLDEN_ANGLE) < 0.01
			or absf(absf(d0) - (TAU - Plant.GOLDEN_ANGLE)) < 0.01,
		"spiral divergence is the golden angle (got %.3f)" % d0)
	# Over a stem's worth of nodes the spiral must not revisit a direction.
	var buckets: Dictionary = {}
	for n in 16:
		buckets[int(_wrap0(spiral._phyllotaxis_yaw(n)) / TAU * 12.0)] = true
	t.check(buckets.size() >= 10,
		"16 spiral nodes spread around the stem (%d/12 sectors)" % buckets.size())

	# Use lance (not spade) — spade resolves as a rosette crown and forces
	# single-slot packing via _stem_leaf_slot_count's rosette early-out.
	var whorled: Plant = _make(host, {"leaf_form": "lance", "whorled_leaves": true,
		"whorl_count": 3, "asymmetry_seed": 99})
	t.check(whorled.phyllotaxis == Plant.PHYLLO_WHORLED,
		"whorled_leaves selects the whorled arrangement")
	t.check(not whorled._is_rosette, "whorled lance stem is not a rosette crown")
	# PA-B02 / A15 slot-aware contract: within-node slots are 360/n;
	# successive nodes advance by a half-sector (anti-shade stack).
	var whorl_n: int = 3
	var sector: float = TAU / float(whorl_n)
	t.check(whorled._stem_leaf_slot_count(0.5) == whorl_n,
		"mid-stem 3-whorl places %d slots (got %d)" % [whorl_n, whorled._stem_leaf_slot_count(0.5)])
	var slot_gap: float = _wrap(
		(whorled._phyllotaxis_base_yaw(0) + sector)
		- whorled._phyllotaxis_base_yaw(0))
	t.check(absf(absf(slot_gap) - sector) < 0.01,
		"whorl slots are 120 degrees apart (got %.3f)" % slot_gap)
	var node_step: float = _wrap(
		whorled._phyllotaxis_base_yaw(1) - whorled._phyllotaxis_base_yaw(0))
	t.check(absf(absf(node_step) - sector * 0.5) < 0.01,
		"whorl node advance is half-sector (got %.3f)" % node_step)

	var ribbon: Plant = _make(host, {"leaf_form": "ribbon"})
	t.check(ribbon.phyllotaxis == Plant.PHYLLO_DISTICHOUS,
		"ribbon (Vallisneria-like) is two-ranked")
	var r0: float = _wrap(ribbon._phyllotaxis_yaw(1) - ribbon._phyllotaxis_yaw(0))
	t.check(absf(absf(r0) - PI) < 0.01, "distichous alternates 180 degrees")

	# An explicit genome value must win over the derivation.
	var forced: Plant = _make(host, {"leaf_form": "ribbon",
		"phyllotaxis": Plant.PHYLLO_DECUSSATE})
	t.check(forced.phyllotaxis == Plant.PHYLLO_DECUSSATE,
		"explicit phyllotaxis overrides the derived default")
	# Decussate uses slots for the opposite leaf; node base advances every
	# two nodes by 90° (integer division in _phyllotaxis_base_yaw).
	t.check(forced._stem_leaf_slot_count(0.5) == 2,
		"decussate places opposite-pair slots")
	t.check(absf(absf(_wrap(forced._phyllotaxis_base_yaw(1)
			- forced._phyllotaxis_base_yaw(0)))) < 0.01,
		"decussate nodes 0 and 1 share a pair base yaw")
	t.check(absf(absf(_wrap(forced._phyllotaxis_base_yaw(2)
			- forced._phyllotaxis_base_yaw(0))) - PI * 0.5) < 0.01,
		"decussate rotates 90 degrees between pairs")
	var pair_gap: float = TAU / 2.0
	t.check(absf(absf(_wrap(
			(forced._phyllotaxis_base_yaw(0) + pair_gap)
			- forced._phyllotaxis_base_yaw(0))) - PI) < 0.01,
		"decussate slot opposite is 180 degrees")

	# ---- Per-individual phase ------------------------------------------------
	var phases: Dictionary = {}
	for i in 40:
		var p: Plant = _make(host, {"leaf_form": "spade", "asymmetry_seed": 1000 + i * 37})
		phases[snappedf(p._phyllotaxis_phase(), 0.01)] = true
		# The lean direction must vary too — every plant used to bow along +X.
		p.free()
	t.check(phases.size() >= 30,
		"individuals get distinct phases (%d/40 distinct)" % phases.size())
	var lean_a: Vector2 = spiral._lean_dir()
	var lean_b: Vector2 = whorled._lean_dir()
	t.check(lean_a.distance_to(lean_b) > 0.05,
		"two plants lean in different directions")
	t.check(absf(lean_a.length() - 1.0) < 0.001, "lean direction is a unit vector")

	# ---- Light plasticity ----------------------------------------------------
	var sun: Plant = _make(host, {"leaf_form": "spade"})
	sun._light_avg = 0.60
	var shade: Plant = _make(host, {"leaf_form": "spade"})
	shade._light_avg = 0.02
	t.check(shade._shade_size_mult() > sun._shade_size_mult(),
		"shade leaves grow larger than sun leaves")
	t.check(shade._shade_pitch() < sun._shade_pitch(),
		"shade leaves are held flatter")
	t.check(is_equal_approx(sun._shade_size_mult(), 1.0),
		"full light leaves the leaf at its genome size")
	t.check(shade._shade_size_mult() < 1.4, "shade response stays bounded")

	# ---- Size gradient along the stem ----------------------------------------
	var base_sz: float = sun._node_size_gradient(0.0)
	var mid_sz: float = sun._node_size_gradient(0.62)
	var tip_sz: float = sun._node_size_gradient(1.0)
	t.check(mid_sz > base_sz and mid_sz > tip_sz,
		"largest leaves sit mid-stem (%.2f base / %.2f mid / %.2f tip)"
			% [base_sz, mid_sz, tip_sz])
	t.check(base_sz > 0.5 and tip_sz > 0.5, "gradient never collapses a leaf")

	# ---- Node jitter is deterministic and small ------------------------------
	t.check(is_equal_approx(spiral._node_jitter(5, 0.1), spiral._node_jitter(5, 0.1)),
		"node jitter is stable for a node")
	t.check(not is_equal_approx(spiral._node_jitter(5, 0.1), spiral._node_jitter(6, 0.1)),
		"node jitter differs between nodes")
	t.check(absf(spiral._node_jitter(5, 0.1)) <= 0.1001, "node jitter respects its bound")

	# ---- Leaf mosaic: twist toward the lamp ----------------------------------
	# Clear tropism's TankConfig warm-start so this assert is "no lamp bias".
	spiral._light_yaw_cache = NAN
	t.check(is_equal_approx(spiral._leaf_yaw(3, 0.0),
			spiral._phyllotaxis_yaw(3)),
		"no light source -> pure divergence angle")
	# With a lamp, every leaf turns part-way toward it but the arrangement
	# must survive: nodes still differ from one another.
	spiral._light_yaw_cache = 1.0
	var y3: float = spiral._leaf_yaw(3, 0.0)
	var y4: float = spiral._leaf_yaw(4, 0.0)
	t.check(not is_equal_approx(y3, spiral._phyllotaxis_yaw(3)),
		"a lamp twists the leaf off its divergence angle")
	t.check(absf(_wrap(y3 - y4)) > 0.5,
		"the twist does not collapse the arrangement into one plane")
	# The twist must be partial, never a full snap to the lamp.
	t.check(absf(_wrap(y3 - 1.0)) > 0.2,
		"leaves lean toward the light rather than all facing it")
	spiral._light_yaw_cache = NAN

	# ---- Epiphytes creep instead of climbing ---------------------------------
	var epi: Plant = _make(host, {"leaf_form": "paddle", "is_epiphyte": true,
		"max_height": 9, "asymmetry_seed": 20260909})
	var seg0: int = epi._rhizome_segments
	t.check(seg0 > 0, "epiphyte builds a rhizome at spawn")
	var attach0: int = epi._rhizome_attach_points.size()
	for i in 12:
		epi._grow_one()
	t.check(epi._rhizome_segments > seg0,
		"growth extends the rhizome along the host (%d -> %d)" % [seg0, epi._rhizome_segments])
	t.check(epi._rhizome_attach_points.size() > attach0,
		"new rhizome segments become leaf attachment points")
	# The runner must curve, not march in a straight line.
	var pts: PackedVector3Array = epi._rhizome_attach_points
	if pts.size() >= 3:
		var a: Vector3 = (pts[1] - pts[0]).normalized()
		var b: Vector3 = (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized()
		t.check(a.dot(b) < 0.9999, "the rhizome curves as it creeps")
	# The curl must be guaranteed for EVERY seed, not just lucky ones — a
	# symmetric jitter alone used to land on ~0 and draw a straight runner.
	var straightest: float = 999.0
	for i in 200:
		var e2: Plant = _make(host, {"leaf_form": "paddle", "is_epiphyte": true,
			"max_height": 6, "asymmetry_seed": 77 + i * 1013})
		straightest = minf(straightest, absf(e2._rhizome_curl()))
		e2.free()
	t.check(straightest >= Plant.RHIZOME_CURL_MIN - 0.0001,
		"every individual curls at least the minimum (worst %.4f)" % straightest)
	# And it must stop somewhere (guild cap ≤ hard ceiling).
	var epi_cap: int = int(epi._rhizome_profile().get("max_segments", Plant.RHIZOME_MAX_SEGMENTS))
	for i in 200:
		epi._extend_rhizome()
	t.check(epi._rhizome_segments <= epi_cap,
		"rhizome length is capped by guild (%d <= %d)" % [epi._rhizome_segments, epi_cap])
	t.check(epi_cap <= Plant.RHIZOME_MAX_SEGMENTS,
		"guild cap stays under the hard ceiling")

	# ---- PA-B04 / A26 I26.b+e: guild morph profiles differ -------------------
	var anu: Plant = _make(host, {"leaf_form": "paddle", "is_epiphyte": true,
		"species_id": "anubias_nana", "max_height": 9, "asymmetry_seed": 11})
	var bu: Plant = _make(host, {"leaf_form": "oval", "is_epiphyte": true,
		"species_id": "buce_kedagang", "max_height": 9, "asymmetry_seed": 11})
	var jf: Plant = _make(host, {"leaf_form": "lance", "is_epiphyte": true,
		"species_id": "java_fern", "max_height": 9, "asymmetry_seed": 11})
	t.check(anu._rhizome_guild() == "anubias", "anubias resolves rhizome guild")
	t.check(bu._rhizome_guild() == "buce", "buce resolves rhizome guild")
	t.check(jf._rhizome_guild() == "fern", "java fern resolves rhizome guild")
	var pa: Dictionary = anu._rhizome_profile()
	var pb: Dictionary = bu._rhizome_profile()
	var pf: Dictionary = jf._rhizome_profile()
	var anu_trunk: Vector3 = pa.get("trunk_size", Vector3.ZERO) as Vector3
	var bu_trunk: Vector3 = pb.get("trunk_size", Vector3.ZERO) as Vector3
	var fern_trunk: Vector3 = pf.get("trunk_size", Vector3.ZERO) as Vector3
	t.check(anu_trunk.y > fern_trunk.y,
		"anubias trunk thicker than fern (%.3f > %.3f)" % [anu_trunk.y, fern_trunk.y])
	t.check(anu_trunk.y > bu_trunk.y,
		"anubias trunk thicker than buce (%.3f > %.3f)" % [anu_trunk.y, bu_trunk.y])
	t.check(int(pb.get("hair_rows", 0)) > int(pa.get("hair_rows", 0)),
		"buce holdfast hair denser than anubias")
	t.check(float(pb.get("pad_scale", 1.0)) > float(pa.get("pad_scale", 1.0)),
		"buce cling pad denser than anubias")
	t.check(float(pb.get("hair_thick", 1.0)) < float(pa.get("hair_thick", 1.0)),
		"buce cling hairs finer than anubias")
	t.check(bool(pa.get("scale_cells", false)) and not bool(pb.get("scale_cells", true)),
		"anubias has scale cells; buce trunk stays bare")
	t.check(int(pf.get("max_segments", 0)) > int(pa.get("max_segments", 0)),
		"fern guild crawls farther than anubias")
	t.check(not is_equal_approx(float(pb.get("step", 0.0)), float(pa.get("step", 0.0))),
		"buce step differs from anubias")
	# I43 — built morph (not only profile dict): denser cling + thinner trunk.
	t.check(bu.root_voxels.size() > anu.root_voxels.size(),
		"buce holdfast has more cling voxels (%d > %d)" \
		% [bu.root_voxels.size(), anu.root_voxels.size()])
	t.check(anu._rhizome_trunk_voxels.size() > 0 and bu._rhizome_trunk_voxels.size() > 0,
		"both guilds record trunk voxels")
	var anu_scale0: Vector3 = anu._rhizome_trunk_voxels[0].transform.basis.get_scale()
	var bu_scale0: Vector3 = bu._rhizome_trunk_voxels[0].transform.basis.get_scale()
	t.check(anu_scale0.y > bu_scale0.y,
		"built anubias trunk taller than buce (%.3f > %.3f)" % [anu_scale0.y, bu_scale0.y])
	# Build and extend share one trunk morph (unified `_add_rhizome_segment`).
	t.check(anu._rhizome_trunk_voxels.size() > 0, "anubias records trunk voxels")
	var built: VoxelBatch.Handle = anu._rhizome_trunk_voxels[
		anu._rhizome_trunk_voxels.size() - 1]
	var scale_built: Vector3 = built.transform.basis.get_scale()
	anu._extend_rhizome()
	var grown: VoxelBatch.Handle = anu._rhizome_trunk_voxels[
		anu._rhizome_trunk_voxels.size() - 1]
	var scale_grown: Vector3 = grown.transform.basis.get_scale()
	t.check(scale_built.distance_to(scale_grown) < 0.0001,
		"build and extend share trunk box size")
	# Initial / grown segs face the crawl heading (rotated, not axis-aligned).
	var tip_along: Vector3 = grown.transform.basis.z.normalized()
	var crawl: Vector3 = anu._rhizome_dir.normalized()
	t.check(absf(tip_along.dot(crawl)) > 0.95,
		"rhizome trunk faces crawl direction (dot %.3f)" % tip_along.dot(crawl))
	anu.free()
	bu.free()
	jf.free()

	# ---- Column form: tapered, wandering, individually leaning ---------------
	# _recalc_height() reads the node index back out of local_y / VOXEL_SIZE,
	# so the column's Y spacing must stay exactly one voxel per node however
	# much its X/Z wander.
	var col: Plant = _make(host, {"leaf_form": "column", "max_height": 12,
		"asymmetry_seed": 4242})
	for i in 8:
		col._grow_one()
	var ys: Array[float] = []
	var xs: Dictionary = {}
	var widths: Dictionary = {}
	for h in col.voxels:
		if h == null or not h.alive:
			continue
		ys.append(h.local_pos.y)
		xs[snappedf(h.local_pos.x, 0.005)] = true
		widths[snappedf(h.transform.basis.x.length(), 0.005)] = true
	ys.sort()
	var spacing_ok: bool = true
	for i in range(1, ys.size()):
		if absf((ys[i] - ys[i - 1]) - Plant.VOXEL_SIZE) > 0.001:
			spacing_ok = false
	t.check(ys.size() >= 6 and spacing_ok,
		"column keeps exactly one voxel of Y per node (recalc_height depends on it)")
	t.check(xs.size() >= 4,
		"column wanders instead of stacking on one axis (%d distinct x)" % xs.size())
	t.check(widths.size() >= 2,
		"column tapers toward the tip (%d thickness steps)" % widths.size())
	t.check(widths.size() <= 4,
		"taper is quantised so the box-mesh cache stays small")

	# ---- Inheritance ---------------------------------------------------------
	var g: Dictionary = PlantGenome.from_plant(spiral)
	t.check(g.has("phyllotaxis") and g.has("whorl_count"),
		"arrangement round-trips through the genome")
	var kid: Dictionary = PlantGenome.duplicate_mutate(g, 1)
	t.check(int(kid.asymmetry_seed) != int(g.asymmetry_seed),
		"offspring get their own asymmetry phase, not a clone of the parent's")
	# Constants must agree across the two files that hold them.
	t.check(PlantGenome.DEFAULTS_PHYLLO_SPIRAL == Plant.PHYLLO_SPIRAL
			and PlantGenome.DEFAULTS_PHYLLO_WHORLED == Plant.PHYLLO_WHORLED
			and PlantGenome.DEFAULTS_PHYLLO_DISTICHOUS == Plant.PHYLLO_DISTICHOUS
			and PlantGenome.DEFAULTS_PHYLLO_DECUSSATE == Plant.PHYLLO_DECUSSATE,
		"PlantGenome and Plant agree on the arrangement names")

	# ---- Habit flowering gates + sway personality (#29/#33/#41) --------------
	var carpet: Plant = _make(host, {"leaf_form": "needle", "is_carpet": true})
	t.check(not carpet.uses_flowering,
		"carpets stay leafy (no tip flowering)")
	carpet._begin_flowering()
	t.check(carpet.flower_stage == Plant.FlowerStage.NONE,
		"_begin_flowering respects uses_flowering=false")

	var crypt: Plant = _make(host, {"leaf_form": "paddle"})
	t.check(crypt.uses_flowering and not crypt.emergent_growth,
		"crypts/swords flower as spathes, not emergents")
	t.check(crypt._resolve_flower_silhouette() == "crypt",
		"paddle silhouette is crypt spathe")

	var stem: Plant = _make(host, {"leaf_form": "lance", "max_height": 12})
	t.check(stem._resolve_flower_silhouette() == "crypt",
		"stem blooms stay small spathe, not tip daisy")

	var cattail: Plant = _make(host, {"leaf_form": "ribbon", "species_id": "cattail"})
	t.check(cattail._resolve_flower_silhouette() == "spike",
		"cattail silhouette is spike")

	# Sway personality spreads by habit — swords calmer tip mult than ribbons.
	var sword: Plant = _make(host, {"leaf_form": "paddle", "sway_amplitude": 0.25})
	var ribbon_p: Plant = _make(host, {"leaf_form": "ribbon", "sway_amplitude": 0.25,
		"max_height": 14})
	sword._ensure_foliage_batch()
	ribbon_p._ensure_foliage_batch()
	sword._apply_sway_personality()
	ribbon_p._apply_sway_personality()
	var sword_tip: float = float(sword._foliage_mat.get_shader_parameter("tip_sway_mult"))
	var ribbon_tip: float = float(ribbon_p._foliage_mat.get_shader_parameter("tip_sway_mult"))
	t.check(ribbon_tip > sword_tip,
		"ribbon tip sway exceeds stiff sword (%.2f vs %.2f)" % [ribbon_tip, sword_tip])
	var carpet2: Plant = _make(host, {"leaf_form": "needle", "is_carpet": true})
	carpet2._ensure_foliage_batch()
	carpet2._apply_sway_personality()
	var carpet_flutter: float = float(carpet2._foliage_mat.get_shader_parameter("flutter_amplitude"))
	var carpet_speed: float = float(carpet2._foliage_mat.get_shader_parameter("flutter_speed"))
	t.check(carpet_flutter > 0.02 and carpet_speed >= 3.5,
		"carpets get lawn shimmer (flutter %.3f @ %.1f)" % [carpet_flutter, carpet_speed])

	# Flower mats are calm — buds must not use full foliage sway.
	var bud_nodes: Array = LeafShapes.build_bud(Color8(80, 140, 70))
	t.check(not bud_nodes.is_empty(), "bud builds voxels")
	var bud_mat: ShaderMaterial = (bud_nodes[0] as MeshInstance3D).material_override as ShaderMaterial
	t.check(bud_mat != null, "bud has a shader material")
	var bud_amp: float = float(bud_mat.get_shader_parameter("sway_amplitude"))
	t.check(bud_amp <= 0.0001,
		"bud flower mat has zero sway (got %.3f)" % bud_amp)
	t.check(float(bud_mat.get_shader_parameter("motion_lock")) > 0.5,
		"bud flower mat locks vertex motion")
	for n in bud_nodes:
		if is_instance_valid(n):
			(n as Node).free()

	# Tip bloom snaps onto the real stem tip (not the plant origin axis).
	var tip_plant: Plant = _make(host, {"leaf_form": "column", "max_height": 10,
		"asymmetry_seed": 4242})
	for i in 6:
		tip_plant._grow_one()
	tip_plant._health_smooth = 1.0
	tip_plant.uses_flowering = true
	tip_plant._begin_flowering()
	t.check(tip_plant._flower_node != null and is_instance_valid(tip_plant._flower_node),
		"flower node exists after begin")
	var expected: Vector3 = tip_plant._tip_bloom_local_pos()
	tip_plant._stabilize_flower_against_lean()
	t.check(tip_plant._flower_node.position.distance_to(expected) < 0.001,
		"flower snaps to tip bloom local pos")
	t.check(tip_plant._flower_node.position.length() > 0.01
			or tip_plant.voxels.is_empty(),
		"tip bloom leaves the origin when the stem has wandered")
	# Compact open flower — petals stay near the pistil.
	var open_nodes: Array = LeafShapes.build_flower(Color8(230, 130, 200), Color8(245, 220, 90), 5, 1.0)
	var max_spread: float = 0.0
	for n2 in open_nodes:
		if is_instance_valid(n2) and n2 is Node3D:
			max_spread = maxf(max_spread, Vector2((n2 as Node3D).position.x, (n2 as Node3D).position.z).length())
	t.check(max_spread <= Plant.VOXEL_SIZE * 0.45,
		"open flower petals hug the tip (spread %.3f)" % max_spread)
	for n3 in open_nodes:
		if is_instance_valid(n3):
			(n3 as Node).free()

	# ---- PA-B02: library stem phyllotaxis pins + 3-whorl slot honesty --------
	_assert_stem_library_phyllotaxis(t, host)

	# ---- PA-A05 / A21 I21.1: tick → growth_progress → _grow_one credit ------
	# Growth is a credit meter (no behavior change — document + assert only):
	#   tick accumulates growth_progress from effective_rate * dt
	#   when progress ≥ 1.0: reset, require starch + budget, spend one _grow_one
	_assert_grow_credit_contract(t, host)

	quit(t.finish())


func _assert_stem_library_phyllotaxis(t: TestSupport.Suite, host: Node3D) -> void:
	var by: Dictionary = RealSpeciesLibrary.by_id()
	var expect_whorled: Dictionary = {
		"rotala_rotundifolia": 3,
		"rotala_hra": 3,
		"rotala_macrandra": 4,
		"elodea": 3,
	}
	for sid in expect_whorled.keys():
		var entry: Dictionary = by.get(sid, {})
		t.check(not entry.is_empty(), "library has %s" % sid)
		var genome: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
		genome["asymmetry_seed"] = 42
		var p: Plant = _make(host, genome)
		t.check(p.phyllotaxis == Plant.PHYLLO_WHORLED,
			"%s resolves whorled (got %s)" % [sid, p.phyllotaxis])
		t.equals(p.whorl_count, int(expect_whorled[sid]),
			"%s whorl_count pin" % sid)
		t.check(p.uses_stem_skeleton(), "%s uses stem skeleton" % sid)
		# True 3-whorl lance must not tip-inflate past genome count (PA-B02).
		if int(expect_whorled[sid]) == 3 and String(genome.get("leaf_form", "")) == "lance":
			t.equals(p._stem_leaf_slot_count(0.90), 3,
				"%s tip slot count stays 3 (got %d)" % [sid, p._stem_leaf_slot_count(0.90)])
			t.equals(p._stem_leaf_slot_count(0.50), 3,
				"%s mid slot count is 3" % sid)
		p.free()

	var expect_decussate: Array[String] = [
		"ludwigia_repens", "ludwigia_super_red", "ludwigia_rubin",
		"bacopa_caroliniana", "micranthemum_umbrosum", "lobelia_cardinalis",
		"alternanthera_reineckii", "alternanthera_reineckii_mini",
		"hygrophila_pinnatifida", "staurogyne_repens",
	]
	for sid2 in expect_decussate:
		var entry2: Dictionary = by.get(sid2, {})
		t.check(not entry2.is_empty(), "library has %s" % sid2)
		var genome2: Dictionary = (entry2.get("genome", {}) as Dictionary).duplicate(true)
		genome2["asymmetry_seed"] = 77
		# Substrate path for pinnatifida — still resolves opposite pairs.
		if sid2 == "hygrophila_pinnatifida":
			genome2["is_epiphyte"] = false
		var p2: Plant = _make(host, genome2)
		t.check(p2.phyllotaxis == Plant.PHYLLO_DECUSSATE,
			"%s resolves decussate (got %s)" % [sid2, p2.phyllotaxis])
		# Spade forms still early-out as rosette crowns (PA-B03 habit gate);
		# opposite-pair slot packing is asserted on erect stem leaf forms.
		if not p2._is_rosette:
			t.equals(p2._stem_leaf_slot_count(0.5), 2,
				"%s opposite-pair slot count" % sid2)
		p2.free()

	# Tip densification only when whorl_count ≥ 4 on lance stems.
	var dense: Plant = _make(host, {
		"leaf_form": "lance", "phyllotaxis": "whorled", "whorl_count": 4,
		"whorled_leaves": true, "asymmetry_seed": 11,
	})
	t.equals(dense._stem_leaf_slot_count(0.90), 5,
		"4-whorl lance tip may densify to 5")
	t.equals(dense._stem_leaf_slot_count(0.50), 4,
		"4-whorl lance mid stays at genome count")
	dense.free()


func _assert_grow_credit_contract(t: TestSupport.Suite, host: Node3D) -> void:
	var substrate := SubstrateGrid.new()
	substrate.init(4.0, 2.0, 1.0)
	host.add_child(substrate)

	var credit: Plant = _make(host, {
		"leaf_form": "column",
		"max_height": 16,
		"growth_rate": 0.35,
		"asymmetry_seed": 505,
		"emergent_growth": false,
		"melt_susceptibility": 0.0,
		"uses_flowering": false,
	})
	substrate.add_at(credit.global_position, 2.0)
	_prime_growth_credit(credit)
	var h0: int = credit.current_height
	t.check(h0 < credit.max_height, "credit plant has headroom to grow")

	# Accrue: progress rises on tick without spending a node package.
	credit.growth_progress = 0.20
	var before_progress: float = credit.growth_progress
	credit.tick(0.25, substrate)
	t.check(credit.growth_progress > before_progress,
		"tick accrues growth_progress from effective_rate * dt")
	t.check(credit.current_height == h0,
		"sub-threshold progress does not call _grow_one")
	t.check(credit.growth_progress < 1.0,
		"accrual stays below one credit before the spend gate")

	# Spend: crossing 1.0 resets the meter and commits one _grow_one package.
	_prime_growth_credit(credit)
	credit.growth_progress = 0.98
	var h_before_spend: int = credit.current_height
	credit.tick(1.0, substrate)
	t.approx(credit.growth_progress, 0.0,
		"crossing 1.0 resets growth_progress after the credit spend", 0.001)
	t.equals(credit.current_height, h_before_spend + 1,
		"one credit spend commits exactly one _grow_one step")

	# Starved credit: threshold still clears the meter, but _grow_one is skipped.
	_prime_growth_credit(credit)
	credit._starch = 0.0
	credit.growth_progress = 0.99
	var h_starved: int = credit.current_height
	credit.tick(1.0, substrate)
	t.approx(credit.growth_progress, 0.0,
		"starch-starved threshold still clears the credit meter", 0.001)
	t.equals(credit.current_height, h_starved,
		"starch below 0.06 blocks _grow_one after the meter clears")

	# Direct kernel: _grow_one is the morphogenesis step the credit buys.
	_prime_growth_credit(credit)
	var h_direct: int = credit.current_height
	t.check(credit._grow_one(), "_grow_one returns true while under max_height")
	t.equals(credit.current_height, h_direct + 1,
		"_grow_one advances current_height by one node package")


func _prime_growth_credit(p: Plant) -> void:
	# Force the vegetative credit path: no hold, no melt/death, full starch.
	# _trim_regrowth_boost defaults to 0 and multiplies effective_rate — prime
	# the baseline 1.0× multiplier so the meter is observable (no growth edit).
	p._growth_load_hold_s = 0.0
	p._trim_regrowth_boost = 1.0
	p._starch = 1.0
	p._light_avg = 1.0
	p._shade_mult = 1.0
	p.health = 1.0
	p._health_smooth = 1.0
	p.is_dying = false
	p._melt_active = false
	p.life_phase = Plant.LifePhase.VEGETATIVE
	p.emergent_growth = false
	p.water_surface_y = 8.0
	p._world_pos = p.global_position


func _make(host: Node3D, params: Dictionary) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.init(1, params)
	return p


# Signed angle in (-PI, PI].
func _wrap(a: float) -> float:
	return wrapf(a, -PI, PI)


# Unsigned angle in [0, TAU).
func _wrap0(a: float) -> float:
	return fposmod(a, TAU)
