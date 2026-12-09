# Persistent tank configuration.
#
# Registered as an Autoload (singleton) so settings survive scene reloads.
# When the user changes settings + hits "Apply", the panel updates fields
# here then reloads the scene. World.gd reads these on _ready to apply.
#
# To make this an autoload, add to project.godot:
#   [autoload]
#   TankConfig="*res://scripts/tank_config.gd"

extends Node

const _RenderLook := preload("res://scripts/render_look.gd")
const _WorldAtmosphereScript := preload("res://scripts/world_atmosphere.gd")
const WATER_PRESETS: Dictionary = _WorldAtmosphereScript.WATER_PRESETS

signal look_changed(look_id: String)


func notify_look_changed(id: String) -> void:
	look_changed.emit(id)

# ---- Capture mode ----
# Set by dev/visual_capture.gd before main.tscn is instantiated
# (VISUAL_DIRECTIONS #20). Never persisted, never set by the game.
#
# A capture run has to build a KNOWN tank — a fixed scenario, a fixed seed,
# no restored state — and it must not write any of that over the player's
# save on the way out. So capture mode is the one flag that suspends both
# halves of persistence: this file's save_to_disk() and SaveManager's
# try_load()/save_active(). Three early returns, one flag, no test-only code
# paths inside the systems being measured.
var capture_mode: bool = false

# ---- Rendering parameters ----
# Internal SubViewport resolution. Smaller = more pixelated / chunkier.
# Common choices / adaptive tiers (see RenderResolutionAudit.supported_tiers):
# 256x144 potato, 384x216 compact, 512x288 mid (beauty first-launch),
# 768x432 high, 1024x576 desktop shipping default.
var render_width: int = 1024
var render_height: int = 576
# Palette quantize shader strength.
var dither_strength: float = 0.72
# Water-column extinction (0 = off). Light travelling through water loses red
# first, so depth and distance desaturate toward the water's own colour — the
# single strongest cue that you are looking THROUGH water rather than at
# objects with a blue tint over them. Also gives the tank free atmospheric
# perspective: near fish read warm and near, far ones recede.
var water_extinction: float = 0.62
# VISUAL_DIRECTIONS #11 — depth legibility. Stretches the DEPTH half of the
# light path so the surface-to-substrate gradient is something you can see
# rather than something you can only measure (~9% in red at 1.0). Separate
# from water_extinction because raising extinction deepens the horizontal wash
# too, and that is what turns the whole tank cyan. 1.0 is physical scale.
var depth_legibility: float = 2.6
# When true, dither strength varies by region (heavy on low-saturation
# water/fog, light on saturated fauna). When false, the legacy uniform
# dither applies everywhere.
var dither_region_aware: bool = true
# Index Bayer/IGN dither in world space so the pattern does not crawl on camera pans (#26).
var dither_world_lock: bool = true
# Blue-noise blend on low-saturation regions (palette_quantize uniform).
var blue_noise_amount: float = 0.45
# Room/background dither scale relative to tank (VISUAL_POLISH #15, #141).
var room_dither_scale: float = 0.35
# Accessibility — gate motion-heavy effects (#86).
var reduced_motion: bool = false
# Quiet sparkles (glimmer, glitter, birth ring, petals). Off when reduced motion is on.
var quiet_magic: bool = true
var particle_scale: float = 1.0
# Crystal glass drops the green edge tint of ordinary tank glass.
var crystal_glass: bool = false
var acrylic_tank: bool = false
# Scales the computed glass reflection. 1 keeps the lighting-driven default.
var glass_reflection: float = 1.0
# Faint keeper silhouette on the front pane. Off until the player asks.
var keeper_reflection: bool = false
# UI font scale multiplier (#87) — 0.8× low vision … 1.5× large text.
var ui_font_scale: float = 1.0
# Shader cost tier: 0=full, 1=reduced, 2=potato (#19–21).
var shader_perf_tier: int = 0
# Form-detail tier (VISUAL_TRUTH_500 #013): 0=potato/legacy boxes, 1=mid, 2=full.
var form_detail: int = 2
# When true, the active palette is locally restricted to a hue-bank of
# ~16 nearest indices for each fragment, enforcing the "real" 8-bit feel
# instead of a downsampled HDR blend. Cosmetic — bank picking is per
# fragment, no asset change.
var palette_bank_lock: bool = true
# VISUAL_DIRECTIONS #5 — re-snap the finished frame onto the palette.
#
# Quantization happens mid-shader; outline, vignette, CRT, grain, highlight
# rolloff, FXAA and deband all run AFTER it and every one of them emits
# off-palette colour (FXAA blends between neighbouring pixels outright). A
# reproducible capture measured 15,535 distinct colours out of a 48-entry
# palette, and 39 with this on. This is the final nearest-palette snap,
# ordered-dithered against
# the same Bayer cell, that makes the palette a contract instead of a
# suggestion. 0 restores the old behaviour.
var palette_lock: float = 1.0
# VISUAL_DIRECTIONS #1 — how much the tank's own fixture is allowed to shape a
# normally-lit room. Every 3D shader here is `unshaded`, so the analytic cone
# in shaders/beam_cone.gdshaderinc is the only light model the tank has; its
# out-of-cone floor used to be a flat 1.0 unless the player raised
# room_darkness, which made all sixteen lights in world.gd decorative. 0
# restores that. 1 gives a lit room a real pool of light under the fixture.
var light_shaping: float = 1.0
# Soft global outline at color-discontinuities (NES-style readability).
# 0 = off (default), up to 1 = strong dark line on every silhouette.
var outline_strength: float = 0.0
# Extra post-process ink on fauna/plants — independent of outline_strength.
# On by default so mid-tone fish stay readable against substrate (#118).
var creature_outline_strength: float = 0.34
# CRT scanline overlay strength. 0 = off (default). Pairs with palette
# quantize for a heavier retro display feel.
var crt_strength: float = 0.0
# Force integer (nearest-multiple) scaling between SubViewport and the
# display rect so each rendered pixel snaps to a fixed integer block on
# the final monitor. Eliminates subpixel shimmer on creature motion at
# the cost of letterboxing.
var integer_upscale: bool = false
# BEAUTY_2000 #0532. Empty keeps the current blit. "sharp" is nearest inside
# each pixel and linear only across pixel borders.
var upscale_mode: String = ""
# BEAUTY_2000 #0587. Paper tooth on the pixel look. Off until a style asks.
var paper_finish: bool = false
# BEAUTY_2000 #0250. Pigment drift on the pixel look. 0 leaves the frame unchanged.
var pixel_pigment: float = 0.0
# Named pixel style last applied. Empty until a style card is chosen.
var pixel_style: String = ""
# BEAUTY_2000 #0577. Off keeps the water colours still.
var water_palette_cycle: bool = false
# BEAUTY_2000 #0527. Off leaves every ramp step as authored.
var cool_shadows: bool = false
# Empty follows the tank preset. A shared name overrides it when it is known.
var palette_name: String = ""
# BEAUTY_2000 #0002–#0003. "pixel" is the shipped look. Unknown ids load as pixel.
var render_look: String = "pixel"
var water_preset: String = ""
var water_shallow: Color = Color(0.55, 0.78, 0.82)
var water_deep: Color = Color(0.10, 0.32, 0.48)
var water_clarity_bias: float = 0.0
var water_wave_scale: float = 1.0
var water_sparkle_scale: float = 1.0
var render_look_params: Dictionary = {}
# Pixel-look knobs that already existed on palette_quantize and had no setting
# (BEAUTY_2000 #0501–#0505). Defaults match the shader so an untouched tank
# does not change.
var quantize_vibrance: float = 0.5
var quantize_chroma_weight: float = 5.0
var bank_soft_penalty: float = 0.01
var tint_water_keep: float = 0.6
var outline_subject_bias: float = 0.92
var dither_substrate_coarse: float = 0.35
var dither_pattern: int = 0
var dither_pattern_water: int = -1
var dither_pattern_substrate: int = -1
var dither_pattern_room: int = -1
var dither_angle: float = 0.0
var dither_flow: float = 0.0
var highlight_rolloff: float = 0.0
var dither_fauna: float = 1.0
var dither_gradient_only: float = 0.0
var dither_cell_user: float = 1.0
var pixel_aspect: float = 1.0
var outline_color_mode: float = 0.0
var outline_selout: float = 0.0
var outline_exterior: float = 0.0
var outline_haze: float = 0.0
var glow_outline: float = 1.0
var depth_fog_bands: float = 0.75
var depth_fog_band_count: float = 6.0
var beam_posterize: float = 0.32
var caustic_pixel: float = 0.0
var sparkle_pixels: float = 0.0
var dither_animate: float = 0.0
var pixel_anim_fps: float = 0.0
var caustic_step: float = 0.0
var palette_limit: int = 0
var plant_outline_strength: float = 0.0
var hardscape_outline_strength: float = 0.0
var outline_px: float = 1.0
var outline_drop: float = 0.0
var outline_debug: float = 0.0
var night_palette_scale: float = 1.0
var vignette_letterbox: float = 0.0
var film_grain_size: float = 1.0
var dither_shadows_only: float = 0.0
# SENTIENCE_THE_SPARK — mind→render bridge + follow-mode inner life panel.
var spark_expression_enabled: bool = true
var inner_life_panel: bool = OS.is_debug_build()
var perf_hud_enabled: bool = false
# Adaptive quality — main.gd watches a rolling FPS average and steps the
# SubViewport resolution (plus optionally MSAA / fog) down when frame
# rate falls below the target, then back up when there's headroom.
# Lets a single TankConfig render the tank correctly across desktop +
# mobile without manual tuning. On by default — main.gd steps SubViewport
# resolution down when frame rate falls below target_fps, then back up
# when there is headroom (see _adaptive_quality_tick).
var adaptive_quality: bool = true
var adaptive_quality_target_fps: int = 55
# Snap the orbit camera to the world-space size of a single render pixel
# so swimming creatures don't sub-pixel-jitter against the static
# substrate / hardscape. Off by default — interferes slightly with very
# smooth auto-orbit cinematography.
var pixel_snap_camera: bool = false
# Cinematic depth-of-field on the followed creature. Applies only in CINEMATIC
# follow mode (portal 🎬 / cinema tour) — click-select PIP leaves framing alone.
# On by default on desktop; mobile preset still resets it off.
var follow_depth_of_field: bool = true
# When true, idle after SCREENSAVER_IDLE_S starts a cinematic favorites tour
# that zooms the main camera onto fish. Off by default — prefer static control
# with optional gentle auto-orbit instead.
var idle_cinema_tour: bool = false
# Follow DOF tuning — only applied when follow_depth_of_field is on.
var follow_dof_blur_strength: float = 0.06      # 0..0.25 — blur intensity
var follow_dof_far_softness: float = 2.0        # far transition width (world units)
var follow_dof_near_softness: float = 1.6       # near transition width
var follow_dof_focus_margin: float = 1.2        # distance from subject to in-focus zone edge
var follow_dof_near_enabled: bool = true        # blur in front of subject (can cause haze)
# Soft tank-focused DOF when not following — blurs the room, keeps the aquarium sharp (#7).
var tank_room_dof: bool = true
var tank_room_dof_blur: float = 0.048
# Style-guide §8 — on-screen palette count verifier (debug builds / render panel).
var palette_count_debug: bool = false
# If false, the palette pass is bypassed and you see raw HDR colors. Useful
# for spotting bugs in lighting + composition.
var palette_enabled: bool = true
# Experimental GPU-shader visuals (subsurface scattering + iridescent scales on
# fauna). Off by default; baked into fauna materials at creation, so the render
# panel applies it via a scene rebuild.
var experimental_visuals: bool = false
# True 8-bit purity — bank-lock + heavy dither + grain (#10).
var pixel_purity: bool = false
# Color-vision palette variant: none | protan | deutan | tritan (#96).
var colorblind_palette: String = "none"
# Pure duotone render mode — the whole tank quantizes through a two-color ramp
# instead of the biotope palette. Key into AestheticsRuntime.DUOTONE_RAMPS, or
# "none". `duotone_levels` is how many rungs that ramp gets (2 = hard 1-bit).
var duotone_mode: String = "none"
var duotone_levels: int = 6
# One-time curated beauty defaults (#99).
var beauty_defaults_applied: bool = false
var film_grain_strength: float = 0.0
var selective_glow_strength: float = 0.55
var crt_mode: float = 0.0
var crt_curve: float = 0.0
var phosphor_bloom: float = 0.0
var display_bezel: float = 0.0
var display_mode: float = 0.0
# F12 applies a richer post grade briefly (#78).
var photo_mode_enhanced: bool = true
# REAL_TANK_FIDELITY §L — "photo taken by a person" bundle (items 187–194).
var photo_handheld: bool = false
var photo_horizon_roll_deg: float = 0.0
var photo_macro_mode: bool = false
var photo_sensor_noise: float = 0.0
var equipment_in_frame: bool = true  # item 162 — hide plumbing/fixtures
# Effective POP_CAP scale under PerfGovernor pressure (item 200). 1.0 = full.
var pop_cap_pressure_scale: float = 1.0
# Instant-mature cold start: when set, a newly created (non-empty, non-loaded)
# tank spawns already "established" — biofilm patina, a couple of generations of
# lineage depth on the founders, and a spread of ages. Off = watch it grow in.
var start_matured: bool = false
# Ecology cold-start: "fresh" runs a visible nitrogen cycle; "established"
# skips to a cycled, mature-looking tank (pairs with start_matured patina).
var cycle_start_mode: String = "established"
var plant_youth_scale: float = 0.52
# Step 0 / #21: log median seconds-per-voxel every ~10s when true.
var debug_growth_logging: bool = false
# #26: tint plants by limiting factor (teaching overlay).
var plant_limit_overlay: bool = false
# Volumetric fog parameters.
var fog_density: float = 0.02
var fog_anisotropy: float = 0.3
var fog_ambient_inject: float = 0.05
# Global material tint — render overlay; does not mutate saved genomes.
var material_hue_shift: float = 0.0
var material_saturation: float = 1.0
var material_warmth: float = 0.0
var material_value: float = 1.0

# Curated one-tap colour-grade "film stocks" — each sets the global tint plus the
# dither / vignette / bloom post knobs together for an instant mood. Applied live
# by the render panel; persisted with the other render settings on save.
const FILM_STOCKS: Dictionary = {
	"natural": {"label": "Natural", "material_hue_shift": 0.0, "material_saturation": 1.0,
		"material_warmth": 0.0, "material_value": 1.0, "dither_strength": 0.85,
		"pp_vignette_strength": 0.24, "pp_bloom_strength": 0.62},
	"dawn": {"label": "Dawn", "material_hue_shift": 0.02, "material_saturation": 1.05,
		"material_warmth": 0.35, "material_value": 1.05, "dither_strength": 0.80,
		"pp_vignette_strength": 0.22, "pp_bloom_strength": 0.72},
	"blackwater": {"label": "Blackwater", "material_hue_shift": 0.03, "material_saturation": 0.82,
		"material_warmth": 0.45, "material_value": 0.92, "dither_strength": 0.85,
		"pp_vignette_strength": 0.36, "pp_bloom_strength": 0.50},
	"moonlit": {"label": "Moonlit", "material_hue_shift": -0.03, "material_saturation": 0.85,
		"material_warmth": -0.45, "material_value": 0.86, "dither_strength": 0.85,
		"pp_vignette_strength": 0.32, "pp_bloom_strength": 0.80},
	"ghibli": {"label": "Ghibli-soft", "material_hue_shift": 0.0, "material_saturation": 1.25,
		"material_warmth": 0.18, "material_value": 1.08, "dither_strength": 0.72,
		"pp_vignette_strength": 0.18, "pp_bloom_strength": 0.66},
	"crisp": {"label": "Crisp aquascape", "material_hue_shift": 0.0, "material_saturation": 1.15,
		"material_warmth": 0.0, "material_value": 1.02, "dither_strength": 0.90,
		"pp_vignette_strength": 0.20, "pp_bloom_strength": 0.55},
}


func apply_film_stock(key: String) -> void:
	var p: Variant = FILM_STOCKS.get(key, null)
	if not (p is Dictionary):
		return
	var d: Dictionary = p
	material_hue_shift = float(d.get("material_hue_shift", material_hue_shift))
	material_saturation = float(d.get("material_saturation", material_saturation))
	material_warmth = float(d.get("material_warmth", material_warmth))
	material_value = float(d.get("material_value", material_value))
	dither_strength = float(d.get("dither_strength", dither_strength))
	pp_vignette_strength = float(d.get("pp_vignette_strength", pp_vignette_strength))
	pp_bloom_strength = float(d.get("pp_bloom_strength", pp_bloom_strength))


var material_weight_fauna: float = 1.0
var material_weight_foliage: float = 1.0
var material_weight_substrate: float = 1.0
var material_weight_hardscape: float = 1.0
var material_weight_water: float = 0.75
# Camera.
var camera_fov: float = 45.0
# Anti-aliasing on the SubViewport. 0=off, 1=2x, 2=4x, 3=8x.
# macOS defaults Off — Metal + MSAA corrupts MultiMesh transforms.
var msaa: int = 0 if OS.get_name() == "macOS" else 2
# Soft edge AA + deband on the post/display pass (does not touch 3D MSAA).
var display_fxaa: float = 0.45 if OS.get_name() == "macOS" else 0.0
var display_deband: float = 0.35 if OS.get_name() == "macOS" else 0.15
# Camera state - preserved across scene reloads so changing settings doesn't
# snap the view back to the default. Saved by main.gd.save_camera_state()
# right before a panel triggers reload_current_scene.
var camera_yaw: float = -0.175
var camera_pitch: float = 0.14
var camera_radius: float = 15.5
var camera_target_x: float = 0.0
var camera_target_y: float = 2.8
var camera_target_z: float = 0.0
# A "do we have one saved?" flag - false on first launch means use defaults.
var camera_state_saved: bool = false

# ---- Camera view slots (Camera Views panel) ----
# 3 user-saveable view slots. Each is a Dictionary with keys target_x/y/z,
# radius, yaw, pitch, fov. Empty Dictionary means "slot unused" — Recall
# is a no-op in that case. Persisted so views survive scene reloads.
var camera_view_slot_a: Dictionary = {}
var camera_view_slot_b: Dictionary = {}
var camera_view_slot_c: Dictionary = {}


# ---- Mobile / device settings ----
# Engine.max_fps cap. 0 = uncapped (desktop default). On mobile we default to
# 30 on first launch to maximise battery life; user can change via settings.
var fps_cap: int = 0
# True when battery saver is on — forces fps_cap=30 and lighter visuals.
# Independent of fps_cap so the dropdown can read the user's chosen number
# while the saver overrides it. Set in settings_panel.gd; persisted here.
var battery_saver: bool = false
# Device tier guess - set once on first launch from screen size + DPI heuristic
# (see main._auto_pick_device_tier). Used to set sensible initial render scale.
# Values: "" (not yet picked), "low", "mid", "high".
var device_tier: String = ""
# True once the player has seen and dismissed the gesture tutorial overlay.
var tutorial_seen: bool = false
# Runtime-only flag (not persisted): set by the tank menu's "Guided setup"
# entry so main.gd launches the step-by-step walkthrough when the tank opens.
# Consumed (cleared) once the walkthrough begins.
var walkthrough_pending: bool = false
# Opens aquascape mode once when main.tscn loads (AQUASCAPING_CRAFT #100).
var aquascape_pending: bool = false
# Persisted walkthrough progress (ONBOARDING_LEGIBILITY #4).
var walkthrough_step: int = 0
var walkthrough_completed: bool = false
# Preset to restore if the player skips mid guided tour (#5).
var walkthrough_scenario_preset: String = ""
# Scenario picker template id (VISUAL_TRUTH #386 hero_cam lookup).
var scenario_template_id: String = ""
# Unix seconds at last clean quit. Used to show "you were away for X" on
# resume. 0 = never quit cleanly (first launch).
var last_quit_unix: int = 0

# ---- Light spectrum ----
# 0.0 = cool / blue-shifted LED (boosts greens, suppresses reds)
# 0.5 = neutral white (default)
# 1.0 = warm / red-shifted LED (boosts reds, dims greens)
# Plant red_potential intensification is scaled by this — real keepers
# pick warm-spectrum bulbs specifically to make red plants pop.
var light_spectrum: float = 0.5

# ---- CO2 dosing ----
# 0.0 = off (no injection, ambient ~equilibrium CO2 only)
# 0.3 = low (passive yeast / DIY, mild boost)
# 0.6 = medium (entry-level regulator, supports most stems)
# 1.0 = high (pressurized + drop checker, supports demanding species like
#       Rotala macrandra, HC Cuba, Eriocaulon)
# Plant red-intensification, pearling intensity, and growth-rate floors
# all read this value via SimDriver.co2_level().
var co2_level: float = 0.0

# ---- AI Companion (optional local Ollama bridge) ----
# When enabled, AIDirector batches calls to a local Ollama instance for
# creature names, biographies, ambient mood drifts, and chronicle lines.
# Defaults are off — the sim is fully playable without it, and offline
# fallback names always work even when toggled on but Ollama isn't running.
var ai_enabled: bool = false
var ai_endpoint: String = "http://localhost:11434"
# Default to qwen2.5:3b — small (~2GB), fast, strong at structured JSON
# outputs, no Meta involvement. The "Use installed model" button in the
# settings panel auto-substitutes from the user's actual installed list.
var ai_model: String = "qwen2.5:3b"
# Optional flavor instruction passed to the name generator: "Greek gods",
# "Lord of the Rings", "Tropical reef", etc. Empty = neutral pool.
var ai_naming_theme: String = ""
# When true, AIDirector composes one-sentence narrations from notable tank
# events. Surfaces via the main HUD when wired. Independent toggle so
# players who like AI names but find narration noisy can keep just names.
var ai_chronicle: bool = false
# True once the user has dismissed the onboarding modal at least once. The
# settings panel uses this to stop nagging.
var ai_onboarding_seen: bool = false
# Embedded Guardian voice (#1–4): optional local /api/generate shim on a
# second port (llama.cpp server). Checked before Ollama for Guardian lines.
var ai_embedded_enabled: bool = false
var ai_embedded_endpoint: String = "http://127.0.0.1:8080"
var ai_embedded_model: String = "Qwen2.5-0.5B-Instruct-Q4_K_M"
var guardian_voice_enabled: bool = true
var fish_thought_voice_enabled: bool = true
var guardian_custom_gguf_path: String = ""
var guardian_voice_explainer_seen: bool = false
# Master off-switch (#93): procedural sentience stays; all generation stops instantly.
var sentience_voice_off: bool = false
# BCP-47 prefix or empty = follow OS locale (#59).
var voice_language: String = ""
# Last mind-system version the player was notified about (#99).
var mind_system_version_seen: int = 0
# Device-level Guardian mind consent (mobile section): pending | accepted | declined
var guardian_mind_consent: String = "pending"
# One-time dismiss for bundled Steam builds (model already in the install).
var guardian_mind_info_seen: bool = false
# Consciousness engineering ablation toggles (CONSCIOUSNESS_ENGINEERING_IDEAS §J #99).
var consciousness_workspace_enabled: bool = true
# PERFORMANCE_REALTIME #95 — batched attention/bind/encode on WorkerThreadPool.
var mind_brain_threads: bool = true
# PERFORMANCE_UNTHROTTLED #1 — mind cadence in Hz (0 = legacy per-frame). The
# sim ticks at 10 Hz, so values above 10 mean "every tick"; 5 Hz (every other
# tick, staggered) is the default. Keep in sync with MindTick.DEFAULT_HZ.
var mind_cadence_hz: float = 5.0
var consciousness_writeback_enabled: bool = true
var consciousness_stream_enabled: bool = true
# META #1-full — unified expected-free-energy drives (see docs/ACTIVE_INFERENCE_CORE.md).
var consciousness_active_inference: bool = true
# REFINEMENT_II — quantize episodic vectors to 8-bit on worker threads (smaller snapshots).
var episodic_quant_8bit: bool = true
# SENTIENCE_THE_FELT_SELF — phenomenal layer (body → affect → binding).
var felt_self_enabled: bool = true
# SENTIENCE_THE_RISING_CURVE §A9 — off-by-default goal-legibility overlay (never "consciousness").
var delta_g_overlay_enabled: bool = false
# DARING §J #94 — keeper input consent toggles (local, opt-in where sensitive).
var keeper_ears_enabled: bool = true
var keeper_gaze_enabled: bool = true
var keeper_mic_enabled: bool = false

# ---- Tank shape + dimensions ----
# Glass + substrate geometry. Each shape clips substrate fill + spawn
# regions appropriately so creatures don't appear outside the walls.
#   box       - default rectangular prism (4 walls)
#   cube      - same rectangular geom but enforces W=D (single dimension)
#   hex       - regular hexagonal prism (6 walls)
#   triangle  - equilateral triangular prism (3 walls)
#   cylinder  - vertical round tank (constant circular footprint)
#   sphere    - dome bowl (hemisphere — walls taper inward with height)
var tank_shape: String = "box"
var vessel_preset: String = "custom"
var tank_half_w: float = 8.0
var tank_half_d: float = 4.0
var tank_height: float = 7.0
# Size a scenario template was authored (and its stocking tuned) at, as
# (half_w, half_d, height). TankSizing scales initial fish/shrimp and plant
# fill from it. ZERO = no scaling (older saves, tanks made without one).
var stocking_ref_dims: Vector3 = Vector3.ZERO
# How new tanks pick footprint before the player edits shape sliders.
# auto = portrait → tall round (cylinder), landscape → wide rectangle;
# rect = always box; round = cylinder (square/cube uses shape picker).
var new_tank_fit: String = "auto"
var water_surface_fraction: float = 0.93  # water reaches 93% up the tank
var substrate_depth_fraction: float = 0.23  # substrate is 23% of tank height

# ---- Population density budget ----
# Two separate ideas, deliberately kept apart:
#
#   1. `density_budget` is an ECOLOGY dial. It scales the *soft* carrying
#      capacities the sim already computes from plant biomass, aeration,
#      mulm and volume. Turning it down means a healthier, emptier tank;
#      turning it up means the player has asked for crowding and will
#      pay for it in stocking stress. It never protects the frame rate.
#
#   2. `pop_cap_*` are PERFORMANCE ceilings. They are hard, absolute
#      node counts that nothing in the sim may exceed no matter how
#      lush the tank gets. A Walstad jungle left running overnight will
#      happily breed snails and propagate runners until the frame budget
#      dies; these stop that from ever being possible.
#
# Both funnel through `population_cap()` so every subsystem — fish,
# snails, shrimp, microfauna, plants, floaters — enforces them the same
# way instead of each inventing its own clamp.
#
# `pop_scale_with_tank` ties the hard ceilings to tank volume, so a
# 4×4×4.5 nano cube can't hold 60 fish just because a 75-gallon can. The
# reference volume below matches the default box (16×8×14 game units) —
# the same reference `sim_driver.fish_carrying_capacity()` uses, so the
# soft and hard limits agree about what "a normal tank" means.
const POP_REFERENCE_VOLUME: float = 8.0 * 4.0 * 7.0 * 4.0

# Per-kind ceilings at reference volume, and the floor those ceilings are
# never scaled below (so a fishbowl still gets a playable tank, just a
# small one). Kept as one table so adding a kind is a single line.
# `slider_max` is the top of the Settings slider for that kind and the
# clamp the ini loader applies — one number so the UI and a hand-edited
# config can never disagree about what is a legal ceiling.
const POP_CAP_DEFAULTS: Dictionary = {
	"fish":       {"cap": 60,  "floor": 8,  "slider_min": 8,  "slider_max": 120},
	"snail":      {"cap": 96,  "floor": 8,  "slider_min": 4,  "slider_max": 160},
	"shrimp":     {"cap": 48,  "floor": 6,  "slider_min": 4,  "slider_max": 120},
	"plant":      {"cap": 180, "floor": 24, "slider_min": 20, "slider_max": 300},
	"floater":    {"cap": 220, "floor": 12, "slider_min": 10, "slider_max": 400},
	"microfauna": {"cap": 320, "floor": 40, "slider_min": 40, "slider_max": 800},
}

# 0.5 = sparse/pristine, 1.0 = the tuned default, 1.6 = deliberately
# overstocked. Applied to soft capacities only.
var density_budget: float = 1.0
# When true, the hard ceilings below are scaled by tank volume.
var pop_scale_with_tank: bool = true
var pop_cap_fish: int = 60
var pop_cap_snail: int = 96
var pop_cap_shrimp: int = 48
var pop_cap_plant: int = 180
var pop_cap_floater: int = 220
var pop_cap_microfauna: int = 320


# Live tank volume as a fraction of the reference tank. Clamped so a
# sphere bowl doesn't collapse to zero and a giant custom box doesn't
# hand out an unbounded budget.
func tank_volume_ratio() -> float:
	var live: float = tank_half_w * tank_half_d * tank_height * 4.0
	if live <= 0.0:
		return 1.0
	return clampf(live / POP_REFERENCE_VOLUME, 0.30, 2.00)


func _pop_cap_field(kind: String) -> int:
	match kind:
		"fish": return pop_cap_fish
		"snail": return pop_cap_snail
		"shrimp": return pop_cap_shrimp
		"plant": return pop_cap_plant
		"floater": return pop_cap_floater
		"microfauna": return pop_cap_microfauna
	return 0


# The absolute node ceiling for `kind` in the tank as currently sized.
# Returns 0 for an unknown kind, which callers read as "no ceiling" so a
# typo degrades to today's behaviour rather than freezing spawns.
func population_hard_cap(kind: String) -> int:
	var row: Variant = POP_CAP_DEFAULTS.get(kind)
	if not (row is Dictionary):
		return 0
	var base: int = _pop_cap_field(kind)
	if base <= 0:
		return 0
	var scaled_base: float = float(base) * clampf(pop_cap_pressure_scale, 0.55, 1.0)
	if not pop_scale_with_tank:
		return maxi(1, int(round(scaled_base)))
	var floor_n: int = int((row as Dictionary).get("floor", 1))
	return maxi(floor_n, int(round(scaled_base * tank_volume_ratio())))


# The one call every carrying-capacity function should end with.
# `soft_cap` is whatever the ecology computed; the result is that value
# scaled by the player's density dial and then clamped to the hard
# ceiling. Never returns less than 1 for a kind the tank supports.
func population_cap(kind: String, soft_cap: int) -> int:
	var scaled: int = maxi(1, int(round(float(soft_cap) * density_budget)))
	var hard: int = population_hard_cap(kind)
	if hard <= 0:
		return scaled
	return mini(scaled, hard)


func _load_pop_cap(cfg: ConfigFile, key: String, kind: String, fallback: int) -> int:
	var row: Dictionary = POP_CAP_DEFAULTS.get(kind, {})
	var lo: int = int(row.get("slider_min", 1))
	var hi: int = int(row.get("slider_max", 999))
	return clampi(int(cfg.get_value("population", key, fallback)), lo, hi)


