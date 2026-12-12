extends SceneTree

# Headless integration smoke for pond mode + top-down dance/motion plumbing.


func _initialize() -> void:
	await process_frame
	var failed: Array[String] = []

	TestSupport.check(failed, TopdownMotion.effective_move("fountain", true) == "radial_bloom",
		"effective_move: fountain -> radial_bloom")
	TestSupport.check(failed, TopdownMotion.effective_move("curtain", true) == "planar_ring",
		"effective_move: curtain -> planar_ring")
	var oh_move: String = TopdownMotion.pick_move_overhead("drop", 0.9, "trance", 0)
	TestSupport.check(failed, oh_move not in ["fountain", "curtain", "cascade"],
		"pick_move_overhead drop should avoid vertical (%s)" % oh_move)
	TestSupport.check(failed, TopdownMotion.formation_slot_count(40) >= 24,
		"formation_slot_count should scale up for 40 fish")
	var calm: float = TopdownMotion.surface_calm_factor(0.05, true)
	TestSupport.check(failed, calm >= 0.5, "surface_calm_factor should settle high at night/rest")
	var flash: float = TopdownMotion.shadow_flash_strength(0.8, 0.7)
	TestSupport.check(failed, flash >= 0.5, "shadow_flash_strength should spike on sync turn")
	var leg_drop: String = TopdownMotion.pick_move_overhead("drop", 0.9, "trance", 2)
	TestSupport.check(failed, TopdownMotion.move_legibility(leg_drop) >= 0.85,
		"pick_move_overhead drop should prefer legible moves (%s)" % leg_drop)
	TestSupport.check(failed, TopdownMotion.lerp_formation_offset("circle", "star", 0, 8, 5.0, 4.0, 3.0, 0.5, 12).length_squared() >= 0.01,
		"lerp_formation_offset should blend formations")
	TestSupport.check(failed, TopdownMotion.startle_radial_dir(Vector3(2, 1, 0), Vector3.ZERO, Vector3.FORWARD).x >= 0.5,
		"startle_radial_dir should point away from origin")
	TestSupport.check(failed, TopdownMotion.caustic_beat_pulse(true, 0.8, 0.6) >= 0.4,
		"caustic_beat_pulse downbeat too weak")
	TestSupport.check(failed, TopdownMotion.conduct_from_stroke([Vector3(0, 0, 0), Vector3(3, 0, 0), Vector3(3, 0, 3)]).move != "",
		"conduct_from_stroke should infer move")
	TestSupport.check(failed, TopdownMotion.plan_path_signature("anguilliform", "meander").wander_amp >= 1.2,
		"anguilliform should weave more in plan view")
	TestSupport.check(failed, TopdownMotion.density_wave_sep_push(1.0, 1.0, 0.8) > 0.0,
		"density_wave_sep_push at front should push")
	TestSupport.check(failed, TopdownMotion.symmetry_snap_xz(Vector3(1.1, 0.0, 0.2)).length_squared() >= 0.5,
		"symmetry_snap_xz should preserve radius")
	TestSupport.check(failed, TopdownMotion.visual_eq_radius_mult("treble") > TopdownMotion.visual_eq_radius_mult("bass"),
		"visual_eq treble should expand vs bass")
	var spill: TopdownMotion.ColorSpill = TopdownMotion.aggregate_color_spill([Color.RED, Color.BLUE])
	TestSupport.check(failed, spill.gain >= 0.01, "aggregate_color_spill should return gain")
	var morph0: float = TopdownMotion.formation_morph_blend(8, 0.0, 0.0)
	TestSupport.check(failed, morph0 <= 0.08, "formation_morph_blend should start near zero at phrase open")
	var morph1: float = TopdownMotion.formation_morph_blend(0, 0.0, 1.0)
	TestSupport.check(failed, morph1 >= 0.999, "formation_morph_blend should reach 1 at phrase close")

	var side_move: String = MusicChoreography.pick_move("drop", 0.8, "trance", 3, false)
	TestSupport.check(failed, side_move == "fountain",
		"side pick_move drop expected fountain got %s" % side_move)
	var pond_move: String = MusicChoreography.pick_move("drop", 0.8, "trance", 3, true)
	TestSupport.check(failed, pond_move != "fountain", "overhead pick_move drop should not pick fountain")
	var pond_form: String = MusicChoreography.pick_formation(
		"chorus", "pop", "mandala", 1, true, 0.7)
	TestSupport.check(failed, pond_form in ["heart", "star", "ring", "circle", "v", "mirror"],
		"overhead formation unexpected: %s" % pond_form)

	for move in ["mandala", "radial_bloom", "planar_ring", "pinwheel", "spiral"]:
		var p: Vector3 = MusicChoreography.dance_target(
			move, 7, 0.25, 0.5, "drop", 0.6, "star", true, false,
			8.0, 4.0, 0.5, 6.5, 3.5, 0.7, 0.4, 0.5, 0.0, 0.0, {}, 0.0, 1.0, 0, 4, 24, true)
		TestSupport.check(failed, p.is_finite() and absf(p.x) <= 20.0 and absf(p.z) <= 20.0,
			"dance_target %s bad pos %s" % [move, p])

	var mc := get_root().get_node_or_null("MusicContext")
	if TestSupport.check(failed, mc != null, "MusicContext autoload missing"):
		TopdownMotion.pond_active = true
		mc._last_phrase_state = ""
		mc._ctx["active"] = true
		mc._ctx["confidence"] = 0.9
		mc._ctx["phrase_state"] = "drop"
		mc._ctx["energy"] = 0.85
		mc._ctx["genre"] = "trance"
		mc._ctx["valence"] = 0.6
		mc._update_phrase_choreography()
		var drop_move: String = String(mc.get_context().get("move", ""))
		TestSupport.check(failed, drop_move not in ["fountain", "curtain"],
			"MusicContext overhead drop move vertical: %s" % drop_move)
		TopdownMotion.pond_active = false

	var world_script: Script = load("res://scripts/world.gd")
	var w: Node3D = world_script.new() as Node3D
	w.name = "SmokePondWorld"
	root.add_child(w)
	await process_frame
	await process_frame
	var sim: Node = w.get_node_or_null("SimDriver")
	if TestSupport.check(failed, sim != null, "SimDriver missing on world"):
		sim.pulse_sync_turn(Vector3(1, 0, 0), Vector3.ZERO)
		TestSupport.check(failed, sim.sync_turn_active(), "pulse_sync_turn should activate wave")
		sim.pulse_startle_bolt(Vector3(1, 3, 1))
		TestSupport.check(failed, sim.startle_bolt_active(), "pulse_startle_bolt should activate radial bolt")
		var bias: Vector3 = sim.sync_turn_heading_for(Vector3(2, 3, 0), 42)
		TestSupport.check(failed, bias.length_squared() >= 1e-4,
			"sync_turn_heading_for should return steering near origin")
	w.queue_free()
	await process_frame

	quit(TestSupport.report("smoke_topdown_pond", failed))
