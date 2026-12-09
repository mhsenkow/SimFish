extends RefCounted
class_name LightingRig

# Aimable spot rig + room darkness.
#
# WHAT THIS UNLOCKS. A single clip-on lamp over one corner of an otherwise
# black room: a hard-edged cone raking down and across the tank, a visible
# shaft in the water, everything outside the cone falling to nothing. The
# machinery for that already existed in world.gd - SpotLight3D with a cone
# angle, and _add_god_ray_beam for the shaft - but every number was a
# literal in the fixture builder, so no preset could reach it, the spot
# always hung at a fixed spot pointing a fixed way, and its shaft was
# always a vertical cylinder no matter which way the light aimed.
#
# So: the numbers move out here, presets drive them, and the beam follows
# the light. Everything below is pure so it can be asserted headlessly.
#
# ROOM DARKNESS is deliberately a separate axis from global_intensity.
# Intensity dims the sun; darkness crushes the *room* - sun, ambient and
# background - while leaving the tank fixture untouched, which is what
# makes the tank the only lit object in the frame instead of a slightly
# brighter part of a dim scene.

# Sentinel meaning "leave the fixture's own value alone". Presets set a real
# number to override; everything else keeps the per-fixture defaults so
# adding these knobs cannot silently restyle existing tanks.
const INHERIT: float = -1.0

# Hard bounds. spot_angle above ~80 stops being a cone; attenuation below
# 0.1 is a flat wash with no edge.
const ANGLE_MIN: float = 4.0
const ANGLE_MAX: float = 80.0
const ATTEN_MIN: float = 0.1
const ATTEN_MAX: float = 8.0
const TILT_MAX: float = 75.0

# How far room darkness can crush each channel at 1.0. Ambient keeps a
# sliver so silhouettes stay readable rather than becoming pure black holes.
const DARK_GLOBAL_FLOOR: float = 0.02
const DARK_AMBIENT_FLOOR: float = 0.012


static func resolve_angle(override_deg: float, fixture_default: float) -> float:
	if override_deg <= INHERIT + 0.001:
		return fixture_default
	return clampf(override_deg, ANGLE_MIN, ANGLE_MAX)


static func resolve_attenuation(override_v: float, fixture_default: float) -> float:
	if override_v <= INHERIT + 0.001:
		return fixture_default
	return clampf(override_v, ATTEN_MIN, ATTEN_MAX)


# Where the lamp head sits. Offsets are -1..1 fractions of the tank's own
# half-extent, so a preset reads the same on a nano cube and a 6-footer.
static func head_position(half_w: float, half_d: float, tank_height: float,
		height_above: float, offset_x: float, offset_z: float) -> Vector3:
	return Vector3(
		clampf(offset_x, -1.0, 1.0) * half_w,
		tank_height + height_above,
		clampf(offset_z, -1.0, 1.0) * half_d)


# Spot rotation. Godot's SpotLight3D shines down its local -Z, so straight
# down is a -90 degree X rotation; tilt walks it back toward the horizon and
# yaw swings it around.
static func aim_rotation_deg(tilt_deg: float, yaw_deg: float) -> Vector3:
	var tilt: float = clampf(tilt_deg, -TILT_MAX, TILT_MAX)
	return Vector3(-90.0 + tilt, wrapf(yaw_deg, -180.0, 180.0), 0.0)


# Sentinel for "no aim target set" - fall back to tilt/yaw.
const AIM_OFF: float = -999.0


static func has_aim(aim_x: float, aim_z: float) -> bool:
	return aim_x > AIM_OFF + 1.0 and aim_z > AIM_OFF + 1.0


# Where the cone centre should land, from fractions of the tank's own
# half-extent. (0,0) is the middle of the substrate.
static func aim_target(half_w: float, half_d: float, substrate_y: float,
		aim_x: float, aim_z: float) -> Vector3:
	return Vector3(
		clampf(aim_x, -1.0, 1.0) * half_w,
		substrate_y,
		clampf(aim_z, -1.0, 1.0) * half_d)


# Rotation that points a SpotLight3D's cone at `target`.
#
# WHY THIS REPLACED EULER COMPOSITION. tilt/yaw were ADDED to whatever rake
# a fixture already had baked in - the gooseneck carried (-78, -18) tuned
# for its original hard-coded position. Move the lamp to a corner and those
# same angles now point it out through the back wall, because a rotation
# offset cannot know where the lamp ended up. Aiming at a point is
# self-correcting: it works for any head position, tank size or shape.
static func look_rotation_deg(head: Vector3, target: Vector3) -> Vector3:
	var dir: Vector3 = target - head
	if dir.length_squared() < 1e-6:
		return Vector3(-90.0, 0.0, 0.0)
	dir = dir.normalized()
	# A perfectly vertical direction is degenerate for looking_at's up
	# vector; straight down is exactly what -90 on X already means.
	if absf(dir.dot(Vector3.UP)) > 0.9995:
		return Vector3(-90.0 if dir.y < 0.0 else 90.0, 0.0, 0.0)
	# Basis.looking_at aligns -Z with dir, which is where a spot shines.
	var b := Basis.looking_at(dir, Vector3.UP)
	var e: Vector3 = b.get_euler()
	return Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))


# Unit direction from a head to an aim target.
static func aim_direction_to(head: Vector3, target: Vector3) -> Vector3:
	var d: Vector3 = target - head
	if d.length_squared() < 1e-8:
		return Vector3.DOWN
	return d.normalized()


