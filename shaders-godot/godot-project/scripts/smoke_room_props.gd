extends SceneTree

# VISUAL_TRUTH_500 #380 — room preset palettes and vessel stand styles.

const CfgScript := preload("res://scripts/tank_config.gd")

const ROOM_RGB_KEYS: Array[String] = [
	"desk_color", "wall_color", "accent_color", "light_color",
]


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_room_props")
	var envs: Dictionary = CfgScript.ENVIRONMENT_PRESETS
	var vessels: Dictionary = CfgScript.VESSEL_PRESETS

	t.equals(envs.size(), 11, "ENVIRONMENT_PRESETS has eleven entries")
	t.equals(vessels.size(), 17, "VESSEL_PRESETS has seventeen entries")

	t.check(envs.has("void"), "void environment exists")
	var void_prof: Dictionary = envs["void"]
	t.check(void_prof.has("label") and void_prof.has("description"),
		"void has label and description")
	t.check(not void_prof.has("desk_color"), "void has no room palette")

	for key in envs.keys():
		var preset: Dictionary = envs[key]
		if String(key) == "void":
			continue
		for field in ROOM_RGB_KEYS:
			t.check(_valid_rgb_triplet(preset.get(field)),
				"%s has valid %s" % [String(key), field])
		if preset.has("room_warmth"):
			var rw: float = float(preset["room_warmth"])
			t.in_range(rw, 0.0, 1.0, "%s room_warmth" % String(key))

	var stand_keys: Array = CfgScript.STAND_STYLE_FOR_VESSEL.keys()
	var vessel_keys: Array = vessels.keys()
	stand_keys.sort()
	vessel_keys.sort()
	t.check(stand_keys == vessel_keys,
		"STAND_STYLE_FOR_VESSEL keys match VESSEL_PRESETS")

	var cfg := CfgScript.new()
	for slug in vessels.keys():
		var style: String = cfg.stand_style_for_vessel(String(slug))
		t.check(style in CfgScript.STAND_STYLES,
			"%s stand style '%s' is known" % [String(slug), style])

	cfg.free()
	quit(t.finish())


func _valid_rgb_triplet(v: Variant) -> bool:
	if not (v is Array) or (v as Array).size() < 3:
		return false
	var arr: Array = v
	for i in 3:
		var channel: Variant = arr[i]
		if typeof(channel) != TYPE_INT and typeof(channel) != TYPE_FLOAT:
			return false
		var c: int = int(channel)
		if c < 0 or c > 255:
			return false
	return true