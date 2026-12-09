# VISUAL_TRUTH_500 #006 — bake ui_nav_icons.gd 12×12 (#) patterns to PNGs.
# Run: ./scripts/godot.sh --headless --path shaders-godot/godot-project \
#   --script res://dev/bake_nav_icons.gd
extends SceneTree

const NavIcons = preload("res://scripts/ui_nav_icons.gd")

# Keep in sync with _PATTERNS keys in scripts/ui_nav_icons.gd.
const ICON_IDS: Array[String] = [
	"create",
	"world",
	"appearance",
	"system",
	"alerts",
	"menu",
	"immersive",
	"pause",
	"play",
	"photo",
	"undo",
	"camera",
	"mind",
	"chronicle",
	"residents",
	"block",
	"eraser",
	"line",
	"object",
	"paste",
	"up",
	"down",
]

const OUT_DIR := "res://assets/ui/nav/"


func _initialize() -> void:
	if not DirAccess.dir_exists_absolute(OUT_DIR):
		var mk := DirAccess.make_dir_recursive_absolute(OUT_DIR)
		if mk != OK:
			push_error("[bake_nav_icons] cannot create %s (err %d)" % [OUT_DIR, mk])
			quit(1)
			return

	var wrote := 0
	for id in ICON_IDS:
		if not NavIcons.has(id):
			push_error("[bake_nav_icons] NavIcons.has(%s) is false" % id)
			quit(1)
			return
		var tex: Texture2D = NavIcons.texture(id)
		if tex == null:
			push_error("[bake_nav_icons] no texture for %s" % id)
			quit(1)
			return
		var img := tex.get_image()
		if img.is_empty():
			push_error("[bake_nav_icons] empty image for %s" % id)
			quit(1)
			return
		var path := OUT_DIR + id + ".png"
		var err: Error = img.save_png(path)
		if err != OK:
			push_error("[bake_nav_icons] save failed %s (err %d)" % [path, err])
			quit(1)
			return
		wrote += 1
		print("[bake_nav_icons] %s %dx%d -> %s" % [id, img.get_width(), img.get_height(), path])

	print("[bake_nav_icons] wrote %d PNGs to %s" % [wrote, OUT_DIR])
	quit()