# Unit direction the cone points, for the shaft mesh to follow.
static func aim_direction(tilt_deg: float, yaw_deg: float) -> Vector3:
	var rot: Vector3 = aim_rotation_deg(tilt_deg, yaw_deg)
	var b := Basis.from_euler(Vector3(
		deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z)))
	return (-b.z).normalized()


# The direction a spot actually shines: its own -Z axis. Reading the basis
# is exact for any rotation, including look-at rotations with a non-zero
# roll that a tilt/yaw reconstruction would drop.
static func spot_forward(spot: Node3D) -> Vector3:
	if spot == null:
		return Vector3.DOWN
	var f: Vector3 = -spot.transform.basis.z
	if f.length_squared() < 1e-8:
		return Vector3.DOWN
	return f.normalized()


# Tank footprint as inward half-planes for the shaft shader: a point p is
# inside when dot(plane.xy, p.xz) <= plane.z. Up to 8, matching the shader's
# array size; more corners than that fall back to no clipping rather than
# silently clipping against a partial polygon.
static func footprint_planes(corners: Array) -> Array[Plane]:
	var out: Array[Plane] = []
	var n: int = corners.size()
	if n < 3 or n > 8:
		return out
	# Centroid, so each edge normal can be pointed outward consistently.
	var cx: float = 0.0
	var cz: float = 0.0
	for c in corners:
		cx += c.x
		cz += c.z
	cx /= float(n)
	cz /= float(n)
	for i in n:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % n]
		var e := Vector2(b.x - a.x, b.z - a.z)
		if e.length_squared() < 1e-8:
			continue
		var nrm := Vector2(e.y, -e.x).normalized()
		if nrm.dot(Vector2(a.x - cx, a.z - cz)) < 0.0:
			nrm = -nrm
		out.append(Plane(nrm.x, 0.0, nrm.y, nrm.dot(Vector2(a.x, a.z))))
	return out


# Packed for the shader uniform: (nx, nz, d, 0).
static func footprint_plane_vec4s(corners: Array) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for p in footprint_planes(corners):
		out.append(Vector4(p.normal.x, p.normal.z, p.d, 0.0))
	while out.size() < 8:
		out.append(Vector4.ZERO)
	return out


# Is this xz point inside the footprint? Shares the plane maths with the
# shader so the CPU and GPU cannot disagree about where the glass is.
static func inside_footprint(x: float, z: float, corners: Array,
		slack: float = 0.0) -> bool:
	var planes: Array[Plane] = footprint_planes(corners)
	if planes.is_empty():
		return true
	for p in planes:
		if Vector2(p.normal.x, p.normal.z).dot(Vector2(x, z)) - p.d > slack:
			return false
	return true


# Orientation for the visible shaft mesh.
#
# CylinderMesh runs along local +Y, and god_ray.gdshader reads its gradient
# off UV.y with 0 at the cylinder's TOP - the lamp end, where the shaft is
# brightest and sealed. So local -Y must point ALONG the beam and local +Y
# back at the lamp. Mapping +Y onto the beam instead puts the bright sealed
# end on the gravel and fades it upward, which renders as a shaft starting
# at the bottom of the tank and shining up.
static func beam_basis(aim: Vector3) -> Basis:
	if aim.length_squared() < 1e-8:
		return Basis()
	var a: Vector3 = aim.normalized()
	# Near-vertical: leave the cylinder upright. +Y is already world-up,
	# i.e. already pointing back at the lamp.
	if absf(a.dot(Vector3.UP)) >= 0.999:
		return Basis()
	return Basis.looking_at(-a, Vector3.UP) \
		* Basis(Vector3.RIGHT, deg_to_rad(-90.0))


# Beam length along an explicit direction (the vector form of beam_length).
static func beam_span(head_y: float, substrate_y: float, dir: Vector3,
		max_len: float) -> float:
	var drop: float = head_y - substrate_y
	if drop <= 0.05:
		return 0.0
	if dir.y > -0.08:
		return max_len
	return minf(drop / -dir.y, max_len)


# Distance from the lamp head to the substrate along the aim direction. A
# tilted beam travels further before it lands than a vertical one, and a
# beam aimed at or above the horizon never lands at all.
static func beam_length(head_y: float, substrate_y: float,
		tilt_deg: float, yaw_deg: float, max_len: float) -> float:
	var drop: float = head_y - substrate_y
	if drop <= 0.05:
		return 0.0
	var dir: Vector3 = aim_direction(tilt_deg, yaw_deg)
	if dir.y > -0.08:
		return max_len
	return minf(drop / -dir.y, max_len)


# Godot's spot_angle is an angular RADIUS, not the full cone width.
# Keep the visible shaft and analytic light pool on the same cone.
static func beam_end_radius(length: float, angle_deg: float) -> float:
	return maxf(0.02, length * tan(deg_to_rad(
		clampf(angle_deg, ANGLE_MIN, ANGLE_MAX))))


# Room light after darkness. Never negative, and never quite zero so a
# fully dark room still resolves shapes rather than clipping to a void.
static func darkened(energy: float, darkness: float) -> float:
	var d: float = clampf(darkness, 0.0, 1.0)
	return maxf(energy * (1.0 - d), DARK_GLOBAL_FLOOR)


static func darkened_ambient(energy: float, cap: float, darkness: float) -> float:
	var d: float = clampf(darkness, 0.0, 1.0)
	return maxf(minf(energy, cap) * (1.0 - d), DARK_AMBIENT_FLOOR)