# ---- Lighting ----
# light_energy: 0-1 multiplier on the directional + ambient brightness
# light_yaw: 0-1 normalised position (rotation around Y axis)
# light_pitch: 0-1, 0 = top-down, 1 = horizontal
var light_energy: float = 0.5
var light_yaw: float = 0.5
var light_pitch: float = 0.3
# light_color shifts warm/cool: 0 = cool blue daylight, 1 = warm tungsten
var light_warmth: float = 0.6
# Visible aquarium fixture above the tank. Three physical layouts:
#   "bar"       - long horizontal LED bar spanning ~80% of tank width.
#                 Casts a wide focused beam down via multiple spots.
#   "spotlight" - single circular pendant fixture, narrower beam.
#   "gooseneck" - clip-on rim clamp + flexible arm + hard-edged light pool
#                 (Counter Nano — REAL_TANK_FIDELITY #152–153).
var light_fixture: String = "bar"
# Height of the fixture above the water surface (1.0 = level with tank top).
var light_height: float = 1.4
# Size of the fixture as a fraction of tank width.
var light_size: float = 0.75
# Show volumetric beams (god rays). On by default for high-fidelity startup experience.
var light_volumetric: bool = true
# Show surface caustics scrolling across the substrate. On by default.
var light_caustics: bool = true

# Shape of the driftwood (see scripts/driftwood_form.gd). "auto" defers to
# the tank preset, which is what every tank did before this existed - the
# form was reachable only by picking a template that happened to use it.
var wood_form: String = "auto"

# How grown-in an established tank's plants are, as a fraction of their own
# mature height (see scripts/plant_establish.gd). "Established" used to mean
# established chemistry only - the plants still spawned at nursery height,
# so a cycled tank opened with a mature filter and 3-voxel stubs. Fresh /
# cycling tanks ignore this; there the small starts are the point.
var plant_establish_scale: float = 0.72

# ---- Aimable spot rig + room darkness (see scripts/lighting_rig.gd) ----
#
# These make "one clip-on lamp over a corner of a dark room" expressible as
# a preset. Previously the fixture's cone angle, falloff, position and aim
# were literals inside world.gd's fixture builder, so a lighting preset
# could change the light's colour and brightness but never its *shape*.
#
# room_darkness is a separate axis from global_intensity on purpose:
# intensity dims the sun, darkness crushes the whole room - sun, ambient
# and background - while leaving the tank fixture alone. That is what makes
# the tank the only lit object in frame rather than the brightest part of a
# dim scene. 0 = untouched, 1 = the room goes black.
var room_darkness: float = 0.0
# How much the lit tank owns the room (LightingRig.tank_light): 0 leaves the
# room and the water on one ambient level, 1 dims the room around a tank whose
# surface glows and whose light spills onto the desk and wall. Only acts while
# the lamp is on, so it never darkens a tank that has no light of its own.
var tank_glow: float = 0.8
# Cone width and edge hardness. LightingRig.INHERIT (-1) keeps whatever the
# chosen fixture type picks for itself, so these are additive - existing
# tanks are unaffected until a preset opts in.
var spot_angle_deg: float = -1.0
var spot_attenuation: float = -1.0
# Lamp head position as a fraction of the tank's own half-extent (-1..1), so
# one preset frames the same way on a nano cube and on a six-footer.
var spot_offset_x: float = 0.0
var spot_offset_z: float = 0.0
# Aim. tilt walks the beam back from straight-down toward the horizon; yaw
# swings it around. A raking beam is what produces lit and unlit halves.
var spot_tilt_deg: float = 0.0
var spot_yaw_deg: float = 0.0
# Where the cone lands, as a fraction of the tank's own half-extent
# (-1..1, 0 = middle of the substrate). When set, this REPLACES tilt/yaw:
# a lamp is pointed at the tank rather than rotated by Euler offsets, which
# cannot know where the lamp ended up. LightingRig.AIM_OFF = not set.
var spot_aim_x: float = -999.0
var spot_aim_z: float = -999.0
# Shadow casting is off for every stock fixture (it is not free). Without it
# a hard cone still lights everything it reaches, so there is no contrast
# between what the beam hits and what it does not.
var spot_shadows: bool = false
# Visible shaft multiplier. 0 hides the beam even when light_volumetric is on.
var beam_strength: float = 1.0
# Aquarium lamp switch. Sunlight and the animal clock remain independent.
var tank_lights_on: bool = true
# New tanks get a photoperiod and a restful night automatically. Manual lighting
# presets and legacy saves keep their deliberately chosen around-the-clock lamp.
var fixture_follow_day_cycle: bool = true
# Substrate heater rod contributes warmth when on (see world.effective_warmth_at).
var heater_enabled: bool = true
# Master kill switch for all aquarium lighting (sun + fixture + ambient).
# When false the tank is essentially pitch black so the user can see how
# their bioluminescence/effects read without the room light fighting them.
var light_master_enabled: bool = true
# When false the day_phase value is frozen — the sun stops moving but the
# rest of the sim (animals, growth, water chem) keeps ticking.
var day_cycle_enabled: bool = true
var day_follows_clock: bool = false
var season_hemisphere: int = 1
var season_pin: String = "auto"
var calendar_enabled: bool = true
var winter_lights: bool = false
var keeper_birthday: String = ""

# ---- Split global vs tank-fixture controls (introduced 2026 lighting pass) ----
# light_energy / light_warmth historically controlled BOTH the postprocess
# tint and the artificial tank fixture. Now they're split so the user can
# dim the global scene while keeping the tank lights bright (or vice versa).
# global_* drives the palette_quantize tint (sun, sky, room).
# tank_fixture_* drives the overhead artificial fixture only.
var global_intensity: float = 0.5
var global_warmth: float = 0.6
var tank_fixture_intensity: float = 0.5
# Full RGB color for the fixture (replaces the warmth axis). Default ≈ warm
# white. Reef tanks like a strong blue here, planted tanks a pink-magenta.
var tank_fixture_color: Color = Color(1.0, 0.95, 0.85)

# ---- Day length + sunset drama ----
# Sim day cycle length in seconds (real time at 1× sim speed). Used to be
# the locked 360s SIM_DRIVER.DAY_LENGTH_S const; now slider-driven.
var day_length_s: float = 360.0
# Multiplier on dusk warmth + deep-night dip. 0 = flat (no sunset drama),
# 1 = legacy default, 2 = exaggerated golden hour + very dark midnight.
var sunset_drama: float = 0.75

# ---- Moonlight + accent point lights ----
var moonlight_enabled: bool = true
# REAL_TANK_FIDELITY #164 — warm rear fill that backlights foliage.
var backlight_enabled: bool = false
var backlight_intensity: float = 0.0
var backlight_color: Color = Color(1.0, 0.62, 0.28)
# The tank LED's own spectrum (LightingRig.tint_light). Separate from
# tank_fixture_color because every lighting preset rewrites that, while the
# lamp on a tank does not change when the player picks "Golden hour".
# White is the identity; presets never set it.
var light_tint_rgb: Color = Color(1.0, 1.0, 1.0)
var moonlight_intensity: float = 0.4
var moonlight_color: Color = Color(0.55, 0.70, 1.0)
var accent1_enabled: bool = false
var accent1_intensity: float = 0.6
var accent1_color: Color = Color(1.0, 0.45, 0.75)
var accent2_enabled: bool = false
var accent2_intensity: float = 0.6
var accent2_color: Color = Color(0.45, 0.85, 1.0)

# ---- Post-process exposure (palette_quantize uniforms surfaced to user) ----
# Vignette + bloom are new; dither / outline / crt already live in the render
# section of TankConfig (see top of file) — the Light panel writes to those
# directly so there's only one source of truth.
var pp_vignette_strength: float = 0.24
var pp_vignette_falloff: float = 1.6
var pp_bloom_threshold: float = 0.72
var pp_bloom_strength: float = 0.68

# ---- Ambient + sim-driven additions ----
# Lifts the "darkness floor" of master-on night scenes so the user can keep
# moonlit shapes legible. 0 = legacy (pitch night), 1 = bright ambient floor.
var ambient_floor: float = 0.0
# Multiplier on every fish/coral biolum strength uniform. >1 boosts the glow;
# 0 hides biolum entirely. Animation curve in fish.gd is preserved.
var biolum_multiplier: float = 1.0
# Multiplier on the computed caustic intensity. Lets the user dial caustics
# down without flipping the on/off toggle.
var caustic_intensity_user: float = 1.0

# ---- Per-phase tint overrides (advanced custom palette) ----
# When tod_use_overrides is on, _update_palette_tod_tint reads these four
# anchor colors instead of the built-in _TOD_* constants. Lets the user
# paint dawn/day/dusk/night their way.
var tod_use_overrides: bool = false
var tod_dawn_color: Color = Color(1.02, 0.88, 0.82)
var tod_day_color: Color = Color(1.00, 1.00, 1.00)
var tod_dusk_color: Color = Color(1.04, 0.82, 0.70)
var tod_night_color: Color = Color(0.38, 0.42, 0.52)

# Active preset slug. "custom" means "user has touched sliders / not on
# a preset". Setting this to a slug applies the preset's values.
var lighting_preset: String = "custom"

# Procedural music settings.
var music_enabled: bool = true
var music_volume: float = 0.6
var music_complexity: float = 0.45
# Layer toggles + how strongly the tank ecosystem steers tone/tempo.
var music_ambient_enabled: bool = true
var music_events_enabled: bool = true
var music_environment_enabled: bool = true
var room_tone_enabled: bool = true
var music_visual_beat: bool = true
var stir_with_drag: bool = true
var stir_easy: bool = false
var calm_mode: bool = false
var high_contrast: bool = false
var minimal_hud: bool = false
var memorial_stones: String = ""
var album_first: String = ""
var moments_camera: bool = true
var moment_flags: String = ""
var moment_before: String = ""
var music_event_volume: float = 0.58
var music_reactivity: float = 0.65
# 0 = subtle groove, 1 = full choreographed show.
var music_showiness: float = 0.18
# auto | ballet | frenzy | sway | stately | bounce | sync
var music_dance_style: String = "sway"
var music_sync_latency_ms: float = 80.0
# auto | calm | bright | deep
var music_mood: String = "calm"
# ambient | trance | hybrid — continuous bed character
var music_style: String = "hybrid"
# Swap the reactive synth bed for a cheap looping one.
#
# This used to be driven by shader_perf_tier >= 2 - a GRAPHICS preset. Pick
# "potato" fidelity for a weak GPU and the soundtrack was silently replaced
# by a stub with no drums at all and no reaction to the tank, which is a
# strange thing for a graphics setting to do: the synth runs on a CPU
# worker, not the GPU. It is now its own audio choice, defaulted on only
# for devices actually classed as low-end.
var music_simple_bed: bool = false
# 0..1 — BPM, kick, arp density, filter sweep intensity
var music_energy: float = 0.32
# Sound studio — tank coupling & layer mix (0..1 unless noted).
var music_coupling_floor: float = 0.55
var music_smooth_rate: float = 0.55
var music_phrase_churn: float = 0.5
var music_tempo_follow: float = 0.72
var music_kick_mix: float = 0.35
var music_bass_mix: float = 0.6
var music_arp_mix: float = 0.42
var music_pad_mix: float = 0.85
var music_hat_mix: float = 0.1
var music_sidechain: float = 0.3
var music_filter_open: float = 0.35
var music_delay_amount: float = 0.3
var music_accent_density: float = 0.32
var music_influence_fish: float = 1.0
var music_influence_plants: float = 1.0
var music_influence_bloom: float = 1.0
var music_influence_o2: float = 1.0
var music_influence_day: float = 1.0
var music_influence_aeration: float = 1.0
var music_influence_biomass: float = 1.0
var music_seed: int = 1
# Festival vibe — build/drop architecture, lead, lo-fi character.
# auto = follow tank ; trance = aggressive 16-bar verse / 8-bar build / 16-bar drop ;
# loop = stay in verse (chill background) ; free = let events nudge it.
var music_phrase_form: String = "loop"
# Harmonic scale override ("auto" = tank-driven major/minor). Options: major,
# minor, deep, blues_minor, blues_major, dorian, mixolydian, bebop, whole_tone.
var music_scale: String = "auto"
# Musical persona ("none" = pure tank-driven). Options: monk, abgt, lofi, dub.
# A persona biases scale + rhythm feel + voices + how events reshape the music.
var music_persona: String = "lofi"
var music_drop_intensity: float = 0.15
var music_breakdown_depth: float = 0.7
var music_lead_mix: float = 0.15
var music_lead_detune: float = 0.2
var music_vinyl_crackle: float = 0.0
var music_tape_wow: float = 0.12
var music_jazziness: float = 0.7
var music_swing: float = 0.4
var music_offbeat_hat: float = 0.0
var music_reverb_send: float = 0.55
var music_humanize: float = 0.22
var music_species_palette: float = 0.75
# Extra voices.
var music_sub_bass_mix: float = 0.22
var music_offbeat_bass_mix: float = 0.12
var music_granular_pad: float = 0.25
var music_vocoder_pad: float = 0.0
var music_shaker_mix: float = 0.0
var music_clap_mix: float = 0.0
# Build dramaturgy.
var music_build_drama: float = 0.0
# Tank-state driven sound (auto-tied; knobs scale sensitivity).
var music_bitcrush_algae: float = 0.0
var music_bass_grit: float = 0.12
var music_pump_gate: float = 0.15
# Harmony.
var music_key_mod: float = 0.35
# Master breathe LFO depth (0..1).
var music_breathe_lfo: float = 0.2

# ---- Music sync (tank reacts to Spotify / local audio) ----
var music_sync_enabled: bool = false
var music_sync_intensity: float = 1.0
var music_sync_fish: bool = true
var music_sync_lights: bool = true
var music_sync_color: bool = true
var music_sync_plants: bool = true
var music_sync_bubbles: bool = true
var spotify_client_id: String = ""
var spotify_client_secret: String = ""
var music_sync_last_track_id: String = ""

# ---- Room environment ----
# A "scene" around the tank — desk, wall, lamp, props. Lifts the tank
# from floating-in-void to "sitting in a room." New tanks start on a warm desk.
# Existing saved choices still take precedence when loaded. Each preset's
# colors are chosen from the palette so the room quantizes cleanly
# alongside the tank.
var environment_preset: String = "bedroom_desk"
# Empty or "auto" follows the room preset. Otherwise clear, rain, snow, fog, or storm.
var window_weather: String = "auto"
# Behind the glass: auto, clear, legacy ids, plus #357 blackout_vinyl and
# #358 frosted_film. Custom image backgrounds are deferred.
var tank_background: String = "auto"

# VISUAL_TRUTH_500 #357 / #358 — rear-sheet style ids (`tank_background` picks).
const BACKDROP_STYLES: Array[String] = [
	"clear",
	"black",
	"frosted",
	"blue",
	"gradient",
	"painted",
	"blackout_vinyl",
	"frosted_film",
]


func backdrop_material_params(style_id: String) -> Dictionary:
	var id: String = style_id.strip_edges()
	if id == "" or id == "clear":
		return {"skip": true}
	match id:
		"black":
			return {
				"skip": false,
				"base_color": Color8(12, 12, 14),
				"emissive": false,
			}
		"blackout_vinyl":
			# Matte black with a faint grazing vinyl peel (grain + low room haze).
			return {
				"skip": false,
				"base_color": Color(0.032, 0.034, 0.038),
				"emissive": false,
				"room_haze_strength": 0.38,
				"grain_variation": 0.52,
				"palette_value": 0.92,
			}
		"frosted":
			return {
				"skip": false,
				"base_color": Color(0.86, 0.88, 0.9),
				"emissive": true,
			}
		"frosted_film":
			# Translucent frosted sheet — albedo animated from window / day phase.
			return {
				"skip": false,
				"base_color": Color(0.9, 0.92, 0.94),
				"emissive": true,
				"emissive_scale": 0.62,
				"animate": "window_diffuse",
			}
		"blue":
			return {
				"skip": false,
				"base_color": Color(0.28, 0.48, 0.72),
				"emissive": false,
			}
		"gradient":
			return {
				"skip": false,
				"base_color": Color(0.35, 0.55, 0.78),
				"emissive": false,
				"animate": "day_gradient",
			}
		"painted":
			return {
				"skip": false,
				"base_color": Color(0.42, 0.58, 0.48),
				"emissive": false,
				"hill": true,
			}
		_:
			return {"skip": true}


const ENVIRONMENT_PRESETS: Dictionary = {
	"void": {
		"label": "Void (no room)",
		"description": "Classic isolated tank floating in dark. No table, no walls, no props.",
	},
	"bedroom_desk": {
		"label": "Bedroom desk",
		"description": "Warm wooden desk + plaster wall + bedside lamp. Pairs with Warm desk lamp lighting.",
		"suggested_lighting": "cozy_shop",
		"desk_color": [128, 88, 56],
		"wall_color": [212, 200, 178],
		"accent_color": [220, 165, 90],
		"light_color": [255, 235, 200],
		"include_lamp": true,
		"include_books": true,
		"include_plant": true,
		"include_window": true,
		"include_clock": true,
		"include_record_player": true,
		"include_mug": true,
		"room_warmth": 0.50,
		"sim_clock": true,
		"window_backdrop": "city",
		"window_weather": "clear",
	},
	"sunny_window": {
		"label": "Sunny window",
		"description": "Pale wood ledge + daylight from a window. Pairs with Window daylight lighting.",
		"suggested_lighting": "sunny",
		"desk_color": [200, 175, 142],
		"wall_color": [232, 224, 208],
		"accent_color": [200, 220, 240],
		"light_color": [255, 248, 232],
		"include_lamp": false,
		"include_books": true,
		"include_plant": true,
		"include_window": true,
		"include_clock": true,
		"include_mug": true,
		"room_warmth": 0.58,
		"sim_clock": false,
		"window_backdrop": "clouds",
		"window_weather": "clear",
	},
	"dark_cabinet": {
		"label": "Display cabinet",
		"description": "Walnut cabinet + cool room fill. Pairs with Shop display or Dim warm lamp lighting.",
		"suggested_lighting": "shop_display",
		"desk_color": [56, 40, 32],
		"wall_color": [42, 38, 44],
		"accent_color": [110, 130, 140],
		"light_color": [220, 232, 240],
		"include_lamp": false,
		"include_books": false,
		"include_plant": false,
		"include_lava_lamp": true,
		"include_clock": true,
		"room_warmth": 0.48,
		"night_depth_boost": 1.12,
	},
	"forest_window": {
		"label": "Forest window",
		"description": "Mossy log shelf + soft green daylight through trees. Pairs with Planted tank lighting.",
		"suggested_lighting": "planted",
		"desk_color": [88, 76, 60],
		"wall_color": [128, 148, 120],
		"accent_color": [130, 170, 110],
		"light_color": [220, 240, 215],
		"include_lamp": false,
		"include_books": false,
		"include_plant": true,
		"include_window": true,
		"include_mug": true,
		"include_lava_lamp": true,
		"room_warmth": 0.58,
		"sunset_boost": 1.35,
		"night_depth_boost": 1.18,
		"ice_lens_strength": 0.50,
		"window_backdrop": "forest",
		"window_weather": "clear",
	},
	"blackwater_den": {
		"label": "Blackwater den",
		"description": "Low lamp + dark wood shelf. Tannin-heavy biotope rooms with amber water glow.",
		"suggested_lighting": "cozy_shop",
		"desk_color": [72, 52, 38],
		"wall_color": [48, 42, 36],
		"accent_color": [140, 95, 55],
		"light_color": [255, 210, 160],
		"include_lamp": true,
		"include_books": true,
		"include_plant": false,
		"include_window": false,
		"include_clock": true,
		"include_mug": true,
		"room_warmth": 0.62,
		"sunset_boost": 1.35,
		"night_depth_boost": 1.18,
		# HOLISTIC #048 — enough affinity for tea read without murk-as-disease.
		"tannin_affinity": 0.24,
		"sim_clock": true,
	},
	# Reference room for the Counter Nano scenario — the small rimless cube
	# that lives on a bathroom counter under a clip-on gooseneck LED. Cool
	# speckled stone, pale wall, no window: the tank is the only real light
	# source in frame, which is exactly why those photos read so well.
	# The room in the reference photo: a dark green wall, a black window with
	# night behind it, and no room lighting at all. Pairs with the clip-spot
	# rig - the tank is the only light source in the frame.
	"night_window": {
		"label": "Night window",
		"description": "Unlit room, dark green wall, night behind the glass. Pairs with Clip spot (dark room) - the tank is the only thing lit.",
		"suggested_lighting": "clip_spot_night",
		"desk_color": [26, 26, 28],
		"wall_color": [30, 44, 30],
		"accent_color": [96, 132, 88],
		"light_color": [255, 224, 150],
		"include_lamp": false,
		"include_books": false,
		"include_plant": false,
		"include_window": true,
		"include_lava_lamp": false,
		"include_clock": false,
		"room_warmth": 0.86,
		"night_depth_boost": 1.45,
	},
	"counter_mirror": {
		"label": "Bathroom counter",
		"description": "Speckled stone counter + pale wall + a clip-on gooseneck LED. No window — the tank is the brightest thing in the room.",
		"suggested_lighting": "shop_display",
		"desk_color": [172, 166, 158],
		"wall_color": [224, 216, 203],
		"accent_color": [148, 172, 182],
		"light_color": [244, 248, 255],
		"include_lamp": true,
		"include_books": false,
		"include_plant": false,
		"include_window": false,
		"include_clock": false,
		"include_mug": true,
		"room_warmth": 0.42,
		"night_depth_boost": 1.06,
		"sim_clock": false,
	},
	# The keeper's own room (hex_jungle reference photos): a sage-green
	# painted corner, a pale floor-standing cabinet, no window. The warm lamp
	# behind the tank is the backlight, not a room prop.
	"green_corner": {
		"label": "Green corner",
		"description": "Sage-green painted corner and a pale cabinet. No window; the tank's own pink LED and the warm lamp behind it light the room.",
		"suggested_lighting": "backlit_jungle",
		"desk_color": [196, 188, 172],
		"wall_color": [66, 110, 60],
		"accent_color": [150, 170, 120],
		"light_color": [255, 214, 160],
		"include_lamp": false,
		"include_books": false,
		"include_plant": false,
		"include_window": false,
		"include_clock": false,
		"include_mug": false,
		"room_warmth": 0.58,
		"night_depth_boost": 1.10,
		"sim_clock": false,
	},
	"studio": {
		"label": "Studio",
		"description": "Seamless grey backdrop and a soft top light, for a clean photograph of the tank.",
		"suggested_lighting": "shop_display",
		"desk_color": [118, 118, 120],
		"wall_color": [132, 132, 134],
		"accent_color": [150, 150, 152],
		"light_color": [236, 238, 242],
		"include_lamp": false,
		"room_warmth": 0.2,
	},
	"shop_shelf": {
		"label": "Shop shelf",
		"description": "Rows of other tanks, softly lit and out of focus, behind the one you are keeping.",
		"suggested_lighting": "shop_display",
		"desk_color": [70, 68, 74],
		"wall_color": [48, 46, 58],
		"accent_color": [90, 110, 130],
		"light_color": [210, 220, 235],
		"include_lamp": false,
		"room_warmth": 0.35,
	},
}


func current_environment_profile() -> Dictionary:
	return ENVIRONMENT_PRESETS.get(environment_preset, ENVIRONMENT_PRESETS["void"])


# ---- Vessel presets (shape + dimensions; independent of stocking biotope) ----
# Vessel presets. GEOMETRY IS DERIVED FROM REAL AQUARIUM DIMENSIONS — see
# scripts/tank_spec.gd, which holds the true inches and nominal volumes, and
# smoke_tank_spec.gd, which fails if these two ever disagree.
#
# Hand-authored numbers used to drift from the labels: every box was exactly
# 1 : 0.50 deep regardless of the tank it claimed to be (a real 75 is 0.375),
# and neither "cube" was a cube (1 : 1 : 0.56). Generated from the catalogue,
# the proportions are right by construction.
const VESSEL_TRIM_PROFILES: Array[String] = [
	"rimless", "black_plastic", "oak_veneer", "aluminium",
]

const VESSEL_SILICONE_STYLES: Array[String] = ["clear", "black"]


const VESSEL_PRESETS: Dictionary = {
	"custom": {
		"label": "Custom",
		"description": "Manual shape and size sliders. Pick a preset below to start from a known vessel.",
		"trim_profile": "black_plastic",
		"silicone_style": "black",
	},
	"nano_5g": {
		"label": "5 gallon nano",
		"description": "Desk-scale starter. Shrimp, a betta, or a tiny nano school.",
		"trim_profile": "black_plastic",
		"tank_shape": "box",
		"tank_half_w": 4.3753,
		"tank_half_d": 2.5970,
		"tank_height": 6.1437,
		"water_surface_fraction": 0.92,
		"substrate_depth_fraction": 0.26,
		"silicone_style": "black",
	},
	"standard_10g": {
		"label": "10 gallon",
		"description": "The classic first tank. Cheap, forgiving, everywhere.",
		"trim_profile": "black_plastic",
		"tank_shape": "box",
		"tank_half_w": 5.1751,
		"tank_half_d": 3.0719,
		"tank_height": 7.0471,
		"water_surface_fraction": 0.92,
		"substrate_depth_fraction": 0.22,
		"silicone_style": "black",
	},
	"long_20g": {
		"label": "20 gallon long",
		"description": "Low and wide — more floor for corys and carpeting than a 29.",
		"trim_profile": "black_plastic",
		"tank_shape": "box",
		"tank_half_w": 7.0215,
		"tank_half_d": 3.5236,
		"tank_height": 7.0471,
		"water_surface_fraction": 0.92,
		"substrate_depth_fraction": 0.22,
		"silicone_style": "black",
	},
	"standard_29g": {
		"label": "29 gallon",
		"description": "Tall community tank. Room for stem plants to reach the light.",
		"trim_profile": "black_plastic",
		"tank_shape": "box",
		"tank_half_w": 7.0215,
		"tank_half_d": 3.5236,
		"tank_height": 9.5614,
		"water_surface_fraction": 0.94,
		"substrate_depth_fraction": 0.20,
		"silicone_style": "black",
	},
	"breeder_40g": {
		"label": "40 gallon breeder",
		"description": "Deep front-to-back. The aquascaper's favourite footprint.",
		"trim_profile": "black_plastic",
		"tank_shape": "box",
		"tank_half_w": 8.0541,
		"tank_half_d": 4.7808,
		"tank_height": 8.7505,
		"water_surface_fraction": 0.94,
		"substrate_depth_fraction": 0.22,
		"silicone_style": "black",
	},
	"standard_55g": {
		"label": "55 gallon",
		"description": "Long and narrow — a corridor for schooling fish.",
		"trim_profile": "black_plastic",
		"tank_shape": "box",
		"tank_half_w": 10.0008,
		"tank_half_d": 3.7424,
		"tank_height": 10.7374,
		"water_surface_fraction": 0.94,
		"substrate_depth_fraction": 0.20,
		"silicone_style": "black",
	},
	"standard_75g": {
		"label": "75 gallon",
		"description": "Wide community centrepiece. Stable, forgiving, heavy.",
		"trim_profile": "black_plastic",
		"tank_shape": "box",
		"tank_half_w": 10.0008,
		"tank_half_d": 4.7808,
		"tank_height": 10.7374,
		"water_surface_fraction": 0.94,
		"substrate_depth_fraction": 0.20,
		"silicone_style": "black",
	},
	"standard_120g": {
		"label": "120 gallon",
		"description": "Deep enough to aquascape in layers. A serious piece of furniture.",
		"trim_profile": "oak_veneer",
		"tank_shape": "box",
		"tank_half_w": 10.0008,
		"tank_half_d": 5.9362,
		"tank_height": 11.8724,
		"water_surface_fraction": 0.94,
		"substrate_depth_fraction": 0.20,
		"silicone_style": "black",
	},
	"rimless_60p": {
		"label": "60P rimless",
		"description": "60 × 30 × 36 cm. The standard planted-tank canvas.",
		"trim_profile": "rimless",
		"tank_shape": "box",
		"tank_half_w": 5.8616,
		"tank_half_d": 3.4792,
		"tank_height": 7.9989,
		"water_surface_fraction": 0.94,
		"substrate_depth_fraction": 0.22,
		"silicone_style": "clear",
	},
	"cube_30c": {
		"label": "30C cube",
		"description": "A true 30 cm cube. Iwagumi in miniature.",
		"trim_profile": "rimless",
		"tank_shape": "cube",
		"tank_half_w": 3.4792,
		"tank_half_d": 3.4792,
		"tank_height": 6.9586,
		"water_surface_fraction": 0.92,
		"substrate_depth_fraction": 0.26,
		"silicone_style": "clear",
	},
	"reef_cube_20": {
		"label": "Reef cube",
		"description": "Rimless saltwater cube. Viewable from three sides.",
		"trim_profile": "rimless",
		"tank_shape": "cube",
		"tank_half_w": 5.1751,
		"tank_half_d": 5.1751,
		"tank_height": 9.5614,
		"water_surface_fraction": 0.94,
		"substrate_depth_fraction": 0.20,
		"silicone_style": "clear",
	},
	"column_blackwater": {
		"label": "Column",
		"description": "Tall and narrow. Tannins, driftwood, dim light.",
		"trim_profile": "black_plastic",
		"tank_shape": "box",
		"tank_half_w": 5.9362,
		"tank_half_d": 3.5236,
		"tank_height": 11.8724,
		"water_surface_fraction": 0.94,
		"substrate_depth_fraction": 0.20,
		"silicone_style": "black",
	},
	"breeder_shallow": {
		"label": "Shallow breeder",
		"description": "Riparium proportions — wide surface, low water.",
		"trim_profile": "black_plastic",
		"tank_shape": "box",
		"tank_half_w": 8.0541,
		"tank_half_d": 4.7808,
		"tank_height": 6.1437,
		"water_surface_fraction": 0.92,
		"substrate_depth_fraction": 0.26,
		"silicone_style": "black",
	},
	"round_column": {
		"label": "Round column",
		"description": "Cylindrical tower. Unusual sightlines, awkward to scape.",
		"trim_profile": "aluminium",
		"tank_shape": "cylinder",
		"tank_half_w": 4.7808,
		"tank_half_d": 4.7808,
		"tank_height": 14.0431,
		"water_surface_fraction": 0.94,
		"substrate_depth_fraction": 0.20,
		"silicone_style": "black",
	},
	"hex_pan": {
		"label": "Hex",
		"description": "Six-sided shallow pan. Viewed from above as much as the side.",
		"trim_profile": "black_plastic",
		"tank_shape": "hex",
		"tank_half_w": 5.9362,
		"tank_half_d": 5.9362,
		"tank_height": 7.0471,
		"water_surface_fraction": 0.92,
		"substrate_depth_fraction": 0.22,
		"silicone_style": "black",
	},
	"fishbowl": {
		"label": "Fishbowl",
		"description": "Charming and cruel. Almost no surface area for gas exchange.",
		"trim_profile": "rimless",
		"tank_shape": "sphere",
		"tank_half_w": 3.5236,
		"tank_half_d": 3.5236,
		"tank_height": 6.1437,
		"water_surface_fraction": 0.92,
		"substrate_depth_fraction": 0.26,
		"silicone_style": "clear",
	},
}

# VISUAL_TRUTH_500 #360 — stand silhouette matches vessel class (desk /
# cabinet / braced metal frame). One row per `VESSEL_PRESETS` entry.
const STAND_STYLES: Array[String] = ["desk", "cabinet", "metal_frame"]

const STAND_STYLE_FOR_VESSEL: Dictionary = {
	"custom": "cabinet",
	"nano_5g": "desk",
	"standard_10g": "cabinet",
	"long_20g": "cabinet",
	"standard_29g": "cabinet",
	"breeder_40g": "metal_frame",
	"standard_55g": "metal_frame",
	"standard_75g": "metal_frame",
	"standard_120g": "metal_frame",
	"rimless_60p": "cabinet",
	"cube_30c": "desk",
	"reef_cube_20": "desk",
	"column_blackwater": "desk",
	"breeder_shallow": "cabinet",
	"round_column": "desk",
	"hex_pan": "cabinet",
	"fishbowl": "desk",
}


