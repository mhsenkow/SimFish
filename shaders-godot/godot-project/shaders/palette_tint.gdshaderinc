// Shared global material tint — driven by TankConfig via VoxelMat global uniforms.
// Per-shader palette_* uniforms are music-sync overlays (0 / 1 = global only).

global uniform vec4 iaq_palette_fauna;
global uniform vec4 iaq_palette_foliage;
global uniform vec4 iaq_palette_hardscape;
global uniform vec4 iaq_palette_substrate;
global uniform vec4 iaq_palette_water;

// ---- Water column extinction -------------------------------------------------
//
// Water is not a blue filter laid over the picture — it is a medium that eats
// light, and it eats the long wavelengths first. Red is gone within a couple of
// feet, green hangs on, blue travels furthest. That single fact is most of why
// a photograph taken through an aquarium reads as "through water" rather than
// "in air with a blue tint": near objects stay warm and saturated, far ones
// lose their reds and drift toward the water's own colour.
//
// Beer–Lambert per channel over the light's path — down from the surface to the
// fragment, then back out to the eye — plus in-scattering, which is what fills
// the shadows with ambient water colour and gives the tank its sense of volume.
//
//   iaq_water_absorb : rgb = absorption per world unit, a = master strength
//   iaq_water_body   : rgb = in-scatter colour, a = water surface world Y
//
// a == 0 disables the whole thing, so the room, the potato tier and any
// non-aquatic surface pay one float compare.
global uniform vec4 iaq_water_absorb;
global uniform vec4 iaq_water_body;
// x = depth legibility gain (VISUAL_DIRECTIONS #11).
// y = in-water view-path gain, z/w = tank half extents X/Z. When z == 0 the
// view term falls back to the legacy camera-distance approximation.
//
// VISUAL_TRUTH #027 — clear freshwater extinction per world unit at strength 1.
// Red attenuates ~3× faster than blue-green; magnitudes keep near subjects
// warm while the substrate shifts teal without crushing luminance.
const vec3 IAQ_WATER_EXTINCT_CLEAR = vec3(0.0350, 0.0117, 0.0105);
const vec3 IAQ_WATER_EXTINCT_REF = vec3(0.0300, 0.0095, 0.0050);
//
// This gain scales the DEPTH half of the light path only. Scaling the whole
// path — i.e. raising `strength` — deepens the vertical gradient and the
// horizontal wash together, and the horizontal wash is what turned the tank
// cyan at the default camera radius the last time someone tried it. This is a
// declared artistic control, not a claim about water.
global uniform vec4 iaq_water_depth;
// Lit in-scatter (LightingRig.scatter_light): rgb = lamp colour normalised
// to its brightest channel, a = how far the haze takes that colour. 0 keeps
// the fixed iaq_water_body teal. The haze is the lamp's light scattered back
// at the eye, so it should carry the lamp's colour, not always teal.
global uniform vec4 iaq_scatter_light;

// ---- Distance haze (REAL_TANK top-10 #6) ----
//
// In-scatter is light scattered INTO the line of sight between an object and
// the eye, so it builds along the view path through the water, not along the
// downward path the light took to reach the object. It used to share one path
// term with absorption, which buried the distance cue under the depth one: a
// leaf at the back glass and a leaf at the front, at the same height, wore
// nearly the same wash. The front substrate got as much fog as the back wall.
//
// And the haze is LIT water. Its colour was the water body's dark teal, so
// far things went darker but kept their contrast - shade, not distance. A lit
// tank's far side recedes toward the glow of the water in front of it.
const float IAQ_HAZE_VIEW_RATE = 0.038;
const float IAQ_HAZE_DEPTH_RATE = 0.004;
const float IAQ_HAZE_LIT_GAIN = 2.2;

vec3 iaq_scatter_body() {
	vec3 body = iaq_water_body.rgb;
	float m = iaq_scatter_light.a;
	if (m <= 0.001) {
		return body;
	}
	float lum = dot(body, vec3(0.299, 0.587, 0.114));
	vec3 lit = (body * 0.35 + vec3(lum) * 0.65) * iaq_scatter_light.rgb * 1.2;
	return mix(body, lit, clamp(m, 0.0, 1.0));
}


