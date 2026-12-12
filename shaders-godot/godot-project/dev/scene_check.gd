extends SceneTree

# Scene, ExtResource, orphan-.uid, and class_name-cache integrity gate (QA-020).
#
# Run:
#   ./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/scene_check.gd

const SCAN_UID_DIRS: Array[String] = ["res://scripts", "res://dev", "res://shaders"]
const SKIP_SCENE_PREFIXES: Array[String] = ["res://android/", "res://.godot/"]


func _initialize() -> void:
	var errors: Array[String] = []
	var scenes: Array[String] = []
	_collect_scenes("res://", scenes)
	scenes.sort()

	var re_res := RegEx.new()
	re_res.compile('path="(res://[^"]+)"')

	for path in scenes:
		var txt: String = FileAccess.get_file_as_string(path)
		if txt.is_empty():
			errors.append("unreadable scene: %s" % path)
			continue
		for m in re_res.search_all(txt):
			var target: String = m.get_string(1)
			if not FileAccess.file_exists(target) and not ResourceLoader.exists(target):
				errors.append("%s references missing resource %s" % [path, target])
		var ps := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if ps == null:
			errors.append("failed to load PackedScene: %s" % path)

	# Orphan .uid check across scripts/, dev/, shaders/.
	var orphan_uids: int = 0
	for d in SCAN_UID_DIRS:
		orphan_uids += _check_orphan_uids(d, errors)

	# Verify class_name declarations exist in global_script_class_cache.cfg if present.
	var cache_path: String = "res://.godot/global_script_class_cache.cfg"
	var cache_checked: int = 0
	if FileAccess.file_exists(cache_path):
		var cache_txt: String = FileAccess.get_file_as_string(cache_path)
		var re_cn := RegEx.new()
		re_cn.compile("(?m)^class_name\\s+([A-Za-z_][A-Za-z0-9_]*)")
		var gd_files: Array[String] = []
		_collect_gd("res://scripts", gd_files)
		for g in gd_files:
			var src: String = FileAccess.get_file_as_string(g)
			var m := re_cn.search(src)
			if m != null:
				cache_checked += 1
				var cname: String = m.get_string(1)
				if not cache_txt.contains('&"%s"' % cname) and not cache_txt.contains('"%s"' % cname):
					errors.append("class_name %s (%s) missing from global_script_class_cache.cfg — run --editor --quit" % [cname, g])

	if errors.is_empty():
		print("[scene_check] %d scenes, %d class_names, %d orphan uids, 0 errors" % [
			scenes.size(), cache_checked, orphan_uids])
		quit(0)
		return
	for e in errors:
		push_error("[scene_check] FAIL: %s" % e)
	print("[scene_check] %d scenes, %d orphan uids, %d error(s)" % [
		scenes.size(), orphan_uids, errors.size()])
	quit(1)


func _collect_scenes(dir_path: String, out: Array[String]) -> void:
	for pref in SKIP_SCENE_PREFIXES:
		if dir_path.begins_with(pref):
			return
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fn: String = dir.get_next()
	while fn != "":
		if not fn.begins_with("."):
			var full: String = dir_path.path_join(fn)
			if dir.current_is_dir():
				_collect_scenes(full + "/", out)
			elif fn.ends_with(".tscn"):
				out.append(full)
		fn = dir.get_next()
	dir.list_dir_end()


func _collect_gd(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fn: String = dir.get_next()
	while fn != "":
		if not fn.begins_with("."):
			var full: String = dir_path.path_join(fn)
			if dir.current_is_dir():
				_collect_gd(full, out)
			elif fn.ends_with(".gd"):
				out.append(full)
		fn = dir.get_next()
	dir.list_dir_end()


func _check_orphan_uids(dir_path: String, errors: Array[String]) -> int:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return 0
	var count: int = 0
	dir.list_dir_begin()
	var fn: String = dir.get_next()
	while fn != "":
		if not dir.current_is_dir() and fn.ends_with(".uid"):
			var target: String = dir_path.path_join(fn.trim_suffix(".uid"))
			if not FileAccess.file_exists(target):
				errors.append("orphan .uid file: %s" % dir_path.path_join(fn))
				count += 1
		fn = dir.get_next()
	dir.list_dir_end()
	return count
