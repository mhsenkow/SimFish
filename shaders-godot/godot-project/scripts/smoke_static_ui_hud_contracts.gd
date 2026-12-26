extends SceneTree

# QA-027 — Consolidated static source-contract suite (30 checks batched).
# Reduces redundant Godot process boots while preserving every static assertion
# under TestSupport.Suite.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_static_ui_hud_contracts")
	_check_adopt_swim(t)
	_check_album_metrics(t)
	_check_album_wipe(t)
	_check_calendar(t)
	_check_camera_presets(t)
	_check_camera_views(t)
	_check_chip_attention(t)
	_check_chip_tooltip(t)
	_check_guardrails(t)
	_check_guide_voice(t)
	_check_hover_marks(t)
	_check_hover_name(t)
	_check_journal_card(t)
	_check_library_filters(t)
	_check_lineage_portrait(t)
	_check_living_cards(t)
	_check_photo_lens(t)
	_check_photo_notes(t)
	_check_photo_stamps(t)
	_check_pixel_grid(t)
	_check_room_cards(t)
	_check_settings_search(t)
	_check_shelf_feature(t)
	_check_shelf_rename(t)
	_check_shelf_room(t)
	_check_sound_cue(t)
	_check_title_card(t)
	_check_toast_style(t)
	_check_ui_sfx(t)
	_check_ui_units(t)
	quit(t.finish())


# From smoke_adopt_swim.gd
func _check_adopt_swim(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/adopt_panel.gd")
	t.check(not src.contains("tank_preview.gdshader"), "the colours are not hidden behind a water tile")
	t.check(src.contains("for i in 3:"), "there are three candidates")
	t.check(src.contains("\"base_color\"") and src.contains("\"accent_color\"") and src.contains("\"tail_color\""),
		"body, accent and tail each get a swatch")

# From smoke_album_metrics.gd
func _check_album_metrics(t: TestSupport.Suite) -> void:
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("func _note_album_pair"), "the album can pair two photos")
	t.check(main_src.contains("_then_now.png"), "the pair is its own picture")
	var audio: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(audio.contains("_cached_room_kind = _room_kind"), "room tone is copied before the music thread")
	t.check(audio.contains("_cached_rain"), "rain is copied before the music thread")
	var img := Image.create(12, 9, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.4, 0.8))
	var report: Dictionary = FrameMetrics.read(img)
	t.check(report.has("edge_density"), "a frame reports edge density")
	t.check(report.has("sat_top") and report.has("sat_mid") and report.has("sat_bed"),
		"a frame reports saturation in three bands")
	var looks: String = FileAccess.get_file_as_string("res://scripts/render_look.gd")
	t.check(looks.contains("Fine type is harder to read."), "a hard look says so")

# From smoke_album_wipe.gd
func _check_album_wipe(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("func _open_photo_album"), "the album can open")
	t.check(src.contains("user://captures"), "it reads saved photos")
	t.check(src.contains("album_first"), "the first photo can pair with now")
	t.check(src.contains("color:a"), "leaving the tank washes through water")

# From smoke_calendar.gd
func _check_calendar(t: TestSupport.Suite) -> void:
	var full: float = WorldAtmosphere.moon_illumination(0.5, true)
	var new_moon: float = WorldAtmosphere.moon_illumination(0.02, true)
	var plain: float = WorldAtmosphere.moon_illumination(0.5, false)
	t.check(full > plain, "a full moon is brighter")
	t.check(new_moon < plain * 0.5, "a new moon is darker")
	t.check(WorldAtmosphere.is_full_moon(0.5), "mid phase is full")
	t.check(WorldAtmosphere.is_new_moon(0.01), "the dark edge is new")
	t.check(WorldAtmosphere.solstice_note(6, 21).contains("longest"), "June names the long day")
	t.check(WorldAtmosphere.solstice_note(12, 21).contains("shortest"), "December names the short day")
	t.check(WorldAtmosphere.solstice_note(6, 20) == "", "the day beside it is ordinary")
	t.check(WorldAtmosphere.spring_bloom_week("spring", 3), "the first week of spring blooms")
	t.check(not WorldAtmosphere.spring_bloom_week("spring", 20), "the rest of spring is itself")
	t.check(WorldAtmosphere.keeper_birthday(3, 14, "3-14"), "a set date is the keeper's day")
	t.check(not WorldAtmosphere.keeper_birthday(3, 15, "3-14"), "the next day is not")
	t.check(WorldAtmosphere.solstice_note(6, 21) != "" and not WorldAtmosphere.solstice_note(6, 21).contains("remove"),
		"a calendar note adds a line and takes nothing")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("_stir_full_moon"), "a full moon wakes a few fish")
	t.check(world_src.contains("autumn") and world_src.contains("leaf"), "autumn drops a leaf in blackwater")
	t.check(world_src.contains("Winter") or world_src.contains("winter_lights"), "winter can string a few lights")
	t.check(world_src.contains("hundred days"), "the hundredth day is written down")

