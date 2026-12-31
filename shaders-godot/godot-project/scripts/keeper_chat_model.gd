extends RefCounted

# The GGUF gets a small, fresh snapshot per turn. Never prompt it with the
# template reply, or let a stored fish, slot or keeper name supply a role tag.
const Grounding := preload("res://scripts/guardian_grounding.gd")
const Narrator := preload("res://scripts/mind_narrator.gd")
const TankMind := preload("res://scripts/tank_mind.gd")
const Dialogue := preload("res://scripts/tank_dialogue.gd")
const FishVoice := preload("res://scripts/mind_context.gd")
const Listener := preload("res://scripts/tank_chat_listener.gd")
const HUNGER_TRIGGER := 0.55


static func water_state(o2: float, ammonia: float, nitrite: float) -> String:
	if o2 < 0.5:
		return "thin_air"
	return "fouled" if ammonia >= 0.18 or nitrite >= 0.18 else "steady"


static func _plain(value: String, limit: int = 80) -> String:
	var clean := Narrator.prompt_safe_keeper_text(value)
	for ch in ["<", ">", "|", "{", "}", "[", "]", "`", ":"]:
		clean = clean.replace(ch, "")
	return clean.strip_edges().left(limit)


# The episodic store includes internal workspace summaries as well as
# observations. Use only sensory memories when priming a spoken answer.
static func _memory_text(value: String) -> String:
	var text := _plain(value)
	for term in ["mind on ", "leaning toward", "after memory", "idle", "workspace", "salience", "focus=", "_"]:
		if term in text.to_lower():
			return ""
	return text


static func _fish_facts(sim: Node, fish: Fish, ctx: Dictionary, facts: PackedStringArray) -> void:
	var mind := FishVoice.build_for_keeper_turn(fish, sim)
	var species := _plain(fish.species.replace("_", " "), 28)
	var name := _plain(fish.fish_name, 24)
	ctx["speaker"] = name if name != "" else "Fish"
	ctx["feel"] = "wary" if ctx.wary else mind.feel
	ctx["hunger"] = fish.hunger
	ctx["stress"] = maxf(fish.stress, fish.spooked)
	var style := Narrator.voice_style_label(str(fish.id), fish.personality, species)
	facts.append("%s is a %s %s." % [ctx.speaker, style, species])
	facts.append("%s feels %s and wants to %s." % [ctx.speaker, ctx.feel,
		"find company" if mind.get("goal") == "company" else mind.get("goal", "drift")])
	if fish.familiarity > 0.45:
		facts.append("%s knows the keeper well." % ctx.speaker)
	var friends: PackedStringArray = mind.get("bond_names", PackedStringArray())
	if not friends.is_empty():
		ctx["friend"] = _plain(friends[0], 28)
		facts.append("%s is a friend of %s." % [ctx.friend, ctx.speaker])
	if fish._dream_wisp != "" and ctx.intent == "dream":
		facts.append("Dream: " + _plain(fish._dream_wisp))
	else:
		for episode in FishVoice.voice_episodes(fish, 4):
			if episode.kind in ["keeper_word", "keeper"]:
				continue
			var memory := _memory_text(episode.text)
			if not memory.is_empty():
				facts.append("%s remembers %s." % [ctx.speaker, memory.rstrip(".")])
				break
	if fish._asleep:
		facts.append("%s is asleep." % ctx.speaker)
	elif fish.current_mode == Fish.Mode.FLEE:
		facts.append("%s is fleeing." % ctx.speaker)


# Make one fresh roster for tank speech. The ambient name cache only checks
# head count, so it cannot detect a rename or a one-for-one change of fish.
static func _tank_roster(sim: Node, st: Dictionary, ctx: Dictionary, memory: Dictionary) -> void:
	ctx["tank"] = true
	ctx["feel"] = Dialogue.feel_word(st)
	ctx["stress"] = st.max_stress
	ctx["hunger"] = st.max_hunger
	ctx["snails"] = sim.get("snail_count") != null and sim.snail_count > 0
	ctx["shrimp"] = false
	ctx["clams"] = false
	var live: Array = sim.living_creatures() if sim is SimDriver else TankMind._fish_list(sim)
	var names := PackedStringArray()
	var tokens: PackedStringArray = TankMind.parse_keeper_words(ctx.keeper_text).tokens
	var utterance := " " + " ".join(tokens) + " "
	var prior := " " + " ".join(TankMind.parse_keeper_words(memory.get("last_reply", "")).tokens) + " "
	var continuation: bool = ctx.followup or tokens.has("he") or tokens.has("she") or tokens.has("they") \
			or tokens.has("them") or tokens.has("him") or tokens.has("her")
	var named: Array[Fish] = []
	var grazers: Array[Dictionary] = []
	for resident in live:
		if not is_instance_valid(resident) or resident.is_queued_for_deletion():
			continue
		if resident is Fish:
			if resident._dying:
				continue
			var nickname := _plain(resident.fish_name, 24)
			if nickname.is_empty():
				continue
			names.append(nickname)
			if " " + nickname.to_lower() + " " in utterance:
				named.append(resident)
			continue
		var group := ""
		var who := ""
		var detail := ""
		if resident is Shrimp:
			group = "shrimp"
			who = _plain(resident.shrimp_name, 24)
			detail = {Shrimp.Mode.NIBBLE: "nibbling", Shrimp.Mode.CLIMB: "climbing",
					Shrimp.Mode.REST: "resting", Shrimp.Mode.FORAGE_WASTE: "foraging",
					Shrimp.Mode.CLEAN: "cleaning", Shrimp.Mode.WANDER: "exploring",
					Shrimp.Mode.COURT: "courting", Shrimp.Mode.HUNT: "hunting"}.get(resident.current_mode, "")
			if resident.is_gravid:
				detail = "carrying eggs"
		elif resident is Clam and not resident._dead:
			group = "clams"
			who = _plain(resident.clam_name, 24)
			detail = ["resting", "opening its shell", "filtering water", "closing its shell"][resident.current_mode]
		elif resident.get("snail_name") != null:
			group = "snails"
			who = _plain(resident.snail_name, 24)
			if resident._clamped or resident._paused:
				detail = "resting"
			elif is_instance_valid(resident._attached_lily_pad):
				detail = "under a lily pad"
			elif is_instance_valid(resident._attached_plant):
				detail = "on a plant"
			elif resident._film_dwell > 0:
				detail = "under the surface"
			elif not resident._sinking:
				detail = "on the glass" if absf(resident.wall_normal.y) < 0.1 else "crawling"
		if group != "":
			ctx[group] = true
			if not who.is_empty():
				names.append(who)
			if detail != "":
				var animal := "shrimp" if group == "shrimp" else group.trim_suffix("s")
				var fact := "%s is %s." % [who + " the " + animal if who != "" else "One " + animal, detail]
				if not ctx.has(group + "_detail"):
					ctx[group + "_detail"] = fact
				var token := " " + who.to_lower() + " "
				if who != "" and (token in utterance or (continuation and token in prior)):
					grazers.append({"group": group, "name": who, "fact": fact})
	ctx["has_animals"] = ctx.has_fish or ctx.snails or ctx.shrimp or ctx.clams
	ctx["speaker"] = "The residents" if ctx.has_animals else "The tank"
	# Sentence-initial groups are common nouns, not invented proper names.
	names.append_array(PackedStringArray(["Snails", "Shrimp", "Clams", "Fish", "Algae", "Oxygen", "One", "Breathing"]))
	ctx["allowed_fish_names"] = names
	var target: Fish = named.front() if named.size() == 1 else null
	if named.is_empty() and grazers.size() == 1:
		ctx["grazer"] = grazers.front()
	elif named.is_empty() and memory.has("about_id") and continuation:
		target = Dialogue.fish_by_id(sim, str(memory.about_id))
	if target != null:
		ctx["about_id"] = str(target.id)
		ctx["about"] = _plain(target.fish_name, 24)
		ctx["about_state"] = Dialogue._state_word(target)
		ctx["about_species"] = _plain(target.species.replace("_", " "), 28)
		ctx["about_activity"] = ["swimming", "looking for food", "courting", "spawning", "fleeing", "resting"][target.current_mode]


