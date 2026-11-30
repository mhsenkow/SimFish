extends SceneTree

# BEAUTY_2000 1821 — each creature has a small sound of its own.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_creature_voice")
	var script: GDScript = load("res://scripts/ambient_audio.gd") as GDScript
	t.check(script != null, "ambient audio loads")
	if script == null:
		quit(t.finish())
		return
	var audio: Node = script.new()
	root.add_child(audio)
	t.check(audio._mouth_size("guppy") < audio._mouth_size("oscar"), "a guppy's mouth is smaller")
	audio._pending.clear()
	audio.play_eat_sfx(0.5, "guppy")
	var peck: float = float(audio._pending[0][1])
	audio._pending.clear()
	audio.play_eat_sfx(0.5, "oscar")
	var bite: float = float(audio._pending[0][1])
	t.check(bite > peck, "a bigger mouth lasts longer")
	var pops: int = audio._bubble_bursts.size()
	audio.play_eat_sfx(0.4, "kuhli_loach")
	t.check(audio._bubble_bursts.size() > pops, "a loach clicks when it feeds")
	audio.play_startle_sfx(0.6)
	var whoosh := false
	for burst in audio._bubble_bursts:
		if bool((burst as Dictionary).get("whoosh", false)):
			whoosh = true
	t.check(whoosh, "a startle is a soft whoosh")
	audio._pending.clear()
	audio.play_birth_sfx("guppy")
	t.check(audio._pending.size() >= 6, "a birth is three notes")
	var f0: float = float(audio._pending[0][0])
	var f2: float = float(audio._pending[2][0])
	var f4: float = float(audio._pending[4][0])
	t.check(f0 <= f2 and f2 <= f4, "the birth figure rises")
	audio._pending.clear()
	audio.play_death_sfx("guppy")
	t.check(audio._pending.size() == 2, "a death is one soft note")
	audio._pending.clear()
	audio.play_courtship_sfx("guppy")
	t.check(audio._pending.size() >= 4, "courtship is a call and an answer")
	t.check(float(audio._pending[0][10]) < 0.0, "the call sits to one side")
	t.check(float(audio._pending[2][10]) > 0.0, "the answer sits to the other")
	audio._pending.clear()
	audio.play_school_stab(0.8)
	t.check(audio._pending.size() > 0 and float(audio._pending[0][2]) < 0.08, "a school flash is faint")
	audio.play_croak_sfx()
	t.check(audio._pending.size() > 2, "a gourami can croak")
	var src: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(src.contains("VOICE_UNDER_MUSIC_DB"), "a voice stays under the music")
	var fish_src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fish_src.contains("\"croak\""), "displaying gourami croak")
	var snail_src: String = FileAccess.get_file_as_string("res://scripts/snail.gd")
	t.check(snail_src.contains("\"rasp\""), "a snail rasps up close")
	quit(t.finish())
