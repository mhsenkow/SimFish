class_name MindBrainPool
extends RefCounted

# PERFORMANCE_REALTIME #95 + PERFORMANCE_UNTHROTTLED #45/#46/#47/#48 —
# batched fish cognition on WorkerThreadPool (brain thread spine).

const _MindCycleScript = preload("res://scripts/mind_cycle.gd")
const _MindWorkerCfgScript = preload("res://scripts/mind_worker_cfg.gd")
const _TankConfigWarnScript = preload("res://scripts/tank_config_warn.gd")

static var _mutex: Mutex = Mutex.new()
# fish_id -> latest job. Keyed so a fish queued again while the previous batch
# is still running replaces its stale job instead of piling up duplicates.
static var _pending_jobs: Dictionary = {}
static var _results: Dictionary = {}  # fish_id -> {ms, proxy}
static var _owners: Dictionary = {}  # fish_id -> Node instance id; no Node on workers
static var _task_id: int = -1
static var _active_batch: Array = []
static var _active_sim_snap: Dictionary = {}
static var _snap_banks: Array = [{}, {}]
static var _snap_write_idx: int = 0
static var _worker_cfg: Dictionary = {}
static var _config: Node = null
static var _worker_thread_id: int = -1
static var _stats: Dictionary = {
	"queued": 0, "applied": 0, "worker_batches": 0, "worker_jobs": 0,
	"deferred_flushes": 0,
}


static func reset_for_test() -> void:
	_join_inflight()
	_mutex.lock()
	_pending_jobs.clear()
	_results.clear()
	_owners.clear()
	_task_id = -1
	_active_batch.clear()
	_active_sim_snap.clear()
	_snap_banks = [{}, {}]
	_snap_write_idx = 0
	_worker_cfg.clear()
	_config = null
	_worker_thread_id = -1
	_stats = {"queued": 0, "applied": 0, "worker_batches": 0, "worker_jobs": 0,
			"deferred_flushes": 0}
	_mutex.unlock()


static func stats() -> Dictionary:
	return _stats.duplicate()


static func enabled() -> bool:
	if OS.has_feature("web") or OS.has_feature("android"):
		return false
	if is_instance_valid(_config):
		return bool(_config.mind_brain_threads)
	var ml: MainLoop = Engine.get_main_loop()
	if ml == null:
		return false
	var st: SceneTree = ml as SceneTree
	if st == null or st.root == null:
		return false
	_config = AppServices.tank_config()
	if _config == null:
		return true
	return bool(_config.mind_brain_threads)


static func in_worker() -> bool:
	_mutex.lock()
	var wid: int = _worker_thread_id
	_mutex.unlock()
	return wid != -1 and OS.get_thread_caller_id() == wid


static func worker_cfg(key: String, default: Variant = true) -> Variant:
	return _worker_cfg.get(key, default)


static func begin_tick(sim: Node) -> void:
	var ws_on: bool = true
	var felt_on: bool = true
	var ai_on: bool = true
	var voice_off: bool = false
	var keeper_ears: bool = true
	var keeper_gaze: bool = true
	var keeper_mic: bool = false
	var episodic_quant: bool = true
	var mind_pressure: float = 0.0
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		var cfg: Node = AppServices.tank_config()
		if cfg != null:
			ws_on = bool(cfg.get("consciousness_workspace_enabled") if cfg.get("consciousness_workspace_enabled") != null else true)
			voice_off = bool(cfg.get("sentience_voice_off"))
			if voice_off:
				felt_on = false
			else:
				felt_on = bool(cfg.get("felt_self_enabled") if cfg.get("felt_self_enabled") != null else true)
			ai_on = bool(cfg.get("consciousness_active_inference") if cfg.get("consciousness_active_inference") != null else true)
			keeper_ears = bool(cfg.get("keeper_ears_enabled") if cfg.get("keeper_ears_enabled") != null else true)
			keeper_gaze = bool(cfg.get("keeper_gaze_enabled") if cfg.get("keeper_gaze_enabled") != null else true)
			keeper_mic = bool(cfg.get("keeper_mic_enabled") if cfg.get("keeper_mic_enabled") != null else false)
			if cfg.get("episodic_quant_8bit") != null:
				episodic_quant = bool(cfg.episodic_quant_8bit)
			else:
				episodic_quant = _TankConfigWarnScript.bool_or_warn(cfg, "episodic_quant_8bit", true)
	if sim != null and sim.get("_mind_budget_pressure") != null:
		mind_pressure = float(sim._mind_budget_pressure)
	_worker_cfg = {
		"felt_self_enabled": felt_on,
		"workspace_enabled": ws_on,
		"consciousness_active_inference": ai_on,
		"sentience_voice_off": voice_off,
		"keeper_ears_enabled": keeper_ears,
		"keeper_gaze_enabled": keeper_gaze,
		"keeper_mic_enabled": keeper_mic,
		"episodic_quant_8bit": episodic_quant,
		"mind_budget_pressure": mind_pressure,
		"mind_tick_index": int(sim.get("_mind_tick_index") if sim != null and sim.get("_mind_tick_index") != null else 0),
	}
	var w: int = _snap_write_idx
	_snap_banks[w] = MindSimSnap.capture(sim)
	_snap_banks[w]["worker_cfg"] = _worker_cfg.duplicate(true)


