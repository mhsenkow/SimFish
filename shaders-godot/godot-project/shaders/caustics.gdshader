shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

uniform float caustic_intensity : hint_range(0.0, 1.0) = 1.0;
// 0 = cinematic three-scale web; 3 = disabled.  Kept in lockstep with the
// water-volume shader so adaptive quality degrades coherently.
uniform int aquatic_detail : hint_range(0, 3) = 0;
uniform float caustic_speed = 0.8;
uniform float caustic_phase = 0.0;
uniform vec4 floater_holes[8];
uniform int floater_hole_count = 0;
uniform float caustic_scale = 1.2;
uniform vec4 light_color : source_color = vec4(1.0, 0.9, 0.8, 1.0);
// Surface-ripple coupling. Caustic intensity modulates with the wave
// crests above the fragment, so the spotlight pattern visibly dances
// when the tank is disturbed (fish dart, surface ripple, etc.). These
// match water.gdshader defaults so caustics line up with the lit water
// surface without extra wiring.
uniform float wave_amplitude : hint_range(0.0, 0.30) = 0.028;
uniform float wave_speed = 0.85;
uniform float wave_scale = 0.42;
uniform float wave_coupling : hint_range(0.0, 1.0) = 0.65;
// Baked two-layer caustic tile (scripts/baked_caustics.gd). 1 = two texture
// reads instead of up to three 3x3 Worley searches per fragment.
uniform sampler2D baked_caustics_tex : filter_linear, repeat_enable;
uniform float caustic_baked = 0.0;

global uniform vec4 iaq_tank_box;
#include "res://shaders/surface_field.gdshaderinc"

#include "res://shaders/caustic_common.gdshaderinc"

float floater_cut(vec2 xz) {
    return iaq_floater_cut(xz, floater_holes, floater_hole_count);
}

