extends SceneTree

# Trophy-room panel contract (UI QA F11 / VISUAL_TRUTH #432–#433).
#
# Mounts MilestonesPanel headlessly and asserts empty-state mutual exclusion,
# the unlocked-set footgun, unlock-date mapping (meta.api_name + title),
# and that cards are focusable for couch nav.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_milestones_panel")

	# Isolated userdata so unlock/date persistence assertions stay hermetic.
	var path: String = SteamStats.LOCAL_PATH
	var had_local: bool = FileAccess.file_exists(path)
	var backup: String = ""
	if had_local:
		backup = FileAccess.get_file_as_string(path)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	var p := MilestonesPanel.new()
	root.add_child(p)
	await process_frame

	# --- Zero-earned catalogue: empty banner OFF, locked cards ON ---
	p.refresh({}, {}, {})
	await process_frame
	t.check(p.get("_empty") != null and not bool((p.get("_empty") as CanvasItem).visible),
		"zero-earned must not show the empty banner over a full locked catalogue")
	var groups: VBoxContainer = p.get("_groups") as VBoxContainer
	t.check(groups != null and groups.get_child_count() > 0,
		"zero-earned still builds the locked catalogue")
	t.check(groups.visible, "groups stay visible when the catalogue loads")

	# --- Unlock-date map prefers meta.api_name over title match ---
	var now: int = 1_700_000_000
	var notifs: Array = [
		{
			"kind": "milestone",
			"title": "Milestone — Cycled",
			"ts": now,
			"meta": {"api_name": "ACH_CYCLED"},
		},
		{
			"kind": "milestone",
			"title": "Milestone — New Arrivals",
			"ts": now - 10,
			"meta": {},
		},
	]
	var dates: Dictionary = MilestonesPanel.unlock_dates_from_notifications(notifs)
	t.check(dates.has("ACH_CYCLED"), "meta.api_name maps to ACH_CYCLED")
	t.equals(int(dates.get("ACH_CYCLED", 0)), now, "ACH_CYCLED keeps the earliest ts")
	t.check(dates.has("ACH_FIRST_FRY"),
		"title fallback still maps 'New Arrivals' to ACH_FIRST_FRY")

	# --- refresh(stats) without unlocked still banks from SteamAchievements ---
	# Force a clean mirror: Autoload SteamService may have reloaded the file
	# between our delete and this node’s _ready on a polluted user dir.
	SteamStats.save_local(SteamStats._empty_local())
	var ach := SteamAchievements.new()
	root.add_child(ach)
	await process_frame
	ach._unlocked.clear()
	ach._unlock_dates.clear()
	ach._balanced_hold_s = 0.0
	t.check(ach.unlock("ACH_CYCLED"), "seed unlock for banked-set footgun")
	# No SteamService in this SceneTree, so wire dates through the panel cache
	# and unlocked arg — the empty-unlocked+stats path is what we guard.
	p.unlock_dates = ach.unlock_dates_map()
	p.refresh({"fish_total": 3}, {}, ach.unlocked_set())
	await process_frame
	var earned_cards: int = 0
	for c in groups.get_children():
		if c is PanelContainer and String(c.name) == "PanelCard":
			var title_lbl: Label = c.find_child("CardTitle", true, false) as Label
			if title_lbl != null and title_lbl.text.begins_with("★"):
				earned_cards += 1
	t.check(earned_cards >= 1, "banked ACH_CYCLED renders as an earned card")

	# Cards are focusable for pad/keyboard walk.
	var focusable: int = 0
	for c in groups.get_children():
		if c is Control and (c as Control).focus_mode == Control.FOCUS_ALL:
			focusable += 1
	t.check(focusable >= 1, "milestone cards are focusable for couch nav")

	# --- Persist unlock dates + hold progress across a fresh achievements node ---
	ach._balanced_hold_s = 120.0
	ach._has_flowered = true
	ach._has_seen_fry = true
	ach._persist()
	ach.queue_free()
	await process_frame
	var ach2 := SteamAchievements.new()
	root.add_child(ach2)
	await process_frame
	t.check(ach2.is_unlocked("ACH_CYCLED"), "unlock survives reload")
	t.check(ach2.unlock_dates_map().has("ACH_CYCLED"), "unlock date survives reload")
	t.approx(float(ach2.get("_balanced_hold_s")), 120.0, "balanced hold survives reload", 0.01)
	t.check(bool(ach2.get("_has_flowered")), "flower latch survives reload")
	t.check(bool(ach2.get("_has_seen_fry")), "fry latch survives reload")

	# One-shot fry progress uses the latch, not live headcount.
	var prog: Dictionary = SteamStats.progress({}, {"has_seen_fry": true})
	t.approx(float(prog.get("ACH_FIRST_FRY", 0.0)), 1.0,
		"has_seen_fry reports first-fry progress as complete", 0.01)
	t.check(SteamStats.evaluate({}, {"has_seen_fry": true}).has("ACH_FIRST_FRY"),
		"has_seen_fry earns ACH_FIRST_FRY")

	# Main exposes open/close for the toast deeplink.
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("func open_milestones_panel"),
		"main.gd exposes open_milestones_panel")
	t.check(main_src.contains("func close_milestones_panel"),
		"main.gd exposes close_milestones_panel")
	t.check(main_src.contains('toast_cfg["action_label"]'),
		"milestone toasts carry a Trophies action")
	t.check(main_src.contains("attach_toast_deeplink"),
		"main wires MilestonesPanel.attach_toast_deeplink (#433)")
	t.check(main_src.contains("_open_milestones_from_toast"),
		"toast action goes through open_from_toast")
	t.check(main_src.contains("_install_milestones_rail_button"),
		"milestones rail button is installed")
	t.check(main_src.contains('{"label": "Milestones"'),
		"World rail flyout lists Milestones")

	# Restore prior userdata (if any) so a local run does not wipe the player's
	# trophy mirror when this smoke is launched outside the suite isolator.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if had_local and not backup.is_empty():
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(backup)
			f.close()

	p.queue_free()
	ach2.queue_free()
	quit(t.finish())
