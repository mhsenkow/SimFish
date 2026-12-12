extends SceneTree

# VISUAL_TRUTH_500 #300 — catalog leaf constructor coverage + LeafShapes budgets.

const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")

const RAMP: Array = [
	Color8(28, 48, 24), Color8(40, 70, 32), Color8(56, 96, 44),
	Color8(74, 122, 56), Color8(96, 148, 68), Color8(122, 174, 84),
]

# Plant-local bespoke builders (not shared LeafShapes templates).
const PLANT_ONLY_CONSTRUCTORS := [
	"anubias_heart", "buce_leaf", "lotus_pad",
]

# Max LeafVoxel / MeshInstance count for a single representative leaf build.
const TEMPLATE_VOXEL_BUDGET := {
	"paddle": 72,
	"ribbon": 48,
	"lance": 24,
	"needle": 48,
	"oval": 16,
	"lobed": 40,
	"spade": 56,
	"cordate": 32,
	"pinnate": 64,
	"bolbitis": 72,
	"fingered": 40,
	"four_leaf": 10,
	"starburst": 96,
	"downy": 40,
	"round_pad": 56,
	"java_moss": 80,
	"christmas_moss": 96,
	"weeping_moss": 96,
	"flame_moss": 96,
}


func _initialize() -> void:
	await process_frame
	var suite := TestSupport.Suite.new("smoke_plant_form")
	var catalog: Array = RealSpeciesLibrary.entries()
	suite.check(catalog.size() >= 58,
		"real species catalog populated (%d)" % catalog.size())

	var coverage: Dictionary = RealSpeciesLibrary.plant_constructor_coverage()
	suite.check(coverage.size() == catalog.size(),
		"coverage maps every catalog id (%d/%d)"
			% [coverage.size(), catalog.size()])

	# VISUAL_TRUTH_500 #486 — no catalog id on generic column-voxel fallback.
	var non_generic: int = 0
	for e in catalog:
		var sid_486: String = String(e.get("id", ""))
		if String(coverage.get(sid_486, "")) != "":
			non_generic += 1
	suite.check(non_generic == catalog.size(),
		"100%% catalog species use non-generic constructors (%d/%d)"
			% [non_generic, catalog.size()])

	var by_category: Dictionary = {}
	for e in catalog:
		var sid: String = String(e.get("id", ""))
		var genome: Dictionary = e.get("genome", {})
		var ctor: String = String(coverage.get(sid, ""))
		var expect: String = RealSpeciesLibrary.plant_leaf_constructor(sid, genome)
		suite.check(ctor != "", "%s has a leaf constructor" % sid)
		suite.equals(ctor, expect,
			"%s coverage matches plant_leaf_constructor" % sid)
		var cat: String = String(e.get("category", ""))
		if not by_category.has(cat):
			by_category[cat] = []
		(by_category[cat] as Array).append(sid)

	for cat_key in RealSpeciesLibrary.CATEGORIES:
		if String(cat_key) == "floating":
			continue
		var listed: Array = by_category.get(cat_key, [])
		suite.check(not listed.is_empty(),
			"category %s has catalog entries" % cat_key)
		for sid in listed:
			suite.check(String(coverage.get(sid, "")) != "",
				"%s / %s constructor assigned" % [cat_key, sid])

	var built_constructors: Dictionary = {}
	for sid in coverage:
		var ctor: String = String(coverage[sid])
		if ctor == "" or PLANT_ONLY_CONSTRUCTORS.has(ctor):
			continue
		built_constructors[ctor] = sid

	LeafShapes.reset_template_cache()
	for ctor in built_constructors:
		var sample_id: String = String(built_constructors[ctor])
		var sample: Dictionary = RealSpeciesLibrary.by_id().get(sample_id, {})
		var genome: Dictionary = sample.get("genome", {})
		var voxels: Array = _build_constructor_leaf(ctor, genome)
		suite.check(not voxels.is_empty(),
			"%s builds leaf geometry (from %s)" % [ctor, sample_id])
		if voxels.is_empty():
			continue
		var budget: int = int(TEMPLATE_VOXEL_BUDGET.get(ctor, 96))
		suite.check(voxels.size() <= budget,
			"%s within voxel budget (%d <= %d)"
				% [ctor, voxels.size(), budget])
		if voxels[0] is LeafShapes.LeafVoxel:
			for v in voxels:
				var lv: LeafShapes.LeafVoxel = v
				suite.check(lv.size.is_finite() and lv.size.length() > 0.0,
					"%s LeafVoxel has finite box size" % ctor)
				break
		else:
			for n in voxels:
				if n is MeshInstance3D:
					suite.check((n as MeshInstance3D).mesh != null,
						"%s node builder returns meshes" % ctor)
					break

	for plant_only in PLANT_ONLY_CONSTRUCTORS:
		var seen: bool = false
		for ctor_v in coverage.values():
			if String(ctor_v) == plant_only:
				seen = true
				break
		suite.check(seen, "catalog uses plant-only constructor %s" % plant_only)

	_assert_helferi_whorl(suite)

	quit(suite.finish())


