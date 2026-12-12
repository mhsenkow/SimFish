extends SceneTree

# Fast parse/compile gate over every script in scripts/ and dev/ (BROAD_DIRECTIONS #11 / QA-020).
# Recursively checks res://scripts and res://dev so nested scripts cannot slip through.

const DIRS: Array[String] = ["res://scripts", "res://dev"]


func _initialize() -> void:
	var bad: Array[String] = []
	var files: Array[String] = []
	for d in DIRS:
		if not _collect(d, files):
			push_error("[compile_check] cannot open %s" % d)
			quit(1)
			return
	files.sort()

	var self_path: String = get_script().resource_path
	var n: int = 0
	for p in files:
		if p == self_path:
			continue
		n += 1
		var why: String = _check_one(p)
		if why != "":
			bad.append("%s: %s" % [p.trim_prefix("res://"), why])

	if bad.is_empty():
		print("[compile_check] %d scripts, 0 failed" % n)
		quit(0)
		return
	for b in bad:
		push_error("[compile_check] FAILED %s" % b)
	print("[compile_check] %d scripts, %d failed" % [n, bad.size()])
	quit(1)


func _collect(dir_path: String, out: Array[String]) -> bool:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return false
	dir.list_dir_begin()
	var f: String = dir.get_next()
	while f != "":
		if not f.begins_with("."):
			var p: String = dir_path.path_join(f)
			if dir.current_is_dir():
				_collect(p, out)
			elif f.ends_with(".gd"):
				out.append(p)
		f = dir.get_next()
	dir.list_dir_end()
	return true


func _check_one(path: String) -> String:
	var r: Resource = ResourceLoader.load(path, "Script", ResourceLoader.CACHE_MODE_IGNORE)
	if r == null:
		return "load returned null"
	var gd := r as GDScript
	if gd == null:
		return "not a GDScript resource"
	if not gd.can_instantiate():
		return "failed to compile"
	return ""
