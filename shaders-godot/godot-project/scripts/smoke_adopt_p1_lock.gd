extends SceneTree
# JOB-05-P1: per-slot lock, tr("ADOPT") CTA match, visible no-World error.


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var t := TestSupport.Suite.new("smoke_adopt_p1_lock")
	var panel_script: GDScript = load("res://scripts/adopt_panel.gd") as GDScript
	t.check(panel_script != null and panel_script.can_instantiate(), "adopt_panel loads")
	var panel: PanelContainer = panel_script.new() as PanelContainer
	root.add_child(panel)
	panel.visible = true
	panel.call("_regenerate")
	await process_frame
	await process_frame

	# --- P1: _find_adopt_button matches tr("ADOPT"), not English-only ---
	var frame0: PanelContainer = panel.call("_find_card_frame", 0) as PanelContainer
	t.check(frame0 != null, "card 0 exists after regenerate")
	var btn0: Button = panel.call("_find_adopt_button", frame0) as Button
	t.check(btn0 != null, "finds Adopt CTA via meta / tr(ADOPT)")
	if btn0 != null:
		btn0.remove_meta("adopt_cta")
		btn0.text = tr("ADOPT")
		var found_tr: Button = panel.call("_find_adopt_button", frame0) as Button
		t.check(found_tr == btn0, "finds CTA when text == tr(ADOPT) without meta")
		btn0.text = "NOT_ADOPT"
		var miss: Button = panel.call("_find_adopt_button", frame0) as Button
		t.check(miss == null, "does not match when text differs from tr(ADOPT)")
		btn0.text = tr("ADOPT")
		btn0.set_meta("adopt_cta", true)
		btn0.set_meta("adopt_idx", 0)

	# --- P1: missing World → visible error status (no silent no-op) ---
	# Plain Node3D has no spawn_adopted_fish; keeps _resolve_world from
	# hunting a live World under current_scene during --script runs.
	var dead_world := Node3D.new()
	root.add_child(dead_world)
	panel.set("_world", dead_world)
	panel.call("_commit_adopt", 0)
	await process_frame
	var status: Label = panel.get("_status_label") as Label
	t.check(status != null, "status label present")
	if status != null:
		t.check(
			status.text.contains("world not available") or status.text.contains("not available"),
			"no-World shows error status: '%s'" % status.text)
		t.check(bool(status.get_meta("is_error", false)), "status marked as error")
	var taken_after_fail: Dictionary = panel.get("_taken") as Dictionary
	t.check(not bool(taken_after_fail.get(0, false)), "failed spawn releases per-slot lock")
	dead_world.queue_free()

	# --- P1: per-slot lock before spawn (no double-adopt) ---
	var spawn_count := {"n": 0}
	var world_stub := _make_world_stub(spawn_count)
	root.add_child(world_stub)
	panel.set("_world", world_stub)
	panel.call("_regenerate")
	await process_frame

	panel.call("_commit_adopt", 1)
	panel.call("_commit_adopt", 1)
	t.equals(int(spawn_count["n"]), 1, "same slot only spawns once")
	var taken: Dictionary = panel.get("_taken") as Dictionary
	t.check(bool(taken.get(1, false)), "slot 1 marked taken")
	t.equals(int(panel.get("_adopted")), 1, "quota increments once")

	panel.call("_commit_adopt", 0)
	panel.call("_commit_adopt", 0)
	t.equals(int(spawn_count["n"]), 2, "two distinct slots spawn; neither doubles")
	t.equals(int(panel.get("_adopted")), 2, "quota hits max of 2")

	panel.queue_free()
	world_stub.queue_free()
	quit(t.finish())


func _make_world_stub(counter: Dictionary) -> Node3D:
	var gs := GDScript.new()
	gs.source_code = """extends Node3D
var _counter: Dictionary = {}
func set_counter(c: Dictionary) -> void:
	_counter = c
func spawn_adopted_fish(_g: Dictionary) -> void:
	_counter[\"n\"] = int(_counter.get(\"n\", 0)) + 1
"""
	var err: Error = gs.reload()
	var n := Node3D.new()
	if err == OK:
		n.set_script(gs)
		n.call("set_counter", counter)
	return n
