extends RefCounted
class_name FishVoxel

# VISUAL_TRUTH #214 catchlight placement and #228 veil-tail depth helpers.

const _DEFAULT_KEY_LIGHT := Vector3(-0.32, 0.68, 0.38)
static var _cached_key_light_dir: Vector3 = Vector3(-0.32, 0.68, 0.38).normalized()


static func set_key_light_dir_world(dir: Vector3) -> void:
	if dir.length_squared() > 0.02:
		_cached_key_light_dir = dir.normalized()


static func sample_key_light_dir_world() -> Vector3:
	return _cached_key_light_dir


static func key_light_dir_local(fish: Node3D) -> Vector3:
	var world: Vector3 = sample_key_light_dir_world()
	if fish == null:
		return world
	return fish.global_basis.inverse() * world


static func catchlight_offsets(key_dir_local: Vector3, eye_core: float, v: float, hp: float,
		eye_lift: float) -> Dictionary:
	var horiz := Vector2(key_dir_local.x, key_dir_local.z)
	if horiz.length_squared() < 0.0004:
		horiz = Vector2(_DEFAULT_KEY_LIGHT.x, _DEFAULT_KEY_LIGHT.z)
	if horiz.length_squared() < 0.0001:
		horiz = Vector2(0.35, -0.22)
	horiz = horiz.normalized()
	var y_base: float = clampf(key_dir_local.y, -0.4, 0.6) * eye_core * 0.25 + 0.04 * v * hp
	var depth: float = horiz.y * eye_core * 0.38 - 0.06 * v
	var offset := Vector3(horiz.x * eye_core * 0.45, y_base, depth)
	return {
		"left": offset + Vector3(0.0, -eye_lift * v * hp, 0.0),
		"right": offset + Vector3(0.0, eye_lift * v * hp, 0.0),
	}


static func veil_depth_offsets(v: float) -> Array[Vector3]:
	return [Vector3(-v * 0.085, 0.0, 0.0), Vector3(v * 0.085, 0.0, 0.0)]