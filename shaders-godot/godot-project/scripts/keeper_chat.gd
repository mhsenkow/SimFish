extends Node

# One foreground turn, owned by the current tank scene. The two speakers use
# their existing, separate memories. Never give one fish another's transcript.
const Model = preload("res://scripts/keeper_chat_model.gd")
const InputSense = preload("res://scripts/keeper_input.gd")
const Narrator = preload("res://scripts/mind_narrator.gd")
const Conversation = preload("res://scripts/mind_conversation.gd")
const TankMind = preload("res://scripts/tank_mind.gd")
const Dialogue = preload("res://scripts/tank_dialogue.gd")
const Listener = preload("res://scripts/tank_chat_listener.gd")

signal finished(speaker: Fish, line: String, issue: String)
signal observation(line: String, context: Dictionary)

var pending := false
var last_action := ""
var personal_turn := false
var about_id := ""
var _service: Node
var _sim: Node
var _fish: Fish
var _individual := false
var _text := ""
var _key := ""
var _deadline := 0
var _context: Dictionary
var _question: Dictionary
var _entry: Dictionary
var _turn := 0
var _retry_prompt := ""
var _notice_key := ""
var _notice_deadline := 0
var _notice_context := {}
var _last_observation := {}


func _ready() -> void:
	set_process(false)
	_service = AppServices.guardian_llm()
	if _service != null:
		_service.chat_finished.connect(_receive)


func _exit_tree() -> void:
	cancel()


func cancel() -> void:
	cancel_observation()
	_last_observation = {}
	if pending and _key != "" and is_instance_valid(_service):
		_service.cancel_thought_generation(_key)
	_clear()
	last_action = ""
	personal_turn = false
	about_id = ""


# A quiet observation uses an already loaded model. It never wakes the
# engine, owns the input box, or records a fictitious user in the transcript.
func notice(sim: Node, event: Dictionary) -> bool:
	if _notice_key != "" and Time.get_ticks_msec() >= _notice_deadline:
		cancel_observation()
	if pending or not _notice_key.is_empty() or not is_instance_valid(_service) \
			or not _service.is_ready() or _service.chat_unavailable_reason() != "":
		return false
	var built := Model.build(sim, null, "", [], {"notice": event})
	if built.is_empty() or built.prompt == "":
		return false
	_turn += 1
	var key := "chat|%s|watch|%d|" % [get_instance_id(), _turn]
	if not _service.queue_chat(key, built.prompt):
		return false
	_notice_context = built.context
	_notice_context["retry"] = built.prompt
	_notice_key = key
	_notice_deadline = Time.get_ticks_msec() + 18000
	return true


func cancel_observation() -> void:
	if _notice_key != "" and is_instance_valid(_service):
		_service.cancel_thought_generation(_notice_key)
	_notice_key = ""
	_notice_context = {}


func remember_observation(sim: Node, line: String, ctx: Dictionary) -> void:
	if ctx.has("record"):
		ctx.record.told = true
	var tm := TankMind.ensure(sim)
	TankMind._remember_spoken(tm, line)
	TankMind._ledger(sim, tm, "the tank spoke first: " + line.left(60))
	var topic := _topic(line)
	if ctx.subject in ["snails", "clams", "shrimp"]:
		topic = ctx.subject
	_last_observation = {"last_reply": line, "last_topic": topic,
			"observed": Model.observations(ctx), "at": Time.get_ticks_msec()}


func _clear() -> void:
	set_process(false)
	pending = false
	_key = ""
	_context = {}
	_retry_prompt = ""
	_question = {}
	_entry = {}
	_sim = null
	_fish = null
	_text = ""


func _problem() -> String:
	if not is_instance_valid(_service) or not is_instance_valid(_sim):
		return "Local chat is unavailable."
	if _individual:
		if not is_instance_valid(_fish) or _fish._dying or _fish.is_queued_for_deletion() or not _sim.fish.has(_fish):
			return "That fish is no longer here."
		var cfg := AppServices.tank_config()
		if cfg != null and not cfg.effective_fish_thought_voice_enabled():
			return "Enable fish thoughts in Settings to chat with this fish."
	return _service.chat_unavailable_reason()