# Use a small fact set scoped to this question. Packing all the aquarium's
# concerns into every prompt makes the tiny model answer whichever comes last.
static func _tank_focus(sim: Node, st: Dictionary, ctx: Dictionary, memory: Dictionary) -> String:
	var personal := Listener.focus(ctx, memory)
	if personal != "":
		return personal
	var heard := TankMind.parse_keeper_words(ctx.keeper_text)
	var words: PackedStringArray = heard.tokens
	if ctx.has("grazer"):
		ctx.subject = ctx.grazer.group
		return ctx.grazer.fact
	if "watch" in words and "together" in words:
		for group in ["snails", "shrimp", "clams"]:
			if ctx.has(group + "_detail"):
				ctx.subject = group
				return ctx[group + "_detail"]
		if ctx.floaters or ctx.planted:
			ctx.subject = "plants"
		elif ctx.has_fish:
			ctx.subject = "neighbors"
		else:
			words.append("lights")
	if ctx.followup and not ctx.has("about"):
		var topic: String = memory.get("last_topic", "")
		words.append(topic)
		heard.topics.append(topic)
		ctx.subject = "more about " + topic if topic != "" else "the latest observation"
		if topic == "friends":
			ctx.intent = "friend"
		if topic == "dreams":
			ctx.intent = "dream"
	var residents := PackedStringArray()
	if ctx.has_fish:
		residents.append("fish including " + _plain(st.names))
	for group in ["snails", "shrimp", "clams"]:
		if ctx[group]:
			residents.append(group)
	var roster := "Here live " + ", ".join(residents) + "." if ctx.has_animals else "No animals live here."
	var light := "It is dark." if ctx.daylight < 0.28 else "It is daylight."
	var water := {"thin_air": "There is low oxygen in the water.",
			"steady": "The water feels fine.", "fouled": "Waste is building up in the water."}[ctx.water_state] as String
	if ctx.has_animals and ctx.water_state == "thin_air":
		water += " Breathing is hard."
	var garden := "Some rooted plants are struggling." if ctx.get("weak_plant", false) else "Rooted plants grow here."
	if not ctx.planted:
		garden = "No rooted plants live here."
	if ctx.floaters:
		garden += " Floating plants shade the surface."
	var hungry := "%s is hungry." % _plain(st.hungriest, 24) if st.hungry_n > 0 else "No hungry fish."
	var mood := "The shared mood is %s." % ctx.feel
	if st.max_stress > 0.55:
		mood += " %s feels uneasy." % _plain(st.tensest, 24)
	elif st.asleep > 0:
		mood += " Some fish are asleep."
	if "promise" in words or "promised" in words or "promises" in words or Dialogue.detect_promise(ctx.keeper_text) != "":
		ctx.subject = "the keeper's promise"
		var pledge: Dictionary = memory.get("promise", {})
		if pledge.get("kind") in ["water", "air", "feed"] and pledge.get("status") in ["open", "kept", "broken"]:
			ctx["promise_status"] = pledge.status
			ctx["pledge"] = {"air": "help with oxygen", "feed": "feed the fish", "water": "improve the water"}[pledge.kind]
			var outcome: String = {"open": "still waiting", "kept": "already done", "broken": "not done in time"}[pledge.status]
			return "The keeper promised to %s. Status: %s." % [ctx.pledge, outcome]
		ctx["promise_status"] = "none"
		return "No promise is recorded."
	if ctx.intent == "dream":
		var dream: Dictionary = TankMind.ensure(sim).get("last_dream", {})
		var scene := _memory_text(str(dream.get("line", "")).trim_prefix("we dreamed "))
		ctx["dream_known"] = not scene.is_empty()
		return "Last dream: " + scene if ctx.dream_known else "No dream is remembered."
	if ctx.intent == "friend":
		var pair := Dialogue._closest_pair(sim, true)
		if pair.size() >= 2 and pair[0] in ctx.allowed_fish_names and pair[1] in ctx.allowed_fish_names:
			return "%s and %s are friends." % [_plain(pair[0], 24), _plain(pair[1], 24)]
		return "No close pair is known. " + roster
	if ctx.has("about"):
		ctx.subject = ctx.about
		return "%s the %s is %s. %s is %s." % [ctx.about, ctx.about_species, ctx.about_state, ctx.about, ctx.about_activity]
	if "remember" in words or "happened" in words or "news" in words or "recently" in words:
		ctx.subject = "recent memories"
		var event := _memory_text(st.event)
		if event != "":
			return "Latest event: " + event
		if memory.get("last_reply", "") != "":
			return "Last shared observation: " + _plain(str(memory.last_reply))
		return "No recent event is remembered."
	for group in ["snails", "shrimp", "clams"]:
		if group in words or group.trim_suffix("s") in words:
			ctx.subject = group
			return ctx.get(group + "_detail", "%s live here." % group.capitalize()) if ctx[group] \
					else "No %s live here. " % group + roster
	if ctx.subject == "neighbors" or "residents" in words or "everyone" in words and "who" in words:
		ctx.subject = "the animals who live here"
		return roster
	if ctx.subject in ["plants", "leaves", "floaters", "surface", "roots"] or "plants" in words or "floaters" in words:
		return garden
	if "algae" in words:
		ctx.subject = "algae"
		return "Algae are blooming." if ctx.bloom else "Some algae are present." if ctx.algae else "No visible algae."
	if heard.topics.has("water") or heard.topics.has("air") or "breathe" in words:
		ctx["water_question"] = true
		return light + " " + water
	if heard.topics.has("light") or "lights" in words:
		return light + " " + mood
	if heard.topics.has("food") or "hungriest" in words:
		ctx.subject = "who needs food"
		if st.hungry_n > 0:
			ctx["hungry_name"] = _plain(st.hungriest, 24)
		return hungry if ctx.has_fish else roster + " No fish live here."
	if ctx.water_state != "steady":
		ctx.subject = "the water"
		ctx["water_question"] = true
		return mood + " " + water
	if "feeling" in words or "feel" in words or "mood" in words:
		ctx.subject = "the shared mood"
		return mood
	if st.max_stress > 0.55:
		ctx.subject = "who feels uneasy"
		return mood
	if st.hungry_n > 0:
		ctx.subject = "who needs food"
		return mood + " " + hungry
	if ctx.bloom or ctx.get("weak_plant", false):
		ctx.subject = "the algae bloom" if ctx.bloom else "plant health"
		return "Algae are blooming." if ctx.bloom else garden
	return "%s %s %s" % [mood, water, roster if ctx.has_animals else garden]


