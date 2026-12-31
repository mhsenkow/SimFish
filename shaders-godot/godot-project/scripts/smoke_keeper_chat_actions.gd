extends SceneTree

const Actions = preload("res://scripts/keeper_chat_actions.gd")


class Host:
	extends Node
	enum FollowMode { OFF, PIP, CINEMATIC }
	var _sim := SimDriver.new()
	var _follow_target: Node3D
	var _follow_mode: int = FollowMode.CINEMATIC
	var _mind_panel := Control.new()
	var _residents_panel := Control.new()
	var food := -1
	var selected_plant: Plant
	var shown := ""

	func _init() -> void:
		_mind_panel.hide()
		_residents_panel.hide()
		add_child(_sim)
		add_child(_mind_panel)
		add_child(_residents_panel)

	func _set_feed_subtype(value: int) -> void:
		food = value

	func _assign_creature_target(f: Node3D) -> void:
		_follow_target = f

	func _show_plant_inspector(p: Plant) -> void:
		selected_plant = p

	func _toggle_mind_panel() -> void:
		_mind_panel.visible = not _mind_panel.visible

	func _toggle_residents_panel() -> void:
		_residents_panel.visible = not _residents_panel.visible

	func _close_chip_popups() -> void:
		shown = ""

	func _sync_chip_popup_tooltips(_on: bool) -> void:
		pass

	func _show_water_chemistry_popup(_color: Color) -> void:
		shown = "water"

	func ui_open_side(id: String) -> void:
		shown = id

	func apply_camera_preset(id: String) -> void:
		shown = id

	func set_follow_mode(mode: int) -> void:
		_follow_mode = mode

	func _open_chronicle_from_toast() -> void:
		shown = "chronicle"


