extends SceneTree
# Dev utility (relocated from scripts/smoke_capture_frame.gd per QA-008):
# Boot main.tscn in capture_mode and dump raw SubViewport + final Display textures.
# Run via scripts/dev_run.sh --path shaders-godot/godot-project --script res://dev/capture_frame.gd

func _initialize() -> void:
	await process_frame
	var cfg: Node = root.get_node_or_null("TankConfig")
	if cfg != null:
		cfg.set("capture_mode", true)
	var packed := load("res://main.tscn") as PackedScene
	if packed == null:
		push_error("[capture_frame] main.tscn missing")
		quit(1)
		return
	var main := packed.instantiate()
	root.add_child(main)
	for _i in 120:
		await process_frame
	var out_dir: String = OS.get_environment("CAPTURE_FRAME_OUT").strip_edges()
	if out_dir.is_empty():
		out_dir = ProjectSettings.globalize_path("user://capture_frame")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sv := main.get_node_or_null("SubViewport") as SubViewport
	if sv != null:
		var img: Image = sv.get_texture().get_image()
		if img != null:
			img.save_png(out_dir.path_join("capture_raw.png"))
			print("[capture_frame] raw ", img.get_size(),
				" center=", img.get_pixel(img.get_width() >> 1, img.get_height() >> 1))
	var display := main.get_node_or_null("Display") as TextureRect
	if display != null and display.texture != null:
		var dimg: Image = display.texture.get_image()
		if dimg != null:
			dimg.save_png(out_dir.path_join("capture_post.png"))
			print("[capture_frame] post ", dimg.get_size(),
				" center=", dimg.get_pixel(dimg.get_width() >> 1, dimg.get_height() >> 1))
	var root_img: Image = root.get_viewport().get_texture().get_image()
	if root_img != null:
		root_img.save_png(out_dir.path_join("capture_window.png"))
		print("[capture_frame] window ", root_img.get_size())
	quit(0)
