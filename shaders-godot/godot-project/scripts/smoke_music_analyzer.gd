extends SceneTree

const _Analyzer = preload("res://scripts/music_analyzer.gd")

func _initialize() -> void:
	var _ts := TestSupport.Suite.new("smoke_music_analyzer")
	await process_frame
	var a: RefCounted = _Analyzer.new()
	var out: Dictionary = a.analyze(null, 0.016, 0.5, 0.4, 0.3, 0.45, 128.0)
	_ts.check(out.has("beat_phase"), "out.has('beat_phase')")
	_ts.check(out.has("onsets"), "out.has('onsets')")
	for i in 30:
		out = a.analyze(null, 0.016, 0.5 + sin(i * 0.4) * 0.2, 0.35, 0.25, 0.4, 128.0)
	_ts.check(float(out.get("confidence", 0.0)) >= 0.0, "float(out.get('confidence', 0.0)) >= 0.0")
	print("[smoke] music_analyzer OK")
	quit(_ts.finish())
