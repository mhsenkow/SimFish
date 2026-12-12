extends SceneTree

# VISUAL_TRUTH #440 — Tab / ui_focus_next chains do not dead-end on broken NodePaths,
# spin on accidental self-loops, or revisit controls in one forward walk.


const _FOCUS_PATH_PROPS: PackedStringArray = [
	"focus_next",
	"focus_previous",
	"focus_neighbor_left",
	"focus_neighbor_right",
	"focus_neighbor_top",
	"focus_neighbor_bottom",
]

const _PANEL_SCRIPTS: PackedStringArray = [
	"notifications_panel.gd",
	"adopt_panel.gd",
	"library_panel.gd",
]


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ui_focus")
	await process_frame
	_run_synthetic_harness(t)
	_inspect_panel_focus_setup(t)
	PanelTheme.set_couch_focus(true)
	await _audit_live_panel(t, NotificationsPanel.new(), "notifications", Callable())
	var adopt_script: Script = load("res://scripts/adopt_panel.gd") as Script
	await _audit_live_panel(t, adopt_script.new() as Control, "adopt",
		func(p: Control) -> void: p.call("toggle"))
	var library_script: Script = load("res://scripts/library_panel.gd") as Script
	await _audit_live_panel(t, library_script.new() as Control, "library",
		func(p: Control) -> void:
			p.visible = true
			p.show())
	PanelTheme.set_couch_focus(false)
	quit(t.finish())


func _run_synthetic_harness(t: TestSupport.Suite) -> void:
	var host := VBoxContainer.new()
	host.name = "FocusHarness"
	var a := Button.new()
	a.name = "A"
	a.text = "A"
	a.focus_mode = Control.FOCUS_ALL
	var b := Button.new()
	b.name = "B"
	b.text = "B"
	b.focus_mode = Control.FOCUS_ALL
	var field := LineEdit.new()
	field.name = "Field"
	field.focus_mode = Control.FOCUS_NONE
	host.add_child(a)
	host.add_child(b)
	host.add_child(field)
	root.add_child(host)
	a.focus_next = b.get_path()
	b.focus_previous = a.get_path()
	t.check(_focus_path_errors(host).is_empty(), "synthetic explicit paths resolve")
	var chain: Array[Control] = _forward_focus_chain(a, "synthetic", t, false)
	t.check(chain.size() >= 2, "synthetic forward walk reaches both buttons")
	a.focus_next = NodePath("NoSuchChild")
	t.check(_focus_path_errors(host).size() == 1, "broken focus_next is detected")
	a.focus_next = a.get_path()
	var self_errors: Array[String] = _focus_path_errors(host)
	t.check(self_errors.size() == 1 and self_errors[0].contains("self-loop"),
		"focus_next self-loop is detected")
	a.focus_next = NodePath()
	b.focus_previous = NodePath()
	# Couch tree must promote LineEdit (not Button-only) and attach the care ring.
	PanelTheme.apply_couch_focus_tree(host, true)
	t.check(field.focus_mode == Control.FOCUS_ALL, "couch focus enables LineEdit")
	t.check(field.has_theme_stylebox_override("focus"), "couch focus rings LineEdit")
	PanelTheme.apply_couch_focus_tree(host, false)
	_assert_factory_buttons_survive_pad_idle(t)
	_assert_seal_keeps_neighbors_inside(t)
	host.queue_free()


func _assert_factory_buttons_survive_pad_idle(t: TestSupport.Suite) -> void:
	# QA 15: make_*_button must not sticky FOCUS_NONE via couch_was_none.
	var box := Control.new()
	root.add_child(box)
	var primary := PanelTheme.make_primary_button("Apply")
	var secondary := PanelTheme.make_secondary_button("Mute")
	var danger := PanelTheme.make_danger_button("Clear")
	box.add_child(primary)
	box.add_child(secondary)
	box.add_child(danger)
	t.check(not primary.get_meta("couch_was_none", false),
		"primary factory button must not set couch_was_none")
	t.check(not secondary.get_meta("couch_was_none", false),
		"secondary factory button must not set couch_was_none")
	t.check(not danger.get_meta("couch_was_none", false),
		"danger factory button must not set couch_was_none")
	PanelTheme.apply_couch_focus_tree(box, true)
	PanelTheme.apply_couch_focus_tree(box, false)
	t.check(primary.focus_mode == Control.FOCUS_ALL,
		"primary stays FOCUS_ALL after pad idle")
	t.check(secondary.focus_mode == Control.FOCUS_ALL,
		"secondary stays FOCUS_ALL after pad idle")
	t.check(danger.focus_mode == Control.FOCUS_ALL,
		"danger stays FOCUS_ALL after pad idle")
	box.queue_free()


