extends SceneTree

# QA-027 — Consolidated static source-contract suite (42 checks batched).
# Reduces redundant Godot process boots while preserving every static assertion
# under TestSupport.Suite.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_static_shader_look_contracts")
	_check_cool_shadows(t)
	_check_custom_water(t)
	_check_cvd_looks(t)
	_check_cyanotype_look(t)
	_check_day_arc(t)
	_check_day_keyframes(t)
	_check_dither_regions(t)
	_check_flow_bloom(t)
	_check_frame_palette(t)
	_check_glow_bloom(t)
	_check_gouache_look(t)
	_check_grain_flow(t)
	_check_ink_look(t)
	_check_jungle_inspect(t)
	_check_lantern_look(t)
	_check_look_globals(t)
	_check_look_picker(t)
	_check_modal_scrim(t)
	_check_night_line(t)
	_check_night_wash(t)
	_check_oil_look(t)
	_check_palette_crossfade(t)
	_check_palette_size(t)
	_check_palette_usage(t)
	_check_pastel_look(t)
	_check_pigment_depth_tint(t)
	_check_pigment_night(t)
	_check_pigment_water(t)
	_check_rim_sleep(t)
	_check_species_card(t)
	_check_stained_glass(t)
	_check_storybook_look(t)
	_check_surface_fish(t)
	_check_ui_look(t)
	_check_under_surface(t)
	_check_user_palettes(t)
	_check_water_cycle(t)
	_check_water_potato(t)
	_check_water_wash(t)
	_check_waterline(t)
	_check_window_sun(t)
	_check_woodblock_look(t)
	quit(t.finish())


# From smoke_cool_shadows.gd
func _check_cool_shadows(t: TestSupport.Suite) -> void:
	var red := Color.from_hsv(0.0, 1.0, 0.2)
	var cooled := AestheticsRuntime.cool_shadow_step(red)
	t.approx(cooled.h, 1.0 - 15.0 / 360.0, "red moves 15 degrees toward blue", 0.01)
	var already := AestheticsRuntime.cool_shadow_step(Color.from_hsv(240.0 / 360.0, 1.0, 0.2))
	t.approx(already.h, 240.0 / 360.0, "blue stays blue", 0.01)
	var hexes: Array = []
	for i in 8:
		hexes.append(Color.from_hsv(0.0, 1.0, 0.15 + float(i) * 0.1).to_html(false))
	var out: Array = AestheticsRuntime.cool_shadow_hexes(hexes)
	t.check(String(out[0]) != String(hexes[0]), "the darkest step shifts")
	t.check(String(out[1]) != String(hexes[1]), "the next step shifts")
	t.check(String(out[7]) == String(hexes[7]), "the light end of the ramp stays")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(cfg.contains("var cool_shadows: bool = false"), "cool shadows default off")