func stand_style_for_vessel(preset_id: String) -> String:
	if STAND_STYLE_FOR_VESSEL.has(preset_id):
		var style: String = str(STAND_STYLE_FOR_VESSEL[preset_id])
		if style in STAND_STYLES:
			return style
	return "cabinet"


func current_vessel_profile() -> Dictionary:
	return VESSEL_PRESETS.get(vessel_preset, VESSEL_PRESETS["custom"])


func resolve_vessel_trim_profile(preset_slug: String = "") -> String:
	var slug: String = preset_slug if preset_slug != "" else vessel_preset
	if VESSEL_PRESETS.has(slug):
		var preset: Dictionary = VESSEL_PRESETS[slug]
		if preset.has("trim_profile"):
			var profile: String = str(preset["trim_profile"])
			if profile in VESSEL_TRIM_PROFILES:
				return profile
	return "black_plastic"


func resolve_vessel_silicone_style(preset_slug: String = "") -> String:
	var slug: String = preset_slug if preset_slug != "" else vessel_preset
	if VESSEL_PRESETS.has(slug):
		var preset: Dictionary = VESSEL_PRESETS[slug]
		if preset.has("silicone_style"):
			var style: String = str(preset["silicone_style"])
			if style in VESSEL_SILICONE_STYLES:
				return style
	if resolve_vessel_trim_profile(slug) == "rimless":
		return "clear"
	return "black"


func apply_vessel_preset(slug: String) -> void:
	begin_settings_batch()
	vessel_preset = slug
	if slug == "custom" or not VESSEL_PRESETS.has(slug):
		end_settings_batch()
		return
	var preset: Dictionary = VESSEL_PRESETS[slug]
	for key in preset.keys():
		if key in ["label", "description"]:
			continue
		if key in self:
			set(key, preset[key])
	end_settings_batch()


# ---- Fauna ----
# If true, respawn 10 of each creature if the tank is empty. Both default
# ON so the tank behaves like a true ambient sim — the player can leave
# the app for days and come back to a living tank instead of a graveyard.
# Power users can switch either off in Settings → Advanced.
var auto_respawn_fauna: bool = true
var auto_feed_fauna: bool = true
var guardian_companion_enabled: bool = true
var guardian_may_enable_autofeed: bool = true
# Live swim/grouping multipliers — read every fish tick; no reload required.
var fauna_schooling_mult: float = 0.85
var fauna_separation_mult: float = 1.15
var fauna_wander_mult: float = 1.35
var fauna_speed_mult: float = 1.05
var fauna_school_pulse_enabled: bool = false
var fauna_school_pulse_amplitude: float = 0.15
var motion_n_topo: int = 7
var motion_wave_speed: float = 5.2
var motion_flank_bias: float = 0.45
var motion_agitation_decay: float = 2.6
var motion_propagation_blend: float = 0.44
var fauna_mourning_enabled: bool = true
var fauna_player_glance_enabled: bool = true

# ---- Tank population preset ----
# Selects the initial stocking of the tank. Each preset specifies how many
# of each species spawn AND a phenotype-range modifier so the founding
# generation has a distinctive look. Custom uses the inline counts.
var tank_preset: String = "classic_community"
var custom_glassdart_count: int = 14
var custom_mudsifter_count: int = 5
var custom_shrimp_count: int = 12