# Only compare verified observations across turns from this same speaker.
# A click may have opened a tool without changing anything in the aquarium.
static func observations(ctx: Dictionary) -> Dictionary:
	var snapshot := {"water": ctx.water_state, "light": ctx.daylight >= 0.28,
			"hungry": ctx.get("hunger", 0.0) > HUNGER_TRIGGER, "stressed": ctx.stress > 0.55}
	if ctx.get("tank", false):
		for key in ["has_fish", "snails", "shrimp", "clams", "bloom", "planted", "floaters"]:
			snapshot[key] = ctx[key]
	return snapshot


static func changes_since(before: Dictionary, current: Dictionary) -> PackedStringArray:
	var changes := PackedStringArray()
	if before.has("water") and before.water != current.water:
		changes.append({"thin_air": "Oxygen has fallen.", "steady": "The water has recovered.",
				"fouled": "Waste has built up."}[current.water])
		if before.water == "thin_air" and current.water == "steady":
			changes.append("Breathing is easier.")
	if before.has("hungry") and before.hungry != current.hungry:
		changes.append("Hunger has returned." if current.hungry else "Hunger has eased.")
	if before.has("stressed") and before.stressed != current.stressed:
		changes.append("Tension has risen." if current.stressed else "Tension has eased.")
	if before.has("light") and before.light != current.light:
		changes.append("Daylight has come." if current.light else "It has grown dark.")
	for key in ["has_fish", "snails", "shrimp", "clams", "bloom", "planted", "floaters"]:
		if before.has(key) and current.has(key) and before[key] != current[key]:
			var feature: String = {"has_fish": "fish", "bloom": "an algae bloom", "planted": "rooted plants",
					"floaters": "floating plants"}.get(key, key)
			changes.append(("New here: " if current[key] else "No longer seen: ") + feature + ".")
	return changes


# Keep the relevant sensation close to the completion cursor. A greeting or a
# broad care question makes room for the most pressing need. Specific questions
# keep their subject, even if the speaker has other things on its mind.
static func _subject(ctx: Dictionary) -> String:
	var parsed := TankMind.parse_keeper_words(ctx.keeper_text)
	var topics: PackedStringArray = parsed.topics
	var words: PackedStringArray = parsed.tokens
	if ctx.has("change") and ("changed" in words or "different" in words or ("better" in words and "i" not in words) \
			or ("now" in words and words.size() <= 3)):
		return "changes since the last conversation"
	var explicit_recall: bool = not ctx.get("tank", false) or "ask" in words or "asked" in words \
			or "question" in words or "said" in words
	if explicit_recall and ctx.has("last_topic") and ("remember" in words or "recall" in words or "asked" in words or "ask" in words) \
			and ("asked" in words or "what" in words or "last" in words or words.size() <= 3):
		return "memory of the keeper asking about " + ctx.last_topic
	if "who" in words and ("lives" in words or "here" in words):
		return "neighbors"
	if "resting" in words or "rest" in words:
		return "need for rest"
	if "breathe" in words:
		return "breathing"
	if "else" in words or "another" in words:
		if ctx.planted and ctx.get("last_topic") != "plants":
			return "other observations about nearby plants"
		return "other observations about neighbors" if ctx.has_fish else "other observations about light"
	for word in ["shrimp", "snails", "plants", "leaves", "friends", "surface", "roots", "floaters"]:
		if word in words:
			return word
	if ("why" in words or "now" in words or "more" in words) and ctx.has("last_topic"):
		return "feelings about " + ctx.last_topic
	match ctx.intent:
		"about": return "the named fish"
		"dream": return "dreams"
		"friend": return "friendship with " + ctx.friend if ctx.has("friend") else "friendships"
		"thinking": return "thoughts"
	if topics.has("water") or topics.has("air"):
		return {"steady": "water", "thin_air": "difficulty breathing", "fouled": "water quality"}[ctx.water_state]
	if topics.has("food"):
		return "hunger" if ctx.get("hunger", 0.0) > HUNGER_TRIGGER else "appetite"
	if topics.has("light") or "lights" in str(ctx.keeper_text).to_lower():
		return "the light"
	if "remember" in words:
		return "memories"
	if ctx.water_state != "steady":
		return "the water"
	if ctx.wary or ctx.stress > 0.6:
		return "uneasiness"
	if ctx.get("hunger", 0.0) > HUNGER_TRIGGER:
		return "hunger"
	return "current feelings"


