// Leaf light for the UNSHADED foliage pipeline: transmission, the rear
// backlight, ribbon margins and aufwuchs. Included by foliage.gdshader and
// foliage_mm.gdshader AFTER beam_cone.gdshaderinc (it reads the beam globals).
//
// WHY THIS EXISTS. A thin leaf is lit mostly from BEHIND. Held between you
// and a lamp, a vallisneria blade glows yellow-green and its veins show;
// that glow is the single strongest cue in a real planted-tank photo, and
// the frame had none of it. The old term, pow(max(-dot(n, VIEW), 0)),
// asks how much a face points AWAY from the camera - which, under
// cull_back, no visible face ever does, so it was 0 on every fragment the
// tank drew. And every light in the tank is a real Light3D that an
// unshaded material ignores, so there was nothing to transmit anyway.
//
// So both are computed here in WORLD space, from globals:
//   - the key light: the fixture beam (iaq_beam_*), or straight down when
//     no shaped light is set;
//   - the rear backlight: iaq_backlight / iaq_backlight_tint, driven by
//     world.gd from the lighting preset (0 energy = off, one branch).
//
//   iaq_backlight      = (x, y, z, energy)
//   iaq_backlight_tint = (r, g, b, falloff k)   att = 1 / (1 + k d^2)
//
// These two globals are declared HERE and nowhere else in the foliage
// include chain: a second declaration in another include would fail to
// compile every foliage shader.

global uniform vec4 iaq_backlight;
global uniform vec4 iaq_backlight_tint;


// Nearest point on the fixture (a bar is a segment, see beam_cone), and how
// much of the cone reaches `wpos`. Returns the light position in xyz and the
// cone factor in w.
vec4 iaq_leaf_key_source(vec3 wpos) {
	return vec4(iaq_beam_source(wpos), iaq_beam_at(wpos).w);
}


// What a thin green leaf passes: its own hue, lifted toward warm yellow, so
// a pink lamp through a green blade reads olive-khaki and a warm lamp reads
// lime - which is exactly how the reference photos read.
vec3 iaq_leaf_filter(vec3 col) {
	float peak = max(max(col.r, col.g), max(col.b, 0.05));
	vec3 chroma = clamp(col / peak, 0.0, 1.0);
	return mix(chroma, vec3(1.0, 0.95, 0.55), 0.38);
}


// Thin-leaf transmission plus the rear lamp's direct wash.
//
// `n_ws` is the WORLD normal of the visible face, `thin` 0..1 (1 = paper
// thin), `key_rgb` the key light's colour times its strength (callers pass
// the fixture/daylight fallback; the beam overrides it when one is set).
vec3 iaq_leaf_light_sampled(vec3 col, vec3 wpos, vec3 n_ws, vec3 cam_pos, float thin,
		vec3 key_rgb, float beam_cone_w) {
	vec3 v_ws = normalize(cam_pos - wpos);
	vec3 filt = iaq_leaf_filter(col);
	vec3 add = vec3(0.0);
	float veil = 0.0;

	// Key light from above. A face we can see, with the lamp on its far side,
	// is lit through. The forward lobe - looking up INTO the light through
	// the leaf - is where a blade lying on the surface glows.
	vec3 key_pos = wpos + vec3(0.0, 8.0, 0.0);
	float key_cone = 1.0;
	vec3 key_col = key_rgb;
	if (iaq_beam_cone.w > 0.001) {
		key_pos = iaq_beam_source(wpos);
		key_cone = beam_cone_w;
		key_col = iaq_beam_tint.rgb * clamp(iaq_beam_cone.w * 0.5, 0.0, 1.2)
			+ key_rgb * 0.35;
	}
	vec3 lk = normalize(key_pos - wpos);
	float t_key = max(-dot(n_ws, lk), 0.0)
		* (0.3 + 0.7 * pow(max(dot(-v_ws, lk), 0.0), 3.0)) * key_cone;
	add += key_col * filt * t_key * 0.72;
	veil += t_key * 0.28;

	// Rear lamp. Energy 0 = off; one compare for every tank without one.
	float bl_e = iaq_backlight.w;
	if (bl_e > 0.001) {
		vec3 to_l = iaq_backlight.xyz - wpos;
		float d2 = dot(to_l, to_l);
		vec3 lb = to_l * inversesqrt(max(d2, 1e-4));
		float att = bl_e / (1.0 + max(iaq_backlight_tint.a, 0.0) * d2);
		float t_b = max(-dot(n_ws, lb), 0.0)
			* (0.35 + 0.65 * pow(max(dot(-v_ws, lb), 0.0), 2.0));
		add += iaq_backlight_tint.rgb * filt * t_b * att * 1.1;
		veil += t_b * att * 0.4;
		// Faces turned toward the lamp and the camera are lit directly: a
		// warm wash that keeps the leaf's own hue.
		float d_b = max(dot(n_ws, lb), 0.0);
		add += col * iaq_backlight_tint.rgb * d_b * att * 0.45;
		float rim_pow = iaq_look_id < 0.5 ? 8.0 : 2.5;
		float leaf_edge = pow(1.0 - clamp(abs(dot(n_ws, v_ws)), 0.0, 1.0), rim_pow);
		add += iaq_backlight_tint.rgb * leaf_edge * att * 0.55;
	}
	// A backlit leaf's own surface colour washes out under the glow.
	float k = clamp(thin, 0.0, 1.0);
	col *= 1.0 - clamp(veil * k, 0.0, 0.45);
	return col + add * k;
}

