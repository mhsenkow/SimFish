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
const _EnvCatalog := preload("res://scripts/tank_environment_catalog.gd")
const _VesselCatalog := preload("res://scripts/tank_vessel_catalog.gd")
const _SpeciesCatalog := preload("res://scripts/tank_species_catalog.gd")
const _PresetsCatalog := preload("res://scripts/tank_presets_catalog.gd")
const _ConfigSchema := preload("res://scripts/tank_config_schema.gd")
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
const FILM_STOCKS: Dictionary = _EnvCatalog.FILM_STOCKS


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
# Interface clicks — Sound Studio "Interface sounds" / volume (persisted).
var ui_sfx_enabled: bool = true
var ui_sfx_volume: float = 0.5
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
const BACKDROP_STYLES: Array[String] = _EnvCatalog.BACKDROP_STYLES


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


const ENVIRONMENT_PRESETS: Dictionary = _EnvCatalog.ENVIRONMENT_PRESETS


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
const VESSEL_TRIM_PROFILES: Array[String] = _VesselCatalog.VESSEL_TRIM_PROFILES

const VESSEL_SILICONE_STYLES: Array[String] = _VesselCatalog.VESSEL_SILICONE_STYLES


const VESSEL_PRESETS: Dictionary = _VesselCatalog.VESSEL_PRESETS

# VISUAL_TRUTH_500 #360 — stand silhouette matches vessel class (desk /
# cabinet / braced metal frame). One row per `VESSEL_PRESETS` entry.
const STAND_STYLES: Array[String] = _VesselCatalog.STAND_STYLES

const STAND_STYLE_FOR_VESSEL: Dictionary = _VesselCatalog.STAND_STYLE_FOR_VESSEL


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
const _SPECIES_LIBRARY_CORE: Dictionary = _SpeciesCatalog.SPECIES_LIBRARY_CORE


static var SPECIES_LIBRARY: Dictionary = {}

# VISUAL_TRUTH_500 #382 — default-camera readable silhouette for the tiniest fish.
const SILHOUETTE_READABLE_ADULT_VOXEL_FLOOR: float = 0.055
const _SILHOUETTE_WORST_FIVE_BUMP: float = 1.12


const _SpeciesShelf := preload("res://scripts/species_shelf.gd")
const _FishSpeciesData := preload("res://scripts/fish_species_data.gd")


static func _static_init() -> void:
	SPECIES_LIBRARY = _SPECIES_LIBRARY_CORE.duplicate(true)
	var extra: Dictionary = _SpeciesShelf.entries()
	for key in extra.keys():
		SPECIES_LIBRARY[key] = extra[key]
	# Hydrate canonical taxonomy & real-world care metadata onto every entry.
	for key: Variant in SPECIES_LIBRARY.keys():
		var sk: String = String(key)
		var fg: Dictionary = _FishSpeciesData.field_guide_for(sk)
		if fg.is_empty():
			continue
		var g: Dictionary = SPECIES_LIBRARY[sk].get("genome", {})
		if String(g.get("latin_name", "")) == "":
			g["latin_name"] = String(fg["latin"])
		if String(g.get("water_type", "")) == "":
			g["water_type"] = String(fg["water"])
		g["temp_c"] = String(fg["temp"])
		g["ph_range"] = String(fg["ph"])
		g["diet"] = String(fg["diet"])
		g["origin"] = String(fg["origin"])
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
const SILHOUETTE_IDENTITY_KEYS: Array[String] = _SpeciesCatalog.SILHOUETTE_IDENTITY_KEYS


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
const LIGHTING_PRESETS: Dictionary = _PresetsCatalog.LIGHTING_PRESETS


# Keys a lighting preset may set that must be RESET when a preset that does
# not mention them is applied. Without this, switching from a spot-rig look
# back to "Window daylight" leaves room_darkness at 0.92 and the shaped cone
# still in place, so the daylight preset renders as a dark room - the preset
# list stops being a set of looks and becomes order-dependent.
const LIGHTING_RIG_DEFAULTS: Dictionary = _PresetsCatalog.LIGHTING_RIG_DEFAULTS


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


const TANK_PRESETS: Dictionary = _PresetsCatalog.TANK_PRESETS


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

const AERATION_PROFILES: Dictionary = _EnvCatalog.AERATION_PROFILES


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

