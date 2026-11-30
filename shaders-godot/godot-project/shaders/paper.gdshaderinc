// Paper tooth for painterly finish passes (BEAUTY_2000 #0025).
// The including shader must include look_common.gdshaderinc first.

float paper_height(vec2 px, float scale) {
	float s = max(scale, 0.25);
	vec2 p = px * 0.02 * s;
	float grain = fbm4(p);
	float fibre = value_noise(vec2(px.x * 0.09 * s, px.y * 0.012 * s));
	return clamp(grain * 0.82 + fibre * 0.18, 0.0, 1.0);
}

vec2 paper_normal(vec2 px, float scale) {
	float e = 1.5;
	float h = paper_height(px, scale);
	float hx = paper_height(px + vec2(e, 0.0), scale);
	float hy = paper_height(px + vec2(0.0, e), scale);
	return vec2(hx - h, hy - h);
}
