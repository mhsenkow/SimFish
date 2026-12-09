extends RefCounted

# VISUAL_TRUTH_500 #390 / #391 — photo framing masks and cinema-bar math.

const ROOM_WALL_BASE: Color = Color(0.04, 0.05, 0.06)

const CROP_GUIDE_OFF: String = "off"
const CROP_GUIDE_MODES: Array[String] = [
	CROP_GUIDE_OFF, "4:5", "1:1", "16:9", "2.35:1",
]


static func aspect_for_crop_guide(mode: String) -> float:
	match String(mode):
		"4:5":
			return 4.0 / 5.0
		"1:1":
			return 1.0
		"16:9":
			return 16.0 / 9.0
		"2.35:1":
			return 2.35
		_:
			return 0.0


static func is_cinema_bars_mode(mode: String) -> bool:
	return String(mode) == "2.35:1"


## Letterbox / pillarbox thicknesses (px) for a crop preview on a viewport.
## Keys: top, bottom, left, right, active.
static func crop_mask_bars(viewport: Vector2, target_aspect: float) -> Dictionary:
	var out := {
		"top": 0.0,
		"bottom": 0.0,
		"left": 0.0,
		"right": 0.0,
		"active": false,
	}
	if target_aspect <= 0.01 or viewport.x < 1.0 or viewport.y < 1.0:
		return out
	var vp_aspect: float = viewport.x / viewport.y
	if vp_aspect > target_aspect + 0.001:
		var vis_w: float = viewport.y * target_aspect
		var bar_w: float = (viewport.x - vis_w) * 0.5
		if bar_w >= 2.0:
			out["left"] = bar_w
			out["right"] = bar_w
			out["active"] = true
	elif vp_aspect < target_aspect - 0.001:
		var vis_h: float = viewport.x / target_aspect
		var bar_h: float = (viewport.y - vis_h) * 0.5
		if bar_h >= 2.0:
			out["top"] = bar_h
			out["bottom"] = bar_h
			out["active"] = true
	return out


## Room-wall gutter tint (#393) — matches main._integer_letterbox_color / smoke_display_modes.
static func gutter_color(base_wall: Color, look_id: String = "pixel") -> Color:
	var wall: Color = base_wall
	wall = wall.darkened(0.48)
	var luma: float = wall.r * 0.299 + wall.g * 0.587 + wall.b * 0.114
	wall = wall.lerp(Color(luma, luma, luma), 0.52)
	if look_id != "pixel":
		wall = wall.lerp(Color(0.07, 0.07, 0.09), 0.18)
	return wall