# --- Room lights --------------------------------------------------------
#
# The room carries five lights of its own (side fill, wall bounce, tank
# spill, desk rim, window glow) built in world_room_builder.gd and driven
# off the daylight curve. room_darkness originally missed all of them,
# which is why a "dark room" still rendered a brightly lit wall that was
# the brightest thing in frame - the exact opposite of the intent.
#
# They split into two kinds and must be treated differently:
#
#   room fill  - ambient light that exists whether or not the tank is on.
#                A dark room has none of this, so darkness crushes it.
#   tank spill - light thrown BY the tank onto its surroundings. A lit tank
#                in a black room still glows onto the desk and wall; killing
#                this makes the tank look pasted on rather than present in
#                the room, so darkness only trims it.
const SPILL_KEEP: float = 0.45


static func room_fill(energy: float, darkness: float) -> float:
	return maxf(0.0, energy) * (1.0 - clampf(darkness, 0.0, 1.0))


static func tank_spill(energy: float, darkness: float) -> float:
	var d: float = clampf(darkness, 0.0, 1.0)
	return maxf(0.0, energy) * (1.0 - d * (1.0 - SPILL_KEEP))


# Visible shaft opacity. Darkness helps the beam read - a shaft is only
# visible against a dark surround - so it lifts with the room going down.
static func beam_alpha(base_alpha: float, strength: float,
		darkness: float) -> float:
	var lift: float = 1.0 + clampf(darkness, 0.0, 1.0) * 0.85
	return clampf(base_alpha * maxf(0.0, strength) * lift, 0.0, 1.0)


# --- Analytic cone for the unshaded voxel pipeline ----------------------
#
# Every voxel/foliage shader is `render_mode unshaded`, so nothing in the
# tank responds to a light on its own - a plant renders the same whether
# the lamp points at it or at the far wall, and turning shadows on in the
# spot changes nothing. The cone is therefore evaluated in-shader from
# these globals (see shaders/beam_cone.gdshaderinc).

# How dark the world goes OUTSIDE the cone at full darkness. Not 0 - the
# unlit half must still read as shape rather than a hole in the frame.
const CONE_AMBIENT_FLOOR: float = 0.30
# Softness of the cone rim as a fraction of its half-angle.
const CONE_INNER_FRAC: float = 0.55

# How dark the world goes outside the cone in a NORMALLY LIT room, i.e. at
# room_darkness 0 (VISUAL_DIRECTIONS #1).
#
# This used to be 1.0, which meant the cone multiplied everything by exactly
# one and the analytic light model - the only light model the unshaded
# pipeline has - did nothing at all unless the player went and turned room
# darkness up. Sixteen lights in world.gd, 343 lines of rig, and at default
# settings a plant under the lamp rendered identically to a plant in the far
# corner. A 2026-09-13 capture measured the whole tank inside a 23-level
# luminance band for exactly this reason.
#
# 0.74 is a lit room with a lamp in it: a clear pool under the fixture,
# corners that fall away, nothing crushed. room_darkness still walks it the
# rest of the way down to CONE_AMBIENT_FLOOR.
const CONE_SHAPING_FLOOR: float = 0.74


# --- Fixture beam table (VISUAL_TRUTH_500 #011) -------------------------
#
# One row per visible housing type. world.gd's fixture build, god-ray shafts,
# and iaq_beam_* uploads all read these numbers so a bar, pendant and
# gooseneck cannot drift apart again.
#
# mount_above < 0 → use TankConfig.light_height (pendant / bar).
# rim_mount_y < 0 → not rim-clamped (pendant / bar).
const FIXTURE_BEAMS: Dictionary = {
	"bar": {
		"home": Vector2.ZERO,
		"mount_above": -1.0,
		"rim_mount_y": -1.0,
		"spot_count": 4,
		"spot_angle": 42.0,
		"spot_angle_sphere": 58.0,
		"spot_attenuation": 2.0,
		"spot_range_extra": 3.0,
		"cone_inner_frac": 0.55,
		"angle_scale": 1.0,
		"penumbra": 0.09,
		"fringe_gain": 0.18,
		"height_ref": 1.4,
		"spread_min": 0.65,
		"spread_max": 1.9,
		"beam_length_scale": 2.6,
		"shaft_top_radius": 0.18,
		"shaft_line_width_min": 0.6,
		"shaft_line_width_max": 1.4,
		# VISUAL_TRUTH #066 — bar lamp spots span this fraction of the mesh.
		"spot_span_frac": 0.9,
		"spot_end_inset_frac": 0.45,
		"spot_t_min": 0.08,
		"spot_t_max": 0.92,
	},
	"spotlight": {
		"home": Vector2.ZERO,
		"mount_above": -1.0,
		"rim_mount_y": -1.0,
		"spot_count": 1,
		"spot_angle": 38.0,
		"spot_angle_sphere": 56.0,
		"spot_attenuation": 1.4,
		"spot_attenuation_sphere": 0.9,
		"spot_range_extra": 3.0,
		"cone_inner_frac": 0.62,
		"angle_scale": 1.0,
		"penumbra": 0.04,
		"fringe_gain": 0.18,
		"height_ref": 1.4,
		"spread_min": 0.65,
		"spread_max": 1.9,
		"beam_length_scale": 2.6,
		"shaft_top_radius": 0.18,
		"shaft_line_width_min": 1.0,
		"shaft_line_width_max": 1.0,
		# VISUAL_TRUTH #068 — tight core plus a dim wide spill ring.
		"core_inner_frac": 0.78,
		"spill_angle_mult": 2.2,
		"spill_inner_frac": 0.38,
		"spill_gain": 0.24,
	},
	"gooseneck": {
		"home": Vector2(0.15, -0.80),
		"mount_above": 0.62,
		"rim_mount_y": 0.05,
		"spot_count": 1,
		"spot_angle": 22.0,
		"spot_attenuation": 2.0,
		"spot_range_extra": 4.0,
		"cone_inner_frac": 0.88,
		"angle_scale": 0.72,
		"penumbra": 0.06,
		"fringe_gain": 0.18,
		"height_ref": 1.4,
		"spread_min": 0.65,
		"spread_max": 1.9,
		"beam_length_scale": 2.6,
		"shaft_top_radius": 0.18,
		"shaft_line_width_min": 1.0,
		"shaft_line_width_max": 1.0,
		# VISUAL_TRUTH #067 — elliptical pool shifted with the bent neck.
		"pool_offset": Vector2(0.16, -0.22),
		"pool_ellipse": Vector2(1.18, 0.76),
	},
}