# From smoke_custom_water.gd
func _check_custom_water(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/world_atmosphere.gd")
	t.check(src.contains("id == \"custom\""), "a custom water preset exists")
	t.check(WorldAtmosphere.water_for_scenario("blackwater_biotope") == "peat",
		"blackwater starts as peat")
	t.check(WorldAtmosphere.water_for_scenario("nano_reef") == "lagoon",
		"a reef starts as a lagoon")
	t.check(WorldAtmosphere.water_for_scenario("hillstream_creek") == "glacier",
		"a hillstream starts pale")
	t.check(WorldAtmosphere.water_for_scenario("community") == "emerald",
		"a community tank starts green")
	var panel: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(panel.contains("ColorPickerButton"), "shallow and deep are colour pickers")

# From smoke_cvd_looks.gd
func _check_cvd_looks(t: TestSupport.Suite) -> void:
	var ident: Array = AestheticsRuntime.cvd_rows("none")
	var deutan: Array = AestheticsRuntime.cvd_rows("deutan")
	t.check((ident[0] as Vector3).is_equal_approx(Vector3(1, 0, 0)), "off is identity")
	t.check((deutan[0] as Vector3).x < 0.5, "deuteranopia shifts red")
	var names: Array[String] = [
		"look_watercolor.gdshader", "look_ink.gdshader", "look_gouache.gdshader",
		"look_woodblock.gdshader", "look_pastel.gdshader", "look_storybook.gdshader",
		"look_lantern.gdshader", "look_oil.gdshader", "look_cyanotype.gdshader",
		"look_stained_glass.gdshader", "look_watercolor_lite.gdshader",
	]
	for name in names:
		var src: String = FileAccess.get_file_as_string("res://shaders/" + name)
		t.check(src.contains("apply_cvd("), name + " remaps the frame")
	var pixel: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(not pixel.contains("apply_cvd("), "pixel keeps its own palette remap")

# From smoke_cyanotype_look.gd
func _check_cyanotype_look(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/look_cyanotype.gdshader")
	t.check(src.contains("plant_like"), "plants print as silhouettes")
	t.check(src.contains("vein"), "leaves keep a faint vein")
	t.check(src.contains("eye"), "fish stay pale and eyes stay dark")
	t.check(src.contains("pigment_tex"), "wakes leave tide marks")
	t.check(src.contains("tone > 1.5"), "the print can be toned green")
	t.check(src.contains("speck"), "night leaves unexposed specks")
	var finish: String = FileAccess.get_file_as_string("res://shaders/look_cyanotype_finish.gdshader")
	t.check(finish.contains("brush"), "the coating is uneven")
	t.check(RenderLook.uses_finish_pass("cyanotype"), "the coating has a finish pass")
	t.check(RenderLook.uses_pigment_field("cyanotype"), "the print can read the pigment field")

# From smoke_day_arc.gd
func _check_day_arc(t: TestSupport.Suite) -> void:
	var clock: Control = load("res://scripts/day_timeline.gd").new()
	root.add_child(clock)
	var mid: Vector2 = clock.call("_point_on_arc", 10.0, 160.0, 26.0, 0.5)
	var end: Vector2 = clock.call("_point_on_arc", 10.0, 160.0, 26.0, 0.0)
	t.check(mid.y < end.y, "the track rises into an arc")
	var src: String = FileAccess.get_file_as_string("res://scripts/day_timeline.gd")
	t.check(src.contains("_draw_mark(\"day\""), "the sun sits on the day")
	t.check(src.contains("_draw_mark(\"night\""), "the moon sits on the night")
	t.check(src.contains("keeper_marks"), "events mark the arc")
	clock.free()

# From smoke_day_keyframes.gd
func _check_day_keyframes(t: TestSupport.Suite) -> void:
	t.check(WorldAtmosphere.golden_span() >= 0.12, "dusk lasts at least an eighth of the day")
	var dawn: Dictionary = WorldAtmosphere.day_keyframe(0.08)
	var day: Dictionary = WorldAtmosphere.day_keyframe(0.30)
	var dusk: Dictionary = WorldAtmosphere.day_keyframe(0.50)
	var blue: Dictionary = WorldAtmosphere.day_keyframe(0.64)
	var night: Dictionary = WorldAtmosphere.day_keyframe(0.90)
	t.equals(String(dawn["period"]), "dawn", "morning is dawn")
	t.equals(String(day["period"]), "day", "the middle is day")
	t.equals(String(dusk["period"]), "dusk", "the amber hour is dusk")
	t.equals(String(blue["period"]), "blue", "after dusk is blue hour")
	t.equals(String(night["period"]), "night", "the dark is night")
	t.check(float(day["energy"]) > float(dusk["energy"]), "day is brighter than dusk")
	t.check(float(night["energy"]) < float(dawn["energy"]), "night is dimmer than dawn")
	var dawn_c: Color = dawn["color"]
	var day_c: Color = day["color"]
	var blue_c: Color = blue["color"]
	t.check(dawn_c.r > day_c.r, "dawn is rosier than day")
	t.check(blue_c.b > day_c.b, "blue hour is cooler than day")
	var siesta: Dictionary = WorldAtmosphere.day_keyframe(0.33, true)
	var plain: Dictionary = WorldAtmosphere.day_keyframe(0.33, false)
	t.check(float(siesta["energy"]) < float(plain["energy"]), "a planted midday can rest")
	var ln: Dictionary = WorldAtmosphere.day_night_lighting(null, null)
	t.check(ln.has("key_color") and ln.has("period"), "the lighting bundle names the hour")
	var day_src: String = FileAccess.get_file_as_string("res://scripts/day_timeline.gd")
	t.check(day_src.contains("bands"), "the timeline paints the periods")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("day_follows_clock"), "the day can follow the clock")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("sim.day_phase"), "the sun walks east to west")