func _ids(line: String, sim: Node, f: Fish = null) -> Array:
	return Actions.suggestions(line, sim, f).map(func(b): return b.id)


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_keeper_chat_actions")
	var host := Host.new()
	var sim := host._sim
	var pip := Fish.new()
	pip.fish_name = "Pip"
	pip.hunger = 0.82
	root.add_child(pip)
	sim.fish.append(pip)
	host._follow_target = pip
	pip.id = "pip-1"
	var short_answer := Actions.for_exchange("Why?", "He is looking for food.", sim, null, pip.id)
	t.equals(short_answer.map(func(b): return b.id), ["food:flake:" + str(pip.get_instance_id()),
			"follow:" + str(pip.get_instance_id())], "pronoun keeps tools tied to a known resident")
	t.check(Actions.for_exchange("Why?", "He is hungry.", sim, null, "departed").is_empty(),
			"a vanished subject cannot request food for a different fish")
	t.equals(_ids("Hello! A delightful waterfall.", sim), [], "whole words only")
	t.equals(_ids("I feel scared. Is the O₂ okay?", sim, pip), ["water", "mind"], "stress and oxygen")
	t.equals(_ids("I miss my school and friends.", sim), ["residents"], "one action per topic")
	t.equals(_ids("Bright lights on the floating leaves.", sim), ["light", "surface"], "view floaters from above")
	t.equals(_ids("I remember yesterday.", sim), ["chronicle"], "tank memories")
	t.equals(_ids("Pellets? I'm hungry…", sim, pip), ["food:pellet", "mind"], "specific food")
	t.equals(Actions.for_exchange("How is the water?", "Fine, calm.", sim, null)[0].id,
			"water", "short replies keep the original question's tool first")
	t.equals(Actions.for_exchange("Want pellets?", "I feel fine.", sim, pip)[0].id,
			"mind", "no feeding tool from the keeper's question alone")
	sim.dissolved_o2 = 0.3
	t.equals(_ids("I'm hungry.", sim, pip), ["water", "mind"], "low oxygen takes priority over feeding")
	sim.dissolved_o2 = 0.85
	sim.water_chemistry.nitrite = 0.3
	t.equals(_ids("We need food", sim), ["water"], "high waste never suggests feeding")
	sim.water_chemistry.nitrite = 0.0
	t.check(not _ids("I'm not hungry.", sim, pip).has("food:flake"), "negated hunger")
	t.equals(host.food, -1, "model output alone never selects a tool")
	Actions.perform(host, "food:pellet", pip)
	t.equals(host.food, UiIcons.FEED_SUBTYPE_KEYS.find("pellet"), "food click selects the right tool")
	pip.hunger = 0.05
	Actions.perform(host, "food:worm", pip)
	t.equals(host.food, UiIcons.FEED_SUBTYPE_KEYS.find("pellet"), "recheck hunger on click")
	t.equals(_ids("Hungry for wafers", sim), [], "full tank gets no feed suggestion")
	for step in [["water", "water"], ["light", "light"], ["surface", "top"], ["chronicle", "chronicle"]]:
		Actions.perform(host, step[0], pip)
		t.equals(host.shown, step[1], "button opens %s" % step[1])
	t.equals(host._follow_mode, Host.FollowMode.PIP, "overhead view keeps the active fish")
	for i in 2:
		Actions.perform(host, "mind", pip)
		Actions.perform(host, "residents", pip)
	t.check(host._mind_panel.visible and host._residents_panel.visible, "repeat click never closes its panel")
	host._follow_target = null
	Actions.perform(host, "water", pip)
	t.equals(host.shown, "chronicle", "stale speaker cannot trigger action")
	var target := "follow:" + str(pip.get_instance_id())
	t.check(_ids("Pip is right here.", sim).has(target), "named fish resolves to current resident")
	t.check(not _ids("I'm Pip.", sim, pip).has(target), "avoid following the speaker again")
	var twin := Fish.new()
	twin.fish_name = "Reed"
	sim.fish.append(twin)
	t.check(_ids("My friend is Reed.", sim, pip).has("follow:" + str(twin.get_instance_id())),
			"move directly from one fish to its named friend")
	twin.fish_name = "Pip"
	t.equals(_ids("I see Pip!", sim), [], "ambiguous name never picks at random")
	sim.fish.erase(twin)
	twin.free()
	Actions.perform(host, target, null)
	t.check(host._follow_target == pip, "jump from tank chat to a named resident")
	var plant := Plant.new()
	root.add_child(plant)
	sim.plants.append(plant)
	t.equals(_ids("The green leaves wave.", sim), ["plant"], "living plant is inspectable")
	Actions.perform(host, "plant", pip)
	t.check(host.selected_plant == plant, "inspect a real plant")
	plant.queue_free()
	t.equals(_ids("The leaves are missing.", sim), [], "skip plants on the way out")
	var many := Actions.suggestions("Lights, oxygen, friends, surface, memories!", sim, pip)
	t.equals(many.size(), 3, "bounded action row")
	for b in many:
		t.has_keys(b, ["id", "label", "tooltip"], "button metadata")
	Actions.perform(host, "queue_free", pip)
	t.check(not host.is_queued_for_deletion(), "action ID cannot call arbitrary methods")
	_check_tank(t, host, pip)
	pip.free()
	host.free()
	quit(t.finish())