# From smoke_camera_presets.gd
func _check_camera_presets(t: TestSupport.Suite) -> void:
	var wide: float = CameraController.fov_for_focal_mm(24.0)
	var normal: float = CameraController.fov_for_focal_mm(50.0)
	var tele: float = CameraController.fov_for_focal_mm(85.0)
	t.check(wide > normal and normal >= tele, "longer lenses see a narrower field")
	t.in_range(CameraController.fov_for_focal_mm(35.0), 36.0, 40.0, "35 mm is a natural lens")
	t.check(tele >= 20.0, "the longest lens stays inside the camera's fov floor")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("\"corner\"") and src.contains("\"macro\"") and src.contains("\"room\""),
		"corner, macro, and room presets exist")
	t.check(src.contains("_glide_camera_to"), "presets glide instead of cutting")
	t.check(src.contains("_camera_views_open"), "number keys drive presets while the views panel is open")

# From smoke_camera_views.gd
func _check_camera_views(t: TestSupport.Suite) -> void:
	var cam: String = FileAccess.get_file_as_string("res://scripts/camera_controller.gd")
	var panel: String = FileAccess.get_file_as_string("res://scripts/camera_views_panel.gd")
	t.check(cam.contains("SCENARIO_HERO"), "scenarios have a hero angle")
	t.check(cam.contains("valli_jungle"), "a jungle tank has its own angle")
	t.check(panel.contains("func _refresh_slot_thumbs"), "saved views draw a thumbnail")
	t.check(panel.contains("_slot_thumbs"), "each slot has a picture")

# From smoke_chip_attention.gd
func _check_chip_attention(t: TestSupport.Suite) -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("func _paint_chip_chrome"), "chip colour is painted on demand")
	t.check(main.contains("_paint_chip_chrome(chip, warn or critical)"), "colour appears only when attention is needed")
	t.check(main.contains("func _chip_idle_border"), "a calm chip uses a neutral edge")
	t.check(main.contains("set_meta(\"icon_label\""), "each chip keeps an icon beside the value")

# From smoke_chip_tooltip.gd
func _check_chip_tooltip(t: TestSupport.Suite) -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var body: String = main.substr(main.find("func _chip_tooltip"))
	body = body.substr(0, body.find("func _chip_shape_glyph"))
	var keys: PackedStringArray = ["state", "mood", "water", "alert", "fish", "shrimp", "snails", "flora", "morphs"]
	for key in keys:
		var at: int = body.find("\"%s\":" % key)
		var line: String = body.substr(at, 180)
		t.check(line.contains("This is") or line.contains("Something in"), "%s states the reading" % key)
		t.check(line.contains("Tap "), "%s says what to do" % key)

# From smoke_guardrails.gd
func _check_guardrails(t: TestSupport.Suite) -> void:
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var ladder_at: int = main_src.find("ADAPTIVE_LADDER")
	var ladder: String = main_src.substr(ladder_at, 180)
	var finish: int = ladder.find("finish_pass")
	var pigment: int = ladder.find("pigment_field")
	var lite: int = ladder.find("lite_look")
	var potato: int = ladder.find("pixel_potato")
	t.check(finish >= 0 and pigment > finish and lite > pigment and potato > lite,
		"the ladder is finish, pigment, lite, potato")
	t.check(main_src.contains("warm_passes"), "looks are warmed with the shaders")
	var saver_at: int = main_src.find("func _apply_battery_saver_visuals")
	var saver_end: int = main_src.find("\nfunc ", saver_at + 1)
	var saver: String = main_src.substr(saver_at, maxi(saver_end - saver_at, 1200))
	t.check(saver.find("bloom_strength") < saver.find("look_id !="),
		"battery saver drops the finish pass before it returns")
	t.check(saver.contains("_bind_look_pass(look_id, look_tier)"),
		"turning saver off restores the look pass")
	t.check(not main_src.contains("_pigment_field.visible"),
		"PigmentField is a Node — park it with apply_tier, not visible")
	t.check(main_src.contains("int(_pigment_field.call(\"tier\")) >= 2"),
		"a parked pigment field zeroes pigment_gain")
	t.check(main_src.contains("calm_mode"), "calm mode is a switch")
	t.check(main_src.contains("stir_easy"), "stirring does not require holding Ctrl")
	var look_src: String = FileAccess.get_file_as_string("res://scripts/render_look.gd")
	t.check(look_src.contains("func warm_passes"), "each look pass can be loaded ahead")