# From smoke_dither_regions.gd
func _check_dither_regions(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("dither_pattern_water"), "water can pick a pattern")
	t.check(src.contains("dither_pattern_substrate"), "the bed can pick a pattern")
	t.check(src.contains("dither_pattern_room"), "the room can pick a pattern")
	t.check(src.contains("dither_angle"), "line patterns can turn")
	t.check(src.contains("dither_flow"), "water dither can follow the current")
	t.check(src.contains("int pat = dither_pattern"), "the picture pattern stays the default")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("DitherChip"), "the pattern has a small sample")

# From smoke_flow_bloom.gd
func _check_flow_bloom(t: TestSupport.Suite) -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	var bubbles: String = FileAccess.get_file_as_string("res://shaders/flow_bubbles.gdshader")
	t.check(world.contains("func set_flow_overlay"), "the current can be drawn")
	t.check(world.contains("sample_flow(sample_at)"), "arrows come from the flow field")
	t.check(aqua.contains("\"Flow\""), "the aquascape view has a flow toggle")
	t.check(water.contains("lamp_halo"), "a bloom puts a halo on the lamp")
	t.check(bubbles.contains("rise_grow"), "tall bubbles can grow as they rise")
	t.check(world.contains("rise_grow"), "only a tall column asks them to grow")

# From smoke_frame_palette.gd
func _check_frame_palette(t: TestSupport.Suite) -> void:
	var img := Image.create(4, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	img.set_pixel(2, 0, Color.BLUE)
	img.set_pixel(3, 0, Color.BLUE)
	img.set_pixel(2, 1, Color.BLUE)
	img.set_pixel(3, 1, Color.BLUE)
	var hexes: Array = AestheticsRuntime.median_cut_hexes(img, 2)
	t.check(hexes.size() == 2, "median cut returns two colours")
	var joined := " ".join(hexes)
	t.check(joined.contains("ff") or joined.contains("00"), "the cut keeps the frame's colours")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("Make a palette from this frame"), "photo mode offers the cut")
	t.check(main.contains("user://palettes/frame_"), "the palette is saved as hex")

# From smoke_glow_bloom.gd
func _check_glow_bloom(t: TestSupport.Suite) -> void:
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("Selective glow"), "selective glow is a slider")
	t.check(main_src.contains("Bloom threshold"), "bloom threshold is a slider")
	t.check(main_src.contains("Bloom strength"), "bloom strength is a slider")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("caustic_pixel"), "caustics can snap to pixels")
	t.check(water.contains("sparkle_pixels"), "wet pixels can glint for two frames")

