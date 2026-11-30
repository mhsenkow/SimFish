// Sharp-bilinear sample (BEAUTY_2000 #0532). sharp_src stays 0 until the option is on.

uniform vec2 sharp_src = vec2(0.0);
uniform vec2 sharp_dst = vec2(1280.0, 720.0);

vec2 sharp_uv(vec2 uv) {
	if (sharp_src.x < 1.0 || sharp_dst.x < 1.0) {
		return uv;
	}
	vec2 texel = uv * sharp_src;
	vec2 scale = max(sharp_dst / sharp_src, vec2(1.0));
	vec2 base = floor(texel);
	vec2 frac = texel - base;
	vec2 region = vec2(0.5) - vec2(0.5) / scale;
	vec2 dist = frac - vec2(0.5);
	vec2 edge = (dist - clamp(dist, -region, region)) * scale + vec2(0.5);
	return (base + edge) / sharp_src;
}
