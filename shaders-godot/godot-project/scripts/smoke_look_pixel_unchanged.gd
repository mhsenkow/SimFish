extends SceneTree

# BEAUTY_2000 #0073. The pixel look still points at the shipped quantize shader.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_look_pixel_unchanged")
	var full := RenderLook.pass_shader_for("pixel", 0)
	var potato := RenderLook.pass_shader_for("pixel", 2)
	t.check(full != null and full.resource_path.ends_with("palette_quantize.gdshader"),
		"pixel tier 0 pass is palette_quantize.gdshader")
	t.check(potato != null and potato.resource_path.ends_with("palette_quantize_potato.gdshader"),
		"pixel tier 2 pass is palette_quantize_potato.gdshader")
	t.check(RenderLook.finish_shader_for("pixel") == null, "pixel finish shader is null")
	t.equals(RenderLook.filter_name("pixel"), "nearest", "pixel filter stays nearest")
	t.equals(RenderLook.palette_policy("pixel"), "locked", "pixel palette stays locked")
	quit(t.finish())
