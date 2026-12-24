extends RefCounted
class_name FishMorphs

# Per-individual colour morphs.
#
# WHY A SECOND PALETTE. mixed_morphs existed but rolled from one hardcoded
# REEF palette baked into fish.gd - clownfish orange, blue tang, anthias
# pink. Fine for a reef cube, wrong for anything else, and unreachable from
# a genome. Meanwhile guppies - the single most colour-variable fish anyone
# keeps - had ONE fixed body colour, so a tank of thirty of them rendered
# thirty identical charcoal fish with identical red tails.
#
# Palettes are named so a genome can pick one: "reef" keeps the old
# behaviour exactly, "guppy" is the fancy-guppy spread.

# Each entry is [base, accent]. Accent doubles as marking + tail colour.
const REEF: Array = [
	[Color8(245, 110, 30), Color8(255, 255, 255), 3],
	[Color8(255, 196, 24), Color8(150, 36, 18), 3],
	[Color8(28, 86, 230), Color8(255, 214, 20), 1],
	[Color8(24, 150, 220), Color8(255, 196, 32), 0],
	[Color8(230, 48, 120), Color8(255, 210, 40), 3],
	[Color8(120, 40, 200), Color8(255, 200, 32), 4],
	[Color8(40, 120, 240), Color8(255, 196, 28), 3],
	[Color8(220, 40, 36), Color8(255, 160, 28), 2],
	[Color8(16, 130, 90), Color8(255, 186, 24), 1],
]

# Fancy guppies, read off photographs of a real mixed colony. The point of
# this list is its RANGE: a real guppy tank is orange next to black next to
# drab olive next to snakeskin, all at once, and the drab ones matter as
# much as the bright ones - they are what make the bright ones read as
# bright. Weighted toward muted bodies with one hot fin, which is what a
# mixed colony actually looks like once it has bred a few generations.
# Third value is pattern_type: solid, mosaic, snakeskin, half-black, grass, delta.
const GUPPY: Array = [
	[Color8(72, 68, 54), Color8(255, 140, 40), 0],
	[Color8(38, 36, 42), Color8(235, 225, 200), 7],
	[Color8(190, 160, 110), Color8(62, 52, 40), 6],
	[Color8(150, 150, 135), Color8(192, 192, 176), 0],
	[Color8(78, 70, 148), Color8(150, 190, 235), 2],
	[Color8(198, 62, 44), Color8(255, 198, 118), 0],
	[Color8(232, 226, 202), Color8(255, 168, 88), 0],
	[Color8(50, 48, 52), Color8(250, 214, 70), 4],
	[Color8(108, 120, 70), Color8(228, 148, 58), 1],
	[Color8(120, 112, 96), Color8(214, 96, 64), 5],
]


# Endler's livebearer males (Poecilia wingei). Smaller and far hotter than
# a fancy guppy: a metallic body carrying orange, jet black and neon green
# patches at once. Every entry pairs a hot body with a contrasting accent;
# the females are drab regardless (dimorphism + female_color).
# base, accent, pattern, the third neon (orange, black, or green).
const ENDLER: Array = [
	[Color8(255, 118, 36), Color8(24, 22, 26), 3, Color8(40, 200, 70)],
	[Color8(96, 214, 96), Color8(255, 132, 40), 2, Color8(16, 16, 18)],
	[Color8(40, 38, 44), Color8(255, 150, 50), 1, Color8(48, 210, 80)],
	[Color8(70, 170, 225), Color8(255, 110, 40), 7, Color8(20, 20, 22)],
	[Color8(255, 196, 64), Color8(40, 36, 40), 0, Color8(36, 190, 64)],
	[Color8(226, 70, 56), Color8(110, 230, 120), 4, Color8(18, 16, 18)],
]


const MOLLY: Array = [
	[Color8(14, 12, 16), Color8(28, 26, 32)],
	[Color8(244, 198, 64), Color8(120, 64, 20)],
	[Color8(246, 246, 242), Color8(36, 34, 38)],
	[Color8(132, 142, 152), Color8(58, 64, 72)],
	[Color8(18, 32, 78), Color8(10, 14, 28)],
]