func _build_constructor_leaf(ctor: String, genome: Dictionary) -> Array:
	var length: int = clampi(int(genome.get("leaf_length", 4)), 1,
		LeafShapes.TEMPLATE_MAX_LENGTH)
	var mods: Dictionary = {
		"quilted": bool(genome.get("quilted", false)),
		"wavy": bool(genome.get("wavy_edges", false)),
		"variegation": float(genome.get("variegation", 0.0)),
		"iridescence": float(genome.get("iridescence", 0.0)),
	}
	match ctor:
		"paddle":
			return LeafShapes.get_leaf_template("paddle", {
				"length": length, "width": 3, "flatten": 0.55,
				"quilted": bool(mods.get("quilted", false)),
				"wavy": bool(mods.get("wavy", false)),
			})
		"ribbon":
			return LeafShapes.get_leaf_template("ribbon", {
				"length": length, "sway_seed": 0.4,
				"wavy": bool(mods.get("wavy", false)),
			})
		"lance":
			return LeafShapes.get_leaf_template("lance", {"pair_index": 0})
		"needle":
			return LeafShapes.get_leaf_template("needle", {"length": length})
		"oval":
			return LeafShapes.get_leaf_template("oval")
		"lobed":
			return LeafShapes.get_leaf_template("lobed", {"length": length})
		"spade":
			return LeafShapes.get_leaf_template("spade", {
				"length": length, "width": 3,
				"quilted": bool(mods.get("quilted", false)),
				"wavy": bool(mods.get("wavy", false)),
			})
		"cordate":
			return LeafShapes.get_leaf_template("cordate", {
				"quilted": bool(mods.get("quilted", false)),
				"wavy": bool(mods.get("wavy", false)),
			})
		"pinnate":
			return LeafShapes.get_leaf_template("pinnate", {
				"length": length, "quilted": bool(mods.get("quilted", false)),
			})
		"bolbitis":
			return LeafShapes.get_leaf_template("bolbitis", {
				"length": length, "quilted": bool(mods.get("quilted", false)),
			})
		"fingered":
			return LeafShapes.get_leaf_template("fingered", {
				"length": length, "fingers": 3,
				"quilted": bool(mods.get("quilted", false)),
			})
		"four_leaf":
			return LeafShapes.get_leaf_template("four_leaf", {"lobes": 4})
		"starburst":
			return LeafShapes.build_starburst(
				7, length, RAMP, 0.35, mods)
		"downy":
			return LeafShapes.build_downy(RAMP, 0.35, mods)
		"round_pad":
			return LeafShapes.build_round_pad(maxi(2, int(length * 0.5)), RAMP, 0.35, mods)
		"java_moss", "christmas_moss", "weeping_moss", "flame_moss", "feathery":
			return LeafShapes.get_leaf_template(ctor, {"length": length})
	return []


func _downy_extent_y(nodes: Array) -> float:
	var max_y: float = 0.0
	for n in nodes:
		if n is MeshInstance3D:
			max_y = maxf(max_y, (n as MeshInstance3D).position.y)
	return max_y


func _assert_helferi_whorl(suite: TestSupport.Suite) -> void:
	# I29 / packet A08 I08.5 — short-internode 4-whorl, not fake basal star.
	var helferi: Dictionary = RealSpeciesLibrary.by_id().get("pogostemon_helferi", {})
	var genome: Dictionary = helferi.get("genome", {})
	suite.equals(String(genome.get("leaf_form", "")), "downy",
		"helferi leaf_form is downy")
	suite.check(bool(genome.get("whorled_leaves", false)),
		"helferi sets whorled_leaves")
	suite.equals(int(genome.get("whorl_count", 0)), 4,
		"helferi whorl_count is 4")
	suite.check(bool(genome.get("quilted", false)),
		"helferi quilted drives bullate crinkle")
	suite.check(bool(genome.get("wavy_edges", false)),
		"helferi wavy_edges drives margin crinkle")
	var compact: Array = LeafShapes.build_downy(RAMP, 0.35, {
		"quilted": true, "wavy": true, "etiolation": 0.0, "whorl_count": 4,
	})
	var stretched: Array = LeafShapes.build_downy(RAMP, 0.35, {
		"quilted": true, "wavy": true, "etiolation": 1.0, "whorl_count": 4,
	})
	suite.check(compact.size() >= 5,
		"helferi compact whorl has stem + leaves (%d)" % compact.size())
	suite.check(compact.size() <= int(TEMPLATE_VOXEL_BUDGET.get("downy", 40)),
		"helferi compact within downy budget")
	var compact_h: float = _downy_extent_y(compact)
	var stretch_h: float = _downy_extent_y(stretched)
	suite.check(stretch_h > compact_h * 1.12,
		"helferi low-light internode stretches (%.3f > %.3f)"
			% [stretch_h, compact_h * 1.12])
	suite.check(stretched.size() <= compact.size(),
		"helferi low-light smoother (fewer/equal segs: %d <= %d)"
			% [stretched.size(), compact.size()])
	# Free throwaway MeshInstance3Ds from the node builder.
	for n in compact:
		if n is Node:
			(n as Node).free()
	for n in stretched:
		if n is Node:
			(n as Node).free()