# ---- Species library ----
# Every fish species the world can spawn lives here. Each entry has a label
# (for the UI), a description (shown next to the preset), and a `genome`
# dict that gets handed straight to Fish.init_genome().
#
# Adding a new species: append an entry here, reference it in a preset's
# "stocking" dict. World.gd reads from the library so no changes there are
# needed when you add a fish.
#
# The "genome" dict reuses the fish.gd genome keys verbatim. See fish.gd's
# init_genome() for the canonical list (base_color, accent_color,
# adult_voxel_scale, max_age_s, max_speed, schooling_strength, etc.) plus
# the body phenotypes (fin_length_factor, body_elongation, body_depth_factor,
# head_proportion, dorsal_height_factor, tail_fork_depth, pattern_type).
#
# The "life library" has THREE distinct sources — keep them straight:
#   1. SPECIES_LIBRARY (here + species_shelf.gd) — playable fish spawn templates.
#   2. real_species_library.gd     — ~52 real PLANT archetypes (discovery refs).
#   3. real_species_fauna.gd       — ~28 real fish/shrimp/snail archetypes (refs).
# (2) and (3) are read-only reference catalogs: SpeciesLibrary.record_discovery()
# matches an emergent genome against them to label it "looks like X". Shrimp &
# snails have NO playable template here — they spawn from generated genomes in
# world.gd and are matched to (3) for naming. See species_library.gd for the
# discovery/lineage tracker.
#
# Gar, hillstream loach, and severum are stocked by dedicated presets
# (gar_tank, hillstream_creek, cichlid_pairs). Goby stays a manual spare;
# bumblebee_goby is the one the counter nano and the shelf actually use.
const _SPECIES_LIBRARY_CORE: Dictionary = {
	"glassdart": {
		"label": "Cardinal tetra",
		"description": "Mid-water schoolers. The signature neon-blue stripe runs the full body over a deep scarlet lower flank. Streamlined and fast.",
		"genome": {
			"species": "glassdart",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Cardinal tetra: the iconic two-tone flank. base_color is the
			# scarlet body, marking_color is the electric neon-blue dorsal
			# stripe, accent is a slightly deeper scarlet shadow on the lower
			# flank (pattern_type 4 paints upper=marking, lower=accent).
			"base_color": Color8(220, 32, 50),
			"marking_color": Color8(70, 185, 245),
			"accent_color": Color8(190, 26, 42),
			"adult_voxel_scale": 0.21,
			"size_potential": 0.95,
			"jaw_claw_size": 0.05,
			"max_age_s": 220.0,
			"max_speed": 2.0,
			"schooling_strength": 1.6,
			"separation_radius": 0.55,
			"herbivory": 0.4,
			"fecundity": 0.8,
			"clutch_size": 2,
			"preferred_y": 4.0,
			"body_elongation": 1.10,
			"body_depth_factor": 0.85,
			"swim_pattern": "school",
			"pattern_type": 4,                # two-tone band - blue over red
			"tail_shape": 0,                  # forked - signature tetra tail
			"eye_size_factor": 1.0,
			# Tetras have a distinctive adipose fin between the dorsal and
			# the tail. Combined with the slim torpedo body + deep fork it
			# makes them instantly recognisable as "tetra-shaped".
			"adipose_fin": true,
			"body_shape": "fusiform",
			"motion_gait_bias": 1.08,
		},
	},
	"mudsifter": {
		"label": "Mudsifter (kuhli-like)",
		"description": "Bottom-dweller. Banded orange + chocolate. Sifts substrate for detritus.",
		"genome": {
			"species": "mudsifter",
			"locomotion_type": "anguilliform",  # CREATURE_MOTION #331
			# Kuhli-loach inspired: bright orange with dark chocolate bands.
			"base_color": Color8(225, 130, 50),
			"accent_color": Color8(60, 35, 25),
			"adult_voxel_scale": 0.22,
			"size_potential": 1.15,
			"jaw_claw_size": 0.42,
			"max_age_s": 280.0,
			"max_speed": 1.2,
			"schooling_strength": 0.5,
			"separation_radius": 0.7,
			"herbivory": 1.0,
			"fecundity": 0.5,
			"clutch_size": 3,
			"preferred_y": 2.4,
			"body_elongation": 1.45,             # long snake-like loach body
			"body_depth_factor": 0.75,
			"head_proportion": 1.15,
			"pattern_type": 3,                  # vertical bars
			"swim_pattern": "shuffle",
			# Loach skeleton: long body, downturned mouth, barbels, small eyes
			# and a square paddle tail.
			"has_barbels": true,
			"mouth_orientation": 1,
			"eye_size_factor": 0.7,
			"ventral_profile": 0.75,            # flat bottom
			"back_arch": 1.0,
			"tail_shape": 3,                    # square paddle
			"snail_predator": true,             # loaches LOVE snails
			# Loaches are anguilliform - long tube body, no apparent
			# segmentation. Extra rear filler voxels close the gap
			# between the body and the tail peduncle.
			"body_shape": "anguilliform",
			"motion_glide_bias": 0.82,
			"motion_gait_bias": 0.92,
		},
	},
	"betta": {
		"label": "Betta (solo apex)",
		"description": "Solitary carnivore. Iridescent royal-blue with magenta finnage. Long sweeping arcs.",
		"genome": {
			"species": "betta",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			# Vibrant royal blue with hot magenta finnage; iridescent
			# turquoise marking flash on the flank.
			"base_color": Color8(28, 62, 210),
			"accent_color": Color8(245, 90, 180),
			"tail_color": Color8(132, 176, 255),
			"marking_color": Color8(70, 230, 210),
			"metallic_scales": true,
			"adult_voxel_scale": 0.28,
			"size_potential": 1.35,
			"jaw_claw_size": 0.38,
			"max_age_s": 420.0,
			"max_speed": 1.6,
			"schooling_strength": 0.0,
			"separation_radius": 1.0,
			"herbivory": 0.0,
			"fecundity": 0.0,
			"clutch_size": 0,
			"preferred_y": 3.8,
			"body_elongation": 0.92,
			"body_depth_factor": 1.22,
			"body_shape": "compressed",         # deep anabantid torso + billowing fins
			"fin_length_factor": 1.45,
			"dorsal_height_factor": 1.35,
			"tail_fork_depth": 0.7,
			"swim_pattern": "cruise",
			"tail_shape": 2,                    # lyre - long flowing trailing rays
			"eye_size_factor": 1.1,
			"back_arch": 1.15,                  # mild hump
			# Bettas have an anal fin almost as long as the body itself,
			# sweeping back behind them. Combined with the long lyre tail
			# and tall dorsal, the silhouette reads as "all flowing fin".
			"anal_fin_length_factor": 1.5,
			# Veil finnage: billowing trailing caudal/dorsal/anal drapery -
			# the unmistakable show-betta silhouette.
			"finnage": 1.6,
			# Labyrinth organ: bettas breathe atmospheric air at the surface.
			"labyrinth_breather": true,
			# Bettas are obligate territorial: alpha males relentlessly
			# chase any same-species intruder out of their zone. With one
			# betta per tank this rarely fires (no conspecific to chase),
			# but two bettas immediately reveal the behavior.
			"is_territorial": true,
			"motion_glide_bias": 0.78,
			"motion_gait_bias": 1.14,
		},
	},
	"killifish": {
		"label": "Killifish",
		"description": "Surface darter. Brilliant turquoise + orange. Short-lived, breeds prolifically.",
		"genome": {
			"species": "killifish",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Vivid turquoise body with hot orange accents.
			"base_color": Color8(28, 168, 156),
			"accent_color": Color8(18, 110, 120),
			"tail_color": Color8(255, 196, 36),
			"marking_color": Color8(198, 32, 28),
			"adult_voxel_scale": 0.14,
			"size_potential": 1.0,
			"jaw_claw_size": 0.14,
			"max_age_s": 150.0,
			"max_speed": 1.7,
			"schooling_strength": 0.4,
			"separation_radius": 0.5,
			"herbivory": 0.3,
			"fecundity": 1.6,
			"clutch_size": 3,
			"preferred_y": 5.2,
			"body_elongation": 1.20,
			"body_depth_factor": 0.85,
			"fin_length_factor": 1.25,
			"dorsal_height_factor": 1.15,
			"pattern_type": 2,
			"color_dot_count": 4,
			"swim_pattern": "dart",
			# Killifish skeleton: upturned mouth for surface feeding, big bug
			# eyes, slightly arched back, square paddle tail.
			"mouth_orientation": -1,
			"eye_size_factor": 1.35,
			"back_arch": 1.1,
			"tail_shape": 3,                    # square paddle
			"body_shape": "fusiform",
			# Subtle adipose fin sits between the dorsal and tail. Real
			# killifish have one - it reads as "this is not a tetra-tetra
			# but it shares the lineage." Helps differentiate from danios.
			"adipose_fin": true,
			"guards_clutch": true,
		},
	},
	"guppy": {
		"label": "Guppy",
		"description": "Dark slate body with a brilliant scarlet fan tail. Loose mid-water shoals.",
		"genome": {
			"species": "guppy",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Fancy guppies are the most colour-variable fish anyone keeps -
			# a real colony is orange next to black next to drab olive next
			# to snakeskin, all at once. mixed_morphs + the "guppy" palette
			# rolls a fresh colour per individual instead of rendering
			# thirty identical charcoal fish. It is colour-only: the body
			# plan, fan tail and finnage below are left alone (see
			# FishMorphs.restyles_body).
			"mixed_morphs": true,
			"morph_palette": "guppy",
			# Kept as the fallback for anything that skips the morph roll.
			"base_color": Color8(118, 112, 58),
			"accent_color": Color8(46, 34, 24),
			"tail_color": Color8(228, 58, 32),
			"marking_color": Color8(210, 150, 40),
			"dimorphic": true,                   # males flashy, females silver
			"adult_voxel_scale": 0.11,
			"size_potential": 1.10,
			"jaw_claw_size": 0.08,
			"max_age_s": 180.0,
			"max_speed": 1.5,
			"schooling_strength": 0.7,
			"separation_radius": 0.4,
			"herbivory": 0.6,
			"fecundity": 1.8,
			"clutch_size": 4,
			"preferred_y": 3.6,
			"body_elongation": 0.95,
			"body_depth_factor": 1.0,
			"body_shape": "fusiform",
			"fin_length_factor": 1.75,           # fancy fan tail
			"tail_fork_depth": 0.3,
			"pattern_type": 6,
			"finnage": 1.55,                     # fancy-male flowing fan tail
			"swim_pattern": "shoal",
			"tail_shape": 1,                     # fan - signature guppy
			"eye_size_factor": 1.05,
			"ventral_profile": 1.1,
			# Livebearer: real guppies are viviparous. Females carry fry
			# internally; sim_driver._lay_eggs branches on this flag to
			# spawn free-swimming fry directly instead of plant-laid eggs.
			"is_livebearer": true,
			# Females: olive-silver, near-clear tail, dark gravid spot - not
			# the generic grey, which read as a different, duller species.
			"female_color": Color8(150, 146, 116),
			"female_tail_color": Color8(198, 192, 162),
			"gravid_spot": true,
		},
	},
	"endler": {
		"label": "Endler's livebearer",
		"description": "Tiny, hot-coloured guppy cousin. Males flash orange, jet black and neon green; females stay plain olive-silver.",
		"genome": {
			"species": "endler",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Colour-only morph roll (FishMorphs.ENDLER), like the guppy:
			# the body plan below is kept for every individual.
			"mixed_morphs": true,
			"morph_palette": "endler",
			"base_color": Color8(255, 118, 36),
			"accent_color": Color8(16, 16, 18),
			"marking_color": Color8(28, 196, 84),
			"tail_color": Color8(255, 150, 50),
			"dimorphic": true,
			"is_livebearer": true,
			"female_color": Color8(148, 142, 112),
			"female_tail_color": Color8(192, 188, 160),
			"gravid_spot": true,
			"metallic_scales": true,             # the metallic sheen males carry
			"adult_voxel_scale": 0.085,          # smaller than a guppy
			"size_potential": 0.9,
			"jaw_claw_size": 0.06,
			"max_age_s": 170.0,
			"max_speed": 1.7,
			"schooling_strength": 0.8,
			"separation_radius": 0.35,
			"herbivory": 0.6,
			"fecundity": 1.9,
			"clutch_size": 3,
			"preferred_y": 4.4,
			"body_elongation": 0.92,
			"body_depth_factor": 0.95,
			"body_shape": "fusiform",
			"fin_length_factor": 1.05,           # short tail, unlike a fancy guppy
			"pattern_type": 7,                   # blotches in the accent colour
			"pattern_type_b": 2,
			"pattern_blend": 0.5,
			"swim_pattern": "shoal",
			"tail_shape": 2,                     # upper/lower rays: the sword
			"eye_size_factor": 1.1,
		},
	},
	"rummy_nose": {
		"label": "Rummy-nose tetra",
		"description": "Tightest schooler in the hobby. Silver body, blood-red head, black-and-white striped tail.",
		"genome": {
			"species": "rummy_nose",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			"base_color": Color8(214, 220, 214),
			"accent_color": Color8(188, 196, 190),
			"head_color": Color8(210, 28, 36),
			"tail_color": Color8(244, 246, 240),
			"marking_color": Color8(12, 12, 16),
			"caudal_stripes": true,
			"metallic_scales": true,
			"adult_voxel_scale": 0.15,
			"size_potential": 0.95,
			"jaw_claw_size": 0.04,
			"max_age_s": 240.0,
			"max_speed": 1.9,
			"schooling_strength": 1.8,           # the tightest school in the tank
			"separation_radius": 0.42,
			"herbivory": 0.4,
			"fecundity": 0.7,
			"clutch_size": 2,
			"preferred_y": 3.4,
			"body_elongation": 1.15,
			"body_depth_factor": 0.80,
			"swim_pattern": "school",
			"pattern_type": 0,
			"tail_shape": 0,                     # forked
			"eye_size_factor": 1.05,
			"adipose_fin": true,
			"body_shape": "fusiform",
			"motion_gait_bias": 1.05,
		},
	},
	"ember_tetra": {
		"label": "Ember tetra",
		"description": "Tiny glowing coal. Uniform orange-red all over, slightly see-through, in a loose shoal.",
		"genome": {
			"species": "ember_tetra",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Kept on the orange side of scarlet: at ~0.6 of albedo (a flank
			# out of the cone) 255,96,38 falls to the palette's red, while
			# this holds the hot orange entry.
			"base_color": Color8(255, 118, 28),
			"accent_color": Color8(255, 168, 52),
			"tail_color": Color8(255, 126, 40),
			"adult_voxel_scale": 0.09,
			"size_potential": 0.85,
			"jaw_claw_size": 0.03,
			"max_age_s": 200.0,
			"max_speed": 1.6,
			"schooling_strength": 1.3,
			"separation_radius": 0.38,
			"herbivory": 0.45,
			"fecundity": 0.9,
			"clutch_size": 2,
			"preferred_y": 3.8,
			"body_elongation": 1.0,
			"body_depth_factor": 0.95,
			"swim_pattern": "shoal",
			"pattern_type": 0,
			"tail_shape": 0,
			"eye_size_factor": 1.1,
			"adipose_fin": true,
			"body_shape": "fusiform",
			"motion_gait_bias": 0.98,
		},
	},
	"pufferfish": {
		"label": "Dwarf pufferfish",
		"description": "Round, slow, solitary. Lemon-yellow with dark spots. Meanders, hunts shrimp.",
		"genome": {
			"species": "pufferfish",
			"locomotion_type": "ostraciiform",  # CREATURE_MOTION #331
			# Bright lemon yellow with strong dark spots - high contrast.
			"base_color": Color8(255, 220, 60),
			"accent_color": Color8(50, 40, 25),
			"adult_voxel_scale": 0.22,
			"size_potential": 1.50,
			"jaw_claw_size": 0.72,
			"max_age_s": 360.0,
			"max_speed": 0.7,
			"schooling_strength": 0.0,
			"separation_radius": 1.3,
			"herbivory": 0.0,
			"fecundity": 0.15,
			"clutch_size": 1,
			"preferred_y": 3.0,
			"body_elongation": 0.65,
			"body_depth_factor": 1.55,
			"head_proportion": 1.25,
			"fin_length_factor": 0.55,
			"dorsal_height_factor": 0.6,
			"tail_fork_depth": 0.4,
			"pattern_type": 9,
			"color_dot_count": 4,
			"swim_pattern": "meander",
			# Puffer signature: HUGE bug eyes, round belly, square stubby tail,
			# no barbels, slight downward mouth (they sucker-mouth onto snails).
			"eye_size_factor": 1.55,
			"ventral_profile": 1.45,            # super round belly
			"back_arch": 1.05,
			"tail_shape": 3,                    # square paddle
			"snail_predator": true,             # puffer #1 snail killer
			# Globiform body - the puffer needs to read as a near-sphere,
			# not a stretched body with a bulgy belly. The body_shape
			# branch in fish.gd adds wraparound voxels (front + rear caps
			# and lateral cheeks) that close out the silhouette.
			"body_shape": "globiform",
			# Dwarf puffers are fiercely territorial in real life — they
			# claim a corner and chase out anything that tries to share it.
			"is_territorial": true,
		},
	},
	"danio": {
		"label": "Zebra danio",
		"description": "Fast top schooler. Iridescent silver with electric-blue stripes. Restless.",
		"genome": {
			"species": "danio",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Iridescent silver-cyan with electric blue lateral stripe.
			"base_color": Color8(232, 186, 48),
			"accent_color": Color8(16, 64, 210),
			"tail_color": Color8(228, 176, 42),
			"marking_color": Color8(12, 52, 180),
			"adult_voxel_scale": 0.15,
			"size_potential": 0.95,
			"jaw_claw_size": 0.04,
			"max_age_s": 200.0,
			"max_speed": 2.4,
			"schooling_strength": 1.8,
			"separation_radius": 0.45,
			"herbivory": 0.5,
			"fecundity": 1.0,
			"clutch_size": 3,
			"preferred_y": 4.6,
			"body_elongation": 1.30,
			"body_depth_factor": 0.75,
			"body_shape": "fusiform",
			"dorsal_height_factor": 0.85,         # low sleek dorsal — danio not killifish
			"pattern_type": 1,
			"metallic_scales": true,
			"swim_pattern": "school",
			"tail_shape": 0,                    # forked
			"eye_size_factor": 1.0,
		},
	},
	"corydoras": {
		"label": "Corydoras (armored cat)",
		"description": "Peppered bronze armor. Tight bottom group, shuffles between plants.",
		"genome": {
			"species": "corydoras",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Bronze cory with high-contrast dark peppering.
			"base_color": Color8(122, 136, 74),
			"accent_color": Color8(214, 206, 176),
			"adult_voxel_scale": 0.18,
			"size_potential": 1.05,
			"jaw_claw_size": 0.36,
			"max_age_s": 360.0,
			"max_speed": 0.9,
			"schooling_strength": 1.0,
			"separation_radius": 0.5,
			"herbivory": 0.95,
			"fecundity": 0.4,
			"clutch_size": 3,
			"preferred_y": 2.0,
			"body_elongation": 1.10,
			"body_depth_factor": 1.10,
			"body_width_factor": 1.12,
			"body_shape": "depressed",            # flat armored belly reads at a glance
			"head_proportion": 1.20,
			"pattern_type": 2,
			"color_dot_count": 3,
			"swim_pattern": "shuffle",
			# Cory signature: barbels under the mouth, armor plating, flat
			# bottom, small beady eyes, downturned sifter mouth, square tail.
			"has_barbels": true,
			"armor_plates": true,
			"mouth_orientation": 1,
			"eye_size_factor": 0.75,
			"ventral_profile": 0.70,            # flat
			"back_arch": 1.0,
			"tail_shape": 3,                    # square paddle
			"algae_grazer": true,               # corydoras graze algae + biofilm
			"guards_clutch": true,
		},
	},
	"angelfish": {
		"label": "Angelfish",
		"description": "Tall slow centerpiece. Pearl white with jet-black bars. Hovers in pairs.",
		"genome": {
			"species": "angelfish",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			# Pure pearl white with jet black bars - real angelfish striking look.
			"base_color": Color8(250, 250, 252),
			"accent_color": Color8(15, 15, 25),
			"adult_voxel_scale": 0.26,
			"size_potential": 1.20,
			"jaw_claw_size": 0.18,
			"max_age_s": 480.0,
			"max_speed": 0.9,
			"schooling_strength": 0.3,
			"separation_radius": 1.1,
			"herbivory": 0.4,
			"fecundity": 0.3,
			"clutch_size": 2,
			"preferred_y": 3.6,
			"body_elongation": 0.85,
			"body_depth_factor": 1.75,
			"fin_length_factor": 1.65,
			"dorsal_height_factor": 1.7,
			"tail_fork_depth": 0.9,
			"pattern_type": 3,
			"pattern_coverage": 0.42,
			"pattern_density": 0.35,
			"bar_edged": true,                  # crisp jet-black vertical bars
			"swim_pattern": "hover",
			# Angelfish signature: tall arched body, lyre tail, mid-sized eyes.
			"tail_shape": 2,                    # lyre
			"eye_size_factor": 1.0,
			"back_arch": 1.45,                  # tall arched silhouette
			"ventral_profile": 1.15,
			# Angelfish-defining silhouette traits:
			#  - compressed body: tall thin disc, the unmistakable
			#    angelfish profile (extra voxels above + below midline).
			#  - matching trailing anal fin: equal length to the dorsal so
			#    the fish reads symmetrical top-to-bottom, with two long
			#    sweeping fins front-to-back like a diamond.
			#  - pointed snout: cichlid wedge face, not a blunt round
			#    cory-style head.
			"body_shape": "compressed",
			"anal_fin_length_factor": 1.7,
			"snout_pointed": true,
			"guards_clutch": true,
			# Angelfish are cichlids — territorial pair-bonders that
			# defend a small zone around their spawning site. With
			# mouthbrooding active too, breeding pairs visibly carry fry
			# in the throat before release.
			"is_territorial": true,
			"is_mouthbrooder": true,
		},
	},
	"harlequin_rasbora": {
		"label": "Harlequin rasbora",
		"description": "Tight copper-orange shoal with the signature jet-black 'pork-chop' wedge over the rear flank. Peaceful mid-water schoolers.",
		"genome": {
			"species": "harlequin_rasbora",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Warm copper-orange body with a deep black rear wedge.
			"base_color": Color8(214, 118, 96),
			"accent_color": Color8(228, 146, 110),
			"marking_color": Color8(14, 12, 16),
			"adult_voxel_scale": 0.13,
			"size_potential": 0.85,
			"jaw_claw_size": 0.03,
			"max_age_s": 230.0,
			"max_speed": 1.7,
			"schooling_strength": 1.5,
			"separation_radius": 0.5,
			"herbivory": 0.45,
			"fecundity": 0.9,
			"clutch_size": 2,
			"preferred_y": 4.0,
			"body_elongation": 0.95,
			"body_depth_factor": 1.05,           # slightly deep rasbora body
			"pattern_type": 5,                   # rear-flank black wedge
			"swim_pattern": "shoal",
			"tail_shape": 0,                     # forked
			"eye_size_factor": 1.05,
			"body_shape": "fusiform",
			"motion_gait_bias": 0.94,
			"motion_glide_bias": 0.55,
		},
	},
	"otocinclus": {
		"label": "Otocinclus (algae grazer)",
		"description": "Small armored catfish that clings to glass + broad-leaf plants and rasps algae. Schools loosely; ignored by most fish. The dedicated freshwater algae-eater the snails can't quite replace.",
		"genome": {
			"species": "otocinclus",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			# Pale tan-brown with a dark lateral stripe running snout-to-tail.
			"base_color": Color8(102, 118, 58),
			"accent_color": Color8(236, 232, 214),
			"marking_color": Color8(28, 32, 22),
			"eye_spot": true,
			"adult_voxel_scale": 0.12,
			"size_potential": 0.85,
			"jaw_claw_size": 0.04,
			"max_age_s": 280.0,
			"max_speed": 0.85,
			"schooling_strength": 0.85,
			"separation_radius": 0.45,
			# Strong herbivory + the algae_grazer flag drives the existing
			# fish-graze-algae path. Otos make algae a real food source
			# for fish, not just a visual problem for the player.
			"herbivory": 1.0,
			"fecundity": 0.3,
			"clutch_size": 2,
			"preferred_y": 1.4,                  # bottom + glass crawler
			"body_elongation": 1.10,
			"body_depth_factor": 0.85,
			"body_shape": "fusiform",
			"ventral_profile": 0.65,             # flat glass-clinger belly
			"fin_length_factor": 0.85,
			"dorsal_height_factor": 0.7,
			"tail_fork_depth": 0.35,
			"pattern_type": 1,                   # horizontal stripe
			"metallic_scales": true,
			"swim_pattern": "shuffle",           # glass-cling crawl
			"tail_shape": 0,
			"eye_size_factor": 1.05,
			"mouth_orientation": 1,              # downturned (rasping)
			"armor_plates": true,                # scaleless catfish armor
			"algae_grazer": true,
		},
	},
	"bristlenose_pleco": {
		"label": "Bristlenose pleco (wood rasper)",
		"description": "Stout armored catfish that rasps driftwood for fiber + algae. The big chunky bottom dweller that finally makes driftwood ecologically meaningful. One per tank — they're territorial about their log.",
		"genome": {
			"species": "bristlenose_pleco",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Dark mottled brown body with paler belly + bristly snout.
			"base_color": Color8(78, 62, 48),
			"accent_color": Color8(206, 186, 148),
			"marking_color": Color8(45, 35, 28),
			"adult_voxel_scale": 0.20,
			"size_potential": 1.30,
			"jaw_claw_size": 0.10,
			"max_age_s": 540.0,
			"max_speed": 0.55,
			"schooling_strength": 0.0,
			"separation_radius": 1.4,
			"herbivory": 0.9,
			"fecundity": 0.15,
			"clutch_size": 2,
			"preferred_y": 1.0,                  # hugs the bottom + wood
			"body_elongation": 1.25,
			"body_depth_factor": 1.10,
			"body_width_factor": 1.35,
			"body_shape": "depressed",            # wide flat pleco on wood
			"dorsal_length_factor": 1.55,       # long-based dorsal spine
			"head_proportion": 1.30,
			"fin_length_factor": 1.10,
			"dorsal_height_factor": 1.45,
			"tail_fork_depth": 0.30,
			"pattern_type": 2,                   # mottled spots
			"color_dot_count": 5,
			"swim_pattern": "shuffle",
			"tail_shape": 3,                     # square paddle
			"eye_size_factor": 0.85,
			"mouth_orientation": 1,              # underslung rasping mouth
			"has_barbels": true,                 # bristle snout proxy
			"armor_plates": true,
			"algae_grazer": true,
			"is_territorial": true,              # owns the driftwood log
			# Wood-grazing mark — fish.gd reads this to bias scavenge
			# behavior toward driftwood voxels. With wood_grazer=true,
			# the bristlenose visibly hangs on the wood rasping at
			# biofilm instead of cruising the substrate.
			"wood_grazer": true,
		},
	},
	"dwarf_gourami": {
		"label": "Dwarf gourami",
		"description": "Deep-bodied labyrinth centerpiece. Flame-red flanks washed with iridescent turquoise, long pelvic feelers, and habitual surface air-gulping.",
		"genome": {
			"species": "dwarf_gourami",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			# Flame red base with a turquoise two-tone wash and red finnage.
			"base_color": Color8(198, 36, 42),
			"marking_color": Color8(28, 150, 255),
			"accent_color": Color8(24, 120, 230),
			"tail_color": Color8(210, 48, 56),
			"head_color": Color8(36, 132, 220),
			"adult_voxel_scale": 0.23,
			"size_potential": 1.25,
			"jaw_claw_size": 0.10,
			"max_age_s": 400.0,
			"max_speed": 0.95,
			"schooling_strength": 0.2,
			"separation_radius": 1.0,
			"herbivory": 0.5,
			"fecundity": 0.3,
			"clutch_size": 2,
			"preferred_y": 4.4,                  # upper-mid; visits the surface
			"body_elongation": 0.8,
			"body_depth_factor": 1.6,            # deep, laterally compressed
			"fin_length_factor": 1.15,
			"dorsal_height_factor": 1.3,
			"tail_fork_depth": 0.4,
			"pattern_type": 12,                  # diagonal bars
			"pattern_type_b": 3,
			"pattern_blend": 0.45,
			"swim_pattern": "cruise",
			"tail_shape": 1,                     # fan
			"eye_size_factor": 1.1,
			"back_arch": 1.3,                    # arched anabantid profile
			"ventral_profile": 1.1,
			"anal_fin_length_factor": 1.3,       # long anabantid anal fin
			# Anabantid signatures: thread-like pelvic feelers + labyrinth
			# organ for atmospheric surface breathing.
			"ventral_feelers": true,
			"labyrinth_breather": true,
			"body_shape": "compressed",
			"guards_clutch": true,
			# Dwarf gourami defend a territory around their bubble nest;
			# alpha males chase rivals out of home_radius. Mouthbrooding
			# is a creative liberty (real dwarf gourami are bubble-nest
			# builders) — the visible throat-bulge cue reads as parental
			# care, which is the gameplay we want.
			"is_territorial": true,
			"is_mouthbrooder": true,
		},
	},
	"reef_fish": {
		"label": "Mixed reef school",
		"description": "Single 'species' built to look like a mixed reef community - clownfish, tangs, chromis, anthias. Every individual rolls a unique morph at spawn.",
		"genome": {
			"species": "reef_fish",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Bright tropical baseline. The mixed_morphs path in fish.gd
			# init_genome OVERWRITES base_color / accent_color / pattern /
			# shape per individual so this baseline is rarely seen
			# unchanged. Strong saturation so even the random jitters
			# stay vivid.
			"base_color": Color8(245, 165, 40),       # Clownfish orange default
			"accent_color": Color8(255, 255, 255),    # crisp white bars
			"adult_voxel_scale": 0.16,
			"size_potential": 1.15,
			"jaw_claw_size": 0.20,
			"max_age_s": 260.0,
			"max_speed": 1.6,
			"schooling_strength": 0.6,                # loose - reef fish don't tight-school
			"separation_radius": 0.7,
			"herbivory": 0.5,                          # mixed reef diet
			"fecundity": 0.6,
			"clutch_size": 2,
			"preferred_y": 3.6,
			"body_elongation": 0.95,
			"body_depth_factor": 1.10,
			"fin_length_factor": 1.0,
			"swim_pattern": "shoal",
			"tail_shape": 1,
			"eye_size_factor": 1.1,
			# Mixed-morph spawn flag: each individual gets random tropical
			# colors, body_shape, pattern, tail_shape so the school reads
			# as multiple "species". See fish.gd init_genome handling.
			"mixed_morphs": true,
		},
	},
	"hillstream_loach": {
		"label": "Hillstream loach",
		"description": "Flattened torrent-dweller that clings to rock with a broad sucker belly and rasps algae film. Mottled tan over a pale underside; wide ray-like pectoral shelves.",
		"genome": {
			"species": "hillstream_loach",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			"base_color": Color8(18, 16, 14),
			"accent_color": Color8(220, 168, 36),
			"marking_color": Color8(232, 186, 64),
			"adult_voxel_scale": 0.17,
			"size_potential": 0.9,
			"max_age_s": 320.0,
			"max_speed": 1.1,
			"schooling_strength": 0.2,
			"separation_radius": 0.6,
			"herbivory": 1.0,
			"fecundity": 0.4,
			"clutch_size": 2,
			"preferred_y": 2.1,                  # hugs substrate / hardscape
			"body_elongation": 1.15,
			"body_depth_factor": 0.6,            # very flat
			"body_width_factor": 1.55,           # very wide (ray-like wings)
			"head_proportion": 1.05,
			"pattern_type": 6,                   # gold net on black
			"swim_pattern": "shuffle",
			"tail_shape": 3,                     # square paddle
			"eye_size_factor": 0.7,
			"ventral_profile": 0.7,
			"mouth_orientation": 1,              # downturned grazing mouth
			"body_shape": "depressed",
			"ventral_sucker": true,
			"algae_grazer": true,
			"wood_grazer": true,
		},
	},
	"freshwater_gar": {
		"label": "Freshwater gar",
		"description": "Long-bodied ambush predator with a needle snout. Hangs near the surface, then lunges. Olive-bronze flanks over a pale belly.",
		"genome": {
			"species": "freshwater_gar",
			"locomotion_type": "thunniform",  # CREATURE_MOTION #331
			"base_color": Color8(96, 112, 64),
			"accent_color": Color8(36, 42, 24),
			"marking_color": Color8(28, 32, 18),
			"pattern_type_b": 2,
			"pattern_blend": 0.62,
			"adult_voxel_scale": 0.2,
			"size_potential": 1.8,
			"jaw_claw_size": 0.55,
			"max_age_s": 420.0,
			"max_speed": 1.5,
			"schooling_strength": 0.0,
			"separation_radius": 1.1,
			"herbivory": 0.0,
			"fecundity": 0.3,
			"clutch_size": 2,
			"preferred_y": 4.6,                  # near the surface
			"body_elongation": 1.5,              # very long
			"body_depth_factor": 0.8,
			"body_width_factor": 0.85,
			"head_proportion": 1.1,
			"snout_length_factor": 2.2,          # signature needle beak
			"pattern_type": 1,
			"swim_pattern": "cruise",
			"tail_shape": 0,                     # forked
			"eye_size_factor": 1.0,
			"snout_pointed": true,
			"shrimp_predator": true,
			"body_shape": "sagittiform",
		},
	},
	"goby": {
		"label": "Bumblebee goby",
		"description": "Tiny bottom-percher with two distinct dorsal fins and a fused pelvic sucker it rests on leaves and rock with. Bold dark bands on gold.",
		"genome": {
			"species": "goby",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			"base_color": Color8(240, 186, 36),
			"accent_color": Color8(16, 14, 18),
			"marking_color": Color8(12, 10, 14),
			"head_proportion": 1.42,
			"dorsal_height_factor": 1.2,
			"adult_voxel_scale": 0.13,
			"size_potential": 0.7,
			"max_age_s": 280.0,
			"max_speed": 1.0,
			"schooling_strength": 0.2,
			"separation_radius": 0.6,
			"herbivory": 0.2,
			"fecundity": 0.5,
			"clutch_size": 3,
			"preferred_y": 2.2,                  # benthic perch
			"body_elongation": 1.2,
			"body_depth_factor": 0.85,
			"body_width_factor": 1.05,
			"pattern_type": 3,                   # vertical bars
			"bar_edged": true,
			"swim_pattern": "dart",
			"tail_shape": 1,                     # fan
			"eye_size_factor": 1.25,
			"second_dorsal": true,
			"ventral_sucker": true,
			"body_shape": "fusiform",
		},
	},
	"severum": {
		"label": "Severum cichlid",
		"description": "Deep disc-bodied cichlid. Dominant males swell a pronounced forehead hump. Gold-green flanks broken by speckled rows; guards its fry.",
		"genome": {
			"species": "severum",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			"base_color": Color8(168, 176, 72),
			"accent_color": Color8(48, 64, 32),
			"marking_color": Color8(210, 84, 36),
			"head_color": Color8(214, 78, 32),
			"adult_voxel_scale": 0.26,
			"size_potential": 1.9,
			"jaw_claw_size": 0.2,
			"max_age_s": 460.0,
			"max_speed": 1.1,
			"schooling_strength": 0.1,
			"separation_radius": 1.2,
			"herbivory": 0.5,
			"fecundity": 0.4,
			"clutch_size": 3,
			"preferred_y": 3.4,
			"body_elongation": 0.8,
			"body_depth_factor": 1.55,           # deep disc
			"body_width_factor": 0.85,
			"head_proportion": 1.15,
			"nuchal_hump": 0.8,                  # dominant-male forehead boss
			"pattern_type": 3,
			"pattern_intensity": 0.32,
			"pattern_type_b": 2,
			"pattern_blend": 0.28,
			"swim_pattern": "hover",
			"tail_shape": 1,                     # fan
			"eye_size_factor": 1.0,
			"back_arch": 1.3,
			"snout_pointed": true,
			"body_shape": "compressed",
			"is_territorial": true,
			"guards_clutch": true,
		},
	},
}


static var SPECIES_LIBRARY: Dictionary = {}

# VISUAL_TRUTH_500 #382 — default-camera readable silhouette for the tiniest fish.
const SILHOUETTE_READABLE_ADULT_VOXEL_FLOOR: float = 0.055
const _SILHOUETTE_WORST_FIVE_BUMP: float = 1.12


const _SpeciesShelf := preload("res://scripts/species_shelf.gd")


static func _static_init() -> void:
	SPECIES_LIBRARY = _SPECIES_LIBRARY_CORE.duplicate(true)
	var extra: Dictionary = _SpeciesShelf.entries()
	for key in extra.keys():
		SPECIES_LIBRARY[key] = extra[key]
	_visual_truth_382_bump_worst_five_scales()


static func _visual_truth_382_bump_worst_five_scales() -> void:
	var ranked: Array = []
	for key: Variant in SPECIES_LIBRARY.keys():
		var species_key: String = String(key)
		var entry: Dictionary = SPECIES_LIBRARY[species_key]
		var genome: Dictionary = entry.get("genome", {})
		if not genome.has("adult_voxel_scale"):
			continue
		ranked.append({
			"key": species_key,
			"scale": float(genome["adult_voxel_scale"]),
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var scale_a: float = float(a["scale"])
		var scale_b: float = float(b["scale"])
		if scale_a != scale_b:
			return scale_a < scale_b
		return String(a["key"]) < String(b["key"]))
	var limit: int = mini(5, ranked.size())
	for i in limit:
		var row: Dictionary = ranked[i]
		var bump_key: String = String(row["key"])
		var g: Dictionary = SPECIES_LIBRARY[bump_key]["genome"]
		var before: float = float(g["adult_voxel_scale"])
		var after: float = maxf(
			SILHOUETTE_READABLE_ADULT_VOXEL_FLOOR,
			snappedf(before * _SILHOUETTE_WORST_FIVE_BUMP, 0.001))
		g["adult_voxel_scale"] = after


# Heritable traits that define a species' instant-read silhouette (#47 / #83).
# Used by smoke_silhouettes.gd to verify every library entry has a unique
# fingerprint and by morph_label() drift detection in fish.gd.
const SILHOUETTE_IDENTITY_KEYS: Array[String] = [
	"body_shape", "tail_shape", "pattern_type", "adipose_fin", "has_barbels",
	"armor_plates", "ventral_sucker", "second_dorsal", "ventral_feelers",
	"body_elongation", "body_depth_factor", "body_width_factor",
	"snout_length_factor", "dorsal_length_factor", "dorsal_height_factor",
	"finnage", "anal_fin_length_factor", "mixed_morphs", "mouth_orientation",
	"swim_pattern", "metallic_scales", "nuchal_hump", "wood_grazer",
	"snout_pointed", "dimorphic",
]


static func species_silhouette_fingerprint(species_key: String) -> String:
	var entry: Dictionary = SPECIES_LIBRARY.get(species_key, {})
	var g: Dictionary = entry.get("genome", {})
	var parts: PackedStringArray = []
	for k: String in SILHOUETTE_IDENTITY_KEYS:
		if g.has(k):
			parts.append("%s=%s" % [k, str(g[k])])
	return "|".join(parts)


func species_label(key: String) -> String:
	var entry: Dictionary = SPECIES_LIBRARY.get(key, {})
	return entry.get("label", key)


# Each preset's "stocking" dict maps species_name -> count. "shrimp" is
# handled by world's _spawn_initial_shrimp() separately. New species can
# be added without changing world.gd - just append them to a stocking
# dict here.
# Lighting presets — applied by Light panel. Each entry sets a subset of
# the lighting vars. Keys omitted in a preset stay at the user's current
# value, so a preset is a "delta" not a full reset. "custom" is the empty
# default for "user is on their own".
const LIGHTING_PRESETS: Dictionary = {
	"sunny": {
		"label": "Window daylight",
		"global_intensity": 0.58, "global_warmth": 0.52,
		"tank_fixture_intensity": 0.36,
		"tank_fixture_color": Color(0.98, 0.96, 0.90),
		"tank_lights_on": false,
		"light_caustics": true,
		"sunset_drama": 0.62,
		"pp_vignette_strength": 0.20, "pp_bloom_strength": 0.62,
	},
	"cozy_shop": {
		"label": "Warm desk lamp",
		"global_intensity": 0.48, "global_warmth": 0.72,
		"tank_fixture_intensity": 0.56,
		"tank_fixture_color": Color(1.0, 0.90, 0.78),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.72,
		"pp_vignette_strength": 0.26, "pp_bloom_strength": 0.66,
	},
	"shop_display": {
		"label": "Shop display",
		"global_intensity": 0.44, "global_warmth": 0.48,
		"tank_fixture_intensity": 0.58,
		"tank_fixture_color": Color(0.94, 0.96, 1.0),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.58,
		"pp_vignette_strength": 0.22, "pp_bloom_strength": 0.64,
	},
	"moonlit": {
		"label": "Moonlit room",
		"global_intensity": 0.34, "global_warmth": 0.28,
		"tank_fixture_intensity": 0.30,
		"tank_fixture_color": Color(0.84, 0.88, 0.94),
		"tank_lights_on": false,
		"moonlight_enabled": true, "moonlight_intensity": 0.42,
		"moonlight_color": Color(0.62, 0.72, 0.88),
		"sunset_drama": 0.82,
		"pp_vignette_strength": 0.28, "pp_bloom_strength": 0.58,
		"pp_bloom_threshold": 0.72,
	},
	"sunset": {
		"label": "Golden hour",
		"global_intensity": 0.54, "global_warmth": 0.76,
		"tank_fixture_intensity": 0.38,
		"tank_fixture_color": Color(1.0, 0.84, 0.70),
		"tank_lights_on": false,
		"sunset_drama": 0.88,
		"pp_vignette_strength": 0.32, "pp_bloom_strength": 0.72,
	},
	"storm": {
		"label": "Overcast day",
		"global_intensity": 0.42, "global_warmth": 0.46,
		"tank_fixture_intensity": 0.40,
		"tank_fixture_color": Color(0.92, 0.94, 0.98),
		"tank_lights_on": false,
		"light_caustics": false,
		"sunset_drama": 0.50,
		"pp_vignette_strength": 0.24, "dither_strength": 0.72,
		"pp_bloom_strength": 0.58,
	},
	"reef": {
		"label": "Reef LEDs",
		"global_intensity": 0.54, "global_warmth": 0.44,
		"tank_fixture_intensity": 0.66,
		"tank_fixture_color": Color(0.78, 0.88, 1.0),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.52,
		"pp_bloom_threshold": 0.68, "pp_bloom_strength": 0.70,
	},
	"planted": {
		"label": "Planted tank",
		"global_intensity": 0.56, "global_warmth": 0.58,
		"tank_fixture_intensity": 0.60,
		"tank_fixture_color": Color(0.94, 0.98, 0.90),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.68,
		"pp_bloom_strength": 0.66,
	},
	"dim_warm": {
		"label": "Dim warm lamp",
		"global_intensity": 0.38, "global_warmth": 0.76,
		"tank_fixture_intensity": 0.48,
		"tank_fixture_color": Color(1.0, 0.86, 0.72),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.55,
		"pp_vignette_strength": 0.26, "pp_bloom_strength": 0.60,
	},
	# ---- Spot rig looks (scripts/lighting_rig.gd) ----
	# One lamp, a hard cone, and a room that goes black around it. These are
	# the presets the aimable-spot work exists for: everything above can only
	# change the light's colour and brightness, these change its SHAPE.
	"clip_spot_night": {
		"fixture_follow_day_cycle": false,
		"label": "Clip spot (dark room)",
		# The room is essentially off. What little global light remains is
		# window spill, and room_darkness crushes the rest to nothing.
		"global_intensity": 0.06, "global_warmth": 0.94,
		"room_darkness": 0.97,
		"ambient_floor": 0.0,
		# A single hot, very warm LED head - the bulb itself blows out.
		"tank_fixture_intensity": 1.15,
		"tank_fixture_color": Color(1.0, 0.84, 0.42),
		"tank_lights_on": true,
		"light_fixture": "gooseneck",
		"light_caustics": true,
		"light_volumetric": true,
		# Clamped over one corner and raking down and across, so the far
		# side of the tank falls out of the cone entirely.
		"spot_angle_deg": 30.0,
		"spot_attenuation": 2.6,
		"spot_offset_x": 0.55,
		"spot_offset_z": -0.15,
		# Aimed, not rotated: the lamp is clamped over the back-right corner
		# and pointed at a spot just left of centre on the substrate, so the
		# cone rakes down ACROSS the tank. Euler offsets could not express
		# this - added to the gooseneck's baked rake they pointed the beam
		# out through the back wall.
		"spot_tilt_deg": 0.0,
		"spot_yaw_deg": 0.0,
		"spot_aim_x": -0.22,
		"spot_aim_z": 0.30,
		# Shadows are what make the unlit half actually dark. Without them a
		# hard cone still lights everything it reaches and the drama is gone.
		"spot_shadows": true,
		"beam_strength": 1.65,
		"sunset_drama": 0.90,
		"pp_vignette_strength": 0.55, "pp_vignette_falloff": 1.9,
		"pp_bloom_threshold": 0.44, "pp_bloom_strength": 0.96,
	},
	"pendant_pool": {
		"label": "Pendant pool (dark room)",
		# Same darkness, different shape: a centred pendant dropping one
		# tight circular pool straight down, no rake. Proves the rig is a
		# system and not one hand-placed light.
		"global_intensity": 0.12, "global_warmth": 0.60,
		"room_darkness": 0.86,
		"ambient_floor": 0.0,
		"tank_fixture_intensity": 0.92,
		"tank_fixture_color": Color(1.0, 0.95, 0.86),
		"tank_lights_on": true,
		"light_fixture": "spotlight",
		"light_caustics": true,
		"light_volumetric": true,
		"spot_angle_deg": 24.0,
		"spot_attenuation": 3.2,
		"spot_offset_x": 0.0,
		"spot_offset_z": 0.0,
		"spot_tilt_deg": 0.0,
		"spot_yaw_deg": 0.0,
		"spot_shadows": true,
		"beam_strength": 1.45,
		"sunset_drama": 0.80,
		"pp_vignette_strength": 0.50, "pp_vignette_falloff": 1.8,
		"pp_bloom_threshold": 0.58, "pp_bloom_strength": 0.82,
	},
	# REAL_TANK_FIDELITY #164 — backlighting as a supported look (Tank B/C).
	"backlit_jungle": {
		"fixture_follow_day_cycle": false,
		"label": "Backlit jungle",
		"global_intensity": 0.32, "global_warmth": 0.82,
		"tank_fixture_intensity": 0.28,
		"tank_fixture_color": Color(1.0, 0.94, 0.82),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.86,
		"pp_vignette_strength": 0.34, "pp_bloom_strength": 0.74,
		"backlight_enabled": true,
		"backlight_intensity": 0.85,
		"backlight_color": Color(1.0, 0.62, 0.28),
	},
	"dawn_mist": {
		"label": "Dawn mist",
		"global_intensity": 0.28, "global_warmth": 0.78,
		"tank_fixture_intensity": 0.22,
		"tank_fixture_color": Color(1.0, 0.78, 0.62),
		"tank_lights_on": true, "light_caustics": true,
		"light_volumetric": true, "beam_strength": 1.55,
		"sunset_drama": 0.95,
		"pp_vignette_strength": 0.30, "pp_bloom_strength": 0.70,
	},
	"noon_spring": {
		"label": "Noon spring",
		"global_intensity": 0.72, "global_warmth": 0.48,
		"tank_fixture_intensity": 0.70,
		"tank_fixture_color": Color(0.98, 0.99, 0.96),
		"tank_lights_on": true, "light_caustics": true,
		"light_volumetric": true, "beam_strength": 0.85,
		"sunset_drama": 0.35,
		"pp_vignette_strength": 0.12, "pp_bloom_strength": 0.58,
	},
	"overcast": {
		"label": "Overcast",
		"global_intensity": 0.46, "global_warmth": 0.42,
		"tank_fixture_intensity": 0.18,
		"tank_fixture_color": Color(0.90, 0.93, 0.96),
		"tank_lights_on": true, "light_caustics": false,
		"light_volumetric": false, "beam_strength": 0.0,
		"sunset_drama": 0.25,
		"pp_vignette_strength": 0.16, "pp_bloom_strength": 0.40,
	},
	"candle": {
		"label": "Candle",
		"global_intensity": 0.08, "global_warmth": 0.88,
		"room_darkness": 0.82,
		"tank_fixture_intensity": 0.0,
		"tank_lights_on": false, "light_caustics": false,
		"light_volumetric": false,
		"accent1_enabled": true, "accent1_intensity": 0.85,
		"accent1_color": Color(1.0, 0.62, 0.28),
		"accent2_enabled": false,
		"sunset_drama": 0.40,
		"pp_vignette_strength": 0.48, "pp_bloom_strength": 0.55,
	},
	"aurora": {
		"label": "Aurora",
		"global_intensity": 0.16, "global_warmth": 0.32,
		"room_darkness": 0.55,
		"tank_fixture_intensity": 0.12,
		"tank_fixture_color": Color(0.70, 0.86, 0.95),
		"tank_lights_on": false, "light_caustics": true,
		"moonlight_enabled": true, "moonlight_intensity": 0.35,
		"accent1_enabled": true, "accent1_intensity": 0.7,
		"accent1_color": Color(0.45, 0.95, 0.62),
		"accent2_enabled": true, "accent2_intensity": 0.7,
		"accent2_color": Color(0.62, 0.38, 0.95),
		"sunset_drama": 0.70,
		"pp_vignette_strength": 0.34, "pp_bloom_strength": 0.72,
	},
	"deep_blue": {
		"label": "Deep blue",
		"global_intensity": 0.22, "global_warmth": 0.18,
		"room_darkness": 0.48,
		"tank_fixture_intensity": 0.85,
		"tank_fixture_color": Color(0.35, 0.55, 1.0),
		"tank_lights_on": true, "light_caustics": true,
		"light_volumetric": true, "beam_strength": 1.2,
		"sunset_drama": 0.30,
		"pp_vignette_strength": 0.36, "pp_bloom_strength": 0.66,
	},
	"gallery": {
		"label": "Gallery",
		"global_intensity": 0.62, "global_warmth": 0.50,
		"room_darkness": 0.72,
		"tank_fixture_intensity": 0.78,
		"tank_fixture_color": Color(0.96, 0.96, 0.98),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.20,
		"pp_vignette_strength": 0.62, "pp_bloom_strength": 0.48,
	},
	"greenhouse": {
		"label": "Greenhouse",
		"global_intensity": 0.78, "global_warmth": 0.66,
		"tank_fixture_intensity": 0.42,
		"tank_fixture_color": Color(1.0, 0.96, 0.84),
		"tank_lights_on": true, "light_caustics": true,
		"light_volumetric": false,
		"sunset_drama": 0.55,
		"pp_vignette_strength": 0.14, "pp_bloom_strength": 0.60,
	},
	"streetlight": {
		"label": "Streetlight",
		"global_intensity": 0.18, "global_warmth": 0.94,
		"room_darkness": 0.35,
		"tank_fixture_intensity": 0.0,
		"tank_fixture_color": Color(1.0, 0.62, 0.22),
		"tank_lights_on": false, "light_caustics": false,
		"moonlight_enabled": true, "moonlight_intensity": 0.15,
		"moonlight_color": Color(1.0, 0.62, 0.28),
		"sunset_drama": 0.50,
		"pp_vignette_strength": 0.40, "pp_bloom_strength": 0.52,
	},
}


# Keys a lighting preset may set that must be RESET when a preset that does
# not mention them is applied. Without this, switching from a spot-rig look
# back to "Window daylight" leaves room_darkness at 0.92 and the shaped cone
# still in place, so the daylight preset renders as a dark room - the preset
# list stops being a set of looks and becomes order-dependent.
const LIGHTING_RIG_DEFAULTS: Dictionary = {
	"fixture_follow_day_cycle": true,
	"light_fixture": "bar",
	"light_height": 1.4,
	"light_size": 0.75,
	"room_darkness": 0.0,
	"spot_angle_deg": -1.0,
	"spot_attenuation": -1.0,
	"spot_offset_x": 0.0,
	"spot_offset_z": 0.0,
	"spot_tilt_deg": 0.0,
	"spot_yaw_deg": 0.0,
	"spot_aim_x": -999.0,
	"spot_aim_z": -999.0,
	"spot_shadows": false,
	"beam_strength": 1.0,
	"light_volumetric": true,
	"light_caustics": true,
	"accent1_enabled": false,
	"accent2_enabled": false,
	"moonlight_intensity": 0.4,
	"moonlight_color": Color(0.55, 0.70, 1.0),
	"backlight_enabled": false,
	"backlight_intensity": 0.0,
	# NB moonlight_enabled is deliberately absent: its declared default is
	# `true`, so listing it here would either be a no-op or silently turn
	# moonlight off for every preset that never mentioned it.
}


func apply_lighting_preset(slug: String) -> void:
	begin_settings_batch()
	lighting_preset = slug
	if slug == "custom" or not LIGHTING_PRESETS.has(slug):
		end_settings_batch()
		return
	var preset: Dictionary = LIGHTING_PRESETS[slug]
	# Reset first, so a preset is a complete description of a look rather
	# than a diff against whatever was selected before it.
	for key in LIGHTING_RIG_DEFAULTS.keys():
		if not preset.has(key):
			set(key, LIGHTING_RIG_DEFAULTS[key])
	for key in preset.keys():
		if key == "label":
			continue
		set(key, preset[key])
	end_settings_batch()


func suggested_lighting_for_environment(env_slug: String) -> String:
	var prof: Dictionary = ENVIRONMENT_PRESETS.get(env_slug, {})
	return String(prof.get("suggested_lighting", ""))


# One-time pairing for saves that picked a room but never chose a lighting preset.
func _pair_environment_lighting_if_legacy() -> void:
	if lighting_preset != "custom" or environment_preset == "void":
		return
	var looks_legacy: bool = (
		is_equal_approx(pp_vignette_strength, 0.35)
		and is_equal_approx(pp_bloom_strength, 0.85)
		and sunset_drama >= 0.95
	)
	if not looks_legacy:
		return
	var suggested: String = suggested_lighting_for_environment(environment_preset)
	if suggested != "":
		apply_lighting_preset(suggested)


const TANK_PRESETS: Dictionary = {
	"empty": {
		"label": "Empty (build it yourself)",
		"stocking": {},
		"phenotype_spread": 0.0,
		"description": "A bare tank with substrate only - no plants, fauna, or hardscape. Used by the guided walkthrough so you stock everything by hand.",
	},
	"classic_community": {
		"label": "Classic community",
		"stocking": {
			"glassdart": 8, "neon_tetra": 6, "harlequin_rasbora": 6,
			"corydoras": 4, "platy": 4, "black_balloon_molly": 3,
			"otocinclus": 3, "shrimp": 8,
		},
		"phenotype_spread": 0.6,
		# Default Walstad jungle — every plant species at full density.
		"plant_palette": {
			"valli": 1.0, "crypt": 1.0, "red_stem": 1.0,
			"carpet": 1.0, "moss": 1.0, "java_fern": 1.0,
		},
		"hardscape_style": "default",
		# A branch that climbs and forks into the water column, not the flat
		# log arc: a Walstad tank's wood is the thing the fish weave through
		# and the moss and ferns grow on (REAL_TANK top-10 #7).
		"wood_form": "branch",
		"description": "A gentle beginner community: cardinal and neon tetras, harlequin rasboras, corydoras, platies, and a few black balloon mollies. Cherry shrimp clean up. No predators.",
	},
	"community": {
		"label": "Community (balanced)",
		"stocking": {
			"glassdart": 8, "guppy": 6, "platy": 4, "swordtail": 2,
			"corydoras": 4, "shrimp": 8,
		},
		"phenotype_spread": 1.0,
		"description": "Livebearers and a tetra school over a corydoras team. No betta, no puffer.",
	},
	"tetra_school": {
		"label": "Tetra school (peaceful)",
		"stocking": {
			"glassdart": 10, "neon_tetra": 10, "ember_tetra": 8,
			"rummy_nose": 6, "chili_rasbora": 8, "shrimp": 8,
		},
		"phenotype_spread": 0.5,
		"plant_palette": {
			"valli": 0.35, "crypt": 0.65, "red_stem": 1.35,
			"carpet": 0.55, "moss": 0.35, "java_fern": 0.45,
		},
		"plant_layout": {
			"mode": "dutch_rows",
			"extras": {"spirals": 0, "branch_ferns": 2, "hydra": 0, "marimo": 1, "riccia": 1},
		},
		"description": "Pure schoolers (tetras + danios) + dense shrimp colony. No apex.",
	},
	"apex_tank": {
		"label": "Apex predator + prey",
		"stocking": {
			"glassdart": 6, "guppy": 4, "mudsifter": 2,
			"betta": 1, "pufferfish": 1, "shrimp": 20,
		},
		"phenotype_spread": 0.8,
		# Sparse plants on the predator tank — leaves clean sight-lines
		# so the betta vs. puffer territorial chases read against the
		# substrate. Two mossy corners give shrimp + prey schools refuge.
		# Apex Den bloom-risk fix (#63): eco_complete is the richest substrate
		# ("algae risk"), so the sparse planting let nutrients run ahead of
		# uptake. More low-profile carpet + java fern soaks the excess without
		# cluttering the sight-lines the betta/puffer chases need.
		"plant_palette": {
			"valli": 0.3, "crypt": 0.6, "red_stem": 0.2,
			"carpet": 0.8, "moss": 1.2, "java_fern": 1.1,
		},
		"plant_layout": {
			"mode": "corner_refuge",
			"extras": {"spirals": 0, "branch_ferns": 2, "hydra": 0, "marimo": 1, "riccia": 0},
		},
		"hardscape_style": "predator_corners",
		"terrain_relief": [
			# Two opposing corner mounds give each apex a defensible
			# territory; the middle stays open for chases.
			{"x": -0.65, "z": -0.55, "radius": 4, "mode": "raise"},
			{"x":  0.65, "z":  0.55, "radius": 4, "mode": "raise"},
		],
		"description": "Lots of prey + a betta and a puffer claiming opposite corners. Each apex gets a raised territorial mound; the prey schools try to hold the open middle.",
	},
	"diverse": {
		"label": "Diverse founding stock",
		"stocking": {
			"glassdart": 8, "danio": 4, "guppy": 4, "killifish": 4,
			"mudsifter": 3, "corydoras": 3, "betta": 1, "shrimp": 12,
		},
		"phenotype_spread": 2.5,
		"description": "Wide phenotype spread + every species. Evolution diverges fast.",
	},
	"crazy": {
		"label": "Crazy evolution",
		"stocking": {
			"glassdart": 7, "danio": 5, "guppy": 5, "killifish": 4,
			"mudsifter": 4, "corydoras": 4, "angelfish": 2, "pufferfish": 2,
			"betta": 1, "shrimp": 20,
		},
		"phenotype_spread": 5.0,
		"description": "Extreme founder variation: oversized, elongated, and claw-heavy morphs from day one.",
	},
	"single_species": {
		"label": "Single species (clones)",
		"stocking": {"glassdart": 20, "shrimp": 8},
		"phenotype_spread": 0.0,
		"description": "All glassdarts start identical. Drift emerges slowly.",
	},
	"exotic_mix": {
		"label": "Exotic mix (full reef)",
		"stocking": {
			"killifish": 5, "guppy": 6, "danio": 6, "pufferfish": 1,
			"angelfish": 2, "corydoras": 4, "shrimp": 14,
		},
		"phenotype_spread": 1.2,
		"description": "All 6 new species, no glassdart/betta. Angelfish centerpiece + puffer.",
	},
	"showcase": {
		"label": "Showcase tank",
		"stocking": {
			"angelfish": 2, "dwarf_gourami": 2, "killifish": 4,
			"guppy": 6, "corydoras": 4, "otocinclus": 3,
			"bristlenose_pleco": 1, "shrimp": 14,
		},
		"phenotype_spread": 0.8,
		# Every plant type at moderate density so the showcase has the
		# whole catalogue of leaf forms (ribbon, paddle, lance, needle,
		# moss, paddle-epiphyte) visible at once.
		"plant_palette": {
			"valli": 0.85, "crypt": 1.0, "red_stem": 1.1,
			"carpet": 0.9, "moss": 1.3, "java_fern": 1.3,
		},
		"plant_layout": {
			"mode": "ridge_strip",
			"extras": {"spirals": 4, "branch_ferns": 6, "hydra": 2, "marimo": 2, "riccia": 3},
		},
		"hardscape_style": "twin_logs",
		"terrain_relief": [
			# Central planted ridge runs front-to-back, with a small
			# foreground dip where the cory team patrols.
			{"x": 0.0,  "z": 0.0,  "radius": 5, "mode": "raise"},
			{"x": 0.0,  "z": 0.65, "radius": 3, "mode": "dig"},
		],
		"description": "Showcase of every behavior: angelfish + dwarf gourami pairs both incubate fry in their throats (visible bulge), defend territories from same-species rivals, and dance distinct courtship patterns. Killifish dart at the surface, guppies parallel-display, corydoras shuffle the substrate. A planted central ridge + twin driftwood logs frame the action.",
	},
	"custom": {
		"label": "Custom",
		"stocking": {},
		"phenotype_spread": 1.0,
		"description": "Set counts manually below.",
	},
	"reef": {
		"label": "Reef (saltwater)",
		"stocking": {
			# Single species, but mixed_morphs + high phenotype_spread mean
			# every individual reads as a different reef fish (clownfish,
			# tang, chromis, anthias-shaped morphs). Plus the cleaner shrimp
			# every reef keeper adds: the small life that makes a reef read
			# as inhabited rather than a fish display (REAL_TANK top-10 #9).
			"reef_fish": 16,
			"shrimp": 3,
		},
		"phenotype_spread": 3.5,
		"substrate": "ocean_sand",
		"hardscape_style": "live_rock",
		"description": "Coral reef + mixed tropical school. Each fish unique. Plants replaced by corals.",
	},
	# ---- Scenario-specific presets ----
	# Tightly-curated stocking dicts that pair with the new-tank scenario
	# picker. Each is shaped around what THAT scenario wants to show off.
	# Pico reef — a single hosting clownfish plus a couple of tiny reef morphs.
	# The full "reef" preset's 16-fish school suffocated a 4×4×5 pico overnight
	# (dawn O2 crash); a real nano runs a very light bioload. Warmth-driven
	# bleaching stays as the intended tutorial challenge.
	"nano_reef": {
		"label": "Nano reef (pico)",
		"stocking": {
			"reef_fish": 3,
		},
		"phenotype_spread": 2.0,
		"substrate": "ocean_sand",
		"hardscape_style": "live_rock",
		"description": "Pico reef cube — very light bioload; warmth-management bleaching tutorial.",
	},
	"polyp_lab": {
		"label": "Polyp lab (no fish)",
		# Zero fish — the showcase here is the sessile + microfauna layer.
		# Heavy shrimp colony so the scavenger loop reads, but the visual
		# centerpiece is the freshwater hydra polyps (hydra_fresh coral
		# form) that world.gd auto-seeds on eco_complete substrate.
		"stocking": {"shrimp": 24},
		"phenotype_spread": 1.4,
		# Visual signature: a single moss-and-needle-grass tuft in the
		# middle of the sphere, no other plants — keeps the polyps and
		# clams visually dominant but with a green island for life. A
		# small driftwood nub sticks up like a fallen branch.
		# Fishless-tank O2 fix (#64): no aeration means plant photosynthesis is
		# the only thing carrying the shrimp colony through the pre-dawn O2
		# trough, so the moss-and-grass island is denser than purely cosmetic.
		"plant_palette": {
			"carpet": 0.0, "moss": 0.0, "java_fern": 0.0,
			"valli": 0.0, "crypt": 0.0, "red_stem": 0.0,
		},
		"plant_layout": {
			"mode": "central_island",
			"island_radius": 1.35,
			"island_carpet": 5,
			"island_moss": 2,
			"hydra_min_center_dist": 1.55,
			"hydra_edge_bias": 0.62,
			"clam_min_center_dist": 1.35,
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 7, "marimo": 0, "riccia": 0},
		},
		"hardscape_style": "polyp_jar",
		"terrain_relief": [
			# Central low mound where the polyps gather, ringed by a
			# shallow trough so the eye reads it as an "island".
			{"x": 0.0, "z": 0.0, "radius": 3, "mode": "raise"},
			{"x": 0.0, "z": 1.6, "radius": 2, "mode": "dig"},
			{"x": 0.0, "z": -1.6, "radius": 2, "mode": "dig"},
		],
		"description": "Fishless biosphere: dense cherry shrimp colony + freshwater hydra polyps + filter-feeding clams. A single moss-and-grass island in the middle gives shrimp cover; the rest is open substrate.",
	},
	"iwagumi_school": {
		"label": "Iwagumi (single school)",
		# Pure cardinal-tetra school, no apex, sparse cleanup crew.
		"stocking": {"glassdart": 12, "chili_rasbora": 8, "shrimp": 4},
		"phenotype_spread": 0.2,
		# Pure carpet — no stem plants, no rosettes. The negative space
		# carries the composition.
		"plant_palette": {
			"valli": 0.0, "crypt": 0.0, "red_stem": 0.0,
			"carpet": 0.85, "moss": 0.0, "java_fern": 0.0,
		},
		"plant_layout": {
			"mode": "carpet_only",
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 0, "marimo": 0, "riccia": 0},
		},
		"hardscape_style": "iwagumi",
		"terrain_relief": [
			# Two gentle dunes on either side of the central stone
			# arrangement, classic Iwagumi composition.
			{"x": -0.45, "z": 0.0, "radius": 4, "mode": "raise"},
			{"x":  0.55, "z": 0.0, "radius": 5, "mode": "raise"},
		],
		"description": "Zen-garden minimalism: a single tight cardinal tetra school over sand. Just three stones + a clean carpet — no driftwood, no stems. Two gentle dunes rise on either side of the stones.",
	},
	"cichlid_pairs": {
		"label": "Cichlid pairs",
		# Two centerpiece pairs (angelfish + dwarf gourami) on a corydoras
		# bottom team. No schooling fish, no shrimp — territorial drama is
		# the entertainment.
		"stocking": {
			"angelfish": 2, "severum": 1, "ram": 2, "krib": 2, "corydoras": 4,
		},
		"phenotype_spread": 0.6,
		# Sword-like blade plants flanking the rocks, with epiphytic java
		# fern on the boulders. No dense back-wall valli forest — clean
		# sight-lines so you can watch the territorial chases.
		"plant_palette": {
			"valli": 0.45, "crypt": 0.8, "red_stem": 0.5,
			"carpet": 0.4, "moss": 0.6, "java_fern": 1.4,
		},
		"plant_layout": {
			"mode": "plateau_flank",
			"extras": {"spirals": 1, "branch_ferns": 2, "hydra": 0, "marimo": 1, "riccia": 1},
		},
		"hardscape_style": "boulder_field",
		"terrain_relief": [
			# Two raised plateaus (the dominant pair's territories) with
			# a low trough running between them.
			{"x": -0.55, "z": 0.0, "radius": 4, "mode": "raise"},
			{"x":  0.55, "z": 0.0, "radius": 4, "mode": "raise"},
			{"x":  0.0,  "z": 0.0, "radius": 3, "mode": "dig"},
		],
		"description": "Cichlids: an angelfish pair, a severum, rams, and kribs. Corydoras work the lane between two stone plateaus.",
	},
	"blackwater_biotope": {
		"label": "Blackwater biotope",
		# Surface darts + bottom shufflers + small guppy mid-water school.
		# No betta/puffer — biotope is peaceful but ecologically rich.
		"stocking": {
			"killifish": 6, "corydoras": 5, "guppy": 4, "shrimp": 8,
		},
		"phenotype_spread": 1.1,
		# Sparse stems, lots of moss-on-driftwood, ribbon vallisneria
		# only at the back. The wood is the star.
		"plant_palette": {
			"valli": 0.8, "crypt": 0.4, "red_stem": 0.2,
			"carpet": 0.25, "moss": 1.6, "java_fern": 1.2,
		},
		"plant_layout": {
			"mode": "wood_moss",
			"extras": {"spirals": 1, "branch_ferns": 2, "hydra": 0, "marimo": 1, "riccia": 0},
		},
		"hardscape_style": "blackwater_heavy_wood",
		"terrain_relief": [
			# Asymmetric: one side mounded (where the wood pile sits),
			# the other side dug down so leaf litter pools there.
			{"x": -0.45, "z": -0.30, "radius": 4, "mode": "raise"},
			{"x":  0.45, "z":  0.40, "radius": 3, "mode": "dig"},
		],
		"description": "Amazonian biotope: surface-darting killifish, bottom-sifting cory, livebearer guppies. A tangle of driftwood dominates one side, with a leaf-litter hollow on the other. Moss + java fern carpet the wood.",
	},
	"shrimp_sanctuary": {
		"label": "Shrimp sanctuary (nano planted)",
		# Spiderwood is the classic shrimp-tank hardscape - thin limbs give
		# them surface to graze and somewhere to hide.
		"wood_form": "spider",
		"stocking": {"shrimp": 22},
		"phenotype_spread": 1.0,
		"plant_palette": {
			"valli": 0.0, "crypt": 0.55, "red_stem": 0.0,
			"carpet": 1.15, "moss": 1.25, "java_fern": 0.65,
		},
		"plant_layout": {
			"mode": "nano_planted",
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 0, "marimo": 1, "riccia": 2},
		},
		"hardscape_style": "polyp_jar",
		"description": "Nano shrimp tank: dense Monte Carlo-style carpet, bucephalandra-like crypts on stones, Christmas moss on a tiny driftwood branch. No predator fish.",
	},
	# ---- Keeper reference tanks --------------------------------------------
	# The three presets below are modelled on real photographs of the tanks
	# this game is based on, not on aquascaping-magazine ideals. They exist
	# because the competition-scape presets above are all *finished* tanks —
	# swept substrate, no pest snails, no biofilm, no algae. Real tanks that
	# somebody actually lives with look different, and the look is worth
	# being able to reach on purpose. See docs/REAL_TANK_FIDELITY_200.md.
	"snail_bar": {
		"label": "Snail bar (gravel + stone)",
		# Almost no fish on purpose. In the reference photo the snails ARE
		# the livestock — big pond snails grazing the glass, Malaysian
		# trumpets ploughing the gravel, one small fish passing through.
		"stocking": {"guppy": 3, "shrimp": 4},
		"phenotype_spread": 0.7,
		# A gravel tank with an airstone and no CO2 grows very little. What
		# it does grow is a thin film of algae on everything, which is what
		# the snail population is actually eating.
		"plant_palette": {
			"valli": 0.20, "crypt": 0.35, "red_stem": 0.0,
			"carpet": 0.0, "moss": 0.90, "java_fern": 0.60,
		},
		"plant_layout": {
			"mode": "corner_refuge",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 0, "riccia": 0},
		},
		"hardscape_style": "boulder_field",
		"terrain_relief": [
			# The gravel banks up against the stone on the left and thins to
			# almost nothing at the front glass — that visible slope is what
			# makes the layered substrate cross-section readable.
			{"x": -0.60, "z": -0.20, "radius": 5, "mode": "raise"},
			{"x":  0.30, "z":  0.55, "radius": 3, "mode": "dig"},
		],
		"description": "A working snail tank, not a showpiece. Mixed pea gravel banked against one layered ochre stone, a fine-bubble airstone running a visible column, and a big grazing snail population doing the cleanup. Water is slightly hazy. Plants are incidental.",
	},
	"valli_jungle": {
		"label": "Vallisneria jungle (snail bed)",
		# Manzanita fan through the blades reads like the slender reference
		# wood; a low log disappears under the valli.
		"wood_form": "manzanita",
		# Livebearers + fry + a small mid-water school. The fry matter: in
		# the reference photo half the visible fish are juveniles hiding in
		# the blades, which is what makes the jungle read as *lived in*.
		"stocking": {"guppy": 6, "platy": 4, "black_balloon_molly": 4, "shrimp": 6},
		"phenotype_spread": 1.2,
		# Valli dominates everything. This is the one preset where a single
		# plant species is allowed to take the whole tank — the blades run
		# floor to surface and then bend and lie along it.
		"plant_palette": {
			"valli": 3.10, "crypt": 0.35, "red_stem": 0.0,
			"carpet": 0.15, "moss": 1.00, "java_fern": 0.55,
		},
		"plant_layout": {
			"mode": "ridge_strip",
			# HOLISTIC #021 — keep a readable mid-water passage and put the
			# tall blade mass on the tank's focal side instead of a centred hedge.
			"passage_clear": true,
			# Wall to wall: the rows alone landed as two clumps in open water.
			# Fill stands skip the passage, so the swim lane survives.
			"valli_fill": 18,
			"extras": {"spirals": 0, "branch_ferns": 2, "hydra": 0, "marimo": 0, "riccia": 1},
		},
		# Not twin_logs: that style runs the full three-island Iwagumi stone set
		# (the multiplier only gates it on or off), which put a row of grey
		# boulders along the front of a tank whose reference photo has none.
		# jungle_bed keeps the buried branch and scatters pebbles over the cap.
		"hardscape_style": "jungle_bed",
		# The surface belongs to the valli lying along it. Lily pads, cattails,
		# the nautilus and fractal moss read as props standing on a jungle.
		"surface_extras": false,
		# One hair algae / moss mound on the highest wood, as in the photos.
		"hair_mound_count": 1,
		# A ramshorn colony, not a mixed founder set: one morph at every size.
		"snail_morph": "red_ramshorn",
		"mystery_snails": 1,
		"terrain_relief": [
			# Soil mounded along the back where the valli runners are thickest,
			# with a shallow trough at the front where shells collect.
			{"x": -0.20, "z": -0.55, "radius": 5, "mode": "raise"},
			{"x":  0.10, "z":  0.60, "radius": 4, "mode": "dig"},
		],
		"description": "Wall-to-wall vallisneria over a gravel-capped soil bed, with a ramshorn colony and a drift of empty shells collecting in the low spot at the front. Driftwood buried in the blades. Hair algae on the older leaves. Backlit warm.",
	},
	# The keeper's own tank (reference photos 1-4): a tall corner column in a
	# green room. Vallisneria floor to surface, a frogbit mat trailing long
	# red-brown root curtains, a glass apothecary cloche on the gravel with a
	# hair-algae mound on its lid, red ramshorns all over the glass, and a
	# crowd of livebearers packed under the surface with rummy-nose and ember
	# tetras lower down. Pink LED bar on top, a warm lamp behind the valli.
	"hex_jungle": {
		"label": "Hex jungle (the keeper's tank)",
		# Densest stocking of any preset, on purpose: in the photos the upper
		# third of the water is a crowd, and that crowd is what makes the tank
		# read as alive rather than scaped. The volume ratio doubles the fish
		# ceiling on a column this size, so this stays under the hard cap.
		"stocking": {
			# Authored at the pre-resize column (6.5 x 15); the scenario's
			# stocking_ref_dims scales these ~1.34x, landing near the photo's
			# crowd (~47 fish) without outrunning the sim tick.
			"endler": 12, "guppy": 8, "rummy_nose": 8, "ember_tetra": 7,
			"shrimp": 5,
		},
		# Used only when a key above is missing from SPECIES_LIBRARY (an older
		# build, or a species renamed): the tank keeps its crowd instead of
		# spawning a third of it.
		"stocking_fallback": {
			"endler": "guppy", "rummy_nose": "glassdart", "ember_tetra": "glassdart",
		},
		"phenotype_spread": 1.3,
		"plant_palette": {
			"valli": 3.40, "crypt": 0.50, "red_stem": 0.0,
			"carpet": 0.10, "moss": 0.80, "java_fern": 0.30,
		},
		"plant_layout": {
			"mode": "ridge_strip",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 0, "riccia": 1},
			# Valli wall to wall: the background rows alone leave a hex
			# floor bare in front (see world._spawn_plants_for_layout).
			"valli_fill": 22,
		},
		# Glass cloche front-left, red-brown pebbles over the gravel cap, no
		# stone islands and no driftwood in frame.
		"hardscape_style": "cloche_jar",
		"surface_extras": false,
		# The fuzzy mound sits on the cloche lid (photos 1, 2) and on the
		# highest pebble pile.
		"hair_mound_count": 2,
		"snail_morph": "red_ramshorn",
		"mystery_snails": 1,
		"terrain_relief": [
			# Soil banked up along the back where the valli is thickest.
			{"x":  0.20, "z": -0.55, "radius": 5, "mode": "raise"},
			{"x": -0.35, "z":  0.45, "radius": 3, "mode": "dig"},
		],
		"description": "The keeper's own tank. A tall corner column in a green room: vallisneria floor to surface, a frogbit mat with long red-brown root curtains, a glass cloche on the gravel wearing a hair-algae mound, red ramshorns all over the glass. Endlers and guppies crowd the surface, rummy-nose and ember tetras hold lower. Pink LED on top, a warm lamp glowing through the blades from behind.",
	},
	"night_lamp": {
		"label": "Night lamp (one beam)",
		# The beam needs something with height to fall across, or it lights
		# gravel and nothing else.
		"wood_form": "branch",
		# Sparse on purpose. The subject is the light, not the livestock:
		# a handful of fish crossing the beam reads far better than a crowd,
		# because anything outside the cone is invisible anyway.
		# Guppy-dominant on purpose. Cardinal tetras (glassdart) are scarlet
		# and neon blue, which under a warm amber beam read as magenta and
		# fight the light. A livebearer colony in mixed morphs is what the
		# reference tanks actually hold, and the drab olive ones are what
		# make the tangerine ones read as bright.
		"stocking": {"guppy": 16, "shrimp": 12},
		"phenotype_spread": 1.0,
		# Tall ribbon leaves running floor-to-surface are what the beam is
		# for - they catch it edge-on and glow, and they throw the long
		# vertical shadows that make the unlit side read as dark.
		"plant_palette": {
			"valli": 2.60, "crypt": 0.45, "red_stem": 0.0,
			"carpet": 0.10, "moss": 0.85, "java_fern": 0.40,
		},
		"plant_layout": {
			"mode": "ridge_strip",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 1, "riccia": 2},
		},
		"hardscape_style": "twin_logs",
		"terrain_relief": [
			{"x": -0.15, "z": -0.50, "radius": 4, "mode": "raise"},
		],
		"description": "A dark room and one clip-on lamp over the back right corner. Tall vallisneria floor to surface, a few catappa leaves gone soft and amber on the gravel, and a hard warm cone raking down through it. Everything the beam misses is black.",
	},
	"counter_nano": {
		"label": "Counter nano (floating garden)",
		# Deliberately understocked. The interest is the surface: duckweed,
		# salvinia and a hyacinth rosette trailing roots into the column.
		"stocking": {"shrimp": 8, "chili_rasbora": 6, "bumblebee_goby": 3},
		"phenotype_spread": 0.9,
		# Epiphytes on the hardscape, nothing rooted in open substrate, and
		# a heavy floating layer. Riccia carries the surface mat.
		"plant_palette": {
			"valli": 0.0, "crypt": 0.3, "red_stem": 0.0,
			"carpet": 0.35, "moss": 1.50, "java_fern": 0.95,
		},
		"plant_layout": {
			"mode": "nano_planted",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 1, "riccia": 9},
		},
		"hardscape_style": "iwagumi",
		"terrain_relief": [
			{"x":  0.15, "z": -0.35, "radius": 3, "mode": "raise"},
		],
		"description": "Small rimless cube on a bathroom counter under a clip-on gooseneck LED. Chili rasboras and bumblebee gobies under a floating mat. One upright stone, moss, duckweed.",
	},
	"livebearer_show": {
		"label": "Livebearer show",
		"stocking": {
			"guppy": 12, "endler": 6, "platy": 4, "swordtail": 3,
			"black_balloon_molly": 3, "shrimp": 6,
		},
		"phenotype_spread": 1.1,
		"description": "Fancy guppies, endlers, platies, swordtails, and black balloon mollies. The colony is the point.",
	},
	"molly_tank": {
		"label": "Balloon molly tank",
		"stocking": {"black_balloon_molly": 8, "gold_balloon_molly": 4, "sailfin_molly": 2},
		"phenotype_spread": 0.4,
		"description": "Black and gold balloon mollies, plus a pair of sailfins.",
	},
	"angel_tank": {
		"label": "Angelfish tank",
		"stocking": {"angelfish": 4, "neon_tetra": 10, "corydoras": 4},
		"phenotype_spread": 0.35,
		"description": "A small angelfish group with neon tetras as dither and corydoras on the floor.",
	},
	"mbuna_rift": {
		"label": "Mbuna rift",
		"stocking": {"yellow_lab": 4, "demasoni": 4, "acei": 5},
		"phenotype_spread": 0.25,
		"description": "Rock-lake mbuna only: yellow labs, demasoni, and acei. No tetras, no plants they can uproot.",
	},
	"discus_planted": {
		"label": "Discus planted",
		"stocking": {"discus": 5, "rummy_nose": 8, "corydoras": 4},
		"phenotype_spread": 0.3,
		"description": "A slow discus group, a rummy-nose dither school, and corydoras.",
	},
	"betta_tank": {
		"label": "Betta tank",
		"stocking": {"halfmoon_betta": 1, "shrimp": 6},
		"phenotype_spread": 0.1,
		"description": "One halfmoon betta and a few shrimp. No other fish.",
	},
	"pea_puffer_tank": {
		"label": "Pea puffer planted",
		"stocking": {"pea_puffer": 3, "shrimp": 8},
		"phenotype_spread": 0.2,
		"description": "A few pea puffers in plants. They are hunters, not community fish.",
	},
	"cory_tank": {
		"label": "Cory species tank",
		"stocking": {"corydoras": 6, "panda_cory": 6, "pygmy_cory": 8, "julii_cory": 4},
		"phenotype_spread": 0.3,
		"description": "Corydoras of several kinds, including pygmies that leave the floor.",
	},
	"oscar_tank": {
		"label": "Oscar tank",
		"stocking": {"oscar": 1},
		"phenotype_spread": 0.1,
		"description": "A single oscar. Nothing else it can eat.",
	},
	"hillstream_creek": {
		"label": "Hillstream creek",
		"stocking": {"hillstream_loach": 4, "panda_garra": 3, "otocinclus": 4},
		"phenotype_spread": 0.2,
		"description": "Current-loving grazers: hillstream loaches, panda garra, and otos.",
	},
	"gar_tank": {
		"label": "Gar tank",
		"stocking": {"freshwater_gar": 1, "danio": 6},
		"phenotype_spread": 0.2,
		"description": "One freshwater gar and a fast dither school. Not a community tank.",
	},
}