const SUBSTRATE_PROFILES: Dictionary = _EnvCatalog.SUBSTRATE_PROFILES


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
	_ConfigSchema.save_fields(self, cfg)
	cfg.set_value("tank", "stocking_ref_dims", stocking_ref_dims)
	cfg.set_value("tank", "dome", tank_shape == "sphere")
	cfg.set_value("population", "density_budget", density_budget)
	cfg.set_value("population", "cap_fish", pop_cap_fish)
	cfg.set_value("population", "cap_snail", pop_cap_snail)
	cfg.set_value("population", "cap_shrimp", pop_cap_shrimp)
	cfg.set_value("population", "cap_plant", pop_cap_plant)
	cfg.set_value("population", "cap_floater", pop_cap_floater)
	cfg.set_value("population", "cap_microfauna", pop_cap_microfauna)
	cfg.set_value("light", "fixture_follow_day_cycle", fixture_follow_day_cycle)
	cfg.set_value("light", "day_cycle_enabled", day_cycle_enabled)
	cfg.set_value("light", "global_intensity", global_intensity)
	cfg.set_value("light", "global_warmth", global_warmth)
	cfg.set_value("light", "tank_fixture_intensity", tank_fixture_intensity)
	cfg.set_value("light", "tank_fixture_color",
		[tank_fixture_color.r, tank_fixture_color.g, tank_fixture_color.b])
	cfg.set_value("light", "backlight_color",
		[backlight_color.r, backlight_color.g, backlight_color.b])
	cfg.set_value("light", "light_tint_rgb",
		[light_tint_rgb.r, light_tint_rgb.g, light_tint_rgb.b])
	cfg.set_value("light", "moonlight_color",
		[moonlight_color.r, moonlight_color.g, moonlight_color.b])
	cfg.set_value("light", "accent1_color",
		[accent1_color.r, accent1_color.g, accent1_color.b])
	cfg.set_value("light", "accent2_color",
		[accent2_color.r, accent2_color.g, accent2_color.b])
	cfg.set_value("light", "tod_dawn_color",
		[tod_dawn_color.r, tod_dawn_color.g, tod_dawn_color.b])
	cfg.set_value("light", "tod_day_color",
		[tod_day_color.r, tod_day_color.g, tod_day_color.b])
	cfg.set_value("light", "tod_dusk_color",
		[tod_dusk_color.r, tod_dusk_color.g, tod_dusk_color.b])
	cfg.set_value("light", "tod_night_color",
		[tod_night_color.r, tod_night_color.g, tod_night_color.b])
	cfg.set_value("music", "lofi_rev", MUSIC_LOFI_REV)
	cfg.set_value("ecology", "debug_growth_logging", debug_growth_logging)
	cfg.set_value("ecology", "plant_limit_overlay", plant_limit_overlay)
	cfg.set_value("render", "water_extinction", water_extinction)
	cfg.set_value("render", "glass_reflection", glass_reflection)
	# BROAD_DIRECTIONS #14 / #18. Both were reachable from Settings but never
	# written here, so they reset on every restart.
	cfg.set_value("render", "form_detail", form_detail)
	cfg.set_value("render", "look", render_look)
	_write_look_params(cfg)
	cfg.set_value("render", "start_matured", start_matured)
	cfg.set_value("camera", "saved", camera_state_saved)
	cfg.set_value("ai", "guardian_voice_explainer_seen", guardian_voice_explainer_seen)
	cfg.set_value("ai", "consciousness_workspace_enabled", consciousness_workspace_enabled)
	cfg.set_value("ai", "consciousness_writeback_enabled", consciousness_writeback_enabled)
	cfg.set_value("ai", "consciousness_stream_enabled", consciousness_stream_enabled)
	cfg.set_value("ai", "consciousness_active_inference", consciousness_active_inference)
	cfg.set_value("ai", "mind_system_version_seen", mind_system_version_seen)
	return cfg


