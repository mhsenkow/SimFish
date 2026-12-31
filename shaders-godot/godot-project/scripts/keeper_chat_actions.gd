extends RefCounted

# The model writes prose only. These IDs come from game code and are dispatched
# only on a keeper click. No string from the model becomes a method name.
const TankMind = preload("res://scripts/tank_mind.gd")
const ChatModel = preload("res://scripts/keeper_chat_model.gd")

const MAX_BUTTONS := 3
const GROUPS := {
	"fish": ResidentsPanel.Filter.FISH, "shrimp": ResidentsPanel.Filter.SHRIMP,
	"snails": ResidentsPanel.Filter.SNAIL, "clams": ResidentsPanel.Filter.CLAM,
}
const GROUP_WORDS := {
	"fish": ["fish", "fishes", "fry"], "shrimp": ["shrimp", "shrimps"],
	"snails": ["snail", "snails", "ramshorn", "ramshorns", "nerite", "nerites"],
	"clams": ["clam", "clams", "bivalve", "bivalves"],
}


# Keep the topic of a short answer like "Fine, calm." attached to the
# question. Feeding and switching speaker always require the reply itself.
static func for_exchange(question: String, reply: String, sim: Node, fish: Fish, about_id := "") -> Array[Dictionary]:
	var tools := suggestions(reply, sim, fish, question, about_id)
	if tools.is_empty() or (tools.size() == 1 and tools[0].id in ["residents", "mind"]):
		for option in suggestions(question, sim, fish):
			if option.id.begins_with("residents:"):
				if not tools.is_empty() and tools[0].id == "residents":
					tools.clear()
				tools.push_front(option)
				break
			if option.id in ["water", "plant", "surface", "light", "chronicle"]:
				tools.push_front(option)
				break
			if tools.is_empty() and option.id in ["mind", "residents"]:
				tools.append(option)
	return tools