# How the housing meets the glass (VISUAL_TRUTH #132). Resolved from the
# world's vessel_style id and/or a vessel preset slug.
const FIXTURE_MOUNTS: Dictionary = {
	"style": {
		0: "resting_feet",
		1: "clip_rim",
		2: "clip_rim",
		3: "resting_feet",
		4: "clamp_arms",
		5: "resting_feet",
		6: "hood_housed",
	},
	"preset": {
		"fishbowl": "clip_rim",
		"round_column": "clip_rim",
		"rimless_60p": "clamp_arms",
		"cube_30c": "clamp_arms",
		"reef_cube_20": "clamp_arms",
		"long_20g": "hood_housed",
		"standard_120g": "hood_housed",
	},
}


static func fixture_beam(fixture_type: String) -> Dictionary:
	if FIXTURE_BEAMS.has(fixture_type):
		return FIXTURE_BEAMS[fixture_type]
	return FIXTURE_BEAMS["bar"]


static func fixture_home_offset(fixture_type: String) -> Vector2:
	return fixture_beam(fixture_type).get("home", Vector2.ZERO)


static func fixture_mount_above(fixture_type: String, light_height: float) -> float:
	var m: float = float(fixture_beam(fixture_type).get("mount_above", -1.0))
	return light_height if m < 0.0 else m


static func fixture_rim_y(tank_height: float, fixture_type: String) -> float:
	var rim: float = float(fixture_beam(fixture_type).get("rim_mount_y", -1.0))
	return tank_height if rim < 0.0 else tank_height + rim


static func fixture_default_angle(fixture_type: String, sphere_tank: bool) -> float:
	var row: Dictionary = fixture_beam(fixture_type)
	if sphere_tank and row.has("spot_angle_sphere"):
		return float(row["spot_angle_sphere"])
	return float(row.get("spot_angle", 42.0))


static func fixture_default_attenuation(fixture_type: String, sphere_tank: bool) -> float:
	var row: Dictionary = fixture_beam(fixture_type)
	if sphere_tank and row.has("spot_attenuation_sphere"):
		return float(row["spot_attenuation_sphere"])
	return float(row.get("spot_attenuation", 2.0))


static func shaped_cone(fixture_type: String, spot_angle: float, spot_range: float,
		light_height: float, energy: float) -> Vector4:
	var row: Dictionary = fixture_beam(fixture_type)
	var height_ref: float = float(row.get("height_ref", 1.4))
	var smin: float = float(row.get("spread_min", 0.65))
	var smax: float = float(row.get("spread_max", 1.9))
	var spread: float = clampf(light_height / height_ref, smin, smax)
	var angle: float = spot_angle * spread * float(row.get("angle_scale", 1.0))
	energy *= clampf(1.0 / spread, 0.45, 1.35)
	return cone_params(angle, spot_range, energy,
		float(row.get("cone_inner_frac", CONE_INNER_FRAC)))


static func beam_penumbra_vec(fixture_type: String) -> Vector2:
	var row: Dictionary = fixture_beam(fixture_type)
	return Vector2(float(row.get("penumbra", 0.06)),
		float(row.get("fringe_gain", 0.18)))


static func mount_for_vessel(vessel_style: int, preset_id: String = "") -> String:
	if preset_id != "":
		var presets: Variant = FIXTURE_MOUNTS.get("preset", {})
		if presets is Dictionary and presets.has(preset_id):
			return str(presets[preset_id])
	var styles: Variant = FIXTURE_MOUNTS.get("style", {})
	if styles is Dictionary and styles.has(vessel_style):
		return str(styles[vessel_style])
	return "resting_feet"


# Visible bar mesh length along X (_build_light_fixture world.gd).
static func bar_mesh_length(half_w: float, size_frac: float) -> float:
	return maxf(0.0, size_frac) * maxf(0.0, half_w) * 2.0


# Half-axis of the analytic bar segment, matched to spot placement on the mesh.
static func bar_beam_axis_half(half_w: float, size_frac: float) -> float:
	var row: Dictionary = fixture_beam("bar")
	var bar_len: float = bar_mesh_length(half_w, size_frac)
	if bar_len < 0.01:
		return 0.0
	var inset: float = float(row.get("spot_end_inset_frac", 0.45))
	var span: float = float(row.get("spot_span_frac", 0.9))
	var t_min: float = float(row.get("spot_t_min", 0.08))
	var t_max: float = float(row.get("spot_t_max", 0.92))
	var lo: float = bar_len * (-inset + t_min * span)
	var hi: float = bar_len * (-inset + t_max * span)
	return maxf(0.0, (hi - lo) * 0.5)


static func fixture_pool_offset_world(fixture_type: String, half_w: float,
		half_d: float) -> Vector3:
	var row: Dictionary = fixture_beam(fixture_type)
	var off: Variant = row.get("pool_offset", Vector2.ZERO)
	if off is Vector2:
		var v: Vector2 = off
		return Vector3(v.x * half_w, 0.0, v.y * half_d)
	return Vector3.ZERO


