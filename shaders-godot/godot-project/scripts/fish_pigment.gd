extends RefCounted

# One pigment wash composed from life stage and emotion. These are changes
# within the animal's hue, rather than separate overlays of grey/white paint.
# state: juvenile softness, senescence, courtship, pallor.
static func blend_parents(a: Color, b: Color, t: float) -> Color:
	var k: float = clampf(t, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var mixed: Color = a.lerp(b, k)
	var keeper: Color = a if a.get_luminance() >= b.get_luminance() else b
	if keeper.get_luminance() > 0.01 and keeper.s > 0.05:
		var hue: float = _lerp_hue(keeper.h, mixed.h, 0.35)
		var sat: float = maxf(mixed.s, keeper.s * 0.65)
		mixed = Color.from_hsv(hue, sat, mixed.v, mixed.a)
	return mixed


static func _lerp_hue(from_h: float, to_h: float, t: float) -> float:
	var delta: float = to_h - from_h
	if delta > 0.5:
		delta -= 1.0
	elif delta < -0.5:
		delta += 1.0
	return fposmod(from_h + delta * t, 1.0)


# 0 up to `from`, then an even climb to 1 at `to`.
static func _past(value: float, from: float, to: float) -> float:
	return clampf((value - from) / (to - from), 0.0, 1.0)


static func compose(original: Color, state: Vector4, flush: float,
		accent: Color, base: Color) -> Color:
	var color: Color = original
	var juvenile: float = clampf(state.x, 0.0, 1.0)
	var aged: float = clampf(state.y, 0.0, 1.0)
	var flare: float = clampf(state.z, 0.0, 0.8)
	var pallor: float = clampf(state.w, 0.0, 0.75)
	# Fry wear a silver wash that clears as they grow. It stays light enough that
	# every marking is nearer its own colour than to silver. Each wash here ramps
	# up from its threshold: switching on at full strength popped the whole fish.
	color = color.lerp(Color(0.72, 0.74, 0.76, color.a), _past(juvenile, 0.35, 1.0) * 0.22)
	color.s *= (1.0 - juvenile * 0.24) * (1.0 - aged * 0.22) * (1.0 - pallor * 0.34)
	color.v *= (1.0 - juvenile * 0.04) * (1.0 - aged * 0.18) * (1.0 - pallor * 0.08)
	if original.v < base.v:
		color.v *= 1.0 - _past(aged, 0.45, 1.0) * 0.14
	# The display deepens pigment, with a small relative lift. Dark eyes and
	# ink markings stay dark; no additive white term is applied to every voxel.
	color.s = minf(1.0, color.s * (1.0 + flare * 0.18))
	color.v = minf(1.0, color.v * (1.0 + flare * 0.06))
	if original.a < 0.95:
		color = color.lerp(accent, _past(flare, 0.25, 0.8) * 0.28)
	if flush > 0.001:
		var base_luma: float = base.get_luminance()
		var soft_tissue: bool = original.get_luminance() < base_luma - 0.06 \
			or original.a < 0.98
		# A gill/fin flush must not paint over a blue iridophore stripe.
		var warm_tissue: bool = original.r >= original.b * 0.9
		if warm_tissue:
			var flush_color: Color = accent.lerp(Color8(210, 70, 55), 0.72)
			color = color.lerp(flush_color, clampf(flush, 0.0, 1.0)
				* (0.18 if soft_tissue else 0.06))
	color.a = original.a
	return color
