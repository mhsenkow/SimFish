extends SceneTree

# QA-027 — Consolidated static source-contract suite (57 checks batched).
# Reduces redundant Godot process boots while preserving every static assertion
# under TestSupport.Suite.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_static_world_misc_contracts")
	_check_acrylic_lid(t)
	_check_brush_foot(t)
	_check_bubble_column(t)
	_check_chunky_hibit(t)
	_check_cut_merge(t)
	_check_display_glass(t)
	_check_dust_lod(t)
	_check_feed_jet(t)
	_check_feed_pulse(t)
	_check_follow_frame(t)
	_check_frosted_glass(t)
	_check_glass_lean(t)
	_check_glass_pests(t)
	_check_glow_room(t)
	_check_handheld_ghost(t)
	_check_hardscape_age(t)
	_check_health_nature(t)
	_check_help_notes(t)
	_check_litter_rain(t)
	_check_living_preview(t)
	_check_mobile_lite(t)
	_check_motion_audit(t)
	_check_opening(t)
	_check_pigment_behind(t)
	_check_pigment_bubbles(t)
	_check_pigment_cuts(t)
	_check_pigment_dart(t)
	_check_pigment_debug(t)
	_check_pigment_display(t)
	_check_pigment_dust(t)
	_check_pigment_filter(t)
	_check_pigment_glow(t)
	_check_pigment_settle(t)
	_check_pigment_sick(t)
	_check_pigment_split(t)
	_check_pigment_stir(t)
	_check_pigment_unsaved(t)
	_check_pigment_vorticity(t)
	_check_pixel_defaults(t)
	_check_pixel_motion(t)
	_check_pixel_styles(t)
	_check_ramp_snap(t)
	_check_recognition(t)
	_check_room_fill(t)
	_check_scroll_fade(t)
	_check_seasons(t)
	_check_shy_season(t)
	_check_sick_stars(t)
	_check_stack_narrow(t)
	_check_still_eddy(t)
	_check_tank_age(t)
	_check_tank_moments(t)
	_check_touch_answer(t)
	_check_touch_names(t)
	_check_touch_weight(t)
	_check_weather(t)
	_check_wet_pigment(t)
	quit(t.finish())


# From smoke_acrylic_lid.gd
func _check_acrylic_lid(t: TestSupport.Suite) -> void:
	var glass: String = FileAccess.get_file_as_string("res://shaders/glass.gdshader")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(cfg.contains("var acrylic_tank: bool = false"), "acrylic stays off until asked")
	t.check(glass.contains("pane += NORMAL"), "an acrylic pane bows")
	t.check(glass.contains("vec3(0.62, 0.4, 0.18)"), "acrylic edges are warm")
	t.check(glass.contains("world_pos.y > water_surface_y"), "beads sit above the waterline")
	t.check(world.contains("condensation\", 0.48"), "a lid asks the glass to bead")

# From smoke_brush_foot.gd
func _check_brush_foot(t: TestSupport.Suite) -> void:
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	var lib: String = FileAccess.get_file_as_string("res://scripts/library_panel.gd")
	t.check(aqua.contains("func _tool_shows_footprint"), "tools can show a footprint")
	t.check(aqua.contains("Vector3(span, 0.16, span)"), "the mark lies flat on the bed")
	t.check(aqua.contains("brush_radius * 2 + 1"), "the mark matches the brush")
	t.check(lib.contains("func _plant_form_mark"), "a plant card has a growth form")
	t.check(lib.contains("otype == \"plant\""), "only plants get that mark")

# From smoke_bubble_column.gd
func _check_bubble_column(t: TestSupport.Suite) -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var vis: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(world.contains("shadow_strength"), "large bubbles carry a shadow")
	t.check(world.contains("SUBSTRATE_DEPTH + 0.03"), "the shadow sits on the bed")
	t.check(world.contains("func aerator_column"), "the column has a place")
	t.check(fish.contains("deposit_flow_burst"), "a passing fish kicks the current")
	t.check(vis.contains("for i in 6:"), "cavitation is a short burst of fizz")

# From smoke_chunky_hibit.gd
func _check_chunky_hibit(t: TestSupport.Suite) -> void:
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("192") and panel.contains("chunky_16"), "chunky is 192 by 108")
	t.check(panel.contains("palette_limit = 16"), "chunky keeps sixteen colours")
	t.check(panel.contains("outline_strength = 0.5"), "chunky uses a stronger line")
	t.check(panel.contains("dither_strength = 0.4"), "chunky uses a quieter dither")
	t.check(panel.contains("640") and panel.contains("hibit"), "hi-bit is 640 by 360")
	t.check(panel.contains("palette_limit = 48"), "hi-bit keeps the full palette")
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("outline_exterior"), "an outline can stay on the outside of a fish")

# From smoke_cut_merge.gd
func _check_cut_merge(t: TestSupport.Suite) -> void:
	var bubbles: String = FileAccess.get_file_as_string("res://shaders/flow_bubbles.gdshader")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var plant: String = FileAccess.get_file_as_string("res://scripts/plant.gd")
	t.check(bubbles.contains("can_merge"), "a bubble can grow into one larger")
	t.check(bubbles.contains("CUSTOM.z = 1.0"), "the merge happens once")
	t.check(world.contains("func spawn_cut_stem_stream"), "a cut stem can stream")
	t.check(world.contains("tween_interval(60.0)"), "the stream lasts a minute")
	t.check(plant.contains("_emit_cut_stem_stream"), "trimming starts the stream")

