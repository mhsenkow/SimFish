// Foliage shader - unshaded faceted shading + vertex-shader based sway and flutter.
// Animating foliage in the vertex shader runs at the GPU's full framerate (60fps+)
// smoothly, bypassing the CPU overhead of iterating over thousands of leaf nodes.

shader_type spatial;
render_mode unshaded, cull_back;

#include "res://shaders/look_globals.gdshaderinc"
#include "res://shaders/leaf_hold.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec3 fluoro_color : source_color = vec3(0.0);
uniform float fluoro_amount : hint_range(0.0, 2.0) = 0.0;
uniform float color_vibrancy : hint_range(0.5, 2.0) = 1.0;
uniform float sway_speed = 1.6;
uniform float sway_amplitude = 0.08;
// Distance sway fade. The tank renders into a 512x288 buffer with pixel
// snapping, so a distant plant occupies only a few pixels — full
// world-space sway makes those pixels jump between positions rather than
// read as motion. Past sway_fade_start the amplitude ramps to
// sway_fade_floor so far foliage settles instead of jittering.
uniform float sway_fade_start = 6.0;
uniform float sway_fade_end = 16.0;
uniform float sway_fade_floor : hint_range(0.0, 1.0) = 0.12;
uniform float flutter_speed = 3.6;
uniform float flutter_amplitude = 0.03;
// Subsurface-scattering rim — thin leaves get a warm translucent edge
// when they catch grazing light. View-space fresnel proxy lets us
// approximate the backlit-rim effect without a real light pass.
// Daylight gate matches foliage_mm so the rim fades to almost nothing
// at night (no sun → no backlight); the previous always-on version was
// brightening every leaf edge at midnight and turning the tank into a
// neon forest.
uniform float sss_strength : hint_range(0.0, 1.0) = 0.34;
uniform vec3 sss_color : source_color = vec3(0.85, 1.00, 0.55);
uniform float sss_daylight : hint_range(0.0, 1.0) = 1.0;
uniform vec3 flow_dir = vec3(0.0, 0.0, 1.0);
uniform float flow_strength : hint_range(0.0, 1.0) = 0.0;
uniform float tank_fixture_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tank_fixture_color : source_color = vec3(1.0, 0.94, 0.82);
uniform float fixture_water_top = 99.0;
uniform float fixture_water_floor = 0.0;
uniform float aquatic_caustic_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 aquatic_light_color : source_color = vec3(0.55, 0.75, 0.95);
uniform float aquatic_shimmer : hint_range(0.0, 1.0) = 0.0;
uniform float day_phase_offset = 0.0;
uniform float spectrum_bias : hint_range(0.0, 1.0) = 0.5;
uniform float dawn_top : hint_range(0.0, 1.0) = 0.0;
uniform float wet_sheen_strength : hint_range(0.0, 1.0) = 0.32;
uniform float golden_hour : hint_range(0.0, 1.0) = 0.0;
uniform vec3 foliage_light_dir = vec3(0.25, 0.8, 0.35);
uniform vec3 underside_tint : source_color = vec3(0.55, 0.62, 0.32);
uniform float underside_amount : hint_range(0.0, 1.0) = 0.0;
uniform float palette_hue_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float palette_saturation : hint_range(0.5, 1.5) = 1.0;
uniform float palette_warmth : hint_range(-1.0, 1.0) = 0.0;
uniform float palette_value : hint_range(0.7, 1.3) = 1.0;
// 1 = skip vertex displacement. Tip blooms must stay locked to the stem.
uniform float motion_lock : hint_range(0.0, 1.0) = 0.0;
uniform float leaf_radial_veins : hint_range(0.0, 1.0) = 0.0;
uniform float leaf_axis_veins : hint_range(0.0, 1.0) = 0.0;
uniform float edge_bias : hint_range(-1.0, 1.0) = 0.0;

#include "res://shaders/palette_tint.gdshaderinc"
#include "res://shaders/beam_cone.gdshaderinc"
#include "res://shaders/foliage_light.gdshaderinc"
#include "res://shaders/flow_field.gdshaderinc"
#include "res://shaders/foliage_overhead_shadow.gdshaderinc"