func current_tank_preset() -> Dictionary:
	return TANK_PRESETS.get(tank_preset, TANK_PRESETS["community"])


# ---- Aeration / air system ----
# walstad loom models a tank-wide dissolved-O2 level (0..1, 1=saturated) that
# is filled by the chosen aeration fixture, replenished by plant photosynthesis
# during the day, and consumed by fish + shrimp respiration. Fish gulp at the
# surface when O2 falls too low.
#
# Fixture types - each has a distinct visible shape AND a different air
# injection rate:
#   "none"     - no fixture, no injection from equipment
#   "disk"     - flat air-stone disk on substrate, dense fine-bubble curtain,
#                HIGH air rate. Best aeration but a big visual footprint.
#   "stick"    - long thin air-stone bar (a.k.a. "bubble wand"). Medium rate,
#                spread out along the back wall.
#   "filter"   - hang-on-back style filter return: vertical intake/return tube
#                with bubbles trickling up + a horizontal spout that disturbs
#                the surface. Medium rate but ADDS visible water flow.
var aeration_type: String = "disk"
# Pale glass inflow and outflow instead of the dark canister pipes.
var lily_pipes: bool = false
var aeration_strength: float = 0.6      # 0..1, scales injection rate
var aeration_x_frac: float = 0.0        # -1..1, lateral position in tank
# Smart-air solenoid (#30): optional O2 controller that pulses the air pump
# when dissolved O2 dips. Off by default — the dawn-trough tension is part of
# the ecosystem feel, and this turns the tank into a self-stabilizer.
var smart_air_enabled: bool = false

const AERATION_PROFILES: Dictionary = {
	"none": {
		"label": "None (no aeration)",
		"air_rate": 0.0,
		"flow_rate": 0.0,
		"description": "No equipment. Relies on plant photosynthesis + surface gas exchange. Low-stock tanks only.",
	},
	"disk": {
		"label": "Bubble disk (air stone)",
		"air_rate": 1.0,
		"flow_rate": 0.15,
		"description": "Round porous disk on substrate. Dense fine bubble column. Highest aeration. Strips CO2 fast - poor for high-tech planted tanks.",
	},
	"stick": {
		"label": "Bubble stick / wand",
		"air_rate": 0.7,
		"flow_rate": 0.10,
		"description": "Long thin air stone along back wall. Wide bubble curtain. Medium aeration, evenly distributed.",
	},
	"filter": {
		"label": "Hang-on-back filter",
		"air_rate": 0.55,
		"flow_rate": 1.0,
		"description": "Vertical intake + return spout. Moderate aeration via surface agitation, but creates strong water flow that schools fish enjoy.",
	},
}


func current_aeration_profile() -> Dictionary:
	return AERATION_PROFILES.get(aeration_type, AERATION_PROFILES["disk"])


# ---- Substrate ----
# Four substrate "types" with different fertility characteristics. Each
# affects plant growth via SubstrateGrid.NUTRIENT_BASELINE and the
# RESERVOIR_LEAK_PER_TICK (organic richness slowly seeping into water).
var substrate_type: String = "aquasoil"
# Set by settings Apply so the next scene load rebuilds terrain from the
# newly chosen substrate instead of restoring the old saved voxel grid.
# Settings-screen verbosity (BROAD_DIRECTIONS #18): "simple" shows the 19
# essentials, "advanced" adds the tuning surface, "expert" adds debug knobs.
# See ConfigCuration.MODE_TIERS.
var settings_mode: String = "simple"
# UI language (BROAD_DIRECTIONS #14). "en" is the source language;
# "en_XA" is the development pseudolocale. See scripts/localization.gd.
var locale: String = "en"
var rebuild_terrain_on_load: bool = false

const SUBSTRATE_PROFILES: Dictionary = {
	"aquasoil": {
		"label": "Aquasoil",
		"nutrient_baseline": 0.30,
		"reservoir_leak": 0.00015,
		"colors": [
			Color8(26, 18, 12), Color8(44, 31, 21), Color8(67, 47, 31),
			Color8(93, 65, 40), Color8(120, 85, 56), Color8(149, 113, 78),
		],
		# REAL_TANK_FIDELITY §A — thin gravel/sand cap over near-black soil.
		"cap_fraction": 0.28,
		"soil_color": [18, 12, 8],
		"cap_color": [110, 95, 72],
		"boundary_wave": 0.20,
		"mix_band": 0.32,
		"anoxic_darken": 0.70,
		"grain_population": 0.55,
		"root_density": 0.55,
		"tunnel_strength": 0.25,
		"detritus_amount": 0.35,
		"gas_pocket": 0.18,
		"slope_hint": 0.35,
		"description": "Rich planted-tank substrate. Default. Plants thrive.",
	},
	"sand": {
		"label": "Sand",
		"nutrient_baseline": 0.10,
		"reservoir_leak": 0.00003,
		"colors": [
			Color8(180, 165, 130), Color8(200, 185, 150), Color8(215, 200, 168),
			Color8(225, 215, 185), Color8(235, 225, 200), Color8(245, 235, 215),
		],
		"cap_fraction": 0.88,
		"soil_color": [120, 100, 70],
		"cap_color": [220, 205, 175],
		"boundary_wave": 0.08,
		"mix_band": 0.15,
		"anoxic_darken": 0.25,
		"grain_population": 0.95,
		"root_density": 0.15,
		"tunnel_strength": 0.05,
		"detritus_amount": 0.15,
		"gas_pocket": 0.02,
		"slope_hint": 0.15,
		"description": "Inert white sand. Poor nutrients. Plants grow slowly.",
	},
	"eco_complete": {
		"label": "Eco-Complete",
		"nutrient_baseline": 0.50,
		"reservoir_leak": 0.00030,
		"colors": [
			Color8(15, 12, 10), Color8(28, 22, 18), Color8(40, 32, 26),
			Color8(55, 45, 36), Color8(70, 58, 46), Color8(90, 74, 60),
		],
		"cap_fraction": 0.35,
		"soil_color": [12, 10, 8],
		"cap_color": [55, 45, 36],
		"boundary_wave": 0.16,
		"mix_band": 0.28,
		"anoxic_darken": 0.65,
		"grain_population": 0.70,
		"root_density": 0.40,
		"tunnel_strength": 0.20,
		"detritus_amount": 0.30,
		"gas_pocket": 0.22,
		"slope_hint": 0.25,
		"description": "Volcanic black substrate. Very rich. Algae risk.",
	},
	"inert_gravel": {
		"label": "Inert Gravel",
		"nutrient_baseline": 0.05,
		"reservoir_leak": 0.0,
		"colors": [
			Color8(85, 85, 96), Color8(105, 105, 115), Color8(125, 125, 135),
			Color8(145, 145, 155), Color8(165, 165, 175), Color8(185, 185, 195),
		],
		# Tank A — thick pale pea-gravel cap over a thin soil band.
		"cap_fraction": 0.72,
		"soil_color": [32, 24, 16],
		"cap_color": [196, 174, 118],
		"boundary_wave": 0.22,
		"mix_band": 0.28,
		"anoxic_darken": 0.45,
		"grain_population": 1.0,
		"root_density": 0.05,
		"tunnel_strength": 0.45,
		"detritus_amount": 0.40,
		"gas_pocket": 0.08,
		"slope_hint": 0.85,
		"glass_contact": 0.85,
		"description": "Sterile gravel. Plants survive only on water column dosing.",
	},
	"ocean_sand": {
		"label": "Ocean sand (saltwater)",
		# Corals don't draw nutrients from substrate the same way plants do
		# - they get most of their energy via photosynthetic zooxanthellae.
		# We keep a small substrate nutrient baseline so the existing
		# plant.tick() growth path still works.
		"nutrient_baseline": 0.12,
		"reservoir_leak": 0.00005,
		# Aragonite sand reads cream-white with crushed shell, not paper white:
		# at 228-255 under a reef lamp it blew out to the palette's cyan
		# highlights and lost every grain (REAL_TANK top-10 #10).
		"colors": [
			Color8(186, 176, 152), Color8(198, 188, 164), Color8(206, 196, 172),
			Color8(214, 204, 180), Color8(220, 210, 186), Color8(228, 218, 194),
		],
		"cap_fraction": 0.90,
		"soil_color": [150, 136, 112],
		"cap_color": [212, 200, 174],
		"boundary_wave": 0.06,
		"mix_band": 0.12,
		"anoxic_darken": 0.15,
		"grain_population": 0.90,
		"root_density": 0.0,
		"tunnel_strength": 0.0,
		"detritus_amount": 0.10,
		"gas_pocket": 0.0,
		"slope_hint": 0.10,
		# is_saltwater flips the world build from plants → corals and
		# unlocks the reef_fish species library entry.
		"is_saltwater": true,
		"description": "Crushed coral / aragonite sand. Reef tank substrate. Spawns corals + reef fish.",
	},
	"black_diamond": {
		"label": "Black Diamond",
		"nutrient_baseline": 0.06,
		"reservoir_leak": 0.0,
		"colors": [
			Color8(12, 12, 14), Color8(18, 18, 20), Color8(24, 24, 26),
			Color8(30, 30, 32), Color8(36, 36, 38), Color8(42, 42, 44),
		],
		"cap_fraction": 0.92,
		"soil_color": [10, 10, 12],
		"cap_color": [28, 28, 32],
		"boundary_wave": 0.05,
		"mix_band": 0.10,
		"anoxic_darken": 0.12,
		"grain_population": 0.98,
		"root_density": 0.08,
		"tunnel_strength": 0.02,
		"detritus_amount": 0.08,
		"gas_pocket": 0.0,
		"slope_hint": 0.12,
		"glass_contact": 0.90,
		"description": "Near-black blasting sand. Inert; crisp grains with rare mineral sparkle.",
	},
	"flourite_red": {
		"label": "Flourite Red",
		"nutrient_baseline": 0.38,
		"reservoir_leak": 0.00018,
		"colors": [
			Color8(42, 18, 12), Color8(62, 28, 18), Color8(82, 38, 24),
			Color8(98, 48, 30), Color8(112, 58, 36), Color8(128, 68, 42),
		],
		"cap_fraction": 0.48,
		"soil_color": [36, 14, 10],
		"cap_color": [118, 52, 34],
		"boundary_wave": 0.18,
		"mix_band": 0.34,
		"anoxic_darken": 0.48,
		"grain_population": 0.88,
		"root_density": 0.45,
		"tunnel_strength": 0.08,
		"detritus_amount": 0.32,
		"gas_pocket": 0.10,
		"slope_hint": 0.40,
		"description": "Coarse red-brown flourite gravel. Rich iron clay; warm tones with porous gaps.",
	},
}


