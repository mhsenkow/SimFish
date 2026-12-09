extends RefCounted

# VISUAL_TRUTH_500 #403 — ultra-wide FOV cap and pillar gutter math.

const MAX_ASPECT_FOR_FOV: float = 21.0 / 9.0


## Keep horizontal FOV from widening past what ~21:9 would show at base_fov.
static func effective_fov_for_aspect(base_fov: float, aspect: float) -> float:
	var fov: float = clampf(base_fov, 20.0, 110.0)
	var a: float = maxf(0.4, aspect)
	if a <= MAX_ASPECT_FOR_FOV + 0.01:
		return fov
	var half: float = deg_to_rad(fov) * 0.5
	var half_cap: float = atan(tan(half) * MAX_ASPECT_FOR_FOV / a)
	return clampf(rad_to_deg(half_cap * 2.0), 20.0, 110.0)


## Left/right pillar thickness (px) when the window is wider than MAX_ASPECT_FOR_FOV.
static func ultrawide_pillar_insets(window: Vector2) -> Vector2:
	if window.x < 1.0 or window.y < 1.0:
		return Vector2.ZERO
	var win_aspect: float = window.x / window.y
	if win_aspect <= MAX_ASPECT_FOR_FOV + 0.01:
		return Vector2.ZERO
	var vis_w: float = window.y * MAX_ASPECT_FOR_FOV
	var bar: float = (window.x - vis_w) * 0.5
	if bar < 1.0:
		return Vector2.ZERO
	return Vector2(bar, bar)