static func followup(text: String) -> bool:
	var words := " ".join(TankMind.parse_keeper_words(text).tokens)
	return words in ["why", "why is that", "how come", "who", "which one", "who exactly",
			"how so", "what do you mean", "why do you think that", "tell me more", "more",
			"what about them", "what about him", "what about her", "and then", "really", "go on"]


static func _tank_cue(ctx: Dictionary) -> String:
	if ctx.has("pledge"):
		return "A short, kind reply about the promise to " + ctx.pledge
	if ctx.has("hungry_name"):
		return "A short answer naming the hungry fish"
	if ctx.has("about"):
		return "The tank describes what %s is doing" % ctx.about if ctx.followup \
				else "The tank describes how %s is feeling" % ctx.about
	if ctx.subject == "the animals who live here":
		return "The tank lists the kinds of animals living here"
	if ctx.subject in ["snails", "shrimp", "clams"]:
		return "The tank describes the activity it sees among the %s" % ctx.subject
	if ctx.subject == "the keeper's name":
		if Listener.introduction(ctx.keeper_text) != "":
			return "A friendly greeting to " + ctx.keeper_name
		return "The tank addresses the keeper by name" if ctx.has("keeper_name") else "The tank asks the keeper for a name"
	if ctx.has("recalled_feeling"):
		return "A short, kind reply about how %s felt" % ctx.get("keeper_name", "the keeper")
	if ctx.subject == "how the keeper feels":
		return "The tank offers %s quiet company" % ctx.get("keeper_name", "the keeper")
	if ctx.get("personal", false):
		return "The tank answers its keeper gently in a few words"
	var voice := "The residents speak together as we" if ctx.has_animals else "The aquarium itself speaks"
	return "%s about %s in a few words" % [voice, ctx.subject]


