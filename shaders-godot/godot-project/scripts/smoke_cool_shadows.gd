extends SceneTree

# BEAUTY_2000 0527 — darkest ramp steps can lean toward blue.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_cool_shadows")
	var red := Color.from_hsv(0.0, 1.0, 0.2)
	var cooled := AestheticsRuntime.cool_shadow_step(red)
	t.approx(cooled.h, 1.0 - 15.0 / 360.0, "red moves 15 degrees toward blue", 0.01)
	var already := AestheticsRuntime.cool_shadow_step(Color.from_hsv(240.0 / 360.0, 1.0, 0.2))
	t.approx(already.h, 240.0 / 360.0, "blue stays blue", 0.01)
	var hexes: Array = []
	for i in 8:
		hexes.append(Color.from_hsv(0.0, 1.0, 0.15 + float(i) * 0.1).to_html(false))
	var out: Array = AestheticsRuntime.cool_shadow_hexes(hexes)
	t.check(String(out[0]) != String(hexes[0]), "the darkest step shifts")
	t.check(String(out[1]) != String(hexes[1]), "the next step shifts")
	t.check(String(out[7]) == String(hexes[7]), "the light end of the ramp stays")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(cfg.contains("var cool_shadows: bool = false"), "cool shadows default off")
	quit(t.finish())
