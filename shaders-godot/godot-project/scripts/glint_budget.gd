extends RefCounted
class_name GlintBudget

# VISUAL_TRUTH_500 #352 — one shared sparkle cap for open water, sand, wet-line, fry.

const MAX_GLINTS_PER_FRAME: int = 12

var _used: int = 0


func begin_frame() -> void:
	_used = 0


func try_claim(count: int = 1) -> bool:
	if count < 1:
		return false
	if _used + count > MAX_GLINTS_PER_FRAME:
		return false
	_used += count
	return true


func remaining() -> int:
	return maxi(0, MAX_GLINTS_PER_FRAME - _used)


func used() -> int:
	return _used