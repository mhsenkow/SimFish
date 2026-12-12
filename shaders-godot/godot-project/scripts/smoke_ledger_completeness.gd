extends SceneTree

# VISUAL_TRUTH_500 #498 / QA-009 — campaign doc + ledger present; baseline stays clean (#492).


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ledger_completeness")
	var repo_root: String = TestSupport.find_repo_root()
	t.check(not repo_root.is_empty(), "repo root resolved from res://")
	var docs_dir := repo_root.path_join("docs")
	var pass_path := docs_dir.path_join("VISUAL_TRUTH_500.md")
	var ledger_path := docs_dir.path_join("VISUAL_TRUTH_LEDGER.md")
	t.check(FileAccess.file_exists(pass_path), "VISUAL_TRUTH_500.md exists at %s" % pass_path)
	t.check(FileAccess.file_exists(ledger_path), "VISUAL_TRUTH_LEDGER.md exists at %s" % ledger_path)

	var pass_text := FileAccess.get_file_as_string(pass_path)
	var ticked := 0
	for line in pass_text.split("\n"):
		if line.begins_with("- [x] **"):
			ticked += 1
	t.check(ticked > 0, "VISUAL_TRUTH_500 ticked items: %d" % ticked)

	var baseline_path := repo_root.path_join("scripts/smoke_baseline.txt")
	t.check(FileAccess.file_exists(baseline_path), "scripts/smoke_baseline.txt exists")
	var baseline_failures := _baseline_failure_line_count(FileAccess.get_file_as_string(baseline_path))
	t.equals(baseline_failures, 0, "smoke_baseline.txt has no known failures (#492)")

	quit(t.finish())


func _baseline_failure_line_count(text: String) -> int:
	var count := 0
	for line in text.split("\n"):
		var trimmed := line.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		count += 1
	return count