func current_substrate_profile() -> Dictionary:
	return SUBSTRATE_PROFILES.get(substrate_type, SUBSTRATE_PROFILES["aquasoil"])


# Save/load via Godot's user settings file. Survives app restarts.
#
# Multi-tank: each tank slot has its own config.cfg under
# user://tanks/<slot>/config.cfg. The TankSaves singleton owns the slot
# layout and tells us which slot is active. Falls back to the legacy
# single-file path on first launch (TankSaves' migration step copies the
# old file into slot 1 so this is a tight backstop, not a hot path).
const LEGACY_SAVE_PATH := "user://tank_config.cfg"
const SAVE_COALESCE_S: float = 0.5

var _save_timer: Timer = null
var _save_in_flight: bool = false
var _save_task_id: int = -1
var _save_closing: bool = false
var _save_queued: bool = false
var _settings_batch_depth: int = 0
var _save_pending_from_batch: bool = false


# PERFORMANCE_REALTIME #87 — coalesce preset cascades into one save at batch end.
func begin_settings_batch() -> void:
	_settings_batch_depth += 1


func end_settings_batch(flush_save: bool = false) -> void:
	_settings_batch_depth = maxi(0, _settings_batch_depth - 1)
	if _settings_batch_depth > 0:
		return
	if _save_pending_from_batch or flush_save:
		_save_pending_from_batch = false
		request_save_to_disk()


func request_save_to_disk() -> void:
	if _settings_batch_depth > 0:
		_save_pending_from_batch = true
		return
	if _save_timer != null:
		_save_timer.start()


func save_to_disk() -> void:
	if capture_mode or _save_closing:
		return
	if _save_in_flight:
		_save_queued = true
		return
	_save_in_flight = true
	var cfg: ConfigFile = _build_save_config_file()
	var path: String = _current_save_path()
	_save_task_id = WorkerThreadPool.add_task(_write_config_worker.bind(cfg, path))


static func _write_config_snapshot(cfg: ConfigFile, path: String) -> Error:
	var pending: String = path + ".pending"
	var err: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	err = cfg.save(pending)
	if err == OK:
		err = DirAccess.rename_absolute(pending, path)
	if err != OK and FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	return err


func _write_config_worker(cfg: ConfigFile, path: String) -> void:
	var err: Error = _write_config_snapshot(cfg, path)
	call_deferred("_on_save_worker_finished", err, WorkerThreadPool.get_caller_task_id())


func _on_save_worker_finished(err: Error = OK, task_id: int = -1) -> void:
	if task_id >= 0 and task_id != _save_task_id:
		return # a synchronous flush already reclaimed this task
	if _save_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_save_task_id)
		_save_task_id = -1
	_save_in_flight = false
	if err != OK:
		push_warning("[walstad_loom] settings save failed: %s" % error_string(err))
	if _save_queued and not _save_closing:
		_save_queued = false
		save_to_disk()


func _exit_tree() -> void:
	_save_closing = true
	flush_pending_settings()


func flush_pending_settings() -> void:
	if _save_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_save_task_id)
		_save_task_id = -1
	_save_in_flight = false
	# A coalesced last edit must survive an immediate quit.
	var timer_pending: bool = is_instance_valid(_save_timer) and _save_timer.time_left > 0.0
	if not capture_mode and (_save_queued or _save_pending_from_batch or timer_pending):
		_write_config_snapshot(_build_save_config_file(), _current_save_path())
	_save_queued = false
	_save_pending_from_batch = false
	if is_instance_valid(_save_timer):
		_save_timer.stop()


func _build_save_config_file() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.set_value("tank", "half_w", tank_half_w)
	cfg.set_value("tank", "half_d", tank_half_d)
	cfg.set_value("tank", "height", tank_height)
	cfg.set_value("tank", "stocking_ref_dims", stocking_ref_dims)
	cfg.set_value("tank", "shape", tank_shape)
	cfg.set_value("tank", "vessel_preset", vessel_preset)
	cfg.set_value("tank", "dome", tank_shape == "sphere")
	cfg.set_value("population", "density_budget", density_budget)
	cfg.set_value("population", "scale_with_tank", pop_scale_with_tank)
	cfg.set_value("population", "cap_fish", pop_cap_fish)
	cfg.set_value("population", "cap_snail", pop_cap_snail)
	cfg.set_value("population", "cap_shrimp", pop_cap_shrimp)
	cfg.set_value("population", "cap_plant", pop_cap_plant)
	cfg.set_value("population", "cap_floater", pop_cap_floater)
	cfg.set_value("population", "cap_microfauna", pop_cap_microfauna)
	cfg.set_value("light", "energy", light_energy)
	cfg.set_value("light", "yaw", light_yaw)
	cfg.set_value("light", "pitch", light_pitch)
	cfg.set_value("light", "warmth", light_warmth)
	cfg.set_value("light", "fixture", light_fixture)
	cfg.set_value("light", "equipment_in_frame", equipment_in_frame)
	cfg.set_value("light", "height", light_height)
	cfg.set_value("light", "size", light_size)
	cfg.set_value("light", "volumetric", light_volumetric)
	cfg.set_value("tank", "wood_form", wood_form)
	cfg.set_value("plants", "establish_scale", plant_establish_scale)
	cfg.set_value("light", "room_darkness", room_darkness)
	cfg.set_value("light", "tank_glow", tank_glow)
	cfg.set_value("light", "spot_angle_deg", spot_angle_deg)
	cfg.set_value("light", "spot_attenuation", spot_attenuation)
	cfg.set_value("light", "spot_offset_x", spot_offset_x)
	cfg.set_value("light", "spot_offset_z", spot_offset_z)
	cfg.set_value("light", "spot_tilt_deg", spot_tilt_deg)
	cfg.set_value("light", "spot_yaw_deg", spot_yaw_deg)
	cfg.set_value("light", "spot_aim_x", spot_aim_x)
	cfg.set_value("light", "spot_aim_z", spot_aim_z)
	cfg.set_value("light", "spot_shadows", spot_shadows)
	cfg.set_value("light", "beam_strength", beam_strength)
	cfg.set_value("light", "caustics", light_caustics)
	cfg.set_value("light", "tank_on", tank_lights_on)
	cfg.set_value("light", "fixture_follow_day_cycle", fixture_follow_day_cycle)
	cfg.set_value("light", "heater_enabled", heater_enabled)
	cfg.set_value("light", "master_enabled", light_master_enabled)
	cfg.set_value("light", "day_cycle_enabled", day_cycle_enabled)
	cfg.set_value("light", "follows_clock", day_follows_clock)
	cfg.set_value("light", "season_hemisphere", season_hemisphere)
	cfg.set_value("light", "season_pin", season_pin)
	cfg.set_value("light", "calendar", calendar_enabled)
	cfg.set_value("light", "winter_lights", winter_lights)
	cfg.set_value("light", "keeper_birthday", keeper_birthday)
	cfg.set_value("light", "global_intensity", global_intensity)
	cfg.set_value("light", "global_warmth", global_warmth)
	cfg.set_value("light", "tank_fixture_intensity", tank_fixture_intensity)
	cfg.set_value("light", "tank_fixture_color",
		[tank_fixture_color.r, tank_fixture_color.g, tank_fixture_color.b])
	cfg.set_value("light", "day_length_s", day_length_s)
	cfg.set_value("light", "sunset_drama", sunset_drama)
	cfg.set_value("light", "moonlight_enabled", moonlight_enabled)
	cfg.set_value("light", "backlight_enabled", backlight_enabled)
	cfg.set_value("light", "backlight_intensity", backlight_intensity)
	cfg.set_value("light", "backlight_color",
		[backlight_color.r, backlight_color.g, backlight_color.b])
	cfg.set_value("light", "light_tint_rgb",
		[light_tint_rgb.r, light_tint_rgb.g, light_tint_rgb.b])
	cfg.set_value("light", "moonlight_intensity", moonlight_intensity)
	cfg.set_value("light", "moonlight_color",
		[moonlight_color.r, moonlight_color.g, moonlight_color.b])
	cfg.set_value("light", "accent1_enabled", accent1_enabled)
	cfg.set_value("light", "accent1_intensity", accent1_intensity)
	cfg.set_value("light", "accent1_color",
		[accent1_color.r, accent1_color.g, accent1_color.b])
	cfg.set_value("light", "accent2_enabled", accent2_enabled)
	cfg.set_value("light", "accent2_intensity", accent2_intensity)
	cfg.set_value("light", "accent2_color",
		[accent2_color.r, accent2_color.g, accent2_color.b])
	cfg.set_value("light", "pp_vignette_strength", pp_vignette_strength)
	cfg.set_value("light", "pp_vignette_falloff", pp_vignette_falloff)
	cfg.set_value("light", "pp_bloom_threshold", pp_bloom_threshold)
	cfg.set_value("light", "pp_bloom_strength", pp_bloom_strength)
	cfg.set_value("light", "ambient_floor", ambient_floor)
	cfg.set_value("light", "biolum_multiplier", biolum_multiplier)
	cfg.set_value("light", "caustic_intensity_user", caustic_intensity_user)
	cfg.set_value("light", "tod_use_overrides", tod_use_overrides)
	cfg.set_value("light", "tod_dawn_color",
		[tod_dawn_color.r, tod_dawn_color.g, tod_dawn_color.b])
	cfg.set_value("light", "tod_day_color",
		[tod_day_color.r, tod_day_color.g, tod_day_color.b])
	cfg.set_value("light", "tod_dusk_color",
		[tod_dusk_color.r, tod_dusk_color.g, tod_dusk_color.b])
	cfg.set_value("light", "tod_night_color",
		[tod_night_color.r, tod_night_color.g, tod_night_color.b])
	cfg.set_value("light", "preset", lighting_preset)
	cfg.set_value("music", "enabled", music_enabled)
	cfg.set_value("music", "volume", music_volume)
	cfg.set_value("music", "complexity", music_complexity)
	cfg.set_value("music", "ambient_enabled", music_ambient_enabled)
	cfg.set_value("music", "events_enabled", music_events_enabled)
	cfg.set_value("music", "environment_enabled", music_environment_enabled)
	cfg.set_value("music", "room_tone", room_tone_enabled)
	cfg.set_value("music", "visual_beat", music_visual_beat)
	cfg.set_value("camera", "stir_with_drag", stir_with_drag)
	cfg.set_value("camera", "stir_easy", stir_easy)
	cfg.set_value("accessibility", "calm_mode", calm_mode)
	cfg.set_value("accessibility", "high_contrast", high_contrast)
	cfg.set_value("accessibility", "minimal_hud", minimal_hud)
	cfg.set_value("moments", "memorial_stones", memorial_stones)
	cfg.set_value("moments", "album_first", album_first)
	cfg.set_value("camera", "moments_camera", moments_camera)
	cfg.set_value("moments", "flags", moment_flags)
	cfg.set_value("moments", "before", moment_before)
	cfg.set_value("music", "event_volume", music_event_volume)
	cfg.set_value("music", "reactivity", music_reactivity)
	cfg.set_value("music", "showiness", music_showiness)
	cfg.set_value("music", "dance_style", music_dance_style)
	cfg.set_value("music", "mood", music_mood)
	cfg.set_value("music", "style", music_style)
	cfg.set_value("music", "simple_bed", music_simple_bed)
	cfg.set_value("music", "energy", music_energy)
	cfg.set_value("music", "coupling_floor", music_coupling_floor)
	cfg.set_value("music", "smooth_rate", music_smooth_rate)
	cfg.set_value("music", "phrase_churn", music_phrase_churn)
	cfg.set_value("music", "tempo_follow", music_tempo_follow)
	cfg.set_value("music", "kick_mix", music_kick_mix)
	cfg.set_value("music", "bass_mix", music_bass_mix)
	cfg.set_value("music", "arp_mix", music_arp_mix)
	cfg.set_value("music", "pad_mix", music_pad_mix)
	cfg.set_value("music", "hat_mix", music_hat_mix)
	cfg.set_value("music", "sidechain", music_sidechain)
	cfg.set_value("music", "filter_open", music_filter_open)
	cfg.set_value("music", "delay_amount", music_delay_amount)
	cfg.set_value("music", "accent_density", music_accent_density)
	cfg.set_value("music", "influence_fish", music_influence_fish)
	cfg.set_value("music", "influence_plants", music_influence_plants)
	cfg.set_value("music", "influence_bloom", music_influence_bloom)
	cfg.set_value("music", "influence_o2", music_influence_o2)
	cfg.set_value("music", "influence_day", music_influence_day)
	cfg.set_value("music", "influence_aeration", music_influence_aeration)
	cfg.set_value("music", "influence_biomass", music_influence_biomass)
	cfg.set_value("music", "seed", music_seed)
	cfg.set_value("music", "phrase_form", music_phrase_form)
	cfg.set_value("music", "scale", music_scale)
	cfg.set_value("music", "persona", music_persona)
	cfg.set_value("music", "drop_intensity", music_drop_intensity)
	cfg.set_value("music", "breakdown_depth", music_breakdown_depth)
	cfg.set_value("music", "lead_mix", music_lead_mix)
	cfg.set_value("music", "lead_detune", music_lead_detune)
	cfg.set_value("music", "vinyl_crackle", music_vinyl_crackle)
	cfg.set_value("music", "tape_wow", music_tape_wow)
	cfg.set_value("music", "jazziness", music_jazziness)
	cfg.set_value("music", "swing", music_swing)
	cfg.set_value("music", "offbeat_hat", music_offbeat_hat)
	cfg.set_value("music", "reverb_send", music_reverb_send)
	cfg.set_value("music", "humanize", music_humanize)
	cfg.set_value("music", "species_palette", music_species_palette)
	cfg.set_value("music", "sub_bass_mix", music_sub_bass_mix)
	cfg.set_value("music", "offbeat_bass_mix", music_offbeat_bass_mix)
	cfg.set_value("music", "granular_pad", music_granular_pad)
	cfg.set_value("music", "vocoder_pad", music_vocoder_pad)
	cfg.set_value("music", "shaker_mix", music_shaker_mix)
	cfg.set_value("music", "clap_mix", music_clap_mix)
	cfg.set_value("music", "build_drama", music_build_drama)
	cfg.set_value("music", "lofi_rev", MUSIC_LOFI_REV)
	cfg.set_value("music", "bitcrush_algae", music_bitcrush_algae)
	cfg.set_value("music", "bass_grit", music_bass_grit)
	cfg.set_value("music", "pump_gate", music_pump_gate)
	cfg.set_value("music", "key_mod", music_key_mod)
	cfg.set_value("music", "breathe_lfo", music_breathe_lfo)
	cfg.set_value("music_sync", "enabled", music_sync_enabled)
	cfg.set_value("music_sync", "intensity", music_sync_intensity)
	cfg.set_value("music_sync", "latency_ms", music_sync_latency_ms)
	cfg.set_value("music_sync", "fish", music_sync_fish)
	cfg.set_value("music_sync", "lights", music_sync_lights)
	cfg.set_value("music_sync", "color", music_sync_color)
	cfg.set_value("music_sync", "plants", music_sync_plants)
	cfg.set_value("music_sync", "bubbles", music_sync_bubbles)
	cfg.set_value("music_sync", "spotify_client_id", spotify_client_id)
	cfg.set_value("music_sync", "spotify_client_secret", spotify_client_secret)
	cfg.set_value("music_sync", "last_track_id", music_sync_last_track_id)
	cfg.set_value("environment", "preset", environment_preset)
	cfg.set_value("environment", "window_weather", window_weather)
	cfg.set_value("environment", "tank_background", tank_background)
	cfg.set_value("substrate", "type", substrate_type)
	cfg.set_value("substrate", "rebuild_terrain", rebuild_terrain_on_load)
	cfg.set_value("aeration", "type", aeration_type)
	cfg.set_value("aeration", "lily_pipes", lily_pipes)
	cfg.set_value("aeration", "strength", aeration_strength)
	cfg.set_value("aeration", "x_frac", aeration_x_frac)
	cfg.set_value("aeration", "smart_air", smart_air_enabled)
	cfg.set_value("fauna", "auto_respawn", auto_respawn_fauna)
	cfg.set_value("fauna", "auto_feed", auto_feed_fauna)
	cfg.set_value("ecology", "cycle_start_mode", cycle_start_mode)
	cfg.set_value("ecology", "plant_youth_scale", plant_youth_scale)
	cfg.set_value("ecology", "debug_growth_logging", debug_growth_logging)
	cfg.set_value("ecology", "plant_limit_overlay", plant_limit_overlay)
	cfg.set_value("fauna", "schooling_mult", fauna_schooling_mult)
	cfg.set_value("fauna", "separation_mult", fauna_separation_mult)
	cfg.set_value("fauna", "wander_mult", fauna_wander_mult)
	cfg.set_value("fauna", "speed_mult", fauna_speed_mult)
	cfg.set_value("fauna", "school_pulse_enabled", fauna_school_pulse_enabled)
	cfg.set_value("fauna", "school_pulse_amplitude", fauna_school_pulse_amplitude)
	cfg.set_value("fauna", "mourning_enabled", fauna_mourning_enabled)
	cfg.set_value("fauna", "player_glance_enabled", fauna_player_glance_enabled)
	cfg.set_value("motion", "n_topo", motion_n_topo)
	cfg.set_value("motion", "wave_speed", motion_wave_speed)
	cfg.set_value("motion", "flank_bias", motion_flank_bias)
	cfg.set_value("motion", "agitation_decay", motion_agitation_decay)
	cfg.set_value("motion", "propagation_blend", motion_propagation_blend)
	cfg.set_value("preset", "tank", tank_preset)
	cfg.set_value("preset", "glassdarts", custom_glassdart_count)
	cfg.set_value("preset", "mudsifters", custom_mudsifter_count)
	cfg.set_value("preset", "shrimp", custom_shrimp_count)
	cfg.set_value("render", "width", render_width)
	cfg.set_value("render", "height", render_height)
	cfg.set_value("render", "dither", dither_strength)
	cfg.set_value("render", "water_extinction", water_extinction)
	cfg.set_value("render", "dither_region_aware", dither_region_aware)
	cfg.set_value("render", "dither_world_lock", dither_world_lock)
	cfg.set_value("render", "blue_noise_amount", blue_noise_amount)
	cfg.set_value("render", "room_dither_scale", room_dither_scale)
	cfg.set_value("render", "reduced_motion", reduced_motion)
	cfg.set_value("render", "quiet_magic", quiet_magic)
	cfg.set_value("render", "particle_scale", particle_scale)
	cfg.set_value("render", "crystal_glass", crystal_glass)
	cfg.set_value("render", "acrylic_tank", acrylic_tank)
	cfg.set_value("render", "glass_reflection", glass_reflection)
	cfg.set_value("render", "keeper_reflection", keeper_reflection)
	cfg.set_value("render", "ui_font_scale", ui_font_scale)
	# BROAD_DIRECTIONS #14 / #18. Both were reachable from Settings but never
	# written here, so they reset on every restart.
	cfg.set_value("ui", "locale", locale)
	cfg.set_value("ui", "settings_mode", settings_mode)
	cfg.set_value("render", "shader_perf_tier", shader_perf_tier)
	cfg.set_value("render", "form_detail", form_detail)
	cfg.set_value("render", "palette_bank_lock", palette_bank_lock)
	cfg.set_value("render", "palette_lock", palette_lock)
	cfg.set_value("render", "light_shaping", light_shaping)
	cfg.set_value("render", "depth_legibility", depth_legibility)
	cfg.set_value("render", "outline_strength", outline_strength)
	cfg.set_value("render", "creature_outline_strength", creature_outline_strength)
	cfg.set_value("render", "crt_strength", crt_strength)
	cfg.set_value("render", "display_fxaa", display_fxaa)
	cfg.set_value("render", "display_deband", display_deband)
	cfg.set_value("render", "integer_upscale", integer_upscale)
	cfg.set_value("render", "upscale_mode", upscale_mode)
	cfg.set_value("render", "paper_finish", paper_finish)
	cfg.set_value("render", "pixel_pigment", pixel_pigment)
	cfg.set_value("render", "pixel_style", pixel_style)
	cfg.set_value("render", "water_palette_cycle", water_palette_cycle)
	cfg.set_value("render", "cool_shadows", cool_shadows)
	cfg.set_value("render", "palette_name", palette_name)
	cfg.set_value("render", "look", render_look)
	cfg.set_value("water", "preset", water_preset)
	cfg.set_value("water", "custom_shallow", water_shallow)
	cfg.set_value("water", "custom_deep", water_deep)
	cfg.set_value("water", "clarity_bias", water_clarity_bias)
	cfg.set_value("water", "wave_scale", water_wave_scale)
	cfg.set_value("water", "sparkle_scale", water_sparkle_scale)
	cfg.set_value("render", "quantize_vibrance", quantize_vibrance)
	cfg.set_value("render", "quantize_chroma_weight", quantize_chroma_weight)
	cfg.set_value("render", "bank_soft_penalty", bank_soft_penalty)
	cfg.set_value("render", "tint_water_keep", tint_water_keep)
	cfg.set_value("render", "outline_subject_bias", outline_subject_bias)
	cfg.set_value("render", "dither_substrate_coarse", dither_substrate_coarse)
	cfg.set_value("render", "dither_pattern", dither_pattern)
	cfg.set_value("render", "dither_pattern_water", dither_pattern_water)
	cfg.set_value("render", "dither_pattern_substrate", dither_pattern_substrate)
	cfg.set_value("render", "dither_pattern_room", dither_pattern_room)
	cfg.set_value("render", "dither_angle", dither_angle)
	cfg.set_value("render", "dither_flow", dither_flow)
	cfg.set_value("render", "highlight_rolloff", highlight_rolloff)
	cfg.set_value("render", "dither_fauna", dither_fauna)
	cfg.set_value("render", "dither_gradient_only", dither_gradient_only)
	cfg.set_value("render", "dither_cell_user", dither_cell_user)
	cfg.set_value("render", "pixel_aspect", pixel_aspect)
	cfg.set_value("render", "outline_color_mode", outline_color_mode)
	cfg.set_value("render", "outline_selout", outline_selout)
	cfg.set_value("render", "outline_exterior", outline_exterior)
	cfg.set_value("render", "outline_haze", outline_haze)
	cfg.set_value("render", "glow_outline", glow_outline)
	cfg.set_value("render", "depth_fog_bands", depth_fog_bands)
	cfg.set_value("render", "depth_fog_band_count", depth_fog_band_count)
	cfg.set_value("render", "beam_posterize", beam_posterize)
	cfg.set_value("render", "caustic_pixel", caustic_pixel)
	cfg.set_value("render", "sparkle_pixels", sparkle_pixels)
	cfg.set_value("render", "dither_animate", dither_animate)
	cfg.set_value("render", "pixel_anim_fps", pixel_anim_fps)
	cfg.set_value("render", "caustic_step", caustic_step)
	cfg.set_value("render", "palette_limit", palette_limit)
	cfg.set_value("render", "plant_outline_strength", plant_outline_strength)
	cfg.set_value("render", "hardscape_outline_strength", hardscape_outline_strength)
	cfg.set_value("render", "outline_px", outline_px)
	cfg.set_value("render", "outline_drop", outline_drop)
	cfg.set_value("render", "outline_debug", outline_debug)
	cfg.set_value("render", "night_palette_scale", night_palette_scale)
	cfg.set_value("render", "vignette_letterbox", vignette_letterbox)
	cfg.set_value("render", "film_grain_size", film_grain_size)
	cfg.set_value("render", "dither_shadows_only", dither_shadows_only)
	_write_look_params(cfg)
	cfg.set_value("render", "pixel_snap_camera", pixel_snap_camera)
	cfg.set_value("render", "follow_depth_of_field", follow_depth_of_field)
	cfg.set_value("camera", "idle_cinema_tour", idle_cinema_tour)
	cfg.set_value("render", "follow_dof_blur_strength", follow_dof_blur_strength)
	cfg.set_value("render", "follow_dof_far_softness", follow_dof_far_softness)
	cfg.set_value("render", "follow_dof_near_softness", follow_dof_near_softness)
	cfg.set_value("render", "follow_dof_focus_margin", follow_dof_focus_margin)
	cfg.set_value("render", "follow_dof_near_enabled", follow_dof_near_enabled)
	cfg.set_value("render", "tank_room_dof", tank_room_dof)
	cfg.set_value("render", "tank_room_dof_blur", tank_room_dof_blur)
	cfg.set_value("render", "palette_count_debug", palette_count_debug)
	cfg.set_value("render", "adaptive_quality", adaptive_quality)
	cfg.set_value("render", "adaptive_quality_target_fps", adaptive_quality_target_fps)
	cfg.set_value("render", "palette_enabled", palette_enabled)
	cfg.set_value("render", "experimental_visuals", experimental_visuals)
	cfg.set_value("render", "pixel_purity", pixel_purity)
	cfg.set_value("render", "colorblind_palette", colorblind_palette)
	cfg.set_value("render", "duotone_mode", duotone_mode)
	cfg.set_value("render", "duotone_levels", duotone_levels)
	cfg.set_value("render", "beauty_defaults_applied", beauty_defaults_applied)
	cfg.set_value("render", "film_grain_strength", film_grain_strength)
	cfg.set_value("render", "selective_glow_strength", selective_glow_strength)
	cfg.set_value("render", "crt_mode", crt_mode)
	cfg.set_value("render", "crt_curve", crt_curve)
	cfg.set_value("render", "phosphor_bloom", phosphor_bloom)
	cfg.set_value("render", "display_bezel", display_bezel)
	cfg.set_value("render", "display_mode", display_mode)
	cfg.set_value("render", "photo_mode_enhanced", photo_mode_enhanced)
	cfg.set_value("render", "start_matured", start_matured)
	cfg.set_value("render", "fog_density", fog_density)
	cfg.set_value("render", "fog_anisotropy", fog_anisotropy)
	cfg.set_value("render", "fog_ambient_inject", fog_ambient_inject)
	cfg.set_value("material", "hue_shift", material_hue_shift)
	cfg.set_value("material", "saturation", material_saturation)
	cfg.set_value("material", "warmth", material_warmth)
	cfg.set_value("material", "value", material_value)
	cfg.set_value("material", "weight_fauna", material_weight_fauna)
	cfg.set_value("material", "weight_foliage", material_weight_foliage)
	cfg.set_value("material", "weight_substrate", material_weight_substrate)
	cfg.set_value("material", "weight_hardscape", material_weight_hardscape)
	cfg.set_value("material", "weight_water", material_weight_water)
	cfg.set_value("render", "fov", camera_fov)
	cfg.set_value("render", "msaa", msaa)
	cfg.set_value("camera", "saved", camera_state_saved)
	cfg.set_value("camera", "yaw", camera_yaw)
	cfg.set_value("camera", "pitch", camera_pitch)
	cfg.set_value("camera", "radius", camera_radius)
	cfg.set_value("camera", "target_x", camera_target_x)
	cfg.set_value("camera", "target_y", camera_target_y)
	cfg.set_value("camera", "target_z", camera_target_z)
	cfg.set_value("mobile", "fps_cap", fps_cap)
	cfg.set_value("mobile", "battery_saver", battery_saver)
	cfg.set_value("camera", "view_slot_a", camera_view_slot_a)
	cfg.set_value("camera", "view_slot_b", camera_view_slot_b)
	cfg.set_value("camera", "view_slot_c", camera_view_slot_c)
	cfg.set_value("mobile", "device_tier", device_tier)
	cfg.set_value("mobile", "tutorial_seen", tutorial_seen)
	cfg.set_value("onboarding", "walkthrough_step", walkthrough_step)
	cfg.set_value("onboarding", "walkthrough_completed", walkthrough_completed)
	cfg.set_value("onboarding", "walkthrough_scenario_preset", walkthrough_scenario_preset)
	cfg.set_value("onboarding", "scenario_template_id", scenario_template_id)
	cfg.set_value("mobile", "last_quit_unix", last_quit_unix)
	cfg.set_value("mobile", "guardian_mind_consent", guardian_mind_consent)
	cfg.set_value("mobile", "guardian_mind_info_seen", guardian_mind_info_seen)
	cfg.set_value("mobile", "new_tank_fit", new_tank_fit)
	cfg.set_value("plants", "co2_level", co2_level)
	cfg.set_value("plants", "light_spectrum", light_spectrum)
	cfg.set_value("ai", "enabled", ai_enabled)
	cfg.set_value("ai", "endpoint", ai_endpoint)
	cfg.set_value("ai", "model", ai_model)
	cfg.set_value("ai", "naming_theme", ai_naming_theme)
	cfg.set_value("ai", "chronicle", ai_chronicle)
	cfg.set_value("ai", "onboarding_seen", ai_onboarding_seen)
	cfg.set_value("ai", "embedded_enabled", ai_embedded_enabled)
	cfg.set_value("ai", "embedded_endpoint", ai_embedded_endpoint)
	cfg.set_value("ai", "embedded_model", ai_embedded_model)
	cfg.set_value("ai", "guardian_voice_enabled", guardian_voice_enabled)
	cfg.set_value("ai", "fish_thought_voice_enabled", fish_thought_voice_enabled)
	cfg.set_value("ai", "guardian_custom_gguf_path", guardian_custom_gguf_path)
	cfg.set_value("ai", "guardian_voice_explainer_seen", guardian_voice_explainer_seen)
	cfg.set_value("ai", "sentience_voice_off", sentience_voice_off)
	cfg.set_value("ai", "consciousness_workspace_enabled", consciousness_workspace_enabled)
	cfg.set_value("ai", "mind_brain_threads", mind_brain_threads)
	cfg.set_value("ai", "mind_cadence_hz", mind_cadence_hz)
	cfg.set_value("ai", "consciousness_writeback_enabled", consciousness_writeback_enabled)
	cfg.set_value("ai", "consciousness_stream_enabled", consciousness_stream_enabled)
	cfg.set_value("ai", "consciousness_active_inference", consciousness_active_inference)
	cfg.set_value("ai", "episodic_quant_8bit", episodic_quant_8bit)
	cfg.set_value("ai", "felt_self_enabled", felt_self_enabled)
	cfg.set_value("ai", "delta_g_overlay_enabled", delta_g_overlay_enabled)
	cfg.set_value("ai", "keeper_ears_enabled", keeper_ears_enabled)
	cfg.set_value("ai", "keeper_gaze_enabled", keeper_gaze_enabled)
	cfg.set_value("ai", "keeper_mic_enabled", keeper_mic_enabled)
	cfg.set_value("ai", "voice_language", voice_language)
	cfg.set_value("ai", "mind_system_version_seen", mind_system_version_seen)
	return cfg


