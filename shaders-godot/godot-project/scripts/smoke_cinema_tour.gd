extends SceneTree

# BEAUTY_2000 1641–1647 — the idle tour is a sequence of shots, not a spin.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_cinema_tour")
	var lib: GDScript = load("res://scripts/cinema_tour.gd") as GDScript
	t.check(lib != null, "cinema_tour.gd loads")
	if lib == null:
		quit(t.finish())
		return
	t.equals(lib.shot_name(0), "push", "the tour opens with a push-in")
	t.equals(lib.shot_name(2), "follow", "then a follow")
	t.equals(lib.shot_name(3), "wide", "and a wide shot")
	for i in 6:
		t.in_range(lib.shot_seconds(i, false), 8.0, 14.0, "day shots last 8 to 14 seconds")
		t.check(lib.shot_seconds(i, true) > lib.shot_seconds(i, false), "night shots linger")
	t.approx(lib.letterbox_alpha(0.0), 0.0, "letterbox starts clear")
	t.approx(lib.letterbox_alpha(1.0), 1.0, "letterbox eases in over a second")
	t.check(lib.rack_focus(0.1, 10.0) < 0.05, "focus starts on the near plants")
	t.check(lib.rack_focus(8.0, 10.0) > 0.9, "then racks onto the fish")
	t.equals(lib.shot_for_event("birth"), 2, "a birth cuts to the follow shot")
	t.equals(lib.shot_for_event("feed"), 2, "feeding cuts to the follow shot")
	t.equals(lib.shot_for_event("idle"), -1, "a quiet moment does not cut")
	quit(t.finish())
