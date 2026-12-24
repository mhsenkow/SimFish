extends SceneTree

# A dense settings section grows a die. Pressing it changes the face and the values.


func _dice_in(node: Node) -> Button:
	for child in node.get_children():
		if String(child.name) == "ExploreDice" and child is Button:
			return child
	return null


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_explore_dice")
	var dense := VBoxContainer.new()
	dense.add_child(PanelTheme.make_section("Palette"))
	var sliders: Array[HSlider] = []
	for _i in 4:
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = 0.2
		dense.add_child(slider)
		sliders.append(slider)
	var sparse := VBoxContainer.new()
	sparse.add_child(PanelTheme.make_section("Camera"))
	var lone := HSlider.new()
	lone.min_value = 0.0
	lone.max_value = 1.0
	lone.value = 0.4
	sparse.add_child(lone)
	# A die ignores presses until it is in the tree, and root only joins it
	# after _initialize yields.
	await process_frame
	root.add_child(dense)
	root.add_child(sparse)
	PanelTheme.arm_explore_sections(dense)
	PanelTheme.arm_explore_sections(sparse)
	var dice := _dice_in(dense.get_child(0))
	t.check(dice != null, "four controls earn a die in the header")
	t.check(_dice_in(sparse.get_child(0)) == null,
		"a single slider does not earn a die")
	var before := PackedFloat32Array()
	for slider in sliders:
		before.append(slider.value)
	var face_before := int(dice.get("face"))
	dice.pressed.emit()
	t.check(int(dice.get("face")) != face_before, "the die shows a new face")
	var moved := false
	for i in sliders.size():
		if not is_equal_approx(sliders[i].value, before[i]):
			moved = true
	t.check(moved, "rolling changes at least one value in the section")
	dense.free()
	sparse.free()
	quit(t.finish())