func _current_save_path() -> String:
	var saves := get_node_or_null("/root/TankSaves")
	if saves == null:
		return LEGACY_SAVE_PATH
	return saves.config_path(int(saves.active_slot))


func load_from_disk() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(_current_save_path())
	if err != OK:
		# Fallback: legacy single-file path (in case TankSaves hasn't migrated
		# yet — shouldn't happen in normal flow because autoloads load in
		# declaration order, but cheap safety net).
		err = cfg.load(LEGACY_SAVE_PATH)
		if err != OK:
			return
	tank_half_w = cfg.get_value("tank", "half_w", tank_half_w)
	tank_half_d = cfg.get_value("tank", "half_d", tank_half_d)
	tank_height = cfg.get_value("tank", "height", tank_height)
	var ref_dims: Variant = cfg.get_value("tank", "stocking_ref_dims", Vector3.ZERO)
	stocking_ref_dims = ref_dims if ref_dims is Vector3 else Vector3.ZERO
	tank_shape = cfg.get_value("tank", "shape", tank_shape)
	vessel_preset = cfg.get_value("tank", "vessel_preset", vessel_preset)
	# Legacy saves used "sphere" for the vertical cylinder tank.
	if tank_shape == "sphere" and not cfg.get_value("tank", "dome", false):
		tank_shape = "cylinder"
	# Population budget. Ranges match the Settings sliders so a hand-edited
	# ini can't hand the sim a cap of -1 or a density of 40.
	density_budget = clampf(
		float(cfg.get_value("population", "density_budget", density_budget)), 0.35, 1.60)
	pop_scale_with_tank = SaveHelpers._flag(cfg.get_value("population", "scale_with_tank", pop_scale_with_tank), pop_scale_with_tank)
	pop_cap_fish = _load_pop_cap(cfg, "cap_fish", "fish", pop_cap_fish)
	pop_cap_snail = _load_pop_cap(cfg, "cap_snail", "snail", pop_cap_snail)
	pop_cap_shrimp = _load_pop_cap(cfg, "cap_shrimp", "shrimp", pop_cap_shrimp)
	pop_cap_plant = _load_pop_cap(cfg, "cap_plant", "plant", pop_cap_plant)
	pop_cap_floater = _load_pop_cap(cfg, "cap_floater", "floater", pop_cap_floater)
	pop_cap_microfauna = _load_pop_cap(
		cfg, "cap_microfauna", "microfauna", pop_cap_microfauna)
	light_energy = cfg.get_value("light", "energy", light_energy)
	light_yaw = cfg.get_value("light", "yaw", light_yaw)
	light_pitch = cfg.get_value("light", "pitch", light_pitch)
	light_warmth = cfg.get_value("light", "warmth", light_warmth)
	light_fixture = cfg.get_value("light", "fixture", light_fixture)
	equipment_in_frame = SaveHelpers._flag(cfg.get_value("light", "equipment_in_frame", equipment_in_frame), equipment_in_frame)
	light_height = cfg.get_value("light", "height", light_height)
	light_size = cfg.get_value("light", "size", light_size)
	light_volumetric = cfg.get_value("light", "volumetric", light_volumetric)
	wood_form = String(cfg.get_value("tank", "wood_form", wood_form))
	plant_establish_scale = cfg.get_value("plants", "establish_scale", plant_establish_scale)
	room_darkness = cfg.get_value("light", "room_darkness", room_darkness)
	tank_glow = cfg.get_value("light", "tank_glow", tank_glow)
	spot_angle_deg = cfg.get_value("light", "spot_angle_deg", spot_angle_deg)
	spot_attenuation = cfg.get_value("light", "spot_attenuation", spot_attenuation)
	spot_offset_x = cfg.get_value("light", "spot_offset_x", spot_offset_x)
	spot_offset_z = cfg.get_value("light", "spot_offset_z", spot_offset_z)
	spot_tilt_deg = cfg.get_value("light", "spot_tilt_deg", spot_tilt_deg)
	spot_yaw_deg = cfg.get_value("light", "spot_yaw_deg", spot_yaw_deg)
	spot_aim_x = cfg.get_value("light", "spot_aim_x", spot_aim_x)
	spot_aim_z = cfg.get_value("light", "spot_aim_z", spot_aim_z)
	spot_shadows = cfg.get_value("light", "spot_shadows", spot_shadows)
	beam_strength = cfg.get_value("light", "beam_strength", beam_strength)
	light_caustics = cfg.get_value("light", "caustics", light_caustics)
	tank_lights_on = cfg.get_value("light", "tank_on", tank_lights_on)
	var fixture_default: bool = false if cfg.has_section_key("light", "tank_on") else true
	fixture_follow_day_cycle = SaveHelpers._flag(cfg.get_value("light", "fixture_follow_day_cycle",
		fixture_default), fixture_default)
	heater_enabled = cfg.get_value("light", "heater_enabled", heater_enabled)
	light_master_enabled = cfg.get_value("light", "master_enabled", light_master_enabled)
	day_cycle_enabled = SaveHelpers._flag(
		cfg.get_value("light", "day_cycle_enabled", day_cycle_enabled), day_cycle_enabled)
	day_follows_clock = SaveHelpers._flag(cfg.get_value("light", "follows_clock", day_follows_clock), day_follows_clock)
	season_hemisphere = int(cfg.get_value("light", "season_hemisphere", season_hemisphere))
	season_pin = String(cfg.get_value("light", "season_pin", season_pin))
	calendar_enabled = SaveHelpers._flag(cfg.get_value("light", "calendar", calendar_enabled), calendar_enabled)
	winter_lights = SaveHelpers._flag(cfg.get_value("light", "winter_lights", winter_lights), winter_lights)
	keeper_birthday = String(cfg.get_value("light", "keeper_birthday", keeper_birthday))
	# New split intensity/warmth. Defaults fall back to legacy light_energy
	# /light_warmth so saved tanks from before the split keep their look.
	global_intensity = cfg.get_value("light", "global_intensity", light_energy)
	global_warmth = cfg.get_value("light", "global_warmth", light_warmth)
	tank_fixture_intensity = cfg.get_value("light", "tank_fixture_intensity", light_energy)
	var fix_rgb: Array = cfg.get_value("light", "tank_fixture_color",
		[tank_fixture_color.r, tank_fixture_color.g, tank_fixture_color.b])
	if fix_rgb.size() >= 3:
		tank_fixture_color = Color(float(fix_rgb[0]), float(fix_rgb[1]), float(fix_rgb[2]))
	day_length_s = cfg.get_value("light", "day_length_s", day_length_s)
	sunset_drama = cfg.get_value("light", "sunset_drama", sunset_drama)
	moonlight_enabled = cfg.get_value("light", "moonlight_enabled", moonlight_enabled)
	backlight_enabled = SaveHelpers._flag(cfg.get_value("light", "backlight_enabled", backlight_enabled), backlight_enabled)
	backlight_intensity = float(cfg.get_value("light", "backlight_intensity", backlight_intensity))
	var bl_rgb: Array = cfg.get_value("light", "backlight_color",
		[backlight_color.r, backlight_color.g, backlight_color.b])
	if bl_rgb.size() >= 3:
		backlight_color = Color(float(bl_rgb[0]), float(bl_rgb[1]), float(bl_rgb[2]))
	var lt_rgb: Array = cfg.get_value("light", "light_tint_rgb",
		[light_tint_rgb.r, light_tint_rgb.g, light_tint_rgb.b])
	if lt_rgb.size() >= 3:
		light_tint_rgb = Color(float(lt_rgb[0]), float(lt_rgb[1]), float(lt_rgb[2]))
	moonlight_intensity = cfg.get_value("light", "moonlight_intensity", moonlight_intensity)
	var moon_rgb: Array = cfg.get_value("light", "moonlight_color",
		[moonlight_color.r, moonlight_color.g, moonlight_color.b])
	if moon_rgb.size() >= 3:
		moonlight_color = Color(float(moon_rgb[0]), float(moon_rgb[1]), float(moon_rgb[2]))
	accent1_enabled = cfg.get_value("light", "accent1_enabled", accent1_enabled)
	accent1_intensity = cfg.get_value("light", "accent1_intensity", accent1_intensity)
	var a1_rgb: Array = cfg.get_value("light", "accent1_color",
		[accent1_color.r, accent1_color.g, accent1_color.b])
	if a1_rgb.size() >= 3:
		accent1_color = Color(float(a1_rgb[0]), float(a1_rgb[1]), float(a1_rgb[2]))
	accent2_enabled = cfg.get_value("light", "accent2_enabled", accent2_enabled)
	accent2_intensity = cfg.get_value("light", "accent2_intensity", accent2_intensity)
	var a2_rgb: Array = cfg.get_value("light", "accent2_color",
		[accent2_color.r, accent2_color.g, accent2_color.b])
	if a2_rgb.size() >= 3:
		accent2_color = Color(float(a2_rgb[0]), float(a2_rgb[1]), float(a2_rgb[2]))
	pp_vignette_strength = cfg.get_value("light", "pp_vignette_strength", pp_vignette_strength)
	pp_vignette_falloff = cfg.get_value("light", "pp_vignette_falloff", pp_vignette_falloff)
	pp_bloom_threshold = cfg.get_value("light", "pp_bloom_threshold", pp_bloom_threshold)
	pp_bloom_strength = cfg.get_value("light", "pp_bloom_strength", pp_bloom_strength)
	ambient_floor = cfg.get_value("light", "ambient_floor", ambient_floor)
	biolum_multiplier = cfg.get_value("light", "biolum_multiplier", biolum_multiplier)
	caustic_intensity_user = cfg.get_value("light", "caustic_intensity_user", caustic_intensity_user)
	tod_use_overrides = cfg.get_value("light", "tod_use_overrides", tod_use_overrides)
	var _read_color := func(key: String, fallback: Color) -> Color:
		var arr: Array = cfg.get_value("light", key, [fallback.r, fallback.g, fallback.b])
		if arr.size() >= 3:
			return Color(float(arr[0]), float(arr[1]), float(arr[2]))
		return fallback
	tod_dawn_color = _read_color.call("tod_dawn_color", tod_dawn_color)
	tod_day_color = _read_color.call("tod_day_color", tod_day_color)
	tod_dusk_color = _read_color.call("tod_dusk_color", tod_dusk_color)
	tod_night_color = _read_color.call("tod_night_color", tod_night_color)
	lighting_preset = cfg.get_value("light", "preset", lighting_preset)
	music_enabled = cfg.get_value("music", "enabled", music_enabled)
	music_volume = cfg.get_value("music", "volume", music_volume)
	music_complexity = cfg.get_value("music", "complexity", music_complexity)
	music_ambient_enabled = cfg.get_value("music", "ambient_enabled", music_ambient_enabled)
	music_events_enabled = cfg.get_value("music", "events_enabled", music_events_enabled)
	music_environment_enabled = cfg.get_value("music", "environment_enabled", music_environment_enabled)
	room_tone_enabled = SaveHelpers._flag(cfg.get_value("music", "room_tone", room_tone_enabled), room_tone_enabled)
	music_visual_beat = SaveHelpers._flag(cfg.get_value("music", "visual_beat", music_visual_beat), music_visual_beat)
	stir_with_drag = SaveHelpers._flag(cfg.get_value("camera", "stir_with_drag", stir_with_drag), stir_with_drag)
	stir_easy = SaveHelpers._flag(cfg.get_value("camera", "stir_easy", stir_easy), stir_easy)
	calm_mode = SaveHelpers._flag(cfg.get_value("accessibility", "calm_mode", calm_mode), calm_mode)
	high_contrast = SaveHelpers._flag(cfg.get_value("accessibility", "high_contrast", high_contrast), high_contrast)
	minimal_hud = SaveHelpers._flag(cfg.get_value("accessibility", "minimal_hud", minimal_hud), minimal_hud)
	memorial_stones = String(cfg.get_value("moments", "memorial_stones", memorial_stones))
	album_first = String(cfg.get_value("moments", "album_first", album_first))
	moments_camera = SaveHelpers._flag(cfg.get_value("camera", "moments_camera", moments_camera), moments_camera)
	moment_flags = String(cfg.get_value("moments", "flags", moment_flags))
	moment_before = String(cfg.get_value("moments", "before", moment_before))
	music_event_volume = cfg.get_value("music", "event_volume", music_event_volume)
	music_reactivity = cfg.get_value("music", "reactivity", music_reactivity)
	music_showiness = cfg.get_value("music", "showiness", music_showiness)
	music_dance_style = String(cfg.get_value("music", "dance_style", music_dance_style))
	music_mood = cfg.get_value("music", "mood", music_mood)
	music_style = cfg.get_value("music", "style", music_style)
	music_simple_bed = cfg.get_value("music", "simple_bed", music_simple_bed)
	music_energy = cfg.get_value("music", "energy", music_energy)
	music_coupling_floor = cfg.get_value("music", "coupling_floor", music_coupling_floor)
	music_smooth_rate = cfg.get_value("music", "smooth_rate", music_smooth_rate)
	music_phrase_churn = cfg.get_value("music", "phrase_churn", music_phrase_churn)
	music_tempo_follow = cfg.get_value("music", "tempo_follow", music_tempo_follow)
	music_kick_mix = cfg.get_value("music", "kick_mix", music_kick_mix)
	music_bass_mix = cfg.get_value("music", "bass_mix", music_bass_mix)
	music_arp_mix = cfg.get_value("music", "arp_mix", music_arp_mix)
	music_pad_mix = cfg.get_value("music", "pad_mix", music_pad_mix)
	music_hat_mix = cfg.get_value("music", "hat_mix", music_hat_mix)
	music_sidechain = cfg.get_value("music", "sidechain", music_sidechain)
	music_filter_open = cfg.get_value("music", "filter_open", music_filter_open)
	music_delay_amount = cfg.get_value("music", "delay_amount", music_delay_amount)
	music_accent_density = cfg.get_value("music", "accent_density", music_accent_density)
	music_influence_fish = cfg.get_value("music", "influence_fish", music_influence_fish)
	music_influence_plants = cfg.get_value("music", "influence_plants", music_influence_plants)
	music_influence_bloom = cfg.get_value("music", "influence_bloom", music_influence_bloom)
	music_influence_o2 = cfg.get_value("music", "influence_o2", music_influence_o2)
	music_influence_day = cfg.get_value("music", "influence_day", music_influence_day)
	music_influence_aeration = cfg.get_value("music", "influence_aeration", music_influence_aeration)
	music_influence_biomass = cfg.get_value("music", "influence_biomass", music_influence_biomass)
	music_seed = int(cfg.get_value("music", "seed", music_seed))
	music_phrase_form = String(cfg.get_value("music", "phrase_form", music_phrase_form))
	music_scale = String(cfg.get_value("music", "scale", music_scale))
	music_persona = String(cfg.get_value("music", "persona", music_persona))
	music_drop_intensity = cfg.get_value("music", "drop_intensity", music_drop_intensity)
	music_breakdown_depth = cfg.get_value("music", "breakdown_depth", music_breakdown_depth)
	music_lead_mix = cfg.get_value("music", "lead_mix", music_lead_mix)
	music_lead_detune = cfg.get_value("music", "lead_detune", music_lead_detune)
	music_vinyl_crackle = cfg.get_value("music", "vinyl_crackle", music_vinyl_crackle)
	music_tape_wow = cfg.get_value("music", "tape_wow", music_tape_wow)
	music_jazziness = cfg.get_value("music", "jazziness", music_jazziness)
	music_swing = cfg.get_value("music", "swing", music_swing)
	music_offbeat_hat = cfg.get_value("music", "offbeat_hat", music_offbeat_hat)
	music_reverb_send = cfg.get_value("music", "reverb_send", music_reverb_send)
	music_humanize = cfg.get_value("music", "humanize", music_humanize)
	music_species_palette = cfg.get_value("music", "species_palette", music_species_palette)
	music_sub_bass_mix = cfg.get_value("music", "sub_bass_mix", music_sub_bass_mix)
	music_offbeat_bass_mix = cfg.get_value("music", "offbeat_bass_mix", music_offbeat_bass_mix)
	music_granular_pad = cfg.get_value("music", "granular_pad", music_granular_pad)
	music_vocoder_pad = cfg.get_value("music", "vocoder_pad", music_vocoder_pad)
	music_shaker_mix = cfg.get_value("music", "shaker_mix", music_shaker_mix)
	music_clap_mix = cfg.get_value("music", "clap_mix", music_clap_mix)
	music_build_drama = cfg.get_value("music", "build_drama", music_build_drama)
	music_bitcrush_algae = cfg.get_value("music", "bitcrush_algae", music_bitcrush_algae)
	music_bass_grit = cfg.get_value("music", "bass_grit", music_bass_grit)
	music_pump_gate = cfg.get_value("music", "pump_gate", music_pump_gate)
	music_key_mod = cfg.get_value("music", "key_mod", music_key_mod)
	music_breathe_lfo = cfg.get_value("music", "breathe_lfo", music_breathe_lfo)
	if int(cfg.get_value("music", "lofi_rev", 0)) < MUSIC_LOFI_REV:
		_migrate_music_lofi_defaults()
	music_sync_enabled = cfg.get_value("music_sync", "enabled", music_sync_enabled)
	music_sync_intensity = cfg.get_value("music_sync", "intensity", music_sync_intensity)
	music_sync_latency_ms = float(cfg.get_value("music_sync", "latency_ms", music_sync_latency_ms))
	music_sync_fish = cfg.get_value("music_sync", "fish", music_sync_fish)
	music_sync_lights = cfg.get_value("music_sync", "lights", music_sync_lights)
	music_sync_color = cfg.get_value("music_sync", "color", music_sync_color)
	music_sync_plants = cfg.get_value("music_sync", "plants", music_sync_plants)
	music_sync_bubbles = cfg.get_value("music_sync", "bubbles", music_sync_bubbles)
	spotify_client_id = String(cfg.get_value("music_sync", "spotify_client_id", spotify_client_id))
	spotify_client_secret = String(cfg.get_value("music_sync", "spotify_client_secret", spotify_client_secret))
	music_sync_last_track_id = String(cfg.get_value("music_sync", "last_track_id", music_sync_last_track_id))
	environment_preset = cfg.get_value("environment", "preset", environment_preset)
	window_weather = String(cfg.get_value("environment", "window_weather", window_weather))
	tank_background = String(cfg.get_value("environment", "tank_background", tank_background))
	substrate_type = cfg.get_value("substrate", "type", substrate_type)
	rebuild_terrain_on_load = cfg.get_value("substrate", "rebuild_terrain", rebuild_terrain_on_load)
	aeration_type = cfg.get_value("aeration", "type", aeration_type)
	lily_pipes = SaveHelpers._flag(cfg.get_value("aeration", "lily_pipes", lily_pipes), lily_pipes)
	smart_air_enabled = cfg.get_value("aeration", "smart_air", smart_air_enabled)
	aeration_strength = cfg.get_value("aeration", "strength", aeration_strength)
	aeration_x_frac = cfg.get_value("aeration", "x_frac", aeration_x_frac)
	auto_respawn_fauna = cfg.get_value("fauna", "auto_respawn", auto_respawn_fauna)
	auto_feed_fauna = cfg.get_value("fauna", "auto_feed", auto_feed_fauna)
	cycle_start_mode = cfg.get_value("ecology", "cycle_start_mode", cycle_start_mode)
	plant_youth_scale = cfg.get_value("ecology", "plant_youth_scale", plant_youth_scale)
	debug_growth_logging = not not cfg.get_value("ecology", "debug_growth_logging", debug_growth_logging)
	plant_limit_overlay = not not cfg.get_value("ecology", "plant_limit_overlay", plant_limit_overlay)
	if cycle_start_mode == "established":
		start_matured = true
	fauna_schooling_mult = cfg.get_value("fauna", "schooling_mult", fauna_schooling_mult)
	fauna_separation_mult = cfg.get_value("fauna", "separation_mult", fauna_separation_mult)
	fauna_wander_mult = cfg.get_value("fauna", "wander_mult", fauna_wander_mult)
	fauna_speed_mult = cfg.get_value("fauna", "speed_mult", fauna_speed_mult)
	fauna_school_pulse_enabled = cfg.get_value("fauna", "school_pulse_enabled", fauna_school_pulse_enabled)
	fauna_school_pulse_amplitude = cfg.get_value("fauna", "school_pulse_amplitude", fauna_school_pulse_amplitude)
	fauna_mourning_enabled = cfg.get_value("fauna", "mourning_enabled", fauna_mourning_enabled)
	fauna_player_glance_enabled = cfg.get_value("fauna", "player_glance_enabled", fauna_player_glance_enabled)
	motion_n_topo = int(cfg.get_value("motion", "n_topo", motion_n_topo))
	motion_wave_speed = float(cfg.get_value("motion", "wave_speed", motion_wave_speed))
	motion_flank_bias = float(cfg.get_value("motion", "flank_bias", motion_flank_bias))
	motion_agitation_decay = float(cfg.get_value("motion", "agitation_decay", motion_agitation_decay))
	motion_propagation_blend = float(cfg.get_value("motion", "propagation_blend", motion_propagation_blend))
	tank_preset = cfg.get_value("preset", "tank", tank_preset)
	custom_glassdart_count = cfg.get_value("preset", "glassdarts", custom_glassdart_count)
	custom_mudsifter_count = cfg.get_value("preset", "mudsifters", custom_mudsifter_count)
	custom_shrimp_count = cfg.get_value("preset", "shrimp", custom_shrimp_count)
	render_width = cfg.get_value("render", "width", render_width)
	render_height = cfg.get_value("render", "height", render_height)
	dither_strength = cfg.get_value("render", "dither", dither_strength)
	water_extinction = clampf(
		float(cfg.get_value("render", "water_extinction", water_extinction)), 0.0, 1.5)
	dither_region_aware = cfg.get_value("render", "dither_region_aware", dither_region_aware)
	dither_world_lock = cfg.get_value("render", "dither_world_lock", dither_world_lock)
	blue_noise_amount = cfg.get_value("render", "blue_noise_amount", blue_noise_amount)
	room_dither_scale = float(cfg.get_value("render", "room_dither_scale", room_dither_scale))
	reduced_motion = cfg.get_value("render", "reduced_motion", reduced_motion)
	quiet_magic = SaveHelpers._flag(cfg.get_value("render", "quiet_magic", quiet_magic), quiet_magic)
	particle_scale = float(cfg.get_value("render", "particle_scale", particle_scale))
	crystal_glass = SaveHelpers._flag(cfg.get_value("render", "crystal_glass", crystal_glass), crystal_glass)
	acrylic_tank = SaveHelpers._flag(cfg.get_value("render", "acrylic_tank", acrylic_tank), acrylic_tank)
	glass_reflection = clampf(float(cfg.get_value("render", "glass_reflection", glass_reflection)), 0.0, 1.5)
	keeper_reflection = SaveHelpers._flag(cfg.get_value("render", "keeper_reflection", keeper_reflection), keeper_reflection)
	ui_font_scale = cfg.get_value("render", "ui_font_scale", ui_font_scale)
	locale = String(cfg.get_value("ui", "locale", locale))
	settings_mode = String(cfg.get_value("ui", "settings_mode", settings_mode))
	shader_perf_tier = int(cfg.get_value("render", "shader_perf_tier", shader_perf_tier))
	var default_form_detail: int = clampi(2 - shader_perf_tier, 0, 2)
	form_detail = clampi(int(cfg.get_value("render", "form_detail", default_form_detail)), 0, 2)
	palette_bank_lock = cfg.get_value("render", "palette_bank_lock", palette_bank_lock)
	palette_lock = float(cfg.get_value("render", "palette_lock", palette_lock))
	light_shaping = float(cfg.get_value("render", "light_shaping", light_shaping))
	depth_legibility = float(cfg.get_value("render", "depth_legibility", depth_legibility))
	outline_strength = cfg.get_value("render", "outline_strength", outline_strength)
	creature_outline_strength = cfg.get_value("render", "creature_outline_strength", creature_outline_strength)
	crt_strength = cfg.get_value("render", "crt_strength", crt_strength)
	display_fxaa = float(cfg.get_value("render", "display_fxaa", display_fxaa))
	display_deband = float(cfg.get_value("render", "display_deband", display_deband))
	experimental_visuals = cfg.get_value("render", "experimental_visuals", experimental_visuals)
	pixel_purity = cfg.get_value("render", "pixel_purity", pixel_purity)
	colorblind_palette = String(cfg.get_value("render", "colorblind_palette", colorblind_palette))
	duotone_mode = String(cfg.get_value("render", "duotone_mode", duotone_mode))
	duotone_levels = int(cfg.get_value("render", "duotone_levels", duotone_levels))
	beauty_defaults_applied = cfg.get_value("render", "beauty_defaults_applied", beauty_defaults_applied)
	film_grain_strength = float(cfg.get_value("render", "film_grain_strength", film_grain_strength))
	selective_glow_strength = float(cfg.get_value("render", "selective_glow_strength", selective_glow_strength))
	crt_mode = float(cfg.get_value("render", "crt_mode", crt_mode))
	crt_curve = float(cfg.get_value("render", "crt_curve", crt_curve))
	phosphor_bloom = float(cfg.get_value("render", "phosphor_bloom", phosphor_bloom))
	display_bezel = float(cfg.get_value("render", "display_bezel", display_bezel))
	display_mode = float(cfg.get_value("render", "display_mode", display_mode))
	photo_mode_enhanced = cfg.get_value("render", "photo_mode_enhanced", photo_mode_enhanced)
	start_matured = cfg.get_value("render", "start_matured", start_matured)
	integer_upscale = cfg.get_value("render", "integer_upscale", integer_upscale)
	upscale_mode = String(cfg.get_value("render", "upscale_mode", upscale_mode))
	paper_finish = SaveHelpers._flag(cfg.get_value("render", "paper_finish", paper_finish), paper_finish)
	pixel_pigment = float(cfg.get_value("render", "pixel_pigment", pixel_pigment))
	pixel_style = String(cfg.get_value("render", "pixel_style", pixel_style))
	water_palette_cycle = SaveHelpers._flag(cfg.get_value("render", "water_palette_cycle", water_palette_cycle), water_palette_cycle)
	cool_shadows = SaveHelpers._flag(cfg.get_value("render", "cool_shadows", cool_shadows), cool_shadows)
	palette_name = String(cfg.get_value("render", "palette_name", palette_name))
	render_look = _RenderLook.resolve_id(String(cfg.get_value("render", "look", render_look)))
	water_preset = String(cfg.get_value("water", "preset", water_preset))
	water_shallow = cfg.get_value("water", "custom_shallow", water_shallow)
	water_deep = cfg.get_value("water", "custom_deep", water_deep)
	water_clarity_bias = float(cfg.get_value("water", "clarity_bias", water_clarity_bias))
	water_wave_scale = float(cfg.get_value("water", "wave_scale", water_wave_scale))
	water_sparkle_scale = float(cfg.get_value("water", "sparkle_scale", water_sparkle_scale))
	quantize_vibrance = float(cfg.get_value("render", "quantize_vibrance", quantize_vibrance))
	quantize_chroma_weight = float(cfg.get_value("render", "quantize_chroma_weight", quantize_chroma_weight))
	bank_soft_penalty = float(cfg.get_value("render", "bank_soft_penalty", bank_soft_penalty))
	tint_water_keep = float(cfg.get_value("render", "tint_water_keep", tint_water_keep))
	outline_subject_bias = float(cfg.get_value("render", "outline_subject_bias", outline_subject_bias))
	dither_substrate_coarse = float(cfg.get_value("render", "dither_substrate_coarse", dither_substrate_coarse))
	dither_pattern = int(cfg.get_value("render", "dither_pattern", dither_pattern))
	dither_pattern_water = int(cfg.get_value("render", "dither_pattern_water", dither_pattern_water))
	dither_pattern_substrate = int(cfg.get_value("render", "dither_pattern_substrate", dither_pattern_substrate))
	dither_pattern_room = int(cfg.get_value("render", "dither_pattern_room", dither_pattern_room))
	dither_angle = float(cfg.get_value("render", "dither_angle", dither_angle))
	dither_flow = float(cfg.get_value("render", "dither_flow", dither_flow))
	highlight_rolloff = float(cfg.get_value("render", "highlight_rolloff", highlight_rolloff))
	dither_fauna = float(cfg.get_value("render", "dither_fauna", dither_fauna))
	dither_gradient_only = float(cfg.get_value("render", "dither_gradient_only", dither_gradient_only))
	dither_cell_user = float(cfg.get_value("render", "dither_cell_user", dither_cell_user))
	pixel_aspect = float(cfg.get_value("render", "pixel_aspect", pixel_aspect))
	outline_color_mode = float(cfg.get_value("render", "outline_color_mode", outline_color_mode))
	outline_selout = float(cfg.get_value("render", "outline_selout", outline_selout))
	outline_exterior = float(cfg.get_value("render", "outline_exterior", outline_exterior))
	outline_haze = float(cfg.get_value("render", "outline_haze", outline_haze))
	glow_outline = float(cfg.get_value("render", "glow_outline", glow_outline))
	depth_fog_bands = float(cfg.get_value("render", "depth_fog_bands", depth_fog_bands))
	depth_fog_band_count = float(cfg.get_value("render", "depth_fog_band_count", depth_fog_band_count))
	beam_posterize = float(cfg.get_value("render", "beam_posterize", beam_posterize))
	caustic_pixel = float(cfg.get_value("render", "caustic_pixel", caustic_pixel))
	sparkle_pixels = float(cfg.get_value("render", "sparkle_pixels", sparkle_pixels))
	dither_animate = float(cfg.get_value("render", "dither_animate", dither_animate))
	pixel_anim_fps = float(cfg.get_value("render", "pixel_anim_fps", pixel_anim_fps))
	caustic_step = float(cfg.get_value("render", "caustic_step", caustic_step))
	palette_limit = int(cfg.get_value("render", "palette_limit", palette_limit))
	plant_outline_strength = float(cfg.get_value("render", "plant_outline_strength", plant_outline_strength))
	hardscape_outline_strength = float(cfg.get_value("render", "hardscape_outline_strength", hardscape_outline_strength))
	outline_px = float(cfg.get_value("render", "outline_px", outline_px))
	outline_drop = float(cfg.get_value("render", "outline_drop", outline_drop))
	outline_debug = float(cfg.get_value("render", "outline_debug", outline_debug))
	night_palette_scale = float(cfg.get_value("render", "night_palette_scale", night_palette_scale))
	vignette_letterbox = float(cfg.get_value("render", "vignette_letterbox", vignette_letterbox))
	film_grain_size = float(cfg.get_value("render", "film_grain_size", film_grain_size))
	dither_shadows_only = float(cfg.get_value("render", "dither_shadows_only", dither_shadows_only))
	_read_look_params(cfg)
	pixel_snap_camera = cfg.get_value("render", "pixel_snap_camera", pixel_snap_camera)
	follow_depth_of_field = cfg.get_value("render", "follow_depth_of_field", follow_depth_of_field)
	idle_cinema_tour = cfg.get_value("camera", "idle_cinema_tour", idle_cinema_tour)
	follow_dof_blur_strength = float(cfg.get_value("render", "follow_dof_blur_strength", follow_dof_blur_strength))
	follow_dof_far_softness = float(cfg.get_value("render", "follow_dof_far_softness", follow_dof_far_softness))
	follow_dof_near_softness = float(cfg.get_value("render", "follow_dof_near_softness", follow_dof_near_softness))
	follow_dof_focus_margin = float(cfg.get_value("render", "follow_dof_focus_margin", follow_dof_focus_margin))
	follow_dof_near_enabled = SaveHelpers._flag(cfg.get_value("render", "follow_dof_near_enabled", follow_dof_near_enabled), follow_dof_near_enabled)
	tank_room_dof = SaveHelpers._flag(cfg.get_value("render", "tank_room_dof", tank_room_dof), tank_room_dof)
	tank_room_dof_blur = float(cfg.get_value("render", "tank_room_dof_blur", tank_room_dof_blur))
	palette_count_debug = SaveHelpers._flag(cfg.get_value("render", "palette_count_debug", palette_count_debug), palette_count_debug)
	adaptive_quality = cfg.get_value("render", "adaptive_quality", adaptive_quality)
	adaptive_quality_target_fps = cfg.get_value("render", "adaptive_quality_target_fps", adaptive_quality_target_fps)
	palette_enabled = cfg.get_value("render", "palette_enabled", palette_enabled)
	fog_density = cfg.get_value("render", "fog_density", fog_density)
	fog_anisotropy = cfg.get_value("render", "fog_anisotropy", fog_anisotropy)
	fog_ambient_inject = cfg.get_value("render", "fog_ambient_inject", fog_ambient_inject)
	material_hue_shift = cfg.get_value("material", "hue_shift", material_hue_shift)
	material_saturation = cfg.get_value("material", "saturation", material_saturation)
	material_warmth = cfg.get_value("material", "warmth", material_warmth)
	material_value = cfg.get_value("material", "value", material_value)
	material_weight_fauna = cfg.get_value("material", "weight_fauna", material_weight_fauna)
	material_weight_foliage = cfg.get_value("material", "weight_foliage", material_weight_foliage)
	material_weight_substrate = cfg.get_value("material", "weight_substrate", material_weight_substrate)
	material_weight_hardscape = cfg.get_value("material", "weight_hardscape", material_weight_hardscape)
	material_weight_water = cfg.get_value("material", "weight_water", material_weight_water)
	camera_fov = cfg.get_value("render", "fov", camera_fov)
	msaa = cfg.get_value("render", "msaa", msaa)
	# Metal + MSAA corrupts MultiMesh — never persist On on macOS.
	if OS.get_name() == "macOS":
		msaa = 0
		creature_outline_strength = minf(float(creature_outline_strength), 0.38)
		if float(display_fxaa) < 0.05:
			display_fxaa = 0.45
		if float(display_deband) < 0.05:
			display_deband = 0.35
	camera_state_saved = cfg.get_value("camera", "saved", false)
	camera_yaw = cfg.get_value("camera", "yaw", camera_yaw)
	camera_pitch = cfg.get_value("camera", "pitch", camera_pitch)
	camera_radius = cfg.get_value("camera", "radius", camera_radius)
	camera_target_x = cfg.get_value("camera", "target_x", camera_target_x)
	camera_target_y = cfg.get_value("camera", "target_y", camera_target_y)
	camera_target_z = cfg.get_value("camera", "target_z", camera_target_z)
	fps_cap = cfg.get_value("mobile", "fps_cap", fps_cap)
	battery_saver = cfg.get_value("mobile", "battery_saver", battery_saver)
	camera_view_slot_a = cfg.get_value("camera", "view_slot_a", camera_view_slot_a)
	camera_view_slot_b = cfg.get_value("camera", "view_slot_b", camera_view_slot_b)
	camera_view_slot_c = cfg.get_value("camera", "view_slot_c", camera_view_slot_c)
	device_tier = cfg.get_value("mobile", "device_tier", device_tier)
	tutorial_seen = cfg.get_value("mobile", "tutorial_seen", tutorial_seen)
	walkthrough_step = int(cfg.get_value("onboarding", "walkthrough_step", walkthrough_step))
	walkthrough_completed = cfg.get_value("onboarding", "walkthrough_completed", walkthrough_completed)
	walkthrough_scenario_preset = String(cfg.get_value("onboarding", "walkthrough_scenario_preset", walkthrough_scenario_preset))
	scenario_template_id = String(cfg.get_value("onboarding", "scenario_template_id", scenario_template_id))
	last_quit_unix = cfg.get_value("mobile", "last_quit_unix", last_quit_unix)
	guardian_mind_consent = String(cfg.get_value("mobile", "guardian_mind_consent", guardian_mind_consent))
	guardian_mind_info_seen = cfg.get_value("mobile", "guardian_mind_info_seen", guardian_mind_info_seen)
	new_tank_fit = cfg.get_value("mobile", "new_tank_fit", new_tank_fit)
	co2_level = cfg.get_value("plants", "co2_level", co2_level)
	light_spectrum = cfg.get_value("plants", "light_spectrum", light_spectrum)
	ai_enabled = cfg.get_value("ai", "enabled", ai_enabled)
	ai_endpoint = cfg.get_value("ai", "endpoint", ai_endpoint)
	ai_model = cfg.get_value("ai", "model", ai_model)
	ai_naming_theme = cfg.get_value("ai", "naming_theme", ai_naming_theme)
	ai_chronicle = cfg.get_value("ai", "chronicle", ai_chronicle)
	ai_onboarding_seen = cfg.get_value("ai", "onboarding_seen", ai_onboarding_seen)
	ai_embedded_enabled = cfg.get_value("ai", "embedded_enabled", ai_embedded_enabled)
	ai_embedded_endpoint = cfg.get_value("ai", "embedded_endpoint", ai_embedded_endpoint)
	ai_embedded_model = cfg.get_value("ai", "embedded_model", ai_embedded_model)
	guardian_voice_enabled = cfg.get_value("ai", "guardian_voice_enabled", guardian_voice_enabled)
	fish_thought_voice_enabled = cfg.get_value("ai", "fish_thought_voice_enabled", fish_thought_voice_enabled)
	guardian_custom_gguf_path = String(cfg.get_value("ai", "guardian_custom_gguf_path", guardian_custom_gguf_path))
	guardian_voice_explainer_seen = cfg.get_value("ai", "guardian_voice_explainer_seen",
			guardian_voice_explainer_seen)
	sentience_voice_off = cfg.get_value("ai", "sentience_voice_off", sentience_voice_off)
	consciousness_workspace_enabled = cfg.get_value("ai", "consciousness_workspace_enabled",
			consciousness_workspace_enabled)
	mind_brain_threads = cfg.get_value("ai", "mind_brain_threads", mind_brain_threads)
	mind_cadence_hz = float(cfg.get_value("ai", "mind_cadence_hz", mind_cadence_hz))
	# 15 Hz was the old default (above the 10 Hz sim rate, so it silently meant
	# "every tick"); files saved with it get the new default.
	if is_equal_approx(mind_cadence_hz, 15.0):
		mind_cadence_hz = 5.0
	consciousness_writeback_enabled = cfg.get_value("ai", "consciousness_writeback_enabled",
			consciousness_writeback_enabled)
	consciousness_stream_enabled = cfg.get_value("ai", "consciousness_stream_enabled",
			consciousness_stream_enabled)
	consciousness_active_inference = cfg.get_value("ai", "consciousness_active_inference",
			consciousness_active_inference)
	episodic_quant_8bit = cfg.get_value("ai", "episodic_quant_8bit", episodic_quant_8bit)
	felt_self_enabled = cfg.get_value("ai", "felt_self_enabled", felt_self_enabled)
	delta_g_overlay_enabled = cfg.get_value("ai", "delta_g_overlay_enabled", delta_g_overlay_enabled)
	keeper_ears_enabled = cfg.get_value("ai", "keeper_ears_enabled", keeper_ears_enabled)
	keeper_gaze_enabled = cfg.get_value("ai", "keeper_gaze_enabled", keeper_gaze_enabled)
	keeper_mic_enabled = cfg.get_value("ai", "keeper_mic_enabled", keeper_mic_enabled)
	voice_language = String(cfg.get_value("ai", "voice_language", voice_language))
	mind_system_version_seen = int(cfg.get_value("ai", "mind_system_version_seen",
			mind_system_version_seen))
	_apply_battery_voice_defaults()
	_pair_environment_lighting_if_legacy()
	# Push the freshly-loaded AI settings into the live director (autoload
	# instantiated before us). Safe no-op if AIDirector autoload is missing.
	var ai := get_node_or_null("/root/AIDirector")
	if ai != null and ai.has_method("apply_config"):
		ai.apply_config({
			"ai_enabled": ai_enabled,
			"ai_endpoint": ai_endpoint,
			"ai_model": ai_model,
			"ai_naming_theme": ai_naming_theme,
			"ai_chronicle": ai_chronicle,
			"ai_embedded_enabled": ai_embedded_enabled,
			"ai_embedded_endpoint": ai_embedded_endpoint,
			"ai_embedded_model": ai_embedded_model,
			"guardian_voice_enabled": guardian_voice_enabled,
			"fish_thought_voice_enabled": fish_thought_voice_enabled,
			"sentience_voice_off": sentience_voice_off,
			"voice_language": voice_language,
		})


