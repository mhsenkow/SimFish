extends RefCounted

# Driftwood colour sets. World.WOOD_KINDS aliases KINDS.

const KINDS := {
	"pale": {
		"dark": Color8(150, 138, 114),
		"light": Color8(196, 184, 158),
		"pale": Color8(220, 208, 184),
		"bark": Color8(108, 98, 82),
		"knot": Color8(86, 74, 58),
	},
	"red_brown": {
		"dark": Color8(44, 31, 21),
		"light": Color8(93, 65, 40),
		"pale": Color8(214, 186, 150),
		"bark": Color8(36, 24, 16),
		"knot": Color8(28, 18, 12),
	},
	"black": {
		"dark": Color8(28, 24, 22),
		"light": Color8(58, 52, 48),
		"pale": Color8(150, 140, 128),
		"bark": Color8(16, 14, 12),
		"knot": Color8(10, 8, 8),
	},
}


static func palette(kind_id: String) -> Dictionary:
	if KINDS.has(kind_id):
		return KINDS[kind_id]
	return KINDS["red_brown"]