static func fixture_pool_ellipse(fixture_type: String) -> Vector2:
	var row: Dictionary = fixture_beam(fixture_type)
	var ell: Variant = row.get("pool_ellipse", Vector2.ONE)
	return ell if ell is Vector2 else Vector2.ONE


static func fixture_spill_gain(fixture_type: String) -> float:
	return maxf(0.0, float(fixture_beam(fixture_type).get("spill_gain", 0.0)))


static func fixture_spill_cone(fixture_type: String, spot_angle: float,
		spot_range: float) -> Vector4:
	var row: Dictionary = fixture_beam(fixture_type)
	var gain: float = float(row.get("spill_gain", 0.0))
	if gain <= 0.0:
		return Vector4.ZERO
	var mult: float = float(row.get("spill_angle_mult", 1.0))
	var spill_angle: float = spot_angle * mult
	var inner_frac: float = float(row.get("spill_inner_frac", 0.4))
	return cone_params(spill_angle, spot_range, 1.0, inner_frac)


static func fixture_core_inner_frac(fixture_type: String) -> float:
	var row: Dictionary = fixture_beam(fixture_type)
	if row.has("core_inner_frac"):
		return float(row["core_inner_frac"])
	return float(row.get("cone_inner_frac", CONE_INNER_FRAC))


# Merged segment + per-type beam shaping for shader / plant irradiance uploads.
static func apply_fixture_beam(fixture_type: String, half_w: float, half_d: float,
		size_frac: float = 0.75, spot_angle: float = 42.0,
		spot_range: float = 20.0, positions: Array = []) -> Dictionary:
	var kind: String = fixture_type
	if not FIXTURE_BEAMS.has(kind):
		kind = "bar"
	var seg: Dictionary = beam_segment(positions)
	var axis: Vector3 = seg["axis"]
	var origin: Vector3 = seg["origin"]
	var is_line: bool = bool(seg["is_line"])
	if kind == "bar":
		var mesh_half: float = bar_beam_axis_half(half_w, size_frac)
		if positions.is_empty():
			origin = Vector3.ZERO
		if mesh_half > axis.length():
			axis = Vector3(mesh_half, 0.0, 0.0)
			is_line = mesh_half > 0.15
	return {
		"origin": origin,
		"axis": axis,
		"is_line": is_line,
		"pool_offset": fixture_pool_offset_world(kind, half_w, half_d),
		"pool_ellipse": fixture_pool_ellipse(kind),
		"spill_cone": fixture_spill_cone(kind, spot_angle, spot_range),
		"spill_gain": fixture_spill_gain(kind),
		"core_inner_frac": fixture_core_inner_frac(kind),
		"bar_mesh_length": bar_mesh_length(half_w, size_frac),
		"bar_axis_half": axis.length(),
	}


# Collapse a fixture's spot positions into the segment the shader should treat
# as the light source: {origin, axis, is_line}.
#
# A bar fixture is built as four SpotLights spaced along the housing and only
# the first was ever published to the shader globals, so the commonest fixture
# in the game lit the tank from one end. Taking the extremes of the set gives
# the housing back its length; a single-spot fixture returns a zero axis and
# the shader's segment maths collapses to a point.
static func beam_segment(positions: Array) -> Dictionary:
	var out: Dictionary = {
		"origin": Vector3.ZERO, "axis": Vector3.ZERO, "is_line": false,
	}
	if positions.is_empty():
		return out
	var lo: Vector3 = positions[0]
	var hi: Vector3 = positions[0]
	for p in positions:
		var v: Vector3 = p
		lo = Vector3(minf(lo.x, v.x), minf(lo.y, v.y), minf(lo.z, v.z))
		hi = Vector3(maxf(hi.x, v.x), maxf(hi.y, v.y), maxf(hi.z, v.z))
	out["origin"] = (lo + hi) * 0.5
	var axis: Vector3 = (hi - lo) * 0.5
	# Below a few centimetres the "bar" is a point and the extra branch in the
	# shader buys nothing.
	out["is_line"] = axis.length() > 0.15
	out["axis"] = axis if out["is_line"] else Vector3.ZERO
	return out


# (cos_outer, cos_inner, range, energy) for the shader global.
static func cone_params(angle_deg: float, reach: float,
		energy: float, inner_frac: float = -1.0) -> Vector4:
	var half: float = clampf(angle_deg, ANGLE_MIN, ANGLE_MAX)
	var frac: float = CONE_INNER_FRAC if inner_frac < 0.0 else clampf(inner_frac, 0.2, 0.95)
	var cos_outer: float = cos(deg_to_rad(half))
	var cos_inner: float = cos(deg_to_rad(half * frac))
	return Vector4(cos_outer, cos_inner, maxf(0.1, reach),
		maxf(0.0, energy))


static func day_ease(daylight: float) -> float:
	var u: float = clampf((daylight - 0.05) / 0.50, 0.0, 1.0)
	return 0.5 - 0.5 * cos(u * PI)


# VISUAL_TRUTH #096 — golden hour before scheduled lights-off: warmth and
# shadow stretch (064) share one ease curve over the final 20 minutes.
const GOLDEN_HOUR_PRE_LIGHTS_H: float = 20.0 / 60.0