# Failure before acceptance leaves the editor and the animal's memory alone.
func send(sim: Node, fish: Fish, text: String, question: Dictionary = {}) -> String:
	if pending:
		return "Waiting for the current reply."
	cancel_observation()
	_sim = sim
	_fish = fish
	_individual = fish != null
	_text = Narrator.sanitize_keeper_input(text)
	var issue := _problem()
	if _text.is_empty():
		issue = "Please rephrase that message."
	if issue != "":
		_clear()
		return issue
	_question = question.duplicate()
	pending = true
	_deadline = Time.get_ticks_msec() + 30000
	if not _service.is_ready():
		_service.schedule_load_if_accepted(0.1)
	set_process(true)
	return ""


func _process(_dt: float) -> void:
	var issue := _problem()
	if issue != "" or Time.get_ticks_msec() >= _deadline:
		if _key != "" and is_instance_valid(_service):
			_service.cancel_thought_generation(_key)
		_finish("", issue if issue != "" else "Local chat timed out. Please try again.")
		return
	if not _service.is_ready():
		if _service.state != _service.State.LOADING:
			_finish("", "Local model unavailable. Check Guardian settings.")
		return
	if _key.is_empty():
		_start()


func _history() -> Array:
	if _individual and not is_instance_valid(_fish):
		return []
	return history_for(_sim, _fish if _individual else null)


# Filter *before* taking the last few turns. Interrupted decodes and ambient
# thoughts must neither masquerade as answers nor displace real exchanges.
static func _exchanges(sim: Node, fish: Fish) -> Array[Dictionary]:
	var pairs: Array[Dictionary] = []
	if fish != null:
		var question: Dictionary = {}
		for item in Conversation.ensure_ring(fish).slice(-Conversation.MAX_RING):
			if not _local_line(item):
				continue
			if item.get("role") == "keeper":
				question = item
			elif item.get("role") == "fish" and not question.is_empty():
				pairs.append({"text": question.text, "said": item.text, "observed": question.get("observed")})
				question = {}
	elif is_instance_valid(sim):
		var mem: Variant = TankMind.ensure(sim).get("keeper_memory")
		if mem is Dictionary and mem.get("entries") is Array:
			for item in mem.entries.slice(-Dialogue.ENTRIES_MAX):
				if _local_line(item) and item.get("said") is String and not item.said.strip_edges().is_empty():
					pairs.append(item)
	return pairs


static func _local_line(item: Variant) -> bool:
	return item is Dictionary and item.get("local_chat") is bool and item.local_chat \
			and item.get("text") is String and not item.text.strip_edges().is_empty()


static func history_for(sim: Node, fish: Fish) -> Array:
	var history: Array = []
	for pair in _exchanges(sim, fish).slice(-3):
		history.append({"role": "user", "text": pair.text.left(120)})
		history.append({"role": "assistant", "text": pair.said.left(160)})
	return history


func _previous_state() -> Dictionary:
	if _individual and not is_instance_valid(_fish):
		return {}
	var pairs := _exchanges(_sim, _fish if _individual else null)
	if pairs.is_empty() or not pairs.back().get("observed") is Dictionary:
		return {}
	# Compare only fields that were actually measured. Older saves won't
	# have every observation, and an unknown value is not the same as false.
	var observed: Dictionary = pairs.back().observed
	var before := {}
	if observed.get("water") in ["thin_air", "steady", "fouled"]:
		before.water = observed.water
	for field in ["light", "hungry", "stressed", "has_fish", "snails", "shrimp", "clams", "bloom", "planted", "floaters"]:
		if observed.get(field) is bool:
			before[field] = observed[field]
	return before


