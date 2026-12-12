class_name AppServices
extends RefCounted

# Centralized, cached typed accessors for the 11 project autoloads.
# Replaces scattered `get_node_or_null("/root/...")` lookups and duplicate
# `_tank_config()` / `_cfg()` helpers across production scripts.

static var _cache: Dictionary = {}


static func _autoload(node_name: StringName) -> Node:
	var cached: Variant = _cache.get(node_name, null)
	if cached != null and is_instance_valid(cached):
		return cached as Node
	var ml: MainLoop = Engine.get_main_loop()
	if not (ml is SceneTree):
		return null
	var root: Window = (ml as SceneTree).root
	if root == null:
		return null
	var n: Node = root.get_node_or_null(NodePath(String(node_name)))
	if n != null:
		_cache[node_name] = n
	return n


static func reset_cache() -> void:
	_cache.clear()


static func app_log() -> Node:
	return _autoload(&"AppLog")


static func localization() -> Node:
	return _autoload(&"Localization")


static func tank_saves() -> Node:
	return _autoload(&"TankSaves")


static func tank_config() -> Node:
	return _autoload(&"TankConfig")


static func species_library() -> Node:
	return _autoload(&"SpeciesLibrary")


static func steam_service() -> Node:
	return _autoload(&"SteamService")


static func ai_director() -> Node:
	return _autoload(&"AIDirector")


static func guardian_llm() -> Node:
	return _autoload(&"GuardianLlm")


static func music_context() -> Node:
	return _autoload(&"MusicContext")


static func ui_ticker() -> Node:
	return _autoload(&"UiTicker")


static func gamepad_input() -> Node:
	return _autoload(&"GamepadInput")