# From smoke_guide_voice.gd
func _check_guide_voice(t: TestSupport.Suite) -> void:
	var guide: String = FileAccess.get_file_as_string("res://scripts/walkthrough.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(guide.contains("tooltip_panel_stylebox"), "the guide uses tooltip chrome")
	t.check(guide.contains("SoftPointer"), "a soft pointer sits on the step")
	t.check(guide.contains("func _one_sentence"), "each step is one sentence")
	t.check(main.contains("func _place_coachmark"), "a tip sits near its control")
	t.check(main.contains("coachmarks_seen"), "a tip can be dismissed for good")
	t.check(main.contains("modulate:a\", 1.0, 0.22"), "a tip fades in")

# From smoke_hover_marks.gd
func _check_hover_marks(t: TestSupport.Suite) -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(not main.contains("set_custom_mouse_cursor"), "the system arrow is never replaced")
	t.check(main.contains("Input.CURSOR_DRAG"), "a drag uses a grab hand")
	t.check(main.contains("Input.CURSOR_POINTING_HAND"), "a creature under the pointer can be clicked")
	t.check(main.contains("\"○\""), "hunger has a mark")
	t.check(main.contains("\"☾\""), "sleep has a mark")
	t.check(main.contains("\"♥\""), "courting has a mark")
	t.check(main.contains("\"+\""), "illness has a mark")

# From smoke_hover_name.gd
func _check_hover_name(t: TestSupport.Suite) -> void:
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("func _tick_hover_name"), "hover names are ticked")
	t.check(main.contains("_hover_name_dwell < 0.4"), "the name waits 0.4 seconds")
	t.check(main.contains("species_id"), "a plant uses its species")
	t.check(main.contains("style_hover_name_label") or main.contains("font_outline_color"), "the tag has a faint outline")
	t.check(main.contains("_creature_display_name(node)"), "a fish uses its name")

# From smoke_journal_card.gd
func _check_journal_card(t: TestSupport.Suite) -> void:
	var chronicle: String = FileAccess.get_file_as_string("res://scripts/chronicle_panel.gd")
	var mind: String = FileAccess.get_file_as_string("res://scripts/mind_panel.gd")
	t.check(not chronicle.contains("tank_preview.gdshader"), "a chapter has no stand-in picture")
	t.check(not chronicle.contains("func _first_sentence"), "the opening line is not repeated above the title")
	t.check(mind.contains("func _fill_mind_card"), "the mind panel has a card")
	t.check(mind.contains("for _i in 3:"), "the mind card has three chips")

# From smoke_library_filters.gd
func _check_library_filters(t: TestSupport.Suite) -> void:
	var lib: String = FileAccess.get_file_as_string("res://scripts/library_panel.gd")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	var toast: String = FileAccess.get_file_as_string("res://scripts/toast.gd")
	t.check(lib.contains("\"Warm\", \"Small\", \"Calm\""), "three filter chips")
	t.check(lib.contains("func _entry_matches_trait"), "a chip can narrow the list")
	t.check(theme.contains("modulate:a\", 1.0 if open else 0.0, 0.08"), "a quiet panel only fades")
	t.check(toast.contains("0.12 if AccessibilityRuntime.reduced_motion_enabled()"), "a quiet toast fades sooner")

# From smoke_lineage_portrait.gd
func _check_lineage_portrait(t: TestSupport.Suite) -> void:
	var tree: String = FileAccess.get_file_as_string("res://scripts/lineage_tree_view.gd")
	var creator: String = FileAccess.get_file_as_string("res://scripts/creature_creator.gd")
	t.check(tree.contains("func _portrait_color"), "each name has a portrait colour")
	t.check(tree.contains("draw_circle(spot, 7.0"), "the portrait is drawn on the tree")
	var fish: Color = LineageTreeView._portrait_color({"organism_type": "fish"})
	var plant: Color = LineageTreeView._portrait_color({"organism_type": "plant"})
	t.check(fish != plant, "a fish and a plant do not share a portrait")
	t.check(creator.contains("func _nearest_palette"), "colours snap to a palette")
	t.check(creator.contains("_on_param_changed()"), "the live preview still updates")

