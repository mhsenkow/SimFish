extends RefCounted

# These are editable questions for the keeper. Only the local model speaks
# for the tank. Build the list on demand because residents and needs change.
const Mind = preload("res://scripts/tank_mind.gd")
const Dialogue = preload("res://scripts/tank_dialogue.gd")
const Model = preload("res://scripts/keeper_chat_model.gd")

const QUESTIONS := {
	"Needs": "What do you need most?",
	"Mood": "How are you all feeling?",
	"Air": "How does it feel to breathe right now?",
	"Water": "How is the water today?",
	"Light": "How do the lights feel?",
	"Hungry": "Who is hungry?",
	"Friends": "Who is friends with whom?",
	"Neighbors": "Who lives here?",
	"Shrimp": "What are the shrimp doing?",
	"Snails": "How are the snails?",
	"Clams": "How are the clams?",
	"Leaves": "How are the plants?",
	"Surface": "What can you see at the surface?",
	"Dreams": "Did you dream?",
	"Promise": "What did I promise?",
	"Memories": "What do you remember?",
	"Changes": "What has changed since we last spoke?",
	"News": "What happened recently?",
	"Thoughts": "What are you thinking about?",
	"Watch": "What can we watch together?",
	"More": "Tell me more.",
}


static func choices(sim: Node, groups: PackedStringArray, tools: Array = [],
		asked: String = "", reply: String = "") -> Array[String]:
	var out: Array[String] = []
	if not is_instance_valid(sim):
		return out
	var st := Mind.keeper_state(sim)
	var state := Model.water_state(st.o2, st.ammonia, st.nitrite)
	var tm := Mind.ensure(sim)
	var mem := Dialogue.memory(tm)
	var has_chat := false
	var recent: Array[String] = []
	for entry in mem.entries:
		if entry is Dictionary and entry.get("local_chat", false) and entry.get("said", "") != "":
			has_chat = true
			recent.append(str(entry.get("text", "")).to_lower())
	var has_plants: bool = sim.get("plants") is Array and not sim.plants.is_empty()
	var surface: bool = sim.get("surface_plant_biomass") != null and sim.surface_plant_biomass > 0
	var labels: Array[String] = []
	if state != "steady":
		labels.append("Air" if state == "thin_air" else "Water")
		labels.append("Needs")
	# Prefer a continuation of the actual reply to starting a different subject.
	if not reply.is_empty() and not Model.followup(asked) and "promis" not in asked.to_lower():
		for tool in tools:
			if tool.id.begins_with("follow:") or tool.id in ["residents:snails", "residents:shrimp", "residents:clams"]:
				labels.append("More")
				break
	for tool in tools:
		var id: String = tool.id
		if id == "water":
			labels.append("Air" if st.n > 0 else "Needs")
		elif id == "plant" or id == "surface":
			labels.append("Surface" if id == "plant" and surface else "Light")
		elif id == "light":
			labels.append("Leaves" if has_plants else "Mood")
		elif id == "chronicle":
			labels.append("Memories")
		elif id.begins_with("food:") and st.n > 0 and state == "steady":
			labels.append("Hungry")
		elif id.begins_with("follow:") and str(tool.get("label", "")).begins_with("Watch"):
			labels.append("Neighbors")
		elif id == "residents" or id == "residents:fish" or id.begins_with("follow:"):
			if st.n >= 2:
				labels.append("Friends")
		elif id.begins_with("residents:"):
			var group := id.get_slice(":", 1)
			if group in groups and group.capitalize() in QUESTIONS:
				labels.append(group.capitalize())
	if "promis" in reply.to_lower() or not mem.promises.is_empty():
		labels.append("Promise")
	if st.hungry_n > 0 and state == "steady":
		labels.append("Hungry")
	if st.max_stress > 0.55:
		labels.append("Mood")
	if has_chat:
		labels.append("Changes")
	if st.event != "":
		labels.append("News")
	if tm.get("last_dream", {}) is Dictionary and not tm.get("last_dream", {}).is_empty():
		labels.append("Dreams")
	labels.append("Needs")
	if st.n > 0 or not groups.is_empty():
		labels.append("Neighbors")
	for group in ["snails", "shrimp", "clams"]:
		if group in groups:
			labels.append(group.capitalize())
	if has_plants:
		labels.append("Leaves")
	if surface:
		labels.append("Surface")
	labels.append("Water")
	if st.n > 1:
		labels.append("Friends")
	if st.n > 0 and state == "steady":
		labels.append("Hungry")
	labels.append_array(["Watch", "Mood", "Light", "Thoughts"])
	if has_chat:
		labels.append("Memories")
	var later: Array[String] = []
	for label in labels:
		var question := str(QUESTIONS[label]).to_lower()
		if question == asked.strip_edges().to_lower() or label in out or label in later:
			continue
		if question in recent.slice(-2):
			later.append(label)
		else:
			out.append(label)
	out.append_array(later)
	return out