# From smoke_gouache_look.gd
func _check_gouache_look(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/look_gouache.gdshader")
	t.check(src.contains("0.85"), "highlights are held down")
	t.check(src.contains("vec3(0.10)"), "blacks are lifted")
	t.check(src.contains("floor(hue * 12.0"), "hue snaps to twelve families")
	t.check(src.contains("band_y"), "water is stacked bands")
	t.check(src.contains("caustic"), "bright water becomes a flat shape")
	t.check(src.contains("l_ul"), "thick paint catches a light edge")
	var finish: String = FileAccess.get_file_as_string("res://shaders/look_gouache_finish.gdshader")
	t.check(finish.contains("0.06"), "brush streaks stay within a few percent")
	var look: Dictionary = RenderLook.entry("gouache")
	var presets: Dictionary = look.get("presets", {})
	t.check(presets.has("travel_poster"), "a travel poster bundle exists")
	t.check(presets.has("childrens_book"), "a children's book bundle exists")
	t.check(RenderLook.uses_finish_pass("gouache"), "brush streaks have a finish pass")

# From smoke_grain_flow.gd
func _check_grain_flow(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("(flow_s.rg - vec2(0.5)) * 0.01"), "grain shifts by flow times 0.01")
	t.check(shader.contains("mix(UV, stream_uv, clamp(water_like, 0.0, 1.0))"),
		"only the water region follows the current")
	t.check(shader.contains("fbm4(grain_uv * 16.0"), "granulation reads that shifted uv")

# From smoke_ink_look.gd
func _check_ink_look(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/look_ink.gdshader")
	t.check(src.contains("ink_accent"), "one vermilion accent")
	t.check(src.contains("fauna_like"), "the accent stays on the fish")
	t.check(src.contains("stroke"), "edges become brush strokes")
	t.check(src.contains("empty_water"), "still water goes back to paper")
	t.check(src.contains("pigment_tex"), "wakes leave an ink wash")
	t.check(src.contains("plant_like"), "a leaf is a short stroke")
	t.check(src.contains("far_mist"), "the far room fades to paper")
	t.check(src.contains("ink_night_invert"), "night can invert the ink")
	t.check(RenderLook.uses_pigment_field("ink"), "ink can read the pigment field")

# From smoke_jungle_inspect.gd
func _check_jungle_inspect(t: TestSupport.Suite) -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var aqua: String = FileAccess.get_file_as_string("res://scripts/aquascape_controller.gd")
	var inspect: String = FileAccess.get_file_as_string("res://dev/plant_inspect.gd")
	t.check(world.contains("func _jungle_overgrowth"), "jungle can dim the lamp and add floaters")
	t.check(aqua.contains("\"Jungle\""), "jungle is a layout")
	t.check(inspect.contains("capture_mode"), "inspect will not write a save")
	t.check(inspect.contains("look="), "inspect can take a look")

# From smoke_lantern_look.gd
func _check_lantern_look(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/look_lantern.gdshader")
	t.check(src.contains("alive"), "fish and plants add a halo")
	t.check(src.contains("pigment_tex"), "wakes leave a light trail")
	t.check(src.contains("mote"), "bright specks become discs")
	t.check(src.contains("lace"), "caustics become thin threads")
	t.check(src.contains("fixture"), "the glow is warmer near the lamp")
	t.check(src.contains("mix(0.5, 0.18"), "noon still halves the room")
	t.check(src.contains("lantern_frame"), "a paper frame is optional")
	t.check(src.contains("1.047"), "the glow breathes over about six seconds")
	t.check(src.contains("motion_scale"), "reduced motion holds the glow still")
	var look: Dictionary = RenderLook.entry("lantern")
	t.check(String(look.get("description", "")).contains("half as bright"),
		"the description says noon stays dim")
	t.check(RenderLook.uses_pigment_field("lantern"), "trails can read the pigment field")

# From smoke_look_globals.gd
func _check_look_globals(t: TestSupport.Suite) -> void:
	var flat: Variant = ProjectSettings.get_setting("shader_globals/iaq_look_flat")
	var look_id: Variant = ProjectSettings.get_setting("shader_globals/iaq_look_id")
	t.check(flat is Dictionary, "iaq_look_flat is a shader global")
	t.check(look_id is Dictionary, "iaq_look_id is a shader global")
	if flat is Dictionary:
		t.approx(float((flat as Dictionary).get("value", -1.0)), 0.0, "iaq_look_flat defaults to 0")
	var project := FileAccess.get_file_as_string("res://project.godot")
	var globals := project.split("[shader_globals]", false, 1)
	t.check(globals.size() == 2, "project has a shader_globals block")
	if globals.size() == 2:
		var block := globals[1].split("[", false, 1)[0]
		t.check(not block.contains("#"), "shader_globals has no comments")

# From smoke_look_picker.gd
func _check_look_picker(t: TestSupport.Suite) -> void:
	var look: String = RenderLook.look_of_the_day()
	t.check(RenderLook.LOOKS.has(look), "today names a real look")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pick: Dictionary = RenderLook.random_choice(rng)
	t.check(RenderLook.LOOKS.has(String(pick.get("look", ""))), "a roll names a real look")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("_roll_surprise_look"), "the Look tab has a die")
	t.check(panel.contains("Highlight softness"), "highlight softness is a slider")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("ShaderUniformLedger.write(sm, &\"highlight_rolloff\""),
		"highlight softness goes through the uniform ledger")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(not menu.contains("look_of_the_day"), "a shelf card does not name a look it is not using")
	var strings: String = FileAccess.get_file_as_string("res://assets/i18n/strings.csv")
	t.check(strings.contains("Thick paint and a soft stroke."), "look sentences are in the string table")

# From smoke_modal_scrim.gd
func _check_modal_scrim(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/modal_scrim.gdshader")
	t.check(shader.contains("hint_screen_texture"), "the scrim blurs the tank")
	t.check(shader.contains("1.0 - dim"), "the scrim darkens what it blurs")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("func apply_modal_scrim"), "modals use the scrim helper")
	t.check(theme.contains(">= 2"), "the lowest tier stays a flat dim")

# From smoke_night_line.gd
func _check_night_line(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("glow_edge"), "night can draw a glow line")
	t.check(src.contains("outline_haze"), "haze can soften a line")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("depth_fog_band_count"), "depth bands are a setting")
	t.check(world_src.contains("beam_posterize"), "ray bands are a setting")

