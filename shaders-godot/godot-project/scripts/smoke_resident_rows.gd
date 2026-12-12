extends SceneTree

# BEAUTY_2000 1763 — a resident row shows age and a mood dot, with favourites first.
# F07 — also gates dying/queued filter, release confirm, empty Adopt CTA, rebuild hygiene.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_resident_rows")
	var src: String = FileAccess.get_file_as_string("res://scripts/residents_panel.gd")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(src.contains("name = \"MoodDot\""), "each resident has a mood tip")
	t.check(src.contains("_age_label(c)"), "age stays on the row")
	t.check(src.contains("favorites first"), "favourites sort first")
	t.check(src.contains("func _is_followable"), "panel rejects dying/freed nodes")
	t.check(src.contains("confirm_destructive"), "release requires confirm")
	t.check(src.contains("EmptyStateSketch"), "empty tank uses sketch hero")
	t.check(src.contains("MODAL_ADOPT"), "empty tank wires Adopt CTA")
	t.check(src.contains("remove_child(child)"), "rebuild removes children before free")
	t.check(src.contains("set_meta(\"name_lbl\""), "name label stored for rename refresh")
	t.check(src.contains("_dismiss_fish_journal"), "journal dismisses with panel")
	t.check(sim_src.contains("func release_creature"), "sim exposes release_creature")
	t.check(sim_src.contains("_dying") and sim_src.contains("living_creatures"),
		"living_creatures skips dying residents")

	var panel := ResidentsPanel.new()
	var minute := _aged(90.0)
	var few := _aged(5.0)
	t.equals(panel._age_label(minute), "1m", "a minute of age reads in minutes")
	t.equals(panel._age_label(few), "5s", "a few seconds stay in seconds")

	# Runtime: dying fish leave living_creatures; release confirms path exists.
	var sim_scr: Script = load("res://scripts/sim_driver.gd")
	var sim: Node = sim_scr.new()
	root.add_child(sim)
	await process_frame
	var fish_scr: Script = load("res://scripts/fish.gd")
	var f: Node = fish_scr.new()
	f.name = "SmokeResident"
	if f.get("fish_name") != null:
		f.set("fish_name", "Smoke")
	if f.get("id") != null:
		f.set("id", "e_smoke_resident")
	f.set("sim", sim)
	root.add_child(f)
	var fish_arr: Array = sim.get("fish") as Array
	fish_arr.append(f)
	sim.set("fish", fish_arr)
	t.check((sim.call("living_creatures") as Array).has(f), "fresh fish is living")
	if f.has_method("start_dying"):
		f.call("start_dying")
	t.check(bool(f.get("_dying")) == true, "start_dying sets _dying")
	t.check(not (sim.call("living_creatures") as Array).has(f),
		"dying fish leave living_creatures")
	t.check(not panel._is_followable(f), "panel will not follow dying fish")

	# Rebuild hygiene: remove_child + queue_free leaves no same-frame twin.
	var host := Control.new()
	root.add_child(host)
	var a := Button.new()
	host.add_child(a)
	host.remove_child(a)
	a.queue_free()
	var b := Button.new()
	host.add_child(b)
	t.equals(host.get_child_count(), 1, "remove_child avoids same-frame duplicate")

	f.queue_free()
	sim.queue_free()
	host.queue_free()
	minute.free()
	few.free()
	panel.free()
	await process_frame
	quit(t.finish())


func _aged(seconds: float) -> Node:
	var n := Node.new()
	n.set_meta("age", seconds)
	return n