varying vec3 v_world_pos;
varying vec3 v_local;

void vertex() {
    v_local = VERTEX;
    // 1. Get world space position for spatial variance
    vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    v_world_pos = world_pos;
    // Tip blooms set motion_lock; Godot forbids `return` in vertex().
    if (motion_lock <= 0.5) {
        // Distance fade: settle far foliage so it does not pixel-jitter.
        float view_dist = length((VIEW_MATRIX * vec4(world_pos, 1.0)).xyz);
        float dist_fade = mix(1.0, sway_fade_floor,
            smoothstep(sway_fade_start, sway_fade_end, view_dist));

        // 2. Slow gentle sway (swimming pool current / wind)
        float time_sway = TIME * sway_speed;
        float phase = world_pos.x * 0.4 + world_pos.z * 0.3;
        // Local water at this vertex when the current field is up.
        vec3 water = iaq_flow_at(world_pos);
        float flow_push = dot(flow_dir, vec3(world_pos.x, 0.0, world_pos.z)) * flow_strength * 0.12;
        if (iaq_flow_dims.w > 0.5) {
            flow_push = sin(dot(world_pos.xz, water.xz) * 0.9 - TIME * 0.8)
                * clamp(length(water.xz) * 2.2, 0.0, 1.0) * 0.5;
        }
        float sway = (sin(time_sway + phase) + flow_push) * sway_amplitude * dist_fade;

        // Scale sway by height (higher vertices sway more)
        // Local Y of the vertex shows the height from the instance origin
        float height_factor = max(0.0, VERTEX.y + 0.4);
        float going = cos(time_sway + phase);
        float depth = max(-(VIEW_MATRIX * vec4(world_pos, 1.0)).z, 0.05);
        float fov = 2.0 * atan(1.0 / max(PROJECTION_MATRIX[1][1], 0.001));
        float pixel = depth * 2.0 * tan(fov * 0.5) / max(VIEWPORT_SIZE.y, 64.0);
        float ox = leaf_hold(sway * height_factor, pixel, going);
        float oz = leaf_hold(sway * 0.35 * height_factor, pixel, going);
        VERTEX.x += ox;
        VERTEX.z += oz;

        // 3. High-frequency leaf flutter
        float time_flutter = TIME * flutter_speed;
        float phase_flutter = world_pos.x * 1.5 + world_pos.y * 2.0;
        float flutter = sin(time_flutter + phase_flutter) * flutter_amplitude * dist_fade
            * (0.55 + clamp(iaq_flow_turb(world_pos) * 0.9 + length(water.xz) * 1.3, 0.0, 1.6));
        VERTEX.y += leaf_hold(flutter * height_factor * 0.3, pixel, cos(time_flutter + phase_flutter));
    }
}

#include "res://shaders/color_vibrancy.gdshaderinc"

