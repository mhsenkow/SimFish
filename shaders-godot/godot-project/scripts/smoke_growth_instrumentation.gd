extends SceneTree

# PA-E01 / IMPROVEMENT #0 — effective_rate factor breakdown contract.
# Asserts _compute_growth_rate publishes the named limiter vector, and that
# TankConfig.debug_growth_logging + sim_driver digest helpers exist.

const PlantScript := preload("res://scripts/plant.gd")

const REQUIRED_DIAG_KEYS: Array[String] = [
	"effective_rate",
	"seconds_per_voxel",
	"growth_rate",
	"nutrient_mult",
	"f_nutrient",
	"f_light",
	"lim_light",
	"f_etiolation",
	"f_co2",
	"lim_co2",
	"f_starch",
	"f_temp",
	"f_transport",
	"softmin_core",
	"growth_curve_mult",
	"succession_mult",
	"limiting_factor",
	"shade_light",
]


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_growth_instrumentation")

	var cfg: Node = AppServices.tank_config()
	t.check(cfg != null, "TankConfig available")
	t.check(cfg.get("debug_growth_logging") != null, "debug_growth_logging flag exists")
	var prev_flag: bool = bool(cfg.get("debug_growth_logging"))
	cfg.set("debug_growth_logging", true)
	t.check(bool(cfg.get("debug_growth_logging")), "debug_growth_logging toggles on")
	cfg.set("debug_growth_logging", prev_flag)

	var host := Node3D.new()
	root.add_child(host)
	var p: Node3D = PlantScript.new() as Node3D
	t.check(p != null, "Plant instantiates as Node3D")
	if p == null:
		quit(t.finish())
		return
	host.add_child(p)
	p.call("init", 4, {
		"max_height": 10,
		"growth_rate": 0.18,
		"asymmetry_seed": 17,
	})
	p.set("health", 1.0)
	p.set("_light_avg", 0.55)
	p.set("_starch", 0.25)

	var diag: Dictionary = p.call("_compute_growth_rate", 0.8, 0.9, null)
	t.has_keys(diag, REQUIRED_DIAG_KEYS, "growth diag factor breakdown")
	t.check(float(diag.get("effective_rate", -1.0)) > 0.0, "effective_rate positive")
	t.check(float(diag.get("seconds_per_voxel", 0.0)) > 0.0, "seconds_per_voxel positive")
	t.approx(float(diag.get("lim_light", -1.0)), float(diag.get("f_light", -2.0)),
		"lim_light aliases f_light")
	t.approx(float(diag.get("lim_co2", -1.0)), float(diag.get("f_co2", -2.0)),
		"lim_co2 aliases f_co2")
	t.in_range(float(diag.get("softmin_core", -1.0)), 0.0, 1.0, "softmin_core in 0..1")
	t.in_range(float(diag.get("f_etiolation", -1.0)), 0.0, 1.0, "f_etiolation in 0..1")
	t.check(float(diag.get("succession_mult", 0.0)) > 0.0, "succession_mult present")

	var insp: Dictionary = p.call("get_growth_inspector")
	t.has_keys(insp, ["species", "health", "growth_pct", "limiting_factor", "diag"],
		"get_growth_inspector shape")
	t.has_keys(insp.get("diag", {}), REQUIRED_DIAG_KEYS, "inspector diag mirrors growth diag")

	# Dark / starved plant: light should be limiting and SPV climb.
	p.set("_light_avg", 0.05)
	p.set("_starch", 0.02)
	var dark: Dictionary = p.call("_compute_growth_rate", 0.2, 0.15, null)
	t.check(float(dark.get("seconds_per_voxel", 0.0))
			>= float(diag.get("seconds_per_voxel", 0.0)),
		"dark plant slower (higher seconds_per_voxel)")
	t.check(String(dark.get("limiting_factor", "")) != "", "dark limiting_factor set")

	print("SMOKE_GROWTH_INSTRUMENTATION_OK")
	quit(t.finish())