void fragment() {
    // Get world-space coordinates of the pixel
    vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

    // Project caustics onto XZ plane
    vec2 uv = world_pos.xz * caustic_scale;
    float t = TIME * caustic_speed + caustic_phase;

    // Surface-wave displacement of the caustic UVs. The position the
    // photon converges to on the substrate is offset laterally by the
    // slope of the water surface directly above — so we sample the
    // surface wave's spatial derivative and shift the UV by it. The
    // pattern visibly slides + warps with the surface motion instead
    // of holding its shape and only flickering brighter/dimmer.
    float surf_h = 0.0;
    vec4 surf_field = iaq_surface_caustic_field_h(world_pos.xz, surf_h);
    vec2 surf_grad = surf_field.rg;
    if (surf_field.a < 0.999) {
        vec2 surf_uv = world_pos.xz * wave_scale;
        float ts = TIME * wave_speed + caustic_phase;
        vec2 surf_grad_proc = vec2(
            cos(surf_uv.x + ts) * cos(surf_uv.y * 0.91 - ts * 0.74)
            + cos(surf_uv.x * 1.55 - ts * 1.05) * sin(surf_uv.y * 1.35 + ts * 0.88) * 1.55,
            -sin(surf_uv.x + ts) * sin(surf_uv.y * 0.91 - ts * 0.74) * 0.91
            + sin(surf_uv.x * 1.55 - ts * 1.05) * cos(surf_uv.y * 1.35 + ts * 0.88) * 1.35);
        surf_grad = mix(surf_grad_proc * wave_amplitude, surf_field.rg, surf_field.a);
    }
    float grad_scale = wave_coupling * 6.0;
    uv += surf_grad * grad_scale;

    // Two Worley layers at different scales + drift directions, multiplied so
    // only where both overlap do we get the brightest convergence points —
    // exactly how real caustic filaments cross and brighten. The result is
    // an irregular, branching, drifting web with no visible sine tiling.
    float c1 = 0.0;
    float c2 = 0.0;
    float c3 = 0.0;
    float web = 0.0;
    if (caustic_baked > 0.5) {
        if (aquatic_detail < 3) {
            float ca = texture(baked_caustics_tex, uv * 0.21 + vec2(t * 0.031, -t * 0.019)).r;
            float cb = aquatic_detail < 2
                ? texture(baked_caustics_tex, uv * 0.26 + vec2(-t * 0.022, -t * 0.027)).g
                : 0.0;
            web = ca * 0.62 + cb * 0.42 + ca * cb * 0.9;
        }
    } else if (aquatic_detail < 3) {
        c1 = worley_caustic(uv * 0.85, t * 0.6);
        if (aquatic_detail < 2) {
            c2 = worley_caustic(uv * 1.7 + vec2(13.0, 7.0), -t * 0.45 + 2.0);
            if (aquatic_detail < 1) {
                c3 = worley_caustic(uv * 2.85 + vec2(21.0, 11.0), t * 0.32 + 4.0);
            }
        }
    }
    if (caustic_baked < 0.5) {
        web = c1 * 0.55;
        if (aquatic_detail < 2) {
            web += c1 * c2 * 0.75;
        }
        if (aquatic_detail < 1) {
            web += c2 * c3 * 0.42;
        }
    }
    // Slope convergence from the live surface field — bright cores where the
    // cap focuses light; Worley / baked tile stays as the potato fallback when
    // iaq_surface_tex is still flat.
    // VISUAL_TRUTH #086 — rising peaks pull flux from troughs so focus does not
    // read as a cheap additive boost.
    float surf_blend = surf_field.a;
    float surf_focus = mix(1.0, surf_field.b, surf_blend);
    float focus_excess = max(surf_focus - 1.0, 0.0);
    float core = smoothstep(0.30, 0.76, web);
    float web_focused = web * mix(1.0 - focus_excess * 0.90, surf_focus, core);
    web = mix(web, web_focused, surf_blend);
    // Keep transitions gentle for the palette quantizer/dither.
    float caustics = smoothstep(0.15, 0.85, web) * 0.46;

    // Follow the active tank footprint. A fixed 7.5 x 3.5 pool cut off
    // well inside a large bed and lit right to the glass in a nano tank.
    vec2 extent = max(iaq_surface_half_ext(), vec2(0.01));
    vec2 edge = smoothstep(vec2(0.0), vec2(1.0), abs(world_pos.xz) / extent);
    float light_fade = (1.0 - edge.x) * (1.0 - edge.y);

    // Fade out caustics on vertical/underneath walls (only project on top-facing surfaces)
    vec3 world_normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
    float up_fade = clamp(world_normal.y, 0.0, 1.0);

    // Surface-wave coupling: sample the SAME wave formula water.gdshader
    // uses, projected to XZ. High wave crests focus light brighter onto
    // the substrate (real caustics); troughs dim. Multiply rather than
    // add so the existing dual-Voronoi pattern still drives the shape.
    float surface_lift = surf_h;
    if (surf_field.a < 0.999) {
        float sw1 = sin(world_pos.x * wave_scale + TIME * wave_speed)
            * cos(world_pos.z * wave_scale * 0.91 - TIME * wave_speed * 0.74);
        float sw2 = sin(world_pos.x * wave_scale * 1.55 - TIME * wave_speed * 1.05)
            * sin(world_pos.z * wave_scale * 1.35 + TIME * wave_speed * 0.88);
        float surface_lift_proc = wave_amplitude * (sw1 * 0.52 + sw2 * 0.33);
        surface_lift = mix(surface_lift_proc, surf_h, surf_field.a);
    }
    // surface_lift ≈ -wave_amplitude .. +wave_amplitude. Map to [0..1] then
    // lerp the caustic intensity between (1 - coupling) and (1 + coupling).
    float lift_n = clamp(0.5 + surface_lift / max(wave_amplitude * 0.85, 0.001), 0.0, 1.0);
    float wave_mod = mix(1.0 - wave_coupling * 0.65,
                        1.0 + wave_coupling * 0.65, lift_n);

    float final_intensity = caustics * caustic_intensity * up_fade * light_fade * wave_mod;
    final_intensity *= floater_cut(world_pos.xz);
    // Additive blending applies the intensity twice. Roll off only the
    // brightest intersections where a wave crest coincides with two webs.
    float peak = max(final_intensity - 0.40, 0.0);
    final_intensity -= peak * peak / (peak + 0.32);

    ALBEDO = light_color.rgb * final_intensity;
    ALPHA = final_intensity;
}