static func golden_hour_curve(tod_hours: float, lights_off_hour: float = 20.0) -> Dictionary:
	var span: float = GOLDEN_HOUR_PRE_LIGHTS_H
	var start: float = lights_off_hour - span
	var h: float = fposmod(tod_hours, 24.0)
	var active: bool = h >= start and h < lights_off_hour
	var t: float = 0.0
	if active:
		t = clampf((h - start) / span, 0.0, 1.0)
	var gh_ease: float = t * t * (3.0 - 2.0 * t)
	return {
		"active": active,
		"t": t,
		"sunset_warmth": gh_ease,
		"shadow_length_mul": lerpf(1.0, 1.50, gh_ease),
	}


# VISUAL_TRUTH #081 — beam energy breathes with passing cloud cover.
const OVERCAST_CLOUD_PERIOD_S: float = 36.0


static func overcast_cloud_mod(time_s: float, is_overcast: bool) -> float:
	if not is_overcast:
		return 1.0
	var phase: float = (time_s / OVERCAST_CLOUD_PERIOD_S) * TAU
	return 1.0 + 0.08 * sin(phase)


# VISUAL_TRUTH #098 — rare single-frame fluorescent dips (opt-in; not for RM).
static func fluorescent_flicker_gain(time_s: float, enabled: bool, reduced_motion: bool) -> float:
	if not enabled or reduced_motion:
		return 1.0
	var frame: int = int(floor(time_s * 60.0))
	var h: float = fposmod(sin(float(frame) * 12.9898) * 43758.5453, 1.0)
	if h > 0.9925:
		return 0.76
	return 1.0


# Independent lamp dimmer, shared by rendering and photosynthesis. The
# optional schedule follows the solar bell without changing the animal clock.
# A manual lamp still works at any hour; a disabled lamp has exactly zero output.
static func fixture_output(cfg: Node, daylight: float) -> float:
	if cfg == null:
		return 0.5 * day_ease(daylight)
	if not bool(cfg.light_master_enabled) or not bool(cfg.tank_lights_on):
		return 0.0
	var output: float = clampf(float(cfg.tank_fixture_intensity), 0.0, 1.5)
	var spectrum: Vector3 = linear_light_rgb(tint_light(cfg.tank_fixture_color, config_light_tint(cfg)))
	output *= maxf(spectrum.x, maxf(spectrum.y, spectrum.z))
	if cfg.get("fixture_follow_day_cycle") == true:
		output *= day_ease(clampf(daylight, 0.0, 1.0))
	return output


# CPU counterpart of iaq_beam_at: normalized coverage before water/canopy
# attenuation. Plants and rendered light share the same footprint and edge.
static func beam_coverage(pos: Vector3, origin: Vector3, axis: Vector3,
		direction: Vector3, params: Vector4, falloff: Vector4 = Vector4.ZERO,
		penumbra: float = 0.06, fringe_gain: float = 0.18,
		pool_offset: Vector3 = Vector3.ZERO, pool_ellipse: Vector2 = Vector2.ONE,
		spill_cone: Vector4 = Vector4.ZERO, spill_gain: float = 0.0) -> float:
	var sample: Vector3 = pos - pool_offset
	var ell: Vector2 = pool_ellipse
	if ell.x > 0.01:
		sample.x /= ell.x
	if ell.y > 0.01:
		sample.z /= ell.y
	var src: Vector3 = origin
	var span2: float = axis.length_squared()
	if span2 > 0.0225:
		src += axis * clampf((sample - src).dot(axis) / span2, -1.0, 1.0)
	var to_pos: Vector3 = sample - src
	var dist: float = to_pos.length()
	if dist < 0.0001:
		return 0.0
	var dir_n: Vector3 = direction.normalized()
	var cd: float = (to_pos / dist).dot(dir_n)
	var edge: float = smoothstep(params.x, params.y, cd)
	var fringe: float = smoothstep(params.x - penumbra, params.x, cd) * fringe_gain
	var core: float = maxf(edge, fringe)
	if spill_gain > 0.0 and spill_cone.x < spill_cone.y - 1e-6:
		var spill_edge: float = smoothstep(spill_cone.x, spill_cone.y, cd)
		core = maxf(core, spill_edge * spill_gain)
	return clampf(core, 0.0, 1.0) \
		* (1.0 - smoothstep(params.z * 0.55, params.z, dist)) * distance_falloff(dist, falloff)


# Finite emitter softening prevents the point-source singularity. Reference
# distance calibrates arbitrary game units; it does not follow lamp height.
# A long bar approximates a line source nearby and a point source far away.
static func distance_falloff(dist: float, falloff: Vector4) -> float:
	if falloff.x <= 0.0:
		return 1.0
	var exponent: float = falloff.z
	if falloff.w > 0.0:
		exponent = lerpf(1.0, 2.0, smoothstep(falloff.w, falloff.w * 4.0, dist))
	var ratio: float = falloff.x * falloff.x / maxf(dist * dist + falloff.y * falloff.y, 0.0001)
	return clampf(pow(ratio, exponent * 0.5), 0.0, 1.5)


# (r, g, b, ambient_outside). Darkness drives how far the unlit half falls,
# so the same lamp reads as a gentle pool in a lit room and as the only
# light source in a dark one.
# Packed vec4 globals have no source_color annotation. Convert picker sRGB
# once on the CPU; shader light multiplication is performed in linear RGB.
static func linear_light_rgb(color: Color) -> Vector3:
	var linear: Color = color.srgb_to_linear()
	return Vector3(maxf(linear.r, 0.0), maxf(linear.g, 0.0), maxf(linear.b, 0.0))


