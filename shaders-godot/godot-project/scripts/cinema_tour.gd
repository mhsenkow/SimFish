extends RefCounted

# Idle cinema shots. A push, a hold, a follow, a wide. Each one lasts
# between eight and fourteen seconds. Night stretches them and sits closer.


const SHOTS: Array[String] = ["push", "hold", "follow", "wide"]


static func shot_name(index: int) -> String:
	return SHOTS[posmod(index, SHOTS.size())]


static func shot_seconds(index: int, night: bool) -> float:
	var span: float = 8.0 + float(posmod(index * 3, 7))
	var seconds: float = clampf(span, 8.0, 14.0)
	return seconds * (1.35 if night else 1.0)


static func letterbox_alpha(elapsed: float, fade_s: float = 1.0) -> float:
	return clampf(elapsed / maxf(fade_s, 0.05), 0.0, 1.0)


static func rack_focus(elapsed: float, shot_s: float) -> float:
	var u: float = elapsed / maxf(shot_s, 0.1)
	var t: float = clampf((u - 0.32) / 0.22, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func shot_for_event(kind: String) -> int:
	if kind == "birth" or kind == "feed" or kind == "courtship":
		return 2
	return -1