// ---- The view half of the path, measured in WATER (2026-09-23) ----
//
// The legacy view term was `view_dist * 0.35`: camera distance, mostly air,
// down-weighted so the tank did not go cyan. That makes every fragment pay
// nearly the same horizontal toll — the front plant and the back glass sit
// 20 and 27 units from an orbit camera — so the one depth cue a real tank
// shows best, the back of the tank fading into blue-green, was missing.
//
// This walks the ray from the fragment toward the camera and stops where it
// leaves the water: the tank's side walls (a box of half extents z/w, centred
// on the origin like every tank footprint) or the surface. A stem against the
// front glass pays ~0, the back wall pays the full tank depth, and a camera
// looking down through the surface pays only the vertical. Slab test only, no
// texture reads: a few ALU ops per fragment.
float water_view_path(vec3 wpos, vec3 cam_pos, float surface_y) {
	// Segment fragment -> camera against the water box: |x| <= half_ext.x,
	// |z| <= half_ext.y, y <= surface. Slab test, no texture reads. A point
	// inside the tank pays the water between it and the glass it is seen
	// through; a point OUTSIDE (the back wall, the room behind the tank) pays
	// the whole tank it is seen through, and nothing if the line of sight
	// misses the water (REAL_TANK top-10 #6).
	vec3 d = cam_pos - wpos;
	float len_d = length(d);
	if (len_d < 0.0001) {
		return 0.0;
	}
	vec3 rd = d / len_d;
	vec2 half_ext = iaq_water_depth.zw;
	float t0 = 0.0;
	float t1 = len_d;
	if (abs(rd.x) < 1e-5) {
		if (abs(wpos.x) > half_ext.x) {
			return 0.0;
		}
	} else {
		float ta = (-half_ext.x - wpos.x) / rd.x;
		float tb = (half_ext.x - wpos.x) / rd.x;
		t0 = max(t0, min(ta, tb));
		t1 = min(t1, max(ta, tb));
	}
	if (abs(rd.z) < 1e-5) {
		if (abs(wpos.z) > half_ext.y) {
			return 0.0;
		}
	} else {
		float tc = (-half_ext.y - wpos.z) / rd.z;
		float td = (half_ext.y - wpos.z) / rd.z;
		t0 = max(t0, min(tc, td));
		t1 = min(t1, max(tc, td));
	}
	if (rd.y > 0.0001) {
		t1 = min(t1, (surface_y - wpos.y) / rd.y);
	} else if (rd.y < -0.0001) {
		t0 = max(t0, (surface_y - wpos.y) / rd.y);
	} else if (wpos.y > surface_y) {
		return 0.0;
	}
	return clamp(t1 - t0, 0.0, 64.0);
}

// Tannin blackwater inverts the curve; only remap clear/murky freshwater packs.
vec3 iaq_water_extinction_rgb(vec3 packed_rgb) {
	if (packed_rgb.x < packed_rgb.y || packed_rgb.z > packed_rgb.x * 1.05) {
		return packed_rgb;
	}
	float ref_lum = dot(IAQ_WATER_EXTINCT_REF, vec3(0.299, 0.587, 0.114));
	float pack_lum = dot(packed_rgb, vec3(0.299, 0.587, 0.114));
	float balance = pack_lum / max(ref_lum, 0.0001);
	return IAQ_WATER_EXTINCT_CLEAR * balance;
}

// World-space variant: `wpos` the fragment's world position, `cam_pos` the
// camera's (CAMERA_POSITION_WORLD). Uses the in-water path above when the tank
// extents are published, the legacy approximation otherwise.
vec3 apply_water_column_ws(vec3 col, vec3 wpos, vec3 cam_pos) {
	float strength = iaq_water_absorb.a;
	if (strength < 0.001) {
		return col;
	}
	float surface_y = iaq_water_body.a;
	float depth = max(surface_y - wpos.y, 0.0);
	float depth_gain = max(iaq_water_depth.x, 0.01);
	float view_term;
	if (iaq_water_depth.z > 0.01) {
		view_term = water_view_path(wpos, cam_pos, surface_y) * max(iaq_water_depth.y, 0.0);
		// The downwelling half of the path only exists for things IN the water.
		vec2 half_ext = iaq_water_depth.zw;
		if (abs(wpos.x) > half_ext.x || abs(wpos.z) > half_ext.y) {
			depth = 0.0;
		}
	} else {
		if (depth <= 0.0) {
			return col;
		}
		view_term = length(cam_pos - wpos) * 0.35;
	}
	if (depth <= 0.0 && view_term <= 0.001) {
		return col;
	}
	float path = depth * depth_gain + view_term;
	vec3 absorb_k = iaq_water_extinction_rgb(iaq_water_absorb.rgb);
	vec3 transmit = exp(-absorb_k * path * strength);
	float haze = 1.0 - exp(-(view_term * IAQ_HAZE_VIEW_RATE + depth * IAQ_HAZE_DEPTH_RATE)
		* strength);
	vec3 out_col = col * transmit;
	float ext_lum = dot(transmit, vec3(0.299, 0.587, 0.114));
	out_col *= mix(1.0, 1.0 / max(ext_lum, 0.68), clamp(path * strength * 0.028, 0.0, 0.14));
	return mix(out_col, iaq_scatter_body() * IAQ_HAZE_LIT_GAIN, haze);
}