static func cone_tint(color: Color, darkness: float,
		shaping: float = 1.0) -> Vector4:
	var d: float = clampf(darkness, 0.0, 1.0)
	# `shaping` (TankConfig.light_shaping) scales how much the cone is allowed
	# to shape a lit room. 0 restores the pre-VISUAL_DIRECTIONS behaviour where
	# the lamp only mattered once the room was blacked out.
	var lit_floor: float = lerpf(1.0, CONE_SHAPING_FLOOR, clampf(shaping, 0.0, 1.0))
	var ambient: float = lerpf(lit_floor, CONE_AMBIENT_FLOOR, d)
	var rgb: Vector3 = linear_light_rgb(color)
	return Vector4(rgb.x, rgb.y, rgb.z, ambient)


# How much the tank's own lamp owns the scene, 0..1.
#
# WHY THIS IS NOT JUST deep_night. The fixture and its visible shaft blend
# between a "daytime" term driven by the SUN and a "night" term driven by
# the lamp, using deep_night as the mix. That is right in a normal room and
# wrong the moment room_darkness is turned up: the daytime term reads
# global_energy, which darkness has just crushed to nothing, so a blacked
# out room lost its beam every morning and the lamp appeared to switch off.
#
# A 0.97-dark room IS night as far as the tank is concerned, whatever the
# clock says. Taking the max means darkness alone can hand the scene to the
# lamp without touching the day cycle the rest of the sim runs on.
static func lamp_dominance(deep_night: float, darkness: float) -> float:
	return clampf(maxf(clampf(deep_night, 0.0, 1.0),
		clampf(darkness, 0.0, 1.0)), 0.0, 1.0)


# How far NIGHT alone is allowed to crush the room, before the player's own
# room_darkness setting is considered (VISUAL_DIRECTIONS #15).
#
# The day/night machinery is genuinely good — a second night palette LUT, a
# smooth blend driven by daylight(), highlight burnthrough so emissives stay
# bright against the moonlit field. It is all TINT. The composition at midnight
# is identical to the composition at noon: the same surfaces, lit the same way,
# in different colours.
#
# In a real room the difference is not the colour of the light, it is WHERE the
# light is. At night the room stops being lit and the tank becomes the only
# light source in it, and everything not in the tank falls away. That inversion
# needs the room to darken on the clock, not only when a player finds a slider.
#
# Not 1.0: a pitch-black room is a deliberate choice (room_darkness is still
# there for it), not what an unattended tank looks like at 2am with a street
# lamp outside.
const NIGHT_ROOM_DARKNESS: float = 0.72


# The darkness the room should actually be rendered at: the player's setting,
# or what the clock implies, whichever is deeper. Taking the max rather than
# adding means a player who has set 0.9 does not get pushed to 1.0 at midnight,
# and a player who has set 0 still gets a night.
static func effective_room_darkness(player_darkness: float,
		deep_night: float) -> float:
	return clampf(maxf(clampf(player_darkness, 0.0, 1.0),
		clampf(deep_night, 0.0, 1.0) * NIGHT_ROOM_DARKNESS), 0.0, 1.0)


# --- The lit tank in a dim room (2026-09-29 alive pass) -----------------
#
# THE BUG. global_intensity is the SUN/ROOM axis, but the only place it turned
# into brightness was the post pass's palette_tint, which multiplies the whole
# frame. The post pass cannot tell the room from the tank, so a preset that
# asks for a dim room around a lit tank (backlit_jungle: global 0.32) dimmed
# the tank with it - a measured x0.69 on every pixel. The raw 3D frame of the
# Vallisneria jungle sat at a photo-like median of 145; the shipped frame at
# 103, with nothing brighter than 140 anywhere.
#
# So the dimming is split. The post tint keeps the part the lit tank is not
# spared from, and the rest moves into the cone's AMBIENT term through the
# iaq_room_light global (beam_cone.gdshaderinc): outside the cone - the room,
# the tank's shadows - lands exactly as dark as before, inside it the tank
# renders at its lamp's brightness. A pool of light in a dim room.

# The legacy post-tint curve, anchored at 0.5 -> 1.0 so saved tanks keep their
# look: dims toward 0.15 below the anchor, lifts to 1.25 above it.
static func global_brightness(global_intensity: float) -> float:
	var e: float = clampf(global_intensity, 0.0, 1.0)
	if e <= 0.5:
		return 0.15 + (e / 0.5) * 0.85
	return 1.0 + ((e - 0.5) / 0.5) * 0.25


# How much of the room's dimness a lit tank is spared, 0..1. A fixture at a
# quarter of its range already owns the tank's brightness; one that is off
# spares nothing, and the whole frame dims with the room as it always did.
static func lamp_hold(tank_lit: bool, fixture_energy: float) -> float:
	if not tank_lit:
		return 0.0
	return smoothstep(0.0, 0.25, maxf(fixture_energy, 0.0))


# Brightness the post tint applies to the whole frame. Never brighter than the
# sun already made it - the hold only takes dimming away, it adds no light.
static func frame_brightness(global_b: float, hold: float) -> float:
	if global_b >= 1.0:
		return global_b
	return lerpf(global_b, 1.0, clampf(hold, 0.0, 1.0))


# What the room geometry must still multiply by so that, after the post tint,
# it lands where the legacy single tint put it.
static func room_light(global_b: float, frame_b: float) -> float:
	return clampf(global_b / maxf(frame_b, 0.001), 0.0, 1.0)


# --- Light tint (TankConfig.light_tint_rgb) ----------------------------
#
# The LED's own spectrum, separate from tank_fixture_color because every
# lighting preset rewrites the fixture colour while a tank's lamp does not
# change when the player picks "Golden hour". Normalised so the brightest
# channel keeps its value: a pink full-spectrum LED is a pink light of the
# same strength, not a dimmer white one. White is the identity.
static func config_light_tint(cfg: Object) -> Color:
	if cfg == null:
		return Color.WHITE
	var v: Variant = cfg.get("light_tint_rgb")
	return v if v is Color else Color.WHITE


