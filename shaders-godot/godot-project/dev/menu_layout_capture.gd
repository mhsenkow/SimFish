extends SceneTree

var _viewport := SubViewport.new()

# Run through scripts/dev_run.sh; fixture slots live only in its scratch data.
# MENU_CAPTURE_QUICK=1 captures one size without loading the full catalogue.
func _initialize() -> void:
	await process_frame
	root.get_node("TankConfig").set("capture_mode", true)
	var prefs := ConfigFile.new()
	prefs.set_value("app", "first_launch_done", true)
	prefs.save("user://global_prefs.cfg")
	var saves: Node = root.get_node("TankSaves")
	for title in ["Quiet Garden", "Iwagumi stone garden", "A very long aquarium name with a thriving shrimp colony"]:
		var slot: int = saves.new_tank(title)
		var photo: String = OS.get_environment("MENU_CAPTURE_THUMB")
		if title == "Quiet Garden" and not photo.is_empty():
			var img: Image = preload("res://scripts/tank_thumbnail.gd").load_image(photo)
			preload("res://scripts/tank_thumbnail.gd").save_image(img, saves.thumbnail_path(slot))
		elif title == "Iwagumi stone garden" and not photo.is_empty():
			# Shelf-only fixture: visited legacy slot lacking a thumbnail.
			saves.write_text_atomic(saves.state_path(slot), '{"sim":{}}')
	var out: String = OS.get_environment("MENU_CAPTURE_OUT")
	if out.is_empty():
		out = OS.get_environment("GODOT_DEV_OUT_ROOT") + "/menu"
	DirAccess.make_dir_recursive_absolute(out)
	# The cold-start name card would cover the first shelf shots.
	Engine.set_meta(&"walstad_title_shown", true)
	var menu: Control = load("res://tank_menu.tscn").instantiate()
	# Keep the layout independent of the desktop's fullscreen size and DPI.
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.size = Vector2i(1152, 648)
	root.add_child(_viewport)
	_viewport.add_child(menu)
	var quick: bool = OS.get_environment("MENU_CAPTURE_QUICK") == "1"
	var sizes: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(900, 600), Vector2i(390, 844)]
	if OS.get_environment("MENU_CAPTURE_PHONE_ONLY") == "1":
		sizes = [Vector2i(390, 844)]
	elif quick:
		sizes = [Vector2i(1152, 648)]
	for dimensions in sizes:
		_viewport.size = dimensions
		await _settle()
		await _capture(out, "shelf_%dx%d" % [dimensions.x, dimensions.y])
		var picker: Control = load("res://scripts/scenario_picker.gd").new()
		menu.add_child(picker)
		await _settle()
		await _capture(out, "templates_%dx%d" % [dimensions.x, dimensions.y])
		for button in picker.find_children("*", "Button", true, false):
			if button.toggle_mode and button.text == "ⓘ":
				button.button_pressed = true
				await _settle()
				await _capture(out, "template_details_%dx%d" % [dimensions.x, dimensions.y])
				button.button_pressed = false
				break
		if not quick:
			picker.call("_toggle_browse_all")
			await _settle()
			await _capture(out, "all_templates_%dx%d" % [dimensions.x, dimensions.y])
		picker.free()
		menu.get_node("Scroll").hide()
		menu.get_node("EmptyHero").show()
		menu.call("_build_empty_hero")
		menu.call("_apply_responsive_layout")
		await _settle()
		await _capture(out, "empty_%dx%d" % [dimensions.x, dimensions.y])
		menu.call("_refresh")
	_viewport.free()
	quit()

func _settle() -> void:
	for i in 8:
		await process_frame
	await create_timer(0.3).timeout

func _capture(out: String, label: String) -> void:
	# An obscured window may never emit frame_post_draw. Draw on demand
	# and keep the following UI rebuild outside the render callback.
	await process_frame
	RenderingServer.force_draw(false)
	var frame := _viewport.get_texture().get_image()
	if frame.get_size() != _viewport.size:
		push_error("Menu capture size mismatch: expected %s, got %s" % [
			_viewport.size, frame.get_size()])
		quit(1)
		return
	var err := frame.save_png(out + "/" + label + ".png")
	if err != OK:
		push_error("[menu_capture] %s: %s" % [label, error_string(err)])
		quit(1)
		return
	print("[menu_capture] ", label)
