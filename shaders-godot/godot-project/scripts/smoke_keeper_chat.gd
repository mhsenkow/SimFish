extends SceneTree

# Protocol and memory checks. Real end-to-end inference is dev/keeper_chat_probe.gd.
const Chat := preload("res://scripts/keeper_chat.gd")
const TankMind := preload("res://scripts/tank_mind.gd")
const Dialogue := preload("res://scripts/tank_dialogue.gd")
const Conversation := preload("res://scripts/mind_conversation.gd")
const Sim := preload("res://scripts/tank_conversation_test_stub.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_keeper_chat")
	var cfg := root.get_node("TankConfig")
	var service := root.get_node("GuardianLlm")
	var sim := Sim.new()
	var fish := Fish.new()
	fish.id = "fish-a"
	fish.fish_name = "Pip"
	sim.fish.append(fish)
	var chat := Chat.new()
	root.add_child(chat)
	cfg.guardian_mind_consent = "declined"
	t.check(chat.send(sim, null, "How are you?") != "", "declined local model reports unavailable")
	t.check(not chat.pending and sim._tank_mind.is_empty(), "no fake collective turn while unavailable")
	t.check(chat.send(sim, fish, "Hungry?") != "", "unavailable fish chat keeps the draft")
	t.check(fish._dialogue_ring.is_empty(), "no fish memory on declined turns")
	service.enable_mock(true)
	cfg.guardian_mind_consent = "accepted"
	t.check(not service.queue_chat("chat|smoke|", "test"), "mock generation cannot enter chat")
	t.check(chat.send(sim, null, "Hello!") != "", "chat never accepts test voice")
	var turn := TankMind.keeper_reply(sim, "I will feed you soon", true)
	t.check(not turn.has("line") and turn.topics.has("food"), "local mode perceives without scripted speech")
	var tm := TankMind.ensure(sim)
	var entries: Array = Dialogue.memory(tm).entries
	t.equals(entries.size(), 1, "keeper memory updates once per turn")
	t.equals(entries[0].said, "", "unanswered keeper line has no attributed response")
	t.check(tm.get("keeper_recent_lines", []).is_empty(), "no stale templates marked as spoken")
	chat._sim = sim
	t.check(chat._history().is_empty(), "exclude interrupted turns from model history")
	entries[0].local_chat = true
	entries[0].said = "I hear your footsteps."
	t.equals(chat._history().size(), 2, "a completed exchange supplies both roles")
	chat._individual = true
	chat._fish = fish
	t.check(chat._history().is_empty(), "individual cannot see collective transcript")
	fish._dialogue_ring = [{"role": "keeper", "text": "Hello", "local_chat": true},
			{"role": "fish", "text": "I see you", "local_chat": true},
			{"role": "fish", "text": "ambient"}]
	t.equals(chat._history(), [{"role": "user", "text": "Hello"}, {"role": "assistant", "text": "I see you"}],
			"only genuine exchange entries enter private history")
	chat.pending = true
	chat._key = "chat|current|"
	chat._receive("chat|previous|", "late")
	t.check(chat.pending, "other speakers and stale jobs are ignored")
	chat.cancel()
	chat._receive("chat|current|", "late")
	t.check(not chat.pending and fish._dialogue_ring.size() == 3, "late results cannot speak after cancellation")
	fish._dying = true
	t.check(chat.send(sim, fish, "Hello") != "", "a departing fish cannot start a new turn")
	chat.free()
	fish.free()
	sim.free()
	quit(t.finish())