func _assert_seal_keeps_neighbors_inside(t: TestSupport.Suite) -> void:
	var scope := Control.new()
	scope.name = "SealScope"
	root.add_child(scope)
	var a := Button.new()
	a.name = "InA"
	a.focus_mode = Control.FOCUS_ALL
	var b := Button.new()
	b.name = "InB"
	b.focus_mode = Control.FOCUS_ALL
	scope.add_child(a)
	scope.add_child(b)
	var rail := Button.new()
	rail.name = "RailOutside"
	rail.focus_mode = Control.FOCUS_ALL
	root.add_child(rail)
	PanelTheme.seal_focus_scope(scope)
	for prop in _FOCUS_PATH_PROPS:
		for c in [a, b]:
			var path: NodePath = c.get(prop)
			if path.is_empty():
				continue
			var target: Node = c.get_node_or_null(path)
			t.check(target != null and scope.is_ancestor_of(target),
				"seal %s.%s stays inside Options-like scope" % [c.name, prop])
	t.check(a.focus_next == b.get_path() and b.focus_next == a.get_path(),
		"seal rings Tab next between scope buttons")
	rail.queue_free()
	scope.queue_free()


func _inspect_panel_focus_setup(t: TestSupport.Suite) -> void:
	for name in _PANEL_SCRIPTS:
		var src: String = FileAccess.get_file_as_string("res://scripts/" + name)
		t.check(not src.is_empty(), "%s readable for focus setup" % name)


func _audit_live_panel(t: TestSupport.Suite, panel: Control, label: String,
		after_ready: Callable) -> void:
	if panel == null:
		t.fail("%s panel failed to instantiate" % label)
		return
	root.add_child(panel)
	await process_frame
	if after_ready.is_valid():
		after_ready.call(panel)
	await process_frame
	PanelTheme.apply_couch_focus_tree(panel, true)
	await process_frame
	for err in _focus_path_errors(panel):
		t.fail("%s %s" % [label, err])
	var focusables: Array[Control] = _collect_focusables(panel)
	t.check(focusables.size() > 0, "%s exposes focusable controls" % label)
	if focusables.is_empty():
		panel.queue_free()
		return
	var forward: Array[Control] = _forward_focus_chain(focusables[0], label, t, true)
	t.check(forward.size() >= 1, "%s forward tab walk starts" % label)
	var backward: Array[Control] = _backward_focus_chain(focusables[0], label, t, true)
	t.check(backward.size() >= 1, "%s backward tab walk starts" % label)
	panel.queue_free()


func _focus_path_errors(tree_root: Node) -> Array[String]:
	var errors: Array[String] = []
	var stack: Array[Node] = [tree_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control:
			var c: Control = n as Control
			for prop in _FOCUS_PATH_PROPS:
				var path: NodePath = c.get(prop)
				if path.is_empty():
					continue
				var target: Node = c.get_node_or_null(path)
				if target == null:
					errors.append("%s broken %s → %s" % [_focus_desc(c), prop, str(path)])
				elif target == c:
					errors.append("%s accidental self-loop on %s" % [_focus_desc(c), prop])
		for child in n.get_children():
			stack.append(child)
	return errors


func _forward_focus_chain(start: Control, label: String, t: TestSupport.Suite,
		report: bool) -> Array[Control]:
	return _walk_engine_focus_chain(start, label, t, false, report)


func _backward_focus_chain(start: Control, label: String, t: TestSupport.Suite,
		report: bool) -> Array[Control]:
	return _walk_engine_focus_chain(start, label, t, true, report)


func _walk_engine_focus_chain(start: Control, label: String, t: TestSupport.Suite,
		reverse: bool, report: bool) -> Array[Control]:
	var visited: Array[Control] = []
	var seen: Dictionary = {}
	var cur: Control = start
	const LIMIT: int = 160
	var steps: int = 0
	while cur != null and steps < LIMIT:
		var id: int = cur.get_instance_id()
		if seen.has(id):
			if cur != start and report:
				t.fail("%s %s focus chain revisits %s" % [
					label, "backward" if reverse else "forward", _focus_desc(cur)])
			break
		seen[id] = true
		visited.append(cur)
		cur.get_viewport().gui_release_focus()
		cur.grab_focus()
		var next: Control = cur.find_prev_valid_focus() if reverse else cur.find_next_valid_focus()
		if next == null:
			break
		if next == cur:
			if report:
				t.fail("%s %s focus stuck on %s" % [
					label, "backward" if reverse else "forward", _focus_desc(cur)])
			break
		cur = next
		steps += 1
	if steps >= LIMIT and report:
		t.fail("%s %s focus chain exceeded %d steps from %s" % [
			label, "backward" if reverse else "forward", LIMIT, _focus_desc(start)])
	return visited


func _collect_focusables(tree_root: Node) -> Array[Control]:
	var out: Array[Control] = []
	_collect_focusables_rec(tree_root, out)
	return out


func _collect_focusables_rec(n: Node, out: Array[Control]) -> void:
	if n is Control:
		var c: Control = n as Control
		if _control_accepts_focus(c):
			out.append(c)
	for child in n.get_children():
		_collect_focusables_rec(child, out)


func _control_accepts_focus(c: Control) -> bool:
	if c.focus_mode == Control.FOCUS_NONE or not c.visible:
		return false
	if c is BaseButton:
		var b: BaseButton = c as BaseButton
		return not b.disabled
	if c is LineEdit:
		var e: LineEdit = c as LineEdit
		return e.editable
	return true


func _focus_desc(c: Control) -> String:
	return "%s (%s)" % [c.name, c.get_class()]