# From smoke_living_cards.gd
func _check_living_cards(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/tank_preview.gdshader")
	t.check(shader.contains("uniform float photo_mix"), "a photo can sit in the water shader")
	t.check(shader.contains("texture(TEXTURE, UV)"), "the card uses its thumbnail")
	t.check(shader.contains("uniform float shimmer_speed = 1.0"), "the shader default stays calm")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(menu.contains("func _living_photo"), "a saved card gets the living photo")
	t.check(menu.contains("photo_mix"), "the photo is mixed in")

# From smoke_photo_lens.gd
func _check_photo_lens(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(shader.contains("uniform float tilt_shift"), "miniature blur stays off until asked")
	t.check(shader.contains("uniform float photo_fringe"), "the fringe stays off until asked")
	t.check(main.contains("\"Room\""), "a photo can hide the room")
	t.check(main.contains("\"Specks\""), "a photo can hide the specks")
	t.check(main.contains("_photo_lens_toggle"), "miniature and fringe are photo controls")

# From smoke_photo_notes.gd
func _check_photo_notes(t: TestSupport.Suite) -> void:
	var stamp: String = FileAccess.get_file_as_string("res://shaders/look_stamp.gdshaderinc")
	t.check(stamp.contains("uniform float stamp_measure = 0.0"), "measure stays off")
	t.check(stamp.contains("uniform float stamp_labels = 0.0"), "labels stay off")
	t.check(stamp.contains("letter == 35"), "litre digits have glyphs")
	var cy: String = FileAccess.get_file_as_string("res://shaders/look_cyanotype.gdshader")
	t.check(cy.contains("measure_marks("), "cyanotype draws the notes")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("look_id == \"cyanotype\""), "notes are only the cyanotype look")
	t.check(main.contains("tr(\"Measure\")"), "photo mode offers the measure option")
	t.check(main.contains("tr(\"Labels\")"), "photo mode offers specimen labels")

# From smoke_photo_stamps.gd
func _check_photo_stamps(t: TestSupport.Suite) -> void:
	var stamp: String = FileAccess.get_file_as_string("res://shaders/look_stamp.gdshaderinc")
	t.check(stamp.contains("uniform float stamp_seal = 0.0"), "seal is off until photo mode")
	t.check(stamp.contains("uniform float stamp_title = 0.0"), "cartouche is off until photo mode")
	t.check(stamp.contains("glyph_bits"), "initials are drawn as letters")
	var ink: String = FileAccess.get_file_as_string("res://shaders/look_watercolor_finish.gdshader")
	t.check(ink.contains("stamp_marks("), "ink finish draws the seal")
	var wood: String = FileAccess.get_file_as_string("res://shaders/look_woodblock_finish.gdshader")
	t.check(wood.contains("stamp_marks("), "woodblock finish draws the title")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("look_id == \"ink\""), "the seal is only the ink look")
	t.check(main.contains("look_id == \"woodblock\""), "the cartouche is only woodblock")

# From smoke_pixel_grid.gd
func _check_pixel_grid(t: TestSupport.Suite) -> void:
	var shader: String = FileAccess.get_file_as_string("res://shaders/pixel_grid.gdshader")
	t.check(shader.contains("fract(texel)"), "the grid follows pixel borders")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("_display_pixel_scale() >= 4.0"), "the grid waits for a 4x picture")
	t.check(main.contains("tr(\"Grid\")"), "photo mode offers the grid")
	t.check(main.contains("_photo_grid: bool = false"), "the grid starts off")

# From smoke_room_cards.gd
func _check_room_cards(t: TestSupport.Suite) -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var panel: String = FileAccess.get_file_as_string("res://scripts/settings_panel.gd")
	t.check(world.contains("night_only"), "a dark night can drop the room fill")
	t.check(world.contains("lerpf(0.012, 0.0, night_only)"), "the room floor goes out")
	t.check(panel.contains("func _select_environment_card"), "a room card can be chosen")
	t.check(panel.contains("func _room_swatch"), "each room has a colour picture")
	t.check(panel.contains("ENVIRONMENT_PRESETS.keys()"), "the picker walks every room")

