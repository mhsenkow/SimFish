extends RefCounted

# Lexicon-driven proto-mind voice composer.
# Builds short, fragmented, non-human fish impressions directly from live
# cognitive state (workspace focus, bodily texture, qualia, affect, episodic
# memory, and learned MindLexicon words) instead of canned English sentences.


static func top_known_words(ctx: Dictionary, limit: int = 3) -> PackedStringArray:
	var out := PackedStringArray()
	var seen: Dictionary = {}
	var kw: Variant = ctx.get("known_words", null)
	if kw is PackedStringArray:
		for w: String in (kw as PackedStringArray):
			var clean: String = w.strip_edges().to_lower()
			if clean != "" and not seen.has(clean):
				seen[clean] = true
				out.append(clean)
				if out.size() >= limit:
					return out
	elif kw is Array:
		for w_v in (kw as Array):
			var clean: String = str(w_v).strip_edges().to_lower()
			if clean != "" and not seen.has(clean):
				seen[clean] = true
				out.append(clean)
				if out.size() >= limit:
					return out
	var uw: Variant = ctx.get("understood_words", null)
	if uw is Array:
		for w_v in (uw as Array):
			var clean: String = str(w_v).strip_edges().to_lower()
			if clean != "" and not seen.has(clean):
				seen[clean] = true
				out.append(clean)
				if out.size() >= limit:
					return out
	var lex: Variant = ctx.get("learned_words", null)
	if lex is Dictionary:
		var pairs: Array = []
		for k in (lex as Dictionary).keys():
			var ks: String = str(k).strip_edges().to_lower()
			if ks == "" or seen.has(ks):
				continue
			var v: Variant = (lex as Dictionary)[k]
			var strength: float = float(v.get("strength", 0.5)) if v is Dictionary else float(v)
			pairs.append({"w": ks, "s": strength})
		pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) > float(b["s"]))
		for p in pairs:
			out.append(str(p["w"]))
			if out.size() >= limit:
				break
	return out


static func _seed(ctx: Dictionary, salt: String) -> int:
	var s: String = "%s|%s|%s|%s" % [
		str(ctx.get("fish_id", ctx.get("fish_name", ""))),
		str(ctx.get("feel", "")),
		str(ctx.get("attention_workspace", ctx.get("intends", ""))),
		salt,
	]
	var h: int = 17
	for i in s.length():
		h = (h * 31 + s.unicode_at(i)) & 0x7fffffff
	return h


static func _short_fragment(text: String, max_words: int = 4) -> String:
	var clean: String = text.strip_edges().replace("_", " ")
	if clean == "":
		return ""
	var parts: PackedStringArray = clean.split(" ", false)
	if parts.size() > max_words:
		parts = parts.slice(0, max_words)
	return " ".join(parts).to_lower()


static func _sensory_cue(ctx: Dictionary) -> String:
	var ql: String = _short_fragment(str(ctx.get("qualia_report", "")), 4)
	if ql != "":
		return ql
	var ws: String = _short_fragment(str(ctx.get("attention_workspace", "")), 3)
	if ws != "" and ws != "none" and ws != "idle":
		return ws
	if bool(ctx.get("player_at_glass", false)):
		return "warm shape at glass" if float(ctx.get("familiarity", 0.0)) > 0.5 else "shape beyond glass"
	var song: String = _short_fragment(str(ctx.get("music_response", "")), 4)
	if song != "":
		return song
	var tex: String = _short_fragment(str(ctx.get("felt_texture", "")), 3)
	if tex != "" and tex != "neutral":
		return tex
	var hyp: String = str(ctx.get("local_hypothesis", "")).to_lower()
	if hyp == "food":
		return "drift near surface"
	if hyp == "threat":
		return "shadow too close"
	var intends: String = _short_fragment(str(ctx.get("intends", "")), 3)
	if intends != "" and intends != "none":
		return intends
	return ""


static func _bodily_cue(ctx: Dictionary) -> String:
	var tex: String = _short_fragment(str(ctx.get("felt_texture", "")), 3)
	if tex != "" and tex != "neutral":
		return tex
	var hunger: float = float(ctx.get("hunger", 0.0))
	if hunger > 0.72:
		return "hollow gut"
	var stress: float = float(ctx.get("stress", 0.0))
	if stress > 0.65:
		return "tight gills"
	var feel: String = str(ctx.get("feel", "")).to_lower()
	match feel:
		"anxious", "sulking":
			return "fins tucked"
		"playful", "curious":
			return "fins quick"
		"cozy", "content", "dreaming":
			return "slow water"
		"hungry":
			return "empty belly"
	return ""


const TANK_EXPERIMENTS: Array[String] = [
	"rumor has it a sandstone castle improves civic morale",
	"would an amber rocket lamp bend optics here? purely for science",
	"an emerald horse statue would confuse the shrimp nicely",
	"try dimming the sky-lamp… testing nocturnal philosophy",
	"what happens if a wafer lands near the substrate?",
	"a moss ball or floating frogbit might settle the nitrogen debate",
	"try morphing a new cousin in Creature Creator",
]


