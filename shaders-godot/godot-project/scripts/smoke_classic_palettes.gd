extends SceneTree

# BEAUTY_2000 0523 — twelve small palettes made for this tank.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_classic_palettes")
	t.check(AestheticsRuntime.BUILTIN_PALETTES.size() == 12, "there are twelve classic palettes")
	var pond: Array = AestheticsRuntime.read_builtin_palette("pond.hex")
	t.check(pond.size() == 4, "pond is four tones")
	var sea: Array = AestheticsRuntime.read_builtin_palette("deep_sea.hex")
	t.check(sea.size() == 16, "deep sea is sixteen tones")
	var sepia: Array = AestheticsRuntime.read_builtin_palette("sepia.hex")
	t.check(sepia.size() == 8, "sepia is eight tones")
	var sunset: Array = AestheticsRuntime.read_builtin_palette("sunset.hex")
	t.check(sunset.size() == 12, "sunset is twelve tones")
	var key: String = AestheticsRuntime.biotope_palette_key({
		"palette_name": "built:pond.hex", "tank_preset": "community",
	})
	t.equals(key, "built:pond.hex", "a classic palette can be selected")
	t.check(AestheticsRuntime.read_builtin_palette("../pond.hex").is_empty(), "a path is refused")
	quit(t.finish())
