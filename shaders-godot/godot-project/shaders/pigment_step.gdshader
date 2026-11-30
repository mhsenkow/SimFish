// One advection step of the watercolor pigment buffer (BEAUTY_2000 #0221–#0223).
// RGB = pigment density, A = wetness. Flow RG is screen velocity around 0.5.

shader_type canvas_item;
render_mode unshaded;

uniform sampler2D pigment_prev : filter_linear, repeat_disable;
uniform sampler2D flow_tex : filter_linear, repeat_disable;
uniform sampler2D solid_tex : filter_linear, repeat_disable;
uniform float dt = 0.033;
uniform float advect_gain = 1.0;
uniform float diffusion = 0.35;
uniform float pigment_life = 14.0;
uniform float wet_life = 5.0;
uniform float flow_encode_scale = 2.0;
uniform float settle = 0.035;
uniform float maccormack = 1.0;
uniform float vorticity = 0.4;
uniform float clear_buf = 0.0;
uniform int stamp_count = 0;
uniform vec4 stamp_a[32];
uniform vec4 stamp_b[32];

float pigment_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 pigment_curl(vec2 p) {
	float e = 0.02;
	float top = pigment_hash(p + vec2(0.0, e));
	float bot = pigment_hash(p - vec2(0.0, e));
	float right = pigment_hash(p + vec2(e, 0.0));
	float left = pigment_hash(p - vec2(e, 0.0));
	return vec2(top - bot, left - right);
}

void fragment() {
	vec4 flow = texture(flow_tex, UV);
	vec2 vel = (flow.rg - vec2(0.5)) / max(flow_encode_scale, 0.001);
	float solid_here = texture(solid_tex, UV).r;
	float solid_ahead = texture(solid_tex, clamp(UV + vel * dt * advect_gain, vec2(0.0), vec2(1.0))).r;
	float enter = solid_ahead * (1.0 - solid_here);
	vel *= (1.0 - enter) * (1.0 - solid_here);
	vec2 prev_uv = clamp(UV - vel * dt * advect_gain, vec2(0.0), vec2(1.0));
	float turb = clamp(flow.b, 0.0, 1.0);
	vec2 stir = pigment_curl(UV * 9.0 + vec2(TIME * 0.12, 0.0));
	prev_uv = clamp(prev_uv - stir * turb * dt * 0.45, vec2(0.0), vec2(1.0));
	vec4 here = texture(pigment_prev, UV);
	float buoy = clamp(here.r - here.b, -1.0, 1.0);
	prev_uv.y -= settle * dt * (1.0 - 2.0 * buoy);
	prev_uv = clamp(prev_uv, vec2(0.0), vec2(1.0));
	vec4 p = texture(pigment_prev, prev_uv);
	vec2 px = vec2(1.0 / 256.0, 1.0 / 144.0);
	vec4 tap_r = texture(pigment_prev, prev_uv + vec2(px.x, 0.0));
	vec4 tap_l = texture(pigment_prev, prev_uv + vec2(-px.x, 0.0));
	vec4 tap_u = texture(pigment_prev, prev_uv + vec2(0.0, px.y));
	vec4 tap_d = texture(pigment_prev, prev_uv + vec2(0.0, -px.y));
	if (maccormack > 0.5) {
		vec4 flow_dep = texture(flow_tex, prev_uv);
		vec2 vel_dep = (flow_dep.rg - vec2(0.5)) / max(flow_encode_scale, 0.001);
		vec2 back_uv = clamp(prev_uv + vel_dep * dt * advect_gain, vec2(0.0), vec2(1.0));
		vec4 back = texture(pigment_prev, back_uv);
		vec4 corrected = p + 0.5 * (here - back);
		vec4 lo = min(p, min(min(tap_r, tap_l), min(tap_u, tap_d)));
		vec4 hi = max(p, max(max(tap_r, tap_l), max(tap_u, tap_d)));
		p = clamp(corrected, lo, hi);
	}
	vec4 blur = p * 0.4 + tap_r * 0.15 + tap_l * 0.15 + tap_u * 0.15 + tap_d * 0.15;
	p = mix(p, blur, clamp(diffusion * dt, 0.0, 1.0));
	p += clamp((p - blur) * vorticity * turb, vec4(-0.25), vec4(0.25));
	p.rgb *= exp(-dt / max(pigment_life, 0.05));
	p.a *= exp(-dt / max(wet_life, 0.05));
	float water = clamp(flow.a, 0.0, 1.0);
	p *= water;
	for (int i = 0; i < 32; i++) {
		if (i >= stamp_count) {
			continue;
		}
		float rise = stamp_b[i].a;
		vec2 suv = stamp_a[i].xy + vec2(0.0, -rise * settle * 8.0);
		float rad = max(stamp_a[i].z, 0.001);
		float strength = stamp_a[i].w;
		float d = distance(UV, suv);
		float w = (1.0 - smoothstep(rad * 0.35, rad, d)) * strength * water;
		p.rgb += stamp_b[i].rgb * w;
		p.a = max(p.a, w);
	}
	p *= water;
	if (clear_buf > 0.5) {
		p = vec4(0.0);
	}
	COLOR = vec4(max(p.rgb, vec3(0.0)), clamp(p.a, 0.0, 1.0));
}