# From smoke_settings_search.gd
func _check_settings_search(t: TestSupport.Suite) -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(src.contains("SettingsSearch"), "the render panel has a search field")
	t.check(src.contains("_tag_search(_palette_check, \"palette\")"), "palette rows carry the word")
	t.check(src.contains("_tag_search(palette_body.get_child(palette_body.get_child_count() - 1), \"dither\")"), "dither rows carry the word")
	t.check(src.contains("_tag_search(_crt_mode_option, \"crt\")"), "CRT rows carry the word")
	t.check(src.contains("func _search_hit"), "a query hides rows that do not match")

# From smoke_shelf_feature.gd
func _check_shelf_feature(t: TestSupport.Suite) -> void:
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	var stack: String = FileAccess.get_file_as_string("res://scripts/toast_stack.gd")
	t.check(cfg.contains("var minimal_hud: bool = false"), "minimal HUD is a setting")
	t.check(main.contains("func _minimal_hud_hidden"), "the HUD can stay off the glass")
	t.check(main.contains("36.0"), "it returns at the screen edge")
	t.check(not menu.contains("featured"), "the latest tank is not enlarged")
	t.check(stack.contains("Vector2(0.92, 0.92)"), "older toasts compress")
	t.check(stack.contains("MAX_VISIBLE: int = 3"), "at most three toasts stay up")

# From smoke_shelf_rename.gd
func _check_shelf_rename(t: TestSupport.Suite) -> void:
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	var icons: String = FileAccess.get_file_as_string("res://scripts/ui_icons.gd")
	t.check(icons.contains("func menu_glyph"), "menu glyphs stay compact for icon buttons")
	t.check(menu.contains("menu_glyph(\"edit\")"), "rename uses a pencil glyph")
	t.check(menu.contains("menu_glyph(\"duplicate\")"), "duplicate is an icon button")
	t.check(menu.contains("menu_glyph(\"delete\")"), "delete is an icon button")
	t.check(menu.contains("CURSOR_IBEAM"), "the title invites typing")
	t.check(menu.contains("Click to rename"), "the title explains the gesture")
	t.check(menu.contains("KEY_ESCAPE"), "Escape cancels an inline rename")
	t.check(menu.contains("func _sync_rename_hint"), "hover reveals the pencil")
	t.check(menu.contains("MOUSE_FILTER_IGNORE"), "an idle pencil does not steal clicks")
	t.check(menu.contains("hint.visible = hovered"), "desktop hides the pencil off-hover")
	t.check(not menu.contains("make_ghost_button(UiIcons.menu_label(\"edit\"))"),
		"rename is no longer a permanent text link")
	t.check(not menu.contains("make_ghost_button(UiIcons.menu_label(\"duplicate\"))"),
		"duplicate is no longer a text ghost")

# From smoke_shelf_room.gd
func _check_shelf_room(t: TestSupport.Suite) -> void:
	var night: Color = PanelTheme.shelf_light(2)
	var day: Color = PanelTheme.shelf_light(12)
	var dawn: Color = PanelTheme.shelf_light(7)
	t.check(night.get_luminance() < day.get_luminance(), "night is darker than day")
	t.check(dawn.r > dawn.b, "dawn is warm")
	t.check(is_equal_approx(PanelTheme.shelf_light(14).r, PanelTheme.SHELF_BG.r), "midday keeps the usual shelf")
	t.check(day.b > day.g and day.g > day.r, "daylight has a cool shelf background")
	t.equals(PanelTheme.shelf_light(-1), PanelTheme.shelf_light(23), "negative hours wrap to the prior evening")
	t.equals(PanelTheme.shelf_light(31), dawn, "shelf lighting repeats daily")
	var dusk: Color = PanelTheme.shelf_light(19)
	var late: Color = PanelTheme.shelf_light(21)
	t.check(night.get_luminance() < late.get_luminance() and late.get_luminance() < dusk.get_luminance(),
		"the shelf dims gradually after dusk")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(menu.contains("make_page_background"), "the shelf uses the page background")
	t.check(not menu.contains("ShelfLip"), "no dark band sits across the bottom of the window")
	t.check(menu.contains("func _card_facts"), "a card lists species and health")
	t.check(menu.contains("capitalize()"), "species read as names, not codes")
	t.check(menu.contains("plus.text = \"+\""), "a new tank is a plus")

