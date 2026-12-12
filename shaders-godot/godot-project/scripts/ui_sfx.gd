extends RefCounted

# Short interface sounds. Soft drops and wooden taps, pitched on a pentatonic
# scale. They sit on the UI bus and stay quiet when the interface is muted.

static var enabled: bool = true
static var _player: AudioStreamPlayer
static var _last_tick_ms: int = 0
const SCALE: Array[float] = [1.0, 1.122, 1.26, 1.498, 1.682]
# Match default_bus_layout.tres UI bus (−6 dB ≈ 0.5 linear).
const DEFAULT_VOLUME_LINEAR: float = 0.5
const MUTE_DB: float = -80.0


static func make_stream(kind: String) -> AudioStreamWAV:
	var freq: float = 520.0
	var dur: float = 0.06
	var amp: float = 0.18
	match kind:
		"hover":
			freq = 740.0
			dur = 0.03
			amp = 0.06
		"toggle_on":
			freq = 660.0
			dur = 0.07
		"toggle_off":
			freq = 420.0
			dur = 0.06
		"open":
			freq = 560.0
			dur = 0.09
		"close":
			freq = 360.0
			dur = 0.08
		"error":
			freq = 220.0
			dur = 0.12
			amp = 0.16
		"tick":
			freq = 880.0
			dur = 0.02
			amp = 0.05
		"shutter":
			freq = 180.0
			dur = 0.05
			amp = 0.22
		"look":
			freq = 640.0
			dur = 0.08
			amp = 0.1
		"chime_info":
			freq = 700.0
			dur = 0.09
			amp = 0.1
		"chime_good":
			freq = 880.0
			dur = 0.1
			amp = 0.1
		"chime_care":
			freq = 360.0
			dur = 0.12
			amp = 0.1
		_:
			freq = 520.0
	var step: int = int(absf(freq)) % SCALE.size()
	freq *= SCALE[step]
	return _drop(freq, dur, amp)


static func play(kind: String) -> void:
	if not enabled or _master_muted():
		return
	if kind == "tick":
		var now: int = Time.get_ticks_msec()
		if now - _last_tick_ms < 70:
			return
		_last_tick_ms = now
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_ensure_player(tree)
	if not _player.is_inside_tree():
		return
	_player.stream = make_stream(kind)
	_player.play()


static func set_volume_db(db: float) -> void:
	var idx: int = AudioServer.get_bus_index("UI")
	if idx < 0:
		return
	# 0% slider → true silence (old clamp floored at −40 dB, still audible).
	if db <= MUTE_DB + 0.5 or is_nan(db):
		AudioServer.set_bus_volume_db(idx, MUTE_DB)
		AudioServer.set_bus_mute(idx, true)
		return
	AudioServer.set_bus_mute(idx, false)
	AudioServer.set_bus_volume_db(idx, clampf(db, MUTE_DB, 0.0))


static func set_volume_linear(v: float) -> void:
	var linear: float = clampf(v, 0.0, 1.0)
	if linear <= 0.001:
		set_volume_db(MUTE_DB)
	else:
		set_volume_db(linear_to_db(linear))


static func apply_from_config(cfg: Object) -> void:
	if cfg == null:
		return
	enabled = bool(cfg.get("ui_sfx_enabled")) if "ui_sfx_enabled" in cfg else true
	var vol: float = float(cfg.get("ui_sfx_volume")) if "ui_sfx_volume" in cfg else DEFAULT_VOLUME_LINEAR
	set_volume_linear(vol)


static func _master_muted() -> bool:
	var idx: int = AudioServer.get_bus_index("Master")
	return idx >= 0 and AudioServer.is_bus_mute(idx)


static func _ensure_player(tree: SceneTree) -> void:
	if _player != null and is_instance_valid(_player):
		return
	_player = AudioStreamPlayer.new()
	_player.bus = "UI" if AudioServer.get_bus_index("UI") >= 0 else "Master"
	_player.volume_db = -8.0
	# Panels are built while the main scene is still adding its children, when
	# the root refuses add_child; the first sound in that window is dropped.
	tree.root.add_child.call_deferred(_player)


static func _drop(freq: float, dur: float, amp: float) -> AudioStreamWAV:
	var rate: int = 16000
	var n: int = maxi(1, int(float(rate) * dur))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t: float = float(i) / float(rate)
		var env: float = 1.0 - float(i) / float(n)
		env = env * env
		var sample: float = sin(TAU * freq * t) * amp * env
		var s16: int = int(clampf(sample, -1.0, 1.0) * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
