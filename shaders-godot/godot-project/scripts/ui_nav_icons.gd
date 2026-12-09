# Drawn nav marks. IBM Plex has no gear, sun, corners, or people glyphs, and
# iPad does not fall back to Apple Symbols the way macOS does, so those
# buttons rendered blank. These are 12×12 nearest-filtered icons instead.
extends RefCounted

const _SCALE: int = 3
const _DIR := "res://assets/ui/nav/"

static var _cache: Dictionary = {}

const _PATTERNS: Dictionary = {

	"create": [
		".....#......",
		"....###.....",
		".....#......",
		"..#.###.#...",
		".##########.",
		"..#.###.#...",
		".....#......",
		"....###.....",
		".....#......",
		"............",
		"............",
		"............",
	],
	"world": [
		"...######...",
		"..#......#..",
		".##########.",
		".#........#.",
		".#.######.#.",
		".#.#....#.#.",
		".#.#....#.#.",
		".#.######.#.",
		".#........#.",
		".##########.",
		"............",
		"............",
	],
	"appearance": [
		"....#..#....",
		"..#.####.#..",
		"....####....",
		"...######...",
		".##########.",
		".##########.",
		"...######...",
		"....####....",
		"..#.####.#..",
		"....#..#....",
		"............",
		"............",
	],
	"system": [
		".....##.....",
		"..##.##.##..",
		".#.##..##.#.",
		".##########.",
		"##.#....#.##",
		"##.#....#.##",
		".##########.",
		".#.##..##.#.",
		"..##.##.##..",
		".....##.....",
		"............",
		"............",
	],
	"alerts": [
		".....#......",
		"....###.....",
		"...#...#....",
		"...#.#.#....",
		"..#..#..#...",
		"..#.....#...",
		".#..###..#..",
		".#.......#..",
		"###########.",
		"............",
		"............",
		"............",
	],
	"menu": [
		"............",
		".##########.",
		"............",
		"............",
		".##########.",
		"............",
		"............",
		".##########.",
		"............",
		"............",
		"............",
		"............",
	],
	"immersive": [
		"###......###",
		"#..........#",
		"#..........#",
		"............",
		"............",
		"............",
		"............",
		"............",
		"#..........#",
		"#..........#",
		"###......###",
		"............",
	],
	"pause": [
		"............",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"............",
		"............",
		"............",
		"............",
	],
	"play": [
		"............",
		"..##........",
		"..####......",
		"..######....",
		"..########..",
		"..######....",
		"..####......",
		"..##........",
		"............",
		"............",
		"............",
		"............",
	],
	"photo": [
		"............",
		"....####....",
		"..########..",
		".##..##..##.",
		".##.####.##.",
		".##.####.##.",
		".##..##..##.",
		"..########..",
		"..########..",
		"............",
		"............",
		"............",
	],
	"undo": [
		"............",
		"...######...",
		"..##........",
		".##.........",
		"##..........",
		".##....##...",
		"..##..##....",
		"...####.....",
		"....##......",
		"............",
		"............",
		"............",
	],
	"camera": [
		"##........##",
		".#........#.",
		"............",
		"...######...",
		"..##....##..",
		"..#.####.#..",
		"..#.####.#..",
		"..##....##..",
		"...######...",
		"............",
		".#........#.",
		"##........##",
	],
	"mind": [
		"............",
		"...##..##...",
		"..####.####.",
		".##########.",
		".##.####.##.",
		".##########.",
		"..##.##.##..",
		"...##..##...",
		"............",
		"............",
		"............",
		"............",
	],
	"chronicle": [
		"............",
		"..########..",
		"..#......#..",
		"..#.####.#..",
		"..#......#..",
		"..#.####.#..",
		"..#......#..",
		"..########..",
		"............",
		"............",
		"............",
		"............",
	],
	"residents": [
		"............",
		"...##..##...",
		"..####.####.",
		"...##..##...",
		"............",
		"..##....##..",
		".####..####.",
		"..##....##..",
		"............",
		"............",
		"............",
		"............",
	],
	"block": [
		"............",
		".##########.",
		".#........#.",
		".#.######.#.",
		".#.#....#.#.",
		".#.#....#.#.",
		".#.#....#.#.",
		".#.######.#.",
		".#........#.",
		".##########.",
		"............",
		"............",
	],
	"eraser": [
		"............",
		".##......##.",
		"..##....##..",
		"...##..##...",
		"....####....",
		"....####....",
		"...##..##...",
		"..##....##..",
		".##......##.",
		"............",
		"............",
		"............",
	],
	"line": [
		"...........#",
		"..........#.",
		".........#..",
		"........#...",
		".......#....",
		"......#.....",
		".....#......",
		"....#.......",
		"...#........",
		"..#.........",
		".#..........",
		"#...........",
	],
	"object": [
		"............",
		"...######...",
		"..########..",
		".##########.",
		".#.#.##.#.#.",
		".#.#.##.#.#.",
		".##########.",
		"..########..",
		"...######...",
		".....##.....",
		"............",
		"............",
	],
	"paste": [
		"....####....",
		"...######...",
		"...#....#...",
		".##########.",
		".#........#.",
		".#.######.#.",
		".#........#.",
		".#.######.#.",
		".#........#.",
		".##########.",
		"............",
		"............",
	],
	"up": [
		"............",
		".....##.....",
		"....####....",
		"...######...",
		"..########..",
		".##########.",
		".....##.....",
		".....##.....",
		".....##.....",
		".....##.....",
		"............",
		"............",
	],
	"down": [
		"............",
		".....##.....",
		".....##.....",
		".....##.....",
		".....##.....",
		".##########.",
		"..########..",
		"...######...",
		"....####....",
		".....##.....",
		"............",
		"............",
	],
}


