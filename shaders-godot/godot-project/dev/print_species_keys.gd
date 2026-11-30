extends SceneTree

# Prints SPECIES_LIBRARY keys, one per line, for the portrait roster.


func _initialize() -> void:
	await process_frame
	var cfg: Node = root.get_node("TankConfig")
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY")
	var keys: Array = lib.keys()
	keys.sort()
	for key in keys:
		print(String(key))
	quit(0)
