shader_type spatial;
// Default depth_test is ON — opaque geometry in front of the beam (the
// front glass, substrate, fish, plants) culls beam pixels at the fragment
// stage, giving correct silhouette occlusion. `depth_draw_never` means
// the beam itself doesn't write depth, so it never occludes anything
// drawn after it.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 beam_color : source_color = vec4(0.55, 0.75, 1.0, 0.08);
uniform float speed : hint_range(0.1, 5.0) = 1.0;
uniform float noise_scale : hint_range(0.1, 10.0) = 1.8;
uniform float edge_fade : hint_range(0.0, 1.0) = 0.12;
uniform float falloff_exponent : hint_range(1.0, 5.0) = 1.85;
uniform float occlusion : hint_range(0.0, 1.0) = 0.0;
// Forward-scatter anisotropy. Real underwater god rays brighten when
// viewed along the beam axis (Henyey-Greenstein g>0). Default 0.5 gives
// a noticeable boost when looking down the shaft without overwhelming
// the side-on read.
uniform float forward_scatter : hint_range(0.0, 1.0) = 0.42;
// How much the beam dissipates as it travels down through the water
// column. 0 = uniform brightness top-to-bottom (old behavior). 1 = fully
// extinct at the substrate. Real underwater shafts dim with depth as
// suspended particulates scatter the light away — 0.7 reads as a soft
// fall-off that still hits the substrate visibly.
uniform float depth_dissipation : hint_range(0.0, 1.0) = 0.78;
// Per-fish soft occluders. xyz = world position, w = effective radius.
// w == 0 marks an unused slot. World.gd refreshes the active 8 closest
// fish per visual tick so this is cheap to evaluate per fragment.
uniform vec4 occluders[8];
uniform float occluder_strength : hint_range(0.0, 1.0) = 0.65;
// Posterize beam alpha into palette-friendly bands (#15).
uniform float beam_posterize : hint_range(0.0, 1.0) = 0.32;
uniform float sunset_warmth : hint_range(0.0, 1.0) = 0.0;
// Suspended particulate sparkle in the shaft (#59).
uniform float dust_mote_density : hint_range(0.0, 1.0) = 0.35;
// VISUAL_TRUTH #079 — volumetric shaft strength tracks suspended matter;
// crystal-clear water stays whisper-subtle, dusty columns read bright.
uniform float mote_density : hint_range(0.0, 1.0) = 0.65;
uniform float water_surface_y = 6.5;
// Caustic shaft striation (2026-09-23). Under a rippled surface a lamp does not
// light a uniform cone: the surface focuses it into parallel streaks that
// shimmer as the ripples move — the same focusing that draws the caustic web
// on the floor. Sampling the baked caustic tile at the fragment's XZ gives
// streaks that are vertical by construction (the pattern depends on XZ only)
// and drift in step with the floor web. One texture read. 0 = uniform cone.
uniform sampler2D baked_caustics_tex : filter_linear, repeat_enable;
uniform float caustic_baked = 0.0;
uniform float shaft_streaks : hint_range(0.0, 1.0) = 0.7;
uniform float streak_speed = 0.025;
uniform sampler2D canopy_density_tex : filter_linear, repeat_disable;
uniform vec4 canopy_bounds = vec4(-7.5, -3.5, 15.0, 7.0); // min xz, size xz
uniform float canopy_attenuation : hint_range(0.0, 1.0) = 0.0;

// Tank footprint, as up to 8 inward half-planes: a point p is inside when
// dot(plane.xy, p.xz) <= plane.z for every plane. Count 0 disables it.
//
// WHY. The shaft is a cone mesh that starts at the lamp and widens toward
// the substrate. Nothing constrained it to the tank, so whenever the beam
// was wide or aimed off-centre the cone's far end drew straight through
// the glass - on a hex tank, whose walls are not axis-aligned, that reads
// as a bright straight line cutting across the corner. Clipping here fixes
// the whole class: however the lamp is aimed or however far it spreads,
// the visible shaft only ever exists inside the water.
uniform vec4 tank_planes[8];
uniform int tank_plane_count = 0;
uniform float tank_clip_softness : hint_range(0.01, 1.0) = 0.16;

#include "res://shaders/beam_cone.gdshaderinc"