# From smoke_sound_cue.gd
func _check_sound_cue(t: TestSupport.Suite) -> void:
	var audio: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(audio.contains("func _show_cue_twin"), "a sound can ask for a picture")
	t.check(audio.contains("\"birth\": \"A birth\""), "a birth is named")
	t.check(audio.contains("\"death\": \"A farewell\""), "a death is named")
	t.check(audio.contains("\"eat\": \"Feeding\""), "feeding is named")
	t.check(main.contains("func show_sound_cue"), "the tank shows that word")

# From smoke_title_card.gd
func _check_title_card(t: TestSupport.Suite) -> void:
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var lib: String = FileAccess.get_file_as_string("res://scripts/library_panel.gd")
	t.check(menu.contains("walstad loom"), "the title says the name")
	t.check(menu.contains("tween_interval(2.0)"), "it holds for two seconds")
	t.check(menu.contains("func _dismiss_title_card"), "a click or a key skips it")
	t.check(menu.contains("shimmer_speed"), "the title sits on slow water")
	t.check(main.contains("The sand is bare"), "an empty tank says so")
	t.check(lib.contains("Close and watch the tank"), "an empty library has a button")

# From smoke_toast_style.gd
func _check_toast_style(t: TestSupport.Suite) -> void:
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("0.78"), "the toast fill is translucent")
	t.check(theme.contains("set_corner_radius_all(CORNER_PANEL)"), "the toast is rounded")
	var made: Toast = Toast.create({"title": "Fed", "icon": "●", "body": "The school came up."})
	var row := made.get_child(0) as HBoxContainer
	t.check(row != null, "the toast has a row")
	if row == null:
		made.free()
		quit(t.finish())
		return
	var mark := row.get_node_or_null("ToastIcon") as Label
	t.check(mark != null and mark.text == "●" and mark.get_index() == 0, "the icon sits on the left")
	var title_line := ""
	var vb := row.get_child(1)
	for child in vb.get_children():
		if child is Label and String((child as Label).text) == "Fed":
			title_line = "Fed"
			t.check((child as Label).autowrap_mode == TextServer.AUTOWRAP_OFF, "the title stays one line")
	t.check(title_line == "Fed", "the title is not glued to the icon")
	made.free()

# From smoke_ui_sfx.gd
func _check_ui_sfx(t: TestSupport.Suite) -> void:
	var sfx: GDScript = load("res://scripts/ui_sfx.gd") as GDScript
	t.check(sfx != null, "ui_sfx.gd loads")
	if sfx == null:
		quit(t.finish())
		return
	for kind in ["press", "hover", "toggle_on", "toggle_off", "open", "close", "error", "tick", "shutter", "look", "chime_info", "chime_good", "chime_care"]:
		var wav: AudioStreamWAV = sfx.make_stream(kind)
		t.check(wav != null and wav.data.size() > 32, "%s has a short sample" % kind)
	var press: AudioStreamWAV = sfx.make_stream("press")
	var err: AudioStreamWAV = sfx.make_stream("error")
	t.check(err.data.size() > press.data.size(), "an error tone lasts longer than a click")
	var src: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(src.contains("_wire_ui_button"), "buttons share one click")
	t.check(src.contains("play(\"tick\")"), "sliders tick")
	var buses: String = FileAccess.get_file_as_string("res://default_bus_layout.tres")
	t.check(buses.contains("&\"UI\""), "there is a UI bus")
	var help: String = FileAccess.get_file_as_string("res://scripts/onboarding_legibility.gd")
	t.check(help.contains("Photo mode"), "help lists the photo keys")

# From smoke_ui_units.gd
func _check_ui_units(t: TestSupport.Suite) -> void:
	var joined: String = PanelTheme.with_unit("0.12", "ppm")
	t.check(joined == "0.12" + PanelTheme.THIN_SPACE + "ppm", "ppm keeps a thin space")
	t.check(PanelTheme.THIN_SPACE == "\u2009", "the space is a thin space")
	var row: Dictionary = OnboardingLegibility.chemistry_row("nh3", 0.12, {})
	t.check(String(row.get("text", "")).contains(PanelTheme.with_unit("0.12", "ppm")), "chemistry uses it")
	t.check(is_equal_approx(Toast.RISE_PX, 8.0), "toasts rise 8 px")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("if show_toast and _cinema_active"), "cinema quiets ordinary toasts")