static func apply_pending(f: Fish, ms: MindState = null) -> bool:
	if f == null:
		return false
	var fid: String = str(f.id)
	_mutex.lock()
	var packed: Variant = _results.get(fid, null)
	if packed is Dictionary and int(packed.get("owner_id", 0)) == f.get_instance_id():
		_results.erase(fid)
	_mutex.unlock()
	if not (packed is Dictionary):
		return false
	var result: Dictionary = packed as Dictionary
	if int(result.get("owner_id", 0)) != f.get_instance_id():
		return false
	# The result crossed the thread boundary and is owned here alone: adopt
	# its proxy and MindState directly without Dictionary round-tripping.
	var proxy_v: Variant = result.get("proxy", null)
	var proxy: MindFishProxy = proxy_v as MindFishProxy if proxy_v is MindFishProxy \
		else MindFishProxy.from_dict(proxy_v as Dictionary, true)
	proxy.apply_mind_to(f, true)
	var ms_v: Variant = result.get("ms", null)
	if ms_v is MindState:
		var src_ms: MindState = ms_v as MindState
		var result_state: MindState = ms if ms != null else src_ms
		if ms != null and ms != src_ms:
			ms.adopt_from(src_ms)
		result_state.capture_runtime_updates(f)
		result_state.apply_to_fish(f, ms == null)
	elif ms_v is Dictionary:
		var result_state2: MindState = ms if ms != null else MindState.new()
		result_state2.from_dict(ms_v as Dictionary, true)
		result_state2.capture_runtime_updates(f)
		result_state2.apply_to_fish(f, ms == null)
	_stats["applied"] = int(_stats.get("applied", 0)) + 1
	return true


static func queue_cognition(f: Fish, ms: MindState, dt: float) -> void:
	if f == null or ms == null:
		return
	if not enabled():
		return
	var tier: int = f._mind_lod_tier
	var job: Dictionary = {
		"fish_id": str(f.id),
		"owner_id": f.get_instance_id(),
		"proxy": MindFishProxy.capture_proxy(f),
		"ms": ms.clone_detached(),
		"dt": dt,
		"tier": tier,
	}
	_mutex.lock()
	if _owners.has(job["fish_id"]) and _owners[job["fish_id"]] != job["owner_id"]:
		_results.erase(job["fish_id"])
	_owners[job["fish_id"]] = job["owner_id"]
	_pending_jobs[job["fish_id"]] = job
	_mutex.unlock()
	_stats["queued"] = int(_stats.get("queued", 0)) + 1


static func forget_fish(f: Fish) -> bool:
	var fid: String = str(f.id)
	_mutex.lock()
	# A tank reload can reuse a persistent fish id while the old Node exits.
	# Only its own lifetime may cancel work or clear shared id-keyed caches.
	var owns_id: bool = int(_owners.get(fid, f.get_instance_id())) == f.get_instance_id()
	if owns_id:
		_owners.erase(fid)
		_pending_jobs.erase(fid)
		_results.erase(fid)
	_mutex.unlock()
	return owns_id


static func flush_tick() -> void:
	if not enabled():
		return
	poll()
	# Exactly one batch in flight. Launching a second one used to overwrite
	# _task_id (the first task was never joined) and run two workers over the
	# same statics — the soak crash. Back-pressure instead: keep the jobs
	# (latest per fish) and launch once the running batch has joined.
	if _task_id >= 0:
		_stats["deferred_flushes"] = int(_stats.get("deferred_flushes", 0)) + 1
		return
	_mutex.lock()
	if _pending_jobs.is_empty():
		_mutex.unlock()
		return
	var batch: Array = _pending_jobs.values()
	_pending_jobs.clear()
	var read_idx: int = _snap_write_idx
	_snap_write_idx = 1 - _snap_write_idx
	var sim_copy: Dictionary = _snap_banks[read_idx] as Dictionary
	_mutex.unlock()
	batch.sort_custom(_spatial_job_less)
	# Main thread, no batch running: safe point to swap in this batch's
	# immutable config snapshot.
	var cfg_v: Variant = sim_copy.get("worker_cfg", null)
	_MindWorkerCfgScript.publish(cfg_v as Dictionary if cfg_v is Dictionary else _worker_cfg)
	_mutex.lock()
	_active_batch = batch
	_active_sim_snap = sim_copy
	_mutex.unlock()
	_task_id = WorkerThreadPool.add_task(_worker_run_active_batch)
	_stats["worker_batches"] = int(_stats.get("worker_batches", 0)) + 1
	_stats["worker_jobs"] = int(_stats.get("worker_jobs", 0)) + batch.size()
	poll()


