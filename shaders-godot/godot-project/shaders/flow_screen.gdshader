// Screen-space projection of iaq_flow_tex (BEAUTY_2000 #0201–#0203).
// RG = screen velocity around 0.5, B = turbulence, A = water coverage.

shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/flow_field.gdshaderinc"

uniform mat4 flow_inv_view_proj;
uniform mat4 flow_view_proj;
uniform vec3 flow_cam_pos = vec3(0.0);
uniform float flow_encode_scale = 2.0;
uniform bool flow_ortho = false;

void fragment() {
	vec4 out_c = vec4(0.5, 0.5, 0.0, 0.0);
	vec2 ndc = vec2(UV.x, 1.0 - UV.y) * 2.0 - vec2(1.0);
	vec4 near_h = flow_inv_view_proj * vec4(ndc, -1.0, 1.0);
	vec4 far_h = flow_inv_view_proj * vec4(ndc, 1.0, 1.0);
	vec3 near_w = near_h.xyz / max(near_h.w, 0.0001);
	vec3 far_w = far_h.xyz / max(far_h.w, 0.0001);
	vec3 origin = flow_ortho ? near_w : flow_cam_pos;
	vec3 dir = normalize(far_w - near_w);
	vec3 bmin = iaq_flow_box.xyz;
	vec3 bmax = bmin + max(iaq_flow_dims.xyz, vec3(1.0)) * max(iaq_flow_box.w, 0.001);
	vec3 inv_dir = vec3(
		abs(dir.x) < 1e-5 ? 1e5 : 1.0 / dir.x,
		abs(dir.y) < 1e-5 ? 1e5 : 1.0 / dir.y,
		abs(dir.z) < 1e-5 ? 1e5 : 1.0 / dir.z);
	vec3 t0 = (bmin - origin) * inv_dir;
	vec3 t1 = (bmax - origin) * inv_dir;
	vec3 tsm = min(t0, t1);
	vec3 tbg = max(t0, t1);
	float t_enter = max(max(tsm.x, tsm.y), tsm.z);
	float t_exit = min(min(tbg.x, tbg.y), tbg.z);
	if (iaq_flow_dims.w >= 0.5 && t_exit >= max(t_enter, 0.0)) {
		t_enter = max(t_enter, 0.0);
		vec3 vel = vec3(0.0);
		float turb = 0.0;
		float wsum = 0.0;
		for (int i = 0; i < 6; i++) {
			float u = (float(i) + 0.5) / 6.0;
			vec3 p = origin + dir * mix(t_enter, t_exit, u);
			float w = exp(-u * 1.5);
			vel += iaq_flow_at(p) * w;
			turb += iaq_flow_turb(p) * w;
			wsum += w;
		}
		vel /= max(wsum, 0.001);
		turb /= max(wsum, 0.001);
		vec3 p0 = origin + dir * mix(t_enter, t_exit, 0.25);
		vec4 c0 = flow_view_proj * vec4(p0, 1.0);
		vec4 c1 = flow_view_proj * vec4(p0 + vel * 0.1, 1.0);
		vec2 s0 = c0.xy / max(c0.w, 0.0001);
		vec2 s1 = c1.xy / max(c1.w, 0.0001);
		vec2 screen_v = (s1 - s0) * 5.0;
		out_c = vec4(0.5 + screen_v * flow_encode_scale, clamp(turb, 0.0, 1.0), 1.0);
	}
	COLOR = out_c;
}
