extends SceneTree

# BEAUTY_2000 #0072. Every look pass declares the five uniforms main.gd pushes.


const COMMON: PackedStringArray = [
	"internal_resolution", "palette_tint", "health_grade", "seasonal_warmth", "look_time",
]


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_look_shader_contract")
	for id in RenderLook.LOOKS.keys():
		for tier in [0, 2]:
			var shader := RenderLook.pass_shader_for(id, tier)
			if not t.check(shader != null, "%s tier %d shader loads" % [id, tier]):
				continue
			var names := {}
			for u in shader.get_shader_uniform_list(true):
				names[String(u.get("name", ""))] = true
			for uniform_name in COMMON:
				t.check(bool(names.get(uniform_name, false)),
					"%s tier %d declares %s" % [id, tier, uniform_name])
	quit(t.finish())