# From smoke_display_glass.gd
func _check_display_glass(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/display_finish.gdshader")
	t.check(src.contains("mask * 1.9"), "the grille keeps the picture bright")
	t.check(src.contains("slot"), "a slot mask is on the glass")
	t.check(src.contains("crt_curve"), "the glass can curve")
	t.check(src.contains("phosphor_bloom"), "bright pixels bloom sideways")
	t.check(src.contains("bezel"), "a bezel can frame the picture")
	t.check(src.contains("display_mode > 1.5"), "e-ink is four greys")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("mode >= 3.0"), "the glass stays clear until you ask")

# From smoke_dust_lod.gd
func _check_dust_lod(t: TestSupport.Suite) -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var plant: String = FileAccess.get_file_as_string("res://scripts/plant.gd")
	var vis: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(world.contains("func _settle_dust_on_leaves"), "a puff can reach the leaves")
	t.check(world.contains("rise_h > 0.3"), "only a big puff settles")
	t.check(plant.contains("func note_dust_settle"), "a leaf can hold the dust")
	t.check(plant.contains("_dust_left = 10.0"), "the dulling lasts about ten seconds")
	t.check(vis.contains("is_position_in_frustum"), "snow off-screen is halved")

# From smoke_feed_jet.gd
func _check_feed_jet(t: TestSupport.Suite) -> void:
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("surface_food"), "food sits on the underside")
	t.check(water.contains("crumb_ring"), "each crumb has a bright ring")
	var fish_src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fish_src.contains("_jet_flutter"), "a fish in the outflow flutters")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("func outflow_point"), "the outflow has a place")

# From smoke_feed_pulse.gd
func _check_feed_pulse(t: TestSupport.Suite) -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("func _pulse_feed_dock"), "the dock can pulse")
	t.check(main.contains("not _feed_dock_was_hungry"), "it pulses on the change, not every refresh")
	t.check(main.contains("_feed_dock_was_hungry = hungry"), "hunger is remembered so it does not nag")
	t.check(main.contains("reduced_motion_enabled()"), "reduced motion skips the pulse")

# From smoke_follow_frame.gd
func _check_follow_frame(t: TestSupport.Suite) -> void:
	var ahead: Vector3 = CameraController.lead_room_aim(Vector3.ZERO, Vector3.RIGHT, 0.8)
	t.check(ahead.x > 0.4, "the frame leaves room in front of the heading")
	var centre: Vector3 = CameraController.school_centroid(Vector3.ZERO, [
		Vector3(1.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0),
	])
	t.approx(centre.x, 0.5, "a nearby schoolmate pulls the aim, a far one does not")
	t.approx(CameraController.reticle_alpha(0.4), 0.55, "the bracket is visible at first")
	t.check(CameraController.reticle_alpha(3.2) < 0.05, "the bracket fades after two seconds")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("_follow_handoff_s"), "changing fish glides")
	t.check(src.contains("_follow_hold_aim"), "a hiding fish leaves the camera at the entrance")
	t.check(src.contains("_follow_slide_sign"), "plants slide the camera around instead of covering the fish")

# From smoke_frosted_glass.gd
func _check_frosted_glass(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/glass_panel.gdshader")
	t.check(shader.contains("= 2.2"), "the blur is light enough to keep the tank")
	t.check(shader.contains("0.72"), "the tint is heavy enough to read text")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("solid_glass"), "the lowest tier drops the blur")
	t.check(main.contains("_portal_glass_bg.material = null"), "that tier uses a solid panel")