static func tint_light(color: Color, tint: Color) -> Color:
	var m: float = maxf(maxf(tint.r, tint.g), maxf(tint.b, 0.001))
	return Color(color.r * tint.r / m, color.g * tint.g / m,
		color.b * tint.b / m, color.a)


# --- Rear backlight as shader globals ----------------------------------
#
# The OmniLight's light_energy is backlight_intensity * 1.15 (world.gd); the
# shaders want 0..1-ish so a jungle preset's rear lamp lifts a lit leaf edge
# without blowing the palette. Clamped: a slider pushed past its range must
# not turn the back of the tank into a white sheet.
static func backlight_energy(light_energy: float) -> float:
	return clampf(light_energy / 1.15, 0.0, 1.5)


# att = 1 / (1 + k d^2) with 0.5 at half range and 0.2 at full range.
static func backlight_falloff(omni_range: float) -> float:
	return 4.0 / maxf(omni_range * omni_range, 0.01)


# --- Lit in-scatter (iaq_scatter_light) --------------------------------
#
# The water column's haze was a fixed teal (iaq_water_body), so distance
# greyed everything toward teal whatever the lamp was. Real haze is the lamp's
# light scattered back at the eye: pink under a pink LED, cream under warm
# white. rgb = the lamp colour normalised to its brightest channel, a = how far
# the haze takes that colour (0 = legacy teal). Scaled by energy so a dimmed
# lamp scatters less of itself, and by shaping so 0 restores the old look.
static func scatter_light(color: Color, energy: float, shaping: float = 1.0) -> Vector4:
	var rgb: Vector3 = linear_light_rgb(color)
	var m: float = maxf(maxf(rgb.x, rgb.y), maxf(rgb.z, 0.001))
	var amount: float = 0.7 * smoothstep(0.0, 0.3, maxf(energy, 0.0)) \
		* clampf(shaping, 0.0, 1.0)
	return Vector4(rgb.x / m, rgb.y / m, rgb.z / m, amount)


# --- The tank as the light source (REAL_TANK top-10 #1) -----------------
#
# The cone's ambient term was one number for the whole scene, so at default
# settings the wall behind the tank was lit exactly as brightly as the water
# in front of it. A lit aquarium in a photograph is the brightest thing in the
# room, its top is brighter than its floor, and the desk and wall beside it are
# lit by it. tank_light splits the ambient by position (iaq_tank_light); the
# glow is the light the tank throws back onto the room (iaq_tank_glow).
#
# Both scale with `tank_glow` (TankConfig) times the lamp hold, so a lamp that
# is off returns the identity and the scene is exactly as it was.

# Room ambient at full glow. Not lower: the room must stay a room, with its
# furniture readable, not turn into a void the tank floats in.
const TANK_GLOW_ROOM_DIM: float = 0.45
# Gain on the lamp-lit colour just under the surface and at the glass floor.
const TANK_GLOW_SURFACE: float = 1.38
const TANK_GLOW_FLOOR: float = 0.80
# Share of the lamp's direct light reaching the room at full glow: what leaks
# past the hood. The spill below is what lights the room instead.
const TANK_GLOW_ROOM_DIRECT: float = 0.25
# Strength of the spill at the glass at full glow and full lamp.
const TANK_GLOW_SPILL: float = 0.95
# Water colour the spill passes through on its way out of the glass.
const TANK_GLOW_WATER := Vector3(0.62, 0.92, 0.86)


static func tank_glow_amount(glow: float, hold: float) -> float:
	return clampf(glow, 0.0, 1.0) * clampf(hold, 0.0, 1.0)


# (room_mul, surface_mul, floor_mul, room_direct). Room darkness already crushes the
# room through the cone ambient, so the extra room dim backs off as darkness
# rises rather than compounding into black.
static func tank_light(glow: float, hold: float, darkness: float) -> Vector4:
	var k: float = tank_glow_amount(glow, hold)
	var room_k: float = k * (1.0 - clampf(darkness, 0.0, 1.0) * 0.6)
	return Vector4(lerpf(1.0, TANK_GLOW_ROOM_DIM, room_k),
		lerpf(1.0, TANK_GLOW_SURFACE, k), lerpf(1.0, TANK_GLOW_FLOOR, k),
		lerpf(1.0, TANK_GLOW_ROOM_DIRECT, k))


# (r, g, b, strength). rgb is the lamp's linear colour normalised to its
# brightest channel and filtered through the water.
static func tank_glow(fixture_color: Color, fixture_energy: float,
		glow: float, hold: float) -> Vector4:
	var k: float = tank_glow_amount(glow, hold)
	var rgb: Vector3 = linear_light_rgb(fixture_color)
	var peak: float = maxf(rgb.x, maxf(rgb.y, rgb.z))
	if peak <= 0.0001 or k <= 0.0:
		return Vector4.ZERO
	rgb = rgb / peak * TANK_GLOW_WATER
	var strength: float = k * clampf(fixture_energy * 1.6, 0.0, 1.0) * TANK_GLOW_SPILL
	return Vector4(rgb.x, rgb.y, rgb.z, strength)


# (half_w, half_d, floor_y, surface_y) for iaq_tank_box.
static func tank_box(half_w: float, half_d: float, floor_y: float,
		surface_y: float) -> Vector4:
	return Vector4(maxf(half_w, 0.0), maxf(half_d, 0.0), floor_y, surface_y)
