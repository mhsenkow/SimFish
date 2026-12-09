shader_type canvas_item;

// Dim, slightly blurred veil behind a modal (BEAUTY_2000 #1730).
// blur default matches glass_panel.gdshader (VISUAL_TRUTH #447).
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float dim : hint_range(0.0, 0.9) = 0.55;
uniform float blur : hint_range(0.0, 10.0) = 2.2;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * blur;
	vec3 c = texture(screen_tex, SCREEN_UV).rgb * 0.40;
	c += texture(screen_tex, SCREEN_UV + vec2(px.x, 0.0)).rgb * 0.15;
	c += texture(screen_tex, SCREEN_UV + vec2(-px.x, 0.0)).rgb * 0.15;
	c += texture(screen_tex, SCREEN_UV + vec2(0.0, px.y)).rgb * 0.15;
	c += texture(screen_tex, SCREEN_UV + vec2(0.0, -px.y)).rgb * 0.15;
	COLOR = vec4(c * (1.0 - dim), 1.0);
}