# From smoke_night_wash.gd
func _check_night_wash(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(src.contains("func _pales_at_night"), "night paling has a species gate")
	t.check(src.contains("tetra") and src.contains("pencil"), "tetras and pencilfish are included")
	t.check(src.contains("func _tick_night_wash"), "the wash is ticked")
	t.check(src.contains("h.set_color(base.lerp(washed, pale))"), "colour returns toward the real body by day")

# From smoke_oil_look.gd
func _check_oil_look(t: TestSupport.Suite) -> void:
	var finish: String = FileAccess.get_file_as_string("res://shaders/look_oil_finish.gdshader")
	t.check(finish.contains("0.06"), "the relief light is six percent")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_oil.gdshader")
	t.check(src.contains("fauna_like"), "fish get smaller strokes")
	t.check(src.contains("weave"), "thin paint shows the canvas")
	t.check(src.contains("normalize(flow)"), "water strokes follow the current")
	t.check(src.contains("0.28, 0.14, 0.06"), "darks are a warm glaze")
	t.check(src.contains("step(0.92, l)"), "the brightest paint is a flat slab")
	t.check(src.contains("photo_marks"), "photo mode can add a varnish band")
	t.check(src.contains("0.175"), "broken colour shifts about ten degrees")
	var look: Dictionary = RenderLook.entry("oil")
	var presets: Dictionary = look.get("presets", {})
	t.check(presets.has("impressionist"), "impressionist is a preset")
	t.check(RenderLook.uses_finish_pass("oil"), "relief has a finish pass")

# From smoke_palette_crossfade.gd
func _check_palette_crossfade(t: TestSupport.Suite) -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("_palette_cross_left = 0.5"), "a palette change fades for half a second")
	t.check(main.contains("palette_tex_night"), "the old palette sits in the night slot")
	t.check(main.contains("_palette_cross_left / 0.5"), "the blend runs from the old palette to the new one")
	t.check(main.contains("reduced_motion_enabled()"), "reduced motion swaps the palette at once")

# From smoke_palette_size.gd
func _check_palette_size(t: TestSupport.Suite) -> void:
	var hexes: Array = []
	for i in 48:
		hexes.append("%02x" % i)
	var full: Array = AestheticsRuntime.reduce_ramps(hexes, 0)
	t.check(full.size() == 48, "a full palette is left alone")
	var small: Array = AestheticsRuntime.reduce_ramps(hexes, 16)
	t.check(small.size() == 16, "sixteen colours stay sixteen")
	t.check(String(small[0]) == "00", "the darkest step of the first ramp stays")
	t.check(small.has("07"), "the light end of the first ramp stays")
	var eight: Array = AestheticsRuntime.reduce_ramps(hexes, 8)
	t.check(eight.size() == 8, "eight colours stay eight")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("48 colours") and panel.contains("8 colours"), "the panel offers the sizes")

