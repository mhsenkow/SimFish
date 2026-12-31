extends RefCounted

# Extract only voluntary introductions and self-reports from the existing
# bounded tank ledger. No profile, extra save fields or private fish dialogue.
const Narrator = preload("res://scripts/mind_narrator.gd")
const FEELINGS := ["sad", "happy", "excited", "tired", "worried", "lonely", "calm",
		"anxious", "stressed", "relaxed", "proud", "upset", "better", "okay", "peaceful"]


static func introduction(text: String) -> String:
	var plain := Narrator.prompt_safe_keeper_text(text)
	for start in ["call me ", "please call me ", "my name is "]:
		if not plain.to_lower().begins_with(start) or "?" in plain:
			continue
		var nick := plain.substr(start.length()).get_slice(" ", 0).rstrip("!,.")
		if nick.length() < 2 or nick.length() > 24 or nick.to_lower() in ["the", "a", "your", "my", "system", "assistant"]:
			return ""
		for letter in nick:
			if letter != "-" and letter.to_lower() == letter.to_upper():
				return ""
		return nick
	return ""


static func feeling(text: String) -> String:
	var low := text.to_lower().strip_edges().replace("’", "'")
	for start in ["i feel ", "i'm feeling ", "i am feeling ", "i'm ", "i am "]:
		if low.begins_with(start) and "?" not in low:
			var word := low.substr(start.length()).trim_prefix("really ").trim_prefix("so ").trim_prefix("very ").get_slice(" ", 0).rstrip(".,!")
			if word in FEELINGS:
				return word
	return ""


static func withdraws_name(text: String) -> bool:
	var low := text.strip_edges().to_lower().replace("’", "'").trim_prefix("please ")
	return low.begins_with("forget my name") or low.begins_with("don't call me ") or low.begins_with("stop calling me ")


static func remember(entries: Array, memory: Dictionary) -> void:
	for pair in entries:
		if not pair is Dictionary or not pair.get("text") is String:
			continue
		var text: String = pair.text
		# Withdrawal takes effect even if the local reply was interrupted.
		if withdraws_name(text):
			memory.erase("keeper_name")
		if not pair.get("local_chat") is bool or not pair.local_chat or not pair.get("said") is String or pair.said.strip_edges() == "":
			continue
		var nick := introduction(text)
		if nick != "":
			memory.keeper_name = nick
		var mood := feeling(text)
		if mood != "":
			memory.keeper_feeling = mood


# A human turn deserves attention even when there is no maintenance task.
# Return situational facts and a response cue, never an answer.
static func focus(ctx: Dictionary, memory: Dictionary) -> String:
	var text: String = ctx.keeper_text
	var low := text.to_lower().replace("’", "'").rstrip(".!?")
	if withdraws_name(text):
		ctx["personal"] = true
		ctx.subject = "respecting a request to stop using a nickname"
		return "The keeper prefers to go without a name."
	var name_now := introduction(text)
	var nick: String = name_now if name_now != "" else memory.get("keeper_name", "")
	var mood := feeling(text)
	var old: String = memory.get("keeper_feeling", "")
	var asks_name := "my name" in low or "what do you call me" in low or "who am i" in low or "what to call me" in low
	var asks_mood := "how i felt" in low or "how was i feeling" in low or "how did i feel" in low
	var greeting := low in ["hey", "hi", "hello", "hello everyone", "hi everyone", "i'm back", "i missed you", "good morning", "good night"]
	var thanks := low in ["thanks", "thank you", "thanks everyone", "i love you", "i love you all", "you're beautiful"]
	if not (asks_name or asks_mood or greeting or thanks or name_now != "" or mood != ""):
		return ""
	ctx["personal"] = true
	if nick != "":
		ctx["keeper_name"] = nick
		ctx.allowed_fish_names.append(nick)
	if name_now != "" or asks_name:
		ctx.subject = "the keeper's name"
		if nick == "":
			return "The keeper has not given a name."
		return "The keeper wants to be called %s." % nick
	if asks_mood:
		ctx.subject = "the keeper's earlier feeling"
		ctx["recalled_feeling"] = old
		if old == "":
			return "The keeper did not mention a feeling."
		return "%s felt %s earlier." % [nick if nick != "" else "The keeper", old]
	var who := nick if nick != "" else "The keeper"
	if mood != "":
		ctx["current_feeling"] = mood
		ctx.subject = "how the keeper feels"
		var prior := "Earlier, %s felt %s. " % [who, old] if old != "" and old != mood else ""
		return prior + "%s feels %s now. Listen kindly." % [who, mood]
	ctx.subject = "the keeper's kind words" if thanks else "a greeting"
	return "%s is visiting. The water feels %s." % [who, ctx.feel]