static func suggestions(line: String, sim: Node, fish: Fish, question: String = "", about_id := "") -> Array[Dictionary]:
	var buttons: Array[Dictionary] = []
	if not is_instance_valid(sim) or line.strip_edges().is_empty():
		return buttons
	var words: PackedStringArray = TankMind.parse_keeper_words(
			line.replace("’", "'").replace("\n", " ").replace("₂", "2"))["tokens"]
	var phrase := " " + " ".join(words) + " "
	var roster := _roster(sim)
	var matches := _named_residents(roster, phrase, line)
	# A short answer can keep the same subject without repeating its name.
	# Only the live ID from the prompt can resolve that pronoun.
	if fish == null and about_id != "" and matches.is_empty() and not words.is_empty() \
			and words[0] in ["he", "she", "they", "it"]:
		var subject := roster.filter(func(c): return c is Fish and str(c.id) == about_id)
		matches[about_id] = subject.front() if subject.size() == 1 else null
	var named := matches.values().filter(func(c): return c != null)
	var types := _types(roster)
	var groups := PackedStringArray()
	for group in GROUPS:
		if _mentions(words, GROUP_WORDS[group]):
			groups.append(group)
	var about_water := _mentions(words, ["oxygen", "o2", "co2", "air", "bubbles", "breathe", "breath", "breathing",
			"gasping", "gasp", "ammonia", "nitrate", "nitrite", "ph", "cloudy", "murky",
			"algae", "filter", "dirty", "waste", "chemistry", "aeration", "water"])
	var about_food := _mentions(words, TankMind.KEEPER_TOPICS.food) or _mentions(words,
			["flake", "pellet", "worm", "worms", "bloodworm", "bloodworms", "wafer", "wafers", "snacks"])
	if not about_food and fish == null and named.size() == 1 and named.front() is Fish \
			and line.to_lower().strip_edges().rstrip(".!") == _nickname(named.front()).to_lower():
		var asked := TankMind.parse_keeper_words(question)
		about_food = "who" in asked.tokens and "hungry" in asked.tokens
	var distressed := _mentions(words, ["afraid", "scared", "stressed", "stress", "nervous", "worried",
			"uneasy", "anxious", "sick", "struggling"])
	if about_water or ((about_food or distressed) and _water_trouble(sim)):
		_offer(buttons, "water", "Check water", "See current oxygen and water chemistry.")
	# A grazer searching the gravel doesn't ask for flakes. If one fish
	# was named, recheck that same fish on click, even amid a hungry school.
	var eater := fish
	var food_target := ""
	var can_feed := true
	if fish == null and about_food:
		# "They're eating" may refer to snails. An ambiguous or absent
		# target must never turn into a feeding request for the whole tank.
		var eaters := matches
		can_feed = groups.is_empty() or (groups.size() == 1 and groups.has("fish"))
		if matches.is_empty() and groups.is_empty() and not question.is_empty():
			var subject: PackedStringArray = TankMind.parse_keeper_words(question.replace("’", "'")).tokens
			for group in ["snails", "shrimp", "clams"]:
				if _mentions(subject, GROUP_WORDS[group]):
					can_feed = false
			eaters = _named_residents(roster, " " + " ".join(subject) + " ", question)
		can_feed = can_feed and eaters.size() <= 1
		if eaters.size() == 1:
			eater = eaters.values()[0] as Fish
			can_feed = can_feed and eater != null
			if can_feed:
				food_target = ":" + str(eater.get_instance_id())
	if can_feed and about_food and _hungry(sim, eater) and not _declines_food(phrase):
		var food := "flake"
		if _mentions(words, ["wafer", "wafers"]):
			food = "wafer"
		elif _mentions(words, ["pellet", "pellets"]):
			food = "pellet"
		elif _mentions(words, ["worm", "worms", "bloodworm", "bloodworms"]):
			food = "worm"
		_offer(buttons, "food:" + food + food_target, "Pick " + UiIcons.feed_label(food).to_lower(),
				"Select this food. Tap the water when you want to drop it.")
	var focused := PackedStringArray()
	for resident in named:
		if resident == fish or focused.size() >= 2:
			continue
		var nickname := _nickname(resident)
		var verb := "Follow " if resident is Fish else "Watch "
		var hint := "Switch the conversation to %s." if resident is Fish else "Watch %s in the viewing window."
		_offer(buttons, "follow:" + str(resident.get_instance_id()), verb + nickname.left(12), hint % nickname)
		focused.append(_group(resident))
	if fish == null:
		for group in groups:
			if types.has(group) and not focused.has(group):
				_offer(buttons, "residents:" + group, group.capitalize(), "Show the tank’s %s in Residents." % group)
	if _mentions(words, ["light", "lights", "lighting", "glare", "bright", "brighter", "dim",
			"dark", "darkness", "lamp", "shadows", "shine", "sunlight", "moonlight", "dusk", "dawn"]):
		_offer(buttons, "light", "Lighting", "Adjust the tank lights or their schedule.")
	if _mentions(words, ["floaters", "duckweed", "frogbit", "salvinia", "lilies", "lily", "surface", "floating"]):
		_offer(buttons, "surface", "Look down", "View the water surface from above.")
	elif _mentions(words, ["plant", "plants", "leaf", "leaves", "roots", "moss", "fern", "ferns",
			"grass", "stems", "garden"]) and _plant(sim, fish) != null:
		_offer(buttons, "plant", "Inspect plant",
				"Check growth near this fish." if fish != null else "Check the plant with the lowest health.")
	var about_mood := distressed or _mentions(words, [
			"safe", "hiding", "hide", "rest", "asleep", "tired", "happy", "lonely", "calm",
			"curious", "playful", "feeling", "sleep", "sleepy"]) or _mentions(words, TankMind.KEEPER_TOPICS.mind)
	if is_instance_valid(fish) and (about_mood or about_food):
		_offer(buttons, "mind", "Read mind", "See this fish’s needs, attention and mood.")
	var social := _mentions(words, ["friend", "friends", "family", "school", "schooling", "shoal", "shoaling",
			"together", "neighbors", "neighbours", "residents", "babies", "mate", "everyone"])
	if not roster.is_empty() and ((fish == null and groups.is_empty() and focused.is_empty() \
			and (social or (about_mood and buttons.is_empty()))) \
			or (fish != null and (social or not groups.is_empty()))):
		_offer(buttons, "residents", "Residents", "Find and follow another resident.")
	if _mentions(words, ["remember", "reminds", "memories", "memory", "yesterday", "story", "history",
			"earlier", "missed", "hatch", "hatched", "born"]):
		_offer(buttons, "chronicle", "Chronicle", "Read the latest chapter of this tank’s story.")
	# Three equal columns can be as narrow as 86 px on a phone.
	if buttons.size() == MAX_BUTTONS:
		for button in buttons:
			if button.id.begins_with("follow:"):
				button.label = button.label.get_slice(" ", 0) if focused.size() == 1 \
						else button.label.substr(button.label.find(" ") + 1).left(9)
			elif button.id.begins_with("food:"):
				button.label = UiIcons.feed_label(button.id.get_slice(":", 1))
			elif button.id == "water":
				button.label = "Water"
			elif button.id == "plant":
				button.label = "Plant"
	return buttons