func _apply_battery_voice_defaults() -> void:
	# On battery saver, skip loading the heavy in-process tier (#94).
	# Template voice remains; player opts up when plugged in.
	if not battery_saver:
		return
	if sentience_voice_off:
		return
	# Do not force-disable saved preference — GuardianLlm checks battery at load time.


func effective_guardian_voice_enabled() -> bool:
	return guardian_voice_enabled and not sentience_voice_off


func effective_fish_thought_voice_enabled() -> bool:
	return fish_thought_voice_enabled and not sentience_voice_off


func _ready() -> void:
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_COALESCE_S
	_save_timer.timeout.connect(save_to_disk)
	add_child(_save_timer)
	load_from_disk()
	var Aesthetics := preload("res://scripts/aesthetics_runtime.gd")
	Aesthetics.apply_first_launch_defaults(self)


# Switch the live config to a different tank slot. Called by the menu when
# the player opens a tank — sets the active slot on TankSaves, then reloads
# all fields from that slot's config.cfg.
#
# Resets to script defaults BEFORE loading. Without this, opening a brand-new
# slot (no config.cfg yet) would leave the previous tank's fields in place —
# so the "new tank" the player just created would silently inherit the
# previous tank's preset, substrate, lighting, etc.
func switch_to_slot(slot: int) -> void:
	flush_pending_settings()
	var saves := get_node_or_null("/root/TankSaves")
	if saves != null:
		saves.set_active(slot)
	reset_to_defaults()
	load_from_disk()


# Reset every per-tank field back to the value declared at the top of this
# file. Used by switch_to_slot so a new slot doesn't inherit from the slot
# the player just left.
#
# Device-level fields (fps_cap, device_tier, tutorial_seen, last_quit_unix,
# guardian_mind_consent, guardian_mind_info_seen)
# are intentionally NOT reset — those reflect the device the user is on, not
# the tank they happen to be in.
func _write_look_params(cfg: ConfigFile) -> void:
	for look_id in render_look_params.keys():
		var bag: Variant = render_look_params[look_id]
		if not bag is Dictionary:
			continue
		var section := "look.%s" % String(look_id)
		for key in (bag as Dictionary).keys():
			cfg.set_value(section, String(key), (bag as Dictionary)[key])


func _read_look_params(cfg: ConfigFile) -> void:
	render_look_params = {}
	for section in cfg.get_sections():
		var sec := String(section)
		if not sec.begins_with("look."):
			continue
		var id := sec.substr(5)
		var bag: Dictionary = {}
		for key in cfg.get_section_keys(sec):
			bag[String(key)] = cfg.get_value(sec, key)
		render_look_params[id] = bag


func reset_to_defaults() -> void:
	# Tank shape + dimensions.
	tank_shape = "box"
	vessel_preset = "custom"
	tank_half_w = 8.0
	tank_half_d = 4.0
	tank_height = 7.0
	stocking_ref_dims = Vector3.ZERO
	apply_screen_fitted_dimensions()
	# Population budget.
	density_budget = 1.0
	pop_scale_with_tank = true
	pop_cap_fish = int(POP_CAP_DEFAULTS["fish"]["cap"])
	pop_cap_snail = int(POP_CAP_DEFAULTS["snail"]["cap"])
	pop_cap_shrimp = int(POP_CAP_DEFAULTS["shrimp"]["cap"])
	pop_cap_plant = int(POP_CAP_DEFAULTS["plant"]["cap"])
	pop_cap_floater = int(POP_CAP_DEFAULTS["floater"]["cap"])
	pop_cap_microfauna = int(POP_CAP_DEFAULTS["microfauna"]["cap"])
	# Lighting.
	light_energy = 0.5
	light_yaw = 0.5
	light_pitch = 0.3
	light_warmth = 0.6
	light_fixture = "bar"
	light_height = 1.4
	light_size = 0.75
	light_volumetric = true
	light_caustics = true
	tank_lights_on = true
	fixture_follow_day_cycle = true
	for rig_key in LIGHTING_RIG_DEFAULTS:
		set(rig_key, LIGHTING_RIG_DEFAULTS[rig_key])
	backlight_color = Color(1.0, 0.62, 0.28)
	heater_enabled = true
	light_master_enabled = true
	day_cycle_enabled = true
	day_follows_clock = false
	season_hemisphere = 1
	season_pin = "auto"
	calendar_enabled = true
	winter_lights = false
	keeper_birthday = ""
	global_intensity = 0.5
	global_warmth = 0.6
	tank_fixture_intensity = 0.5
	tank_fixture_color = Color(1.0, 0.95, 0.85)
	light_tint_rgb = Color(1.0, 1.0, 1.0)
	day_length_s = 360.0
	sunset_drama = 0.75
	moonlight_enabled = true
	moonlight_intensity = 0.4
	moonlight_color = Color(0.55, 0.70, 1.0)
	accent1_enabled = false
	accent1_intensity = 0.6
	accent1_color = Color(1.0, 0.45, 0.75)
	accent2_enabled = false
	accent2_intensity = 0.6
	accent2_color = Color(0.45, 0.85, 1.0)
	pp_vignette_strength = 0.24
	pp_vignette_falloff = 1.6
	pp_bloom_threshold = 0.72
	pp_bloom_strength = 0.68
	ambient_floor = 0.0
	biolum_multiplier = 1.0
	caustic_intensity_user = 1.0
	tod_use_overrides = false
	tod_dawn_color = Color(1.02, 0.88, 0.82)
	tod_day_color = Color(1.00, 1.00, 1.00)
	tod_dusk_color = Color(1.04, 0.82, 0.70)
	tod_night_color = Color(0.38, 0.42, 0.52)
	lighting_preset = "custom"
	music_enabled = true
	music_volume = 0.6
	music_complexity = 0.45
	music_ambient_enabled = true
	music_events_enabled = true
	music_environment_enabled = true
	room_tone_enabled = true
	music_visual_beat = true
	stir_with_drag = true
	stir_easy = false
	calm_mode = false
	high_contrast = false
	minimal_hud = false
	memorial_stones = ""
	album_first = ""
	moments_camera = true
	moment_flags = ""
	moment_before = ""
	music_event_volume = 0.58
	music_reactivity = 0.65
	music_showiness = 0.18
	music_dance_style = "sway"
	music_mood = "calm"
	music_style = "hybrid"
	music_energy = 0.32
	music_coupling_floor = 0.55
	music_smooth_rate = 0.55
	music_phrase_churn = 0.5
	music_tempo_follow = 0.72
	music_kick_mix = 0.65
	music_bass_mix = 0.6
	music_arp_mix = 0.42
	music_pad_mix = 0.85
	music_hat_mix = 0.1
	music_sidechain = 0.72
	music_filter_open = 0.35
	music_delay_amount = 0.3
	music_accent_density = 0.32
	music_influence_fish = 1.0
	music_influence_plants = 1.0
	music_influence_bloom = 1.0
	music_influence_o2 = 1.0
	music_influence_day = 1.0
	music_influence_aeration = 1.0
	music_influence_biomass = 1.0
	music_seed = 1
	music_phrase_form = "auto"
	music_scale = "auto"
	music_persona = "lofi"
	music_drop_intensity = 0.7
	music_breakdown_depth = 0.7
	music_lead_mix = 0.55
	music_lead_detune = 0.2
	music_vinyl_crackle = 0.0
	music_tape_wow = 0.12
	music_jazziness = 0.7
	music_swing = 0.4
	music_offbeat_hat = 0.55
	music_reverb_send = 0.55
	music_humanize = 0.22
	music_species_palette = 0.75
	music_sub_bass_mix = 0.22
	music_offbeat_bass_mix = 0.35
	music_granular_pad = 0.25
	music_vocoder_pad = 0.0
	music_shaker_mix = 0.4
	music_clap_mix = 0.45
	music_build_drama = 0.7
	music_bitcrush_algae = 0.0
	music_bass_grit = 0.12
	music_pump_gate = 0.15
	music_key_mod = 0.35
	music_breathe_lfo = 0.2
	_apply_music_lofi_defaults()
	music_hat_mix = 0.10
	music_swing = 0.4
	environment_preset = "bedroom_desk"
	# Fauna behavior. Default ON — the tank is an ambient sim and should
	# self-sustain when left unattended.
	auto_respawn_fauna = true
	auto_feed_fauna = true
	cycle_start_mode = "established"
	plant_youth_scale = 0.52
	fauna_schooling_mult = 0.85
	fauna_separation_mult = 1.15
	fauna_wander_mult = 1.35
	fauna_speed_mult = 1.05
	fauna_school_pulse_enabled = false
	fauna_school_pulse_amplitude = 0.15
	fauna_mourning_enabled = true
	fauna_player_glance_enabled = true
	# Preset + custom counts.
	tank_preset = "classic_community"
	custom_glassdart_count = 14
	custom_mudsifter_count = 5
	custom_shrimp_count = 12
	# Substrate.
	substrate_type = "aquasoil"
	# Aeration.
	aeration_type = "disk"
	aeration_strength = 0.6
	aeration_x_frac = 0.0
	# Render pipeline.
	render_width = 1024
	render_height = 576
	dither_strength = 0.72
	dither_region_aware = true
	palette_bank_lock = true
	palette_lock = 1.0
	light_shaping = 1.0
	depth_legibility = 2.6
	outline_strength = 0.0
	creature_outline_strength = 0.34
	crt_strength = 0.0
	crt_mode = 0.0
	crt_curve = 0.0
	phosphor_bloom = 0.0
	display_bezel = 0.0
	display_mode = 0.0
	selective_glow_strength = 0.55
	integer_upscale = false
	upscale_mode = ""
	paper_finish = false
	pixel_pigment = 0.0
	pixel_style = ""
	water_palette_cycle = false
	cool_shadows = false
	palette_name = ""
	render_look = "pixel"
	water_preset = ""
	water_shallow = Color(0.55, 0.78, 0.82)
	water_deep = Color(0.10, 0.32, 0.48)
	water_clarity_bias = 0.0
	water_wave_scale = 1.0
	water_sparkle_scale = 1.0
	particle_scale = 1.0
	acrylic_tank = false
	render_look_params = {}
	quantize_vibrance = 0.5
	quantize_chroma_weight = 5.0
	bank_soft_penalty = 0.01
	tint_water_keep = 0.6
	outline_subject_bias = 0.92
	dither_substrate_coarse = 0.35
	dither_pattern = 0
	dither_pattern_water = -1
	dither_pattern_substrate = -1
	dither_pattern_room = -1
	dither_angle = 0.0
	dither_flow = 0.0
	highlight_rolloff = 0.0
	dither_fauna = 1.0
	dither_gradient_only = 0.0
	dither_cell_user = 1.0
	pixel_aspect = 1.0
	outline_color_mode = 0.0
	outline_selout = 0.0
	outline_exterior = 0.0
	outline_haze = 0.0
	glow_outline = 1.0
	depth_fog_bands = 0.75
	depth_fog_band_count = 6.0
	beam_posterize = 0.32
	caustic_pixel = 0.0
	sparkle_pixels = 0.0
	dither_animate = 0.0
	pixel_anim_fps = 0.0
	caustic_step = 0.0
	palette_limit = 0
	plant_outline_strength = 0.0
	hardscape_outline_strength = 0.0
	outline_px = 1.0
	outline_drop = 0.0
	outline_debug = 0.0
	night_palette_scale = 1.0
	vignette_letterbox = 0.0
	film_grain_size = 1.0
	dither_shadows_only = 0.0
	pixel_snap_camera = false
	follow_depth_of_field = false
	follow_dof_blur_strength = 0.06
	follow_dof_far_softness = 2.0
	follow_dof_near_softness = 1.6
	follow_dof_focus_margin = 1.2
	follow_dof_near_enabled = true
	tank_room_dof = false
	tank_room_dof_blur = 0.048
	palette_count_debug = false
	adaptive_quality = false
	adaptive_quality_target_fps = 55
	palette_enabled = true
	fog_density = 0.02
	fog_anisotropy = 0.3
	fog_ambient_inject = 0.05
	material_hue_shift = 0.0
	material_saturation = 1.0
	material_warmth = 0.0
	material_value = 1.0
	material_weight_fauna = 1.0
	material_weight_foliage = 1.0
	material_weight_substrate = 1.0
	material_weight_hardscape = 1.0
	material_weight_water = 0.75
	camera_fov = 45.0
	msaa = 0 if OS.get_name() == "macOS" else 2
	display_fxaa = 0.45 if OS.get_name() == "macOS" else 0.0
	display_deband = 0.35 if OS.get_name() == "macOS" else 0.15
	# Camera view.
	camera_state_saved = false
	camera_yaw = -0.42
	camera_pitch = 0.18
	camera_radius = 15.5
	camera_target_x = 0.0
	camera_target_y = 2.8
	camera_target_z = 0.0


func randomize_music_params(wild: bool = false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	music_seed = rng.randi_range(1, 999999)
	music_volume = rng.randf_range(0.45, 0.9)
	music_complexity = rng.randf_range(0.25, 0.95)
	music_event_volume = rng.randf_range(0.35, 1.0)
	music_reactivity = rng.randf_range(0.4, 1.0)
	music_energy = rng.randf_range(0.25, 0.95)
	music_coupling_floor = rng.randf_range(0.35, 0.85)
	music_smooth_rate = rng.randf_range(0.2, 0.95)
	music_phrase_churn = rng.randf_range(0.15, 0.95)
	music_tempo_follow = rng.randf_range(0.35, 1.0)
	music_kick_mix = rng.randf_range(0.2, 1.0)
	music_bass_mix = rng.randf_range(0.25, 1.0)
	music_arp_mix = rng.randf_range(0.2, 1.0)
	music_pad_mix = rng.randf_range(0.15, 1.0)
	music_hat_mix = rng.randf_range(0.1, 0.95)
	music_sidechain = rng.randf_range(0.25, 1.0)
	music_filter_open = rng.randf_range(0.15, 1.0)
	music_delay_amount = rng.randf_range(0.0, 0.75)
	music_accent_density = rng.randf_range(0.15, 1.0)
	music_influence_fish = rng.randf_range(0.35, 1.5)
	music_influence_plants = rng.randf_range(0.35, 1.5)
	music_influence_bloom = rng.randf_range(0.35, 1.5)
	music_influence_o2 = rng.randf_range(0.35, 1.5)
	music_influence_day = rng.randf_range(0.35, 1.5)
	music_influence_aeration = rng.randf_range(0.25, 1.5)
	music_influence_biomass = rng.randf_range(0.35, 1.5)
	music_ambient_enabled = rng.randf() > 0.15
	music_events_enabled = rng.randf() > 0.08
	music_environment_enabled = rng.randf() > 0.2
	if wild or rng.randf() > 0.35:
		var moods: Array[String] = ["auto", "calm", "bright", "deep"]
		music_mood = moods[rng.randi_range(0, moods.size() - 1)]
	if wild or rng.randf() > 0.25:
		var styles: Array[String] = ["ambient", "hybrid", "trance"]
		music_style = styles[rng.randi_range(0, styles.size() - 1)]
	music_drop_intensity = rng.randf_range(0.35, 1.0)
	music_breakdown_depth = rng.randf_range(0.35, 1.0)
	music_lead_mix = rng.randf_range(0.25, 0.9)
	music_lead_detune = rng.randf_range(0.2, 1.0)
	music_jazziness = rng.randf_range(0.0, 1.0)
	# Lo-fi knobs — most tanks stay subtle, wild leans further into it.
	music_vinyl_crackle = rng.randf_range(0.0, 0.7 if wild else 0.45)
	music_tape_wow = rng.randf_range(0.0, 0.6 if wild else 0.35)
	music_swing = rng.randf_range(0.0, 0.45)
	music_offbeat_hat = rng.randf_range(0.15, 1.0)
	music_reverb_send = rng.randf_range(0.2, 0.85)
	music_humanize = rng.randf_range(0.05, 0.45)
	music_species_palette = rng.randf_range(0.4, 1.0)
	if wild or rng.randf() > 0.35:
		var forms: Array[String] = ["auto", "trance", "loop", "free"]
		music_phrase_form = forms[rng.randi_range(0, forms.size() - 1)]
	music_sub_bass_mix = rng.randf_range(0.25, 0.85)
	music_offbeat_bass_mix = rng.randf_range(0.0, 0.85)
	music_granular_pad = rng.randf_range(0.0, 0.65 if wild else 0.45)
	music_vocoder_pad = rng.randf_range(0.0, 0.55 if wild else 0.35)
	music_shaker_mix = rng.randf_range(0.15, 0.8)
	music_clap_mix = rng.randf_range(0.0, 0.85)
	music_build_drama = rng.randf_range(0.3, 1.0)
	music_bitcrush_algae = rng.randf_range(0.0, 0.9)
	music_bass_grit = rng.randf_range(0.0, 0.85)
	music_pump_gate = rng.randf_range(0.2, 0.95)
	music_key_mod = rng.randf_range(0.0, 0.75)
	music_breathe_lfo = rng.randf_range(0.0, 0.7)


static func logical_screen_size() -> Vector2:
	var win: Vector2i = DisplayServer.window_get_size()
	if win.x > 0 and win.y > 0:
		return Vector2(win)
	var scr: Vector2i = DisplayServer.screen_get_size()
	if scr.x > 0 and scr.y > 0:
		return Vector2(scr)
	return Vector2(1536, 864)


static func is_mobile_platform() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


static func is_desktop_platform() -> bool:
	return not is_mobile_platform() and not OS.has_feature("web")


func apply_screen_fitted_dimensions() -> void:
	var vp: Vector2 = logical_screen_size()
	var portrait: bool = vp.y > vp.x * 1.02
	var desktop: bool = is_desktop_platform()

	if desktop:
		tank_shape = "box"
		# Same scale as the templates' medium tanks (TankSizing).
		tank_half_w = 12.5
		tank_half_d = 7.0
		tank_height = 10.0
		return

	var ref: float = minf(vp.x, vp.y)
	var scale: float = clampf(ref / 400.0, 0.72, 1.28)

	var want_round: bool = false
	match new_tank_fit:
		"round":
			want_round = true
		"rect":
			want_round = false
		_:
			want_round = portrait

	if want_round:
		tank_shape = "cylinder"
		var r: float = clampf(4.6 * scale, 3.4, 7.2)
		tank_half_w = r
		tank_half_d = r
		tank_height = clampf((9.2 if portrait else 7.0) * scale, 5.8, 11.5)
		return

	tank_shape = "box"
	if portrait:
		tank_half_w = clampf(3.6 * scale, 2.8, 5.8)
		tank_half_d = clampf(3.0 * scale, 2.4, 5.0)
		tank_height = clampf(8.8 * scale, 6.2, 11.0)
	else:
		tank_half_w = clampf(6.8 * scale, 4.8, 9.5)
		tank_half_d = clampf(4.2 * scale, 3.0, 7.0)
		tank_height = clampf(6.8 * scale, 5.2, 9.0)


# --- Lofi music defaults ----------------------------------------------------
#
# The groove engine shipped with EDM defaults: an off-beat 8th hat, a 3-over-4
# 16th shaker that switched on as soon as fish started swimming (the
# "tsh tsh tsh tsh" players heard a few seconds in), claps on 2 and 4, snare
# rolls / reverse cymbals / risers on every feeding, and a supersaw lead. The
# default is now a quiet lofi bed: soft kick, a rare dark hat, no shaker/clap,
# no build dramaturgy, a gentle swing. Every knob is still in the Sound panel
# and the personas still override it.
const MUSIC_LOFI_REV: int = 1
# key -> [new default, old defaults that mean "the player never touched it"]
const MUSIC_LOFI_DEFAULTS: Dictionary = {
	"music_kick_mix": [0.35, [0.5, 0.65]],
	"music_hat_mix": [0.15, [0.38, 0.55]],
	"music_sidechain": [0.3, [0.55, 0.72]],
	"music_phrase_form": ["loop", ["auto"]],
	"music_drop_intensity": [0.15, [0.7]],
	"music_lead_mix": [0.15, [0.55]],
	"music_swing": [0.3, [0.06]],
	"music_offbeat_hat": [0.0, [0.55]],
	"music_offbeat_bass_mix": [0.12, [0.35]],
	"music_shaker_mix": [0.0, [0.4]],
	"music_clap_mix": [0.0, [0.45]],
	"music_build_drama": [0.0, [0.7]],
}


func _apply_music_lofi_defaults() -> void:
	for k in MUSIC_LOFI_DEFAULTS.keys():
		set(k, MUSIC_LOFI_DEFAULTS[k][0])


# Saves written before MUSIC_LOFI_REV stored the old defaults verbatim, so an
# untouched value is indistinguishable from a chosen one - except that it
# equals an old default exactly. Only those move; anything the player dialled
# in by hand is kept.
func _migrate_music_lofi_defaults() -> void:
	for k in MUSIC_LOFI_DEFAULTS.keys():
		var cur: Variant = get(k)
		for old in MUSIC_LOFI_DEFAULTS[k][1]:
			var same: bool = false
			if cur is String or old is String:
				same = str(cur) == str(old)
			else:
				same = absf(float(cur) - float(old)) < 0.0005
			if same:
				set(k, MUSIC_LOFI_DEFAULTS[k][0])
				break
