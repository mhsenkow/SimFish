// Overhead fish/proxy shadows on foliage (VISUAL_TRUTH #062). Same blob packing
// as substrate_caustic (xyz + radius); projected straight down onto leaf XZ.

#include "res://shaders/soft_shadow.gdshaderinc"

uniform vec4 leaf_shadow_pts[8];
uniform int leaf_shadow_count = 0;
uniform float leaf_shadow_gain : hint_range(0.0, 1.5) = 1.0;

float iaq_leaf_overhead_shadow(vec3 world_pos, float water_top) {
	if (leaf_shadow_count <= 0 || leaf_shadow_gain <= 0.001) {
		return 1.0;
	}
	vec2 xz = world_pos.xz;
	float occ = 0.0;
	bool have = false;
	const float UNION_K = 0.14;
	int n = min(leaf_shadow_count, 8);
	for (int i = 0; i < 8; i++) {
		if (i >= n) {
			break;
		}
		vec4 p = leaf_shadow_pts[i];
		if (p.w < 0.001) {
			continue;
		}
		float height = p.y - world_pos.y;
		if (height < 0.04) {
			continue;
		}
		float span = max(water_top - world_pos.y, 0.4);
		float rel_h = height / span;
		float radius = p.w * (1.0 + height * 0.32);
		radius *= mix(1.0, 1.4, clamp(rel_h, 0.0, 0.55));
		float softness = mix(0.5, 0.95, clamp(rel_h, 0.0, 1.0));
		float strength = 0.30 * leaf_shadow_gain * clamp(1.0 - height * 0.10, 0.28, 1.0);
		strength *= 1.0 - smoothstep(0.58, 0.88, rel_h);
		float disc = soft_shadow_ellipse(xz, vec2(p.x, p.z), vec2(0.0), 0.0, radius, softness);
		float local = strength * disc;
		if (!have) {
			occ = local;
			have = true;
		} else {
			occ = soft_shadow_union(occ, local, UNION_K);
		}
	}
	return clamp(1.0 - occ, 0.0, 1.0);
}

void iaq_leaf_apply_overhead_shadow(inout vec3 col, vec3 world_pos, float water_top) {
	float k = iaq_leaf_overhead_shadow(world_pos, water_top);
	if (k >= 0.999) {
		return;
	}
	float occ = 1.0 - k;
	if (dot(iaq_water_body.rgb, vec3(1.0)) > 0.04) {
		col = mix(col, iaq_water_body.rgb * col, occ * 0.50);
	} else {
		col *= k;
	}
}