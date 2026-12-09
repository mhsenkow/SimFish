extends SceneTree

# VISUAL_TRUTH_500 #355 — food/waste debris profiles, LOD tier, glint cap.


func _init() -> void:
	var t := TestSupport.Suite.new("debris_forms")

	t.equals(WasteParticleBatch.debris_profile_kind(WasteParticle.KIND_SHRIMP),
		WasteParticleBatch.PROFILE_SHRIMP_PELLET, "shrimp waste uses shrimp_pellet profile")
	t.equals(WasteParticleBatch.debris_profile_kind(WasteParticle.KIND_SNAIL),
		WasteParticleBatch.PROFILE_SNAIL_PELLET, "snail waste profile")
	t.equals(WasteParticleBatch.debris_profile_kind(WasteParticle.KIND_PLANT),
		WasteParticleBatch.PROFILE_PLANT_CHIP, "plant litter profile")
	t.equals(WasteParticleBatch.debris_profile_kind(WasteParticle.KIND_FISH),
		WasteParticleBatch.PROFILE_FISH_CHIP, "fish waste profile")
	t.equals(
		WasteParticleBatch.debris_profile_kind(WasteParticle.KIND_FOOD, WasteParticle.FOOD_SUB_FLAKE),
		WasteParticleBatch.PROFILE_FOOD_FLAKE, "flake food profile")
	t.equals(
		WasteParticleBatch.debris_profile_kind(WasteParticle.KIND_FOOD, WasteParticle.FOOD_SUB_PELLET),
		WasteParticleBatch.PROFILE_FOOD_PELLET, "sinking pellet profile")
	t.equals(
		WasteParticleBatch.debris_profile_kind(WasteParticle.KIND_FOOD, WasteParticle.FOOD_SUB_WORM),
		WasteParticleBatch.PROFILE_FOOD_WORM, "worm treat profile")
	t.equals(
		WasteParticleBatch.debris_profile_kind(WasteParticle.KIND_FOOD, WasteParticle.FOOD_SUB_WAFER),
		WasteParticleBatch.PROFILE_FOOD_WAFER, "wafer food profile")

	var near_tier: int = WasteParticleBatch.lod_tier_for_distance(
		WasteParticleBatch.FAR_LOD_DISTANCE - 1.0)
	var far_tier: int = WasteParticleBatch.lod_tier_for_distance(
		WasteParticleBatch.FAR_LOD_DISTANCE + 2.0)
	t.equals(near_tier, WasteParticleBatch.LOD_NEAR, "inside far radius stays near LOD")
	t.equals(far_tier, WasteParticleBatch.LOD_FAR, "beyond far radius uses far LOD")
	t.in_range(WasteParticleBatch.FAR_LOD_DISTANCE, 8.0, 24.0,
		"FAR_LOD_DISTANCE is a sane tank-scale radius")
	t.check(WasteParticleBatch.CAP >= 64 and WasteParticleBatch.CAP <= 512,
		"waste batch CAP is bounded")

	var shrimp_shape: Vector3 = WasteParticleBatch.scale_profile_for(
		WasteParticle.KIND_SHRIMP, 0, 0.08, WasteParticleBatch.LOD_NEAR)
	var fish_shape: Vector3 = WasteParticleBatch.scale_profile_for(
		WasteParticle.KIND_FISH, 0, 0.08, WasteParticleBatch.LOD_NEAR)
	t.check(absf(shrimp_shape.x - shrimp_shape.z) < 0.0001,
		"shrimp pellet profile is radially symmetric (cylinder read)")
	t.check(shrimp_shape.y > shrimp_shape.x * 1.05,
		"shrimp pellet is taller than wide on the shared mesh")
	t.check(fish_shape.is_equal_approx(Vector3(0.08, 0.08, 0.08)),
		"fish chip stays a near cube at near LOD")

	var imposter: Vector3 = WasteParticleBatch.scale_profile_for(
		WasteParticle.KIND_SHRIMP, 0, 0.08, WasteParticleBatch.LOD_FAR)
	t.check(imposter.x == imposter.y and imposter.y == imposter.z,
		"far LOD uses uniform imposter scale")

	var host := Node3D.new()
	host.name = "DebrisSmokeHost"
	var batch := WasteParticleBatch.new()
	host.add_child(batch)
	var shrimp_wp := WasteParticle.new()
	host.add_child(shrimp_wp)
	shrimp_wp.init(0.18, 1.6, WasteParticle.KIND_SHRIMP)
	var food_wp := WasteParticle.new()
	host.add_child(food_wp)
	food_wp.init(0.2, 1.6, WasteParticle.KIND_FOOD, WasteParticle.FOOD_SUB_PELLET)
	t.check(shrimp_wp.has_batch_slot(), "batched shrimp waste claims a slot")
	t.check(not food_wp.has_batch_slot(), "food keeps fallback mesh, not batch slot")
	t.equals(batch.mesh_instance_count(), 1, "waste debris stays one draw call")

	var glint := GlintBudget.new()
	glint.begin_frame()
	t.equals(glint.remaining(), GlintBudget.MAX_GLINTS_PER_FRAME, "glint budget starts full")
	t.check(glint.try_claim(4), "glint claim succeeds within budget")
	t.equals(glint.used(), 4, "glint used tracks claims")
	t.equals(glint.remaining(), GlintBudget.MAX_GLINTS_PER_FRAME - 4, "glint remaining decrements")
	t.check(glint.try_claim(8), "second glint claim fits remaining budget")
	t.check(not glint.try_claim(1), "glint budget rejects overrun")
	t.equals(GlintBudget.MAX_GLINTS_PER_FRAME, 12, "one authoritative glint cap")

	glint.begin_frame()
	t.check(glint.try_claim(GlintBudget.MAX_GLINTS_PER_FRAME),
		"begin_frame resets glint meter")
	t.check(not glint.try_claim(1), "glint budget is exactly capped per frame")

	quit(t.finish())