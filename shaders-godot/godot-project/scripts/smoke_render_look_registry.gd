extends SceneTree

# BEAUTY_2000 #0071. The look registry is data the panel and the post chain share.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_render_look_registry")
	var looks: Dictionary = RenderLook.LOOKS
	t.check(looks.has("pixel"), "pixel look is registered")
	t.check(looks.has("watercolor"), "watercolor look is registered")
	for id in looks.keys():
		var e: Dictionary = looks[id]
		t.check(String(e.get("label", "")) != "", "%s has a label" % id)
		var policy := String(e.get("palette_policy", ""))
		t.check(policy == "locked" or policy == "limited" or policy == "free",
			"%s palette_policy is locked, limited, or free (got %s)" % [id, policy])
		var filt := String(e.get("filter", ""))
		t.check(filt == "nearest" or filt == "linear",
			"%s filter is nearest or linear (got %s)" % [id, filt])
		for key in ["pass_shader", "pass_shader_lite", "pass_shader_potato", "finish_shader"]:
			var path := String(e.get(key, ""))
			if path.is_empty():
				continue
			var shader := load(path) as Shader
			t.check(shader != null, "%s shader loads: %s" % [id, path])
		for spec_v in e.get("params", []):
			if not spec_v is Dictionary:
				t.fail("%s param is not a dictionary" % id)
				continue
			var spec: Dictionary = spec_v
			var lo := float(spec.get("min", 0.0))
			var hi := float(spec.get("max", 0.0))
			var dflt := float(spec.get("default", 0.0))
			t.check(lo < hi, "%s param %s has min < max" % [id, spec.get("key", "")])
			t.check(dflt >= lo and dflt <= hi,
				"%s param %s default is inside its range" % [id, spec.get("key", "")])
	t.equals(RenderLook.resolve_id("no-such-look"), "pixel", "unknown look ids resolve to pixel")
	t.equals(RenderLook.resolve_id("watercolor"), "watercolor", "watercolor id resolves")
	var pixel_shader := RenderLook.pass_shader_for("pixel", 0)
	t.check(pixel_shader != null and pixel_shader.resource_path.ends_with("palette_quantize.gdshader"),
		"pixel tier 0 is palette_quantize.gdshader")
	t.check(RenderLook.finish_shader_for("pixel") == null, "pixel has no finish shader")
	quit(t.finish())