// Extrude the source's cone along the LED bar: one continuous curtain.
uniform vec3 line_half_axis = vec3(0.0);
varying vec3 local_pos;
varying vec3 world_vertex;

void vertex() {
	vec3 classify_axis = vec3(line_half_axis.x, 0.0, line_half_axis.z);
	float side = sign(dot(VERTEX, classify_axis));
	VERTEX += line_half_axis * side;
	local_pos = VERTEX;
	world_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV.y is 0 at the top (light source) and 1 at the bottom (substrate).
	float v_y = UV.y;

	// Fresnel — beam edges fade to transparent so the polygonal cylinder
	// silhouette blends instead of showing a hard outline. Exponent kept
	// modest (1.2) so the beam reads as a full shaft, not only a grazing
	// glint at the edges.
	float fresnel = abs(dot(NORMAL, VIEW));

	// Asymmetric vertical falloff: brightest right at the lamp, dimming
	// smoothly as it descends through the water. Replaces the old
	// symmetric "fade at both ends" that left the middle of the shaft
	// the brightest part — visually wrong because real shafts get
	// brighter the closer they are to the lamp.
	float dissipation = mix(1.0, 1.0 - smoothstep(0.0, 1.0, v_y), depth_dissipation);
	float top_seal = smoothstep(0.0, edge_fade, v_y);              // hide the cap
	float bottom_seal = 1.0 - smoothstep(1.0 - edge_fade, 1.0, v_y); // soft end
	float vertical_curve = top_seal * bottom_seal * dissipation;

	float u_angle = UV.x * 2.0 * 3.14159265;
	vec2 circle_coord = vec2(cos(u_angle), sin(u_angle));
	float time = TIME * speed;
	// Two drifting octaves: a broad slow striation and a finer, faster sparkle
	// travelling DOWN the shaft (the v_y - time term) so the light visibly
	// pours downward like real suspended-particle scatter, not a static grid.
	float n1 = sin(circle_coord.x * noise_scale + time) *
	           cos(circle_coord.y * noise_scale - time * 0.7) *
	           sin(v_y * noise_scale * 2.0 - time * 1.3);
	float n2 = sin(circle_coord.x * noise_scale * 2.3 - time * 1.7) *
	           sin(v_y * noise_scale * 4.1 - time * 2.4);
	float noise = n1 * 0.7 + n2 * 0.3;
	// Wider shimmer range than the old 0.875..1.0 — beams in real water
	// have visibly stronger highlight/shadow striations from surface
	// caustics; this brings the swing to ~0.68..1.12.
	float shimmer = 0.90 + 0.22 * noise;

	// Forward scatter — the cylinder's local +Y is the beam axis. Brighter
	// when the camera is looking along the beam, dimmer side-on.
	vec3 beam_axis_world = normalize((MODEL_MATRIX * vec4(0.0, -1.0, 0.0, 0.0)).xyz);
	vec3 view_world = normalize(CAMERA_POSITION_WORLD - world_vertex);
	float mu = dot(beam_axis_world, view_world);
	float g = clamp(forward_scatter * 0.75, 0.0, 0.60);
	float phase = (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * mu, 0.01), 1.5);
	float scatter_boost = clamp(phase, 0.35, 2.0);

	float mote_vis = mix(0.11, 1.0, smoothstep(0.0, 0.95, mote_density));
	float alpha = beam_color.a * pow(fresnel, falloff_exponent) * vertical_curve * shimmer
		* scatter_boost * mote_vis;
	float axis_len = length(line_half_axis.xz);
	if (axis_len > 0.08) {
		float along = dot(world_vertex.xz, line_half_axis.xz) / (axis_len * axis_len);
		float u = clamp(along * 0.5 + 0.5, 0.0, 0.999);
		float cell = floor(u * 5.0);
		float f = fract(u * 5.0);
		float h = fract(sin(cell * 12.9898) * 43758.5453);
		float h2 = fract(sin(cell * 78.233) * 43758.5453);
		float half_w = mix(0.18, 0.42, h);
		float center = mix(0.32, 0.68, h2);
		float band = 1.0 - smoothstep(half_w * 0.72, half_w, abs(f - center));
		alpha *= mix(0.28, 1.0, band);
	}
	// Dust scatters the same incident beam as the continuous water column.
	// Add it before geometric/canopy masks so motes cannot escape the tank,
	// glow through a fish, or reappear beneath an opaque floating canopy.
	if (dust_mote_density > 0.001) {
		float motes = smoothstep(0.78, 1.0,
			sin(world_vertex.x * 11.0 + time * 2.2)
			* sin(world_vertex.z * 10.0 - time * 1.7)
			* sin(world_vertex.y * 8.5 + time * 1.4));
		alpha += dust_mote_density * motes * vertical_curve * 0.16
			* clamp(beam_color.a * 8.0, 0.0, 1.0);
	}
	// Air gap above the waterline — fixture cone reads in open air (#68).
	float air_gap = smoothstep(water_surface_y - 0.12, water_surface_y + 0.04, world_vertex.y);
	alpha *= mix(1.0, 0.08, air_gap);
	alpha *= 1.0 - occlusion * 0.72;

	// VISUAL_TRUTH #078 — radius sets edge hardness and dim strength.
	float fish_block = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 oc = occluders[i];
		if (oc.w < 0.001) {
			continue;
		}
		float d = distance(world_vertex, oc.xyz);
		float r_norm = clamp((oc.w - 0.25) / 0.60, 0.0, 1.0);
		float inner_frac = mix(0.18, 0.58, r_norm);
		float edge = smoothstep(oc.w, oc.w * inner_frac, d);
		float slot_gain = mix(0.30, 1.0, r_norm) * occluder_strength;
		fish_block = max(fish_block, edge * slot_gain);
	}
	alpha *= 1.0 - fish_block;
	if (tank_plane_count > 0) {
		float outside = -1e9;
		for (int i = 0; i < 8; i++) {
			if (i >= tank_plane_count) {
				break;
			}
			vec4 pl = tank_planes[i];
			outside = max(outside, dot(pl.xy, world_vertex.xz) - pl.z);
		}
		// Fade rather than hard-clip, so the shaft dies at the glass
		// instead of ending on a visible cut edge.
		alpha *= 1.0 - smoothstep(-tank_clip_softness, tank_clip_softness, outside);
	}
	if (canopy_attenuation > 0.001) {
		vec2 canopy_uv = (world_vertex.xz - canopy_bounds.xy) / max(canopy_bounds.zw, vec2(0.01));
		float canopy = texture(canopy_density_tex, clamp(canopy_uv, vec2(0.0), vec2(1.0))).r;
		canopy = smoothstep(0.08, 0.62, canopy);
		alpha *= 1.0 - canopy * canopy_attenuation;
	}

	if (caustic_baked > 0.5 && shaft_streaks > 0.001) {
		float under_w = 1.0 - smoothstep(water_surface_y - 0.10, water_surface_y + 0.05, world_vertex.y);
		float s_web = texture(baked_caustics_tex,
			world_vertex.xz * 0.30 + vec2(TIME * streak_speed, -TIME * streak_speed * 0.72)).b;
		// Mean ~1: dark gaps between shafts, bright cores inside them.
		float streak = mix(0.45, 2.1, s_web);
		alpha *= mix(1.0, streak, shaft_streaks * under_w);
	}
	// The final palette already supplies bands. A second hard alpha step
	// made moving shafts jump in brightness; use a continuous soft shoulder.
	float softened = alpha * alpha / max(alpha + 0.015, 0.015);
	alpha = mix(alpha, softened, beam_posterize);

	vec3 beam_rgb = mix(beam_color.rgb,
		beam_color.rgb * vec3(1.12, 0.92, 0.78), sunset_warmth * 0.65);
	// The lit core holds the lamp colour; the water takes the shaft edges
	// toward petrol/pearl with depth. Reuse geometry terms, no new textures.
	float water_depth = clamp((water_surface_y - world_vertex.y) / max(water_surface_y, 0.5), 0.0, 1.0);
	float veil = (1.0 - fresnel) * water_depth * 0.20;
	beam_rgb *= mix(vec3(1.0), vec3(0.80, 0.97, 1.06), veil);
	ALBEDO = beam_rgb;
	ALPHA = alpha * clamp(iaq_beam_at(world_vertex).w, 0.0, 1.0);
}
