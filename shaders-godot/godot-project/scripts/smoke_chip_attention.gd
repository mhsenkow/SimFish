extends SceneTree

# BEAUTY_2000 1732 — HUD chips stay neutral until a reading needs attention.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_chip_attention")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("func _paint_chip_chrome"), "chip colour is painted on demand")
	t.check(main.contains("_paint_chip_chrome(chip, warn or critical)"), "colour appears only when attention is needed")
	t.check(main.contains("func _chip_idle_border"), "a calm chip uses a neutral edge")
	t.check(main.contains("set_meta(\"icon_label\""), "each chip keeps an icon beside the value")
	quit(t.finish())