static func build(sim: Node, fish: Fish, text: String, history: Array, result: Dictionary) -> Dictionary:
	var speech := _plain(text, 120)
	var event: Dictionary = result.get("notice", {})
	if sim == null or (speech.is_empty() and event.is_empty()):
		return {"prompt": "", "context": {}}
	var st := TankMind.keeper_state(sim)
	var intent := Dialogue.detect_intent(sim, speech)
	var ctx := {"situation": "local_chat", "intent": intent.intent, "daylight": st.daylight,
		"wary": bool(result.get("too_wary", false)) or bool(result.get("tank_blocks_words", false)),
		"ammonia": st.ammonia, "nitrite": st.nitrite, "dissolved_o2": st.o2,
		"has_fish": st.n > 0, "allowed_fish_names": FishVoice._allowed_fish_names(sim), "keeper_text": speech}
	var facts := PackedStringArray()
	var memory: Dictionary = result.get("tank_memory", {}) if fish == null else {}
	if fish == null:
		ctx["followup"] = followup(speech)
		_tank_roster(sim, st, ctx, memory)
	else:
		_fish_facts(sim, fish, ctx, facts)
	var about := Dialogue.fish_by_id(sim, intent.about_id)
	if about != null:
		facts.append("%s is %s." % [_plain(about.fish_name, 24), Dialogue._state_word(about)])
	if fish != null:
		facts.append("%s is %shungry." % [ctx.speaker, "" if fish.hunger > HUNGER_TRIGGER else "not "])
	elif st.n > 0 and st.hungry_n == 0:
		facts.append("No one is hungry.")
	ctx["water_state"] = water_state(st.o2, st.ammonia, st.nitrite)
	facts.append({"thin_air": "There is low oxygen in the water. Breathing is hard.",
		"steady": "The water feels fine.", "fouled": "Waste in the water stings the gills."}[ctx.water_state])
	facts.append("It is dark." if st.daylight < 0.28 else "It is daylight.")
	ctx["bloom"] = sim.get("bloom_intensity") != null and sim.bloom_intensity > 0.55
	ctx["algae"] = ctx.bloom or (sim.get("algae") is Array and not sim.algae.is_empty())
	if ctx.bloom:
		facts.append("Algae are blooming.")
	ctx["planted"] = sim.get("plants") is Array and not sim.plants.is_empty()
	if ctx.planted:
		var weak := false
		for plant in sim.plants:
			if is_instance_valid(plant) and plant is Plant and plant.health < 0.45:
				weak = true
				break
		ctx["weak_plant"] = weak
		facts.append("Some plants are struggling." if weak else "Plants grow here.")
	ctx["floaters"] = sim.get("surface_plant_biomass") != null and sim.surface_plant_biomass > 0.0
	if ctx.floaters:
		facts.append("Floating plants shade the surface.")
	if fish != null:
		ctx["snails"] = sim.get("snail_count") != null and sim.snail_count > 0
		ctx["shrimp"] = sim.get("shrimp") is Array and not sim.shrimp.is_empty()
		if ctx.snails:
			facts.append("Snails live here.")
		if ctx.shrimp:
			facts.append("Shrimp live here.")
	var before: Dictionary = result.get("previous_state", {})
	var changes := changes_since(before, observations(ctx))
	if not changes.is_empty():
		ctx["change"] = " ".join(changes)
		facts.append("Since the last conversation: " + ctx.change)
	elif not before.is_empty():
		ctx["change"] = "Water, appetite, tension and light feel much the same."
	var previous := PackedStringArray()
	var turns := PackedStringArray()
	for turn in history.slice(-4):
		if not turn is Dictionary or turn.get("role") not in ["user", "assistant"]:
			continue
		var line := _plain(str(turn.get("text", "")), 90)
		if line == "":
			continue
		var from_keeper: bool = turn.role == "user"
		if not from_keeper:
			previous.append(line)
		else:
			var parsed := TankMind.parse_keeper_words(line)
			if "lights" in parsed.tokens:
				parsed.topics.append("light")
			for topic in ["food", "light", "water", "air", "mind", "calm", "plants", "snails", "shrimp", "friends", "floaters"]:
				if topic in parsed.topics or topic in parsed.tokens:
					ctx["last_topic"] = topic
					ctx["last_question"] = line
					break
		turns.append("%s: \"%s\"" % ["Keeper" if from_keeper else ctx.speaker, line])
	if memory.has("last_question") and memory.has("last_topic"):
		ctx["last_question"] = _plain(str(memory.last_question), 90)
		ctx["last_topic"] = _plain(str(memory.last_topic), 28)
	ctx["previous"] = previous
	if not event.is_empty() and fish == null:
		return _notice(sim, st, ctx, event)
	if result.get("last_action", "") != "":
		turns.append("Keeper action: " + _plain(str(result.last_action)))
	if result.get("question", "") != "":
		turns.append("%s asked: %s" % [ctx.speaker, _plain(str(result.question))])
	turns.append("The keeper says, \"%s\"" % speech)
	var verb := "describe their" if fish == null and st.n > 0 else "describes its"
	ctx["subject"] = _subject(ctx)
	# Recall and comparisons need only the relevant exchange. The small model
	# tends to answer with a stray fact about daylight given the whole tank.
	if ctx.subject.begins_with("memory of"):
		facts = PackedStringArray(["Earlier question: \"%s\" Topic: %s." % [
				ctx.last_question, ctx.last_topic]])
		turns = PackedStringArray([turns[-1], "%s tells the keeper the topic of the earlier question: \"" % ctx.speaker])
	elif ctx.subject == "other observations about nearby plants":
		var garden := "Some rooted plants look weak." if ctx.weak_plant else "Rooted plants grow here."
		if ctx.floaters:
			garden += " There are floating leaves overhead."
		facts = PackedStringArray([garden])
		turns = PackedStringArray([turns[-1], "%s describes the plants in a few words: \"" % ctx.speaker])
	elif ctx.subject == "changes since the last conversation":
		ctx["comparison"] = true
		facts = PackedStringArray(["What has changed for %s? %s" % [ctx.speaker, ctx.change]])
		if ctx.change.begins_with("Hunger"):
			ctx.subject = "change in hunger"
			facts.append("Current appetite: %s." % [
					"hungry" if ctx.get("hunger", 0.0) > HUNGER_TRIGGER else "not hungry"])
		turns = PackedStringArray([turns[-1], "%s describes the %s in a few words: \"" % [ctx.speaker, ctx.subject]])
	elif fish == null:
		facts = PackedStringArray([_tank_focus(sim, st, ctx, memory)])
		# Replaying an unrelated answer often makes the small model repeat it.
		# Carry only the immediate exchange for continuations.
		if result.get("question", "") == "":
			turns = turns.slice(-3 if ctx.followup else -1)
		if ctx.followup and memory.get("last_reply", "") != "":
			turns = PackedStringArray(["Tank: \"%s\"" % _plain(memory.last_reply), turns[-1]])
		if result.get("last_action", "") != "":
			turns.insert(0, "Last tool: " + _plain(str(result.last_action)))
		turns.append(_tank_cue(ctx) + ": \"")
	else:
		turns.append("%s %s %s in one short sentence: \"" % [ctx.speaker, verb, ctx.subject])
	var prompt := "A conversation at the aquarium. %s\n%s" % [" ".join(facts), "\n".join(turns)]
	if fish == null and result.get("question", "") == "":
		if ctx.get("water_question", false) and ctx.water_state == "thin_air" and "breath" in speech.to_lower():
			prompt = "%s\nQuestion: How does breathing feel when oxygen is low?\nShort answer: \"" % facts[0]
		elif ctx.get("comparison", false):
			prompt = "%s\nQuestion: %s\nShort answer: \"" % [ctx.change, speech]
		elif ctx.get("water_question", false) and ctx.water_state != "steady":
			prompt = "%s\nQuestion: %s\nShort answer: \"" % [facts[0], speech]
		elif ctx.has("current_feeling"):
			prompt = "%s: \"%s\"\nA gentle response to %s from a friend: \"" % [
					ctx.get("keeper_name", "Keeper"), speech, ctx.get("keeper_name", "the keeper")]
		elif ctx.has("pledge") and Dialogue.detect_promise(speech) != "":
			prompt = "%s\nKeeper: \"%s\"\nA grateful reply from the aquarium: \"" % [facts[0], speech]
		elif ctx.has("about") and ctx.followup:
			prompt = "%s\nQuestion: What is %s doing now?\nShort answer: \"" % [facts[0], ctx.about]
		elif ctx.get("personal", false) or ctx.has("pledge"):
			prompt = "Aquarium notes: %s\nKeeper: \"%s\"\n%s: \"" % [facts[0], speech, _tank_cue(ctx)]
	return {"prompt": prompt, "context": ctx}