# From smoke_glass_lean.gd
func _check_glass_lean(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(src.contains("_filter_jet_pos"), "the lean is taken at the outflow")
	var lean: int = src.find("func foliage_flow_vec")
	t.check(lean >= 0 and src.find("sample_flow(probe)", lean) > lean, "plants use the same current the motes ride")
	t.check(src.contains("func _spawn_glass_face_ring"), "a tap draws a ring on the glass")
	t.check(src.contains("func _mirror_off_glass_frame"), "the ring reflects once off the frame")
	t.check(src.contains("_spawn_glass_face_ring(pos, false)"), "the tap starts the glass ring")

# From smoke_glass_pests.gd
func _check_glass_pests(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(src.contains("func _ensure_planaria"), "planaria can appear")
	t.check(src.contains("_mulm_voxels.size() > 70"), "they wait for a lived-in bed")
	t.check(src.contains("func _ensure_scuds"), "scuds can appear")
	t.check(src.contains("func _dart_scuds"), "scuds dart")
	t.check(src.contains("sim.plants.size() > 0"), "scuds stay with the plants")

# From smoke_glow_room.gd
func _check_glow_room(t: TestSupport.Suite) -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var snow: String = FileAccess.get_file_as_string("res://shaders/mote.gdshader")
	var clock: int = world.find("func _build_room_clock")
	var lava: int = world.find("func _build_room_lava_lamp")
	t.check(fish.contains("_biolum_live"), "a glowing fish remembers its light")
	t.check(world.contains("func _push_biolum_motes"), "that light is handed to the snow")
	t.check(snow.contains("biolum_pts"), "a speck near the glow brightens")
	t.check(clock >= 0 and world.find("make_emissive", clock) > clock, "the clock face can bloom")
	t.check(lava >= 0 and world.find("make_emissive", lava) > lava, "the lava wax can bloom")

# From smoke_handheld_ghost.gd
func _check_handheld_ghost(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(shader.contains("uniform float ghost_mix"), "the trail mix defaults off")
	t.check(shader.contains("ghost_mix > 0.001"), "the trail samples only when asked")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("== \"handheld\""), "only the handheld ramp trails")
	t.check(main.contains("0.3 if _ghost_tex"), "the trail keeps thirty percent of the last frame")
	t.check(main.contains("reduced_motion_enabled()"), "reduced motion turns the trail off")

# From smoke_hardscape_age.gd
func _check_hardscape_age(t: TestSupport.Suite) -> void:
	var lib: GDScript = load("res://scripts/hardscape_age.gd") as GDScript
	t.check(lib != null, "hardscape_age.gd loads")
	if lib == null:
		quit(t.finish())
		return
	t.check(lib.biofilm_target(1.0) > 0.5, "new wood carries a biofilm bloom")
	t.check(lib.biofilm_target(20.0) < 0.15, "the bloom clears after the first weeks")
	t.check(lib.tannin_leach(0.5) > 0.9, "new wood leaches tannin")
	t.check(lib.tannin_leach(14.0) < 0.05, "the leach fades after the first days")
	t.check(lib.patina_age_01(30.0) > 0.3 and lib.patina_age_01(30.0) < 0.4,
		"thirty days is a third of the patina span")
	var shader: String = FileAccess.get_file_as_string("res://shaders/substrate_caustic.gdshader")
	t.check(shader.contains("patina_age") and shader.contains("scrub_sparkle"),
		"age and scrub reach the hardscape shader")
	t.check(shader.contains("crevice") and shader.contains("water_surface_y"),
		"moss prefers crevices and the waterline is marked")

# From smoke_health_nature.gd
func _check_health_nature(t: TestSupport.Suite) -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(main.contains("_plant_health_chips"), "the inspector keeps a colour key")
	t.check(main.contains("health_band"), "the current health lights one chip")
	t.check(aqua.contains("\"Nature\""), "nature is a layout")
	t.check(world.contains("\"nature\":"), "nature plants more than one texture")

# From smoke_help_notes.gd
func _check_help_notes(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/onboarding_runtime.gd")
	t.check(src.contains("func _help_icon"), "help marks each control")
	t.check(src.contains("func maybe_show_whats_new"), "a new version can announce itself")
	t.check(src.contains("The shelf follows the hour."), "the note lists three changes")
	t.check(src.contains("A rested pointer names the fish."), "the note has a second change")
	t.check(src.contains("The guide speaks one sentence"), "the note has a third change")
	t.check(src.contains("func show_credits"), "credits can roll")
	t.check(src.contains("IBM Plex"), "the type is credited")

# From smoke_litter_rain.gd
func _check_litter_rain(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(src.contains("func _spawn_leaf_litter"), "fallen leaves can be laid")
	t.check(src.contains("dark_water"), "only dark water gets them")
	t.check(src.contains("_hardscape_age_days() / 40.0"), "older leaves are darker")
	t.check(src.contains("_rain_spark_x"), "a highlight can run in the rain")
	t.check(src.contains("quiet_magic_enabled()"), "the rain sparkle follows quiet magic")

# From smoke_living_preview.gd
func _check_living_preview(t: TestSupport.Suite) -> void:
	var frame := PanelTheme.make_living_preview(Color(1, 0, 0), 1.0, 48.0)
	PanelTheme.retint_living_preview(frame, Color(0, 0.8, 0.4))
	var water := frame.get_child(0) as CanvasItem
	var mat := water.material as ShaderMaterial
	var fish: Color = mat.get_shader_parameter("fish_color")
	t.check(is_equal_approx(fish.g, 0.8), "a setting change retints the preview")
	var look: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(not look.contains("make_living_preview("), "the Look tab has no stand-in tile")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(not main.contains("_light_preview_accent()"), "the Light panel has no stand-in tile")
	t.check(not main.contains("_water_preview_accent()"), "the Water section has no stand-in tile")
	frame.free()

# From smoke_mobile_lite.gd
func _check_mobile_lite(t: TestSupport.Suite) -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var at: int = main.find("tier = maxi(tier, 1)")
	var body: String = main.substr(maxi(0, at - 180), 260)
	t.check(at >= 0, "painterly looks step down on a phone")
	t.check(body.contains("look_id != \"pixel\""), "pixel stays the full look")
	t.check(body.contains("tier = maxi(tier, 1)"), "other looks use the lite pass")
	var look: String = FileAccess.get_file_as_string("res://scripts/render_look.gd")
	t.check(look.contains("pass_shader_lite"), "a lite pass exists")

# From smoke_motion_audit.gd
func _check_motion_audit(t: TestSupport.Suite) -> void:
	var files: Array[String] = [
		"res://scripts/world.gd",
		"res://scripts/tank_menu.gd",
		"res://scripts/toast.gd",
		"res://scripts/panel_theme.gd",
		"res://scripts/main.gd",
		"res://scripts/onboarding_runtime.gd",
	]
	for path in files:
		var src: String = FileAccess.get_file_as_string(path)
		t.check(src.contains("reduced_motion_enabled"), path.get_file() + " checks reduced motion")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(main.contains("modulate.a = 0.42"), "the shutter flash stays under half white")
	t.check(main.contains("avoid_flashes()"), "the shutter can be skipped")
	t.check(world.contains("avoid_flashes()"), "a moment ring can stay soft")

# From smoke_opening.gd
func _check_opening(t: TestSupport.Suite) -> void:
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var menu_src: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(main_src.contains("_opening_plant_target"), "the opening starts on a plant")
	t.check(main_src.contains(", 4.0") or main_src.contains("4.0 if"), "the pull-back lasts about four seconds")
	t.check(main_src.contains("ramp_opening_lights"), "dawn ramps the fixture during the opening")
	t.check(main_src.contains("_skip_opening"), "input skips the opening")
	t.check(main_src.contains("reduced_motion_enabled()"), "reduced motion is consulted")
	t.check(main_src.contains("_opening_thumbnail"), "a saved thumbnail sits under the fade")
	t.check(main_src.contains("Welcome back"), "a long absence gets a greeting")
	t.check(main_src.contains("walstad loom"), "the first opening shows the name")
	t.check(menu_src.contains("tank_slot"), "the chosen card can grow")
	t.check(main_src.contains("Vector2(0.16, 0.16)"), "leaving shrinks the tank back to its card")

# From smoke_pigment_behind.gd
func _check_pigment_behind(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("(1.0 - clamp(fauna_like, 0.0, 1.0)) * (1.0 - clamp(plant_like, 0.0, 1.0))"),
		"pigment fades over fish and plants")
	t.check(shader.contains("pigment_gain * clamp(water_like, 0.0, 1.0) * behind"),
		"the wash still only lands in the water")

# From smoke_pigment_bubbles.gd
func _check_pigment_bubbles(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var emit := src.substr(src.find("func _emit_rising_bubbles"), 6000)
	t.check(emit.contains("_arm_bubble_column(base_pos)"), "the bubble column arms the pigment streak")
	var stamp := src.substr(src.find("func _stamp_bubble_column"), 240)
	t.check(stamp.contains("stamp_pigment(_bubble_column_pos, 0.18, Color(0.86, 0.93, 0.98), -0.12, 1.0)"),
		"negative density rises from the airstone")
	var tick := src.substr(src.find("func _tick_bubble_column"), 280)
	t.check(tick.contains("_bubble_column_t = 1.0"), "the streak stamps once a second")

# From smoke_pigment_cuts.gd
func _check_pigment_cuts(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var reset_at := src.find("func _reset_pigment_on_cut")
	t.check(reset_at >= 0, "cuts share one pigment reset")
	var reset := src.substr(reset_at, 700)
	t.check(reset.contains("call(\"clear\")"), "a cut clears the field")
	t.check(reset.contains("call(\"prewarm\", 1.0, flow_tex)"), "a cut prewarms one second")
	var preset := src.substr(src.find("func apply_camera_preset"), 500)
	t.check(preset.contains("_reset_pigment_on_cut()"), "presets reset pigment")
	var follow := src.substr(src.find("func follow_creature"), 800)
	t.check(follow.contains("_reset_pigment_on_cut()"), "a new follow target resets pigment")
	var leaving := src.substr(src.find("func clear_follow("), 400)
	t.check(leaving.contains("_reset_pigment_on_cut()"), "leaving a follow resets pigment")
	var photo := src.substr(src.find("func _on_photo_angle_jump"), 200)
	t.check(photo.contains("_photo_framing"), "photo jumps only reset while framing")
	t.check(photo.contains("_reset_pigment_on_cut()"), "a photo angle jump resets pigment")
	var recall := src.substr(src.find("func recall_camera_view_slot"), 800)
	t.check(recall.contains("_on_photo_angle_jump()"), "recalling a view is a photo angle jump")
	var proj := src.substr(src.find("func apply_camera_projection"), 2200)
	t.check(proj.contains("_on_photo_angle_jump()"), "projection snaps are photo angle jumps")

# From smoke_pigment_dart.gd
func _check_pigment_dart(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("var darting :=")
	var window := src.substr(maxi(at - 200, 0), 1600)
	t.check(window.contains("burst_remaining > 0.0 or _startle_remaining > 0.0"),
		"darts are bursts and startles")
	t.check(window.contains("stamp_pigment(global_position, 0.28, ink, 0.15)"),
		"the head of the dart is strength 0.15")
	t.check(window.contains("stamp_pigment(global_position - back * 0.4, 0.22, ink, 0.15)"),
		"the middle of the path is stamped")
	t.check(window.contains("stamp_pigment(global_position - back * 0.8, 0.16, ink, 0.15)"),
		"the tail of the path is stamped")
	t.check(window.contains("stamp_pigment(global_position, 0.28, ink, 0.05)"),
		"a calm swim still leaves the light trace")

# From smoke_pigment_debug.gd
func _check_pigment_debug(t: TestSupport.Suite) -> void:
	var look: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(look.contains("uniform float pigment_debug"), "the look has a pigment debug switch")
	t.check(look.contains("mix(vec3(board), pig.rgb, wet)"), "wetness reveals the pigment on a checkerboard")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("WALSTAD_PIGMENT_DEBUG"), "a debug flag can turn the view on")

# From smoke_pigment_display.gd
func _check_pigment_display(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("0.28 * 3.0, accent_color, 0.2")
	var window := src.substr(maxi(at - 500, 0), 700)
	t.check(at >= 0, "the bloom uses three times the trail radius")
	t.check(window.contains("current_mode == Mode.COURT or _courtship_flare"),
		"courtship and flare both bloom")
	t.check(window.contains("_pigment_bloom_t = 1.0"), "the bloom fires once a second")
	t.check(window.contains("accent_color, 0.2"), "the bloom is the accent at strength 0.2")

# From smoke_pigment_dust.gd
func _check_pigment_dust(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var dust := src.substr(src.find("func spawn_substrate_dust"), 900)
	t.check(dust.contains("TerrainVoxelGrid.DISPLAY_RAMP"), "the puff takes the cell's display ramp")
	t.check(dust.contains("stamp_pigment(pos, 0.62, ramp[0], 0.06, -0.4)"),
		"the puff is low, wide, and sinks")
	var creature := src.substr(src.find("func spawn_creature_substrate_dust"), 220)
	t.check(creature.contains("spawn_substrate_dust(pos)"), "creature dust uses the same puff")

# From smoke_pigment_filter.gd
func _check_pigment_filter(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var emit := src.substr(src.find("func _emit_filter_outflow"), 1400)
	t.check(emit.contains("_arm_filter_jet(spout_end)"), "the outflow arms the jet tint")
	var stamp := src.substr(src.find("func _stamp_filter_jet"), 200)
	t.check(stamp.contains("stamp_pigment(_pigment_jet_pos, 0.22, Color(0.55, 0.72, 0.82), 0.05)"),
		"the jet is a faint cool tint")
	var tick := src.substr(src.find("func _tick_filter_jet"), 240)
	t.check(tick.contains("_filter_jet_t = 1.0"), "the tint is refreshed once a second")

# From smoke_pigment_glow.gd
func _check_pigment_glow(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("_biolum_live > 0.02")
	var window := src.substr(maxi(at - 80, 0), 500)
	t.check(at >= 0, "glow stamps only while the fish is lit")
	t.check(window.contains("stamp_pigment(global_position, 0.22, Color(0.78, 0.86, 0.72), -0.14)"),
		"the stamp is negative density, a lifted pale trail")
	var look: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(look.contains("1.0 - emissive"), "a negative stamp stays bright at night")

# From smoke_pigment_settle.gd
func _check_pigment_settle(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("uniform float settle = 0.035"), "heavy pigment has a downward drift")
	t.check(shader.contains("1.0 - 2.0 * buoy"), "warm pigment can rise")
	t.check(shader.contains("-rise * settle"), "a stamp's rise sign lifts or drops it")

# From smoke_pigment_sick.gd
func _check_pigment_sick(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("energy < 0.4")
	var window := src.substr(at, 220)
	t.check(at >= 0, "sickness is below 40% health")
	t.check(window.contains("ink = Color(0.45, 0.52, 0.42)"), "the trail is a thin grey-green")
	t.check(window.contains("elif fin_length_factor > 1.3"), "a healthy long fin still uses its tail colour")

# From smoke_pigment_split.gd
func _check_pigment_split(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var gate := src.substr(src.find("func _ensure_pigment_field"), 900)
	t.check(gate.contains("not _multi_view_active()"), "split views do not build the pigment field")
	t.check(gate.contains("pigment_gain\", 0.0"), "the look falls back to the static wash")
	var multi := src.substr(src.find("func _multi_view_active"), 280)
	t.check(multi.contains("portal_container.visible"), "an open portal is a second view")
	t.check(multi.contains("_follow_mode != FollowMode.OFF"), "a follow magnifier is a second view")
	var pip := src.substr(src.find("func _update_portal_pip"), 700)
	t.check(pip.contains("_sync_pigment_views()"), "opening or closing the portal refreshes the field")

# From smoke_pigment_stir.gd
func _check_pigment_stir(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("pigment_curl("), "the step curls the lookup")
	t.check(shader.contains("flow.b"), "turbulence scales the curl")
	t.check(shader.contains("stir * turb"), "still water adds no stir")

# From smoke_pigment_unsaved.gd
func _check_pigment_unsaved(t: TestSupport.Suite) -> void:
	var field: String = FileAccess.get_file_as_string("res://scripts/pigment_field.gd")
	t.check(field.contains("Do not add pigment to save data"), "the field says it is not saved")
	var sim: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	var save_at: int = sim.find("func save_state")
	var save_body: String = sim.substr(save_at, 4000)
	t.check(save_at >= 0, "the sim has a save")
	t.check(not save_body.contains("pigment"), "the sim save does not store pigment")
	var saves: String = FileAccess.get_file_as_string("res://scripts/save_manager.gd")
	t.check(not saves.contains("pigment"), "the save manager does not store pigment")

# From smoke_pigment_vorticity.gd
func _check_pigment_vorticity(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("uniform float vorticity = 0.4"), "vorticity is a small step uniform")
	t.check(shader.contains("(p - blur) * vorticity * turb"), "unsharp follows local turbulence")
	t.check(shader.contains("vec4(-0.25), vec4(0.25)"), "the curl stays a small correction")

# From smoke_pixel_defaults.gd
func _check_pixel_defaults(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(src.contains("var highlight_rolloff: float = 0.0"), "highlight softness starts off")
	t.check(src.contains("var dither_animate: float = 0.0"), "dither stays still")
	t.check(src.contains("var pixel_anim_fps: float = 0.0"), "the post frame stays live")
	t.check(src.contains("var crt_curve: float = 0.0"), "the glass starts flat")
	t.check(src.contains("var display_mode: float = 0.0"), "the glass starts clear")
	t.check(src.contains("var caustic_pixel: float = 0.0"), "caustics stay smooth")
	t.check(src.contains("var outline_haze: float = 0.0"), "lines do not fade until asked")
	t.check(src.contains("var depth_fog_bands: float = 0.75"), "depth bands start where they were")
	var classic: Dictionary = RenderLook.PIXEL_STYLES["classic"]
	t.check(int(classic.get("w", 0)) == 1024, "classic is the desktop size")
	t.check(float(classic.get("dither_strength", 0.0)) == 0.72, "classic keeps the shipped dither")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("shader_perf_tier) == 2"), "potato hides knobs its shader lacks")

# From smoke_pixel_motion.gd
func _check_pixel_motion(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("dither_animate > 0.5"), "dither moves only when asked")
	t.check(src.contains("vec2 anim = vec2(0.0)"), "the default dither offset is still")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("floor(TIME * 8.0)"), "caustics can step at eight frames")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("min_pixel_world"), "a ripple is at least one pixel")
	var bubbles: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(bubbles.contains("min_pixel_world"), "a bubble is at least one pixel")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("pixel_anim_fps"), "the post frame can step")

# From smoke_pixel_styles.gd
func _check_pixel_styles(t: TestSupport.Suite) -> void:
	var styles: Dictionary = RenderLook.PIXEL_STYLES
	t.check(styles.has("pocket"), "pocket is a style")
	t.check(int(styles["pocket"].get("w", 0)) == 160, "pocket is 160 wide")
	t.check(String(styles["pocket"].get("duotone_mode", "")) == "handheld", "pocket uses the handheld tones")
	t.check(int(styles["sixteen"].get("palette_limit", 0)) == 32, "sixteen-bit keeps 32 colours")
	t.check(float(styles["arcade"].get("crt_curve", 0.0)) == 0.15, "arcade curves a little")
	t.check(float(styles["mono"].get("display_mode", 0.0)) == 2.0, "monochrome uses e-ink")
	t.check(styles.has("night_market") and styles.has("diorama"), "night market and diorama are styles")
	var soft: Dictionary = styles["soft"]
	t.check(String(soft.get("label", "")) == "Soft pixel", "soft pixel is a style")
	t.check(int(soft.get("w", 0)) == 480 and int(soft.get("h", 0)) == 270, "soft pixel is 480x270")
	t.check(float(soft.get("dither_strength", 1.0)) == 0.3, "soft pixel dithers lightly")
	t.check(float(soft.get("outline_strength", 1.0)) == 0.0, "soft pixel has no outline")
	t.check(String(soft.get("upscale_mode", "")) == "sharp", "soft pixel uses sharp bilinear")
	var printed: Dictionary = styles["print"]
	t.check(String(printed.get("label", "")) == "Print", "print is a style")
	t.check(int(printed.get("palette_limit", 0)) == 8, "print keeps eight colours")
	t.check(int(printed.get("dither_pattern", 0)) == 7, "print uses halftone dots")
	t.check(bool(printed.get("paper_finish", false)), "print asks for paper")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("_on_pixel_style"), "the pixel look shows the style cards")

# From smoke_ramp_snap.gd
func _check_ramp_snap(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("float(ai) / 8.0"), "palette slots are grouped into ramps of eight")
	t.check(src.contains("same_d < best2 * 1.35"), "a close neighbour on the same ramp wins")
	t.check(src.contains("BEAUTY_2000 #0526"), "the snap names why it stays on the ramp")

# From smoke_recognition.gd
func _check_recognition(t: TestSupport.Suite) -> void:
	var m: GDScript = load("res://scripts/tank_moments.gd")
	t.check(m.knows_keeper(false, true, false), "a favourite knows you")
	t.check(m.knows_keeper(false, false, true), "a named fish knows you")
	t.check(not m.knows_keeper(false, false, false), "a stranger does not come to the glass")
	t.check(m.at_feed_hour(8, 8), "the usual hour is feeding time")
	t.check(not m.at_feed_hour(9, 8), "another hour is not")
	t.check(not m.at_feed_hour(8, -1), "no habit means no gathering")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("func greet_known_fish"), "focus brings them to the glass")
	var fish_src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fish_src.contains("_keeper_glance"), "a followed fish looks back")
	t.check(fish_src.contains("_greeting_glow"), "a favourite brightens when you return")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("as_serif_italic(_follow_thought_strip_name"), "the name is italic")
	t.check(main_src.contains("_follow_name_rule"), "the name has an underline")
	t.check(main_src.contains("func _good_night"), "lights-out settles the fish")
	var day_src: String = FileAccess.get_file_as_string("res://scripts/day_timeline.gd")
	t.check(day_src.contains("add_keeper_mark"), "taps and feedings mark the day")
	var bond: String = FileAccess.get_file_as_string(
		TestSupport.find_repo_file("docs/PLAYER_BOND_IDEAS.md"))
	t.check(bond.contains("BEAUTY 1881"), "the bond note points here")

# From smoke_room_fill.gd
func _check_room_fill(t: TestSupport.Suite) -> void:
	var glass: String = FileAccess.get_file_as_string("res://shaders/glass.gdshader")
	t.check(glass.contains("global uniform float iaq_room_light"), "the glass reads the room lamp")
	t.check(glass.contains("vec3(1.0, 0.78, 0.52)"), "the fill is warm")
	t.check(glass.contains("frontish * clamp(iaq_room_light"), "it lands on the near pane")

# From smoke_scroll_fade.gd
func _check_scroll_fade(t: TestSupport.Suite) -> void:
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("func attach_list_fades"), "panels can fade a list")
	t.check(theme.contains("list_edge_fade.gdshader"), "the fade uses the edge shader")
	var render: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(render.contains("_mount_faded_tab"), "the render tabs fade")
	var settings: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	t.check(settings.contains("attach_list_fades"), "the settings tabs fade")

# From smoke_seasons.gd
func _check_seasons(t: TestSupport.Suite) -> void:
	var winter: Dictionary = WorldAtmosphere.seasonal_light(1, 1, "winter")
	var summer: Dictionary = WorldAtmosphere.seasonal_light(7, 1, "summer")
	t.check(float(winter["hue"]) < 0.0, "winter light is cool")
	t.check(float(summer["hue"]) > 0.0, "summer light is warm")
	t.check(float(winter["energy"]) < float(summer["energy"]), "winter sits lower")
	t.check(float(summer["day"]) > float(winter["day"]), "summer days are longer")
	t.check(float(summer["haze"]) > float(winter["haze"]), "warm months haze the water")
	t.equals(WorldAtmosphere.season_name(7, 1, ""), "summer", "July is summer in the north")
	t.equals(WorldAtmosphere.season_name(7, -1, ""), "winter", "July is winter in the south")
	t.equals(WorldAtmosphere.season_name(1, 1, "autumn"), "autumn", "a pin holds the season")
	var plant_src: String = FileAccess.get_file_as_string("res://scripts/plant.gd")
	t.check(plant_src.contains("seasonal_light_for"), "plants follow the same season")
	var room_src: String = FileAccess.get_file_as_string("res://scripts/world_room_builder.gd")
	t.check(room_src.contains("_tint_forest"), "forest trees change through the year")

# From smoke_shy_season.gd
func _check_shy_season(t: TestSupport.Suite) -> void:
	var fish_src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fish_src.contains("func _shy_k"), "new fish have a shy amount")
	t.check(fish_src.contains("shy * 0.48"), "shyness shows in the colour")
	t.check(fish_src.contains("shy_pull"), "shy fish steer toward the back")
	t.check(fish_src.contains("place_memorial"), "a named fish can leave a stone")
	var atmo: String = FileAccess.get_file_as_string("res://scripts/world_atmosphere.gd")
	t.check(atmo.contains("SEASON_PALETTE_HUE"), "the year has four palette hues")
	t.approx(WorldAtmosphere.palette_hue("winter"), -0.06, "winter palette", 0.001)
	t.approx(WorldAtmosphere.palette_hue("summer"), 0.07, "summer palette", 0.001)
	t.approx(WorldAtmosphere.shadow_stretch(0.25), 0.0, "noon shadows are short", 0.001)
	t.check(WorldAtmosphere.shadow_stretch(0.5) > 0.8, "dusk shadows are long")
	var access: String = FileAccess.get_file_as_string("res://scripts/accessibility_runtime.gd")
	t.check(access.contains("func avoid_flashes"), "moments can refuse a flash")

# From smoke_sick_stars.gd
func _check_sick_stars(t: TestSupport.Suite) -> void:
	var fauna: String = FileAccess.get_file_as_string("res://shaders/fauna_mm_common.gdshaderinc")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fauna.contains("sheen_keep = v_inst_custom.b >= 0.8 ? 0.3 : 1.0"), "sickness keeps thirty percent of the shine")
	t.check(fish.contains("func _tick_sick_sheen"), "low energy or high stress marks the fish")
	t.check(fish.contains("make_emissive(speck_col)"), "constellation dots can glow")
	t.check(fauna.contains("star_l > 0.88"), "pale dots lift when the moon is up")

# From smoke_stack_narrow.gd
func _check_stack_narrow(t: TestSupport.Suite) -> void:
	t.check(PanelTheme.stacking_sane(), "panels stay above toasts")
	t.check(PanelTheme.Z_FLYOUT > PanelTheme.Z_CENTRE_TOAST, "a flyout covers a toast")
	t.check(PanelTheme.Z_CENTRE_TOAST > PanelTheme.Z_STACK, "a centre toast still clears the stack")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(menu.contains("MOBILE_NARROW_W"), "a narrow window is noticed")
	t.check(menu.contains("cols = 1"), "a narrow shelf is one column")

# From smoke_still_eddy.gd
func _check_still_eddy(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(src.contains("func _spawn_still_mote"), "quiet water can hold a mote")
	t.check(src.contains("quiet_spd > 0.12"), "only the slow water keeps it")
	t.check(src.contains("func _spawn_eddy_motes"), "a stone can turn a small eddy")
	t.check(src.contains("flow_turbulence_at"), "the eddy follows the turbulence")

# From smoke_tank_age.gd
func _check_tank_age(t: TestSupport.Suite) -> void:
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("func tank_age_days"), "there is one age in days")
	t.check(sim_src.contains("return tank_age_days()"), "the day count uses it")
	t.check(sim_src.contains("func note_time_away"), "time away still ages the tank")
	var add_cap: float = 14.0 * 864.0
	var huge: float = minf(40.0 * 0.5 * 864.0, add_cap)
	t.check(huge == add_cap, "a long absence does not age the tank without limit")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("tank_age_days()"), "hardscape reads that age")
	t.check(world_src.contains("func note_deep_clean"), "a deep clean refreshes the glass")
	t.check(world_src.contains("_settle_overgrowth"), "an old unpruned tank fills in a little")
	t.check(world_src.contains("mature"), "old water warms")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(menu.contains("kept"), "a hundred-day tank is marked on the shelf")

# From smoke_tank_moments.gd
func _check_tank_moments(t: TestSupport.Suite) -> void:
	var m: GDScript = load("res://scripts/tank_moments.gd")
	t.check(m.first_dawn(0.4, 0.05, ""), "a young tank's first dawn is marked")
	t.check(not m.first_dawn(0.4, 0.05, "first_dawn"), "the first dawn happens once")
	t.check(not m.first_dawn(4.0, 0.05, ""), "an old tank does not replay it")
	t.equals(m.due_milestone(8, ""), 7, "day 8 still owes the week")
	t.equals(m.due_milestone(40, "day_7"), 30, "the next mark is the month")
	t.equals(m.due_milestone(10, "day_7"), 0, "a marked week stays marked")
	t.check(m.album_line(100).contains("album"), "a milestone asks for the album")
	t.check(m.farewell_line("Minnow").contains("Minnow"), "a farewell names the fish")
	t.check(m.visitor_due(0.8, 0.001), "a night can bring a visitor")
	t.check(not m.visitor_due(0.2, 0.001), "daylight does not")
	t.check(m.perfect_moment(0.7, 6, ""), "golden hour with a school is a hint")
	t.check(not m.perfect_moment(0.7, 6, "photo_hint"), "the hint is once")
	var pair: String = m.return_pair("4 fish, day 2", "6 fish, day 9")
	t.check(pair.contains("Before") and pair.contains("Now"), "a return has a before and an after")
	t.check(m.camera_for_moments(false) == false, "the moment camera can stay still")
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(src.contains("_fade_farewell_color"), "a death fades the colour")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("farewell_line"), "a death is written down")
	t.check(not sim_src.contains("_push_notification(\"death\""), "a death does not pop a toast")