static func _offer(buttons: Array[Dictionary], id: String, label: String, tooltip: String) -> void:
	if buttons.size() < MAX_BUTTONS:
		buttons.append({"id": id, "label": label, "tooltip": tooltip})


static func _mentions(words: PackedStringArray, terms: Array) -> bool:
	for term in terms:
		if words.has(term):
			return true
	return false


static func _declines_food(phrase: String) -> bool:
	for part in [" not hungry ", " t hungry ", " no hunger ", " no food ", " don t feed ",
			" do not feed ", " stop feeding ", " less food ", " less feeding ", " not feeding ",
			" full ", " already ate ", " just ate ", " already fed ", " enough food ", " too much food ",
			" no one is hungry ", " nobody is hungry ", " no longer hungry ", " less hungry ", " not very hungry ",
			" no hungry fish ", " no fish are hungry ", " none of us ", " not eating ", " t eating ",
			" not that hungry ", " not really hungry ", " no need ", " not want ", " t need ", " t want ",
			" left over ", " leftover ", " uneaten ", " overfed ", " well fed ", " hunger has eased "]:
		if phrase.contains(part):
			return true
	return false


static func _water_trouble(sim: Node) -> bool:
	if not sim is SimDriver:
		return false
	return ChatModel.water_state(sim.dissolved_o2,
			sim.water_chemistry.ammonia, sim.water_chemistry.nitrite) != "steady"


static func _hungry(sim: Node, fish: Fish) -> bool:
	if _water_trouble(sim) or (sim is SimDriver and sim.tank_feed_satiety_ok()):
		return false
	if fish == null and not sim.get("fish") is Array:
		return false
	# TankMind.keeper_state reports hunger if even one resident is hungry.
	var pool: Array = [fish] if fish != null else sim.fish
	for f in pool:
		if is_instance_valid(f) and not f.is_queued_for_deletion() and not f._dying and not f._asleep \
				and f.hunger > ChatModel.HUNGER_TRIGGER:
			return true
	return false


static func resident_types(sim: Node) -> PackedStringArray:
	return _types(_roster(sim))


static func _roster(sim: Node) -> Array:
	if not is_instance_valid(sim):
		return []
	if sim is SimDriver:
		return sim.living_creatures()
	return sim.fish.filter(func(f): return is_instance_valid(f) and not f._dying \
			and not f.is_queued_for_deletion()) if sim.get("fish") is Array else []


static func _group(c: Node) -> String:
	if c is Fish:
		return "fish"
	if c is Shrimp:
		return "shrimp"
	return "clams" if c is Clam else "snails"


static func _types(roster: Array) -> PackedStringArray:
	var available := {}
	for resident in roster:
		available[_group(resident)] = true
	var populated := PackedStringArray()
	for group in GROUPS:
		if available.has(group):
			populated.append(group)
	return populated


static func _nickname(c: Node) -> String:
	if c is Fish:
		return c.fish_name.strip_edges()
	if c is Shrimp:
		return c.shrimp_name.strip_edges()
	return c.clam_name.strip_edges() if c is Clam else c.snail_name.strip_edges()


# A pair of friends may each get a button. Duplicate names, including names
# shared across species, must never silently select an arbitrary individual.
static func _named_residents(roster: Array, phrase: String, line: String) -> Dictionary:
	var matches := {}
	for resident in roster:
		var name := _nickname(resident)
		if name.length() < 2:
			continue
		var nick := " ".join(TankMind.parse_keeper_words(name.replace("’", "'")).tokens)
		if not phrase.contains(" " + nick + " "):
			continue
		# Common in-game names can double as a plant or water observation.
		if nick in ["moss", "fern", "bubbles", "shrimp", "snail", "fish", "clam", "light", "water"] \
				and not line.contains(name.capitalize()):
			continue
		matches[nick] = null if matches.has(nick) else resident
	return matches