# Repeating the same transcript makes the small model repeat its previous
# answer. Keep the live facts and current question, with a fresh response cue.
static func retry_prompt(prompt: String, ctx: Dictionary) -> String:
	var pronoun := "we" if ctx.speaker == "The residents" else "I"
	if ctx.has("pledge"):
		return "%s\nQuestion: What did the keeper promise?\nShort answer: \"" % prompt.get_slice("\n", 0)
	if ctx.has("hungry_name"):
		return "%s\nQuestion: Who is hungry?\nShort answer: \"" % prompt.get_slice("\n", 0)
	if ctx.has("about"):
		return "%s\nOnly one fact about %s, in a short sentence: \"" % [prompt.get_slice("\n", 0), ctx.about]
	if ctx.has("recalled_feeling"):
		if ctx.recalled_feeling != "":
			return "%s\nQuestion: Which feeling did %s mention?\nOne word answer: \"" % [
					prompt.get_slice("\n", 0), ctx.get("keeper_name", "the keeper")]
		return "%s\nHow did the keeper feel earlier?\nShort answer: \"" % prompt.get_slice("\n", 0)
	if ctx.get("tank", false) and ctx.subject in ["snails", "shrimp", "clams"] and ctx[ctx.subject]:
		var fact: String = ctx.grazer.fact if ctx.has("grazer") else ctx.get(ctx.subject + "_detail", "")
		if not fact.is_empty():
			return _activity_prompt(fact, ctx.subject)
	if ctx.subject == "change in hunger":
		return "%s\nKeeper: \"%s\"\nHow hungry is %s now? %s answers: \"" % [
				prompt.get_slice("\n", 0), ctx.keeper_text, ctx.speaker, ctx.speaker]
	if ctx.get("tank", false) and ctx.get("comparison", false) and "water has recovered" in ctx.change:
		return "%s\nQuestion: What has changed?\nShort answer: \"" % ctx.change
	if ctx.get("tank", false) and (ctx.get("water_question", false) or ctx.get("comparison", false)):
		var topic: String = "low oxygen" if ctx.water_state == "thin_air" else ctx.subject
		return "%s\nKeeper: \"%s\"\nA short reply about %s: \"" % [prompt.get_slice("\n", 0), ctx.keeper_text, topic]
	if ctx.get("tank", false) and ctx.subject in ["snails", "shrimp", "clams", "the animals who live here",
			"the keeper's name"]:
		return "%s\nQuestion: %s\nShort answer: \"" % [prompt.get_slice("\n", 0), ctx.keeper_text]
	if ctx.subject.begins_with("memory of"):
		# The ordinary first-person cue can reverse who asked whom. Keep
		# the actual roles and the original wording when recovering recall.
		return "Keeper asked %s: \"%s\"\nKeeper: \"%s\"\n%s repeats the keeper's earlier question: \"" % [
				ctx.speaker, ctx.last_question, ctx.keeper_text, ctx.speaker]
	return "%s\nKeeper: \"%s\"\n%s replies about %s using '%s': \"" % [
			prompt.get_slice("\n", 0), ctx.keeper_text, ctx.speaker, ctx.subject, pronoun]