# From smoke_touch_answer.gd
func _check_touch_answer(t: TestSupport.Suite) -> void:
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var tap_at: int = main_src.find("func _startle_fish_near_tap")
	var tap_body: String = main_src.substr(tap_at, 2200)
	var knock: int = tap_body.find("play_glass_tap_sfx")
	var fish: int = tap_body.find("for f in _sim.fish")
	t.check(knock > 0 and fish > knock, "the knock lands before the fish scan")
	t.check(tap_body.contains("spawn_glass_tap_ripples"), "a tap ripples the glass")
	t.check(main_src.contains("func _sprinkle_crumb"), "a hold sprinkles along the cursor")
	t.check(main_src.contains("_drag_mode = \"sprinkle\""), "holding stays a sprinkle")
	var hap: int = main_src.find("func _haptic")
	var hap_body: String = main_src.substr(hap, 500)
	t.check(hap_body.contains("pattern == \"hover\""), "hover does not buzz")
	t.check(hap_body.contains("pattern == \"feed\""), "a feed is a soft double")
	t.check(main_src.contains("start_joy_vibration"), "a pad rumbles with the hand")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("play_care_chime"), "care has a sound")
	var audio_src: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(audio_src.contains("func play_wipe_squeak"), "a wipe squeaks quietly")
	t.check(audio_src.contains("func play_care_chime"), "each care action has its own note")