vec3 iaq_leaf_light(vec3 col, vec3 wpos, vec3 n_ws, vec3 cam_pos, float thin,
		vec3 key_rgb) {
	float cone_w = iaq_beam_cone.w > 0.001 ? iaq_beam_at(wpos).w : 1.0;
	return iaq_leaf_light_sampled(col, wpos, n_ws, cam_pos, thin, key_rgb, cone_w);
}


// VISUAL_TRUTH #293 — pale central midrib + repeating pinnate chevron veins in unit-box space.
float iaq_leaf_axis_veins(vec3 local_box, float amount) {
    if (amount <= 0.001) {
        return 1.0;
    }
    float across = abs(local_box.x);
    float along = local_box.y * 0.5 + 0.5;
    float midrib = exp(-across * across * 58.0) * (1.0 - smoothstep(0.75, 1.0, along) * 0.55);
    float rib_wave = 0.5 + 0.5 * sin((along * 3.0 - across * 2.4) * 6.28318);
    float lateral = pow(rib_wave, 3.0)
        * smoothstep(0.04, 0.16, across)
        * (1.0 - smoothstep(0.40, 0.50, across));
    float margin_shadow = smoothstep(0.36, 0.50, across) * 0.08;
    return 1.0 + amount * (midrib * 0.11 - lateral * 0.13 - margin_shadow);
}


// VISUAL_TRUTH #284 — radial spokes on round floating pads (frogbit).
float iaq_leaf_radial_veins(vec3 local_box, float amount) {
    if (amount <= 0.001) {
        return 1.0;
    }
    vec2 radial = local_box.xz;
    float r = length(radial);
    float ang = atan(radial.y, radial.x);
    float spokes = 0.5 + 0.5 * sin(ang * 6.0 + r * 9.0);
    float ring = smoothstep(0.72, 0.94, r) * spokes;
    float hub = exp(-r * r * 22.0);
    return 1.0 - amount * (ring * 0.14 + hub * 0.10);
}


// Ribbon margins and midrib, from the PRE-displacement unit-box coordinate.
// At 3-4 art pixels across, dark margin / light midrib / dark margin is what
// separates two overlapping blades after the palette quantize: without a
// luminance step between them the outline pass never fires and the whole
// stand merges into one colour region.
float iaq_blade_margin(vec3 local_box, float amount) {
	float edge = smoothstep(0.55, 0.96, abs(local_box.x) * 2.0);
	if (edge_bias > 0.02) {
		return mix(1.0, mix(1.0, 0.58, edge), edge_bias);
	}
	if (edge_bias < -0.02) {
		return mix(1.0, mix(1.0, 1.24, edge), -edge_bias);
	}
	if (amount <= 0.001) {
		return 1.0;
	}
	// Broad face (thin axis is local z): shade across the width.
	if (abs(local_box.z) > 0.45) {
		float m = abs(local_box.x) * 2.0;
		// HOLISTIC #050 — stronger margin dark so overlapping blades keep a
		// luminance step after palette quantize (close-range structure).
		return mix(1.0, mix(1.12, 0.62, smoothstep(0.40, 0.95, m)), amount);
	}
	// Edge face: a blade seen edge-on is its darkest line.
	if (abs(local_box.x) > 0.45) {
		return mix(1.0, 0.64, amount);
	}
	return 1.0;
}


