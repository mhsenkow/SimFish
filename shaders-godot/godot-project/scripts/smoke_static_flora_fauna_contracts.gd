extends SceneTree

# QA-027 — Consolidated static source-contract suite (12 checks batched).
# Reduces redundant Godot process boots while preserving every static assertion
# under TestSupport.Suite.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_static_flora_fauna_contracts")
	_check_body_bleach(t)
	_check_distant_fish(t)
	_check_eye_snow(t)
	_check_first_fish(t)
	_check_leaf_flower(t)
	_check_particle_scale(t)
	_check_pigment_fins(t)
	_check_pigment_inverts(t)
	_check_pigment_school(t)
	_check_plant_wobble(t)
	_check_sharp_upscale(t)
	_check_tail_nip(t)
	quit(t.finish())


# From smoke_body_bleach.gd
func _check_body_bleach(t: TestSupport.Suite) -> void:
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var coral: String = FileAccess.get_file_as_string("res://scripts/coral.gd")
	t.check(fish.contains("v * bw_c * 0.48 * back_arch"),
		"a compressed body is one tall contour, not detached blocks")
	t.check(fish.contains("v * 1.2, 0"), "a round body has wide cheeks")
	t.check(fish.contains("v * 1.25), Vector3(0, 0, v * 1.15)"), "an eel body is a longer tube")
	t.check(fish.contains("bw_d * 0.8"), "a flat body has wide shelves")
	t.check(coral.contains("recovering"), "recovery clears the base first")

# From smoke_distant_fish.gd
func _check_distant_fish(t: TestSupport.Suite) -> void:
	t.check(MotionLod.distant_outline_boost(12.0) == 0.0, "a readable fish adds no outline")
	t.check(MotionLod.distant_outline_boost(3.0) > 0.02, "a tiny fish gets a little outline")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fish.contains("func _distant_eye_hold"), "small fish enlarge the eye")
	t.check(fish.contains("_built_eye"), "the built eye size is remembered")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("distant_outline_boost"), "distance boosts the creature outline")

# From smoke_eye_snow.gd
func _check_eye_snow(t: TestSupport.Suite) -> void:
	var timing: String = FileAccess.get_file_as_string("res://scripts/fish_timing.gd")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var snow: String = FileAccess.get_file_as_string("res://shaders/mote.gdshader")
	t.check(timing.contains("func nocturnal_eyes"), "catfish and loaches are marked for eye shine")
	t.check(FishTiming.nocturnal_eyes("corydoras", "shuffle"), "a cory shines")
	t.check(FishTiming.nocturnal_eyes("mudsifter", "cruise"), "a loach shines")
	t.check(not FishTiming.nocturnal_eyes("guppy", "cruise"), "a guppy does not")
	t.check(fish.contains("func _eye_shine_wants"), "the glint waits for night and the lamp")
	t.check(snow.contains("spark * moon"), "snow glints in moonlight")

# From smoke_first_fish.gd
func _check_first_fish(t: TestSupport.Suite) -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("The water is settling."), "the opening names the wait")
	t.check(main.contains("The first fish"), "the first fish is announced")
	t.check(main.contains("FollowMode.CINEMATIC"), "the camera looks at that fish")
	t.check(main.contains("func _on_creature_added"), "stocking is noticed")

