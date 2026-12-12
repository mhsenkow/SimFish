extends SceneTree

# QA-029 — Meta-gate enforcing QA hygiene across every smoke_*.gd script.
# Ensures no smoke can silently regress to:
#   - non-SceneTree (hangs Godot by booting main.tscn)
#   - missing TestSupport reporting (bypassing checks > 0)
#   - hardcoded res:// + ".." paths (breaking under .scratch/smoke_projects/ isolation)
#   - orphan smoke_*.gd.uid files

const EXEMPT_RUNNERS: Array[String] = [
	"smoke_runner.gd",
	"smoke_llama_macos.gd",
	"smoke_gamepad_live.gd",
	"smoke_joypad_probe.gd",
	"smoke_tank_balance.gd",
]


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_qa_hygiene")
	var dir := DirAccess.open("res://scripts")
	if not t.check(dir != null, "res://scripts directory readable"):
		quit(t.finish())
		return

	var smokes: Array[String] = []
	var orphan_uids: Array[String] = []
	dir.list_dir_begin()
	var fn: String = dir.get_next()
	while fn != "":
		if not dir.current_is_dir():
			if fn.begins_with("smoke_") and fn.ends_with(".gd"):
				smokes.append(fn)
			elif fn.begins_with("smoke_") and fn.ends_with(".gd.uid"):
				var stem: String = fn.trim_suffix(".uid")
				if not FileAccess.file_exists("res://scripts/" + stem):
					orphan_uids.append(fn)
		fn = dir.get_next()
	dir.list_dir_end()
	smokes.sort()

	t.check(smokes.size() >= 300, "at least 300 smoke scripts present (got %d)" % smokes.size())
	t.is_empty_arr(orphan_uids, "zero orphan smoke_*.gd.uid files")

	var non_scenetree: Array[String] = []
	var missing_testsupport: Array[String] = []
	var missing_banner: Array[String] = []
	var uncounted_report: Array[String] = []
	var broken_rel_paths: Array[String] = []

	var re_scenetree := RegEx.new()
	re_scenetree.compile("(?m)^extends\\s+SceneTree\\b")
	var re_rel := RegEx.new()
	re_rel.compile('globalize_path\\("res://"\\)\\.path_join\\("\\.\\.')
	var re_report_3args := RegEx.new()
	re_report_3args.compile("TestSupport\\.report\\([^\\)]+,[^\\)]+,[^\\)]+\\)")

	for name in smokes:
		var path: String = "res://scripts/" + name
		var txt: String = FileAccess.get_file_as_string(path)
		if re_scenetree.search(txt) == null:
			non_scenetree.append(name)
		if name in EXEMPT_RUNNERS:
			continue
		if not txt.contains("TestSupport"):
			missing_testsupport.append(name)
		var has_suite_finish: bool = txt.contains("TestSupport.Suite") and txt.contains(".finish()")
		var has_report: bool = txt.contains("TestSupport.report(")
		if not has_suite_finish and not has_report:
			missing_banner.append(name)
		elif has_report and not has_suite_finish:
			var has_dropin: bool = txt.contains("TestSupport.check(") or txt.contains("TestSupport.approx(")
			if not has_dropin and re_report_3args.search(txt) == null:
				uncounted_report.append(name)
		if re_rel.search(txt) != null:
			broken_rel_paths.append(name)

	t.is_empty_arr(non_scenetree, "every smoke_*.gd extends SceneTree")
	t.is_empty_arr(missing_testsupport, "every runnable smoke uses TestSupport")
	t.is_empty_arr(missing_banner, "every runnable smoke emits TestSupport banner via Suite.finish() or TestSupport.report()")
	t.is_empty_arr(uncounted_report, "every TestSupport.report() smoke counts checks via TestSupport.check/approx or 3rd arg")
	t.is_empty_arr(broken_rel_paths, "no smoke hardcodes res:// + '..' (use TestSupport.find_repo_file)")

	quit(t.finish())