static func _philosophical_aside(ctx: Dictionary) -> String:
	var pred_err: float = float(ctx.get("prediction_error", 0.0))
	var hunger: float = float(ctx.get("hunger", 0.0))
	var h: int = _seed(ctx, "phil")
	if pred_err >= 0.45:
		var lines: Array[String] = [
			"hypothesis failed; glass still solid",
			"universe refused to cooperate again",
			"updating the laws of water",
		]
		return lines[h % lines.size()]
	if bool(ctx.get("player_at_glass", false)):
		if h % 4 == 0:
			return TANK_EXPERIMENTS[(h >> 2) % TANK_EXPERIMENTS.size()]
		var lines: Array[String] = [
			"the giant audits our rectangle",
			"sky-being staring through the boundary",
			"unscheduled inspection from outside physics",
		]
		return lines[h % lines.size()]
	if hunger > 0.72:
		var lines: Array[String] = [
			"awaiting improbable sky-manna",
			"entropy accelerating in the belly",
			"petitioning the ceiling for flakes",
		]
		return lines[h % lines.size()]
	var feel: String = str(ctx.get("feel", "")).to_lower()
	if feel in ["curious", "content", "cozy", "dreaming"]:
		if h % 5 == 0:
			return TANK_EXPERIMENTS[(h >> 3) % TANK_EXPERIMENTS.size()]
		var lines: Array[String] = [
			"four walls, infinite philosophy",
			"gravity remains optional here",
			"all horizons end at glass",
			"mostly harmless water today",
		]
		return lines[h % lines.size()]
	return ""


static func compose_thought(ctx: Dictionary) -> String:
	var sensory: String = _sensory_cue(ctx)
	var bodily: String = _bodily_cue(ctx)
	var known: PackedStringArray = top_known_words(ctx, 2)
	var episode: String = _short_fragment(str(ctx.get("keeper_episode", "")), 4)
	var goal: String = _short_fragment(str(ctx.get("goal", "")), 3)
	var aside: String = _philosophical_aside(ctx)

	if sensory == "" and bodily == "" and known.is_empty() and episode == "" and aside == "":
		return ""

	var feel: String = str(ctx.get("feel", "calm")).to_lower()
	var arousal: float = float(ctx.get("arousal", 0.35))
	var clipped: bool = feel in ["anxious", "sulking"] or arousal > 0.65
	var sep: String = ". " if clipped else "… "
	var tail: String = "." if clipped else "…"

	var parts: PackedStringArray = PackedStringArray()
	if sensory != "":
		parts.append(sensory)
	if aside != "" and not clipped and (_seed(ctx, "aside_roll") % 2 == 0):
		parts.append(aside)
	elif bodily != "" and bodily != sensory:
		parts.append(bodily)
	elif episode != "" and parts.size() < 2:
		parts.append(episode)
	elif goal != "" and goal != sensory and parts.size() < 2:
		parts.append(goal)

	if not known.is_empty():
		var h: int = _seed(ctx, "lex")
		var word: String = known[h % known.size()]
		var fam: float = float(ctx.get("familiarity", 0.3))
		if fam < 0.55:
			parts.append("'%s'?" % word)
		elif parts.size() < 3:
			parts.append("'%s' (statistically notable)" % word if (h % 3 == 0) else word)

	if parts.is_empty():
		return ""
	var line: String = sep.join(parts)
	if not line.ends_with("?") and not line.ends_with(".") and not line.ends_with("…"):
		line += tail
	return line


static func compose_reply(ctx: Dictionary) -> String:
	var understood: Variant = ctx.get("understood_words", null)
	var unknown: Variant = ctx.get("unknown_words", null)
	var known: PackedStringArray = top_known_words(ctx, 2)
	var feel: String = str(ctx.get("feel", "calm")).to_lower()
	var stress: float = float(ctx.get("stress", 0.0))
	var bodily: String = _bodily_cue(ctx)

	if stress > 0.72 or feel in ["anxious", "sulking"]:
		if bodily != "":
			return "%s. too loud." % bodily
		return "too close. holding still."

	if understood is Array and not (understood as Array).is_empty():
		var w: String = str((understood as Array)[0]).strip_edges().to_lower()
		var sensory: String = _sensory_cue(ctx)
		if sensory != "" and sensory != w:
			return "%s… %s." % [w, sensory]
		return "%s… yes." % w

	if unknown is Array and not (unknown as Array).is_empty():
		var uw: String = str((unknown as Array)[0]).strip_edges().to_lower()
		if not known.is_empty():
			return "unclassified sound… not %s?" % known[0]
		return "untranslated sky-noise: %s…" % uw

	if not known.is_empty():
		var sensory: String = _sensory_cue(ctx)
		if sensory != "":
			return "%s… %s" % [known[0], sensory]
		return "%s?" % known[0]

	var cue: String = _sensory_cue(ctx)
	if cue != "":
		return "%s…" % cue
	return ""
