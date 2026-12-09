extends SceneTree

# VISUAL_TRUTH_500 #402 — HudLayout stays on-screen and disjoint at desktop sizes.

const DISJOINT: Array[String] = ["TOP_BAR", "RAIL", "BOTTOM_BAR", "LEFT_COLUMN",
	"RIGHT_COLUMN", "BOTTOM_LEFT_STACK", "BOTTOM_CENTRE"]

const VIEWPORTS: Array[Vector2] = [
	Vector2(1024, 640),
	Vector2(1366, 768),
	Vector2(1920, 1080),
	Vector2(3440, 1440),
]


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_hud_resize")
	t.equals(VIEWPORTS.size(), 4, "checks four canonical resize breakpoints")
	for vp in VIEWPORTS:
		var rail_left: float = vp.x - 64.0
		var probe: Dictionary = HudLayout.regions(vp, Vector4.ZERO, "right", 52.0, 56.0, rail_left)
		var excl: bool = bool(probe.get(HudLayout.COLUMNS_EXCLUSIVE, false))
		var states: Array = [[false, false], [true, false], [false, true]]
		if not excl:
			states.append([true, true])
		for st in states:
			var lo: bool = st[0]
			var ro: bool = st[1]
			var r: Dictionary = HudLayout.regions(vp, Vector4.ZERO, "right", 52.0, 56.0,
				rail_left, lo, ro)
			var tag: String = "%dx%d L=%s R=%s" % [int(vp.x), int(vp.y), lo, ro]
			for k in HudLayout.REGION_KEYS:
				t.check(r.has(k) and r[k] is Rect2, "%s: region %s present" % [tag, k])
				var rect: Rect2 = r.get(k, Rect2())
				t.check(rect.size.x > 0.0 and rect.size.y > 0.0,
					"%s: %s has area (%s)" % [tag, k, rect])
				t.check(Rect2(Vector2.ZERO, vp).encloses(rect),
					"%s: %s inside the viewport (%s)" % [tag, k, rect])
			var live: Array[String] = []
			for k in DISJOINT:
				if (k == "LEFT_COLUMN" and not lo) or (k == "RIGHT_COLUMN" and not ro):
					continue
				live.append(k)
			for i in live.size():
				for j in range(i + 1, live.size()):
					var a: Rect2 = r[live[i]]
					var b: Rect2 = r[live[j]]
					t.check(not a.intersects(b),
						"%s: %s %s overlaps %s %s" % [tag, live[i], a, live[j], b])
			var avail: Rect2 = r[HudLayout.AVAILABLE_CENTER]
			t.check(avail.size.x > 0.0 and avail.size.y > 0.0,
				"%s: available centre has area (%s)" % [tag, avail])
			t.check(Rect2(Vector2.ZERO, vp).encloses(avail),
				"%s: available centre on-screen" % tag)
	quit(t.finish())