static func shutdown_join() -> void:
	_join_inflight()
	_mutex.lock()
	_active_batch.clear()
	_active_sim_snap.clear()
	_pending_jobs.clear()
	_results.clear()
	_owners.clear()
	_snap_banks = [{}, {}]
	_snap_write_idx = 0
	_worker_thread_id = -1
	_mutex.unlock()


static func _worker_run_active_batch() -> void:
	_mutex.lock()
	var batch: Array = _active_batch
	var sim_snap: Dictionary = _active_sim_snap
	_active_batch = []
	_active_sim_snap = {}
	_mutex.unlock()
	_worker_run_batch(batch, sim_snap)


static func _join_inflight() -> void:
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1


static func poll() -> void:
	if _task_id < 0:
		return
	if not WorkerThreadPool.is_task_completed(_task_id):
		return
	WorkerThreadPool.wait_for_task_completion(_task_id)
	_task_id = -1


static func wait_for_batch(timeout_ms: int = 5000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while _task_id >= 0 and Time.get_ticks_msec() < deadline:
		poll()
	return _task_id < 0


# Runs on a WorkerThreadPool thread. Touches no Node/scene-tree API and writes
# no shared static except _results (under _mutex): config comes from the
# immutable MindWorkerCfg snapshot published by flush_tick before launch.
static func _worker_run_batch(batch: Array, sim_snap: Dictionary) -> void:
	_mutex.lock()
	_worker_thread_id = OS.get_thread_caller_id()
	_mutex.unlock()
	var sim_host: MindSimSnap = MindSimSnap.from_dict(sim_snap)
	var out: Dictionary = {}
	for job_v in batch:
		if not (job_v is Dictionary):
			continue
		var job: Dictionary = job_v as Dictionary
		var fid: String = str(job.get("fish_id", ""))
		if fid == "":
			continue
		# Jobs carry detached MindFishProxy + MindState directly — zero dict
		# serialization round-trip across the thread boundary.
		var proxy_v: Variant = job.get("proxy", null)
		var proxy: MindFishProxy = proxy_v as MindFishProxy if proxy_v is MindFishProxy \
			else MindFishProxy.from_dict(proxy_v as Dictionary, true)
		var ms_v: Variant = job.get("ms", null)
		var ms: MindState
		if ms_v is MindState:
			ms = ms_v as MindState
		else:
			ms = MindState.new()
			ms.from_dict(ms_v as Dictionary, true)
		var dt: float = float(job.get("dt", 0.1))
		var tier: int = int(job.get("tier", MindLOD.T2_WORLD_MODEL))
		proxy._cycle_lod_tier = tier
		proxy._mind_lod_tier = tier
		_MindCycleScript.begin_cycle(proxy, sim_host)
		_MindCycleScript.run_attention_phase_worker(proxy, sim_host, ms, dt)
		out[fid] = {"proxy": proxy, "ms": ms, "owner_id": job.get("owner_id", 0)}
	_mutex.lock()
	_worker_thread_id = -1
	for k in out.keys():
		if int(_owners.get(k, -1)) == int(out[k]["owner_id"]):
			_results[k] = out[k]
		elif not _owners.has(k):
			# A departed job may have marked dirty fields after tree exit.
			MindDirtySave.clear_id(str(k))
	_mutex.unlock()


static func run_roundtrip_smoke(f: Fish) -> bool:
	if f == null:
		return false
	reset_for_test()
	begin_tick(f.sim)
	var ms: MindState = MindChannel.for_cycle(f, true)
	queue_cognition(f, ms, 0.1)
	flush_tick()
	if not wait_for_batch():
		return false
	var ms2: MindState = MindChannel.for_cycle(f, true)
	return apply_pending(f, ms2)


static func _spatial_job_less(a: Variant, b: Variant) -> bool:
	if not (a is Dictionary) or not (b is Dictionary):
		return false
	return _spatial_job_key(a as Dictionary) < _spatial_job_key(b as Dictionary)


static func _spatial_job_key(job: Dictionary) -> int:
	var proxy: Variant = job.get("proxy", null)
	if proxy is MindFishProxy:
		var v: Vector3 = (proxy as MindFishProxy).position
		var cx: int = int(floor(v.x * 0.5))
		var cz: int = int(floor(v.z * 0.5))
		return (cx * 73856093) ^ (cz * 19349663)
	if not (proxy is Dictionary):
		return 0
	var p: Dictionary = proxy as Dictionary
	var pos: Variant = p.get("position", null)
	if pos is Vector3:
		var v2: Vector3 = pos as Vector3
		var cx3: int = int(floor(v2.x * 0.5))
		var cz3: int = int(floor(v2.z * 0.5))
		return (cx3 * 73856093) ^ (cz3 * 19349663)
	if pos is Array and (pos as Array).size() >= 3:
		var pa: Array = pos as Array
		var cx2: int = int(floor(float(pa[0]) * 0.5))
		var cz2: int = int(floor(float(pa[2]) * 0.5))
		return (cx2 * 73856093) ^ (cz2 * 19349663)
	return hash(str(job.get("fish_id", "")))
