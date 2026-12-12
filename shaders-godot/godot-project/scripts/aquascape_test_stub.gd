# Aquascape world stand-in for the aquascape smokes.
#
# Deliberately NOT named smoke_* : run_smokes.sh and smoke_runner.gd glob
# scripts/smoke_*.gd and execute every match. This is a helper, not a smoke —
# it has no SceneTree MainLoop, so being executed booted the whole game and
# hung the run forever. That is what used to stall the aggregate runner.

extends Node3D
# Minimal tank stub for headless aquascape smoke tests (no sim/fish spawn).

var WATER_HEIGHT: float = 6.5
var SUBSTRATE_DEPTH: float = 1.6
var TANK_HALF_W: float = 4.0
var TANK_HALF_D: float = 2.0


func is_inside_tank(x: float, z: float, margin: float = 0.0, _world_y: float = NAN) -> bool:
	return absf(x) <= TANK_HALF_W - margin and absf(z) <= TANK_HALF_D - margin


func is_inside_tank_volume(x: float, y: float, z: float, margin: float) -> bool:
	if y < 0.0 or y > WATER_HEIGHT + margin:
		return false
	return is_inside_tank(x, z, margin, y)


func column_surface_y(_x: float, _z: float) -> float:
	return SUBSTRATE_DEPTH
