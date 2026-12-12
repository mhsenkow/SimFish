extends SceneTree

# Smoke test for the unscripted small-mind fish voice:
#   - Compact plain-English sensory_brief() prompts (no raw JSON blob)
#   - Lexicon-driven MindProtoVoice thought & reply composition

const MindNarrator = preload("res://scripts/mind_narrator.gd")
const MindProtoVoice = preload("res://scripts/mind_proto_voice.gd")
const GuardianJournal = preload("res://scripts/guardian_journal.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_proto_voice")

	var ctx_calm: Dictionary = {
		"fish_id": "fish_1",
		"fish_name": "Nora",
		"species": "betta",
		"feel": "curious",
		"arousal": 0.30,
		"stress": 0.12,
		"felt_texture": "warm fins",
		"attention_workspace": "glass shadow",
		"known_words": PackedStringArray(["flakes", "hi"]),
		"familiarity": 0.72,
	}
	var ctx_wary: Dictionary = {
		"fish_id": "fish_2",
		"fish_name": "Phoebe",
		"species": "neon_tetra",
		"feel": "anxious",
		"arousal": 0.82,
		"stress": 0.78,
		"felt_texture": "tight gills",
		"attention_workspace": "bright ripple",
		"familiarity": 0.25,
	}

	# 1. Compact sensory prompts (no raw JSON dump).
	var brief: String = MindNarrator.sensory_brief(ctx_calm)
	t.check(brief.length() > 15 and brief.length() < 400, "sensory_brief is compact (%d chars)" % brief.length())
	t.check("{" not in brief and "}" not in brief, "sensory_brief contains no raw JSON braces")
	t.check("flakes" in brief, "sensory_brief includes learned keeper words")

	var prompt: String = MindNarrator.build_fish_thought_prompt(ctx_calm)
	t.check(prompt.length() < 1200, "thought prompt well under 2400 char cap (%d)" % prompt.length())
	t.check("Context: {" not in prompt, "thought prompt no longer dumps raw JSON Context")

	var reply_ctx: Dictionary = ctx_calm.duplicate(true)
	reply_ctx["keeper_text"] = "flakes?"
	reply_ctx["understood_words"] = ["flakes"]
	var rprompt: String = MindNarrator.build_fish_reply_prompt(reply_ctx)
	t.check("Context: {" not in rprompt, "reply prompt no longer dumps raw JSON Context")
	t.check("Senses:" in rprompt, "reply prompt uses Senses brief")

	# 2. Proto-mind thought composition reflects state & learned words.
	var th_calm: String = MindProtoVoice.compose_thought(ctx_calm)
	var th_wary: String = MindProtoVoice.compose_thought(ctx_wary)
	t.check(not th_calm.is_empty(), "calm proto thought non-empty: %s" % th_calm)
	t.check(not th_wary.is_empty(), "wary proto thought non-empty: %s" % th_wary)
	t.check(th_calm != th_wary, "distinct states produce distinct proto thoughts")
	t.check("glass shadow" in th_calm, "calm thought anchored in workspace focus")
	t.check(th_wary.ends_with("."), "high-arousal wary thought uses clipped punctuation")

	# 3. Proto-mind reply reflects comprehension & stress.
	var rep_known: String = MindProtoVoice.compose_reply(reply_ctx)
	t.check("flakes" in rep_known, "reply echoes understood keeper word: %s" % rep_known)

	var unk_ctx: Dictionary = ctx_calm.duplicate(true)
	unk_ctx["unknown_words"] = ["symphony"]
	var rep_unk: String = MindProtoVoice.compose_reply(unk_ctx)
	t.check(not rep_unk.is_empty() and ("sound" in rep_unk or "flakes" in rep_unk),
		"reply reacts honestly to unfamiliar sound: %s" % rep_unk)

	var rep_stress: String = MindProtoVoice.compose_reply(ctx_wary)
	t.check("tight gills" in rep_stress or "too loud" in rep_stress,
		"stressed reply reflects bodily tension: %s" % rep_stress)

	# 4. Evolving Theory of the Glass shifts with real tank telemetry.
	var th_stoic: Dictionary = GuardianJournal.tank_thesis({"ammonia": 0.02, "o2": 0.85, "max_generation": 3})
	t.equals(str(th_stoic.get("school", "")), "Walstad Stoicism", "healthy multi-gen tank adopts Walstad Stoicism")
	var th_cargo: Dictionary = GuardianJournal.tank_thesis({"ammonia": 0.05, "o2": 0.80, "hunger_avg": 0.80})
	t.equals(str(th_cargo.get("school", "")), "Cargo-Cult Flake Theology", "hungry tank adopts Cargo-Cult Flake Theology")
	var th_crisis: Dictionary = GuardianJournal.tank_thesis({"ammonia": 0.50, "o2": 0.30})
	t.equals(str(th_crisis.get("school", "")), "Apocalyptic Bureaucracy", "chemistry crisis adopts Apocalyptic Bureaucracy")

	quit(t.finish())
