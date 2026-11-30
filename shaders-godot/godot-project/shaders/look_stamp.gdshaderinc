// Photo stamps for look finish passes (BEAUTY_2000 #0408, #0428).
// Both switches default off, so a look is unchanged outside photo mode.

uniform float stamp_seal = 0.0;
uniform float seal_a = 22.0;
uniform float seal_b = 11.0;
uniform float stamp_title = 0.0;
uniform float title_len = 0.0;
uniform vec4 title_a = vec4(-1.0);
uniform vec4 title_b = vec4(-1.0);

int glyph_bits(int letter) {
	if (letter == 0) return 18415150;
	else if (letter == 1) return 16301615;
	else if (letter == 2) return 31491134;
	else if (letter == 3) return 16303663;
	else if (letter == 4) return 32554047;
	else if (letter == 5) return 1096767;
	else if (letter == 6) return 32044094;
	else if (letter == 7) return 18415153;
	else if (letter == 8) return 14815374;
	else if (letter == 9) return 6594844;
	else if (letter == 10) return 18128177;
	else if (letter == 11) return 32539681;
	else if (letter == 12) return 18405233;
	else if (letter == 13) return 18667121;
	else if (letter == 14) return 15255086;
	else if (letter == 15) return 1097263;
	else if (letter == 16) return 32294446;
	else if (letter == 17) return 18136623;
	else if (letter == 18) return 16267326;
	else if (letter == 19) return 4329631;
	else if (letter == 20) return 15255089;
	else if (letter == 21) return 4539953;
	else if (letter == 22) return 18732593;
	else if (letter == 23) return 18157905;
	else if (letter == 24) return 4329809;
	else if (letter == 25) return 32575775;
	return 0;
}

bool glyph_lit(int letter, int col, int row) {
	if (letter < 0 || letter > 25 || col < 0 || col > 4 || row < 0 || row > 4) {
		return false;
	}
	int shift = row * 5 + col;
	return ((glyph_bits(letter) >> shift) & 1) == 1;
}

float glyph_mask(vec2 local, vec2 origin, int letter) {
	vec2 cell = (local - origin) * 0.5;
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= 5.0 || cell.y >= 5.0) {
		return 0.0;
	}
	int col = int(floor(cell.x));
	int row = 4 - int(floor(cell.y));
	if (glyph_lit(letter, col, row)) {
		return 1.0;
	}
	return 0.0;
}

int title_letter(int index) {
	float raw = -1.0;
	if (index == 0) raw = title_a.x;
	else if (index == 1) raw = title_a.y;
	else if (index == 2) raw = title_a.z;
	else if (index == 3) raw = title_a.w;
	else if (index == 4) raw = title_b.x;
	else if (index == 5) raw = title_b.y;
	else if (index == 6) raw = title_b.z;
	else if (index == 7) raw = title_b.w;
	return int(floor(raw + 0.5));
}

vec3 stamp_marks(vec3 col, vec2 frag, vec2 res) {
	if (stamp_seal > 0.5) {
		vec2 local = frag - vec2(res.x - 72.0, 28.0);
		if (local.x >= 0.0 && local.y >= 0.0 && local.x < 48.0 && local.y < 48.0) {
			col = vec3(0.62, 0.09, 0.08);
			if (local.x < 3.0 || local.y < 3.0 || local.x > 44.0 || local.y > 44.0) {
				col = vec3(0.38, 0.05, 0.04);
			}
			float ink = glyph_mask(local, vec2(8.0, 19.0), int(floor(seal_a + 0.5)));
			ink = max(ink, glyph_mask(local, vec2(26.0, 19.0), int(floor(seal_b + 0.5))));
			col = mix(col, vec3(0.96, 0.86, 0.62), ink);
		}
	}
	if (stamp_title > 0.5) {
		vec2 local = frag - vec2(res.x - 40.0, res.y - 132.0);
		if (local.x >= 0.0 && local.y >= 0.0 && local.x < 24.0 && local.y < 108.0) {
			col = vec3(0.93, 0.88, 0.76);
			if (local.x < 2.0 || local.y < 2.0 || local.x > 21.0 || local.y > 105.0) {
				col = vec3(0.22, 0.14, 0.08);
			}
			float ink = 0.0;
			for (int i = 0; i < 8; i++) {
				if (float(i) < title_len) {
					vec2 origin = vec2(7.0, 92.0 - float(i) * 12.0);
					ink = max(ink, glyph_mask(local, origin, title_letter(i)));
				}
			}
			col = mix(col, vec3(0.14, 0.09, 0.06), ink);
		}
	}
	return col;
}