# From smoke_leaf_flower.gd
func _check_leaf_flower(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/plant.gd")
	t.check(src.contains("func _leaf_has_holes"), "lace leaves can be open")
	t.check(src.contains("aponogeton"), "an aponogeton leaf can have holes")
	t.check(src.contains("slerp(Basis.IDENTITY, 0.82)"), "the flower stands up against the lean")

# From smoke_particle_scale.gd
func _check_particle_scale(t: TestSupport.Suite) -> void:
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	var vis: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var panel: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	t.check(cfg.contains("var particle_scale: float = 1.0"), "the usual tank keeps the usual specks")
	t.check(panel.contains("\"Particles\""), "settings has a particles slider")
	t.check(vis.contains("min_pixel_world"), "snow is at least one pixel")
	var emit: int = world.find("func _emit_rising_bubbles")
	t.check(emit >= 0 and world.find("min_pixel_world()", emit) > emit, "bubbles are at least one pixel")
	t.check(vis.contains("k < 0.02"), "zero hides the ambient specks")

# From smoke_pigment_fins.gd
func _check_pigment_fins(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("fin_length_factor > 1.3")
	var window := src.substr(maxi(at - 200, 0), 900)
	t.check(at >= 0, "long fins are detected")
	t.check(window.contains("_tail_color_set"), "an unset tail does not stamp black")
	t.check(window.contains("ink = tail_color"), "long fins stamp the tail colour")
	t.check(window.contains("var ink := base_color"), "short fins keep the body colour")

# From smoke_pigment_inverts.gd
func _check_pigment_inverts(t: TestSupport.Suite) -> void:
	var shrimp: String = FileAccess.get_file_as_string("res://scripts/shrimp.gd")
	var at := shrimp.find("stamp_pigment(global_position - heading * 0.12, 0.08, base_color, 0.08)")
	var window := shrimp.substr(maxi(at - 280, 0), 400)
	t.check(at >= 0, "a tail flip stamps a tiny puff")
	t.check(window.contains("if tail_flip"), "the puff only happens on a flip")
	t.check(window.contains("base_color, 0.08"), "the puff is the shrimp's body colour")
	var snail: String = FileAccess.get_file_as_string("res://scripts/snail.gd")
	t.check(not snail.contains("stamp_pigment"), "snails stamp nothing")

# From smoke_pigment_school.gd
func _check_pigment_school(t: TestSupport.Suite) -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var ribbon := world.substr(world.find("func _stamp_school_ribbons"), 2200)
	t.check(ribbon.contains("_school_ribbon_t = 1.0"), "one ribbon each second")
	t.check(ribbon.contains("pattern != \"school\" and pattern != \"shoal\""),
		"only shoaling species draw a ribbon")
	t.check(ribbon.contains("stamp_pigment(sum / float(n), 0.5, avg, 0.12)"),
		"the stamp sits on the school centroid in the average colour")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var rate_at := fish.find("_pigment_stamp_t = 1.2")
	var rate := fish.substr(maxi(rate_at - 180, 0), 220)
	t.check(rate.contains("swim_pattern == \"school\" or swim_pattern == \"shoal\""),
		"shoaling fish stamp less often")

# From smoke_plant_wobble.gd
func _check_plant_wobble(t: TestSupport.Suite) -> void:
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("player_placed"), "a placed stem is noticed")
	t.check(world_src.contains("position:y"), "it sinks to the sand")
	t.check(world_src.contains("rotation:z\", -0.045"), "it leans the other way")
	t.check(world_src.contains("rotation:z\", 0.0, 0.08"), "it settles upright")

# From smoke_sharp_upscale.gd
func _check_sharp_upscale(t: TestSupport.Suite) -> void:
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	var schema: String = FileAccess.get_file_as_string("res://scripts/tank_config_schema.gd")
	t.check(cfg.contains("var upscale_mode: String = \"\""), "sharp upscale defaults off")
	t.check(cfg.contains("\"upscale_mode\", upscale_mode") or schema.contains("\"upscale_mode\""), "the mode is saved")
	var inc: String = FileAccess.get_file_as_string("res://shaders/display_sharp.gdshaderinc")
	t.check(inc.contains("sharp_src.x < 1.0"), "a zero source size leaves the sample alone")
	var shader: String = FileAccess.get_file_as_string("res://shaders/display_sharp.gdshader")
	t.check(shader.contains("sharp_uv(UV)"), "the display shader samples through the sharp uv")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("!= \"sharp\"") or main.contains("== \"sharp\""), "only the sharp mode attaches it")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("Sharp bilinear upscale"), "the pixel panel offers the option")

# From smoke_tail_nip.gd
func _check_tail_nip(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(src.contains("short and tall"), "the square tail is a stub")
	t.check(src.contains("2.55 * fl"), "the lance tail ends in a point")
	t.check(src.contains("lerpf(0.55, 1.3"), "the fork keeps an open notch")
	t.check(src.contains("func note_fin_nip"), "a nip can take the tip")
	t.check(src.contains("_fin_heal = 18.0"), "the tip comes back")
