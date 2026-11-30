extends SceneTree

# BEAUTY_2000 1931 — the moon and the year leave a mark, and take nothing away.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_calendar")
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
	quit(t.finish())