static func _topic(text: String) -> String:
	var parsed := TankMind.parse_keeper_words(text)
	for token in parsed.tokens:
		match token:
			"plant", "plants", "leaf", "leaves", "roots", "garden": return "plants"
			"snail", "snails": return "snails"
			"shrimp": return "shrimp"
			"clam", "clams": return "clams"
			"promise", "promised", "promises": return "promise"
			"friend", "friends": return "friends"
			"floater", "floaters", "floating", "duckweed": return "floaters"
			"surface": return "surface"
			"algae", "bloom": return "algae"
			"neighbors", "neighbours", "residents", "lives": return "residents"
			"lights", "lighting": return "light"
			"breathe", "pump", "airstone": return "air"
			"dream", "dreams", "dreamt", "dreamed": return "dreams"
	for topic in ["food", "air", "water", "light", "mind", "calm"]:
		if topic in parsed.topics:
			return topic
	return ""


# The ledger, not generated prose or a button click, decides whether the
# keeper kept a promise. Pass only its category and status to the model.
static func _relevant_promise(promises: Variant, text: String, last_topic: String) -> Dictionary:
	if not promises is Array:
		return {}
	var kind := Dialogue.detect_promise(text)
	if kind.is_empty():
		var topic := _topic(text)
		if topic.is_empty() and "promise" not in text.to_lower():
			topic = last_topic
		kind = "feed" if topic == "food" else topic
		if kind not in Dialogue.PROMISE_WINDOW_S and "promise" not in text.to_lower():
			return {}
	for i in range(promises.size() - 1, maxi(-1, promises.size() - Dialogue.PROMISES_MAX - 1), -1):
		var p: Variant = promises[i]
		if not p is Dictionary or not p.get("kind") is String or p.kind not in Dialogue.PROMISE_WINDOW_S \
				or p.get("status") not in ["open", "kept", "broken"]:
			continue
		if kind not in Dialogue.PROMISE_WINDOW_S or kind == p.kind:
			return {"kind": p.kind, "status": p.status}
	return {}


# Keep the active subject across short turns ("why?", "tell me more") even
# after the original question scrolls beyond the model's two-turn window.
static func _tank_memory(sim: Node, text: String) -> Dictionary:
	var memory := {}
	var pairs := _exchanges(sim, null)
	var ledger: Variant = TankMind.ensure(sim).get("keeper_memory")
	if ledger is Dictionary and ledger.get("entries") is Array:
		Listener.remember(ledger.entries.slice(-Dialogue.ENTRIES_MAX), memory)
	if not pairs.is_empty():
		memory.last_reply = pairs.back().said.left(160)
	for i in range(pairs.size() - 1, -1, -1):
		var pair := pairs[i]
		var question: String = pair.text.left(120)
		if Model.followup(question):
			continue
		var topic := _topic(question)
		if topic.is_empty() and Model.followup(text) and not Model.followup(question):
			topic = _topic(pair.said)
		if pair.get("about_id") is String and not pair.about_id.is_empty():
			var about := Dialogue.fish_by_id(sim, pair.about_id)
			if about == null:
				break
			memory.about_id = pair.about_id
			if topic.is_empty():
				topic = about.fish_name.left(24)
		if not topic.is_empty():
			memory.last_topic = topic
			memory.last_question = question
			break
	if ledger is Dictionary:
		var promise := _relevant_promise(ledger.get("promises"), text, memory.get("last_topic", ""))
		if not promise.is_empty():
			memory.promise = promise
	return memory


