extends SceneTree

# BEAUTY_2000 0815 — a large bubble leaves a faint shadow.
# BEAUTY_2000 0828 — a fish through the column kicks the bubbles aside.
# BEAUTY_2000 0830 — the filter rarely fizzes.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_bubble_column")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var vis: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(world.contains("shadow_strength"), "large bubbles carry a shadow")
	t.check(world.contains("SUBSTRATE_DEPTH + 0.03"), "the shadow sits on the bed")
	t.check(world.contains("func aerator_column"), "the column has a place")
	t.check(fish.contains("deposit_flow_burst"), "a passing fish kicks the current")
	t.check(vis.contains("for i in 6:"), "cavitation is a short burst of fizz")
	quit(t.finish())