// `world_y` is the fragment's world height, `view_dist` its distance from the
// camera. Returns the colour as seen through the intervening water. Legacy
// entry point — surfaces that know their world position use the _ws variant.
vec3 apply_water_column(vec3 col, float world_y, float view_dist) {
	float strength = iaq_water_absorb.a;
	if (strength < 0.001) {
		return col;
	}
	float surface_y = iaq_water_body.a;
	float depth = max(surface_y - world_y, 0.0);
	if (depth <= 0.0) {
		return col;  // emergent growth, floaters, anything above the waterline
	}
	// Downwelling light travels the depth; the reflected light then travels the
	// view ray back out. The view term is weighted well under 1 because most of
	// that distance is AIR — the camera orbits outside the glass, and only the
	// last stretch is actually in water. Weighting it fully turned the whole
	// tank cyan at the default camera radius.
	float depth_gain = max(iaq_water_depth.x, 0.01);
	float path = depth * depth_gain + view_dist * 0.35;
	vec3 absorb_k = iaq_water_extinction_rgb(iaq_water_absorb.rgb);
	vec3 transmit = exp(-absorb_k * path * strength);
	// In-scatter saturates with path length: distant water tends toward its own
	// colour rather than toward black. Kept gentle — this is a wash, not fog.
	float haze = 1.0 - exp(-path * strength * 0.020);
	vec3 out_col = col * transmit;
	float ext_lum = dot(transmit, vec3(0.299, 0.587, 0.114));
	out_col *= mix(1.0, 1.0 / max(ext_lum, 0.68), clamp(path * strength * 0.028, 0.0, 0.14));
	return out_col + iaq_scatter_body() * haze;
}

// Keep red / blue / yellow / green leadership after a tint stack so stacked
// sat and warmth cannot turn a cardinal into olive mud (HOLISTIC #046).
vec3 protect_color_identity(vec3 before, vec3 after) {
	float bmax = max(max(before.r, before.g), before.b);
	float amax = max(max(after.r, after.g), after.b);
	if (bmax < 0.02 || amax < 0.02) {
		return after;
	}
	bool before_yellow = before.r > 0.15 && before.g > 0.15
		&& abs(before.r - before.g) < 0.14
		&& before.b < min(before.r, before.g) * 0.88;
	bool after_yellow = after.r > 0.15 && after.g > 0.15
		&& abs(after.r - after.g) < 0.14
		&& after.b < min(after.r, after.g) * 0.88;
	int bi = 0;
	if (before_yellow) {
		bi = 3;
	} else if (before.g >= before.r && before.g >= before.b) {
		bi = 1;
	} else if (before.b >= before.r && before.b >= before.g) {
		bi = 2;
	}
	int ai = 0;
	if (after_yellow) {
		ai = 3;
	} else if (after.g >= after.r && after.g >= after.b) {
		ai = 1;
	} else if (after.b >= after.r && after.b >= after.g) {
		ai = 2;
	}
	if (bi == ai) {
		return after;
	}
	return mix(after, before * (amax / max(bmax, 0.001)), 0.55);
}

vec3 apply_global_palette_tint(vec3 col, float hue_shift, float sat_mult,
		float warmth, float val_mult) {
	if (abs(hue_shift) < 0.0001 && abs(sat_mult - 1.0) < 0.0001 && abs(warmth) < 0.0001 && abs(val_mult - 1.0) < 0.0001) {
		return col;
	}
	vec3 before = col;
	// Soft-compound sat×val so stacked biotope / material / music grades do
	// not double-crush chroma (HOLISTIC #046).
	float sat_e = clamp(sat_mult, 0.55, 1.45);
	float val_e = clamp(val_mult, 0.70, 1.30);
	if (abs(val_e - 1.0) > 0.06) {
		sat_e = mix(1.0, sat_e, 0.82);
	}
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, sat_e);
	col *= val_e;
	col = mix(col, col * vec3(1.08, 1.0, 0.92), max(warmth, 0.0));
	col = mix(col, col * vec3(0.92, 0.98, 1.08), max(-warmth, 0.0));
	if (abs(hue_shift) > 0.0001) {
		float angle = hue_shift * 6.28318530718;
		float s = sin(angle);
		float c = cos(angle);
		mat3 hue_rot = mat3(
			vec3(0.299, 0.587, 0.114) + vec3(0.701, -0.587, -0.114) * c + vec3(0.168, 0.330, -0.497) * s,
			vec3(0.299, 0.587, 0.114) + vec3(-0.299, 0.413, -0.114) * c + vec3(-0.328, 0.035, 0.292) * s,
			vec3(0.299, 0.587, 0.114) + vec3(-0.300, -0.588, 0.886) * c + vec3(1.250, -1.050, -0.203) * s
		);
		col = clamp(hue_rot * col, 0.0, 1.0);
	}
	return protect_color_identity(before, col);
}

vec3 apply_category_palette_tint(vec3 col, vec4 global_pal,
		float hue_shift, float sat_mult, float warmth, float val_mult) {
	// Cap the composed sat so category globals × per-call overlays cannot
	// stack past the identity band.
	float sat_c = clamp(global_pal.y * sat_mult, 0.55, 1.45);
	float val_c = clamp(global_pal.w * val_mult, 0.70, 1.30);
	return apply_global_palette_tint(col,
		global_pal.x + hue_shift,
		sat_c,
		global_pal.z + warmth,
		val_c);
}