# From smoke_palette_usage.gd
func _check_palette_usage(t: TestSupport.Suite) -> void:
	var palette := Image.create(2, 1, false, Image.FORMAT_RGBA8)
	palette.set_pixel(0, 0, Color.BLACK)
	palette.set_pixel(1, 0, Color.RED)
	t.check(PaletteInspector.nearest_index(Color(0.9, 0.1, 0.1), palette) == 1, "red lands on the red slot")
	t.check(PaletteInspector.nearest_index(Color(0.05, 0.05, 0.05), palette) == 0, "a dark pixel lands on black")
	var src: String = FileAccess.get_file_as_string("res://scripts/palette_inspector.gd")
	t.check(src.contains("in this frame"), "the inspector reports how many slots the frame uses")
	t.check(src.contains("%.1f%%"), "each swatch shows how often it was used")

# From smoke_pastel_look.gd
func _check_pastel_look(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/look_pastel.gdshader")
	t.check(src.contains("0.707"), "strokes hatch on a diagonal")
	t.check(src.contains("px * 3.0"), "highlights smudge by a few pixels")
	t.check(src.contains("0.07, 0.06, 0.05"), "the darkest chalk is charcoal")
	t.check(src.contains("normalize(flow)"), "water strokes follow the current")
	t.check(src.contains("vec2(0.0, 1.0)"), "plant strokes run vertical")
	t.check(src.contains("vec2(1.0, 0.0)"), "the bed strokes run horizontal")
	t.check(src.contains("far_sat"), "chalk dusts around saturated shapes")
	t.check(src.contains("paper_kind > 2.5"), "black paper is one of the sheets")
	t.check(src.contains("look_time * 4.0"), "the hatch reseeds four times a second")
	t.check(src.contains("motion_scale"), "reduced motion holds the hatch still")
	var look: Dictionary = RenderLook.entry("pastel")
	var presets: Dictionary = look.get("presets", {})
	t.check(presets.has("fixative"), "fixative is a preset")

# From smoke_pigment_depth_tint.gd
func _check_pigment_depth_tint(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(shader.contains("uniform float depth_absorption : hint_range(0.0, 1.0) = 0.4"),
		"pigment uses the water absorption default")
	t.check(water.contains("uniform float depth_absorption : hint_range(0.0, 1.0) = 0.4"),
		"the water shader shares that default")
	t.check(shader.contains("smoothstep(0.42, 0.95, UV.y)"), "the ramp is vertical, stronger at the substrate")
	t.check(shader.contains("1.0 - depth_ramp * 0.72, 1.0 - depth_ramp * 0.32, 1.0"),
		"the tint drops red faster than blue")

# From smoke_pigment_night.gd
func _check_pigment_night(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("mix(1.0, 0.6, night * (1.0 - emissive))"),
		"night multiplies pigment gain by 0.6")
	t.check(shader.contains("vec3 indigo = vec3(0.20, 0.16, 0.48)"),
		"night pigment shifts toward indigo")
	t.check(shader.contains("night * 0.35 * (1.0 - emissive)"),
		"a lifted emissive stamp stays bright")

# From smoke_pigment_water.gd
func _check_pigment_water(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("float water = clamp(flow.a, 0.0, 1.0)"), "coverage is the water mask")
	t.check(shader.contains("strength * water"), "stamps cannot paint outside the tank")
	t.check(shader.contains("p *= water"), "each step drops pigment outside the silhouette")

# From smoke_rim_sleep.gd
func _check_rim_sleep(t: TestSupport.Suite) -> void:
	var fauna: String = FileAccess.get_file_as_string("res://shaders/fauna_mm_common.gdshaderinc")
	var leaves: String = FileAccess.get_file_as_string("res://shaders/foliage_light.gdshaderinc")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fauna.contains("rim_pow = iaq_look_id < 0.5 ? 8.0 : 2.0"), "the pixel look keeps a thin fish rim")
	t.check(leaves.contains("leaf_edge"), "a backlit leaf gets an edge")
	t.check(fauna.contains("floor(v_inst_custom.a) >= 13.5"), "sleep dulls the body")
	t.check(fish.contains("q = 14"), "sleep is the quiet level the shader reads")

# From smoke_species_card.gd
func _check_species_card(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/library_panel.gd")
	t.check(src.contains("func _show_species_card"), "a species card is filled in")
	t.check(src.contains("for i in 3:"), "the card has three chips")
	t.check(src.contains("_detail_sentence.text"), "the card has one sentence")
	t.check(src.contains("PortraitRim"), "the portrait has a rim light")
	t.check(src.contains("as_serif"), "the name stays in serif")

# From smoke_stained_glass.gd
func _check_stained_glass(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/look_stained_glass.gdshader")
	t.check(src.contains("jitter"), "seeds move toward a quiet edge")
	t.check(src.contains("1.3"), "the glass is more saturated")
	t.check(src.contains("fauna_like"), "life uses smaller cells")
	t.check(src.contains("light_through"), "bright patches shine through")
	t.check(src.contains("drift"), "water cells can drift")
	t.check(src.contains("motion_scale"), "reduced motion holds the seeds still")
	t.check(src.contains("upper"), "lead has a metallic upper edge")
	t.check(src.contains("rose_window"), "a rose window can frame the picture")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("motion_scale"), "the picture is told when motion is reduced")

# From smoke_storybook_look.gd
func _check_storybook_look(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/look_storybook.gdshader")
	t.check(src.contains("* 0.75"), "the shadow is a quarter darker")
	t.check(src.contains("-0.349"), "the shadow turns toward blue")
	t.check(src.contains("water_like > 0.5"), "water keeps no outline")
	t.check(src.contains("0.28, 0.16, 0.08"), "hardscape lines are brown")
	t.check(src.contains("blob"), "water carries a few pale shapes")
	t.check(src.contains("diamond"), "highlights can become stars")
	t.check(src.contains("px * 8.0"), "lit areas wear a soft glow")
	t.check(src.contains("gouache"), "the room is painted flat")
	t.check(src.contains("look_time * 8.0"), "the line can boil at eight frames")
	var paired: Dictionary = RenderLook.BUNDLES.get("storybook", {})
	t.check(String(paired.get("film_stock", "")) == "ghibli", "storybook pairs with the ghibli stock")

# From smoke_surface_fish.gd
func _check_surface_fish(t: TestSupport.Suite) -> void:
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("surface_fish"), "the surface knows the fish under it")
	t.check(water.contains("near_water"), "those fish tint the water")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("spawn_surface_dimple"), "each pellet rings the surface")
	var audio: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(audio.contains("set_surface_flow"), "the flow sound follows the surface")

# From smoke_ui_look.gd
func _check_ui_look(t: TestSupport.Suite) -> void:
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(theme.contains("func apply_elevation"), "shadows have one helper")
	t.check(theme.contains("ELEVATION_HUD") and theme.contains("ELEVATION_MODAL"), "three shadow levels")
	t.check(theme.contains("func apply_look"), "looks can restyle panels")
	t.check(theme.contains("PAPER_BG") and theme.contains("PAPER_INK"), "paper and ink tokens")
	t.check(theme.contains("spacing_glyph = 2"), "section headers track")
	t.check(main.contains("PanelTheme.apply_look"), "the live look restyles the UI")
	t.check(main.contains("func _fade_photo_control"), "the photo HUD fades")
	t.check(main.contains("CINEMA_CURSOR_IDLE_S: float = 3.0"), "cinema waits three seconds")
	t.check(main.contains("MOUSE_MODE_HIDDEN"), "a quiet cinema hides the cursor")

# From smoke_under_surface.gd
func _check_under_surface(t: TestSupport.Suite) -> void:
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("leaf_r"), "a floater reads as a disc from below")
	t.check(water.contains("rim"), "the disc has a bright rim")
	var bubbles: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(bubbles.contains("1.7, 0.12, 1.7"), "a bubble flattens before it pops")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("_floater_mask_pts"), "a leaf shadows the bed from above")
	var roots: String = FileAccess.get_file_as_string("res://shaders/floater_roots.gdshader")
	t.check(roots.contains("iaq_backlight"), "roots catch light from behind")

