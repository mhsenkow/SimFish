// VISUAL_TRUTH_500 #001/#021/#022 — shared water-surface height + slope field.
// R=dh/dx, G=dh/dz, B=height, A=floater ripple damping. Host must publish
// iaq_tank_box (half extents XZ in .xy) for correct UV mapping; when unset,
// 8×4 world units is assumed.
//
// Include once per shader. iaq_tank_box is declared in beam_cone.gdshaderinc
// (substrate path); standalone caustics.gdshader declares it locally.

global uniform sampler2D iaq_surface_tex;

vec2 iaq_surface_half_ext() {
	if (iaq_tank_box.x > 0.001) {
		return iaq_tank_box.xy;
	}
	return vec2(8.0, 4.0);
}

vec2 iaq_surface_uv(vec2 xz) {
	vec2 half_ext = iaq_surface_half_ext();
	return clamp(vec2(
			(xz.x + half_ext.x) / max(half_ext.x * 2.0, 0.001),
			(xz.y + half_ext.y) / max(half_ext.y * 2.0, 0.001)),
		vec2(0.0), vec2(1.0));
}

// Finite-difference divergence of (dh/dx, dh/dz), scaled by floater damping.
float iaq_surface_slope_divergence(vec2 xz) {
	vec2 suv = iaq_surface_uv(xz);
	ivec2 sz = textureSize(iaq_surface_tex, 0);
	vec2 duv = 1.0 / vec2(float(sz.x), float(sz.y));
	vec2 half_ext = iaq_surface_half_ext();
	float dx_world = max(half_ext.x * 2.0 / float(max(sz.x - 1, 1)), 0.001);
	float dz_world = max(half_ext.y * 2.0 / float(max(sz.y - 1, 1)), 0.001);
	vec4 c = texture(iaq_surface_tex, suv);
	float r_p = texture(iaq_surface_tex, clamp(suv + vec2(duv.x, 0.0), vec2(0.0), vec2(1.0))).r;
	float r_m = texture(iaq_surface_tex, clamp(suv - vec2(duv.x, 0.0), vec2(0.0), vec2(1.0))).r;
	float g_p = texture(iaq_surface_tex, clamp(suv + vec2(0.0, duv.y), vec2(0.0), vec2(1.0))).g;
	float g_m = texture(iaq_surface_tex, clamp(suv - vec2(0.0, duv.y), vec2(0.0), vec2(1.0))).g;
	float div = (r_p - r_m) / (2.0 * dx_world) + (g_p - g_m) / (2.0 * dz_world);
	return div * c.a;
}

// Returns rg = slope, b = focus, a = blend weight toward the live field (0
// when the texture is still flat / unpublished), and writes raw surface height
// into out_height from the same center texel fetch (avoids a redundant 6th tap).
vec4 iaq_surface_caustic_field_h(vec2 xz, out float out_height) {
	vec2 suv = iaq_surface_uv(xz);
	vec4 c = texture(iaq_surface_tex, suv);
	out_height = c.b;
	float live = step(0.00003, abs(c.r) + abs(c.g) + abs(c.b));
	if (live < 0.5) {
		return vec4(0.0, 0.0, 0.55, 0.0);
	}
	ivec2 sz = textureSize(iaq_surface_tex, 0);
	vec2 duv = 1.0 / vec2(float(sz.x), float(sz.y));
	vec2 half_ext = iaq_surface_half_ext();
	float dx_world = max(half_ext.x * 2.0 / float(max(sz.x - 1, 1)), 0.001);
	float dz_world = max(half_ext.y * 2.0 / float(max(sz.y - 1, 1)), 0.001);
	float r_p = texture(iaq_surface_tex, clamp(suv + vec2(duv.x, 0.0), vec2(0.0), vec2(1.0))).r;
	float r_m = texture(iaq_surface_tex, clamp(suv - vec2(duv.x, 0.0), vec2(0.0), vec2(1.0))).r;
	float g_p = texture(iaq_surface_tex, clamp(suv + vec2(0.0, duv.y), vec2(0.0), vec2(1.0))).g;
	float g_m = texture(iaq_surface_tex, clamp(suv - vec2(0.0, duv.y), vec2(0.0), vec2(1.0))).g;
	float div = ((r_p - r_m) / (2.0 * dx_world) + (g_p - g_m) / (2.0 * dz_world)) * c.a;
	// Slope convergence (−div of the height gradient) concentrates refracted light.
	float focus = clamp(0.55 + (-div) * 9.0, 0.25, 1.65);
	c.rgb = vec3(c.r, c.g, focus);
	return c;
}

vec4 iaq_surface_caustic_field(vec2 xz) {
	float _h;
	return iaq_surface_caustic_field_h(xz, _h);
}