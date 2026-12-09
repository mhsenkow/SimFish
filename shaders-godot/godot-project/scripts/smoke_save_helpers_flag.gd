extends SceneTree

# Regression: bool(null) throws in Godot 4.6; SaveHelpers._flag must not.

func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_save_helpers_flag")
	t.equals(SaveHelpers._flag(null, false), false, "null -> fallback false")
	t.equals(SaveHelpers._flag(null, true), true, "null -> fallback true")
	t.equals(SaveHelpers._flag(true, false), true, "bool passthrough")
	t.equals(SaveHelpers._flag(0, true), false, "zero int")
	t.equals(SaveHelpers._flag(1, false), true, "nonzero int")
	quit(t.finish())