static func accept(line: String, context: Dictionary) -> String:
	if context.is_empty():
		return ""
	# The opening quote belongs to the prompt. Do not display a second
	# speaker, dialogue attribution, or reasoning after the closing quote.
	var candidate := line.strip_edges().trim_prefix("\"").get_slice("\"", 0).strip_edges()
	# A one-word activity is enough when it matches the actual live behavior.
	if context.get("tank", false) and not context.has("notice") and context.subject in ["snails", "shrimp", "clams"]:
		var fact: String = context.grazer.fact if context.has("grazer") else context.get(context.subject + "_detail", "")
		var activity := fact.get_slice(" is ", 1).trim_suffix(".")
		if activity != "" and candidate.to_lower().rstrip(".!") == activity and " " not in activity \
				and Grounding.check_content(Grounding.KIND_REPLY, context, candidate) == "":
			return candidate
	# A small model sometimes leads with unrelated filler before answering
	# the question. Use only a complete, independently validated sentence.
	var referent: String = context.get("about", context.get("hungry_name", ""))
	if referent != "" and ". " in candidate:
		for sentence in candidate.split(". ", false):
			if referent.to_lower() in sentence.to_lower():
				candidate = sentence
				break
	for field in ["hungry_name", "keeper_name", "recalled_feeling"]:
		if field == "keeper_name" and context.get("subject") != "the keeper's name":
			continue
		if context.get(field, "") != "" and candidate.rstrip(".!").to_lower() == context[field].to_lower() \
				and not candidate.is_empty() \
				and Grounding.check_content(Grounding.KIND_REPLY, context, candidate) == "":
			return candidate
	# A follow-up can start by repeating the last observation verbatim.
	# Only strip a complete repeated sentence, then validate the rest as usual.
	if context.get("subject", "").begins_with("other observations") and not context.previous.is_empty():
		var last: String = context.previous[-1]
		if last.ends_with(".") and candidate.to_lower().begins_with(last.to_lower() + " "):
			candidate = candidate.substr(last.length()).strip_edges()
	# A known name alone is a legitimate answer to "who is your friend?".
	# All other lines must pass the full sentence and grounded-content gates.
	if context.get("intent") == "friend" and context.has("friend") \
			and candidate.rstrip(".!") == context.friend \
			and Grounding.check_content(Grounding.KIND_REPLY, context, candidate) == "":
		return candidate
	# Only speak the first complete thought. A tiny model often goes on to
	# invent readings or another participant after a perfectly good reply.
	for stop in [". ", "! ", "? "]:
		var i := candidate.find(stop)
		if i >= 0 and candidate.left(i).split(" ", false).size() >= Grounding.MIN_WORDS:
			candidate = candidate.left(i + 1)
	var checked := Grounding.validate(Grounding.KIND_GUARDIAN, context, candidate)
	if not checked.ok:
		return ""
	var spoken: String = checked.line
	if not Narrator.validate_line(context, spoken).ok or Grounding.check_content(
			Grounding.KIND_REPLY, context, spoken) != "":
		return ""
	var low := spoken.to_lower().replace("’", "'").rstrip(".?!")
	if context.get("tank", false) and not _fits_tank(context, low):
		return ""
	if low == str(context.keeper_text).to_lower().rstrip(".?!"):
		return ""
	# Repeating a specific commitment when asked to recall it is useful.
	if not context.has("pledge") or "what" not in context.keeper_text.to_lower():
		for prior in context.previous:
			if low == prior.to_lower().rstrip(".?!"):
				return ""
	if context.get("subject", "").begins_with("memory of"):
		# This turn recalls the keeper's words, never a question from a fish.
		for claim in ["i asked", "we asked", "i mentioned", "we mentioned", "my question", "our question"]:
			if (" " + claim + " ") in (" " + low + " "):
				return ""
		var recalled := TankMind.parse_keeper_words(low)
		if not context.last_topic.to_lower() in recalled.topics and not context.last_topic.to_lower() in recalled.tokens \
				and not (context.last_topic == "light" and "lights" in recalled.tokens):
			return ""
	for phrase in ["the keeper says", "the keeper said", "replies in", "as a language", "i am alive", "i'm alive",
			"i'm thirsty", "i am thirsty", "i need a drink", "kill yourself"]:
		if phrase in low:
			return ""
	for fragment in ["mind on ", "after memory", "leaning toward", "workspace", "the keeper asks",
			"the residents speak", "one short sentence", "describes its", "keeper action"]:
		if fragment in low:
			return ""
	if low.get_slice_count(" ") > 1 and low.split(" ")[-1] in ["to", "with", "toward", "the", "and", "a", "of", "in"]:
		return ""
	if context.daylight >= 0.28 and ("it is dark" in low or "it's dark" in low or "it's night" in low):
		return ""
	if context.daylight < 0.28 and ("it is daylight" in low or "it's daylight" in low or "bright sunlight" in low):
		return ""
	# A change in appetite doesn't establish how much food the keeper gave.
	# Resample comparisons that give an explanation without a sensation.
	if context.get("subject") == "change in hunger":
		var sensation := false
		for word in ["hungr", "hunger", "appetite", "full", "satisfied", "belly", "stomach", "starv"]:
			if word in low:
				sensation = true
				break
		if not sensation:
			return ""
	if "faster than usual" in low or "growing faster" in low or "growing as well" in low \
			or "been eating more" in low or "been eating less" in low:
		return ""
	if context.get("has_fish", false) and ("no fish" in low or "tank is empty" in low):
		return ""
	if "algae" in low and not context.get("algae", false):
		return ""
	if context.get("weak_plant", false) and ("plants are healthy" in low or "plants look healthy" in low):
		return ""
	for group in ["snails", "shrimp", "plants", "floaters", "clams"]:
		var present: bool = context.get("planted" if group == "plants" else group, false)
		if group == "plants" and context.get("floaters", false):
			present = true
		if group not in low:
			continue
		if present and ("there are no " + group in low or "we have no " + group in low):
			return ""
		if not present and not ("no " + group in low or "any " + group in low):
			return ""
	if not context.get("bloom", false) and ("cloudy" in low or "murky" in low or "algae bloom" in low):
		return ""
	for term in [" degrees", "°", " ph ", " ppm", "my mother", "my father", "i am a human"]:
		if term in (" " + low + " "):
			return ""
	if context.get("hunger", 0.0) > HUNGER_TRIGGER:
		if "not hungry" in low or "don't feel hungry" in low or "i'm full" in low:
			return ""
	else:
		for claim in ["i'm hungry", "i am hungry", "we're hungry", "we are hungry", "need food", "i feel hungry"]:
			if claim in low:
				return ""
	return spoken


static func _activity_prompt(fact: String, group: String) -> String:
	var animal := group.trim_suffix("s")
	var question := "What is the %s doing?" % animal
	if " on " in fact or " under " in fact:
		question = "Where is the %s?" % animal
	return "%s\nQuestion: %s\nShort answer: \"" % [fact, question]


# Speech prompted by a real world event. This contains no keeper utterance or
# example line, and doesn't count as a conversation turn or a new promise.
static func _notice(sim: Node, st: Dictionary, ctx: Dictionary, event: Dictionary) -> Dictionary:
	var tm := TankMind.ensure(sim)
	var kind: String = event.get("kind", "")
	var fact := ""
	var subject := ""
	match kind:
		"o2_low":
			if ctx.water_state == "thin_air":
				fact = "There is too little oxygen in the water."
				subject = "the difficulty breathing" if ctx.has_animals else "low oxygen"
		"birth", "arrival", "death":
			var names := PackedStringArray()
			for person in event.get("names", []):
				var who := _plain(str(person), 24)
				if who != "":
					names.append(who)
					ctx.allowed_fish_names.append(who)
			if not names.is_empty():
				var action: String = {"birth": "Newly hatched", "arrival": "Newly arrived", "death": "No longer here"}[kind]
				fact = "%s: %s." % [action, ", ".join(names)]
				subject = names[0]
		"promise":
			var promise := Dialogue.untold_outcome(tm)
			if not promise.is_empty():
				ctx["record"] = promise
				ctx["promise_status"] = promise.status
				subject = "the keeper's promise"
				fact = "The keeper's promise about %s was %s." % [promise.kind, promise.status]
		"dream":
			if Dialogue.dream_share_ready(tm, st):
				ctx["record"] = tm.last_dream
				subject = "last night's dream"
				fact = "Dream imagery: " + _memory_text(tm.last_dream.get("line", "").trim_prefix("we dreamed "))
		"absence":
			subject = "the keeper"
			fact = "The keeper is back after a long absence." if event.get("return", false) else "The keeper has been quiet."
		"musing":
			var pool := [{"topic": "the light", "fact": "It is dark." if ctx.daylight < 0.28 else "It is daylight."}]
			for group in ["snails", "shrimp", "clams"]:
				if ctx.has(group + "_detail"):
					pool.append({"topic": group, "fact": ctx[group + "_detail"]})
			if ctx.floaters:
				pool.append({"topic": "floating plants", "fact": "Leaves are floating at the surface."})
			if ctx.has_fish:
				pool.append({"topic": "the school", "fact": "Fish here include %s. Shared mood: %s." % [
						_plain(st.names), ctx.feel]})
			var pick: Dictionary = pool[int(event.get("index", 0)) % pool.size()]
			subject = pick.topic
			fact = pick.fact
	if fact == "":
		return {}
	ctx.subject = subject
	ctx.previous = PackedStringArray(tm.get("keeper_recent_lines", []))
	ctx["notice"] = kind
	var prompt := "An aquarium speaks to its keeper. %s\nThe tank shares one brief observation about %s: \"" % [fact, subject]
	if subject in ["snails", "shrimp", "clams"]:
		prompt = _activity_prompt(fact, subject)
	return {"prompt": prompt, "context": ctx}