const PLATY: Array = [
	[Color8(220, 72, 32), Color8(14, 12, 14)],
	[Color8(240, 200, 40), Color8(200, 60, 40)],
	[Color8(30, 30, 34), Color8(220, 60, 50)],
	[Color8(210, 80, 120), Color8(255, 210, 180)],
	[Color8(60, 120, 180), Color8(230, 230, 220)],
	[Color8(220, 80, 40), Color8(12, 12, 14), 0],
	[Color8(230, 170, 50), Color8(16, 14, 16), 9],
]


const BETTA: Array = [
	[Color8(30, 70, 200), Color8(48, 100, 230), 0],
	[Color8(30, 70, 200), Color8(200, 40, 48), 4],
	[Color8(236, 236, 242), Color8(28, 48, 160), 3],
	[Color8(180, 40, 48), Color8(28, 40, 130), 7],
]


const DISCUS: Array = [
	[Color8(140, 90, 50), Color8(80, 70, 40), 3],
	[Color8(40, 150, 160), Color8(20, 80, 120), 6],
	[Color8(186, 28, 40), Color8(120, 18, 28), 0],
	[Color8(160, 70, 50), Color8(40, 140, 130), 6],
]


const ANGEL: Array = [
	[Color8(230, 230, 235), Color8(20, 20, 28), 3],
	[Color8(200, 200, 205), Color8(30, 30, 40), 7],
	[Color8(240, 140, 40), Color8(245, 245, 245), 7],
	[Color8(20, 20, 24), Color8(180, 180, 190), 6],
]


static func palette(name: String) -> Array:
	match name:
		"guppy":
			return GUPPY
		"endler":
			return ENDLER
		"molly":
			return MOLLY
		"platy":
			return PLATY
		"betta":
			return BETTA
		"discus":
			return DISCUS
		"angelfish":
			return ANGEL
		_:
			return REEF


# Roll one morph index. `roll` is 0..1 so the caller keeps ownership of its
# RNG (fish.gd seeds a per-individual genetics stream). Index is returned
# separately because the reef path special-cases entry 0 (clownfish bars).
static func index_for(name: String, roll: float) -> int:
	var p: Array = palette(name)
	if p.is_empty():
		return 0
	return clampi(int(clampf(roll, 0.0, 0.99999) * float(p.size())),
		0, p.size() - 1)


static func entry(name: String, idx: int) -> Array:
	var p: Array = palette(name)
	if p.is_empty():
		return [Color.WHITE, Color.WHITE]
	return p[clampi(idx, 0, p.size() - 1)]


static func pick(name: String, roll: float) -> Array:
	return entry(name, index_for(name, roll))


# Tail colour for a colour-only morph: a vivid relative of the accent.
#
# Near-black has a hue only by rounding, so forcing it vivid turned the
# platy's and molly's black accents into hot violet fans. A black accent takes
# the body's hue instead, and a black or white fish keeps the accent as it is.
static func tail_flash(base: Color, accent: Color, hue_shift: float) -> Color:
	var source: Color = accent
	if accent.v < 0.30:
		if base.v < 0.30 or base.s < 0.20:
			return accent
		source = base
	return Color.from_hsv(fposmod(source.h + hue_shift, 1.0),
		maxf(source.s, 0.78), maxf(source.v, 0.88))


# Does this palette also restyle the BODY, or only its colours?
#
# The reef path rerolls body plan too - depth, elongation, size potential -
# because a reef morph is meant to read as a different species. A guppy
# morph is the same fish in a different colour: rerolling its skeleton
# would turn half a guppy colony into disc-shaped tangs.
static func restyles_body(name: String) -> bool:
	return name != "guppy" and name != "endler" and name != "molly" and name != "platy" \
		and name != "betta" and name != "discus" and name != "angelfish"