# From smoke_user_palettes.gd
func _check_user_palettes(t: TestSupport.Suite) -> void:
	t.check(AestheticsRuntime.palette_file_ok("frame_1.hex"), "a plain hex file is safe")
	t.check(not AestheticsRuntime.palette_file_ok("../secret.hex"), "a path is refused")
	t.check(AestheticsRuntime.read_hex_palette("missing.hex").is_empty(), "a missing file is empty")
	var planted: String = AestheticsRuntime.biotope_palette_key({
		"palette_name": "user:missing.hex", "tank_preset": "community",
	})
	t.equals(planted, "planted", "a missing saved palette falls back to the biotope")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("Your palettes"), "the color tab lists saved palettes")
	var share: String = FileAccess.get_file_as_string("res://scripts/tank_share.gd")
	t.check(share.contains("palette_file_ok"), "a share code only keeps a safe file name")

# From smoke_water_cycle.gd
func _check_water_cycle(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(shader.contains("uniform float water_cycle = -1.0"), "the cycle is off in the shader")
	t.check(shader.contains("chosen <= 2"), "only three water slots rotate")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(cfg.contains("var water_palette_cycle: bool = false"), "the option defaults off")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("_water_cycle_t < 0.4"), "the colours step every 0.4 s")
	t.check(main.contains("reduced_motion_enabled()"), "reduced motion keeps the water still")