static func _fits_tank(ctx: Dictionary, low: String) -> bool:
	var parsed := TankMind.parse_keeper_words(low)
	if parsed.tokens.size() >= 2 and parsed.tokens.count(parsed.tokens[0]) == parsed.tokens.size():
		return false
	if ctx.water_state != "steady" and (ctx.get("water_question", false) or ctx.get("notice") == "o2_low"):
		for reassuring in ["fine", "good", "easy", "great", "well", "comfortable", "okay", "plenty", "fresh"]:
			if reassuring in parsed.tokens and "not " + reassuring not in low:
				return false
	if ctx.get("comparison", false):
		# Don't let a change in one reading invent changes in other systems.
		var changed: String = ctx.change.to_lower()
		for domain in [["food", "hunger", "hungry", "appetite"], ["light", "daylight", "dark"],
				["oxygen", "breathing", "water", "waste"], ["noise", "sound", "louder"]]:
			if domain.any(func(term): return term in parsed.tokens) and not domain.any(func(term): return term in changed):
				return false
		if "water has recovered" in changed:
			if "worse" in low or "low oxygen" in low or "still hard" in low or "nothing" in parsed.tokens:
				return false
			if not ("water" in parsed.topics or "air" in parsed.topics or "breathe" in low \
					or "better" in low or "easier" in low or "recover" in low):
				return false
	if ctx.subject == "the keeper's name":
		if ctx.has("keeper_name"):
			return ctx.keeper_name.to_lower() in low and "my name is" not in low
		if "your name is" in low:
			return false
	if ctx.get("recalled_feeling", "") != "" and ctx.recalled_feeling not in low:
		return false
	if ctx.has("recalled_feeling"):
		for claim in ["i feel ", "we felt ", "i felt ", "i was ", "we were ", "i'm ", "i am "]:
			if claim in low:
				return false
		if ctx.recalled_feeling == "" and ("you felt" in low or "you were" in low):
			return false
	if ctx.has("current_feeling") and ("i feel " in low or "i'm " + ctx.current_feeling in low or "i am " + ctx.current_feeling in low):
		return false
	if ctx.get("personal", false) and ("glad to hear that" in low or "happy to hear that" in low):
		return false
	if ctx.get("notice") != "death" and ("dead" in parsed.tokens or "died" in parsed.tokens):
		return false
	if ctx.get("notice") == "musing" and ctx.subject in ["snails", "shrimp", "clams"]:
		var who: String = ctx[ctx.subject + "_detail"].get_slice(" ", 0).to_lower()
		if ctx.subject.trim_suffix("s") not in low and (who == "one" or who not in parsed.tokens):
			return false
	if ("snail" in low or ctx.subject in ["snails", "clams"]) and ("swim" in low or "flying" in low):
		return false
	if ctx.has("about_activity") and ctx.about_activity != "looking for food" and "is eating" in low:
		return false
	if "warmer" in low or "colder" in low or "temperature" in low:
		return false
	if ctx.has("promise_status"):
		if ctx.has("pledge") and "what" in TankMind.parse_keeper_words(ctx.keeper_text).tokens:
			var topic := "food" if "feed" in ctx.pledge else "air" if "oxygen" in ctx.pledge else "water"
			if topic not in parsed.topics:
				return false
		for claim in ["we promise", "i promise", "we will feed", "i will feed", "our promise", "my promise",
				"i did", "we did", "i fed", "we fed", "i kept", "we kept"]:
			if claim in low:
				return false
		if ctx.promise_status == "open" and ("you did" in low or "you fed" in low or "already done" in low):
			return false
		if ctx.promise_status != "kept" and ("kept your promise" in low or "promise was kept" in low or "you did it" in low):
			return false
		if ctx.promise_status == "none" and ("you promised" in low or "you said" in low):
			return false
	if ctx.has("dream_known") and not ctx.dream_known and ("we dreamed" in low or "i dreamed" in low):
		return false
	if not ctx.has_fish and ("fish" in low or "school" in low) and not (ctx.get("notice") == "death" \
			or "no fish" in low or "any fish" in low or "without fish" in low or "no school" in low):
		return false
	if ctx.subject == "the animals who live here" and ctx.has_animals:
		for noun in ["fish", "snail", "shrimp", "clam"]:
			if noun in low:
				return true
		for nickname in ctx.allowed_fish_names:
			if nickname.to_lower() in low and nickname not in ["One", "Oxygen", "Algae", "Breathing"]:
				return true
		return false
	if ctx.has("hungry_name") and ctx.hungry_name in ctx.allowed_fish_names:
		return ctx.hungry_name.to_lower() in low and "food" in parsed.topics and "not hungry" not in low
	if ctx.has("about"):
		if ctx.about.to_lower() not in low and not (low.begins_with("he ") or low.begins_with("she ") or low.begins_with("they ")):
			return false
		if ctx.about_state == "hungry" and ("full" in low or "not hungry" in low):
			return false
		if ctx.about_state != "hungry" and "is hungry" in low:
			return false
	return true
