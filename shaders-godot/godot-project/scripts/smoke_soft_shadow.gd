extends SceneTree

# VISUAL_TRUTH_500 #100 — analytic soft-shadow include + ToD sun offset (064).

const SOFT_SHADOW_PATH := "res://shaders/soft_shadow.gdshaderinc"


func _init() -> void:
	var t := TestSupport.Suite.new("smoke_soft_shadow")

	t.check(FileAccess.file_exists(SOFT_SHADOW_PATH), "soft_shadow include exists")
	var src: String = FileAccess.get_file_as_string(SOFT_SHADOW_PATH)
	t.check(src.length() > 64, "soft_shadow include is non-empty")
	t.check(src.contains("float soft_shadow_ellipse("), "ellipse projector present")
	t.check(src.contains("float soft_shadow_union("), "soft union present")
	t.check(src.contains("float soft_shadow_capsules("), "capsule array projector present")
	t.check(src.contains("pos_rad[32]"), "position/radius cap is 32")
	t.check(src.contains("dir_len[32]"), "direction/length cap is 32")
	t.check(src.contains("clamp(count, 0, 32)"), "count clamps to 32")
	t.check(src.contains("1.0 - smoothstep"), "shadow strength uses smoothstep falloff")

	var dawn: Vector2 = _sun_shadow_offset(0.0)
	var noon: Vector2 = _sun_shadow_offset(0.25)
	var dusk: Vector2 = _sun_shadow_offset(0.5)
	t.in_range(noon.x, -0.02, 0.02, "noon sun shadow offset X near zero")
	t.in_range(noon.y, -0.02, 0.02, "noon sun shadow offset Y near zero")
	t.check(dawn.length() > noon.length() + 0.05, "dawn casts longer shadows than noon")
	t.check(dusk.length() > noon.length() + 0.05, "dusk casts longer shadows than noon")
	t.check(dawn.x < -0.1, "dawn shadow offset leans west (negative X)")

	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("func _tod_sun_shadow_offset(phase: float) -> Vector2:"),
		"main publishes a ToD sun-shadow offset helper")
	t.check(main_src.contains("VoxelMat.update_substrate_sun_shadow(_tod_sun_shadow_offset(phase))"),
		"substrate shadow upload tracks day phase")

	var voxel_src: String = FileAccess.get_file_as_string("res://scripts/voxel_mat.gd")
	t.check(voxel_src.contains("func update_substrate_sun_shadow(sun_offset: Vector2)"),
		"VoxelMat forwards sun_shadow_offset to substrate materials")

	for fix in ["bar", "spotlight", "gooseneck"]:
		var row: Dictionary = LightingRig.fixture_beam(fix)
		t.check(not row.is_empty(), "fixture beam row for %s" % fix)
		t.check(row.has("mount_above") and row.has("rim_mount_y"),
			"%s fixture mount keys present" % fix)
		var mount_y: float = LightingRig.fixture_mount_above(fix, 9.0)
		t.check(is_finite(mount_y) and mount_y > 0.0,
			"%s fixture_mount_above resolves" % fix)

	quit(t.finish())


# Mirrors main.gd::_tod_sun_shadow_offset (VISUAL_TRUTH_500 #064).
static func _sun_shadow_offset(phase: float) -> Vector2:
	var arc: float = (phase - 0.25) * TAU
	var elev: float = cos(arc)
	var stretch: float = (1.0 - elev) * 0.42
	return Vector2(sin(arc) * stretch, cos(arc) * stretch * 0.15)