static func _plant(sim: Node, fish: Fish) -> Plant:
	if not sim.get("plants") is Array:
		return null
	var chosen: Plant = null
	var best := INF
	for p in sim.plants:
		if not is_instance_valid(p) or not p is Plant or not p.is_inside_tree() or p.is_queued_for_deletion():
			continue
		var score: float = p.health
		if is_instance_valid(fish) and fish.is_inside_tree():
			score = fish.global_position.distance_squared_to(p.global_position)
		if score < best:
			best = score
			chosen = p
	return chosen


static func perform(host: Node, id: String, fish: Fish) -> String:
	if not is_instance_valid(host) or not is_instance_valid(host.get("_sim")):
		return "The tank isn’t ready."
	var sim: Node = host.get("_sim")
	if fish == null and host.get("_follow_target") is Fish:
		return "The conversation has changed."
	if fish != null and (not is_instance_valid(fish) or fish._dying or fish.is_queued_for_deletion()
			or host.get("_follow_target") != fish or not sim.fish.has(fish)):
		return "This fish is no longer selected."
	match id:
		"water":
			host._close_chip_popups()
			host._sync_chip_popup_tooltips(true)
			host._show_water_chemistry_popup(Color8(127, 183, 216))
			return "Showing current water readings."
		"light":
			host.ui_open_side(UiPanelManager.SIDE_LIGHT)
			return "Lighting controls open."
		"surface":
			# Manual camera moves would otherwise end a cinematic conversation.
			if fish != null and host._follow_mode == host.FollowMode.CINEMATIC:
				host.set_follow_mode(host.FollowMode.PIP)
			host.apply_camera_preset("top")
			return "Viewing the surface from above."
		"plant":
			var plant := _plant(sim, fish)
			if plant == null:
				return "No rooted plants to inspect."
			host._show_plant_inspector(plant)
			return "Showing plant health and growth."
		"mind":
			if fish == null:
				return "Follow a fish to see its mood."
			if not PanelTheme.is_panel_open(host.get("_mind_panel")):
				host._toggle_mind_panel()
			return "Showing this fish’s state."
		"chronicle":
			host._open_chronicle_from_toast()
			return "Showing the latest chapter."
	if id == "residents" or id.begins_with("residents:"):
		var group := id.trim_prefix("residents:")
		var available := resident_types(sim)
		if available.is_empty() or (id != "residents" and not available.has(group)):
			return "There are no matching residents right now."
		if not PanelTheme.is_panel_open(host.get("_residents_panel")):
			host._toggle_residents_panel()
		var panel := host.get("_residents_panel") as ResidentsPanel
		if panel != null:
			panel.show_group(GROUPS.get(group, ResidentsPanel.Filter.ALL))
		return "Choose a resident to follow." if id == "residents" else "Showing the tank’s %s." % group
	if id.begins_with("food:"):
		var food := id.get_slice(":", 1)
		var idx := UiIcons.FEED_SUBTYPE_KEYS.find(food)
		if idx >= 0:
			if _water_trouble(sim):
				return "Check the water before feeding."
			var eater := fish
			if id.get_slice_count(":") > 2:
				eater = _find_resident(sim, id.get_slice(":", 2)) as Fish
				if eater == null:
					return "That fish is no longer here."
			if not _hungry(sim, eater):
				return "No food needed right now."
			host._set_feed_subtype(idx)
			return "%s selected. Tap the water to feed." % UiIcons.feed_label(food)
	if id.begins_with("follow:"):
		var resident := _find_resident(sim, id.trim_prefix("follow:"))
		if resident == null:
			return "That resident is no longer here."
		host._assign_creature_target(resident)
		return "Following %s." % _nickname(resident)
	return "Action unavailable."


static func _find_resident(sim: Node, key: String) -> Node3D:
	for resident in _roster(sim):
		if key == str(resident.get_instance_id()) and resident.is_inside_tree():
			return resident as Node3D
	return null