static func has(id: String) -> bool:
	return FileAccess.file_exists(_DIR + id + ".png") or _PATTERNS.has(id)


static func texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id] as Texture2D
	var filed := _texture_from_file(id)
	if filed != null:
		_cache[id] = filed
		return filed
	if not _PATTERNS.has(id):
		return null
	var rows: Array = _PATTERNS[id]
	var n: int = rows.size()
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		var row: String = String(rows[y])
		var w: int = mini(n, row.length())
		for x in w:
			if row.unicode_at(x) == 35:
				img.set_pixel(x, y, Color(1, 1, 1, 1))
	if _SCALE > 1:
		img.resize(n * _SCALE, n * _SCALE, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex


static func _texture_from_file(id: String) -> Texture2D:
	var path := _DIR + id + ".png"
	if not FileAccess.file_exists(path):
		return null
	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Texture2D:
			return loaded as Texture2D
	var img := Image.new()
	if img.load(path) != OK:
		return null
	return ImageTexture.create_from_image(img)


static func apply(btn: Button, id: String, tint: Color = Color(0.93, 0.95, 0.98, 1)) -> void:
	var tex := texture(id)
	if btn == null or tex == null:
		return
	btn.text = ""
	btn.icon = tex
	btn.expand_icon = true
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var edge: float = btn.custom_minimum_size.x
	if edge < 8.0:
		edge = btn.custom_minimum_size.y
	if edge < 8.0:
		edge = 48.0
	# Icon-only buttons with a zero width collapse to nothing. The top-left
	# Menu and Focus controls were that case.
	if btn.custom_minimum_size.x < 8.0:
		var tall: float = maxf(edge, btn.custom_minimum_size.y)
		btn.custom_minimum_size = Vector2(tall, tall)
		edge = tall
	btn.add_theme_constant_override("icon_max_width", int(round(edge * 0.62)))
	btn.add_theme_color_override("icon_normal_color", tint)
	btn.add_theme_color_override("icon_hover_color", Color.WHITE)
	btn.add_theme_color_override("icon_pressed_color", Color.WHITE)
	btn.add_theme_color_override("icon_focus_color", Color.WHITE)
	btn.add_theme_color_override("icon_disabled_color", Color(tint.r, tint.g, tint.b, 0.35))

