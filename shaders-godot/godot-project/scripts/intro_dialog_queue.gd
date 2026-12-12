# Scene-owned FIFO for first-run dialogs. Factories create UI only when it
# becomes active, so hidden prompts cannot steal focus or intercept clicks.
extends Node

var blocked: Callable
var _pending: Array[Dictionary] = []
var _keys: Dictionary = {}
var _active: Control = null
var _active_key: String = ""
# After a null factory, skip one process tick so we do not hot-loop while
# still keeping the key reserved for a later retry (consent llm not ready).
var _null_retry_gap: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func enqueue(key: String, factory: Callable) -> void:
	if _keys.has(key):
		return
	_keys[key] = true
	_pending.append({"key": key, "factory": factory})


func has_active() -> bool:
	# Keep input blocked until the queued-free dialog actually leaves the tree.
	return is_instance_valid(_active) or _active_key != ""


func _process(_dt: float) -> void:
	if is_instance_valid(_active):
		return
	if _active_key != "":
		_keys.erase(_active_key)
		_active_key = ""
		# Never open the next dialog during the dismissal event/frame.
		return
	if _null_retry_gap:
		_null_retry_gap = false
		return
	if _pending.is_empty() or (blocked.is_valid() and bool(blocked.call())):
		return
	var entry: Dictionary = _pending.pop_front()
	var factory: Callable = entry["factory"]
	_active_key = entry["key"]
	_active = null
	if not factory.is_valid():
		# Broken factory: burn the key so the queue cannot stall forever.
		_keys.erase(_active_key)
		_active_key = ""
		return
	_active = factory.call() as Control
	# Transient null (e.g. guardian_llm not ready yet): do NOT burn `_keys`.
	# Re-queue and clear `_active_key` so has_active() is not sticky while we wait.
	# Permanent skips must gate before enqueue — returning null means "retry".
	if not is_instance_valid(_active):
		_pending.push_front(entry)
		_active_key = ""
		_null_retry_gap = true
		return
