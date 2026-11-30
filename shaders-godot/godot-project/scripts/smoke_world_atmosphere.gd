extends SceneTree

func _init() -> void:
	var suite := TestSupport.Suite.new("smoke_world_atmosphere")
	var ln: Dictionary = WorldAtmosphere.day_night_lighting(null, null)
	suite.has_keys(ln, ["dl", "dp", "deep_night", "tank_lights_on"], "lighting bundle is complete")
	var column: Dictionary = WorldAtmosphere.water_column_bundle(0.0, 0.0, 0.0,
		null, Color(0.4, 0.6, 0.6), Color(0.04, 0.1, 0.14))
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/water.gdshader")
	WorldAtmosphere.apply_water_shader(material, column, ln, 0.7)
	suite.approx(float(material.get_shader_parameter("ice_lens")), 0.7,
		"cold preset adds its ice lens")
	WorldAtmosphere.apply_water_shader(material, column, ln, 0.0)
	suite.approx(float(material.get_shader_parameter("ice_lens")), 0.0,
		"warm preset clears the previous ice lens")
	suite.approx(float(material.get_shader_parameter("under_glow")), 1.0,
		"underside gain is explicit and source energy is handled by the shader")
	suite.in_range(float(material.get_shader_parameter("surface_spec_power")), 32.0, 80.0,
		"surface reflection is broad enough to filter at low resolution")
	var clear_reflection: float = material.get_shader_parameter("surface_spec_gain")
	var hazy: Dictionary = column.duplicate()
	hazy["transmittance"] = 0.25
	WorldAtmosphere.apply_water_shader(material, hazy, ln, 0.0)
	suite.check(float(material.get_shader_parameter("surface_spec_gain")) < clear_reflection,
		"cloudy water scatters a weaker mirror reflection")
	var noon: Dictionary = ln.duplicate()
	noon["sunset_hour"] = 0.0
	noon["deep_night"] = 0.0
	WorldAtmosphere.apply_water_shader(material, column, noon, 0.0)
	var noon_haze: float = float(material.get_shader_parameter("aerial_haze"))
	var dusk: Dictionary = ln.duplicate()
	dusk["sunset_hour"] = 1.0
	dusk["dp"] = 0.5
	dusk["deep_night"] = 0.0
	WorldAtmosphere.apply_water_shader(material, column, dusk, 0.0)
	suite.check(float(material.get_shader_parameter("aerial_haze")) > noon_haze,
		"dusk raises aerial haze")
	var host: Node = load("res://scripts/tank_config.gd").new()
	host.set("tank_preset", "round_column")
	var before := float(material.get_shader_parameter("depth_absorption"))
	WorldAtmosphere.apply_tank_depth_bias(material, host)
	suite.check(float(material.get_shader_parameter("depth_absorption")) > before,
		"a tall column absorbs more")
	host.set("tank_preset", "breeder_shallow")
	material.set_shader_parameter("depth_absorption", 0.8)
	WorldAtmosphere.apply_tank_depth_bias(material, host)
	suite.check(float(material.get_shader_parameter("depth_absorption")) <= 0.22,
		"a shallow tank stays bright to the floor")
	host.free()
	var water_src := FileAccess.get_file_as_string("res://shaders/water.gdshader")
	suite.check(water_src.contains("1.0 - depth_used * 0.72") and water_src.contains("1.0 - depth_used * 0.32"),
		"depth absorption drops red before green")
	suite.approx(WorldAtmosphere.surface_wave_speed(true, 1.0), 0.85, "a lit night keeps the day wave speed")
	suite.approx(WorldAtmosphere.surface_wave_speed(false, 0.8), 0.595, "lights-off night slows the waves by 30 percent")
	suite.check(water_src.contains("outflow_gain") and water_src.contains("w_flow"),
		"the surface has a flow train and a local outflow")
	suite.check(water_src.contains("min(under_reflect, 0.25)") and water_src.contains("camera_radius"),
		"the underside reflection is capped and the surface band follows the camera")
	quit(suite.finish())