// World-quantized, so the speckle sticks to the leaf instead of crawling.
float iaq_leaf_hash(vec3 p) {
	return fract(sin(dot(floor(p), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}


// Aufwuchs: the brown-olive film and hair algae on old leaves. `fuzz` 0..1
// comes from the instance colour's alpha (1 - a), so it costs no custom-data
// channel; margins fuzz first, the way it collects in real tanks.
vec3 iaq_leaf_aufwuchs(vec3 col, vec3 wpos, vec3 local_box, float fuzz) {
	if (fuzz <= 0.01) {
		return col;
	}
	float m = clamp(abs(local_box.x) * 2.0, 0.0, 1.0);
	float h = iaq_leaf_hash(wpos * 18.0);
	float mask = step(1.0 - fuzz * (0.35 + 0.65 * m), h);
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	// Film: dull and warm the whole blade a little.
	col = mix(col, vec3(l) * vec3(1.06, 1.0, 0.78), fuzz * 0.32);
	vec3 aufwuchs = mix(vec3(0.36, 0.34, 0.19), vec3(0.55, 0.47, 0.33),
		step(0.7, fract(h * 7.31)));
	return mix(col, aufwuchs, mask * 0.6);
}


// Continuous directional values retain voxel facets without brightness pops
// as a leaf tilts. Both node and MultiMesh foliage use the same world frame.
// Lit faces go lighter and yellower. Faces turned from the lamp go darker
// and bluer. Golden hour warms only the lit side. Thin leaves between the
// camera and the lamp glow. The upper edge carries a wet line, and a turned
// leaf shows its underside.
vec3 iaq_leaf_light_read(vec3 col, vec3 n, vec3 n_ws, vec3 wpos, vec3 cam_pos, vec3 view_vs,
		vec3 light_dir, float golden, vec3 sss, float sss_amt, float day, float thin,
		float sheen, vec3 under, float under_amt) {
	vec3 to_lamp = vec3(0.0, 1.0, 0.0);
	if (dot(light_dir, light_dir) > 0.0001) {
		to_lamp = normalize(-light_dir);
	}
	float ndl = dot(n_ws, to_lamp);
	float lit = smoothstep(-0.05, 0.72, ndl);
	float shade = 1.0 - smoothstep(-0.62, 0.08, ndl);
	col = mix(col, col * vec3(1.14, 1.06, 0.78), lit * 0.5);
	col = mix(col, col * vec3(0.68, 0.82, 1.1) * 0.8, shade * 0.58);
	// Long ribbons can quantize to a single green from root to tip.
	// Cool the sheltered base and warm lamp-facing facets above it.
	// Use the leaf's green excess so red plants and neutral glints stay intact.
	if (iaq_look_id < 0.5) {
		float green = max(col.g - max(col.r, col.b), 0.0);
		float height = smoothstep(0.1, 2.8, wpos.y - fixture_water_floor);
		float exposure = height * (0.35 + 0.65 * lit);
		vec3 shift = mix(vec3(-0.16, -0.28, 0.18), vec3(0.36, 0.12, -0.08), exposure);
		col = max(col + shift * green * day, vec3(0.0));
	}
	col = mix(col, col * vec3(1.3, 0.88, 0.55), golden * lit);
	vec3 view_ws = normalize(cam_pos - wpos);
	float through = max(dot(n_ws, view_ws), 0.0) * max(dot(-n_ws, to_lamp), 0.0);
	col = mix(col, sss, clamp(through * sss_amt * day * thin, 0.0, 0.58));
	float upper = smoothstep(0.4, 0.94, n_ws.y);
	float crest = pow(1.0 - abs(dot(n, view_vs)), 2.0);
	col += vec3(0.9, 0.96, 0.88) * upper * crest * sheen * 0.26;
	float turned = smoothstep(0.04, 0.55, -n_ws.y);
	col = mix(col, under, turned * under_amt);
	return col;
}

float iaq_leaf_face_value(vec3 n_ws) {
	float side = mix(0.66, 0.82, n_ws.x * n_ws.x);
	float value = mix(side, 1.0, smoothstep(0.15, 0.90, n_ws.y));
	return mix(value, 0.46, smoothstep(0.15, 0.90, -n_ws.y));
}

// A fixture lifts a leaf's own pigment. An additive white wash erased the
// midrib and collapsed shaded greens into the same pale palette entry.
vec3 iaq_leaf_fixture(vec3 col, vec3 lamp, float wash, float top_catch) {
	vec3 reflected = mix(col, lamp * max(max(col.r, col.g), col.b), 0.16);
	return col + reflected * wash * (0.46 + top_catch * 0.30);
}
