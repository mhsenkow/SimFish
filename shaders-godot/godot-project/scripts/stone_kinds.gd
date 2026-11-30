extends RefCounted

# Stone kinds for hardscape. World.STONE_KINDS aliases KINDS so the table
# sits beside the stone colours without pulling world.gd into a headless smoke.

const KINDS := {
	"grey_ridge": {
		"ramp": [Color8(72, 84, 98), Color8(108, 118, 132), Color8(214, 220, 228), Color8(46, 54, 66)],
		"vein": "white",
		"shape": "ridge",
	},
	"dragon": {
		"ramp": [Color8(148, 96, 52), Color8(112, 68, 36), Color8(28, 16, 12), Color8(176, 118, 64)],
		"vein": "pit",
		"shape": "pitted",
	},
	"river": {
		"ramp": [Color8(132, 122, 112), Color8(156, 146, 134), Color8(108, 100, 92), Color8(174, 162, 148)],
		"vein": "none",
		"shape": "round",
	},
	"slate": {
		"ramp": [Color8(34, 36, 40), Color8(62, 64, 70), Color8(186, 182, 174), Color8(24, 26, 30)],
		"vein": "edge",
		"shape": "flat",
	},
	"lava": {
		"ramp": [Color8(48, 18, 16), Color8(132, 40, 26), Color8(16, 10, 10), Color8(168, 52, 30)],
		"vein": "pore",
		"shape": "porous",
	},
	"sandstone": {
		"ramp": [Color8(196, 158, 102), Color8(158, 118, 72), Color8(214, 184, 128), Color8(124, 88, 52)],
		"vein": "band",
		"shape": "banded",
	},
}


static func apply_shape(kind_id: String, size: Vector3) -> Vector3:
	var kind: Dictionary = KINDS.get(kind_id, {})
	match String(kind.get("shape", "ridge")):
		"ridge":
			return Vector3(size.x * 0.72, size.y * 1.35, size.z * 0.72)
		"pitted":
			return Vector3(size.x * 1.05, size.y * 0.88, size.z * 1.05)
		"round":
			var avg: float = (size.x + size.y + size.z) / 3.0
			return Vector3(avg, avg * 0.92, avg)
		"flat":
			return Vector3(size.x * 1.28, size.y * 0.38, size.z * 1.22)
		"porous":
			return Vector3(size.x * 0.86, size.y * 1.08, size.z * 0.9)
		"banded":
			return Vector3(size.x * 1.16, size.y * 0.58, size.z * 1.12)
		_:
			return size
