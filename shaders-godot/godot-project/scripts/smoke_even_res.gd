extends SceneTree

# BEAUTY_2000 0537 — adaptive steps land on sizes that divide the window.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_even_res")
	var hd := RenderResolutionAudit.even_divisor_size(512, 288, 1920, 1080)
	t.check(hd == Vector2i(480, 270), "a 1080p window steps to 480x270")
	t.check(1920 % hd.x == 0 and 1080 % hd.y == 0, "that size divides the window")
	var desk := RenderResolutionAudit.even_divisor_size(1024, 576, 1920, 1080)
	t.check(desk == Vector2i(960, 540), "the desktop tier snaps under 1080p")
	var tiny := RenderResolutionAudit.even_divisor_size(256, 144, 1920, 1080)
	t.check(1920 % tiny.x == 0 and 1080 % tiny.y == 0, "the floor still divides evenly")
	var odd := RenderResolutionAudit.even_divisor_size(512, 288, 1000, 700)
	t.check(odd.x > 0 and odd.y > 0, "an awkward window still returns a size")
	quit(t.finish())