func _start() -> void:
	var history := _history()
	var previous_state := _previous_state()
	var result: Dictionary = {}
	if not _question.is_empty() and InputSense.pending_fish_question(_sim) == _question:
		result = InputSense.answer_fish_question(_sim, _text)
		result.erase("line")
		result["question"] = _question.get("line", "")
	if _individual:
		if not result.get("ok", false):
			result = InputSense.submit_to_fish(_fish, _text, _sim)
		if not result.get("ok", false):
			_finish("", "Your fish could not hear that.")
			return
		result["local_chat"] = true
		Conversation.on_keeper_submit(_fish, _text, _sim, result)
		_entry = Conversation.ensure_ring(_fish).back()
		# Unease colors the reply. Only immediate flight or sleep interrupt
		# a direct question, even when the tank as a whole is struggling.
		if _fish._asleep or _fish.spooked > 0.80 or _fish.attention_focus == "threat":
			_fish.answer_affect_cue(Conversation.nonverbal_answer_kind(_fish, result))
			_finish("", "This fish is asleep." if _fish._asleep else "Startled. Give this fish a moment.")
			return
	else:
		Dialogue.migrate(TankMind.ensure(_sim))
		var tank_turn := TankMind.keeper_reply(_sim, _text, true)
		result.merge(tank_turn)
		_entry = Dialogue.memory(TankMind.ensure(_sim)).entries.back()
		if tank_turn.get("about_id", "") != "":
			_entry["about_id"] = tank_turn.about_id
		result["tank_memory"] = _tank_memory(_sim, _text)
		if not _last_observation.is_empty() and Time.get_ticks_msec() - _last_observation.at < 90000:
			if Model.followup(_text):
				result.tank_memory = _last_observation
			previous_state = _last_observation.observed
		_last_observation = {}
	result["previous_state"] = previous_state
	result["last_action"] = last_action
	last_action = ""
	var built := Model.build(_sim, _fish, _text, history, result)
	_context = built.context
	_retry_prompt = built.prompt
	_turn += 1
	_key = "chat|%s|%d|" % [get_instance_id(), _turn]
	if not _service.queue_chat(_key, built.prompt):
		_finish("", "Could not start local chat. Please try again.")


func _receive(key: String, output: String) -> void:
	if key != "" and key == _notice_key:
		var ctx := _notice_context
		_notice_key = ""
		_notice_context = {}
		if not pending and Time.get_ticks_msec() < _notice_deadline and _service.chat_unavailable_reason() == "":
			var text := Model.accept(output, ctx)
			if text != "":
				observation.emit(text, ctx)
			elif ctx.has("retry") and ctx.subject in ["snails", "shrimp", "clams"]:
				var prompt: String = "%s\nQuestion: What is happening in the aquarium?\nShort answer: \"" % ctx.retry.get_slice("\n", 0)
				if _service.queue_chat(key + "retry|", prompt):
					ctx.erase("retry")
					_notice_context = ctx
					_notice_key = key + "retry|"
		return
	if not pending or key != _key:
		return
	var issue := _problem()
	if issue != "":
		_finish("", issue)
		return
	var line := Model.accept(output, _context)
	if line.is_empty() and not output.is_empty() and not _retry_prompt.is_empty():
		# Resample once without replaying any perception, promise or bond change.
		_key += "retry|"
		var prompt := Model.retry_prompt(_retry_prompt, _context)
		_retry_prompt = ""
		if _service.queue_chat(_key, prompt):
			return
	if line.is_empty():
		_finish("", "No clear reply from the local model. Try asking another way.")
		return
	_entry["local_chat"] = true
	_entry["observed"] = Model.observations(_context)
	if _individual:
		Conversation.note_reply(_fish, line, _sim)
		Conversation.ensure_ring(_fish).back()["local_chat"] = true
	else:
		_entry["said"] = line
		personal_turn = _context.get("personal", false)
		about_id = _context.get("about_id", "")
		if _context.has("about_id"):
			_entry["about_id"] = _context.about_id
		elif _context.has("hungry_name"):
			# Bind "how are they?" to a single actual fish the tank just named.
			var matches: Array = _sim.fish.filter(func(f):
				return is_instance_valid(f) and not f._dying and f.fish_name == _context.hungry_name)
			if matches.size() == 1:
				_entry["about_id"] = str(matches[0].id)
		TankMind._remember_spoken(TankMind.ensure(_sim), line)
	_finish(line, "")


func _finish(line: String, issue: String) -> void:
	var speaker: Fish = _fish if is_instance_valid(_fish) else null
	_clear()
	finished.emit(speaker, line, issue)
