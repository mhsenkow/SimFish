shader_type spatial;
// Suspended particulate ("marine snow") that catches the light (alive pass).
//
// WHY THIS EXISTS. In the reference photos the water is visibly full of
// motes, and they only show where the light is: a scatter of bright specks
// inside the lamp's cone and around a lamp glowing behind the plants, next
// to nothing in the shade. The old snow was 38 opaque grey voxels at one
// flat colour, so it read as dust on the screen rather than stuff in the
// water, and never answered the light at all.
//
// Unshaded like the rest of the pipeline: the beam cone and the backlight
// are evaluated analytically (beam_cone.gdshaderinc), each mote twinkles on
// its own phase as it tumbles, and in the shade it drops to a dim fleck.
render_mode unshaded, cull_back;

#include "res://shaders/palette_tint.gdshaderinc"
#include "res://shaders/beam_cone.gdshaderinc"

global uniform vec4 iaq_backlight;
global uniform vec4 iaq_backlight_tint;

uniform vec4 mote_color : source_color = vec4(0.78, 0.80, 0.76, 1.0);
// Brightness of a mote nobody is lighting. Low: shade hides them.
uniform float shade_level : hint_range(0.0, 1.0) = 0.32;
uniform float glint : hint_range(0.0, 3.0) = 1.35;
// Set by AquariumVisuals from the world's water column.
uniform float water_top = 6.5;
uniform float water_floor = 1.6;
uniform float tumble_speed = 1.0;
uniform float night_glint = 0.0;
uniform vec4 biolum_pts[4];
// VISUAL_TRUTH #056 — optional lift read near bubble columns (xyz + strength in w).
uniform vec4 bubble_column_pts[4];
uniform float entrainment_strength : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_wp;
varying float v_seed;
varying float v_near_band;
varying float v_entrain;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_seed = fract(float(INSTANCE_ID) * 0.6180339 + 0.137);
	// VISUAL_TRUTH #341 — near-camera motes read slightly larger (parallax depth).
	float cam_d = length(CAMERA_POSITION_WORLD - v_wp);
	v_near_band = 1.0 - smoothstep(4.0, 16.0, cam_d);
	float size_scale = mix(0.78, 1.38, v_near_band);
	VERTEX *= size_scale;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_entrain = 0.0;
	if (entrainment_strength > 0.001) {
		for (int ci = 0; ci < 4; ci++) {
			vec4 col_pt = bubble_column_pts[ci];
			if (col_pt.w < 0.05) {
				continue;
			}
			vec2 d = v_wp.xz - col_pt.xz;
			float horiz = length(d);
			float near_col = 1.0 - smoothstep(0.0, 0.3, horiz);
			near_col *= near_col;
			float below = smoothstep(col_pt.y + 0.5, col_pt.y - 0.12, v_wp.y);
			v_entrain = max(v_entrain, near_col * below * col_pt.w);
		}
		v_entrain *= entrainment_strength;
	}
}

void fragment() {
	float tw = 0.5 + 0.5 * sin(TIME * tumble_speed * (1.1 + v_seed * 2.3) + v_seed * 41.0);
	float depth_n = 1.0 - clamp((v_wp.y - water_floor) / max(water_top - water_floor, 0.5), 0.0, 1.0);
	float beam = clamp(iaq_beam_at(v_wp).w * max(iaq_beam_cone.w, 0.0), 0.0, 1.0);
	float moon = clamp(iaq_moon_light.w, 0.0, 1.0) * night_glint;
	float lit = max(beam, moon * 0.22);
	float spark = step(0.93, fract(sin(v_seed * 91.7 + floor(TIME * 0.65) * 17.0) * 43758.5));
	float glint_near = glint * mix(0.82, 1.28, v_near_band);
	vec3 col = mote_color.rgb * mix(shade_level * 0.12, glint_near, lit * (0.45 + tw * 0.55));
	col += mote_color.rgb * v_entrain * (0.22 + tw * 0.18);
	col = mix(col, col * vec3(0.55, 0.75, 1.08), depth_n * 0.7);
	col *= mix(1.0, 0.45, depth_n);
	float flake = length((MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	if (flake > 0.06) {
		float turn = fract(TIME * tumble_speed * 0.16 + v_seed);
		float flash = smoothstep(0.0, 0.03, turn) * (1.0 - smoothstep(0.05, 0.12, turn));
		col += mote_color.rgb * flash * lit * 1.4;
	}
	float bed = 1.0 - smoothstep(water_floor, water_floor + 0.28, v_wp.y);
	col *= mix(1.0, 0.18, bed);
	if (iaq_backlight.w > 0.001) {
		vec3 bd = v_wp - iaq_backlight.xyz;
		float att = clamp(iaq_backlight.w / (1.0 + iaq_backlight_tint.a * dot(bd, bd)), 0.0, 1.0);
		col += iaq_backlight_tint.rgb * att * glint_near * (0.35 + tw * 0.65) * lit;
	}
	col += vec3(0.72, 0.84, 1.0) * spark * moon;
	for (int glow_i = 0; glow_i < 4; glow_i++) {
		vec4 glow_pt = biolum_pts[glow_i];
		if (glow_pt.w < 0.05) {
			continue;
		}
		float glow_d = length(v_wp - glow_pt.xyz);
		float glow_near = exp(-glow_d * glow_d * 1.6) * glow_pt.w;
		col += vec3(0.45, 0.78, 1.0) * glow_near * 0.6;
	}
	col = apply_water_column_ws(col, v_wp, CAMERA_POSITION_WORLD);
	ALBEDO = col;
}
