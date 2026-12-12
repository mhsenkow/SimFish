extends SceneTree

# Form perfection Wave-1 (W1-001 / W1-002) — catalog ReferenceForm must ship
# dorsal + caudal voxels for FAIL cohort species (QUEUE S1).

const FishScript := preload("res://scripts/fish.gd")
const ReferenceForm := preload("res://scripts/fish_reference_form.gd")

const COHORT: Array[String] = [
	"guppy", "neon_tetra", "lemon_tetra", "sailfin_molly", "dwarf_gourami",
	"honey_gourami", "sparkling_gourami", "ram", "peacock", "chili_rasbora",
	"glassdart", "penguin_tetra", "yoyo_loach", "mudsifter", "bristlenose_pleco",
	"otocinclus", "hillstream_loach", "panda_garra", "pygmy_cory", "julii_cory",
]


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_reference_form_fins")
	var cfg: Node = get_root().get_node_or_null("TankConfig")
	if cfg == null:
		push_error("[smoke_reference_form_fins] TankConfig missing")
		quit(1)
		return
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY")
	var host := Node3D.new()
	host.name = "RefFinHost"
	root.add_child(host)

	for species_key: String in COHORT:
		t.check(lib.has(species_key), "library has %s" % species_key)
		if not lib.has(species_key):
			continue
		var entry: Dictionary = lib[species_key]
		var genome: Dictionary = entry.get("genome", {}).duplicate(true)
		genome["species"] = species_key
		var fish: Fish = FishScript.new()
		fish.name = "Fin_%s" % species_key
		host.add_child(fish)
		fish.max_age_s = 240.0
		fish.init_genome(genome)
		t.check(ReferenceForm.PROFILES.has(species_key), "%s catalog ReferenceForm profile" % species_key)
		t.check(fish._voxel_builder != null and fish._voxel_builder.handles.size() > 0,
			"%s builds voxels" % species_key)
		var dorsal_kids: int = 0 if fish._dorsal_pivot == null else fish._dorsal_pivot.get_child_count()
		var tail_kids: int = 0 if fish._tail_pivot == null else fish._tail_pivot.get_child_count()
		var dorsal_n: int = maxi(dorsal_kids, _pivot_voxels(fish, "DorsalPivot"))
		var caudal_n: int = maxi(tail_kids, _pivot_voxels(fish, "TailPivot"))
		if bool(fish.dorsal_absent):
			t.check(dorsal_n == 0, "%s dorsal_absent → no dorsal voxels" % species_key)
		else:
			t.check(dorsal_n > 0, "%s adult dorsal voxels (%d)" % [species_key, dorsal_n])
		t.check(caudal_n > 0, "%s adult caudal voxels (%d)" % [species_key, caudal_n])
		fish.queue_free()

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