void fragment() {
    // Face-based voxel shading
    vec3 n = normalize(NORMAL);
    vec3 n_ws = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
    float f = iaq_leaf_face_value(n_ws);
    vec3 col = apply_vibrancy(albedo.rgb * f, color_vibrancy);
    col *= iaq_leaf_axis_veins(v_local, leaf_axis_veins);
    col *= iaq_leaf_radial_veins(vec3(UV.x, 0.0, UV.y), leaf_radial_veins);
    // Subtle organic spatial leaf variation matching foliage_mm.gdshader.
    float leaf_var = sin(v_world_pos.x * 5.3 + v_world_pos.z * 4.7);
    float leaf_warm = cos(v_world_pos.y * 6.1 - v_world_pos.x * 3.9);
    col *= vec3(1.0 + leaf_warm * 0.04, 1.0 + leaf_var * 0.05, 1.0 - leaf_warm * 0.035);
    float shadow_k = clamp(1.0 - f, 0.0, 1.0);
    if (dot(iaq_water_body.rgb, vec3(1.0)) > 0.04) {
        col = mix(col, iaq_water_body.rgb * albedo.rgb, shadow_k * 0.4);
    }
    float spec = spectrum_bias - 0.5;
    col.g *= 1.0 - spec * 0.22;
    col.r *= 1.0 + spec * 0.16;
    if (dawn_top > 0.001) {
        float low = smoothstep(fixture_water_top * 0.70, fixture_water_top * 0.28, v_world_pos.y);
        col *= 1.0 - dawn_top * low * 0.7;
    }
    col = apply_category_palette_tint(col, iaq_palette_foliage,
		palette_hue_shift, palette_saturation, palette_warmth, palette_value);
    if (aquatic_caustic_intensity > 0.001 && v_world_pos.y < fixture_water_top - 0.08) {
        vec2 cuv = v_world_pos.xz * 1.12;
        float t = TIME * 0.76 + day_phase_offset * 6.28318;
        float cwave = sin(cuv.x * 2.0 + t) * sin(cuv.y * 1.65 - t * 0.9)
            + sin((cuv.x + cuv.y) * 1.3 + t);
        float caustics = smoothstep(0.08, 0.75, cwave) * aquatic_caustic_intensity;
        float leaf_up = smoothstep(0.08, 0.55, n_ws.y);
        caustics *= leaf_up;
        col += aquatic_light_color * caustics * 0.22;
        float shim = sin(v_world_pos.x * 4.2 + t * 2.1) * aquatic_shimmer * 0.035 * leaf_up;
        col += vec3(shim, shim * 0.6, -shim * 0.4);
    }
    // Subsurface rim — at grazing view angles the leaf reads as
    // translucent and picks up a warm tint from light passing through.
    // pow(1-NdotV, 3) keeps the rim a thin sliver instead of a halo.
    // Day-tracked so the rim disappears at night (matches foliage_mm).
    float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
    float rim_amt = sss_strength * sss_daylight;
    col = mix(col, col * 0.7 + sss_color * 0.55, rim * rim_amt * 0.45);
    col = iaq_leaf_light_read(col, n, n_ws, v_world_pos, CAMERA_POSITION_WORLD, normalize(VIEW),
        foliage_light_dir, golden_hour, sss_color, sss_strength, sss_daylight, 0.7,
        wet_sheen_strength, underside_tint, underside_amount);
    if (tank_fixture_glow > 0.001 && v_world_pos.y < fixture_water_top - 0.05) {
        float span = max(fixture_water_top - fixture_water_floor, 0.5);
        float depth = clamp((fixture_water_top - v_world_pos.y) / span, 0.0, 1.0);
        float wash = (1.0 - depth * 0.7) * tank_fixture_glow;
        float top_catch = smoothstep(0.20, 0.88, n_ws.y);
        col = iaq_leaf_fixture(col, tank_fixture_color, wash, top_catch);
    }
    // Shaped lamp. In an unshaded pipeline nothing responds to a light on
    // its own, so the cone is evaluated here - this is what puts the beam
    // ON the leaves instead of only in the water in front of them.
    // Thin-leaf transmission and the rear lamp, in world space (see
    // foliage_light.gdshaderinc). Node-path leaves are single boxes of
    // unknown thickness, so they transmit at a fixed middling rate.
    vec3 key_rgb = (tank_fixture_color * tank_fixture_glow + sss_color * sss_daylight * 0.35) * 0.55;
    col = iaq_leaf_light(col, v_world_pos, n_ws, CAMERA_POSITION_WORLD, 0.6, key_rgb);
    col = iaq_beam_light_n(v_world_pos, n_ws, col);
    iaq_leaf_apply_overhead_shadow(col, v_world_pos, fixture_water_top);
    // Transmission, reflected key and rear light share the same water path.
    col = apply_water_column_ws(col, v_world_pos, CAMERA_POSITION_WORLD);
    col = mix(col, col * (0.92 + 0.08 * col.g), iaq_look_flat);
    if (fluoro_amount > 0.001 && iaq_fluoro_gain > 0.001) {
        float night_lift = 1.0 + smoothstep(0.5, 1.05, iaq_fluoro_gain) * 0.28;
        col += fluoro_color * fluoro_amount * iaq_fluoro_gain * night_lift;
    }
    ALBEDO = col;
}
