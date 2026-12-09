extends SceneTree

# VISUAL_TRUTH_500 #260 — fauna voxel form across species and life stages.

const FishScript := preload("res://scripts/fish.gd")

const MIN_VOXELS: int = 3
const MAX_VOXELS: int = 520

const STAGE_AGES: Array[float] = [0.05, 0.20, 0.55]
const STAGE_MATURITY: Array[int] = [
	FishScript.MATURITY_FRY,
	FishScript.MATURITY_JUVENILE,
	FishScript.MATURITY_ADULT,
]


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_fish_form")
	var cfg: Node = get_root().get_node_or_null("TankConfig")
	if cfg == null:
		push_error("[smoke_fish_form] TankConfig autoload missing")
		quit(1)
		return
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY")
	t.check(lib.size() >= 70, "species library populated (%d)" % lib.size())
	var host := Node3D.new()
	host.name = "FishFormHost"
	root.add_child(host)
	var budgets: Dictionary = {}

	for species_key: String in lib.keys():
		var entry: Dictionary = lib[species_key]
		var genome: Dictionary = entry.get("genome", {}).duplicate(true)
		if genome.is_empty():
			continue
		genome["species"] = species_key
		for si in STAGE_AGES.size():
			var stage_genome: Dictionary = genome.duplicate(true)
			var fish: Fish = FishScript.new()
			fish.name = "Form_%s_%d" % [species_key, si]
			host.add_child(fish)
			fish.max_age_s = 240.0
			fish.init_genome(stage_genome)
			fish.age = STAGE_AGES[si] * fish.max_age_s
			var props: Dictionary = FishGrowth.stage_proportions(STAGE_MATURITY[si])
			t.check(props.has("eye_frac") and props.has("body_depth"),
				"%s stage %d proportions" % [species_key, si])
			var builder = fish.get("_voxel_builder")
			t.check(builder != null, "%s stage %d voxel builder" % [species_key, si])
			if builder == null:
				fish.queue_free()
				continue
			var voxels: int = builder.handles.size()
			t.check(voxels >= MIN_VOXELS,
				"%s stage %d has body voxels (%d)" % [species_key, si, voxels])
			t.check(voxels <= MAX_VOXELS,
				"%s stage %d within voxel budget (%d)" % [species_key, si, voxels])
			if si == STAGE_AGES.size() - 1:
				budgets[species_key] = voxels
			if species_key == "guppy" and si == 0:
				var fry_props: Dictionary = FishGrowth.stage_proportions(FishScript.MATURITY_FRY)
				t.approx(float(fry_props["eye_frac"]), 1.35, "guppy fry eye_frac (#236)")
				t.approx(float(fry_props["body_depth"]), 0.85, "guppy fry body_depth (#236)")
			fish.queue_free()

	t.check(budgets.size() == lib.size(), "recorded adult voxel budgets")
	host.queue_free()
	quit(t.finish())


func _pivot_voxels(fish: Fish, pivot_name: String) -> int:
	if fish._bank_pivot == null or fish.get("_voxel_builder") == null:
		return 0
	var pivot: Node = fish._bank_pivot.find_child(pivot_name, true, false)
	if pivot == null:
		return 0
	var key: String = str(pivot.get_instance_id())
	var total: int = 0
	for batch_v in fish._voxel_builder.get_batches():
		var batch: VoxelBatch = batch_v
		if batch == null or batch.mmi == null:
			continue
		var parent: Node = batch.mmi.get_parent()
		if parent != null and str(parent.get_instance_id()) == key:
			total += int(batch.get("_count"))
	return total