# From smoke_touch_names.gd
func _check_touch_names(t: TestSupport.Suite) -> void:
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("func _seal_button"), "buttons are sealed for touch")
	t.check(theme.contains("touch_size("), "the seal uses the touch floor")
	t.check(theme.contains("MIN_TOUCH_INCHES"), "the floor is the finger minimum")
	var btn := PanelTheme.make_secondary_button("Feed")
	t.check(btn.accessibility_name == "Feed", "the button says its name")
	t.check(btn.tooltip_text == "Feed", "the name is also the tooltip")
	var icon := PanelTheme.make_icon_button("×")
	icon.tooltip_text = "Close"
	PanelTheme._name_button(icon)
	t.check(icon.accessibility_name == "Close", "a glyph button uses its tooltip")
	btn.free()
	icon.free()

# From smoke_touch_weight.gd
func _check_touch_weight(t: TestSupport.Suite) -> void:
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	t.check(aqua.contains("_drag_lag"), "a drag keeps a little lag")
	t.check(aqua.contains("spawn_substrate_dust"), "letting go puffs the bed")
	var undo_at: int = aqua.find("func _apply_undo_record")
	var undo_piece: String = aqua.substr(aqua.find("\"hardscape\":", undo_at), 500)
	t.check(undo_at > 0 and undo_piece.contains("piece.visible = false")
		and not undo_piece.contains("queue_free"),
		"undo hides the piece, so redo can bring it back")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("player_placed"), "a placed stem can sink in")
	var audio: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(audio.contains("_sfx_count >= 8"), "event sounds stop at eight a second")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("fade_moment"), "reduced motion fades instead of moving the camera")