func _current_save_path() -> String:
	var saves := AppServices.tank_saves()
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
	_ConfigSchema.load_fields(self, cfg)
	var ref_dims: Variant = cfg.get_value("tank", "stocking_ref_dims", Vector3.ZERO)
	stocking_ref_dims = ref_dims if ref_dims is Vector3 else Vector3.ZERO
	# Legacy saves used "sphere" for the vertical cylinder tank.
	if tank_shape == "sphere" and not cfg.get_value("tank", "dome", false):
		tank_shape = "cylinder"
	# Population budget. Ranges match the Settings sliders so a hand-edited
	# ini can't hand the sim a cap of -1 or a density of 40.
	density_budget = clampf(
		float(cfg.get_value("population", "density_budget", density_budget)), 0.35, 1.60)
	pop_cap_fish = _load_pop_cap(cfg, "cap_fish", "fish", pop_cap_fish)
	pop_cap_snail = _load_pop_cap(cfg, "cap_snail", "snail", pop_cap_snail)
	pop_cap_shrimp = _load_pop_cap(cfg, "cap_shrimp", "shrimp", pop_cap_shrimp)
	pop_cap_plant = _load_pop_cap(cfg, "cap_plant", "plant", pop_cap_plant)
	pop_cap_floater = _load_pop_cap(cfg, "cap_floater", "floater", pop_cap_floater)
	pop_cap_microfauna = _load_pop_cap(
		cfg, "cap_microfauna", "microfauna", pop_cap_microfauna)
	var fixture_default: bool = false if cfg.has_section_key("light", "tank_on") else true
	fixture_follow_day_cycle = SaveHelpers._flag(cfg.get_value("light", "fixture_follow_day_cycle",
		fixture_default), fixture_default)
	day_cycle_enabled = SaveHelpers._flag(
		cfg.get_value("light", "day_cycle_enabled", day_cycle_enabled), day_cycle_enabled)
	# New split intensity/warmth. Defaults fall back to legacy light_energy
	# /light_warmth so saved tanks from before the split keep their look.
	global_intensity = cfg.get_value("light", "global_intensity", light_energy)
	global_warmth = cfg.get_value("light", "global_warmth", light_warmth)
	tank_fixture_intensity = cfg.get_value("light", "tank_fixture_intensity", light_energy)
	var fix_rgb: Array = cfg.get_value("light", "tank_fixture_color",
		[tank_fixture_color.r, tank_fixture_color.g, tank_fixture_color.b])
	if fix_rgb.size() >= 3:
		tank_fixture_color = Color(float(fix_rgb[0]), float(fix_rgb[1]), float(fix_rgb[2]))
	var bl_rgb: Array = cfg.get_value("light", "backlight_color",
		[backlight_color.r, backlight_color.g, backlight_color.b])
	if bl_rgb.size() >= 3:
		backlight_color = Color(float(bl_rgb[0]), float(bl_rgb[1]), float(bl_rgb[2]))
	var lt_rgb: Array = cfg.get_value("light", "light_tint_rgb",
		[light_tint_rgb.r, light_tint_rgb.g, light_tint_rgb.b])
	if lt_rgb.size() >= 3:
		light_tint_rgb = Color(float(lt_rgb[0]), float(lt_rgb[1]), float(lt_rgb[2]))
	var moon_rgb: Array = cfg.get_value("light", "moonlight_color",
		[moonlight_color.r, moonlight_color.g, moonlight_color.b])
	if moon_rgb.size() >= 3:
		moonlight_color = Color(float(moon_rgb[0]), float(moon_rgb[1]), float(moon_rgb[2]))
	var a1_rgb: Array = cfg.get_value("light", "accent1_color",
		[accent1_color.r, accent1_color.g, accent1_color.b])
	if a1_rgb.size() >= 3:
		accent1_color = Color(float(a1_rgb[0]), float(a1_rgb[1]), float(a1_rgb[2]))
	var a2_rgb: Array = cfg.get_value("light", "accent2_color",
		[accent2_color.r, accent2_color.g, accent2_color.b])
	if a2_rgb.size() >= 3:
		accent2_color = Color(float(a2_rgb[0]), float(a2_rgb[1]), float(a2_rgb[2]))
	var _read_color := func(key: String, fallback: Color) -> Color:
		var arr: Array = cfg.get_value("light", key, [fallback.r, fallback.g, fallback.b])
		if arr.size() >= 3:
			return Color(float(arr[0]), float(arr[1]), float(arr[2]))
		return fallback
	tod_dawn_color = _read_color.call("tod_dawn_color", tod_dawn_color)
	tod_day_color = _read_color.call("tod_day_color", tod_day_color)
	tod_dusk_color = _read_color.call("tod_dusk_color", tod_dusk_color)
	tod_night_color = _read_color.call("tod_night_color", tod_night_color)
	if int(cfg.get_value("music", "lofi_rev", 0)) < MUSIC_LOFI_REV:
		_migrate_music_lofi_defaults()
	debug_growth_logging = not not cfg.get_value("ecology", "debug_growth_logging", debug_growth_logging)
	plant_limit_overlay = not not cfg.get_value("ecology", "plant_limit_overlay", plant_limit_overlay)
	if cycle_start_mode == "established":
		start_matured = true
	water_extinction = clampf(
		float(cfg.get_value("render", "water_extinction", water_extinction)), 0.0, 1.5)
	glass_reflection = clampf(float(cfg.get_value("render", "glass_reflection", glass_reflection)), 0.0, 1.5)
	var default_form_detail: int = clampi(2 - shader_perf_tier, 0, 2)
	form_detail = clampi(int(cfg.get_value("render", "form_detail", default_form_detail)), 0, 2)
	start_matured = cfg.get_value("render", "start_matured", start_matured)
	render_look = _RenderLook.resolve_id(String(cfg.get_value("render", "look", render_look)))
	_read_look_params(cfg)
	# Metal + MSAA corrupts MultiMesh — never persist On on macOS.
	if OS.get_name() == "macOS":
		msaa = 0
		creature_outline_strength = minf(float(creature_outline_strength), 0.38)
		if float(display_fxaa) < 0.05:
			display_fxaa = 0.45
		if float(display_deband) < 0.05:
			display_deband = 0.35
	camera_state_saved = cfg.get_value("camera", "saved", false)
	guardian_voice_explainer_seen = cfg.get_value("ai", "guardian_voice_explainer_seen",
			guardian_voice_explainer_seen)
	consciousness_workspace_enabled = cfg.get_value("ai", "consciousness_workspace_enabled",
			consciousness_workspace_enabled)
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
	mind_system_version_seen = int(cfg.get_value("ai", "mind_system_version_seen",
			mind_system_version_seen))
	_apply_battery_voice_defaults()
	_pair_environment_lighting_if_legacy()
	# Push the freshly-loaded AI settings into the live director (autoload
	# instantiated before us). Safe no-op if AIDirector autoload is missing.
	var ai := AppServices.ai_director()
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
	preload("res://scripts/ui_sfx.gd").apply_from_config(self)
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
	var saves := AppServices.tank_saves()
	if saves != null:
		saves.set_active(slot)
	reset_to_defaults()
	load_from_disk()
	preload("res://scripts/ui_sfx.gd").apply_from_config(self)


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
	_ConfigSchema.reset_fields(self)
	# Tank shape + dimensions.
	stocking_ref_dims = Vector3.ZERO
	apply_screen_fitted_dimensions()
	# Population budget.
	density_budget = 1.0
	pop_cap_fish = int(POP_CAP_DEFAULTS["fish"]["cap"])
	pop_cap_snail = int(POP_CAP_DEFAULTS["snail"]["cap"])
	pop_cap_shrimp = int(POP_CAP_DEFAULTS["shrimp"]["cap"])
	pop_cap_plant = int(POP_CAP_DEFAULTS["plant"]["cap"])
	pop_cap_floater = int(POP_CAP_DEFAULTS["floater"]["cap"])
	pop_cap_microfauna = int(POP_CAP_DEFAULTS["microfauna"]["cap"])
	# Lighting.
	fixture_follow_day_cycle = true
	for rig_key in LIGHTING_RIG_DEFAULTS:
		set(rig_key, LIGHTING_RIG_DEFAULTS[rig_key])
	backlight_color = Color(1.0, 0.62, 0.28)
	day_cycle_enabled = true
	global_intensity = 0.5
	global_warmth = 0.6
	tank_fixture_intensity = 0.5
	tank_fixture_color = Color(1.0, 0.95, 0.85)
	light_tint_rgb = Color(1.0, 1.0, 1.0)
	moonlight_color = Color(0.55, 0.70, 1.0)
	accent1_color = Color(1.0, 0.45, 0.75)
	accent2_color = Color(0.45, 0.85, 1.0)
	tod_dawn_color = Color(1.02, 0.88, 0.82)
	tod_day_color = Color(1.00, 1.00, 1.00)
	tod_dusk_color = Color(1.04, 0.82, 0.70)
	tod_night_color = Color(0.38, 0.42, 0.52)
	_apply_music_lofi_defaults()
	# Fauna behavior. Default ON — the tank is an ambient sim and should
	# self-sustain when left unattended.
	# Preset + custom counts.
	# Substrate.
	# Aeration.
	# Render pipeline.
	render_look = "pixel"
	render_look_params = {}
	msaa = 0 if OS.get_name() == "macOS" else 2
	display_fxaa = 0.45 if OS.get_name() == "macOS" else 0.0
	display_deband = 0.35 if OS.get_name() == "macOS" else 0.15
	# Camera view.
	camera_state_saved = false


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