# From smoke_water_potato.gd
func _check_water_potato(t: TestSupport.Suite) -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var at: int = world.find("var low_tier")
	var body: String = world.substr(at, 2200)
	t.check(at >= 0, "the water pass knows the tier")
	t.check(body.contains("shimmer = 0.0"), "heater shimmer is off on the low tier")
	t.check(body.contains("cone = 0.0"), "the cloudy beam is off on the low tier")
	t.check(body.contains("mirror = 0.0"), "the underside mirror is off on the low tier")

# From smoke_water_wash.gd
func _check_water_wash(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("uniform float water_wash_thin : hint_range(0.0, 1.0) = 0.35"),
		"the wash thins to 0.35 by default")
	t.check(shader.contains("density *= mix(1.0, water_wash_thin, clamp(water_like, 0.0, 1.0));"),
		"only the water's own density is thinned")
	var pig := shader.find("pigment_gain > 0.001")
	var thin := shader.find("water_wash_thin, clamp(water_like")
	t.check(thin >= 0 and pig > thin, "the pale wash is in place before the pigment is added")

# From smoke_waterline.gd
func _check_waterline(t: TestSupport.Suite) -> void:
	var glass: String = FileAccess.get_file_as_string("res://shaders/glass.gdshader")
	t.check(glass.contains("mineral_line"), "the glass can show a dry line")
	var visuals: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(visuals.contains("tank_age_days"), "the line grows as the tank is kept")
	t.check(visuals.contains("condensation = maxf"), "a lid fogs the glass")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("lid_reflect * 0.45"), "a lid quiets the sky reflection")
	t.check(world_src.contains("_push_surface_dimple"), "rain can ring an open surface")

# From smoke_window_sun.gd
func _check_window_sun(t: TestSupport.Suite) -> void:
	var glass: String = FileAccess.get_file_as_string("res://shaders/glass.gdshader")
	t.check(glass.contains("uniform float window_sun"), "the glass can take morning sun")
	t.check(glass.contains("smoothstep(0.4, -1.2, world_pos.z)"), "the warmth comes from the window side")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world.contains("set_shader_parameter(\"window_sun\""), "the room sets the morning sun")
	t.check(world.contains("smoothstep(0.04, 0.16, phase)"), "it rises in the morning")

# From smoke_woodblock_look.gd
func _check_woodblock_look(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://shaders/look_woodblock.gdshader")
	t.check(src.contains("bokashi"), "water carries a printed gradient")
	t.check(src.contains("ink_vermilion"), "the plate snaps to named inks")
	t.check(src.contains("across / 10.0"), "current lines are ten pixels apart")
	t.check(src.contains("hook"), "the surface can grow wave claws")
	t.check(src.contains("scallop"), "fish carry a faint scale pattern")
	t.check(src.contains("paper_age"), "the paper can age")
	var finish: String = FileAccess.get_file_as_string("res://shaders/look_woodblock_finish.gdshader")
	t.check(finish.contains("0.04"), "grain stays within two percent")
	t.check(RenderLook.WOODBLOCK_INKS.size() == 8, "there are eight woodblock inks")
	t.check(RenderLook.uses_finish_pass("woodblock"), "grain has a finish pass")