func _check_tank(t: TestSupport.Suite, host: Host, pip: Fish) -> void:
	var sim := host._sim
	host._follow_target = null
	var reed := Fish.new()
	reed.fish_name = "Reed"
	reed.hunger = 0.93
	root.add_child(reed)
	sim.fish.append(reed)
	var reed_id := str(reed.get_instance_id())
	var reed_food := "food:pellet:" + reed_id
	var duo := _ids("Pip and Reed are friends.", sim)
	t.equals(duo.size(), 2, "tank can introduce a pair without a redundant Residents link")
	t.check(duo.has("follow:" + str(pip.get_instance_id())) and duo.has("follow:" + reed_id),
			"both friends keep their own identity")
	t.equals(_ids("Pip is hungry.", sim), ["follow:" + str(pip.get_instance_id())],
			"another fish's hunger cannot justify a named feeding")
	t.check(_ids("Reed wants pellets.", sim).has(reed_food), "feed suggestion follows the named fish")
	t.equals(Actions.for_exchange("Who is hungry?", "Reed.", sim, null)[0].id, "food:flake:" + reed_id,
			"one named hungry fish still gets a food action")
	t.equals(Actions.for_exchange("Who is hungry?", "Pip.", sim, null)[0].id, "follow:" + str(pip.get_instance_id()),
			"a one-word answer cannot bypass the hunger check")
	t.equals(Actions.for_exchange("How is Pip?", "He is hungry.", sim, null), [],
			"a vague reply cannot use another fish's hunger")
	t.equals(Actions.for_exchange("How is Reed?", "He wants pellets.", sim, null)[0].id, reed_food,
			"a brief reply binds the tool to the subject of the question")
	host.food = -1
	pip.hunger = 0.8
	reed.hunger = 0.1
	Actions.perform(host, reed_food, null)
	t.equals(host.food, -1, "full named fish cannot be fed because someone else got hungry")
	for line in ["Nobody is hungry.", "We have leftover food.", "We don't need food.", "We are less hungry.",
			"No hungry fish.", "No fish are hungry.", "They aren't eating."]:
		t.check(not _ids(line, sim).has("food:flake"), "no food after: " + line)
	t.equals(_ids("There are no snails.", sim), [], "absent species gets no group action")
	var shrimp := Shrimp.new()
	shrimp.shrimp_name = "Skitter"
	root.add_child(shrimp)
	sim.shrimp.append(shrimp)
	var snail := preload("res://scripts/snail.gd").new()
	snail.snail_name = "Drift"
	sim.snails_root = Node3D.new()
	root.add_child(sim.snails_root)
	sim.snails_root.add_child(snail)
	var clam := Clam.new()
	clam.clam_name = "Pearl"
	sim.clams.append(clam)
	t.equals(Actions.resident_types(sim), PackedStringArray(["fish", "shrimp", "snails", "clams"]),
			"all four roster groups in stable order")
	t.equals(_ids("Shrimp and snails are eating.", sim), ["residents:shrimp", "residents:snails"],
			"grazers suggest only their groups, even with hungry fish")
	t.equals(_ids("Clams love it.", sim), ["residents:clams"], "clam group link")
	t.equals(Actions.for_exchange("How are the snails?", "Quite calm.", sim, null)[0].id,
			"residents:snails", "a brief collective answer keeps the named group")
	var shell_meal := Actions.for_exchange("How are the snails?", "They're eating.", sim, null)
	t.check(shell_meal.size() == 1 and shell_meal[0].id == "residents:snails",
			"an indirect answer about snail grazing does not suggest feeding fish")
	var panel := ResidentsPanel.new()
	root.add_child(panel)
	panel._sim = sim
	panel._search.text = "absent"
	panel._query = "absent"
	host._residents_panel = panel
	Actions.perform(host, "residents:snails", null)
	t.check(panel.visible and panel._search.text.is_empty() and panel._sorted_filtered() == [snail],
			"snail link reveals the matching tab and clears stale search text")
	Actions.perform(host, "residents:shrimp", null)
	t.equals(panel._sorted_filtered(), [shrimp], "switch tabs without closing Residents")
	var watch := "follow:" + str(snail.get_instance_id())
	t.equals(_ids("Drift the snail is eating.", sim), [watch], "named snail is watchable without feeding")
	Actions.perform(host, watch, null)
	t.check(host._follow_target == snail, "select a specific snail in the portal")
	host._follow_target = null
	shrimp.shrimp_name = "Pip"
	t.equals(_ids("I see Pip.", sim), [], "duplicate across species is ambiguous")
	t.equals(_ids("Pip wants flakes.", sim), [], "duplicate name never becomes tank-wide feeding")
	snail.queue_free()
	Actions.perform(host, watch, null)
	t.check(host._follow_target == null, "departed individual cannot be selected")
	Actions.perform(host, "residents:snails", null)
	t.equals(panel._filter, ResidentsPanel.Filter.SHRIMP, "empty group link leaves current filter alone")
	sim.fish.clear()
	sim.clams.clear()
	t.equals(Actions.resident_types(sim), PackedStringArray(["shrimp"]), "fishless tank has only live groups")
	shrimp._dying = true
	t.check(Actions.resident_types(sim).is_empty(), "dying residents are excluded")
	t.equals(_ids("We are calm together.", sim), [], "empty tanks never offer an empty roster")
	panel.free()
	sim.snails_root.free()
	shrimp.free()
	clam.free()
	reed.free()