# From smoke_weather.gd
func _check_weather(t: TestSupport.Suite) -> void:
	t.equals(WorldRoomBuilder.normalize_weather("overcast"), "cloudy", "overcast is cloudy")
	t.check(WorldRoomBuilder.weather_rays_for("clear") > WorldRoomBuilder.weather_rays_for("cloudy"),
		"clear keeps the rays")
	t.check(WorldRoomBuilder.weather_rays_for("rain") == 0.0, "rain puts the rays away")
	t.check(WorldRoomBuilder.weather_dim_for("storm") < WorldRoomBuilder.weather_dim_for("clear"),
		"a storm is darker")
	var state: Dictionary = {"weather": "clear", "weather_blend": 1.0}
	WorldRoomBuilder.advance_weather(state, 0.2, false, "auto")
	t.equals(String(state["weather"]), "clear", "no window means no weather")
	state = {"weather": "clear", "weather_blend": 1.0}
	WorldRoomBuilder.advance_weather(state, 0.2, true, "rain")
	t.equals(String(state["weather_target"]), "rain", "a pin aims at rain")
	t.check(float(state["weather_blend"]) < 1.0, "the change takes time")
	for _i in 40:
		WorldRoomBuilder.advance_weather(state, 2.0, true, "rain")
	t.equals(String(state["weather"]), "rain", "rain arrives")
	WorldRoomBuilder.advance_weather(state, 0.2, true, "clear")
	for _j in 40:
		WorldRoomBuilder.advance_weather(state, 2.0, true, "clear")
	t.check(float(state["after_rain"]) > 0.0, "after rain the light clears")
	t.check(float(state["weather_rays"]) > 0.8, "the rays come back")
	var room: String = FileAccess.get_file_as_string("res://scripts/world_room_builder.gd")
	t.check(room.contains("passing_cloud"), "clear days pass a cloud")
	t.check(room.contains("rainbow"), "a low sun after rain can leave a bow")
	t.check(room.contains("wind"), "weather can ruffle the surface")
	var settings: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	t.check(settings.contains("\"cloudy\""), "cloudy is a choice")

# From smoke_wet_pigment.gd
func _check_wet_pigment(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("1.0 + 2.0 * clamp(texture(pigment_tex, UV).a, 0.0, 1.0)"),
		"wet pigment adds up to 2 px of blur")
	t.check(shader.contains("mix(density, -log(max(wet_blur, vec3(0.02))), soft * 0.35)"),
		"the soft interior uses that wider sample")
